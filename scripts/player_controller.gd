class_name PlayerController
extends CharacterBody3D

const HERO_MODELS := {
	"ronin": "res://assets/models/hero/ronin_hero_animated.glb",
	"naruto": "res://assets/models/hero/naruto_hero_animated.glb",
	"luffy": "res://assets/models/hero/luffy_hero_animated.glb",
	"sasuke": "res://assets/models/hero/sasuke_hero_animated.glb",
	"meliodas": "res://assets/models/hero/meliodas_hero_animated.glb",
	"shanks": "res://assets/models/hero/shanks_hero_animated.glb",
	"natsu": "res://assets/models/hero/natsu_hero_animated.glb",
	"kaito": "res://assets/models/hero/kaito_hero_animated.glb",
	"erza": "res://assets/models/hero/erza_hero_animated.glb",
	"diane": "res://assets/models/hero/diane_hero_animated.glb",
	"shinra": "res://assets/models/hero/shinra_hero_animated.glb",
	"acnologia": "res://assets/models/hero/acnologia_hero_animated.glb",
	"itachi": "res://assets/models/hero/itachi_hero_animated.glb",
	"escanor": "res://assets/models/hero/escanor_hero_animated.glb",
}
const HERO_LABELS := {
	"ronin": "Ronin",
	"naruto": "Naruto",
	"luffy": "Luffy",
	"sasuke": "Sasuke",
	"meliodas": "Meliodas",
	"shanks": "Shanks",
	"natsu": "Natsu",
	"kaito": "Kaito",
	"erza": "Erza",
	"diane": "Diane",
	"shinra": "Shinra",
	"acnologia": "Acnologia",
	"itachi": "Itachi",
	"escanor": "Escanor",
}
const HERO_ORDER := ["ronin", "naruto", "luffy", "sasuke", "meliodas", "shanks", "natsu", "kaito", "erza", "diane", "shinra", "acnologia", "itachi", "escanor"]
const COMBO_CLIPS := ["Attack", "Kick", "Attack"]
const COMBO_SEGMENT_TIME := 0.72

@export var default_hero: String = "naruto"
@export var walk_speed: float = 4.8
@export var sprint_speed: float = 8.4
@export var jump_velocity: float = 5.4
@export var gravity: float = 16.0
@export var mouse_sensitivity: float = 0.0028

var cam_yaw: float = 0.0
var cam_pitch: float = -0.22

var pivot: Node3D
var spring_arm: SpringArm3D
var camera: Camera3D
var combat_camera: Camera3D
var visual_root: Node3D
var hero_model: Node3D
var skeleton: Skeleton3D
var anim_player: AnimationPlayer
var hud_panel: Control
var hud_label: Label
var selector_toggle_button: Button
var selector_panel: PanelContainer
var selector_buttons: Dictionary = {}
var combat_bar: PanelContainer
var combat_buttons: Dictionary = {}
var slowmo_badge: Label
var guard_shield: MeshInstance3D

var hero_models: Dictionary = {}
var hero_skeletons: Dictionary = {}
var hero_anim_players: Dictionary = {}
var hero_heights: Dictionary = {}
var current_hero_id: String = "naruto"

var current_anim: String = ""
var action_anim: String = ""
var action_timer: float = 0.0
var capture_pose_locked: bool = false

var selector_open: bool = false
var guard_active: bool = false
var slowmo_active: bool = false
var combat_camera_active: bool = false
var combo_active: bool = false
var combo_step: int = 0

var strike_impulse: Vector3 = Vector3.ZERO
var camera_punch_timer: float = 0.0
var camera_punch_strength: float = 0.0
var dodge_lean_timer: float = 0.0
var vfx_time: float = 0.0
var active_vfx: Array = []

func _ready() -> void:
	floor_max_angle = deg_to_rad(50.0)
	floor_snap_length = 0.35

	var col := CollisionShape3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = 0.34
	cap.height = 1.76
	col.shape = cap
	col.position = Vector3(0.0, 0.88, 0.0)
	add_child(col)

	_build_hero_visuals()
	_build_guard_shield()
	_build_camera_rig()
	_build_hud()
	switch_hero(default_hero if HERO_MODELS.has(default_hero) else "naruto")

func _build_hero_visuals() -> void:
	visual_root = Node3D.new()
	visual_root.name = "HeroVisual"
	add_child(visual_root)

	for hero_id in HERO_ORDER:
		var path: String = HERO_MODELS[hero_id]
		var scene := load(path) as PackedScene
		if scene == null:
			push_error("Failed to load hero model: " + path)
			continue

		var inst := scene.instantiate() as Node3D
		inst.name = hero_id.capitalize() + "HeroModel"
		# glTF/Meshy biped faces +Z locally; Godot CharacterBody3D forward is -Z
		inst.rotation.y = PI
		inst.visible = false
		visual_root.add_child(inst)

		_polish_hero_materials(inst)
		var refs := _setup_animation_player(inst)
		hero_models[hero_id] = inst
		if refs["skeleton"] != null:
			hero_skeletons[hero_id] = refs["skeleton"]
		if refs["anim_player"] != null:
			hero_anim_players[hero_id] = refs["anim_player"]

	for hero_id in HERO_ORDER:
		hero_heights[hero_id] = get_hero_height(hero_id)

