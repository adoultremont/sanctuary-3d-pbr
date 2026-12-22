extends AnimatableBody3D
## Magma Oni, guardian of the sanctuary: procedural articulated body, state machine and attacks.
## The rig is sculpted facing +Z inside `_rig`, which is flipped so the body itself faces -Z.

signal defeated
signal banished
signal impact(world_pos: Vector3, strength: float)

const BODY_SHADER := preload("res://shaders/boss_magma_oni.gdshader")
const MeshKit := preload("res://scripts/magma_oni_mesh.gd")
const CombatVfx := preload("res://scripts/combat_vfx.gd")

enum State {
	EMERGE, IDLE_MENACE, CHASE,
	TELEGRAPH_SWEEP, ATTACK_SWEEP,
	TELEGRAPH_SLAM, ATTACK_SLAM,
	TELEGRAPH_EMBER_NOVA, ATTACK_EMBER_NOVA,
	STAGGER, DEFEATED,
}

const DISPLAY_NAME := "MAGMA ONI — GARDIEN DU SANCTUAIRE"
const MAX_HP := 1200.0
const MAX_STAGGER := 100.0
const ENRAGE_RATIO := 0.45
const RIG_SCALE := 0.93
const HIP_HEIGHT := 1.64
const THIGH := 0.86
const SHIN := 0.80
const ANKLE := 0.17
const WALK_SPEED := 2.5

const SWEEP_RANGE := 4.9
const SWEEP_HALF_ARC := 1.35
const SLAM_REACH := 2.5
const SLAM_RADIUS := 2.4
const WAVE_RADIUS := 8.0
const WAVE_TIME := 0.85
const NOVA_RADIUS := 6.6

const STATE_TIME := {
	State.EMERGE: 1.7,
	State.TELEGRAPH_SWEEP: 0.95, State.ATTACK_SWEEP: 1.15,
	State.TELEGRAPH_SLAM: 1.15, State.ATTACK_SLAM: 1.55,
	State.TELEGRAPH_EMBER_NOVA: 1.45, State.ATTACK_EMBER_NOVA: 1.5,
	State.STAGGER: 2.6, State.DEFEATED: 4.4,
}

## Euler angles in degrees. Arms are authored for the left side and mirrored for the right:
## x < 0 raises the arm forward, z > 0 spreads it outward, y < 0 swings it toward the front.
## `root` = (sink, lean forward, unused), `feet` = (left z, right z, spread).
const POSES := {
	"idle": {"root": Vector3(0.0, 0, 0), "hips": Vector3(4, 0, 0), "spine": Vector3(9, 0, 0), "chest": Vector3(7, 0, 0), "head": Vector3(-10, 0, 0),
		"sh_l": Vector3(-6, 0, 30), "el_l": Vector3(-46, 0, 0), "sh_r": Vector3(-6, 0, 30), "el_r": Vector3(-46, 0, 0), "feet": Vector3(0.12, -0.12, 0.52)},
	"roar": {"root": Vector3(-0.08, 0, 0), "hips": Vector3(-4, 0, 0), "spine": Vector3(-12, 0, 0), "chest": Vector3(-14, 0, 0), "head": Vector3(-22, 0, 0),
		"sh_l": Vector3(-14, 0, 72), "el_l": Vector3(-62, 0, 0), "sh_r": Vector3(-14, 0, 72), "el_r": Vector3(-62, 0, 0), "feet": Vector3(0.16, -0.10, 0.62)},
	"sweep_wind": {"root": Vector3(-0.18, 0, 0), "hips": Vector3(4, -14, 0), "spine": Vector3(10, -26, 0), "chest": Vector3(6, -24, 0), "head": Vector3(-8, 40, 0),
		"sh_l": Vector3(-52, 0, 22), "el_l": Vector3(-68, 0, 0), "sh_r": Vector3(6, 26, 82), "el_r": Vector3(-34, 0, 0), "feet": Vector3(0.38, -0.36, 0.58)},
	"sweep_hit": {"root": Vector3(-0.26, 0, 0), "hips": Vector3(8, 16, 0), "spine": Vector3(16, 30, 0), "chest": Vector3(10, 26, 0), "head": Vector3(-14, -34, 0),
		"sh_l": Vector3(14, 0, 46), "el_l": Vector3(-40, 0, 0), "sh_r": Vector3(-8, -62, 80), "el_r": Vector3(-12, 0, 0), "feet": Vector3(-0.22, 0.46, 0.60)},
	"slam_wind": {"root": Vector3(0.02, 0, 0), "hips": Vector3(-6, 0, 0), "spine": Vector3(-14, 0, 0), "chest": Vector3(-14, 0, 0), "head": Vector3(6, 0, 0),
		"sh_l": Vector3(-168, 0, 16), "el_l": Vector3(-42, 0, 0), "sh_r": Vector3(-168, 0, 16), "el_r": Vector3(-42, 0, 0), "feet": Vector3(0.30, -0.26, 0.55)},
	"slam_hit": {"root": Vector3(-0.50, 0, 0), "hips": Vector3(22, 0, 0), "spine": Vector3(28, 0, 0), "chest": Vector3(20, 0, 0), "head": Vector3(-48, 0, 0),
		"sh_l": Vector3(-104, 0, 6), "el_l": Vector3(-10, 0, 0), "sh_r": Vector3(-104, 0, 6), "el_r": Vector3(-10, 0, 0), "feet": Vector3(0.42, -0.42, 0.66)},
	"nova_wind": {"root": Vector3(-0.46, 0, 0), "hips": Vector3(14, 0, 0), "spine": Vector3(24, 0, 0), "chest": Vector3(18, 0, 0), "head": Vector3(-6, 0, 0),
		"sh_l": Vector3(-58, 0, -14), "el_l": Vector3(-104, 0, 0), "sh_r": Vector3(-58, 0, -14), "el_r": Vector3(-104, 0, 0), "feet": Vector3(0.10, -0.10, 0.66)},
	"nova_hit": {"root": Vector3(-0.10, 0, 0), "hips": Vector3(-6, 0, 0), "spine": Vector3(-14, 0, 0), "chest": Vector3(-18, 0, 0), "head": Vector3(-26, 0, 0),
		"sh_l": Vector3(-16, 0, 104), "el_l": Vector3(-20, 0, 0), "sh_r": Vector3(-16, 0, 104), "el_r": Vector3(-20, 0, 0), "feet": Vector3(0.14, -0.14, 0.72)},
	"stagger": {"root": Vector3(-0.62, 0, 0), "hips": Vector3(16, 8, 0), "spine": Vector3(26, 6, 4), "chest": Vector3(18, 4, 0), "head": Vector3(22, 0, 8),
		"sh_l": Vector3(-44, 0, 12), "el_l": Vector3(-20, 0, 0), "sh_r": Vector3(-30, 0, 24), "el_r": Vector3(-34, 0, 0), "feet": Vector3(0.44, -0.50, 0.56)},
	"collapse": {"root": Vector3(-0.92, 0, 0), "hips": Vector3(6, 0, 0), "spine": Vector3(-10, 0, 0), "chest": Vector3(-20, 0, 0), "head": Vector3(-34, 0, 0),
		"sh_l": Vector3(-8, 0, 64), "el_l": Vector3(-26, 0, 0), "sh_r": Vector3(-8, 0, 64), "el_r": Vector3(-26, 0, 0), "feet": Vector3(0.30, -0.62, 0.60)},
}

