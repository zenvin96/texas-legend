extends Node
## 玩家数据（第 11 章）：余额/等级/成就/统计 + 存档读写。
## R-11.2.1：统计计数器只由引擎事件流驱动（record_hand），UI 不直接改。
## 跨系统通知走显式 signal（10.3：不引入全局 EventBus）。

signal balance_changed(new_balance: int)
signal xp_changed(xp: int, level: int)
signal level_up(new_level: int, coin_reward: int)
signal achievement_unlocked(id: String, definition: Dictionary)
signal daily_claimed(day_index: int, amount: int)
signal stats_changed

const PROFILE_FILE := "profile.json"
const DAILY_FILE := "daily.json"
const HISTORY_FILE := "history.jsonl"
const SNAPSHOT_FILE := "snapshot.json"
const HISTORY_MAX := 100  # R-8.2
const SAVE_VERSION := 1

## 统计计数器字典（11.2；一次设计三处复用：统计页/成就/排行榜）
const STATS_DEFAULTS := {
	"hands_played": 0,
	"hands_won": 0,
	"showdowns_seen": 0,
	"showdowns_won": 0,
	"biggest_pot_won": 0,
	"best_hand_rank": 0,
	"current_win_streak": 0,
	"max_win_streak": 0,
	"total_profit": 0,
	"per_level_hands": {},
	"per_level_profit": {},
	"allins_won": 0,
	"allins_lost": 0,
	"bluffs_won": 0,
	"hand_type_counts": {},
	"sessions_count": 0,
	"total_play_seconds": 0,
	"peak_balance": 0,  # 最高资产（R-6.3.1 本地排行榜）
	"ai_records": {},  # OQ-3 本桌风云榜：AI 角色名 -> {profit, hands}
}

var balance: int = 0
var xp: int = 0
var level: int = 1
var nickname: String = ""
## 上次离桌的会话摘要（大厅 Home 头部与「继续上局」卡片的数据源）：
## {net, hands, table_id, ts}；从未打过牌为空字典
var last_session: Dictionary = {}
var stats: Dictionary = {}
var unlocked_achievements: Dictionary = {}  # id -> unix 时间
var owned_items: Array = []
var equipped: Dictionary = {
	"avatar": "avatar_01", "card_back": "back_classic", "table_theme": "theme_green"
}

var _daily: Dictionary = {}
var _session_start_msec: int = 0
var _load_failed_files: Array = []  # 启动时告知玩家哪些档被重置（11.4）


func _ready() -> void:
	_load_profile()
	_load_daily()
	_session_start_msec = Time.get_ticks_msec()
	stats["sessions_count"] = int(stats.get("sessions_count", 0)) + 1
	save_profile()


func _notification(what: int) -> void:
	# 切后台/退出时累计游玩时长并落盘
	if what == NOTIFICATION_APPLICATION_PAUSED or what == NOTIFICATION_WM_CLOSE_REQUEST:
		_flush_play_time()
		save_profile()


## —— 余额（R-6.1.1 单一软货币）——


func credit(amount: int) -> void:
	assert(amount >= 0)
	balance += amount
	stats["peak_balance"] = maxi(int(stats.get("peak_balance", 0)), balance)
	balance_changed.emit(balance)
	_check_balance_achievements()
	save_profile()


func debit(amount: int) -> bool:
	if amount > balance:
		return false
	balance -= amount
	balance_changed.emit(balance)
	save_profile()
	return true


## 桌型解锁（R-6.1.4：余额 ≥ 100 × BB）
func is_table_unlocked(table_def: Dictionary) -> bool:
	return balance >= int(table_def["unlock_balance"])


## —— XP 与等级（R-6.2.1/2）——


func add_xp(amount: int) -> void:
	xp += amount
	var new_level := _level_for_xp(xp)
	while new_level > level:
		level += 1
		var reward: int = int(GameData.economy()["level"]["reward_per_level"]) * level
		balance += reward
		balance_changed.emit(balance)
		level_up.emit(level, reward)
	xp_changed.emit(xp, level)
	save_profile()


func xp_progress() -> Dictionary:
	# 当前等级内进度（UI 进度条）
	var lvl_cfg: Dictionary = GameData.economy()["level"]
	var base := int(lvl_cfg["base"])
	var step := int(lvl_cfg["step"])
	var cumulative := 0
	for l in range(1, level):
		cumulative += base + step * (l - 1)
	var needed := base + step * (level - 1)
	return {"current": xp - cumulative, "needed": needed}


