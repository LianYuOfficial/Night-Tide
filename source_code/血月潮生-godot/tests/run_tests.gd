extends SceneTree
## 隔离存档回归测试。运行时需将 APPDATA 指向临时目录。

const SaveScript := preload("res://scripts/save.gd")
const Protocol := preload("res://scripts/net_protocol.gd")

class CatalogStub:
	extends Node
	var CHARACTERS := {"shadow": {}, "witch": {}, "ranger": {}}
	var SKINS := {"classic": {}, "cat": {}, "dog": {}}
	var META := [{"id": "dmg", "max": 8}]
	var DIFFICULTIES := {"normal": {}, "hard": {}, "nightmare": {}}
	var DIFFICULTY_ORDER := ["normal", "hard", "nightmare"]
	var ACHIEVEMENTS := []
	var SUPPLIES := [{"id": "reroll", "cost": 100}]

	func ach_set(_difficulty: String) -> Array:
		var list: Array = []
		for i in 50:
			list.append({"kind": "kills", "target": 50, "tier": "Ⅰ"})
		return list

	func ach_best(kind: String) -> bool:
		return kind in ["survive", "level", "evolve"]

	func supply_by_id(id: String) -> Dictionary:
		for s in SUPPLIES:
			if String(s.id) == id:
				return s
		return {}

	func supply_cost(id: String) -> int:
		return int(supply_by_id(id).get("cost", 0))

	func supply_valid(id: String) -> bool:
		return not supply_by_id(id).is_empty()

var failures := 0
var checks := 0
var test_root := ""


func _initialize() -> void:
	call_deferred("_run")


func _expect(condition: bool, message: String) -> void:
	checks += 1
	if condition:
		print("PASS: ", message)
	else:
		failures += 1
		printerr("FAIL: ", message)


func _write(path: String, text: String) -> void:
	var file := FileAccess.open(path, FileAccess.WRITE)
	_expect(file != null, "可写入测试文件 " + path.get_file())
	if file != null:
		file.store_string(text)
		file.close()


func _json(path: String) -> Dictionary:
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		return {}
	var parsed = JSON.parse_string(file.get_as_text())
	file.close()
	return parsed if typeof(parsed) == TYPE_DICTIONARY else {}


func _new_store(case_name: String, auto_ready := true):
	var directory := test_root.path_join(case_name)
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(directory))
	var store = SaveScript.new()
	store._catalog = CatalogStub.new()
	store.accounts_path = directory.path_join("accounts.json")
	store.legacy_path = directory.path_join("save.json")
	if auto_ready:
		root.add_child(store)
		if not store.has_account():
			store.register_account("测试玩家")
	return store


func _remove_tree(path: String) -> void:
	var directory := DirAccess.open(path)
	if directory == null:
		return
	for file in directory.get_files():
		directory.remove(file)
	for child in directory.get_directories():
		_remove_tree(path.path_join(child))
	DirAccess.remove_absolute(ProjectSettings.globalize_path(path))


func _test_first_run_requires_account() -> void:
	var store = _new_store("first_run", false)
	root.add_child(store)
	_expect(not store.has_account(), "首次进入没有默认账号")
	_expect(store.account_names().is_empty(), "首次进入账号列表为空")
	_expect(not FileAccess.file_exists(store.accounts_path), "未注册前不写入账号存档")
	_expect(not bool(store.register_account("   ").ok), "空名字无法创建账号")
	_expect(not store.has_account(), "未填写名字不能开始游戏")
	var created = store.register_account("新玩家")
	_expect(bool(created.ok) and store.has_account() and store.current_name == "新玩家", "创建账号后才能开始游戏")
	_expect(int(_json(store.accounts_path).get("accounts", {}).get("新玩家", {}).get("gold", -1)) == 0, "新账号写入存档")
	_expect(not store.data.has("game_id") and not store.data.has("social_token"), "新账号不包含线上社交字段")
	_expect(not _json(store.accounts_path).accounts["新玩家"].has("game_id")
		and not _json(store.accounts_path).accounts["新玩家"].has("social_token"), "账号存档不包含线上社交字段")
	store.queue_free()


