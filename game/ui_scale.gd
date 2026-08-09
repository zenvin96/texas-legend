class_name UIScale
extends RefCounted
## 全局字号级差 + 正文两档缩放（7.7 可访问性底线）。
##
## 为什么级差是这些数字：
## 项目按 1080×2340 设计坐标绘制，stretch=canvas_items 会把这一整幅映射到手机屏宽，
## 所以「设计 px」并不是「设备 pt」——在 393pt 宽的机型上 1 设计 px ≈ 1/2.75 pt
## （375pt 的 SE 更小，≈1/2.88）。按 iOS 正文 17pt 对齐，正文取 46 设计 px；
## 任何低于 32 的字号在真机上都进入「看不清」区间。
## 下面每档都标了在 393pt 机型上的等效 pt。
##
## 注意：字号只是可读性的一半，另一半是字重——见 PokerType。
##
## 用法：字号一律取这些常量，再经 s() 应用用户的「大字号」开关，
## 例如 add_theme_font_size_override("font_size", UIScale.s(UIScale.BODY))。
## PokerStyle.title_label/body_label 与 GoldButton 内部已经调用 s()，直接传常量即可。

const DISPLAY := 116  ## 启动页品牌大字（≈42pt）
const HERO := 92  ## 结算/加注金额等主视觉数字（≈33pt）
const TITLE := 66  ## 页面主标题、弹层标题（≈24pt）
const HEAD := 54  ## 区块标题、主行动按钮、列表主信息（≈20pt）
const BODY := 46  ## 正文主号（≈17pt，对齐 iOS 正文）
const LABEL := 42  ## 次要正文、次级按钮、表单控件（≈15pt）
const CAPTION := 36  ## 辅助说明、表头、角标（≈13pt）
const MICRO := 32  ## 底部导航文字等极限位置，字号下限（≈12pt）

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
