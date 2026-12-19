extends Node
## 界面语言：简中为源文本，其余语言按同一顺序查表。

signal language_changed

const Texts := preload("res://scripts/translations.gd")
const CODES := ["zh_CN", "zh_TW", "ja", "ko", "en", "vi"]
const NAMES := ["简体中文", "繁體中文", "日本語", "한국어", "English", "Tiếng Việt"]

var current := "zh_CN"


func t(source: String) -> String:
	if current == "zh_CN" or not Texts.TEXTS.has(source):
		return source
	var index := Texts.LANGUAGES.find(current)
	if index < 0:
		return source
	return String(Texts.TEXTS[source][index])


func tf(source: String, values: Array) -> String:
	return t(source) % values


func set_language(code: String) -> void:
	if not CODES.has(code):
		code = "zh_CN"
	if current == code:
		return
	current = code
	language_changed.emit()


func index_of(code: String) -> int:
	return maxi(0, CODES.find(code))


func code_at(index: int) -> String:
	if index < 0 or index >= CODES.size():
		return "zh_CN"
	return CODES[index]


func help_text() -> String:
	if current == "zh_CN":
		return ""
	return Texts.HELP_TEXTS[maxi(0, Texts.LANGUAGES.find(current))]
