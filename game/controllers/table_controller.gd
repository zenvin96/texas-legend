class_name TableController
extends Node
## 表现层唯一适配器（R-10.2.1）：订阅 Core 事件 → 动画队列顺序播放。
## 同时承担：AI 调度（思考延迟 R-5.5）、行动倒计时（R-3.9.3/4）、
## 快照持久化（R-3.9.2）、买入/补码/破产（R-3.8）、手牌历史（R-8.1）、回放（R-8.3）。

const MODE_PLAY := 0
const MODE_REPLAY := 1

var view: TableScene
var queue: AnimationQueue
var engine: TableEngine
var table_def: Dictionary = {}
var hero_seat := 0
var mode := MODE_PLAY

var _seat_profiles: Dictionary = {}  # seat -> 实例化 AI 参数
var _seat_avatars: Dictionary = {}
var _session := {
	"invested": 0, "hands": 0, "started_msec": 0, "best_category": 0,
	"prior_elapsed": 0, "xp_start": 0,  # 跨快照恢复累计时长；坐下时的 XP 基线（结算页展示）
}
var _auto_topup := false
## 升级/成就 toast 延迟到本手结束再弹（7.1）
var _pending_toasts: Array = []
## 手动补码申请（R-3.8.3：随时可申请，两手之间生效，上限补至 200BB）
var _pending_topup := 0
var _ui_rng := RandomNumberGenerator.new()  # 仅表现层（延迟/表情），不污染逻辑 RNG 流

## 倒计时状态
var _countdown_deadline_msec := -1
var _countdown_total := 30.0
var _last_tick_second := -1
var _awaiting_hero := false
var _pending_legal: Dictionary = {}

## 摊牌亮牌缓冲（R-3.7.2：赢家必亮，输家默认盖牌）
var _showdown_reveals: Dictionary = {}
var _showdown_order: Array = []

## 回放（R-8.3）
var _replay_actions: Array = []
var _replay_index := 0
var _replay_speed := 1.0
var _replay_paused := true
var _replay_timer := 0.0
var _replay_panel: PanelContainer


func _ready() -> void:
	view = get_parent() as TableScene
	if not view.is_node_ready():
		await view.ready  # 子节点 _ready 先于父节点：等视图构建完成
	queue = AnimationQueue.new()
	add_child(queue)
	queue.skip_requested.connect(view.suppress_motion)
	queue.became_idle.connect(view.resume_motion)
	_ui_rng.randomize()
	AIPolicy.load_preflop_ranks(FileAccess.get_file_as_string("res://data/preflop_ranks.json"))
	view.back_pressed.connect(_on_back_pressed)
	view.emote_pressed.connect(_on_emote_pressed)
	view.menu_pressed.connect(_on_menu_pressed)
	view.action_panel.action_chosen.connect(_on_hero_action)
	AudioManager.play_bgm("table")

	var params := SceneRouter.params
	if params.has("replay"):
		mode = MODE_REPLAY
		_setup_replay(params["replay"])
		return
	if params.has("resume"):
		_setup_resume(params["resume"])
		return
	_setup_new_session(params)


## —— 开局 ——


func _setup_new_session(params: Dictionary) -> void:
	table_def = GameData.table_by_id(String(params.get("table_id", "rookie")))
	var buy_in := int(params.get("buy_in", table_def["buy_in_min"]))
	_auto_topup = bool(params.get("auto_topup", false))
	if not PlayerData.debit(buy_in):
		SceneRouter.goto("lobby")
		return
	_session["invested"] = buy_in
	_session["started_msec"] = Time.get_ticks_msec()
	_session["xp_start"] = PlayerData.xp
	_connect_progress_toasts()

	engine = TableEngine.new(6)
	engine.state.sb_amount = int(table_def["sb"])
	engine.state.bb_amount = int(table_def["bb"])
	engine.state.table_level_id = String(table_def["id"])
	engine.event_sink = _on_engine_event
	engine.sit_player(0, PlayerData.nickname, buy_in, false)
	var archetypes: Array = table_def["ai_archetypes"]
	var used_names: Array = []
	for i in range(1, 6):
		_seat_ai(i, String(archetypes[(i - 1) % archetypes.size()]), used_names)
	_after_engine_ready()
	_maybe_show_ftue()
	_start_next_hand()


func _seat_ai(seat: int, archetype: String, used_names: Array) -> void:
	var base: Dictionary = GameData.ai_profiles()["archetypes"][archetype]
	_seat_profiles[seat] = AIPolicy.instantiate_profile(base, engine.rng_ai)
	var names: Array = base["display_names"]
	var display_name := ""
	for n: String in names:
		if not used_names.has(n):
			display_name = n
			break
	if display_name == "":
		display_name = "%s·%d" % [names[0], seat]
	used_names.append(display_name)
	# 用商店里的写实头像给 AI 随机分配（SeatUI 会解析成贴图）
	var avatars := GameData.shop_items().filter(
		func(item: Dictionary) -> bool: return String(item["type"]) == "avatar")
	_seat_avatars[seat] = String(avatars[_ui_rng.randi() % avatars.size()]["id"])
	var buy_in := clampi(100 * engine.state.bb_amount, int(table_def["buy_in_min"]), int(table_def["buy_in_max"]))
	engine.sit_player(seat, display_name, buy_in, true, archetype)


func _after_engine_ready() -> void:
	view.set_title("%s  %s/%s" % [
		tr(String(table_def.get("name_key", "table_level_rookie"))),
		GameData.format_chips(engine.state.sb_amount),
		GameData.format_chips(engine.state.bb_amount),
	])
	for i in range(6):
		if not view.seats.has(i):
			continue
		var s := engine.state.seats[i]
		var seat_ui: SeatUI = view.seats[i]
		if s.occupied:
			seat_ui.visible = true
			seat_ui.setup(i, s.player_name, _seat_avatars.get(i, "avatar_01") if s.is_ai else _hero_avatar())
			seat_ui.set_stack(s.stack)
		else:
			seat_ui.visible = false


## 返回已装备头像的 id（SeatUI 会解析成该商品的 emoji 图标）
func _hero_avatar() -> String:
	return String(PlayerData.equipped.get("avatar", "avatar_01"))