func switch_hero(hero_id: String) -> void:
	if not hero_models.has(hero_id):
		return

	var prev_anim := current_anim if current_anim != "" else "Idle"
	var prev_pos := 0.0
	var prev_playing := false
	if anim_player != null and anim_player.has_animation(prev_anim):
		prev_pos = anim_player.current_animation_position
		prev_playing = anim_player.is_playing()

	for id in hero_models.keys():
		var m := hero_models[id] as Node3D
		if m != null:
			m.visible = (id == hero_id)

	current_hero_id = hero_id
	hero_model = hero_models.get(hero_id, null) as Node3D
	skeleton = hero_skeletons.get(hero_id, null) as Skeleton3D
	anim_player = hero_anim_players.get(hero_id, null) as AnimationPlayer

	if anim_player != null:
		var target_clip := prev_anim if anim_player.has_animation(prev_anim) else "Idle"
		if anim_player.has_animation(target_clip):
			anim_player.play(target_clip, 0.0, 1.0)
			var anim := anim_player.get_animation(target_clip)
			if anim != null and anim.length > 0.02:
				anim_player.seek(fmod(prev_pos, anim.length), true)
			if capture_pose_locked and not prev_playing:
				anim_player.pause()
			current_anim = target_clip

	_update_camera_pivot_for_hero(hero_id)
	_update_guard_shield_for_hero(hero_id)
	_update_combat_camera_transform()
	_refresh_selector_highlight()
	_update_hud_text()

func get_hero_height(hero_id: String) -> float:
	var m := hero_models.get(hero_id, null) as Node3D
	if m == null:
		return 1.75
	var combined := AABB()
	var first := true
	for n in m.find_children("*", "MeshInstance3D", true, false):
		var mi := n as MeshInstance3D
		if mi == null or mi.mesh == null:
			continue
		var world_aabb: AABB = mi.global_transform * mi.mesh.get_aabb()
		if first:
			combined = world_aabb
			first = false
		else:
			combined = combined.merge(world_aabb)
	if first:
		return 1.75
	var height := combined.size.y
	if height > 0.005 and height < 0.2:
		height *= 100.0
	return height

func _update_camera_pivot_for_hero(hero_id: String) -> void:
	if pivot == null:
		return
	var h := get_hero_height(hero_id)
	# Keep the orbit pivot roughly at chest/head height for any hero stature
	pivot.position.y = clampf(h * 0.88, 1.05, 1.95)

func cycle_hero(direction: int = 1) -> void:
	var idx := HERO_ORDER.find(current_hero_id)
	var count := HERO_ORDER.size()
	var next_id: String = HERO_ORDER[((idx + direction) % count + count) % count]
	switch_hero(next_id)

func cycle_hero_prev() -> void:
	cycle_hero(-1)

func _polish_hero_materials(root: Node) -> void:
	var meshes := root.find_children("*", "MeshInstance3D", true, false)
	for n in meshes:
		var mi := n as MeshInstance3D
		if mi == null:
			continue
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
		if mi.mesh == null:
			continue
		for surf_idx in range(mi.mesh.get_surface_count()):
			var src_mat := mi.get_active_material(surf_idx)
			if src_mat is StandardMaterial3D:
				var mat := (src_mat as StandardMaterial3D).duplicate() as StandardMaterial3D
				# Preserve all PBR textures (albedo, normal, metallic-roughness)
				# Tune roughness & metallic so fabric/skin never looks wet or plastic under golden-hour HDRI
				mat.roughness = maxf(mat.roughness, 0.92)
				mat.metallic = clampf(mat.metallic, 0.0, 0.45)
				mat.metallic_specular = 0.35
				if mat.normal_enabled:
					mat.normal_scale = 1.0
				# Subtle warm rim light for crisp anime/Sekiro silhouette readability
				mat.rim_enabled = true
				mat.rim = 0.22
				mat.rim_tint = 0.48
				mi.set_surface_override_material(surf_idx, mat)

func _setup_animation_player(root: Node) -> Dictionary:
	var found_skel: Skeleton3D = null
	var skels := root.find_children("*", "Skeleton3D", true, false)
	if skels.size() > 0:
		found_skel = skels[0] as Skeleton3D

	var found_player: AnimationPlayer = null
	var players := root.find_children("*", "AnimationPlayer", true, false)
	if players.size() == 0:
		push_warning("No AnimationPlayer found in hero model: " + root.name)
		return {"skeleton": found_skel, "anim_player": null}

	found_player = players[0] as AnimationPlayer
	var looping_clips := ["Idle", "Walk", "Run"]
	for clip_name in found_player.get_animation_list():
		var anim := found_player.get_animation(clip_name)
		if anim != null:
			anim.loop_mode = Animation.LOOP_LINEAR if clip_name in looping_clips else Animation.LOOP_NONE

	if found_player.has_animation("Idle"):
		found_player.play("Idle")

	return {"skeleton": found_skel, "anim_player": found_player}

func _play_anim(clip_name: String, blend: float = 0.16, speed: float = 1.0) -> void:
	if anim_player == null or not anim_player.has_animation(clip_name):
		return
	if current_anim == clip_name and anim_player.is_playing():
		return
	anim_player.play(clip_name, blend, speed)
	current_anim = clip_name

func trigger_action(clip_name: String) -> void:
	if anim_player == null or not anim_player.has_animation(clip_name):
		return
	action_anim = clip_name
	var anim := anim_player.get_animation(clip_name)
	action_timer = anim.length if anim != null else 1.0
	anim_player.play(clip_name, 0.10, 1.0)
	current_anim = clip_name

