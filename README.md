# Claude API Switch

[English](README.md) | [한국어](README.ko.md)

A macOS menu bar app that repoints Claude Code between the official Anthropic API
(OAuth subscription), Console API credits (`apiKeyHelper` backed by macOS Keychain),
Hybrid mode (OAuth main chat + built-in `stdio` Console MCP agent for heavy tasks),
LM Studio, a Strata engine, oMLX, or one Anthropic-compatible endpoint you declare, and
sizes a local context window to what your engine can actually keep in RAM. It also writes
a Codex profile for oMLX, and its `local` command group lets another agent start a session
on a local model.

The part that is not just a switcher: it reads the engine's own log to measure how
much KV cache fits in free memory and how fast the engine re-reads a cold prompt,
then publishes the context window that follows from those two numbers. Claude Code
does neither measurement. For a model id it does not recognise it guesses a context
window and then enforces that guess.

![The menu opened twice. Before the click: `Current: Official Claude API`, check mark on
`Official Claude API`. After the click: `Current: custom · http://127.0.0.1:19430`, check
mark on `Custom endpoint`, result line `Switched → 127.0.0.1 · echo-model` and the warning
`engine residency not measured: no conversation-cache lines in the engine log`](docs/assets/demo.gif)

One click on a declared endpoint writes the endpoint keys into the `env` block of
`~/.claude/settings.json`. The reopened menu prints what it wrote, and prints a warning
where a context window would go when the engine log holds no measurement to derive one
from. The screenshots show the English UI strings; the menu also renders in Korean.

## What it fixes

| Symptom | Cause | What this app does |
| --- | --- | --- |
| "I switched and nothing changed" | Claude Code reads the endpoint from the `env` block of `~/.claude/settings.json`, and a leftover `ANTHROPIC_API_KEY` wins precedence | A switch writes only the keys it owns (the eleven in `MANAGED_KEYS`) and always removes `ANTHROPIC_API_KEY` |
| "My local session dies with `prompt too long`" | Claude Code guesses the context window of an unknown model id and enforces that guess | `CLAUDE_CODE_MAX_CONTEXT_TOKENS` is set from the `meta.n_ctx` the endpoint itself reports |
| "It works, then gets crawlingly slow after a while" | The session outgrew the KV cache the engine can hold, so conversations get evicted and each next request re-reads the whole prompt cold | The auto-compact window is set from measured `bytes/token` and measured prefill speed |
| "I lost my hooks / permissions / model settings" | A config editor rewrote the whole file | Only the `env` block is touched. Verified below: `hooks`, `model`, `permissions` and your own `env` keys survive |
| "Is this session on the local model or not?" | Nothing shows it | Menu bar icon plus an in-session status line that prints the real used/window pair from Claude Code |

## Quick start

Requirements: macOS 13 or later, Swift 5.9 or later, Claude Code installed.

```sh
zsh dist/build_app.sh          # release build, .app bundle, ad-hoc signature
zsh install.sh                 # copies to /Applications and launches it
```

The same binary is a CLI: `claude-switch status`. Inside a `.app` bundle it is at
`ClaudeAPISwitch.app/Contents/MacOS/claude-switch`.

Pushing a `v*` tag makes GitHub Actions build the bundle on a macOS runner, smoke test
the binary inside it, and attach `ClaudeAPISwitch.app.zip` to a Release
(`.github/workflows/build.yml`). That bundle is **ad-hoc signed**: no Developer ID
signature, no notarization, so Gatekeeper blocks a download until `install.sh` clears the
quarantine flag. Building from source skips all of it.

## What changes when you switch

A switch writes two places in `~/.claude/settings.json`: the `env` block and, when the backend
has a key, the `apiKeyHelper` line. (Hybrid mode also adds one entry to `~/.claude.json`.)

