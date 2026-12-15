#!/usr/bin/env python3
"""apiKeyHelper save and restore across `switch`, and recognition of the managed helper, against one
claude-switch binary.

usage: python3 -I tests/probe_apikeyhelper.py <binary> <label>
Every run uses temporary CLAUDE_CONFIG_DIR, CLAUDE_SWITCH_APPSUPPORT_DIR, CLAUDE_SWITCH_KEYCHAIN_FILE,
CLAUDE_SWITCH_OMLX_HOME, CLAUDE_SWITCH_STRATA_INSTANCES and CODEX_HOME, and fake keys. The Console and
custom endpoints are a mock on 127.0.0.1.
Prints one row per scenario: name | last apiKeyHelper | Store savedApiKeyHelper after the run.
"""
import json, os, shutil, subprocess, sys, tempfile, threading
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer

BIN, LABEL = os.path.abspath(sys.argv[1]), sys.argv[2]
SECRET = "sk-ant-api03-probeFakeKey000000000"
A = "/usr/local/bin/my-helper"


class Mock(BaseHTTPRequestHandler):
    def _ok(self):
        return self.headers.get("x-api-key") == SECRET or self.headers.get("authorization") == "Bearer " + SECRET

    def do_GET(self):
        if not self.path.startswith("/v1/models") or not self._ok():
            self.send_response(401); self.end_headers(); return
        body = json.dumps({"data": [{"id": "mock-model", "type": "model", "max_input_tokens": 200000}]}).encode()
        self.send_response(200)
        self.send_header("Content-Type", "application/json")
        self.send_header("Content-Length", str(len(body)))
        self.end_headers()
        self.wfile.write(body)

    def log_message(self, *a):
        pass


srv = ThreadingHTTPServer(("127.0.0.1", 0), Mock)
threading.Thread(target=srv.serve_forever, daemon=True).start()
BASE = f"http://127.0.0.1:{srv.server_address[1]}"


def scenario(name, initial_helper, steps):
    tmp = tempfile.mkdtemp(prefix="probe-apikeyhelper-")
    try:
        cfg = os.path.join(tmp, "claude")
        app = os.path.join(tmp, "appsupport")
        os.makedirs(cfg)
        os.makedirs(os.path.join(tmp, "omlx"))
        os.makedirs(os.path.join(tmp, "codex"))
        kc = os.path.join(tmp, "kc.secret")
        open(kc, "w").write(SECRET)
        settings = os.path.join(cfg, "settings.json")
        doc = {"permissions": {"allow": ["Read"]}, "env": {"MYPRESERVED": "alive"}}
        if initial_helper is not None:
            doc["apiKeyHelper"] = initial_helper
        json.dump(doc, open(settings, "w"))
        env = dict(os.environ, CLAUDE_CONFIG_DIR=cfg, CLAUDE_SWITCH_APPSUPPORT_DIR=app,
                   CLAUDE_SWITCH_KEYCHAIN_FILE=kc, CLAUDE_SWITCH_CONSOLE_BASE=BASE,
                   CLAUDE_SWITCH_OMLX_HOME=os.path.join(tmp, "omlx"), CODEX_HOME=os.path.join(tmp, "codex"),
                   CLAUDE_SWITCH_STRATA_INSTANCES=os.path.join(tmp, "strata"))

        def run(*args):
            p = subprocess.run([BIN, *args], env=env, capture_output=True, text=True, timeout=30)
            if p.returncode != 0:
                raise SystemExit(f"{name}: {args} rc={p.returncode} out={p.stdout!r} err={p.stderr!r}")

        run("custom", "set", "--base", BASE, "--token", SECRET, "--model", "mock-model")
        for s in steps:
            if s[0] == "edit":
                d = json.load(open(settings))
                if s[1] is None:
                    d.pop("apiKeyHelper", None)
                else:
                    d["apiKeyHelper"] = s[1](BIN) if callable(s[1]) else s[1]
                json.dump(d, open(settings, "w"))
            else:
                run("switch", s[0])
        d = json.load(open(settings))
        last = d.get("apiKeyHelper", "키 없음")
        last = last.replace(BIN, "<bin>").replace(BASE, "<mock>") if isinstance(last, str) else last
        store = json.load(open(os.path.join(app, "config.json"))).get("savedApiKeyHelper", "없음")
        kept = d.get("permissions") == {"allow": ["Read"]} and d.get("env", {}).get("MYPRESERVED") == "alive"
        print(f"| {name} | {last} | {store} | {'yes' if kept else 'NO'} |")
    finally:
        shutil.rmtree(tmp)


# The form claude-switch writes since card k30, and the one it wrote before: both are managed.
backend_key_helper = lambda b: f'"{b}" backend-key omlx --for \'http://127.0.0.1:8000\''
old_backend_key_helper = lambda b: f'"{b}" backend-key omlx'
print(f"## {LABEL}")
print("| 시나리오 | 마지막 apiKeyHelper | Store savedApiKeyHelper | 다른 키 유지 |")
print("|---|---|---|---|")
# The first eight rows: the user's own helper comes back after a switch away from console.
scenario("A→console→official", A, [("console",), ("official",)])
scenario("A→console→custom", A, [("console",), ("custom",)])
scenario("A→console→hybrid", A, [("console",), ("hybrid",)])
scenario("A→console→console→official", A, [("console",), ("console",), ("official",)])
scenario("값 없음→console→official", None, [("console",), ("official",)])
scenario("A→console→직접 /opt/other→official", A, [("console",), ("edit", "/opt/other"), ("official",)])
scenario("A→console→직접 /opt/other→console→official", A,
         [("console",), ("edit", "/opt/other"), ("console",), ("official",)])
scenario("A→console→키 직접 삭제→console→official", A,
         [("console",), ("edit", None), ("console",), ("official",)])
# The backend-key helper is managed; a user value that only contains the word is not.
scenario("A→console→[backend-key omlx 기록]→official", A,
         [("console",), ("edit", backend_key_helper), ("official",)])
scenario("A→console→[backend-key omlx 기록]→console→official", A,
         [("console",), ("edit", backend_key_helper), ("console",), ("official",)])
scenario("[backend-key omlx 기록]→official", backend_key_helper(BIN), [("official",)])
scenario("A→console→[옛 형식 backend-key omlx 기록]→official", A,
         [("console",), ("edit", old_backend_key_helper), ("official",)])
scenario("[옛 형식 backend-key omlx 기록]→official", old_backend_key_helper(BIN), [("official",)])
scenario("/opt/x backend-key omlx --for http://h→console→official", "/opt/x backend-key omlx --for http://h",
         [("console",), ("official",)])
scenario("/usr/local/bin/keychain-key-wrapper→console→official", "/usr/local/bin/keychain-key-wrapper",
         [("console",), ("official",)])
scenario("/opt/backend-key-tool→console→official", "/opt/backend-key-tool", [("console",), ("official",)])
srv.shutdown()
