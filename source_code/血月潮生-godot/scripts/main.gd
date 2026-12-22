extends Node2D
## 入口：状态机 + 组装 Game / 背景 / UI，并转发事件。

const GameScript := preload("res://scripts/game.gd")
const UiScript := preload("res://scripts/ui.gd")
const BgScript := preload("res://scripts/bg.gd")
const BattleBg := preload("res://assets/backgrounds/battle_bg.jpg")

# 局内背景只做很淡的一层，避免盖住敌人和弹幕。
const BATTLE_BG_ALPHA := 0.16

var game
var ui
var bg
var bg_layer: CanvasLayer
var battle_bg_rect: TextureRect
var network_result_saved := false
var run_resumed := false
var resumed_record_at := 0
var network_disconnect_reason := ""
var build_paused := false
var pending_milestone_msg := ""
var lan_gate_last := ""


func _ready() -> void:
	if InstanceGuard.duplicate:
		return
	_fit_window_to_screen()
	Locale.set_language(String(Save.data.get("language", "zh_CN")))
	get_tree().auto_accept_quit = false
	bg_layer = CanvasLayer.new()
	bg_layer.layer = -10
	add_child(bg_layer)
	bg = Control.new()
	bg.set_script(BgScript)
	bg_layer.add_child(bg)

	battle_bg_rect = TextureRect.new()
	battle_bg_rect.texture = BattleBg
	battle_bg_rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	battle_bg_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	battle_bg_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	battle_bg_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	battle_bg_rect.modulate = Color(1, 1, 1, 0)
	bg_layer.add_child(battle_bg_rect)

	game = Node2D.new()
	game.name = "Game"
	game.set_script(GameScript)
	add_child(game)

	ui = CanvasLayer.new()
	ui.layer = 10
	ui.set_script(UiScript)
	add_child(ui)
	ui.game = game
	bg.bind(game)

	game.level_up.connect(_on_level_up)
	game.run_ended.connect(_on_run_ended)
	game.stats_changed.connect(_on_stats_changed)
	game.toast_requested.connect(_on_toast)
	game.altar_nearby.connect(_on_altar_nearby)

	ui.start_pressed.connect(_on_start_pressed)
	ui.choice_pressed.connect(_on_choice_pressed)
	ui.reroll_pressed.connect(_on_reroll_pressed)
	ui.resume_pressed.connect(_on_resume)
	ui.quit_to_hub_pressed.connect(_on_quit_to_hub)
	ui.retry_pressed.connect(_on_start_pressed)
	ui.hub_pressed.connect(_on_quit_to_hub)
	ui.unlock_requested.connect(_on_unlock)
	ui.meta_buy_requested.connect(_on_meta_buy)
	ui.supply_selected.connect(_on_supply_selected)
	ui.altar_buy_requested.connect(_on_altar_buy)
	ui.select_char_requested.connect(_on_select_char)
	ui.difficulty_changed.connect(_on_difficulty_change)
	ui.sfx_toggled.connect(_on_sfx_toggled)
	ui.music_change_requested.connect(_on_music_changed)
	ui.music_mode_change_requested.connect(_on_music_mode_changed)
	ui.language_change_requested.connect(_on_language_change)
	ui.quit_game_pressed.connect(_on_quit_game)
	ui.account_register_requested.connect(_on_account_register)
	ui.account_login_requested.connect(_on_account_login)
	ui.account_delete_requested.connect(_on_account_delete)
	ui.account_rename_requested.connect(_on_account_rename)
	ui.skin_requested.connect(_on_skin_requested)
	ui.battle_records_export_requested.connect(_on_battle_records_export)
	ui.records_export_open_requested.connect(_on_records_export_open)
	ui.history_clear_requested.connect(_on_history_clear)
	ui.resume_delete_requested.connect(_on_resume_delete)
	ui.resume_run_requested.connect(_on_resume_run)
	game.achievements_unlocked.connect(_on_achievements_unlocked)
	Save.badges_unlocked.connect(_on_badges_unlocked)
	ui.lan_host_requested.connect(_on_lan_host)
	ui.lan_join_requested.connect(_on_lan_join)
	ui.lan_leave_requested.connect(_on_lan_leave)
	ui.lan_ready_requested.connect(_on_lan_ready)
	ui.lan_difficulty_requested.connect(_on_lan_difficulty)
	ui.lan_char_requested.connect(_on_lan_char)
	ui.lan_start_requested.connect(_on_lan_start)
	ui.disconnect_confirmed.connect(_on_disconnect_confirmed)
	ui.lan_exit_confirmed.connect(_on_lan_exit_confirmed)
	ui.lan_pause_toggled.connect(_on_lan_pause_toggled)
	Save.save_failed.connect(_on_save_failed)
	Save.milestone_reached.connect(_on_milestone_reached)
	Net.status_changed.connect(_on_net_status)
	Net.room_event.connect(_on_net_room_event)
	Net.pause_state_changed.connect(_on_net_pause_state)
	Net.roster_changed.connect(_on_net_roster)
	Net.connection_changed.connect(_on_net_connection)
	Net.test_started.connect(_on_net_test_started)
	Net.snapshot_received.connect(_on_net_snapshot)
	Net.combat_event_received.connect(_on_net_combat_event)
	Net.test_finished.connect(_end_network_test)
	Net.level_offered.connect(_on_net_level_offered)
	Net.level_closed.connect(_on_net_level_closed)
	Net.choice_submitted.connect(_on_net_choice_submitted)
	Net.reroll_submitted.connect(_on_net_reroll_submitted)
	Net.watchdog_changed.connect(_on_net_watchdog)
	Net.snapshot_watchdog_changed.connect(_on_net_snapshot_watchdog)

	game.visible = false
	Audio.init()
	ui.show_title(Save.data)
	# 启动时补算一次徽章：老存档升级后可能已满足条件但从未记录。
	Save.refresh_badges()
	if not Save.has_account():
		ui.show_register_gate()
	if not Save.startup_warning.is_empty():
		ui.toast(Save.startup_warning)


