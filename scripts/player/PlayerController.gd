extends CharacterBody3D
class_name PlayerController
## Assembles lane movement, jumping, sliding and turning into a velocity each
## physics tick and hands it to `move_and_slide()`.
##
## Deliberately thin: lane maths lives in LaneMovement, input in
## SwipeController, and *which* state we are in in PlayerState. This script only
## decides what that combination means for velocity.
##
## ## Path frame
##
## The runner does not move along world -Z. It moves along `path_frame`, a
## transform whose -Z axis points down the current corridor. Position is worked
## out in that frame's local space:
##
##   local.x -> how far off the centre line, i.e. which lane
##   local.z -> how far along the corridor
##
## A turn simply replaces `path_frame` with the corner's exit frame. Everything
## downstream - lanes, camera, the run animation - keeps working unchanged,
## because none of them ever referred to world axes.

signal lane_changed(new_lane: int, previous_lane: int)
signal jumped
signal landed
signal slide_started
signal slide_ended
signal turned(direction: int)
## Emitted when a turn was available and the runner ran straight off the corner.
signal turn_missed
## The run has ended: hit a hazard, or fell off the track.
signal died(cause: StringName)

@export_group("Run")
## Metres per second along the corridor. Phase 9 will ramp this with distance.
@export var forward_speed: float = GameConfig.BASE_FORWARD_SPEED
@export var gravity: float = GameConfig.GRAVITY
## Terminal falling speed, so a fall off the track never explodes numerically.
@export var max_fall_speed: float = 40.0
## Set false to freeze the runner (menus, pause, game over in later phases).
@export var running: bool = true
## Below this world height the runner has left the track entirely and the run
## restarts. Phase 5 replaces the restart with a proper game over.
@export var fall_out_height: float = -12.0

@export_group("Jump")
## Peak height in metres. Fixed rather than swipe-length dependent: in an
## obstacle game the player must be able to predict the arc exactly.
@export var jump_height: float = 2.2
## Grace period after running off an edge during which a jump still works.
@export var coyote_time: float = 0.12
## A jump pressed this long before landing is remembered and fires on touchdown,
## so an early swipe is never silently swallowed.
@export var jump_buffer_time: float = 0.15

@export_group("Slide")
@export var slide_duration: float = 0.75
## Downward speed applied when sliding while airborne. Slamming down and going
## straight into a slide is the standard runner answer to "I jumped too early".
@export var fast_fall_speed: float = 24.0

## The run ends if the runner makes almost no forward progress for this long.
## That is what turns a missed corner into a crash instead of leaving the body
## jammed against a wall running on the spot forever.
@export var crash_stall_time: float = 0.3

## Hits are ignored for this long after a run starts. Without it a stale
## overlap from the previous death - the body is still inside the hazard when
## the run resets - kills the new run on its first frame.
@export var spawn_grace: float = 0.4

@export_group("Turning")
## A turn swipe made this long before reaching the corner still counts, so the
## player can commit early instead of having to hit an exact window.
@export var turn_buffer_time: float = 0.6
## How fast the body swings round to the new heading, in radians per second.
@export var turn_speed: float = 12.0

@onready var lane_movement: LaneMovement = $LaneMovement
@onready var swipe_controller: SwipeController = $SwipeController
@onready var state: PlayerState = $PlayerState
@onready var visual: CharacterVisual = $Visual
@onready var _stand_collision: CollisionShape3D = $StandCollision
@onready var _slide_collision: CollisionShape3D = $SlideCollision
@onready var _ceiling_check: RayCast3D = $CeilingCheck

## Set by GameManager. Consulted before a hit is allowed to end the run, so
## the player never needs to know which effect saved it.
var power_ups: PowerUpManager

## The corridor the runner is currently travelling down. -Z is forward.
var path_frame: Transform3D = Transform3D.IDENTITY
## Total distance run, accumulated along the path so turns do not reset it.
var distance_travelled: float = 0.0

var _coyote_left: float = 0.0
var _jump_buffer_left: float = 0.0
var _slide_left: float = 0.0
## Set when the player asks to slide mid-air; consumed on landing.
var _slide_queued: bool = false
## Direction of a turn swipe made before reaching the corner, and its lifetime.
var _turn_request: int = -1
var _turn_request_left: float = 0.0
## The corner currently underfoot: {"direction": int, "frame": Transform3D}.
## `frame` is the corner *pivot*: its origin is where the two centre lines
## cross, not where the next segment starts.
var _pending_turn: Dictionary = {}
## The turn is accepted but not yet applied - the runner has to reach the pivot
## first. Swinging round the instant the swipe lands would cut the corner
## diagonally across the pad.
var _turn_committed: bool = false
var _grace_left: float = 0.0
var _stalled_for: float = 0.0
## Flying boost: the runner is held above the track and cannot be hit.
var _flying: bool = false
var _fly_height: float = 0.0


