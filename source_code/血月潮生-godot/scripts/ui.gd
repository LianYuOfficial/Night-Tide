extends CanvasLayer
## 界面：大厅 / 商店 / HUD / 升级三选一 / 暂停 / 结算。全部用代码搭 Control。

signal start_pressed
signal choice_pressed(index: int)
signal reroll_pressed
signal resume_pressed
signal quit_to_hub_pressed
signal retry_pressed
signal hub_pressed
signal unlock_requested(id: String)
signal meta_buy_requested(id: String)
signal supply_selected(id: String)
signal altar_buy_requested(id: String)
signal select_char_requested(id: String)
signal difficulty_changed(id: String)
signal sfx_toggled(on: bool)
signal music_change_requested(id: String)
signal music_mode_change_requested(mode: String)
signal account_register_requested(account_name: String)
signal account_login_requested(account_name: String)
signal account_delete_requested(account_name: String, confirmation: String)
signal account_rename_requested(account_name: String, new_name: String)
signal skin_requested(id: String)
signal battle_records_export_requested
signal records_export_open_requested
signal history_clear_requested
signal resume_delete_requested(record_at: int)
signal resume_run_requested(record_at: int)
signal lan_host_requested
signal lan_join_requested(address: String)
signal lan_leave_requested
signal lan_ready_requested(ready: bool)
signal lan_difficulty_requested(id: String)
signal lan_char_requested(id: String)
signal lan_start_requested
signal disconnect_confirmed
signal lan_exit_confirmed
signal lan_pause_toggled(paused: bool)
signal language_change_requested(code: String)
signal quit_game_pressed

const Tokens := preload("res://scripts/ui_tokens.gd")
var C_LINE := Tokens.LINE
# 侧边提示条的默认水平位置（贴屏幕右下角，右侧留 18px 安全边距）。
const TOAST_REST_LEFT := -318.0
const TOAST_REST_RIGHT := -18.0
const PAGE_ENTER_TIME := 0.24
const PAGE_EXIT_TIME := 0.16
const BUTTON_HOVER_TIME := 0.16
const BUTTON_PRESS_TIME := 0.08
const SkinPreview := preload("res://scripts/skin_preview.gd")
const RecordsBackdrop := preload("res://scripts/records_backdrop.gd")
const AchievementIcon := preload("res://scripts/achievement_icon.gd")
const BadgeBackdrop := preload("res://scripts/badge_backdrop.gd")
const ResultFrame := preload("res://scripts/result_frame.gd")
const AltarIcons := {
	"altar": preload("res://assets/icons/altar/altar.png"),
	"heal": preload("res://assets/icons/altar/heal.png"),
	"reroll": preload("res://assets/icons/altar/reroll.png"),
	"buff": preload("res://assets/icons/altar/buff.png"),
	"revive": preload("res://assets/icons/altar/revive.png"),
}
const GameConsts := preload("res://scripts/game.gd")
const BgHome := preload("res://assets/backgrounds/home_bg.jpg")
const BgLan := preload("res://assets/backgrounds/lan_bg.jpg")
const BgAchievements := preload("res://assets/backgrounds/achievements_bg.jpg")
const BgRecords := preload("res://assets/backgrounds/records_bg.jpg")
const BgSettings := preload("res://assets/backgrounds/settings_bg.jpg")
const BgCodex := preload("res://assets/backgrounds/codex_bg.jpg")
const BgSkins := preload("res://assets/backgrounds/skins_bg.jpg")

# 图鉴技能图标：键与 Data.WEAPONS / Data.PASSIVE 的 id 一致。
# 统一使用无压缩的 PNG 版本，避免 JPEG 在大色块边缘留下锯齿与色晕。
const SkillIcons := {
	"blade": preload("res://assets/icons/skills/blade.png"),
	"spark": preload("res://assets/icons/skills/spark.png"),
	"thunder": preload("res://assets/icons/skills/thunder.png"),
	"boomerang": preload("res://assets/icons/skills/boomerang.png"),
	"orbit": preload("res://assets/icons/skills/orbit.png"),
	"missile": preload("res://assets/icons/skills/missile.png"),
	"might": preload("res://assets/icons/skills/might.png"),
	"haste": preload("res://assets/icons/skills/haste.png"),
	"reach": preload("res://assets/icons/skills/reach.png"),
	"boots": preload("res://assets/icons/skills/boots.png"),
	"vital": preload("res://assets/icons/skills/vital.png"),
	"armor": preload("res://assets/icons/skills/armor.png"),
	"magnet": preload("res://assets/icons/skills/magnet.png"),
	"crit": preload("res://assets/icons/skills/crit.png"),
	"critdmg": preload("res://assets/icons/skills/critdmg.png"),
	"regen": preload("res://assets/icons/skills/regen.png"),
	"luck": preload("res://assets/icons/skills/luck.png"),
}

# 图鉴敌人图标：与 Data.ENEMIES 的 id 一致，复用局内怪物素材。
const MonsterIcons := {
	"crawler": preload("res://assets/icons/monsters/crawler.png"),
	"runner": preload("res://assets/icons/monsters/runner.png"),
	"shooter": preload("res://assets/icons/monsters/shooter.png"),
	"splitter": preload("res://assets/icons/monsters/splitter.png"),
	"tank": preload("res://assets/icons/monsters/tank.png"),
	"brute": preload("res://assets/icons/monsters/brute.png"),
}

# BOSS 素材与图鉴怪物总览图。
const BossIcons := {
	"colossus": preload("res://assets/icons/monsters/boss_colossus.png"),
	"bloodmoon": preload("res://assets/icons/monsters/boss_bloodmoon.png"),
}
const MonsterBanner := preload("res://assets/ui/monster_banner.jpg")

var C_BLOOD := Tokens.BLOOD
var C_CYAN := Tokens.CYAN
var C_GOLD := Tokens.GOLD
var C_GREEN := Tokens.GREEN
var C_VIOLET := Tokens.VIOLET
var C_TEXT := Tokens.TEXT
var C_DIM := Tokens.DIM
var C_HINT := Tokens.HINT
# 标题粗体：与正文字体同族，仅改字重，保证大标题不靠“加空格”制造层级。
var _font_bold: Font = null

var game = null

var root: Control
var hud: Control
var hp_bar: ProgressBar
var hp_label: Label
var xp_bar: ProgressBar
var xp_label: Label
var timer_label: Label
var sub_label: Label
var difficulty_label: Label
var network_label: Label
var slots_box: HBoxContainer
var altar_wrap: PanelContainer
var altar_row: HBoxContainer
var _altar_buttons: Array = []
var goals_box: VBoxContainer
var ach_line: Label
var dash_bar: ProgressBar
var dash_text: Label
var achievements_panel: Control
var ach_list: GridContainer
var ach_summary: Label
var ach_tabs: HBoxContainer
var ach_difficulty := "normal"
var ach_milestones_box: HBoxContainer
# 成就 / 徽章双视图：同一个入口，进入时默认落在成就视图。
var ach_mode := "achievements"
var ach_view: VBoxContainer
var badge_view: VBoxContainer
var badge_list: GridContainer
var badge_backdrop: Control
var ach_view_tabs: HBoxContainer
var build_panel: Control
var build_body: VBoxContainer
var build_sub: Label

var loading_screen: Control
var loading_bar: ProgressBar
var loading_pct: Label
var loading_status: Label
var loading_value := 0.0
var _loading_idx := 0
var _loading_rot := 0.0
var _goal_sig := ""
var boss_wrap: Control
var boss_bar: ProgressBar
var boss_name_label: Label
var toast_label: Label
var toast_panel: PanelContainer
var toast_t := 0.0
var _toast_tween: Tween

var levelup: Control
var card_row: HBoxContainer
var reroll_btn: Button
var reroll_lbl: Label

var pause_screen: Control
var over_screen: Control
var over_title: Label
var over_time: Label
var over_stats: HBoxContainer
var over_panel: PanelContainer
var over_frame: Control
var disconnect_screen: Control
var disconnect_message: Label
var disconnect_result: Label
var lan_exit_screen: Control
var lan_exit_confirm_btn: Button
var lan_pause_btn: Button
var self_paused := false

var title_screen: Control
var title_home: Control
var title_body: HBoxContainer
var title_left: PanelContainer
var title_right: VBoxContainer
var selection_panel: PanelContainer
var difficulty_grid: GridContainer
var difficulty_desc: Label
var start_btn: Button
var register_gate: Control
var register_gate_input: LineEdit
var register_gate_btn: Button
var register_gate_message: Label
var char_box: HBoxContainer
var difficulty_buttons: Array = []
var records_label: Label
var shop_panel: Control
var shop_list: VBoxContainer
var shop_gold: Label
var supply_panel: Control
var supply_list: VBoxContainer
var supply_gold: Label
var help_panel: Control
var help_body: RichTextLabel
var settings_panel: Control
var language_picker: OptionButton
var sfx_buttons: Array = []
var music_buttons: Array = []
var sfx_sliders: Array = []
var music_sliders: Array = []
var sfx_volume_labels: Array = []
var music_volume_labels: Array = []
var _volume_save_t := 0.0
var _volume_dirty := false
var music_pickers: Array = []
var music_mode_pickers: Array = []
var track_detail: Label
var codex_panel: Control
var codex_list: VBoxContainer
var account_panel: Control
var current_account_label: Label
var account_current_label: Label
var account_name_input: LineEdit
var account_picker: OptionButton
var account_login_btn: Button
var rename_input: LineEdit
var account_message: Label
var skin_panel: Control
var skin_list: VBoxContainer
var skin_gold: Label
var skin_message: Label
var skin_preview: Control
var skin_preview_name: Label
var skin_preview_desc: Label
var skin_preview_state: Label
var records_panel: Control
var records_actions_panel: PanelContainer
var records_list: VBoxContainer
var records_summary: Label
var records_message: Label
var records_time_filter: OptionButton
var records_boss_filter: OptionButton
var records_duration_filter: OptionButton
var records_stat_kills: Label
var records_stat_boss: Label
var records_stat_average: Label
var records_confirm_panel: Control
var records_export_hint: Label
var records_confirm_title: Label
var records_confirm_body: Label
var records_confirm_yes: Button
var _records_confirm_action := ""
var _records_confirm_at := 0
var delete_panel: Control
var delete_warning: Label
var delete_input: LineEdit
var delete_confirm_btn: Button
var delete_message: Label
var lan_panel: Control
var lan_connect_box: VBoxContainer
var lan_room_box: VBoxContainer
var lan_account_label: Label
var lan_ip_label: Label
var lan_ip_input: LineEdit
var lan_host_btn: Button
var lan_join_btn: Button
var lan_event_title: Label
var lan_room_info: Label
var lan_players_box: VBoxContainer
var lan_ready_btn: Button
var lan_start_test_btn: Button
var lan_difficulty_buttons: Array = []
var lan_char_buttons: Array = []
var lan_gate_label: Label
var lan_status: Label
var lan_event_log: VBoxContainer
var lan_banner: PanelContainer
var lan_banner_label: Label
var lan_banner_tween: Tween
var lan_ready := false

var _save: Dictionary = {}
var _choices: Array = []
var _slot_sig := ""
var _skin_rows := {}
var _preview_skin_id := ""
var _delete_target := ""
var transition_blocker: Control
var _page_tweens: Dictionary = {}
var _transition_jobs := 0


func _ready() -> void:
	layer = 10
	var th := Theme.new()
	var sf := SystemFont.new()
	sf.font_names = PackedStringArray(Tokens.FONT_NAMES)
	th.default_font = sf
	th.default_font_size = 15
	var bold := SystemFont.new()
	bold.font_names = PackedStringArray(Tokens.FONT_NAMES)
	bold.font_weight = 700
	_font_bold = bold

	root = Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.theme = th
	add_child(root)

	_build_toast()
	_build_hud()
	_build_build()
	_build_title()
	_build_lan_banner()
	_build_levelup()
	_build_pause()
	_build_over()
	_build_disconnect()
	_build_lan_exit()
	_build_loading()
	transition_blocker = Control.new()
	transition_blocker.set_anchors_preset(Control.PRESET_FULL_RECT)
	transition_blocker.mouse_filter = Control.MOUSE_FILTER_STOP
	transition_blocker.z_index = 250
	transition_blocker.visible = false
	root.add_child(transition_blocker)
	Locale.language_changed.connect(_refresh_localized_texts)
	DisplayServer.window_set_title(Locale.t("血月潮生"))
	_boot_sequence()


func _process(delta: float) -> void:
	if toast_t > 0.0:
		toast_t -= delta
		if toast_t <= 0.0 and toast_panel != null:
			toast_panel.visible = false
	if _volume_dirty:
		_volume_save_t -= delta
		if _volume_save_t <= 0.0:
			_volume_dirty = false
			Save.save_to_disk()
	if loading_screen != null and loading_screen.visible:
		loading_value = minf(92.0, loading_value + delta * 108.0)
		loading_bar.value = loading_value
		loading_pct.text = "%d%%" % int(loading_value)
		# 状态文案每 0.3 秒推进一条，和进度条同步给出“在动”的反馈。
		_loading_rot += delta
		if _loading_rot >= 0.30 and loading_status != null:
			_loading_rot = 0.0
			_loading_idx = mini(_loading_idx + 1, 2)
			loading_status.text = Locale.t(_loading_text(_loading_idx))


# ============================ 启动加载 ============================
func _build_loading() -> void:
	loading_screen = Control.new()
	loading_screen.set_anchors_preset(Control.PRESET_FULL_RECT)
	loading_screen.mouse_filter = Control.MOUSE_FILTER_STOP
	loading_screen.z_index = 300
	root.add_child(loading_screen)
	var bg := ColorRect.new()
	bg.color = Color(0.012, 0.014, 0.032, 1.0)
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	loading_screen.add_child(bg)
	# 血月：两圈同心圆做体积感，纯 StyleBoxFlat 压成圆形，不引入额外贴图。
	_add_loading_disc(420.0, Color(0.86, 0.14, 0.28, 0.05))
	_add_loading_disc(220.0, Color(0.95, 0.32, 0.44, 0.10))
	var cc := CenterContainer.new()
	cc.set_anchors_preset(Control.PRESET_FULL_RECT)
	cc.mouse_filter = Control.MOUSE_FILTER_IGNORE
	loading_screen.add_child(cc)
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 8)
	cc.add_child(vb)
	vb.add_child(_label("血 月 潮 生", 40, Color("ff8fa3"), HORIZONTAL_ALIGNMENT_CENTER))
	vb.add_child(_label("N I G H T   T I D E", 12, C_HINT, HORIZONTAL_ALIGNMENT_CENTER))
	var gap := Control.new()
	gap.custom_minimum_size = Vector2(0, 26)
	vb.add_child(gap)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	vb.add_child(row)
	loading_bar = ProgressBar.new()
	loading_bar.show_percentage = false
	loading_bar.max_value = 100.0
	loading_bar.value = 0.0
	loading_bar.custom_minimum_size = Vector2(360, 10)
	loading_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var bar_bg := _sb(Color(1, 1, 1, 0.08), 8, C_LINE)
	bar_bg.content_margin_top = 0
	bar_bg.content_margin_bottom = 0
	# 填充条自带血光，进度推进时像一条流动的血线。
	var bar_fill := _sb(C_BLOOD, 8)
	bar_fill.content_margin_top = 0
	bar_fill.content_margin_bottom = 0
	bar_fill.shadow_color = Color(C_BLOOD.r, C_BLOOD.g, C_BLOOD.b, 0.55)
	bar_fill.shadow_size = 10
	bar_fill.shadow_offset = Vector2.ZERO
	loading_bar.add_theme_stylebox_override("background", bar_bg)
	loading_bar.add_theme_stylebox_override("fill", bar_fill)
	row.add_child(loading_bar)
	loading_pct = _label("0%", 12, C_DIM)
	loading_pct.custom_minimum_size = Vector2(42, 0)
	row.add_child(loading_pct)
	# 状态文案轮播，避免长时间盯着一个静止的“正在加载”。
	loading_status = _label("", 12, C_DIM, HORIZONTAL_ALIGNMENT_CENTER)
	loading_status.text = Locale.t(_loading_text(0))
	vb.add_child(loading_status)
	vb.add_child(_label("首次进入需创建账号 · 存档仅保存在本机", 11, C_HINT, HORIZONTAL_ALIGNMENT_CENTER))


# 加载页同心圆：corner radius 取半径值，直接把方块压成圆形。
func _add_loading_disc(span: float, color: Color) -> void:
	var disc := Panel.new()
	disc.mouse_filter = Control.MOUSE_FILTER_IGNORE
	disc.set_anchors_preset(Control.PRESET_CENTER)
	var half := span * 0.5
	disc.offset_left = -half
	disc.offset_right = half
	disc.offset_top = -half
	disc.offset_bottom = half
	var style := StyleBoxFlat.new()
	style.bg_color = color
	style.set_corner_radius_all(int(half))
	disc.add_theme_stylebox_override("panel", style)
	loading_screen.add_child(disc)


# 加载状态文案：三条轮播，读取时走本地化表。
func _loading_text(index: int) -> String:
	var keys := ["正在唤醒血月……", "正在编织潮汐……", "月已升起，准备登陆"]
	return keys[index % keys.size()]


func _boot_sequence() -> void:
	await get_tree().create_timer(0.95).timeout
	finish_loading()


# 加载结束：补满进度条、淡出并隐藏；若有注册门则把焦点交还输入框。
func finish_loading() -> void:
	if loading_screen == null or not loading_screen.visible:
		return
	loading_bar.value = 100.0
	loading_pct.text = "100%"
	var tw := create_tween()
	tw.tween_property(loading_screen, "modulate:a", 0.0, 0.3)
	tw.tween_callback(_on_loading_done)


func _on_loading_done() -> void:
	loading_screen.visible = false
	if register_gate_open():
		register_gate_input.grab_focus()


# ============================ 通用控件 ============================
func _sb(bg: Color, radius: int, border := Color(0, 0, 0, 0), bw := 1) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = bg
	# 圆角统一吸附到 8/12/16/20 四档，历史调用点自动归一。
	s.set_corner_radius_all(Tokens.snap_radius(radius))
	if border.a > 0.0:
		s.border_color = border
		s.set_border_width_all(bw)
	s.content_margin_left = 12
	s.content_margin_right = 12
	s.content_margin_top = 8
	s.content_margin_bottom = 8
	return s


func _label(txt: String, size: int, color: Color, align := HORIZONTAL_ALIGNMENT_LEFT) -> Label:
	var l := Label.new()
	if not txt.is_empty():
		l.set_meta("locale_source", txt)
	l.text = Locale.t(txt)
	l.horizontal_alignment = align
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	# 大字号统一走粗体，形成“层级靠字重、不靠拉字距”的读法。
	if size >= Tokens.FONT_BOLD_THRESHOLD and _font_bold != null:
		l.add_theme_font_override("font", _font_bold)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return l


func _button(txt: String, size: int, min_w: float, primary := false) -> Button:
	var b := Button.new()
	if not txt.is_empty():
		b.set_meta("locale_source", txt)
	b.text = Locale.t(txt)
	b.custom_minimum_size = Vector2(min_w, 46)
	b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	b.add_theme_font_size_override("font_size", size)
	var normal := _sb(C_BLOOD.darkened(0.32) if primary else Color(1, 1, 1, 0.06), 11, C_BLOOD if primary else C_LINE)
	var hover := _sb(C_BLOOD.darkened(0.18) if primary else Color(1, 1, 1, 0.12), 11, C_BLOOD if primary else Color(1, 1, 1, 0.22))
	var pressed := _sb(C_BLOOD.darkened(0.42) if primary else Color(1, 1, 1, 0.04), 11, C_LINE)
	b.add_theme_stylebox_override("normal", normal)
	b.add_theme_stylebox_override("hover", hover)
	b.add_theme_stylebox_override("pressed", pressed)
	b.add_theme_stylebox_override("disabled", _sb(Color(1, 1, 1, 0.03), 11, C_LINE))
	b.add_theme_stylebox_override("focus", _sb(Color(1, 1, 1, 0.025), 11, C_CYAN, 2))
	b.add_theme_color_override("font_color", Color(1, 1, 1) if primary else C_TEXT)
	b.add_theme_color_override("font_hover_color", Color(1, 1, 1))
	b.add_theme_color_override("font_disabled_color", Color(1, 1, 1, 0.28))
	_prepare_button_feedback(b, C_BLOOD if primary else C_CYAN)
	return b


# 所有按钮共享同一组低成本属性动画；hover 复用 normal 样式才能平滑插值。
func _prepare_button_feedback(b: Button, glow: Color) -> void:
	var normal := b.get_theme_stylebox("normal") as StyleBoxFlat
	if normal == null:
		return
	var hover := b.get_theme_stylebox("hover") as StyleBoxFlat
	b.set_meta("base_bg", normal.bg_color)
	b.set_meta("base_border", normal.border_color)
	b.set_meta("hover_bg", hover.bg_color if hover != null else normal.bg_color.lightened(0.06))
	b.set_meta("hover_border", hover.border_color if hover != null else normal.border_color.lightened(0.18))
	b.set_meta("hover_glow", Color(glow, 0.24))
	# 阴影只走“轻浮 → 深浮”两档，offset 固定不动，避免悬停时按钮在页面上跳动。
	b.set_meta("base_shadow", Tokens.snap_shadow(normal.shadow_size))
	b.set_meta("hover_shadow", Tokens.SHADOW_DEEP)
	b.add_theme_stylebox_override("hover", normal)
	_bind_button_feedback(b)


func _bind_button_feedback(b: Button) -> void:
	if b.has_meta("feedback_bound"):
		return
	b.set_meta("feedback_bound", true)
	b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	b.pivot_offset = b.size * 0.5
	b.mouse_entered.connect(_animate_action.bind(b, true))
	b.mouse_entered.connect(_hover_blip.bind(b))
	b.mouse_exited.connect(_animate_action.bind(b, false))
	b.button_down.connect(_press_action.bind(b, true))
	b.button_up.connect(_press_action.bind(b, false))
	b.resized.connect(func(): b.pivot_offset = b.size * 0.5)


func _screen(dim: float) -> Control:
	var c := Control.new()
	c.set_anchors_preset(Control.PRESET_FULL_RECT)
	c.mouse_filter = Control.MOUSE_FILTER_STOP
	c.visible = false
	root.add_child(c)
	var overlay := ColorRect.new()
	overlay.color = Color(0.015, 0.018, 0.04, dim)
	overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	c.add_child(overlay)
	return c


# 页面背景图：等比铺满裁切，上面压一层同色暗罩，保证文字与卡片可读。
func _page_bg(parent: Control, tex: Texture2D, dim: float) -> void:
	var pic := TextureRect.new()
	pic.texture = tex
	pic.set_anchors_preset(Control.PRESET_FULL_RECT)
	pic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	pic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	pic.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(pic)
	var shade := ColorRect.new()
	shade.color = Color(0.015, 0.018, 0.042, dim)
	shade.set_anchors_preset(Control.PRESET_FULL_RECT)
	shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(shade)


func _center(parent: Control) -> CenterContainer:
	var cc := CenterContainer.new()
	cc.set_anchors_preset(Control.PRESET_FULL_RECT)
	cc.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(cc)
	return cc


