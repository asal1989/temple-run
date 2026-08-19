extends Node3D
class_name FoliageScatter
## Scatters one plant model many times using MultiMesh.
##
## Instancing a scene per plant costs a draw call per plant, which is what held
## the first dense pass at 10 FPS. A MultiMesh draws every copy of a mesh in a
## single call, so the density that makes a jungle read as a jungle - hundreds
## of plants, not dozens - costs about the same as one plant did.
##
## The tint is baked into a duplicated mesh rather than applied as an override,
## because MultiMesh uses the mesh's own surface materials. That keeps the leaf
## and bark surfaces distinct, which a single `material_override` would flatten.

## The imported model to scatter.
@export var source_scene: PackedScene
@export_range(1, 600) var count: int = 60

@export_group("Placement")
## Plants are scattered in two bands, one each side of the track, between these
## distances from the centre line.
@export var band_near: float = 5.4
@export var band_far: float = 12.0
## Length along -Z to cover. Matches the segment.
@export var length: float = 24.0
@export var scale_min: float = 1.0
@export var scale_max: float = 1.7
## Vertical jitter, so a row of plants does not sit on one flat line.
@export var sink: float = 0.25
## Fixed so a given segment always scatters identically - a pooled segment that
## reshuffled itself on reuse would visibly pop.
@export var seed_value: int = 1

## Which side of the track to plant on. Pieces with a sheer drop or a waterfall
## on one side only want foliage on the other.
@export_enum("Both:0", "Left:-1", "Right:1") var side: int = 0
## Shifts the whole band along Z, for pieces that are not 24 m long.
@export var z_start: float = 0.0

@export_group("Look")
@export var leaf_tint: Color = Color(0.28, 0.55, 0.25)
@export var bark_tint: Color = Color(0.33, 0.26, 0.18)
@export var leaf_match: String = "Leaves"
@export var cast_shadows: bool = false
## Distance at which this layer stops drawing. Deep background layers can cull
## aggressively - they are already behind two closer layers of leaves.
@export var visible_until: float = 0.0
## Metres over which it fades out, so nothing pops.
@export var fade_margin: float = 8.0


func _ready() -> void:
	if source_scene == null:
		push_warning("FoliageScatter: no source_scene assigned.")
		return

	var probe: Node3D = source_scene.instantiate()
	var sources: Array[MeshInstance3D] = []
	for node in probe.find_children("*", "MeshInstance3D", true, false):
		sources.append(node as MeshInstance3D)
	if sources.is_empty():
		push_warning("FoliageScatter: %s contains no MeshInstance3D." % source_scene.resource_path)
		probe.free()
		return

	var transforms: Array[Transform3D] = _build_transforms()
	if transforms.is_empty():
		probe.free()
		return
	for source in sources:
		_add_multimesh(source, transforms)
	probe.free()


## One layout, shared by every mesh in the model, so a trunk and its canopy stay
## attached to each other.
func _build_transforms() -> Array[Transform3D]:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var out: Array[Transform3D] = []
	# One project-wide dial for foliage, so a low-end device can thin the jungle
	# without regenerating a single scene. Phase 10's settings screen writes it.
	var density: float = float(ProjectSettings.get_setting(
		"jungle_runner/graphics/foliage_density", 1.0))
	var planted: int = int(round(float(count) * clampf(density, 0.0, 1.0)))
	for i in planted:
		var s_side: float
		if side == 0:
			s_side = -1.0 if i % 2 == 0 else 1.0
		else:
			s_side = float(side)
		var x: float = s_side * rng.randf_range(band_near, band_far)
		var z: float = z_start - rng.randf_range(0.0, length)
		var s: float = rng.randf_range(scale_min, scale_max)
		var basis := Basis(Vector3.UP, rng.randf_range(0.0, TAU)).scaled(Vector3(s, s, s))
		out.append(Transform3D(basis, Vector3(x, -rng.randf_range(0.0, sink), z)))
	return out


func _add_multimesh(source: MeshInstance3D, transforms: Array[Transform3D]) -> void:
	var mesh: Mesh = source.mesh
	if mesh == null:
		return

	var tinted := mesh.duplicate() as ArrayMesh
	if tinted != null:
		for surface in tinted.get_surface_count():
			var material := tinted.surface_get_material(surface)
			if material == null:
				continue
			var copy := material.duplicate() as StandardMaterial3D
			if copy == null:
				continue
			copy.albedo_color = leaf_tint if _is_leaf(copy) else bark_tint
			# Leaf cards are double sided in reality; the pack ships them culled.
			# Leaf cards import as alpha-blended, which disables early-Z and makes
			# every overlapping leaf pay full fragment cost. Alpha scissor keeps the
			# cut-out shape but renders opaque, and single-sided halves it again.
			# Measured: 143 draw calls and 78k triangles at 7 FPS meant the cost was
			# never geometry - it was fill rate.
			if copy.transparency != BaseMaterial3D.TRANSPARENCY_DISABLED:
				copy.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
				copy.alpha_scissor_threshold = 0.5
			copy.cull_mode = BaseMaterial3D.CULL_BACK
			tinted.surface_set_material(surface, copy)

	var multimesh := MultiMesh.new()
	multimesh.transform_format = MultiMesh.TRANSFORM_3D
	multimesh.mesh = tinted if tinted != null else mesh
	multimesh.instance_count = transforms.size()
	# The model's own offset inside its scene has to be carried through, or a
	# canopy modelled above its trunk would scatter at ground level.
	var local: Transform3D = source.transform
	for i in transforms.size():
		multimesh.set_instance_transform(i, transforms[i] * local)

	var node := MultiMeshInstance3D.new()
	node.multimesh = multimesh
	node.cast_shadow = (GeometryInstance3D.SHADOW_CASTING_SETTING_ON if cast_shadows
		else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF)
	if visible_until > 0.0:
		node.visibility_range_end = visible_until
		node.visibility_range_end_margin = fade_margin
		node.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF
	add_child(node)


func _is_leaf(material: StandardMaterial3D) -> bool:
	if leaf_match in str(material.resource_name):
		return true
	if material.albedo_texture != null:
		return leaf_match.to_lower() in str(material.albedo_texture.resource_path).to_lower()
	return false
