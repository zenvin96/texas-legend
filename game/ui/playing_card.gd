class_name PlayingCard
extends Control
## 扑克牌控件：近白牌面 + 纯色牌背（主题色来自商店装备），全程序绘制（Spec §1 card_*）。
## 支持牌背、四色牌（7.7 色弱友好）、空位占位、获胜高亮。
## 牌面数据仍走 Card.from_code()，不参与任何牌局逻辑。

const SUIT_SYMBOLS := ["♠", "♥", "♦", "♣"]
## 标准双色 / 四色（黑桃黑、红心红、方块蓝、梅花绿）
const COLORS_TWO := [Palette.CARD_BLACK, Palette.CARD_RED, Palette.CARD_RED, Palette.CARD_BLACK]
const COLORS_FOUR := [Palette.CARD_BLACK, Palette.CARD_RED, Color(0.15, 0.35, 0.8), Color(0.1, 0.55, 0.25)]

const FACE_BG := Palette.CARD_FACE
const FACE_BG_HIGHLIGHT := Color("#FFF3D1")

var card_code: String = ""  # "" = 空位；"back" = 牌背；"As" 等 = 牌面
var highlighted := false
## 静态展示（历史列表的小牌面）：不订阅四色牌设置。
## 一屏可以有上百张，逐张往 SettingsManager 上挂信号既费也没必要——
## 改设置会重建场景，下次进列表颜色自然是新的。
var static_display := false

var _frame: Panel
var _back_inlay: Panel
var _face_grad: TextureRect
var _label: Label
var _suit_label: Label
var _corner_label: Label


func _ready() -> void:
	if custom_minimum_size == Vector2.ZERO:
		custom_minimum_size = Vector2(96, 134)

	_frame = Panel.new()
	_frame.set_anchors_preset(Control.PRESET_FULL_RECT)
	_frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_frame.clip_children = CanvasItem.CLIP_CHILDREN_AND_DRAW
	add_child(_frame)

	# 牌背内衬：一圈内缩的发丝框，让牌背在一眼之间就不会被读成牌面（Spec §10）
	_back_inlay = Panel.new()
	_back_inlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	_back_inlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_back_inlay.visible = false
	_frame.add_child(_back_inlay)

	# 牌面渐变（mockup：170deg #FDFDFB→#E6E7E2），借 _frame 的裁剪蒙版切圆角
	_face_grad = TextureRect.new()
	var grad_tex := GradientTexture2D.new()
	var g := Gradient.new()
	g.offsets = PackedFloat32Array([0.0, 1.0])
	g.colors = PackedColorArray([Palette.CARD_FACE, Palette.CARD_FACE_EDGE])
	grad_tex.gradient = g
	grad_tex.fill_from = Vector2(0.42, 0.0)
	grad_tex.fill_to = Vector2(0.58, 1.0)
	grad_tex.width = 64
	grad_tex.height = 64
	_face_grad.texture = grad_tex
	_face_grad.set_anchors_preset(Control.PRESET_FULL_RECT)
	_face_grad.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_face_grad.stretch_mode = TextureRect.STRETCH_SCALE
	_face_grad.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_face_grad.visible = false
	_frame.add_child(_face_grad)

	_label = Label.new()
	_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_frame.add_child(_label)

	_suit_label = Label.new()
	_suit_label.set_anchors_preset(Control.PRESET_FULL_RECT)
	_suit_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_suit_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_suit_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_frame.add_child(_suit_label)

	_corner_label = Label.new()
	_corner_label.set_anchors_preset(Control.PRESET_FULL_RECT)
	_corner_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_corner_label.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
	_corner_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_frame.add_child(_corner_label)

	resized.connect(_apply_metrics)
	_apply_metrics()
	_refresh()
	if not static_display:
		SettingsManager.setting_changed.connect(_on_setting_changed)


func set_card(code: String) -> void:
	card_code = code
	if is_inside_tree():
		_refresh()


func set_highlight(on: bool) -> void:
	highlighted = on
	_refresh()


func _on_setting_changed(key: String, _value) -> void:
	if key == "four_color_deck":
		_refresh()


## 字号与内边距随牌面尺寸缩放，公共牌/英雄底牌共用一套控件。
func _apply_metrics() -> void:
	if _label == null:
		return
	var h := maxf(size.y, custom_minimum_size.y)
	var w := maxf(size.x, custom_minimum_size.x)
	var pad := maxf(h * 0.045, 4.0)
	# 公共牌只有 210 高，牌点按 0.23 折算到手机上只剩 ≈16pt；提到 0.27 后 ≈19pt
	_label.add_theme_font_size_override("font_size", int(h * 0.27))
	_label.position = Vector2(pad + 2, pad - h * 0.02)
	_suit_label.add_theme_font_size_override("font_size", int(h * 0.40))
	_suit_label.offset_top = h * 0.08
	_corner_label.add_theme_font_size_override("font_size", int(h * 0.20))
	_corner_label.offset_right = -(pad + 2)
	_corner_label.offset_bottom = -pad
	if _frame != null:
		_frame.custom_minimum_size = Vector2(w, h)


