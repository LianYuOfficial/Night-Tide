extends Node
## 本机多账号存档：原子写入、有效备份、损坏保留和版本迁移。

signal save_failed(message: String)
signal milestone_reached(difficulty: String, count: int, gold: int)
# 徽章解锁：一次性返回本次新解锁的徽章定义，供界面弹出提示。
signal badges_unlocked(items: Array)

const SAVE_VERSION := 9
const MAX_SAVE_BYTES := 4 * 1024 * 1024
const MAX_RECORDS := 300
const MAX_RESUMES := 20
const LANGUAGES := ["zh_CN", "zh_TW", "ja", "ko", "en", "vi"]
# 历史对战记录 CSV 的默认保存目录名。
const RECORDS_EXPORT_FOLDER := "历史对战记录"
# 成就里程碑：每完成 10 项一次性发放金币，每个里程碑只领一次。
const ACH_MILESTONES := [10, 20, 30, 40, 50]
const ACH_MILESTONE_GOLD := [300, 600, 1000, 1500, 2500]
# 局内音乐合法选择：off / auto / 曲目 dream_01..dream_20；播放模式 loop / random / single。
const MUSIC_CHOICES := ["off", "auto",
	"dream_01", "dream_02", "dream_03", "dream_04", "dream_05", "dream_06", "dream_07", "dream_08",
	"dream_09", "dream_10", "dream_11", "dream_12", "dream_13", "dream_14", "dream_15", "dream_16",
	"dream_17", "dream_18", "dream_19", "dream_20"]
const MUSIC_MODE_CHOICES := ["loop", "random", "single"]

var accounts_path := "user://accounts.json"
var legacy_path := "user://save.json"
var _catalog: Node = null

var data: Dictionary = {}
var current_name := ""
var accounts: Dictionary = {}
var startup_warning := ""
var last_save_error := ""
var read_only := false


func _ready() -> void:
	var guard = get_node_or_null("/root/InstanceGuard")
	if guard != null and guard.duplicate:
		return
	if _catalog == null:
		_catalog = get_node("/root/Data")
	if _catalog.get_parent() == null:
		add_child(_catalog)
	load_from_disk()


func _new_profile() -> Dictionary:
	return {
		"gold": 0,
		"best": 0.0,
		"best_kills": 0,
		"best_level": 1,
		"runs": 0,
		"chars": ["shadow"],
		"skins": ["classic"],
		"skin": "classic",
		"last_char": "shadow",
		"up": {},
		"sfx": true,
		# 手动音量档位（0-100）：音效与局内音乐各自独立。
		"sfx_volume": 80,
		"music_volume": 70,
		"language": "zh_CN",
		"difficulty": "normal",
		"records": [],
		"resumes": [],
		"total_kills": 0,
		"total_boss": 0,
		"total_minutes": 0,
		# 开局补给：携带中的补给 id，下一局开始时扣款生效。
		"supply": "",
		# 局内音乐：off 关闭 / auto 按播放模式自动 / dream_XX 指定曲目；music_mode 为播放模式。
		"music": "auto",
		"music_mode": "random",
		"challenge_wins": 0,
		# 已解锁徽章 id 列表：只增不减，解锁后永久保留。
		"badges": [],
		"ach": {
			"normal": {"index": 0, "progress": 0.0},
			"hard": {"index": 0, "progress": 0.0},
			"nightmare": {"index": 0, "progress": 0.0},
			"challenge": {"index": 0, "progress": 0.0},
		},
		"ach_milestones": {"normal": [], "hard": [], "nightmare": [], "challenge": []},
	}


func _safe_int(value, fallback: int, minimum: int, maximum: int) -> int:
	if typeof(value) != TYPE_INT and typeof(value) != TYPE_FLOAT:
		return fallback
	var number := float(value)
	if not is_finite(number):
		return fallback
	return clampi(int(number), minimum, maximum)


func _safe_float(value, fallback: float, minimum: float, maximum: float) -> float:
	if typeof(value) != TYPE_INT and typeof(value) != TYPE_FLOAT:
		return fallback
	var number := float(value)
	if not is_finite(number):
		return fallback
	return clampf(number, minimum, maximum)


func _valid_ids(raw, catalog: Dictionary, required: String) -> Array:
	var result: Array = [required]
	if typeof(raw) != TYPE_ARRAY:
		return result
	for value in raw:
		var id := String(value)
		if id != required and catalog.has(id) and not result.has(id):
			result.append(id)
		if result.size() >= 64:
			break
	return result


func _valid_difficulty(value) -> String:
	var diffs = _catalog.get("DIFFICULTIES") if _catalog != null else null
	var difficulty := String(value) if typeof(value) == TYPE_STRING else "normal"
	if typeof(diffs) == TYPE_DICTIONARY and diffs.has(difficulty):
		return difficulty
	return "normal"


