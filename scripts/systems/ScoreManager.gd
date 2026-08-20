extends Node
class_name ScoreManager
## Owns the run's score and the difficulty ramp.
##
## Score = distance covered + coins banked (each coin's value already scaled by
## GameManager) times whatever multiplier PowerUpManager reports. Difficulty is
## a single 0..1 ramp derived from distance; TrackManager, ObstacleManager and
## EnemyController already each expose their own distance-based scaling, so
## this does not duplicate that - it only owns the score number itself and a
## forward_speed ramp, since nothing else was driving that.

signal score_changed(score: int)
signal high_score_changed(high_score: int)

@export var player_path: NodePath
@export var power_up_manager_path: NodePath
@export var game_manager_path: NodePath

@export_group("Scoring")
## Score points per metre run.
@export var points_per_metre: float = 1.0
## Score points per coin value point (before any multiplier).
@export var points_per_coin: float = 1.0

@export_group("Speed ramp")
@export var base_speed: float = GameConfig.BASE_FORWARD_SPEED
@export var max_speed: float = 22.0
## Distance at which the speed ramp is fully applied.
@export var ramp_distance: float = 2500.0

var _player: PlayerController
var _power_ups: PowerUpManager
## Set by CharacterManager when the selected character changes. Composed into
## the ramp rather than left to whichever system happens to write
## forward_speed last - CharacterManager and the difficulty ramp both have a
## legitimate claim on this value, and only one can win a same-frame race.
var character_speed_multiplier: float = 1.0
## Set by UpgradeManager. Composed the same way as the character multiplier -
## see that field's note.
var upgrade_speed_multiplier: float = 1.0
var upgrade_score_multiplier: float = 1.0
var score: int = 0
var high_score: int = 0
var best_distance: float = 0.0
var _coin_points: float = 0.0


func _ready() -> void:
	_player = get_node_or_null(player_path) as PlayerController
	_power_ups = get_node_or_null(power_up_manager_path) as PowerUpManager
	var game := get_node_or_null(game_manager_path) as GameManager
	if game != null:
		game.run_started.connect(_on_run_started)
		game.run_ended.connect(_on_run_ended)
		game.coins_changed.connect(_on_coins_changed)


func _process(_delta: float) -> void:
	if _player == null or _player.state.is_dead():
		return
	_apply_speed_ramp()
	_update_score()


## Difficulty position from 0 (start) to 1 (fully ramped). Read by anything that
## wants a single knob rather than re-deriving it from distance itself.
func get_difficulty() -> float:
	if _player == null:
		return 0.0
	return clampf(_player.distance_travelled / maxf(ramp_distance, 1.0), 0.0, 1.0)


func _apply_speed_ramp() -> void:
	# Only when nothing else has a temporary hold on the speed - the speed
	# boost power-up sets its own value and must not be fought every frame.
	if _power_ups != null and _power_ups.is_active(PowerUpManager.SPEED):
		return
	_player.forward_speed = (lerpf(base_speed, max_speed, get_difficulty())
		* character_speed_multiplier * upgrade_speed_multiplier)


func _update_score() -> void:
	var multiplier: float = upgrade_score_multiplier
	if _power_ups != null:
		multiplier *= _power_ups.get_score_multiplier()
	var distance_points: float = _player.distance_travelled * points_per_metre
	var total: int = int(round((distance_points + _coin_points) * multiplier))
	if total != score:
		score = total
		score_changed.emit(score)


func _on_coins_changed(total: int) -> void:
	_coin_points = float(total) * points_per_coin


func _on_run_started() -> void:
	score = 0
	_coin_points = 0.0
	score_changed.emit(score)


func _on_run_ended(_cause: StringName, distance: float, _coins: int) -> void:
	if score > high_score:
		high_score = score
		high_score_changed.emit(high_score)
	best_distance = maxf(best_distance, distance)


## Restores from save data. Called by SaveManager before the first run starts.
func load_totals(saved_high_score: int, saved_best_distance: float) -> void:
	high_score = saved_high_score
	best_distance = saved_best_distance