func _setup_resume(snapshot_wrapper: Dictionary) -> void:
	# R-3.9.2：恢复到最近事件边界；表现层按事件日志快进重建画面
	table_def = GameData.table_by_id(String(snapshot_wrapper["table_id"]))
	_auto_topup = bool(snapshot_wrapper.get("auto_topup", false))
	var loaded_session: Dictionary = snapshot_wrapper.get("session", {})
	for key in loaded_session:
		_session[key] = loaded_session[key]
	_session["started_msec"] = Time.get_ticks_msec()
	if int(_session.get("xp_start", 0)) == 0:
		_session["xp_start"] = PlayerData.xp
	_connect_progress_toasts()
	engine = TableEngine.from_snapshot(snapshot_wrapper["snapshot"])
	engine.event_sink = _on_engine_event
	# AI 实例参数优先从快照 wrapper 恢复（D-2 收尾）：既保住 ±10% 个体抖动，
	# 也不再消耗恢复后的 rng_ai 流。旧档无此字段时按原型重采样兜底。
	var saved_profiles: Dictionary = snapshot_wrapper.get("seat_profiles", {})
	var saved_avatars: Dictionary = snapshot_wrapper.get("seat_avatars", {})
	for i in range(6):
		var s := engine.state.seats[i]
		if not (s.occupied and s.is_ai):
			continue
		if saved_profiles.has(str(i)):  # JSON 往返后座位键是字符串
			_seat_profiles[i] = saved_profiles[str(i)]
			_seat_avatars[i] = String(saved_avatars.get(str(i), "avatar_01"))
		else:
			var base: Dictionary = GameData.ai_profiles()["archetypes"][s.ai_profile_id]
			_seat_profiles[i] = AIPolicy.instantiate_profile(base, engine.rng_ai)
			_seat_avatars[i] = "avatar_01"
	_after_engine_ready()
	_fast_forward_visuals()
	view.show_toast(tr("table_resumed"))
	_continue_from_state()


func _fast_forward_visuals() -> void:
	# 无动画重建画面（复用回放路径思想）
	var st := engine.state
	view.set_community(Card.codes_from_cards(st.community))
	_refresh_chips()
	var hero := st.seats[hero_seat]
	if hero.in_hand and not hero.hole.is_empty():
		view.set_hero_cards(Card.codes_from_cards(hero.hole))
	_update_hand_hint()
	for i in view.seats:
		var s := st.seats[i]
		var seat_ui: SeatUI = view.seats[i]
		if not s.occupied and not s.in_hand:
			continue
		seat_ui.set_dealer(i == st.button)
		if s.folded:
			seat_ui.set_status("folded")
		elif s.all_in:
			seat_ui.set_status("all_in")


func _continue_from_state() -> void:
	if engine.state.phase == TableState.PHASE_HAND_END or engine.state.action_seat < 0:
		_between_hands()
		return
	_prompt_seat(engine.state.action_seat)


## —— 引擎事件 → 动画队列（R-10.1.3 一鱼三吃之①）——


func _on_engine_event(event: Dictionary) -> void:
	if mode == MODE_PLAY:
		_persist_snapshot()  # R-3.9.2：每个事件边界后可恢复
	var t: String = event["type"]
	match t:
		GameEvents.HAND_STARTED:
			queue.enqueue(_step_hand_started.bind(event))
		GameEvents.BLINDS_POSTED:
			queue.enqueue(_step_blinds.bind(event))
		GameEvents.HOLE_CARDS_DEALT:
			queue.enqueue(_step_deal_hole.bind(event))
		GameEvents.ACTION_REQUESTED:
			queue.enqueue(_step_action_requested.bind(event))
		GameEvents.ACTION_TAKEN:
			queue.enqueue(_step_action_taken.bind(event))
		GameEvents.STREET_ADVANCED:
			queue.enqueue(_step_street.bind(event))
		GameEvents.UNCALLED_BET_RETURNED:
			queue.enqueue(_step_refund.bind(event))
		GameEvents.SHOWDOWN_STARTED:
			queue.enqueue(_step_showdown_started.bind(event))
		GameEvents.HOLE_CARDS_REVEALED:
			queue.enqueue(_step_reveal.bind(event))
		GameEvents.POT_AWARDED:
			queue.enqueue(_step_pot_awarded.bind(event))
		GameEvents.HAND_ENDED:
			queue.enqueue(_step_hand_ended.bind(event))


func _step_hand_started(event: Dictionary) -> float:
	view.skip_motion()
	view.set_action_seat(-1)
	view.clear_banner()
	view.set_community([])
	view.set_hero_cards([])
	view.set_hand_hint("")
	_showdown_reveals.clear()
	_showdown_order.clear()
	for i in view.seats:
		var seat_ui: SeatUI = view.seats[i]
		var s := engine.state.seats[i]
		seat_ui.visible = s.occupied or s.in_hand
		seat_ui.clear_bubble()
		seat_ui.set_status("")
		seat_ui.set_bet(0)
		seat_ui.set_dealer(i == int(event["button"]))
		seat_ui.set_countdown(-1.0)
	view.set_hero_bet(0)
	view.set_pot(0)
	_refresh_chips()
	return 0.3


func _step_blinds(event: Dictionary) -> float:
	for p: Dictionary in event["posts"]:
		var seat := int(p["seat"])
		_seat_bubble(seat, "%s %s" % [
			tr("table_sb") if p["kind"] == "sb" else tr("table_bb"),
			GameData.format_chips(int(p["amount"]))])
	_refresh_chips()
	var motion_duration := view.animate_blinds(event["posts"])
	AudioManager.play_sfx("chips_in")
	return maxf(0.4, motion_duration)


func _step_deal_hole(event: Dictionary) -> float:
	var mine: Array = event["cards"].get(str(hero_seat), [])
	view.set_hero_cards(mine)
	var motion_duration := view.animate_hole_deal(event["cards"], hero_seat)
	_update_hand_hint()
	AudioManager.play_sfx("deal")
	return maxf(0.5, motion_duration)


func _step_action_requested(event: Dictionary) -> float:
	var seat := int(event["seat"])
	view.set_action_seat(seat)
	_prompt_seat(seat)
	return 0.0


func _step_action_taken(event: Dictionary) -> float:
	var seat := int(event["seat"])
	var kind: String = event["action"]
	view.set_action_seat(-1)
	var seat_ui: SeatUI = view.seats.get(seat)
	if seat_ui != null:
		seat_ui.set_status("")
		var text := ""
		match kind:
			"fold":
				text = tr("table_action_fold")
				seat_ui.set_status("folded")
				AudioManager.play_sfx("fold")
			"check":
				text = tr("table_action_check")
				AudioManager.play_sfx("check")
			"call":
				text = "%s %s" % [tr("table_action_call"), GameData.format_chips(int(event["paid"]))]
				AudioManager.play_sfx("chips_in")
			"bet", "raise":
				text = "%s %s" % [
					tr("table_action_bet") if kind == "bet" else tr("table_action_raise"),
					GameData.format_chips(int(event["bet_to"]))]
				AudioManager.play_sfx("chips_in")
		if bool(event["all_in"]):
			text += " ALL-IN"
			seat_ui.set_status("all_in")
			AudioManager.play_sfx("all_in")
			if seat == hero_seat:
				AudioManager.haptic("medium")
		_seat_bubble(seat, text)
	_refresh_chips()
	var motion_duration := 0.0
	if int(event["paid"]) > 0:
		motion_duration = view.animate_chips_to_pot(seat, bool(event["all_in"]))
	return maxf(0.35, motion_duration)