func do_victory() -> void:
	trigger_action("Victory")

func do_punch() -> void:
	_start_strike("Attack", 1.35, 0.42, "punch", 3.2, 0.12)

func do_kick() -> void:
	_start_strike("Kick", 1.35, 0.38, "kick", 3.6, 0.14)

func _start_strike(clip_name: String, speed: float, vfx_delay: float, vfx_kind: String, impulse: float, punch_strength: float) -> void:
	if combo_active or anim_player == null or not anim_player.has_animation(clip_name):
		return
	anim_player.play(clip_name, 0.10, speed)
	var anim := anim_player.get_animation(clip_name)
	action_anim = clip_name
	action_timer = (anim.length / speed) if anim != null else 0.6
	current_anim = clip_name
	_apply_forward_impulse(impulse)
	_camera_punch(punch_strength)
	await get_tree().create_timer(vfx_delay, true, false, true).timeout
	if current_anim == clip_name:
		_spawn_strike_vfx(vfx_kind)

func start_combo() -> void:
	if combo_active:
		return
	combo_active = true
	combo_step = 0
	_play_combo_step()

func _play_combo_step() -> void:
	if combo_step >= COMBO_CLIPS.size():
		combo_active = false
		return
	var clip: String = COMBO_CLIPS[combo_step]
	var speed := 1.35 if combo_step < 2 else 1.1
	if anim_player != null and anim_player.has_animation(clip):
		anim_player.play(clip, 0.10, speed)
		current_anim = clip
	action_anim = clip
	action_timer = COMBO_SEGMENT_TIME
	_apply_forward_impulse(3.0 + float(combo_step) * 1.5)
	_camera_punch(0.10 + float(combo_step) * 0.05)
	var vfx_kind := "punch" if combo_step == 0 else ("kick" if combo_step == 1 else "heavy")
	_schedule_combo_vfx(vfx_kind, 0.30 + float(combo_step) * 0.05, combo_step)

func _schedule_combo_vfx(kind: String, delay: float, step: int) -> void:
	await get_tree().create_timer(delay, true, false, true).timeout
	if combo_active and combo_step == step:
		_spawn_strike_vfx(kind)
		if step == COMBO_CLIPS.size() - 1:
			_apply_hit_stop()

func _apply_hit_stop() -> void:
	Engine.time_scale = 0.05
	await get_tree().create_timer(0.04, true, false, true).timeout
	Engine.time_scale = 0.35 if slowmo_active else 1.0

func do_dodge() -> void:
	if visual_root == null or combo_active:
		return
	var input_vec := Input.get_vector("move_left", "move_right", "move_forward", "move_back")
	var basis_yaw := Basis(Vector3.UP, cam_yaw)
	var dash_dir := basis_yaw * Vector3(input_vec.x, 0.0, input_vec.y)
	if dash_dir.length_squared() < 0.01:
		dash_dir = -visual_root.global_transform.basis.z
	dash_dir.y = 0.0
	dash_dir = dash_dir.normalized()
	strike_impulse = dash_dir * 8.5
	dodge_lean_timer = 0.22
	_spawn_dust_puff(visual_root.global_position + Vector3(0.0, 0.05, 0.0))

func toggle_guard() -> void:
	guard_active = not guard_active
	if guard_shield != null:
		guard_shield.visible = guard_active
	_style_combat_button(combat_buttons.get("guard"), guard_active)

func toggle_slowmo() -> void:
	slowmo_active = not slowmo_active
	Engine.time_scale = 0.35 if slowmo_active else 1.0
	_style_combat_button(combat_buttons.get("slowmo"), slowmo_active)
	if slowmo_badge != null:
		slowmo_badge.visible = slowmo_active

func toggle_combat_camera() -> void:
	combat_camera_active = not combat_camera_active
	_update_combat_camera_transform()
	if combat_camera_active:
		if combat_camera != null:
			combat_camera.current = true
	elif camera != null:
		camera.current = true
	_style_combat_button(combat_buttons.get("cam"), combat_camera_active)

func _update_combat_camera_transform() -> void:
	if combat_camera == null or visual_root == null:
		return
	var h := get_hero_height(current_hero_id)
	combat_camera.position = Vector3(0.78, h * 0.82, -1.55)
	combat_camera.look_at(visual_root.global_transform * Vector3(0.0, h * 0.74, 0.0), Vector3.UP)

func _apply_forward_impulse(strength: float) -> void:
	if visual_root == null:
		return
	var forward_dir := -visual_root.global_transform.basis.z
	forward_dir.y = 0.0
	if forward_dir.length_squared() < 0.0001:
		return
	strike_impulse = forward_dir.normalized() * strength

func _camera_punch(strength: float) -> void:
	camera_punch_timer = 0.14
	camera_punch_strength = strength

func set_pose_for_capture(clip_name: String, seek_time: float, model_yaw: float) -> void:
	capture_pose_locked = true
	combo_active = false
	dodge_lean_timer = 0.0
	velocity = Vector3.ZERO
	if visual_root != null:
		visual_root.rotation.y = model_yaw
	if anim_player != null and anim_player.has_animation(clip_name):
		anim_player.play(clip_name, 0.0, 1.0)
		var anim := anim_player.get_animation(clip_name)
		var t := clampf(seek_time, 0.0, maxf(0.0, anim.length - 0.02)) if anim != null else seek_time
		anim_player.seek(t, true)
		anim_player.pause()
		current_anim = clip_name

