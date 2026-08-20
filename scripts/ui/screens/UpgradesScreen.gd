extends Control
## One row per upgrade track: label, level, cost, buy button. Rows are built
## once from UpgradeManager.get_track_ids() rather than five hand-placed rows,
## so a sixth upgrade track needs no scene edit.

@onready var _ui: UIManager = get_node("/root/Main/UIManager")
@onready var _rows: VBoxContainer = $Panel/Rows
@onready var _coins_label: Label = $Panel/Coins

const _ICONS := {
	&"speed": "res://assets/ui/icons/speed.png",
	&"coin_magnet": "res://assets/ui/icons/magnet.png",
	&"shield_duration": "res://assets/ui/icons/shield.png",
	&"jump_power": "res://assets/ui/icons/jump_power.png",
	&"score_multiplier": "res://assets/ui/icons/score_multiplier.png",
}

var _um: UpgradeManager
var _row_nodes: Dictionary = {}


func _ready() -> void:
	_um = get_node("/root/Main/UpgradeManager")
	$Panel/Back.pressed.connect(func(): _ui.pop())
	for id in _um.get_track_ids():
		_build_row(id)


func on_shown() -> void:
	_refresh()


func _build_row(id: StringName) -> void:
	var row := HBoxContainer.new()
	if _ICONS.has(id):
		var icon := TextureRect.new()
		icon.texture = load(_ICONS[id])
		icon.custom_minimum_size = Vector2(28, 28)
		icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		row.add_child(icon)
	var label := Label.new()
	label.custom_minimum_size = Vector2(220, 0)
	var level_label := Label.new()
	level_label.custom_minimum_size = Vector2(70, 0)
	var button := Button.new()
	button.custom_minimum_size = Vector2(160, 0)
	button.pressed.connect(func(): _um.buy(id); _refresh())
	row.add_child(label)
	row.add_child(level_label)
	row.add_child(button)
	_rows.add_child(row)
	_row_nodes[id] = {"label": label, "level": level_label, "button": button}


func _refresh() -> void:
	_coins_label.text = "%d" % int(SaveManager.data.get("coins", 0))
	for id in _row_nodes.keys():
		var nodes: Dictionary = _row_nodes[id]
		(nodes["label"] as Label).text = _um.get_label(id)
		(nodes["level"] as Label).text = "Lv %d/%d" % [_um.get_level(id), UpgradeManager.MAX_LEVEL]
		var button: Button = nodes["button"]
		if _um.is_maxed(id):
			button.text = "MAX"
			button.disabled = true
		else:
			var cost: int = _um.get_cost(id)
			button.text = "%d coins" % cost
			button.disabled = int(SaveManager.data.get("coins", 0)) < cost
