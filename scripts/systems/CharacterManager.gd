extends Node
class_name CharacterManager
## Owns which characters exist, which are unlocked, and which is selected.
##
## Character *data* (stats, cost, model) lives in Resources under
## `data/characters/`, not hard-coded here, so a fourth or fifth character is
## a new .tres file rather than a code change. This manager only tracks
## unlock/select state against SaveManager and hands PlayerController the
## selected character's stat multipliers.

signal character_unlocked(id: StringName)
signal character_selected(id: StringName)

@export var player_path: NodePath
@export var score_manager_path: NodePath
## All characters this build knows about, in reference-sheet order.
@export var roster: Array[CharacterData] = []

var _player: PlayerController
var _score: ScoreManager
var _base_jump: float = 0.0


func _ready() -> void:
	_player = get_node_or_null(player_path) as PlayerController
	_score = get_node_or_null(score_manager_path) as ScoreManager
	if _player != null:
		_base_jump = _player.jump_height
	_apply_selected()


func get_roster() -> Array[CharacterData]:
	return roster


func find(id: StringName) -> CharacterData:
	for c in roster:
		if c != null and c.id == id:
			return c
	return null


func is_unlocked(id: StringName) -> bool:
	var unlocked: Array = SaveManager.data["characters"].get("unlocked", [])
	return str(id) in unlocked


func get_selected_id() -> StringName:
	return StringName(str(SaveManager.data["characters"].get("selected", "explorer")))


## Spends coins to unlock a character, if affordable and not already owned.
## Returns true on success.
func unlock(id: StringName) -> bool:
	if is_unlocked(id):
		return true
	var data := find(id)
	if data == null:
		return false
	var coins: int = int(SaveManager.data.get("coins", 0))
	if coins < data.unlock_cost:
		return false
	SaveManager.data["coins"] = coins - data.unlock_cost
	var chars: Dictionary = SaveManager.data["characters"]
	var unlocked: Array = chars.get("unlocked", [])
	unlocked.append(str(id))
	chars["unlocked"] = unlocked
	SaveManager.data["characters"] = chars
	SaveManager.request_save()
	character_unlocked.emit(id)
	return true


## Selects an already-unlocked character. Silently refuses a locked one rather
## than unlocking it as a side effect - selection and purchase are different
## actions in the UI and should stay that way here too.
func select(id: StringName) -> bool:
	if not is_unlocked(id):
		return false
	var chars: Dictionary = SaveManager.data["characters"]
	chars["selected"] = str(id)
	SaveManager.data["characters"] = chars
	SaveManager.request_save()
	_apply_selected()
	character_selected.emit(id)
	return true


## Applies the selected character's stat multipliers to the live player. Base
## values are captured once at startup so re-applying (e.g. after an upgrade
## changes the base) never compounds.
func _apply_selected() -> void:
	if _player == null:
		return
	var data := find(get_selected_id())
	if data == null:
		return
	# Jump height has no other writer, so it is safe to set directly. Speed is
	# contested with the difficulty ramp, so it goes through ScoreManager's
	# multiplier instead of being written here - see the note on that field.
	_player.jump_height = _base_jump * data.jump_multiplier
	if _score != null:
		_score.character_speed_multiplier = data.speed_multiplier
	else:
		_player.forward_speed *= data.speed_multiplier
