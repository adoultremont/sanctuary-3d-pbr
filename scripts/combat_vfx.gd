extends Node3D
## Modular combat VFX: crescent weapon trails, impact flares, GPU sparks, molten shockwaves,
## telegraph decals, energy domes, god-ray shafts and floating combat text.

const SLASH_SHADER := preload("res://shaders/slash_trail.gdshader")
const GROUND_SHADER := preload("res://shaders/ground_fx.gdshader")
const FLAME_RING_SHADER := preload("res://shaders/shockwave_ring.gdshader")
const DOME_SHADER := preload("res://shaders/energy_dome.gdshader")
const SHAFT_SHADER := preload("res://shaders/light_shaft.gdshader")
const FLARE_SHADER := preload("res://shaders/impact_flare.gdshader")
const MeshKit := preload("res://scripts/magma_oni_mesh.gd")

## Accent colour of every hero's weapon trail
const HERO_COLORS := {
	"ronin": Color(0.26, 0.74, 1.0),
	"sasuke": Color(0.34, 0.52, 1.0),
	"erza": Color(0.62, 0.82, 1.0),
	"naruto": Color(1.0, 0.48, 0.07),
	"luffy": Color(1.0, 0.56, 0.12),
	"escanor": Color(1.0, 0.62, 0.14),
	"shanks": Color(1.0, 0.09, 0.10),
	"itachi": Color(0.95, 0.05, 0.12),
	"acnologia": Color(0.92, 0.10, 0.26),
	"natsu": Color(1.0, 0.27, 0.03),
	"shinra": Color(1.0, 0.33, 0.05),
	"meliodas": Color(0.56, 0.20, 1.0),
	"kaito": Color(0.12, 0.95, 0.56),
	"diane": Color(0.74, 0.30, 1.0),
}
const MOLTEN := Color(1.0, 0.36, 0.06)

const DANGER_CIRCLE := 0
const DANGER_SECTOR := 1
const MOLTEN_WAVE := 2

## A live effect. `hold` pins its progress (0..1) for showcase captures.
class Fx extends RefCounted:
	var node: Node3D
	var life: float = 1.0
	var age: float = 0.0
	var hold: float = -1.0
	var step: Callable = Callable()

	func progress() -> float:
		return hold if hold >= 0.0 else clampf(age / life, 0.0, 1.0)

	func kill() -> void:
		hold = -1.0
		age = life

var _live: Array[Fx] = []
var _spark_texture: GradientTexture2D
var _soft_texture: GradientTexture2D
var _debris_mesh: ArrayMesh

func _ready() -> void:
	_spark_texture = _radial_texture(1.0)
	_soft_texture = _radial_texture(0.55)
	var kit := MeshKit.new(77)
	kit.rock(Vector3.ZERO, Vector3(0.13, 0.10, 0.11), Color(0.12, 0.0, 0.0, 1.0), 0.16)
	_debris_mesh = kit.commit()
	var debris_mat := StandardMaterial3D.new()
	debris_mat.albedo_color = Color(0.055, 0.045, 0.045)
	debris_mat.roughness = 0.55
	debris_mat.emission_enabled = true
	debris_mat.emission = Color(1.0, 0.16, 0.01)
	debris_mat.emission_energy_multiplier = 0.28
	_debris_mesh.surface_set_material(0, debris_mat)

func _process(delta: float) -> void:
	for i in range(_live.size() - 1, -1, -1):
		var fx := _live[i]
		if not is_instance_valid(fx.node):
			_live.remove_at(i)
			continue
		fx.age += delta
		if fx.step.is_valid():
			fx.step.call(fx.progress())
		if fx.hold < 0.0 and fx.age >= fx.life:
			fx.node.queue_free()
			_live.remove_at(i)

func clear_all() -> void:
	for fx in _live:
		if is_instance_valid(fx.node):
			fx.node.queue_free()
	_live.clear()

func hero_color(hero_id: String) -> Color:
	return HERO_COLORS.get(hero_id, Color(1.0, 0.78, 0.38)) as Color

