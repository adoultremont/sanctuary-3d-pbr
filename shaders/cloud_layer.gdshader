shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_disabled, unshaded;

uniform vec3 cloud_lit : source_color = vec3(1.0, 0.88, 0.74);
uniform vec3 cloud_shadow : source_color = vec3(0.56, 0.58, 0.68);
uniform float drift_speed = 0.008;
uniform float density = 0.68;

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
	for (int i = 0; i < 5; i++) {
		v += a * noise(p);
		p = p * 2.03 + vec2(5.2, 1.3);
		a *= 0.5;
	}
	return v;
}

void fragment() {
	vec2 centered = UV * 2.0 - 1.0;
	float radial = 1.0 - smoothstep(0.25, 1.0, length(centered));
	float n = fbm(UV * 4.2 + vec2(TIME * drift_speed, TIME * drift_speed * 0.4));
	float mask = smoothstep(0.32, 0.78, n * radial) * density;
	vec3 col = mix(cloud_shadow, cloud_lit, smoothstep(0.35, 0.85, n));
	ALBEDO = col;
	ALPHA = mask;
}
