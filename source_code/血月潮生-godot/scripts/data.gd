extends Node
## 数据表：角色 / 商店强化 / 被动 / 敌人 / 武器（数值照搬网页版《血月潮生》）

var CHARACTERS := {
	"shadow": {
		"name": "影刃", "weapon": "blade", "hp": 112.0, "speed": 214.0, "cost": 0,
		"lines": ["起手 · 影刃", "冷却 -10%"],
		"cd_mul": 0.9, "area_mul": 1.0, "spd_mul": 1.0,
	},
	"witch": {
		"name": "灰烬术士", "weapon": "spark", "hp": 98.0, "speed": 200.0, "cost": 200,
		"lines": ["起手 · 火花", "范围 +15%"],
		"cd_mul": 1.0, "area_mul": 1.15, "spd_mul": 1.0,
	},
	"ranger": {
		"name": "游侠", "weapon": "boomerang", "hp": 102.0, "speed": 234.0, "cost": 200,
		"lines": ["起手 · 回旋刃", "移速 +8%"],
		"cd_mul": 1.0, "area_mul": 1.0, "spd_mul": 1.08,
	},
}

var META := [
	{"id": "dmg", "name": "残暴", "desc": "伤害 +6%", "base": 60, "step": 45, "max": 8},
	{"id": "hp", "name": "坚韧", "desc": "生命上限 +12", "base": 55, "step": 40, "max": 8},
	{"id": "spd", "name": "疾行", "desc": "移速 +3%", "base": 50, "step": 35, "max": 6},
	{"id": "cd", "name": "冷血", "desc": "冷却 -3%", "base": 70, "step": 55, "max": 6},
	{"id": "mag", "name": "磁吸", "desc": "拾取范围 +15%", "base": 45, "step": 30, "max": 6},
	{"id": "luck", "name": "命运", "desc": "幸运 +1", "base": 90, "step": 70, "max": 5},
	{"id": "rev", "name": "回魂", "desc": "阵亡时满血复活一次", "base": 400, "step": 400, "max": 1},
	# 后期金币沉淀条目：按 growth 指数涨价，把富余金币持续换成实打实的强度。
	{"id": "xp", "name": "饱学", "desc": "经验获取 +5%", "base": 200, "growth": 1.7, "max": 10},
	{"id": "critm", "name": "锐意", "desc": "暴击率 +2%", "base": 180, "growth": 1.7, "max": 10},
	{"id": "critdm", "name": "残忍", "desc": "暴击伤害 +6%", "base": 210, "growth": 1.7, "max": 10},
	{"id": "arm", "name": "不坏", "desc": "受到伤害 -1", "base": 240, "growth": 1.7, "max": 10},
	{"id": "rgn", "name": "沐血", "desc": "每秒回复 +0.4", "base": 190, "growth": 1.7, "max": 10},
	{"id": "gld", "name": "贪婪", "desc": "局内金币获取 +8%", "base": 260, "growth": 1.7, "max": 10},
	{"id": "rr", "name": "老练", "desc": "每局重掷次数 +1", "base": 300, "growth": 2.0, "max": 4},
	{"id": "lvl", "name": "天资", "desc": "开局经验储备 +1 级（随击杀释放）", "base": 350, "growth": 2.0, "max": 5},
]

var SKINS := {
	"classic": {"name": "经典核心", "desc": "原来的血月能量核心", "cost": 0, "level": 1},
	"cat": {"name": "猫猫", "desc": "橘色猫耳、圆圆脸和小胡须", "cost": 80, "level": 3},
	"dog": {"name": "小狗", "desc": "棕色垂耳、黑鼻子和小舌头", "cost": 120, "level": 5},
	"rabbit": {"name": "兔子", "desc": "雪白长耳、粉鼻子和细胡须", "cost": 160, "level": 7},
	"fox": {"name": "狐狸", "desc": "橘红尖耳、白吻和琥珀眼睛", "cost": 220, "level": 10},
	"hamster": {"name": "仓鼠", "desc": "奶油金毛、圆耳朵和鼓鼓的腮", "cost": 260, "level": 13},
}