# --- Procedural combat VFX ---------------------------------------------

func clear_active_vfx() -> void:
	for entry in active_vfx:
		var node = entry.get("node", null)
		if is_instance_valid(node):
			node.queue_free()
	active_vfx.clear()

func spawn_showcase_vfx(kind: String, local_offset: Vector3) -> void:
	if visual_root == null:
		return
	var world_pos: Vector3 = visual_root.global_transform * local_offset
	match kind:
		"punch":
			_spawn_impact_flash(world_pos, Color(1.0, 0.88, 0.55), 0.45)
			_spawn_shockwave_ring(world_pos, Color(1.0, 0.78, 0.38), 0.75)
			_spawn_spark_streaks(world_pos, Color(1.0, 0.82, 0.42), 0.65)
			_spawn_light_burst(world_pos, Color(1.0, 0.75, 0.4), 10.0)
		"kick":
			_spawn_impact_flash(world_pos, Color(0.65, 0.88, 1.0), 0.38)
			_spawn_shockwave_ring(world_pos, Color(0.60, 0.86, 1.0), 0.88)
			_spawn_spark_streaks(world_pos, Color(0.75, 0.94, 1.0), 0.68)
			_spawn_light_burst(world_pos, Color(0.6, 0.8, 1.0), 9.0)
		"heavy":
			_spawn_impact_flash(world_pos, Color(1.0, 0.68, 0.22), 0.62)
			_spawn_shockwave_ring(world_pos, Color(1.0, 0.72, 0.26), 1.05)
			_spawn_spark_streaks(world_pos, Color(1.0, 0.78, 0.32), 0.85)
			_spawn_light_burst(world_pos, Color(1.0, 0.55, 0.15), 16.0)

func _spawn_strike_vfx(kind: String) -> void:
	var offset := Vector3(0.0, 1.0, -0.65) if kind == "kick" else Vector3(0.35, 1.45, -0.5)
	spawn_showcase_vfx(kind, offset)

func _add_vfx(node: Node3D, world_pos: Vector3, life: float, kind: String) -> Dictionary:
	get_tree().current_scene.add_child(node)
	node.global_position = world_pos
	var entry := {"node": node, "age": 0.0, "life": life, "kind": kind}
	active_vfx.append(entry)
	return entry

func _fade_material(node: Node3D, alpha: float) -> void:
	if not (node is MeshInstance3D):
		return
	var mat := (node as MeshInstance3D).get_surface_override_material(0) as StandardMaterial3D
	if mat == null:
		return
	var c: Color = mat.albedo_color
	c.a = clampf(alpha, 0.0, 1.0)
	mat.albedo_color = c
	if mat.emission_enabled:
		mat.emission_energy_multiplier = maxf(0.0, alpha) * float(mat.get_meta("base_emission", 4.0))

func _spawn_impact_flash(pos: Vector3, color: Color, scale: float) -> void:
	var mi := MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = 0.11
	sm.height = 0.22
	sm.radial_segments = 16
	sm.rings = 10
	mi.mesh = sm
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.albedo_color = Color(color.r, color.g, color.b, 0.55)
	mat.emission_enabled = true
	mat.emission = color
	mat.emission_energy_multiplier = 4.5
	mat.set_meta("base_emission", 4.5)
	mi.set_surface_override_material(0, mat)
	mi.scale = Vector3.ONE * scale
	var entry := _add_vfx(mi, pos, 0.28, "flash")
	entry["base_scale"] = scale

func _spawn_shockwave_ring(pos: Vector3, color: Color, scale: float) -> void:
	var mi := MeshInstance3D.new()
	var tm := TorusMesh.new()
	tm.inner_radius = 0.34
	tm.outer_radius = 0.375
	tm.rings = 32
	tm.ring_segments = 12
	mi.mesh = tm
	mi.rotation.x = PI / 2.0
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.albedo_color = Color(color.r, color.g, color.b, 0.48)
	mat.emission_enabled = true
	mat.emission = color
	mat.emission_energy_multiplier = 3.2
	mat.set_meta("base_emission", 3.2)
	mi.set_surface_override_material(0, mat)
	mi.scale = Vector3(0.2, 1.0, 0.2)
	var entry := _add_vfx(mi, pos, 0.36, "ring")
	entry["base_scale"] = scale

func _spawn_spark_streaks(pos: Vector3, color: Color, scale: float) -> void:
	var wrapper := Node3D.new()
	var streaks: Array = []
	var count := 9
	for i in range(count):
		var ang := (float(i) / float(count)) * TAU + randf() * 0.25
		var dir := Vector3(cos(ang), randf_range(-0.35, 0.45), sin(ang)).normalized()
		var sn := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = Vector3(0.014, 0.014, 0.24)
		sn.mesh = bm
		sn.look_at_from_position(Vector3.ZERO, dir, Vector3.UP)
		var mat := StandardMaterial3D.new()
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		mat.albedo_color = Color(color.r, color.g, color.b, 0.65)
		mat.emission_enabled = true
		mat.emission = color
		mat.emission_energy_multiplier = 4.5
		mat.set_meta("base_emission", 4.5)
		sn.set_surface_override_material(0, mat)
		wrapper.add_child(sn)
		streaks.append({"node": sn, "dir": dir})
	var entry := _add_vfx(wrapper, pos, 0.3, "sparks")
	entry["base_scale"] = scale
	entry["streaks"] = streaks

