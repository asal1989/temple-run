extends Node3D
class_name FoliageTint
## Recolours an imported model without touching its textures.
##
## The CC0 nature pack is temperate - autumn birch, pale deadwood. The meshes
## and their leaf cut-outs are exactly what a jungle needs; only the palette is
## wrong. Godot multiplies `albedo_color` into the albedo texture, so tinting
## turns yellow leaves deep green and white bark into wet brown while keeping
## every bit of texture and normal-map detail.
##
## Materials are duplicated per instance and applied as surface overrides, so
## the imported asset on disk is never modified and two props can share a mesh
## with different tints.

## Multiplied into every surface whose material name matches `leaf_match`.
@export var leaf_tint: Color = Color(0.35, 0.62, 0.3)
## Multiplied into everything else - trunks, branches, rock.
@export var bark_tint: Color = Color(0.5, 0.42, 0.32)
## Substring identifying leaf materials in this pack.
@export var leaf_match: String = "Leaves"
## Extra roughness, so wet jungle foliage does not read as dry and matte.
@export_range(0.0, 1.0) var roughness: float = 0.85
## Foliage shadows are the single most expensive thing on the track: hundreds of
## alpha-cut leaf cards, each rendered again into the shadow map. The canopy
## reads fine without them because the ambient is already deep green.
@export var cast_shadows: bool = false


func _ready() -> void:
	for node in find_children("*", "MeshInstance3D", true, false):
		var mesh_instance := node as MeshInstance3D
		if not cast_shadows:
			mesh_instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_tint(mesh_instance)


func _tint(mesh_instance: MeshInstance3D) -> void:
	var mesh: Mesh = mesh_instance.mesh
	if mesh == null:
		return
	for surface in mesh.get_surface_count():
		var source: Material = mesh_instance.get_active_material(surface)
		if source == null:
			continue
		var material := source.duplicate() as StandardMaterial3D
		if material == null:
			continue
		var is_leaf: bool = leaf_match in str(source.resource_name) or leaf_match in str(material.resource_name)
		if not is_leaf and material.albedo_texture != null:
			# Fall back to the texture path when the material carries no name.
			is_leaf = leaf_match.to_lower() in str(material.albedo_texture.resource_path).to_lower()
		material.albedo_color = leaf_tint if is_leaf else bark_tint
		material.roughness = roughness
		mesh_instance.set_surface_override_material(surface, material)
