class_name PokerStyle
extends RefCounted
## 视觉规范中枢（Claude Design mockup / Handoff Spec 落地版）。
## 设计语言：近黑蓝页面底 + 平面 #111823 面板 + 白色发丝边框；
## 金色只留给主 CTA、底池与金额，薄荷绿表示「我方/正向/进行中」，红色只用于危险。
## 颜色与几何令牌一律来自 Palette；本类负责把令牌组装成 StyleBox 与常用控件。

## —— 调色板别名（历史名保留，60+ 调用点不动；新代码请直接用 Palette）——
const BG_DEEP := Palette.BG_SCREEN
const BG_PANEL := Palette.PANEL
const EMERALD := Palette.FELT_HI
const EMERALD_DEEP := Palette.FELT_LO
const GOLD := Palette.GOLD
const GOLD_BRIGHT := Palette.GOLD_TEXT
const GOLD_DIM := Palette.GOLD_LO
const IVORY := Palette.TEXT
const IVORY_DIM := Palette.TEXT_MUTE
const TEAL := Palette.MINT
const CORAL := Palette.DANGER
const CORAL_TEXT := Palette.DANGER_TEXT
const INK := Palette.INK
const SHADOW := Color(0, 0, 0, 0.5)

## —— 尺寸基准（1080×2340 画布；Spec §3）——
const RADIUS_CARD := Palette.RADIUS_ROW
const RADIUS_PANEL := Palette.RADIUS_FEATURE
const RADIUS_PILL := 999
const BORDER := Palette.HAIRLINE_W


## 标准面板：平面深蓝底 + 白色发丝边。没有金边、没有玻璃感——金边只属于 CTA 与底池。
## 用 GradientStyleBox 环带画边框：StyleBoxFlat 的 AA 环在真机 1.08x 亚像素上
## 会与边框叠绘出一条位置相关的亮缝（8% 白能叠到 30%），所有容器边框
## 粗细不一的元凶；环带是单次合成，像素值即 CSS 口径（描边色压底色）。
static func glass(
	radius: int = RADIUS_CARD,
	border_color: Color = Color(1, 1, 1, 0.08),
	border_width: int = BORDER,
	bg: Color = Color(Palette.PANEL, 0.97)
) -> StyleBox:
	var sb := GradientStyleBox.make(bg, bg, 180.0, radius, border_color, border_width)
	# StyleBoxFlat 的隐式内容边距 = 边框宽；换环带后补上，容器内边距不变
	sb.set_content_margin_all(border_width)
	return sb


## 内嵌面（去线框感的关键件）：卡片内部的次级容器一律用它——只点染不描边，
## 让「边框」成为 section 级的专属语言，界面才有 surface 层级。
static func inset(radius: int = Palette.RADIUS_CHIP, bg: Color = Color(1, 1, 1, 0.045)) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.set_corner_radius_all(radius)
	sb.corner_detail = 16
	sb.anti_aliasing = true
	return sb


## 强调面板（原「翡翠面板」）：mockup featured card 的绿→深蓝渐变 + 金 22% 描边。
static func emerald_panel(radius: int = RADIUS_CARD, border_color: Color = GOLD) -> StyleBox:
	return GradientStyleBox.make(
		Color("#16513F"), Color("#101821"), 205.0, radius,
		Color(border_color, 0.22), BORDER)


## 危险面板（锁定桌型、破产提示）：红色 10% 点染 + 红色 32% 描边。
static func danger_panel(radius: int = RADIUS_CARD) -> StyleBox:
	return glass(radius, Color(Palette.DANGER, 0.32), BORDER,
		Palette.PANEL.lerp(Palette.DANGER, 0.10))


## 纯装饰用的细分隔线样式。
static func divider(color: Color = Palette.hairline(0.10)) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = color
	sb.set_corner_radius_all(2)
	return sb


## —— 按钮变体（mockup 行动区三键的语言）——
## gold   金色主行动（唯一的实底金；字用深墨）
## green  中性面（跟注/过牌/购买：白 6% 底 + 白 14% 边）
## ghost  更弱的中性面（取消、未选中页签）
## danger 红色 ghost（弃牌：红 10% 底 + 红 32% 边 + 红字）
## teal   薄荷激活态（选中页签、已装备、预选中）
## plain  纯热区
static func button_box(variant: String, state: String) -> StyleBox:
	return button_box_flat(variant, state)