func _panel(width: float, parent: Node) -> VBoxContainer:
	var pc := PanelContainer.new()
	var s := _sb(Color(0.055, 0.062, 0.11, 0.97), Tokens.RADIUS_PANEL, C_LINE)
	# 弹窗给出深浮阴影，和遮罩一起建立“离屏幕更近”的层级。
	s.shadow_color = Color(0, 0, 0, 0.50)
	s.shadow_size = Tokens.SHADOW_DEEP
	s.shadow_offset = Vector2(0, 8)
	s.content_margin_left = 30
	s.content_margin_right = 30
	s.content_margin_top = 26
	s.content_margin_bottom = 26
	pc.add_theme_stylebox_override("panel", s)
	pc.custom_minimum_size = Vector2(width, 0)
	parent.add_child(pc)
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 10)
	pc.add_child(vb)
	return vb


# 页面过渡统一在这里管理；重复点击会替换同页动画，过渡期间屏蔽穿透输入。
func _page_open(page: Control) -> bool:
	return page != null and page.visible and not bool(page.get_meta("page_closing", false))


func _title_pages() -> Array:
	return [settings_panel, shop_panel, supply_panel, help_panel, codex_panel, achievements_panel,
		account_panel, skin_panel, records_panel, delete_panel, lan_panel, register_gate]


func _any_title_page_open() -> bool:
	for page in _title_pages():
		if _page_open(page):
			return true
	return false


func _open_title_page(page: Control) -> void:
	if page == null or _page_open(page):
		return
	Audio.play("page")
	if not _any_title_page_open():
		_animate_page_exit(title_home, Vector2(-14, 0))
	_animate_page_enter(page, Vector2(14, 0))


func _close_title_page(page: Control) -> void:
	if page == null or not page.visible:
		return
	Audio.play("page")
	_animate_page_exit(page, Vector2(-12, 0))
	if not _any_title_page_open():
		_animate_page_enter(title_home, Vector2(-12, 0))


func _rest_position(page: Control) -> Vector2:
	if not page.has_meta("page_rest_position"):
		page.set_meta("page_rest_position", page.position)
	return page.get_meta("page_rest_position")


func _update_transition_blocker() -> void:
	if transition_blocker != null:
		transition_blocker.visible = _transition_jobs > 0


func _kill_page_tween(page: Control) -> void:
	if page == null:
		return
	var id := page.get_instance_id()
	if not _page_tweens.has(id):
		return
	var tween: Tween = _page_tweens[id]
	if tween != null:
		tween.kill()
	_page_tweens.erase(id)
	_transition_jobs = maxi(0, _transition_jobs - 1)
	_update_transition_blocker()


func _track_page_tween(page: Control, tween: Tween) -> void:
	_page_tweens[page.get_instance_id()] = tween
	_transition_jobs += 1
	_update_transition_blocker()


func _complete_page_animation(page: Control, entering: bool, rest: Vector2, tween: Tween) -> void:
	if not is_instance_valid(page):
		return
	var id := page.get_instance_id()
	if _page_tweens.get(id) != tween:
		return
	_page_tweens.erase(id)
	_transition_jobs = maxi(0, _transition_jobs - 1)
	page.position = rest
	page.modulate.a = 1.0
	page.set_meta("page_closing", false)
	page.visible = entering
	_update_transition_blocker()


func _animate_page_enter(page: Control, offset := Vector2(0, 12)) -> void:
	if page == null:
		return
	_kill_page_tween(page)
	var rest := _rest_position(page)
	page.visible = true
	page.set_meta("page_closing", false)
	page.modulate.a = 0.0
	page.position = rest + offset
	var tween := create_tween()
	tween.set_parallel(true)
	tween.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	tween.tween_property(page, "modulate:a", 1.0, PAGE_ENTER_TIME)
	tween.tween_property(page, "position", rest, PAGE_ENTER_TIME)
	_track_page_tween(page, tween)
	tween.finished.connect(_complete_page_animation.bind(page, true, rest, tween))


func _animate_page_exit(page: Control, offset := Vector2(-12, 0)) -> void:
	if page == null:
		return
	if not page.visible:
		_hide_page_immediate(page)
		return
	_kill_page_tween(page)
	var rest := _rest_position(page)
	page.set_meta("page_closing", true)
	var tween := create_tween()
	tween.set_parallel(true)
	tween.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN)
	tween.tween_property(page, "modulate:a", 0.0, PAGE_EXIT_TIME)
	tween.tween_property(page, "position", rest + offset, PAGE_EXIT_TIME)
	_track_page_tween(page, tween)
	tween.finished.connect(_complete_page_animation.bind(page, false, rest, tween))


func _hide_page_immediate(page: Control) -> void:
	if page == null:
		return
	_kill_page_tween(page)
	var rest := _rest_position(page)
	page.position = rest
	page.modulate.a = 1.0
	page.set_meta("page_closing", false)
	page.visible = false


func _show_page_immediate(page: Control) -> void:
	if page == null:
		return
	_kill_page_tween(page)
	var rest := _rest_position(page)
	page.position = rest
	page.modulate.a = 1.0
	page.set_meta("page_closing", false)
	page.visible = true


func _active_root_page() -> Control:
	for page in [disconnect_screen, over_screen, levelup, pause_screen, title_screen, hud]:
		if page != null and page.visible:
			return page
	return null


func _crossfade_root(previous: Control, target: Control) -> void:
	if previous != null and previous != target and previous.visible:
		_animate_page_exit(previous, Vector2(-10, 0))
	_animate_page_enter(target, Vector2(0, 10))


# ============================ HUD ============================
func _build_bar(fill: Color, h: float, w: float) -> Array:
	var wrap := Control.new()
	wrap.custom_minimum_size = Vector2(w, h)
	wrap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var pb := ProgressBar.new()
	pb.show_percentage = false
	pb.max_value = 100.0
	pb.value = 100.0
	pb.set_anchors_preset(Control.PRESET_FULL_RECT)
	pb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var bg := _sb(Color(1, 1, 1, 0.07), int(h * 0.5), C_LINE)
	var fg := _sb(fill, int(h * 0.5))
	fg.content_margin_top = 0
	fg.content_margin_bottom = 0
	pb.add_theme_stylebox_override("background", bg)
	pb.add_theme_stylebox_override("fill", fg)
	wrap.add_child(pb)
	var lb := _label("", 10, Color(1, 1, 1, 0.9), HORIZONTAL_ALIGNMENT_CENTER)
	lb.set_anchors_preset(Control.PRESET_FULL_RECT)
	lb.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	wrap.add_child(lb)
	return [wrap, pb, lb]


func _build_hud() -> void:
	hud = Control.new()
	hud.set_anchors_preset(Control.PRESET_FULL_RECT)
	hud.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hud.visible = false
	root.add_child(hud)

	var margin := MarginContainer.new()
	margin.set_anchors_preset(Control.PRESET_FULL_RECT)
	margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	margin.add_theme_constant_override("margin_left", 20)
	margin.add_theme_constant_override("margin_right", 20)
	margin.add_theme_constant_override("margin_top", 16)
	margin.add_theme_constant_override("margin_bottom", 16)
	hud.add_child(margin)

	var top := HBoxContainer.new()
	top.mouse_filter = Control.MOUSE_FILTER_IGNORE
	top.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	margin.add_child(top)

	var left := VBoxContainer.new()
	left.add_theme_constant_override("separation", 7)
	left.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	top.add_child(left)
	var hp := _build_bar(Color("ff2f52"), 13, 300)
	hp_bar = hp[1]
	hp_label = hp[2]
	left.add_child(hp[0])
	var xp := _build_bar(Color("5fe3ff"), 9, 300)
	xp_bar = xp[1]
	xp_label = xp[2]
	left.add_child(xp[0])

	goals_box = VBoxContainer.new()
	goals_box.add_theme_constant_override("separation", 2)
	goals_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	left.add_child(goals_box)

	ach_line = _label("", 11, C_GOLD)
	ach_line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	left.add_child(ach_line)

	var dash_row := HBoxContainer.new()
	dash_row.add_theme_constant_override("separation", 8)
	dash_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	left.add_child(dash_row)
	dash_row.add_child(_label("冲刺 · Shift/空格", 10, C_DIM))
	var dash := _build_bar(Color("5fe3ff"), 8, 138)
	dash_bar = dash[1]
	dash_text = dash[2]
	dash_text.add_theme_font_size_override("font_size", 9)
	dash_row.add_child(dash[0])

	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	spacer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	top.add_child(spacer)

	var right := VBoxContainer.new()
	right.alignment = BoxContainer.ALIGNMENT_BEGIN
	right.size_flags_horizontal = Control.SIZE_SHRINK_END
	top.add_child(right)
	difficulty_label = _label("", 12, C_CYAN, HORIZONTAL_ALIGNMENT_RIGHT)
	right.add_child(difficulty_label)
	timer_label = _label("00:00", 32, C_TEXT, HORIZONTAL_ALIGNMENT_RIGHT)
	right.add_child(timer_label)
	sub_label = _label("", 12, C_DIM, HORIZONTAL_ALIGNMENT_RIGHT)
	right.add_child(sub_label)
	network_label = _label("", 11, C_CYAN, HORIZONTAL_ALIGNMENT_RIGHT)
	network_label.visible = false
	right.add_child(network_label)

	slots_box = HBoxContainer.new()
	slots_box.add_theme_constant_override("separation", 6)
	slots_box.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	slots_box.offset_left = 20
	slots_box.offset_top = -34
	slots_box.offset_bottom = -14
	slots_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hud.add_child(slots_box)

	boss_wrap = VBoxContainer.new()
	boss_wrap.set_anchors_preset(Control.PRESET_TOP_WIDE)
	boss_wrap.offset_left = 0
	boss_wrap.offset_right = 0
	boss_wrap.offset_top = 74
	boss_wrap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	boss_wrap.visible = false
	hud.add_child(boss_wrap)
	var bn := _label("血 月 巨 像", 11, Color("ff6b7f"), HORIZONTAL_ALIGNMENT_CENTER)
	boss_name_label = bn
	boss_wrap.add_child(bn)
	var bholder := CenterContainer.new()
	bholder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	boss_wrap.add_child(bholder)
	var bsp := Control.new()
	bsp.custom_minimum_size = Vector2(560, 9)
	bsp.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bholder.add_child(bsp)
	var pb2 := ProgressBar.new()
	pb2.set_anchors_preset(Control.PRESET_FULL_RECT)
	pb2.show_percentage = false
	pb2.max_value = 100.0
	pb2.value = 100.0
	pb2.mouse_filter = Control.MOUSE_FILTER_IGNORE
	pb2.add_theme_stylebox_override("background", _sb(Color(0.4, 0.05, 0.12, 0.5), 5, Color(1, 0.2, 0.3, 0.4)))
	pb2.add_theme_stylebox_override("fill", _sb(Color("ff8a4d"), 5))
	bsp.add_child(pb2)
	boss_bar = pb2

	# 血月祭坛购买面板：靠近祭坛时出现在底部中央，离开后自动隐藏。
	# 面板整体上抬到技能栏之上，避免盖住屏幕最下方的技能名称。
	altar_wrap = PanelContainer.new()
	altar_wrap.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	altar_wrap.offset_left = -262
	altar_wrap.offset_right = 262
	altar_wrap.offset_top = -152
	altar_wrap.offset_bottom = -70
	altar_wrap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	altar_wrap.visible = false
	var altar_style := _sb(Color(0.045, 0.05, 0.09, 0.96), 12, C_BLOOD)
	altar_style.content_margin_left = 12
	altar_style.content_margin_right = 12
	altar_style.content_margin_top = 9
	altar_style.content_margin_bottom = 9
	altar_wrap.add_theme_stylebox_override("panel", altar_style)
	hud.add_child(altar_wrap)
	var altar_vb := VBoxContainer.new()
	altar_vb.add_theme_constant_override("separation", 6)
	altar_wrap.add_child(altar_vb)
	altar_vb.add_child(_label("血月祭坛 · 局内金币购买", 11, Color("ff8fa3"), HORIZONTAL_ALIGNMENT_CENTER))
	altar_row = HBoxContainer.new()
	altar_row.add_theme_constant_override("separation", 6)
	altar_vb.add_child(altar_row)

	# toast 独立挂在 root 上，见 _build_toast()。


func update_hud(g) -> void:
	if hud == null or not hud.visible or g == null or g.player.is_empty():
		return
	var p: Dictionary = g.player
	var r: Dictionary = g.run
	hp_bar.value = clampf(float(p.hp) / maxf(1.0, float(p.max_hp)), 0.0, 1.0) * 100.0
	var hp_txt := "%d / %d" % [int(ceil(float(p.hp))), int(round(float(p.max_hp)))]
	if hp_label.text != hp_txt:
		hp_label.text = hp_txt
	xp_bar.value = clampf(float(p.xp) / maxf(1.0, float(p.xp_next)), 0.0, 1.0) * 100.0
	var xp_txt := "LV %d" % int(p.level)
	if xp_label.text != xp_txt:
		xp_label.text = xp_txt
	# 局内常驻当前难度标记；全 BOSS 模式的中央计时器先倒数，再记录连战用时。
	var diff_id := String(r.get("difficulty", "normal"))
	var boss_mode: bool = diff_id == Data.BOSS_MODE_ID and not bool(g.network_test)
	var boss_phase: bool = boss_mode and bool(r.get("boss_phase_started", false))
	if boss_mode:
		var shown_time := float(r.t) - float(g.BOSS_RUSH_PREP_TIME) if boss_phase else float(g.BOSS_RUSH_PREP_TIME) - float(r.t)
		timer_label.text = fmt_time(maxf(0.0, shown_time))
	else:
		timer_label.text = fmt_time(float(r.t))
	var diff_entry = Data.DIFFICULTIES.get(diff_id, null)
	var diff_name := Locale.t(String(diff_entry.name)) if typeof(diff_entry) == TYPE_DICTIONARY else diff_id
	var diff_text := Locale.t("难度 · %s") % diff_name
	if difficulty_label.text != diff_text:
		difficulty_label.text = diff_text
		difficulty_label.add_theme_color_override("font_color", C_VIOLET if boss_mode else (
			C_BLOOD if diff_id == "nightmare" else (C_GOLD if diff_id == "hard" else C_CYAN)))
	if g.network_test:
		sub_label.text = (Locale.t("你已倒地 · 观战好友") if not bool(p.alive) else Locale.t("双人战斗 · 击杀 %d · ◆ %d · Esc 离开") % [int(r.kills), int(p.get("gold", 0))])
	elif boss_phase:
		sub_label.text = Locale.t("BOSS 连战 · 已击败 %d/%d · ◆ %d") % [int(r.boss_kills), int(g.BOSS_RUSH_TOTAL), int(r.gold)]
	elif boss_mode:
		sub_label.text = Locale.t("发育倒计时 · 击杀 %d · ◆ %d") % [int(r.kills), int(r.gold)]
	else:
		sub_label.text = Locale.t("击杀 %d    ◆ %d") % [int(r.kills), int(r.gold)]
	network_label.visible = g.network_test
	if g.network_test:
		var ping := Net.get_ping_ms()
		var loss := Net.get_loss_percent()
		var ping_text := "%dms" % roundi(ping) if ping >= 0.0 else "--"
		network_label.text = Locale.t("FPS %d · Ping %s · 丢包 %.1f%%") % [Engine.get_frames_per_second(), ping_text, loss]
		if Net.watchdog_active:
			network_label.text += Locale.t(" · 数据中断 %.1fs") % Net.watchdog_seconds
		if Net.watchdog_active or ping >= 300.0 or loss >= 15.0:
			network_label.add_theme_color_override("font_color", Color("ff6b7f"))
		elif ping >= 150.0 or loss >= 5.0:
			network_label.add_theme_color_override("font_color", C_GOLD)
		else:
			network_label.add_theme_color_override("font_color", C_CYAN)

	var boss = r.boss
	var show_boss: bool = boss != null and not boss.dead
	boss_wrap.visible = show_boss
	if show_boss:
		boss_bar.value = clampf(float(boss.hp) / maxf(1.0, float(boss.max_hp)), 0.0, 1.0) * 100.0
		if boss_mode:
			var stage := mini(int(r.boss_kills) + 1, int(g.BOSS_RUSH_TOTAL))
			var title_key := "最终血月 · 第 %d/%d 战" if bool(boss.get("final", false)) else "血月巨像 · 第 %d/%d 战"
			boss_name_label.text = Locale.t(title_key) % [stage, int(g.BOSS_RUSH_TOTAL)]
		else:
			boss_name_label.text = Locale.t("血 月 巨 像")

	var dash_cd := maxf(0.0, float(p.get("dash_cd", 0.0)))
	var dash_max := maxf(0.1, float(p.get("dash_max", 3.4)))
	dash_bar.value = (1.0 - dash_cd / dash_max) * 100.0
	var dash_txt := Locale.t("就绪") if dash_cd <= 0.0 else "%.1fs" % dash_cd
	if dash_text.text != dash_txt:
		dash_text.text = dash_txt
		dash_text.add_theme_color_override("font_color", C_CYAN if dash_cd <= 0.0 else Color(1, 1, 1, 0.88))

	var sig := ""
	for w in p.weapons:
		sig += "%s%d%s|" % [String(w.id), int(w.lv), "E" if w.evo else ""]
	for k in p.passives.keys():
		sig += "%s%d|" % [String(k), int(p.passives[k])]
	if sig != _slot_sig:
		_slot_sig = sig
		_rebuild_slots(p)
	_refresh_goals(r)
	_refresh_achievement_line()
	if altar_wrap != null and altar_wrap.visible:
		_refresh_altar_state(g)


# ============================ 血月祭坛面板 ============================
func show_altar(g) -> void:
	if altar_wrap == null or g == null or g.network_test:
		return
	_rebuild_altar(g)
	altar_wrap.visible = true


func hide_altar() -> void:
	if altar_wrap != null:
		altar_wrap.visible = false


func _rebuild_altar(g) -> void:
	for child in altar_row.get_children():
		altar_row.remove_child(child)
		child.queue_free()
	_altar_buttons.clear()
	for offer in Data.ALTAR_OFFERS:
		var oid := String(offer.id)
		var label := "%s · %d ◆" % [Locale.t(String(offer.name)), int(offer.cost)]
		var btn := _button(label, 11, 0)
		btn.custom_minimum_size = Vector2(0, 40)
		btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		btn.tooltip_text = Locale.t(String(offer.desc))
		btn.pressed.connect(func(): altar_buy_requested.emit(oid))
		altar_row.add_child(btn)
		_altar_buttons.append({"id": oid, "btn": btn, "cost": int(offer.cost), "once": bool(offer.get("once", false)), "label": label})
	_refresh_altar_state(g)


# 金币或限购状态变化时只更新可用性，不重建面板。
func _refresh_altar_state(g) -> void:
	if g == null:
		return
	var gold := int(g.run.get("gold", 0))
	var revive_used := bool(g.run.get("altar_revive_used", false))
	for entry in _altar_buttons:
		var btn: Button = entry.btn
		var sold_out := bool(entry.once) and revive_used
		btn.disabled = sold_out or gold < int(entry.cost)
		if sold_out and String(entry.get("label", "")) != "":
			btn.text = Locale.t("已售罄")
		elif String(entry.get("label", "")) != "":
			btn.text = String(entry.label)


func _refresh_goals(r: Dictionary) -> void:
	if goals_box == null:
		return
	var goals: Array = r.get("goals", [])
	var sig := ""
	for goal in goals:
		sig += "%s:%s:%s|" % [String(goal.get("id", "")), str(bool(goal.get("done", false))), str(bool(goal.get("failed", false)))]
	if sig != _goal_sig:
		_goal_sig = sig
		for child in goals_box.get_children():
			goals_box.remove_child(child)
			child.queue_free()
		for goal in goals:
			var text := Locale.t(String(goal.get("text", "")))
			var target := float(goal.get("target", 1))
			var current := minf(float(goal.get("cur", 0)), target)
			var line := _label("%s %d/%d" % [text, int(current), int(target)], 11, C_DIM)
			if bool(goal.get("done", false)):
				line.text = "✓ " + text
				line.add_theme_color_override("font_color", C_GREEN)
			elif bool(goal.get("failed", false)):
				line.text = "✕ " + text
				line.add_theme_color_override("font_color", Color(1, 1, 1, 0.28))
			goals_box.add_child(line)
	for i in mini(goals.size(), goals_box.get_child_count()):
		var goal: Dictionary = goals[i]
		var progress_label := goals_box.get_child(i) as Label
		if progress_label == null or bool(goal.get("done", false)) or bool(goal.get("failed", false)):
			continue
		var text2 := Locale.t(String(goal.get("text", "")))
		progress_label.text = "%s %d/%d" % [text2, int(minf(float(goal.get("cur", 0)), float(goal.get("target", 1)))),
			int(goal.get("target", 1))]


func _rebuild_slots(p: Dictionary) -> void:
	for c in slots_box.get_children():
		c.queue_free()
	for w in p.weapons:
		var d: Dictionary = Data.WEAPONS[w.id]
		var col: Color = C_GOLD if w.evo else C_CYAN
		var nm: String = String(d.evolve.name) if w.evo else String(d.name)
		var lv_txt: String = "★" if w.evo else "Lv%d" % int(w.lv)
		slots_box.add_child(_slot_chip(nm, lv_txt, col))
	for k in p.passives.keys():
		var pd: Dictionary = Data.PASSIVE[k]
		slots_box.add_child(_slot_chip(String(pd.name), "%d" % int(p.passives[k]), C_GREEN))


func _slot_chip(name: String, lv: String, col: Color) -> Control:
	var pc := PanelContainer.new()
	var s := _sb(Color(0.05, 0.06, 0.10, 0.8), 9, Color(col.r, col.g, col.b, 0.35))
	s.content_margin_left = 8
	s.content_margin_right = 8
	s.content_margin_top = 4
	s.content_margin_bottom = 4
	pc.add_theme_stylebox_override("panel", s)
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 5)
	pc.add_child(h)
	h.add_child(_label(name, 11, col))
	h.add_child(_label(lv, 10, Color(col.r, col.g, col.b, 0.8)))
	return pc


# 全局长条提示：大厅与局内都能看到，避免局内 HUD 隐藏时提示丢失。
# 贴在屏幕右下角（侧边），不再与底部居中的血月祭坛面板、升级卡片抢同一块画面。
func _build_toast() -> void:
	toast_panel = PanelContainer.new()
	toast_panel.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	toast_panel.offset_left = TOAST_REST_LEFT
	toast_panel.offset_right = TOAST_REST_RIGHT
	toast_panel.offset_top = -88
	toast_panel.offset_bottom = -48
	toast_panel.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	toast_panel.grow_vertical = Control.GROW_DIRECTION_BEGIN
	toast_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	toast_panel.z_index = 100
	toast_panel.visible = false
	toast_panel.add_theme_stylebox_override("panel", _toast_style(C_GOLD))
	root.add_child(toast_panel)
	toast_label = _label("", 13, C_GOLD, HORIZONTAL_ALIGNMENT_RIGHT)
	toast_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	toast_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	toast_panel.add_child(toast_label)


# 侧边提示卡：左侧一条主色竖条做锚点，深色底 + 轻投影，右对齐文字收在屏幕边缘。
func _toast_style(accent: Color) -> StyleBoxFlat:
	var s := _sb(Color(0.045, 0.05, 0.09, 0.95), 10, accent, 1)
	s.border_width_left = 3
	s.content_margin_left = 14
	s.content_margin_right = 12
	s.content_margin_top = 8
	s.content_margin_bottom = 8
	s.shadow_color = Color(0, 0, 0, 0.45)
	s.shadow_size = 8
	s.shadow_offset = Vector2(0, 2)
	return s


func toast(msg: String) -> void:
	if toast_label == null:
		return
	toast_label.text = Locale.t(msg)
	toast_label.add_theme_color_override("font_color", C_GOLD)
	toast_panel.add_theme_stylebox_override("panel", _toast_style(C_GOLD))
	toast_panel.visible = true
	toast_label.visible = true
	toast_t = 2.4
	_play_toast_anim()


