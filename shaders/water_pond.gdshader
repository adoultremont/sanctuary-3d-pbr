shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back, specular_schlick_ggx;

uniform sampler2D depth_texture : hint_depth_texture, filter_linear_mipmap;
uniform sampler2D screen_texture : hint_screen_texture, filter_linear_mipmap;

uniform vec3 shallow_color : source_color = vec3(0.11, 0.26, 0.24);
uniform vec3 deep_color : source_color = vec3(0.03, 0.09, 0.12);
uniform vec3 foam_color : source_color = vec3(0.88, 0.91, 0.90);
uniform float wave_speed = 0.35;
uniform float normal_strength = 0.22;

varying vec3 v_world_pos;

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
	for (int i = 0; i < 4; i++) {
		v += a * noise(p);
		p = p * 2.07 + vec2(13.1, 7.7);
		a *= 0.5;
	}
	return v;
}

void vertex() {
	v_world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float w = sin(v_world_pos.x * 1.4 + TIME * 1.6) * cos(v_world_pos.z * 1.3 - TIME * 1.2) * 0.025;
	VERTEX.y += w;
}

void fragment() {
	vec2 uv = v_world_pos.xz;
	float t = TIME * wave_speed;

	// Dual scrolling ripple heights for analytic normal
	vec2 p1 = uv * 0.85 + vec2(t * 0.65, -t * 0.45);
	vec2 p2 = uv * 1.55 + vec2(-t * 0.5, t * 0.72);
	float eps = 0.08;
	float h0 = fbm(p1) * 0.6 + fbm(p2) * 0.4;
	float hx = fbm(p1 + vec2(eps, 0.0)) * 0.6 + fbm(p2 + vec2(eps, 0.0)) * 0.4;
	float hz = fbm(p1 + vec2(0.0, eps)) * 0.6 + fbm(p2 + vec2(0.0, eps)) * 0.4;

	vec3 n_ts = normalize(vec3((h0 - hx) * normal_strength * 14.0, (h0 - hz) * normal_strength * 14.0, 1.0));

	// Depth-based water clarity & shoreline foam
	float depth_raw = texture(depth_texture, SCREEN_UV).r;
	vec3 ndc = vec3(SCREEN_UV * 2.0 - 1.0, depth_raw);
	vec4 view_pos = INV_PROJECTION_MATRIX * vec4(ndc, 1.0);
	view_pos.xyz /= view_pos.w;
	float linear_depth = -view_pos.z;
	float surface_depth = -VERTEX.z;
	float water_depth = max(linear_depth - surface_depth, 0.0);

	float depth_factor = 1.0 - exp(-water_depth * 0.95);
	vec3 water_col = mix(shallow_color, deep_color, clamp(depth_factor, 0.0, 1.0));

	// Refracted underwater tint
	vec2 refr_uv = SCREEN_UV + n_ts.xy * 0.015 * clamp(water_depth, 0.0, 1.0);
	vec3 bg = texture(screen_texture, clamp(refr_uv, vec2(0.002), vec2(0.998))).rgb;
	vec3 col = mix(bg * vec3(0.68, 0.82, 0.78), water_col, clamp(depth_factor * 0.88 + 0.16, 0.0, 0.95));

	// Fresnel reflection boost
	float fresnel = pow(1.0 - clamp(dot(normalize(NORMAL), normalize(VIEW)), 0.0, 1.0), 4.0);
	col = mix(col, vec3(0.68, 0.62, 0.56), fresnel * 0.35);

	// Shoreline & waterfall splash foam
	float shore_foam = smoothstep(0.32, 0.04, water_depth) * smoothstep(0.36, 0.65, h0);
	float dist_splash = length(v_world_pos.xz - vec2(22.2, -7.2));
	float splash_ring = exp(-dist_splash * 0.42) * smoothstep(0.32, 0.68, h0 + 0.18 * sin(dist_splash * 3.0 - TIME * 4.0));
	float foam = clamp(shore_foam * 0.75 + splash_ring * 0.95, 0.0, 1.0);

	ALBEDO = mix(col, foam_color, foam);
	NORMAL_MAP = n_ts * 0.5 + 0.5;
	ROUGHNESS = mix(0.06, 0.55, foam);
	METALLIC = 0.02;
	SPECULAR = 0.85;
}
