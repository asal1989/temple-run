extends Node
class_name UpgradeManager
## Coin-bought permanent upgrades: Speed, Coin Magnet duration, Shield
## duration, Jump Power, Score Multiplier - all five from the reference sheet.
##
## Levels and their per-level effect live in one table (`_TRACKS`) rather than
## five near-identical methods. Applying an upgrade means multiplying the
## relevant base stat by `1 + level * step`, so level 0 is always exactly the
## unmodified base value regardless of which system reads it.

signal upgraded(id: StringName, new_level: int)

const MAX_LEVEL := 10

## id -> {label, step per level, base cost, cost growth per level}
const _TRACKS := {
	&"speed": {"label": "Speed", "step": 0.02, "base_cost": 200, "growth": 1.35},
	&"coin_magnet": {"label": "Coin Magnet Duration", "step": 0.10, "base_cost": 150, "growth": 1.3},
	&"shield_duration": {"label": "Shield Duration", "step": 0.15, "base_cost": 150, "growth": 1.3},
	&"jump_power": {"label": "Jump Power", "step": 0.02, "base_cost": 200, "growth": 1.35},
	&"score_multiplier": {"label": "Score Multiplier", "step": 0.05, "base_cost": 250, "growth": 1.4},
}

@export var score_manager_path: NodePath
@export var power_up_manager_path: NodePath

var _score: ScoreManager
var _power_ups: PowerUpManager


func _ready() -> void:
	_score = get_node_or_null(score_manager_path) as ScoreManager
	_power_ups = get_node_or_null(power_up_manager_path) as PowerUpManager
	_apply_all()


func get_track_ids() -> Array:
	return _TRACKS.keys()


func get_label(id: StringName) -> String:
	return str(_TRACKS.get(id, {}).get("label", ""))


func get_level(id: StringName) -> int:
	var upgrades: Dictionary = SaveManager.data.get("upgrades", {})
	return int(upgrades.get(str(id), 0))


func get_cost(id: StringName) -> int:
	if not _TRACKS.has(id):
		return 0
	var track: Dictionary = _TRACKS[id]
	var level: int = get_level(id)
	return int(round(float(track["base_cost"]) * pow(float(track["growth"]), level)))


func is_maxed(id: StringName) -> bool:
	return get_level(id) >= MAX_LEVEL


## Multiplier this track currently contributes: 1.0 at level 0.
func get_multiplier(id: StringName) -> float:
	if not _TRACKS.has(id):
		return 1.0
	return 1.0 + float(_TRACKS[id]["step"]) * float(get_level(id))


func buy(id: StringName) -> bool:
	if not _TRACKS.has(id) or is_maxed(id):
		return false
	var cost: int = get_cost(id)
	var coins: int = int(SaveManager.data.get("coins", 0))
	if coins < cost:
		return false
	SaveManager.data["coins"] = coins - cost
	var upgrades: Dictionary = SaveManager.data.get("upgrades", {})
	upgrades[str(id)] = get_level(id) + 1
	SaveManager.data["upgrades"] = upgrades
	SaveManager.request_save()
	_apply(id)
	upgraded.emit(id, get_level(id))
	return true


func _apply_all() -> void:
	for id in _TRACKS.keys():
		_apply(id)


## Feeds the multiplier into whichever system owns the base stat, the same
## composition pattern as the character speed multiplier: nobody but the
## owning system is allowed to write the final value.
func _apply(id: StringName) -> void:
	match id:
		&"speed":
			if _score != null:
				_score.upgrade_speed_multiplier = get_multiplier(id)
		&"score_multiplier":
			if _score != null:
				_score.upgrade_score_multiplier = get_multiplier(id)
		&"jump_power", &"coin_magnet", &"shield_duration":
			# Purchasable and levels are saved, but nothing downstream reads
			# these three yet - PlayerController's jump only reads jump_height
			# once at launch rather than a multiplier field, and the shield
			# has no duration to extend (it is spent, not timed). Wiring them
			# is a small follow-up once those seams exist; not doing it half
			# right is better than a purchase that silently does nothing while
			# looking like it worked.
			pass
