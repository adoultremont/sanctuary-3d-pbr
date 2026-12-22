shader_type spatial;
render_mode blend_add, depth_draw_never, cull_disabled, unshaded, fog_disabled, shadows_disabled;

// Curtain of fire riding the shockwave front. UV.x wraps the ring, UV.y rises from the ground.
uniform vec3 base_color : source_color = vec3(1.0, 0.44, 0.09);
uniform vec3 tip_color : source_color = vec3(0.95, 0.09, 0.01);
uniform float progress : hint_range(0.0, 1.0) = 0.0;
uniform float intensity = 1.5;
uniform float tongues = 34.0;

// Terrain heights around the ring centre, so the flames hug slopes and stairs
uniform sampler2D height_map : filter_linear, repeat_disable;
uniform float height_extent = 0.0;

float hash21(vec2 p) {
	p = fract(p * vec2(127.1, 311.7));
	p += dot(p, p + 34.5);
	return fract(p.x * p.y);
}

float noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(
		mix(hash21(i), hash21(i + vec2(1.0, 0.0)), f.x),
		mix(hash21(i + vec2(0.0, 1.0)), hash21(i + vec2(1.0, 1.0)), f.x),
		f.y
	);
}

void vertex() {
	if (height_extent > 0.0) {
		vec2 offset = (mat3(MODEL_MATRIX) * VERTEX).xz;
		float ground = textureLod(height_map, offset / (height_extent * 2.0) + 0.5, 0.0).r;
		VERTEX.y += ground / max(length(MODEL_MATRIX[1].xyz), 0.001);
	}
}

void fragment() {
	float rise = UV.y;
	vec2 p = vec2(UV.x * tongues, rise * 1.7 - TIME * 2.6);
	float n = noise(p) * 0.55 + noise(p * vec2(2.3, 1.9)) * 0.30 + noise(p * vec2(5.1, 3.2)) * 0.15;
	float flame = smoothstep(rise * 0.92, rise * 0.92 + 0.30, n);
	flame *= pow(1.0 - rise, 0.8);
	vec3 col = mix(base_color, tip_color, smoothstep(0.0, 0.55, rise + (0.5 - n) * 0.5));
	ALBEDO = col * intensity * (1.0 + (1.0 - rise) * 1.1);
	ALPHA = clamp(flame * (1.0 - smoothstep(0.55, 1.0, progress)), 0.0, 1.0);
}
