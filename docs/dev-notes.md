# 开发决策记录（PRD「活文档」义务的落点）

> PRD 要求：开发中的每次规则简化、数值调整、范围变更都应回写文档（PRD 尾注）。
> 涉及 3.10 登记表口径的在此登记，待回写 PRD 正式修订版。

## D-1 · 「同桌不重复原型」与难度带的冲突取舍

R-5.2.1 要求同桌不重复原型；R-5.4.1 的难度带（如新手桌「Station+Nit 为主」）在 5 个 AI
座位下必然要求原型重复。**取舍：难度带优先**——`data/tables.json` 的 `ai_archetypes`
允许重复原型，但同桌实例昵称/头像/±10% 参数抖动各不相同，保证观感差异。
待 PRD 修订 R-5.2.1 措辞为「同桌不重复『实例身份』」。

## D-2 · 快照恢复后 AI 个体抖动重新采样

R-3.9.2 的逐事件一致性（TC-D8）在 **Core 层**严格成立（引擎状态 + RNG state 完整序列化）。
表现层恢复会话时，AI 的个体参数抖动（R-5.2.1）按原型重新采样——策略参数与中断前
可能有 ±10% 内的差异。原因：抖动后的 profile 不在快照内。影响：单机体验无感知；
不影响 Core 确定性。若需严格一致，将实例化 profile 写入快照 wrapper 即可（TODO，P2）。

## D-3 · 短 all-in 开局 bet（< 1BB）的后续加注基准

PRD 未明确规定（R-3.5.6 只写了 raise 场景）。采用 TDA 同源口径：
短 all-in bet 不改变本街完整增量基准（保持 1BB），后续加注最小到
`短bet额 + 1BB`；已过牌者面对短 bet 不能加注（与 R-3.5.6 的「已行动者不重开」一致）。
测试覆盖：见 `test_betting.gd`。

## D-4 · 摊牌 UI 亮牌口径（R-3.7.2 细化）

事件流含全部摊牌者底牌（引擎义务）。UI 显示：**赢家必亮 + 首个应亮者必亮 +
英雄必亮**；其余输家默认盖牌，历史/回放中可查全部。run out 场景全部亮（R-3.4.6）。

## D-5 · 每日奖励「今天」的口径

以 Unix 天（UTC 日界）判定连续性，非本地时区午夜。宽容策略（R-6.1.6 / OQ-5）下
差异无害；若试玩反馈在意「午夜刷新」，改为本地时区日界（只动 `daily_status`）。

## D-6 · 审查工作流发现并修复的 Core 缺陷（2026-08-09）

1. 盲注致他人 all-in 时唯一可行动玩家被跳过（`_begin_preflop` 缺「注已平」检查）；
2. 畸形 `amount`（null/Array/字符串/小数）导致脚本错误而非拒绝；
3. 弃牌/离桌者为最高投入时边池出现零资格层（除零）；
4. 未被跟注退回可能退给已弃牌者（违反 R-3.9.1）；
5. 快照 JSON 往返 int→float 导致 TC-D8 对拍失败；
6. `test_table_special.gd` 被 GUT 静默跳过（类型推断 warning-as-error）——
   **教训：CI 必须断言测试文件数量**，GUT 的 Warning 行不能忽略。
7. 二轮审查（opus/sonnet）：R-3.4.3(a) 未被独立判定——对手全 all-in 且注已平时，
   唯一可行动玩家仍被请求行动（fold 白送整池 / 可向死池下注，随机对局约 2~6% 手命中）。
   修复：`advance_after_action` 与 `leave_mid_hand` 在 `_round_settled`（即 (b)）之前
   先独立判定 (a)。

## D-7 · 裁决：弃牌者永不获得退回（两轮审查结论冲突的裁定）

一轮审查确认「退回给弃牌 SB」是 bug（弃牌投入留池归赢家）；二轮某验证者反过来主张
「短码 all-in 者 fold 赢池不得超过自身风险额，超出部分应退给弃牌者」。
**裁定：维持一轮口径**——按 Robert's Rules / TDA 惯例：弃牌即放弃对底池的一切权利；
all-in 的「按投入封顶」只在**摊牌分池**时生效（R-3.6.1），fold 赢池（R-3.4.5）收取全部底池。
回归测试 `test_fold_wins_take_entire_pot_no_refund_to_folder` 固化该口径。

## D-8 · 最终覆盖度审计后的取舍登记（2026-08-09）

已修复：结算页补齐 XP/连胜、text_scale 全局生效（UIScale.s）、历史时间本地时区、
牌桌菜单入口 + 手动补码（上限 200BB、两手之间生效）、升级/成就 toast 延迟到本手结束 +
level_up 音效、FTUE 整体跳过、7.5 信息辅助双开关、daily/snapshot 的 save_version、
player_id 占位（R-6.3.3）、边池分行显示、牌桌待机降帧（R-15.5）。