func _test_atomic_and_recovery() -> void:
	var store = _new_store("atomic")
	_expect(int(_json(store.accounts_path).get("version", 0)) == SaveScript.SAVE_VERSION, "新存档写入 v2")
	_expect(not FileAccess.file_exists(store.accounts_path + ".tmp"), "成功保存后无临时文件残留")
	store.data.gold = 25
	_expect(store.save_to_disk(), "第一次进度保存成功")
	store.data.gold = 50
	_expect(store.save_to_disk(), "第二次进度保存可替换主文件")
	_expect(int(_json(store.accounts_path).accounts["测试玩家"].gold) == 50, "主文件保存最新进度")
	_expect(int(_json(store.accounts_path + ".bak").accounts["测试玩家"].gold) == 25, "备份保存上一次有效进度")
	_write(store.accounts_path, "{broken")
	store.load_from_disk()
	_expect(int(store.data.gold) == 25, "主文件损坏时恢复有效备份")
	_expect(FileAccess.file_exists(store.accounts_path + ".corrupt"), "损坏主文件被单独保留")
	_expect(not store.startup_warning.is_empty(), "备份恢复产生用户提示")
	_expect(store.save_to_disk(), "恢复后可重新保存")
	_expect(int(_json(store.accounts_path).accounts["测试玩家"].gold) == 25, "恢复后的主文件可正常读取")
	store.queue_free()


func _test_v1_migration() -> void:
	var store = _new_store("migration", false)
	var payload := {
		"version": 1,
		"current": "迁移玩家",
		"accounts": {
			"迁移玩家": {
				"gold": "bad", "best": 12.5, "chars": ["shadow", "invalid"],
				"up": {"dmg": 999}, "language": "en",
				"game_id": "BM-1234-5678", "social_token": "0123456789abcdef0123456789abcdef"
			}
		}
	}
	_write(store.accounts_path, JSON.stringify(payload))
	root.add_child(store)
	_expect(store.current_name == "迁移玩家", "v1 当前账号迁移")
	_expect(int(store.data.gold) == 0 and float(store.data.best) == 12.5, "非法数值被修正且有效数值保留")
	_expect(store.data.chars == ["shadow"], "未知角色 ID 被清理")
	_expect(store.data.language == "en", "语言设置迁移")
	_expect(int(_json(store.accounts_path).version) == SaveScript.SAVE_VERSION, "v1 自动升级为 v2")
	_expect(int(_json(store.accounts_path + ".bak").version) == 1, "迁移前保留原始有效备份")
	_expect(not store.data.has("game_id") and not store.data.has("social_token"), "旧账号升级时移除线上社交字段")
	_expect(not _json(store.accounts_path).accounts["迁移玩家"].has("game_id")
		and not _json(store.accounts_path).accounts["迁移玩家"].has("social_token"), "迁移后的存档已清除线上社交字段")
	store.queue_free()


func _test_future_read_only() -> void:
	var store = _new_store("future", false)
	var payload := {"version": 99, "current": "未来", "accounts": {"未来": {"gold": 88}}}
	var original := JSON.stringify(payload)
	_write(store.accounts_path, original)
	root.add_child(store)
	var failed := [false]
	store.save_failed.connect(func(_message): failed[0] = true)
	_expect(store.read_only, "新版存档启用只读保护")
	_expect(int(store.data.gold) == 88, "只读模式仍读取兼容字段")
	_expect(not store.save_to_disk(), "只读模式拒绝覆盖")
	_expect(failed[0], "拒绝覆盖时发出失败提示")
	_expect(_json(store.accounts_path).get("version") == 99, "新版存档内容未被降级")
	store.queue_free()


