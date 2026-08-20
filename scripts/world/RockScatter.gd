extends MultiMeshInstance3D
class_name RockScatter
## Scatters weathered rocks along the track using MultiMesh, the same
## technique FoliageScatter uses and for the same reason: hundreds of
## instances in one draw call instead of one per rock.
##
## The rock mesh itself is built once from an icosphere with per-vertex
## displacement, so it reads as an irregular boulder rather than a sphere -
## Godot ships no rock primitive, and downloading one already cost this
## project a broken scene once this session. A procedural mesh has no import
## step to get wrong.

@export var count: int = 14
@export var band_near: float = 6.5
@export var band_far: float = 13.0
@export var length: float = 24.0
@export_enum("Both:0", "Left:-1", "Right:1") var side: int = 0
@export var scale_min: float = 0.5
@export var scale_max: float = 1.6
@export var seed_value: int = 1
@export var color: Color = Color(0.42, 0.4, 0.35)
@export var moss_color: Color = Color(0.32, 0.42, 0.24)
## Fraction of rocks that get a moss cap on their upward-facing side.
@export_range(0.0, 1.0) var moss_chance: float = 0.6


func _ready() -> void:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.roughness = 1.0
	var mesh := _build_rock_mesh(mat)

	multimesh = MultiMesh.new()
	multimesh.transform_format = MultiMesh.TRANSFORM_3D
	multimesh.mesh = mesh
	multimesh.instance_count = count
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	for i in count:
		var s_side: float = (-1.0 if i % 2 == 0 else 1.0) if side == 0 else float(side)
		var x: float = s_side * rng.randf_range(band_near, band_far)
		var z: float = -rng.randf_range(0.0, length)
		var sc: float = rng.randf_range(scale_min, scale_max)
		var basis := Basis(Vector3.UP, rng.randf_range(0.0, TAU)) \
			.rotated(Vector3.RIGHT, rng.randf_range(-0.08, 0.08)) \
			.scaled(Vector3(sc, sc * rng.randf_range(0.75, 1.0), sc))
		multimesh.set_instance_transform(i, Transform3D(basis, Vector3(x, sc * 0.15, z)))


## Distorts an icosphere's vertices along their own normals for a lumpy,
## weathered look, then paints the upward-facing patches with moss - cheaper
## than a second mesh or a blend-mapped shader, and correct often enough that
## the randomness reads as natural rather than patterned.
func _build_rock_mesh(mat: StandardMaterial3D) -> ArrayMesh:
	var sphere := SphereMesh.new()
	sphere.radial_segments = 8
	sphere.rings = 5
	sphere.radius = 0.5
	sphere.height = 1.0
	var arrays: Array = sphere.surface_get_arrays(0)

	var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
	var colors := PackedColorArray()
	colors.resize(verts.size())

	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	for i in verts.size():
		var n: float = 1.0 + rng.randf_range(-0.22, 0.22)
		verts[i] = verts[i] * n
		var mossy: float = moss_chance if normals[i].y > 0.4 else 0.0
		colors[i] = moss_color if rng.randf() < mossy else color

	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_COLOR] = colors

	mat.vertex_color_use_as_albedo = true
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	mesh.surface_set_material(0, mat)
	return mesh