func _ready() -> void:
	swipe_controller.swiped.connect(_on_swiped)
	lane_movement.lane_changed.connect(_on_lane_changed)
	path_frame = Transform3D(global_transform.basis, global_position)
	_snap_to_lane()
	_set_slide_shape(false)


func _physics_process(delta: float) -> void:
	if not running:
		velocity = Vector3.ZERO
		move_and_slide()
		return

	_tick_timers(delta)
	_try_execute_turn()

	var local: Vector3 = _to_path_local(global_position)
	var lateral: float = lane_movement.get_lateral_velocity(local.x, delta)
	var vertical: float = _resolve_vertical(delta)

	if _jump_buffer_left > 0.0 and _can_jump():
		_execute_jump()
		vertical = velocity.y

	if state.is_sliding() and _slide_left <= 0.0 and _has_headroom():
		_end_slide()

	# Build the velocity in corridor space, then rotate it into the world. This
	# is the only place the path frame is converted, which is why turns need no
	# changes anywhere else.
	velocity = path_frame.basis * Vector3(lateral, 0.0, -forward_speed)
	velocity.y = vertical

	var before: Vector3 = global_position
	move_and_slide()
	# Measure what actually happened, not what was asked for. Counting
	# forward_speed * delta would keep the odometer climbing while the runner is
	# jammed against a wall, and TrackManager would spawn track forever chasing
	# a horizon the runner never reaches.
	var advanced: float = (global_position - before).dot(-path_frame.basis.z)
	distance_travelled += maxf(advanced, 0.0)
	_check_stalled(advanced, delta)
	_update_state_from_ground()
	_face_heading(delta)
	_check_fall_out()

	if lane_movement.is_settled(_to_path_local(global_position).x):
		_snap_to_lane()


func _tick_timers(delta: float) -> void:
	_coyote_left = maxf(_coyote_left - delta, 0.0)
	_jump_buffer_left = maxf(_jump_buffer_left - delta, 0.0)
	_turn_request_left = maxf(_turn_request_left - delta, 0.0)
	_grace_left = maxf(_grace_left - delta, 0.0)
	if _turn_request_left <= 0.0:
		_turn_request = -1
	if state.is_sliding():
		_slide_left = maxf(_slide_left - delta, 0.0)


func _resolve_vertical(delta: float) -> float:
	if _flying:
		# Ease toward the hover height rather than snapping, so taking off and
		# landing both read as movement.
		return clampf((_fly_height - global_position.y) * 4.0, -max_fall_speed, 12.0)
	if not state.is_airborne() and is_on_floor():
		# Small downward bias keeps the body glued to the track over the seams
		# between segments instead of bouncing.
		return -0.1
	return maxf(velocity.y - gravity * delta, -max_fall_speed)


# --- path frame ---------------------------------------------------------------

func _to_path_local(world: Vector3) -> Vector3:
	return path_frame.affine_inverse() * world


## Removes residual lateral drift so the runner sits exactly on the lane line.
func _snap_to_lane() -> void:
	var local: Vector3 = _to_path_local(global_position)
	local.x = lane_movement.get_target_x()
	var snapped: Vector3 = path_frame * local
	global_position = Vector3(snapped.x, global_position.y, snapped.z)


## Eases the body round to face down the corridor. Rotating over a few frames
## rather than snapping is what makes a corner read as a turn instead of a cut.
func _face_heading(delta: float) -> void:
	var wanted: float = path_frame.basis.get_euler().y
	rotation.y = lerp_angle(rotation.y, wanted, 1.0 - exp(-turn_speed * delta))


## Detects running into a wall. Compares real progress against what the
## corridor speed should have produced; anything under a fifth of it means the
## runner is up against something solid.
func _check_stalled(advanced: float, delta: float) -> void:
	if state.is_airborne() or _grace_left > 0.0 or _flying:
		_stalled_for = 0.0
		return
	if advanced < forward_speed * delta * 0.2:
		_stalled_for += delta
		if _stalled_for >= crash_stall_time:
			die(&"crashed")
	else:
		_stalled_for = 0.0


func _check_fall_out() -> void:
	if _flying:
		return
	if global_position.y < fall_out_height:
		die(&"fell")


