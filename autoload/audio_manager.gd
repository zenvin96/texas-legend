extends Node
## 音频管理（第 9 章）。音效缺失时静默降级（美术/音频三步走策略 9.3：不阻塞里程碑）。
## 触觉反馈（9.2）也在此统一出口。

const SFX_DIR := "res://assets/audio/sfx/"
const BGM_DIR := "res://assets/audio/bgm/"
const SFX_PLAYERS := 8

var _sfx_players: Array[AudioStreamPlayer] = []
var _bgm_player: AudioStreamPlayer
var _next_sfx := 0
var _stream_cache: Dictionary = {}


func _ready() -> void:
	for i in SFX_PLAYERS:
		var p := AudioStreamPlayer.new()
		p.bus = "Master"
		add_child(p)
		_sfx_players.append(p)
	_bgm_player = AudioStreamPlayer.new()
	_bgm_player.bus = "Master"
	add_child(_bgm_player)
	SettingsManager.setting_changed.connect(_on_setting_changed)


## 音效清单见 9.1：deal/chips_in/chips_collect/check/fold/all_in/flip/reveal/
## win_small/win_big/tick/button/level_up/daily
func play_sfx(name: String) -> void:
	var stream := _load_stream(SFX_DIR + name + ".ogg")
	if stream == null:
		return
	var p := _sfx_players[_next_sfx]
	_next_sfx = (_next_sfx + 1) % SFX_PLAYERS
	p.stream = stream
	p.volume_db = linear_to_db(clampf(float(SettingsManager.get_value("sfx_volume")), 0.0, 1.0))
	p.play()


func play_bgm(name: String) -> void:
	var stream := _load_stream(BGM_DIR + name + ".ogg")
	if stream == null:
		_bgm_player.stop()
		return
	if _bgm_player.stream == stream and _bgm_player.playing:
		return
	_bgm_player.stream = stream
	if stream is AudioStreamOggVorbis:
		stream.loop = true
	_bgm_player.volume_db = linear_to_db(clampf(float(SettingsManager.get_value("bgm_volume")), 0.0, 1.0))
	_bgm_player.play()


func stop_bgm() -> void:
	_bgm_player.stop()


## 触觉反馈点位（9.2）：light=轻 / medium=中 / heavy=重
## iOS 上能力受限，接受降级（Input.vibrate_handheld）
func haptic(strength: String) -> void:
	if not bool(SettingsManager.get_value("haptics_enabled")):
		return
	match strength:
		"light":
			Input.vibrate_handheld(20)
		"medium":
			Input.vibrate_handheld(60)
		"heavy":
			Input.vibrate_handheld(150)


func _load_stream(path: String) -> AudioStream:
	if _stream_cache.has(path):
		return _stream_cache[path]
	var stream: AudioStream = null
	if ResourceLoader.exists(path):
		stream = load(path)
	_stream_cache[path] = stream  # 缺失也缓存，避免反复探测
	return stream


func _on_setting_changed(key: String, value) -> void:
	if key == "bgm_volume":
		_bgm_player.volume_db = linear_to_db(clampf(float(value), 0.0, 1.0))
		if float(value) <= 0.001:
			_bgm_player.stop()
