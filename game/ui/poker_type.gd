class_name PokerType
extends RefCounted
## 字形层级：字号在 UIScale，字重与字距在这里。
##
## 两个必须记住的坑：
## 1. assets/fonts/NotoSansSC.ttf 是可变字体（wght 100–900），而它的默认实例是 Thin(100)。
##    不显式指定字重，整个 UI 就一直在用发丝笔画——深色底上又轻又糊，
##    这是「字号其实不算小、看起来却又小又没精神」的主因。
## 2. Godot 的 FontVariation.variation_opentype 只认 **整数 tag**；
##    写成 {"wght": 700} 不会报错，但会被静默忽略。必须走 name_to_tag()。

const BASE := preload("res://assets/fonts/NotoSansSC.ttf")

const BOOK := 500  ## 正文
const MEDIUM := 600  ## 按钮、区块小标题
const BOLD := 700  ## 页面标题、金额
const BLACK := 900  ## 品牌大字

static var _cache: Dictionary = {}


static func weight(w: int, tracking: int = 0) -> FontVariation:
	var key := w * 100 + tracking
	if _cache.has(key):
		return _cache[key]
	var fv := FontVariation.new()
	fv.base_font = BASE
	fv.variation_opentype = {TextServerManager.get_primary_interface().name_to_tag("wght"): w}
	fv.spacing_glyph = tracking
	_cache[key] = fv
	return fv


## 品牌大字（启动页、大厅顶部）：最重 + 明显字距，撑住「皇家牌局」的调性
static func display() -> FontVariation:
	return weight(BLACK, 6)


## 页面 / 弹层标题
static func title() -> FontVariation:
	return weight(BOLD, 3)


## 金额、筹码、盈亏——钱要压得住，统一比正文重两档
static func numeric() -> FontVariation:
	return weight(BOLD, 1)


## 按钮与区块小标题
static func strong() -> FontVariation:
	return weight(MEDIUM)


static func body() -> FontVariation:
	return weight(BOOK)


## 给任意控件套一档字形（省得每处都写 add_theme_font_override）
static func apply(control: Control, font: FontVariation) -> void:
	control.add_theme_font_override("font", font)
