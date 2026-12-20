extends Node
## 双人局域网：版本握手、主机权威战斗、独立心跳与快照监测。

signal status_changed(message: String, is_error: bool)
signal room_event(kind: String, text: String)
signal pause_state_changed(id: int, paused: bool)
signal roster_changed(roster: Dictionary)
signal connection_changed(connected: bool, hosting: bool)
signal test_started(roster: Dictionary)
signal snapshot_received(snapshot: Dictionary)
signal combat_event_received(kind: String, data: Dictionary)
signal test_finished(message: String)
signal level_offered(choices: Array, rerolls: int)
signal level_closed
signal choice_submitted(peer_id: int, index: int)
signal reroll_submitted(peer_id: int)
signal watchdog_changed(active: bool, seconds: float)
signal snapshot_watchdog_changed(active: bool, seconds: float)

const Protocol := preload("res://scripts/net_protocol.gd")
const PORT := 24565
const MAX_CLIENTS := 1
const HEARTBEAT_INTERVAL_MS := 500
const WARNING_MS := 2000
const TIMEOUT_MS := 5000

var port := PORT

var peer: ENetMultiplayerPeer = null
var players: Dictionary = {}
var remote_inputs: Dictionary = {}
var dash_requests: Dictionary = {}
var accepted_peers: Dictionary = {}
var pending_peers: Dictionary = {}
var hosting := false
var connected := false
var protocol_accepted := false
var local_ready := false
var room_difficulty := "normal"
var test_active := false
var last_heartbeat_ms := 0
var last_snapshot_ms := 0
var last_heartbeat_sent_ms := 0
var watchdog_active := false
var watchdog_seconds := 0.0
var snapshot_watchdog_active := false
var snapshot_watchdog_seconds := 0.0
var snapshot_tick := 0
var snapshot_part_count := 0


func _ready() -> void:
	var cfg := ConfigFile.new()
	if cfg.load("user://network.cfg") == OK:
		port = clampi(int(cfg.get_value("network", "port", PORT)), 1024, 65535)
	multiplayer.peer_connected.connect(_on_peer_connected)
	multiplayer.peer_disconnected.connect(_on_peer_disconnected)
	multiplayer.connected_to_server.connect(_on_connected_to_server)
	multiplayer.connection_failed.connect(_on_connection_failed)
	multiplayer.server_disconnected.connect(_on_server_disconnected)


func _has_remote_player() -> bool:
	if multiplayer.is_server():
		for id in players.keys():
			if int(id) != 1 and accepted_peers.has(id):
				return true
		return false
	return protocol_accepted and players.has(1)


func _clear_watchdogs() -> void:
	watchdog_seconds = 0.0
	snapshot_watchdog_seconds = 0.0
	if watchdog_active:
		watchdog_active = false
		watchdog_changed.emit(false, 0.0)
	if snapshot_watchdog_active:
		snapshot_watchdog_active = false
		snapshot_watchdog_changed.emit(false, 0.0)


