"""pages: the tailnet page store. GET serves files, GET / lists pages newest first, PUT stores one file.

Runs on groot-windows behind `tailscale serve` (the `pages` node), which adds Tailscale-User-Login
to every tailnet request. It listens on 127.0.0.1 only, so that header proves a tailnet user sent it.
Usage: python pages-server.py <store dir> [port]
"""
import html
import os
import re
import sys
import tempfile
import time
from http.server import SimpleHTTPRequestHandler, ThreadingHTTPServer
from pathlib import Path
from urllib.parse import quote, unquote, urlsplit

UPLOAD_TYPES = {".html", ".htm", ".css", ".js", ".svg", ".png", ".jpg", ".jpeg", ".gif", ".webp", ".json"}
MAX_BYTES = 20 * 1024 * 1024
STYLE = """body{font:17px/1.5 -apple-system,system-ui,sans-serif;max-width:640px;margin:1.5rem auto;padding:0 1rem;color:#1d1d1f;background:#fbfbfa}
ul{list-style:none;padding:0}li{padding:.6rem 0;border-bottom:1px solid #ddd}a{color:inherit;font-weight:600}small{color:#777}
@media(prefers-color-scheme:dark){body{background:#161616;color:#e6e6e6}li{border-color:#333}}"""


def index_html(root: Path) -> str:
    pages = sorted((p for p in root.rglob("*.htm*") if p.parent != root), key=lambda p: p.stat().st_mtime, reverse=True)
    items = []
    for p in pages:
        rel = p.relative_to(root).as_posix()
        m = re.search(r"<title>(.*?)</title>", p.read_text(encoding="utf-8", errors="replace"), re.S | re.I)
        title = html.escape(html.unescape(m.group(1).strip())) if m else html.escape(p.stem)
        when = time.strftime("%d %b %H:%M", time.localtime(p.stat().st_mtime))
        items.append(f'<li><a href="/{quote(rel)}">{title}</a><br><small>{html.escape(p.parent.relative_to(root).as_posix())} &middot; {when}</small></li>')
    return (f'<!DOCTYPE html><html lang="en"><head><meta charset="utf-8"><meta name="viewport" content="width=device-width">'
            f'<title>pages</title><style>{STYLE}</style></head><body><h1>pages</h1><ul>\n{chr(10).join(items)}\n</ul></body></html>')


class Handler(SimpleHTTPRequestHandler):
    def send_body(self, code: int, body: str, ctype: str = "text/plain; charset=utf-8") -> None:
        data = body.encode()
        self.send_response(code)
        self.send_header("Content-Type", ctype)
        self.send_header("Content-Length", str(len(data)))
        self.end_headers()
        self.wfile.write(data)

    def do_GET(self) -> None:
        if urlsplit(self.path).path == "/":
            return self.send_body(200, index_html(Path(self.directory)), "text/html; charset=utf-8")
        super().do_GET()

    def do_PUT(self) -> None:
        if not self.headers.get("Tailscale-User-Login"):
            return self.send_body(403, "uploads need a tailnet login\n")
        parts = [p for p in unquote(urlsplit(self.path).path).split("/") if p]
        # Store layout is <device>/<project>/<file>, maybe deeper; never above the store.
        if len(parts) < 3 or any(p in (".", "..") or "\\" in p or ":" in p for p in parts):
            return self.send_body(400, "path must be /<device>/<project>/<file>\n")
        if Path(parts[-1]).suffix.lower() not in UPLOAD_TYPES:
            return self.send_body(400, f"file type not allowed: {sorted(UPLOAD_TYPES)}\n")
        size = int(self.headers.get("Content-Length") or -1)
        if not 0 <= size <= MAX_BYTES:
            return self.send_body(411 if size < 0 else 413, "need Content-Length up to 20 MB\n")
        dest = Path(self.directory).joinpath(*parts)
        dest.parent.mkdir(parents=True, exist_ok=True)
        fd, tmp = tempfile.mkstemp(dir=dest.parent)  # write then rename: a reader never sees half a page
        with os.fdopen(fd, "wb") as f:
            f.write(self.rfile.read(size))
        os.replace(tmp, dest)
        self.send_body(201, "/" + quote("/".join(parts)) + "\n")


def serve(root: str, port: int) -> ThreadingHTTPServer:
    Path(root).mkdir(parents=True, exist_ok=True)
    return ThreadingHTTPServer(("127.0.0.1", port), lambda *a: Handler(*a, directory=root))


if __name__ == "__main__":
    serve(sys.argv[1], int(sys.argv[2]) if len(sys.argv) > 2 else 8787).serve_forever()