# 局内背景：战斗中淡入一层低透明度贴图，回到大厅时淡出。
func _set_battle_backdrop(on: bool) -> void:
	if battle_bg_rect == null:
		return
	var tw := create_tween()
	tw.tween_property(battle_bg_rect, "modulate:a", BATTLE_BG_ALPHA if on else 0.0, 0.35)


# 启动时把窗口收进屏幕可用区域并居中，避免小屏或高缩放下界面被裁掉。
func _fit_window_to_screen() -> void:
	if DisplayServer.get_name() == "headless":
		return
	var screen := DisplayServer.window_get_current_screen()
	var usable := DisplayServer.screen_get_usable_rect(screen)
	if usable.size.x <= 0 or usable.size.y <= 0:
		return
	var size := DisplayServer.window_get_size()
	if size.x <= 0 or size.y <= 0:
		return
	if size.x > usable.size.x or size.y > usable.size.y:
		var ratio := minf(float(usable.size.x) / float(size.x), float(usable.size.y) / float(size.y))
		DisplayServer.window_set_size(Vector2i(int(size.x * ratio), int(size.y * ratio)))
		size = DisplayServer.window_get_size()
	DisplayServer.window_set_position(usable.position + (usable.size - size) / 2)
	DisplayServer.window_set_min_size(Vector2i(mini(960, usable.size.x), mini(540, usable.size.y)))


func _input(event: InputEvent) -> void:
	if ui == null or game == null:
		return
	if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_TAB:
		if ui.build_open() or game.state == "playing":
			_toggle_build()
			get_viewport().set_input_as_handled()


func _toggle_build() -> void:
	if ui.build_open():
		_close_build()
		return
	if game.state != "playing":
		return
	if not game.network_test:
		build_paused = true
		game.state = "paused"
	ui.show_build(game)
	Audio.play("click")


func _close_build() -> void:
	ui.hide_build()
	if build_paused:
		build_paused = false
		game.state = "playing"


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel"):
		if ui.build_open():
			_close_build()
			return
		if game.network_test:
			if game.state == "disconnected":
				_on_disconnect_confirmed()
			elif ui.lan_exit_open():
				ui.hide_lan_exit_confirm()
			else:
				ui.show_lan_exit_confirm()
			return
		if game.state == "playing":
			_pause()
			return
		if game.state == "paused":
			_on_resume()
			return
		# 大厅与各级子页面：Esc 逐层返回上一级；没有任何可返回层级时不做处理。
		ui.back()
		return
	if event is InputEventKey and event.pressed and not event.echo:
		if game.state == "idle" and Save.has_account() and not ui.title_overlay_open() and (event.keycode == KEY_ENTER or event.keycode == KEY_KP_ENTER or event.keycode == KEY_SPACE):
			_on_start_pressed()
			return
		if game.state == "dead" and not game.network_test and ui.over_visible() and event.keycode == KEY_R:
			_on_start_pressed()


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT and game != null and game.state == "playing" and not game.network_test:
		_pause()
	elif what == NOTIFICATION_WM_CLOSE_REQUEST:
		_save_resume_before_quit()
		get_tree().quit()