func _process(_delta: float) -> void:
	var now := Time.get_ticks_msec()
	if multiplayer.is_server() and peer != null:
		for id in pending_peers.keys():
			if now - int(pending_peers[id]) >= TIMEOUT_MS:
				pending_peers.erase(id)
				peer.disconnect_peer(id)
	if not connected or not protocol_accepted or not _has_remote_player():
		_clear_watchdogs()
		return

	if last_heartbeat_ms == 0:
		last_heartbeat_ms = now
	if now - last_heartbeat_sent_ms >= HEARTBEAT_INTERVAL_MS:
		last_heartbeat_sent_ms = now
		if multiplayer.is_server():
			for id in players.keys():
				if int(id) != 1 and accepted_peers.has(id):
					heartbeat.rpc_id(int(id))
		else:
			heartbeat.rpc_id(1)

	watchdog_seconds = maxf(0.0, float(now - last_heartbeat_ms) / 1000.0)
	var heartbeat_warning := watchdog_seconds * 1000.0 >= WARNING_MS
	if heartbeat_warning != watchdog_active:
		watchdog_active = heartbeat_warning
		watchdog_changed.emit(watchdog_active, watchdog_seconds)
	if watchdog_seconds * 1000.0 >= TIMEOUT_MS:
		_abort("网络连接超时：超过 5 秒未收到对方心跳")
		return

	if not multiplayer.is_server() and test_active:
		if last_snapshot_ms == 0:
			last_snapshot_ms = now
		snapshot_watchdog_seconds = maxf(0.0, float(now - last_snapshot_ms) / 1000.0)
		var snapshot_warning := snapshot_watchdog_seconds * 1000.0 >= WARNING_MS
		if snapshot_warning != snapshot_watchdog_active:
			snapshot_watchdog_active = snapshot_warning
			snapshot_watchdog_changed.emit(snapshot_watchdog_active, snapshot_watchdog_seconds)
		if snapshot_watchdog_seconds * 1000.0 >= TIMEOUT_MS:
			_abort("战斗数据中断：超过 5 秒未收到主机快照")
	elif snapshot_watchdog_active or snapshot_watchdog_seconds > 0.0:
		snapshot_watchdog_seconds = 0.0
		if snapshot_watchdog_active:
			snapshot_watchdog_active = false
			snapshot_watchdog_changed.emit(false, 0.0)


func host_room(player_name: String, char_id: String, skin_id: String, level := 1) -> Dictionary:
	if peer != null:
		return {"ok": false, "error": "请先离开当前房间"}
	var new_peer := ENetMultiplayerPeer.new()
	var error := new_peer.create_server(port, MAX_CLIENTS)
	if error != OK:
		return {"ok": false, "error": "创建房间失败，请检查端口或防火墙"}
	peer = new_peer
	multiplayer.multiplayer_peer = peer
	hosting = true
	connected = true
	protocol_accepted = true
	local_ready = false
	room_difficulty = "normal"
	accepted_peers.clear()
	pending_peers.clear()
	last_heartbeat_ms = 0
	last_snapshot_ms = 0
	players = {1: _profile(player_name, char_id, skin_id, false, level)}
	status_changed.emit("房间已创建，等待好友加入", false)
	room_event.emit("self_joined", "房间已创建 · 你是主机")
	connection_changed.emit(true, true)
	_sync_players()
	return {"ok": true, "error": ""}


func join_room(address: String, player_name: String, char_id: String, skin_id: String, level := 1) -> Dictionary:
	if peer != null:
		return {"ok": false, "error": "请先离开当前房间"}
	var target := _split_address(address)
	if String(target.host).is_empty():
		return {"ok": false, "error": "请输入主机地址（IP、域名，可带端口）"}
	var new_peer := ENetMultiplayerPeer.new()
	var error := new_peer.create_client(String(target.host), int(target.port))
	if error != OK:
		return {"ok": false, "error": "无法发起连接，请检查 IP 是否正确"}
	peer = new_peer
	multiplayer.multiplayer_peer = peer
	hosting = false
	connected = false
	protocol_accepted = false
	local_ready = false
	accepted_peers.clear()
	pending_peers.clear()
	last_heartbeat_ms = 0
	last_snapshot_ms = 0
	players.clear()
	status_changed.emit("正在连接主机……", false)
	set_meta("pending_name", player_name)
	set_meta("pending_char", char_id)
	set_meta("pending_skin", skin_id)
	set_meta("pending_level", clampi(int(level), 1, 999))
	return {"ok": true, "error": ""}


func leave_room() -> void:
	var was_connected := peer != null
	_close_peer()
	status_changed.emit("已离开房间", false)
	connection_changed.emit(false, false)
	roster_changed.emit({})
	if was_connected:
		room_event.emit("self_left", "已离开房间")


