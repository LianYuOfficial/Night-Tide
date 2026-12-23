extends Node2D
## 世界：玩家 / 敌人 / 武器 / 掉落 / 特效 全部在这里跑，绘制也在 _draw 里。
## 实体用 Dictionary 表示（和网页版的数据结构一一对应），避免大量节点开销。

signal level_up(choices: Array)
signal run_ended()
signal stats_changed()
signal toast_requested(msg: String)
signal achievements_unlocked(items: Array)
signal altar_nearby(near: bool)

const GRID := 96.0
const WAVE_ELITE_TIME := 300.0
const BOSS_TIME := 600.0
const FINAL_BOSS_TIME := 900.0
const BOSS_RUSH_PREP_TIME := 300.0
const BOSS_RUSH_COLOSSI := 5
const BOSS_RUSH_TOTAL := 6
const BOSS_RUSH_INTERVAL := 1.5
const GOAL_LEVEL_WINDOW := 300.0
# 血月祭坛（单机专属）：刷新间隔 / 存留时长 / 交互半径 / 月怒持续时间。
const ALTAR_INTERVAL := 75.0
const ALTAR_LIFE := 45.0
const ALTAR_RADIUS := 110.0
const ALTAR_BUFF_TIME := 60.0
const SUPPLY_SHIELD := 60.0
# 续战快照里最多写入的敌人数量，避免中途退出时把存档撑大。
const MAX_RESUME_ENEMIES := 260
const SkinArt := preload("res://scripts/skin_art.gd")
const Tokens := preload("res://scripts/ui_tokens.gd")

# 敌人专属素材：6 种普通怪 + 2 种 BOSS（已黑底抠成透明 PNG）。
const MonsterArt := {
	"crawler": preload("res://assets/icons/monsters/crawler.png"),
	"runner": preload("res://assets/icons/monsters/runner.png"),
	"shooter": preload("res://assets/icons/monsters/shooter.png"),
	"splitter": preload("res://assets/icons/monsters/splitter.png"),
	"tank": preload("res://assets/icons/monsters/tank.png"),
	"brute": preload("res://assets/icons/monsters/brute.png"),
}
const BossArt := {
	"colossus": preload("res://assets/icons/monsters/boss_colossus.png"),
	"bloodmoon": preload("res://assets/icons/monsters/boss_bloodmoon.png"),
}
# 技能/攻击表现统一复用图鉴技能图。
const WeaponArt := preload("res://scripts/weapon_art.gd")

var state := "idle"          # idle / playing / levelup / paused / dead
var ach_check_t := 0.0
var player := {}
var enemies: Array = []
var projs: Array = []
var ebullets: Array = []
var gems: Array = []
var drops: Array = []
var parts: Array = []
var fxs: Array = []
var texts: Array = []
var decals: Array = []
var grid := {}
var run := {}
var cam := Vector2.ZERO
var shake := 0.0
var flash := 0.0
# 相机微推拉：精英击杀轻推近、BOSS 登场轻拉远，随后自动回到 1.0。
var zoom_pulse := 0.0
var spawn_acc := 0.0
var next_elite := 38.0
var next_boss := 120.0
var eid := 1
var choices: Array = []
var camera: Camera2D
var view := Vector2(1280, 720)
var _font: Font
var _t := 0.0
var network_test := false
var network_host := false
var network_id := 1
var net_local_paused := false
var network_players: Dictionary = {}
var net_input_accum := 0.0
var net_snapshot_accum := 0.0
var active_player_id := 0
var projectile_eid := 1
var bullet_eid := 1
var gem_eid := 1
var drop_eid := 1
var snapshot_sequence := 0
var packet_tick := -1
var packet_parts: Dictionary = {}
# 鼠标冲刺手势：按住角色向外拖拽，松手朝拖拽方向冲刺。
const DASH_DRAG_MIN := 26.0
var dash_gesture_active := false
var dash_gesture_origin := Vector2.ZERO


func _ready() -> void:
	# 局内文字与 UI 用同一套系统字体，避免伤害数字和界面上字形不一致。
	var sys := SystemFont.new()
	sys.font_names = PackedStringArray(Tokens.FONT_NAMES)
	sys.font_weight = 600
	_font = sys
	view = get_viewport_rect().size
	camera = Camera2D.new()
	camera.position_smoothing_enabled = false
	add_child(camera)
	camera.make_current()
	z_index = 1


func _process(delta: float) -> void:
	_t += delta
	if state != "idle":
		queue_redraw()


func _physics_process(delta: float) -> void:
	if state != "playing":
		return
	if network_test:
		_network_step(delta)
	else:
		_step(delta)
		_update_achievements(delta)


func _unhandled_input(event: InputEvent) -> void:
	if state != "playing":
		return
	if event is InputEventKey and event.pressed and not event.echo and (event.keycode == KEY_SHIFT or event.physical_keycode == KEY_SHIFT or event.keycode == KEY_SPACE):
		_trigger_dash(Vector2.ZERO)
	elif event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		if event.pressed:
			var pos := get_global_mouse_position()
			dash_gesture_origin = pos
			dash_gesture_active = pos.distance_to(_player_pos()) <= float(player.r) * 3.2
		elif dash_gesture_active:
			dash_gesture_active = false
			var dir := get_global_mouse_position() - _player_pos()
			if dir.length() < DASH_DRAG_MIN:
				dir = get_global_mouse_position() - dash_gesture_origin
			if dir.length() >= DASH_DRAG_MIN:
				_trigger_dash(dir.normalized())


func _player_pos() -> Vector2:
	return Vector2(float(player.x), float(player.y))


func _trigger_dash(dir: Vector2) -> void:
	if network_test:
		if net_local_paused:
			return
		if network_host:
			_network_dash(player, dir if dir != Vector2.ZERO else _input_vec())
		else:
			Net.send_dash_request(dir)
	else:
		_do_dash(dir)


func stop() -> void:
	state = "idle"
	network_test = false
	net_local_paused = false
	network_players.clear()


# ============================ 开局 / 状态 ============================
func setup(char_id: String, supply := "") -> void:
	network_test = false
	network_players.clear()
	view = get_viewport_rect().size
	var c: Dictionary = Data.CHARACTERS.get(char_id, Data.CHARACTERS["shadow"])
	var up: Dictionary = Save.data.up
	var dmg_lv := int(up.get("dmg", 0))
	var hp_lv := int(up.get("hp", 0))
	var spd_lv := int(up.get("spd", 0))
	var cd_lv := int(up.get("cd", 0))
	var mag_lv := int(up.get("mag", 0))
	var luck_lv := int(up.get("luck", 0))
	var rev := int(up.get("rev", 0))
	# 商店扩容条目：经验 / 暴击 / 减伤 / 回复 / 金币倍率 / 重掷 / 开局等级。
	var xp_lv := int(up.get("xp", 0))
	var critm_lv := int(up.get("critm", 0))
	var critdm_lv := int(up.get("critdm", 0))
	var arm_lv := int(up.get("arm", 0))
	var rgn_lv := int(up.get("rgn", 0))
	var gld_lv := int(up.get("gld", 0))
	var rr_lv := int(up.get("rr", 0))
	var lvl_lv := int(up.get("lvl", 0))
	if not Data.supply_valid(supply):
		supply = ""

	player = {
		"x": 0.0, "y": 0.0, "r": 15.0, "aim": 0.0, "facing": 1,
		"hp": 0.0, "max_hp": 0.0, "speed": float(c.speed),
		"level": 1, "xp": 0.0, "xp_next": 7.0, "pending": 0,
		"dash_t": 0.0, "dvx": 0.0, "dvy": 0.0, "dash_cd": 0.0, "dash_max": 3.4,
		"iframe": 0.0, "hurt_t": 0.0, "shield": 0.0,
		"weapons": [{"id": c.weapon, "lv": 1, "t": 0.0, "ang": 0.0, "tick": 0.0, "t2": 0.0, "evo": false}],
		"passives": {},
		"stats": {
			"dmg_mul": 1.0 + dmg_lv * 0.06,
			"cd_mul": maxf(0.35, 1.0 - cd_lv * 0.03) * float(c.cd_mul),
			"area_mul": float(c.area_mul),
			"spd_mul": (1.0 + spd_lv * 0.03) * float(c.spd_mul),
			"magnet_mul": 1.0 + mag_lv * 0.15,
			"crit": 0.05 + critm_lv * 0.02,
			"crit_dmg": 1.6 + critdm_lv * 0.06,
			"armor": float(arm_lv),
			"luck": float(luck_lv),
			"regen": rgn_lv * 0.4,
			"xp_mul": 1.0 + xp_lv * 0.05,
			"gold_mul": 1.0 + gld_lv * 0.08,
		},
		"alive": true,
		"skin": String(Save.data.get("skin", "classic")),
	}
	player.max_hp = float(c.hp) + hp_lv * 12.0
	player.hp = player.max_hp
	# 天资强化与战前特训补给：不再白送等级，转为经验储备，随击杀基础怪逐步释放，保留前期成长节奏。
	var start_level := 1 + lvl_lv
	if supply == "level":
		start_level = maxi(start_level, 3)
	var stored_xp := 0.0
	for l in range(1, start_level):
		# 首级阈值与 player 初始 xp_next=7 对齐，其余按升级公式累加，保证储备正好够升到目标等级。
		stored_xp += 7.0 if l == 1 else float(floorf(7.0 + float(l) * 3.1 + pow(float(l), 1.42)))
	if supply == "shield":
		player.shield = SUPPLY_SHIELD

	run = {
		"t": 0.0, "kills": 0, "gold": 0, "combo": 0, "combo_t": 0.0,
		"boss": null, "revives": rev, "char": char_id,
		"rerolls": 3 + rr_lv, "boss_n": 0, "started": true,
		"kill_levels": {}, "boss_kills": 0,
		"difficulty": String(Save.data.get("difficulty", "normal")),
		"goals": pick_goals(3), "goal_bonus": 0, "flawless_t": 0.0,
		"elite_kills": 0, "chests": 0, "win": false,
		"wave_elite_done": false, "boss_spawned": false, "final_spawned": false,
		"boss_phase_started": false,
		"ach_applied": {},
		# 血月祭坛（单机）：刷新倒计时 / 场上祭坛 / 每局限购复活标记 / 月怒剩余时间。
		"altars": [], "altar_next": 55.0, "altar_revive_used": false,
		"altar_near": false, "buff_t": 0.0,
		# 经验储备：天资/战前特训的等级折算成储备经验，随击杀释放。
		"stored_total": stored_xp, "stored_released": 0.0,
	}
	if supply == "reroll":
		run.rerolls = int(run.rerolls) + 2
	if supply == "revive":
		run.revives = int(run.revives) + 1

	enemies.clear(); projs.clear(); ebullets.clear(); gems.clear()
	drops.clear(); parts.clear(); fxs.clear(); texts.clear(); decals.clear()
	eid = 1
	spawn_acc = 0.0
	next_elite = 38.0
	next_boss = BOSS_TIME
	cam = Vector2.ZERO
	shake = 0.0
	flash = 0.0
	choices.clear()
	state = "playing"
	camera.position = Vector2.ZERO
	stats_changed.emit()


# ============================ 单机续战存档 ============================
# 战场快照：敌人与 BOSS 用紧凑数组保存，退游戏再进来不会重置血量与站位。
func _export_enemies() -> Array:
	var result: Array = []
	for e in enemies:
		if bool(e.get("dead", false)):
			continue
		# boss_kind：0 普通怪 / 1 血月巨像 / 2 血月本体，颜色与标记由种类还原。
		var boss_kind := 0
		if bool(e.get("boss", false)):
			boss_kind = 2 if bool(e.get("final", false)) else 1
		result.append([String(e.type), float(e.x), float(e.y), float(e.hp), float(e.max_hp),
			float(e.r), float(e.speed), float(e.dmg), float(e.xp),
			bool(e.get("elite", false)), boss_kind, float(e.get("atk_cd", 0.0))])
		if result.size() >= MAX_RESUME_ENEMIES:
			break
	return result


func _export_altars() -> Array:
	var result: Array = []
	for altar in run.get("altars", []):
		result.append([float(altar.x), float(altar.y), float(altar.life)])
	return result


func export_resume() -> Dictionary:
	if player.is_empty() or not bool(player.get("alive", false)) or state == "dead":
		return {}
	var weapons: Array = []
	for w in player.weapons:
		weapons.append({"id": String(w.id), "lv": int(w.lv), "ang": float(w.get("ang", 0.0)),
			"evo": bool(w.get("evo", false))})
	return {
		"char": String(run.get("char", "shadow")),
		"t": float(run.t), "kills": int(run.kills), "gold": int(run.gold),
		"level": int(player.level), "xp": float(player.xp), "xp_next": float(player.xp_next),
		"hp": float(player.hp), "max_hp": float(player.max_hp),
		"weapons": weapons, "passives": player.passives.duplicate(true),
		"stats": player.stats.duplicate(true),
		"difficulty": String(run.get("difficulty", "normal")),
		"rerolls": int(run.get("rerolls", 0)), "revives": int(run.get("revives", 0)),
		"stored_total": float(run.get("stored_total", 0.0)),
		"stored_released": float(run.get("stored_released", 0.0)),
		"boss_n": int(run.get("boss_n", 0)), "boss_kills": int(run.get("boss_kills", 0)),
		"boss_active": run.get("boss") != null,
		"kill_levels": run.get("kill_levels", {}).duplicate(true),
		"goals": run.get("goals", []).duplicate(true),
		"goal_bonus": int(run.get("goal_bonus", 0)), "flawless_t": float(run.get("flawless_t", 0.0)),
		"elite_kills": int(run.get("elite_kills", 0)), "chests": int(run.get("chests", 0)),
		"wave_elite_done": bool(run.get("wave_elite_done", false)),
		"boss_spawned": bool(run.get("boss_spawned", false)),
		"final_spawned": bool(run.get("final_spawned", false)),
		"boss_phase_started": bool(run.get("boss_phase_started", false)),
		"boss_delay": maxf(0.0, next_boss),
		"shield": float(player.get("shield", 0.0)),
		"altar_revive_used": bool(run.get("altar_revive_used", false)),
		# 战场状态：玩家坐标、敌人站位与血量、祭坛剩余寿命，保证续战前后画面一致。
		"px": float(player.x), "py": float(player.y),
		"enemies": _export_enemies(),
		"altars": _export_altars(),
		"altar_next": float(run.get("altar_next", 55.0)),
		"buff_t": float(run.get("buff_t", 0.0)),
	}


func _resume_weapons(raw) -> Array:
	var result: Array = []
	if typeof(raw) != TYPE_ARRAY:
		return result
	for item in raw:
		if typeof(item) != TYPE_DICTIONARY:
			continue
		var wid := String(item.get("id", ""))
		if not Data.WEAPONS.has(wid):
			continue
		result.append({"id": wid, "lv": clampi(int(item.get("lv", 1)), 1, int(Data.WEAPONS[wid].max)),
			"t": 0.0, "ang": float(item.get("ang", 0.0)), "tick": 0.0, "t2": 0.0,
			"evo": bool(item.get("evo", false))})
		if result.size() >= 12:
			break
	return result


func _resume_passives(raw) -> Dictionary:
	var result: Dictionary = {}
	if typeof(raw) != TYPE_DICTIONARY:
		return result
	for key in raw.keys():
		var id := String(key)
		if not Data.PASSIVE.has(id):
			continue
		result[id] = clampi(int(raw[key]), 1, int(Data.PASSIVE[id].max))
	return result


func _resume_stats(raw, fallback: Dictionary) -> Dictionary:
	if typeof(raw) != TYPE_DICTIONARY:
		return fallback
	var stats: Dictionary = fallback.duplicate(true)
	for key in fallback.keys():
		if raw.has(key) and (typeof(raw[key]) == TYPE_INT or typeof(raw[key]) == TYPE_FLOAT):
			stats[key] = float(raw[key])
	return stats


func _resume_goals(raw) -> Array:
	var result: Array = []
	if typeof(raw) != TYPE_ARRAY:
		return result
	for item in raw:
		if typeof(item) != TYPE_DICTIONARY or not item.has("kind") or not item.has("target"):
			continue
		result.append({"id": String(item.get("id", "")), "kind": String(item.kind),
			"target": int(item.target), "text": String(item.get("text", "")),
			"gold": int(item.get("gold", 0)), "cur": float(item.get("cur", 0.0)),
			"done": bool(item.get("done", false)), "failed": bool(item.get("failed", false))})
	return result


func _resume_kill_levels(raw) -> Dictionary:
	var result: Dictionary = {}
	if typeof(raw) != TYPE_DICTIONARY:
		return result
	for key in raw.keys():
		var count := clampi(int(raw[key]), 0, 999999)
		if count > 0:
			result[clampi(int(key), 1, 999)] = count
	return result


