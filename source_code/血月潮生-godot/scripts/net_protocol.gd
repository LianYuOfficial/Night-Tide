extends RefCounted
## 联机协议版本与 RPC 数据边界。所有函数均为纯校验，不修改游戏状态。

const VERSION := 2
const MAX_PACKETS := 64
const MAX_ENTITIES_PER_PACKET := 18
const MAX_ABS_NUMBER := 1000000000.0

const EVENT_FIELDS := {
	"enemy_hit": ["x", "y", "dmg", "crit"],
	"enemy_dead": ["x", "y", "r", "color", "elite", "boss"],
	"player_hurt": ["id", "x", "y", "dmg"],
	"player_down": ["id", "x", "y"],
	"ring": ["x", "y", "r0", "color", "max_r", "dur", "w"],
	"bolt": ["x1", "y1", "x2", "y2", "color"],
	"xp_pickup": ["id", "x", "y", "v"],
	"gold_pickup": ["id", "x", "y", "v"],
	"heart_pickup": ["id", "x", "y", "v"],
	"chest_pickup": ["id", "x", "y", "v"],
	"boss_dead": ["x", "y"],
	"boss_spawn": ["x", "y", "stage"],
	"loadout": ["id", "weapons", "passives"],
}


static func number(value) -> bool:
	if typeof(value) != TYPE_INT and typeof(value) != TYPE_FLOAT:
		return false
	var parsed := float(value)
	return is_finite(parsed) and absf(parsed) <= MAX_ABS_NUMBER


static func integer(value, minimum: int, maximum: int) -> bool:
	return typeof(value) == TYPE_INT and value >= minimum and value <= maximum


static func _numbers(values: Array, indexes: Array) -> bool:
	for index in indexes:
		if not number(values[index]):
			return false
	return true


static func _entity_dictionary(value, value_size: int) -> bool:
	if typeof(value) != TYPE_DICTIONARY or value.size() > MAX_ENTITIES_PER_PACKET:
		return false
	for id in value.keys():
		if not integer(id, 1, 2000000000):
			return false
		if typeof(value[id]) != TYPE_ARRAY or value[id].size() != value_size:
			return false
	return true


static func _valid_players(states) -> bool:
	if typeof(states) != TYPE_DICTIONARY or states.size() > 2:
		return false
	for id in states.keys():
		if not integer(id, 1, 2000000000) or typeof(states[id]) != TYPE_ARRAY or states[id].size() != 13:
			return false
		var values: Array = states[id]
		if not _numbers(values, [0, 1, 2, 3, 4, 5, 6, 7, 9, 10, 11, 12]) or typeof(values[8]) != TYPE_BOOL:
			return false
	return true


static func _valid_enemies(states) -> bool:
	if not _entity_dictionary(states, 9):
		return false
	for id in states.keys():
		var values: Array = states[id]
		if typeof(values[0]) != TYPE_STRING or values[0].length() > 32:
			return false
		if not _numbers(values, [1, 2, 3, 4, 5, 6]) or typeof(values[7]) != TYPE_BOOL or typeof(values[8]) != TYPE_BOOL:
			return false
	return true


static func _valid_projectiles(states) -> bool:
	if not _entity_dictionary(states, 6):
		return false
	for id in states.keys():
		var values: Array = states[id]
		if typeof(values[0]) != TYPE_STRING or values[0].length() > 32 or typeof(values[4]) != TYPE_COLOR:
			return false
		if not _numbers(values, [1, 2, 3, 5]):
			return false
	return true


static func _valid_drops(states) -> bool:
	if not _entity_dictionary(states, 3):
		return false
	for id in states.keys():
		var values: Array = states[id]
		if not _numbers(values, [0, 1]) or typeof(values[2]) != TYPE_STRING or values[2].length() > 32:
			return false
	return true


static func _valid_kill_levels(value) -> bool:
	if typeof(value) != TYPE_DICTIONARY or value.size() > 32:
		return false
	for level in value.keys():
		if not integer(level, 1, 999) or not integer(value[level], 0, 2000000000):
			return false
	return true