func _spawn_light_burst(pos: Vector3, color: Color, energy: float) -> void:
	var light := OmniLight3D.new()
	light.light_color = color
	light.light_energy = energy
	light.omni_range = 4.5
	var entry := _add_vfx(light, pos, 0.22, "light")
	entry["base_energy"] = energy

func _spawn_dust_puff(pos: Vector3) -> void:
	var mi := MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = 0.28
	sm.height = 0.18
	sm.radial_segments = 10
	sm.rings = 4
	mi.mesh = sm
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.albedo_color = Color(0.82, 0.76, 0.62, 0.55)
	mat.set_meta("base_emission", 0.0)
	mi.set_surface_override_material(0, mat)
	mi.scale = Vector3.ONE * 0.4
	var entry := _add_vfx(mi, pos, 0.45, "dust")
	entry["base_scale"] = 0.4

func _update_active_vfx(delta: float) -> void:
	var i := active_vfx.size() - 1
	while i >= 0:
		var entry: Dictionary = active_vfx[i]
		if capture_pose_locked:
			entry["age"] = float(entry["life"]) * 0.28
		else:
			entry["age"] = float(entry["age"]) + delta
		var life: float = entry["life"]
		var t: float = clampf(float(entry["age"]) / life, 0.0, 1.0)
		var node = entry["node"]
		if not is_instance_valid(node):
			active_vfx.remove_at(i)
			i -= 1
			continue
		match entry["kind"]:
			"flash":
				var sc: float = lerpf(float(entry["base_scale"]), float(entry["base_scale"]) * 1.8, t)
				(node as Node3D).scale = Vector3.ONE * sc
				_fade_material(node, 1.0 - t)
			"ring":
				var sc2: float = lerpf(0.2, float(entry["base_scale"]), ease(t, 0.4))
				(node as Node3D).scale = Vector3(sc2, 1.0, sc2)
				_fade_material(node, 1.0 - t)
			"light":
				var l := node as OmniLight3D
				if l != null:
					l.light_energy = float(entry["base_energy"]) * (1.0 - t)
			"dust":
				var sc3: float = lerpf(float(entry["base_scale"]), float(entry["base_scale"]) * 2.2, t)
				(node as Node3D).scale = Vector3.ONE * sc3
				_fade_material(node, (1.0 - t) * 0.8)
			"sparks":
				for streak in entry["streaks"]:
					var sn: Node3D = streak["node"]
					var dir: Vector3 = streak["dir"]
					sn.position = dir * (float(entry["base_scale"]) * 2.2) * t
					_fade_material(sn, 1.0 - t)
		if t >= 1.0:
			node.queue_free()
			active_vfx.remove_at(i)
		i -= 1

func _build_guard_shield() -> void:
	guard_shield = MeshInstance3D.new()
	guard_shield.name = "GuardShield"
	var sm := SphereMesh.new()
	sm.radius = 1.0
	sm.height = 2.0
	sm.radial_segments = 20
	sm.rings = 12
	guard_shield.mesh = sm
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.albedo_color = Color(0.55, 0.92, 0.95, 0.16)
	mat.emission_enabled = true
	mat.emission = Color(0.95, 0.78, 0.35)
	mat.emission_energy_multiplier = 1.4
	guard_shield.set_surface_override_material(0, mat)
	guard_shield.visible = false
	visual_root.add_child(guard_shield)

func _update_guard_shield_for_hero(hero_id: String) -> void:
	if guard_shield == null:
		return
	var h := get_hero_height(hero_id)
	guard_shield.position.y = h * 0.52
	guard_shield.scale = Vector3.ONE * (h * 0.46)

func _update_guard_shield(delta: float) -> void:
	if guard_shield == null or not guard_active:
		return
	var mat := guard_shield.get_surface_override_material(0) as StandardMaterial3D
	if mat != null:
		var pulse := 0.5 + 0.5 * sin(vfx_time * 4.0)
		var c: Color = mat.albedo_color
		c.a = 0.12 + 0.08 * pulse
		mat.albedo_color = c
		mat.emission_energy_multiplier = 1.1 + 0.5 * pulse

func _update_camera_punch(delta: float) -> void:
	if camera == null:
		return
	if camera_punch_timer > 0.0:
		camera_punch_timer = maxf(0.0, camera_punch_timer - delta)
		var t := camera_punch_timer / 0.14
		camera.v_offset = -0.035 * camera_punch_strength * t
		camera.h_offset = sin(camera_punch_timer * 50.0) * 0.015 * camera_punch_strength * t
	elif camera.v_offset != 0.0 or camera.h_offset != 0.0:
		camera.v_offset = 0.0
		camera.h_offset = 0.0

func _update_dodge_lean(delta: float) -> void:
	if visual_root == null:
		return
	if dodge_lean_timer > 0.0:
		dodge_lean_timer = maxf(0.0, dodge_lean_timer - delta)
		var t := dodge_lean_timer / 0.22
		visual_root.rotation.x = -0.12 * t
	elif visual_root.rotation.x != 0.0:
		visual_root.rotation.x = 0.0

# --- Camera rig & HUD -----------------------------------------------------