# 等级不足等警示用，红色长条更醒目。
func toast_warning(msg: String) -> void:
	if toast_label == null:
		return
	toast_label.text = Locale.t(msg)
	toast_label.add_theme_color_override("font_color", Color("ff8fa3"))
	toast_panel.add_theme_stylebox_override("panel", _toast_style(C_BLOOD))
	toast_panel.visible = true
	toast_label.visible = true
	toast_t = 2.6
	_play_toast_anim()


# 提示淡入并从右侧轻微滑入，避免生硬弹出。
# 只改 offset 不改 position，保证锚定面板尺寸稳定（改 position 会重算锚点导致高度跑偏）。
func _play_toast_anim() -> void:
	if _toast_tween != null and _toast_tween.is_valid():
		_toast_tween.kill()
	toast_panel.modulate.a = 0.0
	toast_panel.offset_left = TOAST_REST_LEFT + 14.0
	toast_panel.offset_right = TOAST_REST_RIGHT + 14.0
	_toast_tween = create_tween()
	_toast_tween.set_parallel(true).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	_toast_tween.tween_property(toast_panel, "offset_left", TOAST_REST_LEFT, 0.18)
	_toast_tween.tween_property(toast_panel, "offset_right", TOAST_REST_RIGHT, 0.18)
	_toast_tween.tween_property(toast_panel, "modulate:a", 1.0, 0.18)


func show_hud() -> void:
	var previous := _active_root_page()
	hide_all(previous)
	network_label.visible = game != null and game.network_test
	_slot_sig = ""
	toast_panel.visible = false
	if altar_wrap != null:
		altar_wrap.visible = false
	_crossfade_root(previous, hud)


func _build_disconnect() -> void:
	disconnect_screen = _screen(0.86)
	disconnect_screen.mouse_filter = Control.MOUSE_FILTER_STOP
	var vb := _panel(540, _center(disconnect_screen))
	vb.add_child(_label("CONNECTION LOST", 11, C_BLOOD, HORIZONTAL_ALIGNMENT_CENTER))
	vb.add_child(_label("联机已断开", 30, C_TEXT, HORIZONTAL_ALIGNMENT_CENTER))
	disconnect_message = _label("", 14, Color("ff8fa3"), HORIZONTAL_ALIGNMENT_CENTER)
	disconnect_message.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	vb.add_child(disconnect_message)
	disconnect_result = _label("", 14, C_GOLD, HORIZONTAL_ALIGNMENT_CENTER)
	vb.add_child(disconnect_result)
	vb.add_child(_label("战斗已冻结，本局收益已保存到当前账号", 12, C_DIM, HORIZONTAL_ALIGNMENT_CENTER))
	var back := _button("返回联机大厅", 15, 220, true)
	back.pressed.connect(func(): disconnect_confirmed.emit())
	vb.add_child(back)


func show_disconnect(message: String, gold: int, level: int) -> void:
	hide_all(hud)
	hud.visible = true
	disconnect_message.text = Locale.t(message)
	disconnect_result.text = Locale.t("本局收益：+%d 金币 · 到达 Lv%d") % [gold, level]
	_animate_page_enter(disconnect_screen)


func _build_lan_exit() -> void:
	lan_exit_screen = _screen(0.72)
	lan_exit_screen.mouse_filter = Control.MOUSE_FILTER_STOP
	var vb := _panel(470, _center(lan_exit_screen))
	vb.add_child(_label("联 机 菜 单", 24, C_TEXT, HORIZONTAL_ALIGNMENT_CENTER))
	vb.add_child(_label("暂停后怪物不会攻击你；离开房间会断开连接并自动保存本局收益", 12, C_DIM, HORIZONTAL_ALIGNMENT_CENTER))
	lan_pause_btn = _button("暂停游戏", 15, 330, true)
	lan_pause_btn.pressed.connect(func(): lan_pause_toggled.emit(not self_paused))
	vb.add_child(lan_pause_btn)
	var close := _button("关闭菜单", 13, 330)
	close.pressed.connect(func(): resume_pressed.emit())
	vb.add_child(close)
	lan_exit_confirm_btn = _button("离开房间并断开连接", 13, 330)
	lan_exit_confirm_btn.pressed.connect(func(): lan_exit_confirmed.emit())
	vb.add_child(lan_exit_confirm_btn)
	# 局内设置：联机对局中同样可调整音效与背景音乐。
	_build_audio_settings(vb)


func show_lan_exit_confirm() -> void:
	set_self_paused(self_paused)
	_sync_sfx_buttons()
	_sync_music_buttons()
	_fill_music_pickers()
	_fill_music_mode_pickers()
	_sync_volume_sliders()
	_animate_page_enter(lan_exit_screen)


func set_self_paused(value: bool) -> void:
	self_paused = value
	if lan_pause_btn != null:
		lan_pause_btn.text = Locale.t("恢复游戏" if value else "暂停游戏")


func hide_lan_exit_confirm() -> void:
	if lan_exit_screen != null and lan_exit_screen.visible:
		_animate_page_exit(lan_exit_screen)


func lan_exit_open() -> bool:
	return _page_open(lan_exit_screen)


# ============================ 大厅 ============================
func _build_title() -> void:
	title_screen = _screen(0.0)
	_page_bg(title_screen, BgHome, 0.34)
	var margin := MarginContainer.new()
	title_home = margin
	margin.set_anchors_preset(Control.PRESET_FULL_RECT)
	margin.add_theme_constant_override("margin_left", 56)
	margin.add_theme_constant_override("margin_right", 56)
	margin.add_theme_constant_override("margin_top", 36)
	margin.add_theme_constant_override("margin_bottom", 36)
	title_screen.add_child(margin)
	# 版权署名：常驻主页右下角，不遮挡任何 UI 与操作。
	var copyright := _label("© 2026 正铭怜羽official · 血月潮生", 12, C_HINT, HORIZONTAL_ALIGNMENT_RIGHT)
	copyright.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	copyright.offset_left = -430.0
	copyright.offset_top = -36.0
	copyright.offset_right = -20.0
	copyright.offset_bottom = -14.0
	copyright.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	copyright.grow_vertical = Control.GROW_DIRECTION_BEGIN
	title_screen.add_child(copyright)
	var body := HBoxContainer.new()
	title_body = body
	body.add_theme_constant_override("separation", 32)
	margin.add_child(body)

	var left := PanelContainer.new()
	title_left = left
	left.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var left_style := _sb(Color(0.04, 0.045, 0.085, 0.78), 20, C_LINE)
	left_style.content_margin_left = 30
	left_style.content_margin_right = 30
	left_style.content_margin_top = 28
	left_style.content_margin_bottom = 28
	left.add_theme_stylebox_override("panel", left_style)
	body.add_child(left)
	var lv := VBoxContainer.new()
	lv.add_theme_constant_override("separation", 7)
	left.add_child(lv)

	lv.add_child(_label("R O G U E L I K E   S U R V I V A L", 11, Color(0.7, 0.74, 0.85, 0.58)))
	var brand := _label("血月潮生", 54, C_TEXT)
	brand.add_theme_color_override("font_color", Color("ff8fa3"))
	lv.add_child(brand)
	lv.add_child(_label("N I G H T   T I D E", 12, C_HINT))
	current_account_label = _label("", 13, C_CYAN)
	lv.add_child(current_account_label)
	records_label = _label("", 12, C_DIM)
	records_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	records_label.custom_minimum_size = Vector2(0, 0)
	lv.add_child(records_label)

	var gap_top := Control.new()
	gap_top.custom_minimum_size = Vector2(0, 18)
	gap_top.mouse_filter = Control.MOUSE_FILTER_IGNORE
	lv.add_child(gap_top)
	selection_panel = PanelContainer.new()
	var selection_style := _sb(Color(0.018, 0.024, 0.052, 0.52), 16, Color(1, 1, 1, 0.085))
	selection_style.content_margin_left = 18
	selection_style.content_margin_right = 18
	selection_style.content_margin_top = 16
	selection_style.content_margin_bottom = 16
	selection_panel.add_theme_stylebox_override("panel", selection_style)
	lv.add_child(selection_panel)
	var selection := VBoxContainer.new()
	selection.add_theme_constant_override("separation", 12)
	selection_panel.add_child(selection)
	selection.add_child(_selection_heading(1, "选择角色"))
	char_box = HBoxContainer.new()
	char_box.add_theme_constant_override("separation", 12)
	char_box.alignment = BoxContainer.ALIGNMENT_BEGIN
	selection.add_child(char_box)
	var divider := ColorRect.new()
	divider.color = C_LINE
	divider.custom_minimum_size = Vector2(0, 1)
	divider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	divider.mouse_filter = Control.MOUSE_FILTER_IGNORE
	selection.add_child(divider)
	selection.add_child(_selection_heading(2, "血月难度"))
	difficulty_grid = GridContainer.new()
	difficulty_grid.columns = 4
	difficulty_grid.add_theme_constant_override("h_separation", 8)
	difficulty_grid.add_theme_constant_override("v_separation", 8)
	selection.add_child(difficulty_grid)
	difficulty_buttons = []
	for diff_id in Data.MODE_ORDER:
		var diff_button := _button(String(Data.DIFFICULTIES[diff_id].name), 12, 0)
		diff_button.custom_minimum_size = Vector2(0, 52)
		diff_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		diff_button.toggle_mode = true
		diff_button.add_theme_stylebox_override("pressed", _sb(Color(0.42, 0.09, 0.16, 0.72), 11, C_BLOOD))
		diff_button.add_theme_stylebox_override("hover_pressed", _sb(Color(0.50, 0.11, 0.20, 0.82), 11, C_BLOOD.lightened(0.16)))
		diff_button.add_theme_color_override("font_pressed_color", Color.WHITE)
		diff_button.add_theme_color_override("font_hover_pressed_color", Color.WHITE)
		var picked_id := String(diff_id)
		diff_button.pressed.connect(func(): difficulty_changed.emit(picked_id))
		difficulty_grid.add_child(diff_button)
		difficulty_buttons.append(diff_button)
	difficulty_desc = _label("", 11, C_DIM)
	difficulty_desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	difficulty_desc.custom_minimum_size = Vector2(0, 32)
	difficulty_desc.max_lines_visible = 2
	difficulty_desc.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	selection.add_child(difficulty_desc)
	var gap_bottom := Control.new()
	gap_bottom.size_flags_vertical = Control.SIZE_EXPAND_FILL
	gap_bottom.mouse_filter = Control.MOUSE_FILTER_IGNORE
	lv.add_child(gap_bottom)
	var controls_hint := _label("WASD 移动 · Shift/空格 冲刺 · 按住自己向外拖拽冲刺", 11, C_HINT)
	controls_hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	lv.add_child(controls_hint)

	var right := VBoxContainer.new()
	title_right = right
	right.custom_minimum_size = Vector2(300, 0)
	right.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	right.add_theme_constant_override("separation", 12)
	body.add_child(right)
	start_btn = _title_button("开 始 游 戏", true)
	start_btn.pressed.connect(func(): start_pressed.emit())
	right.add_child(start_btn)
	var lan := _title_button("局域网联机")
	lan.pressed.connect(show_lan)
	right.add_child(lan)
	var shop := _title_button("商店")
	shop.pressed.connect(func(): _open_title_page(shop_panel))
	right.add_child(shop)
	var supply := _title_button("开局补给")
	supply.pressed.connect(func(): _open_title_page(supply_panel))
	right.add_child(supply)
	var records := _title_button("作战记录")
	records.pressed.connect(show_records)
	right.add_child(records)
	var settings := _title_button("设置")
	settings.pressed.connect(show_settings)
	right.add_child(settings)
	var quit_gap := Control.new()
	quit_gap.custom_minimum_size = Vector2(0, 10)
	right.add_child(quit_gap)
	var quit_game := _title_button("退出游戏")
	quit_game.pressed.connect(func(): quit_game_pressed.emit())
	right.add_child(quit_game)

	_build_settings()
	_build_shop()
	_build_supply()
	_build_help()
	_build_codex()
	_build_achievements()
	_build_accounts()
	_build_skins()
	_build_records()
	_build_delete_account()
	_build_register_gate()
	_build_lan()
	title_home.resized.connect(_layout_title)
	_layout_title.call_deferred()


func _selection_heading(index: int, title: String) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	var number := _label("%02d" % index, 10, C_BLOOD)
	number.custom_minimum_size = Vector2(24, 0)
	row.add_child(number)
	row.add_child(_label(title, 12, C_TEXT))
	return row


# 选择区按可用宽度调整卡片与难度列数，窗口缩放时不改变操作顺序。
func _layout_title(forced_width := -1.0) -> void:
	if title_home == null or title_body == null or title_right == null:
		return
	var width := forced_width if forced_width > 0.0 else title_home.size.x
	var compact := width < 1120.0
	var narrow := width < 980.0
	var gap := 16 if narrow else (20 if compact else 32)
	title_body.add_theme_constant_override("separation", gap)
	title_right.custom_minimum_size.x = 232 if narrow else (260 if compact else 300)
	var available := width - 112.0 - title_right.custom_minimum_size.x - float(gap)
	for panel in [title_left, selection_panel]:
		if panel == null:
			continue
		var style := panel.get_theme_stylebox("panel") as StyleBoxFlat
		if style != null:
			available -= style.content_margin_left + style.content_margin_right
	available = maxf(280.0, available)
	if difficulty_grid != null:
		# 难度共 5 项：只在 5 / 3 / 2 列之间切换，避免出现“第二行只剩一个被拉伸”的空档。
		difficulty_grid.columns = 5 if available >= 660.0 else (3 if available >= 400.0 else 2)
	if char_box != null:
		var card_width := clampf((available - 24.0) / 3.0, 150.0, 224.0)
		for card in char_box.get_children():
			(card as Button).custom_minimum_size.x = card_width


func _build_settings() -> void:
	settings_panel = Control.new()
	settings_panel.set_anchors_preset(Control.PRESET_FULL_RECT)
	settings_panel.visible = false
	settings_panel.mouse_filter = Control.MOUSE_FILTER_STOP
	title_screen.add_child(settings_panel)
	_page_bg(settings_panel, BgSettings, 0.58)

	var vb := _panel(620, _center(settings_panel))
	vb.add_theme_constant_override("separation", 12)
	vb.add_child(_label("设 置", 26, C_TEXT, HORIZONTAL_ALIGNMENT_CENTER))
	vb.add_child(_label("游戏偏好、账号与外观", 12, C_DIM, HORIZONTAL_ALIGNMENT_CENTER))

	# —— 通用卡：界面语言 ——
	var general_card := _card(vb)
	general_card.add_child(_card_title("通用", C_CYAN))
	language_picker = OptionButton.new()
	language_picker.custom_minimum_size = Vector2(0, 44)
	language_picker.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	language_picker.add_theme_font_size_override("font_size", 15)
	language_picker.add_theme_stylebox_override("normal", _sb(Color(1, 1, 1, 0.055), 11, C_LINE))
	language_picker.add_theme_stylebox_override("hover", _sb(Color(1, 1, 1, 0.10), 11, C_CYAN))
	language_picker.add_theme_stylebox_override("pressed", _sb(Color(1, 1, 1, 0.08), 11, C_CYAN))
	language_picker.add_theme_stylebox_override("focus", _sb(Color(1, 1, 1, 0.025), 11, C_CYAN, 2))
	_prepare_button_feedback(language_picker, C_CYAN)
	for language_name in Locale.NAMES:
		language_picker.add_item(language_name)
	language_picker.select(Locale.index_of(Locale.current))
	language_picker.item_selected.connect(_on_language_selected)
	general_card.add_child(language_picker)

	# —— 音频卡：开关 + 音量滑条各占一行，曲目/模式下拉并列收窄 ——
	var audio_card := _card(vb)
	audio_card.add_child(_card_title("音频", C_GOLD))
	audio_card.add_child(_make_audio_row("音效", true, false))
	audio_card.add_child(_make_audio_row("音乐", false, false))
	var pickers_row := HBoxContainer.new()
	pickers_row.add_theme_constant_override("separation", 10)
	pickers_row.add_child(_make_music_picker())
	pickers_row.add_child(_make_music_mode_picker())
	audio_card.add_child(pickers_row)
	track_detail = _label("", 11, C_DIM)
	track_detail.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	audio_card.add_child(track_detail)
	_fill_music_pickers()

	# —— 账号与外观卡：功能入口按钮 ——
	var account_card := _card(vb)
	account_card.add_child(_card_title("账号与外观", C_GOLD))
	var account_row := HBoxContainer.new()
	account_row.add_theme_constant_override("separation", 10)
	account_card.add_child(account_row)
	var account_btn := _button("账号管理", 14, 0)
	account_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	account_btn.pressed.connect(show_accounts)
	account_row.add_child(account_btn)
	var skin_btn := _button("皮肤", 14, 0)
	skin_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	skin_btn.pressed.connect(show_skins)
	account_row.add_child(skin_btn)

	var help_row := HBoxContainer.new()
	help_row.add_theme_constant_override("separation", 10)
	account_card.add_child(help_row)
	var help_btn := _button("操作说明", 14, 0)
	help_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	help_btn.pressed.connect(func(): _open_title_page(help_panel))
	help_row.add_child(help_btn)
	var codex_btn := _button("图鉴", 14, 0)
	codex_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	codex_btn.pressed.connect(show_codex)
	help_row.add_child(codex_btn)
	var ach_btn := _button("成就与徽章", 14, 0)
	ach_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	ach_btn.pressed.connect(show_achievements)
	help_row.add_child(ach_btn)

	var back := _button("返回大厅", 14, 0, true)
	back.pressed.connect(func(): _close_title_page(settings_panel))
	vb.add_child(back)


func show_settings() -> void:
	language_picker.select(Locale.index_of(Locale.current))
	_sync_sfx_buttons()
	_sync_music_buttons()
	_fill_music_pickers()
	_sync_volume_sliders()
	_open_title_page(settings_panel)


# 曲目/模式下拉共用样式。
func _style_picker(p: OptionButton) -> OptionButton:
	p.custom_minimum_size = Vector2(0, 44)
	p.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	p.add_theme_font_size_override("font_size", 14)
	p.add_theme_stylebox_override("normal", _sb(Color(1, 1, 1, 0.055), 11, C_LINE))
	p.add_theme_stylebox_override("hover", _sb(Color(1, 1, 1, 0.10), 11, C_CYAN))
	p.add_theme_stylebox_override("pressed", _sb(Color(1, 1, 1, 0.08), 11, C_CYAN))
	p.add_theme_stylebox_override("focus", _sb(Color(1, 1, 1, 0.025), 11, C_CYAN, 2))
	_prepare_button_feedback(p, C_CYAN)
	return p


# 构建曲目下拉：关闭 / 自动 / 各曲目（曲名 — 作者），可在多个面板复用。
func _make_music_picker() -> OptionButton:
	var p := _style_picker(OptionButton.new())
	p.item_selected.connect(_on_music_selected)
	music_pickers.append(p)
	_fill_music_pickers()
	return p


# 构建播放模式下拉：列表循环 / 随机 / 单曲循环。
func _make_music_mode_picker() -> OptionButton:
	var p := _style_picker(OptionButton.new())
	p.item_selected.connect(_on_music_mode_selected)
	music_mode_pickers.append(p)
	_fill_music_mode_pickers()
	return p


# 刷新所有曲目下拉项与选中态（语言切换或存档变化时调用）。
func _fill_music_pickers() -> void:
	var current := String(_save.get("music", "auto"))
	var tracks: Array = Audio.music_tracks()
	for p in music_pickers:
		if not is_instance_valid(p):
			continue
		p.clear()
		p.add_item(Locale.t("音乐 关闭"), 0)
		p.add_item(Locale.t("音乐 自动"), 1)
		var selected := 1 if current != "off" else 0
		for i in tracks.size():
			var info: Dictionary = Audio.track_info(String(tracks[i]))
			var artist := String(info.artist)
			p.add_item("%02d. %s%s" % [i + 1, String(info.title), (" — " + artist) if not artist.is_empty() else ""], 2 + i)
			if String(tracks[i]) == current:
				selected = 2 + i
		p.select(selected)
	_update_track_detail()


# 刷新所有播放模式下拉项与选中态。
func _fill_music_mode_pickers() -> void:
	var current := String(_save.get("music_mode", "random"))
	var modes := [{"id": "loop", "key": "音乐 列表循环"}, {"id": "random", "key": "音乐 随机"}, {"id": "single", "key": "音乐 单曲循环"}]
	for p in music_mode_pickers:
		if not is_instance_valid(p):
			continue
		p.clear()
		var selected := 1
		for i in modes.size():
			p.add_item(Locale.t(String(modes[i].key)), i)
			if String(modes[i].id) == current:
				selected = i
		p.select(selected)


# 当前选中曲目的详情与版权标注。
func _update_track_detail() -> void:
	if track_detail == null or not is_instance_valid(track_detail):
		return
	var current := String(_save.get("music", "auto"))
	if current == "off" or not Audio.music_tracks().has(current):
		track_detail.text = ""
		return
	var info: Dictionary = Audio.track_info(current)
	var artist := String(info.artist)
	var lines := "《%s》 — %s" % [String(info.title), artist if not artist.is_empty() else Locale.t("作者待考")]
	if not String(info.origin).is_empty():
		lines += "\n%s： %s" % [Locale.t("出处"), String(info.origin)]
	lines += "\n%s" % Locale.t("音乐版权归原作者所有 · 来源：B站梦核神曲合集 · 仅供游戏内欣赏")
	track_detail.text = lines


func _on_music_selected(index: int) -> void:
	var id := "off"
	if index == 1:
		id = "auto"
	elif index >= 2:
		var tracks: Array = Audio.music_tracks()
		if index - 2 < tracks.size():
			id = String(tracks[index - 2])
	_save["music"] = id
	music_change_requested.emit(id)
	_sync_music_buttons()
	_fill_music_pickers()


func _on_music_mode_selected(index: int) -> void:
	var modes := ["loop", "random", "single"]
	if index >= 0 and index < modes.size():
		music_mode_change_requested.emit(String(modes[index]))


func _on_language_selected(index: int) -> void:
	language_change_requested.emit(Locale.code_at(index))


func _refresh_localized_texts() -> void:
	if root == null:
		return
	_localize_node(root)
	DisplayServer.window_set_title(Locale.t("血月潮生"))
	language_picker.select(Locale.index_of(Locale.current))
	_fill_music_pickers()
	_fill_music_mode_pickers()
	account_name_input.placeholder_text = Locale.t("输入名字，最多 16 个字符")
	if register_gate_input != null:
		register_gate_input.placeholder_text = Locale.t("输入账号名字")
	delete_input.placeholder_text = Locale.t("确认注销")
	lan_ip_input.placeholder_text = Locale.t("例如 192.168.1.23；本机测试用 127.0.0.1")
	if help_body != null:
		help_body.text = _help_text()
	if not _save.is_empty():
		refresh_hub(_save)
		refresh_accounts(Save.account_names(), Save.current_name)
	if lan_panel != null:
		lan_account_label.text = Locale.t("当前账号：%s · 角色：%s") % [Save.current_name, Locale.t(String(Data.CHARACTERS[Save.data.last_char].name))]
		lan_ip_label.text = Locale.t("本机 IP：%s") % Net.local_ips_text()
		refresh_lan_players(Net.players)
		refresh_lan_setup(Net.players, Net.room_difficulty)
	if hud != null and hud.visible and game != null:
		update_hud(game)
	if altar_wrap != null and altar_wrap.visible and game != null:
		_rebuild_altar(game)
	if achievements_panel != null and achievements_panel.visible:
		refresh_achievements()
	if build_open() and game != null:
		refresh_build(game)