static func button_box_flat(variant: String, state: String) -> StyleBox:
	# 金色主行动是唯一的渐变按钮（mockup：160deg #E3B23C→#B98A1E + 白 18% 边）
	if variant == "gold":
		return _gold_gradient_box(state)
	# 红色实底渐变只给 All-in 最终确认（mockup 08：唯一的破坏性主按钮）
	if variant == "danger_fill":
		return _danger_gradient_box(state)
	var bg := Palette.hairline(0.06)
	var border := Palette.hairline(0.14)
	var radius := Palette.RADIUS_BUTTON
	match variant:
		"green":
			pass  # 中性面就是默认值
		"ghost":
			bg = Palette.hairline(0.05)
			border = Palette.hairline(0.12)
		"danger":
			bg = Color(Palette.DANGER, 0.10)
			border = Color(Palette.DANGER, 0.32)
		"teal":
			bg = Color(Palette.MINT, 0.12)
			border = Color(Palette.MINT, 0.35)
		"plain":
			bg = Color(0, 0, 0, 0)
			border = Color(0, 0, 0, 0)
			radius = Palette.RADIUS_CHIP
	match state:
		"hover":
			bg = Color(bg.lightened(0.10), minf(bg.a + 0.05, 1.0))
			border = Color(border, minf(border.a + 0.10, 1.0))
		"pressed":
			bg = Color(bg.darkened(0.18), bg.a)
		"disabled":
			bg = Color(bg.darkened(0.30), bg.a * 0.5)
			border = Color(border, border.a * 0.4)
	var sb := GradientStyleBox.make(
		bg, bg, 180.0, radius, border, 0.0 if variant == "plain" else BORDER)
	if variant != "plain":
		# StyleBoxFlat 的默认内容边距=边框宽；换环带后补上，按钮内边距不变
		sb.set_content_margin_all(BORDER)
	return sb


static func _gold_gradient_box(state: String) -> GradientStyleBox:
	var from := Palette.GOLD
	var to := Palette.GOLD_LO
	var border := Palette.hairline(0.18)
	match state:
		"hover":
			from = from.lightened(0.08)
			to = to.lightened(0.08)
			border = Palette.hairline(0.30)
		"pressed":
			from = from.darkened(0.10)
			to = to.darkened(0.10)
		"disabled":
			from = Color(from.darkened(0.42), 0.6)
			to = Color(to.darkened(0.42), 0.6)
			border = Palette.hairline(0.06)
	var sb := GradientStyleBox.make(from, to, 160.0, Palette.RADIUS_BUTTON, border, BORDER)
	sb.set_content_margin_all(0)
	sb.content_margin_left = 20
	sb.content_margin_right = 20
	sb.content_margin_top = 10
	sb.content_margin_bottom = 10
	return sb


static func _danger_gradient_box(state: String) -> GradientStyleBox:
	var from := Color("#E5484D")
	var to := Color("#A82227")
	var border := Palette.hairline(0.16)
	match state:
		"hover":
			from = from.lightened(0.08)
			to = to.lightened(0.08)
		"pressed":
			from = from.darkened(0.10)
			to = to.darkened(0.10)
		"disabled":
			from = Color(from.darkened(0.42), 0.6)
			to = Color(to.darkened(0.42), 0.6)
			border = Palette.hairline(0.06)
	var sb := GradientStyleBox.make(from, to, 160.0, Palette.RADIUS_BUTTON, border, BORDER)
	sb.set_content_margin_all(0)
	sb.content_margin_left = 20
	sb.content_margin_right = 20
	sb.content_margin_top = 10
	sb.content_margin_bottom = 10
	return sb


## 头像面：mockup 的板岩渐变圆角方块；英雄用金渐变（145deg），行动中转薄荷描边。
static func avatar_box(size: float, active: bool = false, gold: bool = false) -> GradientStyleBox:
	var from := Color("#E3B23C") if gold else Color("#9FB3C6")
	var to := Color("#8A6A18") if gold else Color("#5D7386")
	var border := Palette.MINT if active else Palette.hairline(0.22)
	return GradientStyleBox.make(
		from, to, 145.0, size * 0.35, border, 5.0 if active else float(BORDER))


static func button_font_color(variant: String) -> Color:
	match variant:
		"gold":
			# 金底上只能压深墨字，金字压金底读不出来
			return INK
		"danger":
			return Palette.DANGER_TEXT
		"danger_fill":
			return Color("#FFF1F1")
		"teal":
			return Palette.MINT
		_:
			return Palette.TEXT


## 把某个变体套到普通 Button 上（组件与场景共用入口）。
static func apply_button(btn: Button, variant: String = "green") -> void:
	_apply_button_boxes(btn, variant)


## 与 apply_button 等价（贴图皮肤时代的低高度分支，保留名字以兼容调用点）。
static func apply_button_flat(btn: Button, variant: String = "green") -> void:
	_apply_button_boxes(btn, variant)


static func _apply_button_boxes(btn: Button, variant: String) -> void:
	for state: String in ["normal", "hover", "pressed", "disabled", "focus"]:
		var box_state: String = "hover" if state == "focus" else state
		btn.add_theme_stylebox_override(state, button_box_flat(variant, box_state))
	_apply_button_font_colors(btn, variant)