func _refresh() -> void:
	if _frame == null:
		return
	if card_code == "":
		_frame.add_theme_stylebox_override("panel", _empty_box())
		_back_inlay.visible = false
		_face_grad.visible = false
		_label.text = ""
		_suit_label.text = ""
		_corner_label.text = ""
		return
	if card_code == "back":
		_apply_back()
		return
	_apply_face()


func _apply_back() -> void:
	var item := GameData.shop_item(String(PlayerData.equipped.get("card_back", "back_classic")))
	var tint := Color("#2255aa")
	if item.has("color"):
		tint = Color(String(item["color"]))
	_frame.add_theme_stylebox_override("panel", _back_box(tint))
	_face_grad.visible = false
	_back_inlay.visible = true
	var pad := maxf(size.y * 0.06, 6.0)
	_back_inlay.offset_left = pad
	_back_inlay.offset_top = pad
	_back_inlay.offset_right = -pad
	_back_inlay.offset_bottom = -pad
	var inlay := StyleBoxFlat.new()
	inlay.bg_color = Color(0, 0, 0, 0)
	inlay.border_color = Color(1, 1, 1, 0.16)
	inlay.set_border_width_all(2)
	inlay.set_corner_radius_all(maxi(_radius() - int(pad * 0.6), 4))
	inlay.anti_aliasing = true
	_back_inlay.add_theme_stylebox_override("panel", inlay)
	_label.text = ""
	# 中央压一枚低透明度花色作牌背纹样
	_suit_label.text = "♠"
	_suit_label.add_theme_color_override("font_color", Color(tint.lightened(0.55), 0.4))
	_corner_label.text = ""


func _apply_face() -> void:
	var card := Card.from_code(card_code)
	var palette := COLORS_FOUR if bool(SettingsManager.get_value("four_color_deck")) else COLORS_TWO
	var color: Color = palette[card.suit]
	_back_inlay.visible = false
	# 高亮时换成金染的纯色底，渐变只给常态牌面
	_face_grad.visible = not highlighted
	_frame.add_theme_stylebox_override("panel", _face_box())
	var rank_text: String = Card.RANK_CODES[card.rank]
	_label.text = rank_text
	_label.add_theme_color_override("font_color", color)
	_suit_label.text = SUIT_SYMBOLS[card.suit]
	_suit_label.add_theme_color_override("font_color", color)
	_corner_label.text = rank_text
	_corner_label.add_theme_color_override("font_color", Color(color, 0.55))


## —— 样式 ——


func _radius() -> int:
	return int(clampf(maxf(size.y, custom_minimum_size.y) * 0.09, 8.0, 26.0))


## 空位：虚位感的白 3% 底 + 白 14% 细框（mockup 未发牌占位）
func _empty_box() -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(1, 1, 1, 0.03)
	sb.border_color = Color(1, 1, 1, 0.14)
	sb.set_border_width_all(2)
	sb.set_corner_radius_all(_radius())
	sb.anti_aliasing = true
	return sb


func _back_box(tint: Color) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = tint.darkened(0.35)
	sb.border_color = PokerStyle.GOLD_BRIGHT if highlighted else Color(1, 1, 1, 0.12)
	sb.set_border_width_all(3)
	sb.set_corner_radius_all(_radius())
	sb.shadow_color = Color(0, 0, 0, 0.45)
	sb.shadow_size = 6
	sb.shadow_offset = Vector2(0, 3)
	sb.anti_aliasing = true
	return sb


## 牌面：无描边、软阴影（mockup 牌面语言）；高亮转金框 + 金晕
func _face_box() -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = FACE_BG_HIGHLIGHT if highlighted else FACE_BG
	sb.border_color = PokerStyle.GOLD_BRIGHT if highlighted else Color(0, 0, 0, 0)
	sb.set_border_width_all(4 if highlighted else 0)
	sb.set_corner_radius_all(_radius())
	sb.shadow_color = Color(PokerStyle.GOLD, 0.55) if highlighted else Color(0, 0, 0, 0.45)
	sb.shadow_size = 12 if highlighted else 6
	sb.shadow_offset = Vector2(0, 0) if highlighted else Vector2(0, 3)
	sb.anti_aliasing = true
	return sb