# 还原战场敌人：位置 / 血量 / 体型 / 攻击冷却全部沿用存档，BOSS 血条不再重置。
func _resume_enemies(raw) -> void:
	enemies.clear()
	run.boss = null
	if typeof(raw) != TYPE_ARRAY:
		return
	for item in raw:
		if typeof(item) != TYPE_ARRAY or item.size() < 12:
			continue
		var type_id := String(item[0])
		if not Data.ENEMIES.has(type_id):
			continue
		var boss_kind := int(item[10])
		var hp := maxf(1.0, float(item[3]))
		var e = _spawn_enemy(type_id, float(item[1]), float(item[2]),
			{"hp": hp, "elite": bool(item[9]), "boss": boss_kind > 0})
		if e == null:
			continue
		e.hp = hp
		e.max_hp = maxf(hp, float(item[4]))
		e.r = maxf(4.0, float(item[5]))
		e.speed = maxf(0.0, float(item[6]))
		e.dmg = maxf(0.0, float(item[7]))
		e.xp = maxf(0.0, float(item[8]))
		e.atk_cd = maxf(0.0, float(item[11]))
		if boss_kind == 2:
			e.color = Color("a06bff")
			e["final"] = true
		elif boss_kind == 1:
			e.color = Color("ff2f52")
		if boss_kind > 0 and run.boss == null:
			run.boss = e


func _resume_altars(raw, next_left: float, buff: float) -> void:
	var restored: Array = []
	if typeof(raw) == TYPE_ARRAY:
		for item in raw:
			if typeof(item) != TYPE_ARRAY or item.size() < 3:
				continue
			var life := clampf(float(item[2]), 0.0, ALTAR_LIFE)
			if life <= 0.0:
				continue
			restored.append({"x": float(item[0]), "y": float(item[1]),
				"life": life, "max": ALTAR_LIFE})
	run.altars = restored
	run.altar_next = clampf(next_left, 0.0, ALTAR_INTERVAL)
	run.buff_t = clampf(buff, 0.0, ALTAR_BUFF_TIME)
	run.altar_near = false


func setup_resume(snap: Dictionary) -> void:
	if typeof(snap) != TYPE_DICTIONARY or snap.is_empty():
		return
	setup(String(snap.get("char", "shadow")))
	run.t = maxf(0.0, float(snap.get("t", 0.0)))
	run.kills = maxi(0, int(snap.get("kills", 0)))
	run.gold = maxi(0, int(snap.get("gold", 0)))
	run.stored_total = maxf(0.0, float(snap.get("stored_total", 0.0)))
	run.stored_released = clampf(float(snap.get("stored_released", 0.0)), 0.0, maxf(0.0, float(run.stored_total)))
	run.boss_n = maxi(0, int(snap.get("boss_n", 0)))
	run.boss_kills = maxi(0, int(snap.get("boss_kills", 0)))
	run.kill_levels = _resume_kill_levels(snap.get("kill_levels", {}))
	run.elite_kills = maxi(0, int(snap.get("elite_kills", 0)))
	run.chests = maxi(0, int(snap.get("chests", 0)))
	run.rerolls = maxi(0, int(snap.get("rerolls", 3)))
	run.revives = maxi(0, int(snap.get("revives", 0)))
	run.goal_bonus = maxi(0, int(snap.get("goal_bonus", 0)))
	run.flawless_t = maxf(0.0, float(snap.get("flawless_t", 0.0)))
	run.wave_elite_done = bool(snap.get("wave_elite_done", false))
	run.boss_spawned = bool(snap.get("boss_spawned", false))
	run.final_spawned = bool(snap.get("final_spawned", false))
	run.win = false
	run.started = true
	var difficulty := String(snap.get("difficulty", run.difficulty))
	run.difficulty = difficulty if Data.DIFFICULTIES.has(difficulty) else "normal"
	run.boss_phase_started = bool(snap.get("boss_phase_started",
		run.difficulty == Data.BOSS_MODE_ID and float(run.t) >= BOSS_RUSH_PREP_TIME))
	var goals := _resume_goals(snap.get("goals", []))
	run.goals = goals if not goals.is_empty() else pick_goals(3)

	player.level = maxi(1, int(snap.get("level", 1)))
	player.xp = maxf(0.0, float(snap.get("xp", 0.0)))
	player.xp_next = maxf(1.0, float(snap.get("xp_next", 7.0)))
	player.max_hp = maxf(1.0, float(snap.get("max_hp", player.max_hp)))
	player.hp = clampf(float(snap.get("hp", player.max_hp)), 1.0, player.max_hp)
	player.iframe = 1.5
	player.hurt_t = 0.0
	player.pending = 0
	player.shield = maxf(0.0, float(snap.get("shield", 0.0)))
	player.x = float(snap.get("px", 0.0))
	player.y = float(snap.get("py", 0.0))
	run.altar_revive_used = bool(snap.get("altar_revive_used", false))
	_resume_altars(snap.get("altars", []), float(snap.get("altar_next", 55.0)),
		float(snap.get("buff_t", 0.0)))
	var weapons := _resume_weapons(snap.get("weapons", []))
	if not weapons.is_empty():
		player.weapons = weapons
	player.passives = _resume_passives(snap.get("passives", {}))
	player.stats = _resume_stats(snap.get("stats", {}), player.stats)
	run.boss = null
	var boss_mode := String(run.difficulty) == Data.BOSS_MODE_ID
	# 新快照带有战场数据：照存档还原敌人与 BOSS 血量；旧快照没有敌人数据，退回“重打当前 BOSS”。
	var has_battle := typeof(snap.get("enemies", null)) == TYPE_ARRAY
	if has_battle:
		_resume_enemies(snap.get("enemies", []))
	elif bool(snap.get("boss_active", false)):
		if boss_mode:
			run.boss_phase_started = true
			run.boss_n = maxi(int(run.boss_kills), int(run.boss_n) - 1)
			run.boss_spawned = false
			run.final_spawned = false
		elif int(run.boss_n) >= 2:
			run.final_spawned = false
		else:
			run.boss_spawned = false
	next_elite = 38.0
	if boss_mode and bool(run.boss_phase_started):
		next_boss = clampf(float(snap.get("boss_delay", BOSS_RUSH_INTERVAL)), 0.0, BOSS_RUSH_INTERVAL)
	else:
		next_boss = BOSS_TIME
	# 相机与网格贴着玩家落点重建，避免续战首帧从原点甩镜头。
	cam = Vector2(float(player.x), float(player.y))
	camera.position = cam
	camera.offset = Vector2.ZERO
	_rebuild_grid()
	run.ach_applied = {"kills": run.kills, "boss": run.boss_kills, "elite": run.elite_kills,
		"gold": run.gold, "chest": run.chests, "goals": completed_goal_count()}
	state = "playing"
	stats_changed.emit()


func setup_network_test(roster: Dictionary, difficulty := "normal") -> void:
	view = get_viewport_rect().size
	network_test = true
	network_host = multiplayer.is_server()
	network_id = multiplayer.get_unique_id()
	network_players.clear()
	enemies.clear(); projs.clear(); ebullets.clear(); gems.clear()
	drops.clear(); parts.clear(); fxs.clear(); texts.clear(); decals.clear()
	choices.clear()
	eid = 1
	projectile_eid = 1
	bullet_eid = 1
	gem_eid = 1
	drop_eid = 1
	spawn_acc = 0.0
	next_elite = 38.0
	next_boss = 120.0
	snapshot_sequence = 0
	packet_tick = -1
	packet_parts.clear()
	var ids := roster.keys()
	ids.sort()
	var index := 0
	for id in ids:
		var info: Dictionary = roster[id]
		var char_id := String(info.get("char", "shadow"))
		var c: Dictionary = Data.CHARACTERS.get(char_id, Data.CHARACTERS["shadow"])
		var spawn_x := -90.0 if index == 0 else 90.0
		var pd := {
			"x": spawn_x, "y": 0.0, "tx": spawn_x, "ty": 0.0,
			"r": 15.0, "aim": 0.0, "facing": 1,
			"hp": float(c.hp), "max_hp": float(c.hp), "speed": float(c.speed),
			"level": 1, "xp": 0.0, "xp_next": 7.0, "gold": 0,
			"dash_t": 0.0, "dvx": 0.0, "dvy": 0.0, "dash_cd": 0.0, "dash_max": 3.4,
			"iframe": 0.0, "hurt_t": 0.0,
			"weapons": [{"id": c.weapon, "lv": 1, "t": 0.0, "ang": 0.0, "tick": 0.0, "t2": 0.0, "evo": false}],
			"passives": {}, "pending": 0, "rerolls": 3, "net_choices": [],
			"stats": {
				"dmg_mul": 1.0, "cd_mul": float(c.cd_mul), "area_mul": float(c.area_mul),
				"spd_mul": float(c.spd_mul), "magnet_mul": 1.0,
				"crit": 0.05, "crit_dmg": 1.6, "armor": 0.0, "luck": 0.0, "regen": 0.0,
			},
			"alive": true, "skin": String(info.get("skin", "classic")), "paused": false,
			"name": String(info.get("name", "玩家")), "char": char_id,
		}
		network_players[int(id)] = pd
		index += 1
	player = network_players[network_id]
	run = {"t": 0.0, "kills": 0, "gold": 0, "combo": 0, "combo_t": 0.0, "boss": null, "boss_n": 0, "revives": 0,
		"kill_levels": {}, "boss_kills": 0,
		"difficulty": String(difficulty) if Data.DIFFICULTIES.has(difficulty) else "normal", "goals": [], "goal_bonus": 0,
		"flawless_t": 0.0, "elite_kills": 0, "chests": 0, "win": false,
		"wave_elite_done": false, "boss_spawned": false, "final_spawned": false,
		"boss_phase_started": false}
	cam = Vector2(float(player.x), float(player.y))
	camera.position = cam
	camera.offset = Vector2.ZERO
	net_input_accum = 0.0
	net_snapshot_accum = 0.0
	net_local_paused = false
	state = "playing"
	stats_changed.emit()


# ============================ 难度 / 目标 ============================
func _diff() -> Dictionary:
	return Data.DIFFICULTIES.get(String(run.get("difficulty", "normal")), Data.DIFFICULTIES["normal"])


func _is_boss_mode() -> bool:
	return String(run.get("difficulty", "normal")) == Data.BOSS_MODE_ID


func _diff_gold(value: int) -> int:
	# 难度金币倍率 × 商店「贪婪」强化倍率。
	var mul := float(_diff().gold) * float(player.get("stats", {}).get("gold_mul", 1.0))
	return maxi(1, int(round(float(value) * mul)))


# 敌人攻击倍率：难度基础倍率 × 随时间成长的压迫感（普通为 0，困难/噩梦逐分钟递增）。
# 站桩不动时受到的连续接触伤害会越来越痛，逼玩家走位而不是靠无限成长硬吃。
func _enemy_damage_mul() -> float:
	var base := float(_diff().get("dmg", 1.0))
	var ramp := float(_diff().get("dmg_ramp", 0.0))
	return base * (1.0 + ramp * float(run.get("t", 0.0)) / 60.0)


# 刷怪速度倍率：高难度怪物更密，压缩发育空间。
func _diff_spawn() -> float:
	return maxf(0.1, float(_diff().get("spawn", 1.0)))


# 难度技能上限：高难度下武器/被动封顶，避免靠无限升级堆到无伤通关。
func _weapon_max(id: String) -> int:
	var base := int(Data.WEAPONS[id].max)
	var cap := int(_diff().get("weapon_cap", 0))
	return mini(base, cap) if cap > 0 else base


func _passive_max(id: String) -> int:
	var base := int(Data.PASSIVE[id].max)
	var cap := int(_diff().get("passive_cap", 0))
	return mini(base, cap) if cap > 0 else base


func pick_goals(count := 3) -> Array:
	var pool: Array = Data.GOAL_POOL.duplicate(true)
	var picked: Array = []
	while picked.size() < count and not pool.is_empty():
		var index := randi_range(0, pool.size() - 1)
		var goal: Dictionary = pool[index]
		picked.append({
			"id": String(goal.id), "kind": String(goal.kind), "target": int(goal.target),
			"text": String(goal.text), "gold": int(goal.gold),
			"cur": 0.0, "done": false, "failed": false,
		})
		pool.remove_at(index)
	return picked


func _update_goals(dt: float) -> void:
	if player.is_empty() or not run.has("goals"):
		return
	run.flawless_t = float(run.flawless_t) + dt
	for goal in run.goals:
		if bool(goal.done) or bool(goal.failed):
			continue
		var value := 0.0
		match String(goal.kind):
			"kills":
				value = float(run.kills)
			"flawless":
				value = float(run.flawless_t)
			"level_fast":
				value = float(player.level)
				if float(run.t) > GOAL_LEVEL_WINDOW and int(player.level) < int(goal.target):
					goal.failed = true
					continue
			"elite":
				value = float(run.elite_kills)
			"boss":
				value = float(run.boss_kills)
			"chest":
				value = float(run.chests)
			"gold":
				value = float(run.gold)
		goal.cur = value
		if value >= float(goal.target):
			goal.done = true
			run.rerolls = int(run.rerolls) + 1
			toast_requested.emit("目标完成 · %s · 重掷 +1" % String(goal.text))
			Audio.play("levelup")


func completed_goal_count() -> int:
	var total := 0
	for goal in run.get("goals", []):
		if bool(goal.get("done", false)):
			total += 1
	return total


func goal_bonus_gold() -> int:
	var total := 0
	for goal in run.get("goals", []):
		if bool(goal.get("done", false)):
			total += int(goal.get("gold", 0))
	return total


func _network_step(dt: float) -> void:
	run.t = float(run.t) + dt
	if network_host:
		for id in network_players.keys():
			var p: Dictionary = network_players[id]
			if not bool(p.alive):
				continue
			var direction := Vector2.ZERO
			if not bool(p.get("paused", false)):
				if int(id) == network_id:
					direction = _input_vec()
				else:
					var input: Dictionary = Net.remote_inputs.get(id, {})
					if not input.is_empty() and Time.get_ticks_msec() - int(input.get("stamp", 0)) < 300:
						direction = Vector2(float(input.x), float(input.y))
					if Net.dash_requests.has(id):
						var request_dir: Vector2 = Net.dash_requests[id]
						_network_dash(p, request_dir if request_dir != Vector2.ZERO else direction)
						Net.dash_requests.erase(id)
			_network_move_player(p, direction, dt)
		for id in network_players.keys():
			var p: Dictionary = network_players[id]
			if not bool(p.alive) or bool(p.get("paused", false)):
				continue
			player = p
			active_player_id = int(id)
			_update_weapons(dt)
		player = network_players[network_id]
		_rebuild_grid()
		_update_enemies(dt)
		_separate_enemies()
		_update_projectiles(dt)
		_update_bullets(dt)
		_network_update_pickups(dt)
		_network_director(dt)
		net_snapshot_accum += dt
		if net_snapshot_accum >= 0.05:
			net_snapshot_accum = 0.0
			_network_broadcast_snapshot()
	else:
		var blend := clampf(dt * 18.0, 0.0, 1.0)
		for id in network_players.keys():
			var p: Dictionary = network_players[id]
			p.x = lerpf(float(p.x), float(p.tx), blend)
			p.y = lerpf(float(p.y), float(p.ty), blend)
			p.dash_cd = maxf(0.0, float(p.dash_cd) - dt)
			if float(p.dash_t) > 0.0:
				p.dash_t = maxf(0.0, float(p.dash_t) - dt)
				if randf() < 0.8:
					_spawn_parts(float(p.x), float(p.y), Color("5fe3ff"), 1, 60.0)
		for e in enemies:
			e.x = lerpf(float(e.x), float(e.tx), blend)
			e.y = lerpf(float(e.y), float(e.ty), blend)
			e.flash = maxf(0.0, float(e.flash) - dt)
		for projectile in projs:
			projectile.x = lerpf(float(projectile.x), float(projectile.tx), blend)
			projectile.y = lerpf(float(projectile.y), float(projectile.ty), blend)
		for bullet in ebullets:
			bullet.x = lerpf(float(bullet.x), float(bullet.tx), blend)
			bullet.y = lerpf(float(bullet.y), float(bullet.ty), blend)
		for gem in gems:
			gem.x = lerpf(float(gem.x), float(gem.tx), blend)
			gem.y = lerpf(float(gem.y), float(gem.ty), blend)
		for drop in drops:
			drop.x = lerpf(float(drop.x), float(drop.tx), blend)
			drop.y = lerpf(float(drop.y), float(drop.ty), blend)
		net_input_accum += dt
		if net_input_accum >= 0.033:
			net_input_accum = 0.0
			Net.send_move_input(Vector2.ZERO if net_local_paused else _input_vec())
	_update_cosmetics(dt)
	_update_camera(dt)
	shake = maxf(0.0, shake - dt * 34.0)
	flash = maxf(0.0, flash - dt)
	camera.offset = Vector2(randf_range(-shake, shake), randf_range(-shake, shake))
	stats_changed.emit()


func set_network_paused(id: int, paused: bool) -> void:
	if not network_test or not network_players.has(id):
		return
	network_players[id].paused = paused
	if int(id) == network_id:
		net_local_paused = paused