func _test_legacy_after_corruption() -> void:
	var store = _new_store("legacy", false)
	_write(store.accounts_path, "not-json")
	_write(store.accounts_path + ".bak", "also-not-json")
	_write(store.legacy_path, JSON.stringify({"gold": 7, "chars": ["shadow"]}))
	root.add_child(store)
	_expect(int(store.data.gold) == 7, "主备均坏时仍迁移旧版单账号存档")
	_expect(FileAccess.file_exists(store.accounts_path + ".corrupt"), "无法恢复时仍保留损坏文件")
	_expect(int(_json(store.accounts_path).accounts["默认玩家"].gold) == 7, "默认迁移结果写入新主文件")
	store.queue_free()


func _test_no_default_after_delete_all() -> void:
	# 注销全部账号后再次进入：即使旧版 save.json 还在，也不能自动重建“默认玩家”。
	var store = _new_store("no_default", true)
	_write(store.legacy_path, JSON.stringify({"gold": 7, "chars": ["shadow"]}))
	var deleted: Dictionary = store.delete_current_account("确认注销")
	_expect(bool(deleted.ok) and not store.has_account(), "注销最后一个账号后回到无账号状态")
	store.load_from_disk()
	_expect(store.account_names().is_empty(), "重新进入不会自动创建默认玩家")
	_expect(not store.has_account() and store.current_name.is_empty(), "加载后仍要求重新创建账号")
	store.queue_free()


func _test_delete_selected_account() -> void:
	var store = _new_store("delete_selected", false)
	root.add_child(store)
	store.register_account("账号A")
	store.register_account("账号B")
	store.register_account("账号C")
	_expect(store.current_name == "账号C", "新注册账号自动成为当前账号")
	var removed: Dictionary = store.delete_account("账号B", "确认注销")
	_expect(bool(removed.ok) and not store.accounts.has("账号B"), "删除所选账号 B")
	_expect(store.current_name == "账号C" and store.accounts.has("账号A"), "删除非当前账号不影响当前登录")
	_expect(not bool(store.delete_account("账号C", "错误确认").ok), "确认文字错误时拒绝删除")
	store.delete_account("账号C", "确认注销")
	_expect(store.current_name == "账号A" and not store.accounts.has("账号C"), "删除当前账号后自动切换到剩余账号")
	store.queue_free()


func _test_rename_account() -> void:
	var store = _new_store("rename", false)
	root.add_child(store)
	store.register_account("账号A")
	store.register_account("账号B")
	var result: Dictionary = store.rename_account("账号A", "账号C")
	_expect(bool(result.ok) and store.accounts.has("账号C") and not store.accounts.has("账号A"), "重命名非当前账号")
	_expect(store.current_name == "账号B", "重命名非当前账号不影响当前登录")
	_expect(not bool(store.rename_account("账号C", "账号B").ok), "禁止重命名为本机已有名字")
	_expect(not bool(store.rename_account("账号C", "账号b").ok), "同名判断不区分大小写")
	_expect(not bool(store.rename_account("账号C", "账号c").ok), "新名字与原名相同被拒绝")
	_expect(not bool(store.rename_account("账号C", "   ").ok), "空名字被拒绝")
	var renamed_current: Dictionary = store.rename_account("账号B", "新名字")
	_expect(bool(renamed_current.ok) and store.current_name == "新名字", "重命名当前账号后同步登录名")
	store.load_from_disk()
	_expect(store.accounts.has("新名字") and store.accounts.has("账号C") and not store.accounts.has("账号B"), "重命名结果写入存档并恢复")
	_expect(store.current_name == "新名字", "重载后仍使用新名字登录")
	store.queue_free()


func _test_achievement_migration() -> void:
	var store = _new_store("ach_migration", false)
	var profile: Dictionary = store._normalise_profile({
		"gold": 5, "ach_index": 7, "ach_progress": 12.0, "ach_milestones": [10],
	})
	_expect(int(profile.ach.normal.index) == 7 and is_equal_approx(float(profile.ach.normal.progress), 12.0),
		"旧档成就进度迁移到普通难度")
	_expect(int(profile.ach.hard.index) == 0 and int(profile.ach.nightmare.index) == 0, "困难与噩梦成就从零开始")
	_expect((profile.ach_milestones.normal as Array).has(10) and (profile.ach_milestones.hard as Array).is_empty(),
		"旧里程碑迁移到普通难度")
	var modern: Dictionary = store._normalise_profile({
		"ach": {"normal": {"index": 2, "progress": 3.0}, "hard": {"index": 4, "progress": 0.0}},
		"ach_milestones": {"normal": [10], "hard": [10, 20]},
	})
	_expect(int(modern.ach.normal.index) == 2 and int(modern.ach.hard.index) == 4, "新档按难度保存成就进度")
	_expect((modern.ach_milestones.hard as Array).has(20) and not (modern.ach_milestones.hard as Array).has(30),
		"新档按难度保存里程碑")
	store.queue_free()


