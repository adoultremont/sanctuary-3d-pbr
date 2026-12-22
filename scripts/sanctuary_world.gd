extends Node3D

const TerrainMath = preload("res://scripts/terrain_math.gd")
const PlayerController = preload("res://scripts/player_controller.gd")
const MagmaOni = preload("res://scripts/magma_oni_boss.gd")
const CombatVfx = preload("res://scripts/combat_vfx.gd")
const AtmosphereController = preload("res://scripts/atmosphere_controller.gd")
const HDRI_PATH := "res://assets/hdri/kiara_1_dawn_2k.hdr"

## Boss arenas: upper terrace in front of the pagoda, then the torii courtyard
const ARENAS: Array[Vector3] = [Vector3(0.0, 0.0, -13.5), Vector3(0.0, 0.0, 13.5)]
const ARENA_RADIUS := 4.6

var player: CharacterBody3D
var boss: MagmaOni
var combat_vfx: CombatVfx
var atmosphere: AtmosphereController
var lantern_lights: Array[OmniLight3D] = []
var lantern_base_energies: Array[float] = []
var time_acc: float = 0.0
var is_capture_mode: bool = false
var is_hero_capture_mode: bool = false
var is_naruto_capture_mode: bool = false
var is_naruto_shot4_only: bool = false
var is_batch1_capture_mode: bool = false
var is_batch2_capture_mode: bool = false
var is_batch3_capture_mode: bool = false
var is_showcase_capture_mode: bool = false
var is_opus5_capture_mode: bool = false
var opus5_shot_filter: int = 0
var capture_char_id: String = ""

func _ready() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg == "--capture":
			is_capture_mode = true
		elif arg == "--capture-hero":
			is_hero_capture_mode = true
		elif arg == "--capture-naruto":
			is_naruto_capture_mode = true
		elif arg == "--capture-naruto-shot4":
			is_naruto_shot4_only = true
		elif arg == "--capture-batch1":
			is_batch1_capture_mode = true
		elif arg == "--capture-batch2":
			is_batch2_capture_mode = true
		elif arg == "--capture-batch3":
			is_batch3_capture_mode = true
		elif arg == "--capture-showcase":
			is_showcase_capture_mode = true
		elif arg == "--capture-opus5-upgrade":
			is_opus5_capture_mode = true
		elif arg.begins_with("--opus5-shot="):
			opus5_shot_filter = int(arg.substr("--opus5-shot=".length()))
		elif arg.begins_with("--capture-char="):
			capture_char_id = arg.substr("--capture-char=".length())

	_setup_environment_and_sun()
	_build_terrain()
	_build_stone_steps()
	_build_pond_and_waterfall()
	_place_sanctuary_architecture()
	_place_stone_lanterns()
	_place_polyhaven_rocks_and_ferns()
	_place_trees()
	_build_wind_grass()
	_build_clouds_and_particles()
	_spawn_player()
	_setup_combat_systems()

	if is_capture_mode:
		call_deferred("_run_capture_sequence")
	elif is_hero_capture_mode:
		call_deferred("_run_hero_capture_sequence", "ronin", "res://captures/hero", "hero")
	elif is_naruto_capture_mode:
		call_deferred("_run_hero_capture_sequence", "naruto", "res://captures/naruto", "naruto", false)
	elif is_naruto_shot4_only:
		call_deferred("_run_hero_capture_sequence", "naruto", "res://captures/naruto", "naruto", true)
	elif is_batch1_capture_mode:
		call_deferred("_run_roster_capture_sequence", ["luffy", "sasuke", "meliodas", "shanks"])
	elif is_batch2_capture_mode:
		call_deferred("_run_batch2_fast_capture", ["natsu", "kaito", "erza", "diane"])
	elif is_batch3_capture_mode:
		call_deferred("_run_batch2_fast_capture", ["shinra", "acnologia", "itachi", "escanor"])
	elif is_showcase_capture_mode:
		call_deferred("_run_showcase_capture")
	elif is_opus5_capture_mode:
		call_deferred("_run_opus5_upgrade_capture")
	elif capture_char_id != "":
		call_deferred("_run_roster_capture_sequence", [capture_char_id])

func _process(delta: float) -> void:
	time_acc += delta
	for i in range(lantern_lights.size()):
		var flick := 1.0 + 0.12 * sin(time_acc * 6.5 + float(i) * 2.1) + 0.06 * sin(time_acc * 14.3 + float(i))
		lantern_lights[i].light_energy = lantern_base_energies[i] * flick

func _setup_environment_and_sun() -> void:
	var env := Environment.new()
	env.background_mode = Environment.BG_SKY
	var sky := Sky.new()
	var sky_mat := PanoramaSkyMaterial.new()
	sky_mat.panorama = load(HDRI_PATH)
	sky_mat.energy_multiplier = 1.05
	sky.sky_material = sky_mat
	env.sky = sky
	env.sky_rotation = Vector3(0.0, deg_to_rad(35.0), 0.0)

	# Rich cinematic golden-hour ambient & tonemapping
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_sky_contribution = 0.72
	env.ambient_light_energy = 0.85
	env.tonemap_mode = Environment.TONE_MAPPER_AGX
	env.tonemap_exposure = 1.08
	env.tonemap_white = 6.0

	# Forward+ SSAO, SSIL, Glow & Volumetric Fog
	env.ssao_enabled = true
	env.ssao_radius = 1.4
	env.ssao_intensity = 1.65
	env.ssao_power = 1.4

	env.ssil_enabled = false
	env.ssil_intensity = 0.45

	env.glow_enabled = true
	env.glow_intensity = 0.42
	env.glow_strength = 0.85
	env.glow_bloom = 0.16
	env.glow_blend_mode = Environment.GLOW_BLEND_MODE_SOFTLIGHT
	env.glow_hdr_threshold = 1.05

	env.fog_enabled = true
	env.fog_mode = Environment.FOG_MODE_EXPONENTIAL
	env.fog_light_color = Color(0.84, 0.67, 0.54)
	env.fog_light_energy = 0.85
	env.fog_sun_scatter = 0.38
	env.fog_density = 0.0024
	env.fog_aerial_perspective = 0.55

	env.volumetric_fog_enabled = true
	env.volumetric_fog_density = 0.0062
	env.volumetric_fog_albedo = Color(0.95, 0.83, 0.70)
	env.volumetric_fog_emission = Color(0.06, 0.04, 0.03)
	env.volumetric_fog_anisotropy = 0.62
	env.volumetric_fog_length = 95.0

	env.adjustment_enabled = true
	env.adjustment_contrast = 1.06
	env.adjustment_saturation = 1.10

	var we := WorldEnvironment.new()
	we.name = "WorldEnvironment"
	we.environment = env
	add_child(we)

	# Golden-hour sun angling from WSW across the valley for long dramatic shadows
	var sun := DirectionalLight3D.new()
	sun.name = "GoldenHourSun"
	sun.light_color = Color(1.0, 0.80, 0.56)
	sun.light_energy = 2.95
	sun.light_indirect_energy = 1.15
	sun.shadow_enabled = true
	sun.shadow_bias = 0.04
	sun.shadow_normal_bias = 1.2
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS
	sun.directional_shadow_max_distance = 130.0
	sun.directional_shadow_blend_splits = true
	sun.rotation_degrees = Vector3(-24.0, -58.0, 0.0)
	add_child(sun)

func _build_terrain() -> void:
	var grid := 160
	var size := TerrainMath.WORLD_SIZE
	var half := TerrainMath.HALF_SIZE
	var step := size / float(grid)

	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)

	var verts := PackedVector3Array()
	var norms := PackedVector3Array()
	var cols := PackedColorArray()
	var uvs := PackedVector2Array()
	verts.resize((grid + 1) * (grid + 1))
	norms.resize((grid + 1) * (grid + 1))
	cols.resize((grid + 1) * (grid + 1))
	uvs.resize((grid + 1) * (grid + 1))

	for iz in range(grid + 1):
		var z := -half + float(iz) * step
		for ix in range(grid + 1):
			var x := -half + float(ix) * step
			var idx := iz * (grid + 1) + ix
			var y := TerrainMath.get_height(x, z)
			var n := TerrainMath.get_normal(x, z)
			var pw := TerrainMath.get_path_weight(x, z)
			var sw := TerrainMath.get_stone_weight(x, z)
			var pond_m := TerrainMath.get_pond_mask(x, z)
			verts[idx] = Vector3(x, y, z)
			norms[idx] = n
			cols[idx] = Color(pw, sw, clampf(pond_m * 1.4, 0.0, 1.0), 1.0)
			uvs[idx] = Vector2(float(ix) / float(grid), float(iz) / float(grid))

	for iz in range(grid):
		for ix in range(grid):
			var i0 := iz * (grid + 1) + ix
			var i1 := i0 + 1
			var i2 := i0 + (grid + 1)
			var i3 := i2 + 1
			for id in [i0, i1, i2, i1, i3, i2]:
				st.set_normal(norms[id])
				st.set_color(cols[id])
				st.set_uv(uvs[id])
				st.add_vertex(verts[id])

	var heights := PackedFloat32Array()
	heights.resize(verts.size())
	for i in range(verts.size()):
		heights[i] = verts[i].y
	TerrainMath.register_surface(heights, grid)

	st.generate_tangents()
	var mesh := st.commit()

	var mat := ShaderMaterial.new()
	mat.shader = load("res://shaders/terrain_pbr.gdshader")
	for layer in ["grass", "dirt", "stone", "cliff"]:
		mat.set_shader_parameter(layer + "_albedo", load("res://assets/textures/" + layer + "/albedo.jpg"))
		mat.set_shader_parameter(layer + "_normal", load("res://assets/textures/" + layer + "/normal.jpg"))
		mat.set_shader_parameter(layer + "_rough", load("res://assets/textures/" + layer + "/roughness.jpg"))
		mat.set_shader_parameter(layer + "_ao", load("res://assets/textures/" + layer + "/ao.jpg"))

	var mi := MeshInstance3D.new()
	mi.name = "TerrainMesh"
	mi.mesh = mesh
	mi.material_override = mat
	add_child(mi)

	var body := StaticBody3D.new()
	body.name = "TerrainBody"
	var col := CollisionShape3D.new()
	col.shape = mesh.create_trimesh_shape()
	body.add_child(col)
	add_child(body)