func _build_camera_rig() -> void:
	pivot = Node3D.new()
	pivot.name = "CameraPivot"
	pivot.position = Vector3(0.0, 1.55, 0.0)
	add_child(pivot)

	spring_arm = SpringArm3D.new()
	spring_arm.spring_length = 4.2
	spring_arm.margin = 0.35
	spring_arm.position = Vector3(0.40, 0.20, 0.0)
	pivot.add_child(spring_arm)

	camera = Camera3D.new()
	camera.name = "PlayerCamera"
	camera.fov = 56.0
	camera.near = 0.1
	camera.far = 400.0
	spring_arm.add_child(camera)
	_apply_camera_rotation()

	combat_camera = Camera3D.new()
	combat_camera.name = "CombatCamera"
	combat_camera.fov = 42.0
	combat_camera.near = 0.05
	combat_camera.far = 400.0
	combat_camera.current = false
	visual_root.add_child(combat_camera)

func _build_hud() -> void:
	var layer := CanvasLayer.new()
	layer.name = "HUDLayer"
	add_child(layer)

	hud_panel = PanelContainer.new()
	hud_panel.position = Vector2(18, 18)
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.05, 0.06, 0.08, 0.58)
	sb.corner_radius_top_left = 8
	sb.corner_radius_top_right = 8
	sb.corner_radius_bottom_left = 8
	sb.corner_radius_bottom_right = 8
	sb.content_margin_left = 14
	sb.content_margin_right = 14
	sb.content_margin_top = 8
	sb.content_margin_bottom = 8
	hud_panel.add_theme_stylebox_override("panel", sb)
	layer.add_child(hud_panel)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 6)
	hud_panel.add_child(vbox)

	hud_label = Label.new()
	hud_label.add_theme_color_override("font_color", Color(0.95, 0.93, 0.88, 0.92))
	hud_label.add_theme_font_size_override("font_size", 13)
	vbox.add_child(hud_label)

	var btn_row := HBoxContainer.new()
	vbox.add_child(btn_row)

	selector_toggle_button = Button.new()
	selector_toggle_button.text = "Personnages [C]"
	selector_toggle_button.custom_minimum_size = Vector2(150, 30)
	_style_combat_button(selector_toggle_button, false)
	selector_toggle_button.pressed.connect(func(): set_selector_open(not selector_open))
	btn_row.add_child(selector_toggle_button)

	_build_selector_panel(layer)
	_build_combat_bar(layer)

	_update_hud_text()

func _build_selector_panel(layer: CanvasLayer) -> void:
	selector_panel = PanelContainer.new()
	selector_panel.name = "SelectorPanel"
	selector_panel.position = Vector2(18, 150)
	selector_panel.visible = false
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.04, 0.045, 0.06, 0.74)
	sb.border_width_left = 1
	sb.border_width_right = 1
	sb.border_width_top = 1
	sb.border_width_bottom = 1
	sb.border_color = Color(0.85, 0.62, 0.25, 0.55)
	sb.corner_radius_top_left = 10
	sb.corner_radius_top_right = 10
	sb.corner_radius_bottom_left = 10
	sb.corner_radius_bottom_right = 10
	sb.content_margin_left = 14
	sb.content_margin_right = 14
	sb.content_margin_top = 12
	sb.content_margin_bottom = 12
	selector_panel.add_theme_stylebox_override("panel", sb)
	layer.add_child(selector_panel)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 8)
	selector_panel.add_child(vbox)

	var title := Label.new()
	title.text = "PERSONNAGES"
	title.add_theme_color_override("font_color", Color(0.95, 0.82, 0.55, 0.95))
	title.add_theme_font_size_override("font_size", 14)
	vbox.add_child(title)

	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 8)
	grid.add_theme_constant_override("v_separation", 8)
	vbox.add_child(grid)

	for i in range(HERO_ORDER.size()):
		var hero_id: String = HERO_ORDER[i]
		var label_name: String = HERO_LABELS.get(hero_id, hero_id.capitalize())
		var h: float = hero_heights.get(hero_id, 1.75)
		var btn := Button.new()
		btn.custom_minimum_size = Vector2(158, 42)
		btn.text = "%02d  %s\n%.2fm" % [i + 1, label_name, h]
		btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
		_style_selector_button(btn, false)
		btn.pressed.connect(func(hid: String = hero_id): switch_hero(hid))
		grid.add_child(btn)
		selector_buttons[hero_id] = btn

	_refresh_selector_highlight()

func _style_selector_button(btn: Button, active: bool) -> void:
	if btn == null:
		return
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.95, 0.65, 0.18, 0.92) if active else Color(0.10, 0.11, 0.13, 0.66)
	sb.border_width_left = 2
	sb.border_width_right = 2
	sb.border_width_top = 2
	sb.border_width_bottom = 2
	sb.border_color = Color(1.0, 0.78, 0.35, 1.0) if active else Color(1.0, 1.0, 1.0, 0.10)
	sb.corner_radius_top_left = 6
	sb.corner_radius_top_right = 6
	sb.corner_radius_bottom_left = 6
	sb.corner_radius_bottom_right = 6
	sb.content_margin_left = 8
	sb.content_margin_right = 6
	sb.content_margin_top = 4
	sb.content_margin_bottom = 4
	btn.add_theme_stylebox_override("normal", sb)
	btn.add_theme_stylebox_override("hover", sb)
	btn.add_theme_stylebox_override("pressed", sb)
	btn.add_theme_color_override("font_color", Color(0.08, 0.07, 0.05, 1.0) if active else Color(0.92, 0.92, 0.90, 0.9))
	btn.add_theme_font_size_override("font_size", 12)

func _refresh_selector_highlight() -> void:
	for hero_id in selector_buttons.keys():
		_style_selector_button(selector_buttons[hero_id], hero_id == current_hero_id)