func _step_street(event: Dictionary) -> float:
	var motion_duration := view.animate_community_deal(event["cards"], _current_board_codes())
	for i in view.seats:
		(view.seats[i] as SeatUI).clear_bubble()
		(view.seats[i] as SeatUI).set_bet(0)
	view.set_hero_bet(0)
	_refresh_chips()
	_update_hand_hint()
	AudioManager.play_sfx("flip")
	return maxf(0.6, motion_duration)


func _step_refund(event: Dictionary) -> float:
	view.show_toast("%s %s" % [tr("table_uncalled_returned"), GameData.format_chips(int(event["amount"]))])
	_refresh_chips()
	return 0.3


func _step_showdown_started(event: Dictionary) -> float:
	_showdown_order = event["order"]
	return 0.2


func _step_reveal(event: Dictionary) -> float:
	var seat := int(event["seat"])
	_showdown_reveals[seat] = event
	# run out 自动翻开（R-3.4.6）立即亮；摊牌阶段的亮牌等赢家判定（R-3.7.2）
	if String(event["hand_name_key"]) == "" or seat == hero_seat or (
		not _showdown_order.is_empty() and _showdown_order[0] == seat):
		_display_reveal(seat)
		AudioManager.play_sfx("reveal")
		return 0.5
	return 0.0


func _display_reveal(seat: int) -> void:
	if not _showdown_reveals.has(seat):
		return
	var event: Dictionary = _showdown_reveals[seat]
	var cards: Array = event["cards"]
	var text := "%s %s" % [_card_pretty(cards[0]), _card_pretty(cards[1])]
	if String(event["hand_name_key"]) != "":
		text += " · " + tr(String(event["hand_name_key"]))
	_seat_bubble(seat, text)


func _step_pot_awarded(event: Dictionary) -> float:
	view.set_action_seat(-1)
	for share: Dictionary in event["shares"]:
		var seat := int(share["seat"])
		_display_reveal(seat)  # 赢家必亮
		var seat_ui: SeatUI = view.seats.get(seat)
		if seat_ui != null:
			seat_ui.show_bubble("+" + GameData.format_chips(int(share["amount"])))
	_refresh_chips()
	var motion_duration := view.animate_pot_award(event["shares"])
	# 9.1 两档获胜音：收池音始终播；英雄获胜再按池大小叠 win_small/win_big
	var big: bool = int(event["amount"]) >= 100 * engine.state.bb_amount
	AudioManager.play_sfx("chips_collect")
	var hero_won := false
	for share: Dictionary in event["shares"]:
		if int(share["seat"]) == hero_seat:
			hero_won = true
	if hero_won:
		AudioManager.play_sfx("win_big" if big else "win_small")
		if big:
			AudioManager.haptic("heavy")  # 9.2：赢下大池 = 重触觉
	return maxf(0.7, motion_duration)


func _step_hand_ended(event: Dictionary) -> float:
	var summary: Dictionary = event["summary"]
	# 获胜牌型高亮 + 播报（R-3.7.3；可在设置关闭，7.5）
	if bool(summary["showdown"]) and bool(SettingsManager.get_value("show_winner_highlight")):
		var winners: Array = summary["winners"]
		if not winners.is_empty():
			var w := int(winners[0])
			var rank: Dictionary = summary["showdown_ranks"].get(str(w), {})
			if not rank.is_empty():
				var best: Array = rank["best_five"]
				view.set_community(_current_board_codes(), best)
				if w == hero_seat:
					view.set_hero_cards(
						Card.codes_from_cards(engine.state.seats[hero_seat].hole), best)
				view.show_banner("%s %s" % [
					engine.state.seats[w].player_name, tr(String(rank["name_key"]))])
	else:
		var winners: Array = summary["winners"]
		if not winners.is_empty():
			view.show_banner("%s %s" % [
				engine.state.seats[int(winners[0])].player_name, tr("table_wins_pot")])
	view.animate_banner()
	_refresh_chips()
	if mode == MODE_PLAY:
		_post_hand_bookkeeping(summary)
		queue.enqueue(_step_between_hands)
	return 1.2


func _step_between_hands() -> float:
	_between_hands()
	return 0.0


## —— 行动调度 ——


func _prompt_seat(seat: int) -> void:
	if mode == MODE_REPLAY:
		return  # 回放由动作序列驱动
	var s := engine.state.seats[seat]
	if s.is_ai:
		(view.seats[seat] as SeatUI).set_status("thinking")
		_show_hero_preselect()
		_schedule_ai(seat)
	else:
		_begin_hero_turn(seat)


func _show_hero_preselect() -> void:
	var hero := engine.state.seats[hero_seat]
	if hero.can_act():
		var facing := engine.state.current_bet > hero.street_contrib
		view.action_panel.show_preselect(facing)


func _begin_hero_turn(seat: int) -> void:
	var legal := engine.get_legal_actions(seat)
	# 预选动作（R-7.3.4）：仍合法则自动执行
	var pre := view.action_panel.consume_preselect(legal)
	if not pre.is_empty():
		_apply_and_continue(seat, pre)
		return
	_awaiting_hero = true
	_pending_legal = legal
	var hero := engine.state.seats[hero_seat]
	view.action_panel.show_actions(
		legal, engine.state.pot_total(), engine.state.bb_amount, hero.stack)
	AudioManager.haptic("light")
	var timeout := int(SettingsManager.get_value("action_timeout"))
	if timeout > 0:
		_countdown_total = float(timeout)
		_countdown_deadline_msec = Time.get_ticks_msec() + timeout * 1000
		_last_tick_second = -1
	else:
		_countdown_deadline_msec = -1


func _on_hero_action(action: Dictionary) -> void:
	if not _awaiting_hero:
		return
	_awaiting_hero = false
	_countdown_deadline_msec = -1
	(view.seats[hero_seat] as SeatUI).set_countdown(-1.0)
	_apply_and_continue(hero_seat, action)


