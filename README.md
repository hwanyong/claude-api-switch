# Claude API Switch

[English](README.md) | [한국어](README.ko.md)

A macOS menu bar app and CLI that start Claude Code sessions on the official Anthropic API
(OAuth subscription), Console API credits (`apiKeyHelper` backed by macOS Keychain), Hybrid mode
(OAuth main chat + built-in `stdio` Console MCP agent for heavy tasks), LM Studio, a Strata
engine, oMLX, or one Anthropic-compatible endpoint you declare. It never writes Claude Code's
global files (`~/.claude/settings.json`, `~/.claude.json`): each backend is a session profile
passed with `--settings`. It also sizes a local context window to what your engine can actually
keep in RAM, writes a Codex profile for oMLX, and its `local` command group lets another agent
start a session on a local model.

The part that is not just a switcher: it reads the engine's own log to measure how
much KV cache fits in free memory and how fast the engine re-reads a cold prompt,
then publishes the context window that follows from those two numbers. Claude Code
does neither measurement. For a model id it does not recognise it guesses a context
window and then enforces that guess.

![The menu opened twice. Before the click: `Current: Official Claude API`, check mark on
`Official Claude API`. After the click: `Current: custom · http://127.0.0.1:19430`, check
mark on `Custom endpoint`, result line `Switched → 127.0.0.1 · echo-model` and the warning
`engine residency not measured: no conversation-cache lines in the engine log` (earlier version: the wording changed in card k52)](docs/assets/demo.gif)

These images were recorded with an earlier version, which wrote the endpoint into the `env` block
of `~/.claude/settings.json`. Today the same click stores the selection and writes a session
profile, the header line reads `Selected: …`, and `claude-switch run` starts a session on it. The
menu still prints a warning where a context window would go when the engine log holds no
measurement to derive one from. The screenshots show the English UI strings; the menu also renders
in Korean.

## What it fixes

