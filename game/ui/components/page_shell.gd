class_name PageShell
extends Control
## 二级页统一骨架：背景 + 安全区 + 页头 + 纵向滚动内容 +（可选）底部导航。
##
## 页面只需要：
##     var shell := PageShell.make(tr("profile_title"), "profile")
##     add_child(shell)
##     shell.body.add_child(...)
## 此前 7 个页面各自复制了一份顶栏与 ScrollContainer 样板，坐标还互不一致。
##
## 大厅是围绕背景图做的绝对定位构图，不套这个壳；商店只借用 PageHeader。

## mockup 的屏侧留白是 18px 设计（×2.769≈50），内容随之收窄
const CONTENT_W := 980.0
const SIDE_MARGIN := 50.0
## 与 lobby/shop 现值一致，7 个页面的导航栏落在同一像素
const NAV_BOTTOM_MARGIN := 26.0
## 滚动区与导航栏之间留的缝：内容不从半透明玻璃底下滑过去
const NAV_GAP := 20.0
## 竖向滚动条宽度：内容让开这一条，卡片右侧描边才不会被裁掉
const SCROLLBAR_W := 28.0

const DEFAULT_SCRIM := 0.62

var header: PageHeader
## 页面把内容 add_child 到这里
var body: VBoxContainer
## nav_scene 为空时为 null
var nav: BottomNav

var _bg_layer: Control
var _scroll: ScrollContainer


## title_text 已 tr 过；nav_scene 同时决定「挂不挂导航」与「高亮哪一格」；
## back_scene 传 "" 则不画返回键（结算页这类流程页）。
## with_subtitle=true 时先给页头的副标题留出高度，之后 header.set_subtitle() 才不会压到内容。
static func make(
	title_text: String, nav_scene: String = "", back_scene: String = "lobby",
	with_subtitle: bool = false
) -> PageShell:
	var shell := PageShell.new()
	shell._build(title_text, nav_scene, back_scene, with_subtitle)
	return shell


## texture 传 null（默认）→ 程序化页面底：深蓝黑 + 顶部径向微光（mockup 语言）。
func set_background(texture: Texture2D = null, scrim: float = DEFAULT_SCRIM) -> void:
	for child in _bg_layer.get_children():
		_bg_layer.remove_child(child)
		child.queue_free()
	PokerStyle.background_layer(_bg_layer, texture, scrim if texture != null else 0.0)


## 导航栏顶边（页面要往这上面摆浮层时用）；已含底部安全区。
static func nav_top() -> float:
	return 2340.0 - BottomNav.NAV_HEIGHT - NAV_BOTTOM_MARGIN - PokerStyle.safe_bottom()


func _build(
	title_text: String, nav_scene: String, back_scene: String, with_subtitle: bool
) -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)

	_bg_layer = Control.new()
	_bg_layer.set_anchors_preset(Control.PRESET_FULL_RECT)
	_bg_layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_bg_layer)
	set_background()

	header = PageHeader.make(title_text, back_scene)
	if with_subtitle:
		header.reserve_subtitle()
	add_child(header)

	var has_nav := nav_scene != ""
	var top := header.bottom()
	var bottom := (nav_top() - NAV_GAP) if has_nav else (2340.0 - 24.0)

	_scroll = ScrollContainer.new()
	_scroll.position = Vector2(SIDE_MARGIN, top)
	_scroll.size = Vector2(CONTENT_W, bottom - top)
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	add_child(_scroll)

	var margin := MarginContainer.new()
	margin.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	margin.size_flags_vertical = Control.SIZE_EXPAND_FILL
	margin.add_theme_constant_override("margin_left", 12)
	margin.add_theme_constant_override("margin_right", int(SCROLLBAR_W))
	margin.add_theme_constant_override("margin_top", 8)
	margin.add_theme_constant_override("margin_bottom", 40)
	_scroll.add_child(margin)
	PokerStyle.enable_touch_scroll(_scroll)

	body = VBoxContainer.new()
	body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	# 内容不足一屏时撑满视口，页面把 body.alignment 设成 CENTER 就能垂直居中
	# （结算页这种单卡片页面需要）；内容超出时照常长高并滚动
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.custom_minimum_size = Vector2(CONTENT_W - 12 - SCROLLBAR_W, 0)
	# mockup 行间距 8px 设计（≈22）
	body.add_theme_constant_override("separation", 22)
	margin.add_child(body)

	if has_nav:
		# 锚定屏幕底部：更高的机型上多出的高度给内容，导航永远贴底
		nav = BottomNav.new()
		anchor_nav_bottom(nav)
		add_child(nav)
		nav.setup(nav_scene)


## 导航条统一的贴底锚定（lobby/shop 的手排页面也用这个），已含底部安全区。
static func anchor_nav_bottom(nav_control: Control) -> void:
	nav_control.anchor_left = 0.0
	nav_control.anchor_right = 0.0
	nav_control.anchor_top = 1.0
	nav_control.anchor_bottom = 1.0
	var bottom_gap := NAV_BOTTOM_MARGIN + PokerStyle.safe_bottom()
	nav_control.offset_left = SIDE_MARGIN
	nav_control.offset_right = SIDE_MARGIN + CONTENT_W
	nav_control.offset_top = -(BottomNav.NAV_HEIGHT + bottom_gap)
	nav_control.offset_bottom = -bottom_gap
