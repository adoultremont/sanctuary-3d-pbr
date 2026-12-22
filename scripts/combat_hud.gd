extends Control
## Hand-drawn combat HUD: ornate boss bar, player vitals, damage vignette and centre banners.
## Purely visual: the player controller pushes ratios in, nothing here touches gameplay.

const VIGNETTE_SHADER := preload("res://shaders/damage_vignette.gdshader")

const GOLD := Color(0.93, 0.68, 0.30)
const GOLD_DIM := Color(0.52, 0.34, 0.15)
const PALE := Color(0.97, 0.93, 0.84)
const BOSS_BAR_WIDTH := 620.0
const BOSS_BAR_HEIGHT := 15.0
const VITALS_RECT := Rect2(18.0, -92.0, 270.0, 76.0)
const TRAIL_DELAY := 0.45

## Ratio with a lagging trail that shows the damage just taken.
class Gauge extends RefCounted:
	var value: float = 1.0
	var trail: float = 1.0
	var hold: float = 0.0
	var flash: float = 0.0

	func push(ratio: float) -> void:
		if ratio < value - 0.0005:
			hold = TRAIL_DELAY
			flash = 1.0
		value = ratio
		trail = maxf(trail, value)

	func snap(ratio: float) -> void:
		value = ratio
		trail = ratio
		flash = 0.0

	func advance(delta: float) -> void:
		flash = maxf(0.0, flash - delta * 4.0)
		hold -= delta
		if hold <= 0.0:
			trail = move_toward(trail, value, delta * maxf(0.18, (trail - value) * 2.6))

var boss_gauge: Gauge = Gauge.new()
var hp_gauge: Gauge = Gauge.new()
var stamina_gauge: Gauge = Gauge.new()

var _boss_title: String = ""
var _boss_shown: bool = false
var _boss_alpha: float = 0.0
var _boss_stagger: float = 0.0
var _boss_broken: bool = false
var _boss_enraged: bool = false
var _enrage_ratio: float = 0.45
var _hp_text: String = "100"
var _exhausted: bool = false
var _stamina_warning: float = 0.0
var _clock: float = 0.0
var _hurt: float = 0.0
var _hurt_tint: Color = Color(0.75, 0.04, 0.02)
var _banner: String = ""
var _banner_color: Color = GOLD
var _banner_age: float = 0.0
var _banner_life: float = 0.0
var _vignette: ColorRect
var _title_font: FontVariation
var _label_font: FontVariation

func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_sync_viewport_size()
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_title_font = _spaced_font(3, 0.6)
	_label_font = _spaced_font(1, 0.35)
	_vignette = ColorRect.new()
	_vignette.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_vignette.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_vignette.show_behind_parent = true
	_vignette.visible = false
	var mat := ShaderMaterial.new()
	mat.shader = VIGNETTE_SHADER
	_vignette.material = mat
	add_child(_vignette)

func _spaced_font(spacing: int, weight: float) -> FontVariation:
	var font := FontVariation.new()
	font.base_font = ThemeDB.fallback_font
	font.spacing_glyph = spacing
	font.variation_embolden = weight
	return font

func show_boss(title: String, enrage_ratio: float) -> void:
	_boss_title = title
	_enrage_ratio = enrage_ratio
	_boss_shown = true
	boss_gauge.snap(1.0)

func hide_boss() -> void:
	_boss_shown = false

func set_boss_state(hp_ratio: float, stagger_ratio: float, broken: bool, enraged: bool) -> void:
	boss_gauge.push(hp_ratio)
	_boss_stagger = stagger_ratio
	_boss_broken = broken
	_boss_enraged = enraged

func set_vitals(hp: float, max_hp: float, stamina: float, max_stamina: float, exhausted: bool) -> void:
	hp_gauge.push(hp / max_hp)
	stamina_gauge.push(stamina / max_stamina)
	_hp_text = "%d / %d" % [ceili(hp), int(max_hp)]
	_exhausted = exhausted

func warn_stamina() -> void:
	_stamina_warning = 1.0