## Keyframes per state: [normalised time, pose, ease exponent]
const TIMELINES := {
	State.EMERGE: [[0.35, "nova_wind", 0.6], [0.68, "roar", 0.4], [0.82, "roar", 1.0], [1.0, "idle", -1.8]],
	State.IDLE_MENACE: [[0.4, "idle", -1.8]],
	State.CHASE: [[0.3, "idle", -1.8]],
	State.TELEGRAPH_SWEEP: [[0.72, "sweep_wind", 0.45], [1.0, "sweep_wind", 1.0]],
	State.ATTACK_SWEEP: [[0.26, "sweep_hit", -2.2], [0.52, "sweep_hit", 1.0], [1.0, "idle", -1.8]],
	State.TELEGRAPH_SLAM: [[0.70, "slam_wind", 0.4], [1.0, "slam_wind", 1.0]],
	State.ATTACK_SLAM: [[0.13, "slam_hit", 2.6], [0.55, "slam_hit", 1.0], [1.0, "idle", -1.8]],
	State.TELEGRAPH_EMBER_NOVA: [[0.45, "nova_wind", 0.4], [1.0, "nova_wind", 1.0]],
	State.ATTACK_EMBER_NOVA: [[0.10, "nova_hit", 0.4], [0.55, "nova_hit", 1.0], [1.0, "idle", -1.8]],
	State.STAGGER: [[0.14, "stagger", 0.4], [0.78, "stagger", 1.0], [1.0, "idle", -1.8]],
	State.DEFEATED: [[0.10, "stagger", 0.4], [0.30, "stagger", 1.0], [0.42, "collapse", 0.5], [1.0, "collapse", 1.0]],
}

const SWEEP_HIT_AT := 0.20
const SLAM_HIT_AT := 0.13
const DEFEAT_BLAST_AT := 0.46

var vfx: CombatVfx
var target: PlayerController
var arena_center: Vector3 = Vector3.ZERO
var arena_radius: float = 7.0

var hp: float = MAX_HP
var stagger: float = 0.0
var state: State = State.IDLE_MENACE
var state_time: float = 0.0
var yaw: float = 0.0
var enraged: bool = false
var is_banishing: bool = false
var capture_locked: bool = false

var _rig: Node3D
var _hips: Node3D
var _spine: Node3D
var _chest: Node3D
var _head: Node3D
var _shoulders: Array[Node3D] = []
var _elbows: Array[Node3D] = []
var _hands: Array[Node3D] = []
var _pauldrons: Array[Node3D] = []
var _thighs: Array[Node3D] = []
var _knees: Array[Node3D] = []
var _ankles: Array[Node3D] = []
var _tassets: Array[Node3D] = []
var _material: ShaderMaterial
var _core_light: OmniLight3D
var _fist_light: OmniLight3D
var _flames: GPUParticles3D
var _embers: GPUParticles3D
var _collider: CollisionShape3D

var _pose: Dictionary = {}
var _pose_from: Dictionary = {}
var _clock: float = 0.0
var _gait: float = 0.0
var _gait_weight: float = 0.0
var _hit_flash: float = 0.0
var _glow: float = 0.0
var _dissolve: float = 0.0
var _crack: float = 0.0
var _recoil: Vector3 = Vector3.ZERO
var _attack_cooldown: float = 1.2
var _attacks_since_nova: int = 0
var _struck: bool = false
var _wave_center: Vector3 = Vector3.ZERO
var _wave_age: float = -1.0
var _wave_hit: bool = false
var _telegraphs: Array[CombatVfx.Fx] = []

func _ready() -> void:
	sync_to_physics = false
	collision_layer = 2
	collision_mask = 0
	_collider = CollisionShape3D.new()
	var capsule := CapsuleShape3D.new()
	capsule.radius = 0.95
	capsule.height = 3.8
	_collider.shape = capsule
	_collider.position.y = 1.9
	add_child(_collider)

	_material = ShaderMaterial.new()
	_material.shader = BODY_SHADER
	_build_body()
	_build_fire()
	_pose = (POSES["idle"] as Dictionary).duplicate()
	_pose_from = _pose.duplicate()
	_update_body(0.0)

# --- Public API -------------------------------------------------------------

func is_fighting() -> bool:
	return state != State.DEFEATED and not is_banishing

func is_vulnerable() -> bool:
	return is_fighting() and state != State.EMERGE

func hp_ratio() -> float:
	return clampf(hp / MAX_HP, 0.0, 1.0)

func stagger_ratio() -> float:
	if state == State.STAGGER:
		return clampf(1.0 - state_time / float(STATE_TIME[State.STAGGER]), 0.0, 1.0)
	return clampf(stagger / MAX_STAGGER, 0.0, 1.0)

func is_telegraphing() -> bool:
	return state in [State.TELEGRAPH_SWEEP, State.TELEGRAPH_SLAM, State.TELEGRAPH_EMBER_NOVA]

## 0..1 request for the player camera to pull back so wide attacks stay readable.
func camera_pullback() -> float:
	match state:
		State.TELEGRAPH_SWEEP, State.ATTACK_SWEEP:
			return 0.65
		State.TELEGRAPH_SLAM, State.ATTACK_SLAM, State.DEFEATED:
			return 1.0
		State.TELEGRAPH_EMBER_NOVA, State.ATTACK_EMBER_NOVA:
			return 0.9
	return 0.0

func focus_point() -> Vector3:
	return global_position + Vector3.UP * 2.75

func summon(at_pos: Vector3, facing: Vector3) -> void:
	place(at_pos, facing)
	_dissolve = 1.0
	_enter(State.EMERGE)
	if vfx != null:
		vfx.spawn_shockwave(_ground(at_pos), 5.0, 0.8, 1.3)
		vfx.spawn_embers(at_pos + Vector3.UP, 140, 1.4, 5.0, 2.4)
		vfx.spawn_dust(_ground(at_pos), 18, 1.2, 3.0)
	impact.emit(at_pos, 0.55)

func place(at_pos: Vector3, facing: Vector3) -> void:
	yaw = atan2(-facing.x, -facing.z)
	global_position = _ground(at_pos)
	rotation.y = yaw

## Dissolves the guardian without the defeat spectacle.
func banish() -> void:
	is_banishing = true
	_clear_telegraphs()
	if vfx != null:
		vfx.spawn_embers(focus_point(), 120, 1.2, 4.0, 2.0)

## Freezes the AI on a given state and normalised time for showcase captures.
func hold_pose(held_state: State, normalised_time: float, gait: float = 0.0) -> void:
	capture_locked = true
	state = held_state
	state_time = normalised_time * _duration(held_state)
	_dissolve = 0.0
	_gait = gait
	_pose_from = (POSES[_windup_pose(held_state)] as Dictionary).duplicate()
	_apply_timeline()
	_glow = _target_glow()
	_update_body(0.0)

func fist_position(side: int) -> Vector3:
	return _hands[side].global_transform * Vector3(0.0, -0.42, 0.0)

func chest_position() -> Vector3:
	return _chest.global_transform * Vector3(0.0, 0.5, 0.55)

## Applies a player strike. Returns the damage actually dealt.
func take_hit(damage: float, direction: Vector3, stagger_damage: float) -> float:
	if not is_vulnerable():
		return 0.0
	var dealt := damage * (1.5 if state == State.STAGGER else 1.0)
	hp = maxf(0.0, hp - dealt)
	_hit_flash = 1.0
	_recoil += direction.normalized() * (0.55 + stagger_damage * 0.045)
	if hp <= 0.0:
		_begin_defeat()
		return dealt
	if not enraged and hp_ratio() <= ENRAGE_RATIO:
		enraged = true
	if state != State.STAGGER:
		stagger += stagger_damage
		if stagger >= MAX_STAGGER:
			stagger = 0.0
			_recoil += direction.normalized() * 2.4
			_enter(State.STAGGER)
			if vfx != null:
				vfx.spawn_text(focus_point() + Vector3.UP * 2.2, "POSTURE BRISÉE !", Color(1.0, 0.84, 0.36), 84, 1.3)
				vfx.spawn_embers(focus_point(), 60, 0.9, 4.0, 1.4)
	return dealt

# --- State machine ----------------------------------------------------------