func _apply_and_continue(seat: int, action: Dictionary) -> void:
	var result := engine.apply_action(seat, action)
	if not result["ok"]:
		# 引擎拒绝（不应发生）：回退到重新请求行动
		push_warning("动作被拒: %s" % result["error"])
		if seat == hero_seat:
			_begin_hero_turn(seat)


func _schedule_ai(seat: int) -> void:
	var delay := _think_delay(seat)
	get_tree().create_timer(delay * SettingsManager.anim_scale()).timeout.connect(
		_ai_act.bind(seat, engine.state.hand_id))


func _ai_act(seat: int, hand_id: int) -> void:
	# 防陈旧回调（跳过动画/换手后）
	if mode != MODE_PLAY or engine == null:
		return
	if engine.state.hand_id != hand_id or engine.state.action_seat != seat:
		return
	if not engine.state.seats[seat].is_ai:
		return
	var legal := engine.get_legal_actions(seat)
	var action := AIPolicy.decide(
		engine.get_observation(seat), legal, _seat_profiles[seat], engine.rng_ai)
	_apply_and_continue(seat, action)


## 拟真思考延迟（R-5.5.1；由表现层调度，Core 无时间概念 R-5.5.2）
func _think_delay(seat: int) -> float:
	var profile: Dictionary = _seat_profiles[seat]
	var td: Dictionary = profile["think_delay"]
	var global_cfg: Dictionary = GameData.ai_profiles()["think_delay_global"]
	if _ui_rng.randf() < float(td["snap_chance"]):
		return 0.3  # snap 秒动作
	var delay := _ui_rng.randf_range(float(td["base_min"]), float(td["base_max"]))
	var legal := engine.get_legal_actions(seat)
	var to_call := int(legal["to_call"])
	var pot := engine.state.pot_total()
	if to_call > 0 and pot > 0 and float(to_call) >= float(pot) * float(global_cfg["complex_threshold_pot_fraction"]):
		delay += _ui_rng.randf_range(
			float(global_cfg["complex_bonus_min"]), float(global_cfg["complex_bonus_max"]))
	elif engine.state.street == TableState.STREET_RIVER:
		delay += _ui_rng.randf_range(0.5, 1.5)
	if bool(legal["call_is_all_in"]):
		delay += _ui_rng.randf_range(
			float(global_cfg["allin_drama_min"]), float(global_cfg["allin_drama_max"])) * 0.5
	return delay


## —— 倒计时（R-3.9.3/4 + R-7.4.1）——


func _process(delta: float) -> void:
	# R-15.5 电量友好：牌桌待机（无动画、非行动等待）降帧
	var idle: bool = queue != null and not queue.is_busy() \
		and not _awaiting_hero and mode == MODE_PLAY
	Engine.max_fps = 30 if idle else 0
	if _countdown_deadline_msec > 0 and _awaiting_hero:
		var left := float(_countdown_deadline_msec - Time.get_ticks_msec()) / 1000.0
		var seat_ui: SeatUI = view.seats[hero_seat]
		seat_ui.set_countdown(clampf(left / _countdown_total, 0.0, 1.0))
		if left <= 5.0:
			var second := int(ceilf(left))
			if second != _last_tick_second and second > 0:
				_last_tick_second = second
				AudioManager.play_sfx("tick")
				AudioManager.haptic("light")
		if left <= 0.0:
			_countdown_deadline_msec = -1
			_awaiting_hero = false
			seat_ui.set_countdown(-1.0)
			view.action_panel.hide_actions()
			var action := BettingEngine.default_timeout_action(_pending_legal)
			view.show_toast(tr("table_timeout_check") if action["type"] == "check" else tr("table_timeout_fold"))
			_apply_and_continue(hero_seat, action)
	_process_replay(delta)


## —— 手与手之间（R-3.8）——


func _post_hand_bookkeeping(summary: Dictionary) -> void:
	_session["hands"] = int(_session["hands"]) + 1
	var hero_rank: Dictionary = summary["showdown_ranks"].get(str(hero_seat), {})
	if not hero_rank.is_empty():
		_session["best_category"] = maxi(int(_session["best_category"]), int(hero_rank["category"]))
	# 风云榜（OQ-3）：AI 座位的本手盈亏按角色名累计
	var ai_rows: Array = []
	for i in range(1, 6):
		var s := engine.state.seats[i]
		if s.occupied and s.is_ai and summary["net"].has(str(i)):
			ai_rows.append({"name": s.player_name, "net": int(summary["net"][str(i)])})
	PlayerData.record_ai_results(ai_rows)
	PlayerData.record_hand(
		hero_seat, engine.hand_events, engine.state.bb_amount, engine.state.table_level_id)
	PlayerData.append_history(_build_history_record(summary))
	PlayerData.clear_snapshot()


## R-8.1：seed + 配置 + 动作序列即可完整重演一手
func _build_history_record(summary: Dictionary) -> Dictionary:
	var actions: Array = []
	var street_actions: Array = []  # [street名, seat, action, bet_to, paid]，历史页逐街回溯用
	var seat_config: Array = []
	for e: Dictionary in engine.hand_events:
		if e["type"] == GameEvents.ACTION_TAKEN:
			actions.append([e["seat"], e["action"], e["bet_to"]])
			street_actions.append([e["street"], e["seat"], e["action"], e["bet_to"], e["paid"]])
		elif e["type"] == GameEvents.HAND_STARTED:
			seat_config = e["seats"]
	var hero_hole: Array = []
	if engine.state.seats[hero_seat].hole.size() == 2:
		hero_hole = Card.codes_from_cards(engine.state.seats[hero_seat].hole)
	return {
		"hand_id": summary["hand_id"],
		"ts": int(Time.get_unix_time_from_system()),
		"table_id": engine.state.table_level_id,
		"sb": engine.state.sb_amount,
		"bb": engine.state.bb_amount,
		"seed": engine._deal_rng_state_before,
		"button": summary["button"],
		"seats": seat_config,
		"actions": actions,
		"hero_seat": hero_seat,
		"hero_hole": hero_hole,
		"street_actions": street_actions,
		"net": summary["net"].get(str(hero_seat), 0),
		"board": summary["board"],
		"showdown": summary["showdown"],
		"best_rank_key": _history_rank_key(summary),
	}


func _history_rank_key(summary: Dictionary) -> String:
	var rank: Dictionary = summary["showdown_ranks"].get(str(hero_seat), {})
	return String(rank.get("name_key", ""))


