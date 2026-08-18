class_name TableFelt
extends Control
## 程序绘制的桌面（Handoff Spec §4 / mockup 的 CSS 桌面翻译）：
## 大圆角矩形围栏 + 径向渐变呢面 + 内晕影 + 金色发丝线。零贴图依赖。
## 渐变用 GradientTexture2D 铺满矩形，再借呢面 Panel 的
## clip_children = CLIP_CHILDREN_AND_DRAW 裁成圆角形状（与 PlayingCard 同一招）。

var felt_color := Palette.FELT_HI:
	set(value):
		felt_color = value
		_refresh()

var rim_color := Palette.RIM:
	set(value):
		rim_color = value
		_refresh()

var _rim: Panel
var _felt: Panel
var _gradient_tex: GradientTexture2D
var _hairline: Panel


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE

	_rim = _full_rect_panel(self, 0.0)

	_felt = _full_rect_panel(self, Palette.FELT_RIM_W)
	_felt.clip_children = CanvasItem.CLIP_CHILDREN_AND_DRAW

	var gradient := TextureRect.new()
	_gradient_tex = GradientTexture2D.new()
	_gradient_tex.gradient = Gradient.new()
	_gradient_tex.fill = GradientTexture2D.FILL_RADIAL
	_gradient_tex.fill_from = Palette.FELT_GRADIENT_CENTER
	# 半径盖过矩形四角，边缘落在 mid→lo 之间，贴近 CSS 的 110%/90% 径向渐变
	_gradient_tex.fill_to = Palette.FELT_GRADIENT_CENTER + Vector2(0.0, 0.92)
	# 接近实际铺放尺寸采样（256 铺到 ~1590px 会拉出色带）
	_gradient_tex.width = 1024
	_gradient_tex.height = 2048
	gradient.texture = _gradient_tex
	gradient.set_anchors_preset(Control.PRESET_FULL_RECT)
	gradient.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	gradient.stretch_mode = TextureRect.STRETCH_SCALE
	gradient.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_felt.add_child(gradient)

	# 呢面噪点：极弱明暗抖动，破除大面积渐变的色带并带一点织物质感
	var grain := TextureRect.new()
	var noise := FastNoiseLite.new()
	noise.noise_type = FastNoiseLite.TYPE_VALUE
	noise.frequency = 0.9
	var noise_tex := NoiseTexture2D.new()
	noise_tex.noise = noise
	noise_tex.width = 256
	noise_tex.height = 256
	noise_tex.seamless = true
	var ramp := Gradient.new()
	ramp.offsets = PackedFloat32Array([0.0, 1.0])
	ramp.colors = PackedColorArray([Color(0, 0, 0, 0.05), Color(1, 1, 1, 0.045)])
	noise_tex.color_ramp = ramp
	grain.texture = noise_tex
	grain.set_anchors_preset(Control.PRESET_FULL_RECT)
	grain.stretch_mode = TextureRect.STRETCH_TILE
	grain.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_felt.add_child(grain)

	# 内晕影：透明中心 → 边缘压黑，代替 inset shadow
	var vignette := TextureRect.new()
	var vignette_tex := GradientTexture2D.new()
	var vg := Gradient.new()
	vg.offsets = PackedFloat32Array([0.0, 0.66, 1.0])
	vg.colors = PackedColorArray([Color(0, 0, 0, 0), Color(0, 0, 0, 0), Color(0, 0, 0, 0.42)])
	vignette_tex.gradient = vg
	vignette_tex.fill = GradientTexture2D.FILL_RADIAL
	vignette_tex.fill_from = Vector2(0.5, 0.5)
	vignette_tex.fill_to = Vector2(0.5, 1.06)
	vignette_tex.width = 512
	vignette_tex.height = 512
	vignette.texture = vignette_tex
	vignette.set_anchors_preset(Control.PRESET_FULL_RECT)
	vignette.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	vignette.stretch_mode = TextureRect.STRETCH_SCALE
	vignette.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_felt.add_child(vignette)

	_hairline = _full_rect_panel(self, Palette.FELT_RIM_W + Palette.FELT_HAIRLINE_INSET)

	resized.connect(_refresh)
	_refresh()


func _full_rect_panel(parent: Control, inset: float) -> Panel:
	var panel := Panel.new()
	panel.set_anchors_preset(Control.PRESET_FULL_RECT)
	panel.offset_left = inset
	panel.offset_top = inset
	panel.offset_right = -inset
	panel.offset_bottom = -inset
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(panel)
	return panel


## 圆角随实际尺寸走：mockup 的角半径约为短边的 44%（170px/220px on 382×714）
func _corner_radius() -> float:
	return minf(size.x, size.y) * 0.44


func _refresh() -> void:
	if _rim == null:
		return
	var radius := _corner_radius()

	# 围栏：软阴影渐变盒（双环渐隐），替代 StyleBoxFlat 的硬黑扩边
	var rim_box := GradientStyleBox.make(rim_color, rim_color, 180.0, radius) \
		.with_shadow(Color(0, 0, 0, 0.5), 46.0, Vector2(0, 18))
	_rim.add_theme_stylebox_override("panel", rim_box)

	var felt_box := StyleBoxFlat.new()
	felt_box.bg_color = Color.WHITE  # 只当渐变的裁剪蒙版；实际颜色来自子节点
	felt_box.set_corner_radius_all(int(maxf(radius - Palette.FELT_RIM_W, 0.0)))
	felt_box.corner_detail = 24  # 数百像素的半径下默认 8 段会有折线感
	felt_box.anti_aliasing = true
	_felt.add_theme_stylebox_override("panel", felt_box)

	var g := _gradient_tex.gradient
	g.offsets = PackedFloat32Array([0.0, Palette.FELT_GRADIENT_MID_STOP, 1.0])
	g.colors = PackedColorArray([felt_color, felt_color.darkened(0.35), felt_color.darkened(0.6)])

	var line_box := StyleBoxFlat.new()
	line_box.bg_color = Color(0, 0, 0, 0)
	line_box.border_color = Color(Palette.GOLD, 0.16)
	line_box.set_border_width_all(Palette.HAIRLINE_W)
	line_box.set_corner_radius_all(
		int(maxf(radius - Palette.FELT_RIM_W - Palette.FELT_HAIRLINE_INSET, 0.0)))
	line_box.corner_detail = 24
	line_box.anti_aliasing = true
	_hairline.add_theme_stylebox_override("panel", line_box)
