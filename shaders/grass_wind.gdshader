shader_type spatial;
render_mode cull_disabled, diffuse_burley, specular_schlick_ggx;

uniform vec3 base_color : source_color = vec3(0.08, 0.20, 0.07);
uniform vec3 tip_color_green : source_color = vec3(0.30, 0.56, 0.18);
uniform vec3 tip_color_gold : source_color = vec3(0.66, 0.58, 0.22);
uniform float wind_speed = 1.65;
uniform float wind_strength = 0.28;
uniform vec2 wind_dir = vec2(0.85, 0.52);

varying float v_height;
varying float v_gold_mix;

float hash21(vec2 p) {
	p = fract(p * vec2(127.1, 311.7));
	p += dot(p, p + 34.5);
	return fract(p.x * p.y);
}

void vertex() {
	v_height = clamp(COLOR.r, 0.0, 1.0);
	vec3 world_origin = (MODEL_MATRIX * vec4(0.0, 0.0, 0.0, 1.0)).xyz;
	v_gold_mix = hash21(floor(world_origin.xz * 0.35));

	// Rolling Ghost-of-Tsushima wind gust wave across the valley
	vec2 wdir = normalize(wind_dir);
	float phase = dot(world_origin.xz, wdir) * 0.28 - TIME * wind_speed;
	float gust = sin(phase) * 0.65 + sin(phase * 2.1 + world_origin.x * 0.17) * 0.35;
	float bend = (gust * 0.5 + 0.55) * wind_strength * (v_height * v_height);

	VERTEX.x += wdir.x * bend;
	VERTEX.z += wdir.y * bend;
	VERTEX.y -= abs(bend) * 0.22;

	// Tilt normal upward for lush soft shading
	NORMAL = normalize(mix(NORMAL, vec3(0.0, 1.0, 0.0), 0.55));
}

void fragment() {
	vec3 tip = mix(tip_color_green, tip_color_gold, v_gold_mix * 0.55);
	vec3 col = mix(base_color, tip, pow(v_height, 0.85));
	ALBEDO = col;
	ROUGHNESS = mix(0.82, 0.58, v_height);
	METALLIC = 0.0;
	AO = mix(0.45, 1.0, v_height);
	BACKLIGHT = vec3(0.42, 0.38, 0.18) * v_height;
}
