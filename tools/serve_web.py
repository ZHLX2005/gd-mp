#!/usr/bin/env python3
"""潮屿叠境 Web 版本地静态服务器：自动打开浏览器并托管当前文件夹。"""
import functools
import http.server
import os
import socketserver
import threading
import webbrowser

PORT = 8765


class Handler(http.server.SimpleHTTPRequestHandler):
    def end_headers(self):
        self.send_header("Cache-Control", "no-store")
        super().end_headers()

    def log_message(self, fmt, *args):
        pass


def main():
    root = os.path.dirname(os.path.abspath(__file__))
    handler = functools.partial(Handler, directory=root)
    socketserver.TCPServer.allow_reuse_address = True
    with socketserver.TCPServer(("127.0.0.1", PORT), handler) as httpd:
        url = f"http://127.0.0.1:{PORT}/index.html"
        print("潮屿叠境 Web 版已启动：", url)
        print("保持本窗口开启；按 Ctrl+C 结束。")
        threading.Timer(0.8, lambda: webbrowser.open(url)).start()
        try:
            httpd.serve_forever()
        except KeyboardInterrupt:
            print("\n已结束。")


if __name__ == "__main__":
    main()