func _level_for_xp(total_xp: int) -> int:
	var lvl_cfg: Dictionary = GameData.economy()["level"]
	var base := int(lvl_cfg["base"])
	var step := int(lvl_cfg["step"])
	var l := 1
	var remaining := total_xp
	while remaining >= base + step * (l - 1):
		remaining -= base + step * (l - 1)
		l += 1
	return l


## —— 每日奖励（R-6.1.2 + R-6.1.6 防改时间宽容策略）——


func daily_status() -> Dictionary:
	var rewards: Array = GameData.economy()["daily_rewards"]
	var now := int(Time.get_unix_time_from_system())
	var last := int(_daily.get("last_claim_unix", 0))
	var streak := int(_daily.get("claim_streak", 0))
	# R-6.1.6：时间回拨 → 当日奖励顺延（视为未到领取时间），不惩罚
	if now < last:
		return {"can_claim": false, "streak": streak, "next_amount": 0, "rolled_back": true}
	var last_day := last / 86400
	var today := now / 86400
	var can_claim := today > last_day
	var next_streak := 1
	if today == last_day + 1:
		next_streak = streak + 1  # 连续
	elif today == last_day:
		next_streak = streak  # 今日已领
	var day_index := clampi(next_streak, 1, rewards.size())
	return {
		"can_claim": can_claim,
		"streak": streak,
		"next_streak": next_streak,
		"day_index": day_index,
		"next_amount": rewards[day_index - 1],
		"rolled_back": false,
	}


func claim_daily() -> Dictionary:
	var status := daily_status()
	if not status["can_claim"]:
		return {"ok": false}
	_daily["claim_streak"] = status["next_streak"]
	_daily["last_claim_unix"] = int(Time.get_unix_time_from_system())
	_save_daily()
	credit(int(status["next_amount"]))
	daily_claimed.emit(status["day_index"], status["next_amount"])
	return {"ok": true, "amount": status["next_amount"], "day_index": status["day_index"]}


## —— 破产补助（R-6.1.3）——


func bankruptcy_status() -> Dictionary:
	var cfg: Dictionary = GameData.economy()["bankruptcy_aid"]
	var now := int(Time.get_unix_time_from_system())
	var today := now / 86400
	if int(_daily.get("aid_day", 0)) != today:
		_daily["aid_day"] = today
		_daily["aid_count_today"] = 0
	var eligible := balance < int(cfg["trigger_below"])
	var cooldown_left := maxi(
		0, int(_daily.get("aid_last_unix", 0)) + int(cfg["cooldown_seconds"]) - now)
	var uses_left := int(cfg["daily_limit"]) - int(_daily.get("aid_count_today", 0))
	return {
		"eligible": eligible,
		"cooldown_left": cooldown_left,
		"uses_left": uses_left,
		"can_claim": eligible and cooldown_left == 0 and uses_left > 0,
		"amount": int(cfg["amount"]),
	}


func claim_bankruptcy_aid() -> Dictionary:
	var status := bankruptcy_status()
	if not status["can_claim"]:
		return {"ok": false}
	_daily["aid_last_unix"] = int(Time.get_unix_time_from_system())
	_daily["aid_count_today"] = int(_daily.get("aid_count_today", 0)) + 1
	_save_daily()
	credit(int(status["amount"]))
	return {"ok": true, "amount": status["amount"]}


## —— 商店与个性化（6.4）——


func owns(item_id: String) -> bool:
	return owned_items.has(item_id)


func can_buy(item_id: String) -> Dictionary:
	var item := GameData.shop_item(item_id)
	if item.is_empty() or owns(item_id):
		return {"ok": false, "reason": "owned"}
	if item.has("unlock_level") and level < int(item["unlock_level"]):
		return {"ok": false, "reason": "level", "need_level": item["unlock_level"]}
	if balance < int(item["price"]):
		return {"ok": false, "reason": "balance"}
	return {"ok": true}


func buy_item(item_id: String) -> bool:
	if not can_buy(item_id)["ok"]:
		return false
	var item := GameData.shop_item(item_id)
	if not debit(int(item["price"])):
		return false
	owned_items.append(item_id)
	save_profile()
	return true


