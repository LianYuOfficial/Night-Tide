extends Node
## 程序化音效：运行时合成 PCM，没有任何外部音频文件。

const RATE := 22050

var _players: Array[AudioStreamPlayer] = []
var _cache := {}
var _idx := 0
var _ready_done := false
# 高频触发音效的最小播放间隔（秒），避免连发时刷屏刺耳。
const _THROTTLE := {"hover": 0.06, "enemyshoot": 0.12}
var _last_ms := {}

# —— 局内背景音乐（assets/music/dream_*.ogg，源自 B 站梦核神曲合集）——
const MUSIC_VOLUME_DB := -14.0
# 音效 / 音乐默认音量（0-100），实际音量由设置页滑条覆盖并写入存档。
const DEFAULT_SFX_VOLUME := 80
const DEFAULT_MUSIC_VOLUME := 70
# 播放模式：loop 列表循环 / random 随机 / single 单曲循环。
const MUSIC_MODES := ["loop", "random", "single"]
# 曲目元信息：曲名与原作者为采集确认信息，作者为空表示待考。
const TRACK_INFO := {
	"dream_01": {"title": "Nop", "artist": "陈越龙", "origin": "EP 2020"},
	"dream_02": {"title": "Fallen Down", "artist": "Toby Fox", "origin": "Undertale OST"},
	"dream_03": {"title": "On Top", "artist": "", "origin": ""},
	"dream_04": {"title": "Green to Blue", "artist": "daniel.mp3", "origin": "Backroom - EP 2022"},
	"dream_05": {"title": "Yiang Yiang", "artist": "", "origin": ""},
	"dream_06": {"title": "Rise the Moon", "artist": "Liana Flores", "origin": "rises the moon"},
	"dream_07": {"title": "Aglow", "artist": "Karamel Kel", "origin": "Aglow 2021"},
	"dream_08": {"title": "Ficus", "artist": "WMD", "origin": "Ficus - Single 2020"},
	"dream_09": {"title": "Nice Boys", "artist": "TEMPOREX", "origin": ""},
	"dream_10": {"title": "Backroom", "artist": "", "origin": ""},
	"dream_11": {"title": "Hi", "artist": "", "origin": ""},
	"dream_12": {"title": "School Rooftop", "artist": "Hisohkah", "origin": "lo-fi"},
	"dream_13": {"title": "Dreamin", "artist": "Xori", "origin": ""},
	"dream_14": {"title": "7 Weeks & 3 Days", "artist": "yungatita", "origin": "bedroom pop"},
	"dream_15": {"title": "Are You Lost", "artist": "reggoN", "origin": ""},
	"dream_16": {"title": "24/7", "artist": "", "origin": ""},
	"dream_17": {"title": "Comfort Chain", "artist": "Instupendo", "origin": "2017"},
	"dream_18": {"title": "Six Forty Seven", "artist": "Instupendo", "origin": "2016"},
	"dream_19": {"title": "You Not the Same", "artist": "TileKid", "origin": "2021"},
	"dream_20": {"title": "Warm Nights", "artist": "Xori", "origin": "2022"},
}
var _music_player: AudioStreamPlayer
var _music_streams := {}


func init() -> void:
	if _ready_done:
		return
	_ready_done = true
	for i in 10:
		var p := AudioStreamPlayer.new()
		p.bus = "Master"
		add_child(p)
		_players.append(p)
	_build_library()
	_build_music()
	apply_volumes()


func enabled() -> bool:
	return bool(Save.data.get("sfx", true))


# ============================ 音量 ============================
# 音效音量：0-100 存档值换算成 0-1，滑条手动调节。
func sfx_volume() -> float:
	return clampf(float(Save.data.get("sfx_volume", DEFAULT_SFX_VOLUME)) / 100.0, 0.0, 1.0)


func music_volume() -> float:
	return clampf(float(Save.data.get("music_volume", DEFAULT_MUSIC_VOLUME)) / 100.0, 0.0, 1.0)


# 线性音量转分贝：0 直接静音，避免 log(0)。
func _volume_db(linear: float, base_db := 0.0) -> float:
	if linear <= 0.001:
		return -80.0
	return base_db + linear_to_db(linear)


# 把存档里的音量应用到所有播放器；滑条改动后立即调用即可实时听到变化。
func apply_volumes() -> void:
	var db := _volume_db(sfx_volume())
	for p in _players:
		if is_instance_valid(p):
			p.volume_db = db
	if _music_player != null:
		_music_player.volume_db = _volume_db(music_volume(), MUSIC_VOLUME_DB)


# 设置页滑条回调：写存档并立刻生效；0 视为静音。
func set_sfx_volume(percent: float) -> void:
	Save.data.sfx_volume = int(clampf(round(percent), 0.0, 100.0))
	apply_volumes()


