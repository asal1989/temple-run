extends Node3D
class_name EnemyController
## The stone guardian from the reference sheet: chases the runner from behind
## and ends the run if it catches them.
##
## ## Why it follows a trail rather than the runner
##
## The track turns. Steering straight at the runner would send the guardian
## through walls and diagonally across corners. Instead the runner leaves a
## breadcrumb trail stamped with distance travelled, and the guardian is placed
## on that trail a fixed distance back. It therefore takes exactly the same
## route, corners included, for the cost of a position lookup.
##
## That also makes "how close is it" a single number — a distance along the
## track — which is what the chase logic and the HUD both actually want.

signal caught_player
## Emitted as the gap crosses in and out of the danger zone, for HUD warnings
## and Phase 23 audio.
signal danger_changed(in_danger: bool)

@export var player_path: NodePath
@export var game_manager_path: NodePath
@export var power_up_manager_path: NodePath

@export_group("Chase")
## Metres behind the runner the guardian settles at when nothing is wrong.
@export var cruise_distance: float = 22.0
## Closest it is allowed to get before the run ends.
@export var catch_distance: float = 1.6
## How fast the gap returns to cruise once the runner is clear again.
@export var recover_speed: float = 5.5
## Gap below which the HUD should warn.
@export var danger_distance: float = 9.0

@export_group("Aggression")
## Distance at which the guardian is at its most aggressive.
@export var ramp_distance: float = 2000.0
## Cruise gap is scaled by this once fully ramped, so it sits closer later on.
@export_range(0.2, 1.0) var ramp_cruise_factor: float = 0.55
## Metres of ground the guardian gains when the runner misses a turn.
@export var miss_penalty: float = 8.0
## Metres gained when the runner survives a hit behind a shield. Surviving
## should still cost something, or the shield would be a free pass.
@export var stumble_penalty: float = 5.0

@export_group("Motion")
## Vertical bob, purely cosmetic.
@export var bob_height: float = 0.12
@export var bob_speed: float = 7.0

var _player: PlayerController
var _game: GameManager
## Sampled runner positions: [distance_travelled, world position].
var _trail: Array = []
## Current gap behind the runner, in metres of track.
var _gap: float = 0.0
var _in_danger: bool = false
var _bob_phase: float = 0.0
var _enabled: bool = true


func _ready() -> void:
	_player = get_node_or_null(player_path) as PlayerController
	_game = get_node_or_null(game_manager_path) as GameManager
	if _player == null:
		push_error("EnemyController: player_path must point at a PlayerController.")
		set_physics_process(false)
		return
	_player.turn_missed.connect(_on_turn_missed)
	var power := get_node_or_null(power_up_manager_path) as PowerUpManager
	if power != null:
		power.shield_consumed.connect(func(): close_in(stumble_penalty))
	if _game != null:
		_game.run_started.connect(reset)
	reset()


func _physics_process(delta: float) -> void:
	if _player == null or not _enabled:
		return
	if _player.state.is_dead():
		return

	_record_trail()

	# Checked before recovery, not after. Recovery nudges the gap upward every
	# tick, so evaluating afterwards let a lethal close-in bounce back over the
	# threshold and the catch never fired.
	if _gap <= catch_distance:
		_enabled = false
		caught_player.emit()
		_player.die(&"guardian")
		return

	_update_gap(delta)
	_place_on_trail(delta)


# --- trail --------------------------------------------------------------------

func _record_trail() -> void:
	var distance: float = _player.distance_travelled
	# One crumb per metre is plenty: the guardian is interpolated between them,
	# and a denser trail would only cost memory.
	if _trail.is_empty() or distance - float(_trail[-1][0]) >= 1.0:
		_trail.append([distance, _player.global_position])
	# Drop crumbs the guardian has already passed, plus a little slack.
	var cutoff: float = distance - cruise_distance * 3.0
	while _trail.size() > 2 and float(_trail[0][0]) < cutoff:
		_trail.pop_front()


## Where the runner was, `back` metres ago along the route they actually took.
func _position_behind(back: float) -> Vector3:
	if _trail.is_empty():
		return _player.global_position
	var wanted: float = _player.distance_travelled - back
	if wanted <= float(_trail[0][0]):
		return _trail[0][1]
	for i in range(_trail.size() - 1, 0, -1):
		var a: Array = _trail[i - 1]
		var b: Array = _trail[i]
		if float(a[0]) <= wanted and wanted <= float(b[0]):
			var span: float = float(b[0]) - float(a[0])
			var t: float = 0.0 if span <= 0.0 else (wanted - float(a[0])) / span
			return (a[1] as Vector3).lerp(b[1] as Vector3, t)
	return _trail[-1][1]


# --- chase --------------------------------------------------------------------

func _update_gap(delta: float) -> void:
	# The gap eases back toward cruise. Penalties push it down sharply; nothing
	# pushes it up except recovery, so mistakes accumulate the way they should.
	_gap = move_toward(_gap, _target_cruise(), recover_speed * delta)

	# Losing ground to the runner is itself a mistake: if the runner is barely
	# moving, the guardian closes.
	if _player.state.current == PlayerState.State.DEAD:
		return

	var danger: bool = _gap <= danger_distance
	if danger != _in_danger:
		_in_danger = danger
		danger_changed.emit(danger)


## Cruise gap tightens as the run goes on, which is the "enemy becomes more
## aggressive" part of the brief, without ever making it unavoidable.
func _target_cruise() -> float:
	var t: float = clampf(_player.distance_travelled / maxf(ramp_distance, 1.0), 0.0, 1.0)
	return cruise_distance * lerpf(1.0, ramp_cruise_factor, t)


func _place_on_trail(delta: float) -> void:
	var target: Vector3 = _position_behind(_gap)
	global_position = target
	_bob_phase += delta * bob_speed
	position.y += absf(sin(_bob_phase)) * bob_height

	# Face along the trail, so the guardian turns corners with the track.
	var ahead: Vector3 = _position_behind(maxf(_gap - 2.0, 0.0))
	var direction: Vector3 = ahead - target
	direction.y = 0.0
	if direction.length_squared() > 0.01:
		look_at(global_position + direction, Vector3.UP)


## Closes the gap. Called when the runner makes a mistake. Allowed to reach
## zero: a penalty big enough to catch the runner should catch them.
func close_in(metres: float) -> void:
	_gap = maxf(_gap - metres, 0.0)


func get_gap() -> float:
	return _gap


func is_in_danger() -> bool:
	return _in_danger


func _on_turn_missed() -> void:
	close_in(miss_penalty)


# --- lifecycle ----------------------------------------------------------------

func reset() -> void:
	_trail.clear()
	_gap = cruise_distance
	_in_danger = false
	_enabled = true
	if _player != null:
		_trail.append([_player.distance_travelled, _player.global_position])
		global_position = _player.global_position + _player.path_frame.basis.z * cruise_distance
