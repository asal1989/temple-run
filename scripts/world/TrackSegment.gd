extends Node3D
class_name TrackSegment
## One reusable piece of track.
##
## A segment's origin sits at the centre of its *entry* edge, with -Z pointing
## down the piece. It publishes an exit transform saying where the next segment
## starts and which way it faces, so TrackManager can chain pieces without
## knowing anything about their geometry. Straights and corners are therefore
## the same code path: a corner is just a piece whose exit is rotated.

## Emitted when the runner enters a corner, so the turn can be offered.
signal turn_entered(segment: TrackSegment)
## Emitted when the runner leaves the corner, taken or not.
signal turn_exited(segment: TrackSegment)

@export var segment_id: StringName = &"straight"

## Where the next segment begins, in this segment's local space.
@export var exit_offset: Vector3 = Vector3(0.0, 0.0, -GameConfig.SEGMENT_LENGTH)
## Yaw applied to the next segment. +90 turns left, -90 turns right, because a
## positive Y rotation swings the -Z forward axis toward -X.
@export var exit_yaw_degrees: float = 0.0

## Which way this corner goes, as a SwipeController.Direction, or -1 when the
## piece is a straight. Corners must also contain an Area3D named TurnTrigger.
@export var turn_direction: int = -1

## Where the two centre lines cross, in local space. The runner pivots here,
## which is the middle of the corner pad - not `exit_offset`, which sits out on
## the pad edge where the next piece begins.
@export var turn_pivot_offset: Vector3 = Vector3.ZERO

## Local Z offsets at which hazards may be placed on this piece. Corners and
## pieces that should stay clear simply leave it empty.
@export var obstacle_row_offsets: Array[float] = []

## How far along the track this piece begins. Set by TrackManager when placed,
## so systems hanging off `segment_spawned` can position things by run distance
## instead of re-deriving it from world coordinates after a corner.
var track_distance: float = 0.0

## Distance the runner covers crossing this piece. Used for the spawn horizon,
## and it is the straight-line entry-to-exit distance, so corners count as the
## half-and-half they actually are.
@export var travel_length: float = GameConfig.SEGMENT_LENGTH

var _trigger: Area3D


func _ready() -> void:
	if turn_direction < 0:
		return
	_trigger = get_node_or_null(^"TurnTrigger") as Area3D
	if _trigger == null:
		push_error("TrackSegment '%s' is a corner but has no TurnTrigger Area3D." % segment_id)
		return
	_trigger.body_entered.connect(_on_body_entered)
	_trigger.body_exited.connect(_on_body_exited)


func is_turn() -> bool:
	return turn_direction >= 0


## World transform the next segment should be placed at.
func get_exit_transform() -> Transform3D:
	return global_transform * _rotated_local(exit_offset)


## World transform the runner adopts on taking this corner: positioned at the
## pivot, facing down the new corridor.
func get_turn_frame() -> Transform3D:
	return global_transform * _rotated_local(turn_pivot_offset)


func _rotated_local(offset: Vector3) -> Transform3D:
	return Transform3D(Basis(Vector3.UP, deg_to_rad(exit_yaw_degrees)), offset)


func _on_body_entered(body: Node3D) -> void:
	if body is PlayerController:
		turn_entered.emit(self)


func _on_body_exited(body: Node3D) -> void:
	if body is PlayerController:
		turn_exited.emit(self)


## Called by TrackManager when this segment is pulled out of the pool.
func activate(at: Transform3D) -> void:
	global_transform = at
	visible = true
	if _trigger != null:
		# Re-arm the trigger. Without this a corner recycled while the runner is
		# still standing in the old one would never fire again.
		_trigger.set_deferred(&"monitoring", true)


## Called before the segment goes back into the pool.
func deactivate() -> void:
	visible = false
	if _trigger != null:
		_trigger.set_deferred(&"monitoring", false)