func equip_item(item_id: String) -> void:
	var item := GameData.shop_item(item_id)
	if item.is_empty() or not owns(item_id):
		return
	equipped[String(item["type"])] = item_id
	save_profile()


## 表情互动：单次消耗（R-6.4.3，经济回收）
func pay_emote(item_id: String) -> bool:
	var item := GameData.shop_item(item_id)
	if item.is_empty() or item["type"] != "emote":
		return false
	return debit(int(item["price"]))


## —— 一手结束的统计管线（R-11.2.1：唯一入口是引擎事件流）——


func record_hand(hero_seat: int, events: Array, bb: int, table_level_id: String) -> void:
	var summary: Dictionary = {}
	var hero_hole: Array = []
	var community: Array = []
	var hero_aggressed := false
	var hero_was_allin := false
	for e: Dictionary in events:
		match e["type"]:
			GameEvents.HOLE_CARDS_DEALT:
				hero_hole = e["cards"].get(str(hero_seat), [])
			GameEvents.STREET_ADVANCED:
				community.append_array(e["cards"])
			GameEvents.ACTION_TAKEN:
				if e["seat"] == hero_seat:
					if e["action"] == "bet" or e["action"] == "raise":
						hero_aggressed = true
					if e["all_in"]:
						hero_was_allin = true
			GameEvents.HAND_ENDED:
				summary = e["summary"]
	if summary.is_empty():
		return

	var net := int(summary["net"].get(str(hero_seat), 0))
	var won: bool = summary["winners"].has(hero_seat)
	var went_showdown: bool = summary["showdown"] and summary["showdown_ranks"].has(str(hero_seat))
	var hero_rank_dict: Dictionary = summary["showdown_ranks"].get(str(hero_seat), {})

	# —— 计数器（11.2）——
	stats["hands_played"] = int(stats["hands_played"]) + 1
	_bump_bucket("per_level_hands", table_level_id, 1)
	_bump_bucket("per_level_profit", table_level_id, net)
	stats["total_profit"] = int(stats["total_profit"]) + net
	if went_showdown:
		stats["showdowns_seen"] = int(stats["showdowns_seen"]) + 1
	if won:
		stats["hands_won"] = int(stats["hands_won"]) + 1
		stats["current_win_streak"] = int(stats["current_win_streak"]) + 1
		stats["max_win_streak"] = maxi(
			int(stats["max_win_streak"]), int(stats["current_win_streak"]))
		var pot_won := 0
		for pr: Dictionary in summary["pots"]:
			for share: Dictionary in pr["shares"]:
				if int(share["seat"]) == hero_seat:
					pot_won += int(share["amount"])
		stats["biggest_pot_won"] = maxi(int(stats["biggest_pot_won"]), pot_won)
	else:
		stats["current_win_streak"] = 0
	if went_showdown and won:
		stats["showdowns_won"] = int(stats["showdowns_won"]) + 1
		var cat := int(hero_rank_dict.get("category", 0))
		stats["best_hand_rank"] = maxi(int(stats["best_hand_rank"]), cat)
		_bump_bucket("hand_type_counts", str(cat), 1)
	if hero_was_allin:
		if won:
			stats["allins_won"] = int(stats["allins_won"]) + 1
		elif net < 0:
			stats["allins_lost"] = int(stats["allins_lost"]) + 1

	# 诈唬成功（R-6.2.3 可检测定义）：摊牌前用 bet/raise 令所有对手弃牌收池，
	# 且收池时自己的成牌 ≤ 高牌
	if won and not bool(summary["showdown"]) and hero_aggressed and hero_hole.size() == 2:
		var cards: Array[Card] = []
		cards.append_array(Card.cards_from_codes(hero_hole))
		cards.append_array(Card.cards_from_codes(community))
		if cards.size() >= 5:
			if HandEvaluator.evaluate(cards).category == HandRank.HIGH_CARD:
				stats["bluffs_won"] = int(stats["bluffs_won"]) + 1
		elif cards[0].rank != cards[1].rank:
			stats["bluffs_won"] = int(stats["bluffs_won"]) + 1  # preflop 无对子偷池

	# —— XP（18.2 表 4）——
	var xp_cfg: Dictionary = GameData.economy()["xp"]
	var gained := int(xp_cfg["hand_played"])
	if won:
		gained += int(xp_cfg["pot_won"])
	if went_showdown and won:
		gained += int(xp_cfg["showdown_win_bonus"])
	if won and net >= int(xp_cfg["big_pot_threshold_bb"]) * bb:
		gained += int(xp_cfg["big_pot_bonus"])

	# —— 成就（R-6.2.3）——
	_check_hand_achievements(hero_seat, summary, hero_rank_dict, hero_hole, won, went_showdown)
	stats_changed.emit()
	add_xp(gained)  # add_xp 内部 save_profile


