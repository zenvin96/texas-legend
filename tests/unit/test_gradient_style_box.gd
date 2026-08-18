extends GutTest
## GradientStyleBox 环带几何回归：
## 药丸/正圆（饱和半径）下，边框内圈与外轮廓必须同心，否则边框带
## 粗细随角度漂移（底池药丸/hero pill/头像环曾全部命中）。
## 同时锁住 glass() 的隐式内容边距（= 边框宽，StyleBoxFlat 语义）。

const SEG := 16


func _band_widths(sb: GradientStyleBox, rect: Rect2, bw: float) -> Array:
	## 同角度取外轮廓点与内圈点，返回逐角度的带宽数组。
	## 同心时全部 = bw；圆心错位 d 时在 bw±d 间漂移。
	var pts_out := sb._rounded_points(rect, SEG, 0.0)
	var pts_in := sb._rounded_points(rect.grow(-bw), SEG, -bw)
	var widths: Array = []
	var step := SEG + 1
	for i in 4 * step:
		widths.append((pts_out[i] - pts_in[i]).length())
	return widths


func _assert_concentric(sb: GradientStyleBox, rect: Rect2, bw: float) -> void:
	var w := _band_widths(sb, rect, bw)
	var lo: float = w.min()
	var hi: float = w.max()
	assert_almost_eq(hi - lo, 0.0, 0.01,
		"边框带粗细随角度漂移：min=%.3f max=%.3f（应恒为 %.1f）" % [lo, hi, bw])
	assert_almost_eq((lo + hi) / 2.0, bw, 0.01, "边框带平均宽度应为 %.1f" % bw)


func test_rect_unsaturated_border_concentric() -> void:
	# 普通卡片：半径未饱和，本就同心
	var sb := GradientStyleBox.make(Color.WHITE, Color.WHITE, 180.0, 42.0, Color.RED, 3.0)
	_assert_concentric(sb, Rect2(0, 0, 980, 300), 3.0)


func test_pill_saturated_border_concentric() -> void:
	# 底池药丸口径：radius=999 饱和到半短边
	var sb := GradientStyleBox.make(Color.WHITE, Color.WHITE, 180.0, 999.0, Color.RED, 3.0)
	_assert_concentric(sb, Rect2(0, 0, 380, 88), 3.0)


func test_circle_extreme_saturation_concentric() -> void:
	# 头像环口径：radius=1e6 → 正圆
	var sb := GradientStyleBox.make(Color.WHITE, Color.WHITE, 180.0, 1.0e6, Color.RED, 3.0)
	_assert_concentric(sb, Rect2(0, 0, 120, 120), 3.0)


func test_half_height_radius_pill_concentric() -> void:
	# hero pill 口径：radius = 高的一半，恰好饱和
	var sb := GradientStyleBox.make(Color.WHITE, Color.WHITE, 180.0, 66.0, Color.RED, 3.0)
	_assert_concentric(sb, Rect2(0, 0, 420, 132), 3.0)


func test_glass_keeps_flat_stylebox_content_margin() -> void:
	# StyleBoxFlat 的隐式内容边距 = 边框宽；glass() 必须保持同语义
	var sb: StyleBox = PokerStyle.glass()
	assert_eq(sb.content_margin_left, PokerStyle.BORDER)
	assert_eq(sb.content_margin_right, PokerStyle.BORDER)
	assert_eq(sb.content_margin_top, PokerStyle.BORDER)
	assert_eq(sb.content_margin_bottom, PokerStyle.BORDER)
