shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back, diffuse_burley, specular_schlick_ggx;

// Vertex colour contract (baked by magma_oni_mesh.gd):
//   r = molten heat (1 = pure lava surface), g = bevelled plate edge,
//   b = armour plate weight (0 = cracked skin), a = 1 rock / 0 shimenawa rope

uniform vec3 obsidian_color : source_color = vec3(0.060, 0.050, 0.054);
uniform vec3 armor_color : source_color = vec3(0.105, 0.088, 0.092);
uniform vec3 trim_color : source_color = vec3(0.52, 0.31, 0.12);
uniform vec3 rope_color : source_color = vec3(0.46, 0.33, 0.18);
uniform vec3 lava_deep : source_color = vec3(0.62, 0.035, 0.005);
uniform vec3 lava_mid : source_color = vec3(1.0, 0.235, 0.016);
uniform vec3 lava_hot : source_color = vec3(1.0, 0.66, 0.20);

uniform float vein_scale = 1.75;
uniform float vein_width = 0.056;
uniform float flow_speed = 0.42;
uniform float pulse_speed = 1.9;
uniform float emission_energy = 2.5;
uniform float rim_strength = 0.16;

uniform float hit_flash : hint_range(0.0, 1.0) = 0.0;
uniform float telegraph_glow : hint_range(0.0, 1.0) = 0.0;
uniform float enrage : hint_range(0.0, 1.0) = 0.0;
uniform float crack_boost : hint_range(0.0, 1.0) = 0.0;
uniform float dissolve : hint_range(0.0, 1.0) = 0.0;

instance uniform vec3 part_seed = vec3(0.0);

varying vec3 v_obj;

vec3 hash33(vec3 p) {
	p = fract(p * vec3(0.1031, 0.1030, 0.0973));
	p += dot(p, p.yxz + 33.33);
	return fract((p.xxy + p.yxx) * p.zyx);
}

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

// Returns distance to the closest cell border, writes a random facet tilt for the cell
float voronoi_border(vec3 p, out vec3 tilt) {
	vec3 base = floor(p);
	vec3 f = fract(p);
	float f1 = 8.0;
	float f2 = 8.0;
	vec3 best = vec3(0.0);
	for (int x = -1; x <= 1; x++) {
		for (int y = -1; y <= 1; y++) {
			for (int z = -1; z <= 1; z++) {
				vec3 cell = vec3(float(x), float(y), float(z));
				vec3 rnd = hash33(base + cell + 71.0);
				float d = length(cell + rnd - f);
				if (d < f1) {
					f2 = f1;
					f1 = d;
					best = rnd;
				} else if (d < f2) {
					f2 = d;
				}
			}
		}
	}
	tilt = best * 2.0 - 1.0;
	return f2 - f1;
}

vec3 lava_ramp(float heat) {
	vec3 c = mix(lava_deep, lava_mid, smoothstep(0.05, 0.50, heat));
	return mix(c, lava_hot, smoothstep(0.62, 1.0, heat));
}

void vertex() {
	v_obj = VERTEX + part_seed;
}

