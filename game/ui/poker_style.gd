class_name PokerStyle
extends RefCounted
## 视觉规范中枢（翡翠绿 / 香槟金 / 象牙白）。
## 所有页面与组件的圆角、描边、玻璃面板、按钮变体都从这里取，避免各场景重复写样式。
## 与 poker_theme.tres 配套：主题负责「未特化控件」的默认外观，本类负责「特化控件」。

## —— 调色板 ——
const BG_DEEP := Color("#0d1414")  ## 页面底色
const BG_PANEL := Color("#101a17")  ## 面板底色
const EMERALD := Color("#174c38")  ## 翡翠绿
const EMERALD_DEEP := Color("#0d2c21")
const EMERALD_LIGHT := Color("#1e6448")
const GOLD := Color("#b7924a")  ## 香槟金
const GOLD_BRIGHT := Color("#e3c481")
const GOLD_DIM := Color("#6f5a30")
const IVORY := Color("#f3ece0")  ## 象牙白文字
const IVORY_DIM := Color("#a9b4ae")
const TEAL := Color("#3fd7a6")  ## 激活态青绿
const CORAL := Color("#e2624c")  ## 危险操作珊瑚红
const CORAL_DIM := Color("#8a3b30")
const SHADOW := Color(0, 0, 0, 0.5)

## —— 尺寸基准（1080×2340 设计坐标）——
const RADIUS_CARD := 26
const RADIUS_PANEL := 30
const RADIUS_PILL := 999
const BORDER := 2


## 玻璃质感面板：优先用九宫格金框贴图，缺图回落到程序化的深底 + 金描边 + 投影。
static func glass(
	radius: int = RADIUS_CARD,
	border_color: Color = GOLD,
	border_width: int = BORDER,
	bg: Color = Color(BG_PANEL, 0.86)
) -> StyleBox:
	var skinned := PokerSkin.panel_box("glass")
	if skinned != null and border_color == GOLD and bg == Color(BG_PANEL, 0.86):
		return skinned
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = border_color
	sb.set_border_width_all(border_width)
	sb.set_corner_radius_all(radius)
	sb.shadow_color = SHADOW
	sb.shadow_size = 8
	sb.shadow_offset = Vector2(0, 4)
	sb.anti_aliasing = true
	return sb


## 翡翠绿实底面板（牌桌卡片、商品卡等）。
static func emerald_panel(radius: int = RADIUS_CARD, border_color: Color = GOLD) -> StyleBox:
	var skinned := PokerSkin.panel_box("emerald")
	if skinned != null and border_color == GOLD:
		return skinned
	return glass(radius, border_color, BORDER, Color(EMERALD_DEEP, 0.92))


## 珊瑚红危险面板（锁定桌型、破产提示）。
static func danger_panel(radius: int = RADIUS_CARD) -> StyleBox:
	var skinned := PokerSkin.panel_box("danger")
	if skinned != null:
		return skinned
	return glass(radius, CORAL, BORDER, Color("#1e1210").lerp(BG_PANEL, 0.5))


## 纯装饰用的细分隔线样式。
static func divider(color: Color = Color(GOLD, 0.35)) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = color
	sb.set_corner_radius_all(2)
	return sb


## —— 按钮变体 ——
## gold   香槟金主行动（大厅「开始游戏」、加注）
## green  翡翠绿次行动（跟注、购买）
## ghost  透明描边（取消、关闭、页签未选中）
## danger 珊瑚红危险操作（弃牌、退出牌局）
## teal   青绿激活态（页签选中、已装备）
## plain  弱化的扁平按钮（底部导航）
## 按钮样式：优先九宫格贴图（金属渐变/高光/内阴影都在图里），缺图回落到纯色。
static func button_box(variant: String, state: String) -> StyleBox:
	var skinned := PokerSkin.button_box(variant, state)
	if skinned != null:
		return skinned
	return button_box_flat(variant, state)