func _save_resume_before_quit() -> void:
	if game == null or game.network_test or game.state == "dead" or not bool(game.run.get("started", false)):
		return
	if not bool(game.player.get("alive", false)):
		return
	_store_resume()


# 写入当前对局的续战存档：若本局来自某个续战槽位，先替换旧槽位，避免重复占位。
func _store_resume() -> void:
	game.check_achievements_now()
	var snapshot: Dictionary = game.export_resume()
	if snapshot.is_empty():
		return
	if resumed_record_at > 0:
		Save.delete_resume(resumed_record_at)
	resumed_record_at = Save.save_resume(snapshot, _battle_record())
	Save.save_to_disk()


func _pause() -> void:
	game.state = "paused"
	ui.show_pause()


func _on_start_pressed() -> void:
	if not Save.has_account():
		ui.show_register_gate()
		return
	# 旧档或异常数据可能停留在未解锁难度，开局前回落到普通。
	var required := Data.difficulty_level_requirement(String(Save.data.difficulty))
	if int(Save.data.best_level) < required:
		Save.data.difficulty = "normal"
		Save.save_to_disk()
		ui.refresh_hub(Save.data)
		ui.toast_warning(Locale.t("账号等级不足 · 需要 Lv%d（当前 Lv%d）") % [required, int(Save.data.best_level)])
	# 血月挑战：开局前购买门票，金币不足直接拦截。
	if String(Save.data.difficulty) == Data.CHALLENGE_MODE_ID:
		if int(Save.data.gold) < int(Data.CHALLENGE_COST):
			ui.toast_warning(Locale.t("门票不足 · 血月挑战需要 %d ◆") % int(Data.CHALLENGE_COST))
			Audio.play("deny")
			return
		Save.data.gold = int(Save.data.gold) - int(Data.CHALLENGE_COST)
		ui.toast(Locale.t("已购买血月挑战门票 · -%d ◆") % int(Data.CHALLENGE_COST))
	# 开局补给：开局时扣款并生效；金币不足则保留携带，本局以无补给开局。
	var supply_id := String(Save.data.get("supply", ""))
	if not supply_id.is_empty() and Data.supply_valid(supply_id):
		var supply_cost := Data.supply_cost(supply_id)
		if int(Save.data.gold) >= supply_cost:
			Save.data.gold = int(Save.data.gold) - supply_cost
			Save.data.supply = ""
			ui.toast(Locale.t("开局补给生效 · -%d ◆") % supply_cost)
		else:
			ui.toast_warning(Locale.t("金币不足 · 本局补给未生效，已保留携带"))
			supply_id = ""
	Save.save_to_disk()
	run_resumed = false
	resumed_record_at = 0
	game.setup(Save.data.last_char, supply_id)
	game.visible = true
	bg.set_active(true)
	_set_battle_backdrop(true)
	ui.show_hud()
	Audio.start_run()
	Audio.start_music()


func _on_level_up(choices: Array) -> void:
	ui.show_levelup(choices, int(game.run.rerolls))
	Audio.play("levelup")


func _on_choice_pressed(index: int) -> void:
	if game.network_test:
		Net.submit_choice(index)
		return
	var more = game.apply_choice(index)
	if more:
		ui.refresh_levelup(game.choices, int(game.run.rerolls))
	else:
		ui.hide_levelup()


func _on_reroll_pressed() -> void:
	if game.network_test:
		Net.submit_reroll()
		return
	if int(game.run.rerolls) <= 0:
		return
	game.run.rerolls = int(game.run.rerolls) - 1
	game.choices = game.build_choices()
	ui.refresh_levelup(game.choices, int(game.run.rerolls))
	Audio.play("click")


func _on_resume() -> void:
	game.state = "playing"
	ui.hide_pause()
	ui.hide_lan_exit_confirm()


