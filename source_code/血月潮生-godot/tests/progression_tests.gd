extends Node
## 进阶玩法回归：难度缩放、波次通关、每局目标与新增界面入口。

const GameScript := preload("res://scripts/game.gd")
const MainScript := preload("res://scripts/main.gd")
const UIScript := preload("res://scripts/ui.gd")
const WeaponArt := preload("res://scripts/weapon_art.gd")

var failures := 0
var checks := 0


func _ready() -> void:
	call_deferred("_run")


func _expect(condition: bool, message: String) -> void:
	checks += 1
	if condition:
		print("PASS: ", message)
	else:
		failures += 1
		printerr("FAIL: ", message)


# 页面切换依赖补间动画，按真实帧等待目标页隐藏，避免机器繁忙时固定等待时间不够。
func _wait_page_closed(page: Control, seconds := 1.5) -> bool:
	var deadline := Time.get_ticks_msec() + int(seconds * 1000.0)
	while page.visible and Time.get_ticks_msec() < deadline:
		await get_tree().process_frame
	return not page.visible


func _find_label(node: Node, text: String) -> bool:
	if node is Label and String(node.text) == text:
		return true
	for child in node.get_children():
		if _find_label(child, text):
			return true
	return false


func _button_text(button: Button) -> String:
	var text := ""
	for label in button.find_children("*", "Label", true, false):
		text += (label as Label).text
	return text


func _test_data_tables() -> void:
	_expect(Data.DIFFICULTY_ORDER.size() == 4, "难度表包含三个标准档位与血月挑战")
	_expect(Data.MODE_ORDER.size() == 5 and Data.MODE_ORDER.back() == Data.CHALLENGE_MODE_ID,
		"单人大厅包含全 BOSS 与血月挑战两个特殊模式")
	_expect(not Data.DIFFICULTY_ORDER.has(Data.BOSS_MODE_ID), "全 BOSS 不加入标准难度成就与联机列表")
	_expect(Data.DIFFICULTY_ORDER.has(Data.CHALLENGE_MODE_ID), "血月挑战拥有独立成就链")
	_expect(is_equal_approx(float(Data.DIFFICULTIES[Data.BOSS_MODE_ID].hp), 1.0)
		and is_equal_approx(float(Data.DIFFICULTIES[Data.BOSS_MODE_ID].gold), 1.5), "全 BOSS 发育期使用普通强度与 1.5 倍金币")
	_expect(is_equal_approx(float(Data.DIFFICULTIES[Data.CHALLENGE_MODE_ID].hp), 2.0)
		and is_equal_approx(float(Data.DIFFICULTIES[Data.CHALLENGE_MODE_ID].gold), 4.0),
		"血月挑战敌人 ×2 且金币 ×4")
	_expect(int(Data.CHALLENGE_COST) == 1000 and int(Data.CHALLENGE_RETURN) == 4000, "血月挑战门票 1000，通关返还 4000")
	var increasing := true
	var last_hp := 0.0
	for id in ["normal", "hard", "nightmare"]:
		if not Data.DIFFICULTIES.has(id):
			increasing = false
			continue
		var info: Dictionary = Data.DIFFICULTIES[id]
		if float(info.hp) <= last_hp or float(info.gold) <= 0.0:
			increasing = false
		last_hp = float(info.hp)
	_expect(increasing, "标准难度越高敌人倍率越高且金币倍率有效")
	var ids := {}
	var kinds := {"kills": true, "flawless": true, "level_fast": true, "elite": true, "boss": true, "chest": true, "gold": true}
	var valid := true
	for goal in Data.GOAL_POOL:
		if ids.has(String(goal.id)) or not kinds.has(String(goal.kind)) or int(goal.target) <= 0:
			valid = false
		ids[String(goal.id)] = true
	_expect(Data.GOAL_POOL.size() >= 6 and valid, "目标池 ID 唯一且类型合法")

	# 商店扩容：新条目使用指数费用且单调递增。
	var meta_ids := {}
	var meta_valid := true
	for m in Data.META:
		if meta_ids.has(String(m.id)) or int(m.max) <= 0 or Data.meta_cost(m, 0) <= 0:
			meta_valid = false
		var prev_cost := 0
		for lv in int(m.max):
			var cost := Data.meta_cost(m, lv)
			if cost <= prev_cost:
				meta_valid = false
			prev_cost = cost
		meta_ids[String(m.id)] = true
	_expect(Data.META.size() == 15 and meta_valid, "商店含 15 条强化且费用单调递增")
	var xp_meta: Dictionary = Data.meta_by_id("xp")
	_expect(Data.meta_cost(xp_meta, 0) == 200 and Data.meta_cost(xp_meta, 3) == int(round(200.0 * pow(1.7, 3.0))),
		"新条目按 200×1.7^N 指数计价")

	# 祭坛与补给表：ID 唯一、费用为正。
	var altar_ids := {}
	var altar_valid := true
	for offer in Data.ALTAR_OFFERS:
		if altar_ids.has(String(offer.id)) or int(offer.cost) <= 0:
			altar_valid = false
		altar_ids[String(offer.id)] = true
	_expect(Data.ALTAR_OFFERS.size() == 4 and altar_valid, "祭坛提供 4 种助力且 ID 唯一")
	var supply_ids := {}
	var supply_valid := true
	for s in Data.SUPPLIES:
		if supply_ids.has(String(s.id)) or int(s.cost) <= 0 or not Data.supply_valid(String(s.id)):
			supply_valid = false
		supply_ids[String(s.id)] = true
	_expect(Data.SUPPLIES.size() == 4 and supply_valid and not Data.supply_valid("nope"),
		"开局补给 4 种且非法 ID 校验失败")


func _test_difficulty_scaling() -> void:
	Save.data.difficulty = "normal"
	var game := Node2D.new()
	game.set_script(GameScript)
	get_tree().root.add_child(game)
	game.set_process(false)
	game.set_physics_process(false)
	game.setup("shadow")
	_expect(String(game.run.difficulty) == "normal", "开局读取普通难度")
	var normal_enemy = game._spawn_enemy("crawler", 100.0, 0.0)
	_expect(is_equal_approx(float(normal_enemy.hp), 12.0), "普通难度敌人生命为基准值")

	Save.data.difficulty = "nightmare"
	game.setup("shadow")
	var hard_enemy = game._spawn_enemy("crawler", 100.0, 0.0)
	_expect(is_equal_approx(float(hard_enemy.hp), 12.0 * float(Data.DIFFICULTIES["nightmare"].hp)), "噩梦难度敌人生命按难度倍率提升")
	_expect(is_equal_approx(float(game._diff().speed), 1.15), "噩梦难度敌人移速倍率生效")
	game.run.gold = 0
	_expect(game._diff_gold(10) == 24, "噩梦难度金币倍率生效")
	Save.data.difficulty = Data.BOSS_MODE_ID
	game.setup("shadow")
	var rush_enemy = game._spawn_enemy("crawler", 100.0, 0.0)
	_expect(is_equal_approx(float(rush_enemy.hp), 12.0), "全 BOSS 发育期敌人生命保持普通强度")
	game.run.gold = 0
	_expect(game._diff_gold(10) == 15, "全 BOSS 模式金币倍率生效")
	Save.data.difficulty = Data.CHALLENGE_MODE_ID
	game.setup("shadow")
	var challenge_enemy = game._spawn_enemy("crawler", 100.0, 0.0)
	_expect(is_equal_approx(float(challenge_enemy.hp), 24.0), "血月挑战敌人生命 ×2")
	game.run.gold = 0
	_expect(game._diff_gold(10) == 40, "血月挑战金币倍率 ×4")
	Save.data.difficulty = "normal"
	game.stop()
	game.queue_free()


func _test_meta_expansion() -> void:
	var old_up: Dictionary = Save.data.up.duplicate(true)
	Save.data.up = {
		"xp": 2, "critm": 3, "critdm": 1, "arm": 4, "rgn": 2,
		"gld": 5, "rr": 2, "lvl": 2,
	}
	var game := Node2D.new()
	game.set_script(GameScript)
	get_tree().root.add_child(game)
	game.set_process(false)
	game.set_physics_process(false)
	game.setup("shadow")
	_expect(is_equal_approx(float(game.player.stats.xp_mul), 1.10), "饱学提升经验获取 10%")
	_expect(is_equal_approx(float(game.player.stats.crit), 0.11), "锐意提升暴击率 6%")
	_expect(is_equal_approx(float(game.player.stats.crit_dmg), 1.66), "残忍提升暴击伤害 6%")
	_expect(is_equal_approx(float(game.player.stats.armor), 4.0), "不坏提供固定减伤")
	_expect(is_equal_approx(float(game.player.stats.regen), 0.8), "沐血提供每秒回复")
	_expect(is_equal_approx(float(game.player.stats.gold_mul), 1.40), "贪婪提升局内金币 40%")
	_expect(int(game.run.rerolls) == 5, "老练让每局重掷次数 +2")
	var expected_stored := 0.0
	for l in [1, 2]:
		expected_stored += 7.0 if l == 1 else float(floorf(7.0 + float(l) * 3.1 + pow(float(l), 1.42)))
	_expect(int(game.player.level) == 1 and is_equal_approx(float(game.run.stored_total), expected_stored),
		"天资不再白送等级，转为等量经验储备")
	for i in 30:
		game._release_stored_xp()
	_expect(int(game.player.level) == 3 and game.state == "levelup", "击杀释放储备经验，升级弹三选一")
	game.setup("shadow")
	game.run.gold = 0
	_expect(game._diff_gold(10) == 14, "难度与贪婪倍率叠加生效")
	game.player.xp = 0.0
	game._gain_xp(5.0)
	_expect(is_equal_approx(float(game.player.xp), 5.5), "经验获取按倍率入账")
	game.setup("shadow", "nope")
	_expect(is_equal_approx(float(game.run.stored_total), expected_stored), "非法补给 ID 被忽略")
	Save.data.up = old_up
	game.stop()
	game.queue_free()