func _make_stone_material() -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_texture = load("res://assets/textures/stone/albedo.jpg")
	m.normal_enabled = true
	m.normal_texture = load("res://assets/textures/stone/normal.jpg")
	m.normal_scale = 1.15
	m.roughness_texture = load("res://assets/textures/stone/roughness.jpg")
	m.ao_enabled = true
	m.ao_texture = load("res://assets/textures/stone/ao.jpg")
	m.albedo_color = Color(0.82, 0.84, 0.80)
	m.uv1_triplanar = true
	m.uv1_scale = Vector3(0.45, 0.45, 0.45)
	return m

func _build_stone_steps() -> void:
	var steps_root := Node3D.new()
	steps_root.name = "StoneSteps"
	add_child(steps_root)

	var stone_mat := _make_stone_material()
	var step_mesh := BoxMesh.new()
	step_mesh.size = Vector3(4.2, 0.34, 1.05)

	# Ascending weathered stone steps from Torii approach (z=13) to Pagoda terrace (z=-17)
	var z := 13.0
	while z >= -17.0:
		var cx := TerrainMath.get_path_center_x(z)
		var y := TerrainMath.get_height(cx, z)
		var cx_ahead := TerrainMath.get_path_center_x(z - 0.8)
		var yaw := atan2(cx_ahead - cx, -0.8)
		var mi := MeshInstance3D.new()
		mi.mesh = step_mesh
		mi.material_override = stone_mat
		mi.position = Vector3(cx, y - 0.11, z)
		mi.rotation.y = yaw
		steps_root.add_child(mi)
		z -= 1.25

func _build_pond_and_waterfall() -> void:
	# 1. Reflective mountain pond
	var pond_mesh := PlaneMesh.new()
	pond_mesh.size = Vector2(36.0, 36.0)
	pond_mesh.subdivide_width = 48
	pond_mesh.subdivide_depth = 48

	var pond_mat := ShaderMaterial.new()
	pond_mat.shader = load("res://shaders/water_pond.gdshader")

	var pond := MeshInstance3D.new()
	pond.name = "MountainPond"
	pond.mesh = pond_mesh
	pond.material_override = pond_mat
	pond.position = Vector3(TerrainMath.POND_CENTER.x, TerrainMath.WATER_Y, TerrainMath.POND_CENTER.y)
	add_child(pond)

	# 2. Multi-ribbon curved waterfall cascade from cliff notch (28.5, 15.6, -12.4) down to pond (25.2, 0.7, -9.2)
	var wf_mat := ShaderMaterial.new()
	wf_mat.shader = load("res://shaders/waterfall.gdshader")

	var ribbon_specs := [
		{"offset": Vector3(0.0, 0.0, 0.0), "width": 3.8, "bulge": 1.35},
		{"offset": Vector3(-1.45, -0.35, 0.55), "width": 1.85, "bulge": 1.05},
		{"offset": Vector3(1.55, -0.25, -0.45), "width": 1.75, "bulge": 1.15},
	]
	var top_xz := Vector2(28.4, -12.6)
	var bot_xz := Vector2(22.2, -7.2)
	var top_pt := Vector3(top_xz.x, TerrainMath.get_height(top_xz.x, top_xz.y) + 0.4, top_xz.y)
	var bot_pt := Vector3(bot_xz.x, TerrainMath.WATER_Y - 0.15, bot_xz.y)
	var horiz_dir := Vector3(bot_pt.x - top_pt.x, 0.0, bot_pt.z - top_pt.z).normalized()
	var right_dir := Vector3.UP.cross(horiz_dir).normalized()

	for idx in range(ribbon_specs.size()):
		var spec = ribbon_specs[idx]
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		var segs_y := 28
		var segs_x := 8
		var w: float = spec["width"]
		var bulge: float = spec["bulge"]
		var off: Vector3 = spec["offset"]

		for iy in range(segs_y):
			var v0 := float(iy) / float(segs_y)
			var v1 := float(iy + 1) / float(segs_y)
			for ix in range(segs_x):
				var u0 := float(ix) / float(segs_x)
				var u1 := float(ix + 1) / float(segs_x)
				var pts := []
				for uv in [Vector2(u0, v0), Vector2(u1, v0), Vector2(u0, v1), Vector2(u1, v1)]:
					var t: float = uv.y
					var p := top_pt.lerp(bot_pt, t) + off
					var spread: float = 1.0 + t * 0.45
					p += right_dir * ((uv.x - 0.5) * w * spread)
					p += horiz_dir * (sin(t * PI) * bulge + 0.45)
					# Always stay clearly in front of / above the cliff rock surface
					var terr_y := TerrainMath.get_height(p.x, p.z)
					var arc_y := lerpf(top_pt.y + off.y, bot_pt.y, pow(t, 1.35))
					p.y = maxf(arc_y, terr_y + 0.55) if t < 0.92 else bot_pt.y
					pts.append({"p": p, "uv": uv})
				for k in [0, 1, 2, 1, 3, 2]:
					st.set_uv(pts[k]["uv"])
					st.add_vertex(pts[k]["p"])
		st.generate_normals()
		var wf := MeshInstance3D.new()
		wf.name = "WaterfallRibbon_%d" % idx
		wf.mesh = st.commit()
		wf.material_override = wf_mat
		wf.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(wf)

	# 3. Rising waterfall mist particles
	var mist := GPUParticles3D.new()
	mist.name = "WaterfallMist"
	mist.position = Vector3(22.2, 1.35, -7.2)
	mist.amount = 64
	mist.lifetime = 3.8
	mist.preprocess = 2.0

	var pmat := ParticleProcessMaterial.new()
	pmat.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	pmat.emission_box_extents = Vector3(2.8, 0.6, 2.2)
	pmat.direction = Vector3(-0.3, 1.0, 0.3)
	pmat.spread = 38.0
	pmat.initial_velocity_min = 0.8
	pmat.initial_velocity_max = 2.1
	pmat.gravity = Vector3(-0.2, 0.15, 0.15)
	pmat.scale_min = 1.8
	pmat.scale_max = 4.2
	var grad := Gradient.new()
	grad.set_color(0, Color(0.95, 0.94, 0.92, 0.0))
	grad.add_point(0.25, Color(0.95, 0.94, 0.92, 0.24))
	grad.set_color(grad.get_point_count() - 1, Color(0.95, 0.94, 0.92, 0.0))
	var gtex := GradientTexture1D.new()
	gtex.gradient = grad
	pmat.color_ramp = gtex
	mist.process_material = pmat

	var qmesh := QuadMesh.new()
	qmesh.size = Vector2(1.4, 1.4)
	var mmat := StandardMaterial3D.new()
	mmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mmat.shading_mode = BaseMaterial3D.SHADING_MODE_PER_VERTEX
	mmat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	mmat.vertex_color_use_as_albedo = true
	mmat.albedo_texture = _make_soft_circle_texture(64)
	mmat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	qmesh.material = mmat
	mist.draw_pass_1 = qmesh
	add_child(mist)

func _make_soft_circle_texture(res: int) -> ImageTexture:
	var img := Image.create(res, res, false, Image.FORMAT_RGBA8)
	var c := float(res - 1) * 0.5
	for y in range(res):
		for x in range(res):
			var d := Vector2(float(x) - c, float(y) - c).length() / c
			var a := clampf(1.0 - d * d, 0.0, 1.0)
			a = a * a
			img.set_pixel(x, y, Color(1.0, 1.0, 1.0, a))
	return ImageTexture.create_from_image(img)

