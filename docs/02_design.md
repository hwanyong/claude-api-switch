# 2. Design

Premise: the measurements in [01_findings.md](01_findings.md). Both local backends answer
`POST /v1/messages`, and the switching point is the `env` block of a Claude Code settings file. Since
card k45 (2026-12-16) that file is a session profile passed with `--settings`, and claude-switch
writes neither `~/.claude/settings.json` nor `~/.claude.json`. The reasons and measurements are in
[05_session_profile_switch.md](05_session_profile_switch.md).

This document records the design as planned on 2026-11-15, and marks where the shipped code
went a different way. Where the two disagree, the code is right and the note says so.

## 2.1 Goals

| Goal | Realised as |
| --- | --- |
| A menu bar resident app whose icon shows the selected backend | `NSStatusItem` with the `switch.2` symbol and a coloured state dot |
| One click between official, LM Studio, Strata | plus a fourth target added later: a user-declared endpoint |
| No hand-typed ports, keys or model ids for the known backends | `Discovery.swift` probes live: `GET /v1/models` decides serving |
| Always reversible | a selection changes only the app's own `config.json` and `profiles/`, so there is nothing to restore |

Non-goals, still true: no proxy, no token accounting across providers, no Windows, no
multi-user deployment, no Homebrew formula.

## 2.2 The unit of switching: a profile

A profile is the settings file written for one backend, `<AppSupport>/profiles/claude/<kind>.json`
(2.5). `official` has none: `claude-switch run` then starts `claude` without options.

| Profile | `env` |
| --- | --- |
| LM Studio | `ANTHROPIC_BASE_URL=http://127.0.0.1:<measured port>`, five model keys, `CLAUDE_CODE_ATTRIBUTION_HEADER=0`; a stored token through `apiKeyHelper`, else `ANTHROPIC_AUTH_TOKEN=lmstudio` |
| Strata | same shape, with the address and model id from `native-instances/*.json`; the key through `apiKeyHelper` |
| custom | the address and model id you declared with `custom set` or the menu; the key through `apiKeyHelper` |
| oMLX | [04_omlx_codex_local_cli.md](04_omlx_codex_local_cli.md) 4.3.6 |
| console | five model keys; the key through `apiKeyHelper` (`keychain-key`) |
| hybrid | no address and no key: the main session stays on the OAuth login, and `hybrid.mcp.json` (2.5.1) adds the Console MCP server |

Plus the two context keys when a policy was derived: `CLAUDE_CODE_MAX_CONTEXT_TOKENS`, and
`CLAUDE_CODE_AUTO_COMPACT_WINDOW` only under `--hard`.

The merge rule is Claude Code's, not the app's: it merges the profile's `env` over the user's
`settings.json` key by key. A managed key the profile leaves out would therefore keep the user's
value, and a token of one backend would be sent to another backend's address. `sessionProfileEnv`
writes every key of `MANAGED_KEYS` the backend does not use as `""`. Measured in 05 section 5.3.1.

## 2.3 Architecture as shipped

Fifteen Swift files, no third-party dependency, one SPM executable target.