func _test_supply() -> void:
	var game := Node2D.new()
	game.set_script(GameScript)
	get_tree().root.add_child(game)
	game.set_process(false)
	game.set_physics_process(false)
	game.setup("shadow", "shield")
	_expect(is_equal_approx(float(game.player.shield), 60.0), "能量护盾补给提供 60 点护盾")
	var hp_before := float(game.player.hp)
	game._damage_player(30.0)
	_expect(is_equal_approx(float(game.player.hp), hp_before) and is_equal_approx(float(game.player.shield), 30.0),
		"护盾先吸收伤害且不掉血")
	game.player.iframe = 0.0
	game._damage_player(40.0)
	_expect(float(game.player.shield) <= 0.001 and float(game.player.hp) < hp_before, "护盾耗尽后伤害穿透到生命")
	game.stop()
	game.queue_free()

	game = Node2D.new()
	game.set_script(GameScript)
	get_tree().root.add_child(game)
	game.set_process(false)
	game.set_physics_process(false)
	game.setup("shadow", "reroll")
	_expect(int(game.run.rerolls) == 5, "重掷包补给让本局重掷 +2")
	game.setup("shadow", "revive")
	_expect(int(game.run.revives) == 1, "回魂符补给让本局多一次复活")
	game.setup("shadow", "level")
	_expect(int(game.player.level) == 1 and float(game.run.stored_total) >= 22.0, "战前特训转为 2 级经验储备")
	for i in 30:
		game._release_stored_xp()
	# 同批 30 次击杀还会掉落经验结晶，这里以 1 点结晶经验代表拾取收益。
	game._gain_xp(1.0)
	_expect(int(game.player.level) == 3, "储备经验随击杀释放到 Lv3")
	game.stop()
	game.queue_free()


func _test_altar() -> void:
	var game := Node2D.new()
	game.set_script(GameScript)
	get_tree().root.add_child(game)
	game.set_process(false)
	game.set_physics_process(false)
	game.setup("shadow")
	game.next_elite = 9999.0
	var near_events: Array = []
	game.altar_nearby.connect(func(near: bool): near_events.append(near))
	game.run.altar_next = 0.0
	game._update_altars(0.1)
	_expect(game.run.get("altars", []).size() == 1, "倒计时结束刷出血月祭坛")
	var altar: Dictionary = game.run.altars[0]
	game.player.x = float(altar.x)
	game.player.y = float(altar.y)
	game._update_altars(0.1)
	_expect(near_events.size() == 1 and bool(near_events[0]), "靠近祭坛发出邻近信号")
	_expect(game.state == "playing", "靠近祭坛不暂停战斗")

	# 回血：金币充足才生效。
	game.run.gold = 200
	game.player.hp = game.player.max_hp * 0.2
	_expect(game.altar_buy("heal"), "金币充足可购买血祭回响")
	_expect(int(game.run.gold) == 80, "购买后扣除局内金币")
	_expect(float(game.player.hp) > game.player.max_hp * 0.5, "回血立即生效")
	_expect(not game.altar_buy("heal") and int(game.run.gold) == 80, "金币不足时拒绝购买")
	game.run.gold = 200
	_expect(game.altar_buy("reroll"), "可购买命运重铸")
	_expect(int(game.run.rerolls) == 5, "重铸让重掷次数 +2")
	game.run.gold = 300
	var base_dmg := 10.0
	game.run.buff_t = 0.0
	_expect(game.altar_buy("buff"), "可购买月怒")
	_expect(float(game.run.buff_t) > 55.0, "月怒持续时间写入")
	game.run.buff_t = 60.0
	var boosted_hp: float = game.run.boss.hp if game.run.boss != null else 0.0
	# 月怒增伤：直接校验倍率开关（躲避随机暴击干扰）。
	game.player.stats.crit = 0.0
	game.run.buff_t = 60.0
	var enemy = game._spawn_enemy("crawler", 0.0, 0.0)
	enemy.hp = 99999.0
	enemy.max_hp = 99999.0
	game.player.stats.dmg_mul = 1.0
	game.run.buff_t = 0.0
	game._hit_enemy(enemy, 10.0)
	var normal_hit: float = 99999.0 - float(enemy.hp)
	enemy.hp = 99999.0
	game.run.buff_t = 60.0
	game._hit_enemy(enemy, 10.0)
	var buffed_hit: float = 99999.0 - float(enemy.hp)
	_expect(buffed_hit > normal_hit * 1.25, "月怒期间伤害提升 30%")
	game.run.buff_t = 0.0

	game.run.gold = 500
	_expect(game.altar_buy("revive"), "可购买亡者归来")
	_expect(int(game.run.revives) == 1, "亡者归来提供额外复活")
	game.run.gold = 900
	_expect(not game.altar_buy("revive") and int(game.run.gold) == 900, "亡者归来每局限购一次")

	# 离开祭坛后信号回落，祭坛到期自动消散。
	game.player.x = float(altar.x) + 500.0
	game.player.y = float(altar.y)
	game._update_altars(0.1)
	_expect(near_events.size() == 2 and not bool(near_events[1]), "离开祭坛后邻近信号关闭")
	altar.life = 0.01
	game._update_altars(0.05)
	_expect(game.run.altars.is_empty(), "祭坛寿命耗尽后消散")

	# 联机模式完全禁用祭坛。
	game.stop()
	game.queue_free()
	game = Node2D.new()
	game.set_script(GameScript)
	get_tree().root.add_child(game)
	game.set_process(false)
	game.set_physics_process(false)
	game.setup_network_test({1: {"name": "主机", "char": "shadow", "skin": "classic"},
		2: {"name": "好友", "char": "ranger", "skin": "classic"}})
	game.run.altar_next = 0.0
	game._update_altars(0.1)
	_expect(game.run.get("altars", []).size() == 0, "联机对局不生成祭坛")
	_expect(not game.altar_buy("heal"), "联机对局无法购买祭坛助力")
	game.stop()
	game.queue_free()


func _test_waves_and_victory() -> void:
	Save.data.difficulty = "normal"
	var game := Node2D.new()
	game.set_script(GameScript)
	get_tree().root.add_child(game)
	game.set_process(false)
	game.set_physics_process(false)
	game.setup("shadow")
	game.run.t = 299.9
	game._update_director(0.2)
	_expect(bool(game.run.wave_elite_done), "5 分钟触发精英潮")
	_expect(game.enemies.size() >= 10, "精英潮生成成批敌人")

	game.run.t = 599.9
	game._update_director(0.2)
	_expect(bool(game.run.boss_spawned) and game.run.boss != null, "10 分钟生成血月巨像")
	_expect(not bool(game.run.boss.get("final", false)), "10 分钟巨像不是最终 BOSS")

	game.run.t = 899.9
	game._update_director(0.2)
	_expect(bool(game.run.final_spawned) and game.run.boss != null, "15 分钟生成最终巨像")
	_expect(bool(game.run.boss.get("final", false)), "最终巨像带有 final 标记")

	game._kill_enemy(game.run.boss)
	_expect(game.state == "won", "击败最终巨像进入通关状态")
	_expect(bool(game.run.win), "通关写入 win 标记")
	game.stop()
	game.queue_free()


func _test_boss_rush() -> void:
	Save.data.difficulty = Data.BOSS_MODE_ID
	var game := Node2D.new()
	game.set_script(GameScript)
	get_tree().root.add_child(game)
	game.set_process(false)
	game.set_physics_process(false)
	game.setup("shadow")
	game.next_elite = 9999.0
	game.run.t = float(game.BOSS_RUSH_PREP_TIME) - 0.1
	game._update_director(0.0)
	_expect(not bool(game.run.boss_phase_started) and game.run.boss == null, "全 BOSS 发育倒计时结束前不生成 BOSS")
	game._spawn_enemy("crawler", 100.0, 0.0)
	game._spawn_enemy("tank", -100.0, 0.0, {"elite": true})
	game.ebullets.append({"x": 0.0, "y": 0.0})
	game._update_director(0.2)
	_expect(bool(game.run.boss_phase_started), "全 BOSS 在 300 秒进入连战阶段")
	_expect(game.enemies.size() == 1 and game.run.boss != null, "阶段切换清场后只生成一个 BOSS")
	_expect(game.ebullets.is_empty(), "阶段切换清理普通敌人的弹幕")
	_expect(not bool(game.run.boss.get("final", false)) and int(game.run.boss_n) == 1, "连战第 1 场为普通血月巨像")
	var only_bosses := true
	for enemy in game.enemies:
		only_bosses = only_bosses and bool(enemy.boss)
	_expect(only_bosses, "连战阶段不再保留普通怪或精英")
	var first_boss: Dictionary = game.run.boss
	first_boss.atk_cd = 0.0
	first_boss.charge_t = 0.0
	game._update_boss(first_boss, 0.0, 1.0, 0.0, 100.0)
	_expect(game.enemies.size() == 1, "全 BOSS 巨像攻击不会召唤小怪")
	game.run.t = float(game.FINAL_BOSS_TIME) - 0.1
	game._update_director(0.2)
	_expect(game.enemies.size() == 1 and not bool(game.run.boss.get("final", false)),
		"全 BOSS 不触发标准模式 600/900 秒 BOSS 时间点")

	var previous_hp := 0.0
	for stage in range(1, int(game.BOSS_RUSH_COLOSSI) + 1):
		var current = game.run.boss
		_expect(current != null and int(game.run.boss_n) == stage, "连战按顺序生成第 %d 场" % stage)
		if current != null:
			if stage > 1:
				_expect(float(current.max_hp) > previous_hp, "第 %d 个巨像生命值继续增长" % stage)
			previous_hp = float(current.max_hp)
		game._kill_enemy(current)
		_expect(int(game.run.boss_kills) == stage and game.state == "playing", "第 %d 个巨像击杀后连战继续" % stage)
		game.enemies.clear()
		game._update_director(1.0)
		_expect(game.run.boss == null, "巨像之间存在短暂重生间隔")
		game._update_director(0.6)
		_expect(game.run.boss != null, "重生间隔后自动生成下一场")
	_expect(bool(game.run.final_spawned) and bool(game.run.boss.get("final", false)), "连续击败 5 个巨像后生成第 6 个最终血月")
	_expect(int(game.run.boss_n) == int(game.BOSS_RUSH_TOTAL), "最终血月序号为第 6 场")
	game._kill_enemy(game.run.boss)
	_expect(game.state == "won" and bool(game.run.win), "击败第 6 个最终血月立即获胜")
	_expect(int(game.run.boss_kills) == int(game.BOSS_RUSH_TOTAL), "全 BOSS 通关累计 6 次 BOSS 击杀")
	Save.data.difficulty = "normal"
	game.stop()
	game.queue_free()