func _battle_record() -> Dictionary:
	return {
		"at": int(Time.get_unix_time_from_system()),
		"minutes": int(ceil(float(game.run.t) / 60.0)),
		"kills": int(game.run.kills),
		"levels": game.run.get("kill_levels", {}),
		"boss": int(game.run.get("boss_kills", 0)) > 0,
		"win": bool(game.run.get("win", false)),
		"difficulty": String(game.run.get("difficulty", "normal")),
		"goals": game.completed_goal_count(),
	}


func _on_quit_game() -> void:
	_save_resume_before_quit()
	Save.save_to_disk()
	get_tree().quit()


func _on_achievements_unlocked(items: Array) -> void:
	if items.is_empty():
		return
	Save.save_to_disk()
	var last: Dictionary = items[items.size() - 1]
	var msg := Locale.t("成就达成 · %s · +%d ◆") % [String(last.name), int(last.gold)]
	if items.size() > 1:
		msg += " ×%d" % items.size()
	ui.toast(msg)
	Audio.play("achieve")


# 徽章解锁提示：多项同时达成时合并成一条，避免连弹。
func _on_badges_unlocked(items: Array) -> void:
	if items.is_empty():
		return
	var last: Dictionary = items[items.size() - 1]
	var msg := Locale.t("解锁徽章 · %s") % Data.badge_name(last)
	if items.size() > 1:
		msg += " ×%d" % items.size()
	ui.toast(msg)
	Audio.play("achieve")


# 里程碑提示延后 1 秒，避免与成就达成提示同帧互相覆盖。
func _on_milestone_reached(difficulty: String, count: int, gold: int) -> void:
	pending_milestone_msg = Locale.t("成就里程碑 · %s · 完成 %d 项 · +%d ◆") % [Data.ach_difficulty_name(difficulty), count, gold]
	get_tree().create_timer(1.0).timeout.connect(_show_milestone_msg)


func _show_milestone_msg() -> void:
	if pending_milestone_msg.is_empty():
		return
	ui.toast(pending_milestone_msg)
	pending_milestone_msg = ""
	Audio.play("milestone")


func _on_quit_to_hub() -> void:
	if game.state != "dead" and bool(game.run.get("started", false)):
		if bool(game.player.get("alive", false)):
			var snapshot: Dictionary = game.export_resume()
			if not snapshot.is_empty():
				_store_resume()
				game.stop()
				game.visible = false
				bg.set_active(false)
				_set_battle_backdrop(false)
				run_resumed = false
				resumed_record_at = 0
				Audio.stop_music()
				ui.show_title(Save.data)
				ui.toast(Locale.t("进度已保存 · 可在作战记录中继续"))
				return
		game.check_achievements_now()
		var earned: int = int(game.run.gold) + int(game.goal_bonus_gold())
		Save.add_run(earned, float(game.run.t), int(game.run.kills), int(game.player.level), _battle_record())
		Save.save_to_disk()
	game.stop()
	game.visible = false
	bg.set_active(false)
	_set_battle_backdrop(false)
	run_resumed = false
	resumed_record_at = 0
	ui.show_title(Save.data)


func _on_resume_run(record_at: int) -> void:
	if game.state != "idle":
		return
	var at := record_at
	if at <= 0:
		at = Save.latest_resume_at()
	var snapshot: Dictionary = Save.peek_resume_at(at)
	if snapshot.is_empty():
		ui.record_feedback(Locale.t("续战存档已失效"))
		Audio.play("deny")
		return
	game.setup_resume(snapshot)
	run_resumed = true
	resumed_record_at = at
	game.visible = true
	bg.set_active(true)
	_set_battle_backdrop(true)
	ui.show_hud()
	Audio.start_run()
	Audio.start_music()