# 徽章 id 白名单：丢弃旧档里已不存在的 id，保持解锁顺序。
func _normalise_badges(raw) -> Array:
	var result: Array = []
	if typeof(raw) != TYPE_ARRAY:
		return result
	for value in raw:
		var id := String(value)
		if not result.has(id) and _catalog.badge_exists(id):
			result.append(id)
		if result.size() >= 64:
			break
	return result


func _normalise_profile(raw) -> Dictionary:
	var profile := _new_profile()
	if typeof(raw) != TYPE_DICTIONARY:
		return profile
	for key in profile.keys():
		if raw.has(key):
			profile[key] = raw[key]
	profile.gold = _safe_int(profile.gold, 0, 0, 999999999)
	profile.best = _safe_float(profile.best, 0.0, 0.0, 315360000.0)
	profile.best_kills = _safe_int(profile.best_kills, 0, 0, 999999999)
	profile.best_level = _safe_int(profile.best_level, 1, 1, 9999)
	profile.runs = _safe_int(profile.runs, 0, 0, 999999999)
	profile.chars = _valid_ids(profile.chars, _catalog.CHARACTERS, "shadow")
	profile.skins = _valid_ids(profile.skins, _catalog.SKINS, "classic")
	if not profile.chars.has(profile.last_char):
		profile.last_char = "shadow"
	if not profile.skins.has(profile.skin):
		profile.skin = "classic"
	var upgrades: Dictionary = {}
	if typeof(profile.up) == TYPE_DICTIONARY:
		for meta in _catalog.META:
			if profile.up.has(meta.id):
				upgrades[meta.id] = _safe_int(profile.up[meta.id], 0, 0, int(meta.max))
	profile.up = upgrades
	profile.sfx = profile.sfx if typeof(profile.sfx) == TYPE_BOOL else true
	profile.sfx_volume = _safe_int(profile.sfx_volume, 80, 0, 100)
	profile.music_volume = _safe_int(profile.music_volume, 70, 0, 100)
	profile.language = String(profile.language) if LANGUAGES.has(String(profile.language)) else "zh_CN"
	profile.difficulty = _valid_difficulty(profile.difficulty)
	profile.records = _normalise_records(profile.records)
	var sum_kills := 0
	var sum_boss := 0
	var sum_minutes := 0
	for record in profile.records:
		sum_kills += int(record.kills)
		sum_minutes += int(record.minutes)
		if bool(record.boss):
			sum_boss += 1
	# 账号累计统计独立于历史记录保存：旧档首次读取时用现有记录补全。
	if not raw.has("total_kills"):
		profile.total_kills = sum_kills
	else:
		profile.total_kills = _safe_int(profile.total_kills, sum_kills, 0, 999999999)
	if not raw.has("total_boss"):
		profile.total_boss = sum_boss
	else:
		profile.total_boss = _safe_int(profile.total_boss, sum_boss, 0, 999999999)
	if not raw.has("total_minutes"):
		profile.total_minutes = sum_minutes
	else:
		profile.total_minutes = _safe_int(profile.total_minutes, sum_minutes, 0, 999999999)
	profile.resumes = _normalise_resumes(profile.resumes)
	if profile.resumes.is_empty():
		var legacy := _normalise_resume(raw.get("resume", {}))
		if not legacy.is_empty():
			profile.resumes = [legacy]
	# 携带中的补给必须是有效补给 id，否则清空。
	profile.supply = String(profile.supply) if _catalog.supply_valid(String(profile.supply)) else ""
	# 局内音乐选择必须是合法曲目 id，旧档或已废弃曲目回退 auto；模式非法值回退随机。
	var music_value := String(profile.music)
	if not MUSIC_CHOICES.has(music_value):
		music_value = "auto"
	profile.music = music_value
	profile.music_mode = String(profile.music_mode) if MUSIC_MODE_CHOICES.has(String(profile.music_mode)) else "random"
	profile.challenge_wins = _safe_int(profile.challenge_wins, 0, 0, 999999)
	profile.badges = _normalise_badges(profile.get("badges", []))
	profile.ach = _normalise_ach(profile.get("ach", {}))
	# 旧版只有一套成就进度，迁移到普通难度。
	if not raw.has("ach"):
		profile.ach.normal.index = _safe_int(raw.get("ach_index", 0), 0, 0, _catalog.ach_set("normal").size())
		profile.ach.normal.progress = _safe_float(raw.get("ach_progress", 0.0), 0.0, 0.0, 999999.0)
	var raw_milestones = raw.get("ach_milestones", null)
	if typeof(raw_milestones) == TYPE_ARRAY:
		profile.ach_milestones = {"normal": _normalise_milestones(raw_milestones), "hard": [], "nightmare": []}
	else:
		profile.ach_milestones = _normalise_milestone_map(profile.get("ach_milestones", {}))
	return profile