func _between_hands() -> void:
	if mode == MODE_REPLAY:
		return
	_flush_progress_toasts()  # 升级/成就 toast 延迟到本手结束（7.1）
	# 手动补码申请在两手之间生效（R-3.8.3）
	if _pending_topup > 0:
		var amount := mini(_pending_topup, PlayerData.balance)
		_pending_topup = 0
		if amount > 0 and PlayerData.debit(amount):
			engine.add_chips(hero_seat, amount)
			_session["invested"] = int(_session["invested"]) + amount
			view.show_toast("%s +%s" % [tr("table_topup_done"), GameData.format_chips(amount)])
	# AI 生态（5.6）：破产自动补码；低概率轮换新 AI
	var used_names: Array = []
	for i in range(1, 6):
		var s := engine.state.seats[i]
		if s.occupied:
			used_names.append(s.player_name)
	for i in range(1, 6):
		var s := engine.state.seats[i]
		if not s.occupied:
			continue
		if s.stack <= 0:
			engine.add_chips(i, clampi(
				100 * engine.state.bb_amount, int(table_def["buy_in_min"]), int(table_def["buy_in_max"])))
			view.show_toast("%s %s" % [s.player_name, tr("table_ai_rebuy")])
		elif _ui_rng.randf() < 0.033:
			var archetypes: Array = table_def["ai_archetypes"]
			engine.remove_player(i)
			_seat_ai(i, String(archetypes[_ui_rng.randi() % archetypes.size()]), used_names)
			view.show_toast(tr("table_ai_rotate"))
	_after_engine_ready()

	# 英雄破产/补码（R-3.8.3/4）
	var hero := engine.state.seats[hero_seat]
	var bb := engine.state.bb_amount
	if hero.stack <= 0:
		_show_bust_popup()
		return
	if _auto_topup and hero.stack < int(_max_topup_target()):
		var need := _max_topup_target() - hero.stack
		if PlayerData.debit(need):
			engine.add_chips(hero_seat, need)
			_session["invested"] = int(_session["invested"]) + need
			view.show_toast("%s +%s" % [tr("table_topup_done"), GameData.format_chips(need)])
	_start_next_hand()


func _max_topup_target() -> int:
	return mini(100 * engine.state.bb_amount, int(table_def["buy_in_max"]))


func _start_next_hand() -> void:
	if not engine.start_hand():
		view.show_toast(tr("table_not_enough_players"))
		_leave_table()


func _show_bust_popup() -> void:
	# R-3.8.4：两手之间弹窗——补码或离桌；余额不足触发破产补助流程（6.1.3）
	var min_buy := int(table_def["buy_in_min"])
	# 必须二选一，遮罩只挡点击不关闭
	var parts := PokerStyle.modal(view, Vector2(940, 540))
	var popup: Control = parts[0]
	var panel: PanelContainer = parts[1]
	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 18)
	panel.add_child(vbox)
	var label := PokerStyle.body_label("", UIScale.HEAD, PokerStyle.IVORY)
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.size_flags_vertical = Control.SIZE_EXPAND_FILL
	vbox.add_child(label)
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 20)
	vbox.add_child(row)

	if PlayerData.balance >= min_buy:
		label.text = tr("table_bust_rebuy_prompt")
		var rebuy := GoldButton.make("%s %s" % [
			tr("table_rebuy"),
			GameData.format_chips(mini(_max_topup_target(), PlayerData.balance)),
		], "gold", UIScale.HEAD)
		rebuy.custom_minimum_size = Vector2(400, 96)
		rebuy.pressed.connect(func() -> void:
			var amount := mini(_max_topup_target(), PlayerData.balance)
			if PlayerData.debit(amount):
				engine.add_chips(hero_seat, amount)
				_session["invested"] = int(_session["invested"]) + amount
			popup.queue_free()
			_start_next_hand())
		row.add_child(rebuy)
	else:
		var aid := PlayerData.bankruptcy_status()
		if aid["can_claim"]:
			# 幽默解围文案（R-6.1.3）
			label.text = tr("bankruptcy_offer")
			var claim := GoldButton.make("%s +%s" % [
				tr("bankruptcy_claim"), GameData.format_chips(int(aid["amount"])),
			], "gold", UIScale.HEAD)
			claim.custom_minimum_size = Vector2(460, 96)
			claim.pressed.connect(func() -> void:
				PlayerData.claim_bankruptcy_aid()
				popup.queue_free()
				_show_bust_popup())
			row.add_child(claim)
		else:
			label.text = tr("table_bust_no_funds")
	var leave := GoldButton.make(tr("table_leave"), "danger", UIScale.HEAD)
	leave.custom_minimum_size = Vector2(320, 96)
	leave.pressed.connect(func() -> void:
		popup.queue_free()
		_leave_table())
	row.add_child(leave)


## —— 离桌 ——


func _on_back_pressed() -> void:
	if mode == MODE_REPLAY:
		SceneRouter.goto("history")
		return
	_show_leave_sheet()


## 离桌确认（mockup 08 Leave table）：先亮出本次战绩，再让玩家做决定。
## 本手进行中时附红色警示（R-3.9.1：离桌 = 弃牌，投入留在底池）。
func _show_leave_sheet() -> void:
	var hero := engine.state.seats[hero_seat]
	var mid_hand := hero.is_live() and engine.state.phase != TableState.PHASE_HAND_END
	var stack := hero.stack
	var invested := int(_session["invested"])
	var duration := int(_session.get("prior_elapsed", 0)) \
		+ (Time.get_ticks_msec() - int(_session["started_msec"])) / 1000

	var parts := PokerStyle.modal(view, Vector2(940, 1150 if mid_hand else 1020), true)
	var overlay: Control = parts[0]
	var panel: PanelContainer = parts[1]
	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 20)
	panel.add_child(vbox)

	var title := PokerStyle.title_label(tr("leave_title"), UIScale.TITLE)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	vbox.add_child(title)
	vbox.add_child(PokerStyle.body_label(
		tr("leave_seated_for").format({"duration": _format_duration(duration)}),
		UIScale.LABEL, PokerStyle.IVORY_DIM))

	# 战绩行组：无边框内嵌面堆叠，行间 1px 缝（mockup leaveSummary）
	var rows_box := VBoxContainer.new()
	rows_box.add_theme_constant_override("separation", 3)
	vbox.add_child(rows_box)
	var net := stack - invested
	var net_text := StatRow.signed(net)
	for entry: Array in [
		[tr("leave_bought_in"), GameData.format_chips_exact(invested), Palette.TEXT],
		[tr("leave_cash_out"), GameData.format_chips_exact(stack), Palette.TEXT],
		[tr("session_net"), net_text[0], net_text[1]],
		[tr("session_hands"), str(int(_session["hands"])), Palette.TEXT],
	]:
		rows_box.add_child(_leave_sheet_row(String(entry[0]), String(entry[1]), entry[2]))

	if mid_hand:
		var warn := PanelContainer.new()
		var warn_box := PokerStyle.inset(Palette.RADIUS_PLATE, Color(Palette.DANGER, 0.10))
		warn_box.border_color = Color(Palette.DANGER, 0.30)
		warn_box.set_border_width_all(Palette.HAIRLINE_W)
		warn_box.set_content_margin_all(24)
		warn.add_theme_stylebox_override("panel", warn_box)
		var warn_label := PokerStyle.body_label(
			tr("table_confirm_leave_mid_hand"), UIScale.LABEL, Color("#F2A0A2"))
		warn_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		warn.add_child(warn_label)
		vbox.add_child(warn)

	var stay := GoldButton.make(tr("leave_stay"), "green", UIScale.HEAD)
	stay.custom_minimum_size = Vector2(0, Palette.ACTION_BUTTON_H)
	stay.pressed.connect(overlay.queue_free)
	vbox.add_child(stay)

	# 已投入本手底池的筹码不在 stack 里，midhand 离桌自然不退回（R-3.9.1）
	var leave := GoldButton.make(
		tr("leave_confirm").format({"amount": GameData.format_chips(stack)}),
		"danger", UIScale.HEAD)
	leave.custom_minimum_size = Vector2(0, Palette.ACTION_BUTTON_H)
	leave.pressed.connect(func() -> void:
		overlay.queue_free()
		if mid_hand:
			engine.leave_mid_hand(hero_seat)
		_leave_table())
	vbox.add_child(leave)


