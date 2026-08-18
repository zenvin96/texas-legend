extends Node
## 设置管理（7.7）。修改即写（11.1）；语言切换即时生效（R-12.1）。

signal setting_changed(key: String, value)

const FILE := "settings.json"
const SAVE_VERSION := 1

const DEFAULTS := {
	"save_version": SAVE_VERSION,
	"bgm_volume": 0.7,
	"sfx_volume": 1.0,
	"haptics_enabled": true,
	"language": "zh_CN",
	"anim_speed": "normal",  # normal / fast / instant（R-7.4.3）
	"action_timeout": 30,  # 15/30/60，0 = 关闭（R-3.9.3）
	"left_handed": false,  # 行动按钮镜像（7.7）
	"four_color_deck": false,  # 四色牌（色弱友好）
	"keep_screen_on": true,  # R-15.5 默认开
	"text_scale": 1.0,  # 正文字号两档：1.0 / 1.15
	"ftue_seen": false,  # 7.6 首次进桌引导
	"welcome_seen": false,  # 首启欢迎页（mockup 01 onboarding）
	"show_hand_hint": true,  # R-7.5.1 实时最佳牌型提示（可关）
	"show_winner_highlight": true,  # R-7.5.2 获胜高亮播报（可关）
}

var _data: Dictionary = {}


func _ready() -> void:
	var result := SaveIO.read_json(FILE)
	_data = DEFAULTS.duplicate(true)
	if result["ok"]:
		for key in result["data"]:
			if _data.has(key):
				_data[key] = result["data"][key]
	_apply_side_effects("language", _data["language"])
	_apply_side_effects("keep_screen_on", _data["keep_screen_on"])
	_apply_side_effects("text_scale", _data["text_scale"])


func get_value(key: String):
	return _data.get(key, DEFAULTS.get(key))


func set_value(key: String, value) -> void:
	if _data.get(key) == value:
		return
	_data[key] = value
	SaveIO.write_json(FILE, _data)
	_apply_side_effects(key, value)
	setting_changed.emit(key, value)


## 动画时长缩放：normal=1，fast=0.5，instant≈0（R-7.4.3；同样压缩 AI 思考延迟 R-5.5.2）
func anim_scale() -> float:
	match String(get_value("anim_speed")):
		"fast":
			return 0.5
		"instant":
			return 0.08
	return 1.0


func _apply_side_effects(key: String, value) -> void:
	match key:
		"language":
			TranslationServer.set_locale(String(value))
		"keep_screen_on":
			DisplayServer.screen_set_keep_on(bool(value))
		"text_scale":
			# 主题兜底字号（对话框/下拉菜单）不经过 UIScale.s()，要在这里跟着放大
			UIScale.apply_theme_default()
