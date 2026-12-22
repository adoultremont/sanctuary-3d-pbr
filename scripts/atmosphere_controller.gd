extends Node3D
## Lighting presets of the sanctuary. Blend 0 is the untouched golden "Sanctuary Dusk",
## blend 1 is "Volcanic Eclipse": crimson sky, heavy fog, embers, ash and lava fissures.

signal preset_changed(volcanic: bool)

const SKY_SHADER := preload("res://shaders/eclipse_sky.gdshader")
const FISSURE_SHADER := preload("res://shaders/lava_fissure.gdshader")
const OBSIDIAN_SHADER := preload("res://shaders/boss_magma_oni.gdshader")
const MeshKit := preload("res://scripts/magma_oni_mesh.gd")

const TRANSITION_TIME := 2.6
const ECLIPSE_DIR := Vector3(0.34, 0.50, -0.80)

## Environment properties driven by the blend, with their Volcanic Eclipse values
const ECLIPSE_ENV := {
	"ambient_light_sky_contribution": 0.55,
	"ambient_light_color": Color(0.22, 0.20, 0.34),
	"ambient_light_energy": 0.68,
	"tonemap_exposure": 1.0,
	"ssao_intensity": 2.1,
	"glow_intensity": 0.62,
	"glow_bloom": 0.05,
	"fog_light_color": Color(0.095, 0.038, 0.062),
	"fog_light_energy": 0.42,
	"fog_sun_scatter": 0.08,
	"fog_density": 0.0038,
	"fog_aerial_perspective": 0.30,
	"volumetric_fog_density": 0.011,
	"volumetric_fog_albedo": Color(0.32, 0.22, 0.28),
	"volumetric_fog_emission": Color(0.0025, 0.0012, 0.0028),
	"volumetric_fog_anisotropy": 0.50,
	"adjustment_contrast": 1.13,
	"adjustment_saturation": 1.12,
}

var volcanic: bool = false
var blend: float = 0.0
var follow_target: Node3D

var _env: Environment
var _dusk_sky: Sky
var _eclipse_sky: Sky
var _dusk_env: Dictionary = {}
var _sun: DirectionalLight3D
var _sun_color: Color
var _sun_energy: float = 0.0
var _eclipse_light: DirectionalLight3D
var _cloud_mat: ShaderMaterial
var _cloud_lit: Color
var _cloud_shadow: Color
var _leaves: GPUParticles3D
var _root: Node3D
var _fissure_mat: ShaderMaterial
var _shards: Array[Node3D] = []
var _vents: Array[OmniLight3D] = []
var _emitters: Array[GPUParticles3D] = []
var _sky_particles: Array[GPUParticles3D] = []
var _clock: float = 0.0

func setup(env: Environment, sun: DirectionalLight3D, cloud_mat: ShaderMaterial, leaves: GPUParticles3D, arenas: Array[Vector3]) -> void:
	_env = env
	_sun = sun
	_sun_color = sun.light_color
	_sun_energy = sun.light_energy
	_dusk_sky = env.sky
	for property: String in ECLIPSE_ENV:
		_dusk_env[property] = env.get(property)
	_cloud_mat = cloud_mat
	_cloud_lit = _shader_color(cloud_mat, "cloud_lit")
	_cloud_shadow = _shader_color(cloud_mat, "cloud_shadow")
	_leaves = leaves

	_eclipse_sky = Sky.new()
	var sky_mat := ShaderMaterial.new()
	sky_mat.shader = SKY_SHADER
	sky_mat.set_shader_parameter("eclipse_dir", ECLIPSE_DIR)
	_eclipse_sky.sky_material = sky_mat

	# Low crimson back light pouring out of the eclipse: carves rims on hero, boss and pagoda
	_eclipse_light = DirectionalLight3D.new()
	_eclipse_light.name = "EclipseRimLight"
	_eclipse_light.light_color = Color(1.0, 0.44, 0.22)
	_eclipse_light.light_energy = 0.0
	_eclipse_light.light_volumetric_fog_energy = 0.40
	_eclipse_light.shadow_bias = 0.04
	_eclipse_light.shadow_normal_bias = 1.2
	_eclipse_light.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS
	_eclipse_light.directional_shadow_max_distance = 90.0
	_eclipse_light.visible = false
	add_child(_eclipse_light)
	_eclipse_light.look_at_from_position(Vector3.ZERO, -ECLIPSE_DIR, Vector3.UP)

	_root = Node3D.new()
	_root.name = "VolcanicSet"
	_root.visible = false
	add_child(_root)
	_fissure_mat = ShaderMaterial.new()
	_fissure_mat.shader = FISSURE_SHADER
	for i in range(arenas.size()):
		_build_arena(arenas[i], 100 + i)
	_build_sky_particles()

