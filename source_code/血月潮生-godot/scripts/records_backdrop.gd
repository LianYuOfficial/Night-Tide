extends Control
## 作战记录页背景：极缓慢漂移的血月光晕，低对比度，不干扰正文阅读。

var _time := 0.0
var _redraw_acc := 0.0


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	resized.connect(queue_redraw)
	var parent := get_parent() as Control
	if parent != null:
		parent.resized.connect(_fit)
	_fit()


# 面板创建时可能还没有尺寸，这里显式铺满，避免背景只画在零面积区域。
func _fit() -> void:
	var parent := get_parent() as Control
	if parent == null:
		return
	position = Vector2.ZERO
	size = parent.size
	queue_redraw()


func _process(delta: float) -> void:
	if not is_visible_in_tree():
		return
	_time += delta
	_redraw_acc += delta
	# 背景动效只需 20 Hz，避免菜单界面满帧刷新。
	if _redraw_acc < 0.05:
		return
	_redraw_acc = 0.0
	queue_redraw()


func _draw() -> void:
	# 底色交给页面背景图，这里只叠加缓慢漂移的光晕。
	var radius := minf(size.x, size.y)
	_blob(Vector2(size.x * (0.22 + 0.05 * sin(_time * 0.19)), size.y * (0.26 + 0.06 * cos(_time * 0.15))),
		radius * 0.62, Color(0.55, 0.07, 0.18, 0.05))
	_blob(Vector2(size.x * (0.80 + 0.06 * cos(_time * 0.16)), size.y * (0.74 + 0.05 * sin(_time * 0.21))),
		radius * 0.55, Color(0.10, 0.24, 0.48, 0.045))
	_blob(Vector2(size.x * (0.52 + 0.08 * sin(_time * 0.11)), size.y * (1.02 + 0.03 * cos(_time * 0.13))),
		radius * 0.45, Color(0.32, 0.10, 0.42, 0.04))


func _blob(center: Vector2, radius: float, color: Color) -> void:
	var steps := 10
	for step in steps:
		var ratio := 1.0 - float(step) / float(steps) * 0.58
		var weight := 0.10 + 0.40 * (float(step) / float(steps))
		draw_circle(center, radius * ratio, Color(color.r, color.g, color.b, color.a * weight))
