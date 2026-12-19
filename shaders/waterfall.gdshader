shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_disabled, diffuse_burley, specular_schlick_ggx;

uniform vec3 water_tint : source_color = vec3(0.32, 0.55, 0.58);
uniform vec3 foam_tint : source_color = vec3(0.94, 0.96, 0.95);
uniform float flow_speed = 1.45;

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

float fbm(vec2 p) {
	float v = 0.0;
	float a = 0.5;
	for (int i = 0; i < 4; i++) {
		v += a * noise(p);
		p *= 2.05;
		a *= 0.5;
	}
	return v;
}

void vertex() {
	float ripple = sin(UV.y * 14.0 - TIME * 7.5 + UV.x * 6.0) * 0.08;
	VERTEX += NORMAL * ripple * sin(UV.y * 3.14159);
}

void fragment() {
	vec2 uv1 = vec2(UV.x * 4.5, UV.y * 3.2 - TIME * flow_speed);
	vec2 uv2 = vec2(UV.x * 9.0 + 3.1, UV.y * 6.5 - TIME * flow_speed * 1.55);
	float streak = fbm(uv1) * 0.65 + fbm(uv2) * 0.35;

	// Edge feathering + top crest / bottom splash foam
	float edge_x = smoothstep(0.0, 0.18, UV.x) * smoothstep(1.0, 0.82, UV.x);
	float top_foam = smoothstep(0.16, 0.0, UV.y);
	float bot_foam = smoothstep(0.76, 1.0, UV.y);
	float foam = smoothstep(0.42, 0.72, streak + top_foam * 0.35 + bot_foam * 0.45);

	vec3 col = mix(water_tint, foam_tint, foam);
	ALBEDO = col;
	EMISSION = foam_tint * foam * 0.18;
	ROUGHNESS = mix(0.15, 0.48, foam);
	ALPHA = clamp(edge_x * (0.68 + foam * 0.32), 0.0, 0.96);
}