func _localize_node(node: Node) -> void:
	if (node is Label or node is Button) and node.has_meta("locale_source"):
		node.text = Locale.t(String(node.get_meta("locale_source")))
	for child in node.get_children():
		_localize_node(child)


func _build_char_card(id: String, c: Dictionary, unlocked: bool, selected: bool) -> Button:
	var b := Button.new()
	b.custom_minimum_size = Vector2(196, 124)
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b.set_meta("char_id", id)
	var col: Color = C_BLOOD if selected else C_LINE
	var bg: Color = Color(0.5, 0.10, 0.18, 0.55) if selected else Color(1, 1, 1, 0.04)
	b.add_theme_stylebox_override("normal", _sb(bg, 13, col))
	b.add_theme_stylebox_override("hover", _sb(bg.lightened(0.06), 13, C_BLOOD.lightened(0.18) if selected else Color(0.37, 0.89, 1.0, 0.42)))
	b.add_theme_stylebox_override("pressed", _sb(bg.darkened(0.15), 13, col))
	b.add_theme_stylebox_override("focus", _sb(Color(1, 1, 1, 0.025), 13, C_CYAN, 2))
	b.add_theme_color_override("font_color", Color(1, 1, 1, 0))
	b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND

	var vb := VBoxContainer.new()
	vb.set_anchors_preset(Control.PRESET_FULL_RECT)
	vb.offset_left = 14
	vb.offset_right = -14
	vb.offset_top = 12
	vb.offset_bottom = -12
	vb.add_theme_constant_override("separation", 3)
	vb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	b.add_child(vb)
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 8)
	head.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vb.add_child(head)
	var char_index := Data.CHARACTERS.keys().find(id) + 1
	head.add_child(_label("%02d" % char_index, 10, C_BLOOD if selected else C_DIM))
	var nm := _label(String(c.name), 16, Color(1, 1, 1) if unlocked else Color(1, 1, 1, 0.6))
	nm.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(nm)
	for line in c.lines:
		vb.add_child(_label(String(line), 11, C_DIM))
	if not unlocked:
		var required := Data.char_level_requirement(id)
		if int(_save.get("best_level", 1)) < required:
			vb.add_child(_label(Locale.t("账号 Lv%d 解锁 · %d ◆") % [required, int(c.cost)], 11, C_GOLD))
		else:
			vb.add_child(_label(Locale.t("%d ◆ 点击解锁") % int(c.cost), 11, C_GOLD))
	elif selected:
		vb.add_child(_label("已选择", 11, Color("ff8fa3")))

	_prepare_button_feedback(b, C_BLOOD if selected else C_CYAN)
	b.pressed.connect(_on_char_card.bind(id, unlocked))
	return b


func _on_char_card(id: String, unlocked: bool) -> void:
	if not unlocked:
		unlock_requested.emit(id)
	else:
		select_char_requested.emit(id)


func refresh_hub(save: Dictionary) -> void:
	_save = save
	records_label.text = Locale.t("最高存活 %s     累计击杀 %d     总场次 %d     金币 %d ◆") % [
		fmt_time(float(save.get("best", 0.0))), int(save.get("best_kills", 0)),
		int(save.get("runs", 0)), int(save.get("gold", 0))]
	for c in char_box.get_children():
		c.queue_free()
	var chars: Array = save.get("chars", ["shadow"])
	for id in Data.CHARACTERS.keys():
		var c: Dictionary = Data.CHARACTERS[id]
		char_box.add_child(_build_char_card(id, c, chars.has(id), String(save.get("last_char", "shadow")) == id))
	_layout_title.call_deferred()
	_sync_sfx_buttons()
	_sync_music_buttons()
	var current_diff := String(save.get("difficulty", "normal"))
	var account_level := int(save.get("best_level", 1))
	for i in difficulty_buttons.size():
		var diff_id: String = Data.MODE_ORDER[i]
		var diff_button: Button = difficulty_buttons[i]
		diff_button.button_pressed = diff_id == current_diff
		var info: Dictionary = Data.DIFFICULTIES[diff_id]
		var required := Data.difficulty_level_requirement(diff_id)
		var locked := account_level < required
		diff_button.text = Locale.t(String(info.name)) + (" · Lv%d" % required if locked else "")
		diff_button.set_meta("locked", locked)
		diff_button.add_theme_color_override("font_color", Color(1, 1, 1, 0.42) if locked else C_TEXT)
		diff_button.tooltip_text = Locale.t(String(info.desc)) if not locked else (
			Locale.t("账号等级不足 · 需要 Lv%d（当前 Lv%d）") % [required, account_level])
	if difficulty_desc != null and Data.DIFFICULTIES.has(current_diff):
		difficulty_desc.text = Locale.t(String(Data.DIFFICULTIES[current_diff].desc))
		difficulty_desc.tooltip_text = difficulty_desc.text
	# 血月挑战按门票计费：开始按钮文案随所选模式切换。
	var start_key := "购买门票并开局" if current_diff == Data.CHALLENGE_MODE_ID else "开 始 游 戏"
	start_btn.set_meta("locale_source", start_key)
	start_btn.text = Locale.t(start_key)
	_refresh_shop()
	_refresh_supply()
	_refresh_skins()
	refresh_records()


func _build_shop() -> void:
	shop_panel = Control.new()
	shop_panel.set_anchors_preset(Control.PRESET_FULL_RECT)
	shop_panel.visible = false
	shop_panel.mouse_filter = Control.MOUSE_FILTER_STOP
	title_screen.add_child(shop_panel)
	var bg := ColorRect.new()
	bg.color = Color(0.03, 0.035, 0.07, 1.0)
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	shop_panel.add_child(bg)

	var m := MarginContainer.new()
	m.set_anchors_preset(Control.PRESET_FULL_RECT)
	m.add_theme_constant_override("margin_left", 34)
	m.add_theme_constant_override("margin_right", 34)
	m.add_theme_constant_override("margin_top", 26)
	m.add_theme_constant_override("margin_bottom", 26)
	shop_panel.add_child(m)
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 10)
	m.add_child(vb)

	var head := HBoxContainer.new()
	vb.add_child(head)
	head.add_child(_label("永 久 强 化", 15, C_TEXT))
	var sp := Control.new()
	sp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(sp)
	shop_gold = _label("0 ◆", 15, C_GOLD, HORIZONTAL_ALIGNMENT_RIGHT)
	head.add_child(shop_gold)

	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	vb.add_child(scroll)
	shop_list = VBoxContainer.new()
	shop_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	shop_list.add_theme_constant_override("separation", 8)
	scroll.add_child(shop_list)

	var back := _button("返回", 13, 120)
	back.pressed.connect(func(): _close_title_page(shop_panel))
	vb.add_child(back)


func _refresh_shop() -> void:
	if shop_list == null:
		return
	shop_gold.text = "%d ◆" % int(_save.get("gold", 0))
	for c in shop_list.get_children():
		c.queue_free()
	var ups: Dictionary = _save.get("up", {})
	for m in Data.META:
		var lv := int(ups.get(m.id, 0))
		var maxed := lv >= int(m.max)
		var cost := Data.meta_cost(m, lv)
		var row := PanelContainer.new()
		row.add_theme_stylebox_override("panel", _sb(Color(1, 1, 1, 0.035), 11, C_LINE))
		shop_list.add_child(row)
		var h := HBoxContainer.new()
		h.add_theme_constant_override("separation", 12)
		row.add_child(h)
		var info := VBoxContainer.new()
		info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		info.add_theme_constant_override("separation", 2)
		h.add_child(info)
		info.add_child(_label("%s   Lv %d / %d" % [Locale.t(String(m.name)), lv, int(m.max)], 13, C_TEXT))
		info.add_child(_label(String(m.desc), 11, C_DIM))
		var buy := _button(Locale.t("已满级") if maxed else "%d ◆" % cost, 12, 110)
		buy.disabled = maxed
		var mid: String = m.id
		buy.pressed.connect(func(): meta_buy_requested.emit(mid))
		h.add_child(buy)


# 开局补给页：携带一次性增益，下一局开局时扣款生效；同时只能携带一个。
func _build_supply() -> void:
	supply_panel = Control.new()
	supply_panel.set_anchors_preset(Control.PRESET_FULL_RECT)
	supply_panel.visible = false
	supply_panel.mouse_filter = Control.MOUSE_FILTER_STOP
	title_screen.add_child(supply_panel)
	var bg := ColorRect.new()
	bg.color = Color(0.03, 0.035, 0.07, 1.0)
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	supply_panel.add_child(bg)

	var m := MarginContainer.new()
	m.set_anchors_preset(Control.PRESET_FULL_RECT)
	m.add_theme_constant_override("margin_left", 34)
	m.add_theme_constant_override("margin_right", 34)
	m.add_theme_constant_override("margin_top", 26)
	m.add_theme_constant_override("margin_bottom", 26)
	supply_panel.add_child(m)
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 10)
	m.add_child(vb)

	var head := HBoxContainer.new()
	vb.add_child(head)
	head.add_child(_label("开 局 补 给", 15, C_TEXT))
	var sp := Control.new()
	sp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(sp)
	supply_gold = _label("0 ◆", 15, C_GOLD, HORIZONTAL_ALIGNMENT_RIGHT)
	head.add_child(supply_gold)
	vb.add_child(_label("携带的补给只在下一局生效，开局时扣除金币；一次只能携带一个，点击「取消携带」可随时撤下", 12, C_DIM))

	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	vb.add_child(scroll)
	supply_list = VBoxContainer.new()
	supply_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	supply_list.add_theme_constant_override("separation", 8)
	scroll.add_child(supply_list)

	var back := _button("返回", 13, 120)
	back.pressed.connect(func(): _close_title_page(supply_panel))
	vb.add_child(back)


func _refresh_supply() -> void:
	if supply_list == null:
		return
	supply_gold.text = "%d ◆" % int(_save.get("gold", 0))
	for c in supply_list.get_children():
		c.queue_free()
	var carried := String(_save.get("supply", ""))
	for s in Data.SUPPLIES:
		var sid := String(s.id)
		var row := PanelContainer.new()
		row.add_theme_stylebox_override("panel", _sb(Color(1, 1, 1, 0.035), 11, C_VIOLET if carried == sid else C_LINE))
		supply_list.add_child(row)
		var h := HBoxContainer.new()
		h.add_theme_constant_override("separation", 12)
		row.add_child(h)
		var info := VBoxContainer.new()
		info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		info.add_theme_constant_override("separation", 2)
		h.add_child(info)
		info.add_child(_label(String(s.name), 13, C_TEXT))
		info.add_child(_label(String(s.desc), 11, C_DIM))
		var is_carried := carried == sid
		var buy_text := Locale.t("已携带 · 点击取消") if is_carried else (Locale.t("携带 · %d ◆") % int(s.cost))
		var buy := _button(buy_text, 12, 150)
		buy.pressed.connect(func(): supply_selected.emit(sid))
		h.add_child(buy)


func _build_help() -> void:
	help_panel = Control.new()
	help_panel.set_anchors_preset(Control.PRESET_FULL_RECT)
	help_panel.visible = false
	help_panel.mouse_filter = Control.MOUSE_FILTER_STOP
	title_screen.add_child(help_panel)
	var bg := ColorRect.new()
	bg.color = Color(0.03, 0.035, 0.07, 1.0)
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	help_panel.add_child(bg)

	var cc := _center(help_panel)
	var vb := _panel(720, cc)
	vb.add_child(_label("操 作 说 明", 18, C_TEXT, HORIZONTAL_ALIGNMENT_CENTER))
	help_body = RichTextLabel.new()
	help_body.bbcode_enabled = true
	help_body.fit_content = false
	help_body.custom_minimum_size = Vector2(0, 330)
	help_body.add_theme_color_override("default_color", Color(0.85, 0.88, 0.96, 0.86))
	help_body.add_theme_font_size_override("normal_font_size", 13)
	help_body.text = _help_text()
	vb.add_child(help_body)
	var back := _button("返回", 13, 140)
	back.pressed.connect(func(): _close_title_page(help_panel))
	vb.add_child(back)


func _build_codex() -> void:
	codex_panel = Control.new()
	codex_panel.set_anchors_preset(Control.PRESET_FULL_RECT)
	codex_panel.visible = false
	codex_panel.mouse_filter = Control.MOUSE_FILTER_STOP
	title_screen.add_child(codex_panel)
	_page_bg(codex_panel, BgCodex, 0.60)

	var margin := MarginContainer.new()
	margin.set_anchors_preset(Control.PRESET_FULL_RECT)
	margin.add_theme_constant_override("margin_left", 34)
	margin.add_theme_constant_override("margin_right", 34)
	margin.add_theme_constant_override("margin_top", 26)
	margin.add_theme_constant_override("margin_bottom", 26)
	codex_panel.add_child(margin)
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 10)
	margin.add_child(vb)

	var head := HBoxContainer.new()
	vb.add_child(head)
	head.add_child(_label("图 鉴", 15, C_TEXT))
	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(spacer)
	var back := _button("返回大厅", 13, 140)
	back.pressed.connect(func(): _close_title_page(codex_panel))
	head.add_child(back)

	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	vb.add_child(scroll)
	var list := VBoxContainer.new()
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	list.add_theme_constant_override("separation", 6)
	scroll.add_child(list)
	codex_list = list
	_rebuild_codex()


# 图鉴内容含动态数值与说明，切换语言时按当前语言重建。
func _rebuild_codex() -> void:
	if codex_list == null:
		return
	for child in codex_list.get_children():
		codex_list.remove_child(child)
		child.queue_free()
	var list := codex_list

	list.add_child(_codex_section("武器"))
	for weapon_id in Data.WEAPONS.keys():
		var weapon: Dictionary = Data.WEAPONS[weapon_id]
		list.add_child(_codex_row(String(weapon.name), Data.weapon_desc(weapon_id, 1), "Lv1", SkillIcons.get(weapon_id)))

	list.add_child(_codex_section("被动"))
	for passive_id in Data.PASSIVE.keys():
		var passive: Dictionary = Data.PASSIVE[passive_id]
		list.add_child(_codex_row(String(passive.name), Locale.t(String(passive.desc)), Locale.t("上限 %d") % int(passive.max), SkillIcons.get(passive_id)))

	list.add_child(_codex_section("敌人"))
	# 怪物总览图：8 只（6 杂兵 + 2 阶 BOSS）排成 4×2，作为敌人分区开篇。
	var banner := TextureRect.new()
	banner.texture = MonsterBanner
	banner.custom_minimum_size = Vector2(0, 260)
	banner.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	banner.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	banner.mouse_filter = Control.MOUSE_FILTER_IGNORE
	list.add_child(banner)
	list.add_child(_label("怪物总览 · 6 种杂兵 + 2 阶 BOSS", 11, C_DIM))
	list.add_child(_label("精英每 38 秒刷新 · 300 秒出现精英群", 11, C_DIM))
	list.add_child(_codex_row("血月巨像", Locale.t("600 秒降临 · 三阶段 · 血量随阶数成长"), "BOSS", BossIcons["colossus"]))
	list.add_child(_codex_row("血月本体", Locale.t("900 秒降临 · 四阶段 · 击杀即通关"), Locale.t("最终 BOSS"), BossIcons["bloodmoon"]))
	for enemy_id in Data.ENEMIES.keys():
		var enemy: Dictionary = Data.ENEMIES[enemy_id]
		list.add_child(_codex_row(String(enemy.name), Locale.t("生命 %d · 速度 %d · 伤害 %d") % [
			int(enemy.hp), int(enemy.speed), int(enemy.dmg)], Locale.t("Lv%d 经验") % int(enemy.xp), MonsterIcons.get(enemy_id)))

	list.add_child(_codex_section("觉醒配方"))
	for weapon_id in Data.WEAPONS.keys():
		var weapon: Dictionary = Data.WEAPONS[weapon_id]
		var evolve: Dictionary = weapon.evolve
		var need_name := String(Data.PASSIVE[evolve.need].name)
		list.add_child(_codex_row(String(evolve.name),
			Locale.t("%s 满 8 级 + %s Lv%d") % [Locale.t(String(weapon.name)), Locale.t(need_name), int(evolve.need_lv)], "★", SkillIcons.get(weapon_id)))

	list.add_child(_codex_section("祭坛补给"))
	# 祭坛卡片：左侧整幅祭坛插画，右侧规则说明，贴图与武器/被动图标同一套画风。
	var altar_card := HBoxContainer.new()
	altar_card.add_theme_constant_override("separation", 14)
	list.add_child(altar_card)
	var altar_art := TextureRect.new()
	altar_art.texture = AltarIcons["altar"]
	altar_art.custom_minimum_size = Vector2(148, 148)
	altar_art.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	altar_art.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	altar_art.mouse_filter = Control.MOUSE_FILTER_IGNORE
	altar_card.add_child(altar_art)
	var altar_info := VBoxContainer.new()
	altar_info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	altar_info.add_theme_constant_override("separation", 6)
	altar_card.add_child(altar_info)
	altar_info.add_child(_label("血月祭坛", 15, C_BLOOD))
	var altar_rule := _label(Locale.t("每 %d 秒在附近降临，存在 %d 秒；靠近后用局内金币购买，同一时间最多 2 座（联机不生成）") % [
		int(GameConsts.ALTAR_INTERVAL), int(GameConsts.ALTAR_LIFE)], 11, C_DIM)
	altar_rule.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	altar_rule.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	altar_info.add_child(altar_rule)
	for offer in Data.ALTAR_OFFERS:
		var offer_desc := Locale.t(String(offer.desc))
		if bool(offer.get("once", false)):
			offer_desc += " · " + Locale.t("本局限购 1 次")
		list.add_child(_codex_row(Locale.t(String(offer.name)), offer_desc,
			"%d ◆" % int(offer.cost), AltarIcons.get(String(offer.id))))


func _codex_section(text: String) -> Control:
	return _label(text, 13, C_GOLD)


func _codex_row(title: String, desc: String, tag: String, icon: Texture2D = null) -> Control:
	var row := PanelContainer.new()
	row.add_theme_stylebox_override("panel", _sb(Color(1, 1, 1, 0.035), 11, C_LINE))
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 12)
	row.add_child(h)
	if icon != null:
		var pic := TextureRect.new()
		pic.texture = icon
		pic.custom_minimum_size = Vector2(42, 42)
		pic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		pic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
		pic.mouse_filter = Control.MOUSE_FILTER_IGNORE
		h.add_child(pic)
	var title_label := _label(title, 13, C_TEXT)
	title_label.custom_minimum_size = Vector2(150, 0)
	h.add_child(title_label)
	var desc_label := _label(desc, 12, C_DIM)
	desc_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	desc_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	desc_label.custom_minimum_size = Vector2(0, 0)
	h.add_child(desc_label)
	h.add_child(_label(tag, 12, C_CYAN, HORIZONTAL_ALIGNMENT_RIGHT))
	return row


func show_codex() -> void:
	_rebuild_codex()
	_open_title_page(codex_panel)


# ============================ 成就 ============================
func _build_achievements() -> void:
	achievements_panel = _screen(0.0)
	_page_bg(achievements_panel, BgAchievements, 0.66)
	# 徽章视图专属背景：程序化绘制的血月星空，只在徽章视图下显示。
	badge_backdrop = Control.new()
	badge_backdrop.set_script(BadgeBackdrop)
	badge_backdrop.visible = false
	achievements_panel.add_child(badge_backdrop)
	var margin := MarginContainer.new()
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	margin.add_theme_constant_override("margin_left", 34)
	margin.add_theme_constant_override("margin_right", 34)
	margin.add_theme_constant_override("margin_top", 26)
	margin.add_theme_constant_override("margin_bottom", 26)
	achievements_panel.add_child(margin)
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 10)
	margin.add_child(vb)

	var head := HBoxContainer.new()
	vb.add_child(head)
	head.add_child(_label("荣 誉", 18, C_TEXT))
	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(spacer)
	ach_summary = _label("", 12, C_GOLD, HORIZONTAL_ALIGNMENT_RIGHT)
	head.add_child(ach_summary)

	# 视图切换：成就 / 徽章，同一个入口按钮进入后默认显示成就。
	ach_view_tabs = HBoxContainer.new()
	ach_view_tabs.add_theme_constant_override("separation", 8)
	vb.add_child(ach_view_tabs)

	ach_view = VBoxContainer.new()
	ach_view.size_flags_vertical = Control.SIZE_EXPAND_FILL
	ach_view.add_theme_constant_override("separation", 10)
	vb.add_child(ach_view)

	var hint := _label("按顺序解锁：完成当前成就后自动开放下一项，奖励金币；局内进度实时累计", 12, C_DIM)
	hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	hint.custom_minimum_size = Vector2(0, 0)
	ach_view.add_child(hint)

	ach_tabs = HBoxContainer.new()
	ach_tabs.add_theme_constant_override("separation", 8)
	ach_view.add_child(ach_tabs)

	ach_view.add_child(_label("里 程 碑（每完成 10 项一次性奖励）", 12, C_DIM))
	ach_milestones_box = HBoxContainer.new()
	ach_milestones_box.add_theme_constant_override("separation", 8)
	ach_view.add_child(ach_milestones_box)

	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	ach_view.add_child(scroll)
	ach_list = GridContainer.new()
	ach_list.columns = 2
	ach_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	ach_list.add_theme_constant_override("h_separation", 12)
	ach_list.add_theme_constant_override("v_separation", 10)
	scroll.add_child(ach_list)

	# —— 徽章视图 ——
	badge_view = VBoxContainer.new()
	badge_view.size_flags_vertical = Control.SIZE_EXPAND_FILL
	badge_view.add_theme_constant_override("separation", 10)
	badge_view.visible = false
	vb.add_child(badge_view)
	var badge_hint := _label("完成成就、收集角色皮肤或达成高难挑战即可永久解锁；进度按账号累计", 12, C_DIM)
	badge_hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	badge_view.add_child(badge_hint)
	var badge_scroll := ScrollContainer.new()
	badge_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	badge_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	badge_view.add_child(badge_scroll)
	badge_list = GridContainer.new()
	badge_list.columns = 5
	badge_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	badge_list.add_theme_constant_override("h_separation", 10)
	badge_list.add_theme_constant_override("v_separation", 10)
	badge_scroll.add_child(badge_list)

	var foot := HBoxContainer.new()
	vb.add_child(foot)
	var foot_spacer := Control.new()
	foot_spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	foot.add_child(foot_spacer)
	var back := _action_button("返回大厅")
	back.pressed.connect(func(): _close_title_page(achievements_panel))
	foot.add_child(back)


func show_achievements() -> void:
	var saved := String(Save.data.get("difficulty", "normal"))
	ach_difficulty = saved if Data.DIFFICULTY_ORDER.has(saved) else "normal"
	# 需求：入口按钮先进入成就视图，徽章由页内切换进入。
	ach_mode = "achievements"
	_open_title_page(achievements_panel)
	refresh_achievements()


func refresh_achievements() -> void:
	if ach_list == null:
		return
	_fill_ach_view_tabs()
	var badges := ach_mode == "badges"
	ach_view.visible = not badges
	badge_view.visible = badges
	if badge_backdrop != null:
		badge_backdrop.visible = badges
	if badges:
		_refresh_badges()
		return
	for child in ach_list.get_children():
		ach_list.remove_child(child)
		child.queue_free()
	var set: Array = Data.ach_set(ach_difficulty)
	var done := Save.achievement_completed_count(ach_difficulty)
	ach_summary.text = Locale.t("已完成 %d / %d") % [done, set.size()]
	_fill_ach_tabs()
	_fill_milestones(done)
	for index in set.size():
		ach_list.add_child(_achievement_card(ach_difficulty, index, done))