func _test_save_failure() -> void:
	var store = _new_store("failure")
	var failed := [false]
	store.save_failed.connect(func(_message): failed[0] = true)
	store.accounts_path = test_root.path_join("missing").path_join("accounts.json")
	_expect(not store.save_to_disk(), "目录不可写时返回失败")
	_expect(failed[0] and not store.last_save_error.is_empty(), "保存失败提供界面通知与诊断信息")
	store.queue_free()


func _test_protocol() -> void:
	var packet := {
		"tick": 1, "index": 0, "count": 1,
		"p": {1: [0.0, 0.0, 0.0, 1, 0.0, 0.0, 100.0, 100.0, true, 0.0, 7.0, 1, 0]},
		"e": {1: ["crawler", 10.0, 20.0, 12.0, 12.0, 11.0, 0.0, false, false]},
		"q": {2: ["blade", 0.0, 0.0, 5.0, Color.WHITE, 0.0]},
		"b": {3: [0.0, 0.0, 4.0]}, "g": {4: [0.0, 0.0, 1.0]},
		"d": {5: [0.0, 0.0, "gold"]}, "kills": 0, "boss": []
	}
	_expect(Protocol.valid_snapshot(packet), "完整快照包通过协议校验")
	var nan_packet: Dictionary = packet.duplicate(true)
	nan_packet.p[1][0] = NAN
	_expect(not Protocol.valid_snapshot(nan_packet), "快照拒绝 NaN 坐标")
	var inf_packet: Dictionary = packet.duplicate(true)
	inf_packet.e[1][3] = INF
	_expect(not Protocol.valid_snapshot(inf_packet), "快照拒绝无限生命值")
	var bad_shape: Dictionary = packet.duplicate(true)
	bad_shape.b[3] = [0.0]
	_expect(not Protocol.valid_snapshot(bad_shape), "快照拒绝字段缺失的实体")
	var bad_header: Dictionary = packet.duplicate(true)
	bad_header.index = 2
	_expect(not Protocol.valid_snapshot(bad_header), "快照拒绝越界分包索引")
	var overflow := {"tick": 2, "index": 1, "count": 2, "b": {}}
	for i in range(1, 20):
		overflow.b[i] = [0.0, 0.0, 4.0]
	_expect(not Protocol.valid_snapshot(overflow), "单包超过 18 个实体会被拒绝")
	var roster := {1: {"name": "主机", "char": "shadow", "skin": "classic", "ready": true, "level": 1}}
	_expect(Protocol.valid_roster(roster), "合法大厅名单通过校验")
	roster[649724950] = {"name": "随机 ID 客户端", "char": "ranger", "skin": "classic", "ready": false, "level": 20}
	_expect(Protocol.valid_roster(roster), "大厅接受随机 ENet 客户端 ID")
	roster.erase(649724950)
	roster[1].ready = "yes"
	_expect(not Protocol.valid_roster(roster), "大厅名单拒绝错误准备状态类型")
	roster[1].ready = true
	roster[1].level = "high"
	_expect(not Protocol.valid_roster(roster), "大厅名单拒绝非法账号等级")
	roster[1].level = 1
	_expect(Protocol.valid_difficulty("nightmare") and Protocol.valid_difficulty("normal"), "房间难度接受三个合法档位")
	_expect(not Protocol.valid_difficulty("easy") and not Protocol.valid_difficulty(3), "房间难度拒绝非法值")
	_expect(Protocol.valid_combat_event("enemy_hit", {"x": 1.0, "y": 2.0, "dmg": 3, "crit": false}), "合法战斗事件通过校验")
	_expect(not Protocol.valid_combat_event("enemy_hit", {"x": 1.0}), "战斗事件拒绝缺失字段")
	_expect(Protocol.valid_choices([{"kind": "heal"}, {"kind": "wlv", "id": "blade", "w": {"lv": 1}}]), "合法升级选项通过校验")
	_expect(not Protocol.valid_choices([{"kind": "wlv", "id": "blade"}]), "升级选项拒绝缺失武器数据")
	var record_packet: Dictionary = packet.duplicate(true)
	record_packet.kl = {1: 5, 2: 2}
	record_packet.bk = 1
	_expect(Protocol.valid_snapshot(record_packet), "快照可携带击杀等级分布与 BOSS 次数")
	var bad_levels: Dictionary = packet.duplicate(true)
	bad_levels.kl = {"bad": 1}
	_expect(not Protocol.valid_snapshot(bad_levels), "快照拒绝非法等级键")
	var bad_boss_count: Dictionary = packet.duplicate(true)
	bad_boss_count.bk = -1
	_expect(not Protocol.valid_snapshot(bad_boss_count), "快照拒绝非法 BOSS 次数")