func _place_sanctuary_architecture() -> void:
	# 1. Weathered Vermilion Torii Gate straddling path at z=6.0
	var torii_scene: PackedScene = load("res://assets/models/torii_sanctuary.glb")
	if torii_scene:
		var torii := torii_scene.instantiate() as Node3D
		torii.name = "ToriiGate"
		var tx := TerrainMath.get_path_center_x(6.0)
		var ty := TerrainMath.get_height(tx, 6.0)
		var tscale := 4.4
		torii.scale = Vector3.ONE * tscale
		# Measured AABB bottom is -0.919; sink 0.10m for rock-solid grounding
		torii.position = Vector3(tx, ty + 0.919 * tscale - 0.10, 6.0)
		add_child(torii)

	# 2. Majestic Japanese Pagoda Shrine on Sanctuary Terrace at (0, h, -26.5)
	var pagoda_scene: PackedScene = load("res://assets/models/pagoda_sanctuary.glb")
	if pagoda_scene:
		var pagoda := pagoda_scene.instantiate() as Node3D
		pagoda.name = "PagodaShrine"
		var px := 0.0
		var pz := -26.5
		var py := TerrainMath.get_height(px, pz)
		var pscale := 9.8
		pagoda.scale = Vector3.ONE * pscale
		# Measured AABB bottom is -0.952; sink 0.25m into stone terrace plinth
		pagoda.position = Vector3(px, py + 0.952 * pscale - 0.25, pz)
		add_child(pagoda)

		# Stone plinth base beneath Pagoda so it looks ceremonially grounded
		var plinth := MeshInstance3D.new()
		var pm := BoxMesh.new()
		pm.size = Vector3(13.5, 1.4, 13.5)
		plinth.mesh = pm
		plinth.material_override = _make_stone_material()
		plinth.position = Vector3(px, py - 0.45, pz)
		add_child(plinth)

		# Static collision box for pagoda base
		var pbody := StaticBody3D.new()
		var pcol := CollisionShape3D.new()
		var pbox := BoxShape3D.new()
		pbox.size = Vector3(10.5, 14.0, 10.5)
		pcol.shape = pbox
		pcol.position = Vector3(px, py + 6.5, pz)
		pbody.add_child(pcol)
		add_child(pbody)

		# Warm interior sanctuary glow
		var shrine_light := OmniLight3D.new()
		shrine_light.light_color = Color(1.0, 0.66, 0.30)
		shrine_light.light_energy = 4.5
		shrine_light.omni_range = 18.0
		shrine_light.position = Vector3(px, py + 3.2, pz + 6.2)
		add_child(shrine_light)

func _place_stone_lanterns() -> void:
	var stone_mat := _make_stone_material()
	var glow_mat := StandardMaterial3D.new()
	glow_mat.albedo_color = Color(1.0, 0.86, 0.58)
	glow_mat.emission_enabled = true
	glow_mat.emission = Color(1.0, 0.62, 0.22)
	glow_mat.emission_energy_multiplier = 3.8

	var lantern_spots := [
		Vector2(-3.8, 8.8),
		Vector2(3.8, 8.8),
		Vector2(-3.4, 1.5),
		Vector2(3.4, 1.5),
		Vector2(-3.3, -8.5),
		Vector2(3.3, -8.5),
		Vector2(-5.2, -18.0),
		Vector2(5.2, -18.0),
		Vector2(9.4, 6.2), # Overlooking the pond
	]

	var root := Node3D.new()
	root.name = "StoneLanterns"
	add_child(root)

	for i in range(lantern_spots.size()):
		var p2: Vector2 = lantern_spots[i]
		var cx := TerrainMath.get_path_center_x(p2.y) if i < 8 else 0.0
		var x := cx + p2.x if i < 8 else p2.x
		var z := p2.y
		var y := TerrainMath.get_height(x, z)

		var lnode := Node3D.new()
		lnode.position = Vector3(x, y - 0.08, z)
		root.add_child(lnode)

		# Base pedestal
		var base := MeshInstance3D.new()
		var bm := CylinderMesh.new()
		bm.top_radius = 0.34
		bm.bottom_radius = 0.44
		bm.height = 0.30
		bm.radial_segments = 6
		base.mesh = bm
		base.material_override = stone_mat
		base.position.y = 0.15
		lnode.add_child(base)

		# Pillar
		var pillar := MeshInstance3D.new()
		var pm := CylinderMesh.new()
		pm.top_radius = 0.16
		pm.bottom_radius = 0.20
		pm.height = 1.15
		pm.radial_segments = 8
		pillar.mesh = pm
		pillar.material_override = stone_mat
		pillar.position.y = 0.85
		lnode.add_child(pillar)

		# Mid platform
		var mid := MeshInstance3D.new()
		var mm := CylinderMesh.new()
		mm.top_radius = 0.36
		mm.bottom_radius = 0.24
		mm.height = 0.16
		mm.radial_segments = 6
		mid.mesh = mm
		mid.material_override = stone_mat
		mid.position.y = 1.50
		lnode.add_child(mid)

		# Glowing firebox core
		var core := MeshInstance3D.new()
		var cm := BoxMesh.new()
		cm.size = Vector3(0.32, 0.36, 0.32)
		core.mesh = cm
		core.material_override = glow_mat
		core.position.y = 1.76
		lnode.add_child(core)

		# Curved pagoda roof cap
		var cap := MeshInstance3D.new()
		var capm := CylinderMesh.new()
		capm.top_radius = 0.08
		capm.bottom_radius = 0.56
		capm.height = 0.32
		capm.radial_segments = 6
		cap.mesh = capm
		cap.material_override = stone_mat
		cap.position.y = 2.08
		lnode.add_child(cap)

		# Warm flickering point light
		var light := OmniLight3D.new()
		light.light_color = Color(1.0, 0.65, 0.28)
		light.light_energy = 2.1
		light.omni_range = 10.5
		light.omni_attenuation = 1.35
		light.position.y = 1.78
		lnode.add_child(light)
		lantern_lights.append(light)
		lantern_base_energies.append(2.1)

func _extract_centered_meshes(scene_path: String) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var ps: PackedScene = load(scene_path)
	if ps == null:
		return out
	var inst := ps.instantiate()
	var list: Array[MeshInstance3D] = []
	_collect_mesh_instances(inst, list)
	for mi in list:
		var aabb := mi.get_aabb()
		var center_xz := Vector3(aabb.position.x + aabb.size.x * 0.5, aabb.position.y, aabb.position.z + aabb.size.z * 0.5)
		out.append({"mesh": mi.mesh, "offset": -center_xz, "size": aabb.size})
	inst.free()
	return out

func _collect_mesh_instances(n: Node, out: Array[MeshInstance3D]) -> void:
	if n is MeshInstance3D and n.mesh != null:
		out.append(n)
	for c in n.get_children():
		_collect_mesh_instances(c, out)

func _place_polyhaven_rocks_and_ferns() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 20261219

	var rocks := _extract_centered_meshes("res://assets/models/rock_moss_set_02/rock_moss_set_02_1k.gltf")
	var boulders := _extract_centered_meshes("res://assets/models/boulder_01/boulder_01_1k.gltf")
	var ferns := _extract_centered_meshes("res://assets/models/fern_02/fern_02_1k.gltf")

	var rock_root := Node3D.new()
	rock_root.name = "MossyRocks"
	add_child(rock_root)

	# Hero boulders framing the waterfall cliff & pond shoreline
	var hero_boulders := [
		Vector4(20.2, -9.8, 2.5, 0.4),
		Vector4(25.8, -5.2, 2.3, 1.5),
		Vector4(29.6, -8.8, 2.8, 2.1),
		Vector4(24.2, -14.2, 2.6, 0.9),
		Vector4(15.2, -9.8, 2.2, 1.1),
		Vector4(12.8, -2.5, 1.9, 0.2),
		Vector4(16.4, 5.2, 2.3, 2.4),
		Vector4(24.5, 5.8, 2.5, 1.8),
		Vector4(29.5, 1.5, 2.7, 0.7),
		Vector4(18.5, -4.5, 1.5, 1.2),
		Vector4(-8.5, 12.5, 2.2, 1.3),
		Vector4(-11.0, -4.0, 2.6, 2.9),
		Vector4(9.5, -14.5, 2.4, 0.5),
		Vector4(-12.5, -22.0, 2.8, 1.9),
		Vector4(13.0, -24.0, 2.5, 2.2),
	]

	if boulders.size() > 0:
		var binfo = boulders[0]
		for hb in hero_boulders:
			var x: float = hb.x
			var z: float = hb.y
			var sc: float = hb.z
			var y := TerrainMath.get_height(x, z)
			var mi := MeshInstance3D.new()
			mi.mesh = binfo["mesh"]
			mi.scale = Vector3(sc, sc * rng.randf_range(0.85, 1.25), sc)
			mi.rotation.y = hb.w
			mi.position = Vector3(x, y - 0.35 * sc, z) + (binfo["offset"] as Vector3) * sc
			rock_root.add_child(mi)

	# Scatter ~95 mossy rocks around pond, path edges, cliffs, and meadows
	if rocks.size() > 0:
		for i in range(95):
			var x := rng.randf_range(-48.0, 48.0)
			var z := rng.randf_range(-44.0, 42.0)
			if TerrainMath.get_path_weight(x, z) > 0.35:
				continue
			var y := TerrainMath.get_height(x, z)
			if y < TerrainMath.WATER_Y - 0.2:
				continue
			var rinfo = rocks[i % rocks.size()]
			var sc := rng.randf_range(0.95, 2.45)
			var mi := MeshInstance3D.new()
			mi.mesh = rinfo["mesh"]
			mi.scale = Vector3.ONE * sc
			mi.rotation = Vector3(rng.randf_range(-0.12, 0.12), rng.randf_range(0.0, TAU), rng.randf_range(-0.12, 0.12))
			mi.position = Vector3(x, y - 0.18 * sc, z) + (rinfo["offset"] as Vector3) * sc
			rock_root.add_child(mi)

	# MultiMesh lush Poly Haven ferns (~480 instances across shores, rocks, and forest edges)
	if ferns.size() > 0:
		var per_type := 120
		for fi in range(ferns.size()):
			var finfo = ferns[fi]
			var mm := MultiMesh.new()
			mm.transform_format = MultiMesh.TRANSFORM_3D
			mm.mesh = finfo["mesh"]
			var xforms: Array[Transform3D] = []
			var attempts := 0
			while xforms.size() < per_type and attempts < per_type * 8:
				attempts += 1
				var x: float
				var z: float
				# Bias 40% of ferns around the pond & waterfall shore for lushness
				if rng.randf() < 0.42:
					var ang := rng.randf_range(0.0, TAU)
					var rad := rng.randf_range(9.5, 19.5)
					x = TerrainMath.POND_CENTER.x + cos(ang) * rad
					z = TerrainMath.POND_CENTER.y + sin(ang) * rad
				else:
					x = rng.randf_range(-42.0, 42.0)
					z = rng.randf_range(-38.0, 38.0)
				if TerrainMath.get_path_weight(x, z) > 0.25:
					continue
				var y := TerrainMath.get_height(x, z)
				if y < TerrainMath.WATER_Y + 0.08:
					continue
				var n := TerrainMath.get_normal(x, z)
				if n.y < 0.72:
					continue
				var sc := rng.randf_range(1.15, 2.15)
				var b := Basis(Vector3.UP, rng.randf_range(0.0, TAU)).scaled(Vector3.ONE * sc)
				var off: Vector3 = finfo["offset"]
				var pos := Vector3(x, y - 0.04, z) + b * off
				xforms.append(Transform3D(b, pos))
			mm.instance_count = xforms.size()
			for idx in range(xforms.size()):
				mm.set_instance_transform(idx, xforms[idx])
			var mmi := MultiMeshInstance3D.new()
			mmi.name = "FernCluster_%d" % fi
			mmi.multimesh = mm
			add_child(mmi)