func _track(node: Node3D, world_xform: Transform3D, life: float, step: Callable) -> Fx:
	add_child(node)
	node.global_transform = world_xform
	var fx := Fx.new()
	fx.node = node
	fx.life = life
	fx.step = step
	_live.append(fx)
	if step.is_valid():
		step.call(0.0)
	return fx

func _shader_mesh(mesh: Mesh, shader: Shader) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var mat := ShaderMaterial.new()
	mat.shader = shader
	mi.material_override = mat
	return mi

func _radial_texture(core: float) -> GradientTexture2D:
	var grad := Gradient.new()
	grad.set_color(0, Color(1, 1, 1, 1))
	grad.set_color(1, Color(1, 1, 1, 0))
	grad.add_point(0.5, Color(1, 1, 1, 0.42 * core))
	var tex := GradientTexture2D.new()
	tex.gradient = grad
	tex.fill = GradientTexture2D.FILL_RADIAL
	tex.fill_from = Vector2(0.5, 0.5)
	tex.fill_to = Vector2(1.0, 0.5)
	tex.width = 64
	tex.height = 64
	return tex

# --- Weapon trails ----------------------------------------------------------

## Curved crescent ribbon lying in the local XZ plane, swung around -Z.
func _crescent_mesh(radius: float, arc: float, width: float, lift: float) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var segs := 48
	var rows := 6
	var points: Array[PackedVector3Array] = []
	for s in range(segs + 1):
		var t := float(s) / float(segs)
		var ang := lerpf(arc * 0.5, -arc * 0.5, t)
		var taper := pow(sin(PI * clampf(t * 0.92 + 0.04, 0.0, 1.0)), 0.75)
		var line := PackedVector3Array()
		for r in range(rows + 1):
			var v := float(r) / float(rows)
			var rad := radius - width * taper * (1.0 - v)
			# Cupped cross-section so the ribbon never vanishes when seen edge-on
			var cup := sin(v * PI * 0.5) * lift * taper + sin(t * PI) * lift * 0.6
			line.append(Vector3(-sin(ang) * rad, cup, -cos(ang) * rad))
		points.append(line)
	for s in range(segs):
		for r in range(rows):
			var u0 := float(s) / float(segs)
			var u1 := float(s + 1) / float(segs)
			var v0 := float(r) / float(rows)
			var v1 := float(r + 1) / float(rows)
			var quad: Array[Vector3] = [points[s][r], points[s + 1][r], points[s + 1][r + 1], points[s][r + 1]]
			var uvs: Array[Vector2] = [Vector2(u0, v0), Vector2(u1, v0), Vector2(u1, v1), Vector2(u0, v1)]
			for k: int in [0, 1, 2, 0, 2, 3]:
				st.set_uv(uvs[k])
				st.add_vertex(quad[k])
	st.generate_normals()
	return st.commit()

## `roll` tilts the swing plane around the facing axis, `reverse` mirrors its direction.
func spawn_slash(origin: Vector3, facing: Basis, color: Color, radius: float = 1.9, arc_deg: float = 165.0, width: float = 0.75, roll_deg: float = 25.0, reverse: bool = false, life: float = 0.34, intensity: float = 2.6) -> Fx:
	var mi := _shader_mesh(_crescent_mesh(radius, deg_to_rad(arc_deg), width, width * 0.32), SLASH_SHADER)
	var mat := mi.material_override as ShaderMaterial
	mat.set_shader_parameter("glow_color", color)
	mat.set_shader_parameter("core_color", color.lerp(Color(1.0, 0.98, 0.94), 0.78))
	mat.set_shader_parameter("seed", randf() * 20.0)
	mat.set_shader_parameter("intensity", intensity)
	var swing := facing.orthonormalized() * Basis(Vector3.BACK, deg_to_rad(roll_deg))
	if reverse:
		swing = swing * Basis.from_scale(Vector3(-1.0, 1.0, 1.0))
	return _track(mi, Transform3D(swing, origin), life, func(t: float) -> void:
		mat.set_shader_parameter("progress", t))

# --- Impacts ----------------------------------------------------------------

