extends GutTest
## M4 验收：统计管线由事件流驱动（R-11.2.1）、成就事件流触发抽查（R-6.2.3）、
## 每日奖励防回拨（R-6.1.6）、破产补助（R-6.1.3）、存档兼容与 .bak 回退（11.4）。

const H := preload("res://tests/helpers/table_test_helper.gd")

var _backup: Dictionary = {}
var _daily_backup: Dictionary = {}


func before_all() -> void:
	_backup = {
		"balance": PlayerData.balance,
		"xp": PlayerData.xp,
		"level": PlayerData.level,
		"stats": PlayerData.stats.duplicate(true),
		"ach": PlayerData.unlocked_achievements.duplicate(true),
	}
	_daily_backup = PlayerData._daily.duplicate(true)


func after_all() -> void:
	PlayerData.balance = _backup["balance"]
	PlayerData.xp = _backup["xp"]
	PlayerData.level = _backup["level"]
	PlayerData.stats = _backup["stats"]
	PlayerData.unlocked_achievements = _backup["ach"]
	PlayerData._daily = _daily_backup
	PlayerData.save_profile()
	PlayerData._save_daily()


func before_each() -> void:
	# 干净的统计与成就状态
	PlayerData.stats = PlayerData.STATS_DEFAULTS.duplicate(true)
	PlayerData.unlocked_achievements = {}
	PlayerData.xp = 0
	PlayerData.level = 1
	PlayerData.balance = 15000


## 用真实引擎打一手：英雄（座位1）同花在摊牌获胜
func _flush_win_events() -> Array:
	var e := H.make_table([3000, 3000, 3000], 50, 100, 42, 3)
	H.rig_cards(e, {0: "2c 2d", 1: "As Ks", 2: "9h 8h"}, "Qs Js 3s 7d 2h")
	H.play(e, [
		[0, {"type": "call"}], [1, {"type": "call"}], [2, {"type": "check"}],
		[1, {"type": "bet", "amount": 200}], [2, {"type": "call"}], [0, {"type": "call"}],
		[1, {"type": "check"}], [2, {"type": "check"}], [0, {"type": "check"}],
		[1, {"type": "bet", "amount": 500}], [2, {"type": "fold"}], [0, {"type": "call"}],
	])
	assert_eq(e.state.phase, TableState.PHASE_HAND_END)
	return e.hand_events


func test_stats_pipeline_from_event_stream() -> void:
	PlayerData.record_hand(1, _flush_win_events(), 100, "rookie")
	assert_eq(int(PlayerData.stats["hands_played"]), 1)
	assert_eq(int(PlayerData.stats["hands_won"]), 1)
	assert_eq(int(PlayerData.stats["showdowns_seen"]), 1)
	assert_eq(int(PlayerData.stats["showdowns_won"]), 1)
	assert_eq(int(PlayerData.stats["current_win_streak"]), 1)
	assert_eq(int(PlayerData.stats["best_hand_rank"]), HandRank.FLUSH)
	assert_eq(int(PlayerData.stats["hand_type_counts"].get(str(HandRank.FLUSH), 0)), 1)
	assert_gt(int(PlayerData.stats["biggest_pot_won"]), 0)
	assert_eq(int(PlayerData.stats["per_level_hands"].get("rookie", 0)), 1)


func test_achievements_triggered_by_events() -> void:
	# 抽查（M4 验收）：首胜 + 同花获胜两条由同一事件流触发
	PlayerData.record_hand(1, _flush_win_events(), 100, "rookie")
	assert_true(PlayerData.unlocked_achievements.has("first_win"), "首胜")
	assert_true(PlayerData.unlocked_achievements.has("win_flush"), "同花时刻")
	assert_false(PlayerData.unlocked_achievements.has("win_quads"), "未达成的不触发")


func test_xp_award_per_hand() -> void:
	# 18.2 表 4：完成一手 10 + 赢池 25 + 摊牌获胜 10 = 45（+成就 XP）
	var events := _flush_win_events()
	var xp_before := PlayerData.xp
	PlayerData.record_hand(1, events, 100, "rookie")
	var ach_xp := 0
	for id in PlayerData.unlocked_achievements:
		for def: Dictionary in GameData.achievements():
			if def["id"] == id:
				ach_xp += int(def.get("reward_xp", 0))
	assert_eq(PlayerData.xp - xp_before, 45 + ach_xp)