func _leave_sheet_row(key_text: String, value_text: String, value_color: Color) -> Control:
	var row := PanelContainer.new()
	var box := PokerStyle.inset(Palette.RADIUS_PLATE)
	box.content_margin_left = 32
	box.content_margin_right = 32
	box.content_margin_top = 22
	box.content_margin_bottom = 22
	row.add_theme_stylebox_override("panel", box)
	var line := HBoxContainer.new()
	row.add_child(line)
	var key_label := PokerStyle.body_label(key_text, UIScale.LABEL, PokerStyle.IVORY_DIM)
	key_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	line.add_child(key_label)
	line.add_child(PokerStyle.body_label(
		value_text, UIScale.BODY, value_color, PokerType.numeric()))
	return row


func _format_duration(seconds: int) -> String:
	if seconds >= 3600:
		return "%dh %02dm" % [seconds / 3600, (seconds % 3600) / 60]
	return "%dm" % maxi(seconds / 60, 1)


func _leave_table() -> void:
	var stack := engine.state.seats[hero_seat].stack
	engine.state.seats[hero_seat].stack = 0
	PlayerData.credit(stack)  # 桌上筹码全额回转余额（R-3.8.1）
	PlayerData.clear_snapshot()
	# 时长含快照恢复前已进行的部分（prior_elapsed）
	var duration := int(_session.get("prior_elapsed", 0)) \
		+ (Time.get_ticks_msec() - int(_session["started_msec"])) / 1000
	# 大厅 Home「欢迎回来 / 继续上局」的数据源
	PlayerData.set_last_session({
		"net": stack - int(_session["invested"]),
		"hands": _session["hands"],
		"table_id": engine.state.table_level_id,
		"ts": int(Time.get_unix_time_from_system()),
	})
	SceneRouter.goto("session_summary", {
		"net": stack - int(_session["invested"]),
		"hands": _session["hands"],
		"duration": duration,
		"best_category": _session["best_category"],
		"xp_gained": PlayerData.xp - int(_session.get("xp_start", PlayerData.xp)),
		"win_streak": int(PlayerData.stats.get("current_win_streak", 0)),
	})


## —— 快照（R-3.9.2）——


func _persist_snapshot() -> void:
	if engine.state.phase == TableState.PHASE_HAND_END or engine.state.phase == TableState.PHASE_IDLE:
		return
	PlayerData.write_snapshot({
		"save_version": 1,  # R-10.4.2
		"table_id": engine.state.table_level_id,
		"auto_topup": _auto_topup,
		# AI 实例抖动参数与头像随快照保存（D-2）：恢复时不再重采样
		"seat_profiles": _seat_profiles,
		"seat_avatars": _seat_avatars,
		"session": {
			"invested": _session["invested"],
			"hands": _session["hands"],
			"started_msec": 0,
			"best_category": _session["best_category"],
			"xp_start": _session.get("xp_start", 0),
			# 恢复时以此续算总时长（R-3.9.2 会话信息一并保存）
			"prior_elapsed": int(_session.get("prior_elapsed", 0))
				+ (Time.get_ticks_msec() - int(_session["started_msec"])) / 1000,
		},
		"snapshot": engine.to_snapshot(),
	})


func _notification(what: int) -> void:
	# 切后台自动暂停（无时限）——倒计时顺延（宽松策略，R-3.9.2）
	if what == NOTIFICATION_APPLICATION_PAUSED and _countdown_deadline_msec > 0:
		_countdown_deadline_msec = Time.get_ticks_msec() + int(_countdown_total * 1000)


func _exit_tree() -> void:
	Engine.max_fps = 0  # 离开牌桌恢复默认帧率（R-15.5 降帧仅限牌桌待机）


## —— 升级/成就 toast（7.1：牌桌内延迟到本手结束再弹）——


func _connect_progress_toasts() -> void:
	if not PlayerData.level_up.is_connected(_on_level_up):
		PlayerData.level_up.connect(_on_level_up)
	if not PlayerData.achievement_unlocked.is_connected(_on_achievement):
		PlayerData.achievement_unlocked.connect(_on_achievement)


func _on_level_up(new_level: int, coin_reward: int) -> void:
	_pending_toasts.append(tr("level_up_toast").format(
		{"level": new_level, "reward": GameData.format_chips(coin_reward)}))


func _on_achievement(_id: String, definition: Dictionary) -> void:
	_pending_toasts.append(tr("ach_unlocked_toast").format(
		{"name": tr(String(definition["name_key"]))}))


func _flush_progress_toasts() -> void:
	if _pending_toasts.is_empty():
		return
	AudioManager.play_sfx("level_up")
	for text: String in _pending_toasts:
		var t: String = text
		queue.enqueue(func() -> float:
			view.show_toast(t, 2.2)
			return 1.2)
	_pending_toasts.clear()


## —— 牌桌菜单（7.1 入口 + R-3.8.3 手动补码）——