func _physics_process(delta: float) -> void:
	if capture_locked:
		return
	state_time += delta
	stagger = maxf(0.0, stagger - delta * 3.5)
	_attack_cooldown -= delta
	_recoil = _recoil.lerp(Vector3.ZERO, clampf(7.0 * delta, 0.0, 1.0))
	var moving := 0.0

	if is_banishing:
		_dissolve = minf(1.0, _dissolve + delta * 1.3)
		if _dissolve >= 1.0:
			banished.emit()
			queue_free()
		return

	var to_target := Vector3.ZERO
	if target != null:
		to_target = target.global_position - global_position
		to_target.y = 0.0
	var dist := to_target.length()

	match state:
		State.EMERGE:
			_dissolve = 1.0 - smoothstep(0.05, 0.62, _progress())
			if _progress() >= 1.0:
				_enter(State.IDLE_MENACE)
		State.IDLE_MENACE:
			_turn_toward(to_target, 1.6, delta)
			if _can_engage() and state_time > 0.5:
				_enter(State.CHASE)
		State.CHASE:
			_turn_toward(to_target, 2.5, delta)
			if not _can_engage():
				moving = _walk_toward(arena_center, delta) if _flat_distance(arena_center) > 0.6 else 0.0
				if moving == 0.0:
					_enter(State.IDLE_MENACE)
			elif dist > 3.1:
				moving = _walk_toward(target.global_position, delta)
			if _can_engage() and _attack_cooldown <= 0.0:
				_choose_attack(dist, to_target)
		State.TELEGRAPH_SWEEP:
			if _progress() < 0.7:
				_turn_toward(to_target, 1.9, delta)
				if not _telegraphs.is_empty():
					vfx.aim_danger(_telegraphs[0], global_position, yaw)
			if _progress() >= 1.0:
				_enter(State.ATTACK_SWEEP)
		State.ATTACK_SWEEP:
			if not _struck and _progress() >= SWEEP_HIT_AT:
				_resolve_sweep(to_target, dist)
			if _progress() >= 1.0:
				_recover(0.55)
		State.TELEGRAPH_SLAM:
			if _progress() < 0.6:
				_turn_toward(to_target, 1.7, delta)
				if not _telegraphs.is_empty():
					vfx.aim_danger(_telegraphs[0], slam_point(), yaw)
			if _progress() >= 1.0:
				_enter(State.ATTACK_SLAM)
		State.ATTACK_SLAM:
			if not _struck and _progress() >= SLAM_HIT_AT:
				_resolve_slam()
			if _progress() >= 1.0:
				_recover(0.7)
		State.TELEGRAPH_EMBER_NOVA:
			if _progress() >= 1.0:
				_enter(State.ATTACK_EMBER_NOVA)
		State.ATTACK_EMBER_NOVA:
			if not _struck and _progress() >= 0.05:
				_resolve_nova(to_target, dist)
			if _progress() >= 1.0:
				_recover(0.9)
		State.STAGGER:
			if _progress() >= 1.0:
				_recover(0.35)
		State.DEFEATED:
			_update_defeat()

	_update_wave(delta)
	_gait_weight = lerpf(_gait_weight, clampf(moving, 0.0, 1.0), clampf(6.0 * delta, 0.0, 1.0))
	var next := _clamp_to_arena(global_position + _recoil * delta)
	global_position = _ground(next)
	rotation.y = yaw

func _process(delta: float) -> void:
	_clock += delta
	if not capture_locked:
		_apply_timeline()
		_hit_flash = maxf(0.0, _hit_flash - delta * 7.5)
		_glow = lerpf(_glow, _target_glow(), clampf(9.0 * delta, 0.0, 1.0))
	_update_body(delta)

func _duration(s: State) -> float:
	var base := float(STATE_TIME.get(s, 1.0))
	if enraged and s in [State.TELEGRAPH_SWEEP, State.TELEGRAPH_SLAM, State.TELEGRAPH_EMBER_NOVA]:
		return base * 0.80
	return base

func _progress() -> float:
	return state_time / _duration(state)

func _enter(next: State) -> void:
	_pose_from = _pose.duplicate()
	state = next
	state_time = 0.0
	_struck = false
	_clear_telegraphs()
	if vfx == null:
		return
	match next:
		State.TELEGRAPH_SWEEP:
			_telegraphs.append(vfx.spawn_danger_sector(global_position, yaw, SWEEP_RANGE, SWEEP_HALF_ARC, _duration(next)))
		State.TELEGRAPH_SLAM:
			_telegraphs.append(vfx.spawn_danger_circle(slam_point(), SLAM_RADIUS, _duration(next)))
		State.TELEGRAPH_EMBER_NOVA:
			_telegraphs.append(vfx.spawn_danger_circle(global_position, NOVA_RADIUS, _duration(next)))
			_telegraphs.append(vfx.spawn_implosion(focus_point(), 4.2, _duration(next)))

func _recover(cooldown: float) -> void:
	_attack_cooldown = cooldown * (0.6 if enraged else 1.0)
	_enter(State.CHASE)

func _clear_telegraphs() -> void:
	for fx in _telegraphs:
		fx.kill()
	_telegraphs.clear()

func _can_engage() -> bool:
	if target == null or target.is_down():
		return false
	var offset := target.global_position - arena_center
	return Vector2(offset.x, offset.z).length() < arena_radius + 7.5

func _choose_attack(dist: float, to_target: Vector3) -> void:
	var forward := Vector3(-sin(yaw), 0.0, -cos(yaw))
	var facing := forward.dot(to_target.normalized())
	var nova_after := 3 if enraged else 4
	if dist < NOVA_RADIUS - 0.8 and (_attacks_since_nova >= nova_after or (facing < 0.0 and dist < 3.5)):
		_attacks_since_nova = 0
		_enter(State.TELEGRAPH_EMBER_NOVA)
	elif facing < 0.75:
		return
	elif dist < SWEEP_RANGE - 0.6:
		_attacks_since_nova += 1
		_enter(State.TELEGRAPH_SWEEP if randf() < 0.56 else State.TELEGRAPH_SLAM)
	elif dist < WAVE_RADIUS - 0.8:
		_attacks_since_nova += 1
		_enter(State.TELEGRAPH_SLAM)

func _turn_toward(direction: Vector3, rate: float, delta: float) -> void:
	if direction.length_squared() < 0.01:
		return
	var wanted := atan2(-direction.x, -direction.z)
	yaw += clampf(wrapf(wanted - yaw, -PI, PI), -rate * delta, rate * delta)

func _walk_toward(point: Vector3, delta: float) -> float:
	var direction := point - global_position
	direction.y = 0.0
	if direction.length_squared() < 0.04:
		return 0.0
	var speed := WALK_SPEED * (1.28 if enraged else 1.0)
	var before := global_position
	global_position = _clamp_to_arena(global_position + direction.normalized() * speed * delta)
	var travelled := (global_position - before).length()
	var previous := _gait
	# One full cycle covers two strides, so planted feet do not skate
	_gait = fposmod(_gait + travelled / 2.5, 1.0)
	if (previous < 0.5 and _gait >= 0.5) or _gait < previous:
		impact.emit(global_position, 0.10)
		if vfx != null:
			vfx.spawn_dust(_ankles[0 if _gait >= 0.5 else 1].global_position, 5, 0.3, 1.2)
	return clampf(travelled / maxf(speed * delta, 0.0001), 0.0, 1.0)

func _clamp_to_arena(pos: Vector3) -> Vector3:
	var offset := Vector2(pos.x - arena_center.x, pos.z - arena_center.z).limit_length(arena_radius)
	return Vector3(arena_center.x + offset.x, pos.y, arena_center.z + offset.y)

func _flat_distance(point: Vector3) -> float:
	return Vector2(point.x - global_position.x, point.z - global_position.z).length()