func _make_autumn_maple_mesh(base_mesh: Mesh, tint: Color) -> Mesh:
	var dup := base_mesh.duplicate() as Mesh
	for si in range(dup.get_surface_count()):
		var mat := dup.surface_get_material(si)
		if mat is StandardMaterial3D:
			var sm := mat.duplicate() as StandardMaterial3D
			var mname := sm.resource_name.to_lower()
			# Leaf/foliage surfaces use alpha scissor/transparency or leaf naming
			if "leaves" in mname or "leaf" in mname or sm.transparency != BaseMaterial3D.TRANSPARENCY_DISABLED:
				sm.albedo_color = tint
				sm.backlight_enabled = true
				sm.backlight = Color(0.45, 0.14, 0.06)
			dup.surface_set_material(si, sm)
	return dup

func _place_trees() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 424242
	var tree_root := Node3D.new()
	tree_root.name = "ForestTrees"
	add_child(tree_root)

	var firs := _extract_centered_meshes("res://assets/models/fir_tree_01/fir_tree_01_1k.gltf")
	var small_trees := _extract_centered_meshes("res://assets/models/tree_small_02/tree_small_02_1k.gltf")
	var sakura_scene: PackedScene = load("res://assets/models/sakura_tree.glb")

	# 1. Hero Sakura trees flanking the Torii gate, Pagoda courtyard, and pond overlook
	var sakura_spots := [
		Vector4(-8.2, 5.2, 4.4, 0.4),
		Vector4(8.4, 4.0, 4.1, 2.3),
		Vector4(-10.5, -21.5, 4.8, 1.2),
		Vector4(10.8, -22.5, 4.6, 3.8),
		Vector4(11.8, -8.8, 4.2, 5.1),
		Vector4(-9.2, 22.0, 4.0, 2.9),
	]
	if sakura_scene:
		for sp in sakura_spots:
			var inst := sakura_scene.instantiate() as Node3D
			var x: float = sp.x
			var z: float = sp.y
			var sc: float = sp.z
			var y := TerrainMath.get_height(x, z)
			inst.scale = Vector3.ONE * sc
			inst.rotation.y = sp.w
			inst.position = Vector3(x, y + 0.930 * sc - 0.35, z)
			tree_root.add_child(inst)

	# 2. Ghost-of-Tsushima Crimson & Amber Japanese Maple trees (from real PBR tree_small_02!)
	if small_trees.size() > 0:
		var st_info = small_trees[0]
		var crimson_mesh := _make_autumn_maple_mesh(st_info["mesh"], Color(0.95, 0.22, 0.14))
		var amber_mesh := _make_autumn_maple_mesh(st_info["mesh"], Color(0.98, 0.46, 0.16))
		var deep_green_mesh: Mesh = st_info["mesh"]

		var maple_spots := [
			# Flanking the winding path & Torii
			Vector4(-7.5, 16.5, 1.55, 0),
			Vector4(7.2, 18.0, 1.45, 1),
			Vector4(-9.8, -2.5, 1.65, 0),
			Vector4(8.5, -6.5, 1.50, 1),
			Vector4(-8.2, -13.5, 1.60, 0),
			Vector4(8.8, -14.8, 1.55, 0),
			# Leaning gracefully near the pond & waterfall
			Vector4(13.5, 1.2, 1.50, 0),
			Vector4(18.5, -13.8, 1.65, 1),
			Vector4(30.2, -4.8, 1.55, 0),
			Vector4(22.5, 8.8, 1.45, 1),
			# Behind & around Pagoda
			Vector4(-14.5, -28.0, 1.80, 0),
			Vector4(14.5, -28.5, 1.75, 1),
			Vector4(-16.0, 8.0, 1.55, 2),
			Vector4(-18.5, -10.0, 1.65, 0),
			Vector4(16.5, 16.0, 1.50, 2),
			Vector4(-14.0, 28.0, 1.55, 1),
			Vector4(11.0, 29.0, 1.48, 0),
			Vector4(-22.0, -22.0, 1.70, 2),
			Vector4(21.0, -24.0, 1.70, 0),
			Vector4(35.0, -9.0, 1.65, 1),
		]
		for ms in maple_spots:
			var x: float = ms.x
			var z: float = ms.y
			var sc: float = ms.z
			var kind := int(ms.w)
			var y := TerrainMath.get_height(x, z)
			var mi := MeshInstance3D.new()
			mi.mesh = crimson_mesh if kind == 0 else (amber_mesh if kind == 1 else deep_green_mesh)
			mi.scale = Vector3.ONE * sc
			mi.rotation.y = rng.randf_range(0.0, TAU)
			mi.position = Vector3(x, y - 0.12, z) + (st_info["offset"] as Vector3) * sc
			tree_root.add_child(mi)

	# 3. Majestic Mountain Cedar / Fir Trees (Poly Haven fir_tree_01) framing ridges & sanctuary backdrop
	if firs.size() > 0:
		var fir_spots: Array[Vector2] = [
			# Backdrop behind the Pagoda shrine
			Vector2(-20.0, -35.0), Vector2(-11.0, -39.0), Vector2(-2.0, -42.0),
			Vector2(8.0, -40.0), Vector2(18.0, -36.0), Vector2(26.0, -32.0),
			Vector2(-28.0, -30.0), Vector2(-24.0, -18.0), Vector2(-30.0, -8.0),
			Vector2(-26.0, 4.0), Vector2(-24.0, 16.0), Vector2(-22.0, 28.0),
			Vector2(-36.0, -24.0), Vector2(-38.0, -4.0), Vector2(-35.0, 14.0),
			# Eastern ridges & waterfall cliff crown
			Vector2(36.0, -22.0), Vector2(40.0, -14.0), Vector2(38.0, -4.0),
			Vector2(36.0, 8.0), Vector2(32.0, 18.0), Vector2(24.0, 24.0),
			Vector2(44.0, -26.0), Vector2(46.0, -6.0), Vector2(42.0, 14.0),
			# High distant north amphitheater
			Vector2(-32.0, -44.0), Vector2(-18.0, -48.0), Vector2(0.0, -52.0),
			Vector2(16.0, -49.0), Vector2(32.0, -44.0), Vector2(-46.0, -36.0),
			Vector2(-48.0, -16.0), Vector2(-46.0, 8.0), Vector2(48.0, -18.0),
		]
		for i in range(fir_spots.size()):
			var p2: Vector2 = fir_spots[i]
			var finfo = firs[i % firs.size()]
			var sc := rng.randf_range(0.85, 1.32)
			var y := TerrainMath.get_height(p2.x, p2.y)
			var mi := MeshInstance3D.new()
			mi.mesh = finfo["mesh"]
			mi.scale = Vector3.ONE * sc
			mi.rotation.y = rng.randf_range(0.0, TAU)
			mi.position = Vector3(p2.x, y - 0.35, p2.y) + (finfo["offset"] as Vector3) * sc
			tree_root.add_child(mi)

