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

**2026-08-18 已收尾**：`_persist_snapshot` 把 `_seat_profiles` / `_seat_avatars` 写入
wrapper，`_setup_resume` 原样取回（顺带不再消耗恢复后的 rng_ai 流，AI 决策序列
与中断前严格续接）；旧档无此字段时按原逻辑重采样兜底。回归测试
`test_resume_restores_ai_profiles_without_resample`。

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
- OQ-3「本桌风云榜」（AI 混排）：P1 可选增强，M5 试玩反馈后决定——**2026-08-18
  已按 PRD 建议倾向落地**（见 D-11）；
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

## D-11 · PRD 尾项清零：音频落地 + OQ-3 风云榜 + D-2 收尾（2026-08-18）

M5 遗留中不依赖真机/账号的三件全部完成：

- **音频（9.1 清单全量）**：`tools/gen_audio_assets.py` 纯标准库合成 14 个音效
  + 2 首 BGM（大厅暖四和弦 / 牌桌暗 Dm 声场，事件绕回式渲染保证循环无缝），
  ffmpeg 转 OGG 落 `assets/audio/{sfx,bgm}/`。全自制无外部采样，licenses.md
  已登记。改音色重跑脚本后必须 `--import`。本机 ffmpeg 无 libvorbis，用内建
  实验版 vorbis + 160k 码率（MP3 不可用：编码器延迟会破 BGM 循环点）。
  收池音口径修正：`chips_collect` 始终播，英雄获胜再按 ≥100BB 叠
  `win_small`/`win_big`（此前 win_small 从未被触发）。
- **OQ-3 本桌风云榜（R-6.3.2，按 PRD 建议倾向「加」落地）**：
  `stats.ai_records`（AI 角色名 → {profit, hands}，名字池有限故有界）由
  `_post_hand_bookkeeping` 从 HandEnded 分座位 net 累计（守住 R-11.2.1 事件流
  唯一入口）；排行榜页新增混排区块，玩家行金色高亮，取盈利前 8。
  轮换离桌的 AI 战绩保留（「常驻角色」口径）。文案键 `leaderboard_table_stars` 等 3 个。
- **D-2 快照收尾**：见 D-2 追记。

验证：GUT 72 用例全绿（新增 1 集成用例）；11 场景冒烟；音频探针
（tmp/probe_audio.gd）16 流全载入；风云榜截图目验（tmp/probe_leaderboard）。
M5 仍剩真机导出、性能真机验证、商店上传——均需实体设备/账号。

### D-10 补：牌桌重叠修复 + 加注面板照 mockup 04 重构（2026-08-18）

用户实测报了两处：底部下注区域、桌面顶部重叠。多帧截图（tmp/probe_table_frames.gd）
定位到三个根因：

1. 发牌动画的对手牌背落点 `AVATAR_SIZE*0.48` 正好压住名牌 → 改为对准头像
   tile 中心（牌背短暂盖头像可以，压名字不行），并缩到 66×92。
2. SeatUI 状态徽章（…/ALL-IN/🚪）在 (0,2)，被头像盖得只剩边角 → 移到
   tile 正上方居中 (-50)。
3. 加注面板还是旧的右侧竖排（490×990），确认行会压到下方 Bet 键，且与
   v2 设计稿完全不同 → 照 mockup 04「Sizing open」重构：全宽片层
   （加注到 + 金额/BB/占比头行、横向滑条 ± 步进 1BB、单行快捷档 All-in 红档）
   + SIZING 态用「取消/确认加注」原位替换三键行（_sizing_row）。
   状态恢复口径：hide_actions/show_actions/show_preselect 都要收/放
   `_buttons_row` 与 `_sizing_row`，漏一处按钮就会永久消失。