func _shader_color(mat: ShaderMaterial, property: String) -> Color:
	var value: Variant = mat.get_shader_parameter(property)
	if value == null:
		value = RenderingServer.shader_get_parameter_default(mat.shader.get_rid(), property)
	if value is Vector3:
		var v: Vector3 = value
		return Color(v.x, v.y, v.z)
	return value if value is Color else Color.WHITE

func toggle() -> void:
	set_volcanic(not volcanic)

func set_volcanic(active: bool, instant: bool = false) -> void:
	volcanic = active
	if instant:
		blend = 1.0 if active else 0.0
		_apply()
	preset_changed.emit(active)

func _process(delta: float) -> void:
	_clock += delta
	var goal := 1.0 if volcanic else 0.0
	if blend != goal:
		blend = move_toward(blend, goal, delta / TRANSITION_TIME)
		_apply()
	if blend <= 0.0:
		return
	if is_instance_valid(follow_target):
		for p in _sky_particles:
			p.global_position = follow_target.global_position + Vector3.UP * 3.5
	for i in range(_vents.size()):
		var flicker := 0.82 + 0.13 * sin(_clock * 5.3 + float(i) * 1.9) + 0.08 * sin(_clock * 12.7 + float(i))
		_vents[i].light_energy = 4.6 * smoothstep(0.35, 1.0, blend) * flicker

func _apply() -> void:
	var w := blend * blend * (3.0 - 2.0 * blend)
	for property: String in ECLIPSE_ENV:
		_env.set(property, lerp(_dusk_env[property], ECLIPSE_ENV[property], w))
	# The sky is swapped at the darkest point of a short dimming
	_env.sky = _eclipse_sky if blend >= 0.5 else _dusk_sky
	_env.background_energy_multiplier = lerpf(1.0, 0.12, 1.0 - absf(blend * 2.0 - 1.0))

	_sun.light_color = _sun_color.lerp(Color(0.52, 0.40, 0.72), w)
	_sun.light_energy = lerpf(_sun_energy, 0.72, w)
	_sun.shadow_enabled = blend < 0.5
	_eclipse_light.visible = blend > 0.0
	_eclipse_light.light_energy = 1.65 * w
	_eclipse_light.shadow_enabled = blend >= 0.5
	_cloud_mat.set_shader_parameter("cloud_lit", _cloud_lit.lerp(Color(0.42, 0.10, 0.07), w))
	_cloud_mat.set_shader_parameter("cloud_shadow", _cloud_shadow.lerp(Color(0.06, 0.03, 0.05), w))
	_leaves.amount_ratio = lerpf(1.0, 0.25, w)

	_root.visible = blend > 0.0
	_fissure_mat.set_shader_parameter("activation", smoothstep(0.15, 1.0, blend))
	for shard in _shards:
		shard.position.y = lerpf(-3.2, 0.0, ease(clampf((blend - 0.2) / 0.8, 0.0, 1.0), 0.4))
	for p in _emitters + _sky_particles:
		p.emitting = blend > 0.25

# --- Volcanic set dressing --------------------------------------------------