func set_ready(value: bool) -> void:
	if not connected or not protocol_accepted or test_active or local_ready == value:
		return
	local_ready = value
	if multiplayer.is_server():
		if players.has(1):
			players[1].ready = value
		_sync_players()
	else:
		submit_ready.rpc_id(1, value)


func set_paused(value: bool) -> void:
	if not connected or not protocol_accepted or not test_active:
		return
	if multiplayer.is_server():
		broadcast_pause.rpc(1, value)
	else:
		submit_pause.rpc_id(1, value)


@rpc("any_peer", "reliable")
func submit_pause(value: bool) -> void:
	if not multiplayer.is_server() or not connected or not protocol_accepted:
		return
	var sender := multiplayer.get_remote_sender_id()
	if players.has(sender):
		broadcast_pause.rpc(sender, value)


@rpc("authority", "call_local", "reliable")
func broadcast_pause(id: int, value: bool) -> void:
	if players.has(id):
		players[id].paused = bool(value)
	pause_state_changed.emit(int(id), bool(value))


func start_test() -> Dictionary:
	if not connected or not hosting or not protocol_accepted:
		return {"ok": false, "error": "只有主机可以开始测试"}
	if players.size() != 2:
		return {"ok": false, "error": "需要等待好友加入"}
	for id in players.keys():
		if not bool(players[id].ready) or (int(id) != 1 and not accepted_peers.has(id)):
			return {"ok": false, "error": "需要双方都准备"}
	var gate := level_gate_message()
	if not gate.is_empty():
		return {"ok": false, "error": gate}
	remote_inputs.clear()
	dash_requests.clear()
	for id in players.keys():
		players[id].paused = false
	snapshot_tick = 0
	snapshot_part_count = 0
	begin_test.rpc(players.duplicate(true), room_difficulty)
	return {"ok": true, "error": ""}


# 房间难度：主机权威，好友点击后请求主机修改并广播给双方。
func set_difficulty(value: String) -> void:
	if not connected or not protocol_accepted or test_active:
		return
	if not Data.DIFFICULTIES.has(value):
		return
	if multiplayer.is_server():
		broadcast_difficulty.rpc(value)
	else:
		submit_difficulty.rpc_id(1, value)


@rpc("any_peer", "reliable")
func submit_difficulty(value: String) -> void:
	if peer == null or not connected or not multiplayer.is_server() or test_active:
		return
	var sender := multiplayer.get_remote_sender_id()
	if not _valid_sender(sender) or not Data.DIFFICULTIES.has(value):
		return
	broadcast_difficulty.rpc(value)


@rpc("authority", "call_local", "reliable")
func broadcast_difficulty(value: String) -> void:
	if peer == null or not connected or not protocol_accepted:
		return
	if not Protocol.valid_difficulty(value):
		return
	room_difficulty = value
	roster_changed.emit(players)


# 个人角色：本机切换后同步给房间，等级不足的角色由双方各自校验。
func set_local_char(char_id: String) -> void:
	if not connected or not protocol_accepted or test_active:
		return
	if not Data.CHARACTERS.has(char_id):
		return
	if multiplayer.is_server():
		if not players.has(1):
			return
		if int(players[1].get("level", 1)) < Data.char_level_requirement(char_id):
			return
		players[1].char = char_id
		_sync_players()
	else:
		submit_char.rpc_id(1, char_id)


@rpc("any_peer", "reliable")
func submit_char(char_id: String) -> void:
	if peer == null or not connected or not multiplayer.is_server() or test_active:
		return
	var sender := multiplayer.get_remote_sender_id()
	if not _valid_sender(sender) or not Data.CHARACTERS.has(char_id):
		return
	if int(players[sender].get("level", 1)) < Data.char_level_requirement(char_id):
		return
	players[sender].char = char_id
	_sync_players()


