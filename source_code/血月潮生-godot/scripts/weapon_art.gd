extends RefCounted
## 玩家技能/攻击的对局内表现：统一复用图鉴技能图（透明 PNG）作为基础表现框架。
## 专属特效（雷击、爆环、觉醒环）仍在 game.gd 里单独绘制并与图鉴图标叠加。

const ICONS := {
	# 武器
	"blade": preload("res://assets/icons/skills/blade.png"),
	"spark": preload("res://assets/icons/skills/spark.png"),
	"thunder": preload("res://assets/icons/skills/thunder.png"),
	"boomerang": preload("res://assets/icons/skills/boomerang.png"),
	"orbit": preload("res://assets/icons/skills/orbit.png"),
	"missile": preload("res://assets/icons/skills/missile.png"),
	# 被动（无实体表现，供图鉴/校验复用）
	"might": preload("res://assets/icons/skills/might.png"),
	"haste": preload("res://assets/icons/skills/haste.png"),
	"reach": preload("res://assets/icons/skills/reach.png"),
	"boots": preload("res://assets/icons/skills/boots.png"),
	"vital": preload("res://assets/icons/skills/vital.png"),
	"armor": preload("res://assets/icons/skills/armor.png"),
	"magnet": preload("res://assets/icons/skills/magnet.png"),
	"crit": preload("res://assets/icons/skills/crit.png"),
	"critdmg": preload("res://assets/icons/skills/critdmg.png"),
	"regen": preload("res://assets/icons/skills/regen.png"),
	"luck": preload("res://assets/icons/skills/luck.png"),
}


static func has(id: String) -> bool:
	return ICONS.has(id)


static func icon(id: String) -> Texture2D:
	return ICONS.get(id)


# 以 pos 为中心绘制技能图；rot 弧度、size 边长、alpha 透明度。
static func draw(canvas: CanvasItem, id: String, pos: Vector2, size: float, rot := 0.0, alpha := 1.0, tint := Color(1.25, 1.25, 1.25)) -> bool:
	var tex: Texture2D = ICONS.get(id)
	if tex == null:
		return false
	canvas.draw_set_transform(pos, rot, Vector2.ONE)
	canvas.draw_texture_rect(tex, Rect2(Vector2(-size, -size) * 0.5, Vector2(size, size)), false,
		Color(tint.r, tint.g, tint.b, alpha))
	canvas.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	return true
