extends Node
## 皮肤预览回归：共享绘制资源、预览控件状态、面板联动与布局。

const PreviewScript := preload("res://scripts/skin_preview.gd")
const UIScript := preload("res://scripts/ui.gd")
const SkinArt := preload("res://scripts/skin_art.gd")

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


func _find_label(node: Node, text: String) -> bool:
	if node is Label and String(node.text) == text:
		return true
	for child in node.get_children():
		if _find_label(child, text):
			return true
	return false


func _find_button(node: Node) -> Button:
	if node is Button:
		return node
	for child in node.get_children():
		var found := _find_button(child)
		if found != null:
			return found
	return null


func _border_color(row: PanelContainer) -> Color:
	var style := row.get_theme_stylebox("panel") as StyleBoxFlat
	if style == null:
		return Color(0, 0, 0, 0)
	return style.border_color


func _test_shared_art() -> void:
	var game_script: Script = load("res://scripts/game.gd")
	var preview_script: Script = load("res://scripts/skin_preview.gd")
	var game_consts: Dictionary = game_script.get_script_constant_map()
	var preview_consts: Dictionary = preview_script.get_script_constant_map()
	_expect(game_consts.has("SkinArt"), "游戏脚本复用共享皮肤绘制")
	_expect(preview_consts.has("SkinArt"), "预览脚本复用共享皮肤绘制")
	var game_art = game_consts.get("SkinArt")
	var preview_art = preview_consts.get("SkinArt")
	_expect(
		game_art != null and preview_art != null and String(game_art.resource_path) == String(preview_art.resource_path),
		"游戏与预览指向同一份皮肤绘制"
	)
	var method_names := []
	for method in game_script.get_script_method_list():
		method_names.append(String(method.name))
	_expect(
		not method_names.has("_draw_cat_skin") and not method_names.has("_draw_dog_skin"),
		"游戏脚本不再保留重复的皮肤绘制实现"
	)


func _test_preview_node() -> void:
	var preview = PreviewScript.new()
	add_child(preview)
	_expect(preview.skin_id == "classic", "预览默认展示经典皮肤")
	_expect(preview.custom_minimum_size.x >= 160.0 and preview.custom_minimum_size.y >= 140.0, "预览区域具备可用基础尺寸")
	_expect(preview.mouse_filter == Control.MOUSE_FILTER_IGNORE, "预览区域不拦截鼠标操作")
	_expect(preview.clip_contents, "预览内容不溢出卡片")

	preview.set_skin("dog")
	_expect(preview.skin_id == "dog", "预览可切换到指定皮肤")
	preview.set_skin("dog")
	_expect(preview.skin_id == "dog", "重复设置同一皮肤保持稳定")
	for id in Data.SKINS.keys():
		preview.set_skin(String(id))
		_expect(preview.skin_id == String(id), "预览覆盖皮肤数据表中的 %s" % String(id))

	preview.size = Vector2(186, 152)
	_expect(absf(preview.ball_scale() - 152.0 * 0.70 / SkinArt.SPRITE_SPAN) < 0.001, "预览球体按控件短边缩放")
	preview.size = Vector2(600, 152)
	_expect(absf(preview.ball_scale() - 152.0 * 0.70 / SkinArt.SPRITE_SPAN) < 0.001, "宽幅预览仍以短边计算倍率")
	preview.size = Vector2(600, 600)
	_expect(is_equal_approx(preview.ball_scale(), 4.6), "过大的预览区域使用最大倍率")
	preview.size = Vector2(120, 120)
	var small_scale := preview.ball_scale()
	preview.size = Vector2(240, 240)
	_expect(preview.ball_scale() > small_scale, "预览尺寸增大时球体同步放大")
	preview.queue_free()


