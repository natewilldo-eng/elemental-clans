class_name UpdatePanel
extends PanelContainer
## S5-37: "A newer Haven is ready": asks, shows how far the download is, and says so if it did not work.

signal wanted
signal refused

var _text := Label.new()
var _bar := ProgressBar.new()
var _yes := Button.new()
var _no := Button.new()


func _init() -> void:
	var box := VBoxContainer.new()
	box.custom_minimum_size = Vector2(420, 0)
	box.add_theme_constant_override("separation", 12)
	add_child(box)
	var title := Label.new()
	title.text = Strings.t("update.title")
	title.add_theme_font_size_override("font_size", 22)
	box.add_child(title)
	_text.text = Strings.t("update.text")
	_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_text.custom_minimum_size = Vector2(420, 0)
	box.add_child(_text)
	_bar.max_value = 1.0
	_bar.show_percentage = false
	_bar.visible = false
	box.add_child(_bar)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	box.add_child(row)
	_yes.text = Strings.t("update.yes")
	_yes.pressed.connect(func() -> void:
		show_progress(0.0)
		wanted.emit())
	row.add_child(_yes)
	_no.text = Strings.t("update.no")
	_no.pressed.connect(refused.emit)
	row.add_child(_no)


func show_progress(part: float) -> void:
	_bar.visible = true
	_bar.value = part
	_yes.disabled = true
	_text.text = Strings.t("update.fetching", {"percent": floori(part * 100.0)})


func show_restarting() -> void:
	_no.disabled = true
	_text.text = Strings.t("update.restarting")


func show_failed() -> void:
	_bar.visible = false
	_yes.disabled = false
	_no.disabled = false
	_yes.text = Strings.t("update.again")
	_text.text = Strings.t("update.failed")
