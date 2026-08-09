extends CanvasLayer
## 全局 toast（瞬时提示）。
##
## 做成 autoload 而不是组件的三个理由：
##   1. 此前 lobby / shop / settings / table_scene 各有一份实现，改一次样式要改四处；
##   2. PlayerData 的 level_up / achievement_unlocked 信号任何页面都可能正在显示，
##      而 settings / profile 之前是把这些提示静默吞掉的；
##   3. 它跨 change_scene_to_file 存活，路由切换前抛的提示不会闪没。
##
## 与牌桌的 show_banner() 不同：banner 是常驻的牌型播报（有配套 clear_banner），
## 这里只负责会自己消失的短提示。

## 默认落点与改造前 lobby/shop 的 toast 完全一致（2340 - 196 - 26 - 96），迁移后不位移
const DEFAULT_Y := 2022.0
const WIDTH := 1080.0

var _label: Label
var _tween: Tween


func _ready() -> void:
	layer = 100


## variant：info 青绿（成功/奖励）/ warn 珊瑚（失败/拦截）/ plain 象牙白正文号
func show_text(text: String, variant: String = "info", duration: float = 2.2) -> void:
	show_at(text, DEFAULT_Y, variant, duration)


func show_at(
	text: String, y: float, variant: String = "info", duration: float = 2.0
) -> void:
	_ensure_label()
	_label.position = Vector2(0, y)
	_apply_variant(variant)
	_label.text = text
	_label.modulate.a = 1.0
	_label.visible = true

	# 每次调用重开计时：此前那版用「文本没被改过」判断是否清空，
	# 连着来三条时第二条的定时器会把第三条清掉
	if _tween != null and _tween.is_valid():
		_tween.kill()
	_tween = create_tween()
	_tween.tween_interval(duration)
	_tween.tween_property(_label, "modulate:a", 0.0, 0.35)
	_tween.tween_callback(func() -> void: _label.visible = false)


func clear() -> void:
	if _tween != null and _tween.is_valid():
		_tween.kill()
	if _label != null:
		_label.visible = false


## 懒建：Label 的字号要经 UIScale.s() 读 SettingsManager，
## 在 _ready() 里建会引入 autoload 的启动顺序依赖。
func _ensure_label() -> void:
	if _label != null:
		return
	_label = PokerStyle.title_label("", UIScale.HEAD, PokerStyle.TEAL)
	_label.size = Vector2(WIDTH, 82)
	_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_label)


func _apply_variant(variant: String) -> void:
	var color := PokerStyle.TEAL
	var size := UIScale.HEAD
	match variant:
		"warn":
			color = PokerStyle.CORAL
		"plain":
			color = PokerStyle.IVORY
			size = UIScale.BODY
	_label.add_theme_color_override("font_color", color)
	_label.add_theme_font_size_override("font_size", UIScale.s(size))
