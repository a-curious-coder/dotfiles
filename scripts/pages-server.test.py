"""Self-check for pages-server.py: a real server on a spare port and a temp store."""
import importlib.util
import sys
import os
import tempfile
import threading
import time
import unittest
import urllib.request
from pathlib import Path
from urllib.error import HTTPError

sys.dont_write_bytecode = True  # keep __pycache__ out of the repo
spec = importlib.util.spec_from_file_location("pages_server", Path(__file__).with_name("pages-server.py"))
ps = importlib.util.module_from_spec(spec)
spec.loader.exec_module(ps)


class PagesServer(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.tmp = tempfile.TemporaryDirectory()
        cls.root = Path(cls.tmp.name) / "store"  # parent is ours too, so an escape is caught and cleaned up
        cls.srv = ps.serve(str(cls.root), 0)
        cls.base = f"http://127.0.0.1:{cls.srv.server_address[1]}"
        threading.Thread(target=cls.srv.serve_forever, daemon=True).start()

    @classmethod
    def tearDownClass(cls):
        cls.srv.shutdown()
        cls.srv.server_close()
        cls.tmp.cleanup()

    def req(self, method, path, body=None, login="me@example.com"):
        r = urllib.request.Request(self.base + path, data=body, method=method)
        if login:
            r.add_header("Tailscale-User-Login", login)
        try:
            with urllib.request.urlopen(r) as resp:
                return resp.status, resp.read().decode()
        except HTTPError as e:
            return e.code, e.read().decode()

    def test_put_then_get(self):
        self.assertEqual(self.req("PUT", "/mac/proj/a%20b.html", b"<title>A</title>hi"), (201, "/mac/proj/a%20b.html\n"))
        self.assertEqual(self.req("GET", "/mac/proj/a%20b.html"), (200, "<title>A</title>hi"))

    def test_put_needs_tailnet_login(self):
        self.assertEqual(self.req("PUT", "/mac/proj/x.html", b"x", login=None)[0], 403)
        self.assertFalse((self.root / "mac/proj/x.html").exists())

    def test_put_cannot_leave_store(self):
        for path in ("/mac/../../evil.html", "/mac/proj/..%2F..%2Fevil.html", "/mac/C:%5Cevil.html/x.html", "/a.html"):
            self.assertEqual(self.req("PUT", path, b"x")[0], 400, path)
        self.assertEqual(list(self.root.parent.rglob("evil.html")), [])

    def test_put_rejects_other_types(self):
        self.assertEqual(self.req("PUT", "/mac/proj/run.bat", b"x")[0], 400)

    def test_index_lists_newest_first(self):
        self.req("PUT", "/mac/old/o.html", b"<title>Old &amp; slow</title>")
        os.utime(self.root / "mac/old/o.html", (time.time() - 100, time.time() - 100))
        self.req("PUT", "/pc/new/n.html", b"<title><b>New</b></title>")
        status, body = self.req("GET", "/")
        self.assertEqual(status, 200)
        self.assertLess(body.index("&lt;b&gt;New"), body.index("Old &amp; slow"))  # titles escaped once, newest on top


if __name__ == "__main__":
    unittest.main()
