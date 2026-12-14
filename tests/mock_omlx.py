#!/usr/bin/env python3
"""Mock oMLX on 127.0.0.1: the three GETs claude-switch reads, answered with responses recorded
from oMLX 0.8.6rc2 (model_path removed), and 400 to the empty-body route probes.

usage: mock_omlx.py <port> <key file>
The key file holds a test key. /v1/models/status and /api/status answer 401 without it.
"""
import http.server, json, os, sys
here = os.path.dirname(os.path.abspath(__file__))
key = open(sys.argv[2]).read().strip()
files = [('/health', 'mock_omlx_health.json'),
         ('/v1/models/status', 'mock_omlx_models_status.json'),
         ('/api/status', 'mock_omlx_api_status.json')]
bodies = {path: open(os.path.join(here, name)).read() for path, name in files}
class H(http.server.BaseHTTPRequestHandler):
    def send(self, code, body):
        b = body.encode()
        self.send_response(code); self.send_header('Content-Type', 'application/json')
        self.send_header('Content-Length', str(len(b))); self.end_headers(); self.wfile.write(b)
    def authed(self):
        return self.headers.get('Authorization') == 'Bearer ' + key
    def do_GET(self):
        if self.path == '/health': return self.send(200, bodies['/health'])
        if self.path in bodies: return self.send(200 if self.authed() else 401, bodies[self.path] if self.authed() else '{"error":"unauthorized"}')
        self.send(404, '{}')
    def do_POST(self):
        n = int(self.headers.get('Content-Length') or 0); self.rfile.read(n)
        if self.path in ('/v1/messages', '/v1/responses'): return self.send(400, '{"error":"empty body"}')
        self.send(404, '{}')
http.server.ThreadingHTTPServer(('127.0.0.1', int(sys.argv[1])), H).serve_forever()