字体（用户问 font family 是否对齐设计稿）：审计结论是「已对齐」——主题
default_font 与 PokerType 全部走 Sora(拉丁/数字)→NotoSansSC(中文) 链，字重钉在
mockup 的 400–700 档；本轮删掉 project.godot 里残留的
`theme/custom_font=NotoSansSC.ttf` 死配置（裸 Noto 默认实例是 Thin(100)，
留着是个坑）。像素对照见 tmp/probe_font_check.gd（theme 行 ≡ sora 行 ≢ noto 行）。

### D-12 底部下注区照 mockup 03 补齐：常驻档位行 + 三键金额副行（2026-08-18）

用户再次实测「cash table 底部下注区域跟 claude design 上不一样」。回读设计稿
`Poker App UIUX.dc.html` 的 03 竖屏牌桌，底部行动区其实是**两行**：

```
padding 8/14/22, gap 9
[⅓ pot $14][½ pot $21][Pot $41][All-in]   h42 r11 gap6  font 11.5/600
[Fold flex1][Call+$13][Raise+$34 flex1.15] h58 r16 gap8
```

此前只落地了三键，档位全被关进加注面板，于是英雄回合下三键上方是一大片空白；
Call/Raise 也没有金额副行（Call 是「Call 190」单行，Raise 干脆不显示金额）。
本轮按稿补齐：

- **常驻档位行**（`_preset_row`）：⅓ 池 / ½ 池 / 满池 / All-in，带实时金额，
  42px 设计高、11px 圆角（新增 `PokerStyle.set_button_radius`，因为
  `button_box_flat` 的圆角固定在 16px 的按钮档）。不能加注时整行收起。
  点档位只是**按该档打开加注面板**，确认仍是第二次点按；All-in 直接进红色确认卡。
- **三键金额副行**：Button 只认单行文本，所以主/副行另铺一层
  `MOUSE_FILTER_IGNORE` 的 VBox（`_two_line`），变体换档与 disabled 时字色
  由 `_tint_button` 统一刷——两行标签不吃 Button 自己的 `font_color`。
- **几何全部按稿换算**（设计 px × 2.769）：行 x=19 宽 1002（屏幕左右留白 39）、
  行距 25、档位间距 17、三键间距 22、三键下沿距屏底 61。预选行占档位行同一格，
  这样「非我行动 → 我行动」两态不跳版。
- **池底档口径修正**：原来 ½ 档直接取 `_pot/2`，那是 bet 口径；金额一旦显示在
  chip 上就露馅了。统一改成加注到口径 `to_call + 比例 ×(pot + to_call)`，
  满池 = 再加注一个跟平后的池子，`to_call = 0` 时自然退化成 bet 的池比例。
- **滑条粒度 1 而不是 1BB**：按 BB 吸附会把「满池 1210」吸成 1180，
  chip 上的数和面板里的数对不上。±1BB 仍由步进键负责（R-7.3.2）。
- **加注片层高度 356 → 380**：上沿刚好盖过英雄名牌顶端（1729），
  否则名牌的绿描边会露一道弧线在片层外面，看着像渲染错误。
  片层遮住英雄名牌是接受的——纵向预算装不下（片层 + 档位行 + 三键 = 610 > 440），
  且片层头行已经写了 BB 与占筹码百分比。
- **确认卡改为内容自适应**：原本固定 1000×560，中文短文案下方空一大块。
  改成量 `get_combined_minimum_size` 后贴着三键下沿对齐。坑：自动换行的 Label
  必须先给 `custom_minimum_size.x`，否则最小高度是按 0 宽折行算的，
  实测量出 ~2000px 把卡顶到半屏高。

与 PRD 的分工：常驻行是 mockup 的 4 档（稿上就 4 个），R-7.3.2 要求的
最小 / ½ / ¾ / 满池 / All-in 五档仍在加注片层内，两处都在，互不重复
（片层打开时常驻行收起，同屏永远只有一排档位）。

