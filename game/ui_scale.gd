class_name UIScale
extends RefCounted
## 字号阶梯：1:1 对齐 Claude Design mockup 的版式（Handoff Spec §2）。
##
## 设计稿按 390pt 画布授权，本项目画布 1080px 同比例映射（×2.769）——
## 下面每档等于「mockup 设计字号 × 2.769」，括号内标注设计字号与真机等效 pt。
## mockup 的高级感一半来自这套紧凑阶梯（9–15px 的小字层级 + 大数字对比），
## 之前按 iOS 正文 17pt 放大的那套读起来「阳春」，本轮整体收紧为设计稿原值。
## 可访问性兜底：设置页「大字号」text_scale 仍全局生效（s() 出口），
## 需要大字的玩家一键放大 15%。
##
## 用法：字号一律取这些常量，再经 s() 应用用户的「大字号」开关，
## 例如 add_theme_font_size_override("font_size", UIScale.s(UIScale.BODY))。
## PokerStyle.title_label/body_label 与 GoldButton 内部已经调用 s()，直接传常量即可。

const HERO := 122  ## 金额主视觉：结算盈亏、加注金额（44px ≈ 44pt）
const DISPLAY := 111  ## 品牌大字、启动页标题（40px ≈ 40pt，mockup h1）
const STAT := 55  ## 统计块数值（20px ≈ 20pt，Spec Stat value）
const TITLE := 47  ## 页面主标题、弹层标题（17px ≈ 17pt，Spec Screen title）
const MONEY := 42  ## 底池 / 余额金额行（15px ≈ 15pt，Spec Money inline）
const HEAD := 39  ## 行标题、按钮主文案（14px ≈ 14pt）
const BODY := 36  ## 正文（13px ≈ 13pt）
const LABEL := 33  ## 次级正文、页签、小按钮（12px ≈ 12pt）
const CAPTION := 30  ## 元信息、表头、席位筹码（11px ≈ 11pt）
const MICRO := 28  ## 席位名、导航标签、行注脚（10px ≈ 10pt）
const OVERLINE := 25  ## 大写小标签，配 PokerType.overline() 的字距（9px ≈ 9pt）

## 未特化控件（对话框正文、下拉菜单项、CheckButton…）的兜底字号。
## poker_theme.tres 里的 default_font_size 与此保持一致。
const THEME_DEFAULT := BODY


static func s(base: int) -> int:
	var loop := Engine.get_main_loop()
	if loop == null or not loop is SceneTree:
		return base
	var sm: Node = (loop as SceneTree).root.get_node_or_null("SettingsManager")
	if sm == null:
		return base
	return int(round(base * float(sm.get_value("text_scale"))))


## 「大字号」同样要作用到主题兜底字号上，否则对话框/下拉菜单会跟不上正文放大。
## 主题是全局资源，改的是内存里的实例，不落盘。
static func apply_theme_default() -> void:
	var theme := ThemeDB.get_project_theme()
	if theme != null:
		theme.default_font_size = s(THEME_DEFAULT)
