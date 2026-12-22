shader_type spatial;
render_mode blend_add, depth_draw_never, cull_disabled, unshaded, fog_disabled, shadows_disabled;

// UV.x runs along the swing (0 = start, 1 = end), UV.y across the blade (0 = inner, 1 = outer edge)
uniform vec3 core_color : source_color = vec3(1.0, 0.96, 0.88);
uniform vec3 glow_color : source_color = vec3(0.30, 0.78, 1.0);
uniform float progress : hint_range(0.0, 1.0) = 0.0;
uniform float intensity = 2.6;
uniform float swirl_speed = 2.4;
uniform float seed = 0.0;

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

void fragment() {
	float along = UV.x;
	float across = UV.y;

	// The head races ahead while the tail burns away behind it
	float sweep = 1.0 - pow(1.0 - clamp(progress * 1.9, 0.0, 1.0), 2.4);
	float head = sweep * 1.12;
	float tail = smoothstep(0.30, 1.0, progress) * 1.05;
	float body = smoothstep(tail - 0.30, tail + 0.28, along) * (1.0 - smoothstep(head - 0.035, head, along));

	vec2 flow = vec2(along * 5.5 - TIME * swirl_speed + seed, across * 7.0 + seed * 3.1);
	float swirl = noise(flow + vec2(noise(flow * 1.7) * 1.4, 0.0)) * 0.62 + noise(flow * vec2(2.2, 3.4)) * 0.38;
	float streaks = noise(vec2(along * 2.4 - TIME * 1.1 + seed, across * 26.0));

	float edge = smoothstep(0.62, 0.90, across) * (1.0 - smoothstep(0.93, 1.0, across));
	float veil = pow(across, 1.9) * smoothstep(0.20, 0.78, swirl * 0.7 + across * 0.42) * (0.45 + 0.55 * streaks);
	float tip_fade = smoothstep(0.0, 0.16, along) * (1.0 - smoothstep(0.90, 1.0, along));

	float fresnel = pow(1.0 - abs(dot(normalize(NORMAL), normalize(VIEW))), 1.6);
	float lead = smoothstep(head - 0.24, head - 0.02, along) * across;

	vec3 col = glow_color * veil * 1.15;
	col += glow_color * edge * 1.3;
	col += core_color * pow(edge, 3.0) * (0.70 + lead * 1.1);
	col += glow_color * fresnel * across * 0.35;

	float fade = 1.0 - smoothstep(0.55, 1.0, progress);
	ALBEDO = col * intensity;
	ALPHA = clamp(body * tip_fade * fade, 0.0, 1.0);
}