var PASSIVE := {
	"might": {"name": "力量", "max": 8, "desc": "伤害 +12%"},
	"haste": {"name": "急速", "max": 8, "desc": "冷却 -8%"},
	"reach": {"name": "扩张", "max": 6, "desc": "范围 +12%"},
	"boots": {"name": "疾风", "max": 6, "desc": "移速 +8%"},
	"vital": {"name": "强体", "max": 6, "desc": "生命上限 +20 并回复 20"},
	"armor": {"name": "铁壁", "max": 6, "desc": "受到伤害 -2"},
	"magnet": {"name": "磁石", "max": 5, "desc": "拾取范围 +25%"},
	"crit": {"name": "锐利", "max": 6, "desc": "暴击率 +5%"},
	"critdmg": {"name": "致命", "max": 6, "desc": "暴击伤害 +30%"},
	"regen": {"name": "再生", "max": 6, "desc": "每秒回复 +0.6"},
	"luck": {"name": "幸运", "max": 5, "desc": "幸运 +1（影响掉落与卡池）"},
}

var ENEMIES := {
	"crawler": {"name": "爬行者", "hp": 12.0, "speed": 74.0, "r": 11.0, "xp": 1, "dmg": 6.0, "color": Color("ff4d6a"), "shape": "blob"},
	"runner": {"name": "疾行体", "hp": 9.0, "speed": 132.0, "r": 9.0, "xp": 1, "dmg": 5.0, "color": Color("ffb04d"), "shape": "blob"},
	"shooter": {"name": "射手", "hp": 22.0, "speed": 58.0, "r": 12.0, "xp": 3, "dmg": 8.0, "color": Color("4de3ff"), "shape": "hex", "ranged": true},
	"splitter": {"name": "分裂体", "hp": 30.0, "speed": 72.0, "r": 15.0, "xp": 3, "dmg": 9.0, "color": Color("7dff8a"), "shape": "split"},
	"tank": {"name": "重装体", "hp": 66.0, "speed": 50.0, "r": 19.0, "xp": 4, "dmg": 11.0, "color": Color("a06bff"), "shape": "tank"},
	"brute": {"name": "暴徒", "hp": 150.0, "speed": 62.0, "r": 24.0, "xp": 8, "dmg": 15.0, "color": Color("ff2f52"), "shape": "brute"},
}

