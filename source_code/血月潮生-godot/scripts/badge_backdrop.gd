extends Control
## 徽章页背景：与局内星空同源的纯程序化绘制（血月 / 星云 / 潮汐弧 / 星屑）。
## 不引入新贴图，配色与 bg.gd 保持一致，插入在成就与徽章页底部。

const BASE := Color(0.016, 0.020, 0.043)
const BLOOD := Color(0.86, 0.16, 0.30)
const VIOLET := Color(0.42, 0.16, 0.52)

var _t := 0.0
var _acc := 0.0
var _stars: Array = []


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	resized.connect(queue_redraw)
	for i in 150:
		_stars.append({
			"x": randf(), "y": randf(),
			"r": randf_range(0.5, 1.8),
			"p": randf_range(0.4, 2.2),
		})


func _process(delta: float) -> void:
	if not is_visible_in_tree():
		return
	_t += delta
	_acc += delta
	# 菜单背景只需 20 Hz，避免满帧重绘。
	if _acc < 0.05:
		return
	_acc = 0.0
	queue_redraw()


func _draw() -> void:
	var sz := size
	if sz.x < 1.0 or sz.y < 1.0:
		sz = get_viewport_rect().size
	draw_rect(Rect2(Vector2.ZERO, sz), BASE)
	var unit := minf(sz.x, sz.y)
	# 星云：血红与幽紫各一团，低透明度只做氛围。
	_blob(Vector2(sz.x * 0.24, sz.y * 0.30), unit * 0.75, Color(BLOOD, 0.06))
	_blob(Vector2(sz.x * 0.82, sz.y * 0.72), unit * 0.70, Color(VIOLET, 0.05))
	# 血月：右上角一轮暗红月盘 + 外层辉光。
	var moon := Vector2(sz.x * 0.84, sz.y * 0.20)
	var mr := unit * 0.15
	for i in 6:
		draw_circle(moon, mr * (1.0 + float(i) * 0.13), Color(BLOOD, 0.022))
	draw_circle(moon, mr, Color(0.90, 0.26, 0.36, 0.15))
	draw_circle(moon - Vector2(mr * 0.22, mr * 0.16), mr * 0.74, Color(1.0, 0.44, 0.52, 0.10))
	# 潮汐弧：从画面底部向上扩散的三道弧线，呼应“潮生”。
	for i in 4:
		var radius := unit * (0.55 + float(i) * 0.17)
		draw_arc(Vector2(sz.x * 0.5, sz.y * 1.18), radius, PI * 1.12, PI * 1.88, 64,
			Color(0.35, 0.75, 1.0, 0.035), 1.5, true)
	# 星屑
	for star in _stars:
		var tw: float = 0.35 + 0.65 * absf(sin(_t * float(star.p) + float(star.x) * 9.0))
		draw_circle(Vector2(float(star.x) * sz.x, float(star.y) * sz.y), float(star.r),
			Color(0.85, 0.90, 1.0, 0.42 * tw))


func _blob(center: Vector2, radius: float, color: Color) -> void:
	var steps := 10
	for step in steps:
		var ratio := 1.0 - float(step) / float(steps) * 0.58
		var weight := 0.10 + 0.40 * (float(step) / float(steps))
		draw_circle(center, radius * ratio, Color(color.r, color.g, color.b, color.a * weight))
