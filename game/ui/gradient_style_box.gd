class_name GradientStyleBox
extends StyleBox
## 线性渐变圆角矩形 StyleBox（v2）：mockup 里 CTA 金渐变、头像渐变、特性卡渐变的载体，
## 也是软阴影卡面的通用底。全部解析式绘制，无贴图依赖：
## · 渐变：顶点色 + 三角插值（线性渐变是位置的线性函数，插值精确还原）；
##   渐变投影按未裁圆角的外接矩形计算，与 CSS linear-gradient 同口径。
## · 抗锯齿：轮廓外侧加 1.2px 渐隐环带（canvas_item_add_polygon 本身无 AA 参数；
##   无论有无描边都画，有描边时从描边色渐隐，与边框连成完整羽化外沿）。
## · 边框：内贴（CSS border 口径）的环带三角化；不用 antialiased polyline，
##   半透明折线有鬼线伪影（godotengine/godot#35878）。
## · 软阴影：两层渐隐环带 + 实心核，二段折线逼近高斯衰减——比 StyleBoxFlat
##   的单段线性扩边柔和得多。
## 角分段按「弦长 ≈ 边框宽」自适应（16–320 段/角）。

var color_from := Color.WHITE
var color_to := Color.BLACK
## CSS linear-gradient 角度约定：0deg 指向上方，顺时针增加（160deg ≈ 向下略偏左）
var angle_deg := 160.0
var corner_radius := 44.0
## 四角独立圆角（tl,tr,br,bl）；负值 = 用 corner_radius。底部抽屉只圆上角用它。
var corner_radii := Vector4(-1.0, -1.0, -1.0, -1.0)
var border_color := Color(0, 0, 0, 0)
var border_width := 0.0
var shadow_color := Color(0, 0, 0, 0)
var shadow_size := 0.0
var shadow_offset := Vector2.ZERO

const AA_WIDTH := 1.2


static func make(
	from: Color, to: Color, angle: float, radius: float,
	border: Color = Color(0, 0, 0, 0), width: float = 0.0
) -> GradientStyleBox:
	var sb := GradientStyleBox.new()
	sb.color_from = from
	sb.color_to = to
	sb.angle_deg = angle
	sb.corner_radius = radius
	sb.border_color = border
	sb.border_width = width
	return sb


## 四角独立版：tl/tr/br/bl 顺序（底部抽屉只圆上角等场景）。
static func make_corners(
	from: Color, to: Color, angle: float, radii_tl_tr_br_bl: Vector4,
	border: Color = Color(0, 0, 0, 0), width: float = 0.0
) -> GradientStyleBox:
	var sb := make(from, to, angle, 0.0, border, width)
	sb.corner_radii = radii_tl_tr_br_bl
	return sb


func with_shadow(color: Color, size: float, offset: Vector2 = Vector2(0, 6)) -> GradientStyleBox:
	shadow_color = color
	shadow_size = size
	shadow_offset = offset
	return self


func _draw(to_canvas_item: RID, rect: Rect2) -> void:
	var radii := _effective_radii(rect)
	# 分段按「弦长 ≈ 边框宽」自适应：发丝边的圆弧不能比边框本身还磕磕绊绊；
	# 桌沿级别的超大半径需要上百段才不掉折线。
	var max_r: float = radii.max()
	var chord := maxf(border_width, 2.5)
	var segments := clampi(ceili(max_r * PI / (2.0 * chord)), 16, 320)
	var outline := _rounded_points(rect, segments)
	if outline.size() < 3:
		return

	if shadow_size > 0.0 and shadow_color.a > 0.0:
		_draw_shadow(to_canvas_item, rect, segments)

	# 渐变按未裁圆角的矩形四角投影（CSS 口径）
	var dir := Vector2(sin(deg_to_rad(angle_deg)), -cos(deg_to_rad(angle_deg)))
	var lo := INF
	var hi := -INF
	for corner in [rect.position, Vector2(rect.end.x, rect.position.y), rect.end,
			Vector2(rect.position.x, rect.end.y)]:
		var d := (corner as Vector2).dot(dir)
		lo = minf(lo, d)
		hi = maxf(hi, d)
	var span := maxf(hi - lo, 0.001)

	var colors := PackedColorArray()
	for p in outline:
		colors.append(_sample(dir, lo, span, p))
	RenderingServer.canvas_item_add_polygon(to_canvas_item, outline, colors)

	# 外侧 AA 裙边无论有无描边都要画：canvas_item_add_polygon 没有 AA 参数，
	# 而半透明描边（发丝级 0.18–0.35 alpha）压不住填充多边形的锯齿台阶——
	# 之前「有边框就不画裙边」的省略正是圆角处毛边的来源。
	# 有描边时裙边从描边色渐隐，与边框连成一条完整的羽化外沿。
	var has_border := border_width > 0.0 and border_color.a > 0.0
	var edge_colors := colors if not has_border else _uniform(outline.size(), border_color)
	var aa_outer := _rounded_points(rect.grow(AA_WIDTH), segments, AA_WIDTH)
	var aa_outer_colors := PackedColorArray()
	for p in aa_outer:
		var c := _sample(dir, lo, span, p)
		aa_outer_colors.append(Color(c, 0.0) if not has_border else Color(border_color, 0.0))
	_add_ring(to_canvas_item, aa_outer, outline, aa_outer_colors, edge_colors)

	if has_border:
		# 边框画成环带（外沿=轮廓，内沿=缩进 border_width），即 CSS inset 口径。
		# 不再用 antialiased polyline：半透明折线有鬼线伪影（godotengine/godot#35878），
		# 且闭合点与段间接缝在低透明度下呈周期性暗点。
		# bw 夹到半短边：极薄控件的缩进矩形不能出负尺寸。
		var bw := minf(border_width, minf(rect.size.x, rect.size.y) / 2.0)
		var inner := _rounded_points(rect.grow(-bw), segments, -bw)
		_add_ring(to_canvas_item, outline, inner,
			_uniform(outline.size(), border_color), _uniform(inner.size(), border_color))