func spawn_flare(pos: Vector3, color: Color, size: float = 1.2, life: float = 0.18) -> Fx:
	var quad := QuadMesh.new()
	quad.size = Vector2(2.0, 2.0)
	var mi := _shader_mesh(quad, FLARE_SHADER)
	mi.extra_cull_margin = 4.0
	var mat := mi.material_override as ShaderMaterial
	mat.set_shader_parameter("glow_color", color)
	mat.set_shader_parameter("core_color", color.lerp(Color.WHITE, 0.75))
	mat.set_shader_parameter("seed", randf() * TAU)
	return _track(mi, Transform3D(Basis.IDENTITY, pos), life, func(t: float) -> void:
		mi.scale = Vector3.ONE * size * lerpf(0.55, 1.15, ease(t, 0.35))
		mat.set_shader_parameter("progress", t))

func spawn_light(pos: Vector3, color: Color, energy: float, reach: float = 6.0, life: float = 0.14) -> Fx:
	var light := OmniLight3D.new()
	light.light_color = color
	light.omni_range = reach
	light.omni_attenuation = 1.3
	light.light_volumetric_fog_energy = 1.6
	return _track(light, Transform3D(Basis.IDENTITY, pos), life, func(t: float) -> void:
		light.light_energy = energy * pow(1.0 - t, 1.5))

func _particles(amount: int, life: float, process_mat: ParticleProcessMaterial, mesh: Mesh) -> GPUParticles3D:
	var p := GPUParticles3D.new()
	p.amount = amount
	p.lifetime = life
	p.one_shot = true
	p.explosiveness = 0.94
	p.randomness = 0.35
	p.process_material = process_mat
	p.draw_pass_1 = mesh
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	p.visibility_aabb = AABB(Vector3(-14, -8, -14), Vector3(28, 20, 28))
	return p

func _ramp(colors: Array[Color], offsets: Array[float]) -> GradientTexture1D:
	var grad := Gradient.new()
	grad.colors = PackedColorArray(colors)
	grad.offsets = PackedFloat32Array(offsets)
	var tex := GradientTexture1D.new()
	tex.gradient = grad
	tex.use_hdr = true
	return tex

## Bright streaks stretched along their own velocity.
func spawn_sparks(pos: Vector3, dir: Vector3, color: Color, amount: int = 36, power: float = 7.0, spread: float = 55.0, life: float = 0.55, streak: float = 0.34) -> Fx:
	var pm := ParticleProcessMaterial.new()
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
	pm.emission_sphere_radius = 0.08
	pm.direction = dir.normalized() if dir.length_squared() > 0.001 else Vector3.UP
	pm.spread = spread
	pm.initial_velocity_min = power * 0.35
	pm.initial_velocity_max = power
	pm.gravity = Vector3(0.0, -9.0, 0.0)
	pm.damping_min = 1.0
	pm.damping_max = 3.5
	pm.scale_min = 0.45
	pm.scale_max = 1.0
	var hot := color.lerp(Color(1.0, 0.95, 0.82), 0.65)
	pm.color_ramp = _ramp([Color(hot.r * 4.5, hot.g * 4.5, hot.b * 4.5, 1.0), Color(color.r * 3.6, color.g * 3.6, color.b * 3.6, 0.95), Color(color.r, color.g * 0.4, color.b * 0.4, 0.0)], [0.0, 0.45, 1.0])
	var quad := QuadMesh.new()
	quad.size = Vector2(0.026, streak)
	quad.material = _additive_particle_material(_spark_texture, false)
	var p := _particles(amount, life, pm, quad)
	p.transform_align = GPUParticles3D.TRANSFORM_ALIGN_Z_BILLBOARD_Y_TO_VELOCITY
	var fx := _track(p, Transform3D(Basis.IDENTITY, pos), life * 1.7, Callable())
	p.restart()
	return fx