func _test_boss_rush_resume() -> void:
	Save.data.difficulty = Data.BOSS_MODE_ID
	var game := Node2D.new()
	game.set_script(GameScript)
	get_tree().root.add_child(game)
	game.set_process(false)
	game.set_physics_process(false)
	game.setup("shadow")
	game.run.t = 350.0
	game.run.boss_phase_started = true
	game.run.boss_kills = 2
	game.run.boss_n = 2
	game._spawn_boss()
	game.next_boss = 0.75
	var boss_hp := float(game.run.boss.hp)
	var boss_pos := Vector2(float(game.run.boss.x), float(game.run.boss.y))
	game.player.x = 260.0
	game.player.y = -140.0
	var snap: Dictionary = game.export_resume()
	_expect(bool(snap.get("boss_phase_started", false)) and bool(snap.get("boss_active", false)),
		"续战快照保存全 BOSS 阶段与当前战斗状态")
	_expect(typeof(snap.get("enemies", null)) == TYPE_ARRAY and (snap.enemies as Array).size() >= 1,
		"续战快照保存场上敌人")
	var snap_size: int = JSON.stringify(snap).length()
	_expect(snap_size > 0, "续战快照可 JSON 序列化")
	game.setup_resume(JSON.parse_string(JSON.stringify(snap)))
	_expect(bool(game.run.boss_phase_started) and game.run.boss != null, "续战恢复连战阶段与当前 BOSS")
	_expect(is_equal_approx(float(game.run.boss.hp), boss_hp), "续战不重置 BOSS 血量")
	_expect(Vector2(float(game.run.boss.x), float(game.run.boss.y)).is_equal_approx(boss_pos),
		"续战还原 BOSS 站位")
	_expect(int(game.run.boss_n) == 3 and int(game.run.boss_kills) == 2, "续战保留 BOSS 序号")
	_expect(is_equal_approx(float(game.next_boss), 0.75), "续战恢复下一场 BOSS 的剩余间隔")
	_expect(is_equal_approx(float(game.player.x), 260.0) and is_equal_approx(float(game.player.y), -140.0),
		"续战还原玩家坐标")
	game._update_director(0.02)
	_expect(game.run.boss != null and int(game.run.boss_n) == 3, "续战进行中不会重复生成 BOSS")
	Save.data.difficulty = "normal"
	game.stop()
	game.queue_free()


func _test_goals() -> void:
	var game := Node2D.new()
	game.set_script(GameScript)
	get_tree().root.add_child(game)
	game.set_process(false)
	game.set_physics_process(false)
	game.setup("shadow")
	var picked: Array = game.pick_goals(3)
	_expect(picked.size() == 3, "每局抽取三个目标")
	var unique := {}
	for goal in picked:
		unique[String(goal.id)] = true
	_expect(unique.size() == 3, "每局目标互不重复")

	game.run.goals = [{"id": "test_kill", "kind": "kills", "target": 3, "text": "击杀 3 只怪物",
		"gold": 80, "cur": 0.0, "done": false, "failed": false}]
	game.run.kills = 3
	var rerolls_before := int(game.run.rerolls)
	game._update_goals(0.0)
	_expect(bool(game.run.goals[0].done), "达到数量后目标完成")
	_expect(int(game.run.rerolls) == rerolls_before + 1, "完成目标立刻获得重掷")
	_expect(game.goal_bonus_gold() == 80 and game.completed_goal_count() == 1, "完成目标累计结算金币")

	game.run.goals = [{"id": "test_fast", "kind": "level_fast", "target": 10, "text": "5 分钟内达到 Lv10",
		"gold": 100, "cur": 0.0, "done": false, "failed": false}]
	game.run.t = 620.0
	game.player.level = 5
	game._update_goals(0.0)
	_expect(bool(game.run.goals[0].failed), "超时未达标的目标标记失败")
	_expect(not bool(game.run.goals[0].done), "失败目标不再完成")
	game.stop()
	game.queue_free()


func _test_room_events() -> void:
	var events: Array = []
	Net.room_event.connect(func(kind: String, text: String): events.append([kind, text]))
	var result: Dictionary = Net.host_room("测试主机", "shadow", "classic")
	_expect(bool(result.ok), "测试环境可创建房间")
	_expect(events.size() == 1 and String(events[0][0]) == "self_joined", "创建房间立即发出自身进入事件")
	Net.leave_room()
	_expect(events.size() == 2 and String(events[events.size() - 1][0]) == "self_left", "离开房间立即发出自身退出事件")


func _test_lan_level_gate() -> void:
	var result: Dictionary = Net.host_room("门槛主机", "ranger", "classic", 1)
	_expect(bool(result.ok), "联机门槛测试可创建房间")
	_expect(String(Net.players[1].char) == "shadow", "账号等级不足时联机角色回落到影刃")
	Net.set_local_char("witch")
	_expect(String(Net.players[1].char) == "shadow", "房主无法在房间切到未解锁角色")
	Net.set_difficulty("nightmare")
	_expect(Net.room_difficulty == "nightmare", "房主可把房间难度切换为噩梦")
	_expect(not Net.level_gate_message().is_empty(), "房主等级不足时给出无法开始提示")
	Net.leave_room()
	_expect(Net.room_difficulty == "normal", "离开房间后难度重置为普通")

	Net.host_room("门槛主机", "shadow", "classic", 20)
	Net.players = {
		1: {"name": "主机", "char": "shadow", "skin": "classic", "ready": true, "paused": false, "level": 20},
		2: {"name": "好友", "char": "ranger", "skin": "classic", "ready": true, "paused": false, "level": 8},
	}
	Net.accepted_peers = {2: true}
	Net.room_difficulty = "nightmare"
	var blocked: Dictionary = Net.start_test()
	_expect(not bool(blocked.ok) and String(blocked.error).find("好友") >= 0, "好友等级不足时拒绝开始并指出是谁")
	Net.room_difficulty = "hard"
	_expect(Net.level_gate_message().is_empty(), "好友等级达标后门槛解除")
	Net.players = {}
	Net.accepted_peers = {}
	Net.room_difficulty = "normal"
	Net.leave_room()


func _test_network_pause() -> void:
	var game := Node2D.new()
	game.set_script(GameScript)
	get_tree().root.add_child(game)
	game.set_process(false)
	game.set_physics_process(false)
	game.setup_network_test({1: {"name": "主机", "char": "shadow", "skin": "classic"},
		2: {"name": "好友", "char": "ranger", "skin": "classic"}})
	game.set_network_paused(1, true)
	_expect(bool(game.network_players[1].paused), "暂停状态写入玩家")
	var hp_before := float(game.network_players[1].hp)
	game._damage_player(40.0, game.network_players[1])
	_expect(is_equal_approx(float(game.network_players[1].hp), hp_before), "暂停玩家免疫伤害")
	var paused_pos := Vector2(float(game.network_players[1].x), float(game.network_players[1].y))
	game.ebullets = [{"x": paused_pos.x, "y": paused_pos.y, "vx": 0.0, "vy": 0.0, "r": 8.0, "dmg": 10.0, "life": 1.0}]
	game._update_bullets(0.0)
	_expect(game.ebullets.size() == 1 and is_equal_approx(float(game.network_players[1].hp), hp_before), "子弹会穿过暂停玩家")
	var nearest = game._nearest_network_player(float(game.network_players[1].x), float(game.network_players[1].y))
	_expect(nearest != null and String(nearest.name) == "好友", "怪物不会把暂停玩家作为目标")
	game.set_network_paused(2, true)
	_expect(game._nearest_network_player(0.0, 0.0) == null, "两人都暂停时怪物没有目标")
	var before_count: int = game.enemies.size()
	game.next_elite = 0.0
	game._network_director(0.1)
	_expect(game.enemies.size() == before_count, "全员暂停时不再刷新精英")
	game.stop()
	game.queue_free()


func _test_network_difficulty() -> void:
	var game := Node2D.new()
	game.set_script(GameScript)
	get_tree().root.add_child(game)
	game.set_process(false)
	game.set_physics_process(false)
	var roster := {1: {"name": "主机", "char": "shadow", "skin": "classic"},
		2: {"name": "好友", "char": "ranger", "skin": "classic"}}
	game.setup_network_test(roster, "hard")
	_expect(String(game.run.difficulty) == "hard", "联机战斗采用房间难度")
	_expect(is_equal_approx(float(game._diff().hp), float(Data.DIFFICULTIES["hard"].hp)), "联机难度倍率生效")
	game.stop()
	game.queue_free()