# 等级门槛：返回当前房间难度下不满足账号等级的玩家提示，全部满足时返回空串。
func level_gate_message(roster: Dictionary = {}, difficulty: String = "") -> String:
	var list: Dictionary = players if roster.is_empty() else roster
	var diff: String = room_difficulty if difficulty.is_empty() else difficulty
	if list.is_empty() or not Data.DIFFICULTIES.has(diff):
		return ""
	var required := Data.difficulty_level_requirement(diff)
	var low: Array = []
	for id in list.keys():
		var info: Dictionary = list[id]
		var level := int(info.get("level", 1))
		if level < required:
			low.append("%s Lv%d" % [String(info.get("name", "玩家")), level])
	if low.is_empty():
		return ""
	return Locale.t("无法开始 · %s 等级不足（需账号 Lv%d）") % [", ".join(low), required]


func send_move_input(direction: Vector2) -> void:
	if connected and protocol_accepted and test_active and not multiplayer.is_server():
		submit_input.rpc_id(1, direction.x, direction.y)


func send_dash_request(direction := Vector2.ZERO) -> void:
	if connected and protocol_accepted and test_active and not multiplayer.is_server():
		request_dash.rpc_id(1, direction)


func broadcast_snapshot(snapshot: Dictionary) -> void:
	if connected and test_active and multiplayer.is_server():
		receive_snapshot.rpc(snapshot)


func broadcast_combat_event(kind: String, data: Dictionary) -> void:
	if connected and test_active and multiplayer.is_server():
		receive_combat_event.rpc(kind, data)


func finish_test(message: String) -> void:
	if connected and test_active and multiplayer.is_server():
		receive_finish.rpc(message)


func send_level_offer(target_id: int, choices: Array, rerolls: int) -> void:
	if not connected or not test_active or not multiplayer.is_server():
		return
	if target_id == 1:
		level_offered.emit(choices, rerolls)
	else:
		receive_level_offer.rpc_id(target_id, choices, rerolls)


func send_level_close(target_id: int) -> void:
	if not connected or not test_active or not multiplayer.is_server():
		return
	if target_id == 1:
		level_closed.emit()
	else:
		receive_level_close.rpc_id(target_id)


func submit_choice(index: int) -> void:
	if not connected or not protocol_accepted or not test_active:
		return
	if multiplayer.is_server():
		choice_submitted.emit(1, index)
	else:
		submit_upgrade_choice.rpc_id(1, index)


func submit_reroll() -> void:
	if not connected or not protocol_accepted or not test_active:
		return
	if multiplayer.is_server():
		reroll_submitted.emit(1)
	else:
		submit_upgrade_reroll.rpc_id(1)


func get_ping_ms() -> float:
	var remote = _remote_enet_peer()
	if remote == null:
		return -1.0
	return remote.get_statistic(ENetPacketPeer.PEER_ROUND_TRIP_TIME)


func get_loss_percent() -> float:
	var remote = _remote_enet_peer()
	if remote == null:
		return 0.0
	return clampf(remote.get_statistic(ENetPacketPeer.PEER_PACKET_LOSS) / float(ENetPacketPeer.PACKET_LOSS_SCALE) * 100.0, 0.0, 100.0)


func _remote_enet_peer():
	if not connected or peer == null:
		return null
	var remote_id := 1
	if multiplayer.is_server():
		remote_id = -1
		for id in players.keys():
			if int(id) != 1:
				remote_id = int(id)
				break
		if remote_id < 0:
			return null
	return peer.get_peer(remote_id)


func _valid_sender(sender: int, require_player := true) -> bool:
	if peer == null or not connected or not protocol_accepted or sender <= 0:
		return false
	if multiplayer.is_server():
		if not accepted_peers.has(sender):
			return false
		return players.has(sender) if require_player else true
	return protocol_accepted and sender == 1


func _mark_heartbeat() -> void:
	last_heartbeat_ms = Time.get_ticks_msec()
	watchdog_seconds = 0.0
	if watchdog_active:
		watchdog_active = false
		watchdog_changed.emit(false, 0.0)


