# Security policy

## Reporting a vulnerability

Use GitHub's **Report a vulnerability** form on the repository's Security tab
(private vulnerability reporting). A fix and a disclosure note follow the report.

Do not open a public issue for a vulnerability.

## What the binary touches

| Resource | Access | Where |
| --- | --- | --- |
| `~/.claude/settings.json` | read: the backend of plain `claude`, `autoCompactWindow`, `statusLine`, and the items an earlier version left. Never written. The menu item "Open settings.json" opens it in your text editor | `GlobalSettings.swift`, `Engine.swift`, `UIApp.swift` |
| `~/.claude.json` | read: whether `mcpServers["console-credit"]` is there. Never written | `GlobalSettings.swift` |
| `~/Library/Application Support/ClaudeAPISwitch/profiles/claude/<kind>.json`, `hybrid.mcp.json`, `console-ask.json` | create with mode `0600`; `~/.claude/profiles/` is not read or written | `Engine.swift`, `SessionAsk.swift` |
| `$CODEX_HOME/ccswitch-omlx.config.toml` (default `~/.codex`) | create with mode `0600`; Codex's `config.toml` is not written | `CodexProfile.swift` |
| `~/.omlx/settings.json`, `~/.omlx/logs/server.log` | read: host, port, `auth.api_key`, tier models, and the KV size per token from the log | `Discovery.swift` |
| `~/Library/Application Support/ClaudeAPISwitch/` | own config, log, session profiles, and the `backups/` an earlier version left; its folders are `0700` and its files `0600` | `Core.swift` (`Paths`, `restrictAppSupport`) |
| macOS keychain | read-only lookup of `Claude Safe Storage` (official login state); read/write/delete of `ClaudeAPISwitch.console` (Console API key), `ClaudeAPISwitch.custom` (custom endpoint key) and `ClaudeAPISwitch.lmstudio` (LM Studio token) when you set or remove one, or when an earlier `config.json` is moved | `Core.swift`, `Store.swift`, `Engine.swift`, `CLI.swift` |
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
| The session profiles and the Codex profile hold no key. For oMLX, and for Strata, a custom endpoint or LM Studio with a key, Claude Code runs `"apiKeyHelper": "\"…/claude-switch\" backend-key <kind> --for '<base URL>'"` (Codex runs the same command through `auth.command`, with its `base_url`), and the command reads the key when it is asked: oMLX from `~/.omlx/settings.json` `auth.api_key`, Strata from the instance file whose `host:port` is the `--for` URL, custom from the Keychain item `ClaudeAPISwitch.custom` while `custom set`'s base URL is the `--for` URL, LM Studio from the Keychain item `ClaudeAPISwitch.lmstudio` while the `--for` URL is `http://127.0.0.1:<port>` of a port LM Studio's discovery tries (the `lms server status` port, the server config port, 1234). It prints the key only while that backend is still configured with the `--for` URL, so a key changed together with the address is not sent to the address the profile was written for; otherwise it prints nothing, exits 1 and names the command that writes the helper again. A helper without `--for`, written by a claude-switch before card k30, prints no key | `sessionCredential`, `backendKey` in `Engine.swift`, `CodexProfile.swift` |
| For `console` the key stays in macOS Keychain (`ClaudeAPISwitch.console`) and the session profile `console.json` carries `"apiKeyHelper": "\"…/claude-switch\" keychain-key"` | `Core.swift`, `Engine.swift` |
| A Strata, custom or LM Studio backend without a key gets a placeholder `ANTHROPIC_AUTH_TOKEN`, the kind's name | `sessionCredential` |
| The custom endpoint key and the LM Studio token are stored in the login Keychain, not in `config.json`: `custom set --token` and `lmstudio token set [--token K | --stdin]` write them, `custom clear` and `lmstudio token clear` remove them, and `lmstudio token show` prints only whether a token is stored. The menu items Set LM Studio token… and Remove LM Studio token call the same Keychain functions; the menu shows only whether a token is stored. A `config.json` written by an earlier version that holds `custom.token` or `lmstudioToken` is moved at the next start: both are written to the Keychain first, and `config.json` is rewritten without them only when every write succeeded; otherwise it is left as it was and the error goes to stderr or the menu. No key is written to the log or the menu text: `logEvent` masks any field whose key contains `token` or `key`; the menu and `status` print `maskSecret` output (`first4…last4`, `****` for 8 characters or fewer) | `Store.migrateTokens`, `KeychainItem` in `Core.swift` |
| Every config, profile and key file claude-switch writes goes through one temp file and rename. `mkstemp` creates the temp file `0600` and the final mode is set before the first byte, so a key is never briefly world readable | `atomicWrite` in `Core.swift` |
| `backups/` can hold keys in plaintext: the versions that wrote the global files copied the whole `settings.json` and `.claude.json` there at each switch. This version adds no copy and deletes none; remove them with `rm -r "$HOME/Library/Application Support/ClaudeAPISwitch/backups"`. Whenever claude-switch writes into its folder, it sets the folders there to `0700` and the files to `0600`, including what an earlier build left at `0644` | `ensureDir`, `restrictAppSupport` in `Core.swift` |
| A session profile writes every managed key it does not set as `""`, so a key or token in the global settings, `ANTHROPIC_API_KEY` included, is not sent to the profile's address | `sessionProfileEnv` in `Engine.swift` |
| `status` and the menu list what an earlier version left in the global files by name, without values. The `current:` line of `status` shows the model and the address found there, never a key | `GlobalLeftovers` in `GlobalSettings.swift` |