func _nearest_network_player(x: float, y: float):
	var best = null
	var best_distance := INF
	for id in network_players.keys():
		var p: Dictionary = network_players[id]
		if not bool(p.alive) or bool(p.get("paused", false)):
			continue
		var distance := Vector2(float(p.x) - x, float(p.y) - y).length_squared()
		if distance < best_distance:
			best_distance = distance
			best = p
	return best


func _network_director(dt: float) -> void:
	var living: Array = []
	for id in network_players.keys():
		if bool(network_players[id].alive) and not bool(network_players[id].get("paused", false)):
			living.append(network_players[id])
	if living.is_empty():
		return
	next_elite -= dt
	if next_elite <= 0.0:
		next_elite = 38.0
		_spawn_elite(living[randi_range(0, living.size() - 1)])
		Audio.play("elite")
	next_boss -= dt
	if next_boss <= 0.0:
		if run.boss == null:
			next_boss = 120.0
			_spawn_boss(living[randi_range(0, living.size() - 1)])
		else:
			next_boss = 10.0
	spawn_acc += dt * (0.78 + float(run.t) * 0.030 + pow(float(run.t) / 60.0, 1.7) * 0.55) * 0.85 * _diff_spawn()
	while spawn_acc >= 1.0:
		spawn_acc -= 1.0
		if enemies.size() >= 150:
			return
		_spawn_around(_pick_type(), 1.0, living[randi_range(0, living.size() - 1)])


func _network_move_player(p: Dictionary, direction: Vector2, dt: float) -> void:
	if not bool(p.alive):
		return
	if direction != Vector2.ZERO:
		var speed := float(p.speed) * float(p.stats.spd_mul)
		p.x = float(p.x) + direction.x * speed * dt
		p.y = float(p.y) + direction.y * speed * dt
		p.aim = lerp_angle(float(p.aim), direction.angle(), clampf(dt * 14.0, 0.0, 1.0))
		p.facing = -1 if direction.x < 0.0 else 1
	if float(p.dash_t) > 0.0:
		p.dash_t = maxf(0.0, float(p.dash_t) - dt)
		p.x = float(p.x) + float(p.dvx) * dt
		p.y = float(p.y) + float(p.dvy) * dt
		if randf() < 0.8:
			_spawn_parts(float(p.x), float(p.y), Color("5fe3ff"), 1, 60.0)
	p.dash_cd = maxf(0.0, float(p.dash_cd) - dt)
	p.iframe = maxf(0.0, float(p.iframe) - dt)
	p.tx = p.x
	p.ty = p.y


func _network_dash(p: Dictionary, direction: Vector2) -> void:
	if float(p.dash_cd) > 0.0:
		return
	var v := direction
	if v == Vector2.ZERO:
		v = Vector2(cos(float(p.aim)), sin(float(p.aim)))
	p.dash_t = 0.17
	p.dvx = v.x * 1450.0
	p.dvy = v.y * 1450.0
	p.dash_cd = float(p.dash_max)
	p.iframe = 0.28
	_add_ring(float(p.x), float(p.y), 10.0, Color("5fe3ff"), 70.0, 0.28, 4.0)
	Audio.play("dash")


func _network_broadcast_snapshot() -> void:
	snapshot_sequence += 1
	var full := _network_snapshot()
	var packets: Array = [{"p": full.p, "kills": full.kills, "boss": full.boss, "kl": full.kl, "bk": full.bk}]
	var packet := {}
	var count := 0
	for section in ["e", "q", "b", "g", "d"]:
		if not packet.has(section):
			packet[section] = {}
		for id in full[section].keys():
			if count >= 18:
				packets.append(packet)
				packet = {section: {}}
				count = 0
			packet[section][id] = full[section][id]
			count += 1
	if not packet.is_empty():
		packets.append(packet)
	for i in range(packets.size()):
		packets[i]["tick"] = snapshot_sequence
		packets[i]["index"] = i
		packets[i]["count"] = packets.size()
		Net.broadcast_snapshot(packets[i])


func _network_snapshot() -> Dictionary:
	var snapshot := {"p": {}, "e": {}, "q": {}, "b": {}, "g": {}, "d": {}, "kills": int(run.kills), "boss": [],
		"kl": run.kill_levels.duplicate(), "bk": int(run.boss_kills)}
	for id in network_players.keys():
		var p: Dictionary = network_players[id]
		snapshot.p[id] = [p.x, p.y, p.aim, p.facing, p.dash_cd, p.dash_t, p.hp, p.max_hp, p.alive, p.xp, p.xp_next, p.level, p.gold]
	for e in enemies:
		if not e.dead:
			snapshot.e[e.id] = [e.type, e.x, e.y, e.hp, e.max_hp, e.r, e.flash, e.elite, e.boss]
	for p in projs:
		snapshot.q[p.net_id] = [p.kind, p.x, p.y, p.r, p.color, float(p.get("rot", p.get("spin", 0.0)))]
	for b in ebullets:
		snapshot.b[b.net_id] = [b.x, b.y, b.r]
	for g in gems:
		snapshot.g[g.net_id] = [g.x, g.y, g.v]
	for d in drops:
		snapshot.d[d.net_id] = [d.x, d.y, d.type]
	if run.boss != null and not bool(run.boss.dead):
		snapshot.boss = [run.boss.hp, run.boss.max_hp]
	return snapshot


func apply_network_snapshot(snapshot: Dictionary) -> void:
	if not network_test or network_host:
		return
	if snapshot.has("tick"):
		var tick := int(snapshot.tick)
		if tick < packet_tick:
			return
		if tick != packet_tick:
			packet_tick = tick
			packet_parts.clear()
		var index := int(snapshot.index)
		if packet_parts.has(index):
			return
		packet_parts[index] = snapshot
		var count := int(snapshot.count)
		if packet_parts.size() < count:
			return
		var merged := {}
		for i in range(count):
			if not packet_parts.has(i):
				return
			for key in packet_parts[i].keys():
				if key == "tick" or key == "index" or key == "count":
					continue
				var value = packet_parts[i][key]
				if value is Dictionary:
					if not merged.has(key):
						merged[key] = {}
					for entity_id in value.keys():
						merged[key][entity_id] = value[entity_id]
				else:
					merged[key] = value
		apply_network_snapshot(merged)
		return
	for id in snapshot.p.keys():
		if not network_players.has(id):
			continue
		var values: Array = snapshot.p[id]
		var p: Dictionary = network_players[id]
		p.tx = float(values[0])
		p.ty = float(values[1])
		p.aim = float(values[2])
		p.facing = int(values[3])
		p.dash_cd = float(values[4])
		var was_dashing := float(p.dash_t) > 0.0
		p.dash_t = float(values[5])
		p.hp = float(values[6])
		p.max_hp = float(values[7])
		p.alive = bool(values[8])
		p.xp = float(values[9])
		p.xp_next = float(values[10])
		p.level = int(values[11])
		p.gold = int(values[12])
		if not was_dashing and float(p.dash_t) > 0.0 and int(id) == network_id:
			Audio.play("dash")
	_sync_network_enemies(snapshot.e)
	_sync_network_projectiles(snapshot.q)
	_sync_network_bullets(snapshot.b)
	_sync_network_gems(snapshot.g)
	_sync_network_drops(snapshot.d)
	run.kills = int(snapshot.kills)
	run.kill_levels = snapshot.get("kl", {})
	run.boss_kills = int(snapshot.get("bk", 0))
	run.boss = {"hp": float(snapshot.boss[0]), "max_hp": float(snapshot.boss[1]), "dead": false} if not snapshot.boss.is_empty() else null


func _sync_network_enemies(states: Dictionary) -> void:
	for id in states.keys():
		var values: Array = states[id]
		var type := String(values[0])
		if not Data.ENEMIES.has(type):
			continue
		if not enemies.any(func(e): return int(e.id) == int(id)):
			var t: Dictionary = Data.ENEMIES[type]
			enemies.append({"id": int(id), "type": type, "x": float(values[1]), "y": float(values[2]),
				"tx": float(values[1]), "ty": float(values[2]), "color": t.color, "shape": t.shape, "dead": false})
		for e in enemies:
			if int(e.id) == int(id):
				e.tx = float(values[1]); e.ty = float(values[2])
				e.hp = float(values[3]); e.max_hp = float(values[4]); e.r = float(values[5])
				e.flash = float(values[6]); e.elite = bool(values[7]); e.boss = bool(values[8])
				break
	for i in range(enemies.size() - 1, -1, -1):
		if not states.has(enemies[i].id):
			enemies.remove_at(i)


func _sync_network_projectiles(states: Dictionary) -> void:
	for id in states.keys():
		var values: Array = states[id]
		if not projs.any(func(p): return int(p.net_id) == int(id)):
			projs.append({"net_id": int(id), "x": float(values[1]), "y": float(values[2]),
				"tx": float(values[1]), "ty": float(values[2])})
		for p in projs:
			if int(p.net_id) == int(id):
				p.kind = String(values[0]); p.tx = float(values[1]); p.ty = float(values[2])
				p.r = float(values[3]); p.color = values[4]; p.rot = float(values[5]); p.spin = float(values[5])
				break
	for i in range(projs.size() - 1, -1, -1):
		if not states.has(projs[i].net_id):
			projs.remove_at(i)


func _sync_network_bullets(states: Dictionary) -> void:
	for id in states.keys():
		var values: Array = states[id]
		if not ebullets.any(func(b): return int(b.net_id) == int(id)):
			ebullets.append({"net_id": int(id), "x": float(values[0]), "y": float(values[1]),
				"tx": float(values[0]), "ty": float(values[1]), "r": float(values[2])})
		for b in ebullets:
			if int(b.net_id) == int(id):
				b.tx = float(values[0]); b.ty = float(values[1]); b.r = float(values[2])
				break
	for i in range(ebullets.size() - 1, -1, -1):
		if not states.has(ebullets[i].net_id):
			ebullets.remove_at(i)


func _sync_network_gems(states: Dictionary) -> void:
	for id in states.keys():
		var values: Array = states[id]
		if not gems.any(func(g): return int(g.net_id) == int(id)):
			gems.append({"net_id": int(id), "x": float(values[0]), "y": float(values[1]),
				"tx": float(values[0]), "ty": float(values[1]), "ph": randf_range(0.0, TAU)})
		for g in gems:
			if int(g.net_id) == int(id):
				g.tx = float(values[0]); g.ty = float(values[1]); g.v = float(values[2])
				break
	for i in range(gems.size() - 1, -1, -1):
		if not states.has(gems[i].net_id):
			gems.remove_at(i)


func _sync_network_drops(states: Dictionary) -> void:
	for id in states.keys():
		var values: Array = states[id]
		if not drops.any(func(d): return int(d.net_id) == int(id)):
			drops.append({"net_id": int(id), "x": float(values[0]), "y": float(values[1]),
				"tx": float(values[0]), "ty": float(values[1]), "ph": randf_range(0.0, TAU)})
		for d in drops:
			if int(d.net_id) == int(id):
				d.tx = float(values[0]); d.ty = float(values[1]); d.type = String(values[2])
				break
	for i in range(drops.size() - 1, -1, -1):
		if not states.has(drops[i].net_id):
			drops.remove_at(i)


func apply_network_combat_event(kind: String, data: Dictionary) -> void:
	if not network_test or network_host:
		return
	match kind:
		"enemy_hit":
			_add_text(float(data.x), float(data.y), "%d" % int(data.dmg), Color("ffd766") if bool(data.crit) else Color("ffffff"), 18 if bool(data.crit) else 13)
			Audio.play("hit")
		"enemy_dead":
			_spawn_parts(float(data.x), float(data.y), data.color, 44 if bool(data.boss) else (18 if bool(data.elite) else 6), 460.0 if bool(data.boss) else 200.0)
			if decals.size() < 170:
				decals.append({"x": data.x, "y": data.y, "r": float(data.r) * 1.4, "color": data.color, "a": 0.06})
			Audio.play("kill")
		"player_hurt":
			_network_player_hurt_effect(int(data.id), float(data.x), float(data.y), int(data.dmg))
		"player_down":
			_add_text(float(data.x), float(data.y) - 34.0, "倒地", Color("ff5e78"), 20)
		"ring":
			_add_ring(float(data.x), float(data.y), float(data.r0), data.color, float(data.max_r), float(data.dur), float(data.w), String(data.get("icon", "")))
		"bolt":
			_add_bolt(float(data.x1), float(data.y1), float(data.x2), float(data.y2), data.color, String(data.get("icon", "")))
		"xp_pickup":
			_add_text(float(data.x), float(data.y) - 10.0, "+%d 经验" % int(data.v), Color("5fe3ff"), 12)
			if int(data.id) == network_id:
				Audio.play("pickup")
		"loadout":
			var pid := int(data.id)
			if network_players.has(pid):
				network_players[pid].weapons = data.weapons
				network_players[pid].passives = data.passives
				if pid == network_id:
					Audio.play("pickup")
		"gold_pickup":
			_add_text(float(data.x), float(data.y) - 10.0, "+%d 金币" % int(data.v), Color("ffc94d"), 12)
			var gold_pid := int(data.id)
			if network_players.has(gold_pid):
				network_players[gold_pid].gold = int(network_players[gold_pid].gold) + int(data.v)
			if gold_pid == network_id:
				Audio.play("coin")
		"heart_pickup":
			_add_text(float(data.x), float(data.y) - 10.0, "+%d 生命" % int(data.v), Color("7dff8a"), 13)
			if int(data.id) == network_id:
				Audio.play("heal")
		"chest_pickup":
			_add_text(float(data.x), float(data.y) - 10.0, "宝箱 +%d 金币" % int(data.v), Color("ffc94d"), 15)
			var chest_pid := int(data.id)
			if network_players.has(chest_pid):
				network_players[chest_pid].gold = int(network_players[chest_pid].gold) + int(data.v)
			if chest_pid == network_id:
				toast_requested.emit("宝箱 · 金币 +%d · 强化一次" % int(data.v))
				Audio.play("coin")
		"boss_spawn":
			toast_requested.emit("血月巨像 降临 · %d阶" % int(data.stage))
			Audio.play("boss")
		"boss_dead":
			shake = 16.0
			flash = 0.12
			toast_requested.emit("巨像崩解 · 血月退潮")
			Audio.play("bossdie")


func _network_update_pickups(dt: float) -> void:
	for i in range(gems.size() - 1, -1, -1):
		var g: Dictionary = gems[i]
		var target = null
		var nearest := INF
		var magnet := 0.0
		for id in network_players.keys():
			var p: Dictionary = network_players[id]
			if not bool(p.alive) or bool(p.get("paused", false)):
				continue
			var d := Vector2(float(g.x), float(g.y)).distance_to(Vector2(float(p.x), float(p.y)))
			if d < nearest:
				nearest = d
				target = p
				magnet = 78.0 * float(p.stats.magnet_mul) + 46.0
		if target == null:
			continue
		if nearest < magnet or bool(g.pull):
			g.pull = true
			var speed := 340.0 + (magnet - minf(magnet, nearest)) * 6.0
			var k := clampf(speed * dt / maxf(24.0, nearest), 0.0, 1.0)
			g.x = lerpf(float(g.x), float(target.x), k)
			g.y = lerpf(float(g.y), float(target.y), k)
		if nearest < float(target.r) + 14.0:
			var pid := _network_id_of(target)
			_network_gain_xp(target, float(g.v))
			_add_text(float(g.x), float(g.y) - 10.0, "+%d 经验" % int(g.v), Color("5fe3ff"), 12)
			if pid == network_id:
				Audio.play("pickup")
			Net.broadcast_combat_event("xp_pickup", {"id": pid, "x": g.x, "y": g.y, "v": int(g.v)})
			gems.remove_at(i)
	for i in range(drops.size() - 1, -1, -1):
		var dp: Dictionary = drops[i]
		dp.life = float(dp.life) - dt
		if float(dp.life) <= 0.0:
			drops.remove_at(i)
			continue
		var target = null
		var nearest := INF
		var magnet := 0.0
		for id in network_players.keys():
			var p: Dictionary = network_players[id]
			if not bool(p.alive) or bool(p.get("paused", false)):
				continue
			var d := Vector2(float(dp.x), float(dp.y)).distance_to(Vector2(float(p.x), float(p.y)))
			if d < nearest:
				nearest = d
				target = p
				magnet = 78.0 * float(p.stats.magnet_mul) + 46.0
		if target == null:
			continue
		if nearest < magnet or bool(dp.pull):
			dp.pull = true
			var k := clampf(dt * 4.0, 0.0, 1.0)
			dp.x = lerpf(float(dp.x), float(target.x), k)
			dp.y = lerpf(float(dp.y), float(target.y), k)
		if nearest >= float(target.r) + 18.0:
			continue
		var pid := _network_id_of(target)
		match String(dp.type):
			"gold":
				var value := randi_range(3, 9)
				target.gold = int(target.gold) + value
				_add_text(float(dp.x), float(dp.y) - 10.0, "+%d 金币" % value, Color("ffc94d"), 12)
				Net.broadcast_combat_event("gold_pickup", {"id": pid, "x": dp.x, "y": dp.y, "v": value})
				if pid == network_id:
					Audio.play("coin")
			"heart":
				var old_hp := float(target.hp)
				target.hp = minf(float(target.max_hp), old_hp + float(target.max_hp) * 0.18)
				var healed := int(round(float(target.hp) - old_hp))
				_add_text(float(dp.x), float(dp.y) - 10.0, "+%d 生命" % healed, Color("7dff8a"), 13)
				Net.broadcast_combat_event("heart_pickup", {"id": pid, "x": dp.x, "y": dp.y, "v": healed})
				if pid == network_id:
					Audio.play("heal")
			"chest":
				var chest_gold := randi_range(28, 55)
				target.gold = int(target.gold) + chest_gold
				target.hp = minf(float(target.max_hp), float(target.hp) + float(target.max_hp) * 0.25)
				target.pending = int(target.pending) + 1
				_add_text(float(dp.x), float(dp.y) - 10.0, "宝箱 +%d 金币" % chest_gold, Color("ffc94d"), 15)
				Net.broadcast_combat_event("chest_pickup", {"id": pid, "x": dp.x, "y": dp.y, "v": chest_gold})
				if pid == network_id:
					Audio.play("coin")
				if target.net_choices.is_empty():
					_network_offer(pid)
		drops.remove_at(i)