func _normalise_ach(raw) -> Dictionary:
	var result := {
		"normal": {"index": 0, "progress": 0.0},
		"hard": {"index": 0, "progress": 0.0},
		"nightmare": {"index": 0, "progress": 0.0},
		"challenge": {"index": 0, "progress": 0.0},
	}
	if typeof(raw) != TYPE_DICTIONARY:
		return result
	for id in result.keys():
		var entry = raw.get(id, null)
		if typeof(entry) != TYPE_DICTIONARY:
			continue
		var max_index: int = int(_catalog.ach_set(id).size())
		result[id].index = _safe_int(entry.get("index", 0), 0, 0, max_index)
		result[id].progress = _safe_float(entry.get("progress", 0.0), 0.0, 0.0, 999999.0)
	return result


func _normalise_milestone_map(raw) -> Dictionary:
	var result := {"normal": [], "hard": [], "nightmare": [], "challenge": []}
	if typeof(raw) != TYPE_DICTIONARY:
		return result
	for id in result.keys():
		result[id] = _normalise_milestones(raw.get(id, []))
	return result


func _normalise_milestones(raw) -> Array:
	var result: Array = []
	if typeof(raw) != TYPE_ARRAY:
		return result
	for value in raw:
		var count := _safe_int(value, 0, 0, 50)
		if ACH_MILESTONES.has(count) and not result.has(count):
			result.append(count)
	result.sort()
	return result


func _level_number(value) -> int:
	if typeof(value) == TYPE_INT or typeof(value) == TYPE_FLOAT:
		return _safe_int(value, 0, 0, 999)
	var text := String(value).strip_edges()
	if not text.is_valid_int():
		return 0
	return _safe_int(int(text), 0, 0, 999)


# 作战记录：总击杀、等级分布、BOSS 标识和分钟级耗时；击杀数始终等于等级分布之和。
func _normalise_record(raw) -> Dictionary:
	if typeof(raw) != TYPE_DICTIONARY:
		return {}
	var levels: Dictionary = {}
	var raw_levels = raw.get("levels", {})
	if typeof(raw_levels) == TYPE_DICTIONARY:
		for key in raw_levels.keys():
			var level := _level_number(key)
			var count := _safe_int(raw_levels[key], 0, 0, 999999999)
			if level < 1 or count <= 0:
				continue
			levels[level] = int(levels.get(level, 0)) + count
	var kills := _safe_int(raw.get("kills"), 0, 0, 999999999)
	var summed := 0
	for level in levels.keys():
		summed += int(levels[level])
	if levels.is_empty() and kills > 0:
		levels = {1: kills}
		summed = kills
	elif summed < kills:
		levels[1] = int(levels.get(1, 0)) + (kills - summed)
		summed = kills
	return {
		"at": _safe_int(raw.get("at"), 0, 0, 99999999999),
		"minutes": _safe_int(raw.get("minutes"), 0, 0, 1000000),
		"kills": maxi(kills, summed),
		"levels": levels,
		"boss": raw.get("boss") if typeof(raw.get("boss")) == TYPE_BOOL else false,
		"win": raw.get("win") if typeof(raw.get("win")) == TYPE_BOOL else false,
		"difficulty": _valid_difficulty(raw.get("difficulty", "normal")),
		"goals": _safe_int(raw.get("goals"), 0, 0, 99),
		"resumable": raw.get("resumable") if typeof(raw.get("resumable")) == TYPE_BOOL else false,
	}


func _normalise_records(raw) -> Array:
	var records: Array = []
	if typeof(raw) != TYPE_ARRAY:
		return records
	for item in raw:
		var record := _normalise_record(item)
		if record.is_empty() or int(record.at) <= 0:
			continue
		records.append(record)
	if records.size() > MAX_RECORDS:
		records = records.slice(records.size() - MAX_RECORDS)
	return records


# 未完成对战的续战快照：只校验外层结构，具体字段由 game.setup_resume 安全读取。
func _normalise_resume(raw) -> Dictionary:
	if typeof(raw) != TYPE_DICTIONARY:
		return {}
	var snapshot = raw.get("snapshot", {})
	if typeof(snapshot) != TYPE_DICTIONARY or snapshot.is_empty():
		return {}
	return {
		"record_at": _safe_int(raw.get("record_at", 0), 0, 0, 99999999999),
		"snapshot": snapshot,
	}


# 续战存档：每个中途退出的对局各占一个槽位，可分别继续或删除。
func _normalise_resumes(raw) -> Array:
	var result: Array = []
	if typeof(raw) != TYPE_ARRAY:
		return result
	var seen := {}
	for item in raw:
		var entry := _normalise_resume(item)
		if entry.is_empty():
			continue
		var at := int(entry.record_at)
		if seen.has(at):
			continue
		seen[at] = true
		result.append(entry)
	if result.size() > MAX_RESUMES:
		result = result.slice(result.size() - MAX_RESUMES)
	return result


