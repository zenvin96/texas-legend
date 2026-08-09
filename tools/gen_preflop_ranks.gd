extends SceneTree
## 生成 169 类起手牌百分位表（R-5.3.1 查表制的数据源）。
## 方法：每类取代表牌，对随机单一对手 + 随机公共牌做蒙特卡洛，
## 按胜率排序后输出百分位到 data/preflop_ranks.json。
## 运行：godot --headless --path . --script res://tools/gen_preflop_ranks.gd
## （一次性工具；结果已入库，调整模拟次数后可重跑）

const ITERATIONS := 3000


func _initialize() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 424242

	var classes := _all_hand_classes()
	print("模拟 %d 类起手牌 × %d 次..." % [classes.size(), ITERATIONS])
	var equities := {}
	var done := 0
	for cls: Dictionary in classes:
		equities[cls["name"]] = _simulate(cls, rng)
		done += 1
		if done % 20 == 0:
			print("  %d/169..." % done)

	# 按胜率降序 → 百分位（0.0 最强）
	var names: Array = equities.keys()
	names.sort_custom(func(a: String, b: String) -> bool: return equities[a] > equities[b])
	var percentiles := {}
	for i in names.size():
		percentiles[names[i]] = snappedf(float(i) / float(names.size() - 1), 0.001)

	var out := {
		"_comment": "169 类起手牌百分位（0=最强）。由 gen_preflop_ranks.gd 生成，胜率=对单一随机对手的蒙特卡洛。",
		"iterations": ITERATIONS,
		"equity_vs_random": equities,
		"percentiles": percentiles,
	}
	var f := FileAccess.open("res://data/preflop_ranks.json", FileAccess.WRITE)
	f.store_string(JSON.stringify(out, "  ", false))
	f.close()
	print("已写入 data/preflop_ranks.json（前 10：%s）" % str(names.slice(0, 10)))
	quit(0)


func _all_hand_classes() -> Array:
	var out: Array = []
	for hi in range(14, 1, -1):
		for lo in range(hi, 1, -1):
			if hi == lo:
				out.append({"name": Card.RANK_CODES[hi] + Card.RANK_CODES[lo],
					"c1": Card.new(hi, 0), "c2": Card.new(lo, 1)})
			else:
				out.append({"name": Card.RANK_CODES[hi] + Card.RANK_CODES[lo] + "s",
					"c1": Card.new(hi, 0), "c2": Card.new(lo, 0)})
				out.append({"name": Card.RANK_CODES[hi] + Card.RANK_CODES[lo] + "o",
					"c1": Card.new(hi, 0), "c2": Card.new(lo, 1)})
	return out


func _simulate(cls: Dictionary, rng: RandomNumberGenerator) -> float:
	var hero1: Card = cls["c1"]
	var hero2: Card = cls["c2"]
	var score := 0.0
	for i in ITERATIONS:
		# 建牌堆并移除英雄牌
		var pool: Array[Card] = []
		for s in 4:
			for r in range(2, 15):
				if (r == hero1.rank and s == hero1.suit) or (r == hero2.rank and s == hero2.suit):
					continue
				pool.append(Card.new(r, s))
		# 部分 Fisher–Yates：只需要前 7 张（对手 2 + 公共 5）
		for k in 7:
			var j := rng.randi_range(k, pool.size() - 1)
			var tmp := pool[k]
			pool[k] = pool[j]
			pool[j] = tmp
		var board: Array[Card] = [pool[2], pool[3], pool[4], pool[5], pool[6]]
		var hero: Array[Card] = [hero1, hero2]
		hero.append_array(board)
		var vill: Array[Card] = [pool[0], pool[1]]
		vill.append_array(board)
		var cmp := HandEvaluator.evaluate(hero).compare_to(HandEvaluator.evaluate(vill))
		if cmp > 0:
			score += 1.0
		elif cmp == 0:
			score += 0.5
	return snappedf(score / float(ITERATIONS), 0.0001)
