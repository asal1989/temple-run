extends Resource
class_name CharacterData
## One character from the reference sheet: Explorer, Desert Ranger, Arctic
## Runner, Jungle Hunter. A Resource rather than a code entry so a new
## character is a new .tres file plus a model, not a script change.

@export var id: StringName = &"explorer"
@export var display_name: String = "Explorer"
@export var model_scene: PackedScene
## 0 for the starter character, unlocked from the start per the brief.
@export var unlock_cost: int = 0

@export_group("Stats")
## Multiplies the base forward_speed set elsewhere (upgrades, difficulty ramp).
@export_range(0.7, 1.5, 0.01) var speed_multiplier: float = 1.0
@export_range(0.7, 1.5, 0.01) var jump_multiplier: float = 1.0
## Extra seconds added to every shield's duration.
@export var shield_bonus_seconds: float = 0.0
## Multiplies currency value picked up while this character is selected.
@export_range(0.8, 2.0, 0.01) var coin_bonus_multiplier: float = 1.0
