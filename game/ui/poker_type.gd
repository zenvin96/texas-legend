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

## 双字体链（Spec §2）：拉丁字母与数字走 Sora（设计稿本体字体，OFL 可内置），
## 中文经 fallbacks 落到 NotoSansSC。mockup 的版式气质有一半来自 Sora 的
## 几何字面——只用 Noto 调字重是复刻不出来的。
const SORA := preload("res://assets/fonts/Sora.ttf")
const BASE := preload("res://assets/fonts/NotoSansSC.ttf")

## 对齐 mockup 的 Sora 400/500/600/700：
## 之前 700/900 的粗字重把小字号糊成一坨，是「不像设计稿」的主因之一。
const BOOK := 470  ## 正文（≈Sora 400+）
const MEDIUM := 560  ## 按钮、行标题、overline（≈Sora 500/600）
const BOLD := 620  ## 页面标题、金额（≈Sora 600）
const BLACK := 700  ## 品牌大字（mockup 最重就到 700）

static var _cache: Dictionary = {}


static func weight(w: int, tracking: int = 0, tabular: bool = false) -> FontVariation:
	var key := w * 1000 + tracking * 10 + (1 if tabular else 0)
	if _cache.has(key):
		return _cache[key]
	var ts := TextServerManager.get_primary_interface()
	var wght_tag := ts.name_to_tag("wght")
	var cjk := FontVariation.new()
	cjk.base_font = BASE
	cjk.variation_opentype = {wght_tag: w}
	var fv := FontVariation.new()
	fv.base_font = SORA
	fv.variation_opentype = {wght_tag: w}
	fv.fallbacks = [cjk]
	if tabular:
		# 等宽数字（Spec §2 tnum）：底池攀升时数字不抖动
		fv.opentype_features = {ts.name_to_tag("tnum"): 1}
	fv.spacing_glyph = tracking
	_cache[key] = fv
	return fv


## 品牌大字（启动页、大厅顶部）：mockup h1 是 600 + 收紧字距，不再放大字距
static func display() -> FontVariation:
	return weight(BLACK, 0)


## 页面 / 弹层标题
static func title() -> FontVariation:
	return weight(BOLD, 0)


## 金额、筹码、盈亏——钱要压得住，统一比正文重两档；tnum 等宽数字防抖（Spec §2）
static func numeric() -> FontVariation:
	return weight(BOLD, 0, true)


## 大写小标签（mockup 的 overline：9–11px + .1em 字距 + 弱色）
static func overline() -> FontVariation:
	return weight(MEDIUM, 3)


## 按钮与区块小标题
static func strong() -> FontVariation:
	return weight(MEDIUM)


static func body() -> FontVariation:
	return weight(BOOK)


## 给任意控件套一档字形（省得每处都写 add_theme_font_override）
static func apply(control: Control, font: FontVariation) -> void:
	control.add_theme_font_override("font", font)
