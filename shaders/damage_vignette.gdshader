shader_type canvas_item;

uniform vec4 tint : source_color = vec4(0.75, 0.04, 0.02, 1.0);
uniform float strength : hint_range(0.0, 1.0) = 0.0;

void fragment() {
	vec2 p = (UV - 0.5) * vec2(1.75, 1.95);
	float edge = smoothstep(0.52, 1.15, length(p));
	COLOR = vec4(tint.rgb, edge * strength * tint.a);
}