## Ends the run. Movement stops but the body is left where it is so the death
## pose is visible; GameManager decides what happens next.
func die(cause: StringName) -> void:
	if state.is_dead():
		return
	state.change_to(PlayerState.State.DEAD)
	running = false
	velocity = Vector3.ZERO
	_pending_turn.clear()
	_turn_committed = false
	died.emit(cause)


## Called by ObstacleManager when a hazard is struck. A shield or
## invincibility can absorb it; PowerUpManager decides, not the player.
func hit_obstacle(obstacle: Obstacle) -> void:
	if _grace_left > 0.0:
		return
	if power_ups != null and power_ups.absorb_hit():
		return
	die(obstacle.obstacle_id)


## Lifts the runner to a hover height for the flying boost.
func set_flying(on: bool, height: float) -> void:
	_flying = on
	_fly_height = height
	if not on:
		# Let gravity take over again from wherever the flight ended.
		velocity.y = minf(velocity.y, 0.0)


## True while the runner cannot be hurt. Phase 7 reuses this for the shield.
func is_invulnerable() -> bool:
	return _grace_left > 0.0


# --- state --------------------------------------------------------------------

## Resolves grounded/airborne transitions using post-move contact information.
## Must run after move_and_slide(), because that is what refreshes is_on_floor().
func _update_state_from_ground() -> void:
	if _flying:
		# Airborne by design; skip the grounded transitions entirely so the
		# runner does not read as permanently falling.
		state.change_to(PlayerState.State.RUN)
		return
	if is_on_floor():
		_coyote_left = coyote_time
		if state.is_airborne():
			landed.emit()
			if _slide_queued:
				_slide_queued = false
				_begin_slide()
			else:
				state.change_to(PlayerState.State.RUN)
	elif not state.is_airborne() and _coyote_left <= 0.0:
		if state.is_sliding():
			_end_slide(true)
		state.change_to(PlayerState.State.FALL)

	# An upward arc that has run out of steam is a fall, so the animation and
	# any Phase 5 landing logic switch at the apex rather than on contact.
	if state.current == PlayerState.State.JUMP and velocity.y <= 0.0:
		state.change_to(PlayerState.State.FALL)


# --- jump ---------------------------------------------------------------------

func _can_jump() -> bool:
	if not state.accepts_input():
		return false
	if state.is_airborne():
		return false
	return is_on_floor() or _coyote_left > 0.0


func _execute_jump() -> void:
	if state.is_sliding():
		# A jump cancels a slide early; the slide must never trap the player.
		_end_slide(true)
	# Derived from the target height so tuning `jump_height` in the inspector
	# does what it says, whatever gravity is set to. The half-step of gravity
	# corrects for semi-implicit Euler: the launch tick would otherwise travel a
	# full step at full speed before gravity first applies, overshooting the
	# target by about 4%. Phase 5 sizes obstacle clearances against this number,
	# so it needs to be the real apex, not an approximation.
	var launch: float = sqrt(2.0 * gravity * jump_height)
	velocity.y = launch - gravity * get_physics_process_delta_time() * 0.5
	_coyote_left = 0.0
	_jump_buffer_left = 0.0
	state.change_to(PlayerState.State.JUMP)
	jumped.emit()


# --- slide --------------------------------------------------------------------

func _request_slide() -> void:
	if not state.accepts_input():
		return
	if state.is_airborne():
		# Slam down, then slide the moment we touch the ground.
		velocity.y = -fast_fall_speed
		_slide_queued = true
		return
	if state.is_sliding():
		# Re-sliding refreshes the duration rather than stacking states.
		_slide_left = slide_duration
		return
	_begin_slide()


func _begin_slide() -> void:
	state.change_to(PlayerState.State.SLIDE)
	_slide_left = slide_duration
	_set_slide_shape(true)
	slide_started.emit()


## `force` skips the headroom check - used when a jump cancels the slide, or on
## a fall, where the player is leaving the low profile anyway.
func _end_slide(force: bool = false) -> void:
	if not force and not _has_headroom():
		return
	_set_slide_shape(false)
	if state.is_sliding():
		state.change_to(PlayerState.State.RUN)
	slide_ended.emit()


## False when something low is directly overhead, so we never stand up inside
## geometry.
func _has_headroom() -> bool:
	_ceiling_check.force_raycast_update()
	return not _ceiling_check.is_colliding()


## Shapes are swapped rather than resized so neither collider is ever in a
## half-applied state. Deferred because collision shapes cannot be toggled
## while the physics server is flushing queries.
func _set_slide_shape(sliding: bool) -> void:
	_stand_collision.set_deferred(&"disabled", sliding)
	_slide_collision.set_deferred(&"disabled", not sliding)