# 难度：hp/speed/dmg 为敌人倍率，spawn 为刷怪速度倍率，armor 为护甲生效系数，
# weapon_cap/passive_cap 为技能等级上限（防止靠无限升级站桩通关），gold 为局内金币倍率。
const BOSS_MODE_ID := "boss"
# 血月挑战：付费门票模式，仅单人大厅可选，不进入联机难度列表。
const CHALLENGE_MODE_ID := "challenge"
const CHALLENGE_COST := 1000
const CHALLENGE_RETURN := 4000
var DIFFICULTIES := {
	"normal": {"name": "普通", "desc": "标准血月，敌人强度 ×1.0，金币 ×1.0", "hp": 1.0, "speed": 1.0, "dmg": 1.0, "dmg_ramp": 0.0, "spawn": 1.0, "armor": 1.0, "weapon_cap": 8, "passive_cap": 8, "gold": 1.0, "elite_bonus": 0},
	"hard": {"name": "困难", "desc": "敌人强度 ×1.45 · 攻击 ×1.35 且随时间增强 · 被动上限 Lv6，金币 ×1.6", "hp": 1.45, "speed": 1.08, "dmg": 1.35, "dmg_ramp": 0.02, "spawn": 1.12, "armor": 0.8, "weapon_cap": 8, "passive_cap": 6, "gold": 1.6, "elite_bonus": 0},
	"nightmare": {"name": "噩梦", "desc": "敌人强度 ×2.2 · 攻击 ×1.9 且随时间增强 · 武器上限 Lv7 / 被动 Lv5，精英更多，金币 ×2.4", "hp": 2.2, "speed": 1.15, "dmg": 1.9, "dmg_ramp": 0.035, "spawn": 1.3, "armor": 0.5, "weapon_cap": 7, "passive_cap": 5, "gold": 2.4, "elite_bonus": 1},
	BOSS_MODE_ID: {"name": "全 BOSS", "desc": "5 分钟正常发育，随后连续挑战 5 个巨像与最终血月，金币 ×1.5", "hp": 1.0, "speed": 1.0, "dmg": 1.0, "dmg_ramp": 0.0, "spawn": 1.0, "armor": 1.0, "weapon_cap": 8, "passive_cap": 8, "gold": 1.5, "elite_bonus": 0},
	CHALLENGE_MODE_ID: {"name": "血月挑战", "desc": "门票 %d ◆ · 敌人 ×2 · 攻击 ×1.8 · 武器 Lv7 / 被动 Lv5 · 金币 ×4 · 通关返还 %d ◆，失败没收门票" % [CHALLENGE_COST, CHALLENGE_RETURN], "hp": 2.0, "speed": 1.12, "dmg": 1.8, "dmg_ramp": 0.04, "spawn": 1.25, "armor": 0.5, "weapon_cap": 7, "passive_cap": 5, "gold": 4.0, "elite_bonus": 1},
}
# 三种标准难度用于成就与联机；全 BOSS 与血月挑战仅作为单人特殊模式加入大厅。
var DIFFICULTY_ORDER := ["normal", "hard", "nightmare", CHALLENGE_MODE_ID]
var MODE_ORDER := ["normal", "hard", "nightmare", BOSS_MODE_ID, CHALLENGE_MODE_ID]

# 账号等级门槛：第二/第三角色与高难度按账号等级解锁。
const CHAR_LEVEL_REQ := {"shadow": 1, "witch": 4, "ranger": 8}
const DIFFICULTY_LEVEL_REQ := {"normal": 1, "hard": 8, "nightmare": 15, BOSS_MODE_ID: 1, CHALLENGE_MODE_ID: 1}


func char_level_requirement(id: String) -> int:
	return int(CHAR_LEVEL_REQ.get(id, 1))


func difficulty_level_requirement(id: String) -> int:
	return int(DIFFICULTY_LEVEL_REQ.get(id, 1))