func _build_combat_bar(layer: CanvasLayer) -> void:
	combat_bar = PanelContainer.new()
	combat_bar.name = "CombatBar"
	combat_bar.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	combat_bar.offset_left = -400
	combat_bar.offset_right = 400
	combat_bar.offset_top = -96
	combat_bar.offset_bottom = -16
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.05, 0.05, 0.07, 0.62)
	sb.corner_radius_top_left = 10
	sb.corner_radius_top_right = 10
	sb.corner_radius_bottom_left = 10
	sb.corner_radius_bottom_right = 10
	sb.content_margin_left = 12
	sb.content_margin_right = 12
	sb.content_margin_top = 8
	sb.content_margin_bottom = 8
	combat_bar.add_theme_stylebox_override("panel", sb)
	layer.add_child(combat_bar)

	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	combat_bar.add_child(row)

	var actions := [
		{"key": "punch", "label": "Poing [F]", "fn": Callable(self, "do_punch")},
		{"key": "kick", "label": "Pied [K]", "fn": Callable(self, "do_kick")},
		{"key": "combo", "label": "Combo 3x [E]", "fn": Callable(self, "start_combo")},
		{"key": "dodge", "label": "Esquive [R]", "fn": Callable(self, "do_dodge")},
		{"key": "guard", "label": "Garde [G]", "fn": Callable(self, "toggle_guard")},
		{"key": "victory", "label": "Victoire [V]", "fn": Callable(self, "do_victory")},
		{"key": "slowmo", "label": "Ralenti 0.35x [T]", "fn": Callable(self, "toggle_slowmo")},
		{"key": "cam", "label": "Caméra Combat [M]", "fn": Callable(self, "toggle_combat_camera")},
	]
	for a in actions:
		var btn := Button.new()
		btn.text = a["label"]
		btn.custom_minimum_size = Vector2(0, 54)
		_style_combat_button(btn, false)
		btn.pressed.connect(a["fn"])
		row.add_child(btn)
		combat_buttons[a["key"]] = btn

	slowmo_badge = Label.new()
	slowmo_badge.text = "RALENTI 0.35x"
	slowmo_badge.position = Vector2(18, 92)
	slowmo_badge.add_theme_color_override("font_color", Color(0.6, 0.95, 1.0, 0.95))
	slowmo_badge.add_theme_font_size_override("font_size", 13)
	slowmo_badge.visible = false
	layer.add_child(slowmo_badge)

func _style_combat_button(btn: Button, active: bool) -> void:
	if btn == null:
		return
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.95, 0.65, 0.18, 0.92) if active else Color(0.09, 0.10, 0.12, 0.66)
	sb.border_width_left = 2
	sb.border_width_right = 2
	sb.border_width_top = 2
	sb.border_width_bottom = 2
	sb.border_color = Color(1.0, 0.8, 0.35, 1.0) if active else Color(1.0, 1.0, 1.0, 0.12)
	sb.corner_radius_top_left = 6
	sb.corner_radius_top_right = 6
	sb.corner_radius_bottom_left = 6
	sb.corner_radius_bottom_right = 6
	sb.content_margin_left = 10
	sb.content_margin_right = 10
	sb.content_margin_top = 6
	sb.content_margin_bottom = 6
	btn.add_theme_stylebox_override("normal", sb)
	btn.add_theme_stylebox_override("hover", sb)
	btn.add_theme_stylebox_override("pressed", sb)
	btn.add_theme_color_override("font_color", Color(0.08, 0.07, 0.05, 1.0) if active else Color(0.92, 0.92, 0.90, 0.92))
	btn.add_theme_font_size_override("font_size", 12)

func _update_hud_text() -> void:
	if hud_label == null:
		return
	var hero_name: String = HERO_LABELS.get(current_hero_id, current_hero_id.capitalize())
	var idx := HERO_ORDER.find(current_hero_id)
	var total := HERO_ORDER.size()
	hud_label.text = "Héros : %s (%d/%d) | Tab / Shift+Tab : Changer | C : Personnages\nWASD / Flèches : Marcher | Shift : Courir | Espace : Sauter | H : HUD" % [hero_name, idx + 1, total]

func set_hud_visible(v: bool) -> void:
	if hud_panel != null:
		hud_panel.visible = v

func set_selector_open(open: bool) -> void:
	selector_open = open
	if selector_panel != null:
		selector_panel.visible = open
	_style_combat_button(selector_toggle_button, open)
	if open:
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	elif not capture_pose_locked:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED

func set_combat_bar_visible(v: bool) -> void:
	if combat_bar != null:
		combat_bar.visible = v

