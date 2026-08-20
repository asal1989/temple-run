extends Control
## Resume, Restart, Settings, Main Menu - all gameplay is paused underneath via
## the tree's pause state; this screen and its children are process_mode
## ALWAYS (inherited from UIManager) so its own buttons keep working.

@onready var _ui: UIManager = get_node("/root/Main/UIManager")


func _ready() -> void:
	$Panel/Resume.pressed.connect(_on_resume)
	$Panel/Restart.pressed.connect(func():
		get_tree().paused = false
		_ui.pop()
		if _ui.game != null:
			_ui.game.restart())
	$Panel/Settings.pressed.connect(func(): _ui.push(&"Settings"))
	$Panel/MainMenu.pressed.connect(func():
		get_tree().paused = false
		_ui.replace_all(&"MainMenu"))


func _on_resume() -> void:
	get_tree().paused = false
	_ui.pop()


func _unhandled_input(event: InputEvent) -> void:
	if visible and event.is_action_pressed(&"pause_game"):
		_on_resume()
		get_viewport().set_input_as_handled()
