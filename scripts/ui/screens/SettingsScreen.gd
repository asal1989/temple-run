extends Control
## Music/SFX volume, touch button visibility, and a reset-progress action.
## Reads and writes SaveManager.data["settings"] directly.

@onready var _ui: UIManager = get_node("/root/Main/UIManager")
@onready var _music_slider: HSlider = $Panel/MusicSlider
@onready var _sfx_slider: HSlider = $Panel/SfxSlider
@onready var _touch_toggle: CheckButton = $Panel/TouchToggle


func _ready() -> void:
	$Panel/Back.pressed.connect(func(): _ui.pop())
	$Panel/ResetProgress.pressed.connect(_on_reset_pressed)
	_music_slider.value_changed.connect(func(v): _set_setting("music_volume", v))
	_sfx_slider.value_changed.connect(func(v): _set_setting("sfx_volume", v))
	_touch_toggle.toggled.connect(func(on): _set_setting("show_touch_buttons", on))


func on_shown() -> void:
	var settings: Dictionary = SaveManager.data.get("settings", {})
	_music_slider.value = float(settings.get("music_volume", 0.8))
	_sfx_slider.value = float(settings.get("sfx_volume", 1.0))
	_touch_toggle.button_pressed = bool(settings.get("show_touch_buttons", true))


func _set_setting(key: String, value: Variant) -> void:
	var settings: Dictionary = SaveManager.data.get("settings", {})
	settings[key] = value
	SaveManager.data["settings"] = settings
	SaveManager.request_save()
	if key == "show_touch_buttons":
		var hud := get_node_or_null("/root/Main/DebugHud")
		if hud != null:
			hud.show_touch_buttons = bool(value)


func _on_reset_pressed() -> void:
	SaveManager.reset_all()
	_ui.replace_all(&"MainMenu")
