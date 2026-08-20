extends Control
## One row per mission, built from MissionManager.get_all_ids() the same way
## UpgradesScreen builds its rows: data-driven, no per-mission scene edits.

@onready var _ui: UIManager = get_node("/root/Main/UIManager")
@onready var _rows: VBoxContainer = $Panel/Rows

var _mm: MissionManager
var _row_nodes: Dictionary = {}


func _ready() -> void:
	_mm = get_node("/root/Main/MissionManager")
	$Panel/Back.pressed.connect(func(): _ui.pop())
	for id in _mm.get_all_ids():
		_build_row(id)


func on_shown() -> void:
	_refresh()


func _build_row(id: StringName) -> void:
	var row := HBoxContainer.new()
	var label := Label.new()
	label.custom_minimum_size = Vector2(320, 0)
	var progress := ProgressBar.new()
	progress.custom_minimum_size = Vector2(160, 0)
	progress.show_percentage = false
	var status := Label.new()
	status.custom_minimum_size = Vector2(90, 0)
	row.add_child(label)
	row.add_child(progress)
	row.add_child(status)
	_rows.add_child(row)
	_row_nodes[id] = {"label": label, "progress": progress, "status": status}


func _refresh() -> void:
	for id in _row_nodes.keys():
		var nodes: Dictionary = _row_nodes[id]
		(nodes["label"] as Label).text = _mm.get_label(id)
		var progress: ProgressBar = nodes["progress"]
		progress.max_value = _mm.get_target(id)
		progress.value = _mm.get_progress(id)
		(nodes["status"] as Label).text = "DONE" if _mm.is_completed(id) else \
			"%d/%d" % [int(_mm.get_progress(id)), int(_mm.get_target(id))]