func flash_damage(strength: float, tint: Color = Color(0.75, 0.04, 0.02)) -> void:
	_hurt = maxf(_hurt, strength)
	_hurt_tint = tint

func show_banner(text: String, color: Color, duration: float) -> void:
	_banner = text
	_banner_color = color
	_banner_age = 0.0
	_banner_life = duration

## Jumps every animation to its settled state, leaving the given damage trails visible.
func settle_for_capture(boss_trail: float, hp_trail: float) -> void:
	_boss_alpha = 1.0 if _boss_shown else 0.0
	boss_gauge.trail = maxf(boss_trail, boss_gauge.value)
	hp_gauge.trail = maxf(hp_trail, hp_gauge.value)
	for gauge: Gauge in [boss_gauge, hp_gauge, stamina_gauge]:
		gauge.hold = 600.0
		gauge.flash = 0.0

func _sync_viewport_size() -> void:
	var vp := get_viewport_rect().size
	if vp.x > 0.0 and vp.y > 0.0 and size != vp:
		position = Vector2.ZERO
		size = vp

func _process(delta: float) -> void:
	_sync_viewport_size()
	# HUD timing ignores hit-stop and slow motion
	var real := minf(delta / maxf(Engine.time_scale, 0.01), 0.1)
	_clock += real
	boss_gauge.advance(real)
	hp_gauge.advance(real)
	stamina_gauge.advance(real)
	_boss_alpha = move_toward(_boss_alpha, 1.0 if _boss_shown else 0.0, real * 1.8)
	_stamina_warning = maxf(0.0, _stamina_warning - real * 2.5)
	_banner_age += real
	_hurt = maxf(0.0, _hurt - real * 1.7)
	var low_hp := (1.0 - smoothstep(0.12, 0.34, hp_gauge.value)) * (0.34 + 0.12 * sin(_clock * 5.0))
	var strength := clampf(maxf(_hurt, low_hp), 0.0, 1.0)
	_vignette.visible = strength > 0.005
	if _vignette.visible:
		var mat := _vignette.material as ShaderMaterial
		mat.set_shader_parameter("strength", strength)
		mat.set_shader_parameter("tint", _hurt_tint if _hurt > low_hp else Color(0.75, 0.04, 0.02))
	queue_redraw()

func _draw() -> void:
	_sync_viewport_size()
	_draw_vitals()
	if _boss_alpha > 0.01:
		_draw_boss_bar()
	if _banner_age < _banner_life:
		_draw_banner()

# --- Drawing helpers --------------------------------------------------------

func _fade(color: Color, alpha: float) -> Color:
	return Color(color.r, color.g, color.b, color.a * alpha)

## Bar silhouette with bevelled, pointed ends.
func _blade(rect: Rect2, tip: float) -> PackedVector2Array:
	var mid := rect.position.y + rect.size.y * 0.5
	return PackedVector2Array([
		Vector2(rect.position.x, mid), Vector2(rect.position.x + tip, rect.position.y),
		Vector2(rect.end.x - tip, rect.position.y), Vector2(rect.end.x, mid),
		Vector2(rect.end.x - tip, rect.end.y), Vector2(rect.position.x + tip, rect.end.y)])

func _outline(points: PackedVector2Array, color: Color, width: float) -> void:
	var closed := points.duplicate()
	closed.append(points[0])
	draw_polyline(closed, color, width, true)

## Fill clipped to the slanted ends, with a horizontal gradient and vertical shading.
func _fill(rect: Rect2, tip: float, from: float, to: float, left: Color, right: Color, alpha: float) -> void:
	if to - from < 0.001:
		return
	var steps := 28
	var mid := rect.position.y + rect.size.y * 0.5
	for i in range(steps):
		var t0 := lerpf(from, to, float(i) / float(steps))
		var t1 := lerpf(from, to, float(i + 1) / float(steps))
		var x0 := rect.position.x + rect.size.x * t0
		var x1 := rect.position.x + rect.size.x * t1
		var h0 := rect.size.y * 0.5 * clampf(minf(x0 - rect.position.x, rect.end.x - x0) / tip, 0.0, 1.0)
		var h1 := rect.size.y * 0.5 * clampf(minf(x1 - rect.position.x, rect.end.x - x1) / tip, 0.0, 1.0)
		var c0 := _fade(left.lerp(right, t0), alpha)
		var c1 := _fade(left.lerp(right, t1), alpha)
		_strip(x0, x1, mid - h0, mid - h1, mid, mid, c0.lightened(0.28), c1.lightened(0.28), c0, c1)
		_strip(x0, x1, mid, mid, mid + h0, mid + h1, c0, c1, c0.darkened(0.45), c1.darkened(0.45))