func _mark_snapshot() -> void:
	last_snapshot_ms = Time.get_ticks_msec()
	snapshot_watchdog_seconds = 0.0
	if snapshot_watchdog_active:
		snapshot_watchdog_active = false
		snapshot_watchdog_changed.emit(false, 0.0)


# 地址支持四种写法：纯 IP、IP:端口、[IPv6]:端口、域名（可带端口）。
func _split_address(raw: String) -> Dictionary:
	var text := raw.strip_edges()
	for prefix in ["http://", "https://", "udp://"]:
		if text.begins_with(prefix):
			text = text.substr(prefix.length())
	while text.ends_with("/"):
		text = text.substr(0, text.length() - 1)
	var host := text
	var target_port := port
	if text.begins_with("[") and text.contains("]"):
		var end := text.find("]")
		host = text.substr(1, end - 1)
		if text.length() > end + 1 and text[end + 1] == ":":
			target_port = int(text.substr(end + 2))
	elif text.count(":") == 1:
		var parts := text.split(":")
		host = String(parts[0])
		target_port = int(parts[1])
	return {"host": host, "port": clampi(target_port, 1, 65535)}


func local_ips_text() -> String:
	var addresses: Array = []
	for address in IP.get_local_addresses():
		if address.find(".") < 0 or address == "127.0.0.1" or address.begins_with("169.254."):
			continue
		addresses.append(address)
	if addresses.is_empty():
		addresses.append("127.0.0.1")
	return " / ".join(addresses)


func _profile(player_name: String, char_id: String, skin_id: String, ready: bool, level := 1) -> Dictionary:
	var clean_name := player_name.strip_edges().substr(0, 16)
	if clean_name.is_empty():
		clean_name = "玩家"
	if not Data.CHARACTERS.has(char_id):
		char_id = "shadow"
	if not Data.SKINS.has(skin_id):
		skin_id = "classic"
	var account_level := clampi(int(level), 1, 999)
	if account_level < Data.char_level_requirement(char_id):
		char_id = "shadow"
	return {"name": clean_name, "char": char_id, "skin": skin_id, "ready": ready, "paused": false, "level": account_level}


func _close_peer() -> void:
	if peer != null:
		peer.close()
	peer = null
	multiplayer.multiplayer_peer = OfflineMultiplayerPeer.new()
	players.clear()
	remote_inputs.clear()
	dash_requests.clear()
	accepted_peers.clear()
	pending_peers.clear()
	hosting = false
	connected = false
	protocol_accepted = false
	local_ready = false
	room_difficulty = "normal"
	test_active = false
	last_heartbeat_ms = 0
	last_snapshot_ms = 0
	last_heartbeat_sent_ms = 0
	watchdog_active = false
	watchdog_seconds = 0.0
	snapshot_watchdog_active = false
	snapshot_watchdog_seconds = 0.0
	snapshot_tick = 0
	snapshot_part_count = 0


func _abort(message: String) -> void:
	_close_peer()
	status_changed.emit(message, true)
	room_event.emit("error", message)
	connection_changed.emit(false, false)
	roster_changed.emit({})


func _sync_players() -> void:
	if peer == null or not connected or not multiplayer.is_server():
		return
	receive_players.rpc(players.duplicate(true))


@rpc("any_peer", "reliable")
func handshake(version: int) -> void:
	if peer == null or not multiplayer.is_server():
		return
	var sender := multiplayer.get_remote_sender_id()
	if sender <= 1 or accepted_peers.has(sender):
		return
	pending_peers.erase(sender)
	if version != Protocol.VERSION:
		handshake_result.rpc_id(sender, false, Protocol.VERSION, "version")
		status_changed.emit("已拒绝协议版本不兼容的连接", true)
		peer.disconnect_peer(sender)
		return
	if test_active:
		handshake_result.rpc_id(sender, false, Protocol.VERSION, "busy")
		peer.disconnect_peer(sender)
		return
	accepted_peers[sender] = true
	handshake_result.rpc_id(sender, true, Protocol.VERSION, "")


