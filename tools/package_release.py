#!/usr/bin/env python3
"""潮屿叠境 · 发布打包脚本
把已经导出的 Windows / Linux / Web 构建与源码、说明、许可以压缩包形式整理到 release/。
用法：python3 tools/package_release.py
"""
import os
import time
import zipfile

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
REL = os.path.join(ROOT, "release")

QUICK_WIN = """潮屿叠境 Tidefold · Windows 快速开始
====================================

1. 解压整个压缩包到任意文件夹（建议路径不含特殊符号）。
2. 双击 Tidefold.exe 启动。无需安装 Godot 或其他运行库。
3. 首次运行如出现 Windows SmartScreen 提示，点「更多信息 → 仍要运行」。
   （本构建未做数字签名；游戏本身完全离线，不联网。）

怎么玩
------
左键点击/拖动：放置当前地块     右键点击：拆除（返还一半潮贝）
右键拖动/中键拖动/空格+左键拖动：平移     滚轮：缩放
WASD/方向键：平移     H：回起点     G：自动生长     X：橡皮擦
1-7：浮土/民居/小径/花园/集市/码头/灯塔     Esc：菜单     F11：全屏

按目标胶囊依次完成 6 个目标，或直接点右上角「自动生长」看小镇自己长大。
更完整说明见随包 README.md 与 docs/PLAY_GUIDE.md（完整文档在源码包与工程目录）。

存档位置：%APPDATA%\\Godot\\app_userdata\\潮屿叠境 Tidefold\\tidefold_save.json
（自动保存；菜单 → 重新开始 可随时重开。）

许可：代码 MIT；原创美术/音频 CC0；字体 LXGW WenKai OFL 1.1（见 LICENSE 与 assets/fonts/OFL.txt）。
Godot Engine 4.8 (MIT) 已内嵌于 exe。
"""

QUICK_LINUX = """潮屿叠境 Tidefold · Linux 快速开始
==================================

1. 解压整个压缩包。
2. 双击 Start_Tidefold.sh，或在终端执行：
     chmod +x Tidefold.x86_64 Start_Tidefold.sh
     ./Tidefold.x86_64
   需要支持 OpenGL 3.3 / GL Compatibility 的桌面环境（X11 或 XWayland）。

操作同 Windows 版：
左键点击/拖动：放置/连铺     右键点击：拆除
右键拖动/中键拖动/空格+左键拖动：平移     滚轮：缩放
WASD/方向键：平移   H：回起点   G：自动生长   X：橡皮擦
1-7：浮土/民居/小径/花园/集市/码头/灯塔   Esc：菜单   F11：全屏

存档位置：~/.local/share/godot/app_userdata/潮屿叠境 Tidefold/tidefold_save.json

许可：代码 MIT；原创美术/音频 CC0；字体 LXGW WenKai OFL 1.1（见 LICENSE）。
Godot Engine 4.8 (MIT) 已内嵌于可执行文件。
"""

QUICK_WEB = """潮屿叠境 Tidefold · Web 版快速开始
================================

本目录已经是构建好的网页游戏，但浏览器不允许通过 file:// 加载 wasm 与 pck，
所以不能直接双击 index.html，必须用本地 HTTP 服务器打开：

Windows：
  双击「开始游戏.bat」。它会调用 Python 3 的本地服务器并自动打开浏览器。
  如果电脑没有安装 Python：任选其一
    - 安装 Python 3（勾选 Add to PATH）后再双击；
    - 或安装 Node.js 后在本目录执行：npx http-server -p 8765
    - 或用任何静态文件服务器托管本目录，然后访问 index.html。

Linux / macOS：
  ./start_server.sh
  或：python3 serve.py
  或：python3 -m http.server 8765
  然后打开 http://127.0.0.1:8765/index.html

说明：
- 本版本为 Godot 4.8 单线程 Web 导出，不需要 COOP/COEP 头。
- 首次点击画布后音频才会播放（浏览器自动播放限制）。
- 建议使用 Chrome / Edge / Firefox 桌面版；1440×900 或更大窗口体验更佳。
- 存档保存在浏览器 IndexedDB（user://tidefold_save.json）；清站点数据会重置存档。
- 本地游戏推荐 Windows / Linux 桌面版（性能更好、存档独立）。

操作：左键放置 · 右键拆除 · 滚轮缩放 · 右键/中键拖动平移 · 1-7 选地块 · X 橡皮 · G 自动生长 · Esc 菜单。
许可：代码 MIT；原创美术/音频 CC0；字体 LXGW WenKai OFL 1.1（见 LICENSE）。Godot Engine 4.8 (MIT)。
"""


def add_file(zf, src, arcname, mode=0o644):
    st = os.stat(src)
    zi = zipfile.ZipInfo(arcname, date_time=time.localtime(st.st_mtime)[:6])
    zi.compress_type = zipfile.ZIP_DEFLATED
    zi.external_attr = (mode & 0xFFFF) << 16
    zi.file_size = st.st_size
    with open(src, "rb") as f:
        zf.writestr(zi, f.read())


