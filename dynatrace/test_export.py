import http.server, json, pathlib, tempfile, threading, unittest
import export


class Fake(http.server.BaseHTTPRequestHandler):
    seen = []
    def log_message(self, *a): pass
    def do_POST(self):
        body = json.loads(self.rfile.read(int(self.headers["Content-Length"])))
        Fake.seen.append((self.headers["Authorization"], body["query"]))
        self._send({"state": "RUNNING", "requestToken": "t 1"})
    def do_GET(self):
        self._send({"state": "SUCCEEDED", "result": {"records": [{"a": 1}]}})
    def _send(self, obj):
        b = json.dumps(obj).encode(); self.send_response(200); self.end_headers(); self.wfile.write(b)


class ExportTest(unittest.TestCase):
    def test_runs_every_query_for_the_window_and_polls(self):
        srv = http.server.HTTPServer(("127.0.0.1", 0), Fake)
        threading.Thread(target=srv.serve_forever, daemon=True).start()
        out = pathlib.Path(tempfile.mkdtemp())
        rc = export.main(["x", "2026-12-07T21:00:00Z", "2026-12-07T22:00:00Z", str(out)],
                         {"DT_ENV_URL": f"http://127.0.0.1:{srv.server_port}", "DT_READ_TOKEN": "secret"})
        srv.shutdown()
        self.assertEqual(rc, 0)
        n = len(list((pathlib.Path(export.__file__).parent / "dql").glob("*.dql")))
        self.assertEqual(len(list(out.glob("*.json"))), n)
        self.assertTrue(all(a == "Bearer secret" for a, _ in Fake.seen))
        self.assertTrue(all("2026-12-07T21:00:00Z" in q and "{from}" not in q for _, q in Fake.seen))


if __name__ == "__main__":
    unittest.main()
