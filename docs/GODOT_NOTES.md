# Godot 遇坑与文档笔记

> 本环境没有预装 Godot，也没有搜索到现成的 Godot 技能（`grep -Ril godot .../.skills` 为空）。因此从官方发布页安装 **Godot 4.8 stable**，以官方文档为准边做边记录。以下都是本次实际踩到的问题、根因与修复。

## 0. 工具链与参考文档

| 用途 | 来源 / 链接 |
|---|---|
| 引擎下载 | `https://github.com/godotengine/godot-builds/releases/tag/4.8-stable`（`Godot_v4.8-stable_linux.x86_64.zip` 与 `Godot_v4.8-stable_export_templates.tpz`） |
| 版本 | `Godot Engine v4.8.stable.official.6b1d9928d` |
| 导出总览 | https://docs.godotengine.org/en/stable/tutorials/export/exporting_projects.html |
| Windows 导出（PCK 内嵌、图标、代码签名） | https://docs.godotengine.org/en/stable/tutorials/export/exporting_for_windows.html |
| Linux 导出 | https://docs.godotengine.org/en/stable/tutorials/export/exporting_for_linux.html |
| Web 导出（单线程、必须 HTTP 服务） | https://docs.godotengine.org/en/stable/tutorials/export/exporting_for_web.html |
| SubViewport（`render_target_update_mode` / `get_texture()`） | https://docs.godotengine.org/en/stable/classes/class_subviewport.html |
| FastNoiseLite（seed / frequency / fbm） | https://docs.godotengine.org/en/stable/classes/class_fastnoiselite.html |
| CanvasItem 自绘 API（`draw_polygon` / `draw_polyline` / `draw_arc` 等） | https://docs.godotengine.org/en/stable/classes/class_canvasitem.html |
| 多分辨率与拉伸（`canvas_items` + `expand`） | https://docs.godotengine.org/en/stable/tutorials/rendering/multiple_resolutions.html |
| GDScript 类型推断 | https://docs.godotengine.org/en/stable/tutorials/scripting/gdscript/gdscript_basics.html |
| 渲染兼容性（GL Compatibility / 2D MSAA 限制） | https://docs.godotengine.org/en/stable/tutorials/rendering/renderers.html |

导出模板安装：把 `templates/linux_*`, `templates/windows_*`, `templates/web_*`, `templates/version.txt` 解压到 `~/.local/share/godot/export_templates/4.8.stable/` 根目录，与 `version.txt` 中的 `4.8.stable` 对应。

## 1. 问题清单（按遇到顺序）

### 1.1 首次 `--import` 提示缺 `main.tscn`，脚本探针卡住不退出

- **现象**：`godot --headless --path . --import` 日志报 `Cannot open file 'res://main.tscn'`；自写的 `-s tests/probe.gd` 卡住无输出直到超时。
- **原因**：工程尚未创建主场景；探针脚本的存在 GDScript 编译错误导致 `SceneTree` 脚本没有走到 `quit()`。
- **修复**：用 `timeout` 运行所有 CLI 探针；加 `--verbose` 看真正的第一条 `SCRIPT ERROR`。先保证工程能无错编译，再运行探针。

### 1.2 GDScript “Cannot infer the type of …”

- **现象**：`var n := c + Vector2i(dx, dy)`（`c` 来自 `Dictionary.keys()`）报 `Cannot infer the type of "n" variable because the value doesn't have a set type`；测试脚本里 `m` 未标注类型时，`var sp := m._land_growth_spot(...)` 同样报错。
- **修复**：对来自未类型化容器 / 动态调用的值显式标注：`var n: Vector2i = (c as Vector2i) + Vector2i(dx, dy)`、`var sp: Vector2i = m._land_growth_spot(...)`、`var sc := float(o.get("fixed_scale", ...))`（`Variant` 类型的默认值会让 `:=` 推不出 float）。
- **经验**：Godot 4 的 `:=` 只做静态推断；对 `Dictionary.get()`、动态 `load().new()` 的返回值一律写显式类型。

### 1.3 依赖脚本编译失败时的“次级报错”具有误导性

- **现象**：`terrain_layer.gd` 报 `Invalid call. Nonexistent function 'arc' in base 'GDScript'`，大量刷屏；真正原因在 `art.gd:428`：`ac(Color(..., 0.25*alpha))` 只传了 1 个参数（`ac(c, a)` 需要 2 个）。
- **修复**：先修 `art.gd`，`terrain_layer.gd` 的 `Art.arc` 错误自动消失。
- **经验**：编译错误日志从第一条看起；依赖失败会引发连锁“函数不存在”。