func _test_resume() -> void:
	var game := Node2D.new()
	game.set_script(GameScript)
	get_tree().root.add_child(game)
	game.set_process(false)
	game.set_physics_process(false)
	game.setup("shadow")
	game.run.t = 125.0
	game.run.kills = 42
	game.run.gold = 33
	game.player.level = 5
	game.player.xp = 3.0
	game.player.hp = 40.0
	game.player.weapons.append({"id": "spark", "lv": 2, "t": 0.0, "ang": 0.0, "tick": 0.0, "t2": 0.0, "evo": false})
	game.player.passives = {"might": 2}
	var runner = game._spawn_enemy("runner", 420.0, -260.0)
	runner.hp = 12.5
	game.run.altars = [{"x": 210.0, "y": -90.0, "life": 20.0, "max": game.ALTAR_LIFE}]
	var snap: Dictionary = game.export_resume()
	_expect(not snap.is_empty(), "存活时可导出续战快照")
	_expect(is_equal_approx(float(snap.t), 125.0) and int(snap.kills) == 42, "快照保留时间与击杀")
	game.player.alive = false
	_expect(game.export_resume().is_empty(), "倒地后不能导出续战快照")
	game.player.alive = true

	game.setup_resume(snap)
	_expect(is_equal_approx(float(game.run.t), 125.0), "续战恢复已进行时间")
	_expect(int(game.run.kills) == 42 and int(game.run.gold) == 33, "续战恢复击杀与金币")
	_expect(int(game.player.level) == 5 and is_equal_approx(float(game.player.hp), 40.0), "续战恢复等级与血量")
	_expect(game.player.weapons.size() == 2 and String(game.player.weapons[1].id) == "spark", "续战恢复武器")
	_expect(int(game.player.passives.get("might", 0)) == 2, "续战恢复被动")
	_expect(game.run.goals.size() == 3, "续战恢复每局目标")
	_expect(game.state == "playing", "续战直接进入战斗")
	_expect(game.enemies.size() == 1 and is_equal_approx(float(game.enemies[0].hp), 12.5),
		"续战还原敌人血量")
	_expect(Vector2(float(game.enemies[0].x), float(game.enemies[0].y)).is_equal_approx(Vector2(420.0, -260.0)),
		"续战还原敌人站位")
	_expect(game.run.altars.size() == 1 and is_equal_approx(float(game.run.altars[0].life), 20.0),
		"续战还原祭坛剩余寿命")

	Save.clear_resume()
	var record := {"at": int(Time.get_unix_time_from_system()), "minutes": 2, "kills": 30,
		"levels": {1: 30}, "boss": false, "win": false, "difficulty": "normal", "goals": 1}
	Save.save_resume(snap, record)
	_expect(Save.has_resume(), "主动退出后写入续战存档")
	_expect(not Save.peek_resume().is_empty(), "可读取续战快照")
	var marked := false
	for item in Save.query_records():
		if bool(item.get("resumable", false)):
			marked = true
	_expect(marked, "续战记录在历史中标记为可继续")
	Save.clear_resume()
	_expect(not Save.has_resume(), "结算后清除续战存档")
	var leftover := false
	for item in Save.query_records():
		if bool(item.get("resumable", false)):
			leftover = true
	_expect(not leftover, "清除后续战标记从历史移除")

	# 多个续战槽位：可同时保留多份，各自独立继续与删除。
	var at1 := Save.save_resume({"t": 10.0}, {"at": 1001, "minutes": 1, "kills": 1,
		"levels": {1: 1}, "boss": false, "win": false, "difficulty": "normal", "goals": 0})
	var at2 := Save.save_resume({"t": 20.0}, {"at": 1002, "minutes": 2, "kills": 2,
		"levels": {1: 2}, "boss": false, "win": false, "difficulty": "normal", "goals": 0})
	_expect(at1 > 0 and at2 > 0 and at1 != at2, "多个续战存档分别获得独立槽位")
	_expect(Save.resume_count() == 2, "续战存档可同时保留多份")
	_expect(not Save.peek_resume_at(at1).is_empty() and not Save.peek_resume_at(at2).is_empty(),
		"每份续战存档都可单独读取")
	Save.add_run(0, 60.0, 12, 3, {"at": 9001, "minutes": 2, "kills": 12, "levels": {1: 12},
		"boss": true, "win": false, "difficulty": "normal", "goals": 0})
	var stats_before := Save.lifetime_stats()
	_expect(int(stats_before.kills) >= 12 and int(stats_before.boss) >= 1 and int(stats_before.average) > 0,
		"完成对局后记录账号累计统计")
	Save.add_battle_record({"at": 9003, "minutes": 3, "kills": 3, "levels": {1: 3},
		"boss": false, "win": false, "difficulty": "normal", "goals": 0})
	var cleared := Save.clear_history()
	_expect(cleared >= 1, "清除历史会移除已结束的作战记录")
	_expect(Save.resume_count() == 2 and not Save.peek_resume_at(at1).is_empty(),
		"清除历史不会删除续战存档")
	var stats_after := Save.lifetime_stats()
	_expect(int(stats_after.kills) == int(stats_before.kills) and int(stats_after.boss) == int(stats_before.boss)
		and int(stats_after.average) == int(stats_before.average), "清除历史后账号累计统计不被清零")
	_expect(Save.delete_resume(at1), "可单独删除指定续战存档")
	_expect(Save.resume_count() == 1 and Save.peek_resume_at(at1).is_empty()
		and not Save.peek_resume_at(at2).is_empty(), "删除只影响目标续战存档")
	_expect(Save.latest_resume_at() == at2, "最近续战存档指向剩余的一份")
	Save.clear_resume()
	_expect(not Save.has_resume(), "清空后不再有续战存档")
	game.stop()
	game.queue_free()


func _test_achievements() -> void:
	_expect(Data.ACHIEVEMENTS.size() == 50, "成就总数为 50")
	var names := {}
	var kinds := ["kills", "survive", "level", "gold", "elite", "chest", "goals", "boss", "evolve", "win"]
	for achievement in Data.ACHIEVEMENTS:
		names[Data.ach_name(achievement)] = true
		_expect(kinds.has(String(achievement.kind)) and int(achievement.target) > 0,
			"成就定义合法：%s" % String(achievement.kind))
	_expect(names.size() == 50, "成就名称互不重复")

	var old_gold := int(Save.data.gold)
	var old_ach: Dictionary = Save.data.ach.duplicate(true)
	var old_milestones: Dictionary = Save.data.ach_milestones.duplicate(true)
	Save.data.ach.normal = {"index": 0, "progress": 0.0}
	Save.data.ach_milestones = {"normal": [], "hard": [], "nightmare": []}
	Save.data.gold = 0
	var first: Array = Save.progress_achievements("normal", {"kills": 50}, {"kills": 50})
	_expect(first.size() == 1 and int(first[0].index) == 0, "首个成就达成")
	_expect(Save.achievement_completed_count("normal") == 1, "达成后解锁下一项")
	_expect(int(Save.data.gold) == 60, "成就奖励金币入账")

	Save.progress_achievements("normal", {"survive": 60.0}, {})
	_expect(is_equal_approx(Save.achievement_active_progress("normal"), 60.0), "生存成就累计进度")
	var survive_done: Array = Save.progress_achievements("normal", {"survive": 120.0}, {})
	_expect(survive_done.size() == 1 and Save.achievement_completed_count("normal") == 2, "达到目标后完成并解锁下一项")
	_expect(is_equal_approx(Save.achievement_active_progress("normal"), 0.0), "最佳类完成后进度归零")

	var level_done: Array = Save.progress_achievements("normal", {"level": 20}, {})
	_expect(level_done.size() == 1 and Save.achievement_completed_count("normal") == 3, "单局等级成就只结算一项")
	_expect(is_equal_approx(Save.achievement_active_progress("normal"), 0.0), "等级成就余量不结转")
	var gold_done: Array = Save.progress_achievements("normal", {"level": 20}, {"gold": 150})
	_expect(gold_done.size() == 1 and int(gold_done[0].index) == 3, "下一项金币成就独立结算")

	Save.data.ach.normal = {"index": 18, "progress": 0.0}
	var win_done: Array = Save.progress_achievements("normal", {"win": 1}, {"win": 1})
	_expect(win_done.size() == 1 and int(win_done[0].index) == 18, "通关成就按通关次数达成")

	Save.data.ach.normal = {"index": 3, "progress": 0.0}
	Save.save_to_disk()
	Save.load_from_disk()
	_expect(Save.achievement_completed_count("normal") == 3, "成就进度写入存档并恢复")

	Save.data.gold = old_gold
	Save.data.ach = old_ach
	Save.data.ach_milestones = old_milestones


func _test_level_gates() -> void:
	_expect(Data.char_level_requirement("shadow") == 1
		and Data.char_level_requirement("witch") > 1
		and Data.char_level_requirement("ranger") > Data.char_level_requirement("witch"), "角色解锁等级要求递增")
	_expect(Data.difficulty_level_requirement("normal") == 1
		and Data.difficulty_level_requirement("hard") > 1
		and Data.difficulty_level_requirement("nightmare") > Data.difficulty_level_requirement("hard"), "难度解锁等级要求递增")


func _test_dash_direction() -> void:
	var g = load("res://scripts/game.gd").new()
	add_child(g)
	g.setup("shadow")
	g._do_dash(Vector2(0, 1))
	_expect(is_equal_approx(float(g.player.dvy), 1450.0), "冲刺朝向拖拽方向")
	_expect(absf(float(g.player.dvx)) < 0.001, "冲刺方向不串轴")
	_expect(float(g.player.dash_cd) > 0.0 and float(g.player.dash_t) > 0.0, "冲刺进入冷却与无敌帧")
	var cd := float(g.player.dash_cd)
	g._do_dash(Vector2(1, 0))
	_expect(is_equal_approx(float(g.player.dash_cd), cd) and absf(float(g.player.dvx)) < 0.001, "冷却中无法再次冲刺")
	g.player.dash_cd = 0.0
	g.player.dash_t = 0.0
	var shift := InputEventKey.new()
	shift.keycode = KEY_SHIFT
	shift.pressed = true
	g._unhandled_input(shift)
	_expect(float(g.player.dash_t) > 0.0, "Shift 可触发冲刺")
	g.player.dash_cd = 0.0
	g.player.dash_t = 0.0
	var space := InputEventKey.new()
	space.keycode = KEY_SPACE
	space.pressed = true
	g._unhandled_input(space)
	_expect(float(g.player.dash_t) > 0.0, "空格仍可触发冲刺")
	g.queue_free()


func _test_achievement_milestones() -> void:
	var old_gold := int(Save.data.gold)
	var old_ach: Dictionary = Save.data.ach.duplicate(true)
	var old_milestones: Dictionary = Save.data.ach_milestones.duplicate(true)

	Save.data.ach.normal = {"index": 9, "progress": 0.0}
	Save.data.ach_milestones = {"normal": [], "hard": [], "nightmare": []}
	Save.data.gold = 0
	var tenth: Array = Save.progress_achievements("normal", {"boss": 1}, {"boss": 1})
	var tenth_gold: int = Data.ach_reward(9) + 300
	_expect(tenth.size() == 1 and Save.achievement_completed_count("normal") == 10, "完成第 10 项成就")
	_expect(int(Save.data.gold) == tenth_gold, "成就金币与里程碑奖励同时入账")
	_expect(Save.milestone_claimed("normal", 10), "普通难度里程碑 10 记为已领取")
	_expect(Save.milestone_gold(10) == 300, "里程碑奖励数值正确")

	Save.progress_achievements("normal", {}, {})
	_expect(int(Save.data.gold) == tenth_gold, "同一里程碑不重复发放")

	Save.data.ach.hard = {"index": 19, "progress": 0.0}
	Save.data.gold = 0
	Save.progress_achievements("hard", {"boss": 5}, {"boss": 5})
	_expect(Save.milestone_claimed("hard", 20), "困难难度独立记录里程碑")
	_expect(not Save.milestone_claimed("normal", 20), "普通难度里程碑不被困难进度带过")
	_expect(Save.milestone_claimed("hard", 10), "困难里程碑补发已跨过的档位")
	_expect(int(Save.data.gold) >= 600, "困难第二档里程碑金币入账")

	Save.save_to_disk()
	Save.load_from_disk()
	_expect(Save.milestone_claimed("normal", 10) and Save.milestone_claimed("hard", 20), "各难度里程碑领取状态写入存档并恢复")

	Save.data.gold = old_gold
	Save.data.ach = old_ach
	Save.data.ach_milestones = old_milestones