func _ground(pos: Vector3) -> Vector3:
	return Vector3(pos.x, TerrainMath.get_surface_height(pos.x, pos.z), pos.z)

func slam_point() -> Vector3:
	return _ground(global_position + Vector3(-sin(yaw), 0.0, -cos(yaw)) * SLAM_REACH)

func _resolve_sweep(to_target: Vector3, dist: float) -> void:
	_struck = true
	spawn_sweep_trail()
	impact.emit(global_position, 0.30)
	if target == null or dist > SWEEP_RANGE:
		return
	var forward := Vector3(-sin(yaw), 0.0, -cos(yaw))
	if forward.angle_to(to_target.normalized()) <= SWEEP_HALF_ARC:
		target.take_boss_hit(22.0, global_position, 1.0)

func spawn_sweep_trail() -> CombatVfx.Fx:
	if vfx == null:
		return null
	var origin := global_position + Vector3.UP * 1.55
	return vfx.spawn_slash(origin, Basis(Vector3.UP, yaw), CombatVfx.MOLTEN, SWEEP_RANGE - 0.3, 175.0, 1.9, -6.0, true, 0.5, 2.8)

func _resolve_slam() -> void:
	_struck = true
	var point := slam_point()
	spawn_slam_fx(point)
	impact.emit(point, 1.0)
	_wave_center = point
	_wave_age = 0.0
	_wave_hit = false
	if target != null:
		var offset := target.global_position - point
		if Vector2(offset.x, offset.z).length() < SLAM_RADIUS:
			_wave_hit = true
			target.take_boss_hit(32.0, global_position, 1.6)

func spawn_slam_fx(point: Vector3) -> Array[CombatVfx.Fx]:
	if vfx == null:
		return []
	var layers := vfx.spawn_shockwave(point, WAVE_RADIUS, WAVE_TIME, 1.7)
	vfx.spawn_sparks(point + Vector3.UP * 0.3, Vector3.UP, CombatVfx.MOLTEN, 130, 13.0, 74.0, 0.95, 0.55)
	vfx.spawn_embers(point + Vector3.UP * 0.4, 90, 1.0, 5.5, 2.0)
	vfx.spawn_debris(point + Vector3.UP * 0.1, 34, 9.5)
	vfx.spawn_dust(point, 20, 1.4, 4.2)
	layers.append(vfx.spawn_flare(point + Vector3.UP * 0.7, CombatVfx.MOLTEN, 3.6, 0.28))
	layers.append(vfx.spawn_light(point + Vector3.UP * 1.3, CombatVfx.MOLTEN, 10.0, 12.0, 0.55))
	return layers

## The travelling front can be dodged with i-frames or simply jumped over.
func _update_wave(delta: float) -> void:
	if _wave_age < 0.0:
		return
	_wave_age += delta
	if _wave_age > WAVE_TIME:
		_wave_age = -1.0
		return
	if _wave_hit or target == null:
		return
	var offset := target.global_position - _wave_center
	var front := WAVE_RADIUS * _wave_age / WAVE_TIME
	if absf(Vector2(offset.x, offset.z).length() - front) < 0.6 and target.is_on_floor():
		_wave_hit = true
		target.take_boss_hit(14.0, _wave_center, 0.8)

func _resolve_nova(to_target: Vector3, dist: float) -> void:
	_struck = true
	impact.emit(global_position, 0.85)
	if vfx != null:
		var centre := focus_point() - Vector3.UP * 0.9
		vfx.spawn_dome(centre, NOVA_RADIUS, 0.7, 2.4)
		vfx.spawn_shockwave(global_position, NOVA_RADIUS, 0.55, 2.2)
		vfx.spawn_embers(centre, 220, 1.6, 9.0, 2.4)
		vfx.spawn_sparks(centre, Vector3.UP, CombatVfx.MOLTEN, 150, 14.0, 180.0, 0.9, 0.5)
		vfx.spawn_light(centre + Vector3.UP, CombatVfx.MOLTEN, 28.0, 15.0, 0.6)
	if target != null and dist < NOVA_RADIUS:
		target.take_boss_hit(lerpf(30.0, 18.0, dist / NOVA_RADIUS), global_position - to_target * 0.01, 1.4)

func _begin_defeat() -> void:
	_enter(State.DEFEATED)
	_wave_age = -1.0
	_collider.set_deferred("disabled", true)
	impact.emit(global_position, 0.9)
	if target != null:
		target.request_hit_stop(0.30, 0.04)
		target.request_slow_motion(1.5, 0.30)
	if vfx != null:
		vfx.spawn_flare(chest_position(), Color(1.0, 0.72, 0.32), 5.0, 0.6)
		vfx.spawn_light_shafts(_chest.global_position + Vector3.UP * 0.4, 14, 11.0, STATE_TIME[State.DEFEATED] * 0.85)

func _update_defeat() -> void:
	var p := _progress()
	_crack = smoothstep(0.0, DEFEAT_BLAST_AT, p)
	if not _struck and p >= DEFEAT_BLAST_AT:
		_struck = true
		impact.emit(global_position, 1.35)
		if target != null:
			target.request_slow_motion(0.7, 0.35)
		if vfx != null:
			var centre := focus_point() - Vector3.UP * 0.6
			vfx.spawn_dome(centre, 11.0, 1.2, 3.0)
			vfx.spawn_shockwave(global_position, 12.0, 1.2, 2.6)
			vfx.spawn_flare(centre, Color(1.0, 0.66, 0.26), 9.0, 0.7)
			vfx.spawn_light(centre + Vector3.UP, Color(1.0, 0.62, 0.24), 48.0, 26.0, 1.6)
			vfx.spawn_embers(centre, 420, 1.6, 10.0, 3.6)
			vfx.spawn_sparks(centre, Vector3.UP, CombatVfx.MOLTEN, 260, 17.0, 180.0, 1.3, 0.6)
			vfx.spawn_debris(centre, 54, 11.0)
			vfx.spawn_dust(global_position, 26, 1.8, 5.0)
	_dissolve = smoothstep(DEFEAT_BLAST_AT, 0.94, p)
	if p >= 1.0:
		defeated.emit()
		queue_free()

# --- Posing -----------------------------------------------------------------

func _windup_pose(s: State) -> String:
	match s:
		State.ATTACK_SWEEP:
			return "sweep_wind"
		State.ATTACK_SLAM:
			return "slam_wind"
		State.ATTACK_EMBER_NOVA:
			return "nova_wind"
	return "idle"

func _target_glow() -> float:
	match state:
		State.EMERGE:
			return 0.8
		State.TELEGRAPH_SWEEP, State.TELEGRAPH_SLAM, State.TELEGRAPH_EMBER_NOVA:
			return smoothstep(0.0, 0.85, _progress())
		State.ATTACK_SWEEP, State.ATTACK_SLAM, State.ATTACK_EMBER_NOVA:
			return 1.0 - smoothstep(0.25, 0.8, _progress())
		State.STAGGER:
			return 0.08
		State.DEFEATED:
			return 1.0
	return 0.12 + (0.18 if enraged else 0.0)

func _apply_timeline() -> void:
	var keys: Array = TIMELINES[state]
	var t := _progress()
	var from_pose := _pose_from
	var from_t := 0.0
	for key: Array in keys:
		var to_pose: Dictionary = POSES[key[1]]
		var key_t := float(key[0])
		if t <= key_t:
			_blend_pose(from_pose, to_pose, ease(clampf((t - from_t) / maxf(key_t - from_t, 0.0001), 0.0, 1.0), float(key[2])))
			return
		from_pose = to_pose
		from_t = key_t
	_blend_pose(from_pose, from_pose, 1.0)

func _blend_pose(a: Dictionary, b: Dictionary, w: float) -> void:
	for joint: String in b:
		_pose[joint] = (a[joint] as Vector3).lerp(b[joint] as Vector3, w)

