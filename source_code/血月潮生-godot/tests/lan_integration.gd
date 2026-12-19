extends Node
## 双进程真实 ENet 回归：主机等待客户端退出后结束。

const GameScript := preload("res://scripts/game.gd")

var role := ""
var game: Node2D = null
var started := false
var start_attempted := false
var finished := false
var host_checks_passed := false
var client_peer_id := 0
var difficulty_requested := false
var char_requested := false
var failures := 0


func _ready() -> void:
	call_deferred("_run")


func _expect(condition: bool, message: String) -> void:
	if condition:
		print(role.to_upper(), " PASS: ", message)
	else:
		failures += 1
		printerr(role.to_upper(), " FAIL: ", message)


func _finish(success: bool, message: String) -> void:
	if finished:
		return
	finished = true
	print(role.to_upper(), " ", "PASS" if success else "FAIL", ": ", message)
	_shutdown.call_deferred(success)


func _shutdown(success: bool) -> void:
	if game != null:
		game.stop()
	Net.leave_room()
	await get_tree().process_frame
	await get_tree().process_frame
	get_tree().quit(0 if success and failures == 0 else 1)


func _on_status(message: String, is_error: bool) -> void:
	print(role.to_upper(), " STATUS: ", message)
	if is_error and not finished:
		_finish(false, message)


func _on_roster(roster: Dictionary) -> void:
	print(role.to_upper(), " ROSTER: ", roster)
	if roster.size() != 2 or started:
		return
	for id in roster.keys():
		if int(id) != 1:
			client_peer_id = int(id)
	if role == "host":
		Net.set_ready(true)
		var all_ready := true
		for id in roster.keys():
			all_ready = all_ready and bool(roster[id].ready)
		if all_ready and not start_attempted:
			# 等待好友请求把房间难度切到困难、角色换成灰烬术士后再开始。
			var remote_char := ""
			for id in roster.keys():
				if int(id) != 1:
					remote_char = String(roster[id].char)
			if Net.room_difficulty != "hard" or remote_char != "witch":
				return
			start_attempted = true
			var result := Net.start_test()
			_expect(bool(result.ok), "主机成功发起双人战斗")
			_expect(Net.room_difficulty == "hard", "主机确认房间难度为困难")
	elif not Net.local_ready:
		if not difficulty_requested:
			difficulty_requested = true
			Net.set_difficulty("hard")
		if not char_requested:
			char_requested = true
			Net.set_local_char("witch")
		Net.set_ready(true)


func _on_test_started(roster: Dictionary) -> void:
	started = true
	game = Node2D.new()
	game.set_script(GameScript)
	get_tree().root.add_child(game)
	game.setup_network_test(roster, Net.room_difficulty)
	Net.snapshot_received.connect(game.apply_network_snapshot)
	Net.combat_event_received.connect(game.apply_network_combat_event)
	print(role.to_upper(), " STARTED: ", roster.size(), " players")
	get_tree().create_timer(3.0).timeout.connect(_check_runtime)


func _check_runtime() -> void:
	_expect(Net.connected and Net.protocol_accepted, "协议握手保持有效")
	_expect(Net.players.size() == 2, "大厅保留两名玩家")
	_expect(Net.test_active and started and game != null, "双方进入战斗状态")
	_expect(Time.get_ticks_msec() - Net.last_heartbeat_ms < 1500, "独立心跳持续到达")
	_expect(Net.room_difficulty == "hard", "房间难度同步到双方")
	_expect(game != null and String(game.run.difficulty) == "hard", "战斗按房间难度进行")
	if game != null:
		_expect(float(game.run.t) > 0.5, "战斗模拟持续推进")
		if role == "host":
			_expect(game.snapshot_sequence > 5, "主机持续生成快照")
			_expect(client_peer_id > 1 and Net.remote_inputs.has(client_peer_id), "主机收到客户端移动输入")
			_expect(client_peer_id > 1 and String(Net.players.get(client_peer_id, {}).get("char", "")) == "witch", "好友在房间内切换的角色同步给主机")
		else:
			_expect(game.packet_tick > 0 and Net.snapshot_tick > 0, "客户端合并有效分包快照")
			_expect(Time.get_ticks_msec() - Net.last_snapshot_ms < 1500, "快照监测持续刷新")
			_expect(game.network_players.size() == 2, "客户端同步两名玩家状态")
	if role == "client":
		_finish(failures == 0, "客户端联机回归完成，主动离开")
	else:
		host_checks_passed = failures == 0
		print("HOST CHECKS: ", failures, " failures; waiting for client departure")


func _on_peer_disconnected(_id: int) -> void:
	if role == "host" and started and host_checks_passed and not finished:
		_finish(true, "主机联机回归完成，客户端正常离开")


func _run() -> void:
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with("--role="):
			role = argument.trim_prefix("--role=")
	if role != "host" and role != "client":
		_finish(false, "缺少 --role=host 或 --role=client")
		return
	Net.status_changed.connect(_on_status)
	Net.roster_changed.connect(_on_roster)
	Net.test_started.connect(_on_test_started)
	get_tree().root.multiplayer.peer_disconnected.connect(_on_peer_disconnected)
	var result: Dictionary
	if role == "host":
		result = Net.host_room("自动主机", "shadow", "classic", 20)
	else:
		result = Net.join_room("127.0.0.1", "自动客户端", "ranger", "classic", 20)
	var init_message := String(result.get("error", "")) if not bool(result.get("ok", false)) else "房间初始化成功"
	_expect(bool(result.get("ok", false)), init_message)
	get_tree().create_timer(20.0).timeout.connect(func(): _finish(false, "双进程测试超时"))
