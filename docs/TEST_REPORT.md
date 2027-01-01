# 测试与验收报告 · 潮屿叠境

测试日期：2027-01-01（UTC+8）
引擎：Godot 4.8.stable.official.6b1d9928d
环境：云端 Linux x86_64（3.9GB 内存，**无 GPU、无声卡**），Mesa llvmpipe 软件 OpenGL 4.5 + Xvfb 1920×1080；Chromium headless（WebGL 2.0 / SwiftShader）；Python 3.12 + Playwright。

## 1. 自动化测试（数据层 + 完整目标链）

命令：

```bash
GODOT_BIN=/home/user/tools/godot/Godot_v4.8-stable_linux.x86_64 bash tests/run_tests.sh
```

结果：**67 项断言全部通过，0 失败**（退出码 0）。日志原文见 `tests/last_test_output.txt`。

| 组别 | 覆盖内容 | 结果 |
|---|---|---|
| 1. 起始小镇与地形 | 14 个地块、16 居民、32 潮贝、东岸码头 (6,1)、小湖为自然水面且不可停码头、东岸 (6,2) 可停、已有小径不可叠房、初始锁定集市/灯塔 | 11/11 通过 |
| 2. 无限地形 | 同坐标高度确定、跨实例一致、600 个远海采样中 177 个为陆地（海陆并存）、远航在 (500,-320) 附近找到新岸 | 4/4 通过 |
| 3. 放置/拆除/经济 | 水面不可直接盖房、浮土填水变草甸、草甸可盖房、扣 2 潮贝、居民 +4、拆除返 4、草甸仍在、再拆恢复海面、空地拆除为空操作、4 秒税收≈tax_rate | 13/13 通过 |
| 4. 完整目标链 | 目标 1 民居→奖励 12+解锁集市；目标 2 三条小径（2/3 时仍在进行，3/3 完成）；目标 3 集市；目标 4 码头→解锁灯塔；目标 5 灯塔；目标 6 自动生长 3 步后地块 24 完成，且不会重复发奖 | 20/20 通过 |
| 5. 自动生长长跑 400 步 | 400/400 成功、414 地块（含 30 浮土）、134 民居、158 小径、20 集市、10 灯塔、27 码头、0 违规码头、0 违规陆地建筑、最远 23.2 格、浮土最远 7.8 格 | 11/11 通过 |
| 6. 存档往返 | JSON 往返后资源/人口/税收一致、地块数/目标一致、自动与解锁状态一致、建筑与浮土数量及位置/类型逐一还原、旧版本存档被拒绝、读档后自动生长继续成功 6 步 | 8/8 通过 |

### 1.1 额外压力测试：1500 步自动生长（headless）

| 指标 | 结果 |
|---|---|
| 成功 / 总步数 | **1500 / 1500**（0 失败） |
| 地块总数 | 1514（建筑 1484 + 浮土 30） |
| 分类 | 民居 521、小径 614、花园 132、集市 75、码头 105、灯塔 37 |
| 距起点最远建筑 | 56.6 格（已远超起始岛半径 ~6 格） |
| 浮土最远 | 7.8 格 |
| 耗时 | 约 8.84 秒（平均约 5.9 ms/步，含每步候选扫描） |

> 说明：压力测试的 `fills` 只有 30 格，是因为测试种子下起始岛外分布着天然陆桥/陆地，算法沿天然陆地继续扩张；在全是水的远海，浮土会持续铺出通道（第 5 组已验证浮土生成与在其上建造的完整链路）。另外，`tests` 中的 400 步测试结束于 414 块时浮土 30，两者一致。

## 2. 导出构建验收（Linux 导出，真实运行）

构建：`release/linux/Tidefold.x86_64`（ELF 64-bit x86-64，90MB，已内嵌 PCK）。
运行：Xvfb 1440×900 窗口，全新数据目录，`--fresh`。

### 2.1 从零通关全流程

使用 xdotool 模拟真实鼠标点击与键盘快捷键（`2` 民居、`3` 小径、`5` 集市、`6` 码头、`7` 灯塔、`G` 自动生长）：

| 步骤 | 操作 | 结果（读取自动存档核对） |
|---|---|---|
| 起始 | — | 目标 0，14 地块，32 潮贝，16 居民，自动关闭 |
| 1 | 选 `2`，点击草地 `(-3,0)` | 民居落成，目标 1 完成，+12 潮贝，解锁集市（存档 `player_place.house=1`） |
| 2 | 选 `3`，依次点击 `(-3,1)`、`(-4,0)`、`(-3,-1)` | 3 格小径落成，目标 2 完成，+10 潮贝（`path=3`） |
| 3 | 选 `5`，点击 `(4,2)` | 集市落成，目标 3 完成，+16 潮贝（`market=1`） |
| 4 | 选 `6`，点击西南岸开阔水面 `(-4,4)` | 码头落成，目标 4 完成，+14 潮贝，解锁灯塔（`dock=1`） |
| 5 | 选 `7`，点击东岸沙滩 `(5,3)` | 灯塔落成，目标 5 完成，+25 潮贝（`lighthouse=1`） |
| 6 | 按 `G` 开启自动生长，等待约 8.5 秒 | 自动步数 10，地块 31（≥24），目标 6 完成 → `objective_index=6`，`auto_on=true`，全部 7 种地块解锁，潮贝 125 |

