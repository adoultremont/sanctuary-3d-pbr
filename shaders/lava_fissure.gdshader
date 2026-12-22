shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_back, diffuse_burley, specular_schlick_ggx;

// Molten cracks opening around the arena. The strip follows the terrain; UV.y crosses it.
uniform float activation : hint_range(0.0, 1.0) = 0.0;
uniform float crack_scale = 0.62;
uniform float emission_energy = 2.2;
uniform vec3 lava_deep : source_color = vec3(0.60, 0.03, 0.004);
uniform vec3 lava_mid : source_color = vec3(1.0, 0.19, 0.015);
uniform vec3 lava_hot : source_color = vec3(1.0, 0.64, 0.18);

varying vec3 v_world;

vec2 hash22(vec2 p) {
	vec3 q = fract(vec3(p.xyx) * vec3(0.1031, 0.1030, 0.0973));
	q += dot(q, q.yzx + 33.33);
	return fract((q.xx + q.yz) * q.zy);
}

float noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(
		mix(hash22(i).x, hash22(i + vec2(1.0, 0.0)).x, f.x),
		mix(hash22(i + vec2(0.0, 1.0)).x, hash22(i + vec2(1.0, 1.0)).x, f.x),
		f.y);
}

float cracks(vec2 p) {
	vec2 base = floor(p);
	vec2 f = fract(p);
	float f1 = 8.0;
	float f2 = 8.0;
	for (int x = -1; x <= 1; x++) {
		for (int y = -1; y <= 1; y++) {
			vec2 cell = vec2(float(x), float(y));
			float d = length(cell + hash22(base + cell) - f);
			if (d < f1) {
				f2 = f1;
				f1 = d;
			} else if (d < f2) {
				f2 = d;
			}
		}
	}
	return f2 - f1;
}

void vertex() {
	v_world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec2 p = v_world.xz;
	float across = 1.0 - abs(UV.y * 2.0 - 1.0);
	vec2 warp = vec2(noise(p * 1.3), noise(p * 1.3 + 19.0)) - 0.5;
	float border = cracks(p * crack_scale + warp * 0.75);
	float small_border = cracks(p * crack_scale * 2.7 + warp * 1.3);

	float region = smoothstep(0.24, 0.62, noise(p * 0.24 + 7.0) * 0.85 + across * 0.42) * smoothstep(0.0, 0.38, across);
	float width = 0.12 * region * activation;
	float lava = (1.0 - smoothstep(width * 0.45, width + 0.001, border)) * step(0.001, width);
	float veins = (1.0 - smoothstep(0.0, 0.07, small_border)) * region * smoothstep(0.35, 1.0, activation) * 0.75;
	float char_mask = (1.0 - smoothstep(width, width + 0.30, border)) * region * activation;

	float flow = noise(p * 1.8 + vec2(TIME * 0.22, TIME * 0.13)) * 0.6 + noise(p * 4.6 - vec2(TIME * 0.31, 0.0)) * 0.4;
	float heat = clamp(flow * 0.95 + (1.0 - border / max(width, 0.001)) * 0.30, 0.0, 1.0);
	vec3 molten = mix(lava_deep, lava_mid, smoothstep(0.05, 0.45, heat));
	molten = mix(molten, lava_hot, smoothstep(0.62, 1.0, heat));
	float pulse = 0.88 + 0.12 * sin(TIME * 1.3 + p.x * 0.4 + p.y * 0.3);

	float burning = max(lava, veins);
	ALBEDO = vec3(0.018, 0.013, 0.013);
	ROUGHNESS = 0.55;
	EMISSION = molten * burning * emission_energy * pulse * activation
			+ lava_deep * exp(-border * 6.0) * region * 0.65 * activation;
	ALPHA = clamp(max(burning, char_mask * 0.88), 0.0, 1.0);
}
