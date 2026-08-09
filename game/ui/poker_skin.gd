class_name PokerSkin
extends RefCounted
## 贴图皮肤层：assets/generated/ui/ 里有对应贴图就用 StyleBoxTexture / TextureRect，
## 缺图则由 PokerStyle 回落到程序化的 StyleBoxFlat —— 素材可以一张一张补，不会出现半成品跑不起来。
##
## 素材几何（tools/gen_ui_assets.py 产出）：
##   面板 128×128，九宫格边距 40，中心 48×48 均匀 → 可任意拉伸。
##   按钮 320×112，九宫格边距 40，横向均匀但纵向自带渐变
##   → 横向随便拉，纵向需接近 112；控件高度低于 84 会让上下边距(40+40)挤在一起，
##     这类小控件请走 PokerStyle.apply_button_flat()。
##   圆形图标按钮 112×112，整张缩放（不做九宫格）。

const DIR := "res://assets/generated/ui/"
## 图像模型产出的写实素材（头像 / 背景 / 桌型缩略图）
const ART_DIR := "res://assets/generated/art/"

## 九宫格边距（面板与按钮同为 40，见文件名 _m40 后缀）
const PATCH_MARGIN := 40
## 按钮贴图原高 112，横向均匀、纵向自带渐变；控件高度低于这个值时
## 上下 40px 的九宫格边距会互相挤压，应改走 PokerStyle.apply_button_flat()
const BUTTON_MIN_HEIGHT := 84.0
## 金框描线画在贴图边缘往内约 12–18px；内容至少让开这么多，否则会压在金线上
const FRAME_INSET := 22.0

const PANEL_FILES := {
	"glass": "panel_glass_128_m40.png",
	"emerald": "panel_emerald_128_m40.png",
	"danger": "panel_danger_128_m40.png",
	"teal": "panel_teal_128_m40.png",
	"frame": "frame_gold_128_m40.png",
}

## 有贴图的按钮变体；ghost/plain 之外的都在这里
const BUTTON_VARIANTS := ["gold", "green", "ghost", "danger", "teal"]

static var _cache: Dictionary = {}


static func texture(file: String) -> Texture2D:
	if _cache.has(file):
		return _cache[file]
	var path: String = DIR + file
	var tex: Texture2D = null
	if ResourceLoader.exists(path):
		tex = load(path)
	_cache[file] = tex
	return tex


## —— 九宫格 ——


static func _patch(tex: Texture2D, margin: int) -> StyleBoxTexture:
	var sb := StyleBoxTexture.new()
	sb.texture = tex
	sb.texture_margin_left = margin
	sb.texture_margin_right = margin
	sb.texture_margin_top = margin
	sb.texture_margin_bottom = margin
	return sb


## 面板九宫格；缺图返回 null，调用方回落到 StyleBoxFlat。
static func panel_box(variant: String) -> StyleBoxTexture:
	var file: String = String(PANEL_FILES.get(variant, ""))
	if file == "":
		return null
	var tex := texture(file)
	if tex == null:
		return null
	return _patch(tex, PATCH_MARGIN)


## 按钮九宫格；plain（纯热区）与缺图都返回 null。
static func button_box(variant: String, state: String) -> StyleBoxTexture:
	if not variant in BUTTON_VARIANTS:
		return null
	var tex := texture("button_%s_%s_320x112_m40.png" % [variant, state])
	if tex == null:
		return null
	var sb := _patch(tex, PATCH_MARGIN)
	# 内容边距不跟随 40px 的九宫格边距，否则按钮最小高度会被撑到 110 以上
	sb.content_margin_left = 26
	sb.content_margin_right = 26
	sb.content_margin_top = 10
	sb.content_margin_bottom = 10
	return sb


## 圆形图标按钮：整张缩放，不切九宫格（切了圆就破了）。
static func icon_button_box(variant: String, state: String) -> StyleBoxTexture:
	var tex := texture("icon_button_%s_%s_112.png" % [variant, state])
	if tex == null:
		return null
	var sb := StyleBoxTexture.new()
	sb.texture = tex
	return sb


## —— 图标 / 纹饰 ——


## 线稿图标，96×96 金色（部分带 _active 青绿版）。
static func icon(name: String, active: bool = false) -> Texture2D:
	if active:
		var hot := texture("icon_%s_active_96.png" % name)
		if hot != null:
			return hot
	return texture("icon_%s_gold_96.png" % name)


static func ornament(name: String) -> Texture2D:
	return texture("ornament_%s.png" % name)


## —— 写实素材 ——


static func art(file: String) -> Texture2D:
	var key := "art/" + file
	if _cache.has(key):
		return _cache[key]
	var path: String = ART_DIR + file
	var tex: Texture2D = null
	if ResourceLoader.exists(path):
		tex = load(path)
	_cache[key] = tex
	return tex


## 玩家头像：item_id 形如 avatar_01（见 data/shop.json）；缺图返回 null，调用方回落 emoji。
static func avatar(item_id: String) -> Texture2D:
	if not item_id.begins_with("avatar_"):
		return null
	return art("%s.png" % item_id)


## 桌型缩略图：table_id 形如 rookie / beginner / …
static func table_thumb(table_id: String) -> Texture2D:
	return art("table_thumb_%s.png" % table_id)


## 直接产出一个不吃鼠标事件的图标 TextureRect，摆在按钮/容器里用。
static func icon_rect(name: String, box: float, active: bool = false) -> TextureRect:
	var rect := TextureRect.new()
	rect.texture = icon(name, active)
	rect.custom_minimum_size = Vector2(box, box)
	rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return rect


static func ornament_rect(name: String, box_size: Vector2) -> TextureRect:
	var rect := TextureRect.new()
	rect.texture = ornament(name)
	rect.custom_minimum_size = box_size
	rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return rect