# --- turning ------------------------------------------------------------------

## Called by TrackManager when the runner enters a corner. `frame` is the pivot:
## origin at the crossing of the two centre lines, -Z down the new corridor.
func enter_turn(direction: int, frame: Transform3D) -> void:
	_pending_turn = {"direction": direction, "frame": frame}
	# Honour a swipe the player already made on the approach.
	_turn_committed = _turn_request == direction


## Called by TrackManager when the runner leaves the corner.
func exit_turn() -> void:
	if _pending_turn.is_empty():
		return
	var missed: bool = not _turn_committed
	_pending_turn.clear()
	_turn_committed = false
	if missed:
		turn_missed.emit()


## SwipeController.Direction of the corner the runner is standing in, or -1
## when there is none. Phase 10 uses this to flash a turn arrow on the HUD.
func get_pending_turn_direction() -> int:
	return _pending_turn.get("direction", -1)


## Applies a committed turn once the runner actually reaches the pivot.
func _try_execute_turn() -> void:
	if not _turn_committed or _pending_turn.is_empty():
		return
	var pivot: Vector3 = (_pending_turn["frame"] as Transform3D).origin
	var forward: Vector3 = -path_frame.basis.z
	# Flatten to the ground plane: a jump over the corner must not delay it.
	var to_pivot: Vector3 = global_position - pivot
	to_pivot.y = 0.0
	if to_pivot.dot(forward) < 0.0:
		return

	var direction: int = _pending_turn["direction"]
	path_frame = _pending_turn["frame"]
	_pending_turn.clear()
	_turn_committed = false
	_turn_request = -1
	_turn_request_left = 0.0
	# Rounding the corner converts the old lane offset into distance along the
	# new corridor, so the runner physically comes out on the centre line. The
	# lane index has to follow, or it would steer them back off it.
	lane_movement.reset()
	turned.emit(direction)


# --- input --------------------------------------------------------------------

func _on_swiped(direction: int) -> void:
	if not running or not state.accepts_input():
		return
	match direction:
		SwipeController.Direction.LEFT, SwipeController.Direction.RIGHT:
			_on_horizontal_swipe(direction)
		SwipeController.Direction.UP:
			# Buffered rather than acted on immediately: _physics_process fires
			# it as soon as a jump is legal, which covers the case where the
			# swipe lands a few frames before touchdown.
			_jump_buffer_left = jump_buffer_time
		SwipeController.Direction.DOWN:
			_request_slide()


## In a corner, a swipe toward the exit takes the turn; anywhere else, and for
## the direction the corner does not go, it is an ordinary lane change.
func _on_horizontal_swipe(direction: int) -> void:
	if not _pending_turn.is_empty() and _pending_turn["direction"] == direction:
		# In the corner and swiping toward the exit: take the turn, and do not
		# also change lane.
		_turn_committed = true
		return
	_turn_request = direction
	_turn_request_left = turn_buffer_time
	if direction == SwipeController.Direction.LEFT:
		lane_movement.move_left()
	else:
		lane_movement.move_right()


func _on_lane_changed(new_lane: int, previous_lane: int) -> void:
	lane_changed.emit(new_lane, previous_lane)


# --- lifecycle ----------------------------------------------------------------

## Distance run in metres. The HUD reads this; Phase 9 turns it into the score.
func get_distance_travelled() -> float:
	return distance_travelled


## Undoes death in place, without moving the runner back to the start - the
## reference sheet's REVIVE. A fresh spawn_grace window means the hazard that
## just killed them cannot kill them again on the very next frame.
func revive() -> void:
	if not state.is_dead():
		return
	state.change_to(PlayerState.State.RUN)
	running = true
	visual.snap_to_pose()
	_grace_left = spawn_grace
	_stalled_for = 0.0


## Puts the runner back at the start. Used by restart and by fall-outs.
func reset_run() -> void:
	lane_movement.reset()
	state.change_to(PlayerState.State.RUN)
	_set_slide_shape(false)
	visual.snap_to_pose()
	_coyote_left = 0.0
	_jump_buffer_left = 0.0
	_slide_left = 0.0
	_slide_queued = false
	_turn_request = -1
	_turn_request_left = 0.0
	_pending_turn.clear()
	_turn_committed = false
	_grace_left = spawn_grace
	_stalled_for = 0.0
	_flying = false
	distance_travelled = 0.0
	velocity = Vector3.ZERO
	path_frame = Transform3D.IDENTITY
	global_position = Vector3(lane_movement.get_target_x(), 0.0, 0.0)
	rotation.y = 0.0
	running = true