## 各态字色：深墨字不能靠「提亮」做悬停，禁用态也要换一档才不糊。
static func _apply_button_font_colors(btn: Button, variant: String) -> void:
	var fc := button_font_color(variant)
	var dark := fc.get_luminance() < 0.35
	btn.add_theme_color_override("font_color", fc)
	btn.add_theme_color_override(
		"font_hover_color", fc.darkened(0.3) if dark else fc.lightened(0.25))
	btn.add_theme_color_override("font_pressed_color", fc.darkened(0.1))
	btn.add_theme_color_override("font_focus_color", fc)
	# 禁用态保留变体色（「已装备」「等级锁定」仍需可读）；
	# 金色按钮禁用后底色转暗，深墨字会糊进去，退回暗金。
	btn.add_theme_color_override(
		"font_disabled_color", Color(GOLD_DIM, 0.95) if variant == "gold" else Color(fc, 0.6))


## 换圆角档（快捷档 chip 是 11px 圆角，不是按钮的 16px）。
## 必须在 apply_button 之后调用——每次套变体都会重建 StyleBox。
static func set_button_radius(btn: Button, radius: int) -> void:
	for state: String in ["normal", "hover", "pressed", "disabled", "focus"]:
		var sb: StyleBox = btn.get_theme_stylebox(state)
		if sb is GradientStyleBox:
			(sb as GradientStyleBox).corner_radius = radius
			sb.emit_changed()  # 直改属性不发信号，需手动请求重绘
		elif sb is StyleBoxFlat:
			(sb as StyleBoxFlat).set_corner_radius_all(radius)


## 圆形/圆角图标按钮（返回 / 表情 / 菜单 / 关闭）：mockup 的白 6% 圆角块。
static func apply_icon_button(btn: Button, diameter: float, variant: String = "ghost") -> void:
	btn.custom_minimum_size = Vector2(diameter, diameter)
	# 容器默认会把子控件拉满，这里锁死为居中不拉伸
	btn.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	btn.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	apply_button(btn, variant)
	for state in ["normal", "hover", "pressed", "disabled", "focus"]:
		var sb := btn.get_theme_stylebox(state)
		# mockup 顶栏按钮是 12px 设计圆角的方圆块，不是正圆
		if sb is StyleBoxFlat:
			(sb as StyleBoxFlat).set_corner_radius_all(int(diameter * 0.33))
		elif sb is GradientStyleBox:
			(sb as GradientStyleBox).corner_radius = diameter * 0.33
			sb.emit_changed()  # 直改属性不发信号，需手动请求重绘
	_apply_button_font_colors(btn, variant)


## —— 开关 ——
## CheckBox / CheckButton 的勾选与滑块图标来自 Godot 默认主题（16px 量级），
## 在 1080 宽的设计坐标里换算到手机上只有 5~6pt，根本看不出开/关。
## 所以项目内所有布尔开关都走下面两个用按钮变体画的控件。


## 右侧 ON/OFF 开关（设置页、牌桌菜单的「音效 / 振动」等）。
static func toggle_button(value: bool, on_toggle: Callable, width: float = 170.0) -> Button:
	return _make_toggle("ON", "OFF", value, on_toggle, Vector2(width, 88))


## 自带文案的开关（买入弹窗「自动补码」、行动面板的预选动作）：
## 选中转薄荷激活态，未选中是描边，状态一眼可辨。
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


## 标题文字：mockup 的标题是白色 SemiBold，金色只留给金额——默认色改为主文字色。
## 无模糊的硬偏移阴影是「游戏默认 UI」感的来源之一，只给品牌大字保留。
static func title_label(text: String, size: int, color: Color = IVORY) -> Label:
	var lbl := Label.new()
	lbl.text = text
	lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	lbl.add_theme_font_override("font", PokerType.display() if size >= UIScale.DISPLAY \
		else PokerType.title())
	lbl.add_theme_font_size_override("font_size", UIScale.s(size))
	lbl.add_theme_color_override("font_color", color)
	if size >= UIScale.DISPLAY:
		lbl.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.5))
		lbl.add_theme_constant_override("shadow_offset_y", 3)
	return lbl


## 大写小标签（mockup overline：9px + .1em 字距 + 弱色），配大数值/金额用。
static func overline_label(text: String, color: Color = Palette.TEXT_MUTE) -> Label:
	var lbl := Label.new()
	lbl.text = text
	lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	lbl.add_theme_font_override("font", PokerType.overline())
	lbl.add_theme_font_size_override("font_size", UIScale.s(UIScale.OVERLINE))
	lbl.add_theme_color_override("font_color", color)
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


## 居中分隔纹饰：两段白色发丝线夹一枚金色菱形（mockup 的 overline 语言）。
static func ornament(width: float) -> Control:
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


