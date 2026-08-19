extends Node
class_name SwipeController
## Single source of directional input for the runner.
##
## Translates Android touch swipes (and keyboard equivalents, for desktop
## testing) into four abstract directions. Everything downstream — the player,
## the debug on-screen buttons, later the tutorial — talks to this node instead
## of reading raw input, so control tuning happens in exactly one place.

enum Direction { LEFT, RIGHT, UP, DOWN }

## Emitted once per recognised swipe / key press.
signal swiped(direction: Direction)

## Minimum travel before a drag counts as a swipe, as a fraction of the shorter
## screen edge. Using a ratio instead of raw pixels keeps the feel identical on
## a 720p phone and a 1440p one.
@export_range(0.01, 0.25, 0.005) var swipe_threshold_ratio: float = 0.045

## A drag slower than this is treated as a scroll/hold, not a swipe.
@export_range(0.1, 2.0, 0.05) var max_swipe_time: float = 0.6

## How much longer one axis must be than the other before the swipe is accepted.
## Prevents a sloppy diagonal jump from registering as a lane change.
@export_range(1.0, 3.0, 0.05) var axis_dominance: float = 1.25

## Set false to ignore touch entirely (used by menus in a later phase).
@export var touch_enabled: bool = true

var _touch_index: int = -1
var _touch_start: Vector2 = Vector2.ZERO
## Wall-clock start of the current drag. Measured with ticks rather than a
## frame delta because input is dispatched outside the process step.
var _touch_start_ms: int = 0
var _fired: bool = false


func _ready() -> void:
	# Lets the optional on-screen debug buttons find us without a hard path.
	add_to_group(&"input_source")


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventScreenTouch:
		_handle_touch(event)
	elif event is InputEventScreenDrag:
		_handle_drag(event)
	elif event is InputEventKey and event.pressed and not event.echo:
		_handle_key(event)


func _handle_touch(event: InputEventScreenTouch) -> void:
	if not touch_enabled:
		return
	if event.pressed:
		# Only track the first finger down; extra fingers are ignored so a
		# second thumb resting on the screen cannot cancel a swipe.
		if _touch_index != -1:
			return
		_touch_index = event.index
		_touch_start = event.position
		_touch_start_ms = Time.get_ticks_msec()
		_fired = false
	elif event.index == _touch_index:
		_touch_index = -1


func _handle_drag(event: InputEventScreenDrag) -> void:
	if not touch_enabled or event.index != _touch_index or _fired:
		return
	var elapsed: float = float(Time.get_ticks_msec() - _touch_start_ms) / 1000.0
	if elapsed > max_swipe_time:
		# Too slow to be a swipe; disarm until the finger lifts.
		_fired = true
		return
	var delta: Vector2 = event.position - _touch_start
	var direction := _resolve_direction(delta)
	if direction != -1:
		# Firing on the drag (not on release) is what makes lane changes feel
		# instant on a phone; waiting for lift-off adds ~100ms of perceived lag.
		_fired = true
		emit_direction(direction)


func _handle_key(_event: InputEventKey) -> void:
	if Input.is_action_just_pressed(&"move_left"):
		emit_direction(Direction.LEFT)
	elif Input.is_action_just_pressed(&"move_right"):
		emit_direction(Direction.RIGHT)
	elif Input.is_action_just_pressed(&"action_up"):
		emit_direction(Direction.UP)
	elif Input.is_action_just_pressed(&"action_down"):
		emit_direction(Direction.DOWN)


## Returns a Direction, or -1 when the drag is not yet a decisive swipe.
func _resolve_direction(delta: Vector2) -> int:
	var threshold: float = _swipe_threshold_px()
	var abs_x: float = absf(delta.x)
	var abs_y: float = absf(delta.y)
	if abs_x >= threshold and abs_x > abs_y * axis_dominance:
		return Direction.RIGHT if delta.x > 0.0 else Direction.LEFT
	if abs_y >= threshold and abs_y > abs_x * axis_dominance:
		# Screen Y grows downward, so a negative delta is an upward swipe.
		return Direction.DOWN if delta.y > 0.0 else Direction.UP
	return -1


func _swipe_threshold_px() -> float:
	var size: Vector2 = get_viewport().get_visible_rect().size
	return minf(size.x, size.y) * swipe_threshold_ratio


## Public entry point so on-screen buttons (and future tutorial prompts) can
## inject a direction through the same pipeline as a real swipe.
func emit_direction(direction: int) -> void:
	swiped.emit(direction)
