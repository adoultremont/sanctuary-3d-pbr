shader_type spatial;
render_mode blend_add, depth_draw_never, cull_disabled, unshaded, fog_disabled, shadows_disabled;

uniform vec3 core_color : source_color = vec3(1.0, 0.96, 0.88);
uniform vec3 glow_color : source_color = vec3(1.0, 0.62, 0.22);
uniform float progress : hint_range(0.0, 1.0) = 0.0;
uniform float intensity = 3.0;
uniform float seed = 0.0;

void vertex() {
	// Camera-facing billboard keeping the node scale
	mat4 facing = mat4(INV_VIEW_MATRIX[0], INV_VIEW_MATRIX[1], INV_VIEW_MATRIX[2], MODEL_MATRIX[3]);
	float s = length(MODEL_MATRIX[0].xyz);
	MODELVIEW_MATRIX = VIEW_MATRIX * facing * mat4(vec4(s, 0, 0, 0), vec4(0, s, 0, 0), vec4(0, 0, s, 0), vec4(0, 0, 0, 1));
}

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float r = length(p);
	float ang = atan(p.y, p.x) + seed;
	float rays = pow(abs(sin(ang * 3.0 + seed)), 26.0) * 0.8 + pow(abs(sin(ang * 5.0 + seed * 2.7)), 44.0) * 0.55;
	float reach = 1.0 - smoothstep(0.0, 1.0, r);
	float spike = rays * pow(reach, 2.2);
	float glow = pow(reach, 5.0);
	float core = 1.0 - smoothstep(0.0, 0.16 * (1.0 - progress) + 0.01, r);
	float fade = pow(1.0 - progress, 1.6);
	ALBEDO = (glow_color * (glow * 0.9 + spike) + core_color * (core + spike * 0.5)) * intensity;
	ALPHA = clamp(fade * reach, 0.0, 1.0);
}