func _on_menu_pressed() -> void:
	if mode == MODE_REPLAY:
		return
	var parts := PokerStyle.modal(view, Vector2(820, 530), true)
	var popup: Control = parts[0]
	var panel: PanelContainer = parts[1]
	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 14)
	panel.add_child(vbox)
	vbox.add_child(PokerStyle.title_label(tr("menu_topup"), UIScale.TITLE))
	vbox.add_child(PokerStyle.ornament(680))
	# 手动补码：随时可申请、两手之间生效、上限补至 200BB（= buy_in_max）
	var hero := engine.state.seats[hero_seat]
	var cap := int(table_def["buy_in_max"])
	var need := mini(cap - hero.stack - _pending_topup, PlayerData.balance)
	var topup := GoldButton.make("", "gold", UIScale.HEAD)
	topup.custom_minimum_size = Vector2(0, 96)
	if need > 0:
		topup.text = tr("table_topup_to").format({"amount": GameData.format_chips(hero.stack + _pending_topup + need)})
		topup.pressed.connect(func() -> void:
			_pending_topup += need
			view.show_toast(tr("table_topup_pending"))
			popup.queue_free())
	else:
		topup.text = tr("table_rebuy")
		topup.disabled = true
	vbox.add_child(topup)
	var leave := GoldButton.make(tr("table_leave"), "danger", UIScale.HEAD)
	leave.custom_minimum_size = Vector2(0, 96)
	leave.pressed.connect(func() -> void:
		popup.queue_free()
		_on_back_pressed())
	vbox.add_child(leave)
	var close := GoldButton.make(tr("common_close"), "ghost", UIScale.BODY)
	close.custom_minimum_size = Vector2(0, 96)
	close.pressed.connect(popup.queue_free)
	vbox.add_child(close)


## —— 表情互动（R-6.4.3）——


func _on_emote_pressed() -> void:
	var parts := PokerStyle.modal(view, Vector2(800, 560), true)
	var popup: Control = parts[0]
	var panel: PanelContainer = parts[1]
	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 16)
	panel.add_child(vbox)
	vbox.add_child(PokerStyle.title_label(tr("shop_emotes"), UIScale.TITLE))
	var grid := GridContainer.new()
	grid.columns = 3
	grid.add_theme_constant_override("h_separation", 14)
	grid.add_theme_constant_override("v_separation", 14)
	vbox.add_child(grid)
	for item: Dictionary in GameData.shop_items():
		if item["type"] != "emote":
			continue
		var b := GoldButton.make("%s\n%s" % [
			item["icon"], GameData.format_chips(int(item["price"]))], "ghost", UIScale.LABEL)
		b.custom_minimum_size = Vector2(222, 150)
		b.pressed.connect(func() -> void:
			popup.queue_free()
			_throw_emote(String(item["id"]), String(item["icon"])))
		grid.add_child(b)
	var close := GoldButton.make(tr("common_close"), "ghost", UIScale.BODY)
	close.custom_minimum_size = Vector2(0, 92)
	close.pressed.connect(popup.queue_free)
	vbox.add_child(close)


func _throw_emote(item_id: String, icon: String) -> void:
	if not PlayerData.pay_emote(item_id):
		view.show_toast(tr("shop_not_enough_coins"))
		return
	var targets: Array = []
	for i in range(1, 6):
		if engine.state.seats[i].occupied:
			targets.append(i)
	if targets.is_empty():
		return
	var target: int = targets[_ui_rng.randi() % targets.size()]
	view.throw_emote(icon, hero_seat, target)
	# AI 概率性回应（5.6）
	if _ui_rng.randf() < 0.35:
		var emotes := ["😘", "🍅", "🎲", "🤣", "😭", "🔥"]
		var back_icon: String = emotes[_ui_rng.randi() % emotes.size()]
		get_tree().create_timer(1.5).timeout.connect(func() -> void:
			if is_instance_valid(view):
				view.throw_emote(back_icon, target, hero_seat))


## —— FTUE（7.6）——


## 教练卡（mockup 01 coached hand）：金发丝边卡片悬在行动区上方，
## 步骤徽章 + overline + 标题 + 正文；不压暗整桌，只挡误触。
func _maybe_show_ftue() -> void:
	if bool(SettingsManager.get_value("ftue_seen")):
		return
	var overlay := Control.new()
	overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	view.add_child(overlay)
	var scrim := ColorRect.new()
	scrim.set_anchors_preset(Control.PRESET_FULL_RECT)
	scrim.color = Color(0, 0, 0, 0.25)
	overlay.add_child(scrim)
	var blocker := Button.new()
	blocker.flat = true
	blocker.set_anchors_preset(Control.PRESET_FULL_RECT)
	PokerStyle.apply_button(blocker, "plain")
	overlay.add_child(blocker)

	var panel := PanelContainer.new()
	var box: StyleBox = PokerStyle.glass(Palette.RADIUS_FEATURE, Color(Palette.GOLD, 0.32))
	box.set_content_margin_all(40)
	panel.add_theme_stylebox_override("panel", box)
	panel.position = Vector2(44, 1290)
	panel.size = Vector2(992, 560)
	overlay.add_child(panel)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 16)
	panel.add_child(vbox)

	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 20)
	vbox.add_child(head)
	var badge := PanelContainer.new()
	var badge_box := StyleBoxFlat.new()
	badge_box.bg_color = Palette.GOLD
	badge_box.set_corner_radius_all(22)
	badge_box.anti_aliasing = true
	badge.add_theme_stylebox_override("panel", badge_box)
	badge.custom_minimum_size = Vector2(66, 66)
	var badge_label := PokerStyle.body_label("1", UIScale.LABEL, Palette.INK, PokerType.numeric())
	badge_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	badge.add_child(badge_label)
	head.add_child(badge)
	var overline := PokerStyle.overline_label("", Palette.GOLD)
	head.add_child(overline)

	var title := PokerStyle.body_label("", UIScale.HEAD, PokerStyle.IVORY)
	vbox.add_child(title)
	var label := PokerStyle.body_label("", UIScale.LABEL, Color("#9FB0A9"))
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.size_flags_vertical = Control.SIZE_EXPAND_FILL
	label.vertical_alignment = VERTICAL_ALIGNMENT_TOP
	vbox.add_child(label)

	var btn_row := HBoxContainer.new()
	btn_row.alignment = BoxContainer.ALIGNMENT_END
	btn_row.add_theme_constant_override("separation", 20)
	vbox.add_child(btn_row)
	# 整体可跳过（7.6）
	var skip := GoldButton.make(tr("ftue_skip"), "ghost", UIScale.BODY)
	skip.custom_minimum_size = Vector2(280, 112)
	btn_row.add_child(skip)
	var next := GoldButton.make(tr("ftue_next"), "gold", UIScale.BODY)
	next.custom_minimum_size = Vector2(320, 112)
	btn_row.add_child(next)
	skip.pressed.connect(func() -> void:
		overlay.queue_free()
		SettingsManager.set_value("ftue_seen", true))

	var steps := [
		["ftue_title_hole", "ftue_step_hole"],
		["ftue_title_community", "ftue_step_community"],
		["ftue_title_pot", "ftue_step_pot"],
		["ftue_title_actions", "ftue_step_actions"],
		["ftue_title_button", "ftue_step_button"],
	]
	var index := [0]
	var apply_step := func() -> void:
		var i: int = index[0]
		badge_label.text = str(i + 1)
		overline.text = tr("ftue_coach_overline").format({"n": i + 1, "total": steps.size()})
		title.text = tr(String(steps[i][0]))
		label.text = tr(String(steps[i][1]))
	apply_step.call()
	next.pressed.connect(func() -> void:
		index[0] += 1
		if index[0] >= steps.size():
			overlay.queue_free()
			SettingsManager.set_value("ftue_seen", true)
		else:
			apply_step.call())


