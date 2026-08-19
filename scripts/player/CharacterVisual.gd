extends Node3D
class_name CharacterVisual
## Owns whatever the player currently looks like.
##
## Two backends, chosen at runtime:
##
##   1. A real skinned model (Mixamo FBX) with an AnimationPlayer, when
##      `model_scene` is assigned. This is the shipping path.
##   2. The procedural primitive rig, when it is not. This keeps the project
##      runnable and testable before the art exists, and is deleted from the
##      tree the moment a real model is supplied so it costs nothing.
##
## Everything upstream — PlayerController, PlayerState — is identical either
## way. Swapping in art is an inspector change, not a code change.

## Assign the imported character scene here (see
## `assets/characters/explorer/README.md`). Leave empty to use the primitive rig.
@export var model_scene: PackedScene

## Maps a PlayerState.State name onto a clip in the model's AnimationPlayer.
## Mixamo names clips after the animation you downloaded, so these are edited in
## the inspector to match rather than hard-coded here.
@export var animation_map: Dictionary = {
	"RUN": "Running",
	"JUMP": "Jumping",
	"FALL": "Falling",
	"SLIDE": "Sliding",
	"DEAD": "Death",
}

@export_group("Model transform")
## Mixamo characters face +Z; this game runs toward -Z, so the model is turned
## to face down the track.
@export var model_rotation_degrees: Vector3 = Vector3(0.0, 180.0, 0.0)
@export var model_scale: float = 1.0
@export var model_offset: Vector3 = Vector3.ZERO

## States that should hold a single frame of their clip rather than play it,
## given as a fraction through the clip. The Quaternius pack has no jump or
## fall animation, so both borrow the run cycle - but *cycling* it in mid-air
## looks wrong, whereas holding one split-leg frame reads as a leap. Remove an
## entry once that state has a real clip of its own.
@export var hold_pose: Dictionary = {
	"JUMP": 0.25,
	"FALL": 0.6,
}

@export_group("Playback")
## Crossfade time between clips, in seconds.
@export var blend_time: float = 0.15
## Scales run playback with actual ground speed so the feet do not skate when
## Phase 9 ramps the speed.
@export var sync_run_speed: bool = true
## Ground speed at which the run clip plays at its authored rate.
@export var reference_run_speed: float = 12.0

@export_group("Turning")
## Radians of body roll per metre-per-second of sideways speed.
@export var lean_per_speed: float = 0.028
@export var max_lean: float = 0.4
## Fraction of the roll also applied as yaw, so the runner angles into the lane
## change rather than just tipping over.
@export var yaw_ratio: float = 0.55
@export var lean_speed: float = 10.0

@export var player_path: NodePath = ^".."
@export var fallback_rig_path: NodePath = ^"CharacterRig"

var _player: PlayerController
var _rig: CharacterRig
var _model: Node3D
var _anim: AnimationPlayer
var _current_clip: String = ""
var _lean: float = 0.0
## True once a missing-clip warning has been issued, so a bad map does not
## spam the log every frame.
var _warned: Dictionary = {}


func _ready() -> void:
	_player = get_node_or_null(player_path) as PlayerController
	_rig = get_node_or_null(fallback_rig_path) as CharacterRig
	if model_scene != null:
		_use_model()
	elif _rig == null:
		push_warning("CharacterVisual: no model_scene and no fallback rig; player will be invisible.")


func _use_model() -> void:
	_model = model_scene.instantiate() as Node3D
	if _model == null:
		push_error("CharacterVisual: model_scene root is not a Node3D.")
		return
	add_child(_model)
	_model.position = model_offset
	_model.rotation_degrees = model_rotation_degrees
	_model.scale = Vector3.ONE * model_scale

	_anim = _find_animation_player(_model)
	if _anim == null:
		push_error("CharacterVisual: no AnimationPlayer found in the model scene. " +
			"Import the character with its animations, or add an AnimationLibrary to it.")

	_force_run_loop()

	# The primitive rig is scaffolding; once real art exists it is dead weight.
	if _rig != null:
		_rig.queue_free()
		_rig = null


## glTF carries no loop flag, so an imported run cycle plays once and stops.
## Only the run clip is looped: a slide, a jump and a death should each play
## through and hold their last pose.
func _force_run_loop() -> void:
	if _anim == null:
		return
	var clip: String = animation_map.get("RUN", "")
	if clip != "" and _anim.has_animation(clip):
		_anim.get_animation(clip).loop_mode = Animation.LOOP_LINEAR


func _find_animation_player(node: Node) -> AnimationPlayer:
	if node is AnimationPlayer:
		return node
	for child in node.get_children():
		var found := _find_animation_player(child)
		if found != null:
			return found
	return null


func _process(delta: float) -> void:
	if _player == null:
		return
	_update_lean(delta)
	if _anim != null:
		_update_model_animation()
	# The procedural rig drives itself from the same PlayerState, so there is
	# nothing to do for it here.


## Rolls and yaws the whole body into a lane change - the reference sheet's
## TURN LEFT / TURN RIGHT read. Applied here rather than inside either backend
## so both get it identically.
func _update_lean(delta: float) -> void:
	var wanted: float = 0.0
	if not _player.state.is_dead():
		wanted = clampf(-_player.velocity.x * lean_per_speed, -max_lean, max_lean)
	_lean = lerpf(_lean, wanted, 1.0 - exp(-lean_speed * delta))
	rotation.z = _lean
	rotation.y = _lean * yaw_ratio


func _update_model_animation() -> void:
	var key: String = _player.state.state_name()
	var clip: String = animation_map.get(key, "")
	if clip == "" or not _anim.has_animation(clip):
		if not _warned.has(key):
			_warned[key] = true
			push_warning("CharacterVisual: no animation mapped for state '%s' (clip '%s'). "
				% [key, clip] + "Set it in the inspector's animation_map.")
		return

	if clip != _current_clip:
		_current_clip = clip
		_anim.play(clip, blend_time)

	if hold_pose.has(key):
		# Pin the pose: speed_scale 0 alone would freeze wherever the crossfade
		# happened to land, so seek explicitly as well.
		_anim.speed_scale = 0.0
		_anim.seek(_anim.get_animation(clip).length * float(hold_pose[key]), true)
		return

	match _player.state.current:
		PlayerState.State.RUN when sync_run_speed:
			# Along the corridor, not world Z: after a corner the runner may be
			# travelling on X, where velocity.z reads zero and the legs stall.
			var speed: float = absf(_player.velocity.dot(-_player.path_frame.basis.z))
			_anim.speed_scale = maxf(speed / maxf(reference_run_speed, 0.01), 0.1)
		PlayerState.State.SLIDE:
			# Stretch the clip over the whole slide. Otherwise the body is back
			# upright long before the low hitbox expires, and the runner appears
			# to stand straight through a swing log.
			var length: float = _anim.get_animation(clip).length
			_anim.speed_scale = clampf(length / maxf(_player.slide_duration, 0.01), 0.2, 3.0)
		_:
			_anim.speed_scale = 1.0


## Forwarded by PlayerController on restart so a revived runner does not unfold
## out of the death pose.
func snap_to_pose() -> void:
	_lean = 0.0
	rotation = Vector3.ZERO
	if _rig != null:
		_rig.snap_to_pose()
	if _anim != null:
		_current_clip = ""
		_anim.speed_scale = 1.0