void fragment() {
	vec3 p = v_obj;
	float molten = smoothstep(0.42, 1.0, COLOR.r);
	float plate_edge = COLOR.g;
	float armor = COLOR.b;
	float rope = 1.0 - COLOR.a;

	// Crumbling dissolve used by the emergence and collapse sequences
	float burn = noise3(p * 3.4) * 0.65 + noise3(p * 8.5) * 0.35;
	float burn_line = 0.0;
	if (dissolve > 0.001) {
		float limit = dissolve * 1.08;
		if (burn < limit) {
			discard;
		}
		burn_line = 1.0 - smoothstep(0.0, 0.09, burn - limit);
	}

	vec3 warp = vec3(noise3(p * 2.3), noise3(p * 2.3 + 17.0), noise3(p * 2.3 + 41.0)) - 0.5;
	vec3 facet;
	float border = voronoi_border(p * vein_scale + warp * 0.85, facet);
	vec3 chip;
	float chip_border = voronoi_border(p * vein_scale * 3.1 + warp * 0.6, chip);

	float surge = clamp(telegraph_glow + enrage * 0.35 + crack_boost, 0.0, 1.6);
	float region = smoothstep(0.40, 0.74, noise3(p * 0.95 + 5.0) + surge * 0.07);
	float width = vein_width * (0.35 + region * 0.95) * (1.0 + surge * 0.40 + crack_boost * 1.4);
	width *= mix(1.0, 0.42, armor);
	float vein = 1.0 - smoothstep(width * 0.25, width, border);
	float fine = (1.0 - smoothstep(0.0, 0.05, chip_border)) * region * mix(0.55, 0.10, armor);
	float halo = exp(-border * 9.0) * region * mix(0.26, 0.07, armor);

	// Lava crawling downward inside the cracks
	vec3 flow_p = vec3(p.x * 2.6, p.y * 2.2 + TIME * flow_speed, p.z * 2.6);
	float flow = noise3(flow_p) * 0.6 + noise3(flow_p * 2.3 + vec3(0.0, TIME * flow_speed, 0.0)) * 0.4;
	float pulse = 0.82 + 0.18 * sin(TIME * pulse_speed + p.y * 1.6);
	float heat = clamp(flow * 0.95 + 0.12 + surge * 0.20, 0.0, 1.0) * pulse;

	// Chiselled volcanic glass: every shard catches the light at its own angle
	mat3 to_view = mat3(VIEW_MATRIX) * mat3(MODEL_MATRIX);
	vec3 n = NORMAL;
	n += normalize(to_view * facet) * mix(0.20, 0.07, armor) * (1.0 - rope);
	n += normalize(to_view * chip) * mix(0.16, 0.09, armor) * (1.0 - rope);
	NORMAL = normalize(n);

	float grime = noise3(p * 5.5);
	vec3 base = mix(obsidian_color, armor_color, armor);
	base *= mix(0.55, 1.30, grime);
	base *= mix(0.42, 1.0, smoothstep(0.0, 0.14, chip_border));
	float trim = plate_edge * armor * smoothstep(0.25, 0.65, grime + 0.22);
	base = mix(base, trim_color, trim * 0.80);

	float strand = 0.55 + 0.45 * sin(p.x * 46.0 + p.y * 71.0 + p.z * 39.0);
	base = mix(base, rope_color * mix(0.35, 1.0, strand) * mix(0.6, 1.0, grime), rope);

	float ndv = clamp(dot(NORMAL, VIEW), 0.0, 1.0);
	float rim = pow(1.0 - ndv, 3.2);

	vec3 glow = lava_ramp(heat) * (vein * 1.0 + fine * 0.55) * (0.55 + heat);
	glow += lava_deep * halo * (0.55 + surge * 0.9);
	glow *= 1.0 - rope;
	glow = mix(glow, lava_ramp(clamp(heat * 0.55 + COLOR.r * 0.52, 0.0, 1.0)) * (0.65 + heat * 0.85), molten);
	glow *= emission_energy * (1.0 + surge * 0.40);

	glow += lava_mid * rim * rim_strength * (1.0 + surge * 1.2) * (1.0 - molten);
	glow += lava_hot * burn_line * 7.0;
	glow += vec3(1.0, 0.72, 0.42) * hit_flash * (0.35 + rim * 2.4);

	ALBEDO = mix(base, vec3(0.02), max(vein * (1.0 - rope), molten));
	EMISSION = glow;
	ROUGHNESS = mix(mix(0.26, 0.62, grime), 0.95, rope);
	METALLIC = trim * 0.75;
	SPECULAR = mix(0.62, 0.2, rope);
	AO = mix(0.55, 1.0, smoothstep(0.0, 0.2, border));
}
