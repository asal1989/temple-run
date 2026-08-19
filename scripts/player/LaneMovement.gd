extends Node
class_name LaneMovement
## Owns which of the three lanes the player is in, and how fast they slide
## between them.
##
## This node never touches the player's transform. It reports a desired
## horizontal velocity and PlayerController feeds that into `move_and_slide()`,
## so lane changes still collide correctly with walls and obstacles.

## Emitted when a lane change is accepted (not when one is rejected at the edge).
signal lane_changed(new_lane: int, previous_lane: int)
## Emitted when a lane change is refused because the player is already at the
## outermost lane. Phase 10 uses this for a small "bump" feedback effect.
signal lane_blocked(lane: int)

## How aggressively the player converges on the target lane. Higher is snappier.
@export_range(4.0, 40.0, 0.5) var snap_speed: float = 16.0

## Hard cap on sideways speed so a fast double-swipe cannot tunnel through
## a thin obstacle between lanes.
@export_range(4.0, 40.0, 0.5) var max_lateral_speed: float = 18.0

## Below this distance the player is considered settled in the lane.
@export var arrive_epsilon: float = 0.02

var current_lane: int = GameConfig.LANE_CENTER


## Target world X for the lane we are heading to.
func get_target_x() -> float:
	return GameConfig.lane_to_x(current_lane)


func is_settled(current_x: float) -> bool:
	return absf(get_target_x() - current_x) <= arrive_epsilon


func move_left() -> void:
	_set_lane(current_lane - 1)


func move_right() -> void:
	_set_lane(current_lane + 1)


## Snaps back to the middle lane. Used on restart in a later phase.
func reset() -> void:
	current_lane = GameConfig.LANE_CENTER


func _set_lane(requested: int) -> void:
	var clamped: int = GameConfig.clamp_lane(requested)
	if clamped == current_lane:
		lane_blocked.emit(current_lane)
		return
	var previous: int = current_lane
	current_lane = clamped
	lane_changed.emit(current_lane, previous)


## Horizontal velocity that will carry the player toward the target lane.
## `delta` bounds the velocity so we never overshoot within a single physics
## tick, which is what would otherwise cause visible jitter at the lane centre.
func get_lateral_velocity(current_x: float, delta: float) -> float:
	var diff: float = get_target_x() - current_x
	if absf(diff) <= arrive_epsilon:
		return 0.0
	# Exponential approach, capped by the top lateral speed...
	var desired: float = clampf(diff * snap_speed, -max_lateral_speed, max_lateral_speed)
	# ...and also by the exact speed that lands on the lane centre this tick, so
	# we can never overshoot and jitter around the target.
	var exact: float = diff / maxf(delta, 0.0001)
	return exact if absf(exact) < absf(desired) else desired
