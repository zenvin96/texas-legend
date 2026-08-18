class_name Palette
extends RefCounted
## 设计令牌（Godot Handoff Spec v1 §1/§3/§4/§5 的数据化）。
## 唯一的颜色/几何权威：PokerStyle、poker_theme.tres、TableFelt 都从这里取值。
## 动效节奏（§9）在 PokerMotion；字形（§2）在 PokerType/UIScale。
##
## 规格按 390×844 设计画布书写；本项目画布是 1080×2340（同为 19.5:9），
## 换算系数 DP = 1080/390 ≈ 2.769。下方几何常量都已换算成画布 px，
## 注释里保留规格原值（design px）。

## —— §1 颜色令牌 ——
const BG_DEEP := Color("#07090D")  ## 全局最底层
const BG_SCREEN := Color("#0A0D12")  ## 大厅/商店/资料等页面底
const BG_TABLE := Color("#0A0F14")  ## 牌桌页底
const PANEL := Color("#111823")  ## 卡片、列表行、统计块
const PANEL_ALT := Color("#141B25")  ## 余额药丸、筛选 chip
const NAV_BAR := Color("#0C1117")  ## 底部导航
const FELT_HI := Color("#16564A")  ## 呢面径向渐变 0%
const FELT_MID := Color("#0E3A34")  ## 呢面径向渐变 46%
const FELT_LO := Color("#082421")  ## 呢面径向渐变 100%
const RIM := Color("#171E26")  ## 桌沿围栏
const GOLD := Color("#E3B23C")  ## 主 CTA、底池筹码、激活页签
const GOLD_LO := Color("#B98A1E")  ## CTA 渐变收尾
const GOLD_TEXT := Color("#F3CB6B")  ## 深底上的金额文字
const MINT := Color("#3ED598")  ## 英雄筹码、正收益、live
const VIOLET := Color("#A078FF")  ## 锦标赛识别色（预留）
const FELT_MTT := Color("#263061")  ## MTT 呢面渐变 0%（预留）
const DANGER := Color("#E5484D")  ## 弃牌、All-in 确认、亏损
const DANGER_TEXT := Color("#F2777A")  ## 弃牌文字、负数金额
const TEXT := Color("#E8EDF3")  ## 主文字
const TEXT_DIM := Color("#C6D0DB")  ## 次级文字
const TEXT_MUTE := Color("#8894A5")  ## 标签、元信息
const TEXT_OFF := Color("#6B7684")  ## 未激活页签、已弃牌筹码
const CARD_FACE := Color("#FDFDFB")  ## 牌面
const CARD_FACE_EDGE := Color("#E6E7E2")  ## 牌面渐变收尾（mockup）
const CARD_RED := Color("#C0272D")  ## 红心、方块
const CARD_BLACK := Color("#15181C")  ## 黑桃、梅花

## 金底 CTA 上的深墨字（mockup #1A1408）；金色按钮唯一的字色
const INK := Color("#1A1408")
## 席位头像底（mockup initials tile 的板岩渐变取中值）
const AVATAR_BG := Color("#74899C")

## —— 设计画布换算 ——
const DP := 1080.0 / 390.0


static func dp(design_px: float) -> float:
	return design_px * DP


## 白色发丝边框：mockup 的边框语言是 rgba(255,255,255,α)，金边只留给 CTA/底池
static func hairline(alpha: float = 0.08) -> Color:
	return Color(1, 1, 1, alpha)


## —— §3 圆角 / 间距 / 热区（画布 px；括号内为规格 design px）——
const RADIUS_FEATURE := 55  ## 特性卡/弹层（20–22）
const RADIUS_ROW := 42  ## 列表行/普通卡片（15）
const RADIUS_BUTTON := 44  ## 按钮（16）
const RADIUS_CHIP := 30  ## chip/页签（11）
const RADIUS_PLATE := 25  ## 席位名牌（9）
const ACTION_BUTTON_H := 161  ## 行动三键高（58，永不缩小）
const PRESET_BUTTON_H := 116  ## 快捷档按钮高（42）
const NAV_H := 210  ## 底部导航高（76）
const MIN_HIT := 155  ## 最小热区（56×56）
const SCREEN_PAD := 50  ## 页面左右留白（18）
const TABLE_PAD := 17  ## 牌桌左右留白（6）
const HAIRLINE_W := 3  ## 1px 设计发丝线

## —— §4 桌面几何（竖屏）——
const FELT_ASPECT := 1.44  ## 高:宽
const FELT_RIM_W := 25.0  ## 围栏 9px 设计
const FELT_HAIRLINE_INSET := 39.0  ## 金发丝线距围栏 14px 设计
const FELT_GRADIENT_CENTER := Vector2(0.5, 0.34)
const FELT_GRADIENT_MID_STOP := 0.46
const POT_ANCHOR_PORTRAIT := Vector2(0.50, 0.42)
const POT_ANCHOR_LANDSCAPE := Vector2(0.38, 0.42)

## —— §5 席位锚点（9 人桌，anchor 归一化，seat 0 = 英雄，底部居中不入表）——
## 当前产品是 6 人桌（PRD 7.2），落位用 TableScene.SEAT_POSITIONS 的调优值；
## 此表为规格数据，供 9 人桌/横屏扩展时直接取用。
const SEATS_PORTRAIT_9: Array[Vector2] = [
	Vector2(0.11, 0.63), Vector2(0.07, 0.42), Vector2(0.17, 0.22), Vector2(0.39, 0.12),
	Vector2(0.61, 0.12), Vector2(0.83, 0.22), Vector2(0.93, 0.42), Vector2(0.89, 0.63),
]
const SEATS_LANDSCAPE_9: Array[Vector2] = [
	Vector2(0.10, 0.70), Vector2(0.04, 0.40), Vector2(0.13, 0.14), Vector2(0.29, 0.08),
	Vector2(0.47, 0.08), Vector2(0.63, 0.14), Vector2(0.72, 0.40), Vector2(0.66, 0.70),
]
## 下注筹码堆落在「席位→底池」向量 38% 处
const BET_VECTOR_RATIO := 0.38
## 程序化排座的备选椭圆（绕底池中心）
const SEAT_RING_RADIUS := Vector2(0.44, 0.29)
