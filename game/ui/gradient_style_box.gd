class_name GradientStyleBox
extends StyleBox
## 线性渐变圆角矩形 StyleBox（v2）：mockup 里 CTA 金渐变、头像渐变、特性卡渐变的载体，
## 也是软阴影卡面的通用底。全部解析式绘制，无贴图依赖：
## · 渐变：顶点色 + 三角插值（线性渐变是位置的线性函数，插值精确还原）；
##   渐变投影按未裁圆角的外接矩形计算，与 CSS linear-gradient 同口径。
## · 抗锯齿：轮廓外侧加 1.2px 渐隐环带（canvas_item_add_polygon 本身无 AA 参数）。
## · 边框：内贴（CSS border 口径）的 AA polyline。
## · 软阴影：两层渐隐环带 + 实心核，二段折线逼近高斯衰减——比 StyleBoxFlat
##   的单段线性扩边柔和得多。
## 角分段按物理半径自适应（8–32 段/角）。

var color_from := Color.WHITE
var color_to := Color.BLACK
## CSS linear-gradient 角度约定：0deg 指向上方，顺时针增加（160deg ≈ 向下略偏左）
var angle_deg := 160.0
var corner_radius := 44.0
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


func with_shadow(color: Color, size: float, offset: Vector2 = Vector2(0, 6)) -> GradientStyleBox:
	shadow_color = color
	shadow_size = size
	shadow_offset = offset
	return self


func _draw(to_canvas_item: RID, rect: Rect2) -> void:
	var radius := minf(corner_radius, minf(rect.size.x, rect.size.y) / 2.0)
	var segments := clampi(int(radius * 0.35), 8, 32)
	var outline := _rounded_points(rect, radius, segments)
	if outline.size() < 3:
		return

	if shadow_size > 0.0 and shadow_color.a > 0.0:
		_draw_shadow(to_canvas_item, rect, radius, segments)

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

	# AA 裙边只在无描边时画：有描边时 polyline 自带的羽化已覆盖边缘，
	# 再加外扩渐隐会叠成 2–3px 光晕（毛边）。
	var has_border := border_width > 0.0 and border_color.a > 0.0
	if not has_border:
		var aa_outer := _rounded_points(rect.grow(AA_WIDTH), radius + AA_WIDTH, segments)
		var aa_inner_colors := colors
		var aa_outer_colors := PackedColorArray()
		for p in aa_outer:
			var c := _sample(dir, lo, span, p)
			aa_outer_colors.append(Color(c, 0.0))
		_add_ring(to_canvas_item, aa_outer, outline, aa_outer_colors, aa_inner_colors)

	if border_width > 0.0 and border_color.a > 0.0:
		# 内贴边框：路径缩进半个线宽，polyline 居中描出来正好占据边框带
		var inset := border_width / 2.0
		var border_rect := rect.grow(-inset)
		var border_path := _rounded_points(border_rect, maxf(radius - inset, 0.0), segments)
		border_path.append(border_path[0])
		RenderingServer.canvas_item_add_polyline(
			to_canvas_item, border_path, PackedColorArray([border_color]),
			border_width, true)


func _sample(dir: Vector2, lo: float, span: float, p: Vector2) -> Color:
	return color_from.lerp(color_to, clampf((p.dot(dir) - lo) / span, 0.0, 1.0))


func _draw_shadow(to_canvas_item: RID, rect: Rect2, radius: float, segments: int) -> void:
	var base := Rect2(rect.position + shadow_offset, rect.size)
	var core := _rounded_points(base, radius, segments)
	var mid_grow := shadow_size * 0.45
	var mid := _rounded_points(base.grow(mid_grow), radius + mid_grow, segments)
	var outer := _rounded_points(base.grow(shadow_size), radius + shadow_size, segments)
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


static func _rounded_points(rect: Rect2, radius: float, segments: int) -> PackedVector2Array:
	var r := minf(radius, minf(rect.size.x, rect.size.y) / 2.0)
	var points := PackedVector2Array()
	var centers := [
		Vector2(rect.position.x + r, rect.position.y + r),
		Vector2(rect.end.x - r, rect.position.y + r),
		Vector2(rect.end.x - r, rect.end.y - r),
		Vector2(rect.position.x + r, rect.end.y - r),
	]
	var start_angles := [PI, PI * 1.5, 0.0, PI * 0.5]
	for i in 4:
		var center: Vector2 = centers[i]
		var start: float = start_angles[i]
		for seg in segments + 1:
			var a: float = start + (PI / 2.0) * float(seg) / float(segments)
			points.append(center + Vector2(cos(a), sin(a)) * r)
	return points
