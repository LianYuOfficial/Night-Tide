extends Control
## 屏幕空间背景：星空 / 暗角 / 受击红晕。全部程序化绘制。

var _game: Node = null
var _stars: Array = []
var _active := false
var _t := 0.0


func bind(g: Node) -> void:
	_game = g


func set_active(v: bool) -> void:
	_active = v


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_preset(Control.PRESET_FULL_RECT)
	offset_left = 0
	offset_top = 0
	offset_right = 0
	offset_bottom = 0
	for i in 190:
		_stars.append({
			"x": randf(), "y": randf(),
			"d": randf_range(0.15, 1.0),
			"r": randf_range(0.6, 1.9),
			"s": randf_range(0.6, 2.4),
		})


func _process(delta: float) -> void:
	_t += delta
	queue_redraw()


func _draw() -> void:
	var sz := size
	if sz.x < 1.0 or sz.y < 1.0:
		sz = get_viewport_rect().size
	draw_rect(Rect2(Vector2.ZERO, sz), Color(0.016, 0.020, 0.043))

	# 星云
	draw_circle(Vector2(sz.x * 0.22, sz.y * 0.75), sz.y * 0.55, Color(0.32, 0.10, 0.42, 0.05))
	draw_circle(Vector2(sz.x * 0.85, sz.y * 0.35), sz.y * 0.6, Color(0.55, 0.08, 0.20, 0.05))

	var cam := Vector2.ZERO
	if _game != null:
		var c = _game.get("cam")
		if typeof(c) == TYPE_VECTOR2:
			cam = c

	# 星空（轻微视差）
	for st in _stars:
		var px: float = fposmod(float(st.x) * sz.x + cam.x * 0.035 * float(st.d), sz.x)
		var py: float = fposmod(float(st.y) * sz.y + cam.y * 0.035 * float(st.d), sz.y)
		var tw: float = 0.45 + 0.55 * absf(sin(_t * float(st.s) + float(st.x) * 12.0))
		draw_circle(Vector2(px, py), float(st.r), Color(0.85, 0.90, 1.0, 0.55 * tw * float(st.d)))

	# 暗角
	var layers := 14
	for i in layers:
		var k := float(i) / float(layers)
		var a := 0.045 * (1.0 - k)
		var inset := k * minf(sz.x, sz.y) * 0.30
		draw_rect(Rect2(0, 0, sz.x, inset), Color(0, 0, 0, a))
		draw_rect(Rect2(0, sz.y - inset, sz.x, inset), Color(0, 0, 0, a))
		draw_rect(Rect2(0, 0, inset, sz.y), Color(0, 0, 0, a))
		draw_rect(Rect2(sz.x - inset, 0, inset, sz.y), Color(0, 0, 0, a))

	if _game == null:
		return
	var p = _game.get("player")
	if typeof(p) == TYPE_DICTIONARY and p.has("hurt_t"):
		var ht := float(p.hurt_t)
		if ht > 0.0:
			var a2: float = clampf(ht / 0.42, 0.0, 1.0) * 0.55
			var band := minf(sz.x, sz.y) * 0.22
			for i in 11:
				var kk := float(i) / 11.0
				var aa := a2 * (1.0 - kk) / 11.0 * 4.0
				var ins := kk * band
				draw_rect(Rect2(0, 0, sz.x, ins), Color(1.0, 0.05, 0.20, aa))
				draw_rect(Rect2(0, sz.y - ins, sz.x, ins), Color(1.0, 0.05, 0.20, aa))
				draw_rect(Rect2(0, 0, ins, sz.y), Color(1.0, 0.05, 0.20, aa))
				draw_rect(Rect2(sz.x - ins, 0, ins, sz.y), Color(1.0, 0.05, 0.20, aa))
	var fl := float(_game.get("flash"))
	if fl > 0.0:
		# 闪白上限收到 0.45：只交代“炸了”，不整屏糊掉信息。
		draw_rect(Rect2(Vector2.ZERO, sz), Color(1, 1, 1, clampf(fl * 1.8, 0.0, 0.45)))
