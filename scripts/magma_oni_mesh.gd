extends RefCounted
## Procedural sculpting kit for the Magma Oni: chiselled lofts, swept horns and bevelled armour plates.
## Everything is baked into one mesh per joint; the vertex colour drives boss_magma_oni.gdshader:
## r = molten heat, g = plate edge, b = armour weight, a = rock (1) or rope (0).

const SKIN := Color(0.0, 0.0, 0.0, 1.0)
const ARMOR := Color(0.0, 0.0, 1.0, 1.0)
const HORN := Color(0.0, 0.35, 0.75, 1.0)
const MOLTEN := Color(1.0, 0.0, 0.0, 1.0)
const ROPE := Color(0.0, 0.0, 0.0, 0.0)

var xf: Transform3D = Transform3D.IDENTITY
var _st: SurfaceTool = SurfaceTool.new()
var _rng: RandomNumberGenerator = RandomNumberGenerator.new()

func _init(rng_seed: int = 1) -> void:
	_rng.seed = rng_seed
	_st.begin(Mesh.PRIMITIVE_TRIANGLES)

func commit() -> ArrayMesh:
	return _st.commit()

func at(pos: Vector3, euler_deg: Vector3 = Vector3.ZERO, scl: Vector3 = Vector3.ONE) -> void:
	var rot := Vector3(deg_to_rad(euler_deg.x), deg_to_rad(euler_deg.y), deg_to_rad(euler_deg.z))
	xf = Transform3D(Basis.from_euler(rot) * Basis.from_scale(scl), pos)

## Emits a triangle oriented along `outward`, blending flat facets with a smooth normal.
func _tri(a: Vector3, b: Vector3, c: Vector3, outward: Vector3, ca: Color, cb: Color, cc: Color, soft: float) -> void:
	var pa := xf * a
	var pb := xf * b
	var pc := xf * c
	var out_dir := (xf.basis * outward).normalized()
	var n := (pc - pa).cross(pb - pa)
	if n.length_squared() < 1e-12:
		return
	n = n.normalized()
	if n.dot(out_dir) < 0.0:
		n = -n
		var tmp := pb
		pb = pc
		pc = tmp
		var tmp_c := cb
		cb = cc
		cc = tmp_c
	var shaded := n.lerp(out_dir, soft).normalized()
	for v: Array in [[pa, ca], [pb, cb], [pc, cc]]:
		_st.set_normal(shaded)
		_st.set_color(v[1] as Color)
		_st.add_vertex(v[0] as Vector3)

func _quad(a: Vector3, b: Vector3, c: Vector3, d: Vector3, outward: Vector3, ca: Color, cb: Color, cc: Color, cd: Color, soft: float) -> void:
	_tri(a, b, c, outward, ca, cb, cc, soft)
	_tri(a, c, d, outward, ca, cc, cd, soft)

## Muscle / torso volume. Rings: [y, radius_x, radius_z, offset_x, offset_z]
func loft(rings: Array, segs: int, color: Color, jag: float = 0.03, boxy: float = 0.82) -> void:
	var pts: Array[PackedVector3Array] = []
	for ring: Array in rings:
		var line := PackedVector3Array()
		for s in range(segs):
			var a := TAU * float(s) / float(segs)
			var cx := cos(a)
			var cz := sin(a)
			var k := 1.0 + _rng.randf_range(-jag, jag) * 2.0
			line.append(Vector3(
				float(ring[3]) + signf(cx) * pow(absf(cx), boxy) * float(ring[1]) * k,
				float(ring[0]) + _rng.randf_range(-jag, jag) * 0.6,
				float(ring[4]) + signf(cz) * pow(absf(cz), boxy) * float(ring[2]) * k))
		pts.append(line)
	for r in range(rings.size() - 1):
		var mid := Vector3(
			(float(rings[r][3]) + float(rings[r + 1][3])) * 0.5,
			(float(rings[r][0]) + float(rings[r + 1][0])) * 0.5,
			(float(rings[r][4]) + float(rings[r + 1][4])) * 0.5)
		for s in range(segs):
			var s2 := (s + 1) % segs
			var a := pts[r][s]
			var b := pts[r][s2]
			var c := pts[r + 1][s2]
			var d := pts[r + 1][s]
			_quad(a, b, c, d, (a + b + c + d) * 0.25 - mid, color, color, color, color, 0.25)
	for end: int in [0, rings.size() - 1]:
		var centre := Vector3(float(rings[end][3]), float(rings[end][0]), float(rings[end][4]))
		var other: int = 1 if end == 0 else end - 1
		var axis := Vector3(0.0, signf(float(rings[end][0]) - float(rings[other][0])), 0.0)
		for s in range(segs):
			_tri(pts[end][s], pts[end][(s + 1) % segs], centre, axis, color, color, color, 0.0)