func _build_grass_tuft_mesh() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var blades := [
		{"ang": 0.0, "off": Vector2(0.0, 0.0), "h": 0.76, "w": 0.026, "lean": 0.22},
		{"ang": 0.9, "off": Vector2(0.08, 0.04), "h": 0.62, "w": 0.024, "lean": 0.25},
		{"ang": 1.8, "off": Vector2(-0.07, 0.08), "h": 0.70, "w": 0.025, "lean": 0.20},
		{"ang": 2.7, "off": Vector2(-0.09, -0.04), "h": 0.54, "w": 0.022, "lean": 0.18},
		{"ang": 3.6, "off": Vector2(-0.03, -0.09), "h": 0.66, "w": 0.024, "lean": 0.24},
		{"ang": 4.6, "off": Vector2(0.09, -0.07), "h": 0.58, "w": 0.023, "lean": 0.19},
		{"ang": 5.5, "off": Vector2(0.04, 0.09), "h": 0.48, "w": 0.021, "lean": 0.16},
	]
	for b in blades:
		var ang: float = b["ang"]
		var off: Vector2 = b["off"]
		var h: float = b["h"]
		var w: float = b["w"]
		var lean: float = b["lean"]
		var dir := Vector3(cos(ang), 0.0, sin(ang))
		var side := Vector3(-sin(ang), 0.0, cos(ang))
		var base := Vector3(off.x, 0.0, off.y)

		var p0L := base - side * w
		var p0R := base + side * w
		var p1L := base + Vector3(0.0, h * 0.52, 0.0) + dir * (lean * 0.35) - side * (w * 0.62)
		var p1R := base + Vector3(0.0, h * 0.52, 0.0) + dir * (lean * 0.35) + side * (w * 0.62)
		var pTip := base + Vector3(0.0, h, 0.0) + dir * lean

		var n := Vector3(0.0, 1.0, 0.0)
		var tris := [
			[p0L, 0.0], [p0R, 0.0], [p1L, 0.52],
			[p0R, 0.0], [p1R, 0.52], [p1L, 0.52],
			[p1L, 0.52], [p1R, 0.52], [pTip, 1.0],
		]
		for v in tris:
			st.set_normal(n)
			st.set_color(Color(v[1], 0.0, 0.0, 1.0))
			st.add_vertex(v[0])
	return st.commit()

func _build_wind_grass() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 9001
	var tuft := _build_grass_tuft_mesh()
	var gmat := ShaderMaterial.new()
	gmat.shader = load("res://shaders/grass_wind.gdshader")

	var target_count := 34000
	var xforms: Array[Transform3D] = []

	var attempts := 0
	while xforms.size() < target_count and attempts < target_count * 4:
		attempts += 1
		var x := rng.randf_range(-46.0, 44.0)
		var z := rng.randf_range(-38.0, 44.0)
		var pw := TerrainMath.get_path_weight(x, z)
		if pw > 0.32:
			continue
		var y := TerrainMath.get_height(x, z)
		if y < TerrainMath.WATER_Y + 0.14:
			continue
		var n := TerrainMath.get_normal(x, z)
		if n.y < 0.78:
			continue
		# Taper height slightly near path edges for natural transition
		var edge_scale := clampf(1.0 - pw * 1.4, 0.55, 1.0)
		var sy := rng.randf_range(0.75, 1.55) * edge_scale
		var sxz := rng.randf_range(0.85, 1.35)
		var b := Basis(Vector3.UP, rng.randf_range(0.0, TAU)).scaled(Vector3(sxz, sy, sxz))
		xforms.append(Transform3D(b, Vector3(x, y - 0.03, z)))

	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = tuft
	mm.instance_count = xforms.size()
	for i in range(xforms.size()):
		mm.set_instance_transform(i, xforms[i])

	var mmi := MultiMeshInstance3D.new()
	mmi.name = "WindSweptGrass"
	mmi.multimesh = mm
	mmi.material_override = gmat
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mmi)

func _build_clouds_and_particles() -> void:
	# 1. Drifting valley & mountain clouds
	var cmat := ShaderMaterial.new()
	cmat.shader = load("res://shaders/cloud_layer.gdshader")
	var cloud_specs := [
		{"pos": Vector3(-14.0, 29.0, -58.0), "size": Vector2(115.0, 58.0), "rot": 0.0},
		{"pos": Vector3(30.0, 33.0, -52.0), "size": Vector2(98.0, 52.0), "rot": 0.35},
		{"pos": Vector3(-38.0, 26.0, -24.0), "size": Vector2(88.0, 46.0), "rot": -0.25},
		{"pos": Vector3(6.0, 38.0, -32.0), "size": Vector2(128.0, 68.0), "rot": 0.18},
	]
	for i in range(cloud_specs.size()):
		var cs = cloud_specs[i]
		var pm := PlaneMesh.new()
		pm.size = cs["size"]
		var mi := MeshInstance3D.new()
		mi.name = "ValleyCloud_%d" % i
		mi.mesh = pm
		mi.material_override = cmat
		mi.position = cs["pos"]
		mi.rotation.y = cs["rot"]
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(mi)

	# 2. Drifting crimson maple leaves & sakura petals catching the golden breeze
	var leaves := GPUParticles3D.new()
	leaves.name = "DriftingMapleLeaves"
	leaves.position = Vector3(2.0, 12.0, -4.0)
	leaves.amount = 240
	leaves.lifetime = 9.0
	leaves.preprocess = 5.0
	leaves.visibility_aabb = AABB(Vector3(-55, -20, -55), Vector3(110, 40, 110))

	var lpm := ParticleProcessMaterial.new()
	lpm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	lpm.emission_box_extents = Vector3(38.0, 10.0, 38.0)
	lpm.direction = Vector3(0.85, -0.35, 0.45)
	lpm.spread = 28.0
	lpm.initial_velocity_min = 1.6
	lpm.initial_velocity_max = 3.4
	lpm.gravity = Vector3(0.35, -0.65, 0.18)
	lpm.angular_velocity_min = -180.0
	lpm.angular_velocity_max = 180.0
	lpm.scale_min = 0.08
	lpm.scale_max = 0.17
	var lgrad := Gradient.new()
	lgrad.set_color(0, Color(0.92, 0.22, 0.15, 0.95))
	lgrad.add_point(0.5, Color(0.96, 0.42, 0.20, 0.95))
	lgrad.set_color(lgrad.get_point_count() - 1, Color(0.98, 0.72, 0.76, 0.85))
	var lgtex := GradientTexture1D.new()
	lgtex.gradient = lgrad
	lpm.color_initial_ramp = lgtex
	leaves.process_material = lpm

	var lquad := QuadMesh.new()
	lquad.size = Vector2(0.18, 0.12)
	var lmat := StandardMaterial3D.new()
	lmat.cull_mode = BaseMaterial3D.CULL_DISABLED
	lmat.vertex_color_use_as_albedo = true
	lmat.roughness = 0.65
	lmat.backlight_enabled = true
	lmat.backlight = Color(0.7, 0.25, 0.15)
	lquad.material = lmat
	leaves.draw_pass_1 = lquad
	add_child(leaves)

func _spawn_player() -> void:
	player = PlayerController.new()
	player.name = "Player"
	var px := TerrainMath.get_path_center_x(26.0)
	var py := TerrainMath.get_height(px, 26.0)
	player.position = Vector3(px, py + 0.05, 26.0)
	add_child(player)
	player.camera.current = true

# --- Boss fight & atmosphere ------------------------------------------------

func _setup_combat_systems() -> void:
	combat_vfx = CombatVfx.new()
	combat_vfx.name = "CombatVfx"
	add_child(combat_vfx)

	var arenas: Array[Vector3] = []
	for arena in ARENAS:
		arenas.append(_arena_center(arena))
	atmosphere = AtmosphereController.new()
	atmosphere.name = "Atmosphere"
	add_child(atmosphere)
	atmosphere.setup(
		(get_node("WorldEnvironment") as WorldEnvironment).environment,
		get_node("GoldenHourSun") as DirectionalLight3D,
		(get_node("ValleyCloud_0") as MeshInstance3D).material_override as ShaderMaterial,
		get_node("DriftingMapleLeaves") as GPUParticles3D,
		arenas)
	atmosphere.follow_target = player

	var pc := player as PlayerController
	pc.combat_vfx = combat_vfx
	pc.boss_toggle_requested.connect(toggle_boss)
	pc.ambiance_toggle_requested.connect(atmosphere.toggle)
	atmosphere.preset_changed.connect(pc.set_ambiance_highlight)

func _arena_center(arena: Vector3) -> Vector3:
	var x := TerrainMath.get_path_center_x(arena.z)
	return Vector3(x, TerrainMath.get_surface_height(x, arena.z), arena.z)

func has_active_boss() -> bool:
	return is_instance_valid(boss) and not boss.is_queued_for_deletion()

## [B]: summons the guardian, banishes it while it is alive, or raises it again after a defeat.
func toggle_boss() -> void:
	if not has_active_boss():
		summon_boss()
	elif boss.is_fighting():
		boss.banish()

func summon_boss() -> MagmaOni:
	var nearest := _arena_center(ARENAS[0])
	for arena in ARENAS:
		var center := _arena_center(arena)
		if center.distance_to(player.global_position) < nearest.distance_to(player.global_position):
			nearest = center
	var fighter := _create_boss(nearest)
	# Rise on the far side of the arena so the emergence never overlaps the player
	var toward_player := player.global_position - nearest
	toward_player.y = 0.0
	var facing := toward_player.normalized() if toward_player.length_squared() > 0.25 else Vector3.BACK
	var spawn := nearest
	if toward_player.length() < 5.0:
		spawn = nearest - facing * 3.5
	fighter.summon(spawn, facing)
	return fighter

