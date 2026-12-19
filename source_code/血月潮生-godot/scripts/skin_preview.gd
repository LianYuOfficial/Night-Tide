extends Control
## 大厅皮肤预览：直接复用 SkinArt 绘制，所以展示效果与游戏内完全一致。

const SkinArt := preload("res://scripts/skin_art.gd")

var skin_id := "classic"
var _time := 0.0
var _pop := 0.0
var _redraw_acc := 0.0
var _style: StyleBoxFlat


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	clip_contents = true
	custom_minimum_size = Vector2(186, 152)
	_style = StyleBoxFlat.new()
	_style.bg_color = Color(0.05, 0.062, 0.115, 0.85)
	_style.set_corner_radius_all(14)
	_style.border_color = Color(0.37, 0.89, 1.0, 0.16)
	_style.set_border_width_all(1)
	resized.connect(queue_redraw)


func set_skin(id: String) -> void:
	if skin_id == id:
		return
	skin_id = id
	_pop = 1.0
	queue_redraw()


func _process(delta: float) -> void:
	if not is_visible_in_tree():
		return
	_time += delta
	_pop = maxf(0.0, _pop - delta * 3.0)
	_redraw_acc += delta
	# 呼吸动画按 30 Hz 重绘即可，避免菜单界面满帧刷新。
	if _redraw_acc < 0.033:
		return
	_redraw_acc = 0.0
	queue_redraw()


# 预览球体的绘制倍率：按控件短边自适应，让写实贴图占满预览区主要高度。
func ball_scale() -> float:
	return clampf(minf(size.x, size.y) * 0.70 / SkinArt.SPRITE_SPAN, 1.2, 4.6)


func _draw() -> void:
	if _style != null:
		draw_style_box(_style, Rect2(Vector2.ZERO, size))
	var center := Vector2(size.x * 0.5, size.y * 0.56)
	var breath := 0.5 + 0.5 * sin(_time * 1.8)
	var radius := minf(size.x, size.y) * 0.36
	var scale := ball_scale() * (1.0 + _pop * 0.07)
	draw_circle(center + Vector2(0, radius * 0.66), radius * 0.60, Color(0, 0, 0, 0.25))
	draw_circle(center, radius * 1.30, Color(0.37, 0.89, 1.0, 0.035 + 0.02 * breath))
	SkinArt.draw_aura(self, center, scale, 1.0, breath * 0.05)
	SkinArt.draw_ball(self, skin_id, center, scale, 1.0, 0.0)