# 50 个顺序成就：完成当前一项后自动解锁下一项；目标随序号递增。
# mode 由 kind 决定：survive / level / evolve / win 取单局最佳，其余累计。
var ACHIEVEMENTS := [
	{"kind": "kills", "target": 50, "tier": "Ⅰ"},
	{"kind": "survive", "target": 120, "tier": "Ⅰ"},
	{"kind": "level", "target": 5, "tier": "Ⅰ"},
	{"kind": "gold", "target": 150, "tier": "Ⅰ"},
	{"kind": "elite", "target": 3, "tier": "Ⅰ"},
	{"kind": "chest", "target": 2, "tier": "Ⅰ"},
	{"kind": "goals", "target": 2, "tier": "Ⅰ"},
	{"kind": "kills", "target": 200, "tier": "Ⅱ"},
	{"kind": "survive", "target": 240, "tier": "Ⅱ"},
	{"kind": "boss", "target": 1, "tier": "Ⅰ"},
	{"kind": "level", "target": 8, "tier": "Ⅱ"},
	{"kind": "gold", "target": 500, "tier": "Ⅱ"},
	{"kind": "elite", "target": 10, "tier": "Ⅱ"},
	{"kind": "chest", "target": 5, "tier": "Ⅱ"},
	{"kind": "evolve", "target": 1, "tier": "Ⅰ"},
	{"kind": "goals", "target": 4, "tier": "Ⅱ"},
	{"kind": "kills", "target": 600, "tier": "Ⅲ"},
	{"kind": "survive", "target": 360, "tier": "Ⅲ"},
	{"kind": "win", "target": 1, "tier": "Ⅰ"},
	{"kind": "boss", "target": 3, "tier": "Ⅱ"},
	{"kind": "level", "target": 12, "tier": "Ⅲ"},
	{"kind": "gold", "target": 1200, "tier": "Ⅲ"},
	{"kind": "elite", "target": 20, "tier": "Ⅲ"},
	{"kind": "chest", "target": 10, "tier": "Ⅲ"},
	{"kind": "evolve", "target": 2, "tier": "Ⅱ"},
	{"kind": "goals", "target": 7, "tier": "Ⅲ"},
	{"kind": "kills", "target": 1200, "tier": "Ⅳ"},
	{"kind": "survive", "target": 540, "tier": "Ⅳ"},
	{"kind": "win", "target": 2, "tier": "Ⅱ"},
	{"kind": "boss", "target": 6, "tier": "Ⅲ"},
	{"kind": "level", "target": 16, "tier": "Ⅳ"},
	{"kind": "gold", "target": 2500, "tier": "Ⅳ"},
	{"kind": "elite", "target": 35, "tier": "Ⅳ"},
	{"kind": "chest", "target": 18, "tier": "Ⅳ"},
	{"kind": "evolve", "target": 3, "tier": "Ⅲ"},
	{"kind": "goals", "target": 10, "tier": "Ⅳ"},
	{"kind": "kills", "target": 2200, "tier": "Ⅴ"},
	{"kind": "survive", "target": 720, "tier": "Ⅴ"},
	{"kind": "win", "target": 3, "tier": "Ⅲ"},
	{"kind": "boss", "target": 10, "tier": "Ⅳ"},
	{"kind": "level", "target": 20, "tier": "Ⅴ"},
	{"kind": "gold", "target": 5000, "tier": "Ⅴ"},
	{"kind": "elite", "target": 60, "tier": "Ⅴ"},
	{"kind": "chest", "target": 30, "tier": "Ⅴ"},
	{"kind": "evolve", "target": 5, "tier": "Ⅳ"},
	{"kind": "goals", "target": 15, "tier": "Ⅴ"},
	{"kind": "kills", "target": 4000, "tier": "Ⅵ"},
	{"kind": "survive", "target": 900, "tier": "Ⅵ"},
	{"kind": "boss", "target": 20, "tier": "Ⅴ"},
	{"kind": "boss", "target": 30, "tier": "Ⅵ"},
]

var ACH_SET_CACHE := {}

var ACH_BASE := {
	"kills": "猎手", "survive": "生存者", "level": "新星", "gold": "拾荒者",
	"elite": "屠魔者", "chest": "寻宝者", "goals": "目标达人", "boss": "巨像克星",
	"evolve": "进化者", "win": "征服者",
}

var ACH_DESC := {
	"kills": "累计击杀 %d 个敌人",
	"survive": "单局存活 %d 秒",
	"level": "单局达到 Lv%d",
	"gold": "累计获得 %d 金币",
	"elite": "累计击杀 %d 个精英",
	"chest": "累计开启 %d 个宝箱",
	"goals": "累计完成 %d 个局内目标",
	"boss": "累计击杀 %d 个 BOSS",
	"evolve": "单局完成 %d 次武器进化",
	"win": "以 %s 难度通关",
}

func ach_best(kind: String) -> bool:
	return kind in ["survive", "level", "evolve"]


# ============================ 徽章 ============================
# 50 枚徽章：按系列分组，同系列内用罗马数字区分阶位，tier 决定配色（1 青铜 → 5 血钻）。
# metric 决定读取哪项账号统计；不填则与 kind 同名。
var BADGE_BASE := {
	"kills": "血猎", "best_kills": "屠戮", "level": "进阶", "survive": "坚守",
	"boss": "屠神", "wins": "凯旋", "runs": "远行", "minutes": "潮汐",
	"challenge": "血月挑战者", "chars": "同行者", "skins": "换装", "ach": "功勋",
	"goals": "目标猎人", "meta": "祭品", "hard": "硬核征服", "nightmare": "梦魇终结",
	"bossrun": "巨像连战",
}

