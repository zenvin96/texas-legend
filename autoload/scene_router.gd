extends Node
## 场景路由（10.3）。导航流（7.1）：
## 启动 → 大厅 →（选桌 → 买入）→ 牌桌 →（离桌结算）→ 大厅；其余为大厅二级页。

const SCENES := {
	"main": "res://game/scenes/main.tscn",
	"welcome": "res://game/scenes/welcome.tscn",
	"lobby": "res://game/scenes/lobby.tscn",
	"table": "res://game/scenes/table/table_scene.tscn",
	"settings": "res://game/scenes/settings.tscn",
	"profile": "res://game/scenes/profile.tscn",
	"achievements": "res://game/scenes/achievements.tscn",
	"leaderboard": "res://game/scenes/leaderboard.tscn",
	"shop": "res://game/scenes/shop.tscn",
	"history": "res://game/scenes/history.tscn",
	"session_summary": "res://game/scenes/session_summary.tscn",
}

## 传给下一个场景的参数（场景在 _ready 里读取）
var params: Dictionary = {}


func goto(scene_name: String, p: Dictionary = {}) -> void:
	assert(SCENES.has(scene_name), "未知场景: %s" % scene_name)
	params = p
	get_tree().call_deferred("change_scene_to_file", SCENES[scene_name])