func _test_battle_records_store() -> void:
	var store = _new_store("records")
	_expect(int(_json(store.accounts_path).get("version", 0)) == SaveScript.SAVE_VERSION, "记录存档使用最新版本")
	var entry: Dictionary = store.add_battle_record({"at": 1000, "minutes": 7, "kills": 30, "levels": {"1": 20, 2: 10}, "boss": true})
	_expect(int(entry.kills) == 30 and int(entry.levels[1]) == 20 and int(entry.levels[2]) == 10, "记录保留总击杀与等级分布")
	_expect(bool(entry.boss) and int(entry.minutes) == 7, "记录保留 BOSS 标识与分钟耗时")
	var fixed: Dictionary = store.add_battle_record({"at": 2000, "minutes": 1, "kills": 10, "levels": {1: 4}})
	_expect(int(fixed.levels[1]) == 10, "等级分布不足时补齐到 Lv1")
	var over: Dictionary = store.add_battle_record({"at": 3000, "minutes": 2, "kills": 5, "levels": {2: 8}})
	_expect(int(over.kills) == 8 and int(over.levels[2]) == 8, "等级分布超过总数时以分布为准")
	store.add_battle_record({"at": 4000, "minutes": 12, "kills": 4, "levels": {1: 4}})
	var all: Array = store.query_records()
	_expect(all.size() == 4 and int(all[0].at) == 4000, "查询按时间倒序返回全部记录")
	_expect(store.query_records({"boss": "yes"}).size() == 1, "按 BOSS 已击杀筛选")
	_expect(store.query_records({"boss": "no"}).size() == 3, "按 BOSS 未击杀筛选")
	_expect(store.query_records({"min_minutes": 6, "max_minutes": 10}).size() == 1, "按时长区间筛选")
	_expect(store.query_records({"since": 3000}).size() == 2, "按起始时间筛选")
	var clamped: Dictionary = store.add_battle_record({"at": 5000, "minutes": -5, "kills": 2, "levels": {"bad": 2}, "boss": "yes"})
	_expect(int(clamped.minutes) == 0 and not bool(clamped.boss), "非法数值与 BOSS 类型被修正")
	_expect(int(clamped.kills) == 2 and int(clamped.levels[1]) == 2, "非法等级键清理后回落到 Lv1")
	_expect(store.save_to_disk(), "作战记录随存档写入成功")
	store.load_from_disk()
	_expect(store.data.records.size() == 5, "作战记录持久化后数量不变")
	_expect(int(store.data.records[-1].kills) == 2 and typeof(store.data.records[-1].levels) == TYPE_DICTIONARY, "重载后记录字段完整")
	for i in range(SaveScript.MAX_RECORDS + 5):
		store.add_battle_record({"at": 10000 + i, "minutes": 1, "kills": 1, "levels": {1: 1}})
	_expect(store.data.records.size() == SaveScript.MAX_RECORDS, "记录数量上限生效")
	_expect(int(store.data.records[-1].at) == 10000 + SaveScript.MAX_RECORDS + 4, "超限时保留最新记录")
	var export_path := test_root.path_join("records_export.csv")
	_expect(store.records_export_dir().ends_with("历史对战记录"), "默认导出目录为项目内的历史对战记录文件夹")
	var result: Dictionary = store.export_records_csv(export_path)
	_expect(bool(result.ok) and int(result.count) == SaveScript.MAX_RECORDS, "导出返回全部记录")
	_expect(FileAccess.file_exists(export_path), "导出文件已写入")
	var text := FileAccess.get_file_as_string(export_path)
	_expect(text.contains("time,kills,minutes,boss_killed,level_detail,win,difficulty,goals"), "导出包含表头")
	_expect(text.contains("no,normal,0"), "导出包含通关、难度与目标数")
	_expect(text.contains("Lv1:1"), "导出包含等级分布")
	store.data.records = []
	var empty_result: Dictionary = store.export_records_csv(test_root.path_join("records_empty.csv"))
	_expect(not bool(empty_result.ok), "无记录时导出返回失败")
	store.queue_free()