var BADGE_DESC := {
	"kills": "累计击杀 %d 只怪物",
	"best_kills": "单局击杀 %d 只怪物",
	"level": "单局升到 %d 级",
	"survive": "单局存活 %d 分钟",
	"boss": "累计击败 %d 只血月巨像",
	"wins": "累计通关 %d 次",
	"runs": "累计完成 %d 局战斗",
	"minutes": "累计战斗 %d 分钟",
	"challenge": "血月挑战胜利 %d 次",
	"chars": "解锁 %d 名角色",
	"skins": "解锁 %d 套皮肤",
	"ach": "达成 %d 项成就",
	"goals": "单局完成 %d 个目标",
	"meta": "商店强化累计 %d 级",
	"hard": "在困难或噩梦难度通关 1 次",
	"nightmare": "在噩梦难度通关 1 次",
	"bossrun": "在全 BOSS 模式通关 1 次",
}

var BADGE_ROMAN := ["Ⅰ", "Ⅱ", "Ⅲ", "Ⅳ", "Ⅴ"]

var BADGES := [
	{"id": "kills_1", "kind": "kills", "no": 1, "target": 100, "tier": 1},
	{"id": "kills_2", "kind": "kills", "no": 2, "target": 500, "tier": 1},
	{"id": "kills_3", "kind": "kills", "no": 3, "target": 2000, "tier": 2},
	{"id": "kills_4", "kind": "kills", "no": 4, "target": 6000, "tier": 3},
	{"id": "kills_5", "kind": "kills", "no": 5, "target": 15000, "tier": 4},
	{"id": "best_kills_1", "kind": "best_kills", "no": 1, "target": 100, "tier": 1},
	{"id": "best_kills_2", "kind": "best_kills", "no": 2, "target": 300, "tier": 2},
	{"id": "best_kills_3", "kind": "best_kills", "no": 3, "target": 600, "tier": 3},
	{"id": "best_kills_4", "kind": "best_kills", "no": 4, "target": 1000, "tier": 4},
	{"id": "level_1", "kind": "level", "no": 1, "target": 10, "tier": 1},
	{"id": "level_2", "kind": "level", "no": 2, "target": 20, "tier": 2},
	{"id": "level_3", "kind": "level", "no": 3, "target": 35, "tier": 3},
	{"id": "level_4", "kind": "level", "no": 4, "target": 50, "tier": 4},
	{"id": "survive_1", "kind": "survive", "no": 1, "target": 5, "tier": 1},
	{"id": "survive_2", "kind": "survive", "no": 2, "target": 10, "tier": 2},
	{"id": "survive_3", "kind": "survive", "no": 3, "target": 20, "tier": 3},
	{"id": "survive_4", "kind": "survive", "no": 4, "target": 40, "tier": 4},
	{"id": "boss_1", "kind": "boss", "no": 1, "target": 1, "tier": 1},
	{"id": "boss_2", "kind": "boss", "no": 2, "target": 10, "tier": 2},
	{"id": "boss_3", "kind": "boss", "no": 3, "target": 40, "tier": 3},
	{"id": "boss_4", "kind": "boss", "no": 4, "target": 100, "tier": 4},
	{"id": "wins_1", "kind": "wins", "no": 1, "target": 1, "tier": 1},
	{"id": "wins_2", "kind": "wins", "no": 2, "target": 5, "tier": 2},
	{"id": "wins_3", "kind": "wins", "no": 3, "target": 20, "tier": 3},
	{"id": "wins_4", "kind": "wins", "no": 4, "target": 50, "tier": 4},
	{"id": "wins_5", "kind": "wins", "no": 5, "target": 100, "tier": 5},
	{"id": "runs_1", "kind": "runs", "no": 1, "target": 10, "tier": 1},
	{"id": "runs_2", "kind": "runs", "no": 2, "target": 50, "tier": 2},
	{"id": "runs_3", "kind": "runs", "no": 3, "target": 200, "tier": 3},
	{"id": "minutes_1", "kind": "minutes", "no": 1, "target": 60, "tier": 1},
	{"id": "minutes_2", "kind": "minutes", "no": 2, "target": 300, "tier": 2},
	{"id": "minutes_3", "kind": "minutes", "no": 3, "target": 1200, "tier": 3},
	{"id": "challenge_1", "kind": "challenge", "no": 1, "target": 1, "tier": 1},
	{"id": "challenge_2", "kind": "challenge", "no": 2, "target": 5, "tier": 2},
	{"id": "challenge_3", "kind": "challenge", "no": 3, "target": 20, "tier": 3},
	{"id": "chars_1", "kind": "chars", "no": 1, "target": 2, "tier": 1},
	{"id": "chars_2", "kind": "chars", "no": 2, "target": 3, "tier": 2},
	{"id": "skins_1", "kind": "skins", "no": 1, "target": 2, "tier": 1},
	{"id": "skins_2", "kind": "skins", "no": 2, "target": 4, "tier": 2},
	{"id": "skins_3", "kind": "skins", "no": 3, "target": 6, "tier": 3},
	{"id": "ach_1", "kind": "ach", "no": 1, "target": 10, "tier": 1},
	{"id": "ach_2", "kind": "ach", "no": 2, "target": 50, "tier": 2},
	{"id": "ach_3", "kind": "ach", "no": 3, "target": 120, "tier": 3},
	{"id": "goals_1", "kind": "goals", "no": 1, "target": 2, "tier": 1},
	{"id": "goals_2", "kind": "goals", "no": 2, "target": 3, "tier": 2},
	{"id": "meta_1", "kind": "meta", "no": 1, "target": 10, "tier": 1},
	{"id": "meta_2", "kind": "meta", "no": 2, "target": 25, "tier": 2},
	{"id": "hard_1", "kind": "hard", "metric": "hard_win", "no": 1, "target": 1, "tier": 3},
	{"id": "nightmare_1", "kind": "nightmare", "metric": "nightmare_win", "no": 1, "target": 1, "tier": 4},
	{"id": "bossrun_1", "kind": "bossrun", "metric": "boss_win", "no": 1, "target": 1, "tier": 5},
]