func _sample(dir: Vector2, lo: float, span: float, p: Vector2) -> Color:
	return color_from.lerp(color_to, clampf((p.dot(dir) - lo) / span, 0.0, 1.0))


func _draw_shadow(to_canvas_item: RID, rect: Rect2, segments: int) -> void:
	var base := Rect2(rect.position + shadow_offset, rect.size)
	var core := _rounded_points(base, segments)
	var mid_grow := shadow_size * 0.45
	var mid := _rounded_points(base.grow(mid_grow), segments, mid_grow)
	var outer := _rounded_points(base.grow(shadow_size), segments, shadow_size)
	var solid := shadow_color
	var half := Color(shadow_color, shadow_color.a * 0.38)
	var none := Color(shadow_color, 0.0)
	RenderingServer.canvas_item_add_polygon(
		to_canvas_item, core, _uniform(core.size(), solid))
	_add_ring(to_canvas_item, mid, core,
		_uniform(mid.size(), half), _uniform(core.size(), solid))
	_add_ring(to_canvas_item, outer, mid,
		_uniform(outer.size(), none), _uniform(mid.size(), half))


static func _uniform(count: int, color: Color) -> PackedColorArray:
	var out := PackedColorArray()
	out.resize(count)
	out.fill(color)
	return out


## 环带（外圈 → 内圈）三角化；两圈点数必须一致（同一 segments 生成）。
static func _add_ring(
	to_canvas_item: RID,
	outer: PackedVector2Array, inner: PackedVector2Array,
	outer_colors: PackedColorArray, inner_colors: PackedColorArray
) -> void:
	var n := outer.size()
	if n != inner.size() or n < 3:
		return
	var points := PackedVector2Array()
	points.append_array(outer)
	points.append_array(inner)
	var colors := PackedColorArray()
	colors.append_array(outer_colors)
	colors.append_array(inner_colors)
	var indices := PackedInt32Array()
	for i in n:
		var j := (i + 1) % n
		indices.append_array([i, n + i, n + j, i, n + j, j])
	RenderingServer.canvas_item_add_triangle_array(to_canvas_item, indices, points, colors)


## 四角有效半径：负的 corner_radii 分量回退到 corner_radius，逐角夹到矩形半短边。
func _effective_radii(rect: Rect2) -> Array:
	var max_r := minf(rect.size.x, rect.size.y) / 2.0
	var r := corner_radius
	var arr := [r, r, r, r]
	var o := corner_radii
	if o.x >= 0.0: arr[0] = o.x
	if o.y >= 0.0: arr[1] = o.y
	if o.z >= 0.0: arr[2] = o.z
	if o.w >= 0.0: arr[3] = o.w
	for i in 4:
		arr[i] = clampf(float(arr[i]), 0.0, max_r)
	return arr


## radius_delta：矩形 grow 后圆弧半径的同步增减（同心要求），如裙边 +AA、边框内沿 -border。
## 基准半径按「grow 之前的矩形」算：若先按 grow 后的矩形夹取再加 delta，
## 饱和半径（药丸/正圆）会被多扣一个 delta，内外圈圆心错位 bw 像素，
## 边框带粗细随角度漂移（P0，底池药丸/hero pill/头像环全命中）。
func _rounded_points(rect: Rect2, segments: int, radius_delta := 0.0) -> PackedVector2Array:
	var radii: Array = _effective_radii(
		rect if radius_delta == 0.0 else rect.grow(-radius_delta))
	if radius_delta != 0.0:
		var max_r := minf(rect.size.x, rect.size.y) / 2.0
		for i in 4:
			radii[i] = clampf(float(radii[i]) + radius_delta, 0.0, max_r)
	var points := PackedVector2Array()
	var centers := [
		Vector2(rect.position.x + radii[0], rect.position.y + radii[0]),
		Vector2(rect.end.x - radii[1], rect.position.y + radii[1]),
		Vector2(rect.end.x - radii[2], rect.end.y - radii[2]),
		Vector2(rect.position.x + radii[3], rect.end.y - radii[3]),
	]
	var start_angles := [PI, PI * 1.5, 0.0, PI * 0.5]
	for i in 4:
		var center: Vector2 = centers[i]
		var start: float = start_angles[i]
		var r: float = radii[i]
		for seg in segments + 1:
			var a: float = start + (PI / 2.0) * float(seg) / float(segments)
			points.append(center + Vector2(cos(a), sin(a)) * r)
	return points
