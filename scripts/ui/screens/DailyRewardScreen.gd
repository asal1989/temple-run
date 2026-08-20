extends Control
## The seven-day grid and a claim button, backed by DailyRewardManager.

@onready var _ui: UIManager = get_node("/root/Main/UIManager")
@onready var _day_labels: Array = []
@onready var _claim_button: Button = $Panel/Claim

var _dm: DailyRewardManager


func _ready() -> void:
	_dm = get_node("/root/Main/DailyRewardManager")
	$Panel/Back.pressed.connect(func(): _ui.pop())
	_claim_button.pressed.connect(_on_claim_pressed)
	for i in 7:
		_day_labels.append($Panel/Days.get_child(i))


func on_shown() -> void:
	_refresh()


func _refresh() -> void:
	var streak: int = int(SaveManager.data["daily_reward"].get("streak", 0))
	var next_day: int = _dm.get_next_day()
	for i in 7:
		var day: int = i + 1
		var label: Label = _day_labels[i]
		var reward: Dictionary = _dm.get_reward_for_day(day)
		var reward_text: String = _describe(reward)
		if day <= streak:
			label.text = "Day %d\n%s\n(claimed)" % [day, reward_text]
			label.modulate = Color(0.6, 0.6, 0.6)
		elif day == next_day:
			label.text = "Day %d\n%s\n(today)" % [day, reward_text]
			label.modulate = Color(1, 0.9, 0.4)
		else:
			label.text = "Day %d\n%s" % [day, reward_text]
			label.modulate = Color(1, 1, 1)
	_claim_button.disabled = not _dm.can_claim()
	_claim_button.text = "CLAIM DAY %d" % next_day if _dm.can_claim() else "COME BACK TOMORROW"


func _describe(reward: Dictionary) -> String:
	match str(reward.get("kind", "")):
		"coins": return "%d coins" % int(reward.get("amount", 0))
		"gems": return "%d gems" % int(reward.get("amount", 0))
		"powerup": return str(reward.get("id", "")).capitalize()
	return ""


func _on_claim_pressed() -> void:
	_dm.claim()
	_refresh()
