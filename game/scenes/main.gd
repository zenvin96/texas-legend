extends Control
## 启动页（7.1）：品牌大标题 + 免责声明一行（R-14.3）。
## 冷启动流程：短暂展示 → 存档重置告知（R-11.4）→ 未完成手牌续局询问（R-3.9.2）→ 大厅。

const SPLASH_DELAY_SEC := 0.8

var _notice_dismissed := false


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	_build_background()
	_build_title()
	_build_disclaimer()
	await get_tree().create_timer(SPLASH_DELAY_SEC).timeout
	_after_splash()


func _build_background() -> void:
	var bg := ColorRect.new()
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	bg.color = Color(0.05, 0.08, 0.07)
	add_child(bg)


func _build_title() -> void:
	var title := Label.new()
	title.text = tr("app_name")
	title.set_anchors_preset(Control.PRESET_FULL_RECT)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	PokerType.apply(title, PokerType.display())
	title.add_theme_font_size_override("font_size", UIScale.s(UIScale.DISPLAY))
	title.add_theme_color_override("font_color", Color(1.0, 0.9, 0.5))
	add_child(title)


func _build_disclaimer() -> void:
	var label := Label.new()
	label.text = tr("disclaimer_short")
	label.anchor_left = 0.0
	label.anchor_right = 1.0
	label.anchor_top = 1.0
	label.anchor_bottom = 1.0
	label.offset_left = 40.0
	label.offset_right = -40.0
	label.offset_top = -240.0
	label.offset_bottom = -60.0
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.autowrap_mode = TextServer.AUTOWRAP_WORD
	label.add_theme_font_size_override("font_size", UIScale.s(UIScale.LABEL))
	label.add_theme_color_override("font_color", Color(0.85, 0.85, 0.85, 0.9))
	add_child(label)


## —— 冷启动路由 ——


func _after_splash() -> void:
	var failed_files := PlayerData.load_failed_files()
	if not failed_files.is_empty():
		_show_reset_notice(failed_files)
		return
	_route_after_notice()


## 存档损坏被重置的告知（R-11.4：不静默清档）。文件名是数据标识而非界面文案，
## 无需 tr()；标题用中英文都成立的符号，避免生造本地化 key。
func _show_reset_notice(failed_files: Array) -> void:
	var dialog := AcceptDialog.new()
	dialog.title = "!"
	dialog.dialog_text = "\n".join(PackedStringArray(failed_files))
	dialog.ok_button_text = tr("common_ok")
	add_child(dialog)
	dialog.confirmed.connect(_on_notice_dismissed)
	dialog.canceled.connect(_on_notice_dismissed)
	dialog.popup_centered()


func _on_notice_dismissed() -> void:
	if _notice_dismissed:
		return
	_notice_dismissed = true
	_route_after_notice()


func _route_after_notice() -> void:
	var snapshot := PlayerData.read_snapshot()
	if snapshot.is_empty():
		SceneRouter.goto("lobby")
	else:
		_show_resume_prompt(snapshot)


## 未打完的一手（R-3.9.2 快照）：询问继续或放弃。
func _show_resume_prompt(snapshot: Dictionary) -> void:
	var dialog := ConfirmationDialog.new()
	dialog.dialog_text = tr("lobby_resume_prompt")
	dialog.ok_button_text = tr("lobby_resume")
	dialog.cancel_button_text = tr("lobby_discard_hand")
	add_child(dialog)
	dialog.confirmed.connect(_on_resume_confirmed.bind(snapshot))
	dialog.canceled.connect(_on_resume_declined)
	dialog.popup_centered()


func _on_resume_confirmed(snapshot: Dictionary) -> void:
	SceneRouter.goto("table", {"resume": snapshot})


func _on_resume_declined() -> void:
	PlayerData.clear_snapshot()
	SceneRouter.goto("lobby")
