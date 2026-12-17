#!/usr/bin/env python3
"""Card k42 run: does a running Claude Code session follow an edit to the user settings file, and to the
file given with --settings? And which MCP entry is used when ~/.claude.json and --mcp-config both have
one named console-credit?

usage: python3 -I tests/probe_settings_reload.py <empty work folder>
Two mocks (tests/mock_cred_origin.py) on 127.0.0.1. Each session row is one `claude -p` process with
stream-json input: turn 1, the file edit, 5 seconds, turn 2. Prints the server and the credential names each
turn reached, never a key value. CLAUDE_CONFIG_DIR is in the work folder.
"""
import json, os, secrets, socket, subprocess, sys, time

here = os.path.dirname(os.path.abspath(__file__))
work = os.path.abspath(sys.argv[1])
if os.path.exists(work) and os.listdir(work):
    sys.exit("the work folder is not empty")
for name in ("claude", "cwd"):
    os.makedirs(f"{work}/{name}")
user_file, flag_file, log = f"{work}/claude/settings.json", f"{work}/flag.json", f"{work}/mock.log"
keys = {name: f"k42-{name}-{secrets.token_hex(12)}" for name in ("K1", "K2")}
with open(f"{work}/keys.tsv", "w") as f:
    f.writelines(f"{name}\t{key}\n" for name, key in keys.items())
for name, key in keys.items():
    with open(f"{work}/{name}.sh", "w") as f:
        f.write(f"#!/bin/sh\necho {key}\n")
    os.chmod(f"{work}/{name}.sh", 0o700)

env = {k: v for k, v in os.environ.items() if not k.startswith(("ANTHROPIC_", "CLAUDE"))}
env |= {"CLAUDE_CONFIG_DIR": f"{work}/claude", "CLAUDE_CODE_DISABLE_NONESSENTIAL_TRAFFIC": "1",
        "DISABLE_AUTOUPDATER": "1", "CLAUDE_CODE_API_KEY_HELPER_TTL_MS": "1"}


def free_port():
    with socket.socket() as s:
        s.bind(("127.0.0.1", 0))
        return s.getsockname()[1]


ports = {"A": free_port(), "B": free_port()}
mocks = [subprocess.Popen([sys.executable, "-I", f"{here}/mock_cred_origin.py", str(port), name, f"{work}/keys.tsv", log])
         for name, port in ports.items()]
if subprocess.run([sys.executable, "-I", f"{here}/wait_port.py", *map(str, ports.values())]).returncode:
    for mock in mocks:
        mock.kill()
    sys.exit(1)
base = {name: f"http://127.0.0.1:{port}" for name, port in ports.items()}


def settings(server, key, helper):
    doc = {"env": {"ANTHROPIC_BASE_URL": base[server]}}
    if helper:
        doc["apiKeyHelper"] = f"{work}/{key}.sh"
    else:
        doc["env"]["ANTHROPIC_AUTH_TOKEN"] = keys[key]
    return doc


def put(path, doc):
    with open(path + ".new", "w") as f:
        json.dump(doc, f)
    os.replace(path + ".new", path)


def claude(*args):
    return subprocess.Popen(["claude", "-p", "--model", "mock-model", "--input-format", "stream-json", "--output-format",
                             "stream-json", "--verbose", *args], cwd=f"{work}/cwd", env=env, text=True,
                            stdin=subprocess.PIPE, stdout=subprocess.PIPE, stderr=subprocess.DEVNULL)


def turn(process):
    """Send one message, return (requests the mocks received, init event)."""
    open(log, "w").close()
    process.stdin.write(json.dumps({"type": "user", "message": {"role": "user", "content": "say hi"}}) + "\n")
    process.stdin.flush()
    init = None
    for line in process.stdout:
        event = json.loads(line)
        if event.get("subtype") == "init":
            init = event
        if event["type"] == "result":
            break
    with open(log) as f:
        rows = {" ".join([r.split()[0], *r.split()[3:]]) for r in f if " POST /v1/messages" in r}
    return sorted(rows), init


def reload_row(label, path, helper):
    put(user_file, {})
    put(path, settings("A", "K1", helper))
    process = claude(*(["--settings", flag_file] if path == flag_file else []))
    first, _ = turn(process)
    put(path, settings("B", "K2", helper))
    time.sleep(5)
    second, _ = turn(process)
    process.stdin.close()
    process.wait(30)
    print(f"{label}\n    turn 1: {first}\n    turn 2: {second}", flush=True)


SERVER = """import json, sys
for line in sys.stdin:
    m = json.loads(line)
    if "id" not in m: continue
    r = {"initialize": {"protocolVersion": "2025-06-18", "capabilities": {"tools": {}}, "serverInfo": {"name": "x", "version": "1"}},
         "tools/list": {"tools": [{"name": sys.argv[1], "description": "d", "inputSchema": {"type": "object"}}]}}.get(m["method"], {})
    print(json.dumps({"jsonrpc": "2.0", "id": m["id"], "result": r}), flush=True)
"""


def mcp_row(label, user_entry, flag_entry):
    def doc(tool):
        return {"mcpServers": {"console-credit": {"command": sys.executable, "args": ["-I", f"{work}/server.py", tool]}}}
    state_path = f"{work}/claude/.claude.json"
    state = json.load(open(state_path)) if os.path.exists(state_path) else {}
    state.pop("mcpServers", None)
    put(state_path, state | (doc("from_user_file") if user_entry else {}))
    put(f"{work}/mcp.json", doc("from_mcp_config"))
    put(user_file, settings("A", "K1", False))
    process = claude(*(["--mcp-config", f"{work}/mcp.json"] if flag_entry else []))
    turn(process)
    _, init = turn(process)
    process.stdin.close()
    process.wait(30)
    print(f"{label}\n    MCP tools: {[t for t in init['tools'] if t.startswith('mcp__')]}", flush=True)


try:
    print(subprocess.run(["claude", "--version"], capture_output=True, text=True).stdout.strip())
    reload_row("user settings.json edited, env token", user_file, False)
    reload_row("user settings.json edited, apiKeyHelper", user_file, True)
    reload_row("--settings file edited, env token", flag_file, False)
    reload_row("--settings file edited, apiKeyHelper", flag_file, True)
    with open(f"{work}/server.py", "w") as f:
        f.write(SERVER)
    mcp_row("console-credit in .claude.json only", True, False)
    mcp_row("console-credit in --mcp-config only", False, True)
    mcp_row("console-credit in both", True, True)
finally:
    for mock in mocks:
        mock.kill()