func _strip(x0: float, x1: float, top0: float, top1: float, bottom0: float, bottom1: float, ct0: Color, ct1: Color, cb0: Color, cb1: Color) -> void:
	# Degenerate quads at the pointed ends cannot be triangulated by draw_polygon
	draw_primitive(PackedVector2Array([Vector2(x0, top0), Vector2(x1, top1), Vector2(x1, bottom1)]), PackedColorArray([ct0, ct1, cb1]), PackedVector2Array())
	draw_primitive(PackedVector2Array([Vector2(x0, top0), Vector2(x1, bottom1), Vector2(x0, bottom0)]), PackedColorArray([ct0, cb1, cb0]), PackedVector2Array())

func _diamond(center: Vector2, radius: float, fill: Color, border: Color) -> void:
	var points := PackedVector2Array([center + Vector2(0, -radius), center + Vector2(radius, 0), center + Vector2(0, radius), center + Vector2(-radius, 0)])
	draw_colored_polygon(points, fill)
	_outline(points, border, 1.4)

func _text(font: Font, pos: Vector2, text: String, align: HorizontalAlignment, width: float, font_size: int, color: Color) -> void:
	draw_string_outline(font, pos, text, align, width, font_size, 5, Color(0.02, 0.01, 0.01, color.a * 0.85))
	draw_string(font, pos, text, align, width, font_size, color)

# --- Boss bar ---------------------------------------------------------------