func _joint(joint: String) -> Vector3:
	var v: Vector3 = _pose[joint]
	return Vector3(deg_to_rad(v.x), deg_to_rad(v.y), deg_to_rad(v.z))

func _update_body(delta: float) -> void:
	var breath := sin(_clock * 1.7)
	var sway := sin(_clock * 0.85)
	var step := sin(_gait * TAU) * _gait_weight
	var tremble := _glow * _glow * 0.012 * sin(_clock * 47.0)
	var root: Vector3 = _pose["root"]

	_hips.position = Vector3(step * 0.06, HIP_HEIGHT + root.x + breath * 0.012 - absf(cos(_gait * TAU)) * 0.06 * _gait_weight, 0.0)
	_hips.rotation = _joint("hips") + Vector3(0.0, step * 0.12, -step * 0.05)
	_spine.rotation = _joint("spine") + Vector3(breath * 0.012, sway * 0.03 - step * 0.10, tremble)
	_chest.rotation = _joint("chest") + Vector3(breath * 0.022, sway * 0.02 - step * 0.12, tremble)
	_chest.scale = Vector3.ONE * (1.0 + breath * 0.008)
	_head.rotation = _joint("head") + Vector3(-breath * 0.02, -sway * 0.05 + step * 0.10, 0.0)

	for side in range(2):
		var mirror := 1.0 if side == 0 else -1.0
		var sh := _joint("sh_l" if side == 0 else "sh_r")
		var el := _joint("el_l" if side == 0 else "el_r")
		var swing := step * 0.34 * mirror
		var arm := Basis.from_euler(Vector3(sh.x + swing + breath * 0.02, sh.y * mirror, sh.z * mirror))
		_shoulders[side].basis = arm
		_elbows[side].rotation = Vector3(el.x - absf(swing) * 0.4, el.y * mirror, el.z * mirror)
		_pauldrons[side].basis = Basis.IDENTITY.slerp(arm.orthonormalized(), 0.42)
		_pose_leg(side, mirror)

	_material.set_shader_parameter("hit_flash", _hit_flash)
	_material.set_shader_parameter("telegraph_glow", _glow)
	_material.set_shader_parameter("enrage", 1.0 if enraged else 0.0)
	_material.set_shader_parameter("crack_boost", _crack)
	_material.set_shader_parameter("dissolve", _dissolve)

	var presence := 1.0 - _dissolve
	var flicker := 1.0 + 0.10 * sin(_clock * 9.0) + 0.06 * sin(_clock * 23.0)
	_core_light.light_energy = (1.8 + _glow * 2.4 + _crack * 12.0 + _hit_flash * 3.0) * flicker * presence
	_fist_light.light_energy = (0.35 + _glow * 2.6) * flicker * presence
	_fist_light.position = _rig.to_local((fist_position(0) + fist_position(1)) * 0.5 if state != State.TELEGRAPH_SWEEP else fist_position(1))
	if delta > 0.0:
		_flames.emitting = presence > 0.5
		_embers.emitting = presence > 0.3

## Analytic two-bone IK keeps both feet planted on the sampled terrain height.
func _pose_leg(side: int, mirror: float) -> void:
	var feet: Vector3 = _pose["feet"]
	var phase := fposmod(_gait + (0.0 if side == 0 else 0.5), 1.0)
	var stride := 0.0
	var lift := 0.0
	if phase < 0.6:
		stride = lerpf(0.75, -0.75, phase / 0.6)
	else:
		var swing := (phase - 0.6) / 0.4
		stride = lerpf(-0.75, 0.75, smoothstep(0.0, 1.0, swing))
		lift = sin(swing * PI) * 0.42
	var planted_z := feet.x if side == 0 else feet.y
	var foot := Vector3(feet.z * mirror, 0.0, lerpf(planted_z, stride, _gait_weight))
	var world := _rig.global_transform * foot
	var ground := TerrainMath.get_surface_height(world.x, world.z)
	foot.y = clampf((ground - global_position.y) / RIG_SCALE, -0.7, 0.7) + ANKLE + lift * _gait_weight

	var hip_pos := Vector3(0.44 * mirror, -0.06, 0.0)
	var reach := _hips.transform.affine_inverse() * foot - hip_pos
	var length := clampf(reach.length(), 0.35, THIGH + SHIN - 0.01)
	var dir := reach.normalized()
	var hip_angle := acos(clampf((THIGH * THIGH + length * length - SHIN * SHIN) / (2.0 * THIGH * length), -1.0, 1.0))
	var knee_angle := PI - acos(clampf((THIGH * THIGH + SHIN * SHIN - length * length) / (2.0 * THIGH * SHIN), -1.0, 1.0))
	var y_axis := -dir
	var x_axis := y_axis.cross(Vector3(0.22 * mirror, 0.0, 1.0)).normalized()
	var aim := Basis(x_axis, y_axis, x_axis.cross(y_axis))
	_thighs[side].basis = aim * Basis(Vector3.RIGHT, -hip_angle)
	_knees[side].rotation = Vector3(knee_angle, 0.0, 0.0)

	# Cancel the leg rotation so the sole lies on the slope
	var normal := TerrainMath.get_normal(world.x, world.z)
	var slope := Basis(Quaternion(Vector3.UP, (_rig.global_basis.orthonormalized().inverse() * normal).normalized()))
	var parent_basis := _hips.basis * _thighs[side].basis * _knees[side].basis
	_ankles[side].basis = parent_basis.orthonormalized().inverse() * slope * Basis(Vector3.UP, 0.22 * mirror) * Basis(Vector3.RIGHT, lift * _gait_weight * 0.7)
	_tassets[side].rotation.x = minf(0.0, _thighs[side].basis.get_euler().x * 0.62)

# --- Sculpting --------------------------------------------------------------

func _joint_node(parent: Node3D, pos: Vector3, kit: MeshKit = null) -> Node3D:
	var joint := Node3D.new()
	joint.position = pos
	parent.add_child(joint)
	if kit != null:
		var mi := MeshInstance3D.new()
		mi.mesh = kit.commit()
		mi.material_override = _material
		mi.set_instance_shader_parameter("part_seed", Vector3(randf(), randf(), randf()) * 9.0)
		joint.add_child(mi)
	return joint

func _build_body() -> void:
	seed(4207)
	_rig = Node3D.new()
	_rig.name = "Rig"
	_rig.rotation.y = PI
	_rig.scale = Vector3.ONE * RIG_SCALE
	add_child(_rig)

	_hips = _joint_node(_rig, Vector3(0.0, HIP_HEIGHT, 0.0), _sculpt_pelvis())
	_spine = _joint_node(_hips, Vector3(0.0, 0.14, 0.0), _sculpt_abdomen())
	_chest = _joint_node(_spine, Vector3(0.0, 0.58, 0.0), _sculpt_chest())
	_head = _joint_node(_chest, Vector3(0.0, 0.98, 0.26), _sculpt_head())
	for side in range(2):
		var mirror := 1.0 if side == 0 else -1.0
		var shoulder_pos := Vector3(1.02 * mirror, 0.74, -0.02)
		_pauldrons.append(_joint_node(_chest, shoulder_pos, _sculpt_pauldron(mirror)))
		_shoulders.append(_joint_node(_chest, shoulder_pos, _sculpt_upper_arm()))
		_elbows.append(_joint_node(_shoulders[side], Vector3(0.0, -0.90, 0.0), _sculpt_forearm(mirror)))
		_hands.append(_joint_node(_elbows[side], Vector3(0.0, -0.84, 0.0), _sculpt_hand(mirror)))
		_tassets.append(_joint_node(_hips, Vector3(0.0, 0.0, 0.0), _sculpt_tasset(mirror)))
		_thighs.append(_joint_node(_hips, Vector3(0.44 * mirror, -0.06, 0.0), _sculpt_thigh()))
		_knees.append(_joint_node(_thighs[side], Vector3(0.0, -THIGH, 0.0), _sculpt_shin()))
		_ankles.append(_joint_node(_knees[side], Vector3(0.0, -SHIN, 0.0), _sculpt_foot()))
	randomize()

	_core_light = OmniLight3D.new()
	_core_light.light_color = Color(1.0, 0.36, 0.09)
	_core_light.omni_range = 10.0
	_core_light.omni_attenuation = 1.2
	_core_light.light_volumetric_fog_energy = 1.3
	_core_light.position = Vector3(0.0, 2.35, 1.75)
	_rig.add_child(_core_light)
	_fist_light = OmniLight3D.new()
	_fist_light.light_color = Color(1.0, 0.42, 0.10)
	_fist_light.omni_range = 6.0
	_rig.add_child(_fist_light)

