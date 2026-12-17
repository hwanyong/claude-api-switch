#!/usr/bin/env python3
"""Card k52: an LM Studio-like mock on 127.0.0.1.

usage: python3 -I tests/mock_lmstudio.py <port> <with-window|without-window>
GET /v1/models lists `loaded-model` and `idle-model` with no window field (as LM Studio does).
GET /api/v0/models lists the same two ids. with-window: `loaded-model` has loaded_context_length 8192
and max_context_length 131072, `idle-model` has max_context_length 65536. without-window: neither
field. Any other path is 404.
"""
import json, sys
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer

port, mode = int(sys.argv[1]), sys.argv[2]
v1 = {"object": "list", "data": [{"id": "loaded-model", "object": "model"}, {"id": "idle-model", "object": "model"}]}
loaded = {"id": "loaded-model", "object": "model", "type": "llm", "state": "loaded"}
idle = {"id": "idle-model", "object": "model", "type": "llm", "state": "not-loaded"}
if mode == "with-window":
    loaded.update(loaded_context_length=8192, max_context_length=131072)
    idle.update(max_context_length=65536)
v0 = {"object": "list", "data": [loaded, idle]}


class H(BaseHTTPRequestHandler):
    def do_GET(self):
        path = self.path.split("?")[0]
        body = {"/v1/models": v1, "/api/v0/models": v0}.get(path)
        if body is None:
            self.send_response(404)
            self.send_header("Content-Length", "0")
            self.end_headers()
            return
        data = json.dumps(body).encode()
        self.send_response(200)
        self.send_header("Content-Type", "application/json")
        self.send_header("Content-Length", str(len(data)))
        self.end_headers()
        self.wfile.write(data)

    def log_message(self, *a):
        pass


ThreadingHTTPServer(("127.0.0.1", port), H).serve_forever()