func _fill_ach_view_tabs() -> void:
	if ach_view_tabs == null:
		return
	for child in ach_view_tabs.get_children():
		ach_view_tabs.remove_child(child)
		child.queue_free()
	for mode in [["achievements", "成 就"], ["badges", "徽 章"]]:
		var active: bool = ach_mode == String(mode[0])
		var tab := _button(String(mode[1]), 14, 0, active)
		tab.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		tab.custom_minimum_size = Vector2(0, 40)
		tab.pressed.connect(_set_ach_mode.bind(String(mode[0])))
		ach_view_tabs.add_child(tab)


func _set_ach_mode(mode: String) -> void:
	if ach_mode == mode:
		return
	ach_mode = mode
	Audio.play("click")
	refresh_achievements()


func _refresh_badges() -> void:
	if badge_list == null:
		return
	for child in badge_list.get_children():
		badge_list.remove_child(child)
		child.queue_free()
	var unlocked := Save.badge_unlocked_count()
	var total: int = Data.BADGES.size()
	ach_summary.text = Locale.t("已解锁 %d / %d") % [unlocked, total]
	for badge in Data.BADGES:
		badge_list.add_child(_badge_card(badge))


func _badge_card(badge: Dictionary) -> PanelContainer:
	var owned := Save.badge_owned(String(badge.id))
	var progress := Save.badge_progress(badge)
	var target := maxi(1, int(badge.target))
	var ratio := 1.0 if owned else clampf(float(progress) / float(target), 0.0, 1.0)
	var accent := C_GOLD if owned else Color(0.45, 0.48, 0.56)
	var style := _sb(Color(0.30, 0.22, 0.07, 0.42) if owned else Color(1, 1, 1, 0.025), Tokens.RADIUS_CARD,
		accent if owned else C_LINE, 1)
	style.content_margin_left = 10
	style.content_margin_right = 10
	style.content_margin_top = 10
	style.content_margin_bottom = 10
	var card := PanelContainer.new()
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	card.custom_minimum_size = Vector2(0, 158)
	card.add_theme_stylebox_override("panel", style)
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 3)
	card.add_child(vb)

	var icon := AchievementIcon.new()
	icon.custom_minimum_size = Vector2(56, 56)
	icon.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	var state := 2 if owned else (0 if progress <= 0 else 1)
	icon.setup(Data.badge_metric(badge), Data.badge_rank(badge), state)
	vb.add_child(icon)

	var name_color := C_TEXT if owned else Color(0.62, 0.65, 0.72)
	vb.add_child(_label(Data.badge_name(badge), 13, name_color, HORIZONTAL_ALIGNMENT_CENTER))
	var desc := _label(Data.badge_desc(badge), 10, C_DIM, HORIZONTAL_ALIGNMENT_CENTER)
	desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	desc.max_lines_visible = 2
	desc.custom_minimum_size = Vector2(0, 26)
	vb.add_child(desc)
	var sp := Control.new()
	sp.size_flags_vertical = Control.SIZE_EXPAND_FILL
	sp.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vb.add_child(sp)
	vb.add_child(_ach_bar(ratio, accent))
	var status := Locale.t("已解锁") if owned else Locale.t("进度 %d / %d") % [mini(progress, target), target]
	vb.add_child(_label(status, 10, accent if owned else Color(0.52, 0.55, 0.64), HORIZONTAL_ALIGNMENT_CENTER))
	return card


func _fill_ach_tabs() -> void:
	if ach_tabs == null:
		return
	for child in ach_tabs.get_children():
		ach_tabs.remove_child(child)
		child.queue_free()
	for id in Data.DIFFICULTY_ORDER:
		var active: bool = String(id) == ach_difficulty
		var tab := _button(String(Data.DIFFICULTIES[id].name), 13, 0, active)
		tab.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		tab.custom_minimum_size = Vector2(0, 38)
		tab.pressed.connect(_on_ach_difficulty_pressed.bind(String(id)))
		ach_tabs.add_child(tab)


func _on_ach_difficulty_pressed(id: String) -> void:
	if ach_difficulty == id:
		return
	ach_difficulty = id
	refresh_achievements()
	Audio.play("click")


func _fill_milestones(done: int) -> void:
	if ach_milestones_box == null:
		return
	for child in ach_milestones_box.get_children():
		ach_milestones_box.remove_child(child)
		child.queue_free()
	for i in Save.ACH_MILESTONES.size():
		var need: int = Save.ACH_MILESTONES[i]
		var gold: int = Save.ACH_MILESTONE_GOLD[i]
		var claimed := Save.milestone_claimed(ach_difficulty, need)
		var reached := done >= need
		var bg := Color(1, 1, 1, 0.03)
		var border := C_LINE
		var accent := C_DIM
		if claimed:
			bg = Color(0.08, 0.24, 0.18, 0.50)
			border = Color(0.45, 0.90, 0.65, 0.52)
			accent = C_GREEN
		elif reached:
			bg = Color(0.30, 0.22, 0.07, 0.55)
			border = Color(0.95, 0.72, 0.28, 0.62)
			accent = C_GOLD
		var style := _sb(bg, 10, border, 1)
		style.content_margin_left = 10
		style.content_margin_right = 10
		style.content_margin_top = 6
		style.content_margin_bottom = 6
		var chip := PanelContainer.new()
		chip.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		chip.add_theme_stylebox_override("panel", style)
		var box := VBoxContainer.new()
		box.add_theme_constant_override("separation", 1)
		chip.add_child(box)
		box.add_child(_fmt_label("%d 项%s", [need, " ✓" if claimed else ""], 13, accent))
		box.add_child(_fmt_label("+%d ◆", [gold], 11, accent))
		ach_milestones_box.add_child(chip)


func _achievement_card(difficulty: String, index: int, done: int) -> PanelContainer:
	var set: Array = Data.ach_set(difficulty)
	var achievement: Dictionary = set[index]
	var progress := Save.achievement_active_progress(difficulty)
	var state := 2 if index < done else (1 if index == done else 0)
	var bg := Color(1, 1, 1, 0.025)
	var border := C_LINE
	var accent := C_DIM
	if state == 1:
		bg = Color(0.30, 0.22, 0.07, 0.55)
		border = Color(0.95, 0.72, 0.28, 0.62)
		accent = Color("e8b64c")
	elif state == 2:
		bg = Color(0.08, 0.24, 0.18, 0.48)
		border = Color(0.45, 0.90, 0.65, 0.52)
		accent = Color("5fd39a")
	var style := _sb(bg, 14, border, 1)
	style.content_margin_left = 12
	style.content_margin_right = 14
	style.content_margin_top = 10
	style.content_margin_bottom = 10
	var card := PanelContainer.new()
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	card.custom_minimum_size = Vector2(0, 88)
	card.add_theme_stylebox_override("panel", style)
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 12)
	card.add_child(h)

	var icon := AchievementIcon.new()
	icon.custom_minimum_size = Vector2(62, 62)
	icon.setup(String(achievement.kind), Data.ach_rank(index), state)
	h.add_child(icon)

	var info := VBoxContainer.new()
	info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	info.add_theme_constant_override("separation", 3)
	h.add_child(info)
	var title_row := HBoxContainer.new()
	info.add_child(title_row)
	var name_label := _label(Data.ach_name(achievement), 14, C_TEXT if state > 0 else Color(0.62, 0.65, 0.72))
	name_label.text = Data.ach_name(achievement)
	title_row.add_child(name_label)
	var title_spacer := Control.new()
	title_spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title_spacer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	title_row.add_child(title_spacer)
	title_row.add_child(_label("+%d ◆" % Data.ach_reward(index), 11, C_GOLD))
	var desc := _label(Data.ach_desc(achievement), 11, C_DIM)
	desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	desc.custom_minimum_size = Vector2(0, 0)
	info.add_child(desc)
	info.add_child(_ach_bar(_achievement_ratio(achievement, state, progress), accent))
	var foot := HBoxContainer.new()
	info.add_child(foot)
	var status_text := Locale.t("已完成") if state == 2 else (
		_ach_progress_text(achievement, progress) if state == 1 else Locale.t("完成上一项后解锁"))
	foot.add_child(_label(status_text, 10, accent if state > 0 else Color(0.45, 0.48, 0.56)))
	return card


func _achievement_ratio(achievement: Dictionary, state: int, progress: float) -> float:
	if state == 2:
		return 1.0
	if state == 0:
		return 0.0
	var target := maxf(1.0, float(achievement.target))
	return clampf(progress / target, 0.0, 1.0)


func _ach_progress_text(achievement: Dictionary, progress: float) -> String:
	var target := maxf(1.0, float(achievement.target))
	return Locale.t("进度 %d / %d") % [int(minf(progress, target)), int(target)]


func _ach_bar(ratio: float, color: Color) -> ProgressBar:
	var bar := ProgressBar.new()
	bar.max_value = 100.0
	bar.value = clampf(ratio, 0.0, 1.0) * 100.0
	bar.show_percentage = false
	bar.custom_minimum_size = Vector2(0, 6)
	bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var back := StyleBoxFlat.new()
	back.bg_color = Color(1, 1, 1, 0.10)
	back.set_corner_radius_all(3)
	var fill := StyleBoxFlat.new()
	fill.bg_color = color
	fill.set_corner_radius_all(3)
	bar.add_theme_stylebox_override("background", back)
	bar.add_theme_stylebox_override("fill", fill)
	return bar


func _refresh_achievement_line() -> void:
	if ach_line == null:
		return
	var difficulty := "normal"
	if game != null and game.state != "idle":
		var running := String(game.run.get("difficulty", ""))
		if Data.DIFFICULTY_ORDER.has(running):
			difficulty = running
	else:
		var saved := String(Save.data.get("difficulty", "normal"))
		if Data.DIFFICULTY_ORDER.has(saved):
			difficulty = saved
	var active := Save.achievement_active(difficulty)
	if active.is_empty():
		ach_line.text = Locale.t("成就 · 已完成 %d / %d") % [Save.achievement_completed_count(difficulty), Data.ach_set(difficulty).size()]
		return
	ach_line.text = Locale.t("成就 · %s  %s") % [Data.ach_name(active),
		_ach_progress_text(active, Save.achievement_active_progress(difficulty))]


func _build_accounts() -> void:
	account_panel = Control.new()
	account_panel.set_anchors_preset(Control.PRESET_FULL_RECT)
	account_panel.visible = false
	account_panel.mouse_filter = Control.MOUSE_FILTER_STOP
	title_screen.add_child(account_panel)
	var bg := ColorRect.new()
	bg.color = Color(0.03, 0.035, 0.07, 1.0)
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	account_panel.add_child(bg)

	var cc := _center(account_panel)
	var vb := _panel(560, cc)
	vb.add_child(_label("本 机 账 号", 22, C_TEXT, HORIZONTAL_ALIGNMENT_CENTER))
	vb.add_child(_label("每个账号独立保存金币、强化、角色、皮肤和战绩", 12, C_DIM, HORIZONTAL_ALIGNMENT_CENTER))
	account_current_label = _label("", 15, C_CYAN, HORIZONTAL_ALIGNMENT_CENTER)
	vb.add_child(account_current_label)

	vb.add_child(_label("注册新账号", 13, C_TEXT))
	account_name_input = LineEdit.new()
	account_name_input.placeholder_text = "输入名字，最多 16 个字符"
	account_name_input.max_length = 16
	account_name_input.custom_minimum_size = Vector2(0, 44)
	account_name_input.add_theme_font_size_override("font_size", 14)
	account_name_input.add_theme_stylebox_override("normal", _sb(Color(1, 1, 1, 0.05), 10, C_LINE))
	account_name_input.add_theme_stylebox_override("focus", _sb(Color(1, 1, 1, 0.07), 10, C_CYAN))
	account_name_input.text_submitted.connect(_on_register_name_submitted)
	vb.add_child(account_name_input)
	var register := _button("注册并登录", 14, 0, true)
	register.pressed.connect(_on_register_pressed)
	vb.add_child(register)

	vb.add_child(_label("登录已有账号", 13, C_TEXT))
	account_picker = OptionButton.new()
	account_picker.custom_minimum_size = Vector2(0, 42)
	account_picker.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	account_picker.add_theme_font_size_override("font_size", 14)
	account_picker.add_theme_stylebox_override("normal", _sb(Color(1, 1, 1, 0.05), 10, C_LINE))
	account_picker.add_theme_stylebox_override("hover", _sb(Color(1, 1, 1, 0.09), 10, C_CYAN))
	account_picker.add_theme_stylebox_override("pressed", _sb(Color(1, 1, 1, 0.08), 10, C_CYAN))
	_prepare_button_feedback(account_picker, C_CYAN)
	vb.add_child(account_picker)
	account_login_btn = _button("登录选中账号", 14, 0)
	account_login_btn.pressed.connect(_on_login_pressed)
	vb.add_child(account_login_btn)

	vb.add_child(_label("修改账号名字（作用于所选账号）", 13, C_TEXT))
	rename_input = LineEdit.new()
	rename_input.placeholder_text = "输入新的账号名字，最多 16 个字符"
	rename_input.max_length = 16
	rename_input.custom_minimum_size = Vector2(0, 44)
	rename_input.add_theme_font_size_override("font_size", 14)
	rename_input.add_theme_stylebox_override("normal", _sb(Color(1, 1, 1, 0.05), 10, C_LINE))
	rename_input.add_theme_stylebox_override("focus", _sb(Color(1, 1, 1, 0.07), 10, C_CYAN))
	rename_input.text_submitted.connect(_on_rename_name_submitted)
	vb.add_child(rename_input)
	var rename_btn := _button("重命名所选账号", 14, 0)
	rename_btn.pressed.connect(_on_rename_pressed)
	vb.add_child(rename_btn)

	account_message = _label("", 12, Color("ff6b7f"), HORIZONTAL_ALIGNMENT_CENTER)
	account_message.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	vb.add_child(account_message)
	var back := _button("返回大厅", 13, 140)
	back.pressed.connect(close_accounts)
	vb.add_child(back)
	var delete_btn := _button("注销所选账号", 13, 140)
	delete_btn.add_theme_color_override("font_color", Color("ff6b7f"))
	delete_btn.pressed.connect(show_delete_account)
	vb.add_child(delete_btn)


func show_accounts() -> void:
	refresh_accounts(Save.account_names(), Save.current_name)
	account_name_input.text = ""
	if rename_input != null:
		rename_input.text = ""
	account_message.text = ""
	_open_title_page(account_panel)
	account_name_input.grab_focus()


func close_accounts() -> void:
	_close_title_page(account_panel)


func refresh_accounts(names: Array, current: String) -> void:
	current_account_label.text = Locale.t("当前账号：%s") % current
	account_current_label.text = Locale.t("当前账号：%s") % current
	account_picker.clear()
	var selected := 0
	for i in names.size():
		var account_name := String(names[i])
		account_picker.add_item(account_name)
		if account_name == current:
			selected = i
	if names.size() > 0:
		account_picker.select(selected)
	account_login_btn.disabled = names.is_empty()


func account_feedback(message: String, success := false) -> void:
	account_message.text = Locale.t(message)
	account_message.add_theme_color_override("font_color", C_GREEN if success else Color("ff6b7f"))


func title_overlay_open() -> bool:
	return _any_title_page_open()


# 结算界面是否可见：供入口脚本接管 R 键重开。
func over_visible() -> bool:
	return _page_open(over_screen)


# Esc 逐层返回：先关闭嵌套弹窗，再关闭设置子页，最后回到主大厅。
func back() -> bool:
	if _page_open(delete_panel):
		close_delete_account()
		return true
	if _page_open(records_confirm_panel):
		hide_records_confirm()
		return true
	if _page_open(lan_exit_screen):
		hide_lan_exit_confirm()
		return true
	for page in [account_panel, skin_panel, help_panel, codex_panel, achievements_panel,
		settings_panel, shop_panel, supply_panel, records_panel, lan_panel]:
		if _page_open(page):
			if page == lan_panel:
				_on_lan_back()
			elif page == account_panel:
				close_accounts()
			else:
				_close_title_page(page)
			return true
	if _page_open(over_screen):
		hub_pressed.emit()
		return true
	return false


func _on_register_pressed() -> void:
	account_register_requested.emit(account_name_input.text)


func _on_register_name_submitted(_text: String) -> void:
	_on_register_pressed()


func _on_login_pressed() -> void:
	var index := account_picker.selected
	if index < 0:
		account_feedback("请选择一个已有账号")
		return
	account_login_requested.emit(account_picker.get_item_text(index))


func _on_rename_name_submitted(_text: String) -> void:
	_on_rename_pressed()


func _on_rename_pressed() -> void:
	var index := account_picker.selected
	var target := account_picker.get_item_text(index) if index >= 0 else ""
	if target.is_empty():
		target = Save.current_name
	if target.is_empty():
		account_feedback("请选择一个已有账号")
		return
	account_rename_requested.emit(target, rename_input.text)


func _build_skins() -> void:
	skin_panel = Control.new()
	skin_panel.set_anchors_preset(Control.PRESET_FULL_RECT)
	skin_panel.visible = false
	skin_panel.mouse_filter = Control.MOUSE_FILTER_STOP
	title_screen.add_child(skin_panel)
	_page_bg(skin_panel, BgSkins, 0.58)

	var margin := MarginContainer.new()
	margin.set_anchors_preset(Control.PRESET_FULL_RECT)
	margin.add_theme_constant_override("margin_left", 34)
	margin.add_theme_constant_override("margin_right", 34)
	margin.add_theme_constant_override("margin_top", 26)
	margin.add_theme_constant_override("margin_bottom", 26)
	skin_panel.add_child(margin)
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 10)
	margin.add_child(vb)

	var head := HBoxContainer.new()
	vb.add_child(head)
	head.add_child(_label("小 球 皮 肤", 15, C_TEXT))
	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(spacer)
	skin_gold = _label("", 14, C_GOLD, HORIZONTAL_ALIGNMENT_RIGHT)
	head.add_child(skin_gold)
	var skin_hint := _label("账号等级取历史最高单局角色等级；等级和金币都满足才能购买", 12, C_DIM)
	skin_hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	skin_hint.custom_minimum_size = Vector2(0, 0)
	vb.add_child(skin_hint)

	var preview_row := HBoxContainer.new()
	preview_row.add_theme_constant_override("separation", 14)
	vb.add_child(preview_row)
	skin_preview = SkinPreview.new()
	skin_preview.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	preview_row.add_child(skin_preview)
	var preview_info := VBoxContainer.new()
	preview_info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	preview_info.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	preview_info.add_theme_constant_override("separation", 4)
	preview_row.add_child(preview_info)
	preview_info.add_child(_label("皮肤预览", 11, C_CYAN))
	skin_preview_name = _label("", 18, C_TEXT)
	preview_info.add_child(skin_preview_name)
	skin_preview_desc = _label("", 12, C_DIM)
	skin_preview_desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	preview_info.add_child(skin_preview_desc)
	skin_preview_state = _label("", 11, C_GOLD)
	preview_info.add_child(skin_preview_state)
	preview_info.add_child(_label("悬停或点击列表中的皮肤即可切换预览", 10, C_DIM))

	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	vb.add_child(scroll)
	skin_list = VBoxContainer.new()
	skin_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	skin_list.add_theme_constant_override("separation", 8)
	scroll.add_child(skin_list)

	skin_message = _label("", 12, Color("ff6b7f"), HORIZONTAL_ALIGNMENT_CENTER)
	skin_message.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	vb.add_child(skin_message)
	var back := _button("返回大厅", 13, 140)
	back.pressed.connect(func(): _close_title_page(skin_panel))
	vb.add_child(back)


func show_skins() -> void:
	skin_message.text = ""
	_refresh_skins()
	_open_title_page(skin_panel)


func _refresh_skins() -> void:
	if skin_list == null:
		return
	skin_gold.text = Locale.t("账号 Lv%d · %d ◆") % [int(_save.get("best_level", 1)), int(_save.get("gold", 0))]
	for child in skin_list.get_children():
		child.queue_free()
	_skin_rows.clear()
	var owned: Array = _save.get("skins", ["classic"])
	var selected := String(_save.get("skin", "classic"))
	for id in Data.SKINS.keys():
		var skin: Dictionary = Data.SKINS[id]
		var sid := String(id)
		var is_owned := owned.has(sid)
		var is_selected := selected == sid
		var row := PanelContainer.new()
		row.add_theme_stylebox_override("panel", _sb(Color(1, 1, 1, 0.035), 11, C_LINE))
		row.mouse_filter = Control.MOUSE_FILTER_STOP
		row.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		row.mouse_entered.connect(_preview_skin.bind(sid))
		row.gui_input.connect(_on_skin_row_input.bind(sid))
		skin_list.add_child(row)
		_skin_rows[sid] = row
		var h := HBoxContainer.new()
		h.add_theme_constant_override("separation", 12)
		row.add_child(h)
		var info := VBoxContainer.new()
		info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		info.add_theme_constant_override("separation", 2)
		h.add_child(info)
		info.add_child(_label(String(skin.name), 14, C_TEXT))
		var skin_desc := _label(String(skin.desc), 11, C_DIM)
		skin_desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		skin_desc.custom_minimum_size = Vector2(0, 0)
		info.add_child(skin_desc)
		var requirement := Locale.t("已拥有，可随时使用") if is_owned else Locale.t("需要账号 Lv%d · %d ◆") % [int(skin.level), int(skin.cost)]
		var requirement_label := _label(requirement, 11, C_GOLD)
		requirement_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		requirement_label.custom_minimum_size = Vector2(0, 0)
		info.add_child(requirement_label)
		var button_text := Locale.t("使用中") if is_selected else (Locale.t("使用") if is_owned else Locale.t("购买"))
		var buy := _button(button_text, 12, 100, not is_owned and not is_selected)
		buy.disabled = is_selected
		buy.mouse_entered.connect(_preview_skin.bind(sid))
		buy.pressed.connect(_on_skin_button.bind(sid))
		h.add_child(buy)
	_preview_skin_id = ""
	_preview_skin(selected)


# 预览与列表共用同一套皮肤数据，悬停、点击或切换装备后立即同步。
func _preview_skin(id: String) -> void:
	if skin_preview == null or not Data.SKINS.has(id) or _preview_skin_id == id:
		return
	_preview_skin_id = id
	var skin: Dictionary = Data.SKINS[id]
	skin_preview.set_skin(id)
	skin_preview_name.text = Locale.t(String(skin.name))
	skin_preview_desc.text = Locale.t(String(skin.desc))
	var owned: Array = _save.get("skins", ["classic"])
	if String(_save.get("skin", "classic")) == id:
		skin_preview_state.text = Locale.t("使用中")
		skin_preview_state.add_theme_color_override("font_color", C_CYAN)
	elif owned.has(id):
		skin_preview_state.text = Locale.t("已拥有，可随时使用")
		skin_preview_state.add_theme_color_override("font_color", C_GOLD)
	else:
		skin_preview_state.text = Locale.t("需要账号 Lv%d · %d ◆") % [int(skin.level), int(skin.cost)]
		skin_preview_state.add_theme_color_override("font_color", C_GOLD)
	for rid in _skin_rows.keys():
		var row: PanelContainer = _skin_rows[rid]
		var active := String(rid) == id
		row.add_theme_stylebox_override("panel", _sb(Color(1, 1, 1, 0.075 if active else 0.035), 11, C_CYAN if active else C_LINE))


func _on_skin_row_input(event: InputEvent, id: String) -> void:
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		_preview_skin(id)


func _on_skin_button(id: String) -> void:
	skin_requested.emit(id)