func _on_run_ended() -> void:
	var win := bool(game.run.get("win", false))
	if run_resumed:
		if resumed_record_at > 0:
			Save.delete_resume(resumed_record_at)
		else:
			Save.clear_resume()
		run_resumed = false
		resumed_record_at = 0
	# 血月挑战：通关返还门票奖励并累计挑战胜场，失败则门票没收。
	var ticket_return := 0
	if String(game.run.get("difficulty", "")) == Data.CHALLENGE_MODE_ID and win:
		ticket_return = int(Data.CHALLENGE_RETURN)
		Save.data.gold = int(Save.data.gold) + ticket_return
		Save.data.challenge_wins = int(Save.data.get("challenge_wins", 0)) + 1
	var earned: int = int(game.run.gold) + int(game.goal_bonus_gold())
	Save.add_run(earned, float(game.run.t), int(game.run.kills), int(game.player.level), _battle_record())
	Save.save_to_disk()
	ui.show_gameover(game.run, int(game.player.level), win, ticket_return)
	Audio.play("win" if win else "dead")
	Audio.stop_music()
	if ticket_return > 0:
		ui.toast(Locale.t("挑战通关 · 返还 %d ◆") % ticket_return)
		Audio.play("coin")


func _on_battle_records_export() -> void:
	var result := Save.export_records_csv()
	if bool(result.get("ok", false)):
		ui.record_feedback(Locale.t("已导出 %d 条记录到：%s") % [int(result.count), String(result.path)], true)
		Audio.play("coin")
	else:
		ui.record_feedback(Locale.t(String(result.get("error", "导出失败：无法写入文件"))))
		Audio.play("deny")


# 打开历史对战记录 CSV 所在文件夹。
func _on_records_export_open() -> void:
	var result := Save.open_records_export_dir()
	if bool(result.get("ok", false)):
		ui.record_feedback(Locale.t("已打开导出文件夹：%s") % String(result.path), true)
		Audio.play("click")
	else:
		ui.record_feedback(Locale.t(String(result.get("error", "无法打开导出文件夹"))))
		Audio.play("deny")


func _on_history_clear() -> void:
	var removed := Save.clear_history()
	Save.save_to_disk()
	if removed > 0:
		ui.record_feedback(Locale.t("已清除 %d 条历史记录，续战存档已保留") % removed, true)
		Audio.play("click")
	else:
		ui.record_feedback(Locale.t("没有可清除的历史记录"))
		Audio.play("deny")


func _on_resume_delete(record_at: int) -> void:
	if Save.delete_resume(record_at):
		Save.save_to_disk()
		ui.record_feedback(Locale.t("已删除该续战存档"), true)
		Audio.play("click")
	else:
		ui.record_feedback(Locale.t("该续战存档已不存在"))
		Audio.play("deny")


func _on_stats_changed() -> void:
	ui.update_hud(game)


func _on_toast(msg: String) -> void:
	ui.toast(msg)


func _on_save_failed(message: String) -> void:
	ui.toast(message)
	Audio.play("deny")


func _on_unlock(id: String) -> void:
	var c: Dictionary = Data.CHARACTERS[id]
	var required := Data.char_level_requirement(id)
	if int(Save.data.best_level) < required:
		ui.toast_warning(Locale.t("账号等级不足 · 需要 Lv%d（当前 Lv%d）") % [required, int(Save.data.best_level)])
		Audio.play("deny")
		return
	if int(Save.data.gold) < int(c.cost):
		ui.toast(Locale.t("金币不足 · 需要 %d ◆") % int(c.cost))
		Audio.play("deny")
		return
	Save.data.gold = int(Save.data.gold) - int(c.cost)
	Save.data.chars.append(id)
	Save.data.last_char = id
	Save.save_to_disk()
	Audio.play("buy")
	ui.refresh_hub(Save.data)


func _on_select_char(id: String) -> void:
	Save.data.last_char = id
	Save.save_to_disk()
	Audio.play("click")
	ui.refresh_hub(Save.data)


func _on_difficulty_change(id: String) -> void:
	if not Data.DIFFICULTIES.has(id):
		return
	var required := Data.difficulty_level_requirement(id)
	if int(Save.data.best_level) < required:
		ui.toast_warning(Locale.t("账号等级不足 · 需要 Lv%d（当前 Lv%d）") % [required, int(Save.data.best_level)])
		Audio.play("deny")
		ui.refresh_hub(Save.data)
		return
	Save.data.difficulty = id
	Save.save_to_disk()
	Audio.play("click")
	ui.refresh_hub(Save.data)


func _on_meta_buy(id: String) -> void:
	var m: Dictionary = Data.meta_by_id(id)
	var lv := int(Save.data.up.get(id, 0))
	if lv >= int(m.max):
		return
	var cost := Data.meta_cost(m, lv)
	if int(Save.data.gold) < cost:
		ui.toast(Locale.t("金币不足 · 需要 %d ◆") % cost)
		Audio.play("deny")
		return
	Save.data.gold = int(Save.data.gold) - cost
	Save.data.up[id] = lv + 1
	Save.save_to_disk()
	Audio.play("buy")
	ui.refresh_hub(Save.data)