**最终结果：`obj 6 / auto_on True / auto_steps 10 / blocks 31 / shells 125 / unlocked_all True`，全流程通过。**

### 2.2 其他交互验收（同一导出构建）

| 项目 | 操作 | 结果 |
|---|---|---|
| 浮土拖动连铺 | 选 `1`，在 (8,2)→(9,2) 海面按住左键拖过 | 自动存档出现 `fills=[[8,2],[9,2]]`，玩家 `land=2`，扣 4 潮贝 |
| 橡皮擦 | 选 `X`，依次点击两格浮土 | `fills=[]`，返还 2 潮贝，恢复海面 |
| 右键拆除 | 鼠标右键单击已建民居 | 建筑消失，地块 15→14，返还 +4 潮贝 |
| 双击确认重开 | 菜单 → 重新开始，0.45 秒内再点一次 | 目标 0、14 地块、32 潮贝、自动关闭、镜头回 `(84,92)`、玩家计数清零 |
| 自动存档续玩 | 放置民居并等待防抖写盘（目标 1、15 地块、55 潮贝）；结束进程后不带 `--fresh` 重启 | 恢复为目标 1、20 居民（16+4）、额外民居仍在 `(5,0)`、新手提示不再出现 |
| 菜单与帮助 | `Esc` 打开、点「操作指南」、返回、`Esc` 关闭 | 页面切换与关闭正常，菜单打开时自动步数保持不变（暂停） |
| 自动生长 + 远航 | 自动开启中，菜单 → 启程远航 | 相机飞至 `(1376,-646)`（区块 2,-2）；4 秒后相机仍为 `(1376,-646)` 而自动步数 25→30，未被拉回 |
| 返回起点 | 按 `H` | 镜头平滑回到起始海岸并提示「回到起始海岸」 |
| 静置 HUD | 无操作 ≥4.5 秒 | 目标/品牌/调色板/新手提示/光标全部收起，仅余右上 5 个 42% 透明胶囊；悬停红框也消失（见 `docs/screenshots/03_idle_quiet_canvas.png`） |
| 长时间自动生长 | 最终构建挂机观察数分钟 | 自动步数 146、地块 167（含 30 浮土、10 码头、3 灯塔、7 集市、10 花园）时截图 03；稍后菜单显示 219 地块、381 居民、1520 潮贝，城市持续向外扩张无停滞 |

## 3. Web 构建验收（Chromium headless）

- 构建：`release/web/`（Godot 4.8 单线程 no-threads，`index.wasm` 31MB、`index.pck` 17MB、`index.js` 277KB、`index.html` 5.4KB）。
- 通过 `python3 -m http.server 8765 --bind 127.0.0.1` 本地服务，Playwright + Chromium（SwiftShader WebGL2）。
- 结果：
  - 页面标题 `潮屿叠境 Tidefold`，canvas 尺寸 **1440×900**；
  - 控制台仅有 Godot 引擎正常日志（Engine v4.8、WebGL 2.0 Compatibility、Emscripten 6.0.12 single-threaded），无 pageerror / 资源加载失败；
  - 初始画面与 Linux 版一致（`docs/screenshots/06_web_initial.png`）；
  - `page.mouse.click(422,377)` 成功放置民居：弹出「目标达成 · 落成新居 / 已解锁新地块「集市」」，目标进入 02，集市卡解锁（`docs/screenshots/07_web_auto_growth.png` 为随后状态）；
  - `page.keyboard.press("g")` 成功开启自动生长：随后出现自动新增的民居、码头、浮动金币与镜头跟随，说明 Web 端点击、键盘、自动生长、地表烘焙均正常。
- 注意：Web 版必须经 HTTP 访问；`release/Tidefold-Web.zip` 中附带 `开始游戏.bat` 与 `serve.py`。

## 4. Windows 构建检查

- 文件：`release/windows/Tidefold.exe`，**PE32+ executable (GUI) x86-64, for MS Windows**，117MB（模板 ~100MB + 内嵌 PCK）。
- 由 Godot 4.8 官方 `windows_release_x86_64.exe` 模板导出，`binary_format/embed_pck=true`，无独立 pck 文件；导出日志无错误。
- 项目配置 `application/modify_resources=false`：未嵌入自定义 exe 图标，未做代码签名。
- **限制**：云端 Linux 环境无法实际启动 Windows GUI，因此没有做 Windows 运行时点击测试；运行逻辑与 Linux 导出、Web 导出共用同一套 GDScript 与资源包，且 Linux 导出与 Web 构建均已完成真实运行验证。

## 5. 性能记录（软件渲染，无 GPU）