func _resume_entries() -> Array:
	var entries = data.get("resumes", [])
	return entries if typeof(entries) == TYPE_ARRAY else []


func _has_resume_at(record_at: int) -> bool:
	for entry in _resume_entries():
		if int(entry.get("record_at", 0)) == record_at:
			return true
	return false


func has_resume() -> bool:
	return not _resume_entries().is_empty()


func resume_count() -> int:
	return _resume_entries().size()


func latest_resume_at() -> int:
	var entries := _resume_entries()
	return int(entries[entries.size() - 1].get("record_at", 0)) if not entries.is_empty() else 0


func peek_resume_at(record_at: int) -> Dictionary:
	for entry in _resume_entries():
		if int(entry.get("record_at", 0)) == record_at:
			var snapshot = entry.get("snapshot", {})
			return snapshot.duplicate(true) if typeof(snapshot) == TYPE_DICTIONARY else {}
	return {}


func peek_resume() -> Dictionary:
	return peek_resume_at(latest_resume_at())


# 主动退出且存活时调用：追加一条可继续的记录与对应快照，返回记录时间戳。
func save_resume(snapshot: Dictionary, record: Dictionary) -> int:
	if snapshot.is_empty():
		return 0
	var entry := record.duplicate(true)
	entry["resumable"] = true
	var at := _safe_int(entry.get("at", 0), 0, 0, 99999999999)
	if at <= 0:
		at = int(Time.get_unix_time_from_system())
	while _has_resume_at(at):
		at += 1
	entry["at"] = at
	var added := add_battle_record(entry)
	if added.is_empty():
		return 0
	var entries := _resume_entries()
	entries.append({"record_at": int(added.at), "snapshot": snapshot.duplicate(true)})
	if entries.size() > MAX_RESUMES:
		var dropped: Dictionary = entries[0]
		entries = entries.slice(entries.size() - MAX_RESUMES)
		_remove_resumable_record(int(dropped.get("record_at", 0)))
	data.resumes = entries
	return int(added.at)


# 只删除指定续战存档，不影响其它槽位与历史记录。
func delete_resume(record_at: int) -> bool:
	var kept: Array = []
	var found := false
	for entry in _resume_entries():
		if int(entry.get("record_at", 0)) == record_at:
			found = true
		else:
			kept.append(entry)
	if not found:
		return false
	data.resumes = kept
	_remove_resumable_record(record_at)
	return true


# 清除历史作战：保留所有可继续的续战存档及其记录。
func clear_history() -> int:
	var kept: Array = []
	var removed := 0
	for record in data.get("records", []):
		if typeof(record) == TYPE_DICTIONARY and bool(record.get("resumable", false)) \
				and _has_resume_at(int(record.get("at", 0))):
			kept.append(record)
		else:
			removed += 1
	data.records = kept
	return removed


func clear_resume() -> void:
	data.resumes = []
	_remove_resumable_records()


func _ach_state(difficulty: String) -> Dictionary:
	var id := difficulty if _catalog.DIFFICULTY_ORDER.has(difficulty) else "normal"
	var map: Dictionary = data.get("ach", {})
	var state = map.get(id, null)
	if typeof(state) != TYPE_DICTIONARY:
		return {"index": 0, "progress": 0.0}
	return state


func achievement_completed_count(difficulty := "normal") -> int:
	var max_index: int = int(_catalog.ach_set(difficulty).size())
	return clampi(int(_ach_state(difficulty).get("index", 0)), 0, max_index)


func achievement_active(difficulty := "normal") -> Dictionary:
	var index := achievement_completed_count(difficulty)
	var set: Array = _catalog.ach_set(difficulty)
	if index >= set.size():
		return {}
	return set[index]


func achievement_active_progress(difficulty := "normal") -> float:
	return maxf(0.0, float(_ach_state(difficulty).get("progress", 0.0)))


# 局内检查：按本局难度推进对应成就链；sum 类累加增量，best 类取本局最佳。
func progress_achievements(difficulty: String, metrics: Dictionary, deltas: Dictionary) -> Array:
	var unlocked: Array = []
	var set: Array = _catalog.ach_set(difficulty)
	var index := achievement_completed_count(difficulty)
	var progress := achievement_active_progress(difficulty)
	var guard := 0
	while index < set.size() and guard < 60:
		guard += 1
		var achievement: Dictionary = set[index]
		var kind := String(achievement.kind)
		var target := maxf(1.0, float(achievement.target))
		var best: bool = _catalog.ach_best(kind)
		if best:
			progress = maxf(progress, float(metrics.get(kind, 0.0)))
		else:
			progress += maxf(0.0, float(deltas.get(kind, 0.0)))
		if progress < target:
			break
		if best:
			progress = 0.0
		else:
			progress = maxf(0.0, progress - target)
		var reward: int = int(_catalog.ach_reward(index))
		data.gold = int(data.gold) + reward
		index += 1
		unlocked.append({"index": index - 1, "name": _catalog.ach_name(achievement), "gold": reward, "difficulty": difficulty})
		if best:
			break
	_ach_state(difficulty).index = index
	_ach_state(difficulty).progress = progress
	_check_milestones(difficulty, index)
	# 成就数量本身也是徽章条件（功勋系列）。
	refresh_badges()
	return unlocked