func _create_boss(center: Vector3) -> MagmaOni:
	if has_active_boss():
		boss.queue_free()
	boss = MagmaOni.new()
	boss.name = "MagmaOni"
	boss.vfx = combat_vfx
	boss.target = player as PlayerController
	boss.arena_center = center
	boss.arena_radius = ARENA_RADIUS
	boss.tree_exited.connect(_on_boss_gone.bind(boss))
	add_child(boss)
	(player as PlayerController).bind_boss(boss)
	return boss

func _on_boss_gone(gone: MagmaOni) -> void:
	# A guardian replaced by a fresh summon must not unbind its successor
	if boss == gone:
		boss = null
		if is_inside_tree():
			(player as PlayerController).release_boss()

func _run_capture_sequence() -> void:
	var capture_cam := Camera3D.new()
	capture_cam.name = "CaptureCamera"
	capture_cam.fov = 52.0
	capture_cam.near = 0.1
	capture_cam.far = 420.0
	add_child(capture_cam)

	# Let Forward+ GI/SSAO/VolumetricFog/Particles settle
	print("WARMUP START");
	for _i in range(3):
		await get_tree().process_frame

	var shots := [
		{
			"file": "captures/01_wide_sanctuary.png",
			"use_player_cam": false,
			"hud": false,
			"pos": Vector3(-16.5, 11.8, 33.5),
			"look": Vector3(4.5, 8.8, -14.0),
			"fov": 52.0,
		},
		{
			"file": "captures/02_third_person_walk.png",
			"use_player_cam": true,
			"hud": true,
		},
		{
			"file": "captures/03_torii_temple.png",
			"use_player_cam": false,
			"hud": false,
			"pos": Vector3(-2.6, TerrainMath.get_height(-2.6, 17.5) + 2.1, 17.5),
			"look": Vector3(0.0, 10.5, -18.0),
			"fov": 48.0,
		},
		{
			"file": "captures/04_waterfall_pond.png",
			"use_player_cam": false,
			"hud": false,
			"pos": Vector3(12.2, TerrainMath.get_height(12.2, 5.8) + 2.2, 5.8),
			"look": Vector3(24.8, 6.8, -10.2),
			"fov": 54.0,
		},
	]

	for s in shots:
		player.set_hud_visible(s["hud"])
		if s["use_player_cam"]:
			# Place player striding nicely along the approach path toward Torii
			var px := TerrainMath.get_path_center_x(20.5)
			var py := TerrainMath.get_height(px, 20.5)
			player.position = Vector3(px, py + 0.02, 20.5)
			player.cam_yaw = -0.06
			player.cam_pitch = -0.14
			player._apply_camera_rotation()
			player.camera.current = true
		else:
			capture_cam.fov = s["fov"]
			capture_cam.position = s["pos"]
			capture_cam.look_at(s["look"], Vector3.UP)
			capture_cam.current = true

		for _f in range(2):
			await get_tree().process_frame

		var img := get_viewport().get_texture().get_image()
		var err := img.save_png("res://" + s["file"])
		print("CAPTURED: ", s["file"], " err=", err, " size=", img.get_width(), "x", img.get_height())

	get_tree().quit()


func _run_hero_capture_sequence(hero_id: String = "ronin", out_dir: String = "res://captures/hero", prefix: String = "hero", shot4_only: bool = false) -> void:
	player.switch_hero(hero_id)
	var capture_cam := Camera3D.new()
	capture_cam.name = "HeroCaptureCamera"
	capture_cam.fov = 40.0
	capture_cam.near = 0.08
	capture_cam.far = 420.0
	add_child(capture_cam)

	print("HERO CAPTURE WARMUP START")
	for _i in range(4):
		await get_tree().process_frame

	if not shot4_only:
		pass
	if shot4_only:
		var p4x_s := 13.2
		var p4z_s := 4.4
		var p4y_s := TerrainMath.get_height(p4x_s, p4z_s)
		player.set_hud_visible(false)
		player.position = Vector3(p4x_s, p4y_s, p4z_s)
		player.set_pose_for_capture("Attack", 0.35, -1.25)
		capture_cam.fov = 50.0
		var c4y_s := TerrainMath.get_height(10.2, 5.6) + 2.15
		capture_cam.position = Vector3(10.2, c4y_s, 5.6)
		capture_cam.look_at(Vector3(22.0, p4y_s + 0.7, -7.2), Vector3.UP)
		capture_cam.current = true
		for _f in range(3):
			await get_tree().process_frame
		var img4_s := get_viewport().get_texture().get_image()
		print("HERO SHOT 4 err=", img4_s.save_png(out_dir + "/04_" + prefix + "_action_pond.png"), " size=", img4_s.get_width(), "x", img4_s.get_height(), " p4y=", p4y_s, " water_y=", TerrainMath.WATER_Y)
		get_tree().quit()
		return

	# Shot 1: Close-up 3/4 front portrait of hero in golden-hour sanctuary light
	var p1x := TerrainMath.get_path_center_x(19.5)
	var p1y := TerrainMath.get_height(p1x, 19.5)
	player.set_hud_visible(false)
	player.position = Vector3(p1x, p1y, 19.5)
	# Face roughly toward camera (+Z / slightly +X) so sun catches 3/4 face & haori
	player.set_pose_for_capture("Idle", 0.35, PI - 0.32)
	capture_cam.fov = 34.0
	capture_cam.position = Vector3(p1x + 0.65, p1y + 1.48, 19.5 + 2.05)
	capture_cam.look_at(Vector3(p1x, p1y + 1.28, 19.5), Vector3.UP)
	capture_cam.current = true
	for _f in range(3):
		await get_tree().process_frame
	var img1 := get_viewport().get_texture().get_image()
	print("HERO SHOT 1 err=", img1.save_png(out_dir + "/01_" + prefix + "_closeup_front.png"), " size=", img1.get_width(), "x", img1.get_height())

	# Shot 2: 3rd-person view of hero standing grounded on stone path near Torii gate
	var p2x := TerrainMath.get_path_center_x(20.5)
	var p2y := TerrainMath.get_height(p2x, 20.5)
	player.set_hud_visible(true)
	player.position = Vector3(p2x, p2y, 20.5)
	player.set_pose_for_capture("Idle", 0.6, 0.08)
	player.cam_yaw = -0.05
	player.cam_pitch = -0.14
	player._apply_camera_rotation()
	player.camera.current = true
	for _f in range(3):
		await get_tree().process_frame
	var img2 := get_viewport().get_texture().get_image()
	print("HERO SHOT 2 err=", img2.save_png(out_dir + "/02_" + prefix + "_torii_idle.png"), " size=", img2.get_width(), "x", img2.get_height())

	# Shot 3: Hero mid-run/stride along open approach path with grass, sakura/maples, and golden sky behind
	var p3x := TerrainMath.get_path_center_x(23.5)
	var p3z := 23.5
	var p3y := TerrainMath.get_height(p3x, p3z)
	player.set_hud_visible(false)
	player.position = Vector3(p3x, p3y, p3z)
	player.set_pose_for_capture("Run", 0.24, -0.35)
	capture_cam.fov = 44.0
	capture_cam.position = Vector3(p3x + 2.95, p3y + 1.05, p3z + 1.85)
	capture_cam.look_at(Vector3(p3x - 0.6, p3y + 1.18, p3z - 1.2), Vector3.UP)
	capture_cam.current = true
	for _f in range(3):
		await get_tree().process_frame
	var img3 := get_viewport().get_texture().get_image()
	print("HERO SHOT 3 err=", img3.save_png(out_dir + "/03_" + prefix + "_running.png"), " size=", img3.get_width(), "x", img3.get_height())

	# Shot 4: Hero in dynamic Attack pose on open dry grassy bank overlooking reflective pond & waterfall
	var p4x := 13.2
	var p4z := 4.4
	var p4y := TerrainMath.get_height(p4x, p4z)
	player.set_hud_visible(false)
	player.position = Vector3(p4x, p4y, p4z)
	player.set_pose_for_capture("Attack", 0.35, -1.25)
	capture_cam.fov = 50.0
	var c4y := TerrainMath.get_height(10.2, 5.6) + 2.15
	capture_cam.position = Vector3(10.2, c4y, 5.6)
	capture_cam.look_at(Vector3(22.0, p4y + 0.7, -7.2), Vector3.UP)
	capture_cam.current = true
	for _f in range(3):
		await get_tree().process_frame
	var img4 := get_viewport().get_texture().get_image()
	print("HERO SHOT 4 err=", img4.save_png(out_dir + "/04_" + prefix + "_action_pond.png"), " size=", img4.get_width(), "x", img4.get_height())

	get_tree().quit()

