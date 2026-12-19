extends Control
## 结算弹窗装饰：胜利为金冠，失败为带裂痕的灰银残月。

var target: Control
var victory := true
var age := 0.0


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	clip_contents = false


func set_result(is_victory: bool) -> void:
	victory = is_victory
	age = 0.0
	queue_redraw()


func _process(delta: float) -> void:
	if not is_visible_in_tree():
		return
	age += delta
	queue_redraw()


func _draw() -> void:
	if target == null or target.size.x <= 0.0 or target.size.y <= 0.0:
		return
	var local_transform := get_global_transform_with_canvas().affine_inverse() * target.get_global_transform_with_canvas()
	var rect := Rect2(local_transform * Vector2.ZERO, target.size * local_transform.get_scale())
	var accent := Color("f2c65d") if victory else Color("929eae")
	var bright := Color("fff0b0") if victory else Color("d1d8e1")
	var pulse := 0.90 + 0.10 * sin(age * 1.8)

	# 多层细描边和极弱外辉，避免粗重发光盖住结算内容。
	for i in range(3):
		_rounded_border(rect.grow(5.0 + float(i) * 4.0), 23.0 + float(i) * 4.0,
			Color(accent, (0.045 - float(i) * 0.010) * pulse), 4.0 - float(i), 76.0 + float(i) * 8.0)
	_rounded_border(rect, 20.0, Color(accent, 0.78 * pulse), 1.6, 72.0)
	_rounded_border(rect.grow(-6.0), 15.0, Color(accent, 0.20), 1.0, 54.0)
	_draw_corners(rect, accent, bright)
	_draw_side_details(rect, accent)
	_draw_motes(rect, accent, bright)

	var emblem_center := Vector2(rect.get_center().x, rect.position.y - 1.0)
	if victory:
		_draw_crown(emblem_center, accent, bright)
	else:
		_draw_broken_moon(emblem_center, accent, bright)


func _rounded_border(rect: Rect2, radius: float, color: Color, width: float, top_gap := 0.0) -> void:
	var left := rect.position.x
	var top := rect.position.y
	var right := rect.end.x
	var bottom := rect.end.y
	var r := minf(radius, minf(rect.size.x, rect.size.y) * 0.5)
	draw_line(Vector2(left, top + r), Vector2(left, bottom - r), color, width, true)
	draw_line(Vector2(right, top + r), Vector2(right, bottom - r), color, width, true)
	draw_line(Vector2(left + r, bottom), Vector2(right - r, bottom), color, width, true)
	if top_gap <= 0.0:
		draw_line(Vector2(left + r, top), Vector2(right - r, top), color, width, true)
	else:
		var center := rect.get_center().x
		var gap_half := top_gap * 0.5
		draw_line(Vector2(left + r, top), Vector2(maxf(left + r, center - gap_half), top), color, width, true)
		draw_line(Vector2(minf(right - r, center + gap_half), top), Vector2(right - r, top), color, width, true)
	draw_arc(Vector2(left + r, top + r), r, PI, PI * 1.5, 18, color, width, true)
	draw_arc(Vector2(right - r, top + r), r, PI * 1.5, TAU, 18, color, width, true)
	draw_arc(Vector2(right - r, bottom - r), r, 0.0, PI * 0.5, 18, color, width, true)
	draw_arc(Vector2(left + r, bottom - r), r, PI * 0.5, PI, 18, color, width, true)


func _draw_corners(rect: Rect2, accent: Color, bright: Color) -> void:
	var left := rect.position.x
	var top := rect.position.y
	var right := rect.end.x
	var bottom := rect.end.y
	var line_color := Color(bright, 0.68)
	var faint := Color(accent, 0.34)
	for corner in range(4):
		var sx := 1.0 if corner == 0 or corner == 3 else -1.0
		var sy := 1.0 if corner < 2 else -1.0
		var x := left + 15.0 if sx > 0.0 else right - 15.0
		var y := top + 15.0 if sy > 0.0 else bottom - 15.0
		var p := Vector2(x, y)
		draw_line(p, p + Vector2(sx * 27.0, 0.0), line_color, 1.2, true)
		draw_line(p, p + Vector2(0.0, sy * 22.0), line_color, 1.2, true)
		draw_line(p + Vector2(sx * 6.0, sy * 6.0), p + Vector2(sx * 19.0, sy * 6.0), faint, 1.0, true)
		draw_line(p + Vector2(sx * 6.0, sy * 6.0), p + Vector2(sx * 6.0, sy * 15.0), faint, 1.0, true)
		_diamond(p, 2.4, Color(bright, 0.88))


func _draw_side_details(rect: Rect2, accent: Color) -> void:
	var center := rect.get_center()
	var bottom := rect.end.y
	var col := Color(accent, 0.58)
	draw_line(Vector2(center.x - 45.0, bottom), Vector2(center.x - 9.0, bottom), col, 1.0, true)
	draw_line(Vector2(center.x + 9.0, bottom), Vector2(center.x + 45.0, bottom), col, 1.0, true)
	_diamond(Vector2(center.x, bottom), 3.0, Color(accent, 0.88))
	for side in [-1.0, 1.0]:
		var p := Vector2(center.x + side * rect.size.x * 0.5, center.y)
		_diamond(p, 2.4, Color(accent, 0.60))
		draw_line(p + Vector2(0.0, -18.0), p + Vector2(0.0, -7.0), Color(accent, 0.30), 1.0, true)
		draw_line(p + Vector2(0.0, 7.0), p + Vector2(0.0, 18.0), Color(accent, 0.30), 1.0, true)