| Symptom | Cause | What this app does |
| --- | --- | --- |
| "I switched and nothing changed" | Claude Code merges the `env` of every settings file key by key, so a leftover `ANTHROPIC_API_KEY` or token in `~/.claude/settings.json` is used next to the new endpoint | The session profile writes all eleven keys of `MANAGED_KEYS`; the ones the backend does not use are `""`, which hides the global value |
| "My local session dies with `prompt too long`" | Claude Code guesses the context window of an unknown model id and enforces that guess | `CLAUDE_CODE_MAX_CONTEXT_TOKENS` is set from the `meta.n_ctx` the endpoint itself reports |
| "It works, then gets crawlingly slow after a while" | The session outgrew the KV cache the engine can hold, so conversations get evicted and each next request re-reads the whole prompt cold | The auto-compact window is set from measured `bytes/token` and measured prefill speed |
| "I lost my hooks / permissions / model settings" | A config editor rewrote the whole file | Neither global file is written. `tests/probe_global_files_untouched.sh` compares their sha256, mode, inode and mtime before and after the commands |
| "A running session changed its backend" | Claude Code reloads `~/.claude/settings.json` while a session runs | A session started with `--settings` keeps the address and key it started with |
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
the binary inside it, and attach `ClaudeAPISwitch.app.zip` to a [Release](https://github.com/hwanyong/claude-api-switch/releases)
(`.github/workflows/build.yml`). That bundle is **ad-hoc signed**: no Developer ID
signature, no notarization, so Gatekeeper blocks a download until `install.sh` clears the
quarantine flag. Building from source skips all of it.

## What changes when you switch

<!-- generated:en.switch-custom -->
```
$ claude-switch switch custom
Selected → 127.0.0.1 · echo-model
Start a session on it: claude-switch run
`claude` without options still uses your own global settings, and a running session keeps its backend. To have `claude` use the selection, add to ~/.zshrc: alias claude='claude-switch run --'
```
<!-- /generated -->

```sh
claude-switch run                        # claude on the selected backend
claude-switch run omlx -- -p "say OK"    # claude on another one, this time only
```

A switch, from the menu or the CLI, checks that the backend answers, writes its session profile and
stores the kind in the app's own `config.json` (`selected`). It writes neither
`~/.claude/settings.json` nor `~/.claude.json`. The last line of `switch` is printed only for the
first selection; the app does not edit `~/.zshrc`.

`claude-switch run` writes the profile again, because a port or a model may have changed, and then
replaces itself with `claude --settings <profile>` (for hybrid, `claude --mcp-config <file>
--settings <profile>`), so stdin, stdout and the exit code are Claude Code's. With `official`
selected, or nothing selected yet, it runs `claude` with no option added. When the backend does not
answer, `run` prints the reason and starts nothing; it does not fall back to the official API.
Claude Code uses only the last `--settings` on its command line, so `run` refuses one of your own
for every kind but `official` (exit code 64).

| Key in the profile | Local endpoint |
| --- | --- |
| `ANTHROPIC_BASE_URL` | endpoint base, no trailing `/v1` |
| `ANTHROPIC_AUTH_TOKEN` | oMLX, and Strata, a custom endpoint or LM Studio with a key: `""`. Strata, custom or LM Studio without a key: a placeholder that is not a key (the kind's name) |
| `ANTHROPIC_MODEL`, `ANTHROPIC_SMALL_FAST_MODEL`, `ANTHROPIC_DEFAULT_SONNET_MODEL`, `ANTHROPIC_DEFAULT_OPUS_MODEL`, `ANTHROPIC_DEFAULT_HAIKU_MODEL` | the selected model id. oMLX: the tier models of its `settings.json` |
| `CLAUDE_CODE_ATTRIBUTION_HEADER` | `0` (LM Studio's own recommendation) |
| `ANTHROPIC_API_KEY` | `""`, so a global one is not used |
| `CLAUDE_CODE_MAX_CONTEXT_TOKENS` | the model's real `n_ctx` |
| `CLAUDE_CODE_AUTO_COMPACT_WINDOW` | the derived window with `--hard`, else `""` |
| `apiKeyHelper` (top-level) | `"<app>" backend-key <kind> --for '<base URL>'` for oMLX, and for Strata, a custom endpoint or LM Studio with a key |

`status` prints both answers: `selected:` is what `claude-switch run` starts, `current:` is what
`claude` without options uses, read from your global files. `status --json` has the same two as
`selected` and `current`, and the names of the next section's items as `leftovers`.

### Programs that start `claude`

A selection reaches only a session that gets the profile. What to set in each program:

| Program | How it gets a backend | What does not work |
| --- | --- | --- |
| Terminal | `claude-switch run`, or the alias above, or the line `claude-switch profile <kind>` prints | - |
| `cc-ask` | always the Console profile; nothing to set | it does not follow the selection |
| `claude-switch local run <kind>` | nothing to set | it does not follow the selection |
| `claude --bg`, agent view | `claude-switch run -- --bg "<prompt>"` | - |
| `uk run` (the uhd-kanban plugin) | the profile's path in `run.settings` of `.uhd-kanban/config.json` | hybrid: there is no way to pass `--mcp-config` |
| VS Code extension | `claudeCode.claudeProcessWrapper` set to the script below, or `claudeCode.useTerminal` with the alias | with a wrapper, the limits the [VS Code settings page](https://code.claude.com/docs/en/vs-code-settings) lists |
| JetBrains plugin | "Claude command" set to `/Applications/ClaudeAPISwitch.app/Contents/MacOS/claude-switch run --` | - |
| Claude desktop app, Code tab | none found in its documentation | local backends: Desktop sets `ANTHROPIC_BASE_URL` itself. Hybrid: the `console-credit` server earlier versions registered globally is no longer added; see below |

VS Code passes the path of its bundled `claude` as the first argument, so the wrapper drops it:

```sh
#!/bin/sh
shift
exec /Applications/ClaudeAPISwitch.app/Contents/MacOS/claude-switch run -- "$@"
```

The script was run from a shell in that form on 2026-12-16. The VS Code extension and the JetBrains
plugin themselves were not run: neither IDE is installed on the machine this was tested on.

To keep `console_analyze` in Claude desktop sessions, register the server yourself. This is your
own entry in `~/.claude.json`, and `status` will list it with the leftovers of the next section:

```sh
claude mcp add-json console-credit -s user \
  '{"type":"stdio","command":"/Applications/ClaudeAPISwitch.app/Contents/MacOS/claude-switch","args":["mcp-server"]}'
```

### Items an earlier version left in the global files

Earlier versions wrote the backend into `~/.claude/settings.json`, and the hybrid MCP server into
`~/.claude.json`. A session profile hides what is left there. `claude` without options still uses it,
and so does `claude-switch run` with `official` selected, because that is `claude` without options;
`switch official` warns in that case. `status` and the menu list the items by name, without values, and
do not change them:

<!-- generated:en.leftovers -->
```
Left in the global files by an older claude-switch; `claude` without options still uses them
  - settings.json env.ANTHROPIC_BASE_URL
  - settings.json env.ANTHROPIC_MODEL
  - settings.json apiKeyHelper
  - .claude.json mcpServers.console-credit
  To remove (claude-switch does not write these files):
    claude mcp remove console-credit -s user
    delete the settings.json items above in /Users/you/.claude/settings.json
    env items can be values you wrote yourself: keep those
    or, with the older claude-switch still installed: claude-switch switch official
```
<!-- /generated -->

Before you update, `claude-switch switch official` in the old version removes all of them and puts
your own `apiKeyHelper` back.

Earlier versions also kept full copies of both files in
`~/Library/Application Support/ClaudeAPISwitch/backups/`. A copy can hold a token. This version
writes no new ones and deletes none, because a copy may be the only record of an older setting.
When you no longer need them:

```sh
rm -r "$HOME/Library/Application Support/ClaudeAPISwitch/backups"
```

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

`claude-switch policy strata` on a real Mac Studio with a Strata engine loaded. The output of a real run: it needs an engine log that `tests/gen_doc_outputs.sh` does not have, so it is typed here from that run (TESTING.md, "Documentation outputs").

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

The shape below is `policy lmstudio --json` for an LM Studio server whose answers carry no window. It is not generated: an LM Studio on the machine that runs `tests/gen_doc_outputs.sh` answers with its own models and windows (TESTING.md, "Documentation outputs").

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
          "text" : "model window unknown: the backend reports no context length (n_ctx, loaded_context_length or max_context_length), so the real window cannot be stated"
        },
        {
          "level" : "info",
          "text" : "engine residency is not measured for this backend: claude-switch reads no engine residency here, so only the model window bounds the context"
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
| No engine residency reading (Strata: no conversation-cache lines in the engine log; oMLX: no `/health` memory ceiling or no `KV override` line; LM Studio and custom: never read) | warns `engine residency not measured` (LM Studio and custom: `engine residency is not measured for this backend`), bounds the window by the model window only |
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

<!-- generated:en.statusline -->
```
echo-model 53k/200k (26%)
```
<!-- /generated -->

Over the resident budget the line becomes `⛔ resident 141% of budget: /compact now`,
at 80 percent `⚠ resident 84% of 103k`.

`claude-switch watch` reports the same figure for every session it can see, from two
sources: the records the status line writes, and a tail scan of
`~/.claude/projects/*/*.jsonl` for sessions that were not started from a profile.
The output below is a real run on a Mac Studio with a loaded Strata engine; it needs that engine's log and is not generated (TESTING.md, "Documentation outputs").

```
engine: cap 3584 MiB, slots 4, 17 kB/token, cold 193 tok/s
resident budget: 206k tokens (parked 1 conversations, evictions 75)
  switch_claude_code_api  145k/524k budget 103k (141%) ⛔ /compact now  iq3_s
```

## Session profile

<!-- generated:en.profile-custom -->
```
$ claude-switch profile custom
/Users/you/Library/Application Support/ClaudeAPISwitch/profiles/claude/custom.json
claude --settings "/Users/you/Library/Application Support/ClaudeAPISwitch/profiles/claude/custom.json"
  window 192k / model 200k · ×2  (model window)
  ⚠ engine residency is not measured for this backend: claude-switch reads no engine residency here, so only the model window bounds the context
```
<!-- /generated -->

The file is a complete Claude Code settings file (`env`, `apiKeyHelper`, `autoCompactWindow`,
`statusLine`, plus a `_ccswitch` block that records which numbers were used and when). Claude
Code merges it over your global settings key by key, so the profile writes every managed key it
does not set as `""`. A global token, model or window therefore does not reach this session. The
file holds no endpoint key. For oMLX, and for Strata, a custom endpoint or LM Studio with a key,
`apiKeyHelper` is `claude-switch backend-key <kind> --for <base URL>`, which reads the key when
Claude Code asks for it, and gives it only while that backend is still at the profile's base URL.
After you change the backend's address (`custom set --base`, oMLX's port, another Strata
instance), write the profile again with `claude-switch profile <kind>`; a profile written by an
older claude-switch, whose helper has no `--for`, also needs that. It is written with mode 0600 under
`~/Library/Application Support/ClaudeAPISwitch/profiles/claude/` (`CLAUDE_SWITCH_APPSUPPORT_DIR`
moves it); `~/.claude/profiles/` is left to you and is never read or written:

<!-- generated:en.profile-custom-mode -->
```
-rw-------  /Users/you/Library/Application Support/ClaudeAPISwitch/profiles/claude/custom.json
```
<!-- /generated -->

Each kind has its own file, so selecting another backend does not change a profile already written,
and two terminals can run two backends at the same time.

## oMLX

oMLX owns its configuration. claude-switch reads `~/.omlx/settings.json` at each command and
never writes it: host, port, `auth.api_key`, and the tier models `claude_code.opus_model`,
`sonnet_model` and `haiku_model`. It starts no oMLX server.

```sh
claude-switch models omlx                  # model ids oMLX serves, with n_ctx
claude-switch check omlx                   # one POST /v1/messages round trip
claude-switch switch omlx                  # select it for `claude-switch run`
claude-switch switch official              # and back
claude-switch run omlx                     # start claude on it without selecting it
claude-switch profile omlx                 # write the profile: opus tier model
claude-switch profile omlx --tier sonnet   # write the profile: sonnet tier model
claude-switch policy omlx                  # the derived context window
```

`--opus`, `--sonnet`, `--haiku` and `--model` replace a tier until the profile is written
again: `run` and `switch` read the tiers from oMLX each time. `switch omlx --model` is therefore
refused; for one session use `claude-switch run omlx -- --model <id>`. Besides the endpoint, model
and window keys the profile sets `API_TIMEOUT_MS`, `CLAUDE_CODE_AUTO_MODE_SERVER`,
`permissions.deny` for `LSP` and `useAutoModeDuringPlan`.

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

<!-- generated:en.custom -->
```
$ claude-switch custom set --base http://127.0.0.1:19423 --token demokey1234567890 --model echo-model
declared: 127.0.0.1 http://127.0.0.1:19423
serving: 4 models
  mock-model n_ctx=200000
  Qwen4-35B-A3B-oQ4e-mtp n_ctx=200000
  Qwen4-35B-A3B-oQ8e-mtp n_ctx=200000
  MarkItDown n_ctx=200000
$ claude-switch custom show
base: http://127.0.0.1:19423
token: keychain demo…7890
model: echo-model
```
<!-- /generated -->

A trailing `/v1` is stripped, because Claude Code appends `/v1/messages` itself. The
key is stored in the app's own config and printed masked everywhere. The menu has the
same entry: **Set custom endpoint…**. Detection stays live even for a hand-declared
endpoint: `GET /v1/models` decides whether it is serving, and its `meta.n_ctx` decides
the model window. Nothing tries to start a server this app does not know how to start.

![After the click, earlier version. Header: `Current: custom · http://127.0.0.1:19430`, `Applies to NEW
claude sessions`, result line `✓ Switched → 127.0.0.1 · echo-model ⚠ engine residency not
measured: no conversation-cache lines in the engine log` (earlier version wording). The check mark sits on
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

The screenshots above were captured with an earlier version: its rows are flat, its header reads
`Current` and it has `Restore backup`. The menu now reads:

| Item | Behaviour |
| --- | --- |
| Header lines | selected backend, model and base, the last result, a token-load warning at 80 percent |
| ⚠ Left in the global files … | shown only when an earlier version left items there: their names and how to remove them |
| Official Claude API | select |
| Console API Credit | full session or hybrid, their models, Copy new-session command, the `cc-ask` items, set and remove the key |
| Local Engines | LM Studio, Strata and oMLX with `(serving)` or `(stopped)`; under oMLX its three tier models, any note from discovery, and two copy items (Claude Code, Codex); Model, Server, Set LM Studio token… (with `(stored)` when the Keychain holds one; the field starts empty and an empty entry stores nothing), Remove LM Studio token (enabled only while one is stored), Context / compaction, and Copy new-session command (LM Studio, Strata) |
| Custom endpoint | select, models, Copy new-session command, set and remove the endpoint |
| Check status now | runs detection again |
| Tools & History | live token load, Open settings.json (in your text editor), Open log, install the CLI shortcuts |
| Start at login (`SMAppService`), Quit | |

The oMLX copy items write the session profile and put the same line `local command` prints on
the clipboard. They are disabled while oMLX is not serving, and the Codex one is also disabled
when `codex` is not on `PATH`. A failure leaves the clipboard as it was and shows as the result
line.

The menu bar title is the `switch.2` SF Symbol with a coloured state dot (teal for oMLX); while an
action runs it shows `hourglass`.

## CLI

`claude-switch help` prints this (the Korean UI language prints it in Korean):

<!-- generated:en.help -->
```
  status [--json]                  selected backend, backend of plain `claude`, detection
  list                             supported backends
  switch <kind> [--model id|auto] [--no-autostart]
                                   select the backend `run` starts
                                   (official|console|hybrid|lmstudio|strata|omlx|custom)
  run [<kind>] [-- claude args]    start claude on the selected backend, or on <kind>
  ask [-s <session-id>] "<prompt>" single-shot Console credit call (multi-session safe; alias: cc-ask)
  sessions [--all] [--limit N] [--json]
                                   list Claude Code session IDs for -s
  install-cli [--dir DIR]          install cc-ask & claude-switch into ~/.local/bin
  console set [--key K|--stdin] [--model id]
                                   store Console API key in macOS Keychain
  console show | console clear     print status / remove Console API key
  keychain-key                     (claude apiKeyHelper: print Keychain key)
  backend-key lmstudio|strata|omlx|custom --for <base URL>
                                   (claude apiKeyHelper: print that backend's key, from its own file or the Keychain,
                                    only while that backend's address is <base URL>)
  mcp-server                       (claude stdio MCP server for hybrid mode)
  custom set --base URL [--token K] [--model id] [--title NAME]
                                   declare one Anthropic-compatible endpoint
  custom show | custom clear       print / remove the declared endpoint
  lmstudio token set [--token K|--stdin]
                                   store LM Studio's API token in macOS Keychain
  lmstudio token show | clear      say whether one is stored / remove it
  models <kind>                    detected models (n_ctx / max_input_tokens)
  check <kind>                     POST /v1/messages round trip
  profile <kind> [--model id] [--statusline|--no-statusline]
                                   write a session profile + print its command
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

A usage error (unknown command or flag, a flag without its value, a kind the command does not
take) exits 64 with one line on stderr; with --json (local command: --format json) stdout holds
one JSON error document instead. A valued flag also takes --flag=value; a value that is one of
the command's flag names goes only after =.
```
<!-- /generated -->

The command table in `src/Sources/claude-switch/CLIArgs.swift` (`CLICommand`) declares, for each
subcommand, the flags that take a value, the flags that take none, and whether it takes a `<kind>`;
one parser reads it for every subcommand. A usage error (unknown command, subcommand or flag, a
valued flag without its value, a kind the command does not take, an extra argument) exits 64 with
one line on stderr. A command that takes `--json` (`local command`: `--format json`) prints one
JSON error document on stdout instead (`ok: false`, `error.code: "usage"`). A valued flag also
takes `--flag=value`. It does not take `--` or one of the command's flag names as its value
(`switch strata --model --no-autostart` is a usage error); such a value goes after `=`. For `ask`, a prompt word that starts with `-` goes after `--`. The kind lists
in this text come from the cases of `BackendKind`. `profile`, `models` and `check` report an absent
backend (exit 66) and one that does not serve (exit 69) as different lines on stderr, and `profile`
reports a profile it cannot write (exit 73): the exit codes of the `local` group.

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

## Secrets

| Rule | Where |
| --- | --- |
| No key is copied into a profile: `apiKeyHelper` (Codex: `auth.command`) runs `claude-switch backend-key <kind> --for <base URL>`, which reads the key when asked (oMLX and Strata: that backend's own file; custom and LM Studio: the Keychain) and prints it only while that backend's address is still the `--for` URL | `sessionCredential`, `backendKey` |
| The Console key, the custom endpoint key and the LM Studio token are kept in the login Keychain, one generic password each: `ClaudeAPISwitch.console`, `ClaudeAPISwitch.custom`, `ClaudeAPISwitch.lmstudio`, set with `console set`, `custom set --token` and `lmstudio token set`. `config.json` holds none of them, and `lmstudio token show` says only whether a token is stored | `KeychainItem` in `Core.swift` |
| A `config.json` written by an earlier version can hold `custom.token` and `lmstudioToken`. The next start (app or CLI) writes them to the Keychain, then removes them from `config.json`; if a Keychain write fails, `config.json` is left as it was and the error goes to stderr or to the menu | `Store.migrateTokens` |
| The app's own log and config never hold it in plaintext: `logEvent` masks any field whose key contains `token` or `key` | `Core.swift` |
| Menu and CLI print `first4…last4`, and `****` for keys of 8 characters or fewer | `maskSecret` |
| Claude Code's own Keychain item (`Claude Safe Storage`) is read once, read-only, to report whether you are logged in; it is never written | `check official`, `gatherStatus` |

## Known limitations

- macOS only. The menu bar is `NSStatusItem` (AppKit); the CLI half has no GUI dependency but still assumes macOS helpers (`security`, `lms`, `SMAppService`).
- A selection applies to sessions started with `claude-switch run`. A running session keeps its backend; restart it to change it.
- `claude` without options, the IDE extensions and the Claude desktop app do not follow the selection unless you set them up as in "Programs that start `claude`".
- The resident KV budget is parsed from the Strata engine's log format. Other engines get the model-window and cold-read bounds only, and the app says `engine residency not measured` instead of estimating.
- Context-window truth depends on the endpoint reporting `meta.n_ctx`. An endpoint that does not is warned about, and no window is published for it.
- Claude Code merges a session profile over your global settings key by key. The profile blanks every managed key it does not set, but other `env` keys of your own stay in effect.
- Codex sessions are offered for oMLX only; the other backends have not had a Codex turn run against them.
- A `.app` bundle is ad-hoc signed. Gatekeeper complains, and there is no notarization.
- The Strata instance JSON format is reverse-engineered from files on disk; an app update can change it and detection will fail.

## Tests

`TESTING.md` records what was run and where: Mac Studio against real local servers, a clean
macOS VM against fake `lms` and echo fixtures, and the GUI driven by menu clicks.
`tests/probe_global_files_untouched.sh` runs `switch`, `profile` and `run` for every backend against
a fixture folder and fails when a global file changes.
`tests/echo_server.py` is the Anthropic-compatible fixture the suite uses; it is also
the quickest way to try a switch without a real model.
The command outputs printed in this file, `README.ko.md` and `docs/04_omlx_codex_local_cli.md` are generated:
`zsh tests/gen_doc_outputs.sh <binary> check` runs the binary again and exits 1 with a `diff` when a document differs
(TESTING.md, section Q).

## Documentation

| File | Contents |
| --- | --- |
| `docs/01_findings.md` | the measurements the design rests on: where Claude Code reads its endpoint, what each local server actually answers, with the curl sessions that proved it |
| `docs/02_design.md` | architecture, the decisions taken and the stage plan |
| `docs/04_omlx_codex_local_cli.md` | design of the oMLX backend, the Codex profile and the `local` command group |
| `docs/05_session_profile_switch.md` | why a switch writes no global file, the measured settings precedence, and the leftovers of earlier versions (in Korean) |
| `TESTING.md` | the executed test record and how to repeat it |
| `SECURITY.md` | what the binary touches, and how secrets are handled |
| `docs/assets/` | `menu.png` (the menu before a click), `switched.png` (the menu after one click), `demo.gif` (the same click, recorded). All three were captured on macOS 27 against an isolated instance whose `CLAUDE_CONFIG_DIR` was a fixture directory, with the English UI strings selected |

## License

MIT. See [LICENSE](LICENSE).