# 跨过里程碑时一次性发放金币；每个难度各自记录，旧档首次触发时补发已跨过的档位。
func _check_milestones(difficulty: String, done: int) -> void:
	var map: Dictionary = data.get("ach_milestones", {})
	var id := difficulty if map.has(difficulty) else "normal"
	var claimed: Array = map.get(id, [])
	var changed := false
	for i in ACH_MILESTONES.size():
		var need: int = ACH_MILESTONES[i]
		if done < need or claimed.has(need):
			continue
		var gold: int = ACH_MILESTONE_GOLD[i]
		claimed.append(need)
		data.gold = int(data.gold) + gold
		changed = true
		milestone_reached.emit(id, need, gold)
	if changed:
		claimed.sort()
		map[id] = claimed
		data.ach_milestones = map


func milestone_claimed(difficulty: String, count: int) -> bool:
	var map: Dictionary = data.get("ach_milestones", {})
	return (map.get(difficulty, []) as Array).has(count)


func milestone_gold(count: int) -> int:
	var index := ACH_MILESTONES.find(count)
	return int(ACH_MILESTONE_GOLD[index]) if index >= 0 else 0


func _remove_resumable_records() -> void:
	var kept: Array = []
	for record in data.get("records", []):
		if typeof(record) == TYPE_DICTIONARY and not bool(record.get("resumable", false)):
			kept.append(record)
	data.records = kept


func _remove_resumable_record(record_at: int) -> void:
	var kept: Array = []
	for record in data.get("records", []):
		if typeof(record) == TYPE_DICTIONARY and int(record.get("at", 0)) == record_at \
				and bool(record.get("resumable", false)):
			continue
		kept.append(record)
	data.records = kept


func _read_text(path: String) -> String:
	if not FileAccess.file_exists(path):
		return ""
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null or file.get_length() > MAX_SAVE_BYTES:
		return ""
	var raw := file.get_as_text()
	file.close()
	return raw


func _read_json(path: String):
	var raw := _read_text(path)
	if raw.is_empty():
		return null
	var parser := JSON.new()
	if parser.parse(raw) != OK:
		return null
	return parser.data


func _read_payload(path: String) -> Dictionary:
	var parsed = _read_json(path)
	if typeof(parsed) != TYPE_DICTIONARY:
		return {}
	if typeof(parsed.get("accounts")) != TYPE_DICTIONARY or typeof(parsed.get("current")) != TYPE_STRING:
		return {}
	if _safe_int(parsed.get("version"), 0, 0, 999999) < 1:
		return {}
	return parsed


func _backup_path() -> String:
	return accounts_path + ".bak"


func _corrupt_path() -> String:
	return accounts_path + ".corrupt"


func _atomic_write(path: String, text: String) -> Error:
	var temp_path := path + ".tmp"
	var file := FileAccess.open(temp_path, FileAccess.WRITE)
	if file == null:
		return FileAccess.get_open_error()
	file.store_string(text)
	file.flush()
	var error := file.get_error()
	file.close()
	if error != OK:
		return error
	return DirAccess.rename_absolute(ProjectSettings.globalize_path(temp_path), ProjectSettings.globalize_path(path))


func _preserve_corrupt_file() -> void:
	if not FileAccess.file_exists(accounts_path):
		return
	var target := ProjectSettings.globalize_path(_corrupt_path())
	if FileAccess.file_exists(_corrupt_path()):
		DirAccess.remove_absolute(target)
	DirAccess.copy_absolute(ProjectSettings.globalize_path(accounts_path), target)


func _warn_startup(message: String) -> void:
	startup_warning = message


func _load_accounts(payload: Dictionary) -> void:
	var stored: Dictionary = payload.accounts
	for key in stored.keys():
		var account_name := String(key).strip_edges().substr(0, 16)
		if account_name.is_empty() or not _find_account(account_name).is_empty():
			continue
		accounts[account_name] = _normalise_profile(stored[key])
	current_name = String(payload.current)


