extends Control
## 启动页（7.1）：品牌大标题 + 免责声明一行（R-14.3）。
## 冷启动流程：短暂展示 → 存档重置告知（R-11.4）→ 未完成手牌续局询问（R-3.9.2）→ 大厅。
## 两处询问都走项目自己的模态外壳：这是用户看到的第一屏，原生 Window 对话框最出戏。

const SPLASH_DELAY_SEC := 0.8
const FADE_IN_SEC := 0.5
## 有正文（存档重置的文件清单）与只有标题（续局询问）两种高度
const MODAL_SIZE_TEXT := Vector2(900, 900)
const MODAL_SIZE_PROMPT := Vector2(900, 560)

var _notice_dismissed := false
var _brand: Control


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	PokerStyle.background_layer(self)
	_build_brand()
	_build_disclaimer()
	await get_tree().create_timer(SPLASH_DELAY_SEC).timeout
	_after_splash()


func _build_brand() -> void:
	_brand = VBoxContainer.new()
	_brand.set_anchors_preset(Control.PRESET_FULL_RECT)
	_brand.alignment = BoxContainer.ALIGNMENT_CENTER
	_brand.add_theme_constant_override("separation", 20)
	_brand.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_brand)

	_brand.add_child(PokerStyle.title_label(tr("app_name"), UIScale.DISPLAY))
	_brand.add_child(PokerStyle.ornament(700))

	_brand.modulate.a = 0.0
	create_tween().tween_property(_brand, "modulate:a", 1.0, FADE_IN_SEC)


func _build_disclaimer() -> void:
	var label := PokerStyle.body_label(
		tr("disclaimer_short"), UIScale.LABEL, PokerStyle.IVORY_DIM)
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
	_show_modal(
		"!", "\n".join(PackedStringArray(failed_files)),
		tr("common_ok"), _on_notice_dismissed)


func _on_notice_dismissed() -> void:
	if _notice_dismissed:
		return
	_notice_dismissed = true
	_route_after_notice()


func _route_after_notice() -> void:
	var snapshot := PlayerData.read_snapshot()
	if not snapshot.is_empty():
		_show_resume_prompt(snapshot)
		return
	# 首启欢迎页（mockup 01）：没打过牌且没看过欢迎页才出现
	if not bool(SettingsManager.get_value("welcome_seen")) \
			and int(PlayerData.stats.get("hands_played", 0)) == 0:
		SceneRouter.goto("welcome")
		return
	SceneRouter.goto("lobby")


## 未打完的一手（R-3.9.2 快照）：询问继续或放弃。
func _show_resume_prompt(snapshot: Dictionary) -> void:
	_show_modal(
		tr("lobby_resume_prompt"), "", tr("lobby_resume"),
		_on_resume_confirmed.bind(snapshot),
		tr("lobby_discard_hand"), _on_resume_declined)


func _on_resume_confirmed(snapshot: Dictionary) -> void:
	SceneRouter.goto("table", {"resume": snapshot})


func _on_resume_declined() -> void:
	PlayerData.clear_snapshot()
	SceneRouter.goto("lobby")


## 通用询问弹层：标题 + 正文 + 主按钮（+ 可选次按钮）。
## 必须做出选择，所以点遮罩不关闭。
func _show_modal(
	title_text: String, body_text: String,
	ok_text: String, on_ok: Callable,
	cancel_text: String = "", on_cancel: Callable = Callable()
) -> void:
	var panel_size := MODAL_SIZE_TEXT if body_text != "" else MODAL_SIZE_PROMPT
	var parts := PokerStyle.modal(self, panel_size)
	var overlay: Control = parts[0]
	var panel: PanelContainer = parts[1]

	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 20)
	panel.add_child(box)

	var title := PokerStyle.title_label(title_text, UIScale.TITLE)
	# 「继续未打完的一手？」这类整句标题在英文下会超宽，必须能折行
	title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	box.add_child(title)
	box.add_child(PokerStyle.ornament(panel_size.x - 140))

	# 续局询问只有标题没有正文，这时候不留空档
	if body_text != "":
		var text := PokerStyle.body_label(body_text, UIScale.BODY, PokerStyle.IVORY)
		text.size_flags_vertical = Control.SIZE_EXPAND_FILL
		text.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		text.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		box.add_child(text)
	else:
		var gap := Control.new()
		gap.custom_minimum_size = Vector2(0, 16)
		box.add_child(gap)

	if cancel_text != "":
		var cancel := GoldButton.make(cancel_text, "ghost", UIScale.BODY)
		cancel.custom_minimum_size = Vector2(0, 112)
		cancel.pressed.connect(func() -> void:
			overlay.queue_free()
			on_cancel.call())
		box.add_child(cancel)

	var ok := GoldButton.make(ok_text, "gold", UIScale.HEAD)
	ok.custom_minimum_size = Vector2(0, 112)
	ok.pressed.connect(func() -> void:
		overlay.queue_free()
		on_ok.call())
	box.add_child(ok)