func _unhandled_input(event: InputEvent) -> void:
	if capture_pose_locked:
		return
	if event is InputEventMouseButton and event.pressed:
		if not selector_open:
			if event.button_index == MOUSE_BUTTON_LEFT:
				if Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
					Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
				else:
					do_punch()
			elif event.button_index == MOUSE_BUTTON_RIGHT and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
				do_kick()
	elif event is InputEventKey and event.pressed and not event.echo:
		if event.keycode == KEY_ESCAPE:
			if selector_open:
				set_selector_open(false)
			else:
				Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
		elif event.keycode == KEY_C:
			set_selector_open(not selector_open)
		elif event.keycode == KEY_TAB:
			if event.shift_pressed:
				cycle_hero_prev()
			else:
				cycle_hero()
		elif event.keycode == KEY_BRACKETRIGHT:
			cycle_hero()
		elif event.keycode == KEY_BRACKETLEFT:
			cycle_hero_prev()
		elif event.keycode == KEY_1:
			switch_hero(HERO_ORDER[0])
		elif event.keycode == KEY_2:
			switch_hero(HERO_ORDER[1])
		elif event.keycode == KEY_3:
			switch_hero(HERO_ORDER[2])
		elif event.keycode == KEY_4:
			switch_hero(HERO_ORDER[3])
		elif event.keycode == KEY_5:
			switch_hero(HERO_ORDER[4])
		elif event.keycode == KEY_6:
			switch_hero(HERO_ORDER[5])
		elif event.keycode == KEY_7:
			switch_hero(HERO_ORDER[6])
		elif event.keycode == KEY_8:
			switch_hero(HERO_ORDER[7])
		elif event.keycode == KEY_9:
			switch_hero(HERO_ORDER[8])
		elif event.keycode == KEY_0:
			switch_hero(HERO_ORDER[9])
		elif event.keycode == KEY_F:
			do_punch()
		elif event.keycode == KEY_K:
			do_kick()
		elif event.keycode == KEY_E:
			start_combo()
		elif event.keycode == KEY_R:
			do_dodge()
		elif event.keycode == KEY_G:
			toggle_guard()
		elif event.keycode == KEY_V:
			do_victory()
		elif event.keycode == KEY_T:
			toggle_slowmo()
		elif event.keycode == KEY_M:
			toggle_combat_camera()
	elif event.is_action_pressed("toggle_hud"):
		if hud_panel != null:
			hud_panel.visible = not hud_panel.visible
			set_combat_bar_visible(hud_panel.visible)
	elif event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		cam_yaw -= event.relative.x * mouse_sensitivity
		cam_pitch = clampf(cam_pitch - event.relative.y * mouse_sensitivity, -0.78, 0.45)
		_apply_camera_rotation()

func _apply_camera_rotation() -> void:
	if pivot != null:
		pivot.rotation = Vector3(cam_pitch, cam_yaw, 0.0)

func _process(delta: float) -> void:
	vfx_time += delta
	_update_active_vfx(delta)
	_update_camera_punch(delta)
	_update_guard_shield(delta)
	_update_dodge_lean(delta)

func _physics_process(delta: float) -> void:
	if capture_pose_locked:
		return

	# Keyboard camera orbit fallback (Q/X)
	var cam_turn := Input.get_axis("cam_right", "cam_left")
	if absf(cam_turn) > 0.01:
		cam_yaw += cam_turn * 1.85 * delta
		_apply_camera_rotation()

	var jumped := false
	if not is_on_floor():
		velocity.y -= gravity * delta
	elif Input.is_action_just_pressed("jump"):
		velocity.y = jump_velocity
		jumped = true
		action_anim = ""
		action_timer = 0.0

	var input_vec := Input.get_vector("move_left", "move_right", "move_forward", "move_back")
	var basis_yaw := Basis(Vector3.UP, cam_yaw)
	var move_dir := (basis_yaw * Vector3(input_vec.x, 0.0, input_vec.y)).normalized()
	var is_sprinting := Input.is_action_pressed("sprint")
	var target_speed := sprint_speed if is_sprinting else walk_speed

	# Slow movement slightly during melee attack
	if action_timer > 0.0:
		action_timer -= delta
		target_speed *= 0.35
		if action_timer <= 0.0:
			action_anim = ""
			if combo_active:
				combo_step += 1
				_play_combo_step()

	if move_dir.length_squared() > 0.01:
		velocity.x = lerpf(velocity.x, move_dir.x * target_speed, clampf(10.0 * delta, 0.0, 1.0))
		velocity.z = lerpf(velocity.z, move_dir.z * target_speed, clampf(10.0 * delta, 0.0, 1.0))
		var target_yaw := atan2(-move_dir.x, -move_dir.z)
		visual_root.rotation.y = lerp_angle(visual_root.rotation.y, target_yaw, clampf(10.0 * delta, 0.0, 1.0))
	else:
		velocity.x = lerpf(velocity.x, 0.0, clampf(10.0 * delta, 0.0, 1.0))
		velocity.z = lerpf(velocity.z, 0.0, clampf(10.0 * delta, 0.0, 1.0))

	if strike_impulse.length_squared() > 0.0001:
		velocity.x += strike_impulse.x * delta * 6.0
		velocity.z += strike_impulse.z * delta * 6.0
		strike_impulse = strike_impulse.lerp(Vector3.ZERO, clampf(9.0 * delta, 0.0, 1.0))
	else:
		strike_impulse = Vector3.ZERO

	move_and_slide()

	# Keep inside world bounds
	global_position.x = clampf(global_position.x, -68.0, 68.0)
	global_position.z = clampf(global_position.z, -62.0, 62.0)

	# Update animation state machine
	if jumped:
		_play_anim("Jump", 0.08, 1.0)
	elif action_anim != "" and action_timer > 0.0:
		pass
	elif not is_on_floor() and absf(velocity.y) > 0.8:
		_play_anim("Jump", 0.12, 1.0)
	else:
		var horiz_speed := Vector2(velocity.x, velocity.z).length()
		if horiz_speed > walk_speed * 1.18:
			_play_anim("Run", 0.16, 1.0)
		elif horiz_speed > 0.35:
			_play_anim("Walk", 0.16, 1.05)
		else:
			_play_anim("Idle", 0.18, 1.0)
