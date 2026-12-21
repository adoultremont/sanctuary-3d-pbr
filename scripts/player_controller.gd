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
var visual_root: Node3D
var hero_model: Node3D
var skeleton: Skeleton3D
var anim_player: AnimationPlayer
var hud_panel: Control
var hud_label: Label

var hero_models: Dictionary = {}
var hero_skeletons: Dictionary = {}
var hero_anim_players: Dictionary = {}
var current_hero_id: String = "naruto"

var current_anim: String = ""
var action_anim: String = ""
var action_timer: float = 0.0
var capture_pose_locked: bool = false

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

func set_pose_for_capture(clip_name: String, seek_time: float, model_yaw: float) -> void:
	capture_pose_locked = true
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

	hud_label = Label.new()
	hud_label.add_theme_color_override("font_color", Color(0.95, 0.93, 0.88, 0.92))
	hud_label.add_theme_font_size_override("font_size", 13)
	hud_panel.add_child(hud_label)
	_update_hud_text()

func _update_hud_text() -> void:
	if hud_label == null:
		return
	var hero_name: String = HERO_LABELS.get(current_hero_id, current_hero_id.capitalize())
	var idx := HERO_ORDER.find(current_hero_id)
	var total := HERO_ORDER.size()
	hud_label.text = "Héros : %s (%d/%d) | Tab / Shift+Tab : Changer\nWASD / Flèches : Marcher | Shift : Courir | Espace : Sauter | F / Clic : Attaque | K : Coup de pied | V : Victoire" % [hero_name, idx + 1, total]

func set_hud_visible(v: bool) -> void:
	if hud_panel != null:
		hud_panel.visible = v

func _unhandled_input(event: InputEvent) -> void:
	if capture_pose_locked:
		return
	if event is InputEventMouseButton and event.pressed:
		if event.button_index == MOUSE_BUTTON_LEFT:
			if Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
				Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
			else:
				trigger_action("Attack")
		elif event.button_index == MOUSE_BUTTON_RIGHT and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
			trigger_action("Kick")
	elif event is InputEventKey and event.pressed and not event.echo:
		if event.keycode == KEY_ESCAPE:
			Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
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
			trigger_action("Attack")
		elif event.keycode == KEY_K:
			trigger_action("Kick")
		elif event.keycode == KEY_V:
			trigger_action("Victory")
	elif event.is_action_pressed("toggle_hud"):
		if hud_panel != null:
			hud_panel.visible = not hud_panel.visible
	elif event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		cam_yaw -= event.relative.x * mouse_sensitivity
		cam_pitch = clampf(cam_pitch - event.relative.y * mouse_sensitivity, -0.78, 0.45)
		_apply_camera_rotation()

func _apply_camera_rotation() -> void:
	if pivot != null:
		pivot.rotation = Vector3(cam_pitch, cam_yaw, 0.0)

func _physics_process(delta: float) -> void:
	if capture_pose_locked:
		return

	# Keyboard camera orbit fallback (Q/E)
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

	if move_dir.length_squared() > 0.01:
		velocity.x = lerpf(velocity.x, move_dir.x * target_speed, clampf(10.0 * delta, 0.0, 1.0))
		velocity.z = lerpf(velocity.z, move_dir.z * target_speed, clampf(10.0 * delta, 0.0, 1.0))
		var target_yaw := atan2(-move_dir.x, -move_dir.z)
		visual_root.rotation.y = lerp_angle(visual_root.rotation.y, target_yaw, clampf(10.0 * delta, 0.0, 1.0))
	else:
		velocity.x = lerpf(velocity.x, 0.0, clampf(10.0 * delta, 0.0, 1.0))
		velocity.z = lerpf(velocity.z, 0.0, clampf(10.0 * delta, 0.0, 1.0))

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
