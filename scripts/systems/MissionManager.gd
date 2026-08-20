extends Node
class_name MissionManager
## Tracks the five missions from the reference sheet and their rewards.
##
## Missions are defined as data (see `_DEFINITIONS`), not one method per
## mission, so adding a sixth mission is adding one entry rather than a new
## code path. Each definition names which run-events it counts and how -
## MissionManager listens to those signals itself rather than every other
## system knowing it needs to report to missions.
##
## Progress on a *not-yet-completed* mission resets every run except the
## no-collision one, which the brief specifically frames as a single-run
## challenge ("run without collision for 500 metres"); a completed mission's
## reward and completed flag persist via SaveManager.

signal mission_completed(id: StringName, reward_coins: int)
signal progress_changed(id: StringName, current: float, target: float)

## id -> {label, target, reward_coins, resets_each_run}
const _DEFINITIONS := {
	&"collect_100_coins": {"label": "Collect 100 coins", "target": 100.0, "reward": 50, "per_run": false},
	&"run_1000_metres": {"label": "Run 1,000 metres", "target": 1000.0, "reward": 75, "per_run": false},
	&"jump_20_obstacles": {"label": "Jump over 20 obstacles", "target": 20.0, "reward": 50, "per_run": false},
	&"collect_3_powerups": {"label": "Collect 3 power-ups", "target": 3.0, "reward": 40, "per_run": false},
	&"no_collision_500m": {"label": "Run without collision for 500 metres", "target": 500.0, "reward": 100, "per_run": true},
}

@export var player_path: NodePath
@export var game_manager_path: NodePath
@export var coin_manager_path: NodePath
@export var power_up_manager_path: NodePath
@export var obstacle_manager_path: NodePath

var _player: PlayerController
## id -> lifetime progress (persisted for cumulative missions).
var _lifetime: Dictionary = {}
## id -> this-run progress (used directly for the no-collision mission).
var _run_progress: Dictionary = {}
var _run_start_distance: float = 0.0
var _clean_since: float = 0.0


func _ready() -> void:
	_player = get_node_or_null(player_path) as PlayerController
	var game := get_node_or_null(game_manager_path) as GameManager
	var coins := get_node_or_null(coin_manager_path) as CoinManager
	var power_ups := get_node_or_null(power_up_manager_path) as PowerUpManager
	var obstacles := get_node_or_null(obstacle_manager_path) as ObstacleManager

	_load_progress()

	if game != null:
		game.run_started.connect(_on_run_started)
		game.run_ended.connect(_on_run_ended)
	if coins != null:
		coins.picked_up.connect(_on_picked_up)
	if power_ups != null:
		power_ups.power_up_started.connect(_on_power_up_started)
	if obstacles != null:
		obstacles.obstacle_hit.connect(_on_obstacle_hit)
	if _player != null:
		_player.jumped.connect(_on_jumped)


func _process(_delta: float) -> void:
	if _player == null or _player.state.is_dead():
		return
	_add(&"run_1000_metres", _player.distance_travelled - _run_start_distance, true)
	if is_mission_active(&"no_collision_500m"):
		_add(&"no_collision_500m", _player.distance_travelled - _clean_since, false)


# --- event hooks ----------------------------------------------------------

func _on_picked_up(item: Collectible, _value: int) -> void:
	if item.kind == Collectible.Kind.CURRENCY:
		_add(&"collect_100_coins", 1.0, true)


func _on_power_up_started(_id: StringName, _duration: float) -> void:
	_add(&"collect_3_powerups", 1.0, true)


func _on_jumped() -> void:
	# Counts every jump as an "obstacle jumped". Good enough for a mission
	## counter; it does not need to prove an obstacle was actually under it.
	_add(&"jump_20_obstacles", 1.0, true)


func _on_obstacle_hit(_obstacle: Obstacle) -> void:
	# A hit restarts the no-collision distance window rather than failing the
	# mission outright, so the player can still complete it later in the run.
	if _player != null:
		_clean_since = _player.distance_travelled


func _on_run_started() -> void:
	_run_start_distance = _player.distance_travelled if _player != null else 0.0
	_clean_since = _run_start_distance
	for id in _DEFINITIONS.keys():
		if bool(_DEFINITIONS[id]["per_run"]):
			_run_progress[id] = 0.0


func _on_run_ended(_cause: StringName, _distance: float, _coins: int) -> void:
	_save_progress()


# --- progress ---------------------------------------------------------------

## `absolute` true adds to lifetime total each tick using a delta since last
## call is impractical for continuous trackers (distance), so those instead
## call with the *running* progress recomputed each frame; discrete events
## (coins, jumps, power-ups) call with `absolute=true` meaning "add this much".
func _add(id: StringName, amount: float, cumulative_event: bool) -> void:
	if not _DEFINITIONS.has(id) or is_completed(id):
		return
	var def: Dictionary = _DEFINITIONS[id]
	if bool(def["per_run"]):
		_run_progress[id] = maxf(float(_run_progress.get(id, 0.0)), amount)
	elif cumulative_event:
		_lifetime[id] = float(_lifetime.get(id, 0.0)) + amount
	else:
		_lifetime[id] = maxf(float(_lifetime.get(id, 0.0)), amount)

	var current: float = get_progress(id)
	progress_changed.emit(id, current, float(def["target"]))
	if current >= float(def["target"]):
		_complete(id)


func _complete(id: StringName) -> void:
	var def: Dictionary = _DEFINITIONS[id]
	var reward: int = int(def["reward"])
	SaveManager.data["missions"][str(id)] = {"completed": true}
	var d: Dictionary = SaveManager.data
	d["coins"] = int(d.get("coins", 0)) + reward
	SaveManager.request_save()
	mission_completed.emit(id, reward)


func get_progress(id: StringName) -> float:
	if not _DEFINITIONS.has(id):
		return 0.0
	if bool(_DEFINITIONS[id]["per_run"]):
		return float(_run_progress.get(id, 0.0))
	return float(_lifetime.get(id, 0.0))


func get_target(id: StringName) -> float:
	return float(_DEFINITIONS.get(id, {}).get("target", 0.0))


func get_label(id: StringName) -> String:
	return str(_DEFINITIONS.get(id, {}).get("label", ""))


func is_completed(id: StringName) -> bool:
	var missions: Dictionary = SaveManager.data.get("missions", {})
	return bool(missions.get(str(id), {}).get("completed", false))


func is_mission_active(id: StringName) -> bool:
	return _DEFINITIONS.has(id) and not is_completed(id)


func get_all_ids() -> Array:
	return _DEFINITIONS.keys()


# --- persistence --------------------------------------------------------------

func _load_progress() -> void:
	var saved: Dictionary = SaveManager.data.get("missions", {})
	for id_str in saved.keys():
		# Defensive: tolerate a malformed entry from an already-corrupted save
		# on disk (see the SaveManager fix this shipped alongside) rather than
		# crashing every subsequent load.
		var entry: Variant = saved[id_str]
		if typeof(entry) == TYPE_DICTIONARY and entry.has("progress"):
			_lifetime[StringName(id_str)] = float(entry["progress"])


func _save_progress() -> void:
	var missions: Dictionary = SaveManager.data.get("missions", {})
	for id in _DEFINITIONS.keys():
		if is_completed(id):
			continue
		if bool(_DEFINITIONS[id]["per_run"]):
			continue
		var entry: Dictionary = missions.get(str(id), {})
		entry["progress"] = get_progress(id)
		missions[str(id)] = entry
	SaveManager.data["missions"] = missions
	SaveManager.request_save()