func _network_gain_xp(p: Dictionary, value: float) -> void:
	p.xp = float(p.xp) + value
	while float(p.xp) >= float(p.xp_next):
		p.xp = float(p.xp) - float(p.xp_next)
		p.level = int(p.level) + 1
		p.xp_next = floorf(7.0 + float(p.level) * 3.1 + pow(float(p.level), 1.42))
		p.pending = int(p.pending) + 1
		p.hp = minf(float(p.max_hp), float(p.hp) + float(p.max_hp) * 0.06)
	var pid := _network_id_of(p)
	if int(p.pending) > 0 and bool(p.alive) and p.net_choices.is_empty():
		_network_offer(pid)


func _network_offer(peer_id: int) -> void:
	if not network_players.has(peer_id):
		return
	var p: Dictionary = network_players[peer_id]
	var previous_player := player
	var previous_choices := choices
	player = p
	var generated := build_choices()
	p.net_choices = generated
	player = previous_player
	choices = previous_choices
	Net.send_level_offer(peer_id, generated, int(p.rerolls))


func network_apply_choice(peer_id: int, index: int) -> void:
	if not network_host or not network_players.has(peer_id):
		return
	var p: Dictionary = network_players[peer_id]
	if int(p.pending) <= 0 or index < 0 or index >= p.net_choices.size():
		return
	var previous_player := player
	var previous_choices := choices
	player = p
	choices = p.net_choices
	var more := apply_choice(index)
	p.net_choices = choices
	player = previous_player
	choices = previous_choices
	_network_broadcast_loadout(peer_id)
	if more:
		Net.send_level_offer(peer_id, p.net_choices, int(p.rerolls))
	else:
		p.net_choices = []
		Net.send_level_close(peer_id)


func network_reroll(peer_id: int) -> void:
	if not network_host or not network_players.has(peer_id):
		return
	var p: Dictionary = network_players[peer_id]
	if int(p.pending) <= 0 or int(p.rerolls) <= 0:
		return
	p.rerolls = int(p.rerolls) - 1
	_network_offer(peer_id)


func _network_broadcast_loadout(peer_id: int) -> void:
	var p: Dictionary = network_players[peer_id]
	var weapons: Array = []
	for w in p.weapons:
		weapons.append({"id": w.id, "lv": int(w.lv), "evo": bool(w.evo)})
	Net.broadcast_combat_event("loadout", {"id": peer_id, "weapons": weapons, "passives": p.passives.duplicate()})


func _step(dt: float) -> void:
	_update_player(dt)
	_update_weapons(dt)
	_rebuild_grid()
	_update_enemies(dt)
	_separate_enemies()
	_update_projectiles(dt)
	_update_bullets(dt)
	_update_pickups(dt)
	_update_altars(dt)
	_update_goals(dt)
	_update_cosmetics(dt)
	_update_director(dt)
	_update_camera(dt)
	shake = maxf(0.0, shake - dt * 34.0)
	flash = maxf(0.0, flash - dt)
	camera.offset = Vector2(randf_range(-shake, shake), randf_range(-shake, shake))
	stats_changed.emit()


# ============================ 输入 / 玩家 ============================
func _input_vec() -> Vector2:
	var v := Vector2.ZERO
	if Input.is_key_pressed(KEY_A) or Input.is_key_pressed(KEY_LEFT):
		v.x -= 1.0
	if Input.is_key_pressed(KEY_D) or Input.is_key_pressed(KEY_RIGHT):
		v.x += 1.0
	if Input.is_key_pressed(KEY_W) or Input.is_key_pressed(KEY_UP):
		v.y -= 1.0
	if Input.is_key_pressed(KEY_S) or Input.is_key_pressed(KEY_DOWN):
		v.y += 1.0
	return v.normalized()


func _update_player(dt: float) -> void:
	var v := _input_vec()
	if v != Vector2.ZERO:
		var sp: float = float(player.speed) * float(player.stats.spd_mul)
		player.x += v.x * sp * dt
		player.y += v.y * sp * dt
		player.aim = lerp_angle(player.aim, v.angle(), clampf(dt * 14.0, 0.0, 1.0))
		player.facing = -1 if v.x < 0.0 else 1
	if player.dash_t > 0.0:
		player.dash_t -= dt
		player.x += player.dvx * dt
		player.y += player.dvy * dt
		if randf() < 0.8:
			_spawn_parts(player.x, player.y, Color("5fe3ff"), 1, 60.0)
	player.dash_cd = maxf(0.0, player.dash_cd - dt)
	player.iframe = maxf(0.0, player.iframe - dt)
	player.hurt_t = maxf(0.0, player.hurt_t - dt * 1.6)
	if float(player.stats.regen) > 0.0:
		player.hp = minf(player.max_hp, player.hp + float(player.stats.regen) * dt)
	# 低血量警告：HP 首次跌破 30% 播放心跳警示，回升后重新武装。
	if bool(player.alive):
		if float(player.hp) <= float(player.max_hp) * 0.3:
			if not bool(run.get("lowhp_played", false)):
				run.lowhp_played = true
				Audio.play("lowhp")
		elif bool(run.get("lowhp_played", false)):
			run.lowhp_played = false
	if run.combo_t > 0.0:
		run.combo_t -= dt
		if run.combo_t <= 0.0:
			run.combo = 0


func _do_dash(dir := Vector2.ZERO) -> void:
	if float(player.dash_cd) > 0.0:
		return
	var v: Vector2 = dir if dir != Vector2.ZERO else _input_vec()
	if v == Vector2.ZERO:
		v = Vector2(cos(player.aim), sin(player.aim))
	player.dash_t = 0.17
	player.dvx = v.x * 1450.0
	player.dvy = v.y * 1450.0
	player.dash_cd = player.dash_max
	player.iframe = maxf(float(player.iframe), 0.28)
	Audio.play("dash")
	_add_ring(player.x, player.y, 10.0, Color("5fe3ff"), 70.0, 0.28, 4.0)


func _damage_player(raw: float, target := {}) -> void:
	var p: Dictionary = player if target.is_empty() else target
	if network_test and bool(p.get("paused", false)):
		return
	if float(p.iframe) > 0.0 or state != "playing" or not bool(p.alive):
		return
	# 护甲按难度打折：噩梦/挑战里堆满护甲也无法把伤害压到 1 点。
	var armor_now := float(p.stats.armor) * float(_diff().get("armor", 1.0))
	var dmg := maxf(1.0, round(raw * _enemy_damage_mul() - armor_now))
	# 能量护盾（开局补给）：优先吸收伤害，完全吸收时不掉血也不破防。
	var shield_left := float(p.get("shield", 0.0))
	if shield_left > 0.0:
		var absorbed := minf(shield_left, dmg)
		p.shield = shield_left - absorbed
		dmg -= absorbed
		if dmg <= 0.0:
			p.iframe = 0.5
			p.hurt_t = 0.3
			_add_text(float(p.x), float(p.y) - 26.0, Locale.t("盾 -%d") % int(round(absorbed)), Color("5fe3ff"), 15)
			return
	p.hp = float(p.hp) - dmg
	p.iframe = 0.8
	p.hurt_t = 0.42
	if network_test:
		var pid := _network_id_of(p)
		_network_player_hurt_effect(pid, float(p.x), float(p.y), int(dmg))
		Net.broadcast_combat_event("player_hurt", {"id": pid, "x": p.x, "y": p.y, "dmg": int(dmg)})
		if float(p.hp) <= 0.0:
			_network_player_down(p)
		return
	player = p
	run.flawless_t = 0.0
	shake = maxf(shake, 7.0)
	_add_text(p.x, p.y - 26.0, "-%d" % int(dmg), Color("ff5e78"), 16)
	_spawn_parts(p.x, p.y, Color("ff2f52"), 8, 180.0)
	Audio.play("hurt")
	if float(p.hp) <= 0.0:
		_player_down()


func _network_id_of(p: Dictionary) -> int:
	for id in network_players.keys():
		if network_players[id] == p:
			return int(id)
	return network_id


func _network_player_hurt_effect(pid: int, x: float, y: float, dmg: int) -> void:
	_add_text(x, y - 26.0, "-%d" % dmg, Color("ff5e78"), 16)
	_spawn_parts(x, y, Color("ff2f52"), 8, 180.0)
	if pid == network_id:
		shake = maxf(shake, 7.0)
		Audio.play("hurt")


func _network_player_down(p: Dictionary) -> void:
	p.hp = 0.0
	p.alive = false
	p.pending = 0
	p.net_choices = []
	var pid := _network_id_of(p)
	Net.send_level_close(pid)
	_add_text(float(p.x), float(p.y) - 34.0, "倒地", Color("ff5e78"), 20)
	Net.broadcast_combat_event("player_down", {"id": pid, "x": p.x, "y": p.y})
	for id in network_players.keys():
		if bool(network_players[id].alive):
			return
	Net.call_deferred("finish_test", "全员倒地，双人战斗测试结束")


func _player_down() -> void:
	if int(run.revives) > 0:
		run.revives = int(run.revives) - 1
		player.hp = player.max_hp * 0.6
		player.iframe = 2.2
		_area_damage(player.x, player.y, 460.0, 140.0, {"knock": 260.0})
		_add_ring(player.x, player.y, 20.0, Color("5fe3ff"), 620.0, 0.7, 8.0)
		_spawn_parts(player.x, player.y, Color("5fe3ff"), 30, 420.0)
		shake = 14.0
		toast_requested.emit("回魂 · 尚可一战")
		Audio.play("evolve")
		return
	player.hp = 0.0
	_end_run()


func _end_run() -> void:
	state = "dead"
	run.started = false
	run.win = false
	check_achievements_now()
	run_ended.emit()


func _win_run() -> void:
	if state != "playing":
		return
	state = "won"
	run.started = false
	run.win = true
	run.boss = null
	toast_requested.emit("血月退潮 · 通关")
	Audio.play("evolve")
	check_achievements_now()
	run_ended.emit()


func _gain_xp(v: float) -> void:
	player.xp += v * float(player.stats.get("xp_mul", 1.0))
	while player.xp >= player.xp_next:
		player.xp -= player.xp_next
		player.level += 1
		player.xp_next = floorf(7.0 + float(player.level) * 3.1 + pow(float(player.level), 1.42))
		player.pending += 1
		player.hp = minf(player.max_hp, player.hp + player.max_hp * 0.06)
	if int(player.pending) > 0 and state == "playing":
		_open_level_up()


# ============================ 成就 ============================
func _achievement_metrics() -> Dictionary:
	var evolved := 0
	for w in player.weapons:
		if bool(w.get("evo", false)):
			evolved += 1
	return {
		"kills": int(run.kills), "survive": float(run.t), "level": int(player.level),
		"gold": int(run.gold), "elite": int(run.elite_kills), "chest": int(run.chests),
		"goals": completed_goal_count(), "boss": int(run.boss_kills),
		"evolve": evolved, "win": 1 if bool(run.get("win", false)) else 0,
	}


func _update_achievements(dt: float) -> void:
	if network_test or state != "playing" or player.is_empty():
		return
	ach_check_t -= dt
	if ach_check_t > 0.0:
		return
	ach_check_t = 0.5
	check_achievements_now()


func check_achievements_now() -> void:
	if network_test or player.is_empty():
		return
	var metrics := _achievement_metrics()
	var deltas := {}
	var applied_map: Dictionary = run.get("ach_applied", {})
	for kind in ["kills", "boss", "elite", "gold", "chest", "goals", "win"]:
		var current := float(metrics.get(kind, 0.0))
		var applied := float(applied_map.get(kind, 0.0))
		deltas[kind] = maxf(0.0, current - applied)
		applied_map[kind] = current
	run.ach_applied = applied_map
	var unlocked := Save.progress_achievements(String(run.get("difficulty", "normal")), metrics, deltas)
	if not unlocked.is_empty():
		achievements_unlocked.emit(unlocked)


# ============================ 空间网格 ============================
func _rebuild_grid() -> void:
	grid.clear()
	for e in enemies:
		if e.dead:
			continue
		var key := Vector2i(int(floor(e.x / GRID)), int(floor(e.y / GRID)))
		if grid.has(key):
			grid[key].append(e)
		else:
			grid[key] = [e]


func _query(x: float, y: float, r: float) -> Array:
	var out: Array = []
	var x0 := int(floor((x - r) / GRID))
	var x1 := int(floor((x + r) / GRID))
	var y0 := int(floor((y - r) / GRID))
	var y1 := int(floor((y + r) / GRID))
	for cx in range(x0, x1 + 1):
		for cy in range(y0, y1 + 1):
			var key := Vector2i(cx, cy)
			if grid.has(key):
				out.append_array(grid[key])
	return out


func _nearest_enemy(x: float, y: float, rng: float, seen: Dictionary = {}) -> Variant:
	var best = null
	var bd := rng * rng
	for e in enemies:
		if e.dead or seen.has(e.id):
			continue
		var dx: float = e.x - x
		var dy: float = e.y - y
		var d := dx * dx + dy * dy
		if d < bd:
			bd = d
			best = e
	return best


# ============================ 伤害 ============================
func _hit_enemy(e: Dictionary, base: float, opt: Dictionary = {}) -> void:
	if e.dead:
		return
	var dmg: float = base * float(player.stats.dmg_mul)
	# 月怒（血月祭坛临时增益）期间伤害放大。
	if float(run.get("buff_t", 0.0)) > 0.0:
		dmg *= 1.3
	var crit := randf() < float(player.stats.crit)
	if crit:
		dmg *= float(player.stats.crit_dmg)
	dmg = maxf(1.0, round(dmg))
	e.hp -= dmg
	e.flash = 0.1
	if opt.has("slow"):
		e.slow_t = maxf(float(e.slow_t), float(opt.slow))
		e.slow_mul = 0.45
	if opt.has("knock"):
		var a := atan2(e.y - player.y, e.x - player.x)
		e.kx += cos(a) * float(opt.knock)
		e.ky += sin(a) * float(opt.knock)
	_add_text(e.x, e.y - e.r - 2.0, "%d" % int(dmg), Color("ffd766") if crit else Color("ffffff"), 18 if crit else 13)
	Audio.play("crit" if crit else "hit")
	if network_test:
		Net.broadcast_combat_event("enemy_hit", {"x": e.x, "y": e.y - float(e.r) - 2.0, "dmg": int(dmg), "crit": crit})
	if e.hp <= 0.0:
		_kill_enemy(e)


func _area_damage(x: float, y: float, r: float, base: float, opt: Dictionary = {}) -> void:
	var cands := _query(x, y, r)
	for e in cands:
		if e.dead:
			continue
		var dx: float = e.x - x
		var dy: float = e.y - y
		var rr := r + float(e.r)
		if dx * dx + dy * dy <= rr * rr:
			_hit_enemy(e, base, opt)


# 怪物等级：每存活 60 秒提升一级，用于作战记录的等级分布。
func _monster_level() -> int:
	return clampi(1 + int(float(run.get("t", 0.0)) / 60.0), 1, 99)


