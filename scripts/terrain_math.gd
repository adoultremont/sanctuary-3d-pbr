class_name TerrainMath
extends RefCounted

const WORLD_SIZE: float = 160.0
const HALF_SIZE: float = 80.0
const WATER_Y: float = 0.85
const POND_CENTER: Vector2 = Vector2(21.5, -4.0)
const POND_RADIUS: float = 12.5

# Heights of the rendered terrain vertices (1 m grid), registered by sanctuary_world.gd
static var _surface_heights: PackedFloat32Array = PackedFloat32Array()
static var _surface_grid: int = 0

static func get_path_center_x(z: float) -> float:
	# Gentle winding sanctuary approach from z=44 to z=-28
	var s := sin(z * 0.085) * 3.2 + sin(z * 0.042 + 0.6) * 1.4
	# Straighten near Torii (z=6) and Sanctuary terrace (z=-26)
	var torii_pin := exp(-pow((z - 6.0) / 7.0, 2.0))
	var temple_pin := exp(-pow((z + 24.0) / 14.0, 2.0))
	return s * (1.0 - 0.85 * torii_pin) * (1.0 - 0.95 * temple_pin)

static func get_path_weight(x: float, z: float) -> float:
	if z > 46.0 or z < -36.0:
		return 0.0
	var cx := get_path_center_x(z)
	var half_w := 3.1
	# Widen into a courtyard around Torii and Pagoda
	var torii_court := exp(-pow((z - 6.0) / 6.5, 2.0)) * 2.2
	var temple_court := exp(-pow((z + 26.0) / 10.0, 2.0)) * 9.0
	half_w += torii_court + temple_court
	var d := absf(x - cx)
	var path_w := 1.0 - smoothstep(half_w * 0.55, half_w + 1.8, d)
	# Also add a side footpath branching to the pond overlook
	var p_t := clampf((x - 1.5) / 11.0, 0.0, 1.0)
	var side_z := lerpf(11.0, 4.5, p_t) + sin(p_t * PI) * 1.2
	var side_d := absf(z - side_z)
	var side_w := (1.0 - smoothstep(1.0, 2.4, side_d)) * smoothstep(0.0, 0.15, p_t) * (1.0 - smoothstep(0.85, 1.0, p_t))
	return clampf(maxf(path_w, side_w * 0.85), 0.0, 1.0)

static func get_stone_weight(x: float, z: float) -> float:
	var cx := get_path_center_x(z)
	var d := absf(x - cx)
	# Stone paving near Torii and up to the Pagoda terrace
	var along := smoothstep(18.0, 10.0, z) * smoothstep(-36.0, -32.0, z)
	var half_w := 2.0 + exp(-pow((z + 26.0) / 9.0, 2.0)) * 7.8
	var center := 1.0 - smoothstep(half_w * 0.72, half_w + 0.9, d)
	return clampf(along * center, 0.0, 1.0)

static func get_pond_mask(x: float, z: float) -> float:
	var p := Vector2(x, z) - POND_CENTER
	# Organic kidney-shaped pond
	var angle := atan2(p.y, p.x)
	var r_mod := POND_RADIUS * (1.0 + 0.16 * sin(angle * 2.0 + 0.5) + 0.09 * cos(angle * 3.0 - 0.8))
	var d := p.length() / r_mod
	return 1.0 - smoothstep(0.45, 1.15, d)

static func _fbm(x: float, z: float) -> float:
	var v := 0.0
	v += sin(x * 0.065 + 0.3) * cos(z * 0.058 - 0.4) * 1.4
	v += sin(x * 0.13 - z * 0.11 + 1.2) * 0.65
	v += cos(x * 0.27 + z * 0.23 - 0.7) * 0.24
	v += sin(x * 0.52 - z * 0.47) * 0.09
	return v

