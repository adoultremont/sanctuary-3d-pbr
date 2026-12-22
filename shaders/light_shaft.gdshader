shader_type spatial;
render_mode blend_add, depth_draw_never, cull_disabled, unshaded, fog_disabled, shadows_disabled;

// Volumetric looking shaft: UV.x across, UV.y from the source outward
uniform vec3 shaft_color : source_color = vec3(1.0, 0.56, 0.18);
uniform float intensity = 1.6;
uniform float opacity : hint_range(0.0, 1.0) = 1.0;
uniform float seed = 0.0;

void fragment() {
	float centre = 1.0 - abs(UV.x * 2.0 - 1.0);
	float body = smoothstep(0.0, 0.9, centre);
	float dust = 0.78 + 0.22 * sin(UV.y * 17.0 - TIME * 3.0 + seed * 9.0) * sin(UV.x * 21.0 + seed * 5.0);
	float falloff = smoothstep(0.0, 0.05, UV.y) * pow(1.0 - UV.y, 1.7);
	float facing = smoothstep(0.05, 0.45, abs(dot(normalize(NORMAL), normalize(VIEW))));
	ALBEDO = shaft_color * intensity;
	ALPHA = clamp(body * dust * falloff * facing * opacity, 0.0, 1.0);
}
