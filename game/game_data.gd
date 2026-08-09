class_name GameData
extends RefCounted
## data/*.json 的统一载入与缓存（10.7：数值/配置一律外置）。

static var _cache: Dictionary = {}


static func _load(path: String) -> Dictionary:
	if not _cache.has(path):
		var text := FileAccess.get_file_as_string(path)
		var parsed = JSON.parse_string(text)
		_cache[path] = parsed if parsed is Dictionary else {}
	return _cache[path]


static func economy() -> Dictionary:
	return _load("res://data/economy.json")


static func tables() -> Array:
	return _load("res://data/tables.json")["levels"]


static func table_by_id(id: String) -> Dictionary:
	for t: Dictionary in tables():
		if t["id"] == id:
			return t
	return {}


static func achievements() -> Array:
	return _load("res://data/achievements.json")["achievements"]


static func shop_items() -> Array:
	return _load("res://data/shop.json")["items"]


static func shop_item(id: String) -> Dictionary:
	for item: Dictionary in shop_items():
		if item["id"] == id:
			return item
	return {}


static func ai_profiles() -> Dictionary:
	return _load("res://data/ai_profiles.json")


## 金额 K/M/B 缩写（R-7.3.6 / R-12.4）
static func format_chips(amount: int) -> String:
	var negative := amount < 0
	var n := absi(amount)
	var text: String
	if n >= 1_000_000_000:
		text = "%.1fB" % (n / 1_000_000_000.0)
	elif n >= 1_000_000:
		text = "%.1fM" % (n / 1_000_000.0)
	elif n >= 10_000:
		text = "%.1fK" % (n / 1_000.0)
	else:
		text = str(n)
	text = text.replace(".0K", "K").replace(".0M", "M").replace(".0B", "B")
	return ("-" + text) if negative else text


## 精确千分位（结算页，R-12.4）
static func format_chips_exact(amount: int) -> String:
	var negative := amount < 0
	var s := str(absi(amount))
	var out := ""
	var count := 0
	for i in range(s.length() - 1, -1, -1):
		out = s[i] + out
		count += 1
		if count % 3 == 0 and i > 0:
			out = "," + out
	return ("-" + out) if negative else out