func _test_v2_records_migration() -> void:
	var store = _new_store("records_migration", false)
	var payload := {"version": 2, "current": "旧版", "accounts": {"旧版": {"gold": 12}}}
	_write(store.accounts_path, JSON.stringify(payload))
	root.add_child(store)
	_expect(typeof(store.data.records) == TYPE_ARRAY and store.data.records.is_empty(), "v2 存档升级后获得空作战记录")
	_expect(int(store.data.gold) == 12, "升级不会丢失既有进度")
	_expect(int(_json(store.accounts_path).version) == SaveScript.SAVE_VERSION, "v2 存档升级到最新版本")
	store.queue_free()


func _test_difficulty_profile() -> void:
	var store = _new_store("difficulty")
	_expect(String(store.data.difficulty) == "normal", "新账号默认普通难度")
	store.data.difficulty = "hard"
	_expect(store.save_to_disk(), "难度设置可保存")
	store.load_from_disk()
	_expect(String(store.data.difficulty) == "hard", "难度设置持久化")
	store.data.difficulty = "impossible"
	store.save_to_disk()
	_expect(String(store.data.difficulty) == "normal", "非法难度回落为普通")
	var entry: Dictionary = store.add_battle_record({"at": 9000, "minutes": 15, "kills": 400, "levels": {5: 400},
		"boss": true, "win": true, "difficulty": "nightmare", "goals": 3})
	_expect(bool(entry.win) and String(entry.difficulty) == "nightmare" and int(entry.goals) == 3, "记录保留通关、难度与目标数")
	var clamped: Dictionary = store.add_battle_record({"at": 9001, "minutes": 1, "kills": 1, "levels": {1: 1},
		"win": "yes", "difficulty": "unknown", "goals": 999})
	_expect(not bool(clamped.win) and String(clamped.difficulty) == "normal" and int(clamped.goals) == 99, "非法战斗记录字段被修正")
	store.queue_free()


func _run() -> void:
	test_root = "user://automated_tests/save_%d" % Time.get_ticks_usec()
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(test_root))
	print("TEST USER DIR: ", ProjectSettings.globalize_path("user://"))
	_test_first_run_requires_account()
	_test_atomic_and_recovery()
	_test_v1_migration()
	_test_future_read_only()
	_test_legacy_after_corruption()
	_test_no_default_after_delete_all()
	_test_delete_selected_account()
	_test_rename_account()
	_test_achievement_migration()
	_test_save_failure()
	_test_protocol()
	_test_battle_records_store()
	_test_v2_records_migration()
	_test_difficulty_profile()
	_remove_tree(test_root)
	print("UNIT TESTS: %d checks, %d failures" % [checks, failures])
	quit(0 if failures == 0 else 1)