## 全屏背景：深底色 + 顶部径向微光（mockup 的 radial-gradient 页面底），永不拦截点击。
## texture 参数保留兼容旧调用（现在全部传 null，走程序化背景）。
static func background_layer(parent: Control, texture: Texture2D = null, scrim: float = 0.0) -> void:
	var bg := ColorRect.new()
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	bg.color = Palette.BG_SCREEN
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
	else:
		var glow := TextureRect.new()
		var glow_tex := GradientTexture2D.new()
		var g := Gradient.new()
		g.offsets = PackedFloat32Array([0.0, 0.6, 1.0])
		g.colors = PackedColorArray([
			Color("#121A26"), Color(Palette.BG_SCREEN, 0.0), Color(Palette.BG_SCREEN, 0.0)])
		glow_tex.gradient = g
		glow_tex.fill = GradientTexture2D.FILL_RADIAL
		glow_tex.fill_from = Vector2(0.5, 0.0)
		glow_tex.fill_to = Vector2(0.5, 0.85)
		glow_tex.width = 512
		glow_tex.height = 512
		glow.texture = glow_tex
		glow.anchor_left = 0.0
		glow.anchor_right = 1.0
		glow.anchor_top = 0.0
		glow.anchor_bottom = 0.42
		glow.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		glow.stretch_mode = TextureRect.STRETCH_SCALE
		glow.mouse_filter = Control.MOUSE_FILTER_IGNORE
		parent.add_child(glow)
	if scrim > 0.0:
		var dim := ColorRect.new()
		dim.set_anchors_preset(Control.PRESET_FULL_RECT)
		dim.color = Color(Palette.BG_DEEP, scrim)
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


## 底部安全区（iPhone home indicator 等），同样换算到 2340 基准；导航条与行动区让开它。
static func safe_bottom() -> float:
	if not OS.get_name() in ["Android", "iOS"]:
		return 0.0
	var safe := DisplayServer.get_display_safe_area()
	var win_size := DisplayServer.window_get_size()
	if win_size.y <= 0:
		return 0.0
	return maxf(float(win_size.y - safe.end.y), 0.0) * (2340.0 / float(win_size.y))


## 模态弹层外壳：压黑遮罩 + 吞点击的 blocker + 居中面板。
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


## —— 触摸滚动 ——


## 让 ScrollContainer 在触摸屏上真的能「按着内容拖」。
##
## ScrollContainer 的 ScreenTouch/ScreenDrag 走的是 GUI 冒泡：事件先给指针下最上层
## 控件，再逐级上浮，遇到 MOUSE_FILTER_STOP 就截断。而 PanelContainer / Button
## 默认就是 STOP——大厅的卡片和「整行透明按钮」把手指按住的那一下全吃了，
## 只有卡片之间的缝隙能拖动。
##
## 桌面上看不出来：滚轮事件有 force_pass_scroll_events 特权可以穿过 STOP，
## 而且 1080×2340 下大厅内容还没超出视口；iOS 的安全区把视口压掉约 200px
## 才第一次出现滚动余量，于是 bug 只在真机上现形。
##
## 修法是把内容子树里的 STOP 降级为 PASS：控件照样先收到自己的点击
## （PASS = 我处理，也放行），事件继续上浮到 ScrollContainer。
## 内容随时重建（刷新行列表、换筛选），所以挂在 sort_children 上每次重排补一遍。
## 拖动判定阈值：超过它才算「在滚」，此前一律算点击。
## 1080 基准 ÷ 390pt 屏宽 ≈ 2.77，28 ≈ 10pt，正是 iOS 的 tap slop。
## 不能留默认的 0：0 意味着任何位移都立刻进入滚动态，ScrollContainer 会
## propagate NOTIFICATION_SCROLL_BEGIN 取消子按钮的按压——手指按下时抖一像素，
## 这一下点击就没了（实测 PASS+deadzone=0 微抖 10px 点击丢失）。
const SCROLL_DEADZONE := 28


static func enable_touch_scroll(scroll: ScrollContainer) -> void:
	if scroll.has_meta("touch_scroll"):
		return
	scroll.set_meta("touch_scroll", true)
	scroll.scroll_deadzone = SCROLL_DEADZONE
	_pass_through_children(scroll)
	scroll.sort_children.connect(_pass_through_children.bind(scroll))


## 子树里 STOP → PASS；IGNORE 保持不动（纯装饰层本来就不该收事件）。
static func _pass_through_children(node: Node) -> void:
	for child in node.get_children():
		var ctl := child as Control
		if ctl != null and ctl.mouse_filter == Control.MOUSE_FILTER_STOP:
			ctl.mouse_filter = Control.MOUSE_FILTER_PASS
		_pass_through_children(child)
