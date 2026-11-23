"""
The local server answers only its own pages (section 4k, item 11; November 23, 2026).

Any web page you visit can send a request to http://localhost:8080. Without a check, a
hostile page could log events or change settings while the app runs. Two checks stop it:

- Host: without --lan, the request must be addressed to localhost, 127.0.0.1 or [::1].
  This stops DNS rebinding (a foreign name pointed at this Mac).
- Origin: when the browser sends one, it must be the same host the request went to.
  This stops cross-site requests. Shortcuts, curl and the menu bar tool send no Origin.
"""
import _sandbox  # noqa: F401

import http.client
import json
import sys
import threading
import unittest
from http.server import ThreadingHTTPServer
from pathlib import Path

sys.path.insert(0, str(Path(__file__).parent.parent))

import server  # noqa: E402
from server import HabitArenaHandler, request_allowed  # noqa: E402


class TestRule(unittest.TestCase):
    def test_own_pages(self):
        for host in ("localhost:8080", "127.0.0.1:8080", "[::1]:8080", "localhost", "LOCALHOST:9000"):
            self.assertTrue(request_allowed(host, None, lan=False), host)
            self.assertTrue(request_allowed(host, f"http://{host.lower()}", lan=False), host)

    def test_a_foreign_name_pointed_at_this_mac(self):
        self.assertFalse(request_allowed("evil.example:8080", None, lan=False))
        self.assertFalse(request_allowed("evil.example:8080", "http://evil.example:8080", lan=False))
        self.assertFalse(request_allowed("", None, lan=False))
        self.assertFalse(request_allowed(None, None, lan=False))
        self.assertFalse(request_allowed("localhost.evil.example", None, lan=False))

    def test_another_site_calling_in(self):
        self.assertFalse(request_allowed("localhost:8080", "https://evil.example", lan=False))
        self.assertFalse(request_allowed("localhost:8080", "http://localhost:9999", lan=False))
        self.assertFalse(request_allowed("localhost:8080", "null", lan=False))
        self.assertFalse(request_allowed("127.0.0.1:8080", "http://localhost:8080", lan=False))

    def test_lan_mode_takes_any_host_but_still_checks_origin(self):
        self.assertTrue(request_allowed("wills-mac.local:8080", None, lan=True))
        self.assertTrue(request_allowed("wills-mac.local:8080", "http://wills-mac.local:8080", lan=True))
        self.assertTrue(request_allowed("192.168.1.20:8080", "http://192.168.1.20:8080", lan=True))
        self.assertFalse(request_allowed("wills-mac.local:8080", "https://evil.example", lan=True))
        self.assertFalse(request_allowed("", None, lan=True))


class TestLiveServer(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.httpd = ThreadingHTTPServer(("127.0.0.1", 0), HabitArenaHandler)
        cls.port = cls.httpd.server_address[1]
        threading.Thread(target=cls.httpd.serve_forever, daemon=True).start()

    @classmethod
    def tearDownClass(cls):
        cls.httpd.shutdown()
        cls.httpd.server_close()

    def call(self, method, path, headers=None, body=None):
        conn = http.client.HTTPConnection("127.0.0.1", self.port, timeout=10)
        try:
            conn.putrequest(method, path, skip_host=True)
            head = {"Host": f"127.0.0.1:{self.port}"}
            head.update(headers or {})
            data = json.dumps(body).encode("utf-8") if body is not None else b""
            if method == "POST":
                head["Content-Length"] = str(len(data))
            for k, v in head.items():
                conn.putheader(k, v)
            conn.endheaders()
            if data:
                conn.send(data)
            r = conn.getresponse()
            return r.status, r.read()
        finally:
            conn.close()

    def events(self):
        from core.events import get_events_dir
        return sum(len(f.read_text(encoding="utf-8").splitlines()) for f in get_events_dir().glob("*.jsonl"))

    def test_own_request_works(self):
        status, _ = self.call("GET", "/api/rules")
        self.assertEqual(status, 200)
        status, _ = self.call("GET", "/")
        self.assertEqual(status, 200)

    def test_cross_site_post_is_refused_and_writes_nothing(self):
        before = self.events()
        status, raw = self.call("POST", "/api/champions", {"Origin": "https://evil.example", "Content-Type": "text/plain"},
                                {"name": "Planted", "role": "School"})
        self.assertEqual(status, 403)
        self.assertEqual(json.loads(raw)["code"], "foreign_request")
        self.assertEqual(self.events(), before)

    def test_cross_site_read_is_refused(self):
        status, _ = self.call("GET", "/api/state", {"Origin": "https://evil.example"})
        self.assertEqual(status, 403)

    def test_rebound_name_is_refused(self):
        for path in ("/api/state", "/", "/js/main.js"):
            status, _ = self.call("GET", path, {"Host": f"evil.example:{self.port}"})
            self.assertEqual(status, 403, path)
        status, _ = self.call("HEAD", "/", {"Host": f"evil.example:{self.port}"})
        self.assertEqual(status, 403)

    def test_lan_mode(self):
        old = server.LAN_MODE
        server.LAN_MODE = True
        try:
            status, _ = self.call("GET", "/api/rules", {"Host": f"wills-mac.local:{self.port}"})
            self.assertEqual(status, 200)
            status, _ = self.call("GET", "/api/rules", {"Host": f"wills-mac.local:{self.port}", "Origin": "https://evil.example"})
            self.assertEqual(status, 403)
        finally:
            server.LAN_MODE = old


if __name__ == "__main__":
    unittest.main()