### 1.4 GL Compatibility 下 2D MSAA 警告

- **现象**：`WARNING: 2D MSAA is not yet supported for GLES3.`；`project.godot` 中 `anti_aliasing/quality/msaa_2d=1` 在 Compatibility 渲染器无效。
- **修复**：移除该设置，使用 `draw_polyline(..., antialiased=true)` / `draw_arc(..., antialiased=true)` 以及高密度多边形；兼容 Linux 桌面与 Web（GLES3 → WebGL2）。

### 1.5 草甸上不能盖房（核心玩法 bug）

- **现象**：自动化测试「草甸上可以继续叠民居」失败。`validate_place()` 在类型判断前写了 `if fills.has(c): return "这里已经是草甸…"`，导致玩家用浮土填海后无法在上面盖房。
- **修复**：`fills` 只限制 `land` 类型本身；民居/小径/花园/集市/灯塔只看 `terrain_at(c) != "water"`，`terrain_at()` 已经会把浮土返回为 `"meadow"`。
- **检测**：`tests/test_model.gd` 第 3 节专门覆盖。

### 1.6 自动生长在 145 步后停滞（最关键的算法 bug）

- **现象**：400 步长跑只有 145 步成功；之后连续 255 步失败。地图上已经填了 54 格浮土环绕成“护城河”，但房屋/小径数停在 105 个。
- **定位**：写 `debug_auto.gd` 在首次失败时打印 `cands / land_adj_b / waterfill`，再把地图 ASCII 画出来。看到大量 `,`（浮土）紧邻建筑却 `land_adj_b=0`。
- **根因**：`_land_growth_spot()` 与 `_special_spot()` 用了 `if buildings.has(c) or fills.has(c): continue`，把“浮土”误当成了已占用建筑——**自动填出的草甸永远无法再被自动盖房**，于是算法一直填海直到没有可填水面后饿死。
- **修复**：
  - `_land_growth_spot()` / `_special_spot()` 只跳过 `buildings.has(c)`；`terrain_at(c) != "water"` 即可建造，浮土自然算可用陆地。
  - `_is_empty_for_auto(type, c)` 分解为：建筑类型只检查 `buildings.has(c)`；`land` 类型检查 `not fills.has(c) and natural_terrain(c) == "water"`；码头检查 `is_open_water(c) and has_land_adjacent(c)`。
- **验证**：400 步 400 成功；1500 步 1500 成功，1514 地块，向外扩展到 56.6 格。

### 1.7 最终目标被前置步骤“顺带完成”

- **现象**：初版最终目标为“开启自动生长，地块 ≥20”。目标 1–5 完成后玩家最少已有 14 + 7 = 21 块，一开自动就直接完成，看不到自动生长过程。
- **修复**：目标改为“地块达到 **24** 个”；`auto_on=false` 时进度封顶显示 23，不让玩家在开启前就“预完成”。`tests/test_model.gd` 验证最少 3 步自动生长后完成。

### 1.8 填平小湖后睡莲仍在草地上

- **现象**：`TerrainLayer._draw_pond_life()` 无条件为 `STARTER_POND` 两个坐标画睡莲/涟漪，即使浮土已经覆盖。
- **修复**：`if model.fills.has(pc) or model.buildings.has(pc): continue`；水面色带只在该格 `terr == "water"` 时走小湖专用色。

### 1.9 起始岛太大太方、码头被底部调色板挡住

- **现象**：初版用简单的径向噪声抬高，起始岛半径达 13 格、南侧大块空白陆地；码头生成在 `(6,9)` 屏幕外/调色板下；每个格子的内高光把地面变成明显棋盘格。
- **修复**：
  - 起始岛改为角向波瓣 + 平滑混合（见 DESIGN 4.1），岛半径约 6 格；起始码头移到东岸 `(6,1)`；
  - 镜头初始位置 `(84, 92)`、缩放 `1.22`，让主街/码头/小湖都在 HUD 之外；
  - 地表内高光透明度从 0.23 降到 0.07，加入低透明度有机苔藓晕染；
  - 小湖从“方框水洞”改为小湖专用色 + 绿岸描边 + 睡莲/涟漪，不再走海浪泡沫。

### 1.10 软件渲染帧率过低（7.6 FPS）与地形烘焙