func _test_difficulty_achievements() -> void:
	var old_gold := int(Save.data.gold)
	var old_ach: Dictionary = Save.data.ach.duplicate(true)
	var old_milestones: Dictionary = Save.data.ach_milestones.duplicate(true)
	Save.data.ach = {
		"normal": {"index": 0, "progress": 0.0},
		"hard": {"index": 0, "progress": 0.0},
		"nightmare": {"index": 0, "progress": 0.0},
		"challenge": {"index": 0, "progress": 0.0},
	}
	Save.data.ach_milestones = {"normal": [], "hard": [], "nightmare": [], "challenge": []}
	Save.data.gold = 0
	var hard_first: Array = Save.progress_achievements("hard", {"kills": 80}, {"kills": 80})
	_expect(hard_first.size() == 1, "困难难度成就独立结算")
	_expect(Save.achievement_completed_count("hard") == 1 and Save.achievement_completed_count("normal") == 0
		and Save.achievement_completed_count("nightmare") == 0 and Save.achievement_completed_count(Data.CHALLENGE_MODE_ID) == 0,
		"成就按难度分开记录")
	_expect(Data.ach_set("normal").size() == 50 and Data.ach_set("hard").size() == 50
		and Data.ach_set("nightmare").size() == 50 and Data.ach_set(Data.CHALLENGE_MODE_ID).size() == 50,
		"四种难度各 50 个成就")
	_expect(int(Data.ach_set("hard")[0].target) > int(Data.ach_set("normal")[0].target)
		and int(Data.ach_set("nightmare")[0].target) > int(Data.ach_set("hard")[0].target)
		and int(Data.ach_set(Data.CHALLENGE_MODE_ID)[0].target) > int(Data.ach_set("normal")[0].target),
		"难度越高目标越高")
	_expect(String(Data.ach_name(Data.ach_set("hard")[0])).find("困难") >= 0, "困难成就名称带难度标签")
	_expect(String(Data.ach_name(Data.ach_set(Data.CHALLENGE_MODE_ID)[0])).find("血月挑战") >= 0,
		"血月挑战成就名称带难度标签")
	Save.data.gold = old_gold
	Save.data.ach = old_ach
	Save.data.ach_milestones = old_milestones


func _find_button_text(node: Node, text: String) -> bool:
	if node is Button and String(node.text) == Locale.t(text):
		return true
	for child in node.get_children():
		if _find_button_text(child, text):
			return true
	return false


# 音频开关为无文字胶囊控件，状态以 button_pressed 为准。
func _audio_button_matches(state: bool, button: Button, on: bool, _text: String) -> bool:
	return state and button.button_pressed == on


func _card_click_through(node: Node) -> bool:
	for child in node.get_children():
		if child is Control and not (child is BaseButton):
			if (child as Control).mouse_filter != Control.MOUSE_FILTER_IGNORE:
				return false
		if not _card_click_through(child):
			return false
	return true