func _kill_enemy(e: Dictionary) -> void:
	if e.dead:
		return
	e.dead = true
	run.kills = int(run.kills) + 1
	_release_stored_xp()
	# 作战记录：按击杀时刻的怪物等级累计分布，并统计 BOSS 击杀次数。
	var kill_level := _monster_level()
	run.kill_levels[kill_level] = int(run.kill_levels.get(kill_level, 0)) + 1
	if bool(e.boss):
		run.boss_kills = int(run.boss_kills) + 1
	elif bool(e.get("elite", false)) and run.has("elite_kills"):
		run.elite_kills = int(run.elite_kills) + 1
	run.combo = int(run.combo) + 1
	run.combo_t = 1.6
	_spawn_parts(e.x, e.y, e.color, 44 if e.boss else (18 if e.elite else 6), 460.0 if e.boss else 200.0)
	if decals.size() < 170:
		decals.append({"x": e.x + randf_range(-4, 4), "y": e.y + randf_range(-4, 4),
			"r": e.r * randf_range(1.0, 1.7), "color": e.color, "a": randf_range(0.03, 0.08)})
	Audio.play("kill")
	# 精英击杀给一次极轻的推近，强化“处理掉硬目标”的手感。
	if bool(e.get("elite", false)):
		zoom_pulse = 0.012
	if network_test:
		_spawn_gem(float(e.x), float(e.y), float(e.xp))
		if e.boss:
			run.boss = null
			shake = 16.0
			flash = 0.12
			for i in 30:
				_spawn_gem(float(e.x) + randf_range(-90, 90), float(e.y) + randf_range(-90, 90), 4)
			for i in 40:
				_spawn_drop(float(e.x) + randf_range(-80, 80), float(e.y) + randf_range(-80, 80), "gold")
			_spawn_drop(float(e.x), float(e.y), "chest")
			_add_ring(float(e.x), float(e.y), 20.0, Color("ff2f52"), 520.0, 0.8, 8.0)
			toast_requested.emit("巨像崩解 · 血月退潮")
			Audio.play("bossdie")
			Net.broadcast_combat_event("boss_dead", {"x": e.x, "y": e.y})
		elif e.elite:
			for i in 6:
				_spawn_gem(float(e.x) + randf_range(-40, 40), float(e.y) + randf_range(-40, 40), 3)
			for i in 5:
				_spawn_drop(float(e.x) + randf_range(-30, 30), float(e.y) + randf_range(-30, 30), "gold")
			_spawn_drop(float(e.x), float(e.y), "chest")
		elif randf() < 0.05 + float(player.stats.luck) * 0.01:
			_spawn_drop(float(e.x), float(e.y), "gold" if randf() < 0.82 else "heart")
		Net.broadcast_combat_event("enemy_dead", {"x": e.x, "y": e.y, "r": e.r, "color": e.color, "elite": e.elite, "boss": e.boss})
		return

	if e.boss:
		if run.boss == e:
			run.boss = null
		shake = 16.0
		flash = 0.12
		for i in 30:
			_spawn_gem(e.x + randf_range(-90, 90), e.y + randf_range(-90, 90), 4)
		for i in 40:
			_spawn_drop(e.x + randf_range(-80, 80), e.y + randf_range(-80, 80), "gold")
		_spawn_drop(e.x, e.y, "chest")
		_add_ring(e.x, e.y, 20.0, Color("ff2f52"), 520.0, 0.8, 8.0)
		Audio.play("bossdie")
		if bool(e.get("final", false)):
			_win_run()
		elif _is_boss_mode():
			next_boss = BOSS_RUSH_INTERVAL
			toast_requested.emit(Locale.t("巨像崩解 · BOSS %d/%d") % [int(run.boss_kills), BOSS_RUSH_TOTAL])
		else:
			toast_requested.emit("巨像崩解 · 血月退潮")
	elif e.elite:
		for i in 6:
			_spawn_gem(e.x + randf_range(-40, 40), e.y + randf_range(-40, 40), 3)
		for i in 5:
			_spawn_drop(e.x + randf_range(-30, 30), e.y + randf_range(-30, 30), "gold")
		_spawn_drop(e.x, e.y, "chest")
	else:
		if e.type == "splitter" and float(e.r) > 10.0:
			for i in 2:
				var c = _spawn_enemy("crawler", e.x + randf_range(-16, 16), e.y + randf_range(-16, 16),
					{"hp": float(e.max_hp) * 0.22, "scale": 0.95})
				if c != null:
					c.color = Color("7dff8a")
			Audio.play("split")
		if randf() < 0.92:
			_spawn_gem(e.x, e.y, float(e.xp))
		if randf() < 0.05 + float(player.stats.luck) * 0.01:
			_spawn_drop(e.x, e.y, "gold" if randf() < 0.82 else "heart")


# ============================ 武器 ============================
func _update_weapons(dt: float) -> void:
	for w in player.weapons:
		if w.evo:
			_evo_update(w, dt)
			continue
		if w.id == "orbit":
			_orbit_update(w, dt)
			continue
		w.t -= dt
		if w.t <= 0.0:
			w.t = Data.weapon_cd(w.id, int(w.lv)) * float(player.stats.cd_mul)
			_fire(w)


func _fire(w: Dictionary) -> void:
	var lv := int(w.lv)
	match String(w.id):
		"blade":
			var n := 1 + int((lv - 1) / 2)
			var t = _nearest_enemy(player.x, player.y, 760.0)
			var base: float = atan2(t.y - player.y, t.x - player.x) if t != null else float(player.aim)
			for i in n:
				var a := base + (i - (n - 1) * 0.5) * 0.15
				_spawn_proj({
					"kind": "blade", "x": player.x, "y": player.y,
					"vx": cos(a) * 640.0, "vy": sin(a) * 640.0,
					"dmg": 14.0 + lv * 3.5, "r": 8.0, "pierce": int(lv / 3),
					"life": 1.05, "color": Color("8fd7ff"), "rot": a, "hit": {},
				})
			Audio.play("shoot")
		"spark":
			var r: float = (92.0 + lv * 13.0) * float(player.stats.area_mul)
			_area_damage(player.x, player.y, r, 9.0 + lv * 4.2, {"knock": 70.0})
			_add_ring(player.x, player.y, r * 0.3, Color("ffb04d"), r * 2.3, 0.34, 5.0, "spark")
			Audio.play("boom")
		"thunder":
			var n2 := 1 + int(lv / 3)
			for i in n2:
				var e = _nearest_enemy(player.x, player.y, 540.0)
				var tx: float = e.x + randf_range(-24, 24) if e != null else player.x + randf_range(-150, 150)
				var ty: float = e.y + randf_range(-24, 24) if e != null else player.y + randf_range(-150, 150)
				_add_bolt(tx, ty - 320.0, tx, ty, Color("c9a7ff"), "thunder")
				_area_damage(tx, ty, (46.0 + lv * 4.0) * float(player.stats.area_mul), 22.0 + lv * 6.5)
				_add_ring(tx, ty, 8.0, Color("c9a7ff"), (46.0 + lv * 4.0) * float(player.stats.area_mul), 0.28, 3.0, "thunder")
			Audio.play("shoot")
		"boomerang":
			var n3 := 1 + int((lv - 1) / 2)
			for i in n3:
				var a2: float = float(player.aim) + (i - (n3 - 1) * 0.5) * 0.55
				_spawn_proj({
					"kind": "boomerang", "x": player.x, "y": player.y,
					"vx": cos(a2) * 540.0, "vy": sin(a2) * 540.0,
					"dmg": 15.0 + lv * 4.2, "r": 12.0, "pierce": 99,
					"life": 1.6, "color": Color("7dff8a"), "spin": 0.0, "out_t": 0.46, "hit": {},
				})
			Audio.play("shoot")
		"missile":
			var n4 := 1 + int((lv - 1) / 2)
			for i in n4:
				var a3: float = float(player.aim) + randf_range(-0.7, 0.7)
				_spawn_proj({
					"kind": "missile", "x": player.x, "y": player.y,
					"vx": cos(a3) * 380.0, "vy": sin(a3) * 380.0,
					"dmg": 24.0 + lv * 6.0, "r": 9.0, "pierce": 1,
					"life": 2.8, "color": Color("ffc94d"), "target": null,
					"splash": 66.0 + lv * 4.0, "hit": {},
				})
			Audio.play("shoot")


func _orbit_update(w: Dictionary, dt: float) -> void:
	var n := 1 + int(int(w.lv) / 2)
	var rad: float = (86.0 + int(w.lv) * 5.0) * float(player.stats.area_mul)
	w.ang = float(w.ang) + dt * 2.2
	w.tick = float(w.tick) - dt
	if float(w.tick) <= 0.0:
		w.tick = 0.34
		for i in n:
			var a: float = float(w.ang) + i * TAU / n
			_area_damage(player.x + cos(a) * rad, player.y + sin(a) * rad,
				17.0 * float(player.stats.area_mul), 8.0 + int(w.lv) * 3.0)


func _evo_update(w: Dictionary, dt: float) -> void:
	var lv := int(w.lv)
	match String(w.id):
		"blade":
			var n := 6
			var rad: float = 120.0 * float(player.stats.area_mul)
			w.ang = float(w.ang) + dt * 4.3
			w.tick = float(w.tick) - dt
			if float(w.tick) <= 0.0:
				w.tick = 0.2
				for i in n:
					var a: float = float(w.ang) + i * TAU / n
					_area_damage(player.x + cos(a) * rad, player.y + sin(a) * rad,
						27.0 * float(player.stats.area_mul), 26.0 + lv * 3.6, {"knock": 60.0})
		"spark":
			var rad2: float = 215.0 * float(player.stats.area_mul)
			w.tick = float(w.tick) - dt
			if float(w.tick) <= 0.0:
				w.tick = 0.24
				_area_damage(player.x, player.y, rad2, 16.0 + lv * 3.4, {"slow": 0.5})
			w.t2 = float(w.t2) - dt
			if float(w.t2) <= 0.0:
				w.t2 = 1.3
				_add_ring(player.x, player.y, rad2 * 0.45, Color("ffb04d"), rad2 * 1.2, 0.42, 6.0, "spark")
				_area_damage(player.x, player.y, rad2 * 0.82, 30.0 + lv * 5.0, {"knock": 150.0})
		"thunder":
			w.t = float(w.t) - dt
			if float(w.t) > 0.0:
				return
			w.t = 1.15
			for k in 3:
				var e = _nearest_enemy(player.x + randf_range(-180, 180), player.y + randf_range(-180, 180), 600.0)
				if e == null:
					continue
				var px: float = e.x
				var py: float = e.y
				var dmg: float = 34.0 + lv * 7.0
				var seen := {}
				for c in 4:
					if e == null:
						break
					_add_bolt(px, py, e.x, e.y, Color("c9a7ff"), "thunder")
					_area_damage(e.x, e.y, 62.0, dmg)
					seen[e.id] = true
					dmg *= 0.86
					px = e.x
					py = e.y
					e = _nearest_enemy(px, py, 260.0, seen)
				_add_ring(px, py, 10.0, Color("c9a7ff"), 70.0, 0.3, 3.0, "thunder")
			Audio.play("shoot")
		"boomerang":
			w.t = float(w.t) - dt
			if float(w.t) > 0.0:
				return
			w.t = 0.78
			for i in 4:
				var a2: float = float(player.aim) + i * TAU / 4.0
				_spawn_proj({
					"kind": "boomerang", "x": player.x, "y": player.y,
					"vx": cos(a2) * 660.0, "vy": sin(a2) * 660.0,
					"dmg": 38.0 + lv * 6.0, "r": 16.0, "pierce": 99,
					"life": 2.0, "color": Color("b6ff9a"), "spin": 0.0, "out_t": 0.55, "hit": {},
				})
			Audio.play("shoot")
		"orbit":
			var n2 := 7
			var rad3: float = 140.0 * float(player.stats.area_mul)
			w.ang = float(w.ang) + dt * 3.0
			w.tick = float(w.tick) - dt
			if float(w.tick) <= 0.0:
				w.tick = 0.18
				for i in n2:
					var a3: float = float(w.ang) + i * TAU / n2
					_area_damage(player.x + cos(a3) * rad3, player.y + sin(a3) * rad3,
						26.0 * float(player.stats.area_mul), 18.0 + lv * 4.0, {"slow": 0.8})
		"missile":
			w.t = float(w.t) - dt
			if float(w.t) > 0.0:
				return
			w.t = 1.3
			for i in 6:
				var e2 = _nearest_enemy(player.x, player.y, 720.0)
				var tx: float = e2.x + randf_range(-60, 60) if e2 != null else player.x + randf_range(-260, 260)
				var ty: float = e2.y + randf_range(-60, 60) if e2 != null else player.y + randf_range(-260, 260)
				_add_bolt(tx, ty - 420.0, tx, ty, Color("ffc94d"), "missile")
				_area_damage(tx, ty, 96.0, 55.0 + lv * 9.0, {"knock": 100.0})
				_add_ring(tx, ty, 12.0, Color("ffc94d"), 110.0, 0.32, 5.0, "missile")
			shake = maxf(shake, 5.0)
			Audio.play("boom")


# ============================ 敌人 ============================
func _spawn_enemy(type: String, x: float, y: float, opts: Dictionary = {}) -> Variant:
	if enemies.size() > 420:
		return null
	var t: Dictionary = Data.ENEMIES[type]
	var scale_f: float = float(opts.get("scale", 1.0))
	var hp: float = float(opts.get("hp", float(t.hp) * Data.hp_scale(float(run.t)) * float(_diff().hp)))
	var e := {
		"id": eid, "type": type, "x": x, "y": y, "r": float(t.r) * scale_f,
		"hp": hp, "max_hp": hp,
		"speed": float(t.speed) * randf_range(0.94, 1.07) * float(opts.get("speed_mul", 1.0)) * float(_diff().speed),
		"dmg": float(t.dmg), "color": t.color, "xp": float(t.xp),
		"flash": 0.0, "kx": 0.0, "ky": 0.0, "touch_cd": 0.0,
		"slow_t": 0.0, "slow_mul": 1.0,
		"atk_cd": randf_range(0.8, 2.4), "charge_t": 0.0, "cvx": 0.0, "cvy": 0.0,
		"elite": bool(opts.get("elite", false)), "boss": bool(opts.get("boss", false)),
		"shape": t.shape, "dead": false,
	}
	eid += 1
	enemies.append(e)
	return e


func _update_enemies(dt: float) -> void:
	for i in range(enemies.size() - 1, -1, -1):
		var e: Dictionary = enemies[i]
		if e.dead:
			enemies.remove_at(i)
			continue
		e.flash = float(e.flash) - dt
		if float(e.slow_t) > 0.0:
			e.slow_t = float(e.slow_t) - dt
			if float(e.slow_t) <= 0.0:
				e.slow_mul = 1.0

		var target: Dictionary = _nearest_network_player(float(e.x), float(e.y)) if network_test else player
		if target == null:
			continue
		var dx: float = float(target.x) - float(e.x)
		var dy: float = float(target.y) - float(e.y)
		var d: float = maxf(sqrt(dx * dx + dy * dy), 1.0)
		dx /= d
		dy /= d
		var spd: float = float(e.speed) * (float(e.slow_mul) if float(e.slow_t) > 0.0 else 1.0)

		if e.boss:
			_update_boss(e, dt, dx, dy, d)
		elif e.type == "shooter" and not e.elite:
			if d > 320.0:
				e.x += dx * spd * dt
				e.y += dy * spd * dt
			elif d < 210.0:
				e.x -= dx * spd * 0.8 * dt
				e.y -= dy * spd * 0.8 * dt
			e.atk_cd = float(e.atk_cd) - dt
			if float(e.atk_cd) <= 0.0 and d < 560.0:
				e.atk_cd = randf_range(1.9, 2.7)
				_add_ebullet({"x": e.x, "y": e.y, "vx": dx * 300.0, "vy": dy * 300.0,
					"r": 6.0, "dmg": float(e.dmg), "life": 3.0})
				Audio.play("enemyshoot")
		elif e.type == "brute" and not e.elite and float(e.charge_t) <= 0.0:
			e.atk_cd = float(e.atk_cd) - dt
			e.x += dx * spd * dt
			e.y += dy * spd * dt
			if float(e.atk_cd) <= 0.0 and d < 460.0:
				e.atk_cd = randf_range(2.8, 4.2)
				e.charge_t = 0.5
				e.cvx = dx * 720.0
				e.cvy = dy * 720.0
		elif float(e.charge_t) > 0.0:
			e.charge_t = float(e.charge_t) - dt
			e.x += float(e.cvx) * dt
			e.y += float(e.cvy) * dt
		else:
			e.x += dx * spd * dt
			e.y += dy * spd * dt

		e.x += float(e.kx) * dt
		e.y += float(e.ky) * dt
		var damp: float = pow(0.0015, dt)
		e.kx = float(e.kx) * damp
		e.ky = float(e.ky) * damp

		e.touch_cd = float(e.touch_cd) - dt
		if float(e.touch_cd) <= 0.0 and d < float(e.r) + float(target.r):
			e.touch_cd = 0.75
			_damage_player(float(e.dmg), target)


