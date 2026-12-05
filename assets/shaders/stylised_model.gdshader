// One material style for Meshy (and baked Blender) models: their own texture and
// normal map, matt, never metal, and graded toward the game's palette (a little less
// saturated, multiplied by a warm grey). Used by palette.gd (Palette.stylise).
shader_type spatial;

uniform sampler2D albedo_tex : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D normal_tex : hint_normal, filter_linear_mipmap, repeat_enable;
uniform bool has_normal = false;
uniform float saturation = 0.8; // 1 = the texture's own colours, 0 = grey
uniform vec4 grade : source_color = vec4(1.0);
uniform float roughness_value = 0.85;
uniform float specular_value = 0.35;

void fragment() {
	vec3 c = texture(albedo_tex, UV).rgb;
	float grey = dot(c, vec3(0.2126, 0.7152, 0.0722));
	ALBEDO = mix(vec3(grey), c, saturation) * grade.rgb;
	ROUGHNESS = roughness_value;
	METALLIC = 0.0;
	SPECULAR = specular_value;
	if (has_normal) {
		NORMAL_MAP = texture(normal_tex, UV).rgb;
	}
}