func _run_roster_capture_sequence(hero_ids: Array) -> void:
	var capture_cam := Camera3D.new()
	capture_cam.name = "RosterCaptureCamera"
	capture_cam.near = 0.08
	capture_cam.far = 420.0
	add_child(capture_cam)

	print("ROSTER CAPTURE WARMUP START")
	for _i in range(4):
		await get_tree().process_frame

	for hero_id in hero_ids:
		player.switch_hero(hero_id)
		var out_dir: String = "res://captures/" + hero_id
		var h: float = (player as PlayerController).get_hero_height(hero_id)

		# Shot 1: Close-up 3/4 front portrait, framed relative to each hero's measured height
		var p1x := TerrainMath.get_path_center_x(19.5)
		var p1y := TerrainMath.get_height(p1x, 19.5)
		player.set_hud_visible(false)
		player.position = Vector3(p1x, p1y, 19.5)
		player.set_pose_for_capture("Idle", 0.35, PI - 0.32)
		capture_cam.fov = 34.0
		capture_cam.position = Vector3(p1x + 0.65, p1y + h * 0.845, 19.5 + 2.05)
		capture_cam.look_at(Vector3(p1x, p1y + h * 0.73, 19.5), Vector3.UP)
		capture_cam.current = true
		for _f in range(3):
			await get_tree().process_frame
		var img1 := get_viewport().get_texture().get_image()
		print("ROSTER SHOT 1 (", hero_id, ") err=", img1.save_png(out_dir + "/01_" + hero_id + "_closeup_front.png"), " height=", h)

		# Shot 2: 3rd-person full-body view near Torii gate using player's own camera rig
		# (pivot height auto-adjusts per hero stature via switch_hero -> _update_camera_pivot_for_hero)
		var p2x := TerrainMath.get_path_center_x(20.5)
		var p2y := TerrainMath.get_height(p2x, 20.5)
		player.set_hud_visible(true)
		player.position = Vector3(p2x, p2y, 20.5)
		player.set_pose_for_capture("Idle", 0.6, 0.08)
		player.cam_yaw = -0.05
		player.cam_pitch = -0.14
		player._apply_camera_rotation()
		player.camera.current = true
		for _f in range(3):
			await get_tree().process_frame
		var img2 := get_viewport().get_texture().get_image()
		print("ROSTER SHOT 2 (", hero_id, ") err=", img2.save_png(out_dir + "/02_" + hero_id + "_torii_idle.png"))

	get_tree().quit()

func _run_batch2_fast_capture(hero_ids: Array) -> void:
	var capture_cam := Camera3D.new()
	capture_cam.name = "Batch2CaptureCamera"
	capture_cam.fov = 38.0
	capture_cam.near = 0.08
	capture_cam.far = 420.0
	add_child(capture_cam)

	print("BATCH2 CAPTURE WARMUP START")
	for _i in range(4):
		await get_tree().process_frame

	for hero_id in hero_ids:
		player.switch_hero(hero_id)
		var h: float = (player as PlayerController).get_hero_height(hero_id)

		var pz := 19.8
		var px := TerrainMath.get_path_center_x(pz)
		var py := TerrainMath.get_height(px, pz)

		player.set_hud_visible(true)
		player.position = Vector3(px, py, pz)
		player.set_pose_for_capture("Idle", 0.45, PI - 0.30)

		capture_cam.position = Vector3(px + 0.85, py + h * 0.60, pz + 3.9)
		capture_cam.look_at(Vector3(px, py + h * 0.56, pz), Vector3.UP)
		capture_cam.current = true

		for _f in range(3):
			await get_tree().process_frame

		var out_dir: String = "res://captures/" + hero_id
		var img := get_viewport().get_texture().get_image()
		var err := img.save_png(out_dir + "/01_" + hero_id + "_torii_idle.png")
		print("BATCH2 SHOT (", hero_id, ") err=", err, " height=", h)

	get_tree().quit()

func _run_showcase_capture() -> void:
	var out_dir := "res://captures/showcase"
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(out_dir))

	var pc := player as PlayerController

	var capture_cam := Camera3D.new()
	capture_cam.name = "ShowcaseCaptureCamera"
	capture_cam.near = 0.08
	capture_cam.far = 420.0
	add_child(capture_cam)

	print("SHOWCASE CAPTURE WARMUP START")
	for _i in range(4):
		await get_tree().process_frame

	# Shot 1: Character Selector Panel OPEN + Combat Action Bar visible, Luffy, 3/4 front,
	# framed cleanly on the right-center so the left selector panel & bottom combat bar never cover him.
	pc.clear_active_vfx()
	player.switch_hero("luffy")
	var p1x := TerrainMath.get_path_center_x(19.5)
	var p1y := TerrainMath.get_height(p1x, 19.5)
	player.position = Vector3(p1x, p1y, 19.5)
	player.set_pose_for_capture("Idle", 0.35, PI - 0.30)
	player.set_hud_visible(true)
	pc.set_combat_bar_visible(true)
	pc.set_selector_open(true)
	capture_cam.fov = 40.0
	capture_cam.position = Vector3(p1x + 1.25, p1y + 1.38, 19.5 + 3.35)
	capture_cam.look_at(Vector3(p1x - 0.35, p1y + 1.02, 19.5), Vector3.UP)
	capture_cam.current = true
	for _f in range(3):
		await get_tree().process_frame
	var img1 := get_viewport().get_texture().get_image()
	print("SHOWCASE 1 err=", img1.save_png(out_dir + "/01_selector_ui.png"))

	pc.set_selector_open(false)

	# Shot 2: Luffy mid-Attack punch (t=0.45s peak right arm extension) on clean Torii path, 3/4 front combat camera.
	pc.clear_active_vfx()
	player.switch_hero("luffy")
	var p2z := 19.2
	var p2x := TerrainMath.get_path_center_x(p2z)
	var p2y := TerrainMath.get_height(p2x, p2z)
	player.position = Vector3(p2x, p2y, p2z)
	player.set_hud_visible(false)
	pc.set_combat_bar_visible(true)
	player.set_pose_for_capture("Attack", 0.45, PI - 0.38)
	pc.spawn_showcase_vfx("punch", Vector3(0.18, 1.18, -0.58))
	capture_cam.fov = 38.0
	capture_cam.position = Vector3(p2x + 1.45, p2y + 1.28, p2z + 2.85)
	capture_cam.look_at(Vector3(p2x, p2y + 1.02, p2z), Vector3.UP)
	capture_cam.current = true
	for _f in range(3):
		await get_tree().process_frame
	var img2 := get_viewport().get_texture().get_image()
	print("SHOWCASE 2 err=", img2.save_png(out_dir + "/02_combat_punch_luffy.png"))

	# Shot 3: Erza mid-Kick (t=0.80s peak right leg extension) on clean Torii path, 3/4 front combat camera.
	pc.clear_active_vfx()
	player.switch_hero("erza")
	var p3z := 19.2
	var p3x := TerrainMath.get_path_center_x(p3z)
	var p3y := TerrainMath.get_height(p3x, p3z)
	player.position = Vector3(p3x, p3y, p3z)
	player.set_hud_visible(false)
	pc.set_combat_bar_visible(true)
	player.set_pose_for_capture("Kick", 0.80, PI - 0.42)
	pc.spawn_showcase_vfx("kick", Vector3(0.10, 0.82, -0.55))
	capture_cam.fov = 38.0
	capture_cam.position = Vector3(p3x + 1.55, p3y + 1.20, p3z + 2.95)
	capture_cam.look_at(Vector3(p3x, p3y + 0.92, p3z), Vector3.UP)
	capture_cam.current = true
	for _f in range(3):
		await get_tree().process_frame
	var img3 := get_viewport().get_texture().get_image()
	print("SHOWCASE 3 err=", img3.save_png(out_dir + "/03_combat_kick_erza.png"))

	# Shot 4: Escanor mid heavy-Attack combo pose in front of the Torii, golden-hour sun + golden heavy VFX.
	pc.clear_active_vfx()
	player.switch_hero("escanor")
	var p4z := 19.0
	var p4x := TerrainMath.get_path_center_x(p4z)
	var p4y := TerrainMath.get_height(p4x, p4z)
	player.position = Vector3(p4x, p4y, p4z)
	player.set_hud_visible(false)
	pc.set_combat_bar_visible(true)
	player.set_pose_for_capture("Attack", 1.25, PI - 0.40)
	pc.spawn_showcase_vfx("heavy", Vector3(0.32, 2.02, -0.15))
	capture_cam.fov = 40.0
	capture_cam.position = Vector3(p4x + 2.05, p4y + 1.62, p4z + 2.95)
	capture_cam.look_at(Vector3(p4x, p4y + 1.28, p4z), Vector3.UP)
	capture_cam.current = true
	for _f in range(3):
		await get_tree().process_frame
	var img4 := get_viewport().get_texture().get_image()
	print("SHOWCASE 4 err=", img4.save_png(out_dir + "/04_combat_combo_escanor.png"))

	# Shot 5: Shanks full-body 3/4 front Torii idle (same framing as Batch 2/3 heroes).
	pc.clear_active_vfx()
	player.switch_hero("shanks")
	var h5: float = pc.get_hero_height("shanks")
	var p5z := 19.8
	var p5x := TerrainMath.get_path_center_x(p5z)
	var p5y := TerrainMath.get_height(p5x, p5z)
	player.set_hud_visible(true)
	pc.set_combat_bar_visible(false)
	player.position = Vector3(p5x, p5y, p5z)
	player.set_pose_for_capture("Idle", 0.45, PI - 0.30)
	capture_cam.fov = 38.0
	capture_cam.position = Vector3(p5x + 0.85, p5y + h5 * 0.60, p5z + 3.9)
	capture_cam.look_at(Vector3(p5x, p5y + h5 * 0.56, p5z), Vector3.UP)
	capture_cam.current = true
	for _f in range(3):
		await get_tree().process_frame
	var img5 := get_viewport().get_texture().get_image()
	var err5 := img5.save_png(out_dir + "/05_shanks_torii_idle.png")
	var err5b := img5.save_png("res://captures/shanks/02_shanks_torii_idle.png")
	print("SHOWCASE 5 err=", err5, " copy_err=", err5b)

	get_tree().quit()