func _separate_enemies() -> void:
	if enemies.size() > 300:
		return
	for e in enemies:
		if e.dead or e.boss:
			continue
		var near := _query(e.x, e.y, float(e.r) * 1.8)
		var push := Vector2.ZERO
		var c := 0
		for o in near:
			if c >= 4:
				break
			if o == e or o.dead or o.boss:
				continue
			var dx: float = e.x - o.x
			var dy: float = e.y - o.y
			var d2 := dx * dx + dy * dy
			var mn: float = (float(e.r) + float(o.r)) * 0.88
			if d2 > 0.01 and d2 < mn * mn:
				var d := sqrt(d2)
				var f := (mn - d) / mn
				push += Vector2(dx / d, dy / d) * f
				c += 1
		e.x += push.x * 1.7
		e.y += push.y * 1.7


func _update_boss(e: Dictionary, dt: float, dx: float, dy: float, _d: float) -> void:
	e.atk_cd = float(e.atk_cd) - dt
	if float(e.charge_t) > 0.0:
		e.charge_t = float(e.charge_t) - dt
		e.x += float(e.cvx) * dt
		e.y += float(e.cvy) * dt
		return
	if network_test and float(e.get("warn_t", 0.0)) > 0.0:
		e.warn_t = float(e.warn_t) - dt
		if float(e.warn_t) <= 0.0:
			_network_boss_attack(e, int(e.get("warn_mode", 0)), dx, dy)
		return
	e.x += dx * float(e.speed) * dt
	e.y += dy * float(e.speed) * dt
	if float(e.atk_cd) > 0.0:
		return
	e.atk_cd = randf_range(2.2, 3.2) if not bool(e.get("final", false)) else randf_range(1.7, 2.4)
	var mode := randi_range(0, 2) if not bool(e.get("final", false)) else randi_range(0, 3)
	if network_test:
		e.warn_t = 0.42
		e.warn_mode = mode
		var warning_color := Color("ff2f52") if mode == 0 else (Color("ffc94d") if mode == 1 else Color("a06bff"))
		_add_ring(e.x, e.y, 24.0, warning_color, 300.0, 0.42, 5.0)
		Audio.play("boss")
		return
	if mode == 0:
		var n := 16 + int(run.boss_n) * 2
		var off := randf_range(0.0, TAU)
		for i in n:
			var a: float = off + float(i) / float(n) * TAU
			_add_ebullet({"x": e.x, "y": e.y, "vx": cos(a) * 235.0, "vy": sin(a) * 235.0,
				"r": 7.0, "dmg": 14.0, "life": 4.0})
		_add_ring(e.x, e.y, 30.0, Color("ff2f52"), 300.0, 0.5, 5.0)
		Audio.play("boss")
	elif mode == 1:
		e.charge_t = 0.65
		e.cvx = dx * 820.0
		e.cvy = dy * 820.0
		_add_ring(e.x, e.y, 18.0, Color("ffc94d"), 260.0, 0.35, 5.0)
	elif mode == 2:
		if _is_boss_mode():
			# 连战阶段不再召唤杂兵，以三连追踪方向弹替代召唤攻击。
			var aim := atan2(dy, dx)
			for i in 3:
				var a2 := aim + float(i - 1) * 0.18
				_add_ebullet({"x": e.x, "y": e.y, "vx": cos(a2) * 330.0, "vy": sin(a2) * 330.0,
					"r": 8.0, "dmg": 18.0, "life": 4.0})
		else:
			for i in 8:
				var a2: float = float(i) / 8.0 * TAU
				_spawn_enemy("crawler", e.x + cos(a2) * 80.0, e.y + sin(a2) * 80.0,
					{"hp": 14.0 * Data.hp_scale(float(run.t)) * float(_diff().hp), "scale": 1.1})
		_add_ring(e.x, e.y, 40.0, Color("a06bff"), 320.0, 0.5, 5.0)
	else:
		# 最终巨像专属：双层逆向弹幕。
		for ring in 2:
			var count := 18 + ring * 6
			var off3 := randf_range(0.0, TAU) + ring * 0.2
			for i in count:
				var a3: float = off3 + float(i) / float(count) * TAU
				_add_ebullet({"x": e.x, "y": e.y, "vx": cos(a3) * (250.0 + ring * 90.0),
					"vy": sin(a3) * (250.0 + ring * 90.0), "r": 7.0, "dmg": 16.0, "life": 4.0})
		_add_ring(e.x, e.y, 30.0, Color("a06bff"), 360.0, 0.55, 6.0)
		Audio.play("boss")


func _network_boss_attack(e: Dictionary, mode: int, dx: float, dy: float) -> void:
	if mode == 0:
		var n := 16 + int(run.boss_n) * 2
		var off := randf_range(0.0, TAU)
		for i in n:
			var a: float = off + float(i) / float(n) * TAU
			_add_ebullet({"x": e.x, "y": e.y, "vx": cos(a) * 235.0, "vy": sin(a) * 235.0,
				"r": 7.0, "dmg": 14.0, "life": 4.0})
		_add_ring(e.x, e.y, 30.0, Color("ff2f52"), 300.0, 0.5, 5.0)
	elif mode == 1:
		e.charge_t = 0.65
		e.cvx = dx * 820.0
		e.cvy = dy * 820.0
	else:
		for i in 8:
			var a2: float = float(i) / 8.0 * TAU
			_spawn_enemy("crawler", float(e.x) + cos(a2) * 80.0, float(e.y) + sin(a2) * 80.0,
				{"hp": 14.0 * Data.hp_scale(float(run.t)) * float(_diff().hp), "scale": 1.1})
		_add_ring(e.x, e.y, 40.0, Color("a06bff"), 320.0, 0.5, 5.0)


func _spawn_elite(target := {}) -> void:
	var p: Dictionary = player if target.is_empty() else target
	var types := ["crawler", "runner", "tank", "shooter", "brute"]
	var type: String = types[randi_range(0, types.size() - 1)]
	var a := randf_range(0.0, TAU)
	var dist: float = maxf(view.x, view.y) * 0.62 + 80.0
	var e = _spawn_enemy(type, float(p.x) + cos(a) * dist, float(p.y) + sin(a) * dist, {
		"elite": true,
		"hp": float(Data.ENEMIES[type].hp) * Data.hp_scale(float(run.t)) * 9.0 * float(_diff().hp),
		"scale": 1.65, "speed_mul": 0.85,
	})
	if e == null:
		return
	_add_ring(e.x, e.y, 10.0, Color("ffc94d"), 240.0, 0.7, 4.0)
	_spawn_parts(e.x, e.y, Color("ffc94d"), 14, 180.0)


func _spawn_boss(target := {}) -> void:
	var p: Dictionary = player if target.is_empty() else target
	run.boss_n = int(run.boss_n) + 1
	var hp: float = 1500.0 * (1.0 + int(run.boss_n) * 0.95) * (1.0 + float(run.t) / 150.0) * (0.9 + int(p.level) * 0.05) * float(_diff().hp)
	var a := randf_range(0.0, TAU)
	var dist: float = maxf(view.x, view.y) * 0.65 + 100.0
	var e = _spawn_enemy("crawler", float(p.x) + cos(a) * dist, float(p.y) + sin(a) * dist,
		{"boss": true, "hp": hp, "scale": 3.6, "speed_mul": 0.72})
	if e == null:
		return
	e.color = Color("ff2f52")
	e.r = 52.0
	e.dmg = 26.0
	run.boss = e
	_add_ring(e.x, e.y, 30.0, Color("ff2f52"), 520.0, 1.1, 8.0)
	shake = 12.0
	# BOSS 登场：镜头轻拉远，先把体量交代清楚再回到常态。
	zoom_pulse = -0.035
	if _is_boss_mode():
		toast_requested.emit(Locale.t("血月巨像 · 第 %d/%d 战") % [int(run.boss_n), BOSS_RUSH_TOTAL])
	else:
		toast_requested.emit("血月巨像 降临")
	Audio.play("boss")
	if network_test:
		Net.broadcast_combat_event("boss_spawn", {"x": e.x, "y": e.y, "stage": int(run.boss_n)})


func _pick_type() -> String:
	var t: float = run.t
	var pool := [["crawler", 1.0]]
	if t > 18.0:
		pool.append(["runner", 0.9])
	if t > 42.0:
		pool.append(["shooter", 0.55])
	if t > 66.0:
		pool.append(["splitter", 0.6])
	if t > 96.0:
		pool.append(["tank", 0.5])
	if t > 145.0:
		pool.append(["brute", 0.34])
	var total := 0.0
	for p in pool:
		total += float(p[1])
	var r := randf() * total
	for p in pool:
		r -= float(p[1])
		if r <= 0.0:
			return String(p[0])
	return "crawler"


func _spawn_around(type: String, scale_f: float, target := {}) -> void:
	var p: Dictionary = player if target.is_empty() else target
	var a := randf_range(0.0, TAU)
	var base: float = minf(Vector2(view.x, view.y).length() * 0.52, 980.0)
	var dist := base + randf_range(40.0, 200.0)
	_spawn_enemy(type, float(p.x) + cos(a) * dist, float(p.y) + sin(a) * dist, {"scale": scale_f})


# ============================ 弹幕 / 子弹 ============================
func _spawn_proj(p: Dictionary) -> void:
	if projs.size() > 280:
		return
	p["net_id"] = projectile_eid
	projectile_eid += 1
	if network_test:
		p["owner"] = active_player_id
	projs.append(p)


func _update_projectiles(dt: float) -> void:
	var previous_player := player
	for i in range(projs.size() - 1, -1, -1):
		var p: Dictionary = projs[i]
		var owner := player
		if network_test and p.has("owner") and network_players.has(p.owner):
			owner = network_players[p.owner]
			player = owner
		p.life = float(p.life) - dt
		if float(p.life) <= 0.0:
			projs.remove_at(i)
			continue

		if p.kind == "boomerang":
			p.spin = float(p.spin) + dt * 20.0
			p.out_t = float(p.out_t) - dt
			if float(p.out_t) <= 0.0:
				var a := atan2(float(owner.y) - float(p.y), float(owner.x) - float(p.x))
				var k := clampf(dt * 7.0, 0.0, 1.0)
				p.vx = lerpf(float(p.vx), cos(a) * 620.0, k)
				p.vy = lerpf(float(p.vy), sin(a) * 620.0, k)
				if Vector2(p.x, p.y).distance_to(Vector2(owner.x, owner.y)) < 30.0:
					projs.remove_at(i)
					continue
		elif p.kind == "missile":
			var tg = p.target
			if tg == null or tg.dead:
				tg = _nearest_enemy(p.x, p.y, 620.0)
				p.target = tg
			if tg != null:
				var a2 := atan2(float(tg.y) - float(p.y), float(tg.x) - float(p.x))
				var sp: float = minf(760.0, Vector2(p.vx, p.vy).length() + dt * 1500.0)
				var k2 := clampf(dt * 6.0, 0.0, 1.0)
				p.vx = lerpf(float(p.vx), cos(a2) * sp, k2)
				p.vy = lerpf(float(p.vy), sin(a2) * sp, k2)

		p.x = float(p.x) + float(p.vx) * dt
		p.y = float(p.y) + float(p.vy) * dt

		if p.kind == "missile" and randf() < 0.5:
			parts.append({"x": p.x, "y": p.y, "vx": randf_range(-20, 20), "vy": randf_range(-20, 20),
				"life": 0.28, "max": 0.28, "size": 2.2, "color": Color("ffc94d")})

		var cands := _query(p.x, p.y, float(p.r) + 32.0)
		var removed := false
		for e in cands:
			if e.dead:
				continue
			var hit: Dictionary = p.hit
			if hit.has(e.id):
				continue
			var dx: float = e.x - float(p.x)
			var dy: float = e.y - float(p.y)
			var rad: float = float(e.r) + float(p.r)
			if dx * dx + dy * dy > rad * rad:
				continue
			if p.kind == "missile":
				_explode(p)
				projs.remove_at(i)
				removed = true
				break
			_hit_enemy(e, float(p.dmg), {"knock": 45.0})
			hit[e.id] = true
			_spawn_parts(p.x, p.y, p.color, 2, 90.0)
			if int(p.pierce) <= 0:
				projs.remove_at(i)
				removed = true
				break
			p.pierce = int(p.pierce) - 1
		if removed:
			continue
	if projs.size() > 260:
		projs = projs.slice(projs.size() - 260)
	if network_test:
		player = previous_player


func _explode(p: Dictionary) -> void:
	_area_damage(p.x, p.y, float(p.splash), float(p.dmg), {"knock": 90.0})
	_add_ring(p.x, p.y, 6.0, Color("ffc94d"), float(p.splash) * 1.25, 0.3, 5.0, "missile")
	_spawn_parts(p.x, p.y, Color("ffc94d"), 10, 240.0)
	shake = maxf(shake, 3.0)
	Audio.play("boom")


func _add_ebullet(b: Dictionary) -> void:
	b["net_id"] = bullet_eid
	bullet_eid += 1
	ebullets.append(b)


func _update_bullets(dt: float) -> void:
	for i in range(ebullets.size() - 1, -1, -1):
		var b: Dictionary = ebullets[i]
		b.life = float(b.life) - dt
		if float(b.life) <= 0.0:
			ebullets.remove_at(i)
			continue
		b.x = float(b.x) + float(b.vx) * dt
		b.y = float(b.y) + float(b.vy) * dt
		var hit_player = null
		if network_test:
			for id in network_players.keys():
				var p: Dictionary = network_players[id]
				if bool(p.alive) and not bool(p.get("paused", false)) and Vector2(b.x, b.y).distance_to(Vector2(p.x, p.y)) < float(b.r) + float(p.r):
					hit_player = p
					break
		elif Vector2(b.x, b.y).distance_to(Vector2(player.x, player.y)) < float(b.r) + float(player.r):
			hit_player = player
		if hit_player != null:
			_damage_player(float(b.dmg), hit_player)
			_spawn_parts(b.x, b.y, Color("ff2f52"), 4, 130.0)
			ebullets.remove_at(i)


# ============================ 掉落 ============================
func _spawn_gem(x: float, y: float, v: float) -> void:
	if gems.size() > 340:
		if network_test:
			var target = _nearest_network_player(x, y)
			if target != null:
				_network_gain_xp(target, v)
		else:
			_gain_xp(v)
		return
	gems.append({"net_id": gem_eid, "x": x, "y": y, "tx": x, "ty": y, "v": v, "pull": false, "ph": randf_range(0.0, TAU)})
	gem_eid += 1


func _spawn_drop(x: float, y: float, type: String) -> void:
	drops.append({"net_id": drop_eid, "x": x, "y": y, "tx": x, "ty": y, "type": type, "pull": false, "ph": randf_range(0.0, TAU), "life": 26.0})
	drop_eid += 1


func _update_pickups(dt: float) -> void:
	var mag_r: float = 78.0 * float(player.stats.magnet_mul) + 46.0
	for i in range(gems.size() - 1, -1, -1):
		var g: Dictionary = gems[i]
		var d := Vector2(g.x, g.y).distance_to(Vector2(player.x, player.y))
		if d < mag_r or g.pull:
			g.pull = true
			var sp: float = 340.0 + (mag_r - minf(mag_r, d)) * 6.0
			var k := clampf(sp * dt / maxf(24.0, d), 0.0, 1.0)
			g.x = lerpf(float(g.x), float(player.x), k)
			g.y = lerpf(float(g.y), float(player.y), k)
		if d < float(player.r) + 14.0:
			_gain_xp(float(g.v))
			Audio.play("pickup")
			gems.remove_at(i)
	for i in range(drops.size() - 1, -1, -1):
		var dp: Dictionary = drops[i]
		dp.life = float(dp.life) - dt
		var d2 := Vector2(dp.x, dp.y).distance_to(Vector2(player.x, player.y))
		if d2 < mag_r or dp.pull:
			dp.pull = true
			var k2 := clampf(dt * 4.0, 0.0, 1.0)
			dp.x = lerpf(float(dp.x), float(player.x), k2)
			dp.y = lerpf(float(dp.y), float(player.y), k2)
		if d2 < float(player.r) + 18.0:
			if dp.type == "gold":
				var v := _diff_gold(randi_range(3, 9))
				run.gold = int(run.gold) + v
				Audio.play("coin")
				_add_text(dp.x, dp.y - 10.0, "+%d" % v, Color("ffc94d"), 12)
			elif dp.type == "heart":
				player.hp = minf(player.max_hp, player.hp + player.max_hp * 0.18)
				Audio.play("pickup")
				_add_text(dp.x, dp.y - 10.0, "+生命", Color("7dff8a"), 13)
			elif dp.type == "chest":
				_open_chest()
			drops.remove_at(i)
			continue
		if float(dp.life) <= 0.0:
			drops.remove_at(i)


func _open_chest() -> void:
	var g := _diff_gold(randi_range(28, 55))
	run.gold = int(run.gold) + g
	if run.has("chests"):
		run.chests = int(run.chests) + 1
	player.hp = minf(player.max_hp, player.hp + player.max_hp * 0.25)
	player.pending += 1
	toast_requested.emit("宝箱 · 金币 +%d · 强化一次" % g)
	Audio.play("coin")
	if state == "playing":
		_open_level_up()