static func valid_snapshot(packet) -> bool:
	if typeof(packet) != TYPE_DICTIONARY:
		return false
	if not integer(packet.get("tick"), 1, 2000000000):
		return false
	if not integer(packet.get("index"), 0, MAX_PACKETS - 1):
		return false
	if not integer(packet.get("count"), 1, MAX_PACKETS) or packet.index >= packet.count:
		return false
	for key in packet.keys():
		if not ["tick", "index", "count", "p", "e", "q", "b", "g", "d", "kills", "boss", "kl", "bk"].has(key):
			return false
	if packet.has("kl") and not _valid_kill_levels(packet.kl):
		return false
	if packet.has("bk") and not integer(packet.bk, 0, 2000000000):
		return false
	if packet.index == 0:
		if not packet.has("p") or not packet.has("kills") or not packet.has("boss"):
			return false
		if not integer(packet.kills, 0, 2000000000) or typeof(packet.boss) != TYPE_ARRAY:
			return false
		if not packet.boss.is_empty() and (packet.boss.size() != 2 or not _numbers(packet.boss, [0, 1])):
			return false
	if packet.has("p") and not _valid_players(packet.p):
		return false
	if packet.has("e") and not _valid_enemies(packet.e):
		return false
	if packet.has("q") and not _valid_projectiles(packet.q):
		return false
	var entities := 0
	for section in ["e", "q", "b", "g", "d"]:
		if packet.has(section):
			entities += packet[section].size()
	if entities > MAX_ENTITIES_PER_PACKET:
		return false
	if packet.has("b"):
		if not _entity_dictionary(packet.b, 3):
			return false
		for id in packet.b.keys():
			if not _numbers(packet.b[id], [0, 1, 2]):
				return false
	if packet.has("g"):
		if not _entity_dictionary(packet.g, 3):
			return false
		for id in packet.g.keys():
			if not _numbers(packet.g[id], [0, 1, 2]):
				return false
	if packet.has("d") and not _valid_drops(packet.d):
		return false
	return true


static func valid_roster(roster) -> bool:
	if typeof(roster) != TYPE_DICTIONARY or roster.size() < 1 or roster.size() > 2:
		return false
	for id in roster.keys():
		if not integer(id, 1, 2000000000) or typeof(roster[id]) != TYPE_DICTIONARY:
			return false
		var profile: Dictionary = roster[id]
		if typeof(profile.get("name")) != TYPE_STRING or profile.name.strip_edges().is_empty() or profile.name.length() > 16:
			return false
		if typeof(profile.get("char")) != TYPE_STRING or profile.char.length() > 32:
			return false
		if typeof(profile.get("skin")) != TYPE_STRING or profile.skin.length() > 32:
			return false
		if typeof(profile.get("ready")) != TYPE_BOOL:
			return false
		if not integer(profile.get("level", 1), 1, 999):
			return false
	return true


static func valid_difficulty(value) -> bool:
	return typeof(value) == TYPE_STRING and ["normal", "hard", "nightmare"].has(value)


static func _safe_variant(value, depth := 0) -> bool:
	if depth > 6:
		return false
	match typeof(value):
		TYPE_NIL, TYPE_BOOL, TYPE_COLOR:
			return true
		TYPE_INT, TYPE_FLOAT:
			return number(value)
		TYPE_STRING:
			return value.length() <= 160
		TYPE_ARRAY:
			if value.size() > 128:
				return false
			for item in value:
				if not _safe_variant(item, depth + 1):
					return false
			return true
		TYPE_DICTIONARY:
			if value.size() > 64:
				return false
			for key in value.keys():
				if typeof(key) != TYPE_STRING and typeof(key) != TYPE_INT:
					return false
				if not _safe_variant(value[key], depth + 1):
					return false
			return true
	return false


static func valid_combat_event(kind: String, data) -> bool:
	if not EVENT_FIELDS.has(kind) or typeof(data) != TYPE_DICTIONARY or not _safe_variant(data):
		return false
	for field in EVENT_FIELDS[kind]:
		if not data.has(field):
			return false
	return true


static func valid_choices(choices) -> bool:
	if typeof(choices) != TYPE_ARRAY or choices.size() < 1 or choices.size() > 3:
		return false
	for choice in choices:
		if typeof(choice) != TYPE_DICTIONARY or not _safe_variant(choice):
			return false
		var kind := String(choice.get("kind", ""))
		if not ["heal", "evo", "wlv", "wnew", "plv"].has(kind):
			return false
		if kind != "heal" and typeof(choice.get("id")) != TYPE_STRING:
			return false
		if kind == "evo" or kind == "wlv":
			if typeof(choice.get("w")) != TYPE_DICTIONARY or not number(choice.w.get("lv")):
				return false
	return true