func _bump_bucket(stat_key: String, bucket: String, delta: int) -> void:
	var d: Dictionary = stats[stat_key]
	d[bucket] = int(d.get(bucket, 0)) + delta


## 本桌风云榜（OQ-3）：常驻 AI 角色的累计战绩，与玩家纪录混排展示（R-6.3.2）。
## 同样只由引擎事件流驱动（HandEnded 的分座位 net）；名字池有限，字典有界。
## 调用方紧接着会走 record_hand → add_xp → save_profile，此处不重复落盘。
func record_ai_results(rows: Array) -> void:
	var records: Dictionary = stats["ai_records"]
	for row: Dictionary in rows:
		var ai_name := String(row["name"])
		var rec: Dictionary = records.get(ai_name, {"profit": 0, "hands": 0})
		rec["profit"] = int(rec["profit"]) + int(row["net"])
		rec["hands"] = int(rec["hands"]) + 1
		records[ai_name] = rec


## 离桌时由 TableController 调用；空手数的会话不覆盖上次有效记录
func set_last_session(session: Dictionary) -> void:
	if int(session.get("hands", 0)) <= 0 and not last_session.is_empty():
		return
	last_session = session
	save_profile()


## —— 手牌历史（R-8.1/8.2）——


func append_history(record: Dictionary) -> void:
	SaveIO.append_jsonl(HISTORY_FILE, record, HISTORY_MAX)


func read_history() -> Array:
	return SaveIO.read_jsonl(HISTORY_FILE)


## —— 牌局快照（R-3.9.2，由 TableController 在事件边界后调用）——


func write_snapshot(snapshot: Dictionary) -> void:
	SaveIO.write_json(SNAPSHOT_FILE, snapshot)


func read_snapshot() -> Dictionary:
	if not SaveIO.file_exists(SNAPSHOT_FILE):
		return {}
	var result := SaveIO.read_json(SNAPSHOT_FILE)
	return result["data"] if result["ok"] else {}


func clear_snapshot() -> void:
	SaveIO.delete_file(SNAPSHOT_FILE)


## —— 存档 ——


func save_profile() -> void:
	SaveIO.write_json(PROFILE_FILE, {
		"save_version": SAVE_VERSION,
		"player_id": "",  # Phase 2 全球榜占位（R-6.3.3）
		"balance": balance,
		"xp": xp,
		"level": level,
		"nickname": nickname,
		"last_session": last_session,
		"stats": stats,
		"achievements": unlocked_achievements,
		"owned_items": owned_items,
		"equipped": equipped,
	})


func load_failed_files() -> Array:
	return _load_failed_files


func _load_profile() -> void:
	stats = STATS_DEFAULTS.duplicate(true)
	var defaults_owned: Array = []
	for item: Dictionary in GameData.shop_items():
		if item.get("default_owned", false):
			defaults_owned.append(item["id"])
	if not SaveIO.file_exists(PROFILE_FILE):
		balance = int(GameData.economy()["initial_balance"])
		nickname = "Hero"
		owned_items = defaults_owned
		save_profile()
		return
	var result := SaveIO.read_json(PROFILE_FILE)
	if not result["ok"]:
		# 主档与 .bak 均损坏：该文件重置为默认值并告知（11.4，不静默清档）
		_load_failed_files.append(PROFILE_FILE)
		balance = int(GameData.economy()["initial_balance"])
		nickname = "Hero"
		owned_items = defaults_owned
		save_profile()
		return
	var data: Dictionary = _migrate(result["data"])
	balance = int(data.get("balance", 0))
	xp = int(data.get("xp", 0))
	level = int(data.get("level", 1))
	nickname = String(data.get("nickname", "Hero"))
	last_session = data.get("last_session", {})
	var loaded_stats: Dictionary = data.get("stats", {})
	for key in loaded_stats:
		stats[key] = loaded_stats[key]
	unlocked_achievements = data.get("achievements", {})
	owned_items = data.get("owned_items", defaults_owned)
	for id in defaults_owned:
		if not owned_items.has(id):
			owned_items.append(id)
	var eq: Dictionary = data.get("equipped", {})
	for key in eq:
		equipped[key] = eq[key]


