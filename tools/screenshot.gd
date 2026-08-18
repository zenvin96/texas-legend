extends SceneTree
## 视觉自检探针：实例化场景、跑若干帧后存成 PNG。
## 运行：godot --path . --script res://tools/screenshot.gd -- res://game/scenes/lobby.tscn /tmp/lobby.png
## 完整参数：<scene.tscn> <输出.png> [动作] [语言] [字号倍率] [分辨率]
##   动作     "方法名" 或 "子节点/方法"，第 5 帧调用，用来截弹层
##   语言     zh_CN / en，第 1 帧切换并重建场景
##   字号倍率 1.0 / 1.15，对应设置页的「大字号」开关，用来查文案溢出
##   分辨率   如 1080x2340 / 1170x2532：走离屏 SubViewport 定分辨率渲染，
##            不受窗口与物理屏幕大小限制。逻辑画布固定 1080×2340，目标分辨率
##            不同时按 canvas_items 同款方式拉伸，即真机成像口径。
##            省略 = 旧行为（截当前窗口，窗口 override 是 540×1170）。
##            注意：540 窗口截图只用于最低分辨率退化测试，视觉验收一律用
##            1080x2340（主基准）与 1170x2532（设备档）。

const DESIGN_SIZE := Vector2i(1080, 2340)

var _frames := 0
var _out := ""
var _action := ""
var _instance: Node = null
var _locale := ""
var _text_scale := 0.0
var _scene_path := ""
var _viewport: SubViewport = null


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() < 2:
		push_error("用法: -- <scene.tscn> <输出.png> [动作] [语言] [字号倍率] [分辨率]")
		quit(2)
		return
	_out = args[1]
	_locale = args[3] if args.size() > 3 else ""
	_text_scale = float(args[4]) if args.size() > 4 else 0.0
	_scene_path = args[0]
	var packed: PackedScene = load(_scene_path)
	_action = args[2] if args.size() > 2 else ""
	_instance = packed.instantiate()
	var resolution := _parse_resolution(args[5] if args.size() > 5 else "")
	if resolution != Vector2i.ZERO:
		_viewport = SubViewport.new()
		_viewport.size = resolution
		_viewport.size_2d_override = DESIGN_SIZE
		_viewport.size_2d_override_stretch = true
		_viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
		root.add_child(_viewport)
		_viewport.add_child(_instance)
	else:
		root.add_child(_instance)


func _parse_resolution(raw: String) -> Vector2i:
	if not "x" in raw:
		return Vector2i.ZERO
	var bits := raw.split("x")
	if bits.size() != 2:
		return Vector2i.ZERO
	return Vector2i(int(bits[0]), int(bits[1]))


func _process(_delta: float) -> bool:
	_frames += 1
	if _frames == 1 and (_locale != "" or _text_scale > 0.0):
		# 自动加载在 _initialize 之后才就绪，语言/字号要等到第一帧再覆盖并重建场景
		if _locale != "":
			TranslationServer.set_locale(_locale)
		if _text_scale > 0.0:
			# 直接改内存，不走 set_value()——那会把探针的临时字号写进用户的 settings.json
			var sm: Node = root.get_node("SettingsManager")
			sm._data["text_scale"] = _text_scale
			UIScale.apply_theme_default()
		var parent := _instance.get_parent()
		var packed := load(_scene_path)
		_instance.free()
		_instance = packed.instantiate()
		parent.add_child(_instance)
	if _frames == 5 and _action != "":
		# 支持 "子节点名/方法" 形式，方便触发控制器里的弹层
		var target: Node = _instance
		var method := _action
		if "/" in _action:
			var bits := _action.split("/")
			target = _instance.get_node_or_null(bits[0])
			method = bits[1]
		if target != null and target.has_method(method):
			target.call(method)
	if _frames < 20:
		return false
	var source: Viewport = _viewport if _viewport != null else root
	var image := source.get_texture().get_image()
	image.save_png(_out)
	print("已保存: %s" % _out)
	quit(0)
	return true
