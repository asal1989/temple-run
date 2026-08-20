extends Node3D
class_name FoxAnimator
## Drives the fox model's own animations from how close it is to the runner -
## the chase reads as changing intensity, not just a static run cycle.
##
## Kept separate from EnemyController (which owns the chase math and knows
## nothing about meshes) the same way CharacterVisual is kept separate from
## PlayerController: swapping the guardian's model later means editing this
## node, not the chase logic.

@export var enemy_path: NodePath = ^".."
@export var gallop_clip: String = "Gallop"
@export var idle_clip: String = "Idle_2"
## Above this gap, the fox eases back to a lope rather than a flat-out gallop.
@export var relaxed_gap: float = 16.0

var _enemy: EnemyController
var _anim: AnimationPlayer
var _current: String = ""


func _ready() -> void:
	_enemy = get_node_or_null(enemy_path) as EnemyController
	for child in find_children("*", "AnimationPlayer", true, false):
		_anim = child
		break
	if _anim == null:
		push_error("FoxAnimator: no AnimationPlayer found under the fox model.")
		return
	# glTF carries no loop flag; both clips need to hold rather than freeze on
	# their last frame after playing once.
	for clip in [gallop_clip, idle_clip]:
		if _anim.has_animation(clip):
			_anim.get_animation(clip).loop_mode = Animation.LOOP_LINEAR
	_play(gallop_clip)


func _process(_delta: float) -> void:
	if _enemy == null or _anim == null:
		return
	var gap: float = _enemy.get_gap()
	if gap > relaxed_gap + 4.0:
		_play(idle_clip)
	elif gap < relaxed_gap:
		_play(gallop_clip)
	# Faster stride the closer it gets, capped so it never looks like a
	# different animal.
	if _current == gallop_clip:
		_anim.speed_scale = clampf(1.0 + (relaxed_gap - gap) / relaxed_gap, 0.85, 1.8)


func _play(clip: String) -> void:
	if clip == _current or not _anim.has_animation(clip):
		return
	_current = clip
	_anim.play(clip, 0.25)
