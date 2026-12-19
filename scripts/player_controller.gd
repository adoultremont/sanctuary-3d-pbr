class_name PlayerController
extends CharacterBody3D

@export var walk_speed: float = 4.8
@export var sprint_speed: float = 8.4
@export var jump_velocity: float = 5.4
@export var gravity: float = 16.0
@export var mouse_sensitivity: float = 0.0028

var cam_yaw: float = 0.0
var cam_pitch: float = -0.22
var walk_phase: float = 0.0

var pivot: Node3D
var spring_arm: SpringArm3D
var camera: Camera3D
var visual_root: Node3D
var left_arm: Node3D
var right_arm: Node3D
var cloak_mesh: Node3D
var hud_panel: Control

func _ready() -> void:
	floor_max_angle = deg_to_rad(50.0)
	floor_snap_length = 0.35

	var col := CollisionShape3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = 0.34
	cap.height = 1.68
	col.shape = cap
	col.position = Vector3(0.0, 0.84, 0.0)
	add_child(col)

	_build_ronin_visual()
	_build_camera_rig()
	_build_hud()

func _build_ronin_visual() -> void:
	visual_root = Node3D.new()
	visual_root.name = "RoninVisual"
	add_child(visual_root)

	var mat_indigo := StandardMaterial3D.new()
	mat_indigo.albedo_color = Color(0.11, 0.14, 0.21)
	mat_indigo.roughness = 0.88

	var mat_charcoal := StandardMaterial3D.new()
	mat_charcoal.albedo_color = Color(0.09, 0.09, 0.10)
	mat_charcoal.roughness = 0.82

	var mat_sash := StandardMaterial3D.new()
	mat_sash.albedo_color = Color(0.54, 0.14, 0.11)
	mat_sash.roughness = 0.78

	var mat_straw := StandardMaterial3D.new()
	mat_straw.albedo_color = Color(0.62, 0.49, 0.28)
	mat_straw.roughness = 0.92

	var mat_leather := StandardMaterial3D.new()
	mat_leather.albedo_color = Color(0.18, 0.13, 0.10)
	mat_leather.roughness = 0.65

	var mat_metal := StandardMaterial3D.new()
	mat_metal.albedo_color = Color(0.72, 0.64, 0.42)
	mat_metal.metallic = 0.85
	mat_metal.roughness = 0.32

	# Hakama lower robe / legs
	var lower := MeshInstance3D.new()
	var lower_m := CylinderMesh.new()
	lower_m.top_radius = 0.21
	lower_m.bottom_radius = 0.30
	lower_m.height = 0.86
	lower.mesh = lower_m
	lower.material_override = mat_charcoal
	lower.position = Vector3(0.0, 0.43, 0.0)
	visual_root.add_child(lower)

	# Upper kimono / haori torso
	var torso := MeshInstance3D.new()
	var torso_m := CylinderMesh.new()
	torso_m.top_radius = 0.24
	torso_m.bottom_radius = 0.20
	torso_m.height = 0.62
	torso.mesh = torso_m
	torso.material_override = mat_indigo
	torso.position = Vector3(0.0, 1.14, 0.0)
	visual_root.add_child(torso)

	# Obi crimson sash
	var sash := MeshInstance3D.new()
	var sash_m := CylinderMesh.new()
	sash_m.top_radius = 0.225
	sash_m.bottom_radius = 0.225
	sash_m.height = 0.12
	sash.mesh = sash_m
	sash.material_override = mat_sash
	sash.position = Vector3(0.0, 0.88, 0.0)
	visual_root.add_child(sash)

	# Sculpted tapered shoulder mantle / traveler haori cloak
	cloak_mesh = Node3D.new()
	cloak_mesh.position = Vector3(0.0, 1.42, 0.02)
	visual_root.add_child(cloak_mesh)
	var mantle := MeshInstance3D.new()
	var mantle_m := CylinderMesh.new()
	mantle_m.top_radius = 0.18
	mantle_m.bottom_radius = 0.34
	mantle_m.height = 0.42
	mantle_m.radial_segments = 16
	mantle.mesh = mantle_m
	mantle.material_override = mat_indigo
	mantle.position = Vector3(0.0, -0.18, 0.03)
	mantle.scale = Vector3(1.12, 1.0, 0.85)
	cloak_mesh.add_child(mantle)

	# Flowing lower back drape (tapered prism, not a box)
	var drape := MeshInstance3D.new()
	var drape_m := CylinderMesh.new()
	drape_m.top_radius = 0.19
	drape_m.bottom_radius = 0.28
	drape_m.height = 0.52
	drape_m.radial_segments = 12
	drape.mesh = drape_m
	drape.material_override = mat_indigo
	drape.position = Vector3(0.0, -0.44, 0.11)
	drape.scale = Vector3(1.0, 1.0, 0.32)
	drape.rotation.x = 0.16
	cloak_mesh.add_child(drape)

	# Arms
	for side in [-1.0, 1.0]:
		var arm_pivot := Node3D.new()
		arm_pivot.position = Vector3(side * 0.27, 1.38, 0.0)
		visual_root.add_child(arm_pivot)
		var sleeve := MeshInstance3D.new()
		var sleeve_m := CylinderMesh.new()
		sleeve_m.top_radius = 0.075
		sleeve_m.bottom_radius = 0.095
		sleeve_m.height = 0.56
		sleeve.mesh = sleeve_m
		sleeve.material_override = mat_indigo
		sleeve.position = Vector3(0.0, -0.26, 0.0)
		arm_pivot.add_child(sleeve)
		if side < 0.0:
			left_arm = arm_pivot
		else:
			right_arm = arm_pivot

	# Head
	var head := MeshInstance3D.new()
	var head_m := SphereMesh.new()
	head_m.radius = 0.125
	head_m.height = 0.25
	head.mesh = head_m
	head.material_override = mat_leather
	head.position = Vector3(0.0, 1.56, 0.0)
	visual_root.add_child(head)

	# Iconic woven Kasa (ronin conical straw hat)
	var hat := MeshInstance3D.new()
	var hat_m := CylinderMesh.new()
	hat_m.top_radius = 0.04
	hat_m.bottom_radius = 0.44
	hat_m.height = 0.20
	hat_m.radial_segments = 24
	hat.mesh = hat_m
	hat.material_override = mat_straw
	hat.position = Vector3(0.0, 1.69, 0.0)
	visual_root.add_child(hat)

	# Katana scabbard (saya) at left hip
	var katana := Node3D.new()
	katana.position = Vector3(-0.24, 0.86, 0.05)
	katana.rotation = Vector3(-0.32, 0.12, 0.18)
	visual_root.add_child(katana)

	var saya := MeshInstance3D.new()
	var saya_m := CylinderMesh.new()
	saya_m.top_radius = 0.022
	saya_m.bottom_radius = 0.018
	saya_m.height = 1.05
	saya.mesh = saya_m
	saya.material_override = mat_charcoal
	saya.rotation.x = PI * 0.5
	saya.position = Vector3(0.0, 0.0, 0.15)
	katana.add_child(saya)

	var tsuba := MeshInstance3D.new()
	var tsuba_m := CylinderMesh.new()
	tsuba_m.top_radius = 0.055
	tsuba_m.bottom_radius = 0.055
	tsuba_m.height = 0.018
	tsuba.mesh = tsuba_m
	tsuba.material_override = mat_metal
	tsuba.rotation.x = PI * 0.5
	tsuba.position = Vector3(0.0, 0.0, -0.34)
	katana.add_child(tsuba)

