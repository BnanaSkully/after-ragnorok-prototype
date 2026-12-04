class_name Palette
# The 3D view's shared look (view only: no rules here). One place for the light, the
# colours of the land and how shiny each kind of model is, so the Blender tiles and the
# Meshy models (each people's city, units and outposts) read as one muted Norse world.
# view_3d.tscn holds the matching sky, fog, glow and tonemapping (its Environment).

# --- Light ---
const SUN_ANGLE := Vector3(-34, -32, 0) # low, from the upper left: long soft shadows (was -50)
const FILL_ANGLE := Vector3(-25, 150, 0) # the cool fill light comes from the other side

# --- Colours of the land (multiplied over each tile's own texture) ---
const ASH_TINT := Color(0.6, 0.53, 0.45) # the ashen plains and forest: warm charcoal, not icy (Nathan, v13)
const DEAD_LAND_TINT := Color(0.62, 0.6, 0.6) # anything else under ash, greyed further
const TUFT_COLOURS := {"Plains tuft": Color(0.33, 0.37, 0.21), "Ash tuft": Color(0.4, 0.39, 0.37)}
const FAR_RIDGE_COLOURS := {"Far rock": Color(0.05, 0.06, 0.08), "Far snow": Color(0.13, 0.14, 0.17)}
const CITY_LIGHT_COLOUR := Color(1.0, 0.66, 0.36) # warm firelight at each settlement

# --- One material style ---
# Every model in the view gets one of these styles (stylise). Meshy models come with a
# metal map that makes parts shine like wet plastic next to the matt Blender tiles; here
# nothing is metal, roughness is set per kind of thing, and the Meshy textures are
# pulled toward the palette: a little less saturated and graded warm grey.
#   roughness: how matt (1 = chalk). specular: how much light the surface catches.
#   saturation: 1 = the texture's own colours, 0 = grey (Meshy textures only).
#   grade: multiplied over the texture (Meshy textures only).
const STYLES := {
	"land": {"roughness": 0.95, "specular": 0.3, "saturation": 1.0, "grade": Color.WHITE},
	"rock": {"roughness": 0.9, "specular": 0.35, "saturation": 0.85, "grade": Color(0.92, 0.92, 0.94)},
	"building": {"roughness": 0.85, "specular": 0.35, "saturation": 0.72, "grade": Color(0.9, 0.87, 0.83)},
	"unit": {"roughness": 0.72, "specular": 0.45, "saturation": 0.8, "grade": Color(0.95, 0.93, 0.9)},
}
const MODEL_SHADER := preload("res://assets/shaders/stylised_model.gdshader")

static var _done := {} # [own material, style] -> the material used instead

# Puts every surface of a model into one style. Surfaces something else has already
# painted (an override material) keep it. Cheap to call again: materials are shared.
static func stylise(root: Node, style: String) -> void:
	for node in root.find_children("*", "MeshInstance3D", true, false):
		var mi := node as MeshInstance3D
		if mi.mesh == null:
			continue
		for i in mi.mesh.get_surface_count():
			if mi.get_surface_override_material(i) != null:
				continue
			var own := mi.mesh.surface_get_material(i) as StandardMaterial3D
			if own == null:
				continue
			mi.set_surface_override_material(i, styled(own, style))

static func styled(own: StandardMaterial3D, style: String) -> Material:
	var key := [own, style]
	if _done.has(key):
		return _done[key]
	var st: Dictionary = STYLES[style]
	var out: Material
	if is_meshy(own):
		var sm := ShaderMaterial.new()
		sm.shader = MODEL_SHADER
		sm.set_shader_parameter("albedo_tex", own.albedo_texture)
		if own.normal_enabled and own.normal_texture:
			sm.set_shader_parameter("normal_tex", own.normal_texture)
			sm.set_shader_parameter("has_normal", true)
		sm.set_shader_parameter("saturation", st["saturation"])
		sm.set_shader_parameter("grade", st["grade"])
		sm.set_shader_parameter("roughness_value", st["roughness"])
		sm.set_shader_parameter("specular_value", st["specular"])
		out = sm
	else:
		var m := own.duplicate() as StandardMaterial3D
		m.metallic = 0.0
		m.metallic_texture = null
		m.roughness_texture = null
		m.roughness = st["roughness"]
		m.metallic_specular = st["specular"]
		out = m
	_done[key] = out
	return out

# Meshy (and Blender's baked) materials: one texture with a normal map and a metal map
# (metallic 1.0 scaled by the map). Blender kit materials are plain: metallic 0.
static func is_meshy(m: StandardMaterial3D) -> bool:
	return m.albedo_texture != null and m.metallic > 0.5 and not m.emission_enabled \
		and m.transparency == BaseMaterial3D.TRANSPARENCY_DISABLED
