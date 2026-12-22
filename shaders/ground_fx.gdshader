shader_type spatial;
render_mode blend_mix, depth_draw_never, depth_test_disabled, cull_front, unshaded, shadows_disabled, fog_disabled;

// Projected ground decal drawn on a box volume. It reconstructs the scene from the depth buffer,
// so danger zones and shockwaves hug the terrain, the stone steps and the terrace alike.
uniform sampler2D depth_texture : hint_depth_texture, filter_nearest;

uniform int mode = 0; // 0 = danger circle, 1 = danger sector, 2 = molten shockwave
uniform vec3 fx_center = vec3(0.0);
uniform float fx_yaw = 0.0; // sector facing, 0 = -Z
uniform float radius = 5.0;
uniform float half_height = 1.6;
uniform float half_arc = 1.3;
uniform float progress : hint_range(0.0, 1.0) = 0.0;
uniform float opacity : hint_range(0.0, 1.0) = 1.0;
uniform vec3 danger_color : source_color = vec3(1.0, 0.10, 0.015);
uniform vec3 hot_color : source_color = vec3(1.0, 0.62, 0.18);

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

void fragment() {
	float depth_raw = texture(depth_texture, SCREEN_UV).r;
	vec4 view_pos = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, depth_raw, 1.0);
	view_pos.xyz /= view_pos.w;
	vec3 world = (INV_VIEW_MATRIX * vec4(view_pos.xyz, 1.0)).xyz;
	vec3 rel = world - fx_center;

	vec3 surface_n = normalize(cross(dFdx(world), dFdy(world)));
	float ground = smoothstep(0.35, 0.62, abs(surface_n.y));

	float dist = length(rel.xz);
	float r = dist / radius;
	if (abs(rel.y) > half_height || r > 1.0) {
		discard;
	}

	float swirl = noise(rel.xz * 1.6 + vec2(TIME * 0.6, -TIME * 0.4)) * 0.6 + noise(rel.xz * 4.2 - TIME * 0.7) * 0.4;
	float ember = 1.0 - smoothstep(0.02, 0.13, cracks(rel.xz * 1.25 + swirl * 0.35));
	vec3 col = danger_color;
	float a = 0.0;

	if (mode < 2) {
		float mask = 1.0;
		float side = 0.0;
		if (mode == 1) {
			vec2 dir = rel.xz / max(dist, 0.001);
			vec2 fwd = vec2(-sin(fx_yaw), -cos(fx_yaw));
			float ang = acos(clamp(dot(dir, fwd), -1.0, 1.0));
			mask = 1.0 - smoothstep(half_arc - 0.02, half_arc, ang);
			side = smoothstep(half_arc - 0.14 / max(dist, 0.4), half_arc - 0.02, ang) * mask;
			mask *= smoothstep(0.10, 0.22, r);
		}
		float outline = smoothstep(0.945, 0.975, r) * (1.0 - smoothstep(0.985, 1.0, r));
		float inner_line = smoothstep(0.90, 0.905, r) * (1.0 - smoothstep(0.912, 0.918, r));
		float fill_front = smoothstep(progress - 0.10, progress, r) * (1.0 - smoothstep(progress, progress + 0.012, r));
		float filled = 1.0 - smoothstep(progress - 0.02, progress, r);

		float spin = atan(rel.z, rel.x) + TIME * 0.25;
		float runes = step(0.55, fract(spin * 5.093)) * smoothstep(0.80, 0.81, r) * (1.0 - smoothstep(0.87, 0.88, r));

		a = 0.10 + 0.20 * r * r + filled * (0.20 + 0.18 * swirl);
		a += ember * (0.25 + 0.45 * filled);
		a += runes * 0.42;
		a = max(a, max(outline, side) * 0.95);
		a = max(a, inner_line * 0.6);
		a = max(a, fill_front * 0.80);
		a *= mask;
		float hot = clamp(max(outline, side) * 0.55 + fill_front * 0.85 + ember * filled * 0.55, 0.0, 1.0);
		col = mix(danger_color, hot_color, hot) * (1.5 + hot * 2.4 + progress * 0.8);
	} else {
		// Expanding molten front leaving glowing cracks behind it
		float front = progress;
		float jag = (swirl - 0.5) * 0.10;
		float band = smoothstep(front - 0.17, front - 0.02, r + jag) * (1.0 - smoothstep(front, front + 0.02, r + jag));
		float inside = 1.0 - smoothstep(front - 0.05, front, r + jag);
		float cool = 1.0 - smoothstep(0.45, 1.0, progress);
		float scorch = inside * (1.0 - smoothstep(0.25, 0.95, r)) * 0.60;
		float crack = ember * inside * (1.0 - smoothstep(0.35, 1.0, r));
		a = max(scorch, max(crack * 0.98, band * 0.95));
		float hot = clamp(band * 0.85 + crack * (0.75 - r * 0.6), 0.0, 1.0);
		vec3 molten = mix(danger_color, hot_color, hot) * (1.2 + hot * 4.2);
		col = mix(vec3(0.012, 0.008, 0.008), molten, clamp(max(crack, band), 0.0, 1.0));
		a *= mix(cool, 1.0, 0.25) * (1.0 - smoothstep(0.88, 1.0, progress));
		a *= 1.0 - smoothstep(0.93, 1.0, r);
	}

	ALBEDO = col;
	ALPHA = clamp(a * ground * opacity, 0.0, 1.0);
}
