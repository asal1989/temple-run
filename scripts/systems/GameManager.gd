extends Node3D
class_name GameManager
## Owns the lifecycle of a single run: start, death, restart.
##
## Sits on the Main scene root and is the only thing that knows the running
## order of the other systems. Everything else stays ignorant of its
## neighbours - the player does not reset the track, the track does not know
## why a run ended.
##
## Phase 9 grows this into the scoring owner and Phase 10 replaces the
## automatic restart with a proper game over screen. The signals below are the
## seam those phases plug into.

signal run_started
signal run_ended(cause: StringName, distance: float, coins: int)
## Emitted whenever the run total changes, for the HUD.
signal coins_changed(total: int)

@export var player_path: NodePath
@export var track_manager_path: NodePath
@export var obstacle_manager_path: NodePath
@export var coin_manager_path: NodePath
@export var power_up_manager_path: NodePath
@export var score_manager_path: NodePath

## Seconds the death pose is held before the run restarts. Temporary: Phase 10
## replaces this with the GAME OVER panel and its REVIVE / RESTART buttons.
@export var restart_delay: float = 1.6

var _player: PlayerController
var _track: TrackManager
var _obstacles: ObstacleManager
var _coins: CoinManager
var _power_ups: PowerUpManager
var _score: ScoreManager
var _restarting: bool = false

## Currency picked up in the current run. Phase 13 adds the persistent wallet.
var coins_this_run: int = 0


func _ready() -> void:
	_player = get_node_or_null(player_path) as PlayerController
	_track = get_node_or_null(track_manager_path) as TrackManager
	_obstacles = get_node_or_null(obstacle_manager_path) as ObstacleManager
	_coins = get_node_or_null(coin_manager_path) as CoinManager
	_power_ups = get_node_or_null(power_up_manager_path) as PowerUpManager
	_score = get_node_or_null(score_manager_path) as ScoreManager
	if _score != null:
		_score.load_totals(int(SaveManager.data.get("high_score", 0)),
			float(SaveManager.data.get("best_distance", 0.0)))
	if _coins != null:
		_coins.picked_up.connect(_on_picked_up)
	if _player == null or _track == null:
		push_error("GameManager: player_path and track_manager_path must both be set.")
		return
	# Handed over rather than looked up, so Player.tscn stays a standalone scene
	# with no knowledge of what else is in Main.
	_player.power_ups = _power_ups
	_player.died.connect(_on_player_died)
	run_started.emit()


func _persist_run_end(distance: float, coins: int) -> void:
	var d: Dictionary = SaveManager.data
	d["coins"] = int(d.get("coins", 0)) + coins
	if _score != null:
		d["high_score"] = maxi(int(d.get("high_score", 0)), _score.high_score)
	d["best_distance"] = maxf(float(d.get("best_distance", 0.0)), distance)
	SaveManager.request_save()


func _on_picked_up(item: Collectible, value: int) -> void:
	if item.kind == Collectible.Kind.POWERUP:
		if _power_ups != null:
			_power_ups.activate(item.power_up_id)
		return
	var multiplier: float = 1.0
	if _power_ups != null:
		multiplier = _power_ups.get_currency_multiplier()
	coins_this_run += int(round(float(value) * multiplier))
	coins_changed.emit(coins_this_run)


func _on_player_died(cause: StringName) -> void:
	if _restarting:
		return
	_restarting = true
	_persist_run_end(_player.distance_travelled, coins_this_run)
	run_ended.emit(cause, _player.distance_travelled, coins_this_run)
	_schedule_restart()


func _schedule_restart() -> void:
	await get_tree().create_timer(restart_delay).timeout
	# The scene can be torn down while the timer is pending, e.g. on quit.
	if not is_inside_tree() or _player == null:
		return
	restart()


## Order matters. Hazards are cleared first so none survive into the new run;
## the player is reset next so its odometer reads zero; the track is rebuilt
## last, because rebuilding spawns segments that the obstacle manager fills in
## using that odometer.
func restart() -> void:
	if _obstacles != null:
		_obstacles.reset()
	if _coins != null:
		_coins.reset()
	if _power_ups != null:
		_power_ups.reset()
	coins_this_run = 0
	coins_changed.emit(coins_this_run)
	_player.reset_run()
	_track.reset()
	_restarting = false
	run_started.emit()