func spawn_embers(pos: Vector3, amount: int, extent: float, rise: float, life: float = 2.2) -> Fx:
	var pm := ParticleProcessMaterial.new()
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
	pm.emission_sphere_radius = extent
	pm.direction = Vector3.UP
	pm.spread = 80.0
	pm.initial_velocity_min = rise * 0.3
	pm.initial_velocity_max = rise
	pm.gravity = Vector3(0.0, 0.8, 0.0)
	pm.damping_min = 0.8
	pm.damping_max = 2.4
	pm.turbulence_enabled = true
	pm.turbulence_noise_strength = 1.6
	pm.turbulence_noise_scale = 2.2
	pm.scale_min = 0.35
	pm.scale_max = 1.25
	pm.color_ramp = _ramp([Color(5.0, 3.1, 1.2, 1.0), Color(4.0, 1.0, 0.12, 1.0), Color(0.8, 0.05, 0.01, 0.0)], [0.0, 0.4, 1.0])
	var quad := QuadMesh.new()
	quad.size = Vector2(0.075, 0.075)
	quad.material = _additive_particle_material(_spark_texture, true)
	var p := _particles(amount, life, pm, quad)
	var fx := _track(p, Transform3D(Basis.IDENTITY, pos), life * 1.4, Callable())
	p.restart()
	return fx

func spawn_debris(pos: Vector3, amount: int, power: float) -> Fx:
	var pm := ParticleProcessMaterial.new()
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_RING
	pm.emission_ring_axis = Vector3.UP
	pm.emission_ring_radius = 0.9
	pm.emission_ring_inner_radius = 0.2
	pm.emission_ring_height = 0.2
	pm.direction = Vector3.UP
	pm.spread = 48.0
	pm.initial_velocity_min = power * 0.4
	pm.initial_velocity_max = power
	pm.gravity = Vector3(0.0, -13.0, 0.0)
	pm.angular_velocity_min = -420.0
	pm.angular_velocity_max = 420.0
	pm.particle_flag_rotate_y = true
	pm.scale_min = 0.45
	pm.scale_max = 1.9
	var shrink := CurveTexture.new()
	var curve := Curve.new()
	curve.add_point(Vector2(0.0, 1.0))
	curve.add_point(Vector2(0.75, 0.9))
	curve.add_point(Vector2(1.0, 0.0))
	shrink.curve = curve
	pm.scale_curve = shrink
	var p := _particles(amount, 1.25, pm, _debris_mesh)
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	var fx := _track(p, Transform3D(Basis.IDENTITY, pos), 1.7, Callable())
	p.restart()
	return fx

func spawn_dust(pos: Vector3, amount: int, extent: float, power: float, tint: Color = Color(0.20, 0.14, 0.12, 0.42)) -> Fx:
	var pm := ParticleProcessMaterial.new()
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_RING
	pm.emission_ring_axis = Vector3.UP
	pm.emission_ring_radius = extent
	pm.emission_ring_inner_radius = extent * 0.3
	pm.emission_ring_height = 0.15
	pm.direction = Vector3.UP
	pm.spread = 70.0
	pm.radial_velocity_min = power * 0.4
	pm.radial_velocity_max = power
	pm.initial_velocity_min = power * 0.15
	pm.initial_velocity_max = power * 0.5
	pm.gravity = Vector3(0.0, 0.25, 0.0)
	pm.damping_min = 1.5
	pm.damping_max = 3.0
	pm.angle_min = -180.0
	pm.angle_max = 180.0
	pm.scale_min = 0.7
	pm.scale_max = 1.9
	var clear_tint := Color(tint.r, tint.g, tint.b, 0.0)
	pm.color_ramp = _ramp([clear_tint, tint, clear_tint], [0.0, 0.16, 1.0])
	var quad := QuadMesh.new()
	quad.size = Vector2(1.5, 1.5)
	var mat := StandardMaterial3D.new()
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_PER_VERTEX
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	mat.vertex_color_use_as_albedo = true
	mat.albedo_texture = _soft_texture
	mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	mat.proximity_fade_enabled = true
	mat.proximity_fade_distance = 0.6
	quad.material = mat
	var p := _particles(amount, 1.6, pm, quad)
	var fx := _track(p, Transform3D(Basis.IDENTITY, pos), 2.3, Callable())
	p.restart()
	return fx

func _additive_particle_material(tex: Texture2D, billboard: bool) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.vertex_color_use_as_albedo = true
	mat.albedo_texture = tex
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	mat.disable_receive_shadows = true
	mat.disable_fog = true
	if billboard:
		mat.distance_fade_mode = BaseMaterial3D.DISTANCE_FADE_PIXEL_ALPHA
		mat.distance_fade_min_distance = 0.6
		mat.distance_fade_max_distance = 2.4
		mat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	return mat

