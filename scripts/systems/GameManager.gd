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

## Seconds the death pose is held before the run auto-restarts. Zero when
## auto_restart is false, which is the normal in-game state: Phase 10's GAME
## OVER screen drives restart/revive/home from its own buttons instead. Left
## in and settable so headless tests can still drive a run end to end without
## a UI in the tree.
@export var restart_delay: float = 1.6
## When false (the default once UIManager exists), a death does not
## auto-restart - the GAME OVER screen's own buttons call restart()/revive().
@export var auto_restart: bool = false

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
	if auto_restart:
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


## Brings the player back at the point of death rather than restarting the
## whole run - the reference sheet's REVIVE, paid for in gems by the caller.
## Hazards and the track are left exactly as they are; only the player's own
## death state is undone, with a fresh spawn_grace window so the same hazard
## cannot kill them a second time on the very next frame.
func revive() -> void:
	if not _player.state.is_dead():
		return
	_player.revive()
	_restarting = false
	# Deliberately does not emit run_started: ScoreManager and MissionManager
	# both treat that as "a new run began" and would wipe the score and the
	# per-run mission progress the player is reviving to keep.
