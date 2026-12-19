shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back, diffuse_burley, specular_schlick_ggx;

uniform sampler2D grass_albedo : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D grass_normal : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D grass_rough : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D grass_ao : filter_linear_mipmap_anisotropic, repeat_enable;

uniform sampler2D dirt_albedo : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D dirt_normal : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D dirt_rough : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D dirt_ao : filter_linear_mipmap_anisotropic, repeat_enable;

uniform sampler2D stone_albedo : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D stone_normal : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D stone_rough : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D stone_ao : filter_linear_mipmap_anisotropic, repeat_enable;

uniform sampler2D cliff_albedo : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D cliff_normal : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D cliff_rough : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D cliff_ao : filter_linear_mipmap_anisotropic, repeat_enable;

uniform float grass_scale = 0.22;
uniform float dirt_scale = 0.26;
uniform float stone_scale = 0.34;
uniform float cliff_scale = 0.14;
uniform float water_level = 0.85;

varying vec3 v_world_pos;
varying vec3 v_world_normal;
varying vec4 v_splat; // r=dirt, g=stone, b=wet/moss, a=unused

float hash21(vec2 p) {
	p = fract(p * vec2(123.34, 456.21));
	p += dot(p, p + 45.32);
	return fract(p.x * p.y);
}

float value_noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	float a = hash21(i);
	float b = hash21(i + vec2(1.0, 0.0));
	float c = hash21(i + vec2(0.0, 1.0));
	float d = hash21(i + vec2(1.0, 1.0));
	return mix(mix(a, b, f.x), mix(c, d, f.x), f.y);
}

vec3 triplanar_color(sampler2D tex, vec3 wp, vec3 wn, float sc) {
	vec3 blend = pow(abs(wn), vec3(4.0));
	blend /= max(blend.x + blend.y + blend.z, 0.0001);
	vec3 cx = texture(tex, wp.zy * sc).rgb;
	vec3 cy = texture(tex, wp.xz * sc).rgb;
	vec3 cz = texture(tex, wp.xy * sc).rgb;
	return cx * blend.x + cy * blend.y + cz * blend.z;
}

float triplanar_float(sampler2D tex, vec3 wp, vec3 wn, float sc) {
	vec3 blend = pow(abs(wn), vec3(4.0));
	blend /= max(blend.x + blend.y + blend.z, 0.0001);
	float cx = texture(tex, wp.zy * sc).r;
	float cy = texture(tex, wp.xz * sc).r;
	float cz = texture(tex, wp.xy * sc).r;
	return cx * blend.x + cy * blend.y + cz * blend.z;
}

void vertex() {
	v_world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	v_world_normal = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
	v_splat = COLOR;
}

void fragment() {
	vec2 uv_g = v_world_pos.xz * grass_scale;
	vec2 uv_d = v_world_pos.xz * dirt_scale;
	vec2 uv_s = v_world_pos.xz * stone_scale;

	float macro_n = value_noise(v_world_pos.xz * 0.055);
	float micro_n = value_noise(v_world_pos.xz * 0.35);

	// Base weights from vertex splat + slope
	float slope = 1.0 - clamp(v_world_normal.y, 0.0, 1.0);
	float w_cliff = smoothstep(0.24, 0.50, slope + (macro_n - 0.5) * 0.08);
	float w_stone = clamp(v_splat.g * (1.0 - w_cliff * 0.85), 0.0, 1.0);
	float w_dirt = clamp(v_splat.r * (1.0 - w_cliff * 0.7) * (1.0 - w_stone), 0.0, 1.0);
	float w_grass = max(1.0 - w_cliff - w_stone - w_dirt, 0.0);

	float w_sum = max(w_grass + w_dirt + w_stone + w_cliff, 0.0001);
	w_grass /= w_sum;
	w_dirt /= w_sum;
	w_stone /= w_sum;
	w_cliff /= w_sum;

	// Sample 4 PBR layers
	vec3 g_alb = texture(grass_albedo, uv_g).rgb * mix(vec3(0.42, 0.74, 0.34), vec3(0.68, 0.80, 0.40), macro_n);
	vec3 g_nrm = texture(grass_normal, uv_g).rgb;
	float g_rgh = texture(grass_rough, uv_g).r;
	float g_ao = texture(grass_ao, uv_g).r;

	vec3 d_alb = texture(dirt_albedo, uv_d).rgb * mix(vec3(0.82, 0.78, 0.72), vec3(1.05, 0.98, 0.90), micro_n);
	vec3 d_nrm = texture(dirt_normal, uv_d).rgb;
	float d_rgh = texture(dirt_rough, uv_d).r;
	float d_ao = texture(dirt_ao, uv_d).r;

	vec3 s_alb = texture(stone_albedo, uv_s).rgb * vec3(0.86, 0.88, 0.85);
	vec3 s_nrm = texture(stone_normal, uv_s).rgb;
	float s_rgh = texture(stone_rough, uv_s).r;
	float s_ao = texture(stone_ao, uv_s).r;

	vec3 c_alb = triplanar_color(cliff_albedo, v_world_pos, v_world_normal, cliff_scale) * mix(vec3(0.36, 0.41, 0.39), vec3(0.55, 0.57, 0.54), macro_n);
	c_alb = mix(c_alb, c_alb * vec3(0.62, 0.88, 0.52), smoothstep(0.48, 0.82, v_world_normal.y) * macro_n * 0.75);
	vec3 c_nrm = triplanar_color(cliff_normal, v_world_pos, v_world_normal, cliff_scale);
	float c_rgh = triplanar_float(cliff_rough, v_world_pos, v_world_normal, cliff_scale);
	float c_ao = triplanar_float(cliff_ao, v_world_pos, v_world_normal, cliff_scale);

	// Blend moss into rock crevices near water or mid-slope
	float wet_band = 1.0 - smoothstep(water_level - 0.2, water_level + 0.95, v_world_pos.y);
	float wet = clamp(wet_band * v_splat.b, 0.0, 1.0);

	vec3 albedo = g_alb * w_grass + d_alb * w_dirt + s_alb * w_stone + c_alb * w_cliff;
	// Darken wet pond shore & add mossy tint
	albedo = mix(albedo, albedo * vec3(0.42, 0.48, 0.40), wet * 0.75);

	vec3 nrm = normalize(g_nrm * w_grass + d_nrm * w_dirt + s_nrm * w_stone + c_nrm * w_cliff);
	float rough = g_rgh * w_grass + d_rgh * w_dirt + s_rgh * w_stone + c_rgh * w_cliff;
	rough = mix(clamp(rough, 0.45, 0.98), 0.22, wet * 0.8);
	float ao = g_ao * w_grass + d_ao * w_dirt + s_ao * w_stone + c_ao * w_cliff;

	ALBEDO = albedo;
	NORMAL_MAP = nrm;
	NORMAL_MAP_DEPTH = 1.25;
	ROUGHNESS = rough;
	METALLIC = 0.0;
	AO = clamp(ao, 0.25, 1.0);
}