- **测量**：云主机无 GPU，Mesa llvmpipe + Xvfb 1440×900。加 `--print-stats` 后每 2 秒输出 `fps / auto_steps / camera`。逐层隐藏实验结果（详见 `TEST_REPORT.md`）：
  - 全开：7.6 FPS；隐藏地形：193.5 FPS → **瓶颈几乎全在地形层的上千条矢量命令**。
  - 隐藏 HUD：9.2 FPS；隐藏 Entity+FX：8.5 FPS；隐藏全屏 Shader：7.6 FPS（Shader 不是瓶颈）。
- **修复 1：地表烘焙成单张纹理**：
  - 新增 `TerrainPainter`（原矢量绘制逻辑）与 `TerrainLayer`（控制器）。
  - `TerrainLayer` 内部创建 `SubViewport`（尺寸 `ceil(视口 + 2×140)`），把 Painter 缩放 `zoom` 并平移到烘焙坐标；`render_target_update_mode = UPDATE_ONCE`，只绘制一次；主层用 `draw_texture_rect(viewport.get_texture(), Rect2(bakeCam − px/(2·zoom), px/zoom))` 显示。
  - 镜头移动在 104 逻辑像素余量内不重烘焙；缩放/窗口尺寸变化、浮土、小径、玩家放置/拆除才重烘焙。
  - 结果：全开从 7.6 → 约 15–18 FPS；自动生长中约 10–14 FPS；在真实 GPU 上则是 1 个全屏 quad。
- **修复 2：HUD 按需重绘**：`hud.advance()` 只在菜单/toast/banner、悬停变化、静置过渡、鼠标移动、自动按钮呼吸、解锁闪烁等情况下 `queue_redraw()`；修复了一个隐藏 bug：`card_flash` 解锁后永不过期，导致每帧重绘（现在 2.4 秒后清理）。
- **修复 3：世界动态层约 30 FPS 更新**（`_world_anim_accum >= 0.031`），镜头/悬停坐标仍逐帧更新；自动生长放置房屋等不改变地面的建筑不再触发地表重烘焙。
- **修复 4：`dt` 钳制从 0.05 调到 0.1**，低帧率下计时器更接近真实时间。
- **踩坑注意**：
  - 烘焙坐标如果只按 `bakeCam` 居中而把 `half` 算成 `px/(2z)`，会少 10 px 边缘；Painter 内部 `half` 加 10px 保护，绘制范围覆盖整张纹理。
  - `SubViewport` 放在 `TerrainLayer` 下、`TerrainLayer._draw` 里使用其 `ViewportTexture` 不构成反馈环（写入在子 Viewport，读取在父视口）；首帧纹理内容由 `UPDATE_ONCE` 在下一渲染步更新，实测无黑屏。
  - Web 单线程导出同样支持该路径，Chromium 截图与交互验证通过。

### 1.11 静置模式下仍显示地块悬停红框

- **现象**：静置 4.5 秒后 HUD 和光标都隐藏了，但如果在水面/建筑上，世界层仍画着悬停轮廓和飘动的幽灵预览。
- **修复**：`_update_world_hover()` 在 `hud.ui_reveal < 0.28` 时调用 `fx_layer.set_hover(..., false, ...)`；静置截图现在只有世界与极淡的资源胶囊。

### 1.12 自动生长 + 远航时镜头被拉回旧镇

- **现象**：自动开启时点「启程远航」，落点只停留 4.5 秒，之后镜头跟随逻辑把相机一路拖回原镇。
- **修复**：`_update_auto_follow()` 中若相机与跟随目标距离 > `64×8.5` 像素则直接返回。新海域可安心浏览/叠岛；按 `H` 回起点后 4.5 秒恢复跟随。

### 1.13 toast 与新手提示重叠、点 toast 穿透到世界

- **修复**：`toasts.is_empty()` 时才绘制新手提示；`hud.handle_click()` / `is_over_ui()` 增加 toast 矩形命中，点击提示条不会在世界里误放地块。

### 1.14 菜单“重新开始”自动化测试不生效

- **现象**：xdotool 两次点击同一按钮，第二次没有触发重置。
- **原因**：两次点击之间隔着截图审阅（超过 3.2 秒），`restart_armed` 已自动解除——不是逻辑 bug。用同一命令 0.45 秒内连点两次，成功重置（objective 0、14 地块、32 潮贝、自动关闭、镜头回家）。
- **经验**：带计时的确认按钮的自动化测试要在同一条脚本里完成。