func skin_feedback(message: String, success := false) -> void:
	skin_message.text = Locale.t(message)
	skin_message.add_theme_color_override("font_color", C_GREEN if success else Color("ff6b7f"))


# ============================ 作战记录 ============================
func _option(items: Array) -> OptionButton:
	var option := OptionButton.new()
	option.custom_minimum_size = Vector2(0, 42)
	option.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	option.add_theme_font_size_override("font_size", 12)
	option.add_theme_stylebox_override("normal", _sb(Color(1, 1, 1, 0.055), 11, C_LINE))
	option.add_theme_stylebox_override("hover", _sb(Color(1, 1, 1, 0.10), 11, C_CYAN))
	option.add_theme_stylebox_override("pressed", _sb(Color(1, 1, 1, 0.08), 11, C_CYAN))
	option.add_theme_stylebox_override("focus", _sb(Color(1, 1, 1, 0.025), 11, C_CYAN, 2))
	option.set_meta("locale_items", items)
	for text in items:
		option.add_item(Locale.t(String(text)))
	_prepare_button_feedback(option, C_CYAN)
	return option


func _build_records() -> void:
	records_panel = Control.new()
	records_panel.set_anchors_preset(Control.PRESET_FULL_RECT)
	records_panel.visible = false
	records_panel.mouse_filter = Control.MOUSE_FILTER_STOP
	title_screen.add_child(records_panel)
	_page_bg(records_panel, BgRecords, 0.62)
	var backdrop := RecordsBackdrop.new()
	records_panel.add_child(backdrop)

	var margin := MarginContainer.new()
	margin.set_anchors_preset(Control.PRESET_FULL_RECT)
	margin.add_theme_constant_override("margin_left", 34)
	margin.add_theme_constant_override("margin_right", 34)
	margin.add_theme_constant_override("margin_top", 26)
	margin.add_theme_constant_override("margin_bottom", 26)
	records_panel.add_child(margin)
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 10)
	margin.add_child(vb)

	var head := HBoxContainer.new()
	vb.add_child(head)
	head.add_child(_label("作 战 记 录", 15, C_TEXT))
	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(spacer)
	records_summary = _label("", 12, C_GOLD, HORIZONTAL_ALIGNMENT_RIGHT)
	head.add_child(records_summary)
	vb.add_child(_label("按时间、BOSS 击杀与耗时筛选历史作战；未完成的单机对局可直接继续", 12, C_DIM))

	var body := HBoxContainer.new()
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.add_theme_constant_override("separation", 18)
	vb.add_child(body)

	var left := VBoxContainer.new()
	left.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	left.add_theme_constant_override("separation", 10)
	body.add_child(left)

	var filters := HBoxContainer.new()
	filters.add_theme_constant_override("separation", 10)
	left.add_child(filters)
	records_time_filter = _option(["全部时间", "最近 7 天", "最近 30 天"])
	filters.add_child(records_time_filter)
	records_boss_filter = _option(["全部 BOSS", "已击杀", "未击杀"])
	filters.add_child(records_boss_filter)
	records_duration_filter = _option(["全部时长", "5 分钟以内", "6-10 分钟", "11 分钟以上"])
	filters.add_child(records_duration_filter)
	records_time_filter.item_selected.connect(func(_index: int): refresh_records())
	records_boss_filter.item_selected.connect(func(_index: int): refresh_records())
	records_duration_filter.item_selected.connect(func(_index: int): refresh_records())

	var stats := HBoxContainer.new()
	stats.add_theme_constant_override("separation", 10)
	left.add_child(stats)
	var kills_chip := _stat_chip("总击杀")
	stats.add_child(kills_chip[0])
	records_stat_kills = kills_chip[1]
	var boss_chip := _stat_chip("BOSS 击杀次数")
	stats.add_child(boss_chip[0])
	records_stat_boss = boss_chip[1]
	var average_chip := _stat_chip("平均时长")
	stats.add_child(average_chip[0])
	records_stat_average = average_chip[1]

	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	left.add_child(scroll)
	records_list = VBoxContainer.new()
	records_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	records_list.add_theme_constant_override("separation", 8)
	scroll.add_child(records_list)

	records_message = _label("", 12, Color("ff6b7f"), HORIZONTAL_ALIGNMENT_CENTER)
	records_message.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	left.add_child(records_message)

	var actions_panel := PanelContainer.new()
	records_actions_panel = actions_panel
	actions_panel.custom_minimum_size = Vector2(212, 0)
	actions_panel.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	actions_panel.add_theme_stylebox_override("panel", _card_style(16))
	body.add_child(actions_panel)
	var actions := VBoxContainer.new()
	actions.add_theme_constant_override("separation", 10)
	actions_panel.add_child(actions)
	actions.add_child(_label("操作", 11, C_DIM))
	var export_btn := _action_button("导出 CSV")
	export_btn.pressed.connect(func(): battle_records_export_requested.emit())
	actions.add_child(export_btn)
	actions.add_child(_label("导出位置", 10, C_DIM))
	records_export_hint = _label("", 10, C_DIM)
	records_export_hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	actions.add_child(records_export_hint)
	var open_export_btn := _action_button("打开导出位置")
	open_export_btn.pressed.connect(func(): records_export_open_requested.emit())
	actions.add_child(open_export_btn)
	var clear_btn := _action_button("清除历史")
	clear_btn.pressed.connect(_ask_clear_history)
	actions.add_child(clear_btn)
	var back := _action_button("返回大厅")
	back.pressed.connect(func(): _close_title_page(records_panel))
	actions.add_child(back)

	_build_records_confirm()


func _card_style(radius: int, bg := Color(1, 1, 1, 0.028)) -> StyleBoxFlat:
	var style := _sb(bg, radius, C_LINE)
	style.content_margin_left = 16
	style.content_margin_right = 16
	style.content_margin_top = 18
	style.content_margin_bottom = 18
	return style


func _stat_chip(caption: String) -> Array:
	var card := PanelContainer.new()
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var style := _sb(Color(1, 1, 1, 0.035), 12, C_LINE)
	style.content_margin_left = 14
	style.content_margin_right = 14
	style.content_margin_top = 10
	style.content_margin_bottom = 10
	card.add_theme_stylebox_override("panel", style)
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 2)
	card.add_child(vb)
	var value := _label("0", 17, C_TEXT)
	vb.add_child(value)
	vb.add_child(_label(caption, 10, C_DIM))
	return [card, value]


# 右侧操作按钮：尺寸、内边距、间距统一，并带 0.24 秒的悬停过渡。
func _action_button(txt: String, primary := false) -> Button:
	var b := _button(txt, 13, 0, primary)
	b.custom_minimum_size = Vector2(0, 46)
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var base_bg := C_BLOOD.darkened(0.34) if primary else Color(1, 1, 1, 0.055)
	var base_border := C_BLOOD if primary else Color(1, 1, 1, 0.12)
	var hover_bg := C_BLOOD.darkened(0.16) if primary else Color(1, 1, 1, 0.115)
	var hover_border := C_BLOOD.lightened(0.12) if primary else Color(1, 1, 1, 0.30)
	var style := _sb(base_bg, 12, base_border)
	style.content_margin_top = 12
	style.content_margin_bottom = 12
	style.shadow_color = Color(0, 0, 0, 0)
	style.shadow_size = 0
	style.shadow_offset = Vector2(0, 3)
	for state in ["normal", "hover", "pressed", "focus"]:
		b.add_theme_stylebox_override(state, style)
	b.add_theme_stylebox_override("disabled", _sb(Color(1, 1, 1, 0.03), 12, C_LINE))
	b.set_meta("base_bg", base_bg)
	b.set_meta("base_border", base_border)
	b.set_meta("hover_bg", hover_bg)
	b.set_meta("hover_border", hover_border)
	b.set_meta("hover_glow", Color(0.62, 0.12, 0.22, 0.35) if primary else Color(0.37, 0.89, 1.0, 0.22))
	b.set_meta("base_shadow", Tokens.SHADOW_NONE)
	b.set_meta("hover_shadow", Tokens.SHADOW_DEEP)
	_bind_button_feedback(b)
	return b


# 主界面按钮：等宽等高、厚底边立体造型，悬停时抬升并放大柔光。
func _title_button(txt: String, primary := false) -> Button:
	var b := Button.new()
	b.set_meta("locale_source", txt)
	b.text = Locale.t(txt)
	b.custom_minimum_size = Vector2(0, 54)
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	b.add_theme_font_size_override("font_size", 15)
	b.add_theme_color_override("font_color", Color(1, 1, 1) if primary else C_TEXT)
	b.add_theme_color_override("font_hover_color", Color(1, 1, 1))
	var base_bg := C_BLOOD.darkened(0.26) if primary else Color(0.105, 0.12, 0.175)
	var base_edge := C_BLOOD.darkened(0.64) if primary else Color(0.028, 0.032, 0.058)
	var hover_bg := C_BLOOD.darkened(0.08) if primary else Color(0.15, 0.17, 0.245)
	var hover_edge := C_BLOOD.darkened(0.44) if primary else Color(0.06, 0.07, 0.11)
	var style := _sb(base_bg, 13, base_edge)
	style.set_border_width_all(1)
	style.border_width_bottom = 4
	style.content_margin_top = 12
	style.content_margin_bottom = 14
	style.shadow_color = Color(0, 0, 0, 0.45)
	style.shadow_size = 8
	style.shadow_offset = Vector2(0, 5)
	for state in ["normal", "hover", "pressed", "focus"]:
		b.add_theme_stylebox_override(state, style)
	b.add_theme_stylebox_override("disabled", _sb(Color(1, 1, 1, 0.03), 13, C_LINE))
	b.set_meta("base_bg", base_bg)
	b.set_meta("base_border", base_edge)
	b.set_meta("hover_bg", hover_bg)
	b.set_meta("hover_border", hover_edge)
	b.set_meta("hover_glow", Color(0.72, 0.13, 0.24, 0.42) if primary else Color(0.37, 0.89, 1.0, 0.26))
	b.set_meta("base_shadow", Tokens.SHADOW_SOFT)
	b.set_meta("hover_shadow", Tokens.SHADOW_DEEP)
	_bind_button_feedback(b)
	return b


func _animate_action(b: Button, entered: bool) -> void:
	if not is_instance_valid(b):
		return
	b.set_meta("feedback_hovered", entered and not b.disabled)
	_update_button_feedback(b)


# 悬停轻响：禁用态按钮不发声。
func _hover_blip(b: Button) -> void:
	if is_instance_valid(b) and not b.disabled:
		Audio.play("hover")


func _press_action(b: Button, down: bool) -> void:
	if not is_instance_valid(b):
		return
	b.set_meta("feedback_down", down and not b.disabled)
	_update_button_feedback(b)


func _update_button_feedback(b: Button) -> void:
	var running = b.get_meta("hover_tween") if b.has_meta("hover_tween") else null
	if running != null and is_instance_valid(running):
		running.kill()
	var style := b.get_theme_stylebox("normal") as StyleBoxFlat
	if style == null:
		return
	var hovered := bool(b.get_meta("feedback_hovered", false)) and not b.disabled
	var down := bool(b.get_meta("feedback_down", false)) and hovered and not b.disabled
	var duration := BUTTON_PRESS_TIME if down else BUTTON_HOVER_TIME
	var target_scale := Vector2(Tokens.PRESS_SCALE, Tokens.PRESS_SCALE) if down else (Vector2(Tokens.HOVER_SCALE, Tokens.HOVER_SCALE) if hovered else Vector2.ONE)
	var tween := b.create_tween()
	tween.set_parallel(true)
	tween.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	tween.tween_property(style, "bg_color", b.get_meta("hover_bg") if hovered else b.get_meta("base_bg"), duration)
	tween.tween_property(style, "border_color", b.get_meta("hover_border") if hovered else b.get_meta("base_border"), duration)
	tween.tween_property(style, "shadow_color", b.get_meta("hover_glow") if hovered else Color(0, 0, 0, 0), duration)
	tween.tween_property(style, "shadow_size", int(b.get_meta("hover_shadow", Tokens.SHADOW_DEEP)) if hovered else int(b.get_meta("base_shadow", Tokens.SHADOW_NONE)), duration)
	tween.tween_property(b, "scale", target_scale, duration)
	b.set_meta("hover_tween", tween)


func show_records() -> void:
	_open_title_page(records_panel)
	records_message.text = ""
	if records_export_hint != null:
		records_export_hint.text = Save.records_export_dir()
	hide_records_confirm()
	refresh_records()


func _localize_record_filters() -> void:
	for option in [records_time_filter, records_boss_filter, records_duration_filter]:
		if option == null:
			continue
		var items: Array = option.get_meta("locale_items", [])
		for index in items.size():
			if index < option.item_count:
				option.set_item_text(index, Locale.t(String(items[index])))


func _record_filter() -> Dictionary:
	var filter: Dictionary = {}
	var now := int(Time.get_unix_time_from_system())
	match records_time_filter.selected:
		1:
			filter.since = now - 7 * 86400
		2:
			filter.since = now - 30 * 86400
	match records_boss_filter.selected:
		1:
			filter.boss = "yes"
		2:
			filter.boss = "no"
	match records_duration_filter.selected:
		1:
			filter.max_minutes = 5
		2:
			filter.min_minutes = 6
			filter.max_minutes = 10
		3:
			filter.min_minutes = 11
	return filter


func _record_time_text(at: int) -> String:
	var moment := Time.get_datetime_dict_from_unix_time(at)
	return "%04d-%02d-%02d %02d:%02d" % [int(moment.year), int(moment.month), int(moment.day), int(moment.hour), int(moment.minute)]


func _record_levels_text(levels: Dictionary) -> String:
	var keys := levels.keys()
	keys.sort()
	keys.reverse()
	var parts: Array = []
	for index in mini(keys.size(), 4):
		var level: int = int(keys[index])
		parts.append(Locale.t("Lv%d × %d") % [level, int(levels[level])])
	if parts.is_empty():
		return "-"
	var text := " · ".join(PackedStringArray(parts))
	if keys.size() > 4:
		text += Locale.t(" · 等 %d 级") % keys.size()
	return text


func _record_row(record: Dictionary) -> Control:
	var row := PanelContainer.new()
	row.add_theme_stylebox_override("panel", _sb(Color(1, 1, 1, 0.04), 11, C_LINE))
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 12)
	row.add_child(h)
	var info := VBoxContainer.new()
	info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	info.add_theme_constant_override("separation", 2)
	h.add_child(info)
	info.add_child(_label(_record_time_text(int(record.at)), 13, C_TEXT))
	var diff_id := String(record.get("difficulty", "normal"))
	var diff_color: Color = C_VIOLET if diff_id == Data.BOSS_MODE_ID else (
		C_BLOOD if diff_id == "nightmare" else (C_GOLD if diff_id == "hard" else C_CYAN))
	info.add_child(_label(Locale.t("难度 · %s") % Data.ach_difficulty_name(diff_id), 11, diff_color))
	info.add_child(_label(Locale.t("击杀 %d · %d 分钟 · BOSS %s") % [
		int(record.kills), int(record.minutes), Locale.t("已击杀" if bool(record.boss) else "未击杀")], 11, C_DIM))
	var levels_label := _label(Locale.t("等级分布：%s") % _record_levels_text(record.levels), 11, C_DIM)
	levels_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	levels_label.custom_minimum_size = Vector2(0, 0)
	info.add_child(levels_label)
	var record_at := int(record.get("at", 0))
	if bool(record.get("resumable", false)) and not Save.peek_resume_at(record_at).is_empty():
		var resume_btn := _button("继续作战", 12, 96, true)
		resume_btn.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		resume_btn.pressed.connect(func(): resume_run_requested.emit(record_at))
		h.add_child(resume_btn)
		var delete_btn := _button("删除存档", 12, 92)
		delete_btn.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		delete_btn.pressed.connect(func(): _ask_delete_resume(record_at))
		h.add_child(delete_btn)
	var badge := _label(Locale.t("已击杀") if bool(record.boss) else Locale.t("未击杀"), 12,
		C_BLOOD if bool(record.boss) else C_DIM, HORIZONTAL_ALIGNMENT_RIGHT)
	badge.custom_minimum_size = Vector2(64, 0)
	badge.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	h.add_child(badge)
	return row


func refresh_records() -> void:
	if records_list == null:
		return
	_localize_record_filters()
	if not records_panel.visible:
		return
	for child in records_list.get_children():
		child.queue_free()
	var records: Array = Save.query_records(_record_filter())
	records_summary.text = Locale.t("共 %d 条记录 · 可续战 %d") % [records.size(), Save.resume_count()]
	# 三项统计展示账号累计数据，清除历史后依然保留。
	var lifetime: Dictionary = Save.lifetime_stats()
	records_stat_kills.text = str(int(lifetime.get("kills", 0)))
	records_stat_boss.text = str(int(lifetime.get("boss", 0)))
	records_stat_average.text = str(int(lifetime.get("average", 0)))
	if records.is_empty():
		var empty := _label("暂无作战记录", 13, C_DIM, HORIZONTAL_ALIGNMENT_CENTER)
		empty.custom_minimum_size = Vector2(0, 64)
		empty.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		records_list.add_child(empty)
		return
	for record in records:
		records_list.add_child(_record_row(record))


func record_feedback(message: String, success := false) -> void:
	records_message.text = message
	records_message.add_theme_color_override("font_color", C_GREEN if success else Color("ff6b7f"))
	refresh_records()


# 作战记录内的二次确认：清除历史与删除续战存档各自独立入口。
func _build_records_confirm() -> void:
	records_confirm_panel = Control.new()
	records_confirm_panel.set_anchors_preset(Control.PRESET_FULL_RECT)
	records_confirm_panel.visible = false
	records_confirm_panel.mouse_filter = Control.MOUSE_FILTER_STOP
	records_panel.add_child(records_confirm_panel)
	var dim := ColorRect.new()
	dim.color = Color(0.015, 0.018, 0.04, 0.84)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	records_confirm_panel.add_child(dim)
	var vb := _panel(520, _center(records_confirm_panel))
	records_confirm_title = _label("", 20, C_TEXT, HORIZONTAL_ALIGNMENT_CENTER)
	vb.add_child(records_confirm_title)
	records_confirm_body = _label("", 13, C_DIM, HORIZONTAL_ALIGNMENT_CENTER)
	records_confirm_body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	vb.add_child(records_confirm_body)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	vb.add_child(row)
	records_confirm_yes = _button("确认", 13, 0, true)
	records_confirm_yes.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	records_confirm_yes.pressed.connect(_on_records_confirm_yes)
	row.add_child(records_confirm_yes)
	var cancel := _button("取消", 13, 0)
	cancel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	cancel.pressed.connect(hide_records_confirm)
	row.add_child(cancel)


func _ask_clear_history() -> void:
	_records_confirm_action = "history"
	_records_confirm_at = 0
	records_confirm_title.text = Locale.t("清除历史作战")
	records_confirm_body.text = Locale.t("将删除所有已结束的作战记录；中途退出的续战存档会完整保留。此操作无法撤销。")
	records_confirm_yes.text = Locale.t("确认清除")
	_animate_page_enter(records_confirm_panel)


func _ask_delete_resume(record_at: int) -> void:
	_records_confirm_action = "resume"
	_records_confirm_at = record_at
	records_confirm_title.text = Locale.t("删除续战存档")
	records_confirm_body.text = Locale.t("%s 的续战存档删除后无法继续该局，此操作无法撤销。") % _record_time_text(record_at)
	records_confirm_yes.text = Locale.t("确认删除")
	_animate_page_enter(records_confirm_panel)


func hide_records_confirm() -> void:
	if records_confirm_panel != null and records_confirm_panel.visible:
		_animate_page_exit(records_confirm_panel)


func _on_records_confirm_yes() -> void:
	hide_records_confirm()
	if _records_confirm_action == "history":
		history_clear_requested.emit()
	elif _records_confirm_action == "resume":
		resume_delete_requested.emit(_records_confirm_at)


func _build_delete_account() -> void:
	delete_panel = Control.new()
	delete_panel.set_anchors_preset(Control.PRESET_FULL_RECT)
	delete_panel.visible = false
	delete_panel.mouse_filter = Control.MOUSE_FILTER_STOP
	title_screen.add_child(delete_panel)
	var bg := ColorRect.new()
	bg.color = Color(0.03, 0.02, 0.035, 1.0)
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	delete_panel.add_child(bg)

	var cc := _center(delete_panel)
	var vb := _panel(560, cc)
	vb.add_child(_label("注 销 账 号", 22, Color("ff6b7f"), HORIZONTAL_ALIGNMENT_CENTER))
	delete_warning = _label("", 14, C_TEXT, HORIZONTAL_ALIGNMENT_CENTER)
	delete_warning.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	vb.add_child(delete_warning)
	vb.add_child(_label("该账号的金币、强化、角色、皮肤和战绩都会永久删除，无法恢复。", 12, C_DIM, HORIZONTAL_ALIGNMENT_CENTER))
	vb.add_child(_label("请输入「确认注销」以继续", 13, C_GOLD))

	delete_input = LineEdit.new()
	delete_input.placeholder_text = "确认注销"
	delete_input.max_length = 16
	delete_input.custom_minimum_size = Vector2(0, 44)
	delete_input.add_theme_font_size_override("font_size", 14)
	delete_input.add_theme_stylebox_override("normal", _sb(Color(1, 1, 1, 0.05), 10, C_LINE))
	delete_input.add_theme_stylebox_override("focus", _sb(Color(1, 1, 1, 0.07), 10, C_BLOOD))
	delete_input.text_changed.connect(_on_delete_text_changed)
	vb.add_child(delete_input)

	delete_confirm_btn = _button("永久注销所选账号", 14, 0, true)
	delete_confirm_btn.disabled = true
	delete_confirm_btn.pressed.connect(_on_delete_confirmed)
	vb.add_child(delete_confirm_btn)
	delete_message = _label("", 12, Color("ff6b7f"), HORIZONTAL_ALIGNMENT_CENTER)
	delete_message.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	vb.add_child(delete_message)
	var cancel := _button("取消", 13, 140)
	cancel.pressed.connect(close_delete_account)
	vb.add_child(cancel)


func show_delete_account() -> void:
	var index := account_picker.selected
	var target := account_picker.get_item_text(index) if index >= 0 else ""
	if target.is_empty():
		target = Save.current_name
	if target.is_empty():
		return
	_delete_target = target
	delete_warning.text = Locale.t("即将注销：%s") % target
	delete_input.text = ""
	delete_message.text = ""
	delete_confirm_btn.disabled = true
	_open_title_page(delete_panel)
	delete_input.grab_focus()


func close_delete_account() -> void:
	_close_title_page(delete_panel)


func _on_delete_text_changed(text: String) -> void:
	delete_confirm_btn.disabled = text != Locale.t("确认注销")
	delete_message.text = ""


func _on_delete_confirmed() -> void:
	account_delete_requested.emit(_delete_target, delete_input.text)


func delete_feedback(message: String) -> void:
	delete_message.text = Locale.t(message)