# ============================ 血月祭坛（单机） ============================
# 周期性在玩家附近刷出祭坛，靠近后用局内金币购买助力；联机不同步祭坛，直接禁用。
func _update_altars(dt: float) -> void:
	if network_test:
		return
	run.buff_t = maxf(0.0, float(run.get("buff_t", 0.0)) - dt)
	var altars: Array = run.get("altars", [])
	run.altar_next = float(run.get("altar_next", 55.0)) - dt
	if run.altar_next <= 0.0 and altars.size() < 2:
		run.altar_next = ALTAR_INTERVAL
		var a := randf_range(0.0, TAU)
		var dist := randf_range(220.0, 340.0)
		altars.append({"x": float(player.x) + cos(a) * dist, "y": float(player.y) + sin(a) * dist,
			"life": ALTAR_LIFE, "max": ALTAR_LIFE})
		toast_requested.emit(Locale.t("血月祭坛 降临"))
		Audio.play("altar")
	for i in range(altars.size() - 1, -1, -1):
		var altar: Dictionary = altars[i]
		altar.life = float(altar.life) - dt
		if float(altar.life) <= 0.0:
			altars.remove_at(i)
			toast_requested.emit(Locale.t("祭坛消散"))
	var near := false
	for altar2 in altars:
		if Vector2(float(altar2.x), float(altar2.y)).distance_to(_player_pos()) <= ALTAR_RADIUS:
			near = true
			break
	if near != bool(run.get("altar_near", false)):
		run.altar_near = near
		altar_nearby.emit(near)


# 购买祭坛助力：校验金币与限购，扣局内金币并立即生效。
func altar_buy(id: String) -> bool:
	if network_test or state != "playing":
		return false
	var offer: Dictionary = {}
	for item in Data.ALTAR_OFFERS:
		if String(item.id) == id:
			offer = item
			break
	if offer.is_empty():
		return false
	if bool(offer.get("once", false)) and bool(run.get("altar_revive_used", false)):
		toast_requested.emit(Locale.t("%s 本局已购买") % Locale.t(String(offer.name)))
		Audio.play("deny")
		return false
	var cost := int(offer.cost)
	if int(run.gold) < cost:
		toast_requested.emit(Locale.t("金币不足 · 需要 %d ◆") % cost)
		Audio.play("deny")
		return false
	run.gold = int(run.gold) - cost
	match id:
		"heal":
			player.hp = minf(player.max_hp, float(player.hp) + float(player.max_hp) * 0.45)
			_add_ring(player.x, player.y, 14.0, Color("7dff8a"), 190.0, 0.5, 4.0)
		"reroll":
			run.rerolls = int(run.rerolls) + 2
		"buff":
			run.buff_t = ALTAR_BUFF_TIME
			_add_ring(player.x, player.y, 16.0, Color("ff2f52"), 260.0, 0.6, 5.0)
		"revive":
			run.revives = int(run.revives) + 1
			run.altar_revive_used = true
	toast_requested.emit(Locale.t("祭坛 · %s · -%d ◆") % [Locale.t(String(offer.name)), cost])
	Audio.play("buy")
	stats_changed.emit()
	return true


# 经验储备释放：天资/战前特训折算的储备经验按击杀分摊（约 30 杀放完），先打基础怪再变强。
func _release_stored_xp() -> void:
	var total := float(run.get("stored_total", 0.0))
	if total <= 0.0 or float(run.get("stored_released", 0.0)) >= total:
		return
	var give := minf(total / 30.0, total - float(run.stored_released))
	run.stored_released = float(run.stored_released) + give
	_gain_xp(give)


# ============================ 特效 ============================
func _add_ring(x: float, y: float, r0: float, color: Color, max_r: float, dur: float, w: float, icon := "") -> void:
	if fxs.size() > 90:
		fxs.pop_front()
	fxs.append({"kind": "ring", "x": x, "y": y, "r0": r0, "r": r0, "max_r": max_r,
		"life": dur, "max": dur, "color": color, "w": w, "icon": icon})
	if network_test and network_host:
		Net.broadcast_combat_event("ring", {"x": x, "y": y, "r0": r0, "color": color, "max_r": max_r, "dur": dur, "w": w, "icon": icon})


func _add_bolt(x1: float, y1: float, x2: float, y2: float, color: Color, icon := "") -> void:
	if fxs.size() > 90:
		fxs.pop_front()
	var segs := PackedVector2Array()
	var n := 5
	for i in range(0, n + 1):
		var t := float(i) / float(n)
		var px := lerpf(x1, x2, t)
		var py := lerpf(y1, y2, t)
		if i != 0 and i != n:
			px += randf_range(-16, 16)
			py += randf_range(-10, 10)
		segs.append(Vector2(px, py))
	fxs.append({"kind": "bolt", "segs": segs, "life": 0.22, "max": 0.22, "color": color, "x": x2, "y": y2, "icon": icon})
	if network_test and network_host:
		Net.broadcast_combat_event("bolt", {"x1": x1, "y1": y1, "x2": x2, "y2": y2, "color": color, "icon": icon})


func _spawn_parts(x: float, y: float, color: Color, n: int, spd: float) -> void:
	if parts.size() > 420:
		n = mini(n, 3)
	for i in n:
		var a := randf_range(0.0, TAU)
		var s := randf_range(spd * 0.35, spd)
		parts.append({"x": x, "y": y, "vx": cos(a) * s, "vy": sin(a) * s,
			"life": randf_range(0.25, 0.7), "max": 0.7, "size": randf_range(1.6, 4.2), "color": color})


func _add_text(x: float, y: float, txt: String, color: Color, size: int) -> void:
	if texts.size() > 46:
		texts.pop_front()
	texts.append({"x": x + randf_range(-6, 6), "y": y, "txt": txt, "color": color,
		"size": size, "life": 0.7, "max": 0.7, "vy": -46.0})


func _update_cosmetics(dt: float) -> void:
	for i in range(parts.size() - 1, -1, -1):
		var p: Dictionary = parts[i]
		p.life = float(p.life) - dt
		if float(p.life) <= 0.0:
			parts.remove_at(i)
			continue
		p.x = float(p.x) + float(p.vx) * dt
		p.y = float(p.y) + float(p.vy) * dt
		var damp: float = pow(0.02, dt)
		p.vx = float(p.vx) * damp
		p.vy = float(p.vy) * damp
	for i in range(fxs.size() - 1, -1, -1):
		var f: Dictionary = fxs[i]
		f.life = float(f.life) - dt
		if float(f.life) <= 0.0:
			fxs.remove_at(i)
			continue
		if f.kind == "ring":
			var k := clampf(float(f.life) / float(f.max), 0.0, 1.0)
			f.r = float(f.r0) + (float(f.max_r) - float(f.r0)) * (1.0 - k)
	for i in range(texts.size() - 1, -1, -1):
		var t: Dictionary = texts[i]
		t.life = float(t.life) - dt
		if float(t.life) <= 0.0:
			texts.remove_at(i)
			continue
		t.y = float(t.y) + float(t.vy) * dt
		t.vy = float(t.vy) * pow(0.1, dt) - 20.0 * dt


# ============================ 导演 ============================
func _update_director(dt: float) -> void:
	run.t = float(run.t) + dt
	if _is_boss_mode():
		if not bool(run.boss_phase_started) and float(run.t) >= BOSS_RUSH_PREP_TIME:
			_begin_boss_rush()
			return
		if bool(run.boss_phase_started):
			if run.boss == null:
				next_boss -= dt
				if next_boss <= 0.0:
					_spawn_next_rush_boss()
			return
	var cap := 340
	spawn_acc += dt * (0.78 + float(run.t) * 0.030 + pow(float(run.t) / 60.0, 1.7) * 0.55) * _diff_spawn()
	var guard := 0
	while spawn_acc >= 1.0 and enemies.size() < cap and guard < 30:
		guard += 1
		spawn_acc -= 1.0
		if randf() < 0.18:
			var n := randi_range(4, 8)
			var type := _pick_type()
			var a0 := randf_range(0.0, TAU)
			var dist: float = minf(Vector2(view.x, view.y).length() * 0.55, 1040.0) + 80.0
			for i in n:
				var a: float = a0 + (i - n * 0.5) * 0.1
				_spawn_enemy(type, player.x + cos(a) * dist, player.y + sin(a) * dist)
		else:
			_spawn_around(_pick_type(), randf_range(0.95, 1.15))
	if float(run.t) > next_elite:
		next_elite += 38.0
		var extra := int(_diff().get("elite_bonus", 0))
		for i in 1 + extra:
			_spawn_elite()
		Audio.play("elite")
	if not bool(run.wave_elite_done) and float(run.t) >= WAVE_ELITE_TIME:
		run.wave_elite_done = true
		_spawn_elite_wave()
	if not bool(run.boss_spawned) and float(run.t) >= BOSS_TIME:
		run.boss_spawned = true
		_spawn_boss()
	if not bool(run.final_spawned) and float(run.t) >= FINAL_BOSS_TIME:
		run.final_spawned = true
		_spawn_final_boss()


func _begin_boss_rush() -> void:
	run.boss_phase_started = true
	run.wave_elite_done = true
	run.boss_spawned = false
	run.final_spawned = false
	run.boss = null
	enemies.clear()
	ebullets.clear()
	grid.clear()
	spawn_acc = 0.0
	next_boss = 0.0
	_spawn_next_rush_boss()
	_rebuild_grid()
	toast_requested.emit("发育结束 · BOSS 连战开启")


func _spawn_next_rush_boss() -> void:
	if int(run.boss_kills) >= BOSS_RUSH_COLOSSI:
		run.final_spawned = true
		_spawn_final_boss()
	else:
		run.boss_spawned = true
		_spawn_boss()


func _spawn_elite_wave() -> void:
	toast_requested.emit("血月涨潮 · 精英群来袭")
	Audio.play("elite")
	var types := ["runner", "shooter", "splitter", "tank"]
	for i in 10:
		var type: String = types[randi_range(0, types.size() - 1)]
		var angle := randf_range(0.0, TAU)
		var dist: float = minf(Vector2(view.x, view.y).length() * 0.55, 1040.0) + 120.0
		_spawn_enemy(type, float(player.x) + cos(angle) * dist, float(player.y) + sin(angle) * dist, {
			"hp": float(Data.ENEMIES[type].hp) * Data.hp_scale(float(run.t)) * 2.4 * float(_diff().hp),
			"scale": 1.2,
		})


func _spawn_final_boss(target := {}) -> void:
	var p: Dictionary = player if target.is_empty() else target
	run.boss_n = int(run.boss_n) + 1
	var hp: float = 30000.0 * float(_diff().hp) * (0.9 + int(p.level) * 0.03)
	var angle := randf_range(0.0, TAU)
	var dist: float = maxf(view.x, view.y) * 0.65 + 100.0
	var e = _spawn_enemy("crawler", float(p.x) + cos(angle) * dist, float(p.y) + sin(angle) * dist,
		{"boss": true, "hp": hp, "scale": 4.2, "speed_mul": 0.68})
	if e == null:
		return
	e.color = Color("a06bff")
	e.r = 58.0
	e.dmg = 34.0
	e["final"] = true
	run.boss = e
	_add_ring(e.x, e.y, 36.0, Color("a06bff"), 640.0, 1.2, 9.0)
	shake = 16.0
	if _is_boss_mode():
		toast_requested.emit(Locale.t("最终血月 · 第 %d/%d 战") % [int(run.boss_n), BOSS_RUSH_TOTAL])
	else:
		toast_requested.emit("最终巨像 · 血月本体降临")
	Audio.play("bossfinal")


func _update_camera(dt: float) -> void:
	var k := clampf(dt * 7.0, 0.0, 1.0)
	cam.x = lerpf(cam.x, float(player.x), k)
	cam.y = lerpf(cam.y, float(player.y), k)
	camera.position = cam
	# 微推拉衰减回 1.0，幅度很小，不影响瞄准与走位判断。
	zoom_pulse = lerpf(zoom_pulse, 0.0, clampf(dt * 3.5, 0.0, 1.0))
	if absf(zoom_pulse) < 0.0005:
		zoom_pulse = 0.0
	camera.zoom = Vector2.ONE * (1.0 + zoom_pulse)


# ============================ 升级三选一 ============================
func _open_level_up() -> void:
	state = "levelup"
	choices = build_choices()
	level_up.emit(choices)


func build_choices() -> Array:
	var out: Array = []
	var evos: Array = []
	for w in player.weapons:
		var d: Dictionary = Data.WEAPONS[w.id]
		if not w.evo and int(w.lv) >= _weapon_max(String(w.id)) and int(player.passives.get(d.evolve.need, 0)) >= int(d.evolve.need_lv):
			evos.append({"kind": "evo", "id": w.id, "w": w})
	if evos.size() > 0:
		out.append(evos[randi_range(0, evos.size() - 1)])

	var cands: Array = []
	for w in player.weapons:
		if not w.evo and int(w.lv) < _weapon_max(String(w.id)):
			cands.append({"kind": "wlv", "id": w.id, "w": w, "wgt": 1.25})
	for id in Data.PASSIVE.keys():
		var lv := int(player.passives.get(id, 0))
		if lv < _passive_max(String(id)):
			cands.append({"kind": "plv", "id": id, "lv_now": lv, "wgt": 0.95 + float(player.stats.luck) * 0.02})
	if player.weapons.size() < 6:
		for id in Data.WEAPONS.keys():
			var owned := false
			for w in player.weapons:
				if w.id == id:
					owned = true
					break
			if not owned:
				cands.append({"kind": "wnew", "id": id, "wgt": 0.9})

	while out.size() < 3 and cands.size() > 0:
		var total := 0.0
		for c in cands:
			total += float(c.wgt)
		var r := randf() * total
		var idx := 0
		for i in cands.size():
			r -= float(cands[i].wgt)
			idx = i
			if r <= 0.0:
				break
		out.append(cands[idx])
		cands.remove_at(idx)
	while out.size() < 3:
		out.append({"kind": "heal"})
	return out


func card_info(c: Dictionary) -> Dictionary:
	if c.kind == "evo":
		var d: Dictionary = Data.WEAPONS[c.id]
		return {"cls": "evo", "kind": "觉 醒", "name": d.evolve.name,
			"desc": Locale.t("%s 完成进化 · 威力与形态全面强化") % Locale.t(String(d.name)), "lv": "MAX"}
	if c.kind == "wlv":
		var d2: Dictionary = Data.WEAPONS[c.id]
		return {"cls": "weapon", "kind": "武 器 强 化", "name": d2.name,
			"desc": Data.weapon_desc(c.id, int(c.w.lv) + 1),
			"lv": "Lv%d → %d" % [int(c.w.lv), int(c.w.lv) + 1]}
	if c.kind == "wnew":
		var d3: Dictionary = Data.WEAPONS[c.id]
		return {"cls": "new", "kind": "新 武 器", "name": d3.name,
			"desc": Data.weapon_desc(c.id, 1), "lv": "NEW"}
	if c.kind == "plv":
		var p: Dictionary = Data.PASSIVE[c.id]
		var lv := int(c.get("lv_now", player.passives.get(c.id, 0)))
		return {"cls": "passive", "kind": "被 动", "name": p.name, "desc": p.desc,
			"lv": "Lv%d → %d" % [lv, lv + 1]}
	return {"cls": "passive", "kind": "回 复", "name": "血之回响",
		"desc": "立即回复 30% 生命值", "lv": ""}


func apply_choice(index: int) -> bool:
	if index < 0 or index >= choices.size():
		return false
	var c: Dictionary = choices[index]
	match String(c.kind):
		"heal":
			player.hp = minf(player.max_hp, player.hp + player.max_hp * 0.3)
		"evo":
			var w: Dictionary = c.w
			w.evo = true
			w.t = 0.0
			toast_requested.emit("%s · 觉醒" % Data.WEAPONS[c.id].evolve.name)
			Audio.play("evolve")
			shake = 6.0
		"wlv":
			var w2: Dictionary = c.w
			w2.lv = int(w2.lv) + 1
			if int(w2.lv) >= _weapon_max(String(c.id)):
				toast_requested.emit("%s 已满级 · 寻找进化条件" % Data.WEAPONS[c.id].name)
			Audio.play("pickup")
		"plv":
			var lv := int(player.passives.get(c.id, 0)) + 1
			player.passives[c.id] = lv
			_apply_passive(String(c.id))
			Audio.play("pickup")
		"wnew":
			player.weapons.append({"id": c.id, "lv": 1, "t": 0.0, "ang": 0.0, "tick": 0.0, "t2": 0.0, "evo": false})
			toast_requested.emit("获得 %s" % Data.WEAPONS[c.id].name)
			Audio.play("pickup")

	player.pending = int(player.pending) - 1
	stats_changed.emit()
	if int(player.pending) > 0:
		choices = build_choices()
		return true
	state = "playing"
	return false


