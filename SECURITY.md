# Security policy

## Reporting a vulnerability

Use GitHub's **Report a vulnerability** form on the repository's Security tab
(private vulnerability reporting). A fix and a disclosure note follow the report.

Do not open a public issue for a vulnerability.

## What the binary touches

| Resource | Access | Where |
| --- | --- | --- |
| `~/.claude/settings.json` | read, and writes only inside the `env` block and the managed `apiKeyHelper` | `SettingsEditor.swift` |
| `~/.claude.json` | read, and adds/removes only its own `mcpServers["console-credit"]` entry (`mcp-server`) when switching to/from `hybrid` | `SettingsEditor.swift` |
| `~/.claude/.ccswitch.lock` | create, `flock` exclusive lock | `SettingsEditor.swift` |
| `~/Library/Application Support/ClaudeAPISwitch/profiles/claude/<kind>.json`, `hybrid.mcp.json`, `console-ask.json` | create with mode `0600`; `~/.claude/profiles/` is not read or written | `Engine.swift`, `SessionAsk.swift` |
| `$CODEX_HOME/ccswitch-omlx.config.toml` (default `~/.codex`) | create with mode `0600`; Codex's `config.toml` is not written | `CodexProfile.swift` |
| `~/.omlx/settings.json`, `~/.omlx/logs/server.log` | read: host, port, `auth.api_key`, tier models, and the KV size per token from the log | `Discovery.swift` |
| `~/Library/Application Support/ClaudeAPISwitch/` | own config, log, session profiles, and up to 20 backups | `Core.swift` (`Paths`) |
| macOS keychain | read-only lookup of `Claude Safe Storage` (official login state); read/write/delete of `ClaudeAPISwitch.console` when you set or remove a Console API key | `Core.swift`, `Engine.swift`, `CLI.swift` |
| `~/.strata/data/native-instances/*.json` | read: host, port, api key, model id, engine log path | `Discovery.swift` |
| `~/.lmstudio/.internal/http-server-config.json`, `lms` | read config, run `lms server start/stop/status` | `Discovery.swift` |
| `~/.claude/projects/*/*.jsonl` | read the tail for the newest `usage` block | `Watch.swift` |
| The engine log named in the Strata instance JSON | read the tail for residency lines | `Policy.swift` |

No network server is opened. Outbound requests go only to the endpoints this app
detects or you declared, and to the Console API for the `console` and `hybrid` modes. Detection
sends `GET /health`, `GET /v1/models`, and for oMLX `GET /v1/models/status` and
`GET /api/status`. `check` and `local check` send one `POST /v1/messages`; `local status` sends an
empty body to `POST /v1/messages` and `POST /v1/responses` to see whether the routes exist.

## Secret handling

| Rule | Implementation |
| --- | --- |
| `settings.json`, the session profiles and the Codex profile hold no oMLX key and no key of a Strata or custom endpoint. Claude Code runs `"apiKeyHelper": "\"…/claude-switch\" backend-key <kind> --for '<base URL>'"` (Codex runs the same command through `auth.command`, with its `base_url`), and the command reads the key when it is asked: oMLX from `~/.omlx/settings.json` `auth.api_key`, Strata from the instance file whose `host:port` is the `--for` URL, custom from the app config. It prints the key only while that backend is still configured with the `--for` URL, so a key changed together with the address is not sent to the address the profile was written for; otherwise it prints nothing, exits 1 and names the command that writes the helper again. A helper without `--for`, written by a claude-switch before card k30, prints no key | `sessionCredential`, `backendKey` in `Engine.swift`, `CodexProfile.swift` |
| For `console` the key stays in macOS Keychain (`ClaudeAPISwitch.console`) and `settings.json` / `console.json` carries `"apiKeyHelper": "\"…/claude-switch\" keychain-key"` | `Core.swift`, `Engine.swift` |
| A Strata or custom endpoint without a key gets a placeholder `ANTHROPIC_AUTH_TOKEN`, the kind's name | `sessionCredential` |
| An LM Studio token you stored is written into the `env` block of `settings.json` and into the session profile | `sessionCredential` |
| The custom endpoint key and the LM Studio token you enter are stored in plaintext in the app's own `config.json`. No key is written to the log or the menu text: `logEvent` masks any field whose key contains `token` or `key`; the menu and `status` print `maskSecret` output (`first4…last4`, `****` for 8 characters or fewer) | `Store.swift`, `Core.swift` |
| A session profile can carry a token, so the mode is set on the temp file before the rename: `0600` from the first byte, never briefly world readable | `jsonWrite(_::_:fileMode:)` in `Core.swift` |
| `ANTHROPIC_API_KEY` is removed on every switch to a local endpoint, and a session profile writes every managed key it does not set as `""`, so a leftover key or token in the global settings is not used | `switchTo`, `writeProfileFile` in `Engine.swift` |

## Trust model

The app runs as your user, with your user's permissions, and it edits a file your
user owns. It does not escalate, install kernel extensions, or run a daemon: the
login item is the same `.app` bundle, registered through `SMAppService`.

Releases are **ad-hoc signed** (`codesign -s -`). There is no Developer ID
signature and no notarization, so Gatekeeper blocks a downloaded bundle until you
clear the quarantine flag. `install.sh` does that, and it is why building from
source (`swift build -c release`) is the recommended path if you would rather not
trust a downloaded binary.

## Things this app will not do

- It will not modify a `settings.json` that fails to parse. It refuses and leaves
  the file untouched (verified: exit code 1, unchanged file checksum).
- It will not touch any key outside `env` (except `"apiKeyHelper"`: it writes its own `keychain-key` or `backend-key` command there, keeps your own helper aside while it does so, and puts it back afterwards). A write that changes top-level keys
  such as `hooks`, `model` or `permissions` is a bug: report it.
- It will not run a status line that can kill your session: `statuslineMain`
  always returns 0 (`Watch.swift`).