func _test_ui() -> void:
	Save.data.difficulty = "hard"
	var ui = UIScript.new()
	add_child(ui)
	ui.show_title(Save.data)
	await get_tree().process_frame
	ui.show_register_gate()
	_expect(ui.register_gate_open(), "首次进入显示注册账号界面")
	_expect(ui.register_gate_btn.disabled, "未填写名字时不能创建账号")
	ui.register_gate_input.text = "测试玩家"
	ui._on_register_gate_text_changed("测试玩家")
	_expect(not ui.register_gate_btn.disabled, "填写名字后才允许创建账号")
	ui.close_register_gate()
	ui.set_account_ready(true)
	_expect(ui.difficulty_buttons.size() == 5, "大厅提供三个难度与全 BOSS、血月挑战模式按钮")
	_expect(ui.difficulty_buttons[1].button_pressed, "大厅高亮当前难度")
	var captured := [""]
	ui.difficulty_changed.connect(func(id: String): captured[0] = id)
	ui.difficulty_buttons[2].pressed.emit()
	_expect(captured[0] == "nightmare", "点击难度按钮发出切换请求")
	ui.difficulty_buttons[3].pressed.emit()
	_expect(captured[0] == Data.BOSS_MODE_ID, "点击全 BOSS 按钮发出特殊模式请求")
	ui.difficulty_buttons[4].pressed.emit()
	_expect(captured[0] == Data.CHALLENGE_MODE_ID, "点击血月挑战按钮发出付费模式请求")

	# 开局补给页：列出四种补给并支持切换携带。
	var supply_requests: Array = []
	ui.supply_selected.connect(func(id: String): supply_requests.append(id))
	ui.show_title(Save.data)
	ui._open_title_page(ui.supply_panel)
	await get_tree().process_frame
	_expect(ui.supply_panel.visible, "开局补给页可打开")
	_expect(ui.supply_list.get_child_count() == Data.SUPPLIES.size(), "补给页展示全部补给条目")
	ui.supply_list.get_child(0).get_child(0).get_child(1).pressed.emit()
	_expect(supply_requests.size() == 1 and String(supply_requests[0]) == String(Data.SUPPLIES[0].id),
		"点击补给按钮发出携带请求")
	ui.supply_panel.visible = false

	# 血月挑战选中时开始按钮切换为购票文案。
	Save.data.difficulty = Data.CHALLENGE_MODE_ID
	ui.refresh_hub(Save.data)
	_expect(ui.start_btn.text == Locale.t("购买门票并开局"), "血月挑战下开始按钮显示购票文案")
	Save.data.difficulty = "normal"
	ui.refresh_hub(Save.data)
	_expect(ui.start_btn.text == Locale.t("开 始 游 戏"), "普通难度下开始按钮恢复原文案")

	# 等级不足：大厅点击锁定角色/难度时应出现全局长条提醒。
	var old_best := int(Save.data.best_level)
	var old_chars: Array = Save.data.chars.duplicate()
	Save.data.best_level = 1
	Save.data.chars = ["shadow"]
	ui.refresh_hub(Save.data)
	_expect(_button_text(ui.char_box.get_child(1)).find("Lv4") >= 0, "锁定角色卡显示所需账号等级")
	ui.toast_warning(Locale.t("账号等级不足 · 需要 Lv%d（当前 Lv%d）") % [4, 1])
	_expect(ui.toast_panel.visible, "等级不足提醒以长条横幅显示")
	_expect(ui.toast_panel.get_parent() == ui.root and ui.toast_panel.z_index >= 100, "长条提醒挂在全局层并位于 HUD 之上")
	_expect(not ui.hud.is_ancestor_of(ui.toast_panel), "长条提醒不依附 HUD，大厅同样可见")
	var warn_style := ui.toast_panel.get_theme_stylebox("panel") as StyleBoxFlat
	_expect(warn_style != null and warn_style.border_color == ui.C_BLOOD, "等级不足提醒使用红色描边")
	_expect(ui.toast_label.text.find("Lv4") >= 0 and ui.toast_label.text.find("Lv1") >= 0, "提醒包含所需等级与当前等级")
	ui._process(3.0)
	_expect(not ui.toast_panel.visible, "长条提醒到时自动消失")
	ui.toast(Locale.t("进度已保存 · 可在作战记录中继续"))
	var info_style := ui.toast_panel.get_theme_stylebox("panel") as StyleBoxFlat
	_expect(ui.toast_panel.visible and info_style != null and info_style.border_color == ui.C_GOLD, "普通提示仍以金色长条显示")
	Save.data.best_level = old_best
	Save.data.chars = old_chars
	ui.refresh_hub(Save.data)

	var game := Node2D.new()
	game.set_script(GameScript)
	get_tree().root.add_child(game)
	game.set_process(false)
	game.set_physics_process(false)
	Save.data.difficulty = "normal"
	game.setup("shadow")
	ui.show_hud()
	ui.update_hud(game)
	await get_tree().process_frame
	_expect(ui.goals_box.get_child_count() == 3, "HUD 展示三个本局目标")
	Save.data.difficulty = Data.BOSS_MODE_ID
	game.setup("shadow")
	game.run.t = 42.0
	ui.update_hud(game)
	_expect(ui.timer_label.text == "04:18", "全 BOSS 发育期 HUD 显示五分钟倒计时")
	_expect(ui.sub_label.text == Locale.t("发育倒计时 · 击杀 %d · ◆ %d") % [0, 0], "全 BOSS HUD 标明发育倒计时阶段")
	game.run.t = 302.0
	game.run.boss_phase_started = true
	game.run.boss_kills = 2
	game.run.boss_n = 2
	game._spawn_next_rush_boss()
	ui.update_hud(game)
	_expect(ui.timer_label.text == "00:02", "连战阶段 HUD 改记连战经过时间")
	_expect(ui.boss_name_label.text == Locale.t("血月巨像 · 第 %d/%d 战") % [3, 6], "BOSS 血条显示当前连战场次")
	Save.data.difficulty = "normal"
	game.setup("shadow")
	ui.update_hud(game)

	# 血月祭坛面板：靠近显示、按钮状态随金币联动、离开隐藏。
	game.run.gold = 600
	game.run.altar_revive_used = false
	ui.show_altar(game)
	_expect(ui.altar_wrap.visible and ui._altar_buttons.size() == Data.ALTAR_OFFERS.size(), "靠近祭坛显示购买面板")
	_expect(not ui._altar_buttons[0].btn.disabled, "金币充足时祭坛按钮可用")
	_expect(not ui._altar_buttons[3].btn.disabled, "复活未购买时按钮可用")
	game.run.gold = 50
	ui.update_hud(game)
	_expect(ui._altar_buttons[0].btn.disabled and ui._altar_buttons[1].btn.disabled, "金币不足时按钮置灰")
	game.run.gold = 500
	game.run.altar_revive_used = true
	ui.update_hud(game)
	_expect(ui._altar_buttons[3].btn.disabled, "复活限购后按钮置灰")
	var altar_clicks: Array = []
	ui.altar_buy_requested.connect(func(id: String): altar_clicks.append(id))
	ui._altar_buttons[2].btn.pressed.emit()
	_expect(altar_clicks.size() == 1 and String(altar_clicks[0]) == "buff", "点击祭坛按钮发出购买请求")
	await get_tree().process_frame
	# 面板整体上移到技能栏之上，不再压住屏幕最下方的技能名称。
	var altar_rect: Rect2 = ui.altar_wrap.get_global_rect()
	var slots_rect: Rect2 = ui.slots_box.get_global_rect()
	_expect(altar_rect.position.y < slots_rect.position.y and not altar_rect.intersects(slots_rect),
		"祭坛面板不遮挡底部技能栏")
	ui.hide_altar()
	_expect(not ui.altar_wrap.visible, "离开祭坛后隐藏面板")

	ui.show_codex()
	_expect(ui.codex_panel.visible, "图鉴页可打开")
	_expect(_find_label(ui.codex_panel, "武器"), "图鉴包含武器分类")
	_expect(_find_label(ui.codex_panel, "觉醒配方"), "图鉴包含觉醒配方")
	_expect(_find_label(ui.codex_panel, "祭坛补给"), "图鉴包含祭坛补给分类")
	_expect(_find_label(ui.codex_panel, Locale.t(String(Data.ALTAR_OFFERS[0].name))), "图鉴列出祭坛补给条目")
	var has_altar_art := false
	var has_offer_icon := false
	for node in ui.codex_panel.find_children("*", "TextureRect", true, false):
		if node.texture == null:
			continue
		var tex_path := String(node.texture.resource_path)
		if tex_path.contains("icons/altar/altar.png"):
			has_altar_art = true
		elif tex_path.contains("icons/altar/"):
			has_offer_icon = true
	_expect(has_altar_art and has_offer_icon, "图鉴祭坛分区加载祭坛插画与补给图标")
	ui.codex_panel.visible = false

	var log_before: int = ui.lan_event_log.get_child_count()
	ui.show_room_event("peer_joined", "好友A 进入了房间")
	_expect(ui.lan_banner.visible, "房间事件横幅立即可见")
	_expect(ui.lan_banner_label.text == Locale.t("好友A 进入了房间"), "横幅显示事件文本")
	_expect(ui.lan_event_log.get_child_count() == log_before + 1, "房间事件写入动态列表")
	_expect(ui.lan_banner.z_index >= 100, "事件横幅位于界面最上层")
	ui.refresh_lan_players({1: {"name": "主机", "char": "shadow", "ready": false}})
	_expect(ui.lan_players_box.get_child_count() == 2, "未满员时显示等待好友占位")
	ui.refresh_lan_players({1: {"name": "主机", "char": "shadow", "ready": true},
		2: {"name": "好友", "char": "ranger", "ready": false}})
	_expect(ui.lan_players_box.get_child_count() == 2, "满员时显示两名玩家")

	# 联机房间：双方可选难度与自己的角色，等级不足时给出明确提示。
	var gate_roster := {1: {"name": "主机", "char": "shadow", "ready": true, "level": 20},
		2: {"name": "好友", "char": "ranger", "ready": true, "level": 8}}
	Net.room_difficulty = "nightmare"
	ui.refresh_lan_players(gate_roster)
	ui.refresh_lan_setup(gate_roster, "nightmare")
	_expect(ui.lan_gate_label.text.find("好友") >= 0, "联机房间提示等级不足的玩家")
	_expect(ui.lan_start_test_btn.disabled, "等级不足时开始按钮不可用")
	_expect(ui.lan_difficulty_buttons.size() == 3 and ui.lan_char_buttons.size() == 3, "联机房间可选择难度与角色")
	_expect(ui.lan_difficulty_buttons[2].button_pressed, "联机房间高亮当前难度")
	_expect(ui.lan_char_buttons[1].disabled, "账号等级不足的角色在联机房间不可选")
	Net.room_difficulty = "hard"
	ui.refresh_lan_players(gate_roster)
	ui.refresh_lan_setup(gate_roster, "hard")
	_expect(ui.lan_gate_label.text.find("好友") == -1, "难度降到双方都达标后提示消失")
	Net.room_difficulty = "normal"

	ui.show_lan_exit_confirm()
	_expect(ui.lan_exit_open(), "联机中 Esc 打开联机菜单而不是直接断开")
	var exit_pressed := [false]
	ui.lan_exit_confirmed.connect(func(): exit_pressed[0] = true)
	ui.lan_exit_confirm_btn.pressed.emit()
	_expect(exit_pressed[0], "确认离开按钮才发出断开请求")
	ui.hide_lan_exit_confirm()
	_expect(not ui.lan_exit_open(), "继续游戏可关闭联机菜单")

	ui.set_self_paused(false)
	ui.show_lan_exit_confirm()
	_expect(ui.lan_pause_btn.text == Locale.t("暂停游戏"), "联机菜单提供暂停游戏按钮")
	var pause_events: Array = []
	ui.lan_pause_toggled.connect(func(value: bool): pause_events.append(value))
	ui.lan_pause_btn.pressed.emit()
	_expect(pause_events.size() == 1 and bool(pause_events[0]), "点击暂停发出暂停请求")
	ui.set_self_paused(true)
	_expect(ui.lan_pause_btn.text == Locale.t("恢复游戏"), "暂停后按钮变为恢复游戏")
	ui.hide_lan_exit_confirm()
	ui.set_self_paused(false)

	# 局内音频：暂停与联机菜单的开关引用全部保留，连续点击时状态和下拉同步。
	var old_sfx := bool(Save.data.get("sfx", true))
	var old_music := String(Save.data.get("music", "auto"))
	_expect(ui.sfx_buttons.size() == 3 and ui.music_buttons.size() == 3,
		"大厅/暂停/联机音效开关与音乐开关均已注册")
	ui._save["sfx"] = true
	ui._sync_sfx_buttons()
	var sfx_events: Array = []
	ui.sfx_toggled.connect(func(on: bool): sfx_events.append(on))
	var pause_sfx: Button = ui.sfx_buttons[1]
	pause_sfx.button_pressed = false
	var all_sfx_off := sfx_events == [false]
	for button in ui.sfx_buttons:
		all_sfx_off = _audio_button_matches(all_sfx_off, button, false, "音效 关")
	_expect(all_sfx_off, "暂停菜单关闭音效后所有开关同步为关")
	pause_sfx.button_pressed = true
	var all_sfx_on := sfx_events == [false, true]
	for button in ui.sfx_buttons:
		all_sfx_on = _audio_button_matches(all_sfx_on, button, true, "音效 开")
	_expect(all_sfx_on, "同一音效开关再次点击可恢复并同步为开")

	ui._save["music"] = "auto"
	ui._sync_music_buttons()
	ui._fill_music_pickers()
	var music_events: Array = []
	ui.music_change_requested.connect(func(id: String): music_events.append(id))
	var pause_music: Button = ui.music_buttons[1]
	pause_music.button_pressed = false
	var all_music_off := music_events == ["off"]
	for button in ui.music_buttons:
		all_music_off = _audio_button_matches(all_music_off, button, false, "音乐 关")
	for picker in ui.music_pickers:
		all_music_off = all_music_off and picker.selected == 0
	_expect(all_music_off, "局内音乐关闭后开关与曲目下拉同步")
	pause_music.button_pressed = true
	var all_music_on := music_events == ["off", "auto"]
	for button in ui.music_buttons:
		all_music_on = _audio_button_matches(all_music_on, button, true, "音乐 开")
	for picker in ui.music_pickers:
		all_music_on = all_music_on and picker.selected == 1
	_expect(all_music_on, "局内音乐可再次开启且不改音效按钮")
	ui._save["sfx"] = old_sfx
	ui._save["music"] = old_music
	Save.data.sfx = old_sfx
	Save.data.music = old_music
	ui._sync_sfx_buttons()
	ui._sync_music_buttons()
	ui._fill_music_pickers()

	var card: Button = ui._card_button({"cls": "passive", "kind": "被动", "name": "致命",
		"desc": "暴击伤害 +30%", "lv": "Lv0 → 1"})
	_expect(card.action_mode == BaseButton.ACTION_MODE_BUTTON_PRESS, "强化卡按下立即响应")
	_expect(_card_click_through(card), "强化卡内容区不拦截点击")
	card.free()

	Save.clear_resume()
	var resume_at := int(Time.get_unix_time_from_system())
	Save.save_resume({"t": 30.0}, {"at": resume_at, "minutes": 1,
		"kills": 5, "levels": {1: 5}, "boss": false, "win": false, "difficulty": "normal", "goals": 0})
	var record_row: Control = ui._record_row({"at": resume_at, "minutes": 1,
		"kills": 5, "levels": {1: 5}, "boss": false, "win": false, "difficulty": "normal",
		"goals": 0, "resumable": true})
	_expect(_find_button_text(record_row, "继续作战"), "历史记录中显示继续作战按钮")
	_expect(_find_button_text(record_row, "删除存档"), "历史记录提供单独的删除续战存档入口")
	record_row.free()
	var long_levels := ui._record_levels_text({1: 2, 2: 3, 3: 4, 4: 5, 5: 6, 6: 7})
	_expect(long_levels.find("等 6 级") >= 0 and long_levels.find("Lv1") == -1, "等级分布只展示最高 4 级")
	Save.clear_resume()

	Save.add_battle_record({"at": int(Time.get_unix_time_from_system()) + 60, "minutes": 30,
		"kills": 900, "levels": {1: 20, 2: 30, 3: 40, 4: 50, 5: 60, 6: 70, 7: 80, 8: 90},
		"boss": true, "win": true, "difficulty": "nightmare", "goals": 3})
	ui.show_title(Save.data)
	ui.show_records()
	await get_tree().process_frame
	await get_tree().process_frame
	var view_width := ui.get_viewport().get_visible_rect().size.x
	_expect(ui.records_actions_panel.get_global_rect().end.x <= view_width + 1.0,
		"作战记录右侧操作栏完整显示")

	ui.show_title(Save.data)
	ui.show_achievements()
	await get_tree().process_frame
	await get_tree().process_frame
	_expect(ui.ach_list.get_child_count() == Data.ach_set("normal").size(), "成就页展示当前难度全部 50 项")
	_expect(ui.ach_summary.text.find("50") >= 0, "成就页显示成就总数")
	_expect(ui.ach_tabs.get_child_count() == 4, "成就页提供四种难度切换（含血月挑战）")
	ui._on_ach_difficulty_pressed("nightmare")
	await get_tree().process_frame
	_expect(ui.ach_difficulty == "nightmare" and ui.ach_list.get_child_count() == Data.ach_set("nightmare").size(),
		"切换到噩梦难度成就页")
	_expect(ui.ach_summary.text == Locale.t("已完成 %d / %d") % [Save.achievement_completed_count("nightmare"), 50],
		"噩梦成就页使用独立进度")
	ui._on_ach_difficulty_pressed("normal")
	await get_tree().process_frame
	_expect(ui.ach_difficulty == "normal", "切回普通难度成就页")
	_expect(ui.ach_line != null, "HUD 显示当前成就进度")
	ui.achievements_panel.visible = false
	game.run.goals = [{"id": "t", "kind": "kills", "target": 1, "text": "测试", "gold": 50,
		"cur": 1.0, "done": true, "failed": false}]
	ui.show_gameover(game.run, 12, true)
	_expect(ui.over_screen.visible, "通关结算面板打开")
	_expect(ui.over_title.text == Locale.t("血 月 通 关"), "通关结算使用通关标题")
	_expect(ui.over_frame.victory, "通关结算显示金冠胜利边框")
	ui.show_gameover(game.run, 12, true, 4000)
	_expect(_find_label(ui.over_screen, "+4000 ◆") and _find_label(ui.over_screen, Locale.t("门票返还")),
		"血月挑战通关结算展示门票返还")
	ui.show_gameover(game.run, 12, false)
	_expect(ui.over_title.text == Locale.t("血 月 退 潮"), "失败结算使用退潮标题")
	_expect(not ui.over_frame.victory, "失败结算显示灰银残月边框")

	ui.show_title(Save.data)
	ui.show_settings()
	var settings_back := ui.back()
	var settings_closed := await _wait_page_closed(ui.settings_panel)
	_expect(settings_back and settings_closed, "Esc 从设置页返回大厅")
	ui.show_title(Save.data)
	ui.show_accounts()
	ui.show_delete_account()
	var delete_back := ui.back()
	var delete_closed := await _wait_page_closed(ui.delete_panel)
	_expect(delete_back and delete_closed and ui.account_panel.visible, "Esc 先关闭注销确认并回到账号页")
	var account_back := ui.back()
	var account_closed := await _wait_page_closed(ui.account_panel)
	_expect(account_back and account_closed, "再按 Esc 从账号页返回大厅")
	_expect(not ui.back(), "大厅没有子页面时 Esc 不改变界面")
	ui.show_records()
	var records_back := ui.back()
	var records_closed := await _wait_page_closed(ui.records_panel)
	_expect(records_back and records_closed, "Esc 从作战记录返回大厅")

	var hard_row: Control = ui._record_row({"at": 0, "minutes": 5, "kills": 3, "levels": {}, "difficulty": "nightmare", "boss": false})
	var row_text := ""
	for label in hard_row.find_children("*", "Label", true, false):
		row_text += (label as Label).text
	_expect(row_text.find("噩梦") >= 0, "作战记录显示当时的难度")
	hard_row.free()

	var rename_requests: Array = []
	ui.account_rename_requested.connect(func(name: String, new_name: String): rename_requests.append([name, new_name]))
	ui.show_accounts()
	ui.account_picker.select(0)
	ui.rename_input.text = "改名测试"
	ui._on_rename_pressed()
	_expect(rename_requests.size() == 1 and String(rename_requests[0][1]) == "改名测试", "账号页发出重命名请求")
	ui.show_title(Save.data)

	ui.queue_free()
	game.stop()
	game.queue_free()
	await get_tree().process_frame