func _draw_crown(center: Vector2, gold: Color, bright: Color) -> void:
	for i in range(6, 0, -1):
		draw_circle(center, 25.0 + float(i) * 3.0, Color(gold, 0.012 * float(7 - i)))
	draw_circle(center, 27.0, Color(0.035, 0.038, 0.068, 0.99))
	draw_arc(center, 27.0, 0.0, TAU, 64, Color(gold, 0.84), 1.4, true)
	draw_arc(center, 23.0, 0.0, TAU, 64, Color(bright, 0.22), 1.0, true)

	var c := center + Vector2(0.0, -2.0)
	var points := PackedVector2Array([
		c + Vector2(-19.0, 7.0), c + Vector2(-21.0, -10.0),
		c + Vector2(-10.0, -3.0), c + Vector2(0.0, -17.0),
		c + Vector2(10.0, -3.0), c + Vector2(21.0, -10.0),
		c + Vector2(19.0, 7.0),
	])
	draw_colored_polygon(points, Color("d9a93f"))
	points.append(points[0])
	draw_polyline(points, bright, 1.2, true)
	draw_line(c + Vector2(-18.0, 4.0), c + Vector2(18.0, 4.0), Color(bright, 0.50), 1.0, true)
	draw_rect(Rect2(c + Vector2(-18.0, 8.0), Vector2(36.0, 5.0)), Color("bd8730"))
	draw_line(c + Vector2(-18.0, 8.0), c + Vector2(18.0, 8.0), bright, 1.2, true)
	for x in [-21.0, 0.0, 21.0]:
		var y := -17.0 if x == 0.0 else -10.0
		draw_circle(c + Vector2(x, y), 1.8, bright)
	_diamond(c + Vector2(0.0, 3.0), 3.0, Color("e55363"))
	_sparkle(center + Vector2(-37.0, -13.0), 3.2, Color(bright, 0.74))
	_sparkle(center + Vector2(38.0, -6.0), 2.4, Color(bright, 0.56))


func _draw_broken_moon(center: Vector2, silver: Color, bright: Color) -> void:
	for i in range(5, 0, -1):
		draw_circle(center, 25.0 + float(i) * 3.0, Color(silver, 0.009 * float(6 - i)))
	var dark := Color(0.032, 0.037, 0.058, 0.99)
	draw_circle(center, 27.0, dark)
	draw_arc(center, 27.0, 0.20, TAU - 0.42, 58, Color(silver, 0.74), 1.3, true)
	draw_arc(center, 23.0, 0.35, TAU - 0.65, 54, Color(bright, 0.17), 1.0, true)

	var c := center + Vector2(-1.0, -1.0)
	draw_circle(c, 14.0, Color("aeb8c5"))
	draw_circle(c + Vector2(6.0, -5.0), 13.5, dark)
	draw_arc(c, 14.0, PI * 0.45, PI * 1.55, 28, Color(bright, 0.72), 1.0, true)
	var crack := PackedVector2Array([
		c + Vector2(-4.0, -12.0), c + Vector2(-7.0, -5.0),
		c + Vector2(-3.0, -1.0), c + Vector2(-7.0, 5.0),
		c + Vector2(-4.0, 11.0),
	])
	draw_polyline(crack, Color("63333f"), 2.0, true)
	draw_polyline(crack, Color(0.04, 0.045, 0.07, 0.82), 0.8, true)
	_poly([center + Vector2(18.0, 13.0), center + Vector2(23.0, 17.0), center + Vector2(17.0, 20.0)], Color(silver, 0.70))
	_diamond(center + Vector2(27.0, 23.0), 1.8, Color(silver, 0.42))


func _draw_motes(rect: Rect2, accent: Color, bright: Color) -> void:
	var count := 12 if victory else 8
	for i in range(count):
		var side := -1.0 if i % 2 == 0 else 1.0
		var lane := float(i % 3)
		var x := rect.position.x - 9.0 - lane * 6.0 if side < 0.0 else rect.end.x + 9.0 + lane * 6.0
		var travel := fmod(age * (4.0 if victory else 2.5) + float(i) * 31.0, maxf(40.0, rect.size.y - 70.0))
		var y := rect.end.y - 28.0 - travel if victory else rect.position.y + 34.0 + travel
		var wave := 0.5 + 0.5 * sin(age * 1.6 + float(i) * 1.9)
		var color := Color(bright if victory else accent, (0.10 + wave * 0.28) * (1.0 if victory else 0.65))
		_diamond(Vector2(x, y), 1.0 + float(i % 2) * 0.6, color)


func _diamond(center: Vector2, radius: float, color: Color) -> void:
	_poly([center + Vector2(0.0, -radius), center + Vector2(radius, 0.0),
		center + Vector2(0.0, radius), center + Vector2(-radius, 0.0)], color)


func _sparkle(center: Vector2, radius: float, color: Color) -> void:
	draw_line(center - Vector2(radius, 0.0), center + Vector2(radius, 0.0), color, 1.0, true)
	draw_line(center - Vector2(0.0, radius), center + Vector2(0.0, radius), color, 1.0, true)
	_diamond(center, radius * 0.35, color)


func _poly(points: Array, color: Color) -> void:
	var packed := PackedVector2Array()
	for point in points:
		packed.append(point)
	draw_colored_polygon(packed, color)