## Horns, spikes, claws and tusks swept along a path and closed on a sharp tip.
func sweep(path: Array[Vector3], radii: Array[float], segs: int, base_color: Color, tip_color: Color, ridge: float = 0.0) -> void:
	var count := path.size()
	var frame_x := Vector3.ZERO
	var rings: Array[PackedVector3Array] = []
	for i in range(count):
		var tangent := (path[mini(i + 1, count - 1)] - path[maxi(i - 1, 0)]).normalized()
		if i == 0:
			var ref := Vector3.UP if absf(tangent.y) < 0.9 else Vector3.RIGHT
			frame_x = tangent.cross(ref).normalized()
		else:
			frame_x = (frame_x - tangent * frame_x.dot(tangent)).normalized()
		var frame_y := tangent.cross(frame_x)
		var rad := radii[i] * (1.0 + (ridge if i % 2 == 1 else 0.0))
		var line := PackedVector3Array()
		for s in range(segs):
			var a := TAU * float(s) / float(segs)
			line.append(path[i] + (frame_x * cos(a) + frame_y * sin(a)) * rad)
		rings.append(line)
	for i in range(count - 1):
		var c0 := base_color.lerp(tip_color, float(i) / float(count - 1))
		var c1 := base_color.lerp(tip_color, float(i + 1) / float(count - 1))
		var mid := (path[i] + path[i + 1]) * 0.5
		for s in range(segs):
			var s2 := (s + 1) % segs
			var a := rings[i][s]
			var b := rings[i][s2]
			var c := rings[i + 1][s2]
			var d := rings[i + 1][s]
			_quad(a, b, c, d, (a + b + c + d) * 0.25 - mid, c0, c0, c1, c1, 0.35)

## Convenience spike: straight or curved cone from `from` to `to`.
func spike(from: Vector3, to: Vector3, radius: float, bend: Vector3 = Vector3.ZERO, base_color: Color = HORN, tip_color: Color = HORN, segs: int = 6) -> void:
	var path: Array[Vector3] = []
	var radii: Array[float] = []
	for i in range(6):
		var t := float(i) / 5.0
		path.append(from.lerp(to, t) + bend * sin(t * PI * 0.5) * t)
		radii.append(radius * pow(1.0 - t, 0.8) + 0.002)
	sweep(path, radii, segs, base_color, tip_color)

