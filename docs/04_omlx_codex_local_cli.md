# 4. oMLX backend, Codex sessions, and the `local` CLI for agents

Status: design decided on 2026-12-14 (card k15) and implemented the same day by the cards of
section 4.8 (k18 to k24 and k26). This document was updated afterwards to what was built.
Section 4.9 records the five decisions.
Card k45 (2026-12-16) removed the global switch: `switch omlx` selects the backend that
`claude-switch run` starts, and no command writes `~/.claude/settings.json`
([05_session_profile_switch.md](05_session_profile_switch.md)). Sections 4.1 to 4.7 are updated to
that; 4.8 and 4.9 are the record of 2026-12-14.

Request (2026-12-14): apply the two oMLX integrations (Claude Code and Codex) to claude-switch,
and give external programs a CLI that reports which local AI backends can be used and returns
the command that starts a session on one of them, so that an AI agent can inspect the local
backends with shell commands and start a session itself.

## 4.1 Scope

| In scope | Realised as |
| --- | --- |
| Claude Code on oMLX | a seventh `BackendKind`, `omlx`, with per-tier models |
| Codex on oMLX | a Codex profile file `$CODEX_HOME/ccswitch-omlx.config.toml` written by claude-switch |
| Inventory and state for agents | `claude-switch local status --json` |
| Session command for agents | `claude-switch local command <kind> --tool claude\|codex` (shell line and JSON) |
| Starting a session | `claude-switch local run <kind> --tool claude\|codex` |
| Round trip | `claude-switch local check <kind> --tool api\|claude\|codex` |

Not in scope:

- Claude Desktop. `omlx-cli launch claude_desktop` writes a gateway profile under
  `~/Library/Application Support/Claude-3p/configLibrary/`. claude-switch does not write there.
  The `claude-opus` / `claude-sonnet` / `claude-haiku` aliases stay owned by oMLX.
- The Codex desktop app (`omlx-cli launch codex_app`). See 4.4.4.
- oMLX's own MCP setting (`~/.omlx/settings.json` `mcp.config_path`, `null` on this Mac). It
  configures tools that the oMLX server exposes, and neither integration reads it at launch.
- Starting or stopping the oMLX server, loading or unloading models, changing `~/.omlx/*.json`.
- An MCP surface for the new commands. The request asks for shell commands.

## 4.2 Facts this design rests on

Read on this Mac on 2026-12-14. oMLX 0.8.6rc1 at `http://127.0.0.1:8000`, Claude Code 2.1.346
(`/opt/homebrew/bin/claude`), `codex-cli 0.177.4` (`/opt/homebrew/bin/codex`). Paths under
`/Applications/oMLX.app/Contents/Resources/omlx/` are written without that prefix.

| Fact | Value | How it was read |
| --- | --- | --- |
| oMLX serves the Anthropic API | `POST /v1/messages`, streaming, `tool_use`, thinking, `count_tokens` all 200 | k12 result (c4), requests on 2026-12-12 |
| oMLX serves the OpenAI Responses API | route `POST /v1/responses` exists: an empty JSON body returns 422 | `curl` on 2026-12-14, `server.py` line 8811 |
| Auth | `Authorization: Bearer` and `x-api-key` both accepted; `GET /v1/models` without a key is 401; `GET /health` needs no key | k12 result, `curl` on 2026-12-14 |
| Key location | `~/.omlx/settings.json` `auth.api_key` (file mode 600) | key name only, value not read into any output |
| Tier models | `~/.omlx/settings.json` `claude_code.opus_model` = `Qwen4-35B-A3B-oQ8e-mtp`, `sonnet_model` = `haiku_model` = `Qwen4-35B-A3B-oQ4e-mtp`, `mode` = `local`, `desktop_enabled` = `true` | file read |
| Model window | `GET /v1/models/status` `max_context_window` = 1,048,576 for both models; `max_tokens` = 32,768 | request, 200 |
| Memory | `GET /health` `engine_pool.final_ceiling` 32,076,696,344 and `current_model_memory` 23,278,387,485 (both models loaded). The ceiling is recomputed on every poll (`process_memory_enforcer.py` lines 15 to 17); readings between 31.6 GB and 48.4 GB were taken on 2026-12-12 and 2026-12-14 | request, file read |
| Load | `GET /api/status` `active_requests`, `waiting_requests`; `scheduler.max_concurrent_requests` = 8 in `~/.omlx/settings.json` | request, file read |
| Speed | `GET /api/status` `avg_prefill_tps` 1022.8, `avg_generation_tps` 16.7 (averages since server start) | request |
| KV bytes per token | `~/.omlx/logs/server.log` line `KV override 22.73 KB/tok`; no HTTP endpoint reports it | `grep -c "KV override"` = 9 |
| What `omlx-cli launch claude` sets | see 4.3.6 | `integrations/claude.py`, `cli.py` `launch_command` |
| What `omlx-cli launch codex` sets | `-c model_provider="omlx"`, `-c model_providers.omlx.name`, `.base_url="http://127.0.0.1:8000/v1"`, `.env_key="OMLX_API_KEY"`, `-c model_catalog_json=~/.codex/omlx-codex-models-<sha256 prefix>.json`, `-m <model>`, env `OMLX_API_KEY`. `~/.codex/config.toml` is not written | `integrations/codex.py` |
| Codex request with a custom provider | `POST <base_url>/responses` with `Authorization: Bearer <token>` | `codex exec` against a loopback listener, three runs |
| Codex profile file | `codex -p <name>` layers `$CODEX_HOME/<name>.config.toml` over `config.toml`. A profile file holding `model_provider` and `[model_providers.<id>]` was accepted | same loopback runs |
| Codex key by command | `[model_providers.<id>.auth]` with `command` and `args`: Codex ran the command and sent its stdout as the Bearer token | same loopback runs |
| `-c` in Codex 0.177.4 | `codex --help` labels `-c, --config` "Deprecated. Override a legacy configuration key." | `codex --help` |
| Codex desktop app | `/Applications/Codex.app` and `/Applications/ChatGPT.app` are absent. `codex app` "opens the app installer if missing" | `codex --help` |
| LM Studio, Strata today | both `present: true`, `serving: false` in `claude-switch status --json` | command run |

The loopback runs used a temporary `CODEX_HOME`, sent nothing to oMLX, and loaded no model. The
script is not part of the repository; card C5 repeats the measurement against oMLX itself.

## 4.3 Claude Code on oMLX

### 4.3.1 Kind and detection

`BackendKind` gains `omlx`. The CLI and JSON spelling is `omlx`, the menu title is `oMLX`.

| Field of `Backend` | Source |
| --- | --- |
| `present` | `~/.omlx/settings.json` exists, or `/Applications/oMLX.app` exists |
| `base` | `server.host` and `server.port` from `~/.omlx/settings.json`, by the launcher's rule: the first address of a comma-separated list; `127.0.0.1` when the address is empty, `0.0.0.0`, `::`, or TLS is on. Default `http://127.0.0.1:8000` |
| `serving` | `GET /health` is 200 and `GET /v1/models/status` with the key is 200 |
| `models` | entries of `GET /v1/models/status` whose `model_type` is `llm` or `vlm` and whose `is_hidden` is false. `ModelInfo.ctx` = `max_context_window` |
| `model` | the model of the selected tier (4.3.2) |
| `token` | not stored in `Backend`. See 4.3.3 |
| `notes` | `401` when the key is rejected, `claude_code.mode <value>` when it is not `local`, and a line when `GET /health` does not answer (`note.omlx.down`), when `settings.json` has no `auth.api_key` (`note.omlx.nokey`) or cannot be read (`note.omlx.nosettings`; `nokey` is then not added) |

