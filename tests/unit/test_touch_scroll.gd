extends GutTest
## iOS 大厅「按着卡片拖不动」回归锁：
## ScrollContainer 的 ScreenDrag 靠 GUI 冒泡到自己才生效，而 PanelContainer /
## Button 默认 MOUSE_FILTER_STOP 会把事件截断——手指落在卡片或整行按钮上就滚不动，
## 只有卡片之间的缝隙能拖。桌面上不现形：滚轮有 force_pass_scroll_events 特权，
## 且 1080×2340 下大厅内容没超出视口，是 iOS 安全区压掉约 200px 才出现滚动余量。


func _make_scroll() -> ScrollContainer:
	var scroll := ScrollContainer.new()
	scroll.size = Vector2(400, 200)
	var col := VBoxContainer.new()
	scroll.add_child(col)
	# 大厅的形状：卡片外壳 + 叠在整行上的透明按钮
	var card := PanelContainer.new()
	card.custom_minimum_size = Vector2(400, 150)
	col.add_child(card)
	card.add_child(Button.new())
	add_child_autofree(scroll)
	return scroll


func _stop_filtered(node: Node) -> Array[String]:
	var out: Array[String] = []
	for child in node.get_children():
		var ctl := child as Control
		if ctl != null and ctl.mouse_filter == Control.MOUSE_FILTER_STOP:
			out.append(ctl.get_class())
		out.append_array(_stop_filtered(child))
	return out


func test_content_defaults_to_stop_without_the_helper() -> void:
	# 前提确认：不调 helper 时，卡片与按钮确实是 STOP（bug 的成因）
	var scroll := _make_scroll()
	assert_eq(_stop_filtered(scroll), ["PanelContainer", "Button"] as Array[String],
		"默认 STOP 的控件会截断 ScreenDrag")


func test_enable_touch_scroll_clears_stop_filters() -> void:
	var scroll := _make_scroll()
	PokerStyle.enable_touch_scroll(scroll)
	assert_eq(_stop_filtered(scroll), [] as Array[String],
		"内容子树不能再有 STOP，否则手指落在上面就滚不动")


func test_enable_touch_scroll_sets_tap_slop_deadzone() -> void:
	# deadzone=0 时任何位移立刻进滚动态并取消子按钮按压 → 手抖一下就点不中
	var scroll := _make_scroll()
	PokerStyle.enable_touch_scroll(scroll)
	assert_eq(scroll.scroll_deadzone, PokerStyle.SCROLL_DEADZONE)
	assert_gt(scroll.scroll_deadzone, 0, "必须留出 tap slop，否则点击会被滚动吃掉")


func test_later_content_is_swept_on_resort() -> void:
	# 行列表随时重建（刷新每日奖励、换筛选），新塞进来的卡片也要放行
	var scroll := _make_scroll()
	PokerStyle.enable_touch_scroll(scroll)
	var col := scroll.get_child(0)
	var late := PanelContainer.new()
	late.custom_minimum_size = Vector2(400, 150)
	col.add_child(late)
	await wait_frames(2)
	assert_eq(_stop_filtered(scroll), [] as Array[String],
		"重排后新内容也要降级为 PASS")