## `console_analyze` input

In `hybrid` mode the MCP server sends the `prompt` (and the optional `system`) text it receives to
the Console API. It opens no file: the `files` argument was removed. A `tools/call` that passes an
argument the tool does not declare in its `inputSchema.properties` (`files`, or a misspelled
`prompt`) returns JSON-RPC error `-32602` before the Console key is read or any request is made
(`undeclaredArguments` and `mcpServerMain` in `MCPServer.swift`). Every tool schema also carries
`"additionalProperties": false`.

| Question | Answer |
| --- | --- |
| Which files can reach the Console API | Those Claude read with its Read tool and put into `prompt`. Claude Code's `permissions.deny` entries of the form `Read(<pattern>)` apply to that Read, so they decide the set |
| Secret folders and file names checked by the app | None. The app keeps no such list for this tool |

Limits of this rule:

- A secret that Claude Code is allowed to read can be put into `prompt` and is sent as given.
- `permissions.deny` `Read(...)` rules apply to Claude's Read, Grep and Glob tools and not to a
  `cat` run through the Bash tool, so the text of a file read that way can still be put into
  `prompt`.
- The file text passes through the main session's context before it is sent.

## Trust model

The app runs as your user, with your user's permissions, and it writes its own folder, its
Keychain items, the Codex profile and, with `install-cli`, two scripts in `~/.local/bin`. It does
not escalate, install kernel extensions, or run a daemon: the login item is the same `.app`
bundle, registered through `SMAppService`.

Releases are **ad-hoc signed** (`codesign -s -`). There is no Developer ID
signature and no notarization, so Gatekeeper blocks a downloaded bundle until you
clear the quarantine flag. `install.sh` does that, and it is why building from
source (`swift build -c release`) is the recommended path if you would rather not
trust a downloaded binary.

## Things this app will not do

- It will not write `~/.claude/settings.json` or `~/.claude.json`. It has no function that does, and
  `tests/probe_global_files_untouched.sh` compares both files before and after the switching
  commands. A change to either file by claude-switch is a bug: report it. What an earlier version
  left there is shown by `status`, and removing it is left to you.
- It will not run a status line that can kill your session: `statuslineMain`
  always returns 0 (`Watch.swift`).