# --- Opus 5 upgrade showcase --------------------------------------------------

const OPUS5_DIR := "res://captures/opus5_upgrade"

## Feet height for a posed hero, including the lip of the decorative stone steps.
func _stand_height(x: float, z: float) -> float:
	var on_steps := absf(x - TerrainMath.get_path_center_x(z)) < 2.1 and z > -17.5 and z < 13.5
	return TerrainMath.get_surface_height(x, z) + (0.06 if on_steps else 0.0)

func _pose_hero(hero_id: String, pos: Vector2, look_target: Vector3, clip: String, clip_time: float) -> void:
	var pc := player as PlayerController
	pc.switch_hero(hero_id)
	pc.global_position = Vector3(pos.x, _stand_height(pos.x, pos.y), pos.y)
	var to_target := look_target - pc.global_position
	pc.set_pose_for_capture(clip, clip_time, atan2(-to_target.x, -to_target.z))

func _pose_boss(pos: Vector2, facing: Vector3, held_state: MagmaOni.State, state_t: float) -> void:
	if not has_active_boss():
		_create_boss(_arena_center(ARENAS[0]))
	boss.place(Vector3(pos.x, 0.0, pos.y), facing)
	boss.hold_pose(held_state, state_t)

func _hold_all(effects: Array[CombatVfx.Fx], progress: float) -> void:
	for fx in effects:
		if fx != null:
			fx.hold = progress

## Software-friendly warm-up: heavy vegetation is hidden while particles, fog and shaders settle,
## then the complete scene is rendered for the frames that matter. `burst` fires short-lived
## one-shot particles just before the final frames.
func _settle_and_save(file_name: String, warmup_frames: int, burst: Callable = Callable()) -> void:
	var hidden: Array[Node3D] = []
	for child in get_children():
		var n := child as Node3D
		if n != null and n.visible and (n.name.begins_with("FernCluster") or n.name in [&"ForestTrees", &"WindSweptGrass", &"MossyRocks"]):
			n.visible = false
			hidden.append(n)
	for _f in range(warmup_frames):
		await get_tree().process_frame
	for n in hidden:
		n.visible = true
	if burst.is_valid():
		burst.call()
	for _f in range(3):
		await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	var err := img.save_png(OPUS5_DIR + "/" + file_name)
	print("OPUS5 CAPTURE: ", file_name, " err=", err, " size=", img.get_width(), "x", img.get_height())

## Frames a shot from path-relative coordinates: (x offset, height above ground, z).
func _aim_capture_camera(cam: Camera3D, from: Vector3, to: Vector3, fov: float, roll_deg: float = 0.0) -> void:
	var eye := Vector3(from.x, TerrainMath.get_surface_height(from.x, from.z) + from.y, from.z)
	var aim := Vector3(to.x, TerrainMath.get_surface_height(to.x, to.z) + to.y, to.z)
	cam.fov = fov
	cam.look_at_from_position(eye, aim, Vector3.UP)
	cam.rotate_object_local(Vector3.FORWARD, deg_to_rad(roll_deg))

func _stage_vitals(boss_hp: float, boss_trail: float, posture: float, hero_hp: float, hero_trail: float, hero_stamina: float) -> void:
	var pc := player as PlayerController
	boss.hp = MagmaOni.MAX_HP * boss_hp
	boss.stagger = MagmaOni.MAX_STAGGER * posture
	pc.hp = PlayerController.MAX_HP * hero_hp
	pc.stamina = PlayerController.MAX_STAMINA * hero_stamina
	await get_tree().process_frame
	pc.combat_hud.settle_for_capture(boss_trail, hero_trail)

func _run_opus5_upgrade_capture() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OPUS5_DIR))
	var pc := player as PlayerController
	var cam := Camera3D.new()
	cam.name = "Opus5CaptureCamera"
	cam.near = 0.08
	cam.far = 420.0
	add_child(cam)
	cam.current = true
	pc.set_hud_visible(true)
	pc.set_combat_bar_visible(true)
	await get_tree().physics_frame

	var shots: Array[Callable] = [_shot_volcanic_clash, _shot_slam_impact, _shot_dusk_duel, _shot_oni_closeup, _shot_roster_check]
	for i in range(shots.size()):
		if opus5_shot_filter == 0 or opus5_shot_filter == i + 1:
			combat_vfx.clear_all()
			await shots[i].call(cam)
	get_tree().quit()

func _shot_volcanic_clash(cam: Camera3D) -> void:
	atmosphere.set_volcanic(true, true)
	_pose_boss(Vector2(1.7, -14.4), Vector3(-0.55, 0.0, 1.0), MagmaOni.State.TELEGRAPH_SWEEP, 0.92)
	_pose_hero("ronin", Vector2(-1.3, -11.0), boss.global_position, "Attack", 0.45)
	await _stage_vitals(0.68, 0.79, 0.55, 0.74, 0.86, 0.58)
	_aim_capture_camera(cam, Vector3(0.1, 2.5, -6.2), Vector3(0.1, 1.75, -13.0), 50.0, 2.0)
	_hold_all((player as PlayerController).spawn_weapon_trail("heavy"), 0.34)
	var contact := boss.global_position.lerp(player.global_position, 0.42) + Vector3.UP * 1.7
	await _settle_and_save("01_volcanic_boss_clash.png", 12, func() -> void:
		combat_vfx.spawn_hit(contact, Vector3(0.5, 0.5, 0.6), combat_vfx.hero_color("ronin"), 1.4))

func _shot_slam_impact(cam: Camera3D) -> void:
	atmosphere.set_volcanic(true, true)
	_pose_boss(Vector2(0.4, -15.4), Vector3(-0.2, 0.0, 1.0), MagmaOni.State.ATTACK_SLAM, 0.42)
	_pose_hero("sasuke", Vector2(-3.4, -10.2), boss.global_position, "Jump", 0.75)
	player.global_position.y += 0.9
	await _stage_vitals(0.41, 0.46, 0.30, 0.52, 0.71, 0.36)
	_aim_capture_camera(cam, Vector3(1.4, 2.9, -4.6), Vector3(-0.3, 1.2, -13.4), 54.0, -2.5)
	await _settle_and_save("02_boss_slam_impact.png", 12, func() -> void:
		_hold_all(boss.spawn_slam_fx(boss.slam_point()), 0.44))

func _shot_dusk_duel(cam: Camera3D) -> void:
	atmosphere.set_volcanic(false, true)
	_pose_boss(Vector2(1.6, -15.0), Vector3(-0.6, 0.0, 1.0), MagmaOni.State.IDLE_MENACE, 0.3)
	_pose_hero("escanor", Vector2(-1.7, -11.0), boss.global_position, "Idle", 1.0)
	await _stage_vitals(1.0, 1.0, 0.0, 1.0, 1.0, 1.0)
	_aim_capture_camera(cam, Vector3(0.85, 1.85, -7.4), Vector3(0.15, 2.0, -13.8), 48.0)
	await _settle_and_save("03_dusk_escanor_vs_boss.png", 12)

func _shot_oni_closeup(cam: Camera3D) -> void:
	atmosphere.set_volcanic(true, true)
	_pose_boss(Vector2(0.4, -14.6), Vector3(0.0, 0.0, 1.0), MagmaOni.State.IDLE_MENACE, 0.3)
	player.visible = false
	_pose_hero("ronin", Vector2(0.0, -4.0), boss.global_position, "Idle", 1.0)
	(player as PlayerController).set_hud_visible(false)
	(player as PlayerController).set_combat_bar_visible(false)
	_aim_capture_camera(cam, Vector3(-2.7, 2.1, -10.2), Vector3(0.45, 3.0, -14.6), 44.0)
	await _settle_and_save("04_magma_oni_closeup.png", 14, func() -> void:
		combat_vfx.spawn_embers(boss.global_position + Vector3.UP * 0.6, 70, 1.8, 3.4, 1.6))
	player.visible = true
	(player as PlayerController).set_hud_visible(true)
	(player as PlayerController).set_combat_bar_visible(true)

func _shot_roster_check(cam: Camera3D) -> void:
	atmosphere.set_volcanic(false, true)
	var pc := player as PlayerController
	_pose_boss(Vector2(1.7, -14.8), Vector3(-0.3, 0.0, 1.0), MagmaOni.State.IDLE_MENACE, 0.3)
	_pose_hero("naruto", Vector2(-0.6, -10.4), cam.global_position, "Idle", 0.8)
	await _stage_vitals(0.86, 0.92, 0.2, 0.92, 0.96, 0.80)
	_aim_capture_camera(cam, Vector3(-0.6, 1.8, -5.6), Vector3(-0.6, 1.8, -13.0), 54.0)
	var to_cam := cam.global_position - pc.global_position
	pc.set_pose_for_capture("Idle", 0.8, atan2(-to_cam.x, -to_cam.z))
	pc.set_selector_open(true)
	await _settle_and_save("05_hero_roster_check.png", 12)