func _build_arena(center: Vector3, set_seed: int) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = set_seed
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var ring: Array[Vector2] = []
	var segments := 96
	for i in range(segments + 1):
		var a := TAU * float(i) / float(segments)
		var r := 8.6 + sin(a * 3.0 + rng.seed) * 0.7 + sin(a * 7.0) * 0.3
		ring.append(Vector2(center.x + cos(a) * r, center.z + sin(a) * r))
	_strip(st, ring, 1.75)
	# Branches running away from the arena
	for i in range(7):
		var a := TAU * (float(i) + rng.randf_range(-0.25, 0.25)) / 7.0
		var branch: Array[Vector2] = []
		var steps := 22
		var bend := rng.randf_range(-0.5, 0.5)
		for s in range(steps + 1):
			var t := float(s) / float(steps)
			var r := lerpf(8.4, 19.0, t)
			var ang := a + bend * t * t + sin(t * 9.0 + float(i)) * 0.05
			branch.append(Vector2(center.x + cos(ang) * r, center.z + sin(ang) * r))
		_strip(st, branch, 1.25)
	st.generate_normals()
	var fissure := MeshInstance3D.new()
	fissure.mesh = st.commit()
	fissure.material_override = _fissure_mat
	fissure.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_root.add_child(fissure)

	var obsidian := ShaderMaterial.new()
	obsidian.shader = OBSIDIAN_SHADER
	var kit := MeshKit.new(set_seed)
	for i in range(11):
		var a := TAU * (float(i) + rng.randf_range(-0.3, 0.3)) / 11.0
		# Keep the approach stairs clear of obstacles
		if absf(cos(a)) < 0.42:
			continue
		var r := rng.randf_range(9.6, 11.2)
		var x := center.x + cos(a) * r
		var z := center.z + sin(a) * r
		var ground := TerrainMath.get_surface_height(x, z)
		for k in range(4):
			var tall := rng.randf_range(0.7, 2.5) * (1.0 if k == 0 else 0.6)
			var base := Vector3(x + rng.randf_range(-0.6, 0.6), ground - 0.4, z + rng.randf_range(-0.6, 0.6))
			var lean := Vector3(cos(a) * rng.randf_range(0.1, 0.8), tall + 0.4, sin(a) * rng.randf_range(0.1, 0.8))
			kit.spike(base, base + lean, rng.randf_range(0.18, 0.42), Vector3.ZERO, Color(0.32, 0.0, 0.2, 1.0), MeshKit.HORN, 6)
		if i % 2 == 0:
			_build_vent(Vector3(center.x + cos(a) * 8.6, 0.0, center.z + sin(a) * 8.6))
	var shards := MeshInstance3D.new()
	shards.mesh = kit.commit()
	shards.material_override = obsidian
	_root.add_child(shards)
	_shards.append(shards)

## Appends a terrain-hugging ribbon following a flat path.
func _strip(st: SurfaceTool, path: Array[Vector2], half_width: float) -> void:
	var cols := 6
	var rows: Array[PackedVector3Array] = []
	for i in range(path.size()):
		var dir := (path[mini(i + 1, path.size() - 1)] - path[maxi(i - 1, 0)]).normalized()
		var side := Vector2(-dir.y, dir.x)
		var line := PackedVector3Array()
		for c in range(cols + 1):
			var p := path[i] + side * lerpf(-half_width, half_width, float(c) / float(cols))
			line.append(Vector3(p.x, TerrainMath.get_surface_height(p.x, p.y) + 0.045, p.y))
		rows.append(line)
	for i in range(path.size() - 1):
		for c in range(cols):
			var quad: Array[Vector3] = [rows[i][c], rows[i][c + 1], rows[i + 1][c + 1], rows[i + 1][c]]
			var v0 := float(c) / float(cols)
			var v1 := float(c + 1) / float(cols)
			var u0 := float(i) / float(path.size() - 1)
			var u1 := float(i + 1) / float(path.size() - 1)
			var uvs: Array[Vector2] = [Vector2(u0, v0), Vector2(u0, v1), Vector2(u1, v1), Vector2(u1, v0)]
			for k: int in [0, 2, 1, 0, 3, 2]:
				st.set_uv(uvs[k])
				st.add_vertex(quad[k])

func _build_vent(pos: Vector3) -> void:
	var at := Vector3(pos.x, TerrainMath.get_surface_height(pos.x, pos.z), pos.z)
	var light := OmniLight3D.new()
	light.position = at + Vector3.UP * 0.8
	light.light_color = Color(1.0, 0.34, 0.08)
	light.light_energy = 0.0
	light.omni_range = 7.5
	light.omni_attenuation = 1.3
	light.light_volumetric_fog_energy = 2.4
	_root.add_child(light)
	_vents.append(light)

	var fountain := _mote_particles(26, 2.4, Vector3(0.45, 0.05, 0.45), Vector2(0.055, 0.055), _ember_ramp())
	var pm := fountain.process_material as ParticleProcessMaterial
	pm.initial_velocity_min = 0.8
	pm.initial_velocity_max = 2.6
	pm.gravity = Vector3(0.0, 0.5, 0.0)
	fountain.position = at
	_root.add_child(fountain)
	_emitters.append(fountain)