func badge_by_id(id: String) -> Dictionary:
	for badge in BADGES:
		if String(badge.id) == id:
			return badge
	return {}


func badge_exists(id: String) -> bool:
	return not badge_by_id(id).is_empty()


func badge_index_of(id: String) -> int:
	for i in BADGES.size():
		if String(BADGES[i].id) == id:
			return i
	return -1


func badge_metric(badge: Dictionary) -> String:
	return String(badge.get("metric", badge.get("kind", "")))


func badge_name(badge: Dictionary) -> String:
	var base := Locale.t(String(BADGE_BASE.get(String(badge.get("kind", "")), "徽章")))
	var index: int = clampi(int(badge.get("no", 1)) - 1, 0, BADGE_ROMAN.size() - 1)
	return "%s %s" % [base, String(BADGE_ROMAN[index])]


func badge_desc(badge: Dictionary) -> String:
	var template := Locale.t(String(BADGE_DESC.get(String(badge.get("kind", "")), "")))
	if template.contains("%d"):
		return template % int(badge.get("target", 1))
	return template


func badge_rank(badge: Dictionary) -> int:
	return clampi(int(badge.get("tier", 1)), 1, 5)



# 三套成就按难度生成：目标值随难度上调，名称带上难度标签。
func ach_set(difficulty: String) -> Array:
	var id := difficulty if DIFFICULTY_ORDER.has(difficulty) else "normal"
	if ACH_SET_CACHE.has(id):
		return ACH_SET_CACHE[id]
	var list: Array = []
	for base in ACHIEVEMENTS:
		var item: Dictionary = base.duplicate()
		item["difficulty"] = id
		var kind := String(base.kind)
		if id == "hard":
			item.target = int(ceil(float(base.target) * 1.6))
		elif id == "nightmare":
			item.target = int(ceil(float(base.target) * 2.4))
		elif id == CHALLENGE_MODE_ID:
			item.target = int(ceil(float(base.target) * 2.0))
		if kind == "level":
			var cap := 20
			if id == "hard" or id == CHALLENGE_MODE_ID:
				cap = 30
			elif id == "nightmare":
				cap = 40
			item.target = mini(int(item.target), cap)
		elif kind == "survive":
			item.target = mini(int(item.target), 1200)
		elif kind == "win":
			# 通关成就按“该难度通关次数”计算，不随难度放大。
			item.target = int(base.target)
		list.append(item)
	ACH_SET_CACHE[id] = list
	return list


