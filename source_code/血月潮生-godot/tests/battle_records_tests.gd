extends Node
## 作战记录回归：自动采集、筛选查询与导出。

const GameScript := preload("res://scripts/game.gd")
const UIScript := preload("res://scripts/ui.gd")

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


func _enemy(boss: bool) -> Dictionary:
	return {
		"type": "crawler", "x": 0.0, "y": 0.0, "r": 24.0 if boss else 11.0, "xp": 3.0,
		"color": Color("ff4d6a"), "elite": false, "boss": boss, "dead": false,
	}


func _row_count(ui) -> int:
	var count := 0
	for child in ui.records_list.get_children():
		if child is PanelContainer and not child.is_queued_for_deletion():
			count += 1
	return count


func _find_label(node: Node, text: String) -> bool:
	if node is Label and String(node.text) == text:
		return true
	for child in node.get_children():
		if _find_label(child, text):
			return true
	return false


func _find_button(node: Node, text: String) -> Button:
	if node is Button and String(node.text) == text:
		return node
	for child in node.get_children():
		var found := _find_button(child, text)
		if found != null:
			return found
	return null


func _test_auto_collection() -> void:
	Save.data.records = []
	var game := Node2D.new()
	game.set_script(GameScript)
	get_tree().root.add_child(game)
	game.set_process(false)
	game.set_physics_process(false)
	game.setup("shadow")
	game.run.t = 0.0
	game._kill_enemy(_enemy(false))
	_expect(int(game.run.kill_levels.get(1, 0)) == 1, "开局击杀计入 Lv1")
	game.run.t = 130.0
	game._kill_enemy(_enemy(false))
	game._kill_enemy(_enemy(true))
	_expect(int(game.run.kill_levels.get(3, 0)) == 2, "随作战时间推进累计更高等级击杀")
	_expect(int(game.run.kills) == 3, "总击杀与等级分布同步累计")
	_expect(int(game.run.boss_kills) == 1, "BOSS 击杀次数被记录")
	var record := {
		"at": int(Time.get_unix_time_from_system()),
		"minutes": int(ceil(float(game.run.t) / 60.0)),
		"kills": int(game.run.kills),
		"levels": game.run.kill_levels,
		"boss": int(game.run.boss_kills) > 0,
	}
	var stored := Save.add_battle_record(record)
	_expect(int(stored.kills) == 3 and int(stored.levels[3]) == 2, "自动采集的记录保留等级分布")
	_expect(bool(stored.boss) and int(stored.minutes) == 3, "自动采集的记录保留 BOSS 标识与分钟耗时")
	var runs_before := int(Save.data.runs)
	Save.add_run(0, 130.0, 3, 5, record)
	_expect(int(Save.data.runs) == runs_before + 1, "结算仍累计场次")
	_expect(Save.data.records.size() == 2, "结算同时写入作战记录")
	game.stop()
	game.queue_free()


func _test_ui() -> void:
	Save.data.records = []
	var now := int(Time.get_unix_time_from_system())
	Save.add_battle_record({"at": now - 10 * 86400, "minutes": 8, "kills": 30, "levels": {1: 20, 2: 10}, "boss": true})
	Save.add_battle_record({"at": now - 2 * 86400, "minutes": 3, "kills": 5, "levels": {1: 5}, "boss": false})
	Save.add_battle_record({"at": now, "minutes": 12, "kills": 60, "levels": {2: 60}, "boss": true})

	var ui = UIScript.new()
	add_child(ui)
	ui.show_title(Save.data)
	ui.show_records()
	await get_tree().process_frame
	_expect(ui.records_panel.visible, "作战记录页可打开")
	_expect(_row_count(ui) == 3, "记录列表展示全部记录")
	_expect(ui.records_summary.text.contains("3"), "记录数量统计正确")
	var lifetime := Save.lifetime_stats()
	_expect(ui.records_stat_kills.text == str(int(lifetime.kills))
		and ui.records_stat_boss.text == str(int(lifetime.boss)), "统计卡展示账号累计数据")

	ui.records_time_filter.select(1)
	ui.refresh_records()
	_expect(_row_count(ui) == 2, "按最近 7 天筛选")
	ui.records_time_filter.select(2)
	ui.refresh_records()
	_expect(_row_count(ui) == 3, "按最近 30 天筛选")
	ui.records_time_filter.select(0)

	ui.records_boss_filter.select(1)
	ui.refresh_records()
	_expect(_row_count(ui) == 2, "按 BOSS 已击杀筛选")
	ui.records_boss_filter.select(2)
	ui.refresh_records()
	_expect(_row_count(ui) == 1, "按 BOSS 未击杀筛选")
	ui.records_boss_filter.select(0)

	ui.records_duration_filter.select(1)
	ui.refresh_records()
	_expect(_row_count(ui) == 1, "按 5 分钟以内筛选")
	ui.records_duration_filter.select(2)
	ui.refresh_records()
	_expect(_row_count(ui) == 1, "按 6-10 分钟筛选")
	ui.records_duration_filter.select(3)
	ui.refresh_records()
	_expect(_row_count(ui) == 1, "按 11 分钟以上筛选")
	ui.records_duration_filter.select(0)
	ui.refresh_records()
	_expect(_row_count(ui) == 3, "清除筛选后恢复全部记录")

	_expect(_find_button(ui.records_panel, Locale.t("导出 CSV")) != null, "作战记录页提供导出按钮")
	_expect(_find_button(ui.records_panel, Locale.t("手动录入")) == null, "作战记录只保留真实对局数据，不提供手动录入")

	var exported := [false]
	ui.battle_records_export_requested.connect(func(): exported[0] = true)
	var export_button := _find_button(ui.records_panel, Locale.t("导出 CSV"))
	if export_button != null:
		export_button.pressed.emit()
	_expect(exported[0], "导出按钮发出导出请求")

	var open_requested := [false]
	ui.records_export_open_requested.connect(func(): open_requested[0] = true)
	_expect(_find_button(ui.records_panel, Locale.t("打开导出位置")) != null, "作战记录页提供打开导出位置的按钮")
	var open_button := _find_button(ui.records_panel, Locale.t("打开导出位置"))
	if open_button != null:
		open_button.pressed.emit()
	_expect(open_requested[0], "打开导出位置按钮发出请求")
	_expect(ui.records_export_hint != null and ui.records_export_hint.text.ends_with("历史对战记录"), "作战记录页显示导出目录")

	Locale.set_language("en")
	ui.refresh_records()
	_expect(_find_label(ui.records_panel, "BATTLE LOG"), "作战记录标题跟随语言切换")
	_expect(ui.records_time_filter.get_item_text(0) == "ALL TIME", "筛选选项跟随语言切换")
	Locale.set_language("zh_CN")
	ui.queue_free()
	await get_tree().process_frame


func _run() -> void:
	if not Save.has_account():
		Save.register_account("测试玩家")
	_test_auto_collection()
	await _test_ui()
	print("BATTLE RECORD TESTS: %d checks, %d failures" % [checks, failures])
	get_tree().quit(0 if failures == 0 else 1)