def add_text(zf, text, arcname, mode=0o644):
    zi = zipfile.ZipInfo(arcname, date_time=time.localtime()[:6])
    zi.compress_type = zipfile.ZIP_DEFLATED
    zi.external_attr = (mode & 0xFFFF) << 16
    zf.writestr(zi, text.encode("utf-8"))


def pack_windows():
    out = os.path.join(REL, "Tidefold-Windows-x64.zip")
    with zipfile.ZipFile(out, "w", zipfile.ZIP_DEFLATED, compresslevel=6) as zf:
        add_file(zf, os.path.join(REL, "windows", "Tidefold.exe"), "Tidefold/Tidefold.exe", 0o755)
        add_text(zf, QUICK_WIN, "Tidefold/快速开始.txt")
        add_file(zf, os.path.join(ROOT, "README.md"), "Tidefold/README.md")
        add_file(zf, os.path.join(ROOT, "LICENSE"), "Tidefold/LICENSE")
        add_file(zf, os.path.join(ROOT, "assets", "fonts", "OFL.txt"), "Tidefold/assets/fonts/OFL.txt")
    return out


def pack_linux():
    out = os.path.join(REL, "Tidefold-Linux-x64.zip")
    with zipfile.ZipFile(out, "w", zipfile.ZIP_DEFLATED, compresslevel=6) as zf:
        add_file(zf, os.path.join(REL, "linux", "Tidefold.x86_64"), "Tidefold/Tidefold.x86_64", 0o755)
        add_text(zf, "#!/usr/bin/env bash\ncd \"$(dirname \"$0\")\"\nchmod +x ./Tidefold.x86_64 2>/dev/null || true\nexec ./Tidefold.x86_64 \"$@\"\n", "Tidefold/Start_Tidefold.sh", 0o755)
        add_text(zf, QUICK_LINUX, "Tidefold/快速开始.txt")
        add_file(zf, os.path.join(ROOT, "README.md"), "Tidefold/README.md")
        add_file(zf, os.path.join(ROOT, "LICENSE"), "Tidefold/LICENSE")
        add_file(zf, os.path.join(ROOT, "assets", "fonts", "OFL.txt"), "Tidefold/assets/fonts/OFL.txt")
    return out


def pack_web():
    out = os.path.join(REL, "Tidefold-Web.zip")
    webdir = os.path.join(REL, "web")
    with zipfile.ZipFile(out, "w", zipfile.ZIP_DEFLATED, compresslevel=6) as zf:
        for name in sorted(os.listdir(webdir)):
            if name.endswith(".import") or name.endswith(".md") or name == "__pycache__":
                continue
            src = os.path.join(webdir, name)
            if not os.path.isfile(src):
                continue
            mode = 0o755 if (name.endswith(".sh") or name.endswith(".py")) else 0o644
            add_file(zf, src, "Tidefold-Web/" + name, mode)
        add_text(zf, QUICK_WEB, "Tidefold-Web/README_Web.txt")
        add_file(zf, os.path.join(ROOT, "README.md"), "Tidefold-Web/README.md")
        add_file(zf, os.path.join(ROOT, "LICENSE"), "Tidefold-Web/LICENSE")
    return out


def pack_source():
    out = os.path.join(REL, "Tidefold-Source.zip")
    skip_dirs = {".godot", "release", ".tmp-tool-results", "__pycache__", ".git"}
    skip_exts = {".import", ".pyc"}
    with zipfile.ZipFile(out, "w", zipfile.ZIP_DEFLATED, compresslevel=6) as zf:
        for dirpath, dirnames, filenames in os.walk(ROOT):
            dirnames[:] = sorted(d for d in dirnames if d not in skip_dirs)
            for fn in sorted(filenames):
                if os.path.splitext(fn)[1] in skip_exts:
                    continue
                if fn == "export_presets.cfg.bak" or fn.endswith(".tmp"):
                    continue
                src = os.path.join(dirpath, fn)
                rel = os.path.relpath(src, ROOT)
                mode = 0o755 if (rel.endswith(".sh") or rel.endswith(".py")) else 0o644
                add_file(zf, src, "Tidefold-Source/" + rel.replace(os.sep, "/"), mode)
    return out


def main():
    os.makedirs(REL, exist_ok=True)
    made = [pack_windows(), pack_linux(), pack_web(), pack_source()]
    for p in made:
        with zipfile.ZipFile(p) as zf:
            bad = zf.testzip()
            n = len(zf.namelist())
        print(f"{os.path.basename(p):32s} {os.path.getsize(p)/1048576:7.1f} MB  files={n:3d}  test={'OK' if bad is None else 'BAD:'+bad}")


if __name__ == "__main__":
    main()