| Module | File | Responsibility |
| --- | --- | --- |
| entry point | `main.swift` | no arguments: run the AppKit app; any argument: run the CLI and exit with its code |
| status item and menu | `UIApp.swift` | `NSStatusItem`, menu rebuild, the custom endpoint dialog, toggles, the oMLX items and their copy actions, autostart through `SMAppService` |
| CLI | `CLI.swift` | nineteen subcommands and `help`, `--json` output for the machine-readable ones, `backend-key` |
| `local` command group | `LocalCLI.swift` | `local status`, `command`, `run`, `check`, and the top-level `run`: argument parsing, JSON schema 1, exit codes, shell quoting |
| engine | `Engine.swift` | `gatherStatus`, `globalSelection`, `selectedBackend`, `backendKind`, `selectBackend`, `policyFor`, `sessionCredential`, `writeSessionProfile`, `writeProfileFile`, `roundTrip`, `checkBackend` |
| Codex profile | `CodexProfile.swift` | writes `$CODEX_HOME/ccswitch-omlx.config.toml`, which holds no key |
| discovery | `Discovery.swift` | Strata instance JSON, LM Studio port probing and `lms` control, declared endpoint probing, oMLX `settings.json` and tier models |
| HTTP | `HTTPKit.swift` | `GET /v1/models` with three auth styles, oMLX `/v1/models/status` and `/api/status`, `POST /v1/messages` probe, route probe, `meta.n_ctx` parsing |
| global settings | `GlobalSettings.swift` | reads `settings.json` and `.claude.json`; recognises claude-switch's own helper and MCP entry; names what an earlier version left (`GlobalLeftovers`). Writes nothing |
| policy | `Policy.swift` | engine log parsing into `Residency`, `derivePolicy`, warning set, what to publish |
| watch | `Watch.swift` | status line, live session records, transcript tail scan |
| Console MCP server | `MCPServer.swift` | the `stdio` MCP server of hybrid mode |
| Claude Code sessions | `SessionAsk.swift` | `sessions`, `ask` (`cc-ask`), `install-cli`, finding the `claude` binary |
| persistence | `Store.swift` | app config: the selected backend, selected model per backend, policy overrides, the declared endpoint, language |
| shared | `Core.swift` | managed key list, paths, atomic `jsonWrite`, process helpers, masking, the string table |

Drift from the 2026-11-15 plan, which proposed `SwiftUI MenuBarExtra`: the shipped app uses
AppKit `NSStatusItem` with an `NSMenu` built in code. The menu needs disabled informational
rows, attributed titles for state suffixes, and per-item represented objects; that is cheaper
in `NSMenu` than in `MenuBarExtra`. `main.swift` sets `setActivationPolicy(.accessory)`.

## 2.4 Writing settings.json (removed)

Card k45 removed the write path to both global files; see
[05_session_profile_switch.md](05_session_profile_switch.md).

## 2.5 Session-scoped launching

`claude --settings <file>` was confirmed in `claude --help` on 2026-11-15.

- The app writes `<AppSupport>/profiles/claude/<kind>.json`, a complete settings file for that
  session (`<AppSupport>` is the folder that holds `config.json`, see 2.5.1).
- A switch (`selectBackend`) checks that the backend answers, writes its profile and stores
  `selected` in `config.json`. A refused switch leaves the selection as it was.
- `claude-switch run [<kind>] [-- claude args]` writes the profile again and replaces itself with
  `claude --settings <profile>`. For `hybrid` it puts `--mcp-config <file>` before `--settings`,
  because `--mcp-config` takes every following word up to the next option as a file name. A backend
  that does not answer is an error; `official` is never started in its place.
- The menu copies the command (`Copy new-session command`), and `profile <kind>` prints it.
- `status` reports `selected` (what `run` starts) and `current` (what `claude` without options
  uses, read from the global files) separately.
- The profile is written `0600`. It holds no key: every stored key is read by an `apiKeyHelper`
  command (card k46).
- Claude Code merges the `env` of `--settings` over the global one key by key (2.2), and uses only
  the last `--settings` of a command line, so `run` refuses a second one.

### 2.5.1 Where claude-switch writes profile and connection files

Rule (card k31, user decision 2026-12-15): every session profile and connection file whose
location claude-switch chooses goes under `<AppSupport>/profiles/<tool>/`.

- `<AppSupport>` is the folder of `config.json`: `~/Library/Application Support/ClaudeAPISwitch`,
  or `CLAUDE_SWITCH_APPSUPPORT_DIR` when set.
- `<tool>` is the `SessionTool` raw value (`claude`, `codex`). The code builds the path in one
  place, `Paths.profileDir(_:)` in `Core.swift`.
- The exception is a file whose location another tool fixes. Those stay where that tool reads them:
  the Codex profile `$CODEX_HOME/ccswitch-<kind>.config.toml`, because codex-cli 0.177.4 takes `-p` as
  a plain name only and refuses a path (`invalid --profile value ...; pass a plain name such as
  work`, exit code 2).
- `~/.claude/profiles/` belongs to the user. claude-switch neither reads, writes, migrates nor
  deletes files there.
- A new tool (for example agy) follows the same rule: its profiles go to
  `<AppSupport>/profiles/<its SessionTool value>/` unless that tool fixes the location itself.