# 首次进入：必须创建账号，未填写名字时无法开始游戏。
func _build_register_gate() -> void:
	register_gate = Control.new()
	register_gate.set_anchors_preset(Control.PRESET_FULL_RECT)
	register_gate.visible = false
	register_gate.mouse_filter = Control.MOUSE_FILTER_STOP
	title_screen.add_child(register_gate)
	var bg := ColorRect.new()
	bg.color = Color(0.015, 0.018, 0.04, 1.0)
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	register_gate.add_child(bg)

	var vb := _panel(600, _center(register_gate))
	vb.add_child(_label("创 建 账 号", 26, C_TEXT, HORIZONTAL_ALIGNMENT_CENTER))
	vb.add_child(_label("第一次进入游戏需要先创建账号，这个名字会保存你的金币、强化、角色和战绩", 13, C_DIM, HORIZONTAL_ALIGNMENT_CENTER))
	vb.add_child(_label("账号名字最多 16 个字符，不能与本机已有账号重名", 12, C_DIM, HORIZONTAL_ALIGNMENT_CENTER))
	register_gate_input = LineEdit.new()
	register_gate_input.placeholder_text = "输入账号名字"
	register_gate_input.max_length = 16
	register_gate_input.custom_minimum_size = Vector2(0, 46)
	register_gate_input.add_theme_font_size_override("font_size", 15)
	register_gate_input.add_theme_stylebox_override("normal", _sb(Color(1, 1, 1, 0.05), 10, C_LINE))
	register_gate_input.add_theme_stylebox_override("focus", _sb(Color(1, 1, 1, 0.07), 10, C_CYAN))
	register_gate_input.text_changed.connect(_on_register_gate_text_changed)
	register_gate_input.text_submitted.connect(func(_text: String): _on_register_gate_pressed())
	vb.add_child(register_gate_input)
	register_gate_btn = _button("创建并开始游戏", 15, 0, true)
	register_gate_btn.disabled = true
	register_gate_btn.pressed.connect(_on_register_gate_pressed)
	vb.add_child(register_gate_btn)
	register_gate_message = _label("", 12, Color("ff6b7f"), HORIZONTAL_ALIGNMENT_CENTER)
	register_gate_message.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	vb.add_child(register_gate_message)
	vb.add_child(_label("创建账号后才能开始游戏", 11, C_GOLD, HORIZONTAL_ALIGNMENT_CENTER))


func show_register_gate() -> void:
	if register_gate == null:
		return
	register_gate_input.text = ""
	register_gate_message.text = ""
	register_gate_btn.disabled = true
	set_account_ready(false)
	_open_title_page(register_gate)
	register_gate_input.grab_focus()


func close_register_gate() -> void:
	if register_gate != null:
		_close_title_page(register_gate)


func register_gate_open() -> bool:
	return _page_open(register_gate)


func register_gate_feedback(message: String) -> void:
	register_gate_message.text = Locale.t(message)


func set_account_ready(ready: bool) -> void:
	if start_btn != null:
		start_btn.disabled = not ready


func _on_register_gate_text_changed(text: String) -> void:
	register_gate_btn.disabled = text.strip_edges().is_empty()
	register_gate_message.text = ""


func _on_register_gate_pressed() -> void:
	if register_gate_input.text.strip_edges().is_empty():
		register_gate_feedback("请输入账号名字")
		return
	account_register_requested.emit(register_gate_input.text)


func _build_lan_banner() -> void:
	var wrap := Control.new()
	wrap.set_anchors_preset(Control.PRESET_FULL_RECT)
	wrap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(wrap)
	lan_banner = PanelContainer.new()
	lan_banner.set_anchors_preset(Control.PRESET_CENTER_TOP)
	lan_banner.offset_left = -300
	lan_banner.offset_right = 300
	lan_banner.offset_top = 24
	lan_banner.mouse_filter = Control.MOUSE_FILTER_IGNORE
	lan_banner.z_index = 100
	lan_banner.visible = false
	wrap.add_child(lan_banner)
	var inner := MarginContainer.new()
	inner.add_theme_constant_override("margin_left", 18)
	inner.add_theme_constant_override("margin_right", 18)
	inner.add_theme_constant_override("margin_top", 12)
	inner.add_theme_constant_override("margin_bottom", 12)
	lan_banner.add_child(inner)
	lan_banner_label = _label("", 17, C_TEXT, HORIZONTAL_ALIGNMENT_CENTER)
	lan_banner_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	inner.add_child(lan_banner_label)


func _build_lan() -> void:
	lan_panel = Control.new()
	lan_panel.set_anchors_preset(Control.PRESET_FULL_RECT)
	lan_panel.visible = false
	lan_panel.mouse_filter = Control.MOUSE_FILTER_STOP
	title_screen.add_child(lan_panel)
	_page_bg(lan_panel, BgLan, 0.56)

	var cc := _center(lan_panel)
	var vb := _panel(620, cc)
	vb.add_child(_label("局 域 网 联 机", 22, C_TEXT, HORIZONTAL_ALIGNMENT_CENTER))
	lan_account_label = _label("", 13, C_CYAN, HORIZONTAL_ALIGNMENT_CENTER)
	vb.add_child(lan_account_label)
	var lan_hint := _label("同一路由器或热点下的双人合作；异地好友请在「好友」页聊天", 11, C_DIM, HORIZONTAL_ALIGNMENT_CENTER)
	lan_hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	vb.add_child(lan_hint)
	# 状态提示放在操作区上方，用纯文字呈现，避免底部多出一条像按钮的长条。
	lan_status = _label("", 12, C_DIM, HORIZONTAL_ALIGNMENT_CENTER)
	lan_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	vb.add_child(lan_status)

	# 未进房只显示局域网操作：主机建房后把本机 IP 告诉好友，好友输入 IP 加入。
	lan_connect_box = VBoxContainer.new()
	lan_connect_box.add_theme_constant_override("separation", 10)
	vb.add_child(lan_connect_box)
	lan_ip_label = _label("", 12, C_DIM, HORIZONTAL_ALIGNMENT_CENTER)
	lan_ip_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	lan_connect_box.add_child(lan_ip_label)
	lan_host_btn = _button("创建房间（你当主机）", 14, 0, true)
	lan_host_btn.custom_minimum_size.y = 48
	lan_host_btn.pressed.connect(_on_lan_host_button)
	lan_connect_box.add_child(lan_host_btn)
	lan_connect_box.add_child(_label("或者输入主机 IP 加入好友的房间", 12, C_TEXT, HORIZONTAL_ALIGNMENT_CENTER))
	lan_ip_input = LineEdit.new()
	lan_ip_input.placeholder_text = "例如 192.168.1.23；本机测试用 127.0.0.1"
	lan_ip_input.custom_minimum_size = Vector2(0, 44)
	lan_ip_input.add_theme_font_size_override("font_size", 14)
	lan_ip_input.add_theme_stylebox_override("normal", _sb(Color(1, 1, 1, 0.05), 10, C_LINE))
	lan_ip_input.add_theme_stylebox_override("focus", _sb(Color(1, 1, 1, 0.07), 10, C_CYAN))
	lan_ip_input.text_submitted.connect(_on_lan_ip_submitted)
	lan_connect_box.add_child(lan_ip_input)
	lan_join_btn = _button("加入房间", 14, 0)
	lan_join_btn.pressed.connect(_on_lan_join_button)
	lan_connect_box.add_child(lan_join_btn)
	lan_connect_box.add_child(_label("主机把上面的本机 IP 念给好友即可", 11, C_DIM, HORIZONTAL_ALIGNMENT_CENTER))

	var back_wrap := CenterContainer.new()
	lan_connect_box.add_child(back_wrap)
	var back := _button("返回大厅", 13, 180)
	back.pressed.connect(_on_lan_back)
	back_wrap.add_child(back)

	lan_room_box = VBoxContainer.new()
	lan_room_box.visible = false
	lan_room_box.add_theme_constant_override("separation", 6)
	vb.add_child(lan_room_box)
	lan_room_info = _label("", 12, C_DIM, HORIZONTAL_ALIGNMENT_CENTER)
	lan_room_info.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	lan_room_box.add_child(lan_room_info)

	# 联机难度：双方都能切换，由主机统一确认后同步给所有人；血月挑战为付费单人模式，不进联机列表。
	var diff_row := HBoxContainer.new()
	diff_row.add_theme_constant_override("separation", 6)
	diff_row.alignment = BoxContainer.ALIGNMENT_CENTER
	lan_room_box.add_child(diff_row)
	diff_row.add_child(_label("联机难度", 11, C_DIM))
	lan_difficulty_buttons = []
	for diff_id in Data.DIFFICULTY_ORDER:
		if String(diff_id) == Data.CHALLENGE_MODE_ID:
			continue
		var diff_btn := _button(String(Data.DIFFICULTIES[diff_id].name), 11, 0)
		diff_btn.toggle_mode = true
		diff_btn.custom_minimum_size = Vector2(120, 32)
		diff_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		diff_btn.add_theme_stylebox_override("pressed", _sb(Color(0.42, 0.09, 0.16, 0.65), 11, C_BLOOD))
		var picked_diff := String(diff_id)
		diff_btn.pressed.connect(func(): lan_difficulty_requested.emit(picked_diff))
		diff_row.add_child(diff_btn)
		lan_difficulty_buttons.append(diff_btn)

	# 个人角色：各自只能选自己账号等级已解锁的角色。
	var char_row := HBoxContainer.new()
	char_row.add_theme_constant_override("separation", 6)
	char_row.alignment = BoxContainer.ALIGNMENT_CENTER
	lan_room_box.add_child(char_row)
	char_row.add_child(_label("联机角色", 11, C_DIM))
	lan_char_buttons = []
	for char_id in Data.CHARACTERS.keys():
		var char_btn := _button(String(Data.CHARACTERS[char_id].name), 11, 0)
		char_btn.toggle_mode = true
		char_btn.custom_minimum_size = Vector2(120, 32)
		char_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		char_btn.add_theme_stylebox_override("pressed", _sb(Color(0.42, 0.09, 0.16, 0.65), 11, C_BLOOD))
		var picked_char := String(char_id)
		char_btn.pressed.connect(func(): lan_char_requested.emit(picked_char))
		char_row.add_child(char_btn)
		lan_char_buttons.append(char_btn)

	lan_room_box.add_child(_label("房间玩家", 13, C_TEXT))
	lan_players_box = VBoxContainer.new()
	lan_players_box.add_theme_constant_override("separation", 8)
	lan_room_box.add_child(lan_players_box)
	var action_row := HBoxContainer.new()
	action_row.add_theme_constant_override("separation", 8)
	lan_room_box.add_child(action_row)
	lan_ready_btn = _button("准备", 14, 0)
	lan_ready_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	lan_ready_btn.pressed.connect(_on_lan_ready_button)
	action_row.add_child(lan_ready_btn)
	lan_start_test_btn = _button("开始双人战斗测试", 14, 0, true)
	lan_start_test_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	lan_start_test_btn.pressed.connect(func(): lan_start_requested.emit())
	action_row.add_child(lan_start_test_btn)
	lan_gate_label = _label("", 12, C_DIM, HORIZONTAL_ALIGNMENT_CENTER)
	lan_gate_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	lan_room_box.add_child(lan_gate_label)
	var leave := _button("离开房间", 13, 140)
	leave.pressed.connect(func(): lan_leave_requested.emit())
	lan_room_box.add_child(leave)

	lan_event_title = _label("房间动态", 12, C_DIM)
	vb.add_child(lan_event_title)
	lan_event_log = VBoxContainer.new()
	lan_event_log.add_theme_constant_override("separation", 4)
	vb.add_child(lan_event_log)


func show_lan() -> void:
	lan_account_label.text = Locale.t("当前账号：%s · 角色：%s") % [Save.current_name, Locale.t(String(Data.CHARACTERS[Save.data.last_char].name))]
	lan_ip_label.text = Locale.t("本机 IP：%s") % Net.local_ips_text()
	lan_status.text = Locale.t("同一网络输入主机 IP 即可加入")
	lan_host_btn.disabled = false
	lan_join_btn.disabled = false
	_open_title_page(lan_panel)
	set_lan_connected(Net.connected, Net.hosting)
	refresh_lan_players(Net.players)
	refresh_lan_setup(Net.players, Net.room_difficulty)


func set_lan_connected(connected: bool, hosting: bool) -> void:
	lan_connect_box.visible = not connected
	lan_room_box.visible = connected
	lan_event_title.visible = connected
	lan_event_log.visible = connected
	if connected:
		refresh_lan_room_info()
		lan_ip_label.text = Locale.t("本机 IP：%s") % Net.local_ips_text()
	else:
		lan_ready = false
		lan_ready_btn.text = Locale.t("准备")
		lan_host_btn.disabled = false
		lan_join_btn.disabled = false


# 房间顶部说明：只保留局域网直连提示。
func refresh_lan_room_info() -> void:
	if lan_room_info == null:
		return
	if not Net.connected:
		lan_room_info.text = ""
	elif Net.hosting:
		lan_room_info.text = Locale.t("你是主机 · 好友输入本机 IP 加入")
	else:
		lan_room_info.text = Locale.t("你已加入好友的房间")


func refresh_lan_players(roster: Dictionary) -> void:
	for child in lan_players_box.get_children():
		lan_players_box.remove_child(child)
		child.queue_free()
	var ids := roster.keys()
	ids.sort()
	for id in ids:
		var info: Dictionary = roster[id]
		var char_id := String(info.get("char", "shadow"))
		var char_name := Locale.t(String(Data.CHARACTERS[char_id].name)) if Data.CHARACTERS.has(char_id) else Locale.t("未知角色")
		var role := Locale.t("主机") if int(id) == 1 else Locale.t("好友")
		var ready_text := Locale.t("已准备") if bool(info.get("ready", false)) else Locale.t("未准备")
		var row := PanelContainer.new()
		row.add_theme_stylebox_override("panel", _sb(Color(1, 1, 1, 0.035), 10, C_LINE))
		lan_players_box.add_child(row)
		row.add_child(_label("%s · %s · Lv%d · %s / %s" % [String(info.name), char_name, int(info.get("level", 1)), role, ready_text], 13, C_TEXT, HORIZONTAL_ALIGNMENT_CENTER))
		if int(id) == multiplayer.get_unique_id():
			lan_ready = bool(info.get("ready", false))
			lan_ready_btn.text = Locale.t("取消准备" if lan_ready else "准备")
	if roster.size() < 2:
		var waiting := PanelContainer.new()
		waiting.add_theme_stylebox_override("panel", _sb(Color(1, 1, 1, 0.02), 10, Color(1, 1, 1, 0.18)))
		lan_players_box.add_child(waiting)
		waiting.add_child(_label("等待好友加入……", 13, C_DIM, HORIZONTAL_ALIGNMENT_CENTER))
	lan_start_test_btn.visible = Net.hosting
	var all_ready := roster.size() == 2
	for id in roster.keys():
		if not bool(roster[id].get("ready", false)):
			all_ready = false
	var gate := _refresh_lan_gate(roster)
	lan_start_test_btn.disabled = not all_ready or not gate.is_empty()
	if not gate.is_empty():
		lan_start_test_btn.text = Locale.t("等级不足 · 无法开始")
	else:
		lan_start_test_btn.text = Locale.t("开始双人战斗测试" if all_ready else "双方准备后可开始")


# 刷新联机难度 / 角色选择与等级提示，roster 与难度都是双方同步后的数据。
func refresh_lan_setup(roster: Dictionary, difficulty: String) -> void:
	if lan_gate_label == null:
		return
	var my_level := int(Save.data.get("best_level", 1))
	var my_id := multiplayer.get_unique_id()
	var my_char := String(Save.data.get("last_char", "shadow"))
	if roster.has(my_id):
		my_char = String(roster[my_id].get("char", my_char))
	var lan_order: Array = Data.DIFFICULTY_ORDER.filter(func(id): return String(id) != Data.CHALLENGE_MODE_ID)
	for i in lan_difficulty_buttons.size():
		var diff_id := String(lan_order[i])
		var diff_btn: Button = lan_difficulty_buttons[i]
		var need := Data.difficulty_level_requirement(diff_id)
		diff_btn.text = Locale.t(String(Data.DIFFICULTIES[diff_id].name)) + (Locale.t(" · 需账号 Lv%d") % need if my_level < need else "")
		diff_btn.button_pressed = diff_id == difficulty
	var char_ids: Array = Data.CHARACTERS.keys()
	for i in lan_char_buttons.size():
		var char_id := String(char_ids[i])
		var char_btn: Button = lan_char_buttons[i]
		var need := Data.char_level_requirement(char_id)
		var locked := my_level < need
		char_btn.disabled = locked
		char_btn.text = Locale.t(String(Data.CHARACTERS[char_id].name)) + (Locale.t(" · 需账号 Lv%d") % need if locked else "")
		char_btn.button_pressed = char_id == my_char
	_refresh_lan_gate(roster)


func _refresh_lan_gate(roster: Dictionary) -> String:
	var gate := Net.level_gate_message(roster, Net.room_difficulty)
	if gate.is_empty():
		lan_gate_label.text = Locale.t("双方都能在这里看到名字、角色和准备状态")
		lan_gate_label.add_theme_color_override("font_color", C_DIM)
	else:
		lan_gate_label.text = gate
		lan_gate_label.add_theme_color_override("font_color", Color("ff8fa3"))
	return gate


func lan_feedback(message: String, is_error := false) -> void:
	lan_status.text = Locale.t(message)
	var tint := Color("ff6b7f") if is_error else C_DIM
	lan_status.add_theme_color_override("font_color", tint)
	if is_error and not Net.connected:
		lan_host_btn.disabled = false
		lan_join_btn.disabled = false


func _room_event_color(kind: String) -> Color:
	if kind == "error":
		return Color("ff6b7f")
	if kind == "peer_left":
		return C_GOLD
	if kind == "self_left":
		return C_CYAN
	return C_GREEN


func show_room_event(kind: String, text: String) -> void:
	var color := _room_event_color(kind)
	_append_lan_event(kind, text, color)
	if lan_banner == null or lan_banner_label == null:
		return
	lan_banner_label.text = Locale.t(text)
	var style := _sb(Color(0.045, 0.052, 0.10, 0.97), 12, color)
	style.border_width_left = 6
	style.content_margin_left = 10
	style.shadow_color = Color(0, 0, 0, 0.55)
	style.shadow_size = 14
	lan_banner.add_theme_stylebox_override("panel", style)
	if lan_banner_tween != null and lan_banner_tween.is_valid():
		lan_banner_tween.kill()
	lan_banner.visible = true
	lan_banner.modulate.a = 0.0
	lan_banner_tween = create_tween()
	lan_banner_tween.tween_property(lan_banner, "modulate:a", 1.0, 0.16)
	lan_banner_tween.tween_interval(3.4)
	lan_banner_tween.tween_property(lan_banner, "modulate:a", 0.0, 0.35)
	lan_banner_tween.tween_callback(func(): lan_banner.visible = false)


func _append_lan_event(kind: String, text: String, color: Color) -> void:
	if lan_event_log == null:
		return
	while lan_event_log.get_child_count() >= 5:
		var oldest := lan_event_log.get_child(0)
		lan_event_log.remove_child(oldest)
		oldest.queue_free()
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	lan_event_log.add_child(row)
	var stamp := Time.get_time_string_from_system().substr(0, 5)
	row.add_child(_label(stamp, 11, C_DIM))
	var prefix := "·"
	if kind == "error":
		prefix = "!"
	elif kind == "peer_left" or kind == "self_left":
		prefix = "←"
	elif kind == "peer_joined" or kind == "self_joined":
		prefix = "→"
	var message := _label("%s %s" % [prefix, Locale.t(text)], 12, color)
	message.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	message.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	row.add_child(message)


func _on_lan_host_button() -> void:
	lan_host_btn.disabled = true
	lan_join_btn.disabled = true
	lan_host_requested.emit()


func _on_lan_join_button() -> void:
	lan_host_btn.disabled = true
	lan_join_btn.disabled = true
	lan_join_requested.emit(lan_ip_input.text)


func _on_lan_ip_submitted(_text: String) -> void:
	_on_lan_join_button()


func _on_lan_ready_button() -> void:
	lan_ready = not lan_ready
	lan_ready_requested.emit(lan_ready)


func _on_lan_back() -> void:
	if Net.peer != null:
		lan_leave_requested.emit()
	_close_title_page(lan_panel)


func _help_text() -> String:
	var translated := Locale.help_text()
	if not translated.is_empty():
		return translated
	return "[b]移动[/b]  W A S D  或  方向键\n" + \
		"[b]冲刺[/b]  Shift / 空格，或按住角色向外拖拽后松手（0.17 秒无敌突进，冷却 3.4 秒）\n" + \
		"[b]暂停[/b]  Esc（联机战斗中会打开联机菜单，需再次确认才会离开房间）\n" + \
		"[b]目标[/b]  15 分钟三阶段：5 分钟精英潮 → 10 分钟血月巨像 → 15 分钟最终巨像；击败最终巨像即通关\n" + \
		"[b]难度[/b]  普通为标准体验；困难敌人攻击 ×1.35 且逐分钟变强、被动上限 Lv6；噩梦敌人攻击 ×1.9、武器上限 Lv7 / 被动 Lv5、精英更多。站桩硬吃伤害在困难以上很难活下去\n" + \
		"[b]全 BOSS[/b]  前 5 分钟正常发育；随后连续击败 5 个血月巨像，再击败第 6 个最终血月立即通关。连战阶段不再出现普通怪或精英\n" + \
		"[b]本局目标[/b]  每局随机 3 个，完成立刻获得 1 次重掷，结算时额外获得金币\n\n" + \
		"[b]升级[/b]  拾取蓝色经验结晶 → 三选一强化。武器到达该难度上限 + 对应被动 3 级 会出现金色进化卡（普通 Lv8 / 噩梦 Lv7）\n" + \
		"[b]重掷[/b]  每局 3 次，可以重新抽取三张卡\n" + \
		"[b]宝箱[/b]  精英与巨像掉落，给金币 + 回血 + 一次强化\n" + \
		"[b]金币[/b]  局内获得的 ◆ 会永久保留，用在大厅商店买永久强化、解锁角色\n\n" + \
		"[b]血月祭坛[/b]  对局中周期降临（单机），靠近后花局内金币购买回血 / 重掷 / 60 秒伤害增益 / 额外复活（复活每局限一次）\n" + \
		"[b]开局补给[/b]  大厅可携带一次性补给，开局扣金币生效：重掷包 / 战前特训 / 能量护盾 / 回魂符\n" + \
		"[b]血月挑战[/b]  花 1000 ◆ 购买门票：敌人 ×2、金币 ×4；通关返还 4000 ◆，失败没收门票\n\n" + \
		"[b]六把武器[/b]  影刃 / 火花 / 天雷 / 回旋刃 / 星轨 / 追踪弹\n" + \
		"[b]六个进化[/b]  千刃风暴 / 日冕 / 天罚 / 斩星轮 / 永恒星环 / 群星坠落"


func show_title(save: Dictionary) -> void:
	var previous := _active_root_page()
	hide_all(previous)
	_save = save
	for page in _title_pages():
		_hide_page_immediate(page)
	_hide_page_immediate(records_confirm_panel)
	_show_page_immediate(title_home)
	set_account_ready(Save.has_account())
	refresh_hub(save)
	refresh_accounts(Save.account_names(), Save.current_name)
	if previous == title_screen:
		_show_page_immediate(title_screen)
		_animate_page_enter(title_home, Vector2(-10, 0))
	else:
		_crossfade_root(previous, title_screen)


func hide_all(preserve: Control = null) -> void:
	for page in [title_screen, achievements_panel, build_panel, levelup, pause_screen,
		over_screen, disconnect_screen, hud, lan_exit_screen]:
		if page != preserve:
			_hide_page_immediate(page)
	set_self_paused(false)


