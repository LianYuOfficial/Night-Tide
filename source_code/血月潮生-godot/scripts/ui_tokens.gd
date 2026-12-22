extends RefCounted
## 视觉令牌：颜色 / 圆角 / 阴影 / 字体 / 动效时长。
## UI 与局内绘制共用同一份数值，避免各处硬编码导致风格漂移。

# ---------------------------- 颜色 ----------------------------
# 语义色：血红=主/危险，青=功能，金=奖励，绿=成长，紫=特殊。
const BLOOD := Color("ff2f52")
const CYAN := Color("5fe3ff")
const GOLD := Color("ffc94d")
const GREEN := Color("7dff8a")
const VIOLET := Color("a06bff")
const TEXT := Color("e9ecff")
# 辅助文字：alpha 从 0.62 提到 0.72，保证 11-12px 在深底上仍然可读。
const DIM := Color(0.72, 0.75, 0.85, 0.72)
const HINT := Color(0.72, 0.75, 0.85, 0.55)
# 描边三档：常态 / 强调 / 悬停。
const LINE := Color(1, 1, 1, 0.10)
const LINE_SOFT := Color(1, 1, 1, 0.06)
const LINE_STRONG := Color(1, 1, 1, 0.18)

# 底色阶：L0 最暗（加载/战场底），L1 面板，L2 卡片。
const BG_L0 := Color(0.016, 0.020, 0.043, 1.0)
const BG_L1 := Color(0.055, 0.062, 0.110, 0.97)
const BG_L2 := Color(1, 1, 1, 0.045)

# ---------------------------- 圆角 ----------------------------
# 只保留四档：chip 8 / 按钮 12 / 卡片 16 / 面板 20。
const RADIUS_CHIP := 8
const RADIUS_BUTTON := 12
const RADIUS_CARD := 16
const RADIUS_PANEL := 20
const RADIUS_STEPS := [8, 12, 16, 20]

# ---------------------------- 阴影 ----------------------------
# 只保留三档：无 / 轻浮 / 深浮。
const SHADOW_NONE := 0
const SHADOW_SOFT := 6
const SHADOW_DEEP := 14

# ---------------------------- 字体 ----------------------------
const FONT_NAMES := [
	"Microsoft YaHei", "Malgun Gothic", "Yu Gothic UI", "Noto Sans CJK SC",
	"Noto Sans CJK KR", "Noto Sans CJK JP", "SimHei", "PingFang SC", "Arial", "sans-serif",
]
# 字号 >= 此值的标题统一走粗体，建立“越大越重”的层级直觉。
const FONT_BOLD_THRESHOLD := 20

# ---------------------------- 动效 ----------------------------
const HOVER_SCALE := 1.012
const PRESS_SCALE := 0.988


# 把任意圆角吸附到最接近的令牌档位，让历史调用点自动归一。
static func snap_radius(radius: int) -> int:
	var best: int = RADIUS_STEPS[0]
	var best_gap := absi(radius - best)
	for step in RADIUS_STEPS:
		var gap := absi(radius - int(step))
		if gap < best_gap:
			best = int(step)
			best_gap = gap
	return best


# 阴影半径同样吸附到三档，避免出现 10 / 18 之类的中间值。
static func snap_shadow(size: int) -> int:
	if size <= 0:
		return SHADOW_NONE
	return SHADOW_SOFT if size < (SHADOW_SOFT + SHADOW_DEEP) / 2 else SHADOW_DEEP
