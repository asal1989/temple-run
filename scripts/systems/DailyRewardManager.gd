extends Node
class_name DailyRewardManager
## The seven-day reward cycle from the reference sheet.
##
## Uses calendar days, not "24 hours since last claim": a player who claims at
## 11pm and again at 6am the next morning has genuinely come back the next day
## and should keep their streak, which an elapsed-time check would punish. A
## gap of more than one calendar day resets the streak to day 1 rather than
## blocking the claim - the reward is for coming back, not a punishment for
## missing a day.

signal reward_claimed(day: int, reward: Dictionary)
signal streak_reset

## Day (1-indexed) -> reward. Matches the reference sheet.
const REWARDS := {
	1: {"kind": "coins", "amount": 100},
	2: {"kind": "coins", "amount": 150},
	3: {"kind": "coins", "amount": 200},
	4: {"kind": "powerup", "id": "shield"},
	5: {"kind": "coins", "amount": 300},
	6: {"kind": "powerup", "id": "coin_magnet"},
	7: {"kind": "gems", "amount": 25},
}


func _ready() -> void:
	# Streak correctness only needs checking once, on load - not something a
	# per-frame process should recompute.
	_apply_missed_day_reset()


## True once a calendar day has passed since the last claim (or nothing has
## ever been claimed).
func can_claim() -> bool:
	var last_unix: int = int(SaveManager.data["daily_reward"].get("last_claimed_unix", 0))
	if last_unix == 0:
		return true
	return _days_between(last_unix, Time.get_unix_time_from_system()) >= 1


## Day 1-7 the next claim will land on.
func get_next_day() -> int:
	var streak: int = int(SaveManager.data["daily_reward"].get("streak", 0))
	return (streak % 7) + 1


func get_reward_for_day(day: int) -> Dictionary:
	return REWARDS.get(day, {})


func claim() -> Dictionary:
	if not can_claim():
		return {}
	var day: int = get_next_day()
	var reward: Dictionary = get_reward_for_day(day)
	_grant(reward)

	var entry: Dictionary = SaveManager.data["daily_reward"]
	entry["streak"] = day
	entry["last_claimed_unix"] = Time.get_unix_time_from_system()
	SaveManager.data["daily_reward"] = entry
	SaveManager.request_save()

	reward_claimed.emit(day, reward)
	return reward


func _grant(reward: Dictionary) -> void:
	match str(reward.get("kind", "")):
		"coins":
			SaveManager.data["coins"] = int(SaveManager.data.get("coins", 0)) + int(reward.get("amount", 0))
		"gems":
			SaveManager.data["gems"] = int(SaveManager.data.get("gems", 0)) + int(reward.get("amount", 0))
		"powerup":
			# Banked as an inventory count under the settings-adjacent
			## "powerup_stock" key rather than activated immediately - a reward
			## claimed from a menu has no run in progress to apply it to.
			var stock: Dictionary = SaveManager.data.get("powerup_stock", {})
			var id: String = str(reward.get("id", ""))
			stock[id] = int(stock.get(id, 0)) + 1
			SaveManager.data["powerup_stock"] = stock


func _apply_missed_day_reset() -> void:
	var entry: Dictionary = SaveManager.data["daily_reward"]
	var last_unix: int = int(entry.get("last_claimed_unix", 0))
	if last_unix == 0:
		return
	if _days_between(last_unix, Time.get_unix_time_from_system()) > 1:
		entry["streak"] = 0
		SaveManager.data["daily_reward"] = entry
		SaveManager.request_save()
		streak_reset.emit()


## Whole calendar days between two unix timestamps, using UTC day boundaries.
## Not merely (b - a) / 86400: two timestamps 30 seconds apart either side of
## midnight are zero seconds short of a full day but are a different calendar
## day, and the reward is meant to track "did you come back today", not
## "has 24 hours elapsed".
func _days_between(a_unix: int, b_unix: int) -> int:
	var day_a: int = a_unix / 86400
	var day_b: int = b_unix / 86400
	return day_b - day_a