| Key | Owned by this app | On switch to a local endpoint | On switch back to official |
| --- | --- | --- | --- |
| `ANTHROPIC_BASE_URL` | yes | endpoint base, no trailing `/v1` | removed |
| `ANTHROPIC_AUTH_TOKEN` | yes | oMLX, and Strata or a custom endpoint with a key: removed. LM Studio: the stored token, or `lmstudio`. Strata or custom without a key: a placeholder that is not a key | removed |
| `ANTHROPIC_MODEL`, `ANTHROPIC_SMALL_FAST_MODEL`, `ANTHROPIC_DEFAULT_SONNET_MODEL`, `ANTHROPIC_DEFAULT_OPUS_MODEL`, `ANTHROPIC_DEFAULT_HAIKU_MODEL` | yes | the selected model id. oMLX: the tier models of its `settings.json` | removed |
| `CLAUDE_CODE_ATTRIBUTION_HEADER` | yes | `0` (LM Studio's own recommendation) | removed |
| `ANTHROPIC_API_KEY` | yes, remove-only | removed, so it cannot win precedence | removed |
| `CLAUDE_CODE_MAX_CONTEXT_TOKENS` | yes | the model's real `n_ctx` | removed |
| `CLAUDE_CODE_AUTO_COMPACT_WINDOW` | yes, only with `--hard` | the derived window, env form | removed |
| `apiKeyHelper` (top-level) | the `backend-key <kind>` and `keychain-key` commands this app writes | `"<app>" backend-key <kind> --for '<base URL>'` for oMLX, and for Strata or a custom endpoint with a key | removed; a helper of your own that was there before is restored |
| other `env` keys and top-level keys | no | left alone | left alone |

Re-verified on 2026-12-14 against an isolated config dir with a fixture user file, switching to
a custom endpoint that has a key:

```
top-level keys: ['apiKeyHelper', 'env', 'hooks', 'model', 'permissions']
env keys: ['ANTHROPIC_BASE_URL', 'ANTHROPIC_DEFAULT_HAIKU_MODEL', 'ANTHROPIC_DEFAULT_OPUS_MODEL',
           'ANTHROPIC_DEFAULT_SONNET_MODEL', 'ANTHROPIC_MODEL', 'ANTHROPIC_SMALL_FAST_MODEL',
           'CLAUDE_CODE_ATTRIBUTION_HEADER', 'CLAUDE_CODE_MAX_CONTEXT_TOKENS', 'MYPRESERVED']
```

`MYPRESERVED` is the fixture's own `env` key. It survives.

A switch applies to **new** `claude` processes. A session that is already running
keeps the environment it started with; the menu says so in its header.

## Hybrid mode: what `console_analyze` sends

`console_analyze` reads no file. It has no `files` argument. A `tools/call` that passes an argument
the tool does not declare (`files`, or a misspelled `prompt`) fails with JSON-RPC error `-32602` and
sends nothing. The server sends the `prompt` text it is given to the
Console API, so what can be sent is what Claude can read with its Read tool, and Claude Code's
permission rules decide that: add `Read(<pattern>)` entries to `permissions.deny` in your
`settings.json` for the files that must not leave the machine.

The cost is that a file's text passes through the main session's context before it is sent.

The rules and their limits are in [SECURITY.md](SECURITY.md#console_analyze-input).

## The context policy

`claude-switch policy strata` on a real Mac Studio with a Strata engine loaded:

```
strata: window 56k / model 524k · resident 206k/4 slots · 17kB/tok · 194 tok/s cold · ×2  [cold re-read 300s @ 194 tok/s, resident 206k / 2, model window]
  publish: settings autoCompactWindow=56000 + env CLAUDE_CODE_MAX_CONTEXT_TOKENS=524288
  ⚠ engine evictions=75 since start, parked=1/4
  ⚠ model window exceeds resident budget: 524k > 206k
```

Every number above is read from the engine, not configured:

| Quantity | Source | Value in this run |
| --- | --- | --- |
| KV cache cap in free RAM, and how many conversations it parks | `conversation cache sized from the free RAM: N MiB for up to M parked` | 3584 MiB, 4 slots |
| Bytes of KV per token | delta of `snapshot_bytes` over delta of parked tokens, median | 17 kB/token |
| Cold prefill speed | `+ N read in M ms (X tok/s)`, median | 194 tok/s |
| Resident budget | `cap × 1 MiB ÷ bytesPerToken` | 206k tokens |
| Model window | `meta.n_ctx` from `GET /v1/models` | 524288 |

The published window is the smallest of three bounds, rounded down to a 4000 grid,
with a floor of 32000 and never above the model window:

| Bound | Default | This run |
| --- | --- | --- |
| Patience for one cold re-read: `coldPrefillSeconds × tok/s` | 300 s | 58.2k |
| Fair share of the resident KV cache: `budget / sessions` | 2 sessions | 103k |
| Model window minus one round trip of headroom: `n_ctx − 8000` | - | 516k |

So 56000 wins on this machine, and the reason string prints next to it
(`cold re-read 300s @ 194 tok/s`). 56000 tokens at 194 tok/s is about 4.8 minutes,
which is what a cold re-read after an eviction costs.

Override any input, and the derivation stays honest:

```sh
claude-switch policy strata --sessions 3 --wait 120 --window auto   # warn only, publish no window
claude-switch policy custom --window 120k --hard                    # pin the env form (beats /autocompact)
claude-switch policy --json                                         # machine-readable, one JSON document
```

`policy --json` prints one object, `{"schema_version": 1, "command": "policy", "backends": [...]}`.
`backends` holds one entry per backend; `policy <kind> --json` prints the same object with that one
entry. Keys are sorted. A number that is not known is `0` and an unknown `model` is `""`.
`resident` is present only when the engine residency was measured.

A flag that changes the stored policy (`--window`, `--sessions`, `--wait`, `--hard`, `--soft`,
`--statusline`, `--no-statusline`) needs a `<kind>`. Without one, `policy` exits 64 and stores nothing.
An unknown `<kind>`, an unknown flag or a bad value also exits 64. With `--json`, stdout then holds one
document `{"schema_version": 1, "command": "policy", "ok": false, "error": {...}}` (same `error` keys as
`local`); without it, one line goes to stderr.

```json
{
  "backends" : [
    {
      "cold_prefill_seconds" : 300,
      "compact_window" : 0,
      "hard" : false,
      "kind" : "lmstudio",
      "model" : "",
      "model_window" : 0,
      "reason" : "auto",
      "sessions" : 2,
      "warnings" : [
        {
          "level" : "caution",
          "text" : "model window unknown: /v1/models reports no n_ctx, so the real window cannot be stated"
        },
        {
          "level" : "info",
          "text" : "engine residency not measured: no conversation-cache lines in the engine log"
        }
      ]
    }
  ],
  "command" : "policy",
  "schema_version" : 1
}
```

It refuses rather than invents:

| Situation | Behaviour |
| --- | --- |
| `GET /v1/models` reports no `n_ctx` | warns `model window unknown`, states no window |
| No conversation-cache lines in the engine log | warns `engine residency not measured`, bounds the window by the model window only |
| `autoCompactEnabled: false` in your `settings.json` | publishes no window at all: nothing bounds the session, and a published number would be a lie |
| Your own `autoCompactWindow` is already tighter | leaves it alone and says so in the reason |
| The endpoint is on another host | no KV budget: a remote engine's RAM limit is not readable from here |

Residency lines are read from the Strata engine's log. LM Studio and a declared
loopback endpoint get the model-window bound and the cold re-read bound, and no
resident-budget warning, because they do not produce the measurements.

oMLX reports its own figures: `avg_prefill_tps` from `GET /api/status` (an average over every
request since the server started) and `final_ceiling - current_model_memory` from
`GET /health`. That difference is an upper bound of the KV budget: oMLX throttles prefill at
about 90% of `final_ceiling`, and its buffer pool and prefill buffers use the same memory. The
window follows the readings at the time the profile is written.

## In-session warning

The session profile installs `claude-switch statusline` as Claude Code's `statusLine`
command. Claude Code pipes its session JSON on stdin; the app prints one line from
Claude Code's own numbers and always exits 0, so a status line cannot break a session.
Your existing `statusLine` command is chained, not replaced: its output is kept and
the token figure is appended.

```
echo-model 52k/66k (79%)
```

Over the resident budget the line becomes `⛔ resident 141% of budget: /compact now`,
at 80 percent `⚠ resident 84% of 103k`.

`claude-switch watch` reports the same figure for every session it can see, from two
sources: the records the status line writes, and a tail scan of
`~/.claude/projects/*/*.jsonl` for sessions that were not started from a profile.

```
engine: cap 3584 MiB, slots 4, 17 kB/token, cold 193 tok/s
resident budget: 206k tokens (parked 1 conversations, evictions 75)
  switch_claude_code_api  145k/524k budget 103k (141%) ⛔ /compact now  iq3_s
```

## Session profile: one terminal, no global change

```
$ claude-switch profile custom
/Users/you/Library/Application Support/ClaudeAPISwitch/profiles/claude/custom.json
claude --settings "/Users/you/Library/Application Support/ClaudeAPISwitch/profiles/claude/custom.json"
  window 56k / model 66k · ×2  (model window)
  ⚠ engine residency not measured: no conversation-cache lines in the engine log
```

The file is a complete Claude Code settings file (`env`, `apiKeyHelper`, `autoCompactWindow`,
`statusLine`, plus a `_ccswitch` block that records which numbers were used and when). Claude
Code merges it over your global settings key by key, so the profile writes every managed key it
does not set as `""`. A global token, model or window therefore does not reach this session. The
file holds no endpoint key when the backend is oMLX, or Strata or a custom endpoint with a key:
`apiKeyHelper` is `claude-switch backend-key <kind> --for <base URL>`, which reads the key when
Claude Code asks for it, and gives it only while that backend is still at the profile's base URL.
After you change the backend's address (`custom set --base`, oMLX's port, another Strata
instance), write the profile again with `claude-switch profile <kind>`; a profile written by an
older claude-switch, whose helper has no `--for`, also needs that. It is written with mode 0600 under
`~/Library/Application Support/ClaudeAPISwitch/profiles/claude/` (`CLAUDE_SWITCH_APPSUPPORT_DIR`
moves it); `~/.claude/profiles/` is left to you and is never read or written:

```
-rw-------  /Users/you/Library/Application Support/ClaudeAPISwitch/profiles/claude/custom.json
```

Global and session scope stay independent: the global setting can stay on the official
API while one terminal runs the local model.

## oMLX

oMLX owns its configuration. claude-switch reads `~/.omlx/settings.json` at each command and
never writes it: host, port, `auth.api_key`, and the tier models `claude_code.opus_model`,
`sonnet_model` and `haiku_model`. It starts no oMLX server.

```sh
claude-switch models omlx                  # model ids oMLX serves, with n_ctx
claude-switch check omlx                   # one POST /v1/messages round trip
claude-switch switch omlx                  # global: ~/.claude/settings.json
claude-switch switch official              # and back
claude-switch profile omlx                 # one terminal: opus tier model
claude-switch profile omlx --tier sonnet   # one terminal: sonnet tier model
claude-switch policy omlx                  # the derived context window
```

`--opus`, `--sonnet`, `--haiku` and `--model` replace a tier for that one profile. A global
`switch omlx` writes the endpoint, model and window keys; the session profile additionally sets
`API_TIMEOUT_MS`, `CLAUDE_CODE_AUTO_MODE_SERVER`, `permissions.deny` for `LSP` and
`useAutoModeDuringPlan`.

### Codex

`claude-switch profile omlx --tool codex` writes `$CODEX_HOME/ccswitch-omlx.config.toml`
(default `~/.codex`, mode 0600). Your `config.toml` is not touched. The file holds no key: Codex
runs `claude-switch backend-key omlx --for <base_url>` for it.

```sh
claude-switch profile omlx --tool codex --model Qwen4-35B-A3B-oQ8e-mtp   # an id `models omlx` lists
codex -p ccswitch-omlx                     # interactive session
codex exec -p ccswitch-omlx "Reply with the single word OK."
```

Without `--model` the model is oMLX's `integrations.codex_model`, else `default_model` of
`GET /health`. Codex sessions are offered for oMLX only. Measured on 2026-12-14 with Codex
0.177.4: on `Qwen4-35B-A3B-oQ4e-mtp` a `codex exec` turn that had to run a shell command did not
finish in 3 of 3 runs, and a one-word reply ended with `max_output_tokens` in 1 of 1 run. On
`Qwen4-35B-A3B-oQ8e-mtp` the shell command turn finished in 72 s and the one-word reply in 11 s.
Which model the profile takes by default is not yet decided, so pass `--model`.

## For agents: the `local` commands

Copy the block below into an agent's instruction file (`CLAUDE.md`, `AGENTS.md`):

```markdown
## Local models through claude-switch

1. `claude-switch local status --serving --json` lists the local backends that answer now,
   with their models, context windows and load.
2. `claude-switch local check omlx --json` sends one request and exits 0 when it succeeds.
3. `claude-switch local command omlx --tool claude` writes the session profile and prints the
   command line that starts Claude Code on it. It starts nothing.
4. `claude-switch local run omlx --tool claude -p "Summarise README.md" -- --output-format json`
   writes the profile and runs Claude Code. The exit code is the tool's.

Exit codes of these commands: 0 success, 64 bad subcommand, kind, flag or value, 66 backend
not installed or not declared, 69 backend not serving, 72 tool not installed or not offered on
that backend, 73 profile file not written, 76 `local check` got a response that does not pass,
77 the backend requires a key and none could be read.
```

With `--json` (or `--format json`) stdout holds exactly one JSON document, on success and on
failure; its `schema_version` is 1. No output holds a key. `<kind>` is `omlx`, `lmstudio`,
`strata` or `custom`. `--tool codex` works for `omlx` only.

| Command | Writes | Sends |
| --- | --- | --- |
| `local status [--kind K] [--serving] [--json]` | nothing | discovery requests to each local backend |
| `local command <kind> [--tool claude\|codex] [--mode interactive\|oneshot] [--format shell\|json]` | the session profile | discovery requests |
| `local run <kind> [--tool claude\|codex] [-p PROMPT\|--stdin] [--cwd DIR] [-- tool args]` | the session profile | what the tool sends |
| `local check <kind> [--tool api\|claude\|codex] [--model id] [--timeout S] [--json]` | the session profile when `--tool` is `claude` or `codex` | one request |

## Declaring an endpoint

Anything that answers `POST /v1/messages` with the Anthropic shape: llama.cpp servers,
LM Link on another machine, LiteLLM, a corporate gateway, a test fixture.

```
$ claude-switch custom set --base http://127.0.0.1:19423 --token demokey1234567890 --model echo-model
declared: 127.0.0.1 http://127.0.0.1:19423
serving: 1 models
  echo-model n_ctx=65536
$ claude-switch custom show
base: http://127.0.0.1:19423
token: demo…7890
model: echo-model
```

A trailing `/v1` is stripped, because Claude Code appends `/v1/messages` itself. The
key is stored in the app's own config and printed masked everywhere. The menu has the
same entry: **Set custom endpoint…**. Detection stays live even for a hand-declared
endpoint: `GET /v1/models` decides whether it is serving, and its `meta.n_ctx` decides
the model window. Nothing tries to start a server this app does not know how to start.

![After the click. Header: `Current: custom · http://127.0.0.1:19430`, `Applies to NEW
claude sessions`, result line `✓ Switched → 127.0.0.1 · echo-model ⚠ engine residency not
measured: no conversation-cache lines in the engine log`. The check mark sits on
`Custom endpoint`, and `Official Claude API`, `LM Studio (Bionic) (stopped)` and `Strata`
stay unchecked](docs/assets/switched.png)

That ⚠ line is the rule for an endpoint with no measurement: without a measured
`bytes/token` and a measured prefill speed, no `CLAUDE_CODE_AUTO_COMPACT_WINDOW` is
published for this endpoint.

## Menu

![The menu before a click. Header: `Claude API Switch`, `Current: Official Claude API`, `Applies
to NEW claude sessions`, `⛔ Live token load 168%`. Endpoint rows: `✓ Official Claude API`,
`LM Studio (Bionic) (stopped)`, `Strata`, `Custom endpoint`, `Set custom endpoint…`,
`Remove custom endpoint`. Submenus: `Model`, `Context / compaction`, `Server`. Utility
rows: `Check status now ⌘R`, `Copy new-session command`, `Restore backup`,
`Open settings.json`, `Open log`, `✓ Start at login`, `Quit ⌘Q`](docs/assets/menu.png)

The screenshots above were captured before the menu was grouped, so their rows are flat. The
menu now reads:

| Item | Behaviour |
| --- | --- |
| Header lines | current backend, model and base, the last result, a token-load warning at 80 percent |
| Official Claude API | switch |
| Console API Credit | full session or hybrid, their models, Copy new-session command, the `cc-ask` items, set and remove the key |
| Local Engines | LM Studio, Strata and oMLX with `(serving)` or `(stopped)`; under oMLX its three tier models, any note from discovery, and two copy items (Claude Code, Codex); Model, Server, Context / compaction, and Copy new-session command (LM Studio, Strata) |
| Custom endpoint | switch, models, Copy new-session command, set and remove the endpoint |
| Check status now | runs detection again |
| Tools & History | live token load, Restore backup (the 10 newest of the 20 kept), Open settings.json, Open log, install the CLI shortcuts |
| Start at login (`SMAppService`), Quit | |

The oMLX copy items write the session profile and put the same line `local command` prints on
the clipboard. They are disabled while oMLX is not serving, and the Codex one is also disabled
when `codex` is not on `PATH`. A failure leaves the clipboard as it was and shows as the result
line.

The menu bar title is the `switch.2` SF Symbol with a coloured state dot (teal for oMLX); while an
action runs it shows `hourglass`.

## CLI

`claude-switch help` prints this (the Korean UI language prints it in Korean):

```
  status [--json]                  current backend + detection
  list                             supported backends
  switch <kind> [--model id|auto]  global switch (official|console|hybrid|lmstudio|strata|custom|omlx)
  ask [-s <session-id>] "<prompt>" single-shot Console credit call (multi-session safe; alias: cc-ask)
  sessions [--all] [--json]        list Claude Code session IDs for -s
  install-cli                      install cc-ask & claude-switch into ~/.local/bin
  console set [--key K|--stdin] [--model id]
                                   store Console API key in macOS Keychain
  console show | console clear     print status / remove Console API key
  keychain-key                     (claude apiKeyHelper: print Keychain key)
  backend-key omlx|strata|custom --for <base URL>
                                       (claude apiKeyHelper: print that backend's key from its own file,
                                        only while that backend's address is <base URL>)
  mcp-server                       (claude stdio MCP server for hybrid mode)
  custom set --base URL [--token K] [--model id] [--title NAME]
                                   declare one Anthropic-compatible endpoint
  custom show | custom clear       print / remove the declared endpoint
  models <kind>                    detected models (n_ctx / max_input_tokens)
  check <kind>                     POST /v1/messages round trip
  profile <kind> [--model id]      write a session profile + print its command
  profile omlx [--tier opus|sonnet|haiku] [--opus id] [--sonnet id] [--haiku id]
                                   tiers from oMLX settings.json; flags apply to this profile only
  profile omlx --tool codex [--model id]
                                   write $CODEX_HOME/ccswitch-omlx.config.toml for `codex -p ccswitch-omlx`
  local status [--kind K] [--serving] [--json]
                                   local backends for agents (JSON schema_version 1)
  local command <kind> [--tool claude|codex] [--mode interactive|oneshot] [--format shell|json]
                                   write the session profile, print the command (starts nothing)
  local run <kind> [--tool claude|codex] [-p PROMPT|--stdin] [--cwd DIR] [-- tool args]
                                   write the profile and exec the tool (exit code is the tool's)
  local check <kind> [--tool api|claude|codex] [--model id] [--timeout S] [--json]
                                   one round trip; exits 0, 64, 66, 69, 72, 73, 76, 77
  policy [kind] [flags] [--json]   auto-compact window / resident budget
                                   (--window 120k|auto, --sessions N, --wait S, --hard/--soft)
  watch [--minutes N] [--json]     per-session context token load
  statusline                       (claude statusLine hook: stdin JSON -> one line)
  backups                          backup list
  restore <file|latest>            restore a backup
```

For multi-session setups, `install.sh` (or `claude-switch install-cli`) installs `cc-ask` into `~/.local/bin` so a specific session ID (or unique prefix) can be queried via single-shot Console credit (`-p`) without colliding with sibling sessions:

```bash
cc-ask -l                                   # list session IDs, branches, and last prompts in this project/worktrees
cc-ask -s 17c91624 "continue analysis"      # resume that exact session ID or unique prefix
cc-ask -s 17c91624 -f "read-only question"  # fork context without mutating the session transcript
! cc-ask -s 17c91624 "inside open TUI"      # inside an open Claude Code TUI (`!`), auto-enables --fork-session
```

`CLAUDE_CONFIG_DIR` is honoured exactly as Claude Code honours it, which is how the
test suite runs against a fixture instead of a real `~/.claude`.

Detection, per backend:

| Backend | How it is found |
| --- | --- |
| official | presence of the `Claude Safe Storage` keychain item, read-only, to report login state |
| LM Studio | port from `lms server status`, then `~/.lmstudio/.internal/http-server-config.json`, then 1234. The stored config port and the listening port disagree on this machine (8234 stored, 1234 listening), so the stored value is only a hint. Default key `lmstudio` |
| Strata | `~/.strata/data/native-instances/*.json` for host, port, key, model id and engine log path. A key is required: without one the server answers `authentication_error` |
| oMLX | `~/.omlx/settings.json` (host, port, `auth.api_key`, tiers), then `GET /health` and `GET /v1/models/status`; present when that file or `/Applications/oMLX.app` exists |
| custom | what you declared with `custom set` or the menu, probed live |

## Writing settings.json without losing anything

Claude Code writes the same file, so the editor is defensive. `SettingsEditor.swift`:

| Step | Implementation |
| --- | --- |
| 1. Lock | `flock` exclusive on `~/.claude/.ccswitch.lock` |
| 2. Parse or stop | a file that fails to parse is refused, never repaired |
| 3. Merge | only the `env` keys in `MANAGED_KEYS` are added or removed |
| 4. Race check | the file's mtime is rechecked, up to 3 attempts, because Claude Code may have written it in between |
| 5. Backup | a copy goes to `~/Library/Application Support/ClaudeAPISwitch/backups`, the 20 newest are kept |
| 6. Atomic replace | temp file in the same directory, `fsync`, POSIX `rename` |
| 7. Read back and verify | every key that should be set, and every key that should be gone; a mismatch copies the backup back and throws |

The guard, run against a truncated file:

```
$ claude-switch switch custom   # settings.json holds truncated JSON
settings.json is not valid JSON: refusing to modify
(exit code 1)

settings.json md5: before=93e6968bdb19c6fb453d971ef4f34621 after=93e6968bdb19c6fb453d971ef4f34621
```

## Secrets

| Rule | Where |
| --- | --- |
| The oMLX key, and a Strata or custom endpoint key, are not copied into `settings.json` or a profile: `apiKeyHelper` (Codex: `auth.command`) runs `claude-switch backend-key <kind> --for <base URL>`, which reads the key from that backend's own file when asked and prints it only while that backend's address is still the `--for` URL. An LM Studio token you stored is written into `settings.json` and the profile | `sessionCredential`, `backendKey` |
| The app's own log and config never hold it in plaintext: `logEvent` masks any field whose key contains `token` or `key` | `Core.swift` |
| Menu and CLI print `first4…last4`, and `****` for keys of 8 characters or fewer | `maskSecret` |
| The keychain is read once, read-only, to report whether you are logged in; it is never written | `check official`, `gatherStatus` |

## Known limitations

- macOS only. The menu bar is `NSStatusItem` (AppKit); the CLI half has no GUI dependency but still assumes macOS helpers (`security`, `lms`, `SMAppService`).
- A switch reaches new `claude` processes only. There is no way to change the environment of a process that is already running.
- The resident KV budget is parsed from the Strata engine's log format. Other engines get the model-window and cold-read bounds only, and the app says `engine residency not measured` instead of estimating.
- Context-window truth depends on the endpoint reporting `meta.n_ctx`. An endpoint that does not is warned about, and no window is published for it.
- Claude Code merges a session profile over your global settings key by key. The profile blanks every managed key it does not set, but other `env` keys of your own stay in effect.
- Codex sessions are offered for oMLX only; the other backends have not had a Codex turn run against them.
- An LM Studio token you stored is still written into `settings.json` and the session profile.
- A `.app` bundle is ad-hoc signed. Gatekeeper complains, and there is no notarization.
- The Strata instance JSON format is reverse-engineered from files on disk; an app update can change it and detection will fail.

## Tests

`TESTING.md` records what was run and where: Mac Studio against the real
`settings.json` (backup, switch, real local response, restore), a clean macOS VM
against fake `lms` and echo fixtures, and the GUI driven by menu clicks.
`tests/echo_server.py` is the Anthropic-compatible fixture the suite uses; it is also
the quickest way to try a switch without a real model.

## Documentation

| File | Contents |
| --- | --- |
| `docs/01_findings.md` | the measurements the design rests on: where Claude Code reads its endpoint, what each local server actually answers, with the curl sessions that proved it |
| `docs/02_design.md` | architecture, the safety procedure, the decisions taken and the stage plan |
| `docs/04_omlx_codex_local_cli.md` | design of the oMLX backend, the Codex profile and the `local` command group |
| `TESTING.md` | the executed test record and how to repeat it |
| `SECURITY.md` | what the binary touches, and how secrets are handled |
| `docs/assets/` | `menu.png` (the menu before a click), `switched.png` (the menu after one click), `demo.gif` (the same click, recorded). All three were captured on macOS 27 against an isolated instance whose `CLAUDE_CONFIG_DIR` was a fixture directory, with the English UI strings selected |

## License

MIT. See [LICENSE](LICENSE).