`fetchModels` in `HTTPKit.swift` stays as it is for the other kinds. oMLX gets its own reader of
`/v1/models/status`, because `/v1/models` reports `max_model_len` and not the configured window,
and also lists the `claude-*` aliases and non-chat entries (`MarkItDown`).

A new environment override `CLAUDE_SWITCH_OMLX_HOME` replaces `~/.omlx` for the two files read
(`settings.json`, `logs/server.log`), in the same way `CLAUDE_CONFIG_DIR` and
`CLAUDE_SWITCH_APPSUPPORT_DIR` already redirect the other paths. It exists so that a run can
point claude-switch at a directory with a wrong port or a wrong key and show the failure.

### 4.3.2 Tier models

Decided (Q1): oMLX is the single owner. claude-switch reads
`claude_code.opus_model`, `sonnet_model` and `haiku_model` from `~/.omlx/settings.json` each time
it writes a profile or switches. It stores no copy.

| Case | Result |
| --- | --- |
| all three set and present in `/v1/models/status` | used as they are |
| a tier is empty | that tier takes the main model, as `integrations/claude.py` does (`ctx.opus_model or ctx.model`) |
| a tier names a model that `/v1/models/status` does not list | the command stops before writing anything. oMLX answers an unknown `model` with 404, so the session would fail on its first request for that tier |
| `--opus ID`, `--sonnet ID`, `--haiku ID` on the command line | override that tier for this one profile. Not stored |