func _draw_boss_bar() -> void:
	var a := _boss_alpha * _boss_alpha
	var centre := size.x * 0.5
	var bar := Rect2(centre - BOSS_BAR_WIDTH * 0.5, 45.0, BOSS_BAR_WIDTH, BOSS_BAR_HEIGHT)
	var pulse := 0.5 + 0.5 * sin(_clock * (7.0 if _boss_enraged else 2.4))
	var ember := Color(1.0, 0.36, 0.07)

	_text(_title_font, Vector2(bar.position.x, 34.0), _boss_title, HORIZONTAL_ALIGNMENT_CENTER, bar.size.x, 17, _fade(Color(1.0, 0.84, 0.56), a))

	# Obsidian frame: soft shadow, bevelled body, double gold trim
	var frame := bar.grow_individual(14.0, 6.0, 14.0, 6.0)
	var body := _blade(frame, 16.0)
	draw_colored_polygon(_blade(frame.grow(4.0), 18.0), Color(0.0, 0.0, 0.0, 0.38 * a))
	var stone_top := _fade(Color(0.20, 0.17, 0.18, 0.97), a)
	var stone_low := _fade(Color(0.045, 0.035, 0.04, 0.97), a)
	draw_polygon(body, PackedColorArray([stone_low, stone_top, stone_top, stone_low, stone_low, stone_low]))
	_outline(body, _fade(GOLD, a), 1.6)
	var well := _blade(bar, 9.0)
	draw_colored_polygon(well, _fade(Color(0.035, 0.012, 0.012, 1.0), a))

	_fill(bar, 9.0, 0.0, boss_gauge.trail, Color(1.0, 0.80, 0.42), Color(1.0, 0.97, 0.80), a * 0.95)
	var left := Color(0.52, 0.02, 0.03).lerp(Color(0.75, 0.05, 0.02), pulse * 0.4)
	var right := Color(1.0, 0.60, 0.12)
	_fill(bar, 9.0, 0.0, boss_gauge.value, left.lerp(Color.WHITE, boss_gauge.flash * 0.45), right.lerp(Color.WHITE, boss_gauge.flash * 0.45), a)
	# Travelling heat shimmer inside the fill
	for i in range(3):
		var t := fposmod(_clock * 0.11 + float(i) * 0.333, 1.0)
		if t < boss_gauge.value - 0.02 and t > 0.03:
			var x := bar.position.x + bar.size.x * t
			var glint := _fade(Color(1.0, 0.86, 0.48, 0.30), a)
			var none := Color(1.0, 0.7, 0.3, 0.0)
			_strip(x - 26.0, x, bar.position.y + 2.0, bar.position.y + 2.0, bar.end.y - 2.0, bar.end.y - 2.0, none, glint, none, glint)
			_strip(x, x + 8.0, bar.position.y + 2.0, bar.position.y + 2.0, bar.end.y - 2.0, bar.end.y - 2.0, glint, none, glint, none)
	_outline(well, _fade(GOLD_DIM, a), 1.0)

	# Enrage threshold notch
	var notch := bar.position.x + bar.size.x * _enrage_ratio
	draw_line(Vector2(notch, bar.position.y - 3.0), Vector2(notch, bar.end.y + 3.0), _fade(GOLD, a * 0.9), 2.0)

	# Horned end caps
	for side: float in [-1.0, 1.0]:
		var tip := Vector2(centre + side * (BOSS_BAR_WIDTH * 0.5 + 14.0), bar.get_center().y)
		for lift: float in [-1.0, 1.0]:
			var horn := PackedVector2Array([tip + Vector2(-side * 5.0, lift * 3.0), tip + Vector2(side * 9.0, lift * 7.0), tip + Vector2(side * 15.0, lift * 17.0), tip + Vector2(side * 1.0, lift * 9.0)])
			draw_colored_polygon(horn, _fade(Color(0.11, 0.09, 0.10), a))
			_outline(horn, _fade(GOLD, a * 0.9), 1.1)
		_diamond(tip, 9.0, _fade(Color(0.12, 0.03, 0.02), a), _fade(GOLD, a))
		_diamond(tip, 4.5, _fade(ember.lerp(Color(1.0, 0.82, 0.42), pulse), a), _fade(ember, a))

	# Posture gauge and phase pips
	var posture := Rect2(centre - 130.0, 73.0, 260.0, 5.0)
	draw_colored_polygon(_blade(posture.grow(2.0), 5.0), _fade(Color(0.03, 0.025, 0.03, 0.85), a))
	var posture_color := Color(1.0, 0.95, 0.72) if _boss_broken else Color(0.98, 0.70, 0.20)
	var half := 0.5 * _boss_stagger
	_fill(posture, 4.0, 0.5 - half, 0.5 + half, posture_color, posture_color, a * (0.6 + 0.4 * pulse if _boss_broken else 1.0))
	for i in range(2):
		var lit := i == 0 or _boss_enraged
		_diamond(Vector2(centre + 150.0 + float(i) * 15.0, 75.5), 5.0, _fade(ember if lit else Color(0.08, 0.05, 0.05), a), _fade(GOLD, a * 0.85))
	if _boss_broken or _boss_enraged:
		var status := "POSTURE BRISÉE" if _boss_broken else "ENRAGÉ"
		var status_color := Color(1.0, 0.94, 0.70) if _boss_broken else Color(1.0, 0.42, 0.16)
		_text(_label_font, Vector2(centre - 300.0, 80.0), status, HORIZONTAL_ALIGNMENT_RIGHT, 158.0, 11, _fade(status_color, a * (0.65 + 0.35 * pulse)))

# --- Player vitals ----------------------------------------------------------

