class_name GoldButton
extends Button
## 统一按钮：gold 主行动 / green 次行动 / ghost 描边 / danger 危险 / teal 激活 / plain 扁平。

@export_enum("gold", "green", "ghost", "danger", "teal", "plain") var variant: String = "green":
	set(value):
		variant = value
		_apply()

@export var font_size: int = UIScale.LABEL:
	set(value):
		font_size = value
		_apply()


func _ready() -> void:
	_apply()


## 便捷构造：GoldButton.make(tr("lobby_play"), "gold", UIScale.HEAD)
static func make(
	text_value: String, variant_name: String = "green", size: int = UIScale.LABEL
) -> GoldButton:
	var btn := GoldButton.new()
	btn.text = text_value
	btn.variant = variant_name
	btn.font_size = size
	return btn


func _apply() -> void:
	PokerStyle.apply_button(self, variant)
	# 按钮文字比正文重一档，深色底上才立得住
	add_theme_font_override("font", PokerType.strong())
	add_theme_font_size_override("font_size", UIScale.s(font_size))
