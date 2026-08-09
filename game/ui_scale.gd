class_name UIScale
extends RefCounted
## 正文字号两档缩放（7.7 可访问性底线）。
## 全部 UI 字号经 s() 计算；切换设置后在下次场景构建时生效
## （设置页切换时会重载当前场景，见 settings.gd）。


static func s(base: int) -> int:
	var loop := Engine.get_main_loop()
	if loop == null or not loop is SceneTree:
		return base
	var sm: Node = (loop as SceneTree).root.get_node_or_null("SettingsManager")
	if sm == null:
		return base
	return int(round(base * float(sm.get_value("text_scale"))))