func load_from_disk() -> void:
	accounts.clear()
	current_name = ""
	startup_warning = ""
	last_save_error = ""
	read_only = false
	var loaded := false
	var needs_migration := false

	var payload := _read_payload(accounts_path)
	if not payload.is_empty():
		loaded = true
	else:
		var main_existed := FileAccess.file_exists(accounts_path)
		if main_existed:
			_preserve_corrupt_file()
		payload = _read_payload(_backup_path())
		if not payload.is_empty():
			loaded = true
			_warn_startup("主存档无法读取，已从有效备份恢复；原文件已保留")

	if loaded:
		var version := _safe_int(payload.get("version"), 1, 1, 999999)
		read_only = version > SAVE_VERSION
		needs_migration = version < SAVE_VERSION
		if read_only:
			_warn_startup("存档由更新版本创建，本次运行不会覆盖该文件")
		_load_accounts(payload)

	if accounts.is_empty() and not read_only and not loaded:
		# 仅当完全没有账号存档（全新玩家或旧版单存档）时才迁移旧档。
		# 账号文件有效但账号列表为空，说明玩家已主动注销全部账号，不得再自动创建默认玩家。
		var legacy = _read_json(legacy_path)
		if typeof(legacy) == TYPE_DICTIONARY and not legacy.is_empty():
			accounts["默认玩家"] = _normalise_profile(legacy)
			current_name = "默认玩家"
			needs_migration = true
		if startup_warning.is_empty() and FileAccess.file_exists(_corrupt_path()):
			_warn_startup("存档无法读取，已保留损坏文件并创建默认数据")

	if accounts.is_empty():
		data = _new_profile()
		current_name = ""
	else:
		if not accounts.has(current_name):
			current_name = String(accounts.keys()[0])
		data = accounts[current_name]
	if needs_migration and not read_only:
		save_to_disk()


func _fail_save(message: String) -> bool:
	last_save_error = message
	save_failed.emit(message)
	return false


func save_to_disk() -> bool:
	last_save_error = ""
	if read_only:
		return _fail_save("存档由更新版本创建，本次运行不会覆盖该文件")
	if not current_name.is_empty():
		data = _normalise_profile(data)
		accounts[current_name] = data
	var payload := {
		"version": SAVE_VERSION,
		"current": current_name,
		"accounts": accounts,
	}
	var previous := _read_text(accounts_path)
	if not previous.is_empty() and not _read_payload(accounts_path).is_empty():
		var backup_error := _atomic_write(_backup_path(), previous)
		if backup_error != OK:
			return _fail_save("存档保存失败：无法更新备份，请检查磁盘空间和写入权限")
	var error := _atomic_write(accounts_path, JSON.stringify(payload, "\t"))
	if error != OK:
		return _fail_save("存档保存失败：无法写入主文件，请检查磁盘空间和写入权限")
	return true


func _find_account(name: String) -> String:
	var folded := name.to_lower()
	for existing in accounts.keys():
		if String(existing).to_lower() == folded:
			return String(existing)
	return ""


func has_account() -> bool:
	return not current_name.is_empty()


func account_names() -> Array:
	var names := accounts.keys()
	names.sort()
	return names


func register_account(raw_name: String) -> Dictionary:
	var account_name := raw_name.strip_edges()
	if account_name.is_empty():
		return {"ok": false, "error": "请输入账号名字"}
	if account_name.length() > 16:
		return {"ok": false, "error": "账号名字最多 16 个字符"}
	if not _find_account(account_name).is_empty():
		return {"ok": false, "error": "本机已有同名账号，请直接登录或换个名字"}

	accounts[account_name] = _new_profile()
	current_name = account_name
	data = accounts[account_name]
	save_to_disk()
	return {"ok": true, "error": ""}


# 重命名账号：本机已存在同名账号（不区分大小写）时拒绝。
func rename_account(account_name: String, raw_new_name: String) -> Dictionary:
	var target := _find_account(account_name)
	if target.is_empty():
		return {"ok": false, "error": "找不到这个账号"}
	var new_name := raw_new_name.strip_edges()
	if new_name.is_empty():
		return {"ok": false, "error": "请输入新的账号名字"}
	if new_name.length() > 16:
		return {"ok": false, "error": "账号名字最多 16 个字符"}
	var existing := _find_account(new_name)
	if not existing.is_empty():
		if existing == target:
			return {"ok": false, "error": "新名字与当前账号相同"}
		return {"ok": false, "error": "本机已有同名账号，请换一个名字"}
	var profile: Dictionary = accounts[target]
	accounts.erase(target)
	accounts[new_name] = profile
	if current_name == target:
		current_name = new_name
		data = accounts[new_name]
	save_to_disk()
	return {"ok": true, "error": "", "name": new_name}


func switch_account(raw_name: String) -> bool:
	var account_name := _find_account(raw_name.strip_edges())
	if account_name.is_empty():
		return false
	current_name = account_name
	data = accounts[account_name]
	save_to_disk()
	return true