func _sculpt_pelvis() -> MeshKit:
	var kit := MeshKit.new(11)
	kit.loft([[-0.26, 0.34, 0.30, 0, 0], [-0.10, 0.52, 0.40, 0, 0], [0.10, 0.54, 0.40, 0, 0], [0.24, 0.48, 0.35, 0, 0]], 16, MeshKit.SKIN)
	kit.rope_ring(Vector3(0.0, 0.17, 0.0), 0.62, 0.50, 0.105, 15, 0.07)
	# Long central guard plate below the rope knot, flanked by rear plates
	kit.at(Vector3(0.0, 0.10, 0.60))
	kit.plate(0.42, 26.0, 0.86, 0.05, 0.30, 0.06)
	kit.at(Vector3(0.0, 0.02, 0.63))
	kit.rock(Vector3.ZERO, Vector3(0.15, 0.13, 0.10), MeshKit.ARMOR, 0.05)
	kit.rock(Vector3(0.0, 0.0, 0.06), Vector3(0.075, 0.07, 0.07), Color(0.8, 0, 0, 1), 0.04)
	for i in range(3):
		kit.at(Vector3(0.0, 0.08 - 0.20 * float(i), -0.48 - 0.05 * float(i)), Vector3(0.0, 180.0, 0.0))
		kit.plate(0.55, 52.0, 0.30, 0.10, 0.2)
	return kit

func _sculpt_tasset(mirror: float) -> MeshKit:
	var kit := MeshKit.new(12)
	for i in range(3):
		var drop := 0.09 - 0.215 * float(i)
		kit.at(Vector3(0.33 * mirror, drop, 0.47 + 0.05 * float(i)), Vector3(0.0, 26.0 * mirror, 0.0))
		kit.plate(0.40, 36.0, 0.31, 0.08, 0.28)
		kit.at(Vector3((0.62 + 0.055 * float(i)) * mirror, drop, -0.02), Vector3(0.0, 90.0 * mirror, 0.0))
		kit.plate(0.46, 40.0, 0.33, 0.10, 0.28)
	return kit

func _sculpt_abdomen() -> MeshKit:
	var kit := MeshKit.new(13)
	kit.loft([[-0.06, 0.48, 0.36, 0, 0], [0.18, 0.45, 0.33, 0, 0], [0.42, 0.50, 0.37, 0, 0], [0.68, 0.60, 0.42, 0, 0]], 18, MeshKit.SKIN)
	for i in range(3):
		kit.at(Vector3(0.0, 0.62 - 0.185 * float(i), 0.47 - 0.02 * float(i)))
		kit.plate(0.50, 46.0 - 4.0 * float(i), 0.23, 0.03, 0.35, 0.06)
	return kit

func _sculpt_chest() -> MeshKit:
	var kit := MeshKit.new(14)
	kit.loft([[-0.05, 0.58, 0.42, 0, 0], [0.22, 0.78, 0.50, 0, 0.02], [0.52, 0.96, 0.56, 0, 0.02], [0.78, 0.98, 0.52, 0, -0.03], [0.98, 0.70, 0.42, 0, -0.06], [1.10, 0.36, 0.30, 0, 0.02]], 22, MeshKit.SKIN)
	# Hunched back mass
	kit.rock(Vector3(0.0, 0.82, -0.30), Vector3(0.80, 0.40, 0.40), MeshKit.SKIN, 0.08)
	# Layered breastplate split around the molten core
	for m: float in [-1.0, 1.0]:
		kit.at(Vector3(0.44 * m, 0.98, 0.56), Vector3(-8.0, 20.0 * m, 5.0 * m))
		kit.plate(0.62, 37.0, 0.46, 0.13, 0.22, 0.09)
		kit.at(Vector3(0.40 * m, 0.60, 0.61), Vector3(6.0, 22.0 * m, -7.0 * m))
		kit.plate(0.60, 34.0, 0.36, -0.06, 0.40, 0.08)
		kit.at(Vector3(0.78 * m, 0.62, 0.20), Vector3(4.0, 78.0 * m, 0.0))
		kit.plate(0.55, 34.0, 0.52, -0.10, 0.30, 0.08)
		# Collar blades framing the head
		kit.at(Vector3.ZERO)
		kit.spike(Vector3(0.42 * m, 0.98, 0.22), Vector3(0.62 * m, 1.36, 0.34), 0.13, Vector3(0.03 * m, 0.04, 0.0), MeshKit.ARMOR, MeshKit.HORN, 5)
		kit.spike(Vector3(0.52 * m, 0.98, -0.04), Vector3(0.80 * m, 1.42, -0.02), 0.13, Vector3(0.04 * m, 0.04, 0.0), MeshKit.ARMOR, MeshKit.HORN, 5)
	kit.at(Vector3.ZERO)
	kit.rock(Vector3(0.0, 0.53, 0.60), Vector3(0.15, 0.21, 0.10), Color(0.92, 0.0, 0.0, 1.0), 0.05)
	for i in range(8):
		var a := TAU * float(i) / 8.0 + 0.39
		var ring := Vector3(cos(a), sin(a) * 1.25, 0.0)
		kit.spike(Vector3(0.0, 0.53, 0.58) + ring * 0.17, Vector3(0.0, 0.53, 0.70) + ring * 0.30, 0.055, Vector3.ZERO, MeshKit.ARMOR, MeshKit.HORN, 5)
	# Obsidian shards erupting from the back
	var tip := Color(0.50, 0.2, 0.6, 1.0)
	for shard: Array in [[0.0, 0.95, 0.80, 0.17], [0.34, 0.98, 0.95, 0.16], [0.66, 0.86, 0.80, 0.14], [0.20, 0.55, 0.62, 0.13], [0.52, 0.52, 0.58, 0.12]]:
		for m: float in [-1.0, 1.0]:
			var x := float(shard[0]) * m
			var base := Vector3(x, float(shard[1]), -0.48)
			var reach := float(shard[2])
			kit.spike(base, base + Vector3(x * 0.75, reach * 0.78, -reach * 0.72), float(shard[3]), Vector3(0.0, 0.14, 0.0), MeshKit.SKIN, tip, 6)
	return kit

func _catmull(points: Array[Vector3], steps: int) -> Array[Vector3]:
	var out: Array[Vector3] = []
	var last := points.size() - 1
	for i in range(last):
		for s in range(steps):
			out.append(points[i].cubic_interpolate(points[i + 1], points[maxi(i - 1, 0)], points[mini(i + 2, last)], float(s) / float(steps)))
	out.append(points[last])
	return out

func _taper(count: int, from: float, power: float) -> Array[float]:
	var out: Array[float] = []
	for i in range(count):
		out.append(from * pow(1.0 - float(i) / float(count - 1), power) + 0.003)
	return out

