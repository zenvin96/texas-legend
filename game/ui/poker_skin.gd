class_name PokerSkin
extends RefCounted
## 基元皮肤层：图标 = 字形/emoji，筹码与头像环 = 程序绘制。
## 设计稿（Claude Design mockup）本身就用文字字形当图标占位（Spec §10），
## 这里按同一策略落地，不依赖任何图片资产；将来引入成品图标集时只需替换本层。

## 图标名 → 字形。保持与旧贴图同名，调用方不用动。
const ICON_GLYPHS := {
	"back": "‹",
	"close": "✕",
	"menu": "☰",
	"home": "♠",
	"tables": "♦",
	"shop": "▦",
	"profile": "◎",
	"trophy": "♛",
	"history": "≣",
	"settings": "⚙",
	"cards": "♣",
	"chip": "●",
	"lock": "🔒",
	"check": "✓",
	"plus": "＋",
	"minus": "−",
	"sound_on": "🔊",
	"sound_off": "🔇",
	"music": "♪",
	"gift": "🎁",
	"info": "ⓘ",
	"warning": "⚠",
	"refresh": "↻",
	"play": "▶",
	"pause": "‖",
	"heart": "♥",
	"diamond": "♦",
	"club": "♣",
	"spade": "♠",
}


## 字形图标：默认哑光灰，active 转金（mockup 导航活跃态）；「✓」的活跃态用薄荷绿。
static func icon_rect(name: String, box: float, active: bool = false) -> Control:
	var label := Label.new()
	label.text = String(ICON_GLYPHS.get(name, "◆"))
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.custom_minimum_size = Vector2(box, box)
	label.add_theme_font_size_override("font_size", int(box * 0.74))
	var color := Palette.TEXT_MUTE
	if active:
		color = Palette.MINT if name == "check" else Palette.GOLD
	label.add_theme_color_override("font_color", color)
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return label


## 纹饰分发（旧贴图名保持不变）：筹码 → 程序绘制圆盘；头像环 → 发丝细环；
## 其余（如标题分隔）返回透明占位，由 PokerStyle.ornament 的绘制分支兜底。
static func ornament_rect(name: String, box_size: Vector2) -> Control:
	if name.begins_with("poker_chip"):
		return chip_rect(box_size)
	if name.begins_with("avatar_ring"):
		return ring_rect(box_size)
	var spacer := Control.new()
	spacer.custom_minimum_size = box_size
	spacer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return spacer


## 金色筹码圆盘：深金描边 + 虚线沿（Spec §10「dashed rim edge」）。
static func chip_rect(box_size: Vector2, color: Color = Palette.GOLD) -> Control:
	var chip := ChipDot.new()
	chip.color = color
	chip.custom_minimum_size = box_size
	chip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return chip


## 装饰细环：透明底 + 白色发丝圆框（代替旧的雕花头像环贴图）。
static func ring_rect(box_size: Vector2) -> Control:
	var ring := Panel.new()
	ring.custom_minimum_size = box_size
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0, 0, 0, 0)
	sb.border_color = Palette.hairline(0.22)
	sb.set_border_width_all(Palette.HAIRLINE_W)
	sb.set_corner_radius_all(int(minf(box_size.x, box_size.y) / 2.0))
	sb.anti_aliasing = true
	ring.add_theme_stylebox_override("panel", sb)
	ring.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return ring


class ChipDot:
	extends Control

	var color := Palette.GOLD

	func _ready() -> void:
		resized.connect(queue_redraw)

	func _draw() -> void:
		var side := minf(size.x, size.y)
		if side <= 0.0:
			side = minf(custom_minimum_size.x, custom_minimum_size.y)
		var radius := side / 2.0
		var center := size / 2.0
		draw_circle(center, radius, Palette.GOLD_LO)
		draw_circle(center, radius * 0.84, color)
		# 8 段虚线沿
		var tick_w := maxf(radius * 0.16, 2.0)
		for i in 8:
			var start := TAU * float(i) / 8.0
			draw_arc(center, radius * 0.92, start, start + TAU / 20.0, 6,
				Color(1, 1, 1, 0.5), tick_w, true)