## Weapon connecting with the boss: flare, streaks, embers and a short local light flash.
func spawn_hit(pos: Vector3, dir: Vector3, color: Color, weight: float = 1.0) -> void:
	spawn_flare(pos, color, 0.9 + weight * 0.75, 0.16 + weight * 0.05)
	spawn_sparks(pos, dir + Vector3.UP * 0.35, MOLTEN.lerp(color, 0.35), int(26.0 + weight * 26.0), 6.0 + weight * 3.5, 52.0)
	spawn_embers(pos, int(8.0 + weight * 10.0), 0.18, 2.6, 1.1)
	spawn_light(pos, color.lerp(MOLTEN, 0.35), 7.0 + weight * 7.0, 5.5 + weight * 1.5, 0.12 + weight * 0.03)

func spawn_guard_burst(pos: Vector3, dir: Vector3) -> void:
	var steel := Color(0.52, 0.92, 1.0)
	spawn_flare(pos, steel, 1.35, 0.2)
	spawn_sparks(pos, dir + Vector3.UP * 0.4, Color(1.0, 0.80, 0.36), 46, 8.0, 68.0, 0.5)
	spawn_light(pos, steel, 11.0, 6.0, 0.16)

# --- Ground effects ---------------------------------------------------------

func _ground_decal(mode: int, center: Vector3, radius: float, half_height: float) -> MeshInstance3D:
	var box := BoxMesh.new()
	box.size = Vector3(radius * 2.0, half_height * 2.0, radius * 2.0)
	var mi := _shader_mesh(box, GROUND_SHADER)
	var mat := mi.material_override as ShaderMaterial
	mat.render_priority = -1
	mat.set_shader_parameter("mode", mode)
	mat.set_shader_parameter("fx_center", center)
	mat.set_shader_parameter("radius", radius)
	mat.set_shader_parameter("half_height", half_height)
	return mi

func spawn_danger_circle(center: Vector3, radius: float, duration: float) -> Fx:
	return _spawn_danger(DANGER_CIRCLE, center, radius, 0.0, PI, duration)

func spawn_danger_sector(center: Vector3, yaw: float, radius: float, half_arc: float, duration: float) -> Fx:
	return _spawn_danger(DANGER_SECTOR, center, radius, yaw, half_arc, duration)

func _spawn_danger(mode: int, center: Vector3, radius: float, yaw: float, half_arc: float, duration: float) -> Fx:
	var mi := _ground_decal(mode, center, radius, 1.5)
	var mat := mi.material_override as ShaderMaterial
	mat.set_shader_parameter("fx_yaw", yaw)
	mat.set_shader_parameter("half_arc", half_arc)
	return _track(mi, Transform3D(Basis.IDENTITY, center), duration, func(t: float) -> void:
		mat.set_shader_parameter("progress", t)
		mat.set_shader_parameter("opacity", smoothstep(0.0, 0.12, t)))

## Re-aims a sector telegraph while the boss is still tracking its target.
func aim_danger(fx: Fx, center: Vector3, yaw: float) -> void:
	if fx == null or not is_instance_valid(fx.node):
		return
	fx.node.global_position = center
	var mat := (fx.node as MeshInstance3D).material_override as ShaderMaterial
	mat.set_shader_parameter("fx_center", center)
	mat.set_shader_parameter("fx_yaw", yaw)

