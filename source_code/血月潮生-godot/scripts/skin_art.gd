extends RefCounted
## 皮肤外观：游戏内玩家与大厅预览共用同一份写实贴图，保证预览与实际表现完全一致。

# 写实皮肤素材（512×512 RGBA）：经典核心 / 橘猫 / 巧克力小狗 / 兔子 / 狐狸 / 仓鼠。
const SKIN_TEXTURES := {
	"classic": preload("res://assets/icons/skins/classic.png"),
	"cat": preload("res://assets/icons/skins/cat.png"),
	"dog": preload("res://assets/icons/skins/dog.png"),
	"rabbit": preload("res://assets/icons/skins/rabbit.png"),
	"fox": preload("res://assets/icons/skins/fox.png"),
	"hamster": preload("res://assets/icons/skins/hamster.png"),
}
# 各皮肤的贴图染色：深色毛发在暗场景里补亮度，白毛皮肤略微压亮避免糊成一团。
const SKIN_TINT := {
	"classic": Color(1.0, 1.0, 1.0),
	"cat": Color(1.18, 1.15, 1.12),
	"dog": Color(1.18, 1.15, 1.12),
	"rabbit": Color(0.95, 0.96, 1.0),
	"fox": Color(1.06, 1.03, 1.0),
	"hamster": Color(1.08, 1.05, 1.0),
}
# 贴图本体约占画面 85%，46 倍缩放下主体直径≈39px，略大于旧模型便于战斗辨识。
const SPRITE_SPAN := 46.0


# 光晕：两圈固定底光，pulse 只在预览里做呼吸效果，游戏内保持 0。
static func draw_aura(canvas: CanvasItem, center: Vector2, scale: float, alpha: float, pulse := 0.0) -> void:
	canvas.draw_circle(center, 24.0 * scale * (1.0 + pulse), Color(0.37, 0.89, 1.0, 0.08 * alpha))
	canvas.draw_circle(center, 16.0 * scale, Color(0.37, 0.89, 1.0, 0.12 * alpha))


# 轮廓光：放大一圈的冷色剪影垫在本体后面，让角色在暗场景里从地面“浮”起来。
static func draw_rim(canvas: CanvasItem, skin_id: String, center: Vector2, scale: float, alpha: float) -> void:
	var tex: Texture2D = SKIN_TEXTURES.get(skin_id)
	if tex == null:
		return
	var span := SPRITE_SPAN * scale * 1.12
	canvas.draw_texture_rect(tex, Rect2(center - Vector2(span, span) * 0.5, Vector2(span, span)), false,
		Color(0.55, 0.92, 1.0, 0.26 * alpha))


# 球体本身：优先绘制写实贴图；缺图时回落到旧的矢量绘制。
static func draw_ball(canvas: CanvasItem, skin_id: String, center: Vector2, scale: float, alpha: float, aim: float) -> void:
	var tex: Texture2D = SKIN_TEXTURES.get(skin_id)
	if tex != null:
		var span := SPRITE_SPAN * scale
		var base: Color = SKIN_TINT.get(skin_id, Color(1, 1, 1))
		var tint := Color(base.r, base.g, base.b, alpha)
		canvas.draw_texture_rect(tex, Rect2(center - Vector2(span, span) * 0.5, Vector2(span, span)), false, tint)
		if skin_id == "classic":
			# 核心皮肤保留朝向指示：前端一颗高亮能量点。
			var dir := Vector2(cos(aim), sin(aim))
			canvas.draw_circle(center + dir * 15.0 * scale, 2.2 * scale, Color(0.62, 0.97, 1.0, alpha * 0.9))
		return
	canvas.draw_set_transform(center, 0.0, Vector2(scale, scale))
	match skin_id:
		"cat":
			_draw_cat(canvas, alpha)
		"dog":
			_draw_dog(canvas, alpha)
		_:
			_draw_classic(canvas, alpha, aim)
	canvas.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


static func _draw_classic(canvas: CanvasItem, alpha: float, aim: float) -> void:
	var dir := Vector2(cos(aim), sin(aim))
	var tip := dir * 20.0
	var l := Vector2(cos(aim + 2.5), sin(aim + 2.5)) * 13.0
	var r := Vector2(cos(aim - 2.5), sin(aim - 2.5)) * 13.0
	var pts := PackedVector2Array([tip, l, dir * -4.0, r])
	canvas.draw_colored_polygon(pts, Color(0.92, 0.97, 1.0, alpha))
	canvas.draw_circle(Vector2.ZERO, 6.0, Color(0.35, 0.9, 1.0, alpha))


static func _draw_cat(canvas: CanvasItem, alpha: float) -> void:
	var fur := Color(0.95, 0.66, 0.30, alpha)
	var cream := Color(1.0, 0.88, 0.68, alpha)
	var dark := Color(0.20, 0.12, 0.10, alpha)
	var pink := Color(1.0, 0.48, 0.56, alpha)
	canvas.draw_colored_polygon(PackedVector2Array([Vector2(-14, -7), Vector2(-11, -22), Vector2(-2, -13)]), fur)
	canvas.draw_colored_polygon(PackedVector2Array([Vector2(14, -7), Vector2(11, -22), Vector2(2, -13)]), fur)
	canvas.draw_circle(Vector2.ZERO, 16.0, fur)
	canvas.draw_colored_polygon(PackedVector2Array([Vector2(-11, -11), Vector2(-10, -18), Vector2(-5, -13)]), pink)
	canvas.draw_colored_polygon(PackedVector2Array([Vector2(11, -11), Vector2(10, -18), Vector2(5, -13)]), pink)
	canvas.draw_circle(Vector2(-3, 5), 4.5, cream)
	canvas.draw_circle(Vector2(3, 5), 4.5, cream)
	canvas.draw_circle(Vector2(-6, -3), 1.8, dark)
	canvas.draw_circle(Vector2(6, -3), 1.8, dark)
	canvas.draw_circle(Vector2(0, 2), 1.7, dark)
	for side in [-1.0, 1.0]:
		canvas.draw_line(Vector2(side * 5, 5), Vector2(side * 18, 3), dark, 1.0, true)
		canvas.draw_line(Vector2(side * 5, 7), Vector2(side * 17, 9), dark, 1.0, true)


static func _draw_dog(canvas: CanvasItem, alpha: float) -> void:
	var fur := Color(0.72, 0.48, 0.28, alpha)
	var ear := Color(0.34, 0.20, 0.13, alpha)
	var cream := Color(0.96, 0.82, 0.61, alpha)
	var dark := Color(0.12, 0.09, 0.08, alpha)
	canvas.draw_circle(Vector2(-13, -5), 7.0, ear)
	canvas.draw_circle(Vector2(13, -5), 7.0, ear)
	canvas.draw_circle(Vector2.ZERO, 16.0, fur)
	canvas.draw_circle(Vector2(0, 5), 8.0, cream)
	canvas.draw_circle(Vector2(-6, -4), 1.9, dark)
	canvas.draw_circle(Vector2(6, -4), 1.9, dark)
	canvas.draw_circle(Vector2(0, 2), 2.5, dark)
	canvas.draw_arc(Vector2(0, 5), 4.0, 0.2, PI - 0.2, 12, dark, 1.2, true)
	canvas.draw_circle(Vector2(0, 10), 2.6, Color(1.0, 0.42, 0.50, alpha))