The main model of a session is chosen by `--tier opus|sonnet|haiku` (default `opus`, which is
also oMLX's `default_model` today) or by `--model ID`. `ANTHROPIC_MODEL` is written as the real
model id, as the launcher does.

`envSet` in `Engine.swift` today copies one model into `ANTHROPIC_MODEL`,
`ANTHROPIC_SMALL_FAST_MODEL` and the three tier variables. It gains a tier form:

| Variable | Value for `omlx` |
| --- | --- |
| `ANTHROPIC_MODEL` | model of the selected tier, or `--model` |
| `ANTHROPIC_DEFAULT_OPUS_MODEL` | opus tier model |
| `ANTHROPIC_DEFAULT_SONNET_MODEL` | sonnet tier model |
| `ANTHROPIC_DEFAULT_HAIKU_MODEL` | haiku tier model |
| `ANTHROPIC_SMALL_FAST_MODEL` | haiku tier model |

The other kinds keep the one-model form.

### 4.3.3 Key

The key is read at the moment it is needed and is written nowhere by claude-switch.

- A new subcommand `claude-switch backend-key <kind> --for <base URL>` prints the key of one
  backend to stdout and exits 0, or prints nothing, writes one line to stderr and exits 1. For
  `omlx` it reads `auth.api_key` from `~/.omlx/settings.json`. It is the counterpart of the
  existing `keychain-key` (Console key).
- A Claude Code profile for `omlx` sets `apiKeyHelper` to
  `"<claude-switch>" backend-key omlx --for 'http://127.0.0.1:8000'`, the URL being the
  profile's own `ANTHROPIC_BASE_URL`. Claude Code sends the helper's output as `X-Api-Key`
  and `Authorization: Bearer`; oMLX accepts both. The profile holds no `ANTHROPIC_AUTH_TOKEN`.
- When oMLX's key is changed in its dashboard, the next helper call returns the new key.
- The key is printed only while the backend is still configured with the `--for` URL (card
  k30). The base URL is written into the profile when the profile is written, and the key is
  read at each call, so without this check a profile written for address A sends a key that now
  belongs to address B to A: `custom set --base B --token TB` after a profile for A, a second
  Strata instance file, a changed oMLX port.

  | kind | Key printed | Source of the address it is compared with |
  | --- | --- | --- |
  | `omlx` | `auth.api_key` | the connect address of `~/.omlx/settings.json` (`server.host`, `server.port`, `tls.enabled`) |
  | `strata` | `api_key` of the instance file whose `http://host:port` matches, not the first instance in port order. When several files match (a file left by an engine that did not unload keeps the port a later load reuses), the file whose key the engine accepts on `GET /v1/models`, the choice `discoverStrata` makes (`liveStrataInstance`, card k51); with one matching file no request is sent; when no key is accepted, the first file in port, then path order | every file in the instance folder |
  | `custom` | the Keychain item `ClaudeAPISwitch.custom` (`custom set --token`, card k46) | `custom set`'s `--base` |
  | `lmstudio` | the Keychain item `ClaudeAPISwitch.lmstudio` (card k46) | `http://127.0.0.1:<port>` for each port LM Studio's discovery tries: the `lms server status` port, the server config port, 1234 |

  Comparison: scheme and host lowercased, the scheme's default port written out (80, 443), a
  trailing `/` removed; the path is compared, query and user info are not. The `--for` URL may
  also be the base URL followed by `/v1`, the `base_url` of a Codex profile (4.4.2). Host names
  are not resolved: `localhost` and `127.0.0.1` are different addresses.
- `backend-key <kind>` without `--for` (the form claude-switch wrote before card k30) prints no key
  for any kind, `omlx` included, and names the commands that write the helper again
  (`claude-switch profile <kind>`, `claude-switch profile omlx --tool codex`,
  `claude-switch switch <kind>`). Keeping the old form for `omlx` would leave two ways of handling
  the key (decision Q3 rejected that), and oMLX's connect address is not always 127.0.0.1: it is
  the first address of `server.host`. Profiles and Codex profiles written by an older
  claude-switch therefore send no key until one of those commands is run. A helper an older version
  left in `~/.claude/settings.json` stays there and is shown by `status` (docs/05 5.6).
- `sessionCredential` in `Engine.swift` builds the helper for the session profile, the Codex
  profile and `local command`'s `secret.helper` from the same base URL that is written next to it.
- `isManagedApiKeyHelper` in `GlobalSettings.swift` matches both helper subcommands, `backend-key`
  with and without `--for`. `status` uses it to tell a helper an older claude-switch left in
  `~/.claude/settings.json` from the user's own.

`ANTHROPIC_AUTH_TOKEN` has precedence over `apiKeyHelper`, and Claude Code merges the `env`
of a `--settings` file over `~/.claude/settings.json` key by key, so a token the global settings
hold for another backend would be sent by a session started with the
`omlx` profile. The session profile therefore writes every `MANAGED_KEYS` key it does not set as
`""` (card k26); for `omlx` those are `ANTHROPIC_AUTH_TOKEN`, `ANTHROPIC_API_KEY` and
`CLAUDE_CODE_AUTO_COMPACT_WINDOW`. Claude Code 2.1.346 treated `""` as absent and hid the global
value. `local command` adds no warning about the global token.

### 4.3.4 Context window

`modelWindow` for `omlx` is the minimum of `max_context_window` over the main model and the three
tier models, as `cli.py` does. `CLAUDE_CODE_MAX_CONTEXT_TOKENS` is process-wide in Claude Code,
so a larger value would be wrong for the tier with the smallest window.

Today that minimum is 1,048,576. The launcher writes `CLAUDE_CODE_AUTO_COMPACT_WINDOW` only
between 100,000 and 1,000,000, so on this Mac it sets no compaction window at all. claude-switch
derives one (4.3.5).

### 4.3.5 Inputs to `derivePolicy`

`isLocalKind` returns true for `omlx`. `Residency` is filled from oMLX as follows.

| `Residency` field | Source | Reading on 2026-12-14 |
| --- | --- | --- |
| `prefillTps` | `GET /api/status` `avg_prefill_tps` | 1022.8 |
| `bytesPerToken` | last `KV override N KB/tok` line of `~/.omlx/logs/server.log`, times 1024 | 23,275 |
| `capMib` | (`final_ceiling` - `current_model_memory`) from `GET /health`, in MiB | 8,384 |
| `slots`, `parkedConvs`, `evictions` | none. oMLX reports no such counters | nil |
| `engineMaxContext` | the minimum window of 4.3.4 | 1,048,576 |

With these readings and the defaults (`DEFAULT_SESSIONS` 2, `DEFAULT_COLD_PREFILL_S` 300) the
three candidates of `derivePolicy` are 306,840 (cold re-read), 188,867 (resident budget divided
by two sessions) and 1,040,576 (model window), which gives a window of 188,000. That number was
computed from that day's readings, and it changes when the inputs change: card k19's `policy omlx`
printed 216,000 (cap 17,754 MiB, 726.1 tok/s) and, after one long request had lowered
`avg_prefill_tps` to 378, 112,000.

Three limits of these inputs, stated in the profile's warnings:

- The ceiling moves with the memory use of other applications, so `capMib` is a reading of one
  moment. The profile records when it was written (`_ccswitch.written`), and `local status`
  reports the live value.
- `avg_prefill_tps` is an average over all requests since server start, including short ones.
  k12 measured about 2,000 tok/s for inputs of 23K to 93K tokens on `oQ8e-mtp` alone.
- (`final_ceiling` - `current_model_memory`) is an upper bound of the KV budget, not the budget.
  oMLX throttles prefill at about 90% of `final_ceiling` (the log of card k19:
  `Prefill above max_bytes at 148096 tokens: 36.8GB > 36.2GB (ceiling: 40.3GB)`), and its buffer
  pool (3.8 to 5.8 GB in that run) and prefill buffers use the same memory.
  `current_model_memory` stayed at 21.68 GiB while the session filled, so the KV cache is not
  counted in it.

When the `KV override` line is absent, `bytesPerToken` is nil, the resident-budget candidate is
dropped, and the `policy.noresidency.omlx` warning is shown (`engine residency not measured: it needs the memory ceiling of oMLX's /health and a `KV override` line in oMLX's server.log`).

### 4.3.6 Settings the launcher applies

| `omlx-cli launch claude` | Session profile (`<AppSupport>/profiles/claude/omlx.json` (docs/02 2.5.1)) | Reason |
| --- | --- | --- |
| `ANTHROPIC_BASE_URL` | env | |
| `ANTHROPIC_AUTH_TOKEN` = key | `""`; `apiKeyHelper` | 4.3.3 |
| `ANTHROPIC_API_KEY` = `""` | `""` | the helper supplies the key |
| `ANTHROPIC_MODEL`, three tier variables | env | 4.3.2 |
| `CLAUDE_CODE_SUBAGENT_MODEL` = haiku tier | not written | k12 decision 2: subagents follow the session's model. With today's tiers the haiku model equals the sonnet model, so the value would change nothing now |
| `CLAUDE_CODE_MAX_CONTEXT_TOKENS` | env | 4.3.4 |
| `CLAUDE_CODE_AUTO_COMPACT_WINDOW` | `autoCompactWindow` setting, or env under `--hard` | existing policy rule (`policyEnv`, `policySettings`) |
| `CLAUDE_CODE_ATTRIBUTION_HEADER=0` | env | already written for every local kind |
| `CLAUDE_CODE_AUTO_MODE_SERVER=0` | env | not in `MANAGED_KEYS` |
| `API_TIMEOUT_MS=3000000` | env | not in `MANAGED_KEYS`: the other kinds' profiles leave the user's value alone |
| `CLAUDE_CODE_DISABLE_NONESSENTIAL_TRAFFIC=1` | not written | it turns off cross-session messaging (`ListAgents`, `SendMessage`), which the kanban sessions on this Mac use. The launcher's own `--cross-session` flag leaves it unset for the same reason |
| `DISABLE_AUTOUPDATER`, `DISABLE_ERROR_REPORTING`, `DISABLE_FEEDBACK_COMMAND`, `CLAUDE_CODE_DISABLE_FEEDBACK_SURVEY` (launcher, `--cross-session` only) | not written | they do not concern the backend; the user's own settings decide |
| `--disallowedTools LSP` | `permissions.deny: ["LSP"]` | the launcher's reason holds: an LSP tool schema added mid-session changes the system region of the prompt and forces a full re-prefill |
| `--settings {"useAutoModeDuringPlan":false}` | `useAutoModeDuringPlan: false` | local prefill can exceed the plan classifier's deadline |

Card k19 confirmed that `permissions.deny: ["LSP"]` in a `--settings` file removes the LSP tool
as `--disallowedTools LSP` does: without a deny rule the session had 24 tools with `LSP` among
them, and both forms had 23 tools without it.

Shape of the profile, generated by `tests/gen_doc_outputs.sh` (TESTING.md, "Documentation outputs"): `profile omlx` against `tests/mock_cred_origin.py`, which answers with the oMLX responses recorded in `tests/mock_omlx_*.json`. `autoCompactWindow` and the resident figures are computed from those recorded readings, so they differ from the figures of a live oMLX (4.3.5). The generator replaces `written` with a fixed time. Every block between a pair of `<!-- generated:… -->` markers in this file is made the same way.

<!-- generated:en.profile-omlx-file -->
```json
{
  "_ccswitch" : {
    "compact_window" : 104000,
    "kind" : "omlx",
    "model" : "Qwen4-35B-A3B-oQ8e-mtp",
    "model_window" : 1048576,
    "reason" : "cold re-read 300s @ 358 tok/s, model window",
    "resident_budget_tokens" : 0,
    "resident_cap_mib" : 19425,
    "sessions" : 2,
    "tiers" : {
      "haiku" : "Qwen4-35B-A3B-oQ4e-mtp",
      "opus" : "Qwen4-35B-A3B-oQ8e-mtp",
      "sonnet" : "Qwen4-35B-A3B-oQ4e-mtp",
      "source" : "omlx:claude_code"
    },
    "written" : "2026-12-14T10:20:31Z"
  },
  "apiKeyHelper" : "\"/Applications/ClaudeAPISwitch.app/Contents/MacOS/claude-switch\" backend-key omlx --for 'http://127.0.0.1:8000'",
  "autoCompactWindow" : 104000,
  "env" : {
    "ANTHROPIC_API_KEY" : "",
    "ANTHROPIC_AUTH_TOKEN" : "",
    "ANTHROPIC_BASE_URL" : "http://127.0.0.1:8000",
    "ANTHROPIC_DEFAULT_HAIKU_MODEL" : "Qwen4-35B-A3B-oQ4e-mtp",
    "ANTHROPIC_DEFAULT_OPUS_MODEL" : "Qwen4-35B-A3B-oQ8e-mtp",
    "ANTHROPIC_DEFAULT_SONNET_MODEL" : "Qwen4-35B-A3B-oQ4e-mtp",
    "ANTHROPIC_MODEL" : "Qwen4-35B-A3B-oQ8e-mtp",
    "ANTHROPIC_SMALL_FAST_MODEL" : "Qwen4-35B-A3B-oQ4e-mtp",
    "API_TIMEOUT_MS" : "3000000",
    "CLAUDE_CODE_ATTRIBUTION_HEADER" : "0",
    "CLAUDE_CODE_AUTO_COMPACT_WINDOW" : "",
    "CLAUDE_CODE_AUTO_MODE_SERVER" : "0",
    "CLAUDE_CODE_MAX_CONTEXT_TOKENS" : "1048576"
  },
  "permissions" : {
    "deny" : [
      "LSP"
    ]
  },
  "statusLine" : {
    "command" : "\"/Applications/ClaudeAPISwitch.app/Contents/MacOS/claude-switch\" statusline || true",
    "type" : "command"
  },
  "useAutoModeDuringPlan" : false
}
```
<!-- /generated -->

### 4.3.7 Selection and session profile

| | `switch omlx` | `profile omlx`, `local command omlx` |
| --- | --- | --- |
| Written files | `<AppSupport>/profiles/claude/omlx.json` (docs/02 2.5.1) and `selected` in `<AppSupport>/config.json` | the profile only |
| Applies to | sessions started afterwards with `claude-switch run` | the one session started with `claude --settings <file>` |
| Tiers | read from oMLX; `--model` is refused, because no tier is stored (Q1) | read from oMLX, or the flags of this call |
| Undo | `switch official` | delete the file |

`claude-switch run omlx` starts a session without changing the selection, and
`claude-switch run omlx -- --model <id>` passes a model to that session. Plain `claude` and the
sessions that other tools start on this Mac are not moved by either column.

`backendKind(env:managedApiKeyHelper:managedMcpServer:discovered:)` in `Engine.swift` recognises
the backend of plain `claude`, read from the global files, as `omlx` by `ANTHROPIC_BASE_URL` equal
to the oMLX base; `globalSelection` and `statusline` both call it. That comparison is placed before
the "managed `apiKeyHelper` means `console`" branch, because `omlx` carries a managed helper too.

### 4.3.8 The k12 decisions, restated

| k12 section 5 | k12 recommendation | This design | Changed |
| --- | --- | --- | --- |
| 1. A model per tier | store tiers for oMLX in `StoreConfig` | read them from `~/.omlx/settings.json` `claude_code.*` (Q1) | yes. On 2026-12-14 the user set the tiers in oMLX's Integrations page. A second copy in `Store` would be a second owner, and oMLX's `claude-*` aliases would follow one while claude-switch followed the other |
| 2. `CLAUDE_CODE_SUBAGENT_MODEL` | do not set | do not set | no |
| 3. Where the key is read | `~/.omlx/settings.json` at use, through `apiKeyHelper` | same, through `backend-key omlx --for <base URL>` | no |
| 4. Where the window is read | `/v1/models/status` `max_context_window`, minimum over tiers | same | no |
| 5. `Residency` inputs | HTTP endpoints; bytes per token from the log | same | no. The memory sentence of k12 is corrected: the ceiling is not fixed (4.2) |
| 6. LSP deny, `useAutoModeDuringPlan`, `NONESSENTIAL_TRAFFIC` | copy the first two, not the third | same, in the session profile only | no |
| 7. Aliases or real ids | real ids | real ids | no |
| 8. Strata together with oMLX | user lowers oMLX's ceiling by hand | not decided here. `local status` reports both backends and the live ceiling, so the state is visible | - |
| 9. Model downloads | user decision | out of scope | - |

## 4.4 Codex

### 4.4.1 What a Codex session on a local backend needs

Codex 0.177.4 with a custom provider sends `POST <base_url>/responses` (OpenAI Responses API)
with a Bearer token. A backend can serve Codex only if it serves that route. The Anthropic
route that Claude Code uses is a different one.

| Backend | `POST /v1/responses` | State on 2026-12-14 |
| --- | --- | --- |
| oMLX | route exists (422 on an empty body). A full Codex turn with a tool call has not been run | usable after card C5 confirms it |
| LM Studio | not checked: the server is stopped | not offered |
| Strata | not checked: the server is stopped, and this card does not send requests to Strata. `~/.codex/config.toml.bak-20261211-openai-default` holds a `[model_providers.strata]` section with `wire_api = "responses"` at `http://127.0.0.1:47831/v1`, a different port from the instance file's 18500 | not offered |
| custom | depends on the declared endpoint | not offered |

Decided (Q4): Codex sessions are offered for `omlx` only. For the other kinds
`local status` reports `sessions.codex.supported: false` with the reason `not verified`, and
`local command <kind> --tool codex` exits 72. Each of them becomes available through its own
card that runs a real Codex turn against it.

### 4.4.2 What claude-switch writes

One profile file per backend, `$CODEX_HOME/ccswitch-<kind>.config.toml` (default
`~/.codex/ccswitch-omlx.config.toml`), mode 600. `~/.codex/config.toml` is not written. The
user's base configuration (approval policy, sandbox mode, MCP servers, hooks) stays in effect
because the profile is layered over it.

<!-- generated:en.codex-config -->
```toml
# Written by claude-switch. Regenerated by `claude-switch profile omlx --tool codex`.
model = "Qwen4-35B-A3B-oQ4e-mtp"
model_provider = "ccswitch-omlx"
model_context_window = 1048576

[model_providers.ccswitch-omlx]
name = "oMLX (claude-switch)"
base_url = "http://127.0.0.1:8000/v1"

[model_providers.ccswitch-omlx.auth]
command = "/Applications/ClaudeAPISwitch.app/Contents/MacOS/claude-switch"
args = ["backend-key", "omlx", "--for", "http://127.0.0.1:8000/v1"]
```
<!-- /generated -->

| Choice | Reason |
| --- | --- |
| a profile file and `codex -p ccswitch-omlx`, not `-c` overrides | 0.177.4 labels `-c` deprecated; the command stays one short argument; the loopback run accepted provider keys in a profile file |
| provider id `ccswitch-omlx`, not `omlx` | `omlx-cli launch codex_app` writes `[model_providers.omlx]` into `config.toml`. A separate id keeps the two from overwriting each other |
| `auth.command`, not `env_key` | no key in the file, in the environment, or in the printed command. Same source as 4.3.3; `--for` is the `base_url` above, so the key is given only while oMLX is at that address |
| `model` | `--model`, else `integrations.codex_model` of `~/.omlx/settings.json` (`null` today), else `default_model` of `GET /health`. Codex has no tiers |
| `model_context_window` in the profile | the profile names one model, so one window is correct for it. `max_context_window` of that model |
| no `model_catalog_json` | oMLX's launcher writes a catalog so that `/model` can switch among all served models, and to do so it first runs Codex against a loopback listener to capture its built-in instructions. A claude-switch profile names one model. Without a catalog Codex prints `Model metadata for <id> not found. Defaulting to fallback metadata`; card k21 measured it (below); no catalog was added |

### 4.4.3 Commands

| Mode | `argv` |
| --- | --- |
| interactive | `codex -p ccswitch-omlx` |
| single shot | `codex exec -p ccswitch-omlx <prompt>` |

The Codex profile is written by `local command <kind> --tool codex` or by
`claude-switch profile omlx --tool codex [--model id]`; the header comment of the file names the
latter command.

Measured by card k21 on 2026-12-14 with no `model_catalog_json`: a `codex exec` turn that runs a
shell command did not finish on `Qwen4-35B-A3B-oQ4e-mtp` in 3 of 3 runs (one 300 s timeout, one
invented answer, one 180 s timeout) and finished on `Qwen4-35B-A3B-oQ8e-mtp` in 72 s with exit 0.
`local check omlx --tool codex` exited 76 on the first model (card k22). The model order of 4.4.2
currently gives `oQ4e` as the default; which default to keep, and the Trust Remote Code setting
of `oQ4e`, are open questions for the user.

Flags such as `--skip-git-repo-check`, `-C <dir>`, `--json` and `-s <sandbox>` are Codex's own
and are passed through after `--` (4.5.3). claude-switch adds none of them by itself.

### 4.4.4 `codex_app`

`omlx-cli launch codex_app` does three things: it writes a model catalog
`~/.codex/omlx-codex-app-models-<sha256 prefix>.json`; it rewrites `~/.codex/config.toml` (a
`.bak` copy first), setting the top-level `model`, `model_provider = "omlx"` and
`model_catalog_json` and appending `[model_providers.omlx]`; then it runs `codex app` with
`OMLX_API_KEY` in the environment. The desktop app reads the provider from `config.toml`, so the
change applies to every later Codex session, CLI sessions included, until the file is restored.

The desktop app is not installed on this Mac, where `codex app` opens the installer. claude-switch
does not implement this path: it would make claude-switch a second writer of
`~/.codex/config.toml`, and nothing can be confirmed by a run here. `local status` reports
`tools.codex_app.installed: false`.

## 4.5 The `local` command group

### 4.5.1 Why a group

Decided (Q2): four subcommands under one word, `local`.

| Existing command | Kept as | Relation to the group |
| --- | --- | --- |
| `sessions [--all] [--json]` | unchanged. It lists Claude Code session ids for `cc-ask -s` | none. The group has no subcommand named `sessions` |
| `status [--json]` | the `omlx` entry; since card k45 also `selected` and `leftovers` | `local status` is a separate report with a versioned schema. Both call `globalSelection` and the `discover*` functions; `local status` does not call `gatherStatus`, so it sends no Console request and looks up no Keychain item |
| `models <kind>` | unchanged, accepts `omlx` | `local status --kind <kind>` holds the same list in JSON |
| `check <kind>` | unchanged output | calls the function behind `local check --tool api` |
| `profile <kind>` | unchanged output | calls the function behind `local command --tool claude`. One implementation, two front ends |

The existing JSON of `status --json` has no version field and writes missing values as `""` and
`0`. Changing it in place would alter what present readers get. The group starts with rules that
hold for every subcommand (4.5.6), which the older commands do not follow.

The group covers the kinds for which `isLocalKind` can be true: `omlx`, `lmstudio`, `strata`,
`custom`. `official`, `console` and `hybrid` stay with the existing commands.

### 4.5.2 `local status`

```
claude-switch local status [--kind K] [--serving] [--json]
```

Reports each local backend. `--kind` limits discovery to one backend, which also skips the
others' probes. `--serving` drops backends that are not serving. `notes` and `warnings[].text` follow the UI language. No network request leaves the
machine unless `custom` is declared on another host.

JSON for this Mac as read on 2026-12-14 (the two `models` entries shortened to the fields that
are emitted). It is not generated: `local status` also asks an LM Studio on the machine that runs `tests/gen_doc_outputs.sh`, and that server's models change the output (TESTING.md, "Documentation outputs"):

```json
{
  "schema_version": 1,
  "command": "local status",
  "generated_at": "2026-12-14T10:20:31Z",
  "claude_switch": {
    "exe": "/Applications/ClaudeAPISwitch.app/Contents/MacOS/claude-switch"
  },
  "selected": { "kind": "official", "base": null, "model": null },
  "global": { "kind": "official", "base": null, "model": null },
  "tools": {
    "claude": { "installed": true, "path": "/opt/homebrew/bin/claude", "version": "2.1.346" },
    "codex": { "installed": true, "path": "/opt/homebrew/bin/codex", "version": "0.177.4" },
    "codex_app": { "installed": false, "path": null, "version": null }
  },
  "backends": [
    {
      "kind": "omlx",
      "title": "oMLX",
      "present": true,
      "serving": true,
      "base": "http://127.0.0.1:8000",
      "version": "0.8.6rc1",
      "auth": {
        "required": true,
        "source": "~/.omlx/settings.json auth.api_key",
        "available": true
      },
      "apis": { "anthropic_messages": true, "openai_responses": true },
      "sessions": {
        "claude": { "supported": true, "reason": null },
        "codex": { "supported": true, "reason": null }
      },
      "tiers": {
        "source": "omlx:claude_code",
        "opus": "Qwen4-35B-A3B-oQ8e-mtp",
        "sonnet": "Qwen4-35B-A3B-oQ4e-mtp",
        "haiku": "Qwen4-35B-A3B-oQ4e-mtp"
      },
      "default_model": "Qwen4-35B-A3B-oQ8e-mtp",
      "models": [
        {
          "id": "Qwen4-35B-A3B-oQ4e-mtp",
          "loaded": true,
          "context_window": 1048576,
          "max_output_tokens": 32768,
          "disk_bytes": 36976251365,
          "resident_bytes": 9009565032
        },
        {
          "id": "Qwen4-35B-A3B-oQ8e-mtp",
          "loaded": true,
          "context_window": 1048576,
          "max_output_tokens": 32768,
          "disk_bytes": 65156598793,
          "resident_bytes": 13658492144
        }
      ],
      "memory": {
        "ceiling_bytes": 32076696344,
        "ceiling_is_dynamic": true,
        "model_bytes": 23278387485,
        "kv_bytes_per_token": 23275
      },
      "load": {
        "active_requests": 0,
        "waiting_requests": 0,
        "max_concurrent_requests": 8
      },
      "speed": { "avg_prefill_tps": 1022.8, "avg_generation_tps": 16.7 },
      "notes": []
    },
    {
      "kind": "lmstudio",
      "title": "LM Studio (Bionic)",
      "present": true,
      "serving": false,
      "base": "http://127.0.0.1:8234",
      "version": null,
      "auth": { "required": false, "source": null, "available": true },
      "apis": { "anthropic_messages": null, "openai_responses": null },
      "sessions": {
        "claude": { "supported": false, "reason": "not serving" },
        "codex": { "supported": false, "reason": "not verified" }
      },
      "tiers": null,
      "default_model": null,
      "models": [],
      "memory": null,
      "load": null,
      "speed": null,
      "notes": []
    },
    {
      "kind": "strata",
      "title": "Strata",
      "present": true,
      "serving": false,
      "base": "http://127.0.0.1:18500",
      "version": null,
      "auth": {
        "required": true,
        "source": "~/.strata/data/native-instances/*.json api_key",
        "available": true
      },
      "apis": { "anthropic_messages": null, "openai_responses": null },
      "sessions": {
        "claude": { "supported": false, "reason": "not serving" },
        "codex": { "supported": false, "reason": "not verified" }
      },
      "tiers": null,
      "default_model": null,
      "models": [],
      "memory": null,
      "load": null,
      "speed": null,
      "notes": ["Strata is not serving. Start the app and load a model."]
    }
  ]
}
```

| Field | Source for `omlx` | For `strata`, `lmstudio`, `custom` |
| --- | --- | --- |
| `models[].resident_bytes` | `/v1/models/status` `actual_size` | null |
| `models[].disk_bytes` | `/v1/models/status` `estimated_size` | null |
| `memory.ceiling_bytes`, `model_bytes` | `/health` `engine_pool` | null |
| `memory.kv_cache_bytes` | null | `strata`: `Residency.capMib`; `lmstudio`, `custom`: null. The key exists for every backend |
| `load.*` | `/api/status`, `~/.omlx/settings.json` `scheduler` | null |
| `speed.*` | `/api/status` | `strata`: `Residency.prefillTps` |
| `apis.anthropic_messages` | `POST /v1/messages` with an empty JSON body: 400 or 422 means the route exists, 404 or 405 means it does not | same probe, only while serving |
| `apis.openai_responses` | `POST /v1/responses` with an empty JSON body, same reading | same probe, only while serving |

`selected` is the backend `claude-switch run` starts (added by card k45). `global` is the backend of
`claude` without options, read from the global files.

The empty-body probe loads no model and generates nothing. `custom` appears only when an
endpoint is declared.

Without `--json` the same content is printed as indented text for a person.

### 4.5.3 `local command`

```
claude-switch local command <kind> [--tool claude|codex] [--mode interactive|oneshot]
        [--tier opus|sonnet|haiku] [--model ID] [--opus ID] [--sonnet ID] [--haiku ID]
        [--format shell|json] [-- <arguments passed to the tool>]
```

Writes the profile file for that backend and tool, then prints how to start the session. It
starts nothing. Defaults: `--tool claude`, `--mode interactive`, `--format shell`.

`--format shell` prints exactly one line, quoted for `/bin/sh`:

<!-- generated:en.local-command-shell -->
```
'/opt/homebrew/bin/claude' --settings '/Users/you/Library/Application Support/ClaudeAPISwitch/profiles/claude/omlx.json'
```
<!-- /generated -->

`--format json`:

<!-- generated:en.local-command-json -->
```json
{
  "argv" : [
    "/opt/homebrew/bin/claude",
    "--settings",
    "/Users/you/Library/Application Support/ClaudeAPISwitch/profiles/claude/omlx.json",
    "-p"
  ],
  "command" : "local command",
  "env" : {

  },
  "files" : [
    {
      "holds_secret" : false,
      "mode" : "0600",
      "path" : "/Users/you/Library/Application Support/ClaudeAPISwitch/profiles/claude/omlx.json"
    }
  ],
  "kind" : "omlx",
  "mode" : "oneshot",
  "model" : "Qwen4-35B-A3B-oQ8e-mtp",
  "ok" : true,
  "policy" : {
    "compact_window" : 104000,
    "model_window" : 1048576,
    "reason" : "cold re-read 300s @ 358 tok/s, model window"
  },
  "prompt" : {
    "position" : "append",
    "stdin" : true
  },
  "schema_version" : 1,
  "secret" : {
    "by" : "apiKeyHelper",
    "helper" : [
      "/Applications/ClaudeAPISwitch.app/Contents/MacOS/claude-switch",
      "backend-key",
      "omlx",
      "--for",
      "http://127.0.0.1:8000"
    ],
    "in_output" : false,
    "resolved_at" : "run time"
  },
  "shell" : "'/opt/homebrew/bin/claude' --settings '/Users/you/Library/Application Support/ClaudeAPISwitch/profiles/claude/omlx.json' -p",
  "tiers" : {
    "haiku" : "Qwen4-35B-A3B-oQ4e-mtp",
    "opus" : "Qwen4-35B-A3B-oQ8e-mtp",
    "sonnet" : "Qwen4-35B-A3B-oQ4e-mtp",
    "source" : "omlx:claude_code"
  },
  "tool" : "claude",
  "warnings" : [
    {
      "level" : "info",
      "text" : "engine residency not measured: it needs the memory ceiling of oMLX's /health and a `KV override` line in oMLX's server.log"
    },
    {
      "level" : "info",
      "text" : "oMLX resident budget is one reading of GET /health: final_ceiling moves with the memory use of other apps"
    },
    {
      "level" : "info",
      "text" : "oMLX prefill speed is avg_prefill_tps, an average over every request since server start"
    },
    {
      "level" : "info",
      "text" : "oMLX KV budget is taken as final_ceiling - current_model_memory, an upper bound: oMLX throttles prefill at about 90% of final_ceiling, and its buffer pool and prefill buffers use the same memory"
    }
  ]
}
```
<!-- /generated -->

| Field | Meaning |
| --- | --- |
| `argv` | the program and its arguments, one array element each. The reader runs it without a shell |
| `env` | variables to add to the reader's own environment. Empty for `omlx`, because everything is in the profile file |
| `prompt.position` | `append`: for `--mode oneshot` the prompt is the next element after `argv`. `stdin: true`: the tool also reads the prompt from stdin |
| `shell` | the same command as one `/bin/sh` line |
| `files` | every file this call wrote |
| `secret` | where the key comes from when the command runs. `in_output` is always false (Q3) |

For `--tool codex` the `argv` is `["/opt/homebrew/bin/codex", "-p", "ccswitch-omlx"]`, or with
`--mode oneshot` `["/opt/homebrew/bin/codex", "exec", "-p", "ccswitch-omlx"]`, and `secret.by`
is `model_providers.ccswitch-omlx.auth`. `secret.helper` is then the profile's `auth.command`
followed by `auth.args`, whose `--for` URL is the profile's `base_url` (4.4.2).

Arguments after `--` are appended to `argv` unchanged.

Key handling (Q3): no form of the output holds a key. `secret` says where the key of the written
profile comes from:

| Backend | `secret.by` | `files[].holds_secret` |
| --- | --- | --- |
| `omlx`, and `strata`, `custom` or `lmstudio` with a key | `apiKeyHelper` (Codex: `model_providers.ccswitch-omlx.auth`), helper `claude-switch backend-key <kind> --for <base URL>`, resolved at run time | `false` |
| `strata`, `custom` or `lmstudio` without a key | `null`; the profile holds a placeholder token that is the kind's name, not a key | `false` |

Since card k46 the custom key and the LM Studio token are in the Keychain, and an LM Studio
profile with a stored token carries the `backend-key lmstudio --for <base URL>` helper like the other kinds.

### 4.5.4 `local run`

```
claude-switch local run <kind> [--tool claude|codex] [-p PROMPT | --stdin]
        [--tier ...] [--model ID] [--opus ID] [--sonnet ID] [--haiku ID] [--cwd DIR]
        [-- <arguments passed to the tool>]
```

Does what `local command` does and then replaces its own process with the tool (`execve`), so
stdin, stdout, stderr, signals and the exit code are the tool's. Without `-p` and `--stdin` the
session is interactive. With `-p PROMPT` it runs `claude -p PROMPT` or `codex exec PROMPT`; with
`--stdin` the tool reads the prompt from stdin.

It starts no server and no application. When the backend is not serving it exits 69, and a
`--cwd` it cannot enter exits 64. (`switch`
keeps its `--no-autostart` behaviour, and `claude-switch run` starts no server either; an agent calling `local run` gets no window opened
on the user's screen.)

claude-switch offers both forms (Q5): `local command` prints the command and `local run` starts it.

### 4.5.5 `local check`

```
claude-switch local check <kind> [--tool api|claude|codex] [--model ID] [--timeout S] [--json]
```

| `--tool` | What runs | Pass condition |
| --- | --- | --- |
| `api` (default) | `probeMessages`: `POST /v1/messages`, `max_tokens` 4, on the selected model | HTTP 200 |
| `claude` | the `oneshot` command of `local command`, prompt `Reply with the single word OK.`, with `--output-format json` | exit 0 and a non-empty result |
| `codex` | `codex exec -p ccswitch-<kind> --skip-git-repo-check --ephemeral`, same prompt, in a temporary directory | exit 0 and a non-empty last message |

`--timeout` defaults to 120 seconds; k12 measured 7.1 seconds for a first request that includes
loading a model. Card k22 saw a `--tool claude` check with a cold cache exceed 120 seconds and
exit 76. Unlike the existing `check`, which tries up to four models, `local check` tests
one model and reports that one.

<!-- generated:en.local-check -->
```json
{
  "command" : "local check",
  "elapsed_ms" : 2710,
  "error" : null,
  "http_status" : 200,
  "kind" : "omlx",
  "model" : "Qwen4-35B-A3B-oQ8e-mtp",
  "ok" : true,
  "output_excerpt" : null,
  "schema_version" : 1,
  "tool" : "api"
}
```
<!-- /generated -->

The generator replaces `elapsed_ms` with 2710; a real run prints its own value.

### 4.5.6 Rules for every `local` subcommand

- No prompt, no picker, no confirmation. A choice that cannot be made from the arguments is an
  error with exit 64, and the JSON error lists the candidates.
- With `--json` or `--format json`, stdout holds exactly one JSON document, on success and on
  failure. Anything for a person goes to stderr.
- JSON keys and enumerated values are English and do not follow the UI language. Keys are sorted.
  A value that is not known is `null`; it is never `""` or `0`.
- Units are in the key name: `_bytes`, `_tokens`, `_ms`, `_tps`. Times are ISO 8601 in UTC.
- `schema_version` is an integer. Adding a key does not change it. Removing a key, renaming one,
  or changing a type or a unit raises it.
- No key value appears in stdout, stderr, or `switch.jsonl`. `logEvent` already masks fields
  whose name contains `key` or `token`.
- No colour codes. Output does not depend on whether stdout is a terminal.
- Discovery of one backend takes at most 5 seconds; `--kind` skips the others.

Failure document:

<!-- generated:en.local-failure -->
```json
{
  "command" : "local command",
  "error" : {
    "candidates" : null,
    "code" : "not_serving",
    "exit" : 69,
    "message" : "strata: not serving at http://127.0.0.1:18500 (Strata is not serving. Start the app and load a model.)"
  },
  "ok" : false,
  "schema_version" : 1
}
```
<!-- /generated -->

| Exit | `error.code` | When |
| --- | --- | --- |
| 0 | - | success |
| 64 | `usage` | unknown subcommand, kind, flag or value; ambiguous choice; a `--cwd` that cannot be entered |
| 66 | `absent` | the backend is not installed or not declared |
| 69 | `not_serving` | the backend is present and does not answer |
| 72 | `tool_unavailable` | `claude` or `codex` is not installed, or that tool is not offered on that backend |
| 73 | `cannot_write` | the profile file could not be written |
| 76 | `round_trip_failed` | `local check` got a response that does not pass |
| 77 | `key_unavailable` | the backend requires a key and none could be read |
| other | - | `local run` only: the exit code of the tool |

The numbers are those of `sysexits.h` (`EX_USAGE`, `EX_NOINPUT`, `EX_UNAVAILABLE`, `EX_OSFILE`,
`EX_CANTCREAT`, `EX_PROTOCOL`, `EX_NOPERM`). They are above the small codes that `claude` and
`codex` return themselves, so a caller of `local run` can tell which program failed. The existing
commands keep 0, 1 and 2.

### 4.5.7 How an agent finds claude-switch

| Step | Detail |
| --- | --- |
| 1 | `claude-switch` on `PATH`. `install-cli` writes the wrapper `~/.local/bin/claude-switch`; it exists on this Mac |
| 2 | otherwise `/Applications/ClaudeAPISwitch.app/Contents/MacOS/claude-switch` |
| 3 | `claude-switch local status --json`; read `schema_version` first |

`claude-switch help` lists the group. README.md and README.ko.md get a section with the four
commands and the exit table, written so that it can be copied into an agent's instruction file
(`CLAUDE.md`, `AGENTS.md`).

A sequence an agent can follow:

```
claude-switch local status --serving --json
claude-switch local check omlx --json
claude-switch local run omlx --tool claude -p "Summarise README.md" -- --output-format json
```

## 4.6 Menu bar app

| Menu item | Behaviour |
| --- | --- |
| `oMLX` under "Local Engines" | `(serving)` or `(stopped)` text, as for Strata and LM Studio |
| Tier lines (Opus, Sonnet, Haiku) | shown, not editable: the values are oMLX's (Q1) |
| Note lines | one line per discovery note (4.3.1) |
| Switch | `switch omlx`: selects the backend for `claude-switch run` |
| Copy new-session command (Claude Code) | the line of `localCommandShell`, which is the `shell` line of `local command omlx --tool claude`; disabled while oMLX is not serving; on failure the clipboard is unchanged and the result line shows the reason |
| Copy new-session command (Codex) | the same with `--tool codex`; also disabled when `codex` is not on `PATH` |
| Menu bar icon | the state dot is teal for `omlx` |
| Context / compaction | the existing submenu, with `omlx` as one more kind |

## 4.7 Risks

| Risk | Handling |
| --- | --- |
| oMLX renames a JSON key or a log line between versions | every oMLX reading is optional: a missing value becomes `null` and a warning, and discovery still reports `serving` from `/health` |
| `~/.omlx/settings.json` is replaced while it is read | a read that does not parse is retried once; then exit 77 or a `null` field |
| the global `ANTHROPIC_AUTH_TOKEN` of another backend is sent to oMLX | 4.3.3: the profile writes it as `""` |
| a tier's model is unloaded when memory is short | oMLX loads the requested model per request (k12). The session keeps working and that request takes longer; `local status` shows `loaded` per model |
| the Mac Studio screen is the user's own | no `local` subcommand opens an application. The menu is exercised on the Mac mini or a test VM (card C7) |

## 4.8 Implementation cards

Record of 2026-12-14. `SettingsEditor.swift` and the global switch named here were removed by card
k45; the read-only part of that file is now `GlobalSettings.swift`.

No unit tests are written. Each card is confirmed by running the built binary, and each check is
broken once on purpose to see it fail. Builds go to a local folder through `CCSWITCH_BUILD_DIR`.
Runs use `CLAUDE_CONFIG_DIR`, `CLAUDE_SWITCH_APPSUPPORT_DIR`, `CLAUDE_SWITCH_OMLX_HOME` and
`CODEX_HOME` set to temporary directories wherever the card writes files.

| Card | Change | Files |
| --- | --- | --- |
| C1 | `omlx` kind, detection, models with windows; `status`, `list`, `models omlx`, `check omlx` | `Core.swift` (kind, `Paths`, strings), `Discovery.swift` (`discoverOMLX`), `HTTPKit.swift` (status reader), `Engine.swift` (`gatherStatus`, `backendFor`), `CLI.swift` (usage lines), `Policy.swift` (`isLocalKind`, `kindTitle`) |
| C2 | `backend-key <kind> --for <base URL>`; managed helper recognised for both subcommands | `CLI.swift`, `Core.swift`, `SettingsEditor.swift` (`isManagedApiKeyHelper`), `Engine.swift` (helper command) |
| C3 | tier form of `envSet`; `omlx` branch of `writeProfileFile` with the settings of 4.3.6; `Residency` from oMLX; `profile omlx`, `policy omlx` | `Engine.swift`, `Policy.swift`, `Discovery.swift` (oMLX residency), `CLI.swift` (tier flags) |
| C4 | global `switch omlx` and its detection in `gatherStatus` | `Engine.swift`, `SettingsEditor.swift`, `CLI.swift` |
| C5 | Codex profile writer | new `CodexProfile.swift`; `Core.swift` (`Paths.codexHome`) |
| C6 | `local status`, `local command`, `local run`, `local check`; exit codes; `profile` and `check` call the shared functions | new `LocalCLI.swift`; `CLI.swift` (dispatch), `Core.swift` (usage strings), `Engine.swift` (shared entry points) |
| C7 | menu items of 4.6 | `UIApp.swift`, `Core.swift` (strings) |
| C8 | `strata` and `custom` profiles and global switch use `backend-key` instead of a written token | `Engine.swift`, `CLI.swift`, `Discovery.swift` |
| C9 | README.md, README.ko.md, `docs/02_design.md` module table, TESTING.md | documents only |

Order. `Engine.swift` is changed by C1, C2, C3, C4, C6 and C8, and `CLI.swift` by C1, C2, C3,
C4, C6 and C8, so those run one after another: C1, C2, C3, C4, C6, C8. C5 touches only a new
file and `Core.swift` `Paths`; it can run beside C3 and C4 once C2 is merged, and must be merged
before C6. C7 follows C6. C9 is last.

| Card | Confirmed by running | Broken on purpose |
| --- | --- | --- |
| C1 | `claude-switch status` lists `omlx  serving` and two models with `1048576 ctx`; `models omlx` prints neither `claude-opus` nor `MarkItDown`; `check omlx` prints `OK (HTTP 200)` | `CLAUDE_SWITCH_OMLX_HOME` at a copy of `settings.json` with port 8001: `stopped`. With a wrong key: note `401` |
| C2 | `claude-switch backend-key omlx --for <oMLX base URL> \| wc -c` is greater than 1; exit 0. A `settings.json` holding a user `apiKeyHelper` keeps it in `Store` across `switch console` and back (k13 run repeated) | an `OMLX_HOME` without `auth.api_key`: no output, exit 1 |
| C3 | `profile omlx` writes the file of 4.3.6; `grep -c` of the key in it is 0. `claude --settings <file> -p` answers for `--model opus`, `sonnet`, `haiku`, and `~/.omlx/logs/server.log` shows the tier's model id for each. The LSP tool is absent from the session's tool list. `GET /health` before and after a long session is compared with the `capMib` assumption of 4.3.5 | `--haiku no-such-model`: refused before writing. A profile with the helper line removed: the session's first request is 401. In a settings folder with no login the failure appeared before any request, as `Login expired` |
| C4 | in a temporary `CLAUDE_CONFIG_DIR`: `switch omlx`, `status` shows `current: omlx`; `switch official`; `diff` against the original `settings.json` is empty | `switch omlx` with oMLX's port changed in the copy: refused, file unchanged |
| C5 | with a temporary `CODEX_HOME` holding a copy of `config.toml`: `codex exec -p ccswitch-omlx` completes a turn that runs one shell command; `config.toml` is byte-identical afterwards; `grep -c` of the key in the profile is 0 | `auth.args` pointing at an unknown kind: Codex reports the 401 or the failed command |
| C6 | each subcommand's JSON passes `python3 -m json.tool`; each row of the exit table is produced once; `local run omlx -p` returns the tool's output and exit code; all outputs together contain the key 0 times (`grep -c`) | a stopped backend: exit 69 and the failure document; `--tool codex` on `strata`: exit 72 |
| C7 | the built app's menu on the Mac mini or a test VM (vmq turn), read through cua-driver: the oMLX lines and both copy items | oMLX unreachable from that machine: the item shows `stopped` and the copy items are disabled |
| C8 | `profile strata` holds no key; a Strata session started from it answers. Card k23 ran it against a mock on 127.0.0.1 through `CLAUDE_SWITCH_STRATA_INSTANCES`, not against a serving Strata | the instance file renamed: `backend-key strata --for <base URL>` exits 1 |
| C9 | every command line in the README section is pasted and run once | - |

## 4.9 Decisions

Decided by the user on 2026-12-14 (card k15, answer to comment c3). Each row was the recommended
option; the options that were not chosen are listed with what they would have cost.

| # | Decision | Chosen | Not chosen |
| --- | --- | --- | --- |
| Q1 | Owner of the tier models | oMLX. `~/.omlx/settings.json` `claude_code.*` is read at each use. claude-switch stores no copy; `--opus`, `--sonnet`, `--haiku` apply to one call | storing tiers in `StoreConfig` (a second owner that can differ from oMLX's `claude-*` aliases); oMLX as default with a stored override (two sources to check on every call) |
| Q2 | Command names | a new group `local` with `status`, `command`, `run`, `check`. The output of the existing commands is unchanged | a group named `agent`; widening `status --json`, `profile` and `check` in place (it would change what present readers of `status --json` get) |
| Q3 | Key in the command output | never. Output, profile files and environment hold no key; it is read at run time by `backend-key`. Card C8 moves `strata` and `custom` to the same form. Card k30 gives the key only for the base URL the helper was written with (4.3.3) | a `--with-secret` flag (keys in agent transcripts and logs); `omlx` only (two ways of handling secrets) |
| Q4 | Backends offered for Codex | `omlx` only. Each other backend is offered after a card that runs a real Codex turn against it | offering any backend whose `POST /v1/responses` route exists; offering all |
| Q5 | Does claude-switch start sessions | yes. `local command` prints the command, `local run` starts the tool with `execve`. Neither starts a server or an application | `local command` only; `local run` for single-shot mode only |