探针：`tmp/probe_bottom.gd`（rest / sizing / preselect / allin / freefold 五态，
`PROBE_MODE` 环境变量切）、`tmp/probe_table_sizing.gd`（真实牌桌上等到英雄回合
再开片层——判据用 `_preset_row.visible`，别用 `_raise_btn.disabled`，
面板刚建好时那个标志还是 false，会截到 `_legal` 为空的退化态）。
顺带给 `_on_raise_pressed` 加了 `_can_size()` 卫语句。

验收：`--import` 干净、GUT 72/72、11 场景冒烟全过、中英 × 1.0/1.15 四组截图
档位与副行都不溢出。

### D-13 iOS 大厅「按着卡片拖不动」（2026-08-18）

**症状**：真机大厅往下滑没反应，桌面完全复现不出来。

**根因两层**：

1. **桌面根本没有滚动余量**。大厅内容高 1764，1080×2340 下滚动视口 1850 ——
   内容比视口还矮，滚不动是正常的。iOS 的安全区把视口压掉约 200px（顶 130 + 底 76），
   才第一次出现 ~120px 的滚动余量。所以这个 bug 只在真机现形。
2. **事件被截断在半路**。`ScrollContainer` 的触摸拖动走 GUI 冒泡：事件先给指针下
   最上层控件，再逐级上浮，遇到 `MOUSE_FILTER_STOP` 就停。而 `PanelContainer`
   与 `Button` 默认就是 STOP —— 大厅的卡片、以及 `_row_tap` 叠在整行上的透明按钮，
   把手指按下的那一下全吃了。实测只有卡片之间的缝隙能拖动
   （缝隙滚 120，卡片/按钮上滚 0）。
   桌面即使有余量也照样看不出来：滚轮事件有 `force_pass_scroll_events` 特权可以穿过 STOP，
   只有触摸链路会被挡。

**修法**：`PokerStyle.enable_touch_scroll(scroll)`，5 个 ScrollContainer 站点各调一次。

- 把内容子树里的 STOP 降级为 `MOUSE_FILTER_PASS`：控件照样先收到自己的点击
  （PASS = 我处理，也放行），事件继续上浮到 ScrollContainer。
- 挂在 `sort_children` 上，行列表重建（刷新每日奖励、换筛选）后自动补扫。
- **同时必须设 `scroll_deadzone`**。默认 0 意味着任何位移立刻进入滚动态，
  ScrollContainer 会 propagate `NOTIFICATION_SCROLL_BEGIN` 取消子按钮的按压——
  手指按下时抖一像素，这一下点击就没了。取 28（1080÷390pt≈2.77，28≈10pt，
  正是 iOS 的 tap slop）。

隔离场景实测矩阵（`tmp/probe_pass_click.gd`）：

| 子树 filter | deadzone | 轻点 | 微抖 10px | 拖 120px |
|---|---|---|---|---|
| STOP（原状） | 0 | 点中 | **点丢** | **滚不动** |
| PASS | 0 | 点中 | **点丢** | 滚 159 |
| **PASS** | **28** | 点中 | 点中 | 滚 139，不误触发 |

**探针**：`tmp/probe_lobby_scroll.gd`（真实大厅，按安全区收窄视口造出余量，
逐起手点独立测量并打印命中链上每一级的 mouse_filter）、`tmp/probe_pass_click.gd`
（裸场景跑上面那张矩阵）。两个坑记一下：① `Input.parse_input_event` 的坐标是
窗口 px，要乘 `root.get_final_transform()`，忘了乘事件就落到视口外，四项全 0
看着像「哪儿都拖不动」；② ScrollContainer 松手后有惯性衰减，连续测多项时
上一项的余速会漏进下一项，每项之间要么等它停要么单独跑。

**验收**：GUT 81/81（新增 `tests/unit/test_touch_scroll.gd` 4 条，摘掉 sort_children
钩子会红）、8 页面冒烟全过。**真机上的点击手感仍需过一遍**——
合成触摸事件在桌面上跑不出完整的 BaseButton 链路，测出来的点击结论来自隔离场景。