@rpc("authority", "reliable")
func handshake_result(accepted: bool, host_version: int, reason: String) -> void:
	if peer == null or multiplayer.is_server() or protocol_accepted:
		return
	if not accepted:
		if reason == "version":
			_abort("游戏版本不兼容：主机协议 v%d，当前协议 v%d，请使用相同版本" % [host_version, Protocol.VERSION])
		else:
			_abort("主机正在战斗中，请稍后再连接")
		return
	protocol_accepted = true
	connected = true
	_mark_heartbeat()
	status_changed.emit("版本验证通过，已连接主机", false)
	room_event.emit("self_joined", "已进入房间 · 连接主机成功")
	connection_changed.emit(true, false)
	register_player.rpc_id(1, String(get_meta("pending_name", "玩家")), String(get_meta("pending_char", "shadow")), String(get_meta("pending_skin", "classic")), local_ready, int(get_meta("pending_level", 1)))


@rpc("any_peer", "unreliable")
func heartbeat() -> void:
	if not _valid_sender(multiplayer.get_remote_sender_id(), false):
		return
	_mark_heartbeat()


@rpc("any_peer", "reliable")
func register_player(player_name: String, char_id: String, skin_id: String, ready: bool, level: int) -> void:
	if peer == null or not connected or not multiplayer.is_server() or test_active:
		return
	var sender := multiplayer.get_remote_sender_id()
	if not _valid_sender(sender, false) or sender == 1 or players.size() >= 2 and not players.has(sender):
		return
	if player_name.length() > 64 or char_id.length() > 32 or skin_id.length() > 32:
		return
	if not Protocol.integer(level, 1, 999):
		return
	var already_registered: bool = players.has(sender)
	players[sender] = _profile(player_name, char_id, skin_id, ready, level)
	_mark_heartbeat()
	status_changed.emit("%s 加入了房间" % players[sender].name, false)
	if not already_registered:
		room_event.emit("peer_joined", Locale.t("%s 进入了房间") % players[sender].name)
	_sync_players()


@rpc("any_peer", "reliable")
func submit_ready(value: bool) -> void:
	if peer == null or not connected or not multiplayer.is_server() or test_active:
		return
	var sender := multiplayer.get_remote_sender_id()
	if _valid_sender(sender):
		players[sender].ready = value
		_sync_players()


@rpc("any_peer", "unreliable_ordered")
func submit_input(x: float, y: float) -> void:
	if peer == null or not connected or not multiplayer.is_server() or not test_active or not Protocol.number(x) or not Protocol.number(y):
		return
	var sender := multiplayer.get_remote_sender_id()
	if not _valid_sender(sender):
		return
	var direction := Vector2(x, y).limit_length(1.0)
	remote_inputs[sender] = {"x": direction.x, "y": direction.y, "stamp": Time.get_ticks_msec()}


@rpc("any_peer", "reliable")
func request_dash(direction: Vector2) -> void:
	if peer == null or not connected or not multiplayer.is_server() or not test_active:
		return
	var sender := multiplayer.get_remote_sender_id()
	if _valid_sender(sender):
		dash_requests[sender] = direction


@rpc("authority", "call_local", "reliable")
func begin_test(roster: Dictionary, difficulty: String) -> void:
	if peer == null or not protocol_accepted or not Protocol.valid_roster(roster) or roster.size() != 2:
		return
	if not Protocol.valid_difficulty(difficulty):
		return
	test_active = true
	room_difficulty = difficulty
	last_heartbeat_ms = Time.get_ticks_msec()
	last_snapshot_ms = last_heartbeat_ms
	snapshot_tick = 0
	snapshot_part_count = 0
	_clear_watchdogs()
	test_started.emit(roster)


