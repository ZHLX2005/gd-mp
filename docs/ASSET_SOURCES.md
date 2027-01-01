# 资产来源、许可与复用说明

## 1. 许可总览

| 资产类别 | 位置 | 来源 | 许可 | 可复用 / 修改 |
|---|---|---|---|---|
| 游戏代码、着色器、测试、构建脚本 | `scripts/`, `shaders/`, `tests/`, `tools/`, `project.godot`, `export_presets.cfg` | 本项目原创 | MIT（见根目录 `LICENSE`） | 可商用、修改、闭源再分发，保留版权与许可声明 |
| 程序化美术（游戏内矢量笔触、SVG 图标、HUD、截图） | `scripts/art.gd`, `terrain_painter.gd`, `hud.gd`, `fx_layer.gd`, `entity_layer.gd`, `icon.svg`, `docs/screenshots/` | 本项目原创，无外部贴图/模型 | CC0 1.0（公有领域贡献） | 可任意复用、重绘、商用，无需署名 |
| 程序化音频（音乐 + 14 个音效） | `assets/audio/ambience.ogg`, `assets/audio/*.wav`, 生成脚本 `tools/audio_gen.py` | 本项目原创合成 | CC0 1.0 | 可任意复用、混音、商用 |
| 霞鹜文楷 Medium 字体 | `assets/fonts/LXGWWenKai-Medium.ttf`, `assets/fonts/OFL.txt` | LXGW WenKai 官方仓库 https://github.com/lxgw/LxgwWenKai | SIL Open Font License 1.1 | 可自由使用、嵌入、再分发；保留 `OFL.txt`，不得单独出售字体本体 |
| Godot Engine 4.8 运行时 / 导出模板 | 随成品 exe / x86_64 / wasm 打包 | https://godotengine.org （godot-builds Release） | MIT | 保留 Godot 版权与许可；成品内已包含引擎所需声明 |
| 测试工具（仅开发环境使用，未随游戏再分发） | Playwright + Chromium、ImageMagick、xdotool、Xvfb、NumPy、SciPy、ffmpeg | 各自官方发行版 | 各自开源许可 | — |

完整 MIT 文本与 CC0 声明见根目录 `LICENSE`。字体的完整许可见 `assets/fonts/OFL.txt`（版权：Copyright 2021–2026 LXGW；Copyright 2020 The Klee Project Authors）。

## 2. 外部下载清单（全部）

| 文件 | 来源 URL | 许可 | 用途 |
|---|---|---|---|
| `assets/fonts/LXGWWenKai-Medium.ttf`（25MB） | `https://github.com/lxgw/LxgwWenKai/releases/latest/download/LXGWWenKai-Medium.ttf` | OFL 1.1 | 中文/UI 字体 |
| `assets/fonts/OFL.txt` | `https://raw.githubusercontent.com/lxgw/LxgwWenKai/main/OFL.txt` | 许可文本 | 字体许可 |
| Godot 4.8 Linux 编辑器 | `https://github.com/godotengine/godot-builds/releases/download/4.8-stable/Godot_v4.8-stable_linux.x86_64.zip` | MIT | 开发工具 |
| Godot 4.8 导出模板 | `.../Godot_v4.8-stable_export_templates.tpz` | MIT | 导出 Windows/Linux/Web（仅解压所需模板） |

**没有下载任何第三方图片、3D 模型、音乐或音效采样。** 游戏内所有可见美术由 GDScript `_draw()` 与 `icon.svg` 构成；所有声音由 `tools/audio_gen.py` 合成。

## 3. 原创美术资产逐项索引（可搜索、可修改）

