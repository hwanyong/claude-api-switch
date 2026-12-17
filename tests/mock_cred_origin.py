#!/usr/bin/env python3
"""Anthropic-compatible mock on 127.0.0.1 that records, for each request, the NAME of the credential
it carried, never the value. Card k30 runs two of these (A and B) to see which key reaches which address.

usage: python3 -I tests/mock_cred_origin.py <port> <server name> <keys file> <log file>
The keys file holds one `name<TAB>key` line per test key. Each request appends one log line:
  <server name> <METHOD> <path> x-api-key=<name> authorization=<name>
where <name> is the name of the matching key, `none` for an absent header, `empty` for an empty value
(`x-api-key: ""`, `Authorization: Bearer` with nothing after it), or for a value that is in no line
of the keys file `other(len=<length>,sk-ant|other)`: its length and whether it starts with `sk-ant-`,
not the value.
GET /health, /v1/models/status and /api/status answer with the oMLX responses in tests/ (the last two
only with a key from the keys file, as oMLX does); GET /v1/models lists `mock-model` and those models;
POST /v1/messages answers 401 without a key from the keys file (in x-api-key or as Bearer), else one
text turn, streamed when the request asks for it.
With the environment variable MOCK_MODELS_KEYED=1 GET /v1/models answers 401 without a key from the keys
file too, as a Strata engine does (card k51: the key of an instance file is told from a stale one by it).
With the environment variable MOCK_LOG_MODEL=1 the log line of each POST /v1/messages ends with
` model=<the model of the request body>` (card k54: the model a session asks for).
With the environment variable MOCK_MODELS_BEARER_ONLY=1 GET /v1/models answers 401 to a key sent in
`x-api-key` and 200 to the same key sent as Bearer (card k55: the second header of fetchModels).
"""
import json, os, sys, threading
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer

here = os.path.dirname(os.path.abspath(__file__))
port, server_name, keys_path, log_path = int(sys.argv[1]), sys.argv[2], sys.argv[3], sys.argv[4]
keys = {}
for line in open(keys_path):
    if "\t" in line:
        name, key = line.rstrip("\n").split("\t", 1)
        keys[key] = name
omlx = {path: open(os.path.join(here, name)).read() for path, name in [
    ("/health", "mock_omlx_health.json"),
    ("/v1/models/status", "mock_omlx_models_status.json"),
    ("/api/status", "mock_omlx_api_status.json")]}
omlx_ids = [m["id"] for m in json.loads(omlx["/v1/models/status"])["models"]]
lock = threading.Lock()
models_keyed = os.environ.get("MOCK_MODELS_KEYED") == "1"
log_model = os.environ.get("MOCK_LOG_MODEL") == "1"
bearer_only = os.environ.get("MOCK_MODELS_BEARER_ONLY") == "1"


def origin(value, prefix=""):
    if value is None:
        return "none"
    if prefix and value.startswith(prefix):
        value = value[len(prefix):]
    elif prefix and value == prefix.strip():
        value = ""
    if value == "":
        return "empty"
    if value in keys:
        return keys[value]
    # Not a test key: its length and whether it has the form of an Anthropic key or token, never the value.
    kind = "sk-ant" if value.startswith("sk-ant-") else "other"
    return f"other(len={len(value)},{kind})"


class H(BaseHTTPRequestHandler):
    def record(self, model=None):
        line = (f"{server_name} {self.command} {self.path} "
                f"x-api-key={origin(self.headers.get('x-api-key'))} "
                f"authorization={origin(self.headers.get('authorization'), 'Bearer ')}"
                f"{' model=' + model if model and log_model else ''}\n")
        with lock, open(log_path, "a") as f:
            f.write(line)

    def keyed(self):
        a = self.headers.get("authorization") or ""
        return (a.startswith("Bearer ") and a[7:] in keys) or self.headers.get("x-api-key") in keys

    def send(self, code, body, ctype="application/json"):
        b = body.encode()
        self.send_response(code)
        self.send_header("Content-Type", ctype)
        self.send_header("Content-Length", str(len(b)))
        self.end_headers()
        self.wfile.write(b)

    def do_GET(self):
        self.record()
        path = self.path.split("?")[0]
        if path == "/health":
            return self.send(200, omlx[path])
        if path in omlx:
            return self.send(200, omlx[path]) if self.keyed() else self.send(401, '{"error":"unauthorized"}')
        if path.startswith("/v1/models"):
            a = self.headers.get("authorization") or ""
            if bearer_only and not (a.startswith("Bearer ") and a[7:] in keys):
                return self.send(401, '{"error":"unauthorized"}')
            if models_keyed and not self.keyed():
                return self.send(401, '{"error":"unauthorized"}')
            data = [{"id": i, "object": "model", "meta": {"n_ctx": 200000}} for i in ["mock-model"] + omlx_ids]
            return self.send(200, json.dumps({"object": "list", "data": data}))
        self.send(404, "{}")

    def do_POST(self):
        raw = self.rfile.read(int(self.headers.get("content-length") or 0))
        try:
            req = json.loads(raw)
        except ValueError:
            req = {}
        self.record(req.get("model") if self.path.startswith("/v1/messages") else None)
        if not self.path.startswith("/v1/messages"):
            return self.send(404, "{}")
        if not self.keyed():
            return self.send(401, '{"type":"error","error":{"type":"authentication_error","message":"invalid x-api-key"}}')
        if self.path.startswith("/v1/messages/count_tokens"):
            return self.send(200, '{"input_tokens": 5}')
        model = req.get("model", "mock-model")
        text = f"MOCK_{server_name}_OK"
        if not req.get("stream"):
            return self.send(200, json.dumps({
                "id": "msg_mock", "type": "message", "role": "assistant", "model": model,
                "content": [{"type": "text", "text": text}], "stop_reason": "end_turn",
                "stop_sequence": None, "usage": {"input_tokens": 5, "output_tokens": 4}}))
        events = [
            ("message_start", {"type": "message_start", "message": {
                "id": "msg_mock", "type": "message", "role": "assistant", "content": [], "model": model,
                "usage": {"input_tokens": 5, "output_tokens": 4}}}),
            ("content_block_start", {"type": "content_block_start", "index": 0,
                                     "content_block": {"type": "text", "text": ""}}),
            ("content_block_delta", {"type": "content_block_delta", "index": 0,
                                     "delta": {"type": "text_delta", "text": text}}),
            ("content_block_stop", {"type": "content_block_stop", "index": 0}),
            ("message_delta", {"type": "message_delta", "delta": {"stop_reason": "end_turn", "stop_sequence": None},
                               "usage": {"output_tokens": 4}}),
            ("message_stop", {"type": "message_stop"})]
        body = "".join(f"event: {n}\ndata: {json.dumps(d)}\n\n" for n, d in events)
        self.send(200, body, "text/event-stream")

    def log_message(self, *a):
        pass


ThreadingHTTPServer(("127.0.0.1", port), H).serve_forever()
