#!/usr/bin/env python3
"""End-to-end verification of Console API Credit (Option A+: Keychain + apiKeyHelper)."""
import json, os, shutil, stat, subprocess, tempfile, threading
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
BIN = os.path.join(ROOT, "src", ".build", "release", "claude-switch")
SECRET = "sk-ant-api03-unitTestSecretKeyValue9999"

class StrictAnthropicMock(BaseHTTPRequestHandler):
    posts = []  # request bodies of POST /v1/messages that were accepted

    def do_GET(self):
        ver = self.headers.get("anthropic-version")
        key = self.headers.get("x-api-key")
        if self.path.startswith("/v1/models"):
            if not ver:
                self.send_response(400)
                self.end_headers()
                self.wfile.write(b'{"error":"anthropic-version header required"}')
                return
            if key != SECRET:
                self.send_response(401)
                self.end_headers()
                self.wfile.write(b'{"error":"invalid x-api-key"}')
                return
            payload = {
                "data": [
                    {"id": "claude-fable-5-2", "type": "model", "max_input_tokens": 1000000},
                    {"id": "claude-haiku-4-5", "type": "model", "max_input_tokens": 200000},
                ]
            }
            body = json.dumps(payload).encode()
            self.send_response(200)
            self.send_header("Content-Type", "application/json")
            self.send_header("Content-Length", str(len(body)))
            self.end_headers()
            self.wfile.write(body)
        else:
            self.send_response(404); self.end_headers()

    def do_POST(self):
        ver = self.headers.get("anthropic-version")
        key = self.headers.get("x-api-key")
        n = int(self.headers.get("content-length", 0))
        req = json.loads(self.rfile.read(n) or b"{}")
        if self.path.startswith("/v1/messages") and ver and key == SECRET:
            StrictAnthropicMock.posts.append(req)
            body = json.dumps({
                "id": "msg_test", "type": "message", "role": "assistant",
                "model": req.get("model", "claude-fable-5-2"),
                "content": [{"type": "text", "text": "OK"}],
                "usage": {"input_tokens": 8, "output_tokens": 2}
            }).encode()
            self.send_response(200)
            self.send_header("Content-Type", "application/json")
            self.send_header("Content-Length", str(len(body)))
            self.end_headers()
            self.wfile.write(body)
        else:
            self.send_response(401); self.end_headers()

    def log_message(self, *a):
        pass

