# 资产授权登记表（R-9.3.1）

> 每引入一份外部素材登记一行；上架前的授权自检依据。

| 资产 | 来源 | 许可证 | 可商用 | 备注 |
|---|---|---|---|---|
| assets/fonts/NotoSansSC.ttf | Google Fonts（google/fonts 仓库） | SIL OFL 1.1 | 是 | 简体中文界面字体（iOS 无系统字体回退，必须内置）；可变字重 |
| assets/fonts/Sora.ttf | Google Fonts（google/fonts 仓库） | SIL OFL 1.1 | 是 | 拉丁/数字主字体（设计稿本体字体），中文 fallback 到 NotoSansSC；可变字重 100–800 |
| assets/audio/sfx/*.ogg（14 个）| 自制（`tools/gen_audio_assets.py` 合成） | 本项目自有 | 是 | 9.1 音效清单全量；纯程序合成，无采样素材 |
| assets/audio/bgm/{lobby,table}.ogg | 自制（`tools/gen_audio_assets.py` 合成） | 本项目自有 | 是 | 低存在感循环 pad；无缝循环（事件绕回式渲染） |
| 其余 | — | — | — | 占位美术（代码绘制色块/文字/emoji），无外部资产 |

视觉维持纯程序化（见 docs/dev-notes.md D-9），Kenney CC0 包暂无需引入；
若后续引入外部素材，逐项登记。