func _test_motion_ui() -> void:
	var ui = UIScript.new()
	add_child(ui)
	ui.show_title(Save.data)
	await get_tree().create_timer(0.26).timeout
	_expect(ui.selection_panel != null and ui.difficulty_grid != null and ui.difficulty_desc != null,
		"大厅选择区包含角色、难度与说明分组")
	_expect(ui.char_box.get_child_count() == 3 and ui.difficulty_grid.columns == 5,
		"标准宽度下三角色横排且五种模式同排")
	var hot_zones := true
	for button in ui.difficulty_buttons:
		hot_zones = hot_zones and button.custom_minimum_size.y >= 46.0
	_expect(hot_zones, "所有难度按钮保留足够操作热区")
	var current_diff := String(Save.data.get("difficulty", "normal"))
	_expect(ui.difficulty_desc.text == Locale.t(String(Data.DIFFICULTIES[current_diff].desc)),
		"难度说明同步当前选中模式")
	var selection_rect: Rect2 = ui.selection_panel.get_global_rect()
	_expect(selection_rect.encloses(ui.char_box.get_global_rect())
		and selection_rect.encloses(ui.difficulty_grid.get_global_rect()), "角色与难度控件不越出选择面板")
	ui._layout_title(1000.0)
	_expect(ui.difficulty_grid.columns == 2, "窄宽度下难度自动调整为两列")
	var cards_adapt := true
	for card in ui.char_box.get_children():
		cards_adapt = cards_adapt and card.custom_minimum_size.x >= 150.0 and card.custom_minimum_size.x < 224.0
	_expect(cards_adapt, "窄宽度下角色卡缩小但保留可读热区")
	ui._layout_title(1280.0)
	_expect(ui.difficulty_grid.columns == 5, "宽度恢复后难度回到五列")

	var buttons: Array = ui.root.find_children("*", "Button", true, false)
	var all_bound: bool = buttons.size() > 30
	for button in buttons:
		all_bound = all_bound and button.has_meta("feedback_bound")
	all_bound = all_bound and ui.language_picker.has_meta("feedback_bound") and ui.account_picker.has_meta("feedback_bound")
	_expect(all_bound, "所有按钮与下拉框接入统一悬停反馈")
	var button: Button = ui.start_btn
	var normal := button.get_theme_stylebox("normal") as StyleBoxFlat
	button.mouse_entered.emit()
	await get_tree().create_timer(0.20).timeout
	_expect(button.scale.x > 1.015 and normal.bg_color.is_equal_approx(button.get_meta("hover_bg")),
		"悬停同时产生底色变化与轻微放大")
	button.button_down.emit()
	await get_tree().create_timer(0.10).timeout
	_expect(button.scale.x < 1.0, "按钮按下提供清晰压缩反馈")
	button.button_up.emit()
	await get_tree().create_timer(0.18).timeout
	_expect(button.scale.x > 1.0, "松开且仍悬停时恢复抬升状态")
	button.mouse_exited.emit()
	await get_tree().create_timer(0.18).timeout
	_expect(button.scale.is_equal_approx(Vector2.ONE), "移出按钮后尺寸完全复原")
	var upgrade_card: Button = ui._card_button({"cls": "passive", "kind": "被动", "name": "致命",
		"desc": "暴击伤害 +30%", "lv": "Lv0 → 1"})
	_expect(upgrade_card.has_meta("feedback_bound"), "动态升级卡同样具有悬停反馈")
	upgrade_card.free()

	ui.show_settings()
	_expect(ui.settings_panel.visible and ui.settings_panel.modulate.a < 1.0
		and bool(ui.title_home.get_meta("page_closing", false)) and ui.transition_blocker.visible,
		"页面入场与旧页退场同时开始")
	await get_tree().create_timer(0.26).timeout
	_expect(ui.settings_panel.modulate.a == 1.0 and not ui.title_home.visible
		and ui._transition_jobs == 0 and not ui.transition_blocker.visible, "入场结束释放输入并隐藏旧主页内容")
	var returned := ui.back()
	_expect(returned and bool(ui.settings_panel.get_meta("page_closing", false)) and ui.title_home.visible,
		"返回时旧页退场与主页入场并行")
	await get_tree().create_timer(0.26).timeout
	_expect(not ui.settings_panel.visible and ui.title_home.visible and ui.title_home.modulate.a == 1.0,
		"退场完成后主页恢复且子页隐藏")
	ui.show_hud()
	await get_tree().create_timer(0.26).timeout
	_expect(ui.hud.visible and not ui.title_screen.visible and ui.hud.modulate.a == 1.0,
		"主页到战斗 HUD 使用完整交叉过渡")
	ui.show_title(Save.data)
	await get_tree().create_timer(0.26).timeout
	_expect(ui.title_screen.visible and not ui.hud.visible and ui._page_tweens.is_empty()
		and ui._transition_jobs == 0 and not ui.transition_blocker.visible, "战斗返回主页后无动画或输入屏蔽残留")
	ui.queue_free()
	await get_tree().process_frame


func _test_background_moon_removed() -> void:
	var bg_script: Script = load("res://scripts/bg.gd")
	var method_names := []
	for method in bg_script.get_script_method_list():
		method_names.append(String(method.name))
	_expect(not method_names.has("_draw_moon"), "对局背景不再绘制旧版程序化血月")


func _test_weapon_art() -> void:
	_expect(WeaponArt.ICONS.size() == 17, "技能图共 17 张（6 武器 + 11 被动）")
	for id in Data.WEAPONS.keys():
		_expect(WeaponArt.has(String(id)), "武器 %s 已挂载图鉴技能图" % id)
	for id in Data.PASSIVE.keys():
		_expect(WeaponArt.has(String(id)), "被动 %s 已挂载图鉴技能图" % id)
	var tex: Texture2D = WeaponArt.icon("blade")
	_expect(tex != null and tex.get_width() == 256, "技能图为 256px 透明贴图")
	_expect(WeaponArt.icon("nope") == null, "未知技能无图鉴资源")


