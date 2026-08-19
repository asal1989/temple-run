extends Area3D
class_name Collectible
## Anything the runner picks up: currency from the reference sheet, and the
## power-up pickups added in Phase 7.
##
## Areas rather than bodies, so collecting never nudges the runner off their
## lane. The spin and bob live on a child node so the collision shape stays
## still - a rotating hitbox would make identical pickups feel inconsistent.

enum Kind {
	CURRENCY,  ## Coins, gems and treasure. Adds to the run total.
	POWERUP,   ## Starts a timed effect. `power_up_id` says which.
}

signal collected(collectible: Collectible)

@export var collectible_id: StringName = &"coin"
@export var kind: Kind = Kind.CURRENCY
## Currency added when picked up. Ignored by power-ups.
@export var value: int = 1
## Which effect to start, for `Kind.POWERUP`. Matches PowerUpManager ids.
@export var power_up_id: StringName = &""

@export_group("Motion")
@export var spin_speed: float = 2.6
@export var bob_height: float = 0.12
@export var bob_speed: float = 2.2

@onready var _visual: Node3D = $Visual

## Set while the magnet is dragging this toward the runner.
var _attracted: bool = false
var _base_position: Vector3 = Vector3.ZERO
var _phase: float = 0.0


func _ready() -> void:
	collision_layer = GameConfig.MASK_COLLECTIBLE
	collision_mask = GameConfig.MASK_PLAYER
	monitorable = true
	body_entered.connect(_on_body_entered)
	# Desynchronise the bob so a row of coins does not pulse in lockstep.
	_phase = randf() * TAU


func _process(delta: float) -> void:
	if not visible:
		return
	_phase += delta
	_visual.rotate_y(spin_speed * delta)
	_visual.position.y = sin(_phase * bob_speed) * bob_height


func _on_body_entered(body: Node3D) -> void:
	if body is PlayerController:
		collected.emit(self)


## Drags the pickup toward the runner. Called by CoinManager while the magnet
## power-up is active; the pickup itself stays ignorant of why.
func attract_toward(target: Vector3, delta: float, speed: float) -> void:
	_attracted = true
	global_position = global_position.move_toward(target, speed * delta)


func is_attracted() -> bool:
	return _attracted


func activate(at: Transform3D) -> void:
	global_transform = at
	_base_position = at.origin
	_attracted = false
	visible = true
	set_deferred(&"monitoring", true)


func deactivate() -> void:
	visible = false
	_attracted = false
	set_deferred(&"monitoring", false)