def main():
    assert os.path.exists(BIN), f"binary missing: {BIN}"
    srv = ThreadingHTTPServer(("127.0.0.1", 0), StrictAnthropicMock)
    port = srv.server_address[1]
    threading.Thread(target=srv.serve_forever, daemon=True).start()
    base_url = f"http://127.0.0.1:{port}"

    tmp = tempfile.mkdtemp(prefix="ccswitch-e2e-")
    try:
        home = os.path.join(tmp, "home")
        claude_dir = os.path.join(home, ".claude")
        os.makedirs(claude_dir, exist_ok=True)
        kc_file = os.path.join(tmp, "mock_keychain.secret")
        settings_path = os.path.join(claude_dir, "settings.json")
        initial_settings = {
            "hooks": {"PreToolUse": []},
            "permissions": {"allow": ["Read"]},
            "env": {"MYPRESERVED": "alive"}
        }
        with open(settings_path, "w") as f:
            json.dump(initial_settings, f)

        claude_json_path = os.path.join(claude_dir, ".claude.json")
        initial_claude_json = {
            "userID": "test-user",
            "mcpServers": {
                "my-existing-mcp": {"type": "stdio", "command": "/bin/true", "args": [], "env": {}}
            }
        }
        with open(claude_json_path, "w") as f:
            json.dump(initial_claude_json, f)

        env = os.environ.copy()
        env.pop("CLAUDECODE", None)  # set inside a Claude Code session; `ask` then adds --fork-session
        env["HOME"] = home
        env["CLAUDE_CONFIG_DIR"] = claude_dir
        env["CLAUDE_SWITCH_APPSUPPORT_DIR"] = os.path.join(home, "appsupport")
        # Session profiles live in <AppSupport>/profiles/claude (docs/02 2.5.1).
        profile_dir = os.path.join(home, "appsupport", "profiles", "claude")
        env["CLAUDE_SWITCH_CONSOLE_BASE"] = base_url
        env["CLAUDE_SWITCH_KEYCHAIN_FILE"] = kc_file

        def global_files():
            """Bytes, mode, inode and mtime of Claude Code's two global files."""
            out = []
            for path in (settings_path, claude_json_path):
                st = os.stat(path)
                with open(path, "rb") as f:
                    out.append((f.read(), st.st_mode, st.st_ino, st.st_mtime_ns))
            return out

        def profile(name):
            with open(os.path.join(profile_dir, name)) as f:
                return json.load(f)

        globals_before = global_files()

        def run(args, stdin_text=None, expect=0, cwd=None):
            p = subprocess.run([BIN] + args, input=stdin_text, text=True,
                               capture_output=True, env=env, cwd=cwd, timeout=10)
            assert p.returncode == expect, f"cmd={args} rc={p.returncode}\nout={p.stdout}\nerr={p.stderr}"
            return p.stdout

        # 1. Store key via stdin
        out = run(["console", "set", "--stdin"], stdin_text=SECRET + "\n")
        assert SECRET not in out, "plaintext secret leaked in CLI stdout!"
        assert "serving: 2 models" in out, out
        assert oct(stat.S_IMODE(os.stat(kc_file).st_mode)) == "0o600"

        # 2. keychain-key helper returns exact secret
        assert run(["keychain-key"]).strip() == SECRET

        # 3. models & check
        m_out = run(["models", "console"])
        assert "claude-fable-5-2 n_ctx=1000000" in m_out, m_out
        c_out = run(["check", "console"])
        assert "HTTP 200" in c_out, c_out

        # 4. switch console (auto model tier) writes the session profile and the selection
        out = run(["switch", "console"])
        assert "claude-switch run" in out, out
        st = json.loads(run(["status", "--json"]))
        assert st["selected"]["kind"] == "console", st
        assert st["current"]["kind"] == "official", st
        doc = profile("console.json")
        assert "keychain-key" in doc["apiKeyHelper"], doc
        assert doc["env"]["ANTHROPIC_BASE_URL"] == base_url, doc
        # "" overrides a value of the user's settings.json.
        assert doc["env"]["ANTHROPIC_API_KEY"] == "" and doc["env"]["ANTHROPIC_MODEL"] == "", doc

        # 5. switch console --model claude-fable-5-2, then back to auto
        run(["switch", "console", "--model", "claude-fable-5-2"])
        assert profile("console.json")["env"]["ANTHROPIC_MODEL"] == "claude-fable-5-2"
        run(["switch", "console", "--model", "auto"])
        assert profile("console.json")["env"]["ANTHROPIC_MODEL"] == ""

        # 6. session profile generation (0600 + zero plaintext secret)
        p_out = run(["profile", "console", "--model", "claude-haiku-4-5"])
        prof_path = os.path.join(profile_dir, "console.json")
        assert os.path.exists(prof_path) and oct(stat.S_IMODE(os.stat(prof_path).st_mode)) == "0o600"
        with open(prof_path) as f:
            prof_raw = f.read()
        assert SECRET not in prof_raw, "plaintext secret leaked into console.json!"
        prof_doc = json.loads(prof_raw)
        assert "keychain-key" in prof_doc["apiKeyHelper"]
        assert prof_doc["env"]["ANTHROPIC_MODEL"] == "claude-haiku-4-5"

        # 7. statusline USD cost tracking
        sl_in = json.dumps({
            "session_id": "sess-1",
            "model": {"display_name": "Claude Fable 5.2"},
            "workspace": {"current_dir": "/tmp/demo-proj"},
            "context_window": {"total_input_tokens": 24000, "context_window_size": 1000000},
            "cost": {"total_cost_usd": 1.37}
        })
        sl_out = run(["statusline"], stdin_text=sl_in)
        assert "$1.37" in sl_out, sl_out
        w_json = json.loads(run(["watch", "--json"]))
        assert any(abs(r.get("cost_usd", 0) - 1.37) < 1e-6 for r in w_json), w_json

        # 7.5 Hybrid mode switch + MCP stdio JSON-RPC verification + profile hybrid
        run(["switch", "hybrid", "--model", "claude-fable-5-2"])
        st_hyb = json.loads(run(["status", "--json"]))
        assert st_hyb["selected"]["kind"] == "hybrid", st_hyb
        assert st_hyb["selected"]["model"] == "claude-fable-5-2", st_hyb
        assert profile("hybrid.json")["apiKeyHelper"] == "", profile("hybrid.json")
        servers = profile("hybrid.mcp.json")["mcpServers"]
        assert list(servers) == ["console-credit"] and servers["console-credit"]["args"] == ["mcp-server"], servers

        sample_file = os.path.join(tmp, "sample.swift")
        with open(sample_file, "w") as f:
            f.write("let answer = 42\n")
        base_posts = len(StrictAnthropicMock.posts)

        rpc_lines = "\n".join([
            json.dumps({"jsonrpc": "2.0", "id": 1, "method": "initialize", "params": {"protocolVersion": "2025-11-25"}}),
            json.dumps({"jsonrpc": "2.0", "method": "notifications/initialized"}),
            json.dumps({"jsonrpc": "2.0", "id": 2, "method": "tools/list", "params": {}}),
            json.dumps({"jsonrpc": "2.0", "id": 3, "method": "tools/call", "params": {
                "name": "console_analyze",
                "arguments": {"prompt": "Review sample\nlet answer = 42\n"}
            }}),
            json.dumps({"jsonrpc": "2.0", "id": 4, "method": "tools/call", "params": {
                "name": "console_models", "arguments": {}
            }}),
            json.dumps({"jsonrpc": "2.0", "id": 5, "method": "tools/call", "params": {
                "name": "console_analyze",
                "arguments": {"prompt": "Review sample", "files": [sample_file]}
            }}),
            json.dumps({"jsonrpc": "2.0", "id": 6, "method": "tools/call", "params": {
                "name": "console_analyze", "arguments": {"promt": "typo"}
            }}),
            json.dumps({"jsonrpc": "2.0", "id": 7, "method": "tools/call", "params": {
                "name": "console_models", "arguments": {"anything": 1}
            }}),
        ]) + "\n"
        # console_analyze sends the text it is given and reads no file: `files` is refused.
        mcp_out = run(["mcp-server"], stdin_text=rpc_lines, cwd=tmp)
        mcp_msgs = [json.loads(line) for line in mcp_out.strip().split("\n") if line.strip()]
        assert len(mcp_msgs) == 7, mcp_msgs
        assert mcp_msgs[1]["result"]["tools"][0]["name"] == "console_analyze"
        assert "files" not in mcp_msgs[1]["result"]["tools"][0]["inputSchema"]["properties"], mcp_msgs[1]
        assert not mcp_msgs[2]["result"]["isError"], mcp_msgs[2]
        assert "console-credit · model=claude-fable-5-2" in mcp_msgs[2]["result"]["content"][0]["text"]
        assert "claude-fable-5-2" in mcp_msgs[3]["result"]["content"][0]["text"]
        for refused in mcp_msgs[4:]:
            assert refused["error"]["code"] == -32602, refused
        assert "files" in mcp_msgs[4]["error"]["message"] and "prompt" in mcp_msgs[4]["error"]["message"], mcp_msgs[4]
        assert all(t["inputSchema"]["additionalProperties"] is False for t in mcp_msgs[1]["result"]["tools"]), mcp_msgs[1]
        # Only the text call reached the Console API; the three calls with undeclared arguments sent nothing.
        sent = StrictAnthropicMock.posts[base_posts:]
        assert len(sent) == 1 and "let answer = 42" in sent[0]["messages"][0]["content"], sent

        hyb_prof_out = run(["profile", "hybrid"])
        # --mcp-config before --settings: a prompt can follow the printed line (docs/05 5.3.3).
        assert 0 < hyb_prof_out.find("--mcp-config") < hyb_prof_out.find("--settings"), hyb_prof_out
        assert os.path.exists(os.path.join(profile_dir, "hybrid.mcp.json"))

        # 7b. Multi-session `sessions`, `ask -s <id|prefix>`, ambiguous guard, nested `!` auto-fork, and `install-cli`
        ws_a = os.path.join(tmp, "worktree_a")
        ws_b = os.path.join(tmp, "worktree_b")
        os.makedirs(ws_a, exist_ok=True)
        os.makedirs(ws_b, exist_ok=True)
        import re as _re
        enc_a = _re.sub(r"[^A-Za-z0-9]", "-", os.path.realpath(ws_a))
        enc_b = _re.sub(r"[^A-Za-z0-9]", "-", os.path.realpath(ws_b))
        proj_a = os.path.join(claude_dir, "projects", enc_a)
        proj_b = os.path.join(claude_dir, "projects", enc_b)
        os.makedirs(proj_a, exist_ok=True)
        os.makedirs(proj_b, exist_ok=True)

        sid1 = "aa11bb22-1111-4444-8888-000000000001"
        sid2 = "aa11cc33-2222-4444-8888-000000000002"
        sid3 = "99887766-3333-4444-8888-000000000003"
        with open(os.path.join(proj_a, f"{sid1}.jsonl"), "w") as f:
            f.write(json.dumps({"type": "user", "cwd": os.path.realpath(ws_a), "gitBranch": "feat-a", "message": {"role": "user", "content": "first session prompt"}}) + "\n")
        with open(os.path.join(proj_a, f"{sid2}.jsonl"), "w") as f:
            f.write(json.dumps({"type": "user", "cwd": os.path.realpath(ws_a), "gitBranch": "feat-b", "message": {"role": "user", "content": "second session prompt"}}) + "\n")
        with open(os.path.join(proj_b, f"{sid3}.jsonl"), "w") as f:
            f.write(json.dumps({"type": "user", "cwd": os.path.realpath(ws_b), "gitBranch": "wt-b", "message": {"role": "user", "content": "worktree b prompt"}}) + "\n")

        mock_claude = os.path.join(tmp, "mock_claude.py")
        with open(mock_claude, "w") as f:
            f.write("#!/usr/bin/env python3\nimport json, os, sys\nprint(json.dumps({'argv': sys.argv[1:], 'cwd': os.getcwd(), 'has_cc': 'CLAUDECODE' in os.environ, 'has_key': 'ANTHROPIC_API_KEY' in os.environ}))\n")
        os.chmod(mock_claude, 0o755)

        env_ask = env.copy()
        env_ask["CLAUDE_BIN"] = mock_claude
        env_ask["ANTHROPIC_API_KEY"] = "stale-should-be-stripped"

        # List sessions JSON
        sess_json = json.loads(subprocess.run([BIN, "sessions", "--all", "--json"], text=True, capture_output=True, env=env_ask, cwd=ws_a, timeout=10).stdout)
        assert len(sess_json) == 3, sess_json

        # Ambiguous prefix 'aa11' must fail with rc=2 (never guess in multi-session!)
        amb = subprocess.run([BIN, "ask", "-s", "aa11", "hello"], text=True, capture_output=True, env=env_ask, cwd=ws_a, timeout=10)
        assert amb.returncode == 2 and "ambiguous" in amb.stderr, amb.stderr

        # Unique prefix 'aa11bb' resolves to sid1 and appends by default outside TUI
        res1 = subprocess.run([BIN, "ask", "-s", "aa11bb", "-m", "claude-opus-5-5", "follow", "up"], text=True, capture_output=True, env=env_ask, cwd=ws_a, timeout=10)
        assert res1.returncode == 0, res1.stderr
        d_res1 = json.loads(res1.stdout)
        assert "--resume" in d_res1["argv"] and sid1 in d_res1["argv"], d_res1
        assert "--fork-session" not in d_res1["argv"], d_res1
        assert "-p" in d_res1["argv"] and d_res1["argv"][-1] == "follow up", d_res1
        assert not d_res1["has_cc"] and not d_res1["has_key"], d_res1

        # Inside nested TUI (`CLAUDECODE=1`), `-s` auto-enables `--fork-session` + `--no-session-persistence`,
        # and cross-worktree session `998877` auto-switches cwd to ws_b!
        env_nested = env_ask.copy()
        env_nested["CLAUDECODE"] = "1"
        res2 = subprocess.run([BIN, "ask", "-s", "998877", "check wt"], text=True, capture_output=True, env=env_nested, cwd=ws_a, timeout=10)
        assert res2.returncode == 0, res2.stderr
        d_res2 = json.loads(res2.stdout)
        assert sid3 in d_res2["argv"] and "--fork-session" in d_res2["argv"] and "--no-session-persistence" in d_res2["argv"], d_res2
        assert os.path.realpath(d_res2["cwd"]) == os.path.realpath(ws_b), d_res2

        # install-cli creates executable cc-ask & claude-switch wrappers
        bin_dir = os.path.join(tmp, "bin")
        inst = subprocess.run([BIN, "install-cli", "--dir", bin_dir], text=True, capture_output=True, env=env_ask, timeout=10)
        assert inst.returncode == 0, inst.stdout + inst.stderr
        cc_ask = os.path.join(bin_dir, "cc-ask")
        assert os.path.exists(cc_ask)
        # Note: preferredInstalledExe() points to /Applications if installed; verify wrapper file content & mode
        assert os.access(cc_ask, os.X_OK)

        # Clean up console-ask.json before step 8/9 checks
        ask_prof = os.path.join(profile_dir, "console-ask.json")
        assert os.path.exists(ask_prof)

        # 8. switch back to official; no command above wrote the global files
        env_clean = env.copy()
        del env_clean["CLAUDE_SWITCH_CONSOLE_BASE"]
        p2 = subprocess.run([BIN, "switch", "official"], text=True, capture_output=True, env=env_clean, timeout=10)
        assert p2.returncode == 0
        assert json.loads(run(["status", "--json"]))["selected"]["kind"] == "official"
        assert global_files() == globals_before, "a global file changed"

        # 9. Verify zero plaintext secret anywhere under home/claude_dir/appSupport
        for root_dir, _, files in os.walk(home):
            for fn in files:
                fp = os.path.join(root_dir, fn)
                with open(fp, "rb") as fh:
                    assert SECRET.encode() not in fh.read(), f"SECRET leaked in {fp}!"

        # 10. console clear
        run(["console", "clear"])
        run(["keychain-key"], expect=1)
        print("ALL_CONSOLE_E2E_ASSERTIONS_PASSED")
    finally:
        srv.shutdown()
        shutil.rmtree(tmp, ignore_errors=True)

if __name__ == "__main__":
    main()
