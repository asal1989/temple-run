extends CanvasLayer
class_name DebugHud
## Phase 1 diagnostics + optional on-screen controls.
##
## This is scaffolding, not the real HUD — Phase 10 replaces it. It exists so
## the runner can be verified on a desktop without a touchscreen, and so the
## lane/FPS numbers are visible while tuning feel on a device.

@export var player_path: NodePath
@export var track_manager_path: NodePath
@export var game_manager_path: NodePath
## Turn the four arrow buttons off once swipes are being tested on a device.
@export var show_touch_buttons: bool = true

@onready var _readout: Label = $Readout
@onready var _buttons: Control = $TouchButtons

var _player: PlayerController
var _track: TrackManager
var _game: GameManager
var _coins: CoinManager
var _power: PowerUpManager
var _enemy: EnemyController
var _score: ScoreManager
var _input: SwipeController


func _ready() -> void:
	_player = get_node_or_null(player_path) as PlayerController
	_track = get_node_or_null(track_manager_path) as TrackManager
	_game = get_node_or_null(game_manager_path) as GameManager
	_coins = get_node_or_null(^"../CoinManager") as CoinManager
	_power = get_node_or_null(^"../PowerUpManager") as PowerUpManager
	_enemy = get_node_or_null(^"../StoneGuardian") as EnemyController
	_score = get_node_or_null(^"../ScoreManager") as ScoreManager
	_buttons.visible = show_touch_buttons
	# Resolved by group rather than path so the buttons keep working wherever
	# the SwipeController ends up living.
	_input = get_tree().get_first_node_in_group(&"input_source") as SwipeController

	$TouchButtons/Left.pressed.connect(_send.bind(SwipeController.Direction.LEFT))
	$TouchButtons/Right.pressed.connect(_send.bind(SwipeController.Direction.RIGHT))
	$TouchButtons/Up.pressed.connect(_send.bind(SwipeController.Direction.UP))
	$TouchButtons/Down.pressed.connect(_send.bind(SwipeController.Direction.DOWN))


func _process(_delta: float) -> void:
	if _player == null:
		_readout.text = "no player"
		return
	_readout.text = "FPS %d\nstate %s\nlane %d\ndist %.0f m\ncoins %d\nspeed %.1f m/s\nsegments %d  items %d\nguardian %.1f m%s\nscore %d  best %d\n%s" % [
		Engine.get_frames_per_second(),
		_player.state.state_name(),
		_player.lane_movement.current_lane,
		_player.get_distance_travelled(),
		_game.coins_this_run if _game != null else 0,
		_player.forward_speed,
		_track.get_active_segment_count() if _track != null else 0,
		_coins.get_active_count() if _coins != null else 0,
		_enemy.get_gap() if _enemy != null else 0.0,
		"  DANGER" if _enemy != null and _enemy.is_in_danger() else "",
		_score.score if _score != null else 0,
		_score.high_score if _score != null else 0,
		_active_power_ups(),
	]


func _send(direction: int) -> void:
	if _input != null:
		_input.emit_direction(direction)


## One line per running effect, with its countdown. Phase 10 replaces this with
## the icon row and duration bars from the reference sheet.
func _active_power_ups() -> String:
	if _power == null:
		return ""
	var parts: Array[String] = []
	for id in _power.get_active_ids():
		var left: float = _power.time_left(id)
		parts.append("%s %s" % [id, "on" if is_inf(left) else "%.1fs" % left])
	return "" if parts.is_empty() else "
".join(parts)
