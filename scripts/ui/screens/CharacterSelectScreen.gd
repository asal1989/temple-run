extends Control
## SELECT CHARACTER: arrow through the roster, see stats, unlock with coins,
## select if owned.

@onready var _ui: UIManager = get_node("/root/Main/UIManager")
@onready var _name_label: Label = $Panel/Name
@onready var _stats_label: Label = $Panel/Stats
@onready var _action_button: Button = $Panel/Action

var _cm: CharacterManager
var _index: int = 0


func _ready() -> void:
	_cm = get_node("/root/Main/CharacterManager")
	$Panel/Back.pressed.connect(func(): _ui.pop())
	$Panel/Left.pressed.connect(func(): _step(-1))
	$Panel/Right.pressed.connect(func(): _step(1))
	_action_button.pressed.connect(_on_action_pressed)


func on_shown() -> void:
	var roster: Array = _cm.get_roster()
	var selected_id: StringName = _cm.get_selected_id()
	for i in roster.size():
		if roster[i] != null and roster[i].id == selected_id:
			_index = i
			break
	_refresh()


func _step(delta: int) -> void:
	var count: int = _cm.get_roster().size()
	if count == 0:
		return
	_index = posmod(_index + delta, count)
	_refresh()


func _refresh() -> void:
	var data: CharacterData = _cm.get_roster()[_index]
	if data == null:
		return
	_name_label.text = data.display_name.to_upper()
	_stats_label.text = "Speed x%.2f   Jump x%.2f   Coin Bonus x%.2f" % [
		data.speed_multiplier, data.jump_multiplier, data.coin_bonus_multiplier]
	var unlocked: bool = _cm.is_unlocked(data.id)
	var selected: bool = _cm.get_selected_id() == data.id
	if selected:
		_action_button.text = "SELECTED"
		_action_button.disabled = true
	elif unlocked:
		_action_button.text = "SELECT"
		_action_button.disabled = false
	else:
		_action_button.text = "UNLOCK (%d coins)" % data.unlock_cost
		_action_button.disabled = int(SaveManager.data.get("coins", 0)) < data.unlock_cost


func _on_action_pressed() -> void:
	var data: CharacterData = _cm.get_roster()[_index]
	if data == null:
		return
	if _cm.is_unlocked(data.id):
		_cm.select(data.id)
	else:
		_cm.unlock(data.id)
	_refresh()
