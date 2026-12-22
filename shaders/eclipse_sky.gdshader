shader_type sky;

// Static on purpose (no TIME): the radiance map is only baked once.
uniform vec3 zenith_color : source_color = vec3(0.018, 0.014, 0.038);
uniform vec3 mid_color : source_color = vec3(0.075, 0.026, 0.058);
uniform vec3 horizon_color : source_color = vec3(0.26, 0.058, 0.034);
uniform vec3 cloud_dark : source_color = vec3(0.028, 0.016, 0.026);
uniform vec3 cloud_lit : source_color = vec3(0.34, 0.075, 0.036);
uniform vec3 corona_color : source_color = vec3(1.0, 0.42, 0.14);
uniform vec3 eclipse_dir = vec3(0.34, 0.50, -0.80);
uniform float eclipse_radius = 0.070;
uniform float energy = 1.0;

float hash21(vec2 p) {
	p = fract(p * vec2(123.34, 456.21));
	p += dot(p, p + 45.32);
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

void sky() {
	vec3 dir = normalize(EYEDIR);
	vec3 sun = normalize(eclipse_dir);
	float up = max(dir.y, 0.0);

	vec3 col = mix(horizon_color, mid_color, smoothstep(0.0, 0.26, up));
	col = mix(col, zenith_color, smoothstep(0.18, 0.75, up));

	float ang = acos(clamp(dot(dir, sun), -1.0, 1.0));
	col += corona_color * exp(-ang * 3.4) * 0.42;

	vec3 side = normalize(cross(sun, vec3(0.0, 1.0, 0.0)));
	vec3 top = cross(side, sun);
	float ray_ang = atan(dot(dir, top), dot(dir, side));
	float beyond = max(ang - eclipse_radius, 0.0);
	float streamers = 0.55 + 0.45 * noise(vec2(ray_ang * 4.0 + 20.0, 1.7)) + 0.25 * sin(ray_ang * 9.0);
	float corona = exp(-beyond * 26.0) * 2.6 + exp(-beyond * 9.0) * 0.75 * streamers;

	// Storm clouds stretched toward the horizon, lit from beneath by the burning valley
	vec2 cuv = dir.xz / (up + 0.16);
	float c = fbm(cuv * 0.95 + vec2(3.1, 7.4));
	float c_fine = fbm(cuv * 2.6 + c * 1.8);
	float cover = smoothstep(0.40, 0.72, c * 0.72 + c_fine * 0.32) * smoothstep(0.0, 0.10, dir.y);
	float under = smoothstep(0.35, 0.75, c_fine) * exp(-up * 2.2);
	vec3 clouds = mix(cloud_dark, cloud_lit, under * 0.70 + exp(-ang * 4.2) * 0.60 * c_fine);
	col = mix(col, clouds, cover * 0.88);

	float disc_edge = smoothstep(eclipse_radius - 0.004, eclipse_radius, ang);
	col += corona_color * corona * disc_edge * mix(1.0, 0.45, cover);
	col = mix(vec3(0.004, 0.002, 0.005), col, max(disc_edge, cover * 0.12));

	// Ground half only feeds reflections and ambient light
	col = mix(col, vec3(0.055, 0.018, 0.014), smoothstep(0.0, -0.12, dir.y));
	COLOR = col * energy;
}
