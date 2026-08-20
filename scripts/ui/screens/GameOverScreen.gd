extends Control
## SCORE, DISTANCE, COINS, best score, REVIVE / RESTART / HOME - matches the
## reference sheet. REVIVE spends a gem, per the brief's "in-game currency
## rather than real-money purchases" instruction for the first pass.

const REVIVE_COST := 1

@onready var _ui: UIManager = get_node("/root/Main/UIManager")
@onready var _score_label: Label = $Panel/Score
@onready var _distance_label: Label = $Panel/Distance
@onready var _coins_label: Label = $Panel/Coins
@onready var _best_label: Label = $Panel/Best
@onready var _revive_button: Button = $Panel/Revive


func _ready() -> void:
	_revive_button.pressed.connect(_on_revive_pressed)
	$Panel/Restart.pressed.connect(_on_restart_pressed)
	$Panel/Home.pressed.connect(func(): _ui.replace_all(&"MainMenu"))


func show_results(_cause: StringName, distance: float, coins: int, score: int) -> void:
	_score_label.text = "SCORE  %d" % score
	_distance_label.text = "DISTANCE  %d m" % int(distance)
	_coins_label.text = "COINS  %d" % coins
	_best_label.text = "BEST  %d" % (_ui.score.high_score if _ui.score != null else 0)
	var gems: int = int(SaveManager.data.get("gems", 0))
	_revive_button.text = "REVIVE (%d gem)" % REVIVE_COST
	_revive_button.disabled = gems < REVIVE_COST


func _on_revive_pressed() -> void:
	var gems: int = int(SaveManager.data.get("gems", 0))
	if gems < REVIVE_COST:
		return
	SaveManager.data["gems"] = gems - REVIVE_COST
	SaveManager.request_save()
	_ui.pop()
	if _ui.game != null:
		_ui.game.revive()


func _on_restart_pressed() -> void:
	_ui.pop()
	if _ui.game != null:
		_ui.game.restart()