# 切换携带的开局补给：点同一个撤销，点其它的直接替换。
func _on_supply_selected(id: String) -> void:
	if String(Save.data.get("supply", "")) == id:
		Save.data.supply = ""
		ui.toast(Locale.t("已取消携带开局补给"))
	else:
		Save.data.supply = id
		ui.toast(Locale.t("已携带 · 下次开局扣除 %d ◆") % Data.supply_cost(id))
	Save.save_to_disk()
	Audio.play("click")
	ui.refresh_hub(Save.data)


func _on_altar_buy(id: String) -> void:
	game.altar_buy(id)


func _on_altar_nearby(near: bool) -> void:
	if near:
		ui.show_altar(game)
	else:
		ui.hide_altar()


func _on_sfx_toggled(on: bool) -> void:
	# 只控制游戏音效，局内音乐由音乐开关与曲目选择独立控制。
	Save.data.sfx = on
	Save.save_to_disk()


func _on_music_changed(id: String) -> void:
	# 音乐选择即时生效并持久化；对局与暂停菜单中都可恢复，关闭立即静音。
	Save.data.music = id
	Save.save_to_disk()
	if id == "off":
		Audio.stop_music()
	elif game.visible and game.state in ["playing", "paused"]:
		Audio.start_music()


func _on_music_mode_changed(mode: String) -> void:
	# 播放模式（列表循环/随机/单曲循环）即时生效并持久化。
	Save.data.music_mode = mode
	Save.save_to_disk()
	Audio.set_music_mode(mode)


func _on_language_change(code: String) -> void:
	Save.data.language = code
	Save.save_to_disk()
	Locale.set_language(code)
	Audio.play("click")


func _on_account_register(account_name: String) -> void:
	var result: Dictionary = Save.register_account(account_name)
	if not bool(result.ok):
		if ui.register_gate_open():
			ui.register_gate_feedback(String(result.error))
		else:
			ui.account_feedback(String(result.error))
		Audio.play("deny")
		return
	Locale.set_language(String(Save.data.get("language", "zh_CN")))
	if ui.register_gate_open():
		ui.close_register_gate()
		ui.show_title(Save.data)
	else:
		ui.refresh_hub(Save.data)
	ui.refresh_accounts(Save.account_names(), Save.current_name)
	ui.close_accounts()
	Audio.play("coin")


func _on_account_login(account_name: String) -> void:
	if not Save.switch_account(account_name):
		ui.account_feedback("找不到这个账号")
		Audio.play("deny")
		return
	Locale.set_language(String(Save.data.get("language", "zh_CN")))
	if ui.register_gate_open():
		ui.close_register_gate()
		ui.show_title(Save.data)
	else:
		ui.refresh_hub(Save.data)
	ui.refresh_accounts(Save.account_names(), Save.current_name)
	ui.close_accounts()
	Audio.play("click")


func _on_skin_requested(id: String) -> void:
	if not Data.SKINS.has(id):
		return
	var skin: Dictionary = Data.SKINS[id]
	if Save.data.skins.has(id):
		Save.data.skin = id
		Save.save_to_disk()
		ui.refresh_hub(Save.data)
		ui.skin_feedback(Locale.t("已使用 %s") % Locale.t(String(skin.name)), true)
		Audio.play("click")
		return
	if int(Save.data.best_level) < int(skin.level):
		ui.skin_feedback(Locale.t("账号等级不足 · 需要 Lv%d（当前 Lv%d）") % [int(skin.level), int(Save.data.best_level)])
		Audio.play("deny")
		return
	if int(Save.data.gold) < int(skin.cost):
		ui.skin_feedback(Locale.t("金币不足 · 需要 %d ◆") % int(skin.cost))
		Audio.play("deny")
		return

	Save.data.gold = int(Save.data.gold) - int(skin.cost)
	Save.data.skins.append(id)
	Save.data.skin = id
	Save.save_to_disk()
	ui.refresh_hub(Save.data)
	ui.skin_feedback(Locale.t("购买成功 · 已使用 %s") % Locale.t(String(skin.name)), true)
	Audio.play("buy")


