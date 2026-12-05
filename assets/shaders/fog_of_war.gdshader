// Fog of war over hexes never seen (view only: no rules here). In place of plain black
// blocks: a dark drifting mist, its pattern laid in world space so neighbouring hexes
// join into one bank of fog with no seams, slowly moving. It hides the land completely.
// Used by view_3d.gd (fog_material) on the "unseen" tiles.
shader_type spatial;
render_mode unshaded, fog_disabled;

uniform vec3 deep_colour : source_color = vec3(0.10, 0.105, 0.12); // the fog's darkest, near the background
uniform vec3 mist_colour : source_color = vec3(0.36, 0.37, 0.40); // its paler wisps
uniform float scale = 0.22; // the size of the wisps (bigger = finer)
uniform float drift = 0.025; // how fast the fog drifts

varying vec3 world_pos;

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

float noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), u.x),
		mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), u.x), u.y);
}

float fbm(vec2 p) {
	float v = 0.0;
	float a = 0.5;
	for (int i = 0; i < 5; i++) {
		v += a * noise(p);
		p = p * 2.03 + vec2(1.7, 9.2);
		a *= 0.5;
	}
	return v;
}

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec2 p = world_pos.xz * scale;
	float t = TIME * drift;
	// two layers drifting different ways, so the mist seems to roll
	float n = fbm(p + vec2(t, t * 0.6)) * 0.6 + fbm(p * 1.7 - vec2(t * 0.8, -t * 0.3)) * 0.4;
	float wisps = smoothstep(0.3, 0.75, n);
	// the block's sides are darker than its top, so the fog bank keeps a soft edge
	float side = 1.0 - clamp(NORMAL.y * 0.5 + 0.5, 0.0, 1.0);
	ALBEDO = mix(deep_colour, mist_colour, wisps) * (1.0 - side * 0.5);
}