| 资产 | 代码位置 | 搜索/修改关键词 | 复用提示 |
|---|---|---|---|
| 4 色坡屋顶民居 | `scripts/art.gd::draw_house` | `ROOFS`, `draw_house`, `smoke` | 改 `ROOFS` 数组即可换屋顶配色；增加变体只需追加配色 |
| 暖砂石板小径 | `art.gd::draw_path` | `stones`, `mm: 9` 组 | 拖动数组中的 `[dx, dy, r]` 可改石板布局 |
| 樱花/金桂花树花园 | `art.gd::draw_garden` | `variant % 2`, `flower_cols`, `spots` | `variant 0` 樱花粉色，`variant 1` 金桂色 |
| 条纹雨棚集市 | `art.gd::draw_market` | `stripes`, `crates`, `DD6F58` | 改 `stripes` 可换条纹数；换色改条纹/奶油底色 |
| 木栈桥与小舟 | `art.gd::draw_dock` | `plank_cols`, `draw_dock` | 调用方按相邻陆地旋转坐标系（+x 指向陆地） |
| 红白灯塔 + 灯晕 | `art.gd::draw_lighthouse` | `draw_lighthouse`, `D65A4C`, `lighthouse_lamp` | 光束由 `entity_layer.gd::_draw_lighthouse_beam` 绘制 |
| 阔叶树 / 松树 / 灌木 | `art.gd::draw_tree_deciduous`, `draw_tree_pine`, `draw_bush` | `palettes`, `_star_points` | 树冠为 3–4 层叠圆；松树为层叠星形 |
| 地块图标（浮土/橡皮/七卡） | `art.gd::draw_block_icon`, `_glyph_land`, `_glyph_eraser` | `CARD_SCALE`（`hud.gd`） | 选中卡/锁卡/悬停/预览共用同一套图形 |
| 有机地形、浅滩、浪花、野花、小径、小湖 | `scripts/terrain_painter.gd` | `SEA_BAND1/2/3`, `_draw_details`, `_draw_pond_life` | 配色与细节密度都在此文件 |
| 植被布局、海鸥、波光、烟 | `scripts/entity_layer.gd`, `art.gd::draw_house(smoke=true)` | `STARTER_TREES`, `rnd < 0.085`, `_draw_lighthouse_beam` | 自然树规则按格哈希；四棵手植树在 `STARTER_TREES` |
| HUD、图标、菜单、帮助页、光标 | `scripts/hud.gd` | `compute_layout`, `_draw_game_hud`, `_draw_modal` | 布局完全参数化，分辨率变化自动适配 |
| 落成光环、花瓣、彩屑、飘字、悬停预览 | `scripts/fx_layer.gd` | `spawn_place_fx`, `spawn_remove_fx`, `_draw_hover` | 每种地块独立颜色与粒子类型 |
| 全屏暗角 + 暖光 + 细颗粒 | `shaders/overlay.gdshader` | `vignette_strength`, `warm_strength`, `grain_strength` | 可在 `main.gd::_build_scene` 调整 uniform |
| 应用图标 | `icon.svg` | 256×256 手写 SVG | 可直接替换并重新导出 |
| 界面与玩法截图 | `docs/screenshots/*.png` | 7 张 1440×900（Web 截图 1440×900） | 来自真实导出构建；CC0 |

## 4. 原创音频逐项索引

| 文件 | 时长 | 设计 | 游戏内触发 |
|---|---:|---|---|
| `ambience.ogg` | 40.000s | 72BPM C 大调暖色垫 + 卡林巴 + 海潮；环形混响无缝循环 | 启动自动循环（−11.5 dB） |
| `place_house.wav` | 0.90s | 木“咚”+ 木琴 C6/E6 | 民居落成（自动 −8dB/略变调） |
| `place_land.wav` | 0.75s | 低闷土声 + 小闪亮 | 浮土落成 |
| `place_path.wav` | 0.32s | 石敲噪声 + 短扫频 | 小径落成（拖动连铺逐一触发） |
| `place_garden.wav` | 1.15s | 花瓣气流 + 四音风铃 | 花园落成 |
| `place_market.wav` | 1.00s | 钱币高频叮当 + 三音上行 | 集市落成 |
| `place_dock.wav` | 0.85s | 水“咕咚”+ 木桩 + 两音木琴 | 码头落成 |
| `place_lighthouse.wav` | 1.90s | C-E-G-C 钟声琶音 + 蜂鸣 | 灯塔落成 |
| `erase.wav` | 0.42s | 下行气流噪声 + 低音收起 | 拆除建筑/浮土 |
| `ui_click.wav` | 0.12s | 短 tick | HUD 按钮、快捷键选卡 |
| `objective.wav` | 1.80s | 四音上行 + 柔和底鼓 + 闪亮 | 目标达成 |
| `error.wav` | 0.34s | 两下闷闷低音 | 非法放置 / 潮贝不足 / 未解锁 |
| `unlock.wav` | 1.20s | 六音上行闪烁琶音 | 解锁新地块 / 开启自动生长 |
| `voyage.wav` | 1.50s | 海风包络 + G-C-E 风铃 | 远航 / 回起点（低音量升调） |
| `tax.wav` | 0.55s | 三枚小钱币 | 潮汐入账（−9 dB） |

全部由 `tools/audio_gen.py` 生成；重新运行脚本即可覆盖输出（需要 `numpy scipy ffmpeg`）。

字体名“霞鹜文楷 / LXGW WenKai”为原作者保留字体名，本项目仅原样打包未修改字体文件；如作子集化/再发布，请遵循 `assets/fonts/OFL.txt` 中的 Reserved Font Name 条款。

## 5. 可搜索的关键词（便于复用/二次创作）

`Godot 4.8`, `GL Compatibility`, `SubViewport terrain caching`, `procedural vector map art GDScript`, `infinite procedural world`, `auto growth town builder`, `townscaper-like`, `cozy coastal town builder`, `procedural kalimba ambient loop numpy`, `LXGW WenKai OFL`, `潮屿叠境`, `Tidefold`.
