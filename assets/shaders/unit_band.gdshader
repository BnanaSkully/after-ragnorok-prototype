// A unit's own colour texture, with its blue arm band (and other strong blues)
// repainted in its faction's colour, in the shared material style (palette.gd "unit":
// matt, never metal, a little less saturated). Used by view_3d.gd on every unit model.
shader_type spatial;

uniform sampler2D albedo_tex : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D normal_tex : hint_normal, filter_linear_mipmap, repeat_enable;
uniform bool has_normal = false;
uniform vec4 band_colour : source_color = vec4(0.2, 0.4, 1.0, 1.0);
uniform float saturation = 1.0; // 1 = the texture's own colours, 0 = grey (the band keeps its colour)
uniform vec4 grade : source_color = vec4(1.0);
uniform float roughness_value = 0.85;
uniform float specular_value = 0.5;

void fragment() {
	vec3 c = texture(albedo_tex, UV).rgb;
	vec3 s = pow(c, vec3(1.0 / 2.2)); // back to the picture's own (sRGB) values to judge "blue"
	float hi = max(s.r, max(s.g, s.b));
	float lo = min(s.r, min(s.g, s.b));
	float sat = hi > 0.0 ? (hi - lo) / hi : 0.0;
	float blue = smoothstep(0.06, 0.18, s.b - max(s.r, s.g)) * smoothstep(0.25, 0.45, sat);
	vec3 band = band_colour.rgb * clamp(hi / 0.65, 0.35, 1.4); // keep the band's light and shade
	float grey = dot(c, vec3(0.2126, 0.7152, 0.0722));
	vec3 own = mix(vec3(grey), c, saturation) * grade.rgb;
	ALBEDO = mix(own, band, blue);
	ROUGHNESS = roughness_value;
	METALLIC = 0.0;
	SPECULAR = specular_value;
	if (has_normal) {
		NORMAL_MAP = texture(normal_tex, UV).rgb;
	}
}
