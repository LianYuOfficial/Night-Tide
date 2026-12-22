extends Control
## 成就徽章：按类别绘制几何徽记，按阶段使用青铜→血钻配色。

const TIER := [
	Color("c98b4b"), Color("aebdd0"), Color("e8b64c"), Color("6fe0cf"), Color("ff5470"),
]

var kind := "kills"
var rank := 1
var mode := 0  # 0 未解锁 / 1 进行中 / 2 已完成


func setup(kind_id: String, rank_index: int, state_value: int) -> void:
	kind = kind_id
	rank = clampi(rank_index, 1, 5)
	mode = state_value
	queue_redraw()


func _draw() -> void:
	var c := size * 0.5
	var r := minf(size.x, size.y) * 0.40
	var base: Color = TIER[rank - 1]
	var col := base
	if mode == 0:
		col = Color(0.42, 0.45, 0.52)
	elif mode == 1:
		col = base.lerp(Color.WHITE, 0.14)
	elif mode == 2:
		col = base.lerp(Color("5fd39a"), 0.45)
	for i in range(5, 0, -1):
		draw_circle(c, r + float(i) * 2.2, Color(col.r, col.g, col.b, 0.032 * float(6 - i)))
	draw_circle(c, r + 3.0, Color(0.04, 0.05, 0.09, 0.96))
	draw_circle(c, r, Color(0.11, 0.13, 0.20, 0.98))
	draw_arc(c, r, 0.0, TAU, 56, col, 2.0, true)
	draw_arc(c, r - 5.0, 0.0, TAU, 56, Color(col.r, col.g, col.b, 0.25), 1.0, true)
	_draw_emblem(c, r * 0.56, col)
	if mode == 1:
		draw_arc(c, r + 5.5, -PI / 2.0, -PI / 2.0 + TAU * 0.72, 40,
			Color(col.r, col.g, col.b, 0.8), 2.0, true)
	elif mode == 2:
		var badge_center := c + Vector2(r * 0.72, r * 0.72)
		var badge_radius := r * 0.34
		draw_circle(badge_center, badge_radius, Color(0.08, 0.28, 0.20))
		draw_arc(badge_center, badge_radius, 0.0, TAU, 24, Color(0.55, 1.0, 0.75, 0.9), 1.4, true)
		var check := PackedVector2Array([
			badge_center + Vector2(-badge_radius * 0.46, 0.0),
			badge_center + Vector2(-badge_radius * 0.10, badge_radius * 0.36),
			badge_center + Vector2(badge_radius * 0.52, -badge_radius * 0.40),
		])
		draw_polyline(check, Color(0.72, 1.0, 0.82, 0.98), 2.2, true)


func _poly(points: Array, color: Color) -> void:
	var packed := PackedVector2Array()
	for p in points:
		packed.append(p)
	draw_colored_polygon(packed, color)


