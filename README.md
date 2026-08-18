# 德州传奇 / Texas Hold'em Legend

竖屏单机德州扑克（Play Money）· Godot 4.x 学习项目。产品与规则规范见 `PRD.md`。

> ⚠️ 工作名仅供开发期使用，上架前重新审名；不得使用 "WPT" 等商标（PRD 第 14 章）。

## 版本锁定（R-10.7 / R-10.6.1）

| 组件 | 版本 |
|---|---|
| Godot | **4.7.1 stable**（小版本升级需全量测试通过后进行） |
| GUT 测试框架 | **9.5.0**（`addons/gut/`，已入库） |

## 常用命令

```bash
GODOT=/Applications/Godot.app/Contents/MacOS/Godot

# 运行游戏（桌面 540×1170 竖屏调试窗口，R-15.4）
$GODOT --path .

# 全量单元测试（18.3 A~E 组 + 回归组，headless）
$GODOT --headless --path . -s res://addons/gut/gut_cmdln.gd

# CLI 文字版打一手（R-10.1.6，证明 Core 零 UI 依赖）
$GODOT --headless --path . --script res://tools/cli_table.gd -- [seed]

# AI 万手模拟（TC-E1/E2 验收 + 调参报表，R-13.3）
$GODOT --headless --path . --script res://tools/sim_runner.gd -- 10000 [seed]

# 重新生成 169 起手牌百分位表（改模拟次数后）
$GODOT --headless --path . --script res://tools/gen_preflop_ranks.gd

# 单场景冒烟
$GODOT --headless --path . --script res://tools/scene_smoke.gd -- res://game/scenes/lobby.tscn
```

## 目录结构（R-10.7）

```
core/       纯逻辑引擎：零 Node/Input/Timer（R-10.1.1），含 core/ai/
game/       场景（scenes/）、控制器（controllers/）、SaveIO、GameData
autoload/   仅 4 个：SceneRouter / PlayerData / SettingsManager / AudioManager（R-10.3）
data/       全部数值外置 JSON：桌型/AI/成就/经济/商店/起手牌表
assets/     美术音频（占位 → CC0 → 自制三步走，见 assets/licenses.md）
locale/     中英翻译 CSV（R-12.1）
tests/      GUT 测试（unit/ + integration/ + helpers/）
tools/      CLI/模拟器/生成器/冒烟探针
docs/       开发决策记录
```

## 架构要点（复查清单入口）

- **事件流一鱼三吃**（R-10.1.3）：`TableEngine` 输出的可序列化事件同时驱动
  ①动画（`TableController` + `AnimationQueue`）②手牌历史/回放（`history.jsonl`）③Phase 2 网络协议雏形。
- **快照恢复**（R-3.9.2）：每个事件边界后写 `user://save/snapshot.json`，杀进程重启逐事件一致（TC-D8）。
- **双 RNG 流**（R-10.5.1）：发牌流 / AI 决策流独立；表现层延迟用第三个非确定 RNG，不污染逻辑流。
- **Phase 2 准备度**（R-10.6.3）：Core 无 Node 引用 / 状态全可序列化 / 事件全可序列化 /
  时间推进 100% 外部驱动 / `apply_action` 非法输入零容忍——每里程碑结束复查。

## 存档（user://save/）

`profile.json` / `settings.json` / `daily.json` / `snapshot.json` / `history.jsonl`（滚动 100 手）。
原子写 + `.bak` 回退 + checksum（R-10.4）；`save_version` 迁移链已就位。

## 协议 / License

本项目采用 [PolyForm Noncommercial 1.0.0](LICENSE)：

- **非商业用途**（个人学习、研究、业余创作、教学等）可自由使用、修改、分发。
- **商业用途必须事先取得作者书面许可** —— 请通过 GitHub Issues 联系 [@zenvin96](https://github.com/zenvin96) 另行授权。

- For noncommercial purposes, the software is free to use under [PolyForm Noncommercial 1.0.0](LICENSE).
- **Any commercial use requires prior written permission from the author** ([@zenvin96](https://github.com/zenvin96)).