func _draw_vitals() -> void:
	var panel := Rect2(VITALS_RECT.position + Vector2(0.0, size.y), VITALS_RECT.size)
	var glass := StyleBoxFlat.new()
	glass.bg_color = Color(0.035, 0.04, 0.055, 0.70)
	glass.set_corner_radius_all(10)
	glass.set_border_width_all(1)
	glass.border_color = Color(0.85, 0.62, 0.28, 0.42)
	glass.shadow_color = Color(0.0, 0.0, 0.0, 0.30)
	glass.shadow_size = 5
	draw_style_box(glass, panel)

	var x := panel.position.x + 14.0
	var width := panel.size.x - 28.0
	var hp_bar := Rect2(x, panel.position.y + 23.0, width, 14.0)
	var st_bar := Rect2(x, panel.position.y + 57.0, width, 8.0)

	_text(_label_font, Vector2(x, panel.position.y + 17.0), "VIE", HORIZONTAL_ALIGNMENT_LEFT, -1, 11, PALE)
	_text(_label_font, Vector2(x, panel.position.y + 17.0), _hp_text, HORIZONTAL_ALIGNMENT_RIGHT, width, 11, _fade(PALE, 0.85))
	var low := 1.0 - smoothstep(0.25, 0.55, hp_gauge.value)
	var hp_left := Color(0.02, 0.42, 0.24).lerp(Color(0.45, 0.02, 0.04), low)
	var hp_right := Color(0.24, 0.92, 0.52).lerp(Color(0.98, 0.18, 0.14), low)
	_draw_player_gauge(hp_bar, hp_gauge, hp_left, hp_right, 6.0)

	var tired := clampf(maxf(_stamina_warning, 0.6 if _exhausted else 0.0), 0.0, 1.0)
	var caption := "ENDURANCE" if not _exhausted else "ÉPUISÉ"
	_text(_label_font, Vector2(x, panel.position.y + 52.0), caption, HORIZONTAL_ALIGNMENT_LEFT, -1, 10, _fade(PALE.lerp(Color(1.0, 0.55, 0.2), tired), 0.85))
	var spent := 1.0 - smoothstep(0.15, 0.45, stamina_gauge.value)
	var st_left := Color(0.03, 0.34, 0.52).lerp(Color(0.55, 0.26, 0.02), spent)
	var st_right := Color(0.32, 0.88, 1.0).lerp(Color(1.0, 0.66, 0.16), spent)
	_draw_player_gauge(st_bar, stamina_gauge, st_left, st_right, 4.0)

func _draw_player_gauge(bar: Rect2, gauge: Gauge, left: Color, right: Color, tip: float) -> void:
	draw_colored_polygon(_blade(bar.grow(2.0), tip + 1.0), Color(0.01, 0.012, 0.016, 0.9))
	_fill(bar, tip, 0.0, gauge.trail, Color(1.0, 0.80, 0.45), Color(1.0, 0.95, 0.80), 0.9)
	_fill(bar, tip, 0.0, gauge.value, left.lerp(Color.WHITE, gauge.flash * 0.3), right.lerp(Color.WHITE, gauge.flash * 0.3), 1.0)
	_outline(_blade(bar.grow(2.0), tip + 1.0), Color(0.85, 0.62, 0.28, 0.55), 1.0)

func _draw_banner() -> void:
	var alpha := smoothstep(0.0, 0.25, _banner_age) * (1.0 - smoothstep(_banner_life - 0.6, _banner_life, _banner_age))
	var y := size.y * 0.40
	var centre := size.x * 0.5
	var dark := Color(0.0, 0.0, 0.0, 0.62 * alpha)
	var none := Color(0.0, 0.0, 0.0, 0.0)
	_strip(centre - 470.0, centre, y - 40.0, y - 40.0, y + 22.0, y + 22.0, none, dark, none, dark)
	_strip(centre, centre + 470.0, y - 40.0, y - 40.0, y + 22.0, y + 22.0, dark, none, dark, none)
	for edge: float in [y - 40.0, y + 22.0]:
		var line := _fade(GOLD, alpha * 0.8)
		var line_none := _fade(GOLD, 0.0)
		draw_polyline_colors(PackedVector2Array([Vector2(centre - 400.0, edge), Vector2(centre, edge), Vector2(centre + 400.0, edge)]), PackedColorArray([line_none, line, line_none]), 1.5)
	_text(_title_font, Vector2(0.0, y + 4.0), _banner, HORIZONTAL_ALIGNMENT_CENTER, size.x, 32, _fade(_banner_color, alpha))