func _build_sky_particles() -> void:
	var embers := _mote_particles(320, 6.0, Vector3(15.0, 5.0, 15.0), Vector2(0.050, 0.050), _ember_ramp())
	embers.name = "FloatingEmbers"
	var epm := embers.process_material as ParticleProcessMaterial
	epm.initial_velocity_min = 0.2
	epm.initial_velocity_max = 0.9
	epm.gravity = Vector3(0.14, 0.10, 0.06)
	embers.visibility_aabb = AABB(Vector3(-24, -10, -24), Vector3(48, 28, 48))
	_root.add_child(embers)
	_sky_particles.append(embers)

	var ash_ramp := Gradient.new()
	ash_ramp.colors = PackedColorArray([Color(0.34, 0.28, 0.28, 0.0), Color(0.34, 0.28, 0.28, 0.75), Color(0.22, 0.18, 0.18, 0.0)])
	ash_ramp.offsets = PackedFloat32Array([0.0, 0.2, 1.0])
	var ash := _mote_particles(380, 8.0, Vector3(17.0, 6.0, 17.0), Vector2(0.050, 0.034), ash_ramp, false)
	ash.name = "DriftingAsh"
	var apm := ash.process_material as ParticleProcessMaterial
	apm.direction = Vector3(0.6, -0.5, 0.3)
	apm.initial_velocity_min = 0.2
	apm.initial_velocity_max = 0.7
	apm.gravity = Vector3(0.05, -0.09, 0.03)
	apm.angle_min = -180.0
	apm.angle_max = 180.0
	ash.visibility_aabb = AABB(Vector3(-24, -14, -24), Vector3(48, 28, 48))
	_root.add_child(ash)
	_sky_particles.append(ash)

func _ember_ramp() -> Gradient:
	var ramp := Gradient.new()
	ramp.colors = PackedColorArray([Color(4.0, 1.8, 0.5, 0.0), Color(4.2, 1.3, 0.20, 1.0), Color(1.2, 0.10, 0.01, 0.0)])
	ramp.offsets = PackedFloat32Array([0.0, 0.22, 1.0])
	return ramp

func _mote_particles(amount: int, life: float, extents: Vector3, quad_size: Vector2, ramp: Gradient, glowing: bool = true) -> GPUParticles3D:
	var pm := ParticleProcessMaterial.new()
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	pm.emission_box_extents = extents
	pm.direction = Vector3.UP
	pm.spread = 40.0
	pm.turbulence_enabled = true
	pm.turbulence_noise_strength = 0.9
	pm.turbulence_noise_scale = 3.0
	pm.scale_min = 0.45
	pm.scale_max = 1.3
	var ramp_tex := GradientTexture1D.new()
	ramp_tex.gradient = ramp
	ramp_tex.use_hdr = true
	pm.color_ramp = ramp_tex

	var disc := Gradient.new()
	disc.set_color(0, Color(1, 1, 1, 1))
	disc.set_color(1, Color(1, 1, 1, 0))
	disc.add_point(0.55, Color(1, 1, 1, 0.65))
	var tex := GradientTexture2D.new()
	tex.gradient = disc
	tex.fill = GradientTexture2D.FILL_RADIAL
	tex.fill_from = Vector2(0.5, 0.5)
	tex.fill_to = Vector2(1.0, 0.5)
	tex.width = 32
	tex.height = 32

	var mat := StandardMaterial3D.new()
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED if glowing else BaseMaterial3D.SHADING_MODE_PER_VERTEX
	mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD if glowing else BaseMaterial3D.BLEND_MODE_MIX
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	mat.vertex_color_use_as_albedo = true
	# Motes drifting right in front of the lens would read as large white discs
	mat.distance_fade_mode = BaseMaterial3D.DISTANCE_FADE_PIXEL_ALPHA
	mat.distance_fade_min_distance = 0.8
	mat.distance_fade_max_distance = 3.2
	mat.albedo_texture = tex
	mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	var quad := QuadMesh.new()
	quad.size = quad_size
	quad.material = mat

	var p := GPUParticles3D.new()
	p.amount = amount
	p.lifetime = life
	p.preprocess = life * 0.8
	p.emitting = false
	p.process_material = pm
	p.draw_pass_1 = quad
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	p.visibility_aabb = AABB(Vector3(-4, -2, -4), Vector3(8, 9, 8))
	return p
