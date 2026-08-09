extends SceneTree
## 场景冒烟探针：headless 实例化任一场景，跑两帧后退出。
## 运行：godot --headless --path . --script res://tools/scene_smoke.gd -- res://game/scenes/lobby.tscn
## 加载/脚本错误会打印到 stderr；退出码 0 = 通过。

var _frames := 0
var _failed := false


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if args.is_empty():
		push_error("用法: -- <scene.tscn 路径>")
		quit(2)
		return
	var path: String = args[0]
	var packed: PackedScene = load(path)
	if packed == null:
		push_error("场景加载失败: %s" % path)
		_failed = true
		quit(1)
		return
	var instance := packed.instantiate()
	if instance == null:
		push_error("场景实例化失败: %s" % path)
		_failed = true
		quit(1)
		return
	# 脚本有解析错误时 Godot 只往 stderr 打一行、照样把场景实例化出来（脚本为 null），
	# 早先版本会误报「冒烟通过」。根节点没挂上脚本一律当失败。
	if instance.get_script() == null:
		push_error("根节点脚本未挂载（多半是解析错误）: %s" % path)
		_failed = true
		quit(1)
		return
	root.add_child(instance)
	print("场景已实例化: %s" % path)


func _process(_delta: float) -> bool:
	if _failed:
		return true
	_frames += 1
	if _frames >= 3:
		print("冒烟通过")
		quit(0)
		return true
	return false
