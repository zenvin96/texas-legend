class_name SaveIO
extends RefCounted
## 存档读写基础设施（R-10.4）：原子写 + .bak 回退 + 轻量 checksum。
## JSON 明文（R-10.4.1 学习可读性优先）；不承诺防作弊（R-10.4.4）。

const SAVE_DIR := "user://save"
const CHECKSUM_SALT := "pocket-holdem-v1"  # 防手滑改坏档，非安全措施


static func ensure_dir() -> void:
	DirAccess.make_dir_recursive_absolute(SAVE_DIR)


## 原子写（R-10.4.3）：临时文件 → rename 覆盖；保留上一版 .bak
static func write_json(filename: String, data: Dictionary) -> bool:
	ensure_dir()
	var path := SAVE_DIR.path_join(filename)
	var payload := {"checksum": _checksum(data), "data": data}
	var text := JSON.stringify(payload, "\t", false)
	var tmp_path := path + ".tmp"
	var f := FileAccess.open(tmp_path, FileAccess.WRITE)
	if f == null:
		push_error("存档写入失败: %s" % tmp_path)
		return false
	f.store_string(text)
	f.close()
	var dir := DirAccess.open(SAVE_DIR)
	if FileAccess.file_exists(path):
		dir.copy(path, path + ".bak")
	var err := dir.rename(tmp_path, path)
	return err == OK


## 读取：解析失败或 checksum 不符 → 自动回退 .bak（11.4）
## 返回 {ok, data, recovered_from_bak}；两者皆坏 → ok=false（调用方重置默认并告知）
static func read_json(filename: String) -> Dictionary:
	var path := SAVE_DIR.path_join(filename)
	var primary := _try_read(path)
	if primary["ok"]:
		return {"ok": true, "data": primary["data"], "recovered_from_bak": false}
	var backup := _try_read(path + ".bak")
	if backup["ok"]:
		print("SaveIO: 主存档损坏，已从 .bak 恢复 → %s" % filename)
		return {"ok": true, "data": backup["data"], "recovered_from_bak": true}
	return {"ok": false, "data": {}, "recovered_from_bak": false}


static func file_exists(filename: String) -> bool:
	return FileAccess.file_exists(SAVE_DIR.path_join(filename))


static func delete_file(filename: String) -> void:
	if file_exists(filename):
		DirAccess.open(SAVE_DIR).remove(filename)


## 追加一行 JSONL 并裁剪到 max_lines（history.jsonl，R-8.2 滚动 100 手）
static func append_jsonl(filename: String, record: Dictionary, max_lines: int) -> void:
	ensure_dir()
	var path := SAVE_DIR.path_join(filename)
	var lines: Array = []
	if FileAccess.file_exists(path):
		var existing := FileAccess.get_file_as_string(path)
		for line in existing.split("\n"):
			if line.strip_edges() != "":
				lines.append(line)
	lines.append(JSON.stringify(record, "", false))
	while lines.size() > max_lines:
		lines.pop_front()
	var f := FileAccess.open(path, FileAccess.WRITE)
	f.store_string("\n".join(lines))
	f.close()


static func read_jsonl(filename: String) -> Array:
	var path := SAVE_DIR.path_join(filename)
	var out: Array = []
	if not FileAccess.file_exists(path):
		return out
	for line in FileAccess.get_file_as_string(path).split("\n"):
		if line.strip_edges() == "":
			continue
		var json := JSON.new()
		if json.parse(line) == OK and json.data is Dictionary:
			out.append(json.data)
	return out


static func _try_read(path: String) -> Dictionary:
	if not FileAccess.file_exists(path):
		return {"ok": false, "data": {}}
	var text := FileAccess.get_file_as_string(path)
	# 用 JSON 实例解析：损坏文件不打印引擎错误（损坏是预期内场景，走 .bak 回退）
	var json := JSON.new()
	if json.parse(text) != OK or not json.data is Dictionary:
		return {"ok": false, "data": {}}
	var parsed: Dictionary = json.data
	# 兼容无 checksum 包装的裸数据（迁移前老档）
	if not parsed.has("checksum") or not parsed.has("data"):
		return {"ok": true, "data": TableEngine.normalize_json_numbers(parsed)}
	# 归一化后再比对与返回：JSON 往返会把 int 变 float，否则校验永远失败
	var data: Dictionary = TableEngine.normalize_json_numbers(parsed["data"])
	if parsed["checksum"] != _checksum(data):
		print("SaveIO: checksum 不符，尝试回退 → %s" % path)
		return {"ok": false, "data": {}}
	return {"ok": true, "data": data}


static func _checksum(data: Dictionary) -> String:
	# 写入侧数据为原生 int，读取侧为归一化后的 int——两侧字符串一致
	var canonical: String = JSON.stringify(TableEngine.normalize_json_numbers(data), "", false)
	return (canonical + CHECKSUM_SALT).sha256_text().substr(0, 16)
