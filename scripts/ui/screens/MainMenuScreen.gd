extends Control
## The reference sheet's main menu: PLAY, CHARACTERS, UPGRADES, MISSIONS,
## SHOP, plus a settings gear and a daily-reward button.

@onready var _ui: UIManager = get_node("/root/Main/UIManager")
@onready var _coins_label: Label = $Panel/Coins
@onready var _best_label: Label = $Panel/Best


func _ready() -> void:
	$Panel/Play.pressed.connect(func(): _ui.push(&"HUD"); _ui.game.restart())
	$Panel/Characters.pressed.connect(func(): _ui.push(&"CharacterSelect"))
	$Panel/Upgrades.pressed.connect(func(): _ui.push(&"Upgrades"))
	$Panel/Missions.pressed.connect(func(): _ui.push(&"Missions"))
	$Panel/Shop.pressed.connect(func(): _ui.push(&"Shop"))
	$Panel/Settings.pressed.connect(func(): _ui.push(&"Settings"))
	$Panel/DailyReward.pressed.connect(func(): _ui.push(&"DailyReward"))


func on_shown() -> void:
	_coins_label.text = "%d" % int(SaveManager.data.get("coins", 0))
	_best_label.text = "Best: %d m" % int(SaveManager.data.get("best_distance", 0.0))