## Expanding molten front: projected cracks on the ground plus a curtain of flame. Returns both layers.
func spawn_shockwave(center: Vector3, radius: float, duration: float, flame_height: float = 1.5) -> Array[Fx]:
	var decal := _ground_decal(MOLTEN_WAVE, center, radius * 1.12, 1.6)
	var decal_mat := decal.material_override as ShaderMaterial
	var ground := _track(decal, Transform3D(Basis.IDENTITY, center), duration * 1.45, func(t: float) -> void:
		decal_mat.set_shader_parameter("progress", clampf(t * 1.45 * 0.893, 0.0, 1.0)))

	var ring := _shader_mesh(_flame_ring_mesh(), FLAME_RING_SHADER)
	ring.extra_cull_margin = radius
	var ring_mat := ring.material_override as ShaderMaterial
	ring_mat.set_shader_parameter("height_map", _terrain_patch(center, radius))
	ring_mat.set_shader_parameter("height_extent", radius)
	var wall := _track(ring, Transform3D(Basis.IDENTITY, center), duration, func(t: float) -> void:
		var r := maxf(radius * t, 0.1)
		ring.scale = Vector3(r, flame_height * (0.55 + 0.45 * sin(PI * minf(t * 1.25, 1.0))), r)
		ring_mat.set_shader_parameter("progress", t))
	return [ground, wall]

## Terrain heights relative to the centre, sampled on a small grid of the given half size.
func _terrain_patch(center: Vector3, extent: float) -> ImageTexture:
	const CELLS := 32
	var img := Image.create(CELLS, CELLS, false, Image.FORMAT_RF)
	for row in range(CELLS):
		for col in range(CELLS):
			var x := center.x + ((float(col) + 0.5) / float(CELLS) * 2.0 - 1.0) * extent
			var z := center.z + ((float(row) + 0.5) / float(CELLS) * 2.0 - 1.0) * extent
			img.set_pixel(col, row, Color(TerrainMath.get_surface_height(x, z) - center.y, 0.0, 0.0))
	return ImageTexture.create_from_image(img)

func _flame_ring_mesh() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var segs := 72
	var levels: Array[Vector3] = [Vector3(1.0, -0.25, 0.0), Vector3(1.03, 0.35, 0.5), Vector3(1.10, 1.0, 1.0)]
	for s in range(segs):
		var u0 := float(s) / float(segs)
		var u1 := float(s + 1) / float(segs)
		for l in range(levels.size() - 1):
			var lo := levels[l]
			var hi := levels[l + 1]
			var corners: Array[Vector2] = [Vector2(u0, 0.0), Vector2(u1, 0.0), Vector2(u1, 1.0), Vector2(u0, 1.0)]
			for k: int in [0, 1, 2, 0, 2, 3]:
				var corner := corners[k]
				var level := lo.lerp(hi, corner.y)
				var ang := corner.x * TAU
				st.set_uv(Vector2(corner.x, level.z))
				st.add_vertex(Vector3(cos(ang) * level.x, level.y, sin(ang) * level.x))
	st.generate_normals()
	return st.commit()

func spawn_dome(center: Vector3, radius: float, life: float, intensity: float = 2.0) -> Fx:
	var sphere := SphereMesh.new()
	sphere.radius = 1.0
	sphere.height = 2.0
	sphere.radial_segments = 48
	sphere.rings = 24
	var mi := _shader_mesh(sphere, DOME_SHADER)
	var mat := mi.material_override as ShaderMaterial
	mat.set_shader_parameter("intensity", intensity)
	return _track(mi, Transform3D(Basis.IDENTITY, center), life, func(t: float) -> void:
		mi.scale = Vector3.ONE * maxf(radius * ease(t, 0.42), 0.05)
		mat.set_shader_parameter("progress", t))

## Radial god-ray burst; shafts grow, slowly rotate and fade.
func spawn_light_shafts(center: Vector3, count: int, length: float, life: float) -> Fx:
	var root := Node3D.new()
	var mats: Array[ShaderMaterial] = []
	var quad := _shaft_mesh()
	for i in range(count):
		var golden := float(i) * 2.399963
		var elevation := lerpf(-0.15, 0.98, (float(i) + 0.5) / float(count))
		var flat_len := sqrt(maxf(1.0 - elevation * elevation, 0.0))
		var dir := Vector3(cos(golden) * flat_len, elevation, sin(golden) * flat_len)
		var side := dir.cross(Vector3.UP if absf(dir.y) < 0.95 else Vector3.RIGHT).normalized()
		for cross in range(2):
			var mi := _shader_mesh(quad, SHAFT_SHADER)
			var mat := mi.material_override as ShaderMaterial
			mat.set_shader_parameter("seed", float(i) * 1.37)
			mats.append(mat)
			var x_axis := side.rotated(dir, PI * 0.5 * float(cross))
			var reach := length * (0.65 + 0.35 * absf(sin(float(i) * 5.13)))
			mi.transform = Transform3D(Basis(x_axis * length * 0.16, dir * reach, x_axis.cross(dir)), Vector3.ZERO)
			root.add_child(mi)
	return _track(root, Transform3D(Basis.IDENTITY, center), life, func(t: float) -> void:
		root.scale = Vector3.ONE * lerpf(0.12, 1.0, ease(minf(t * 1.6, 1.0), 0.4))
		root.rotation.y = t * 0.7
		var glow := smoothstep(0.0, 0.10, t) * (1.0 - smoothstep(0.45, 1.0, t))
		for m in mats:
			m.set_shader_parameter("opacity", glow * 0.8))