`--print-stats` 每 2 秒输出一次。llvmpipe 软件光栅化，1440×900：

| 场景 | 帧率（约） |
|---|---:|
| 优化前全开（地形矢量实时绘制） | 7.6 FPS |
| 分层定位：隐藏地形，其余保留 | 193.5 FPS |
| 优化后静置（无操作，自动关闭） | 14–18 FPS |
| 优化后自动生长 + 镜头跟随中 | 10–14 FPS |

优化措施与各层开销：见 `docs/GODOT_NOTES.md` 第 1.10 节与 `docs/DESIGN.md` 第 6 节。**没有硬件 GPU 可用于真实帧率测试**；上述数字是纯 CPU 软件光栅化的保守下界，不代表本机显卡表现。

自动生长节拍：设计 0.62 秒/步。在软件渲染 10–14 FPS 下（`dt` 上限 0.1 秒）实际约 0.8–1.0 步/秒；60 FPS 设备上为 0.62 秒/步。两项自动测试中完成 6 步目标链均正常。

## 6. 截图证据（均为真实构建捕获）

| 文件 | 内容 | 来源 |
|---|---|---|
| `docs/screenshots/01_initial_hud.png` | 最终导出构建启动画面（目标 01、三户起始村落、新手提示） | Linux 导出 + Xvfb |
| `docs/screenshots/02_auto_grown_town.png` | 自动生长后的密集海滨城镇，目标胶囊显示「群岛已苏醒」 | Linux 导出 + Xvfb |
| `docs/screenshots/03_idle_quiet_canvas.png` | 静置纯画布模式（自动步数 146 / 167 地块），仅余 42% 透明资源胶囊 | Linux 导出 + Xvfb |
| `docs/screenshots/04_menu.png` | 暂停菜单（219 地块 / 381 居民 / 1520 潮贝） | Linux 导出 + Xvfb |
| `docs/screenshots/05_help.png` | 操作指南页 | Linux 导出 + Xvfb |
| `docs/screenshots/06_web_initial.png` | Web 版初始画面（Chromium） | Web 导出 + Playwright |
| `docs/screenshots/07_web_auto_growth.png` | Web 版点击放置 + 自动生长中 | Web 导出 + Playwright |

## 6.1 压缩包复核

| 压缩包 | 结果 |
|---|---|
| `Tidefold-Windows-x64.zip`（52.4MB，5 文件） | 含 `Tidefold.exe`、快速开始、README、LICENSE、OFL；`testzip` 通过 |
| `Tidefold-Linux-x64.zip`（45.6MB，6 文件） | 解压到 `/tmp` 后 `Start_Tidefold.sh` 与 `Tidefold.x86_64` 保持 `rwxr-xr-x`；`Start_Tidefold.sh --resolution 1440x900 -- --fresh` 启动日志显示引擎与 OpenGL 正常初始化（仅无声卡 ALSA 警告），无脚本错误 |
| `Tidefold-Web.zip`（25.9MB，15 文件） | 含 wasm/pck/js/html、图标、`serve.py`、`开始游戏.bat`、`start_server.sh`、Web 说明；不含 `.import` 垃圾文件 |
| `Tidefold-Source.zip`（约 20MB，61+ 文件） | 解压到全新目录后执行 `tests/run_tests.sh`，脚本自动完成首次 `--import`，67 项断言 0 失败 |

`tests/run_tests.sh` 会在缺少 `.godot/global_script_class_cache.cfg` 时先自动 `--headless --import`，因此从源码包直接跑测试也能通过。

## 7. 验收结论

| 验收条件 | 状态 | 说明 |
|---|---|---|
| 1. 完成的可玩流程 | **通过** | 数据层 67 项断言 + Linux 导出构建从零通关 6 段目标 + 自动无限生长 + 存读档 + 重开；Web 端也验证点击/键盘/自动生长 |
| 2. 所有游戏资产可网络搜索、可复用 | **通过** | 代码 MIT，原创美术/音频 CC0，字体 OFL 1.1 附许可全文；无外部贴图/模型/采样；来源与替换建议见 `ASSET_SOURCES.md` |
| 3. 克制 UI，无操作时 95%+ 是游戏画面 | **通过** | 启动即游戏；静置 4.5 秒后只余 14,000px²（1.08%）半透明小胶囊，98.9% 无遮挡实时场景；全 HUD 边界盒展开也仅约 7.8% |
| 4. 收集文档：Godot skill、媒体生成 skill | **通过** | 无现成 Godot 技能 → 官方文档 + `GODOT_NOTES.md` 16 类问题记录；`doubao-creative-design` 技能规则 + 素材策略见 `MEDIA_SKILL_NOTES.md` |
| 5. 交付整个游戏，本地可玩 | **通过（附环境限制说明）** | Windows 单文件 exe + Linux 单文件二进制 + Web + 完整源码。Linux/Web 已实测；Windows GUI 未能在云端启动测试；无 GPU/声卡故未测真实帧率与听感 |