static func button_box_flat(variant: String, state: String) -> StyleBoxFlat:
	var bg := Color(EMERALD, 0.9)
	var border := GOLD
	var radius := 18
	match variant:
		"gold":
			# 与九宫格贴图的浅香槟底一致，深墨字在两条路径上都够对比
			bg = Color("#c9a761")
			border = GOLD_BRIGHT
		"green":
			bg = Color(EMERALD, 0.95)
			border = GOLD
		"ghost":
			bg = Color(BG_PANEL, 0.6)
			border = Color(GOLD, 0.55)
		"danger":
			bg = Color("#3a1a17")
			border = CORAL
		"teal":
			bg = Color("#123c30")
			border = TEAL
		"plain":
			bg = Color(0, 0, 0, 0)
			border = Color(0, 0, 0, 0)
			radius = 14
	match state:
		"hover":
			bg = bg.lightened(0.12)
			border = border.lightened(0.2)
		"pressed":
			bg = bg.darkened(0.18)
		"disabled":
			bg = Color(bg.darkened(0.45), bg.a * 0.6)
			border = Color(border, 0.28)
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = border
	sb.set_border_width_all(0 if variant == "plain" else BORDER)
	sb.set_corner_radius_all(radius)
	sb.anti_aliasing = true
	if variant != "plain" and state != "disabled":
		sb.shadow_color = SHADOW
		sb.shadow_size = 6
		sb.shadow_offset = Vector2(0, 3)
	return sb


static func button_font_color(variant: String) -> Color:
	match variant:
		"gold":
			# 香槟金按钮是浅色底：金字压金底几乎读不出来，主行动必须用深墨色
			return BG_DEEP
		"danger":
			return CORAL
		"teal":
			return TEAL
		_:
			return IVORY


## 把某个变体套到普通 Button 上（组件与场景共用入口）。
static func apply_button(btn: Button, variant: String = "green") -> void:
	_apply_button_boxes(btn, variant, true)


## 高度不足 PokerSkin.BUTTON_MIN_HEIGHT 的小控件走这个，避免九宫格上下边距互相挤压。
static func apply_button_flat(btn: Button, variant: String = "green") -> void:
	_apply_button_boxes(btn, variant, false)


static func _apply_button_boxes(btn: Button, variant: String, skinned: bool) -> void:
	for state: String in ["normal", "hover", "pressed", "disabled", "focus"]:
		var box_state: String = "hover" if state == "focus" else state
		var box: StyleBox = button_box(variant, box_state) if skinned \
			else button_box_flat(variant, box_state)
		btn.add_theme_stylebox_override(state, box)
	_apply_button_font_colors(btn, variant)


## 各态字色：深墨字不能靠「提亮」做悬停，禁用态也要换一档亮色才不糊。
static func _apply_button_font_colors(btn: Button, variant: String) -> void:
	var fc := button_font_color(variant)
	var dark := fc.get_luminance() < 0.35
	btn.add_theme_color_override("font_color", fc)
	btn.add_theme_color_override(
		"font_hover_color", fc.darkened(0.3) if dark else fc.lightened(0.25))
	btn.add_theme_color_override("font_pressed_color", fc.darkened(0.1))
	btn.add_theme_color_override("font_focus_color", fc)
	# 禁用态保留变体色（「已装备」「等级锁定」仍需可读）；
	# 金色按钮禁用后贴图转暗，深墨字会糊进去，退回暗金。
	btn.add_theme_color_override(
		"font_disabled_color", Color(GOLD_DIM, 0.95) if variant == "gold" else Color(fc, 0.6))


## 圆形图标按钮（返回 / 表情 / 菜单 / 关闭）：整张圆形贴图缩放，不切九宫格。
static func apply_icon_button(btn: Button, diameter: float, variant: String = "ghost") -> void:
	btn.custom_minimum_size = Vector2(diameter, diameter)
	# 容器默认会把子控件拉满，圆形按钮被拉成椭圆；这里锁死为居中不拉伸
	btn.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	btn.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var textured := true
	for state: String in ["normal", "hover", "pressed", "disabled", "focus"]:
		var box_state: String = "hover" if state == "focus" else state
		var box := PokerSkin.icon_button_box(variant, box_state)
		if box == null:
			textured = false
			break
		btn.add_theme_stylebox_override(state, box)
	if not textured:
		apply_button_flat(btn, variant)
		for state in ["normal", "hover", "pressed", "disabled", "focus"]:
			var sb: StyleBoxFlat = btn.get_theme_stylebox(state)
			sb.set_corner_radius_all(int(diameter / 2.0))
	_apply_button_font_colors(btn, variant)