func test_bluff_detection() -> void:
	# 诈唬成功（R-6.2.3）：摊牌前 bet 令全弃、成牌 ≤ 高牌
	var e := H.make_table([3000, 3000, 3000], 50, 100, 42, 3)
	H.rig_cards(e, {1: "As Kd"}, "Qs Js 3c 7d 2h")
	H.play(e, [
		[0, {"type": "fold"}], [1, {"type": "call"}], [2, {"type": "check"}],
		[1, {"type": "bet", "amount": 300}], [2, {"type": "fold"}],
	])
	PlayerData.record_hand(1, e.hand_events, 100, "rookie")
	assert_eq(int(PlayerData.stats["bluffs_won"]), 1, "A 高诈唬偷池计数")


func test_level_formula_18_2() -> void:
	# 升级公式样例：累计 3,500 XP 到 L5
	assert_eq(PlayerData._level_for_xp(0), 1)
	assert_eq(PlayerData._level_for_xp(3499), 4)
	assert_eq(PlayerData._level_for_xp(3500), 5)
	assert_eq(PlayerData._level_for_xp(13500), 10)


func test_daily_reward_rollback_tolerance() -> void:
	# R-6.1.6：时间回拨 → 顺延不惩罚
	PlayerData._daily["last_claim_unix"] = int(Time.get_unix_time_from_system()) + 86400 * 2
	PlayerData._daily["claim_streak"] = 3
	var status := PlayerData.daily_status()
	assert_false(status["can_claim"])
	assert_true(status["rolled_back"])
	assert_eq(int(PlayerData._daily["claim_streak"]), 3, "连击不清零")


func test_daily_reward_streak_progression() -> void:
	var now := int(Time.get_unix_time_from_system())
	# 昨天领过第 2 天 → 今天是第 3 天
	PlayerData._daily["last_claim_unix"] = now - 86400
	PlayerData._daily["claim_streak"] = 2
	var status := PlayerData.daily_status()
	assert_true(status["can_claim"])
	assert_eq(int(status["next_streak"]), 3)
	assert_eq(int(status["next_amount"]), 4000, "18.2 表 3 第 3 天 = 4000")
	# 断了两天 → 从第 1 天重来
	PlayerData._daily["last_claim_unix"] = now - 86400 * 3
	status = PlayerData.daily_status()
	assert_eq(int(status["next_streak"]), 1)
	assert_eq(int(status["next_amount"]), 2000)


func test_bankruptcy_aid_rules() -> void:
	PlayerData._daily["aid_day"] = 0
	PlayerData._daily["aid_last_unix"] = 0
	PlayerData.balance = 5000
	assert_false(PlayerData.bankruptcy_status()["can_claim"], "余额 ≥ 2000 不可领")
	PlayerData.balance = 1500
	var status := PlayerData.bankruptcy_status()
	assert_true(status["can_claim"])
	var result := PlayerData.claim_bankruptcy_aid()
	assert_true(result["ok"])
	assert_eq(PlayerData.balance, 1500 + 4000)
	# 冷却期内不可再领
	PlayerData.balance = 100
	assert_false(PlayerData.bankruptcy_status()["can_claim"], "10 分钟冷却")


func test_save_io_bak_fallback_and_bare_compat() -> void:
	# 裸数据（无 checksum 包装）兼容
	var dir := DirAccess.open("user://")
	DirAccess.make_dir_recursive_absolute(SaveIO.SAVE_DIR)
	var f := FileAccess.open(SaveIO.SAVE_DIR.path_join("t_compat.json"), FileAccess.WRITE)
	f.store_string('{"save_version": 1, "balance": 777}')
	f.close()
	var result := SaveIO.read_json("t_compat.json")
	assert_true(result["ok"])
	assert_eq(int(result["data"]["balance"]), 777)
	# 主档损坏 → .bak 回退
	SaveIO.write_json("t_bak.json", {"v": 42})
	SaveIO.write_json("t_bak.json", {"v": 43})  # 第二次写产生 .bak（内容 42）
	var g := FileAccess.open(SaveIO.SAVE_DIR.path_join("t_bak.json"), FileAccess.WRITE)
	g.store_string("{corrupted!!!")
	g.close()
	result = SaveIO.read_json("t_bak.json")
	assert_true(result["ok"], "回退到 .bak")
	assert_true(result["recovered_from_bak"])
	assert_eq(int(result["data"]["v"]), 42)
	# 清理
	SaveIO.delete_file("t_compat.json")
	SaveIO.delete_file("t_bak.json")
	SaveIO.delete_file("t_bak.json.bak")
	# checksum 往返：写→读一致（回归：int/float 归一化）
	SaveIO.write_json("t_sum.json", {"a": 1, "b": [1, 2, 3], "c": {"d": 99}})
	result = SaveIO.read_json("t_sum.json")
	assert_true(result["ok"], "checksum 校验通过")
	assert_eq(int(result["data"]["c"]["d"]), 99)
	SaveIO.delete_file("t_sum.json")
	SaveIO.delete_file("t_sum.json.bak")