static func get_height(x: float, z: float) -> float:
	# 1. Base valley slope ascending gently toward North (-Z)
	var north_rise := clampf((-z + 28.0) * 0.135, 0.0, 11.5)
	var rolling := _fbm(x, z) * 1.15
	var h := 1.2 + north_rise + rolling

	# 2. Smooth the winding path & create a flat elevated Sanctuary Terrace around (0, -26)
	var path_w := get_path_weight(x, z)
	var path_target := 1.65
	if z > 6.0:
		# Approach slope from z=38 (y=1.6) to Torii z=6 (y=3.8)
		var t1 := clampf((38.0 - z) / 32.0, 0.0, 1.0)
		path_target = lerpf(1.6, 3.8, smoothstep(0.0, 1.0, t1))
	elif z > -18.0:
		# Ascent from Torii z=6 (y=3.8) to Temple terrace edge z=-18 (y=9.2)
		var t2 := clampf((6.0 - z) / 24.0, 0.0, 1.0)
		path_target = lerpf(3.8, 9.2, smoothstep(0.0, 1.0, t2))
	else:
		# Flat sanctuary terrace around Pagoda
		path_target = 9.2
	h = lerpf(h, path_target, path_w * 0.92)

	# 3. Sculpt the Pond Basin on the East side around (21.5, -4.0)
	var pond_m := get_pond_mask(x, z)
	if pond_m > 0.001:
		var basin_y := lerpf(WATER_Y + 0.65, -1.45, smoothstep(0.0, 0.85, pond_m))
		h = lerpf(h, basin_y, smoothstep(0.0, 0.55, pond_m))

	# 4. Dramatic Waterfall Cliff rising sharply on the NE edge of the pond around (31.5, -14.5)
	var cliff_dx := (x - 32.5) / 14.0
	var cliff_dz := (z + 15.5) / 13.0
	var cliff_dist := sqrt(cliff_dx * cliff_dx + cliff_dz * cliff_dz)
	var cliff_mask := 1.0 - smoothstep(0.35, 1.25, cliff_dist)
	var cliff_detail := sin(x * 0.35) * cos(z * 0.31) * 1.4 + sin(x * 0.8 + z * 0.7) * 0.45
	# Carve a subtle notch for the waterfall chute
	var chute := exp(-pow((x - 28.5) / 2.6, 2.0)) * exp(-pow((z + 12.2) / 3.5, 2.0))
	h += cliff_mask * (15.5 + cliff_detail) - chute * 2.2

	# 5. Surrounding Mountain Amphitheater Ridges (West, North, East)
	var west_ridge := smoothstep(-16.0, -68.0, x) * (24.0 + sin(z * 0.09) * 5.5 + cos(z * 0.19) * 2.0)
	var east_ridge := smoothstep(28.0, 74.0, x) * (23.0 + cos(z * 0.08 + 0.7) * 5.0 + sin(z * 0.17) * 2.2)
	var north_ridge := smoothstep(-34.0, -76.0, z) * (26.0 + sin(x * 0.085) * 6.0 + cos(x * 0.18) * 2.5)
	var south_rim := smoothstep(42.0, 76.0, z) * (10.0 + sin(x * 0.1) * 3.0)
	h += west_ridge + east_ridge + north_ridge + south_rim

	return h

static func register_surface(heights: PackedFloat32Array, grid: int) -> void:
	_surface_heights = heights
	_surface_grid = grid

static func get_surface_height(x: float, z: float) -> float:
	# Exact height of the triangulated terrain mesh (feet and ground VFX sit flush on it)
	if _surface_grid <= 0:
		return get_height(x, z)
	var cells := float(_surface_grid)
	var gx := clampf((x + HALF_SIZE) / WORLD_SIZE * cells, 0.0, cells - 0.001)
	var gz := clampf((z + HALF_SIZE) / WORLD_SIZE * cells, 0.0, cells - 0.001)
	var ix := int(gx)
	var iz := int(gz)
	var fx := gx - float(ix)
	var fz := gz - float(iz)
	var row := iz * (_surface_grid + 1) + ix
	var h1 := _surface_heights[row + 1]
	var h2 := _surface_heights[row + _surface_grid + 1]
	if fx + fz <= 1.0:
		var h0 := _surface_heights[row]
		return h0 + (h1 - h0) * fx + (h2 - h0) * fz
	var h3 := _surface_heights[row + _surface_grid + 2]
	return h3 + (h2 - h3) * (1.0 - fx) + (h1 - h3) * (1.0 - fz)

static func get_normal(x: float, z: float) -> Vector3:
	var e := 0.35
	var hL := get_height(x - e, z)
	var hR := get_height(x + e, z)
	var hD := get_height(x, z - e)
	var hU := get_height(x, z + e)
	return Vector3(hL - hR, 2.0 * e, hD - hU).normalized()

static func smoothstep(edge0: float, edge1: float, x: float) -> float:
	var t := clampf((x - edge0) / maxf(edge1 - edge0, 0.00001), 0.0, 1.0)
	return t * t * (3.0 - 2.0 * t)