func add_run(gold_gain: int, survived: float, kills: int, level := 1, record: Dictionary = {}) -> void:
	data.gold = int(data.gold) + gold_gain
	if survived > float(data.best):
		data.best = survived
	if kills > int(data.best_kills):
		data.best_kills = kills
	if level > int(data.best_level):
		data.best_level = level
	data.runs = int(data.runs) + 1
	data.total_kills = int(data.get("total_kills", 0)) + maxi(0, kills)
	if not record.is_empty():
		data.total_minutes = int(data.get("total_minutes", 0)) + maxi(0, int(record.get("minutes", 0)))
		if bool(record.get("boss", false)):
			data.total_boss = int(data.get("total_boss", 0)) + 1
		add_battle_record(record)
	refresh_badges()


# 账号累计统计：不受清除历史影响。
func lifetime_stats() -> Dictionary:
	var runs := maxi(0, int(data.get("runs", 0)))
	return {
		"kills": int(data.get("total_kills", 0)),
		"boss": int(data.get("total_boss", 0)),
		"average": int(round(float(data.get("total_minutes", 0)) / float(runs))) if runs > 0 else 0,
	}


# ============================ 徽章 ============================
# 徽章进度：全部从账号统计与历史记录推导，不额外维护计数器。
func badge_metrics() -> Dictionary:
	var wins := 0
	var hard_wins := 0
	var nightmare_wins := 0
	var boss_wins := 0
	var max_goals := 0
	for record in data.get("records", []):
		max_goals = maxi(max_goals, int(record.get("goals", 0)))
		if not bool(record.get("win", false)):
			continue
		wins += 1
		match String(record.get("difficulty", "normal")):
			"hard":
				hard_wins += 1
			"nightmare":
				hard_wins += 1
				nightmare_wins += 1
			"boss":
				boss_wins += 1
	var ach_total := 0
	for difficulty in _catalog.DIFFICULTY_ORDER:
		ach_total += achievement_completed_count(String(difficulty))
	var meta_levels := 0
	var ups: Dictionary = data.get("up", {})
	for key in ups.keys():
		meta_levels += int(ups[key])
	return {
		"kills": int(data.get("total_kills", 0)),
		"best_kills": int(data.get("best_kills", 0)),
		"level": int(data.get("best_level", 1)),
		"survive": int(float(data.get("best", 0.0)) / 60.0),
		"boss": int(data.get("total_boss", 0)),
		"wins": wins,
		"runs": int(data.get("runs", 0)),
		"minutes": int(data.get("total_minutes", 0)),
		"challenge": int(data.get("challenge_wins", 0)),
		"chars": Array(data.get("chars", [])).size(),
		"skins": Array(data.get("skins", [])).size(),
		"ach": ach_total,
		"goals": max_goals,
		"meta": meta_levels,
		"hard_win": hard_wins,
		"nightmare_win": nightmare_wins,
		"boss_win": boss_wins,
	}


func badge_owned(id: String) -> bool:
	return data.get("badges", []).has(id)


func badge_progress(badge: Dictionary) -> int:
	return int(badge_metrics().get(_catalog.badge_metric(badge), 0))


func badge_unlocked_count() -> int:
	return data.get("badges", []).size()


# 逐项比对徽章条件，把新达成的写入存档并广播一次；同一帧多项达成会合并成一次提示。
func refresh_badges() -> Array:
	if data.is_empty():
		return []
	var owned: Array = data.get("badges", [])
	var metrics := badge_metrics()
	var fresh: Array = []
	for badge in _catalog.BADGES:
		var id := String(badge.id)
		if owned.has(id):
			continue
		var value := int(metrics.get(_catalog.badge_metric(badge), 0))
		if value >= int(badge.target):
			owned.append(id)
			fresh.append(badge)
	if not fresh.is_empty():
		data.badges = owned
		badges_unlocked.emit(fresh)
	return fresh


func add_battle_record(record: Dictionary) -> Dictionary:
	var entry := _normalise_record(record)
	if entry.is_empty():
		return {}
	if int(entry.at) <= 0:
		entry.at = int(Time.get_unix_time_from_system())
	var records: Array = data.get("records", [])
	records.append(entry)
	if records.size() > MAX_RECORDS:
		records = records.slice(records.size() - MAX_RECORDS)
	data.records = records
	return entry