func _on_account_rename(account_name: String, new_name: String) -> void:
	var result: Dictionary = Save.rename_account(account_name, new_name)
	if not bool(result.ok):
		ui.account_feedback(Locale.t(String(result.error)))
		Audio.play("deny")
		return
	Locale.set_language(String(Save.data.get("language", "zh_CN")))
	ui.set_account_ready(Save.has_account())
	ui.show_title(Save.data)
	ui.refresh_accounts(Save.account_names(), Save.current_name)
	ui.toast(Locale.t("已重命名为：%s") % String(result.name))
	Audio.play("coin")


func _on_account_delete(account_name: String, confirmation: String) -> void:
	var result: Dictionary = Save.delete_account(account_name, confirmation)
	if not bool(result.ok):
		ui.delete_feedback(String(result.error))
		Audio.play("deny")
		return
	ui.close_delete_account()
	ui.close_accounts()
	Locale.set_language(String(Save.data.get("language", "zh_CN")))
	ui.set_account_ready(Save.has_account())
	ui.show_title(Save.data)
	ui.refresh_accounts(Save.account_names(), Save.current_name)
	if not Save.has_account():
		ui.show_register_gate()
	else:
		ui.toast(Locale.t("已注销账号：%s") % account_name)
	Audio.play("click")


func _on_lan_host() -> void:
	var result: Dictionary = Net.host_room(Save.current_name, Save.data.last_char, String(Save.data.skin), int(Save.data.best_level))
	if not bool(result.ok):
		ui.lan_feedback(String(result.error), true)


func _on_lan_join(address: String) -> void:
	var result: Dictionary = Net.join_room(address, Save.current_name, Save.data.last_char, String(Save.data.skin), int(Save.data.best_level))
	if not bool(result.ok):
		ui.lan_feedback(String(result.error), true)


func _on_lan_difficulty(id: String) -> void:
	if not Data.DIFFICULTIES.has(id):
		return
	Net.set_difficulty(id)
	Audio.play("click")


# 房间内切换自己的角色：账号等级不足时只提示，不改变当前角色。
func _on_lan_char(id: String) -> void:
	if not Data.CHARACTERS.has(id):
		return
	var required := Data.char_level_requirement(id)
	if int(Save.data.best_level) < required:
		ui.toast_warning(Locale.t("账号等级不足 · 需要 Lv%d（当前 Lv%d）") % [required, int(Save.data.best_level)])
		Audio.play("deny")
		ui.refresh_lan_setup(Net.players, Net.room_difficulty)
		return
	Save.data.last_char = id
	Save.save_to_disk()
	Net.set_local_char(id)
	Audio.play("click")
	ui.refresh_lan_setup(Net.players, Net.room_difficulty)


func _on_lan_leave() -> void:
	Net.leave_room()


func _on_lan_ready(ready: bool) -> void:
	Net.set_ready(ready)


func _on_net_status(message: String, is_error: bool) -> void:
	if is_error and game.network_test:
		network_disconnect_reason = message
	ui.lan_feedback(message, is_error)


func _on_net_room_event(kind: String, text: String) -> void:
	ui.show_room_event(kind, text)
	match kind:
		"self_joined", "peer_joined":
			Audio.play("coin")
		"self_left", "peer_left":
			Audio.play("click")
		"error":
			Audio.play("deny")


func _on_net_roster(roster: Dictionary) -> void:
	ui.refresh_lan_players(roster)
	ui.refresh_lan_setup(roster, Net.room_difficulty)
	# 任何一人的账号等级不足以游玩当前房间难度时，双方都立刻收到提醒。
	var gate := Net.level_gate_message(roster, Net.room_difficulty)
	if gate != lan_gate_last:
		lan_gate_last = gate
		if not gate.is_empty():
			ui.toast_warning(gate)
			Audio.play("deny")
	if game.network_test and roster.size() < 2:
		_show_network_disconnect("好友已离开，联机已中断")


func _on_net_connection(connected: bool, hosting: bool) -> void:
	ui.set_lan_connected(connected, hosting)
	if not connected:
		lan_gate_last = ""
	if not connected and game.network_test:
		var reason := network_disconnect_reason if not network_disconnect_reason.is_empty() else "与房间的连接已断开"
		_show_network_disconnect(reason)