## —— 开关 ——
## CheckBox / CheckButton 的勾选与滑块图标来自 Godot 默认主题（16px 量级），
## 在 1080 宽的设计坐标里换算到手机上只有 5~6pt，根本看不出开/关。
## 所以项目内所有布尔开关都走下面两个用自家按钮皮肤画的控件。


## 右侧 ON/OFF 开关（设置页、牌桌菜单的「音效 / 振动」等）。
static func toggle_button(value: bool, on_toggle: Callable, width: float = 170.0) -> Button:
	return _make_toggle("ON", "OFF", value, on_toggle, Vector2(width, 88))


## 自带文案的开关（买入弹窗「自动补码」、行动面板的预选动作）：
## 选中转青绿实底，未选中是描边，状态一眼可辨。
static func toggle_chip(text: String, value: bool, on_toggle: Callable) -> Button:
	return _make_toggle(text, text, value, on_toggle, Vector2(0, 88))


## 静默改状态（不触发 on_toggle），同时把样式刷成对应的一档。
## 预选互斥复位、弹窗重开时用；直接写 button_pressed 只会改状态不会改外观。
static func set_toggle(btn: Button, value: bool) -> void:
	btn.set_pressed_no_signal(value)
	_style_toggle(btn)


static func _make_toggle(
	on_text: String, off_text: String, value: bool, on_toggle: Callable, min_size: Vector2
) -> Button:
	var btn := Button.new()
	btn.toggle_mode = true
	btn.clip_text = true
	btn.custom_minimum_size = min_size
	btn.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	btn.set_meta("toggle_texts", [off_text, on_text])
	btn.set_pressed_no_signal(value)
	_style_toggle(btn)
	btn.toggled.connect(func(pressed: bool) -> void:
		_style_toggle(btn)
		on_toggle.call(pressed))
	return btn


static func _style_toggle(btn: Button) -> void:
	btn.add_theme_font_override("font", PokerType.strong())
	var on := btn.button_pressed
	var texts: Array = btn.get_meta("toggle_texts", ["OFF", "ON"])
	btn.text = String(texts[1 if on else 0])
	apply_button_flat(btn, "teal" if on else "ghost")
	btn.add_theme_font_size_override("font_size", UIScale.s(UIScale.LABEL))


## 标题文字（金色 + 字距），设计稿里的主标题/弹层标题统一走这里。
static func title_label(text: String, size: int, color: Color = GOLD_BRIGHT) -> Label:
	var lbl := Label.new()
	lbl.text = text
	lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	lbl.add_theme_font_override("font", PokerType.display() if size >= UIScale.DISPLAY \
		else PokerType.title())
	lbl.add_theme_font_size_override("font_size", UIScale.s(size))
	lbl.add_theme_color_override("font_color", color)
	lbl.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.65))
	lbl.add_theme_constant_override("shadow_offset_y", 3)
	lbl.add_theme_constant_override("shadow_outline_size", 2)
	return lbl


## weight 留空时按字号自动分档：区块标题级以上加重，正文用主题兜底的 BOOK。
## 金额一律显式传 PokerType.numeric()。
static func body_label(
	text: String, size: int, color: Color = IVORY, weight: FontVariation = null
) -> Label:
	var lbl := Label.new()
	lbl.text = text
	lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	lbl.add_theme_font_override(
		"font", weight if weight != null else (
			PokerType.strong() if size >= UIScale.HEAD else PokerType.body()))
	lbl.add_theme_font_size_override("font_size", UIScale.s(size))
	lbl.add_theme_color_override("font_color", color)
	return lbl