@rpc("authority", "reliable")
func receive_combat_event(kind: String, data: Dictionary) -> void:
	if peer == null or not connected or multiplayer.is_server() or not protocol_accepted or not test_active:
		return
	if not Protocol.valid_combat_event(kind, data):
		return
	combat_event_received.emit(kind, data)


@rpc("authority", "call_local", "reliable")
func receive_finish(message: String) -> void:
	if peer == null or not test_active or message.length() > 160:
		return
	test_active = false
	snapshot_watchdog_seconds = 0.0
	if snapshot_watchdog_active:
		snapshot_watchdog_active = false
		snapshot_watchdog_changed.emit(false, 0.0)
	test_finished.emit(message)


@rpc("authority", "reliable")
func receive_level_offer(choices: Array, rerolls: int) -> void:
	if peer == null or not connected or multiplayer.is_server() or not test_active or not Protocol.valid_choices(choices):
		return
	if not Protocol.integer(rerolls, 0, 3):
		return
	level_offered.emit(choices, rerolls)


@rpc("authority", "reliable")
func receive_level_close() -> void:
	if peer != null and connected and not multiplayer.is_server() and test_active:
		level_closed.emit()


@rpc("any_peer", "reliable")
func submit_upgrade_choice(index: int) -> void:
	if peer == null or not connected or not multiplayer.is_server() or not test_active or not Protocol.integer(index, 0, 2):
		return
	var sender := multiplayer.get_remote_sender_id()
	if _valid_sender(sender):
		choice_submitted.emit(sender, index)


@rpc("any_peer", "reliable")
func submit_upgrade_reroll() -> void:
	if peer == null or not connected or not multiplayer.is_server() or not test_active:
		return
	var sender := multiplayer.get_remote_sender_id()
	if _valid_sender(sender):
		reroll_submitted.emit(sender)


@rpc("authority", "reliable")
func receive_snapshot(snapshot: Dictionary) -> void:
	if peer == null or not connected or multiplayer.is_server() or not protocol_accepted or not test_active or not Protocol.valid_snapshot(snapshot):
		return
	var tick := int(snapshot.tick)
	var count := int(snapshot.count)
	if tick < snapshot_tick or tick == snapshot_tick and count != snapshot_part_count:
		return
	if tick > snapshot_tick:
		snapshot_tick = tick
		snapshot_part_count = count
	_mark_snapshot()
	snapshot_received.emit(snapshot)


@rpc("authority", "call_local", "reliable")
func receive_players(snapshot: Dictionary) -> void:
	if peer == null or not connected or not protocol_accepted or not Protocol.valid_roster(snapshot):
		return
	players = snapshot
	if _has_remote_player() and last_heartbeat_ms == 0:
		_mark_heartbeat()
	roster_changed.emit(players)


func _on_peer_connected(id: int) -> void:
	if peer != null and connected and multiplayer.is_server():
		pending_peers[id] = Time.get_ticks_msec()
		status_changed.emit("有玩家正在验证版本……", false)


func _on_peer_disconnected(id: int) -> void:
	remote_inputs.erase(id)
	dash_requests.erase(id)
	accepted_peers.erase(id)
	pending_peers.erase(id)
	if peer != null and connected and multiplayer.is_server() and players.has(id):
		var player_name := String(players[id].name)
		players.erase(id)
		status_changed.emit("%s 离开了房间" % player_name, false)
		room_event.emit("peer_left", Locale.t("%s 离开了房间") % player_name)
		_sync_players()


func _on_connected_to_server() -> void:
	status_changed.emit("正在验证游戏版本……", false)
	handshake.rpc_id(1, Protocol.VERSION)


func _on_connection_failed() -> void:
	_abort("连接失败：请检查主机 IP 与端口、防火墙 UDP 放行，或确认双方在同一局域网")


func _on_server_disconnected() -> void:
	_abort("与主机的连接已断开")
