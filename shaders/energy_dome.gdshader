shader_type spatial;
render_mode blend_add, depth_draw_never, cull_disabled, unshaded, fog_disabled, shadows_disabled;

uniform vec3 rim_color : source_color = vec3(1.0, 0.34, 0.05);
uniform vec3 hot_color : source_color = vec3(1.0, 0.74, 0.32);
uniform float progress : hint_range(0.0, 1.0) = 0.0;
uniform float intensity = 2.0;

varying vec3 v_local;

float hash31(vec3 p) {
	p = fract(p * 0.1031);
	p += dot(p, p.zyx + 31.32);
	return fract((p.x + p.y) * p.z);
}

float noise3(vec3 p) {
	vec3 i = floor(p);
	vec3 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(
		mix(mix(hash31(i), hash31(i + vec3(1, 0, 0)), f.x),
			mix(hash31(i + vec3(0, 1, 0)), hash31(i + vec3(1, 1, 0)), f.x), f.y),
		mix(mix(hash31(i + vec3(0, 0, 1)), hash31(i + vec3(1, 0, 1)), f.x),
			mix(hash31(i + vec3(0, 1, 1)), hash31(i + vec3(1, 1, 1)), f.x), f.y),
		f.z);
}

void vertex() {
	v_local = VERTEX;
}

void fragment() {
	float fresnel = pow(1.0 - abs(dot(normalize(NORMAL), normalize(VIEW))), 2.6);
	float n = noise3(v_local * 5.0 + vec3(0.0, -TIME * 1.4, 0.0));
	float filament = 1.0 - smoothstep(0.0, 0.07, abs(n - 0.5));
	float fade = pow(1.0 - progress, 1.4);
	ALBEDO = (mix(rim_color, hot_color, filament) * (fresnel * 1.2 + filament * 0.45 * fresnel) + rim_color * 0.02) * intensity;
	ALPHA = clamp(fade, 0.0, 1.0);
}