# ============================ 升级三选一 ============================
func _build_levelup() -> void:
	levelup = _screen(0.72)
	levelup.mouse_filter = Control.MOUSE_FILTER_STOP
	var cc := _center(levelup)
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 14)
	cc.add_child(vb)

	vb.add_child(_label("L E V E L   U P", 11, C_CYAN, HORIZONTAL_ALIGNMENT_CENTER))
	vb.add_child(_label("选 择 强 化", 26, C_TEXT, HORIZONTAL_ALIGNMENT_CENTER))

	card_row = HBoxContainer.new()
	card_row.add_theme_constant_override("separation", 14)
	card_row.alignment = BoxContainer.ALIGNMENT_CENTER
	vb.add_child(card_row)

	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 12)
	vb.add_child(row)
	reroll_btn = _button("重掷", 13, 150)
	reroll_btn.pressed.connect(func(): reroll_pressed.emit())
	row.add_child(reroll_btn)
	reroll_lbl = _label("剩余 3 次", 12, C_DIM)
	row.add_child(reroll_lbl)


func _card_button(info: Dictionary) -> Button:
	var cls := String(info.cls)
	var col: Color = C_CYAN
	if cls == "evo":
		col = C_GOLD
	elif cls == "passive":
		col = C_GREEN
	elif cls == "new":
		col = C_VIOLET
	var b := Button.new()
	b.custom_minimum_size = Vector2(246, 208)
	b.add_theme_stylebox_override("normal", _sb(Color(0.075, 0.082, 0.14, 0.96), Tokens.RADIUS_CARD, Color(col.r, col.g, col.b, 0.26)))
	b.add_theme_stylebox_override("hover", _sb(Color(0.11, 0.12, 0.20, 0.98), Tokens.RADIUS_CARD, Color(col.r, col.g, col.b, 0.85)))
	b.add_theme_stylebox_override("pressed", _sb(Color(0.06, 0.07, 0.12, 0.98), Tokens.RADIUS_CARD, col))
	b.add_theme_color_override("font_color", Color(1, 1, 1, 0))
	b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	b.action_mode = BaseButton.ACTION_MODE_BUTTON_PRESS

	var vb := VBoxContainer.new()
	vb.set_anchors_preset(Control.PRESET_FULL_RECT)
	vb.offset_left = 16
	vb.offset_right = -16
	vb.offset_top = 16
	vb.offset_bottom = -14
	vb.add_theme_constant_override("separation", 6)
	vb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	b.add_child(vb)
	vb.add_child(_label(String(info.kind), 10, Color(col.r, col.g, col.b, 0.8)))
	vb.add_child(_label(String(info.name), 20, C_TEXT))
	var desc := _label(String(info.desc), 12, C_DIM)
	desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	desc.custom_minimum_size = Vector2(210, 0)
	vb.add_child(desc)
	var sp := Control.new()
	sp.size_flags_vertical = Control.SIZE_EXPAND_FILL
	sp.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vb.add_child(sp)
	if String(info.lv) != "":
		vb.add_child(_label(String(info.lv), 12, col))
	_prepare_button_feedback(b, col)
	return b


func show_levelup(choices: Array, rerolls: int) -> void:
	_choices = choices
	hide_all(hud)
	hud.visible = true
	_fill_cards(choices, rerolls)
	_animate_page_enter(levelup)


func refresh_levelup(choices: Array, rerolls: int) -> void:
	_choices = choices
	_fill_cards(choices, rerolls)


func _fill_cards(choices: Array, rerolls: int) -> void:
	for c in card_row.get_children():
		card_row.remove_child(c)
		c.queue_free()
	for i in choices.size():
		var c: Dictionary = choices[i]
		var info: Dictionary = game.card_info(c) if game != null else {"cls": "passive", "kind": "", "name": "", "desc": "", "lv": ""}
		var b := _card_button(info)
		var idx := i
		b.pressed.connect(func(): choice_pressed.emit(idx))
		card_row.add_child(b)
	reroll_lbl.text = Locale.t("剩余 %d 次") % rerolls
	reroll_btn.disabled = rerolls <= 0


func hide_levelup() -> void:
	_animate_page_exit(levelup)


# ============================ 局内构筑 ============================
func _build_build() -> void:
	build_panel = _screen(0.86)
	var cc := _center(build_panel)
	var vb := _panel(620, cc)
	vb.add_child(_label("本 局 构 筑", 24, C_TEXT, HORIZONTAL_ALIGNMENT_CENTER))
	build_sub = _label("", 12, C_DIM, HORIZONTAL_ALIGNMENT_CENTER)
	vb.add_child(build_sub)
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.custom_minimum_size = Vector2(0, 360)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	vb.add_child(scroll)
	build_body = VBoxContainer.new()
	build_body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	build_body.add_theme_constant_override("separation", 6)
	scroll.add_child(build_body)
	vb.add_child(_label("Tab 关闭 · Esc 继续游戏", 12, C_DIM, HORIZONTAL_ALIGNMENT_CENTER))


func show_build(state) -> void:
	_animate_page_enter(build_panel)
	refresh_build(state)


func hide_build() -> void:
	if build_panel != null and build_panel.visible:
		_animate_page_exit(build_panel)


func build_open() -> bool:
	return _page_open(build_panel)


func _build_section(title: String) -> Label:
	return _label(title, 13, C_CYAN)


# 带占位符的本地化标签：先取当前语言模板再套数值。
func _fmt_label(template: String, values: Array, size: int, color: Color) -> Label:
	var l := _label(template, size, color)
	l.text = Locale.t(template) % values
	return l


func _build_row(title: String, tag: String, desc: String, accent: Color) -> Control:
	var style := _sb(Color(1, 1, 1, 0.035), 10, C_LINE, 1)
	style.content_margin_left = 12
	style.content_margin_right = 12
	style.content_margin_top = 7
	style.content_margin_bottom = 7
	var card := PanelContainer.new()
	card.add_theme_stylebox_override("panel", style)
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 10)
	card.add_child(h)
	var left := VBoxContainer.new()
	left.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	left.add_theme_constant_override("separation", 2)
	h.add_child(left)
	left.add_child(_label(title, 14, C_TEXT))
	if not desc.is_empty():
		var d := _label(desc, 11, C_DIM)
		d.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		left.add_child(d)
	var tag_label := _label(tag, 12, accent, HORIZONTAL_ALIGNMENT_RIGHT)
	tag_label.custom_minimum_size = Vector2(150, 0)
	tag_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	h.add_child(tag_label)
	return card


func refresh_build(state) -> void:
	if build_body == null or state == null:
		return
	for child in build_body.get_children():
		build_body.remove_child(child)
		child.queue_free()
	var p: Dictionary = state.player
	var r: Dictionary = state.run
	build_sub.text = Locale.t("%s · Lv %d · 击杀 %d · ◆ %d") % [fmt_time(float(r.get("t", 0.0))), int(p.get("level", 1)), int(r.get("kills", 0)), int(r.get("gold", 0))]
	var passives: Dictionary = p.get("passives", {})

	# 关键属性置顶：打开面板第一时间就能看到本局强度。
	build_body.add_child(_build_section("关 键 属 性"))
	var st: Dictionary = p.get("stats", {})
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 26)
	grid.add_theme_constant_override("v_separation", 3)
	build_body.add_child(grid)
	grid.add_child(_fmt_label("生命 %d/%d", [int(ceil(float(p.get("hp", 0.0)))), int(ceil(float(p.get("max_hp", 0.0))))], 12, C_TEXT))
	grid.add_child(_fmt_label("伤害 ×%.2f", [float(st.get("dmg_mul", 1.0))], 12, C_TEXT))
	grid.add_child(_fmt_label("冷却 ×%.2f", [float(st.get("cd_mul", 1.0))], 12, C_TEXT))
	grid.add_child(_fmt_label("范围 ×%.2f", [float(st.get("area_mul", 1.0))], 12, C_TEXT))
	grid.add_child(_fmt_label("移速 ×%.2f", [float(st.get("spd_mul", 1.0))], 12, C_TEXT))
	grid.add_child(_fmt_label("暴击 %d%% / 暴伤 %d%%", [int(round(float(st.get("crit", 0.0)) * 100.0)), int(round(float(st.get("crit_dmg", 1.0)) * 100.0))], 12, C_TEXT))
	grid.add_child(_fmt_label("减伤 %d", [int(st.get("armor", 0))], 12, C_TEXT))
	grid.add_child(_fmt_label("复活 %d", [int(r.get("revives", 0))], 12, C_TEXT))
	if float(p.get("shield", 0.0)) > 0.0:
		grid.add_child(_fmt_label("护盾 %d", [int(round(float(p.get("shield", 0.0))))], 12, C_CYAN))

	build_body.add_child(_build_section("武 器"))
	for w in p.get("weapons", []):
		var id := String(w.get("id", ""))
		if not Data.WEAPONS.has(id):
			continue
		var d: Dictionary = Data.WEAPONS[id]
		var lv := int(w.get("lv", 1))
		var max_lv := int(d.max)
		var evo: Dictionary = d.get("evolve", {})
		var need := String(evo.get("need", ""))
		var need_lv := int(evo.get("need_lv", 3))
		var have := int(passives.get(need, 0))
		var evo_name := Locale.t(String(evo.get("name", "")))
		var tag := "Lv %d/%d" % [lv, max_lv]
		var accent := C_DIM
		if bool(w.get("evo", false)):
			tag = Locale.t("已觉醒 · %s") % evo_name
			accent = C_GOLD
		elif lv >= max_lv and have >= need_lv:
			tag = Locale.t("可觉醒 · %s") % evo_name
			accent = C_GOLD
		elif lv >= max_lv:
			tag = Locale.t("觉醒需 %s Lv%d（%d/%d）") % [Locale.t(String(Data.PASSIVE[need].name)), need_lv, have, need_lv]
			accent = C_CYAN
		var desc: String = String(Data.weapon_desc(id, lv))
		if lv >= max_lv and not bool(w.get("evo", false)):
			desc += Locale.t(" · 满级")
		build_body.add_child(_build_row("%s  Lv %d" % [Locale.t(String(d.name)), lv], tag, desc, accent))

	build_body.add_child(_build_section("被 动"))
	var passive_count := 0
	for id in Data.PASSIVE.keys():
		var lv := int(passives.get(id, 0))
		if lv <= 0:
			continue
		passive_count += 1
		var d: Dictionary = Data.PASSIVE[id]
		build_body.add_child(_build_row("%s  Lv %d" % [Locale.t(String(d.name)), lv], "Lv %d/%d" % [lv, int(d.max)], Locale.t(String(d.desc)), C_DIM))
	if passive_count == 0:
		build_body.add_child(_label("暂无被动", 12, C_DIM))

	build_body.add_child(_build_section("本 局 目 标"))
	var goals: Array = r.get("goals", [])
	if goals.is_empty():
		build_body.add_child(_label("暂无目标", 12, C_DIM))
	for goal in goals:
		var tag := "%d/%d" % [int(goal.get("cur", 0)), int(goal.get("target", 1))]
		var accent := C_CYAN
		if bool(goal.get("done", false)):
			tag = Locale.t("✓ 已完成")
			accent = C_GREEN
		elif bool(goal.get("failed", false)):
			tag = Locale.t("✕ 失败")
			accent = Color("ff6b7f")
		build_body.add_child(_build_row(Locale.t(String(goal.get("text", ""))), tag, "◆ %d" % int(goal.get("gold", 0)), accent))


# ============================ 暂停 / 结算 ============================
func _build_pause() -> void:
	pause_screen = _screen(0.75)
	var cc := _center(pause_screen)
	var vb := _panel(460, cc)
	vb.add_child(_label("暂 停", 26, C_TEXT, HORIZONTAL_ALIGNMENT_CENTER))
	vb.add_child(_label("Esc 继续游戏", 12, C_DIM, HORIZONTAL_ALIGNMENT_CENTER))
	var b1 := _button("继 续", 15, 320, true)
	b1.pressed.connect(func(): resume_pressed.emit())
	vb.add_child(b1)
	# 局内设置：无需退出对局即可调整音效与背景音乐。
	_build_audio_settings(vb)
	var b2 := _button("返回大厅（保留本局金币）", 13, 320)
	b2.pressed.connect(func(): quit_to_hub_pressed.emit())
	vb.add_child(b2)


# 局内音频设置卡：与大厅设置页同款紧凑行，开关 + 音量滑条一行一个，曲目/模式下拉并列。
func _build_audio_settings(vb: VBoxContainer) -> void:
	var card := _card(vb)
	card.add_child(_card_title("音频", C_GOLD))
	card.add_child(_make_audio_row("音效", true))
	card.add_child(_make_audio_row("音乐", false))
	var pickers_row := HBoxContainer.new()
	pickers_row.add_theme_constant_override("separation", 8)
	pickers_row.add_child(_make_music_picker())
	pickers_row.add_child(_make_music_mode_picker())
	card.add_child(pickers_row)


# 大厅、暂停与联机菜单的音效开关全部同步，避免后创建的开关覆盖引用。
# set_pressed_no_signal 不触发 toggled，防止同步时误发音频信号。
func _sync_sfx_buttons() -> void:
	var on := bool(_save.get("sfx", true))
	for sw in sfx_buttons:
		if is_instance_valid(sw):
			sw.set_pressed_no_signal(on)


# 音乐开关沿用 music=off/auto，不改变音效状态。
func _sync_music_buttons() -> void:
	var on := String(_save.get("music", "auto")) != "off"
	for sw in music_buttons:
		if is_instance_valid(sw):
			sw.set_pressed_no_signal(on)


func _on_sfx_toggled(on: bool) -> void:
	_save["sfx"] = on
	sfx_toggled.emit(on)
	_sync_sfx_buttons()
	# 关闭音效时 enabled() 已为 false，静音收场；开启时给出确认轻响。
	Audio.play("toggle")


func _on_music_toggled(on: bool) -> void:
	var id := "auto" if on else "off"
	_save["music"] = id
	music_change_requested.emit(id)
	_sync_music_buttons()
	_fill_music_pickers()
	Audio.play("toggle")


# ============================ 卡片与音频行 ============================
# 分区卡片：半透明圆角底 + 细边框，把同类设置项与功能入口在视觉上分开。
func _card(vb: VBoxContainer) -> VBoxContainer:
	var pc := PanelContainer.new()
	var s := _sb(Color(1, 1, 1, 0.03), 14, C_LINE)
	s.content_margin_left = 16
	s.content_margin_right = 16
	s.content_margin_top = 14
	s.content_margin_bottom = 14
	pc.add_theme_stylebox_override("panel", s)
	pc.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	vb.add_child(pc)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 10)
	pc.add_child(box)
	return box


# 卡片标题：左侧 3px 主色竖条 + 高亮文字，一眼区分分区归属。
func _card_title(txt: String, accent: Color) -> Control:
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 8)
	var bar := ColorRect.new()
	bar.custom_minimum_size = Vector2(3, 14)
	bar.color = accent
	bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	h.add_child(bar)
	h.add_child(_label(txt, 13, accent))
	return h


# 胶囊开关：底座用真实样式盒（关=暗色 / 开=主色），接入统一悬停反馈；
# 只自绘白色圆形滑块，不再与动作按钮混淆。
func _make_switch(initial_on: bool, accent: Color) -> Button:
	var b := Button.new()
	b.toggle_mode = true
	b.set_pressed_no_signal(initial_on)
	b.custom_minimum_size = Vector2(46, 24)
	b.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	b.add_theme_stylebox_override("normal", _sb(Color(1, 1, 1, 0.10), 12, C_LINE))
	b.add_theme_stylebox_override("hover", _sb(Color(1, 1, 1, 0.10), 12, C_LINE))
	b.add_theme_stylebox_override("pressed", _sb(accent, 12))
	b.add_theme_stylebox_override("hover_pressed", _sb(accent, 12))
	b.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	_prepare_button_feedback(b, accent)
	b.draw.connect(_draw_switch.bind(b))
	return b


# 开关滑块：开=靠右、关=靠左；底座由样式盒负责，控制体重绘时自动跟随。
func _draw_switch(b: Button) -> void:
	var h := b.size.y
	var cx := b.size.x - h * 0.5 if b.button_pressed else h * 0.5
	b.draw_circle(Vector2(cx, h * 0.5), h * 0.36, Color.WHITE)


# 紧凑音频行：名称 + 开关（+ 音量滑条 + 百分比）。
# 大厅设置页只保留开关（with_slider=false），音量滑条仅放在局内暂停/联机菜单里。
func _make_audio_row(title: String, is_sfx: bool, with_slider := true) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	var title_label := _label(title, 13, C_TEXT)
	title_label.custom_minimum_size = Vector2(44, 0)
	title_label.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	if not with_slider:
		# 没有滑条时让标题占满剩余宽度，开关贴在右侧。
		title_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(title_label)

	var initial := bool(_save.get("sfx", true)) if is_sfx else String(_save.get("music", "auto")) != "off"
	var sw := _make_switch(initial, C_CYAN if is_sfx else C_GOLD)
	sw.toggled.connect(_on_sfx_toggled if is_sfx else _on_music_toggled)
	if is_sfx:
		sfx_buttons.append(sw)
	else:
		music_buttons.append(sw)
	row.add_child(sw)
	if not with_slider:
		return row

	var slider := HSlider.new()
	slider.min_value = 0.0
	slider.max_value = 100.0
	slider.step = 5.0
	slider.custom_minimum_size = Vector2(0, 24)
	slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	slider.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	slider.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	slider.add_theme_stylebox_override("slider", _sb(Color(1, 1, 1, 0.08), 4))
	var fill := _sb(C_CYAN if is_sfx else C_GOLD, 4)
	slider.add_theme_stylebox_override("grabber_area", fill)
	slider.add_theme_stylebox_override("grabber_area_highlight", fill)
	slider.value_changed.connect(_on_volume_changed.bind(is_sfx))
	row.add_child(slider)

	var value_label := Label.new()
	value_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	value_label.custom_minimum_size = Vector2(40, 0)
	value_label.add_theme_font_size_override("font_size", 12)
	value_label.add_theme_color_override("font_color", C_CYAN if is_sfx else C_GOLD)
	value_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(value_label)

	if is_sfx:
		sfx_sliders.append(slider)
		sfx_volume_labels.append(value_label)
	else:
		music_sliders.append(slider)
		music_volume_labels.append(value_label)
	_sync_volume_sliders()
	return row


# 滑条与百分比标签跟随存档刷新；set_value_no_signal 避免回写触发音频抖动。
func _sync_volume_sliders() -> void:
	var sfx_value := float(_save.get("sfx_volume", Audio.DEFAULT_SFX_VOLUME))
	var music_value := float(_save.get("music_volume", Audio.DEFAULT_MUSIC_VOLUME))
	for slider in sfx_sliders:
		if is_instance_valid(slider):
			slider.set_value_no_signal(sfx_value)
	for slider in music_sliders:
		if is_instance_valid(slider):
			slider.set_value_no_signal(music_value)
	for label in sfx_volume_labels:
		if is_instance_valid(label):
			label.text = "%d%%" % int(round(sfx_value))
	for label in music_volume_labels:
		if is_instance_valid(label):
			label.text = "%d%%" % int(round(music_value))


func _on_volume_changed(value: float, is_sfx: bool) -> void:
	if is_sfx:
		Audio.set_sfx_volume(value)
		for label in sfx_volume_labels:
			if is_instance_valid(label):
				label.text = "%d%%" % int(round(value))
	else:
		Audio.set_music_volume(value)
		for label in music_volume_labels:
			if is_instance_valid(label):
				label.text = "%d%%" % int(round(value))
	# 拖动过程中不落盘，停手后由 _process 统一写入一次。
	_volume_dirty = true
	_volume_save_t = 0.4


func show_pause() -> void:
	_sync_sfx_buttons()
	_sync_music_buttons()
	_fill_music_pickers()
	_fill_music_mode_pickers()
	_sync_volume_sliders()
	_animate_page_enter(pause_screen)


func hide_pause() -> void:
	_animate_page_exit(pause_screen)


func _build_over() -> void:
	over_screen = _screen(0.82)
	var cc := _center(over_screen)
	var vb := _panel(520, cc)
	over_panel = vb.get_parent()
	over_title = _label("血 月 退 潮", 28, Color("c5ccd8"), HORIZONTAL_ALIGNMENT_CENTER)
	vb.add_child(over_title)
	over_time = _label("00:00", 40, C_TEXT, HORIZONTAL_ALIGNMENT_CENTER)
	vb.add_child(over_time)
	over_stats = HBoxContainer.new()
	over_stats.alignment = BoxContainer.ALIGNMENT_CENTER
	over_stats.add_theme_constant_override("separation", 26)
	vb.add_child(over_stats)
	var b1 := _button("再 来 一 局", 15, 300, true)
	b1.pressed.connect(func(): retry_pressed.emit())
	vb.add_child(b1)
	var b2 := _button("返回大厅", 13, 300)
	b2.pressed.connect(func(): hub_pressed.emit())
	vb.add_child(b2)
	var hint := _label("按 R 立即重开 · Esc 返回大厅", 12, C_DIM, HORIZONTAL_ALIGNMENT_CENTER)
	hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	vb.add_child(hint)
	over_frame = ResultFrame.new()
	over_frame.target = over_panel
	over_frame.set_anchors_preset(Control.PRESET_FULL_RECT)
	over_frame.z_index = 2
	over_screen.add_child(over_frame)


func show_gameover(r: Dictionary, level: int, win := false, ticket_return := 0) -> void:
	var previous := _active_root_page()
	hide_all(previous)
	if altar_wrap != null:
		altar_wrap.visible = false
	over_time.text = fmt_time(float(r.t))
	var accent := C_GOLD if win else Color("b8c1cf")
	var panel_style := _sb(Color(0.060, 0.058, 0.092, 0.985) if win else Color(0.045, 0.052, 0.073, 0.985), 20)
	panel_style.content_margin_left = 32
	panel_style.content_margin_right = 32
	panel_style.content_margin_top = 44
	panel_style.content_margin_bottom = 28
	panel_style.shadow_color = Color(accent, 0.10)
	panel_style.shadow_size = 16
	panel_style.shadow_offset = Vector2(0.0, 7.0)
	over_panel.add_theme_stylebox_override("panel", panel_style)
	over_frame.set_result(win)
	if win:
		over_title.text = Locale.t("血 月 通 关")
	else:
		over_title.text = Locale.t("血 月 退 潮")
	over_title.add_theme_color_override("font_color", accent)
	for c in over_stats.get_children():
		c.queue_free()
	var goals: Array = r.get("goals", [])
	var done := 0
	var bonus := 0
	for goal in goals:
		if bool(goal.get("done", false)):
			done += 1
			bonus += int(goal.get("gold", 0))
	over_stats.add_child(_stat_box(str(int(r.kills)), "击杀", accent))
	over_stats.add_child(_stat_box("LV %d" % level, "等级", accent))
	over_stats.add_child(_stat_box("+%d ◆" % (int(r.gold) + bonus), "金币", accent))
	over_stats.add_child(_stat_box("%d/%d" % [done, goals.size()], "目标", accent))
	var diff_name := String(Data.DIFFICULTIES.get(String(r.get("difficulty", "normal")), Data.DIFFICULTIES["normal"]).name)
	over_stats.add_child(_stat_box(Locale.t(diff_name), "难度", accent))
	# 血月挑战通关返还门票奖励，单独展示一笔。
	if ticket_return > 0:
		over_stats.add_child(_stat_box("+%d ◆" % ticket_return, "门票返还", accent))
	_crossfade_root(previous, over_screen)


func _stat_box(value: String, caption: String, accent := Color("ffc94d")) -> Control:
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 2)
	vb.add_child(_label(value, 22, accent, HORIZONTAL_ALIGNMENT_CENTER))
	vb.add_child(_label(caption, 11, C_DIM, HORIZONTAL_ALIGNMENT_CENTER))
	return vb


func fmt_time(sec: float) -> String:
	var s := int(maxf(0.0, sec))
	return "%02d:%02d" % [int(s / 60.0), s % 60]