func _sculpt_head() -> MeshKit:
	var kit := MeshKit.new(15)
	kit.loft([[-0.22, 0.34, 0.32, 0, -0.14], [0.04, 0.29, 0.29, 0, -0.06]], 14, MeshKit.SKIN)
	kit.loft([[-0.02, 0.15, 0.17, 0, 0.17], [0.10, 0.26, 0.29, 0, 0.09], [0.28, 0.32, 0.35, 0, 0.03], [0.46, 0.33, 0.36, 0, 0.0], [0.62, 0.27, 0.30, 0, -0.03], [0.72, 0.13, 0.15, 0, -0.04]], 18, MeshKit.ARMOR, 0.02)
	var bone := Color(0.0, 0.9, 1.0, 1.0)
	for m: float in [-1.0, 1.0]:
		# Scowling brow, burning slanted eyes, cheek guards
		kit.at(Vector3.ZERO)
		var brow: Array[Vector3] = [Vector3(0.015 * m, 0.375, 0.445), Vector3(0.13 * m, 0.445, 0.430), Vector3(0.27 * m, 0.545, 0.330), Vector3(0.40 * m, 0.70, 0.18)]
		var brow_r: Array[float] = [0.065, 0.075, 0.066, 0.006]
		kit.sweep(brow, brow_r, 7, MeshKit.ARMOR, MeshKit.HORN)
		kit.at(Vector3(0.145 * m, 0.355, 0.372), Vector3(0.0, 24.0 * m, 24.0 * m))
		kit.rock(Vector3.ZERO, Vector3(0.105, 0.040, 0.050), MeshKit.MOLTEN, 0.0)
		kit.at(Vector3(0.225 * m, 0.215, 0.285), Vector3(0.0, 34.0 * m, -14.0 * m))
		kit.rock(Vector3.ZERO, Vector3(0.115, 0.085, 0.10), MeshKit.ARMOR, 0.05)
		kit.at(Vector3.ZERO)
		kit.spike(Vector3(0.27 * m, 0.14, 0.16), Vector3(0.48 * m, -0.06, 0.12), 0.085, Vector3(0.0, 0.05, 0.0), MeshKit.ARMOR, MeshKit.HORN, 5)
		# Tusks
		kit.spike(Vector3(0.145 * m, 0.035, 0.375), Vector3(0.215 * m, 0.27, 0.470), 0.040, Vector3(0.03 * m, 0.0, 0.02), bone, bone, 6)
		for tooth in range(2):
			var tx := (0.045 + 0.065 * float(tooth)) * m
			kit.spike(Vector3(tx, 0.165, 0.405 - 0.018 * float(tooth)), Vector3(tx, 0.085, 0.425 - 0.018 * float(tooth)), 0.022, Vector3.ZERO, bone, bone, 5)
			kit.spike(Vector3(tx * 0.9, 0.035, 0.385), Vector3(tx * 0.9, 0.100, 0.410), 0.018, Vector3.ZERO, bone, bone, 5)
		# Great ridged horns
		var horn_points: Array[Vector3] = [Vector3(0.20 * m, 0.56, 0.08), Vector3(0.46 * m, 0.68, 0.08), Vector3(0.68 * m, 0.90, 0.06), Vector3(0.72 * m, 1.18, 0.12), Vector3(0.58 * m, 1.42, 0.26)]
		var horn := _catmull(horn_points, 5)
		kit.sweep(horn, _taper(horn.size(), 0.145, 0.72), 10, MeshKit.HORN, Color(0.72, 0.1, 0.5, 1.0), 0.10)
		# Mane of shards swept back
		for i in range(4):
			var h := float(i) / 3.0
			kit.spike(Vector3(lerpf(0.10, 0.26, h) * m, lerpf(0.64, 0.24, h), -0.16), Vector3(lerpf(0.24, 0.66, h) * m, lerpf(1.06, 0.42, h), -0.62), 0.095, Vector3(0.0, 0.08, 0.0), MeshKit.SKIN, Color(0.45, 0.2, 0.6, 1.0), 5)
	# Nose, furnace mouth, chin blade, brow horn
	kit.at(Vector3(0.0, 0.265, 0.430))
	kit.rock(Vector3.ZERO, Vector3(0.062, 0.080, 0.065), MeshKit.ARMOR, 0.04)
	kit.at(Vector3(0.0, 0.100, 0.335))
	kit.rock(Vector3.ZERO, Vector3(0.175, 0.062, 0.070), Color(0.95, 0, 0, 1), 0.02)
	kit.at(Vector3.ZERO)
	kit.spike(Vector3(0.0, 0.02, 0.30), Vector3(0.0, -0.24, 0.40), 0.115, Vector3.ZERO, MeshKit.ARMOR, MeshKit.HORN, 6)
	kit.spike(Vector3(0.0, 0.52, 0.31), Vector3(0.0, 0.84, 0.50), 0.070, Vector3(0.0, 0.05, 0.0), MeshKit.ARMOR, Color(0.6, 0.1, 0.5, 1), 7)
	return kit

func _sculpt_pauldron(mirror: float) -> MeshKit:
	var kit := MeshKit.new(16)
	kit.at(Vector3(0.08 * mirror, 0.24, 0.0))
	kit.rock(Vector3.ZERO, Vector3(0.50, 0.27, 0.50), MeshKit.ARMOR, 0.05)
	for i in range(4):
		var f := float(i)
		kit.at(Vector3((0.44 + 0.085 * f) * mirror, 0.33 - 0.175 * f, 0.0), Vector3(0.0, 90.0 * mirror, 0.0))
		kit.plate(0.50 + 0.03 * f, 66.0 - 5.0 * f, 0.30, 0.15, 0.16, 0.08)
	kit.at(Vector3.ZERO)
	var tip := Color(0.62, 0.1, 0.5, 1.0)
	kit.spike(Vector3(0.20 * mirror, 0.38, 0.0), Vector3(0.62 * mirror, 1.02, -0.06), 0.165, Vector3(-0.06 * mirror, 0.08, 0.0), MeshKit.ARMOR, tip, 7)
	kit.spike(Vector3(0.18 * mirror, 0.34, 0.27), Vector3(0.50 * mirror, 0.76, 0.46), 0.125, Vector3(-0.05 * mirror, 0.06, 0.0), MeshKit.ARMOR, tip, 6)
	kit.spike(Vector3(0.18 * mirror, 0.34, -0.27), Vector3(0.50 * mirror, 0.80, -0.50), 0.125, Vector3(-0.05 * mirror, 0.06, 0.0), MeshKit.ARMOR, tip, 6)
	return kit

func _sculpt_upper_arm() -> MeshKit:
	var kit := MeshKit.new(17)
	kit.loft([[0.24, 0.24, 0.25, 0, 0], [0.04, 0.37, 0.38, 0, 0], [-0.24, 0.35, 0.37, 0, 0.02], [-0.52, 0.31, 0.33, 0, 0.03], [-0.80, 0.23, 0.24, 0, 0], [-0.94, 0.21, 0.22, 0, 0]], 16, MeshKit.SKIN)
	return kit

func _sculpt_forearm(mirror: float) -> MeshKit:
	var kit := MeshKit.new(18)
	kit.rock(Vector3(0.0, 0.0, -0.02), Vector3(0.27, 0.24, 0.28), MeshKit.SKIN, 0.08)
	kit.loft([[0.0, 0.23, 0.24, 0, 0], [-0.24, 0.33, 0.34, 0, 0], [-0.52, 0.36, 0.36, 0, 0], [-0.82, 0.27, 0.28, 0, 0]], 16, MeshKit.SKIN)
	# Gauntlet: three wrap plates, cuff and a serrated outer fin
	for wrap: float in [35.0, 100.0, 165.0]:
		kit.at(Vector3(sin(deg_to_rad(wrap)) * 0.42 * mirror, -0.16, cos(deg_to_rad(wrap)) * 0.42), Vector3(0.0, wrap * mirror, 0.0))
		kit.plate(0.42, 31.0, 0.58, 0.05, 0.16, 0.07)
	kit.at(Vector3.ZERO)
	for i in range(3):
		var y := -0.18 - 0.20 * float(i)
		kit.spike(Vector3(0.38 * mirror, y, -0.12), Vector3(0.70 * mirror, y + 0.26, -0.34), 0.085, Vector3.ZERO, MeshKit.ARMOR, Color(0.6, 0.1, 0.5, 1), 5)
	kit.spike(Vector3(0.0, 0.04, -0.20), Vector3(0.0, 0.26, -0.56), 0.12, Vector3.ZERO, MeshKit.ARMOR, MeshKit.HORN, 6)
	return kit