| File | Path | Written by |
| --- | --- | --- |
| Claude Code session profile | `<AppSupport>/profiles/claude/<kind>.json` | `writeProfileFile` (`switch`, `run`, `profile <kind>`, `local command`, `local run`, menu copy items) |
| `hybrid` MCP config | `<AppSupport>/profiles/claude/hybrid.mcp.json` | `writeProfileFile` |
| `ask` console profile | `<AppSupport>/profiles/claude/console-ask.json` | `ensureFastConsoleProfile` |
| Codex profile | `$CODEX_HOME/ccswitch-<kind>.config.toml` | `writeCodexProfile` |

The default `<AppSupport>` holds a space (`Application Support`). The printed
`claude --settings "<path>"` quotes the path, and `local command` quotes every argv word with
`shellQuote`, so both lines run as printed.

## 2.6 The context policy (added after the switcher worked)

Inputs, all measured, none configured: `Residency` from the engine log, `meta.n_ctx` from the
endpoint, `autoCompactWindow` and `autoCompactEnabled` from the user's `settings.json`, and the
user's overrides in `Store.BackendPolicy`.

`derivePolicy` publishes `min(coldPrefillSeconds × tok/s, resident budget ÷ sessions,
n_ctx − 8000)`, rounded down to a 4000 grid, floored at 32000, never above `n_ctx`, never
replacing a tighter user window. It publishes nothing when `autoCompactEnabled` is false or when
`--window auto` was asked for, and it says which in `windowReason`.

The surface: `policy` in the CLI, the Context submenu, the `autoCompactWindow` in a session
profile, the two env keys next to it, and `statusline` for the in-session warning.
The full derivation and the honest-refusal table are in the README; the numbers behind them are
in [01_findings.md](01_findings.md) section 6.

## 2.7 Stages, and what happened

| Stage | Deliverable | Result |
| --- | --- | --- |
| P0 | CLI engine only | done first, verified against a real local server before any UI existed (see `TESTING.md` section A) |
| P1 | menu bar: icon, switching, status, health check | done |
| P2 | model choice, server start/stop, backup restore, log, Korean and English strings, login item | done; the hardcoded strings were moved into `STRINGS` on 2026-11-18 |
| P3 | ad-hoc signing, install script, resilience | done, plus CI builds (2026-11-18) |
| P4, unplanned | user-declared endpoint, the context policy work | added 2026-11-18 as part of preparing this repository for publication |

## 2.8 Decisions

| Date | Decision |
| --- | --- |
| 2026-11-15 | Swift, SPM, macOS 13+. Global `settings.json` and session profiles both. Server auto-start and manual toggle both. Model chosen from the detected `/v1/models` list |
| 2026-11-18 | Publish under MIT. Add the custom endpoint rather than publish a switcher that only knows two private products. Ship the `.app` through GitHub Actions instead of committing a binary. Keep the bundle identifier `com.uhd.claudeapiswitch` |
| 2026-12-16 | Write no global file of Claude Code. Select a backend in `config.json` and start it with `claude-switch run`; name what earlier versions left and let the user remove it; document IDE and Desktop setup in the README instead of adding code for them. Replaces the global switch of 2026-11-15 |

## 2.9 Risks and their handling

| Risk | Handling |
| --- | --- |
| The app damages `settings.json` or `.claude.json` | it has no function that writes either; `tests/probe_global_files_untouched.sh` compares both files |
| Items an earlier version left still decide where plain `claude` sends requests | `status`, the menu and `switch official` say so (05 section 5.6) |
| A stored port differs from the listening port | probe live, treat the stored value as a hint |
| A leftover `ANTHROPIC_API_KEY` is sent to a local backend | the profile writes it as `""` |
| `claude` started without the profile does not follow the selection | stated in the menu header and in the first switch result; README table "Programs that start `claude`" |
| A local engine's log format is private | parse only what is there, warn when a number is missing, never estimate a number |
| The app is itself running while pointed at a local engine | the app makes no Claude API calls of its own, so switching cannot break the app |
| Detection formats change with an app update | documented in "Known limitations"; a format change produces an explicit "not detected", not a wrong endpoint |