## Curved, bevelled armour plate hanging from y = 0 to y = -height and facing +Z.
## `point` pulls the lower centre down into a blade shape, `flare` pushes the hem outward.
func plate(radius: float, half_angle_deg: float, height: float, flare: float = 0.12, point: float = 0.25, thickness: float = 0.07, color: Color = ARMOR) -> void:
	var cols := 10
	var rows := 5
	var half := deg_to_rad(half_angle_deg)
	var outer: Array[PackedVector3Array] = []
	var inner: Array[PackedVector3Array] = []
	var tint: Array[PackedColorArray] = []
	for r in range(rows + 1):
		var v := float(r) / float(rows)
		var line_o := PackedVector3Array()
		var line_i := PackedVector3Array()
		var line_c := PackedColorArray()
		for c in range(cols + 1):
			var u := float(c) / float(cols) * 2.0 - 1.0
			var border := r == 0 or r == rows or c == 0 or c == cols
			var ang := u * half
			var ridge := (1.0 - absf(u)) * 0.05 * radius
			var rad := radius + flare * v * v + ridge
			if border:
				rad -= thickness * 0.55
			rad += _rng.randf_range(-0.006, 0.006)
			var drop := height * v * (1.0 + point * (1.0 - pow(absf(u), 1.3)) * v)
			line_o.append(Vector3(sin(ang) * rad, -drop, cos(ang) * rad - radius))
			var rad_in := rad - thickness
			line_i.append(Vector3(sin(ang) * rad_in, -drop, cos(ang) * rad_in - radius))
			line_c.append(Color(color.r, 1.0 if border else 0.0, color.b, color.a))
		outer.append(line_o)
		inner.append(line_i)
		tint.append(line_c)
	var axis := Vector3(0.0, 0.0, -radius)
	for r in range(rows):
		for c in range(cols):
			var a := outer[r][c]
			var b := outer[r][c + 1]
			var d := outer[r + 1][c + 1]
			var e := outer[r + 1][c]
			var out_dir := (a + b + d + e) * 0.25 - axis
			out_dir.y = 0.0
			_quad(a, b, d, e, out_dir, tint[r][c], tint[r][c + 1], tint[r + 1][c + 1], tint[r + 1][c], 0.15)
			_quad(inner[r][c], inner[r][c + 1], inner[r + 1][c + 1], inner[r + 1][c], -out_dir, color, color, color, color, 0.0)
	var edge := Color(color.r, 1.0, color.b, color.a)
	for c in range(cols):
		_quad(outer[0][c], outer[0][c + 1], inner[0][c + 1], inner[0][c], Vector3.UP, edge, edge, edge, edge, 0.0)
		_quad(outer[rows][c], outer[rows][c + 1], inner[rows][c + 1], inner[rows][c], Vector3.DOWN, edge, edge, edge, edge, 0.0)
	for r in range(rows):
		_quad(outer[r][0], outer[r + 1][0], inner[r + 1][0], inner[r][0], Vector3(-cos(half), 0.0, -sin(half)), edge, edge, edge, edge, 0.0)
		_quad(outer[r][cols], outer[r + 1][cols], inner[r + 1][cols], inner[r][cols], Vector3(cos(half), 0.0, -sin(half)), edge, edge, edge, edge, 0.0)

## Faceted boulder used for knuckles, joints and debris.
func rock(centre: Vector3, size: Vector3, color: Color = SKIN, jag: float = 0.10) -> void:
	var rings: Array = []
	var steps := 6
	for i in range(steps + 1):
		var a := PI * float(i) / float(steps)
		var w := maxf(sin(a), 0.10)
		rings.append([centre.y + cos(a) * size.y, size.x * w, size.z * w, centre.x, centre.z])
	loft(rings, 10, color, jag, 0.88)

## Twisted shimenawa rope closing around an ellipse.
func rope_ring(centre: Vector3, rx: float, rz: float, thickness: float, twists: int, sag: float) -> void:
	for strand in range(2):
		var steps := twists * 8
		var path: Array[Vector3] = []
		var radii: Array[float] = []
		for i in range(steps + 1):
			var t := float(i) / float(steps)
			var a := TAU * t
			var coil := float(twists) * TAU * t + PI * float(strand)
			var radial := Vector3(cos(a), 0.0, sin(a))
			var p := centre + Vector3(cos(a) * rx, -sag * maxf(sin(a), 0.0), sin(a) * rz)
			p += radial * cos(coil) * thickness * 0.55 + Vector3.UP * sin(coil) * thickness * 0.55
			path.append(p)
			radii.append(thickness * 0.72)
		sweep(path, radii, 7, ROPE, ROPE)