# 查询条件：since（起始时间戳）、boss（all/yes/no）、min_minutes、max_minutes；结果按时间倒序。
func query_records(filter: Dictionary = {}) -> Array:
	var since := _safe_int(filter.get("since", 0), 0, 0, 99999999999)
	var boss_mode := String(filter.get("boss", "all"))
	var min_minutes := _safe_int(filter.get("min_minutes", 0), 0, 0, 1000000)
	var has_max := filter.has("max_minutes")
	var max_minutes := _safe_int(filter.get("max_minutes", 1000000), 0, 0, 1000000)
	var result: Array = []
	for record in data.get("records", []):
		if int(record.at) < since:
			continue
		if boss_mode == "yes" and not bool(record.boss):
			continue
		if boss_mode == "no" and bool(record.boss):
			continue
		var minutes := int(record.minutes)
		if minutes < min_minutes:
			continue
		if has_max and minutes > max_minutes:
			continue
		result.append(record)
	result.sort_custom(func(a, b): return int(a.at) > int(b.at))
	return result


# 历史对战记录的默认保存目录：编辑器下用项目目录；成品 exe 优先落到工程源码目录。
func records_export_dir() -> String:
	if OS.has_feature("editor"):
		return ProjectSettings.globalize_path("res://").path_join(RECORDS_EXPORT_FOLDER)
	var exe_dir := OS.get_executable_path().get_base_dir()
	# exe 在根目录 executables/ 下，源码工程在根目录 source_code/ 下。
	for candidate in [exe_dir.path_join("血月潮生-godot"), exe_dir.get_base_dir().path_join("source_code").path_join("血月潮生-godot")]:
		if DirAccess.dir_exists_absolute(candidate):
			return candidate.path_join(RECORDS_EXPORT_FOLDER)
	return exe_dir.path_join(RECORDS_EXPORT_FOLDER)


func ensure_records_export_dir() -> String:
	var dir := records_export_dir()
	DirAccess.make_dir_recursive_absolute(dir)
	return dir


# 在资源管理器里打开导出目录，方便玩家直接看到 CSV 存在哪里。
func open_records_export_dir() -> Dictionary:
	var dir := ensure_records_export_dir()
	var err := OS.shell_open(dir)
	if err != OK:
		return {"ok": false, "path": dir, "error": "无法打开导出文件夹"}
	return {"ok": true, "path": dir, "error": ""}


func export_records_csv(path := "") -> Dictionary:
	var target := path
	if target.is_empty():
		var stamp := Time.get_datetime_string_from_system().replace(":", "-").replace(" ", "_")
		target = ensure_records_export_dir().path_join("battle_records_%s.csv" % stamp)
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(target.get_base_dir()))
	var records := query_records()
	if records.is_empty():
		return {"ok": false, "error": "当前没有可导出的记录", "path": "", "count": 0}
	var file := FileAccess.open(target, FileAccess.WRITE)
	if file == null:
		return {"ok": false, "error": "导出失败：无法写入文件", "path": "", "count": 0}
	file.store_string("\ufeff")
	file.store_line("time,kills,minutes,boss_killed,level_detail,win,difficulty,goals")
	for record in records:
		var detail: Array = []
		var levels: Dictionary = record.levels
		var keys := levels.keys()
		keys.sort()
		for level in keys:
			detail.append("Lv%d:%d" % [int(level), int(levels[level])])
		var moment := Time.get_datetime_dict_from_unix_time(int(record.at))
		var stamp := "%04d-%02d-%02d %02d:%02d:%02d" % [int(moment.year), int(moment.month), int(moment.day),
			int(moment.hour), int(moment.minute), int(moment.second)]
		file.store_line("%s,%d,%d,%s,%s,%s,%s,%d" % [stamp, int(record.kills), int(record.minutes),
			"yes" if bool(record.boss) else "no", " ".join(PackedStringArray(detail)),
			"yes" if bool(record.get("win", false)) else "no", String(record.get("difficulty", "normal")),
			int(record.get("goals", 0))])
	file.close()
	return {"ok": true, "error": "", "path": ProjectSettings.globalize_path(target), "count": records.size()}


func delete_current_account(confirmation: String) -> Dictionary:
	return delete_account(current_name, confirmation)


# 注销指定账号：与当前登录账号无关，删的就是传入的这个账号。
func delete_account(account_name: String, confirmation: String) -> Dictionary:
	var locale = get_node_or_null("/root/Locale")
	var expected: String = locale.t("确认注销") if locale != null else "确认注销"
	if confirmation != expected:
		return {"ok": false, "error": "请输入完整的“确认注销”"}
	if account_name.is_empty() or not accounts.has(account_name):
		return {"ok": false, "error": "找不到这个账号"}

	var was_current := account_name == current_name
	accounts.erase(account_name)
	if accounts.is_empty():
		# 删掉最后一个账号后回到首次进入状态，必须重新注册才能开始。
		current_name = ""
		data = _new_profile()
	elif was_current:
		current_name = String(account_names()[0])
		data = accounts[current_name]
	else:
		data = accounts[current_name]
	save_to_disk()
	return {"ok": true, "error": ""}


func is_unlocked(id: String) -> bool:
	return data.chars.has(id)


func up_level(id: String) -> int:
	return int(data.up.get(id, 0))