func _sculpt_hand(mirror: float) -> MeshKit:
	var kit := MeshKit.new(19)
	var glow := Color(0.22, 0.0, 0.0, 1.0)
	kit.rock(Vector3(0.0, -0.17, 0.0), Vector3(0.30, 0.25, 0.22), MeshKit.SKIN, 0.08)
	for i in range(4):
		var x := (float(i) - 1.5) * 0.148
		kit.rock(Vector3(x, -0.33, 0.07), Vector3(0.082, 0.085, 0.10), MeshKit.ARMOR, 0.06)
		var points: Array[Vector3] = [Vector3(x, -0.32, 0.05), Vector3(x * 1.18, -0.52, 0.06), Vector3(x * 1.28, -0.68, -0.05), Vector3(x * 1.20, -0.78, -0.24)]
		var path := _catmull(points, 3)
		kit.sweep(path, _taper(path.size(), 0.088, 0.62), 7, glow, MeshKit.MOLTEN)
	var thumb_points: Array[Vector3] = [Vector3(-0.22 * mirror, -0.12, -0.04), Vector3(-0.40 * mirror, -0.28, -0.08), Vector3(-0.40 * mirror, -0.48, -0.16), Vector3(-0.28 * mirror, -0.60, -0.26)]
	var thumb := _catmull(thumb_points, 3)
	kit.sweep(thumb, _taper(thumb.size(), 0.098, 0.62), 7, glow, MeshKit.MOLTEN)
	return kit

func _sculpt_thigh() -> MeshKit:
	var kit := MeshKit.new(20)
	kit.loft([[0.14, 0.34, 0.36, 0, 0], [-0.12, 0.45, 0.47, 0, 0], [-0.42, 0.41, 0.44, 0, 0.02], [-0.74, 0.31, 0.33, 0, 0], [-0.90, 0.27, 0.29, 0, 0]], 16, MeshKit.SKIN)
	kit.at(Vector3(0.0, -0.18, 0.50))
	kit.plate(0.50, 52.0, 0.52, -0.02, 0.22, 0.07)
	return kit

func _sculpt_shin() -> MeshKit:
	var kit := MeshKit.new(21)
	kit.rock(Vector3(0.0, 0.0, 0.05), Vector3(0.31, 0.26, 0.31), MeshKit.ARMOR, 0.06)
	kit.spike(Vector3(0.0, 0.05, 0.28), Vector3(0.0, 0.36, 0.58), 0.14, Vector3.ZERO, MeshKit.ARMOR, MeshKit.HORN, 6)
	kit.loft([[0.0, 0.28, 0.29, 0, 0], [-0.24, 0.37, 0.40, 0, -0.05], [-0.54, 0.32, 0.34, 0, -0.02], [-0.82, 0.27, 0.28, 0, 0]], 14, MeshKit.SKIN)
	kit.at(Vector3(0.0, -0.10, 0.38))
	kit.plate(0.42, 66.0, 0.62, 0.07, 0.14, 0.07)
	return kit

func _sculpt_foot() -> MeshKit:
	var kit := MeshKit.new(22)
	kit.loft([[0.10, 0.27, 0.29, 0, 0], [-0.04, 0.35, 0.48, 0, 0.14], [-0.17, 0.39, 0.55, 0, 0.17]], 14, MeshKit.SKIN)
	kit.at(Vector3(0.0, 0.12, 0.36), Vector3(-58.0, 0.0, 0.0))
	kit.plate(0.30, 52.0, 0.36, 0.05, 0.2, 0.06)
	kit.at(Vector3.ZERO)
	for i in range(3):
		var x := (float(i) - 1.0) * 0.24
		kit.spike(Vector3(x, -0.06, 0.52), Vector3(x * 1.3, -0.15, 0.96), 0.13, Vector3(0.0, 0.05, 0.0), MeshKit.SKIN, MeshKit.MOLTEN, 7)
	return kit

# --- Fire -------------------------------------------------------------------

func _build_fire() -> void:
	var soft := GradientTexture2D.new()
	var disc := Gradient.new()
	disc.set_color(0, Color(1, 1, 1, 1))
	disc.set_color(1, Color(1, 1, 1, 0))
	soft.gradient = disc
	soft.fill = GradientTexture2D.FILL_RADIAL
	soft.fill_from = Vector2(0.5, 0.5)
	soft.fill_to = Vector2(1.0, 0.5)

	var flame_ramp := Gradient.new()
	flame_ramp.colors = PackedColorArray([Color(1.0, 0.50, 0.14, 0.0), Color(1.0, 0.30, 0.05, 0.32), Color(0.75, 0.07, 0.01, 0.16), Color(0.10, 0.02, 0.02, 0.0)])
	flame_ramp.offsets = PackedFloat32Array([0.0, 0.15, 0.55, 1.0])
	_flames = _fire_particles(70, 0.9, soft, flame_ramp, Vector2(0.34, 0.62))
	var fpm := _flames.process_material as ParticleProcessMaterial
	fpm.emission_box_extents = Vector3(0.95, 0.12, 0.28)
	fpm.gravity = Vector3(0.0, 2.6, 0.0)
	fpm.initial_velocity_min = 0.3
	fpm.initial_velocity_max = 1.1
	fpm.scale_min = 0.5
	fpm.scale_max = 1.25
	_flames.position = Vector3(0.0, 0.92, -0.30)
	_chest.add_child(_flames)

	var ember_ramp := Gradient.new()
	ember_ramp.colors = PackedColorArray([Color(5.0, 2.6, 0.8, 0.0), Color(4.2, 1.2, 0.16, 1.0), Color(1.4, 0.10, 0.01, 0.0)])
	ember_ramp.offsets = PackedFloat32Array([0.0, 0.2, 1.0])
	_embers = _fire_particles(90, 2.6, soft, ember_ramp, Vector2(0.05, 0.05))
	var epm := _embers.process_material as ParticleProcessMaterial
	epm.emission_box_extents = Vector3(1.4, 1.5, 0.9)
	epm.gravity = Vector3(0.0, 0.9, 0.0)
	epm.initial_velocity_min = 0.2
	epm.initial_velocity_max = 1.4
	epm.turbulence_enabled = true
	epm.turbulence_noise_strength = 1.4
	epm.turbulence_noise_scale = 1.8
	_embers.position = Vector3(0.0, 2.0, 0.0)
	_rig.add_child(_embers)

func _fire_particles(amount: int, life: float, tex: Texture2D, ramp: Gradient, size: Vector2) -> GPUParticles3D:
	var pm := ParticleProcessMaterial.new()
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	pm.direction = Vector3.UP
	pm.spread = 28.0
	var ramp_tex := GradientTexture1D.new()
	ramp_tex.gradient = ramp
	ramp_tex.use_hdr = true
	pm.color_ramp = ramp_tex
	var mat := StandardMaterial3D.new()
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	mat.vertex_color_use_as_albedo = true
	mat.albedo_texture = tex
	mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	mat.disable_fog = true
	var quad := QuadMesh.new()
	quad.size = size
	quad.material = mat
	var p := GPUParticles3D.new()
	p.amount = amount
	p.lifetime = life
	p.preprocess = life
	p.local_coords = false
	p.process_material = pm
	p.draw_pass_1 = quad
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	p.visibility_aabb = AABB(Vector3(-5, -4, -5), Vector3(10, 11, 10))
	return p
