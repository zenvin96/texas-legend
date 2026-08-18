extends Control
## 首启欢迎页（mockup 01 Onboarding「no signup wall」）：一对 A 的牌面 +
## 大标题 + 两条出路——「发我第一手牌」直接用默认买入坐进新手桌（教学在桌上做），
## 「我玩过」跳过教学直进大厅。只在首启出现一次（welcome_seen）。

const SIDE_MARGIN := 72.0
const CARD_SIZE := Vector2(210, 292)


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	_build_background()
	_build_cards()
	_build_copy()


## mockup 欢迎页底色：顶部呢面绿径向光衰减到近黑（#14453C → #0B1F1F → #0A0D12）
func _build_background() -> void:
	var bg := ColorRect.new()
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	bg.color = Palette.BG_SCREEN
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(bg)

	var glow := TextureRect.new()
	var glow_tex := GradientTexture2D.new()
	var g := Gradient.new()
	g.offsets = PackedFloat32Array([0.0, 0.5, 1.0])
	g.colors = PackedColorArray([
		Color("#14453C"), Color("#0B1F1F"), Color(Palette.BG_SCREEN, 0.0)])
	glow_tex.gradient = g
	glow_tex.fill = GradientTexture2D.FILL_RADIAL
	glow_tex.fill_from = Vector2(0.5, 0.08)
	glow_tex.fill_to = Vector2(0.5, 1.0)
	glow_tex.width = 512
	glow_tex.height = 512
	glow.texture = glow_tex
	glow.anchor_right = 1.0
	glow.anchor_bottom = 0.62
	glow.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	glow.stretch_mode = TextureRect.STRETCH_SCALE
	glow.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(glow)


## 一对 A（黑桃 + 红心），左右微旋、右张微沉（mockup 的开屏牌组）
func _build_cards() -> void:
	var wrap := Control.new()
	wrap.anchor_left = 0.5
	wrap.anchor_right = 0.5
	wrap.position = Vector2(0, 400)
	wrap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(wrap)

	for entry: Array in [["As", -120.0, 0.0, -9.0], ["Ah", 14.0, 18.0, 9.0]]:
		var card := PlayingCard.new()
		card.custom_minimum_size = CARD_SIZE
		card.size = CARD_SIZE
		card.static_display = true
		card.position = Vector2(float(entry[1]), float(entry[2]))
		card.rotation_degrees = float(entry[3])
		card.pivot_offset = CARD_SIZE / 2.0
		wrap.add_child(card)
		card.set_card(String(entry[0]))


func _build_copy() -> void:
	var box := VBoxContainer.new()
	box.anchor_left = 0.0
	box.anchor_right = 1.0
	box.anchor_top = 1.0
	box.anchor_bottom = 1.0
	box.offset_left = SIDE_MARGIN
	box.offset_right = -SIDE_MARGIN
	box.offset_top = -1210.0 - PokerStyle.safe_bottom()
	box.offset_bottom = -80.0 - PokerStyle.safe_bottom()
	box.add_theme_constant_override("separation", 28)
	add_child(box)

	# 文案贴着按钮走（mockup 底对齐）：弹性空档放在最上面
	var gap := Control.new()
	gap.size_flags_vertical = Control.SIZE_EXPAND_FILL
	box.add_child(gap)

	var headline := PokerStyle.body_label(
		tr("welcome_headline"), 89, PokerStyle.IVORY, PokerType.title())
	headline.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	box.add_child(headline)

	var body := PokerStyle.body_label(tr("welcome_body"), UIScale.HEAD, Color("#9FB0A9"))
	body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	box.add_child(body)

	var pre_cta_gap := Control.new()
	pre_cta_gap.custom_minimum_size = Vector2(0, 24)
	box.add_child(pre_cta_gap)

	var deal := GoldButton.make(tr("welcome_deal"), "gold", UIScale.HEAD)
	deal.custom_minimum_size = Vector2(0, Palette.ACTION_BUTTON_H)
	deal.pressed.connect(_on_deal_pressed)
	box.add_child(deal)

	var skip := GoldButton.make(tr("welcome_skip"), "ghost", UIScale.BODY)
	skip.custom_minimum_size = Vector2(0, Palette.ACTION_BUTTON_H)
	skip.pressed.connect(_on_skip_pressed)
	box.add_child(skip)

	var disclaimer := PokerStyle.body_label(
		tr("disclaimer_short"), UIScale.MICRO, Palette.TEXT_OFF)
	disclaimer.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	disclaimer.autowrap_mode = TextServer.AUTOWRAP_WORD
	box.add_child(disclaimer)


## 「发我第一手牌」：最低档桌 + 默认 100BB 买入，直接坐下；教学卡在桌上出现（FTUE）
func _on_deal_pressed() -> void:
	AudioManager.play_sfx("button")
	SettingsManager.set_value("welcome_seen", true)
	var tables := GameData.tables()
	if tables.is_empty():
		SceneRouter.goto("lobby")
		return
	var level: Dictionary = tables[0]
	var bb := int(level["bb"])
	var buy_min := int(level["buy_in_min"])
	if PlayerData.balance < buy_min:
		SceneRouter.goto("lobby")
		return
	var amount := clampi(100 * bb, buy_min, mini(int(level["buy_in_max"]), PlayerData.balance))
	SceneRouter.goto("table", {
		"table_id": String(level["id"]), "buy_in": amount, "auto_topup": false})


## 「我玩过」：跳过桌上教学（mockup 的 skip 语义），直进大厅
func _on_skip_pressed() -> void:
	AudioManager.play_sfx("button")
	SettingsManager.set_value("welcome_seen", true)
	SettingsManager.set_value("ftue_seen", true)
	SceneRouter.goto("lobby")