func ach_difficulty_name(difficulty: String) -> String:
	var id := difficulty if DIFFICULTIES.has(difficulty) else "normal"
	return Locale.t(String(DIFFICULTIES[id].name))


func ach_name(a: Dictionary) -> String:
	var result := "%s %s" % [Locale.t(String(ACH_BASE.get(String(a.kind), "猎手"))), String(a.get("tier", "Ⅰ"))]
	var difficulty := String(a.get("difficulty", "normal"))
	if difficulty != "normal":
		result += " · " + ach_difficulty_name(difficulty)
	return result


func ach_desc(a: Dictionary) -> String:
	var kind := String(a.kind)
	if kind == "win":
		return Locale.t("在 %s 难度通关 %d 次") % [ach_difficulty_name(String(a.get("difficulty", "normal"))), int(a.target)]
	return Locale.t(String(ACH_DESC.get(kind, ""))) % int(a.target)


func ach_reward(index: int) -> int:
	return 60 + index * 14


# 图标底色按 10 项一档递增：青铜 → 白银 → 黄金 → 铂金 → 血钻。
func ach_rank(index: int) -> int:
	return clampi(1 + int(index / 10), 1, 5)

# 每局随机抽取的目标池；kind 与 game.gd 的进度统计字段一一对应。
var GOAL_POOL := [
	{"id": "kill200", "kind": "kills", "target": 200, "text": "击杀 200 只怪物", "gold": 80},
	{"id": "kill300", "kind": "kills", "target": 300, "text": "击杀 300 只怪物", "gold": 120},
	{"id": "flawless90", "kind": "flawless", "target": 90, "text": "不受伤存活 90 秒", "gold": 100},
	{"id": "lv10fast", "kind": "level_fast", "target": 10, "text": "5 分钟内达到 Lv10", "gold": 100},
	{"id": "elite1", "kind": "elite", "target": 1, "text": "击杀 1 只精英", "gold": 80},
	{"id": "boss1", "kind": "boss", "target": 1, "text": "击杀 1 只巨像", "gold": 120},
	{"id": "chest3", "kind": "chest", "target": 3, "text": "开启 3 个宝箱", "gold": 80},
	{"id": "gold200", "kind": "gold", "target": 200, "text": "本局金币达到 200", "gold": 60},
]

# 血月祭坛：对局内用局内金币购买的助力清单（once 表示每局限购一次）。
var ALTAR_OFFERS := [
	{"id": "heal", "name": "血祭回响", "desc": "立即回复 45% 生命", "cost": 120},
	{"id": "reroll", "name": "命运重铸", "desc": "重掷次数 +2", "cost": 150},
	{"id": "buff", "name": "月怒", "desc": "60 秒内伤害 +30%", "cost": 220},
	{"id": "revive", "name": "亡者归来", "desc": "额外获得一次复活", "cost": 500, "once": true},
]