func _shaft_mesh() -> ArrayMesh:
	# Narrow at the source (y = 0), wide at the far end (y = 1)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var rows := 8
	for r in range(rows):
		var v0 := float(r) / float(rows)
		var v1 := float(r + 1) / float(rows)
		var w0 := lerpf(0.10, 1.0, v0)
		var w1 := lerpf(0.10, 1.0, v1)
		var quad: Array[Vector3] = [Vector3(-w0, v0, 0.0), Vector3(w0, v0, 0.0), Vector3(w1, v1, 0.0), Vector3(-w1, v1, 0.0)]
		var uvs: Array[Vector2] = [Vector2(0.0, v0), Vector2(1.0, v0), Vector2(1.0, v1), Vector2(0.0, v1)]
		for k: int in [0, 1, 2, 0, 2, 3]:
			st.set_normal(Vector3.BACK)
			st.set_uv(uvs[k])
			st.add_vertex(quad[k])
	return st.commit()

## Embers sucked toward a point, used while the boss charges its nova.
func spawn_implosion(center: Vector3, radius: float, duration: float) -> Fx:
	var pm := ParticleProcessMaterial.new()
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE_SURFACE
	pm.emission_sphere_radius = radius
	pm.gravity = Vector3.ZERO
	pm.radial_velocity_min = -radius * 1.5
	pm.radial_velocity_max = -radius * 1.1
	pm.scale_min = 0.5
	pm.scale_max = 1.1
	pm.color_ramp = _ramp([Color(2.0, 0.3, 0.03, 0.0), Color(4.0, 1.1, 0.14, 1.0), Color(5.0, 3.0, 1.0, 0.0)], [0.0, 0.5, 1.0])
	var quad := QuadMesh.new()
	quad.size = Vector2(0.035, 0.42)
	quad.material = _additive_particle_material(_spark_texture, false)
	var p := _particles(110, 0.7, pm, quad)
	p.one_shot = false
	p.explosiveness = 0.0
	p.transform_align = GPUParticles3D.TRANSFORM_ALIGN_Z_BILLBOARD_Y_TO_VELOCITY
	return _track(p, Transform3D(Basis.IDENTITY, center), duration + 0.5, func(t: float) -> void:
		p.emitting = t < duration / (duration + 0.5) - 0.12)

# --- Floating text ----------------------------------------------------------

func spawn_text(pos: Vector3, text: String, color: Color, size: int = 64, life: float = 0.9) -> Fx:
	var label := Label3D.new()
	label.text = text
	label.font_size = size
	label.pixel_size = 0.0052
	label.outline_size = 14
	label.modulate = color
	label.outline_modulate = Color(0.05, 0.02, 0.02, 0.9)
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.no_depth_test = true
	label.render_priority = 4
	label.outline_render_priority = 3
	return _track(label, Transform3D(Basis.IDENTITY, pos), life, func(t: float) -> void:
		label.global_position = pos + Vector3.UP * ease(t, 0.4) * 0.75
		label.scale = Vector3.ONE * lerpf(1.45, 1.0, minf(t * 6.0, 1.0))
		var alpha := 1.0 - smoothstep(0.55, 1.0, t)
		label.modulate.a = alpha
		label.outline_modulate.a = alpha * 0.9)