## 版本迁移函数链（R-10.4.2；迁移前整目录备份）
func _migrate(data: Dictionary) -> Dictionary:
	var version := int(data.get("save_version", 1))
	if version < SAVE_VERSION:
		_backup_save_dir()
	# while version < SAVE_VERSION: 逐版本迁移（v1→v2→…）；当前只有 v1
	return data


func _backup_save_dir() -> void:
	var stamp := str(int(Time.get_unix_time_from_system()))
	var backup_dir := "user://save_backup_" + stamp
	DirAccess.make_dir_recursive_absolute(backup_dir)
	var save_dir := DirAccess.open(SaveIO.SAVE_DIR)
	if save_dir == null:
		return
	for f in save_dir.get_files():
		save_dir.copy(SaveIO.SAVE_DIR.path_join(f), backup_dir.path_join(f))


func _load_daily() -> void:
	var result := SaveIO.read_json(DAILY_FILE)
	_daily = result["data"] if result["ok"] else {}


func _save_daily() -> void:
	_daily["save_version"] = SAVE_VERSION  # R-10.4.2
	SaveIO.write_json(DAILY_FILE, _daily)


func _flush_play_time() -> void:
	var elapsed := (Time.get_ticks_msec() - _session_start_msec) / 1000
	_session_start_msec = Time.get_ticks_msec()
	stats["total_play_seconds"] = int(stats["total_play_seconds"]) + elapsed


## —— 成就判定（R-6.2.3：全部由事件流可检测量判定）——


func _check_hand_achievements(
	hero_seat: int, summary: Dictionary, hero_rank: Dictionary,
	hero_hole: Array, won: bool, went_showdown: bool
) -> void:
	for def: Dictionary in GameData.achievements():
		if unlocked_achievements.has(def["id"]):
			continue
		var hit := false
		match String(def["trigger"]):
			"counter":
				hit = int(stats.get(def["counter"], 0)) >= int(def["threshold"])
			"win_with_category":
				hit = went_showdown and won \
					and int(hero_rank.get("category", 0)) == int(def["category"])
			"board_plays_split":
				# board plays 且平分（R-3.1.4）：赢家 ≥2 且英雄最佳五张 = 公共牌
				if went_showdown and won and summary["winners"].size() >= 2:
					var board: Array = summary["board"]
					if board.size() == 5 and hero_rank.has("best_five"):
						var bf: Array = hero_rank["best_five"].duplicate()
						var bd: Array = board.duplicate()
						bf.sort()
						bd.sort()
						hit = bf == bd
			"win_showdown_with_72o":
				hit = went_showdown and won and hero_hole.size() == 2 \
					and AIPolicy.hand_class(hero_hole) == "72o"
			"double_up":
				# 一手结束桌上筹码 ≥ 手开始 2 倍
				var end_stack := int(summary["stacks"].get(str(hero_seat), 0))
				var net := int(summary["net"].get(str(hero_seat), 0))
				var start_stack := end_stack - net
				hit = start_stack > 0 and end_stack >= start_stack * 2
			"balance_reach":
				hit = false  # 由 _check_balance_achievements 在余额变动时处理
		if hit:
			_unlock_achievement(def)


func _check_balance_achievements() -> void:
	for def: Dictionary in GameData.achievements():
		if unlocked_achievements.has(def["id"]):
			continue
		if String(def["trigger"]) == "balance_reach" and balance >= int(def["threshold"]):
			_unlock_achievement(def)


func _unlock_achievement(def: Dictionary) -> void:
	unlocked_achievements[def["id"]] = int(Time.get_unix_time_from_system())
	balance += int(def.get("reward_coins", 0))
	balance_changed.emit(balance)
	xp += int(def.get("reward_xp", 0))
	xp_changed.emit(xp, level)
	achievement_unlocked.emit(def["id"], def)
	save_profile()
