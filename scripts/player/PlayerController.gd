extends CharacterBody3D
class_name PlayerController
## Assembles lane movement, jumping and sliding into a velocity each physics
## tick and hands it to `move_and_slide()`.
##
## Deliberately thin: lane maths lives in LaneMovement, input in
## SwipeController, and *which* state we are in in PlayerState. This script only
## decides what that combination means for velocity.
##
## The player runs toward -Z, which is Godot's forward axis, so the track and
## the camera can both assume "ahead means smaller Z".

signal lane_changed(new_lane: int, previous_lane: int)
signal jumped
signal landed
signal slide_started
signal slide_ended
## Reserved for Phase 5 (obstacle collisions). Nothing emits it yet.
signal died

@export_group("Run")
## Metres per second along -Z. Phase 9 will ramp this with distance.
@export var forward_speed: float = GameConfig.BASE_FORWARD_SPEED
@export var gravity: float = GameConfig.GRAVITY
## Terminal falling speed, so a fall off the track never explodes numerically.
@export var max_fall_speed: float = 40.0
## Set false to freeze the runner (menus, pause, game over in later phases).
@export var running: bool = true

@export_group("Jump")
## Peak height in metres. Fixed rather than swipe-length dependent: in an
## obstacle game the player must be able to predict the arc exactly.
@export var jump_height: float = 2.2
## Grace period after walking off an edge during which a jump still works.
@export var coyote_time: float = 0.12
## A jump pressed this long before landing is remembered and fires on touchdown,
## so an early swipe is never silently swallowed.
@export var jump_buffer_time: float = 0.15

@export_group("Slide")
@export var slide_duration: float = 0.75
## Downward speed applied when sliding while airborne. Slamming down and going
## straight into a slide is the standard runner answer to "I jumped too early".
@export var fast_fall_speed: float = 24.0

@onready var lane_movement: LaneMovement = $LaneMovement
@onready var swipe_controller: SwipeController = $SwipeController
@onready var state: PlayerState = $PlayerState
@onready var visual: CharacterVisual = $Visual
@onready var _stand_collision: CollisionShape3D = $StandCollision
@onready var _slide_collision: CollisionShape3D = $SlideCollision
@onready var _ceiling_check: RayCast3D = $CeilingCheck

var _coyote_left: float = 0.0
var _jump_buffer_left: float = 0.0
var _slide_left: float = 0.0
## Set when the player asks to slide mid-air; consumed on landing.
var _slide_queued: bool = false


func _ready() -> void:
	swipe_controller.swiped.connect(_on_swiped)
	lane_movement.lane_changed.connect(_on_lane_changed)
	# Start exactly on the centre lane rather than drifting into it.
	global_position.x = lane_movement.get_target_x()
	_set_slide_shape(false)


func _physics_process(delta: float) -> void:
	if not running:
		velocity = Vector3.ZERO
		move_and_slide()
		return

	_tick_timers(delta)

	# Lane control stays live in the air on purpose - being able to correct a
	# lane mid-jump is what makes the obstacle layouts in Phase 5 fair.
	velocity.x = lane_movement.get_lateral_velocity(global_position.x, delta)
	velocity.z = -forward_speed
	_apply_vertical(delta)

	if _jump_buffer_left > 0.0 and _can_jump():
		_execute_jump()

	if state.is_sliding() and _slide_left <= 0.0 and _has_headroom():
		_end_slide()

	move_and_slide()
	_update_state_from_ground()

	if lane_movement.is_settled(global_position.x):
		# Kill residual float error so the player sits perfectly on the lane.
		global_position.x = lane_movement.get_target_x()


func _tick_timers(delta: float) -> void:
	_coyote_left = maxf(_coyote_left - delta, 0.0)
	_jump_buffer_left = maxf(_jump_buffer_left - delta, 0.0)
	if state.is_sliding():
		_slide_left = maxf(_slide_left - delta, 0.0)


func _apply_vertical(delta: float) -> void:
	if not state.is_airborne() and is_on_floor():
		# Small downward bias keeps the body glued to the track over the seams
		# between segments instead of bouncing.
		velocity.y = -0.1
	else:
		velocity.y = maxf(velocity.y - gravity * delta, -max_fall_speed)


## Resolves grounded/airborne transitions using post-move contact information.
## Must run after move_and_slide(), because that is what refreshes is_on_floor().
func _update_state_from_ground() -> void:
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
## geometry. Nothing overhangs the track until Phase 5, but the guard has to
## exist before the obstacles do.
func _has_headroom() -> bool:
	_ceiling_check.force_raycast_update()
	return not _ceiling_check.is_colliding()


## Shapes are swapped rather than resized so neither collider is ever in a
## half-applied state. Deferred because collision shapes cannot be toggled
## while the physics server is flushing queries.
func _set_slide_shape(sliding: bool) -> void:
	_stand_collision.set_deferred(&"disabled", sliding)
	_slide_collision.set_deferred(&"disabled", not sliding)


func _on_swiped(direction: int) -> void:
	if not running or not state.accepts_input():
		return
	match direction:
		SwipeController.Direction.LEFT:
			lane_movement.move_left()
		SwipeController.Direction.RIGHT:
			lane_movement.move_right()
		SwipeController.Direction.UP:
			# Buffered rather than acted on immediately: _physics_process fires
			# it as soon as a jump is legal, which covers the case where the
			# swipe lands a few frames before touchdown.
			_jump_buffer_left = jump_buffer_time
		SwipeController.Direction.DOWN:
			_request_slide()


func _on_lane_changed(new_lane: int, previous_lane: int) -> void:
	lane_changed.emit(new_lane, previous_lane)


## Distance travelled from the spawn point, in metres. The camera and the HUD
## both read this; Phase 9 turns it into the distance score.
func get_distance_travelled() -> float:
	return maxf(-global_position.z, 0.0)


## Puts the runner back at the start. Used by restart in a later phase.
func reset_run() -> void:
	lane_movement.reset()
	state.change_to(PlayerState.State.RUN)
	_set_slide_shape(false)
	visual.snap_to_pose()
	_coyote_left = 0.0
	_jump_buffer_left = 0.0
	_slide_left = 0.0
	_slide_queued = false
	velocity = Vector3.ZERO
	global_position = Vector3(lane_movement.get_target_x(), 0.0, 0.0)
	running = true