func _build_camera_rig() -> void:
	pivot = Node3D.new()
	pivot.name = "CameraPivot"
	pivot.position = Vector3(0.0, 1.65, 0.0)
	add_child(pivot)

	spring_arm = SpringArm3D.new()
	spring_arm.spring_length = 4.6
	spring_arm.margin = 0.35
	spring_arm.position = Vector3(0.45, 0.25, 0.0)
	pivot.add_child(spring_arm)

	camera = Camera3D.new()
	camera.name = "PlayerCamera"
	camera.fov = 60.0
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

	var lbl := Label.new()
	lbl.text = "WASD / Flèches : Marcher   |   Shift : Courir   |   Espace : Sauter\nSouris / Q-E : Caméra   |   Échap : Libérer souris   |   H : Masquer HUD"
	lbl.add_theme_color_override("font_color", Color(0.95, 0.93, 0.88, 0.92))
	lbl.add_theme_font_size_override("font_size", 13)
	hud_panel.add_child(lbl)

func set_hud_visible(v: bool) -> void:
	if hud_panel != null:
		hud_panel.visible = v

func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		if Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
			Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	elif event is InputEventKey and event.pressed and event.keycode == KEY_ESCAPE:
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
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
	# Keyboard camera orbit fallback (Q/E)
	var cam_turn := Input.get_axis("cam_right", "cam_left")
	if absf(cam_turn) > 0.01:
		cam_yaw += cam_turn * 1.85 * delta
		_apply_camera_rotation()

	if not is_on_floor():
		velocity.y -= gravity * delta
	elif Input.is_action_just_pressed("jump"):
		velocity.y = jump_velocity

	var input_vec := Input.get_vector("move_left", "move_right", "move_forward", "move_back")
	var basis_yaw := Basis(Vector3.UP, cam_yaw)
	var move_dir := (basis_yaw * Vector3(input_vec.x, 0.0, input_vec.y)).normalized()
	var target_speed := sprint_speed if Input.is_action_pressed("sprint") else walk_speed

	if move_dir.length_squared() > 0.01:
		velocity.x = lerpf(velocity.x, move_dir.x * target_speed, clampf(10.0 * delta, 0.0, 1.0))
		velocity.z = lerpf(velocity.z, move_dir.z * target_speed, clampf(10.0 * delta, 0.0, 1.0))
		var target_yaw := atan2(-move_dir.x, -move_dir.z)
		visual_root.rotation.y = lerp_angle(visual_root.rotation.y, target_yaw, clampf(10.0 * delta, 0.0, 1.0))
		walk_phase += delta * (9.5 if Input.is_action_pressed("sprint") else 6.5)
	else:
		velocity.x = lerpf(velocity.x, 0.0, clampf(10.0 * delta, 0.0, 1.0))
		velocity.z = lerpf(velocity.z, 0.0, clampf(10.0 * delta, 0.0, 1.0))

	move_and_slide()

	# Keep inside world bounds
	global_position.x = clampf(global_position.x, -68.0, 68.0)
	global_position.z = clampf(global_position.z, -62.0, 62.0)

	# Subtle walk animation
	var horiz_speed := Vector2(velocity.x, velocity.z).length()
	var swing := clampf(horiz_speed / walk_speed, 0.0, 1.4)
	if left_arm and right_arm:
		left_arm.rotation.x = sin(walk_phase) * 0.35 * swing
		right_arm.rotation.x = -sin(walk_phase) * 0.35 * swing
	if cloak_mesh:
		cloak_mesh.rotation.x = 0.08 + swing * 0.16 + sin(walk_phase * 2.0) * 0.03 * swing
	visual_root.position.y = absf(sin(walk_phase)) * 0.035 * swing
