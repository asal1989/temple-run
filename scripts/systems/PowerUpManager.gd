extends Node
class_name PowerUpManager
## Runs the timed effects from the reference sheet.
##
## One place owns every effect: what it does on start, what it does on expiry,
## and how long it lasts. Systems it touches — the player, the coin magnet —
## expose a plain setter and stay ignorant of power-ups entirely, so nothing
## has to be undone in two places when an effect ends.
##
## Effects are *not* stacked. Picking up an effect that is already running
## refreshes its timer instead, which is both what players expect and what
## keeps the HUD honest.

signal power_up_started(id: StringName, duration: float)
signal power_up_ended(id: StringName)
## Emitted when the shield absorbs a hit, so the HUD and Phase 23 audio can react.
signal shield_consumed

const SHIELD := &"shield"
const MAGNET := &"coin_magnet"
const SPEED := &"speed_boost"
const DOUBLE := &"double_score"
const INVINCIBLE := &"invincibility"
const SUPER_JUMP := &"super_jump"
const FLYING := &"flying_boost"
const TREASURE := &"treasure_multiplier"

@export var player_path: NodePath
@export var coin_manager_path: NodePath

@export_group("Durations")
@export var magnet_duration: float = 8.0
@export var speed_duration: float = 6.0
@export var double_duration: float = 10.0
@export var invincible_duration: float = 6.0
@export var super_jump_duration: float = 8.0
@export var flying_duration: float = 5.0
@export var treasure_duration: float = 10.0
## The shield has no timer: it waits until it is spent.
@export var shield_duration: float = 0.0

@export_group("Strengths")
@export var speed_multiplier: float = 1.5
@export var super_jump_multiplier: float = 1.6
@export var double_score_multiplier: float = 2.0
@export var treasure_multiplier_value: float = 2.0
## Height above the track the flying boost holds the runner at.
@export var fly_height: float = 4.0

var _player: PlayerController
var _coins: CoinManager
## id -> seconds remaining. A shield sits at INF until spent.
var _active: Dictionary = {}
## Values captured when an effect started, restored when it ends.
var _base_speed: float = 0.0
var _base_jump: float = 0.0


func _ready() -> void:
	_player = get_node_or_null(player_path) as PlayerController
	_coins = get_node_or_null(coin_manager_path) as CoinManager
	if _player == null:
		push_error("PowerUpManager: player_path must point at a PlayerController.")
		return
	_base_speed = _player.forward_speed
	_base_jump = _player.jump_height


func _process(delta: float) -> void:
	if _active.is_empty():
		return
	for id in _active.keys():
		var left: float = _active[id]
		if is_inf(left):
			continue
		left -= delta
		if left <= 0.0:
			_stop(id)
		else:
			_active[id] = left


# --- public API ---------------------------------------------------------------

func activate(id: StringName) -> void:
	if _player == null:
		return
	var duration: float = _duration_for(id)
	var refreshing: bool = _active.has(id)
	_active[id] = INF if duration <= 0.0 else duration
	if not refreshing:
		_apply(id, true)
	power_up_started.emit(id, duration)


func is_active(id: StringName) -> bool:
	return _active.has(id)


func time_left(id: StringName) -> float:
	return float(_active.get(id, 0.0))


func get_active_ids() -> Array:
	return _active.keys()


## Multiplier the score should use. Phase 9 reads this.
func get_score_multiplier() -> float:
	var m: float = 1.0
	if is_active(DOUBLE):
		m *= double_score_multiplier
	if is_active(TREASURE):
		m *= treasure_multiplier_value
	return m


## Multiplier applied to currency picked up. The treasure multiplier from the
## reference sheet reads as "pickups are worth more", so it lands here rather
## than on the score.
func get_currency_multiplier() -> float:
	return treasure_multiplier_value if is_active(TREASURE) else 1.0


## Asked by the player before a hit is allowed to kill. Invincibility ignores
## the hit outright; a shield is spent to absorb one.
func absorb_hit() -> bool:
	if is_active(INVINCIBLE) or is_active(FLYING):
		return true
	if is_active(SHIELD):
		_stop(SHIELD)
		shield_consumed.emit()
		return true
	return false


func reset() -> void:
	for id in _active.keys():
		_apply(id, false)
		# Announce the end as well as undoing it. Clearing silently would leave
		# the HUD showing effects that are no longer running.
		power_up_ended.emit(id)
	_active.clear()
	if _player != null:
		_player.forward_speed = _base_speed
		_player.jump_height = _base_jump


# --- internals ----------------------------------------------------------------

func _duration_for(id: StringName) -> float:
	match id:
		MAGNET: return magnet_duration
		SPEED: return speed_duration
		DOUBLE: return double_duration
		INVINCIBLE: return invincible_duration
		SUPER_JUMP: return super_jump_duration
		FLYING: return flying_duration
		TREASURE: return treasure_duration
		SHIELD: return shield_duration
	return 5.0


func _stop(id: StringName) -> void:
	if not _active.has(id):
		return
	_active.erase(id)
	_apply(id, false)
	power_up_ended.emit(id)


## Every effect is switched on and off here, so an effect can never leak a
## changed value into the rest of the run.
func _apply(id: StringName, on: bool) -> void:
	match id:
		MAGNET:
			if _coins != null:
				_coins.set_magnet_active(on)
		SPEED:
			_player.forward_speed = _base_speed * speed_multiplier if on else _base_speed
		SUPER_JUMP:
			_player.jump_height = _base_jump * super_jump_multiplier if on else _base_jump
		FLYING:
			_player.set_flying(on, fly_height)
		_:
			# Shield, invincibility and the score multipliers are pure state,
			# read by absorb_hit() and get_score_multiplier().
			pass