## 一条居中的金色菱形分隔（设计稿标题下方那条）。
static func ornament(width: float) -> Control:
	var art := PokerSkin.ornament("title_divider_512x40")
	if art != null:
		var rect := TextureRect.new()
		rect.texture = art
		rect.custom_minimum_size = Vector2(width, 34)
		rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
		return rect
	var wrap := HBoxContainer.new()
	wrap.custom_minimum_size = Vector2(width, 20)
	wrap.alignment = BoxContainer.ALIGNMENT_CENTER
	wrap.add_theme_constant_override("separation", 12)
	wrap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	for i in 3:
		if i == 1:
			var diamond := Label.new()
			diamond.text = "◆"
			diamond.add_theme_font_size_override("font_size", UIScale.s(UIScale.CAPTION))
			diamond.add_theme_color_override("font_color", GOLD)
			wrap.add_child(diamond)
			continue
		var line := Panel.new()
		line.custom_minimum_size = Vector2(width * 0.32, 2)
		line.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		line.add_theme_stylebox_override("panel", divider())
		wrap.add_child(line)
	return wrap


## 全屏背景图：底色 + 图片，永不拦截点击（大厅 / 商店共用）。
static func background_layer(parent: Control, texture: Texture2D, scrim: float = 0.0) -> void:
	var bg := ColorRect.new()
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	bg.color = BG_DEEP
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(bg)
	if texture != null:
		var tex := TextureRect.new()
		tex.texture = texture
		tex.set_anchors_preset(Control.PRESET_FULL_RECT)
		tex.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		tex.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
		tex.mouse_filter = Control.MOUSE_FILTER_IGNORE
		parent.add_child(tex)
	if scrim > 0.0:
		var dim := ColorRect.new()
		dim.set_anchors_preset(Control.PRESET_FULL_RECT)
		dim.color = Color(BG_DEEP, scrim)
		dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
		parent.add_child(dim)


## 安全区顶部内边距，换算到 1080×2340 基准坐标（R-15.3）。
## 只在移动端计算：桌面的 get_display_safe_area() 返回的是整块屏幕工作区
## （含菜单栏/任务栏），照搬会把调试窗口的顶栏整体顶下去。
static func safe_top() -> float:
	if not OS.get_name() in ["Android", "iOS"]:
		return 0.0
	var safe := DisplayServer.get_display_safe_area()
	var win_size := DisplayServer.window_get_size()
	if win_size.y <= 0:
		return 0.0
	return float(safe.position.y) * (2340.0 / float(win_size.y))


## 模态弹层外壳：压黑遮罩 + 吞点击的 blocker + 居中金色玻璃面板。
## dismissible=true 时点遮罩直接销毁整层；on_dismiss 用于「只隐藏不销毁」的常驻弹层。
## 两者都不给 = 只挡点击不关闭（用于必须做选择的弹窗，如破产补码）。
## 返回 [overlay, panel]，调用方 free overlay 即整层消失。
static func modal(
	parent: Control,
	panel_size: Vector2,
	dismissible: bool = false,
	on_dismiss: Callable = Callable()
) -> Array:
	var overlay := Control.new()
	overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	parent.add_child(overlay)

	var dim := ColorRect.new()
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	dim.color = Color(0, 0, 0, 0.72)
	overlay.add_child(dim)

	var blocker := Button.new()
	blocker.flat = true
	blocker.set_anchors_preset(Control.PRESET_FULL_RECT)
	apply_button(blocker, "plain")
	if dismissible:
		blocker.pressed.connect(overlay.queue_free)
	elif not on_dismiss.is_null():
		blocker.pressed.connect(on_dismiss)
	overlay.add_child(blocker)

	var panel := PanelContainer.new()
	var box: StyleBox = glass(RADIUS_PANEL)
	box.content_margin_left = 32
	box.content_margin_right = 32
	box.content_margin_top = 26
	box.content_margin_bottom = 26
	panel.add_theme_stylebox_override("panel", box)
	panel.position = Vector2(
		(1080.0 - panel_size.x) / 2.0, (2340.0 - panel_size.y) / 2.0)
	panel.size = panel_size
	overlay.add_child(panel)

	return [overlay, panel]