func _test_audio_effects() -> void:
	Audio.init()
	var new_names := ["crit", "bossdie", "elite", "bossfinal", "heal", "lowhp", "enemyshoot", "split",
		"win", "achieve", "milestone", "hover", "page", "toggle", "altar", "buy"]
	var legacy_names := ["hit", "kill", "shoot", "hurt", "coin", "dash", "pickup", "levelup",
		"evolve", "boss", "boom", "click", "deny", "dead"]
	var missing := []
	for sound in new_names + legacy_names:
		if not Audio._cache.has(sound):
			missing.append(sound)
	_expect(missing.is_empty(), "音效库 30 个全部注册（缺失：%s）" % str(missing))
	for sound in new_names:
		var stream: AudioStreamWAV = Audio._cache[sound]
		_expect(stream != null and stream.data.size() > 0 and int(stream.mix_rate) == 22050,
			"音效 %s 合成为有效 22050Hz PCM" % sound)
	# 旋律音效时长与音符序列一致（允许 10ms 合成取整误差）。
	var win_stream: AudioStreamWAV = Audio._cache["win"]
	var win_dur := float(win_stream.data.size()) / 2.0 / 22050.0
	_expect(absf(win_dur - 0.65) < 0.01, "胜利音效 4 音符约 0.65 秒")
	var low_stream: AudioStreamWAV = Audio._cache["lowhp"]
	var low_dur := float(low_stream.data.size()) / 2.0 / 22050.0
	_expect(absf(low_dur - 0.35) < 0.01, "低血量心跳含静音间隔约 0.35 秒")
	# 高频音效节流：同一音效在节流窗口内不重复占用播放器。
	Audio._last_ms.clear()
	Audio.play("hover")
	var idx_after_first: int = Audio._idx
	Audio.play("hover")
	_expect(Audio._idx == idx_after_first, "hover 高频节流生效（窗口内不重复播放）")
	Audio._last_ms.erase("hover")
	Audio.play("hover")
	_expect(Audio._idx != idx_after_first, "节流窗口过后 hover 可再次播放")
	# 音效与局内音乐互不影响：音效关闭仍可播音乐，音乐关闭仍可播音效。
	var old_sfx := bool(Save.data.get("sfx", true))
	var old_music := String(Save.data.get("music", "auto"))
	Audio.stop_music()
	Save.data.sfx = false
	Save.data.music = "auto"
	Audio.start_music()
	_expect(Audio._music_player != null and Audio._music_player.playing, "音效关闭时局内音乐仍可播放")
	var muted_idx: int = Audio._idx
	Audio.play("click")
	_expect(Audio._idx == muted_idx, "音效关闭时游戏音效保持静音")
	Audio.stop_music()
	Save.data.sfx = true
	Save.data.music = "off"
	Audio.start_music()
	_expect(not Audio._music_player.playing, "音乐关闭时不依赖音效状态启动")
	var sound_on_idx: int = Audio._idx
	Audio.play("click")
	_expect(Audio._idx != sound_on_idx, "音乐关闭时游戏音效仍可播放")
	var main = MainScript.new()
	var paused_game = GameScript.new()
	paused_game.visible = true
	paused_game.state = "paused"
	main.game = paused_game
	main._on_music_changed("auto")
	_expect(Audio._music_player != null and Audio._music_player.playing, "暂停菜单中关闭后再开启音乐会立即恢复")
	main.free()
	paused_game.free()
	Audio.stop_music()
	Save.data.sfx = old_sfx
	Save.data.music = old_music
	# 关键接入点抽查：三个脚本中存在对应触发调用。
	var game_src: String = (load("res://scripts/game.gd") as Script).source_code
	_expect(game_src.contains('Audio.play("crit" if crit else "hit")'), "暴击命中使用专属音效")
	_expect(game_src.contains('Audio.play("bossdie")'), "BOSS 击杀使用专属音效")
	_expect(game_src.contains('Audio.play("elite")'), "精英来袭使用专属音效")
	_expect(game_src.contains('Audio.play("bossfinal")'), "最终 BOSS 登场使用专属音效")
	_expect(game_src.contains('Audio.play("heal")'), "回血使用专属音效")
	_expect(game_src.contains('Audio.play("lowhp")') and game_src.contains("lowhp_played"), "低血量警告带一次性武装标记")
	_expect(game_src.contains('Audio.play("enemyshoot")'), "敌方弹幕使用专属音效")
	_expect(game_src.contains('Audio.play("split")'), "分裂体分裂使用专属音效")
	_expect(game_src.contains('Audio.play("altar")'), "祭坛降临使用专属音效")
	_expect(game_src.contains('Audio.play("buy")'), "祭坛购买使用专属音效")
	var main_src: String = (load("res://scripts/main.gd") as Script).source_code
	_expect(main_src.contains('Audio.play("win" if win else "dead")'), "结算胜利使用专属音效")
	_expect(main_src.contains('Audio.play("achieve")'), "成就达成使用专属音效")
	_expect(main_src.contains('Audio.play("milestone")'), "里程碑奖励使用专属音效")
	_expect(main_src.contains('Audio.play("buy")'), "大厅购买使用专属音效")
	var sfx_handler := main_src.get_slice("func _on_sfx_toggled", 1).get_slice("func _on_music_changed", 0)
	_expect(not sfx_handler.contains("Audio.start_music") and not sfx_handler.contains("Audio.stop_music"),
		"音效开关不再启动或停止局内音乐")
	var ui_src: String = (load("res://scripts/ui.gd") as Script).source_code
	_expect(ui_src.contains('Audio.play("page")'), "页面切换使用专属音效")
	_expect(ui_src.contains('Audio.play("hover")') and ui_src.contains("_hover_blip"), "按钮悬停使用专属轻响")
	_expect(ui_src.contains('Audio.play("toggle")'), "音效开关使用专属音效")


func _test_music_and_copyright() -> void:
	# 曲目加载：assets/music 下 20 首 ogg 全部可加载且循环行为由播放模式控制。
	var tracks: Array = Audio.music_tracks()
	_expect(tracks.size() == 20, "局内音乐共 20 首 ogg 曲目加载成功")
	for i in 20:
		_expect(tracks.has("dream_%02d" % (i + 1)), "曲目 dream_%02d 已注册" % (i + 1))
	if not tracks.is_empty():
		var stream = Audio._music_streams[tracks[0]]
		_expect(stream is AudioStreamOggVorbis and not bool(stream.loop), "背景音乐为 ogg 流且默认不循环（由播放模式控制）")
	# 曲目详情：真实曲名与作者标注。
	var info: Dictionary = Audio.track_info("dream_02")
	_expect(String(info.title) == "Fallen Down" and String(info.artist) == "Toby Fox", "Fallen Down 标注 Toby Fox（Undertale）")
	var info2: Dictionary = Audio.track_info("dream_18")
	_expect(String(info2.artist) == "Instupendo", "Six Forty Seven 标注 Instupendo")
	var blank: Dictionary = Audio.track_info("dream_03")
	_expect(String(blank.artist).is_empty(), "未确认作者的曲目留空待考")
	# 存档持久化：off/auto/曲目合法，旧档 random 与已废弃曲目回退 auto。
	_expect(Save.MUSIC_CHOICES.has("auto") and Save.MUSIC_CHOICES.has("off"), "音乐选择合法值包含 off 与 auto")
	var profile := Save._normalise_profile({"music": "dream_05"})
	_expect(String(profile.music) == "dream_05", "存档保留合法曲目选择")
	profile = Save._normalise_profile({"music": "random"})
	_expect(String(profile.music) == "auto", "旧档 random 回退 auto")
	profile = Save._normalise_profile({"music": "m1"})
	_expect(String(profile.music) == "auto", "已废弃曲目回退 auto")
	# 播放模式：loop/random/single 合法值校验，非法值回退随机。
	_expect(Save.MUSIC_MODE_CHOICES == ["loop", "random", "single"], "播放模式包含列表循环/随机/单曲循环")
	profile = Save._normalise_profile({"music_mode": "single"})
	_expect(String(profile.music_mode) == "single", "存档保留单曲循环模式")
	profile = Save._normalise_profile({"music_mode": "nope"})
	_expect(String(profile.music_mode) == "random", "非法播放模式回退随机")
	# UI 接入：设置页音乐区、局内暂停/联机菜单设置块与版权署名。
	var ui_src: String = (load("res://scripts/ui.gd") as Script).source_code
	_expect(ui_src.contains("_fill_music_pickers") and ui_src.contains("_update_track_detail"), "设置页提供曲目下拉与详情标注")
	_expect(ui_src.contains("_build_audio_settings"), "局内暂停/联机菜单提供音效与音乐设置块")
	_expect(ui_src.contains("music_mode_change_requested"), "播放模式通过信号同步到主控")
	_expect(ui_src.contains("作者待考") or ui_src.contains("track_info"), "曲目详情含作者标注")
	_expect(ui_src.contains("© 2026 正铭怜羽official"), "主页包含版权署名")
	var main_src: String = (load("res://scripts/main.gd") as Script).source_code
	_expect(main_src.contains("Audio.start_music()") and main_src.contains("Audio.stop_music()"), "对局开始/结束联动背景音乐")
	_expect(main_src.contains("_on_music_mode_changed") and main_src.contains("Audio.set_music_mode"), "播放模式变更即时生效")


func _run() -> void:
	if not Save.has_account():
		Save.register_account("测试玩家")
	_test_data_tables()
	_test_difficulty_scaling()
	_test_meta_expansion()
	_test_supply()
	_test_altar()
	_test_waves_and_victory()
	_test_boss_rush()
	_test_boss_rush_resume()
	_test_goals()
	_test_room_events()
	_test_lan_level_gate()
	_test_network_difficulty()
	_test_network_pause()
	_test_resume()
	_test_achievements()
	_test_achievement_milestones()
	_test_difficulty_achievements()
	_test_level_gates()
	_test_dash_direction()
	_test_background_moon_removed()
	_test_weapon_art()
	_test_audio_effects()
	_test_music_and_copyright()
	await _test_ui()
	await _test_motion_ui()
	print("PROGRESSION TESTS: %d checks, %d failures" % [checks, failures])
	get_tree().quit(0 if failures == 0 else 1)