func set_music_volume(percent: float) -> void:
	Save.data.music_volume = int(clampf(round(percent), 0.0, 100.0))
	apply_volumes()


func play(name: String) -> void:
	if not _ready_done or not enabled() or sfx_volume() <= 0.001:
		return
	if not _cache.has(name):
		return
	var min_gap := float(_THROTTLE.get(name, 0.0))
	if min_gap > 0.0:
		var now := Time.get_ticks_msec()
		if now - int(_last_ms.get(name, 0)) < int(min_gap * 1000.0):
			return
		_last_ms[name] = now
	var p := _players[_idx]
	_idx = (_idx + 1) % _players.size()
	p.stream = _cache[name]
	p.pitch_scale = randf_range(0.94, 1.06)
	p.play()


func start_run() -> void:
	play("click")


# ============================ 局内背景音乐 ============================
# 加载 assets/music 下的 ogg 曲目；缺失文件自动跳过，选择与播放模式持久化在存档里。
func _build_music() -> void:
	_music_player = AudioStreamPlayer.new()
	_music_player.volume_db = MUSIC_VOLUME_DB
	add_child(_music_player)
	_music_player.finished.connect(_on_music_finished)
	for id in TRACK_INFO.keys():
		var path := "res://assets/music/%s.ogg" % id
		if not ResourceLoader.exists(path):
			continue
		var stream = load(path)
		if stream is AudioStreamOggVorbis:
			stream.loop = false
			_music_streams[id] = stream


# 当前可用的曲目 id 列表（供设置页构建下拉项）。
func music_tracks() -> Array:
	return _music_streams.keys()


# 曲目详情：曲名 / 原作者 / 出处；作者为空表示待考。
func track_info(id: String) -> Dictionary:
	var info: Dictionary = TRACK_INFO.get(id, {})
	return {"title": String(info.get("title", id)), "artist": String(info.get("artist", "")),
		"origin": String(info.get("origin", ""))}


func _music_mode() -> String:
	var mode := String(Save.data.get("music_mode", "random"))
	return mode if MUSIC_MODES.has(mode) else "random"


func _music_choice() -> String:
	var ids := _music_streams.keys()
	if ids.is_empty():
		return ""
	var choice := String(Save.data.get("music", "auto"))
	if choice == "off":
		return ""
	if choice == "auto" or not _music_streams.has(choice):
		return String(ids[randi() % ids.size()]) if _music_mode() == "random" else String(ids[0])
	return choice


# 对局开始播放音乐：同一曲目继续播不打断，换曲目无缝切换。
func start_music() -> void:
	if _music_player == null:
		return
	var id := _music_choice()
	if id.is_empty():
		return
	_stream_choice(id)


func _stream_choice(id: String) -> void:
	var stream: AudioStream = _music_streams[id]
	stream.loop = _music_mode() == "single"
	if _music_player.stream == stream and _music_player.playing:
		return
	_music_player.stream = stream
	_music_player.play()


# 播放模式切换：更新当前曲目循环行为；单曲循环立即循环，其余播完自动切歌。
func set_music_mode(_mode: String) -> void:
	if _music_player == null or _music_player.stream == null:
		return
	_music_player.stream.loop = _music_mode() == "single"


# 播放完毕（列表循环/随机模式）自动接续下一首；单曲循环由流自身循环不触发此信号。
func _on_music_finished() -> void:
	if _music_player == null:
		return
	var ids := _music_streams.keys()
	if ids.is_empty() or _music_player.stream == null:
		return
	if _music_mode() == "single":
		return
	var current := ""
	for id in ids:
		if _music_streams[id] == _music_player.stream:
			current = id
	var next := ""
	if _music_mode() == "random":
		next = String(ids[randi() % ids.size()])
		if ids.size() > 1:
			while next == current:
				next = String(ids[randi() % ids.size()])
	else:
		var idx := ids.find(current)
		next = String(ids[(idx + 1) % ids.size()])
	_stream_choice(next)


func stop_music() -> void:
	if _music_player != null and _music_player.playing:
		_music_player.stop()