## —— 回放（R-8.3：复用牌桌场景，倍速与单步）——


func _setup_replay(record: Dictionary) -> void:
	table_def = GameData.table_by_id(String(record["table_id"]))
	hero_seat = int(record["hero_seat"])
	engine = TableEngine.new(6)
	engine.state.sb_amount = int(record["sb"])
	engine.state.bb_amount = int(record["bb"])
	engine.state.table_level_id = String(record["table_id"])
	for info: Dictionary in record["seats"]:
		var seat := int(info["seat"])
		engine.sit_player(seat, String(info["name"]), int(info["stack"]),
			bool(info["is_ai"]), String(info.get("profile", "")))
		_seat_avatars[seat] = "avatar_01"
	# 使 start_hand 的按钮轮转恰好落在记录的按钮位
	var in_seats: Array = []
	for info: Dictionary in record["seats"]:
		in_seats.append(int(info["seat"]))
	in_seats.sort()
	var btn := int(record["button"])
	var prev: int = in_seats[(in_seats.find(btn) - 1 + in_seats.size()) % in_seats.size()]
	engine.state.button = prev
	# 回放重演发牌：恢复洗牌前 RNG state（R-8.1）
	engine.rng_deal.state = int(String(record["seed"]))
	engine.event_sink = _on_engine_event
	_replay_actions = record["actions"]
	_replay_index = 0
	_replay_paused = true
	_after_engine_ready()
	_build_replay_panel()
	engine.start_hand()


func _build_replay_panel() -> void:
	_replay_panel = PanelContainer.new()
	_replay_panel.add_theme_stylebox_override("panel", PokerStyle.glass(PokerStyle.RADIUS_PANEL))
	_replay_panel.position = Vector2(90, 1980)
	_replay_panel.size = Vector2(900, 130)
	view.add_child(_replay_panel)
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 16)
	_replay_panel.add_child(row)
	var play_btn := GoldButton.make("▶", "gold", UIScale.HEAD)
	play_btn.custom_minimum_size = Vector2(150, 100)
	play_btn.pressed.connect(func() -> void:
		_replay_paused = not _replay_paused
		play_btn.text = "⏸" if not _replay_paused else "▶")
	row.add_child(play_btn)
	var step_btn := GoldButton.make("⏭", "ghost", UIScale.HEAD)
	step_btn.custom_minimum_size = Vector2(150, 100)
	step_btn.pressed.connect(func() -> void: _replay_step())
	row.add_child(step_btn)
	for speed in [1.0, 2.0, 4.0]:
		var b := GoldButton.make("%d×" % int(speed), "ghost", UIScale.BODY)
		b.custom_minimum_size = Vector2(130, 100)
		b.pressed.connect(func() -> void: _replay_speed = speed)
		row.add_child(b)


func _process_replay(delta: float) -> void:
	if mode != MODE_REPLAY or _replay_paused:
		return
	_replay_timer += delta * _replay_speed
	if _replay_timer >= 1.0:
		_replay_timer = 0.0
		_replay_step()


func _replay_step() -> void:
	if _replay_index >= _replay_actions.size():
		return
	if queue.is_busy():
		return
	var entry: Array = _replay_actions[_replay_index]
	_replay_index += 1
	var seat := int(entry[0])
	var kind := String(entry[1])
	var bet_to := int(entry[2])
	var action := {"type": kind}
	if kind == "bet" or kind == "raise":
		action["amount"] = bet_to
	engine.apply_action(seat, action)


## —— 工具 ——


func _refresh_chips() -> void:
	var st := engine.state
	for i in view.seats:
		var seat_ui: SeatUI = view.seats[i]
		var s := st.seats[i]
		seat_ui.set_stack(s.stack)
		if i != hero_seat:
			seat_ui.set_bet(s.street_contrib)
	view.set_hero_bet(st.seats[hero_seat].street_contrib)
	# 有边池时分行显示（R-7.2.2）
	var any_allin := false
	for s in st.seats:
		if s.is_live() and s.all_in:
			any_allin = true
			break
	if any_allin and st.pot_total() > 0:
		var pots := PotManager.build_pots(st)
		if pots.size() > 1:
			var sides: Array = []
			for i in range(1, pots.size()):
				sides.append(int(pots[i]["amount"]))
			view.set_pot(int(pots[0]["amount"]), sides)
			return
	view.set_pot(st.pot_total())


func _current_board_codes() -> Array:
	return Card.codes_from_cards(engine.state.community)


func _update_hand_hint() -> void:
	# R-7.5.1 实时最佳牌型（可在设置关闭，7.5）
	if not bool(SettingsManager.get_value("show_hand_hint")):
		view.set_hand_hint("")
		return
	var hero := engine.state.seats[hero_seat]
	if hero.hole.is_empty() or not hero.in_hand:
		view.set_hand_hint("")
		return
	if engine.state.community.is_empty():
		view.set_hand_hint(AIPolicy.hand_class(Card.codes_from_cards(hero.hole)))
		return
	var cards: Array[Card] = []
	cards.append_array(hero.hole)
	cards.append_array(engine.state.community)
	if cards.size() < 5:
		return
	view.set_hand_hint(tr(HandEvaluator.evaluate(cards).name_key()))


func _seat_bubble(seat: int, text: String) -> void:
	var seat_ui: SeatUI = view.seats.get(seat)
	if seat_ui != null:
		seat_ui.show_bubble(text)
	if seat == hero_seat:
		pass  # 英雄动作也用席位气泡显示


func _card_pretty(code: String) -> String:
	return Card.from_code(code).display()
