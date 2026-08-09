class_name SegmentedControl
extends HBoxContainer
## 分段选择器：选中青绿实底、未选中描边，一眼看出当前档位。
##
## 替代设置页的原生 OptionButton —— 主题里根本没有 OptionButton 条目，
## 它会掉回引擎默认外观，是全 App 最扎眼的「未加工」控件；
## 而且手机上点开下拉再选一次，不如三四个直接可点的段位。

## 与九宫格按钮贴图等高，纵向渐变才不会被挤扁
const SEGMENT_HEIGHT := 112.0

var _buttons: Array[GoldButton] = []
var _on_select: Callable


static func make(
	labels: Array, selected: int, on_select: Callable
) -> SegmentedControl:
	var seg := SegmentedControl.new()
	seg._on_select = on_select
	seg.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	seg.add_theme_constant_override("separation", 12)
	for i in labels.size():
		var btn := GoldButton.make(String(labels[i]), "ghost", UIScale.LABEL)
		btn.clip_text = true
		btn.custom_minimum_size = Vector2(0, SEGMENT_HEIGHT)
		btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		btn.pressed.connect(seg._on_pressed.bind(i))
		seg.add_child(btn)
		seg._buttons.append(btn)
	seg.select(selected)
	return seg


## 静默改选中态（不触发回调），外部数据变化时用。
func select(index: int) -> void:
	for i in _buttons.size():
		_buttons[i].variant = "teal" if i == index else "ghost"


func _on_pressed(index: int) -> void:
	AudioManager.play_sfx("button")
	select(index)
	_on_select.call(index)