有意延后（不阻塞发布）：
- OQ-3「本桌风云榜」（AI 混排）：P1 可选增强，M5 试玩反馈后决定；
- R-13.3 应用内 debug 面板：以 `tools/sim_runner.gd` CLI 报表替代（release 天然不含）；
- R-10.2.2 子场景独立 .tscn 化：当前程序化构建（占位美术阶段合理），
  美术替换期（CC0 素材导入时）再拆分为可预览场景；
- 筹码飞入/收池 Tween 动画：M5「动画打磨」项，动画队列时序已就绪。

## D-9 · Claude Design 交接规格落地：全程序化视觉系统（2026-08-17）

设计源：claude.ai/design 项目「Godot Handoff Spec.dc.html」（含 mockup
「Poker App UIUX v1」）。本轮把此前 codex 生成的图片素材（assets/generated/
写实头像/背景/桌布 + Pillow 九宫格皮肤 + 翡翠卡背）**全部移除**，视觉改为与
Claude Design mockup 一致的纯程序化语言，`tools/gen_ui_assets.py` 与
`tools/gen_art_assets.py` 一并删除。

### 落点映射（规格章节 → 代码）

- §1 颜色 25 个令牌 → `game/ui/palette.gd`（唯一权威）；`PokerStyle` 旧常量名
  保留为别名（BG_DEEP/GOLD/TEAL/CORAL…），60+ 调用点零改动换色。
- §2 字形 → 保留 NotoSansSC（中文界面必须内置，规格的 Sora 无 CJK 字形，属
  有意偏离）；`PokerType.numeric()` 补上 `tnum` 等宽数字（规格硬性要求）。
  字号沿用 UIScale 的可访问性标定（低于 32 设计 px 在真机不可读，见 UIScale 头注）。
- §3 几何 → `Palette.RADIUS_*/ACTION_BUTTON_H/...`（已按 1080/390≈2.769 换算）；
  行动三键提到 161px（58 设计 px，「永不缩小」），BetRaise stretch 1.15（§6）。
- §4 桌面 → `game/ui/table_felt.gd`：围栏 + 径向渐变呢面（GradientTexture2D +
  clip_children 裁圆角，与 PlayingCard 同招）+ 内晕影 + 金发丝线。桌布主题
  （R-6.4）直接换渐变基色；默认 theme_green 换成规格 felt/rim 值。
- §5 九人桌锚点/横屏表 → `Palette.SEATS_*_9` 数据常量。当前产品是 6 人竖屏
  （PRD 7.2），实际落位仍用 TableScene.SEAT_POSITIONS 调优值。
- §6 场景拆分 → 与既有结构对映：Card=PlayingCard、Seat=SeatUI、
  ActionBar=ActionPanel、PokerTable=TableScene、ListRow=GoldPanel+行组件；
  不为改名而改名。
- §8 工程设置 → 有意偏离：画布维持 1080×2340（同 19.5:9，全部坐标已按此授权；
  换 390×844 是纯搬迁风险）；渲染器维持 mobile（iOS 实测过，gl_compatibility
  是 Android 覆盖面决策，导出期再定）；竖屏单机不做 sensor 双场景。
- §9 动效 → `PokerMotion` 常量表（DEAL 0.32/错峰 0.04、FLIP 0.26、
  BET_CHIPS 0.22、POT_COLLECT 0.38、呼吸 2s、弃牌 160ms→α0.36、面板 180ms），
  TableScene/SeatUI/ActionPanel 调用点全部对齐。
- §10 素材清单 → 全部以 mockup 同款基元代替（规格自己也标注 mockup 是字形
  占位）：图标=字形/emoji（`PokerSkin.ICON_GLYPHS`）、筹码=程序圆盘（虚线沿）、
  头像=板岩圆角方块 + emoji、卡背=主题色深底 + 发丝内衬 + 中央花色。

### mockup 设计语言备忘（后续新界面照此写）

深底 #0A0D12 + 顶部径向微光；面板一律 #111823 + 白 8% 发丝边（无金边无玻璃）；
金色只给主 CTA（金底墨字）/底池/金额；薄荷绿=我方/正向/进行中；红只给危险；
激活页签=实底金；导航活跃=图标文字变金，不画按钮底。滑条把手是主题里的
GradientTexture2D（白盘金环），不再有 PNG。

验证：GUT 71 用例全绿；10 场景 headless 冒烟通过；截图目验 8 页。

### D-9 补：二轮 1:1 版式还原（2026-08-18）

首轮只换了配色，字号/间距/字重仍是旧的「17pt 正文」大字系，观感偏糙。二轮按
mockup 原值 1:1 收紧：