func _on_lan_start() -> void:
	var result: Dictionary = Net.start_test()
	if not bool(result.ok):
		ui.lan_feedback(String(result.error), true)


func _on_net_test_started(roster: Dictionary) -> void:
	network_result_saved = false
	network_disconnect_reason = ""
	lan_gate_last = ""
	ui.set_self_paused(false)
	game.setup_network_test(roster, Net.room_difficulty)
	game.visible = true
	bg.set_active(true)
	_set_battle_backdrop(true)
	ui.show_hud()
	ui.toast(Locale.t("双人战斗测试 · Esc 打开联机菜单"))
	Audio.start_run()
	Audio.start_music()


func _on_net_snapshot(snapshot: Dictionary) -> void:
	if game.network_test:
		game.apply_network_snapshot(snapshot)


func _on_net_combat_event(kind: String, data: Dictionary) -> void:
	if game.network_test:
		game.apply_network_combat_event(kind, data)


func _on_net_level_offered(choices: Array, rerolls: int) -> void:
	if not game.network_test:
		return
	game.choices = choices
	if ui.levelup.visible:
		ui.refresh_levelup(choices, rerolls)
	else:
		ui.show_levelup(choices, rerolls)
	Audio.play("levelup")


func _on_net_level_closed() -> void:
	ui.hide_levelup()


func _on_net_choice_submitted(peer_id: int, index: int) -> void:
	if game.network_test:
		game.network_apply_choice(peer_id, index)


func _on_net_reroll_submitted(peer_id: int) -> void:
	if game.network_test:
		game.network_reroll(peer_id)


func _on_net_watchdog(active: bool, _seconds: float) -> void:
	if not game.network_test or game.state != "playing":
		return
	ui.toast(Locale.t("连接不稳定 · 正在等待对方心跳" if active else "连接已恢复"))


func _on_net_snapshot_watchdog(active: bool, _seconds: float) -> void:
	if not game.network_test or game.state != "playing":
		return
	ui.toast(Locale.t("战斗数据中断 · 正在等待主机快照" if active else "战斗数据已恢复"))


func _save_network_result() -> Dictionary:
	var earned := int(game.player.get("gold", 0))
	var reached_level := int(game.player.get("level", 1))
	if not network_result_saved:
		Save.add_run(earned, float(game.run.t), int(game.run.kills), reached_level, _battle_record())
		Save.save_to_disk()
		network_result_saved = true
	return {"gold": earned, "level": reached_level}


func _show_network_disconnect(message: String) -> void:
	if not game.network_test or game.state == "disconnected":
		return
	var result := _save_network_result()
	game.state = "disconnected"
	Audio.stop_music()
	ui.hide_lan_exit_confirm()
	ui.show_disconnect(message, int(result.gold), int(result.level))


func _on_lan_exit_confirmed() -> void:
	if not game.network_test:
		return
	ui.hide_lan_exit_confirm()
	_end_network_test("已退出联机测试")
	Net.leave_room()


func _on_lan_pause_toggled(paused: bool) -> void:
	if not game.network_test:
		return
	ui.hide_lan_exit_confirm()
	game.set_network_paused(int(multiplayer.get_unique_id()), paused)
	Net.set_paused(paused)
	ui.set_self_paused(paused)
	if paused:
		ui.toast(Locale.t("已暂停 · 怪物不会攻击你"))
		Audio.play("click")
	else:
		ui.toast(Locale.t("已恢复战斗"))
		Audio.play("dash")


func _on_net_pause_state(id: int, paused: bool) -> void:
	if not game.network_test:
		return
	game.set_network_paused(id, paused)
	if id == int(multiplayer.get_unique_id()):
		ui.set_self_paused(paused)


func _on_disconnect_confirmed() -> void:
	if not game.network_test:
		return
	_end_network_test("断线收益已保存")
	if Net.peer != null:
		Net.leave_room()


func _end_network_test(message: String) -> void:
	if not game.network_test:
		return
	var result := _save_network_result()
	game.stop()
	game.visible = false
	bg.set_active(false)
	_set_battle_backdrop(false)
	Audio.stop_music()
	ui.show_title(Save.data)
	ui.show_lan()
	ui.lan_feedback("%s · 已保存 +%d 金币 / Lv%d" % [message, int(result.gold), int(result.level)], not Net.connected)