func _draw_emblem(c: Vector2, s: float, col: Color) -> void:
	var bright := col.lerp(Color.WHITE, 0.35)
	var dark := Color(0.05, 0.06, 0.10, 0.9)
	match kind:
		"kills":
			_poly([c + Vector2(-s * 0.14, s * 0.62), c + Vector2(s * 0.12, s * 0.86),
				c + Vector2(s * 0.62, -s * 0.38), c + Vector2(s * 0.34, -s * 0.66)], bright)
			draw_line(c + Vector2(-s * 0.42, s * 0.18), c + Vector2(s * 0.12, s * 0.30), col, 3.0)
			draw_circle(c + Vector2(s * 0.02, s * 0.34), s * 0.10, col)
		"survive":
			draw_circle(c + Vector2(-s * 0.28, -s * 0.18), s * 0.34, bright)
			draw_circle(c + Vector2(s * 0.28, -s * 0.18), s * 0.34, bright)
			_poly([c + Vector2(-s * 0.58, -s * 0.04), c + Vector2(s * 0.58, -s * 0.04),
				c + Vector2(0.0, s * 0.62)], bright)
		"level":
			_poly(_star(c, s * 0.62, s * 0.26, 5), bright)
			draw_circle(c, s * 0.14, col)
		"gold":
			draw_circle(c, s * 0.54, bright)
			draw_circle(c, s * 0.34, dark)
			_poly([c + Vector2(0, -s * 0.24), c + Vector2(s * 0.20, 0),
				c + Vector2(0, s * 0.24), c + Vector2(-s * 0.20, 0)], bright)
		"elite":
			draw_circle(c + Vector2(0, -s * 0.12), s * 0.48, bright)
			_poly([c + Vector2(-s * 0.30, s * 0.18), c + Vector2(s * 0.30, s * 0.18),
				c + Vector2(s * 0.22, s * 0.56), c + Vector2(-s * 0.22, s * 0.56)], bright)
			draw_circle(c + Vector2(-s * 0.21, -s * 0.12), s * 0.11, dark)
			draw_circle(c + Vector2(s * 0.21, -s * 0.12), s * 0.11, dark)
			for i in range(-2, 3):
				draw_line(c + Vector2(float(i) * s * 0.12, s * 0.24),
					c + Vector2(float(i) * s * 0.12, s * 0.46), dark, 1.4)
		"chest":
			draw_rect(Rect2(c + Vector2(-s * 0.55, -s * 0.42), Vector2(s * 1.10, s * 0.42)), bright)
			draw_rect(Rect2(c + Vector2(-s * 0.55, -s * 0.06), Vector2(s * 1.10, s * 0.50)), col)
			draw_rect(Rect2(c + Vector2(-s * 0.10, -s * 0.20), Vector2(s * 0.20, s * 0.30)), dark)
			draw_rect(Rect2(c + Vector2(-s * 0.06, -s * 0.04), Vector2(s * 0.12, s * 0.16)), bright)
		"goals":
			draw_arc(c, s * 0.54, 0, TAU, 40, bright, 2.4, true)
			draw_arc(c, s * 0.32, 0, TAU, 32, col, 2.0, true)
			draw_circle(c, s * 0.10, bright)
			draw_line(c + Vector2(s * 0.06, -s * 0.06), c + Vector2(s * 0.62, -s * 0.62), bright, 2.0)
		"boss":
			_poly([c + Vector2(-s * 0.58, -s * 0.44), c + Vector2(-s * 0.34, -s * 0.02),
				c + Vector2(-s * 0.06, -s * 0.52), c + Vector2(0.0, -s * 0.08),
				c + Vector2(s * 0.06, -s * 0.52), c + Vector2(s * 0.34, -s * 0.02),
				c + Vector2(s * 0.58, -s * 0.44), c + Vector2(s * 0.48, s * 0.12),
				c + Vector2(-s * 0.48, s * 0.12)], bright)
			draw_circle(c + Vector2(-s * 0.20, s * 0.30), s * 0.10, dark)
			draw_circle(c + Vector2(s * 0.20, s * 0.30), s * 0.10, dark)
			_poly([c + Vector2(-s * 0.30, s * 0.48), c + Vector2(s * 0.30, s * 0.48),
				c + Vector2(0.0, s * 0.66)], col)
		"evolve":
			var last := c + Vector2(0, -s * 0.10)
			for i in range(1, 16):
				var t := float(i)
				var radius := s * (0.05 + 0.030 * t)
				var angle := t * 0.62 - PI / 2.0
				var point := c + Vector2(cos(angle), sin(angle)) * radius
				draw_line(last, point, bright if i % 3 != 0 else col, 2.0, true)
				last = point
			draw_circle(c, s * 0.09, bright)
		"win":
			_poly([c + Vector2(-s * 0.56, s * 0.28), c + Vector2(-s * 0.56, -s * 0.36),
				c + Vector2(-s * 0.26, -s * 0.08), c + Vector2(0.0, -s * 0.52),
				c + Vector2(s * 0.26, -s * 0.08), c + Vector2(s * 0.56, -s * 0.36),
				c + Vector2(s * 0.56, s * 0.28)], bright)
			draw_rect(Rect2(c + Vector2(-s * 0.52, s * 0.34), Vector2(s * 1.04, s * 0.18)), col)
			for i in range(-1, 2):
				draw_circle(c + Vector2(float(i) * s * 0.30, s * 0.02), s * 0.05, col)
		"runs":
			# 沙漏：局数与时长类徽章。
			draw_line(c + Vector2(-s * 0.34, -s * 0.58), c + Vector2(s * 0.34, -s * 0.58), bright, 2.4, true)
			draw_line(c + Vector2(-s * 0.34, s * 0.58), c + Vector2(s * 0.34, s * 0.58), bright, 2.4, true)
			_poly([c + Vector2(-s * 0.26, -s * 0.50), c + Vector2(s * 0.26, -s * 0.50), c], col)
			_poly([c + Vector2(-s * 0.26, s * 0.50), c + Vector2(s * 0.26, s * 0.50), c], bright)
		"minutes":
			# 弯月：累计战斗时长。
			draw_circle(c, s * 0.54, bright)
			draw_circle(c + Vector2(s * 0.28, -s * 0.16), s * 0.46, dark)
			draw_arc(c, s * 0.66, PI * 0.15, PI * 0.85, 20, Color(col.r, col.g, col.b, 0.55), 1.8, true)
		"challenge":
			# 血月圆盘：挑战模式。
			draw_circle(c, s * 0.34, bright)
			draw_arc(c, s * 0.56, 0.0, TAU, 32, col, 2.2, true)
			for i in 6:
				var ra := float(i) / 6.0 * TAU
				draw_line(c + Vector2(cos(ra), sin(ra)) * s * 0.66,
					c + Vector2(cos(ra), sin(ra)) * s * 0.80, col, 1.6, true)
		"collect":
			# 三枚宝珠：收集类徽章。
			draw_circle(c + Vector2(-s * 0.36, s * 0.16), s * 0.22, bright)
			draw_circle(c + Vector2(s * 0.36, s * 0.16), s * 0.22, bright)
			draw_circle(c + Vector2(0, -s * 0.30), s * 0.24, col)
			draw_arc(c, s * 0.66, 0.0, TAU, 28, Color(col.r, col.g, col.b, 0.45), 1.2, true)
		"ach":
			# 绶带勋章：成就数量。
			draw_circle(c + Vector2(0, -s * 0.12), s * 0.42, bright)
			draw_circle(c + Vector2(0, -s * 0.12), s * 0.30, col)
			_poly([c + Vector2(-s * 0.26, s * 0.10), c + Vector2(-s * 0.10, s * 0.10), c + Vector2(-s * 0.20, s * 0.62)], dark)
			_poly([c + Vector2(s * 0.26, s * 0.10), c + Vector2(s * 0.10, s * 0.10), c + Vector2(s * 0.20, s * 0.62)], dark)
		"trophy":
			# 奖杯：难度征服类徽章。
			_poly([c + Vector2(-s * 0.40, -s * 0.46), c + Vector2(s * 0.40, -s * 0.46),
				c + Vector2(s * 0.30, s * 0.10), c + Vector2(0, s * 0.24),
				c + Vector2(-s * 0.30, s * 0.10)], bright)
			draw_rect(Rect2(c + Vector2(-s * 0.07, s * 0.24), Vector2(s * 0.14, s * 0.22)), col)
			draw_rect(Rect2(c + Vector2(-s * 0.30, s * 0.46), Vector2(s * 0.60, s * 0.14)), col)
		_:
			draw_circle(c, s * 0.40, bright)


func _star(center: Vector2, outer: float, inner: float, points: int) -> Array:
	var result: Array = []
	for i in range(points * 2):
		var angle := -PI / 2.0 + PI * float(i) / float(points)
		var radius := outer if i % 2 == 0 else inner
		result.append(center + Vector2(cos(angle), sin(angle)) * radius)
	return result