func _test_ui() -> void:
	Locale.set_language("zh_CN")
	var original_skin := String(Save.data.get("skin", "classic"))
	var ui = UIScript.new()
	add_child(ui)
	ui.show_title(Save.data)
	ui.show_skins()
	await get_tree().process_frame
	await get_tree().process_frame
	_expect(ui.skin_preview != null and ui.skin_preview.is_visible_in_tree(), "皮肤面板显示预览区域")
	_expect(String(ui.skin_preview.skin_id) == original_skin, "打开面板时预览为当前装备皮肤")
	_expect(ui.skin_preview_name.text == Locale.t(String(Data.SKINS[original_skin].name)), "预览名称与装备皮肤一致")
	_expect(ui.skin_preview_state.text == Locale.t("使用中"), "装备皮肤标记为使用中")
	_expect(ui.skin_preview.size.x >= 160.0 and ui.skin_preview.size.y >= 140.0, "预览区域在容器中保持可读尺寸")

	var preview_rect: Rect2 = ui.skin_preview.get_global_rect()
	var overlaps := false
	for row in ui._skin_rows.values():
		if preview_rect.intersects(row.get_global_rect()):
			overlaps = true
	_expect(not overlaps, "预览区域不遮挡皮肤列表")

	ui._preview_skin("dog")
	_expect(String(ui.skin_preview.skin_id) == "dog", "切换预览即时更新球体")
	_expect(ui.skin_preview_name.text == Locale.t("小狗"), "预览名称随切换更新")
	_expect(ui.skin_preview_desc.text == Locale.t("棕色垂耳、黑鼻子和小舌头"), "预览描述随切换更新")
	_expect(ui.skin_preview_state.text.contains("Lv5") and ui.skin_preview_state.text.contains("120"), "预览显示未拥有皮肤的条件")
	var dog_row: PanelContainer = ui._skin_rows["dog"]
	var classic_row: PanelContainer = ui._skin_rows[original_skin]
	_expect(_border_color(dog_row) == ui.C_CYAN, "预览中的皮肤行高亮")
	_expect(_border_color(classic_row) != ui.C_CYAN, "非预览行保持普通描边")

	var click := InputEventMouseButton.new()
	click.button_index = MOUSE_BUTTON_LEFT
	click.pressed = true
	ui._on_skin_row_input(click, "cat")
	_expect(String(ui.skin_preview.skin_id) == "cat", "点击列表项同样切换预览")

	var requested := [""]
	ui.skin_requested.connect(func(id): requested[0] = String(id))
	var dog_button := _find_button(ui._skin_rows["dog"])
	_expect(dog_button != null, "皮肤行保留购买/使用按钮")
	if dog_button != null:
		dog_button.pressed.emit()
	_expect(requested[0] == "dog", "预览列表按钮沿用原有购买/使用请求")

	ui._refresh_skins()
	_expect(String(ui.skin_preview.skin_id) == original_skin, "刷新列表后预览回到装备皮肤")

	Save.data.skin = "cat"
	if not Save.data.skins.has("cat"):
		Save.data.skins.append("cat")
	ui.refresh_hub(Save.data)
	await get_tree().process_frame
	_expect(String(ui.skin_preview.skin_id) == "cat", "装备新皮肤后预览同步")
	_expect(ui.skin_preview_state.text == Locale.t("使用中"), "新装备皮肤标记为使用中")

	Locale.set_language("en")
	_expect(ui.skin_preview_name.text == "Cat", "预览名称跟随语言切换")
	_expect(_find_label(ui.skin_panel, "SKIN PREVIEW"), "预览标题跟随语言切换")
	Locale.set_language("zh_CN")

	Save.data.skin = original_skin
	ui.queue_free()
	await get_tree().process_frame


func _run() -> void:
	if not Save.has_account():
		Save.register_account("测试玩家")
	_test_shared_art()
	_test_preview_node()
	await _test_ui()
	print("SKIN PREVIEW TESTS: %d checks, %d failures" % [checks, failures])
	get_tree().quit(0 if failures == 0 else 1)