func _apply_passive(id: String) -> void:
	var st: Dictionary = player.stats
	match id:
		"might":
			st.dmg_mul = float(st.dmg_mul) + 0.12
		"haste":
			st.cd_mul = float(st.cd_mul) * 0.92
		"reach":
			st.area_mul = float(st.area_mul) + 0.12
		"boots":
			st.spd_mul = float(st.spd_mul) + 0.08
		"vital":
			player.max_hp = float(player.max_hp) + 20.0
			player.hp = minf(player.max_hp, float(player.hp) + 20.0)
		"armor":
			st.armor = float(st.armor) + 2.0
		"magnet":
			st.magnet_mul = float(st.magnet_mul) + 0.25
		"crit":
			st.crit = float(st.crit) + 0.05
		"critdmg":
			st.crit_dmg = float(st.crit_dmg) + 0.3
		"regen":
			st.regen = float(st.regen) + 0.6
		"luck":
			st.luck = float(st.luck) + 1.0


# ============================ 绘制 ============================
func _draw() -> void:
	_draw_grid()
	for d in decals:
		draw_circle(Vector2(d.x, d.y), float(d.r), Color(d.color.r, d.color.g, d.color.b, float(d.a)))
	# 掉落
	for g in gems:
		var k := 1.0 + sin(_t * 6.0 + float(g.ph)) * 0.12
		draw_circle(Vector2(g.x, g.y), 5.0 * k, Color(0.35, 0.9, 1.0, 0.25))
		draw_circle(Vector2(g.x, g.y), 3.2 * k, Color("5fe3ff"))
	for d2 in drops:
		var pos := Vector2(d2.x, d2.y)
		if d2.type == "gold":
			draw_circle(pos, 6.0, Color(1.0, 0.79, 0.3, 0.9))
			draw_circle(pos, 3.0, Color("fff2b0"))
		elif d2.type == "heart":
			draw_circle(pos, 6.5, Color(0.49, 1.0, 0.54, 0.85))
			draw_circle(pos, 3.0, Color("e8ffe9"))
		else:
			draw_rect(Rect2(pos - Vector2(9, 7), Vector2(18, 14)), Color("ffc94d"))
			draw_rect(Rect2(pos - Vector2(9, 2), Vector2(18, 3)), Color("fff0b8"))
	# 血月祭坛（单机）：底环脉动 + 金色寿命弧。
	for altar in run.get("altars", []):
		var apos := Vector2(float(altar.x), float(altar.y))
		var pulse := 0.5 + 0.5 * sin(_t * 3.2)
		draw_circle(apos, 30.0 + pulse * 4.0, Color(0.42, 0.07, 0.13, 0.35))
		draw_arc(apos, 34.0, 0.0, TAU, 40, Color("ff2f52"), 3.0, true)
		var ratio: float = clampf(float(altar.life) / maxf(1.0, float(altar.max)), 0.0, 1.0)
		draw_arc(apos, 41.0, -PI * 0.5, -PI * 0.5 + TAU * ratio, 40, Color("ffc94d"), 2.5, true)
		draw_circle(apos, 9.0, Color("ff8fa3"))
		draw_string(_font, apos + Vector2(-50.0, -50.0), Locale.t("血月祭坛"), HORIZONTAL_ALIGNMENT_CENTER, 100.0, 12, Color("ff8fa3"))
	# 敌人
	for e in enemies:
		_draw_enemy(e)
	# 投射物
	for p in projs:
		_draw_proj(p)
	for b in ebullets:
		var bpos := Vector2(b.x, b.y)
		var br := float(b.r)
		# 深芯 + 高亮描边：在红紫系怪堆里也能一眼分辨出“会伤人的东西”。
		draw_circle(bpos, br + 2.0, Color(1.0, 0.16, 0.30, 0.22))
		draw_circle(bpos, br, Color(0.10, 0.03, 0.05, 0.95))
		draw_arc(bpos, br, 0.0, TAU, 18, Color(1.0, 0.36, 0.46, 0.92), 1.8, true)
		draw_circle(bpos, br * 0.5, Color(1.0, 0.28, 0.38, 0.85))
	# 玩家
	if network_test:
		var ids := network_players.keys()
		ids.sort()
		for id in ids:
			var p: Dictionary = network_players[id]
			_draw_player(p)
			var paused := bool(p.get("paused", false))
			if paused:
				draw_arc(Vector2(float(p.x), float(p.y)), float(p.r) + 9.0, 0.0, TAU, 40,
					Color(0.55, 0.9, 1.0, 0.8), 2.0, true)
			var name_text := String(p.name) + ("（你）" if int(id) == network_id else "") + (" · 暂停" if paused else "") + (" · 倒地" if not bool(p.alive) else "")
			var name_color := Color("5fe3ff") if int(id) == network_id else Color("e9ecff")
			draw_string(_font, Vector2(float(p.x) - 80.0, float(p.y) - 34.0), name_text, HORIZONTAL_ALIGNMENT_CENTER, 160.0, 12, name_color)
	else:
		_draw_player()
	# 技能/攻击表现：统一复用图鉴技能图
	_draw_weapon_fx()
	# 特效
	for f in fxs:
		var a: float = clampf(float(f.life) / float(f.max), 0.0, 1.0)
		if f.kind == "ring":
			var c: Color = f.color
			draw_arc(Vector2(f.x, f.y), maxf(1.0, float(f.r)), 0.0, TAU, 40, Color(c.r, c.g, c.b, a * 0.85), float(f.w), true)
			var ring_icon := String(f.get("icon", ""))
			if not ring_icon.is_empty():
				# 图鉴技能图 + 自绘爆环：图标随扩散半径放大并淡出。
				WeaponArt.draw(self, ring_icon, Vector2(f.x, f.y), maxf(26.0, float(f.r) * 0.9), _t * 2.0, a * 0.8)
		else:
			var segs: PackedVector2Array = f.segs
			var c2: Color = f.color
			draw_polyline(segs, Color(c2.r, c2.g, c2.b, a * 0.9), 3.0, true)
			var bolt_icon := String(f.get("icon", ""))
			if not bolt_icon.is_empty():
				WeaponArt.draw(self, bolt_icon, Vector2(f.x, f.y), 46.0, _t * 3.0, a * 0.85)
	for p2 in parts:
		var a2: float = clampf(float(p2.life) / float(p2.max), 0.0, 1.0)
		var c3: Color = p2.color
		draw_circle(Vector2(p2.x, p2.y), float(p2.size), Color(c3.r, c3.g, c3.b, a2))
	# 伤害数字
	for t in texts:
		var a3: float = clampf(float(t.life) / float(t.max), 0.0, 1.0)
		var c4: Color = t.color
		draw_string(_font, Vector2(t.x - 30.0, t.y), t.txt, HORIZONTAL_ALIGNMENT_CENTER, 60.0, int(t.size), Color(c4.r, c4.g, c4.b, a3))


func _draw_grid() -> void:
	var half := (view / 2.0) / camera.zoom
	var left: float = cam.x - half.x - 80.0
	var right: float = cam.x + half.x + 80.0
	var top: float = cam.y - half.y - 80.0
	var bottom: float = cam.y + half.y + 80.0
	var step := GRID
	var x := floorf(left / step) * step
	while x < right:
		draw_line(Vector2(x, top), Vector2(x, bottom), Color(1, 1, 1, 0.020), 1.0)
		x += step
	var y := floorf(top / step) * step
	while y < bottom:
		draw_line(Vector2(left, y), Vector2(right, y), Color(1, 1, 1, 0.020), 1.0)
		y += step


# 接地阴影：压扁椭圆，让所有贴图实体都不再“悬空”。
func _draw_ground_shadow(pos: Vector2, radius: float, strength := 0.26) -> void:
	draw_set_transform(pos + Vector2(0.0, radius * 0.55), 0.0, Vector2(1.0, 0.42))
	draw_circle(Vector2.ZERO, radius, Color(0, 0, 0, strength))
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


func _draw_player(target := {}) -> void:
	var p: Dictionary = player if target.is_empty() else target
	var pos := Vector2(p.x, p.y)
	var blink: float = float(p.iframe) > 0.0 and fmod(_t * 20.0, 2.0) < 1.0
	var alpha := 0.25 if not bool(p.alive) else (0.45 if blink else 1.0)
	_draw_ground_shadow(pos, float(p.r) * 1.05, 0.30)
	# 冲刺残影：沿冲刺反方向留三层冷色拖影，强化速度感。
	if bool(p.alive) and float(p.get("dash_t", 0.0)) > 0.0:
		var dv := Vector2(float(p.get("dvx", 0.0)), float(p.get("dvy", 0.0)))
		if dv.length() > 1.0:
			var dir := dv.normalized()
			for i in 3:
				var ghost := pos - dir * (12.0 + i * 13.0)
				SkinArt.draw_ball(self, String(p.get("skin", "classic")), ghost,
					1.0 - i * 0.12, alpha * (0.26 - i * 0.06), float(p.get("aim", 0.0)))
	SkinArt.draw_aura(self, pos, 1.0, alpha)
	SkinArt.draw_rim(self, String(p.get("skin", "classic")), pos, 1.0, alpha)
	SkinArt.draw_ball(self, String(p.get("skin", "classic")), pos, 1.0, alpha, float(p.get("aim", 0.0)))
	# 能量护盾（开局补给）：青色护罩随时间微微起伏。
	if float(p.get("shield", 0.0)) > 0.0:
		draw_arc(pos, float(p.r) + 7.0, 0.0, TAU, 32,
			Color(0.37, 0.89, 1.0, 0.55 + 0.2 * sin(_t * 5.0)), 2.5, true)
	if float(p.dash_cd) <= 0.0:
		draw_arc(pos, 22.0, 0.0, TAU, 24, Color(0.37, 0.89, 1.0, 0.35), 1.5, true)


# 玩家技能的攻击体表现：普通/觉醒形态都复用图鉴技能图；专属特效仍由各自逻辑叠加。
func _draw_weapon_fx() -> void:
	if player == null:
		return
	var ppos := Vector2(player.x, player.y)
	var area := float(player.stats.area_mul)
	for w in player.weapons:
		var id := String(w.id)
		var lv := int(w.lv)
		if bool(w.get("evo", false)):
			match id:
				"blade":
					# 觉醒·影刃：六刃环绕，半径与角度同 _evo_update。
					var rad := 120.0 * area
					for i in 6:
						var a := float(w.ang) + i * TAU / 6.0
						var bpos := ppos + Vector2(cos(a), sin(a)) * rad
						draw_circle(bpos, 16.0, Color(0.56, 0.84, 1.0, 0.10))
						WeaponArt.draw(self, "blade", bpos, 30.0, a + PI * 0.5)
				"orbit":
					var rad3 := 140.0 * area
					for i in 7:
						var a3 := float(w.ang) + i * TAU / 7.0
						var opos := ppos + Vector2(cos(a3), sin(a3)) * rad3
						WeaponArt.draw(self, "orbit", opos, 30.0, a3)
				"spark":
					# 觉醒·火花：体表脉动的火花印记，爆环由 _add_ring 负责。
					var pulse := 0.5 + 0.5 * sin(_t * 5.0)
					WeaponArt.draw(self, "spark", ppos + Vector2(0.0, 2.0), 40.0 + pulse * 8.0, _t * 1.2, 0.5)
				"thunder":
					WeaponArt.draw(self, "thunder", ppos + Vector2(0.0, -6.0), 34.0, 0.0, 0.35 + 0.15 * sin(_t * 6.0))
		elif id == "orbit":
			var n := 1 + int(lv / 2)
			var rad2 := (86.0 + lv * 5.0) * area
			for i in n:
				var a2 := float(w.ang) + i * TAU / n
				var pos2 := ppos + Vector2(cos(a2), sin(a2)) * rad2
				draw_circle(pos2, 15.0, Color(0.37, 0.89, 1.0, 0.10))
				WeaponArt.draw(self, "orbit", pos2, 26.0, a2)


func _draw_enemy(e: Dictionary) -> void:
	var pos := Vector2(e.x, e.y)
	var col: Color = e.color
	var r: float = float(e.r)
	# 先落地影再画本体，避免贴图看起来悬在地面上。
	_draw_ground_shadow(pos, r * (1.5 if e.boss else 1.05), 0.32 if e.boss else 0.24)
	if e.boss:
		var breathe: float = 1.0 + sin(_t * 2.4) * 0.035
		draw_circle(pos, r * 1.6 * breathe, Color(col.r, col.g, col.b, 0.10))
		draw_circle(pos, r * 1.15 * breathe, Color(col.r, col.g, col.b, 0.16))
	if e.elite:
		draw_circle(pos, r * (1.35 + sin(_t * 3.4) * 0.05), Color(1.0, 0.79, 0.3, 0.18))
	var flash_amt: float = clampf(float(e.flash) / 0.1, 0.0, 1.0)
	var tex: Texture2D = null
	if e.boss:
		tex = BossArt["bloodmoon"] if bool(e.get("final", false)) else BossArt["colossus"]
	else:
		tex = MonsterArt.get(String(e.type))
	if tex != null:
		# 贴图自带轮廓光与暗部细节；精英叠加暖金印染，受击叠一层白闪。
		var span: float = r * (2.7 if e.boss else 3.1)
		var tint := Color(1, 1, 1, 0.96)
		if bool(e.elite):
			tint = Color(1.0, 0.9, 0.66, 1.0)
		if not e.boss:
			# 暗色地面上补一圈同色微光，保证小体型怪物仍能一眼看清。
			draw_circle(pos, r * 1.5, Color(col.r, col.g, col.b, 0.12))
		draw_texture_rect(tex, Rect2(pos - Vector2(span, span) * 0.5, Vector2(span, span)), false, tint)
		if flash_amt > 0.01:
			draw_circle(pos, r * 0.95, Color(1, 1, 1, flash_amt * 0.5))
	else:
		var body := Color(col.r, col.g, col.b, 0.95).lerp(Color(1, 1, 1), flash_amt * 0.8)
		match String(e.shape):
			"hex":
				draw_colored_polygon(_ngon(pos, r, 6.0), body)
			"tank":
				draw_colored_polygon(_ngon(pos, r, 4.0), body)
				draw_arc(pos, r * 0.6, 0.0, TAU, 18, Color(1, 1, 1, 0.25), 1.5, true)
			"split":
				draw_circle(pos, r, body)
				draw_arc(pos, r * 0.55, 0.0, TAU, 16, Color(1, 1, 1, 0.3), 1.5, true)
				draw_arc(pos, r * 0.9, 0.0, TAU, 16, Color(1, 1, 1, 0.14), 1.0, true)
			"brute":
				draw_colored_polygon(_ngon(pos, r, 8.0), body)
			_:
				draw_circle(pos, r, body)
		draw_circle(pos + Vector2(-r * 0.28, -r * 0.3), r * 0.22, Color(1, 1, 1, 0.35))
		draw_circle(pos + Vector2(r * 0.3, r * 0.25), r * 0.14, Color(1, 1, 1, 0.2))
	if float(e.hp) < float(e.max_hp) and not e.boss:
		var w: float = r * 1.9
		var k: float = clampf(float(e.hp) / float(e.max_hp), 0.0, 1.0)
		draw_rect(Rect2(pos + Vector2(-w * 0.5, -r - 8.0), Vector2(w, 3.0)), Color(0, 0, 0, 0.55))
		draw_rect(Rect2(pos + Vector2(-w * 0.5, -r - 8.0), Vector2(w * k, 3.0)), Color(1.0, 0.25, 0.38, 0.95))


func _ngon(pos: Vector2, r: float, n: float) -> PackedVector2Array:
	var pts := PackedVector2Array()
	for i in int(n):
		var a := float(i) / n * TAU - PI * 0.5
		pts.append(pos + Vector2(cos(a), sin(a)) * r)
	return pts


func _draw_proj(p: Dictionary) -> void:
	var pos := Vector2(p.x, p.y)
	var col: Color = p.color
	var r: float = float(p.r)
	match String(p.kind):
		"blade":
			draw_circle(pos, r * 1.7, Color(col.r, col.g, col.b, 0.18))
			if not WeaponArt.draw(self, "blade", pos, r * 3.4, float(p.get("rot", 0.0)) + _t * 10.0):
				var a: float = float(p.rot)
				draw_line(pos - Vector2(cos(a), sin(a)) * 14.0, pos + Vector2(cos(a), sin(a)) * 14.0, col, 3.0, true)
		"boomerang":
			draw_circle(pos, r * 1.5, Color(col.r, col.g, col.b, 0.16))
			if not WeaponArt.draw(self, "boomerang", pos, r * 3.0, float(p.get("spin", 0.0)) * 1.4):
				draw_arc(pos, float(p.r), float(p.spin), float(p.spin) + PI * 1.3, 14, col, 3.5, true)
		"missile":
			draw_circle(pos, r * 1.8, Color(col.r, col.g, col.b, 0.20))
			var vel := Vector2(float(p.get("vx", 0.0)), float(p.get("vy", -1.0)))
			if not WeaponArt.draw(self, "missile", pos, r * 3.0, vel.angle() + PI * 0.5):
				draw_circle(pos, float(p.r) * 0.75, col)
		_:
			draw_circle(pos, float(p.r), col)