func _build_library() -> void:
	_cache["hit"] = _tone(520.0, 0.07, "square", 0.55, 0.16)
	_cache["kill"] = _tone(180.0, 0.09, "noise", 0.85, 0.20)
	_cache["shoot"] = _tone(760.0, 0.06, "saw", 0.25, 0.15)
	_cache["hurt"] = _tone(140.0, 0.22, "saw", 0.35, 0.30)
	_cache["coin"] = _tone(1180.0, 0.09, "square", 0.05, 0.16)
	_cache["dash"] = _tone(340.0, 0.14, "noise", 0.6, 0.18)
	_cache["pickup"] = _tone(920.0, 0.05, "square", 0.0, 0.12)
	_cache["levelup"] = _tone(660.0, 0.28, "square", 0.0, 0.20)
	_cache["evolve"] = _tone(420.0, 0.55, "saw", 0.15, 0.26)
	_cache["boss"] = _tone(90.0, 0.85, "saw", 0.30, 0.34)
	_cache["boom"] = _tone(120.0, 0.30, "noise", 0.95, 0.30)
	_cache["click"] = _tone(880.0, 0.04, "square", 0.0, 0.10)
	_cache["deny"] = _tone(150.0, 0.14, "square", 0.0, 0.18)
	_cache["dead"] = _tone(220.0, 0.65, "saw", 0.10, 0.30)
	# —— 战斗反馈 ——
	_cache["crit"] = _tone(1050.0, 0.06, "square", 0.10, 0.20)
	_cache["bossdie"] = _seq([[110.0, 0.18], [82.0, 0.22], [55.0, 0.34]], "saw", 0.50, 0.32)
	_cache["elite"] = _seq([[440.0, 0.12], [330.0, 0.18]], "square", 0.12, 0.26)
	_cache["bossfinal"] = _seq([[60.0, 0.30], [75.0, 0.30], [90.0, 0.55]], "saw", 0.35, 0.36)
	_cache["heal"] = _seq([[523.0, 0.08], [784.0, 0.13]], "sine", 0.0, 0.15)
	_cache["lowhp"] = _seq([[65.0, 0.10], [0.0, 0.11], [55.0, 0.14]], "sine", 0.10, 0.30)
	_cache["enemyshoot"] = _tone(300.0, 0.05, "saw", 0.20, 0.10)
	_cache["split"] = _tone(430.0, 0.05, "sine", 0.15, 0.14)
	# —— 大厅结算 ——
	_cache["win"] = _seq([[523.0, 0.11], [659.0, 0.11], [784.0, 0.11], [1047.0, 0.32]], "square", 0.0, 0.26)
	_cache["achieve"] = _seq([[1047.0, 0.09], [1319.0, 0.24]], "sine", 0.06, 0.22)
	_cache["milestone"] = _seq([[659.0, 0.08], [784.0, 0.08], [1047.0, 0.08], [1319.0, 0.30]], "square", 0.0, 0.24)
	_cache["hover"] = _tone(1400.0, 0.03, "sine", 0.0, 0.07)
	_cache["page"] = _tone(900.0, 0.18, "sine", 0.70, 0.12)
	_cache["toggle"] = _seq([[740.0, 0.04], [988.0, 0.05]], "square", 0.0, 0.12)
	# —— 局内功能 ——
	_cache["altar"] = _seq([[196.0, 0.20], [233.0, 0.20], [196.0, 0.30]], "sine", 0.25, 0.26)
	_cache["buy"] = _seq([[1319.0, 0.07], [1760.0, 0.20]], "square", 0.0, 0.18)


func _tone(freq: float, dur: float, kind: String, noise: float, vol: float) -> AudioStreamWAV:
	return _wav(_tone_bytes(freq, dur, kind, noise, vol))


# 音符序列合成：notes 为 [频率, 时长] 数组，频率 <= 0 表示静音间隔。
func _seq(notes: Array, kind: String, noise: float, vol: float) -> AudioStreamWAV:
	var bytes := PackedByteArray()
	for note in notes:
		var freq := float(note[0])
		var dur := float(note[1])
		if freq <= 0.0:
			var silence := PackedByteArray()
			silence.resize(int(RATE * dur) * 2)
			bytes.append_array(silence)
		else:
			bytes.append_array(_tone_bytes(freq, dur, kind, noise, vol))
	return _wav(bytes)


func _wav(bytes: PackedByteArray) -> AudioStreamWAV:
	var st := AudioStreamWAV.new()
	st.format = AudioStreamWAV.FORMAT_16_BITS
	st.mix_rate = RATE
	st.stereo = false
	st.data = bytes
	return st


func _tone_bytes(freq: float, dur: float, kind: String, noise: float, vol: float) -> PackedByteArray:
	var n := int(RATE * dur)
	var bytes := PackedByteArray()
	bytes.resize(n * 2)
	var phase := 0.0
	for i in n:
		var p := float(i) / float(n)
		var env: float = pow(1.0 - p, 1.8)
		phase += freq * (1.0 - p * 0.35) / float(RATE)
		var ph: float = phase * TAU
		var s := 0.0
		match kind:
			"square":
				s = 0.55 if sin(ph) >= 0.0 else -0.55
			"saw":
				s = fmod(phase, 1.0) * 2.0 - 1.0
			"noise":
				s = randf_range(-1.0, 1.0)
			_:
				s = sin(ph)
		s = s * (1.0 - noise) + randf_range(-1.0, 1.0) * noise
		var v := int(clampf(s * env * vol, -1.0, 1.0) * 32000.0)
		bytes.encode_s16(i * 2, v)
	return bytes