- **字号阶梯重定**（UIScale）：9/10/11/12/13/14/15/17/20/40/44px 设计值 ×2.769，
  新增 MONEY(15px)/STAT(20px)/OVERLINE(9px) 三档。原「32 以下不可读」的底线
  让位给设计稿密度；可访问性靠设置页「大字号」text_scale 兜底。
- **字重收轻**（PokerType）：470/560/620/700 对应 Sora 400/500/600/700 观感，
  display/title 取消放大字距；新增 overline()（+3 字距）。
- **GradientStyleBox**（新，game/ui/gradient_style_box.gd）：顶点色线性渐变的
  圆角 StyleBox（线性渐变是位置线性函数，三角插值精确还原）。承载 mockup 的
  金 CTA 渐变（160deg gold→gold_lo）、头像板岩/金渐变（145deg）、featured 卡
  渐变（emerald_panel）。牌面另用裁剪 + GradientTexture2D（170deg 白→#E6E7E2）。
- **间距**：屏侧 50（18px 设计），内容宽 1040→980；行距 22；导航 210 高；
  CTA 144 高（52px）/次级 122（44px）；页头返回块 100（36px）。
- **牌桌 1:1**：顶栏去面板（13px 标题 + 10px 元信息）；席位名牌收紧
  （名 10px / 筹码 11px + 小金点）；**英雄换 mockup 横向药丸**
  （SeatUI.hero_mode：金渐变头像 + 薄荷筹码 + 计时横条替代圆弧倒计时，
  行动中薄荷描边呼吸）；庄家钮贴头像右下角；筹码飞行锚点改按席位实际
  尺寸（_seat_chip_anchor），两种形态通用。
- 余额药丸统一为「overline 标签 + 15px 等宽金额」（大厅/商店）。

验证：GUT 71 全绿、10 场景冒烟、截图目验 7 页。

### D-9 补 2：质量修复阶段 0–3 执行记录（2026-08-18 凌晨，定时任务）

- 阶段0：screenshot.gd 支持离屏 SubViewport 定分辨率（1080x2340 主基准 /
  1170x2532 设备档，size_2d_override 复刻 canvas_items 拉伸口径）；大厅新增
  close_popups() 供截底色。顺手修掉 TableLevelCard 里迷你 TableFelt 缩小后
  糊成黑圈的问题（CTA 直接坐卡面渐变，mockup 语言）。
- 阶段1：接入 Sora 可变字体（OFL，已登记 licenses.md），PokerType 与主题
  兜底字体改「Sora 拉丁/数字 → NotoSansSC 中文」fallbacks 链；普通标题移除
  硬偏移阴影（只留品牌大字）。
- 阶段2：GradientStyleBox v2——AA 裙边（1.2px 渐隐环带）、渐变投影改未裁
  圆角矩形（CSS 口径）、内贴边框、双环渐隐软阴影（with_shadow）；桌面围栏
  换软阴影渐变盒，呢面渐变提到 1024×2048 采样并叠 FastNoiseLite 织物噪点，
  晕影 512；页面微光 512；corner_detail 24；开 msaa_2d=2×。
- 阶段3：glass() 开 border_blend；新增 PokerStyle.inset()（无边框内嵌面）；
  商店价格条、每日奖励未来日签去描边——「边框只属于 section 与可交互件」。
- 阶段4（牌桌整屏重构图，XL）按计划暂缓，等用户裁决。
- 验证：GUT 71 全绿；10 场景冒烟；1080 基线截图目验（大厅/商店/牌桌）。

### D-9 补 3：阶段 4 整屏重构图（2026-08-18）

- 牌桌按 mockup 百分比重排：region（顶栏下~行动区上）内席位五点
  (12,58)(20,26)(50,13)(80,26)(88,58)%、底池+公共牌落中带（44%）、呢面
  inset 34/4/96 设计 px（TABLE_RECT 33,244,1014,1390），中央空洞消除。
- 行动区与三处底部导航改「锚定屏幕底部 + safe_bottom」（20:9 机型多出的
  高度给内容）；新增 PokerStyle.safe_bottom()。
- 导航 7→4（mockup 模式）：大厅/商店/资料 + 「更多」底部抽屉
  （成就/排行/历史/设置，PageShell.anchor_nav_bottom 统一落位；
  新文案键 nav_more——改 strings.csv 后先 --import）。
- 插曲：animation_queue.gd:63 行首被误敲入乱码「句yhngb」（外部编辑器误触，
  非本轮改动），GUT 静默跳过该测试文件级联 3 红——D-6 的「断言测试文件数」
  教训再次生效；已修复，71 用例回绿。
- 验证：GUT 71 全绿、10 场景冒烟、1080 截图目验（牌桌构图/大厅导航）。

### D-9 补 4：边框毛边修复（2026-08-18）