# 开局补给：大厅里携带的一次性增益，下一局开始时扣款并生效，同时只能携带一个。
var SUPPLIES := [
	{"id": "reroll", "name": "补给·重掷包", "desc": "本局重掷次数 +2", "cost": 100},
	{"id": "level", "name": "补给·战前特训", "desc": "本局携带 2 级经验储备（随击杀释放）", "cost": 250},
	{"id": "shield", "name": "补给·能量护盾", "desc": "本局开场获得 60 点护盾", "cost": 300},
	{"id": "revive", "name": "补给·回魂符", "desc": "本局额外携带一次复活", "cost": 400},
]

var WEAPONS := {
	"blade": {"name": "影刃", "max": 8, "tone": Color("8fd7ff"), "evolve": {"name": "千刃风暴", "need": "haste", "need_lv": 3}},
	"spark": {"name": "火花", "max": 8, "tone": Color("ffb04d"), "evolve": {"name": "日冕", "need": "reach", "need_lv": 3}},
	"thunder": {"name": "天雷", "max": 8, "tone": Color("c9a7ff"), "evolve": {"name": "天罚", "need": "crit", "need_lv": 3}},
	"boomerang": {"name": "回旋刃", "max": 8, "tone": Color("7dff8a"), "evolve": {"name": "斩星轮", "need": "might", "need_lv": 3}},
	"orbit": {"name": "星轨", "max": 8, "tone": Color("5fe3ff"), "evolve": {"name": "永恒星环", "need": "boots", "need_lv": 3}},
	"missile": {"name": "追踪弹", "max": 8, "tone": Color("ffc94d"), "evolve": {"name": "群星坠落", "need": "critdmg", "need_lv": 3}},
}


func meta_by_id(id: String) -> Dictionary:
	for m in META:
		if m.id == id:
			return m
	return META[0]


func difficulty(id: String) -> Dictionary:
	return DIFFICULTIES.get(id, DIFFICULTIES["normal"])


func meta_cost(m: Dictionary, lv: int) -> int:
	if m.has("growth"):
		return int(round(float(m.base) * pow(float(m.growth), float(lv))))
	return int(m.base) + int(m.step) * lv


func supply_by_id(id: String) -> Dictionary:
	for s in SUPPLIES:
		if String(s.id) == id:
			return s
	return {}


func supply_cost(id: String) -> int:
	return int(supply_by_id(id).get("cost", 0))


func supply_valid(id: String) -> bool:
	return not supply_by_id(id).is_empty()


func weapon_desc(id: String, lv: int) -> String:
	match id:
		"blade":
			return Locale.t("投出 %d 把飞刃 · 穿透 %d") % [1 + int((lv - 1) / 2), 1 + int(lv / 3)]
		"spark":
			return Locale.t("冲击波 · 半径 %d") % int(92 + lv * 13)
		"thunder":
			return Locale.t("落雷 %d 道 · 范围 %d") % [1 + int(lv / 3), int(46 + lv * 4)]
		"boomerang":
			return Locale.t("%d 把回旋刃 · 往返切割") % [1 + int((lv - 1) / 2)]
		"orbit":
			return Locale.t("%d 颗环绕星体 · 持续切割") % [1 + int(lv / 2)]
		"missile":
			return Locale.t("发射 %d 枚追踪弹 · 爆炸") % [1 + int((lv - 1) / 2)]
	return ""


func weapon_cd(id: String, lv: int) -> float:
	match id:
		"blade":
			return 0.60 - lv * 0.02
		"spark":
			return 1.18 - lv * 0.055
		"thunder":
			return 1.62 - lv * 0.06
		"boomerang":
			return 1.05 - lv * 0.04
		"missile":
			return 1.55 - lv * 0.06
	return 1.0


func hp_scale(t: float) -> float:
	return 1.0 + t * 0.042 + pow(t / 60.0, 2.0) * 0.19