### 1.15 导出与 Web 相关问题

- **导出预设**：`export_presets.cfg` 手写三个预设（`Windows Desktop` / `Linux` / `Web`）；`binary_format/embed_pck=true` 产出单文件 exe / x86_64。`application/modify_resources=false`（Linux 云端没有 Windows 图标改写工具 / wine），exe 文件图标是 Godot 默认；游戏内窗口图标仍由 `config/icon="res://icon.svg"` 指定。
- **Web 必须单线程**：依据官方 Web 导出文档，`variant/thread_support=false`，使用 `web_nothreads_*` 模板；不需要 `Cross-Origin-Opener-Policy` / `Cross-Origin-Embedder-Policy` 头，直接 `python3 -m http.server` 即可。**不能 file:// 直接打开 index.html**。
- **Web 导出目录在工程内会被 Godot 扫描**：`release/web/` 下生成的 png `.import` 文件会出现在导出目录，打包前 `find release/web -name '*.import' -delete`；`export_presets.cfg` 的 `exclude_filter` 排除 `release/*,docs/*,tests/*,tools/*,*.md,assets/credits/*,assets/fonts/OFL.txt`。
- **Chromium WebGL 测试参数**：`--use-gl=angle --use-angle=swiftshader --enable-unsafe-swiftshader --ignore-gpu-blocklist --no-sandbox`；用 Playwright 打开 `http://127.0.0.1:8765/index.html`，等待约 18 秒完成 pck/wasm 加载。
- **音频驱动**：云主机没有声卡，启动日志会有 `ALSA lib … cannot find card '0'`，随后 `All audio drivers failed, falling back to the dummy driver`。这不是游戏脚本错误；本地有声卡时正常输出。Web 自动播放限制：在首次点击时重新调用 `music_player.play()`。

### 1.16 中文显示与字体

- Godot 内置回退字体在不同平台对中文覆盖不稳定；将 **霞鹜文楷 Medium**（OFL 1.1，25MB）打包进 `assets/fonts/` 并通过 `project.godot` 的 `gui/theme/custom_font` 指定为默认字体；HUD/特效/按钮的 `draw_string` 统一 `preload` 同一字体。
- 字体只保留 Medium 一个字重，Regular 删除，减少 ~25MB 包体。
- 注意 `StyleBoxFlat` 的圆角/描边 API 需要 `int`（`set_corner_radius_all(int)`、`set_border_width_all(int)`），自绘 HUD 的 `Art.rrect()` 已封装。

## 2. 常用调试命令

```bash
GODOT=/home/user/tools/godot/Godot_v4.8-stable_linux.x86_64

# 只跑数据层/流程测试（不会打开窗口）
timeout 90 "$GODOT" --headless --path . -s tests/test_model.gd

# 无渲染快速启动，只检查脚本是否可编译
timeout 20 "$GODOT" --headless --path . --quit-after 25 -- --fresh

# 在虚拟显示器上跑源码并输出 FPS 统计（软件渲染）
DISPLAY=:99 LIBGL_ALWAYS_SOFTWARE=1 XDG_DATA_HOME=/tmp/tf_test \
  "$GODOT" --path . --resolution 1440x900 --position 40,40 -- --fresh --print-stats

# 虚拟显示器上截图（窗口 ID 用 xwininfo 取）
WID=$(xwininfo -root -tree | grep -i 'Godot_Engine' | awk '{print $1}' | head -1)
import -display :99 -window "$WID" shot.png

# 导出
"$GODOT" --headless --path . --import
"$GODOT" --headless --path . --export-release "Linux" release/linux/Tidefold.x86_64
"$GODOT" --headless --path . --export-release "Windows Desktop" release/windows/Tidefold.exe
"$GODOT" --headless --path . --export-release "Web" release/web/index.html
```

## 3. 尚未解决 / 有意保留的限制

- 云端无法运行 Windows GUI，`Tidefold.exe` 仅做了导出成功与模板/包体检查；同源 Linux 导出与 Web 已实测。
- Windows 可执行文件未内嵌自定义图标与数字签名；不影响运行。
- 软件渲染下 12–18 FPS 是 llvmpipe 在 1440×900 的实测值；没有硬件 GPU 数据。
- 云端无法监听音频；仅完成数据/加载/调用验证与波形峰值检查。
- 存档没有做跨版本迁移；`SAVE_VERSION` 不匹配时直接开新局。
