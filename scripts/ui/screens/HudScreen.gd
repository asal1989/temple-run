extends Control
## The in-run HUD: score, coins, distance, multiplier, active power-up, pause.
## Also owns the run/death transition, since it is the screen watching the run.

@onready var _ui: UIManager = get_node("/root/Main/UIManager")
@onready var _score_label: Label = $Top/Score
@onready var _coins_label: Label = $Top/Coins
@onready var _distance_label: Label = $Top/Distance
@onready var _multiplier_label: Label = $Top/Multiplier
@onready var _powerup_label: Label = $PowerUp
@onready var _guardian_bar: ProgressBar = $GuardianBar

var _game: GameManager
var _score: ScoreManager
var _power_ups: PowerUpManager
var _enemy: EnemyController


func _ready() -> void:
	_game = get_node("/root/Main/GameManager") if has_node("/root/Main/GameManager") else _ui.game
	_score = _ui.score
	_power_ups = get_node_or_null("/root/Main/PowerUpManager")
	_enemy = get_node_or_null("/root/Main/StoneGuardian")
	$Pause.pressed.connect(func(): get_tree().paused = true; _ui.push(&"Pause"))
	if _ui.game != null:
		_ui.game.run_ended.connect(_on_run_ended)
	if _score != null:
		_score.score_changed.connect(func(s): _score_label.text = "Score %d" % s)


func on_shown() -> void:
	get_tree().paused = false


func _process(_delta: float) -> void:
	if not visible or _ui.game == null:
		return
	_coins_label.text = "%d" % _ui.game.coins_this_run
	if _ui.game._player != null:
		_distance_label.text = "%.0f m" % _ui.game._player.distance_travelled
	if _power_ups != null:
		var ids: Array = _power_ups.get_active_ids()
		_powerup_label.visible = not ids.is_empty()
		if not ids.is_empty():
			var id: StringName = ids[0]
			var left: float = _power_ups.time_left(id)
			_powerup_label.text = "%s %s" % [str(id).capitalize(),
				"" if is_inf(left) else "%.0fs" % left]
		_multiplier_label.text = "x%.0f" % _power_ups.get_score_multiplier() \
			if _power_ups.get_score_multiplier() > 1.0 else ""
	if _enemy != null:
		_guardian_bar.visible = true
		_guardian_bar.value = clampf(1.0 - _enemy.get_gap() / maxf(_enemy.cruise_distance, 1.0), 0.0, 1.0)
		_guardian_bar.modulate = Color(1, 0.3, 0.3) if _enemy.is_in_danger() else Color(1, 1, 1)


func _on_run_ended(cause: StringName, distance: float, coins: int) -> void:
	if _ui.has_screen(&"GameOver"):
		var over: Control = get_node("/root/Main/UIManager/GameOver")
		if over.has_method("show_results"):
			over.show_results(cause, distance, coins, _score.score if _score != null else 0)
	_ui.push(&"GameOver")
