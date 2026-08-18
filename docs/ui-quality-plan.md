# UI 质量修复计划（2026-08-18，codex 审查结论 → 执行清单）

背景：按 Claude Design mockup 做了 1:1 令牌/版式还原后，观感仍明显不如浏览器
CSS 渲染的设计稿。codex 只读审查（20 分钟，含 Godot 4.7 源码与官方文档核对）
裁定：**不是引擎不行，是构图/字体/图标/软效果没有完整迁移，且评审截图基线不公平**。
本文件是按影响排序的施工单；每阶段完成后必须过验证门（见文末）再进下一阶段。

## 阶段 0 · 修评审的尺子（S，先做）✅ 已完成 2026-08-18

现状：评审 PNG 全是 540×1170 半分辨率窗口输出；canvas_items 按窗口分辨率直绘，
3px 发丝线只剩 1.5 物理像素。而设计稿是浏览器 DPR 2–3 渲染，比较不公平。

- 截图矩阵：1080×2340（主基准）、1170×2532（设备档）各出一套；540 只留作退化测试。
- 途径：`tools/screenshot.gd` 增加分辨率参数，或临时改 window override 再截。
- 注意：大厅要在关闭每日弹窗的状态下截（弹窗遮罩会压暗全屏，不能当底色评审）。

## 阶段 1 · Sora 字体回退链（M，收益最大的单项）✅ 已完成 2026-08-18

现状：全 app 只有 NotoSansSC（`game/ui/poker_type.gd`），调字重无法复刻 Sora
的字面宽度/圆角/数字比例；主题与 project.godot 兜底也是 Noto。

- 下载 Sora Variable（SIL OFL，Google Fonts），放 `assets/fonts/Sora.ttf`。
- PokerType 改双字体链：`FontVariation(base=Sora, wght=w)`，`fallbacks = [FontVariation(base=NotoSansSC, wght=匹配档)]`。
  数字/拉丁走 Sora，中文自动落 Noto；`numeric()` 保留 tnum。
- poker_theme.tres 与 project.godot 的 default font 同步换成带回退的 Sora 链。
- 普通标题取消 `font_shadow_*`（poker_style.gd title_label）；阴影只留品牌大字。
- 小字号在真机 A/B：Gray AA + Light/Normal hinting；不要切 MSDF（9–15px 会糊）。

## 阶段 2 · 渲染基元升级（M）✅ 已完成 2026-08-18（2a 走解析式 AA+软阴影，SDF shader 留作后备）

### 2a GradientStyleBox → SDF shader
现状：`canvas_item_add_polygon` 无 AA 参数，填充边缘锯齿；渐变投影按圆角轮廓
顶点算（CSS 按未裁圆角 border box）；边框 polyline 居中描边不等于 CSS border。

- 最优解：CanvasItem shader 画 SDF 圆角矩形——渐变、圆角 coverage AA
  （fwidth+smoothstep）、内描边、软阴影一次完成。按钮 = flat Button 输入层 +
  shader 背景子节点。
- 短期兜底（若 shader 延后）：角分段 8 → 按物理半径 12–32 自适应；渐变投影改用
  未圆角 rect 四角；`viewport.msaa_2d = MSAA_2X/4X`。

### 2b 阴影
现状：StyleBoxFlat shadow 是线性顶点色扩边，非高斯模糊；桌沿黑带明显。

- 静态件（桌沿/牌面/资料卡）：预模糊 alpha 九宫格贴图（StyleBoxTexture，
  texture_margin + expand_margin）；移动端成本最低。
- 可变件：并入 2a 的 SDF shader，双层阴影（contact + ambient）模拟 CSS。

### 2c 桌布材质
现状：256×256 GradientTexture2D 铺到 ~1590px，且无噪点，「塑料色板」感。

- 桌布/页面背景改 shader 逐片元算径向渐变；叠 0.5–1/255 幅度蓝噪 dither 破 banding。
- 过渡方案：GradientTexture2D 提到 1024×2048（桌布）/512×512（页面微光）。
- 超大圆角 corner_detail 8 → 24–32。

## 阶段 3 · 去线框感（M）✅ 已完成 2026-08-18

现状：商店/设置是「外框套内框套按钮框」三层同权重描边，无 surface 层级。

- 只有最外层 section 保留 hairline(0.06–0.08)；内部行改无边框 PANEL_ALT 点染或 divider。
- 建 Theme type variations（SurfaceSection / SurfaceInset / ButtonSecondary），
  别再全部落到同一个 glass()。
- 保留边框的地方可开 `border_blend = true`；金/绿/白边不同时出现。

## 阶段 4 · 牌桌整屏重构图（XL，最大头）✅ 已完成 2026-08-18

现状：仍是旧「55/15/30」分区 + 绝对坐标；felt 比例代码 1.52 vs 注释 1.87 口径
不一致；中央大空洞；英雄药丸与行动区脱节；导航 7 项塞 390px 设计宽。

- 建单一 `felt_rect`，席位/pot/公共牌/英雄条全部改
  `felt_rect.position + normalized_anchor * felt_rect.size` 相对定位。
- 从 CSS mockup 重新量 bounding box（桌面、座位中心、公共牌、英雄条、行动栏），
  不要在旧 Godot 坐标上继续微调。
- 行动区锚定窗口底部（PRESET_BOTTOM_WIDE + safe area 下沿）。
- 页面骨架改 MarginContainer→VBox/Scroll→BottomNav，底栏锚定不再用 2340-常量。
- 导航收敛 4–5 项，其余并入「更多/个人页」。

## 已排除的方向（别浪费时间）

mipmap、sRGB/linear 色彩空间、全局 MSDF 字体、换渲染器（mobile→其它）、
全局 FXAA、全局 pixel snapping——codex 已逐一核对为非主因或有副作用。

## 每阶段验证门

1. `$GODOT --headless --path . --import`（新增 class_name/资源后必跑）
2. GUT 全绿：`$GODOT --headless --path . -s res://addons/gut/gut_cmdln.gd`
3. 10 场景冒烟：`tools/scene_smoke.gd`
4. 按阶段 0 的分辨率矩阵重截图，与 mockup 并排目验
5. 未经用户明确要求不 commit；改动留在工作区，完成后汇总报告