毛边 = 三层软化叠加：① glass() 的 border_blend 把 3px 发丝线晕成渐变带（主因，
该属性只适合粗边框）；② GradientStyleBox 的外扩 AA 裙边与描边 polyline 自带
羽化叠成 2–3px 光晕；③ 调试窗口 540 宽（0.5×）时全部线条再落半像素（真机无此层）。
修法：撤 border_blend；渐变盒有描边时不再画 AA 裙边。放大取证与验证见
scratchpad zoom_* 截图流程——以后查边缘质量就用「1080 截图 + PIL 裁剪放大」。

## D-10 · 「Poker App UIUX」v2 mockup 落地（2026-08-18）

设计源：claude.ai/design「Poker App UIUX.dc.html」（9 大区的 v2 全量稿；v1 三屏稿
与 Godot Handoff Spec 已在 D-9 落地）。本轮把 v2 中适用于单机产品的界面全部实现，
真钱专属面（充提现/锦标赛/俱乐部/断线重连）按 PRD 2.3 Out of Scope 不做。

落点映射（mockup 区 → 代码）：

- **02 Home（one-tap play）→ `game/scenes/lobby.gd` 重写**：问候头（金渐变头像
  tile + 「欢迎回来」+ 上次战绩副行 + 余额药丸）→ 「继续上局/为你推荐」主卡
  （emerald 渐变 + 金 22% 边；主 CTA 一步进桌 = 默认 100BB 直接入座，⇅ 方块开
  买入弹窗）→ 行列表（每日奖励行 + 全部桌型行，锁定行降透明 + 解锁进度）。
  上次会话数据源：`PlayerData.last_session`（新增，离桌时由 TableController 写入，
  空手数会话不覆盖）。大厅品牌大字下场——品牌只留启动页。
- **07 手牌历史 + 09 空态 → `game/scenes/history.gd` 重写**：顶部 3 块统计 tile
  （净胜/手数/胜手率，口径 = 载入的 ≤100 手）；最新一手展开卡（金发丝边 +
  底牌|公共牌 + 逐街回溯 + 金点染回放 CTA）；其余为紧凑行（整行点按 = 回放）。
  逐街回溯的数据：history 记录新增 `street_actions` 字段
  （[street, seat, action, bet_to, paid]，`_build_history_record` 写入）；旧档无此
  字段时展开卡自动省略回溯段。行结果文案弃牌优先判（盲外弃牌 net=0，不能报「无盈亏」）。
- **06 Profile → `game/scenes/profile.gd`**：身份卡改横排（金渐变头像 tile + 昵称
  LineEdit flat + 等级/XP）；统计改 2×2 大数值 tile；新增「近期战绩」条形图
  （最近 ≤14 手净胜，正=薄荷/负=红 55%，数据直接读 history）。分桌统计面板保留。
- **04 行动状态 → `action_panel.gd` + `poker_style.gd`**：非我行动时三键原位放灰
  （ghost + disabled，预选行上移到 y=56 与其共存）；All-in 二次确认改成卡片
  （标题 + 红点染风险注「押上剩余 X」+ 返回/红渐变 All-in 键）——新增
  `danger_fill` 按钮变体（#E5484D→#A82227 渐变，字 #FFF1F1，唯一的红实底）；
  确认卡独占行动区（三键行暂藏，取消恢复）；快捷档 All-in 红点染。
- **08 离桌确认 → `table_controller.gd:_show_leave_sheet`**：替换掉全项目最后一个
  原生 ConfirmationDialog。先亮战绩（买入/带出/盈亏/手数 + 入座时长），再给
  留下/离开双键；本手进行中附红警示（R-3.9.1 弃牌口径不变）。
- **01 Onboarding → 新场景 `welcome.tscn/gd` + coach 卡**：首启（没打过牌 +
  `welcome_seen=false`）主入口进欢迎页——一对 A、大标题、「发我第一手牌」
  （最低档桌默认买入直接入座）与「我玩过」（置 ftue_seen，跳过教学）。
  FTUE 从居中弹窗改为 mockup 的教练卡：行动区上方金边卡 + 步骤徽章 +
  overline + 标题/正文，轻遮罩（0.25）不压暗全桌。

有意偏离登记：Home 的 quick chips 过滤条不做（4 档桌无过滤场景）；顶栏铃铛不做
（无通知系统）；mockup 的 9 人桌/横屏/紫色 MTT 主题维持 D-9 的偏离结论。

其他：`TableLevelCard`（table_card.gd/tscn）随大厅改行列表下场删除；
`SettingsManager.DEFAULTS` 新增 `welcome_seen`（新持久键必须进 DEFAULTS，
否则下次加载被丢弃）。视觉自检探针（行动状态卡、ftue_seen 开关）在未跟踪的
`tmp/` 下（probe_action_states、probe_set_ftue），复查这些状态时直接用。
改存档 JSON 别用外部脚本——SaveIO 有 checksum，手改会触发 .bak 回退（本轮踩过）。
