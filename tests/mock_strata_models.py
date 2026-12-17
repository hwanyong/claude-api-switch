#!/usr/bin/env python3
"""Card k44: a Strata-like mock on 127.0.0.1 that answers GET /v1/models after a delay.

usage: python3 -I tests/mock_strata_models.py <port> <delay ms> <log file>
GET /v1/models lists `mock-model` (meta.n_ctx 200000) after <delay ms>; any other path is 404.
Each request appends `<epoch ms> <METHOD> <path>` to the log file; no header value is recorded.
"""
import json, sys, threading, time
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer

port, delay_ms, log_path = int(sys.argv[1]), int(sys.argv[2]), sys.argv[3]
lock = threading.Lock()
body = json.dumps({"object": "list",
                   "data": [{"id": "mock-model", "object": "model", "meta": {"n_ctx": 200000}}]}).encode()


class H(BaseHTTPRequestHandler):
    def do_GET(self):
        with lock, open(log_path, "a") as f:
            f.write(f"{int(time.time() * 1000)} GET {self.path}\n")
        if not self.path.split("?")[0].startswith("/v1/models"):
            self.send_response(404)
            self.send_header("Content-Length", "0")
            self.end_headers()
            return
        time.sleep(delay_ms / 1000)
        self.send_response(200)
        self.send_header("Content-Type", "application/json")
        self.send_header("Content-Length", str(len(body)))
        self.end_headers()
        self.wfile.write(body)

    def log_message(self, *a):
        pass


ThreadingHTTPServer(("127.0.0.1", port), H).serve_forever()
