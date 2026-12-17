# Test record

Nothing here is a unit test file. Each entry is a command that was run, or a menu that was
clicked, with the output it produced. The approach is bottom-up: the CLI engine was executed
against a real server before any menu existed, and each later layer was checked only for its own
output, on top of the layer already checked.

Two environments were used:

| Environment | What it proved |
| --- | --- |
| Mac Studio, the author's working machine | the real `~/.claude/settings.json`, real LM Studio and Strata servers, real `claude` sessions. The real file was only ever touched through backup, switch, verify, restore |
| A clean macOS VM | detection, autostart and refusal paths against fixtures: a fake `lms` script, echo servers, a hand-written `~/.strata/data/native-instances/vm.json`. English UI strings, because the VM locale was English |

`CLAUDE_CONFIG_DIR` is honoured the way Claude Code honours it, so a run can be aimed at a
fixture directory instead of `~/.claude`.

## A. Mac Studio, CLI (stage P0)

| # | What was run | Result |
| --- | --- | --- |
| 1 | endpoint proof: isolated dir `/tmp/ccswitch-e2e` plus `tests/echo_server.py` on port 19311, then `claude -p` | the request went to the echo server's `POST /v1/messages` with `Bearer lmstudio`, and the answer was `ECHO_OK echo-model`. The `env` block really is what routes a session |
| 2 | `status` on the real machine | current official, LM Studio serving on 1234 with 12 models, Strata serving on 18500 with `qwen3.8-flash-next-iq3_s` (alias `iq3_s`, `n_ctx` 131072 at that date) |
| 3 | merge-only check on a copy of the real `settings.json` | no diff outside `env`; `hooks`, `model`, `permissions` preserved. Back to official removed only the managed keys, leaving one user key |
| 4 | real round trip: `switch strata --model iq3_s`, then `claude -p`; then `switch official` | local model answered `REAL_SWITCH_STRATA_OK`; after the return the file was structurally identical to the original (non-`env` diff empty). Final state: official |
| 5 | defences | malformed JSON refused with the file unchanged and exit code 1; backups created and `restore latest` worked; log lines masked |
| 6 | an incident, recorded honestly | during testing the Strata serving process was restarted, so existing sessions pointing at 18500 got `ECONNREFUSED`. Not caused by this app. The switch window was 23:24 to 23:25 and every step is in the log |

`check lmstudio` initially hung on an audio model. The fix was to probe up to four models, the
selected one first; then it returned OK. That is a case of a check being wrong, not the backend.

## B. Clean VM, CLI against fixtures

Fixtures: `~/.strata/data/native-instances/vm.json` (port 18500) with an echo server, a fake
`lms` supporting `status`, `start` and `stop`, and an echo server on 1234. No real LM Studio or
Strata installed, so detection, autostart and shutdown all had to come from the fixture.

| Check | Result |
| --- | --- |
| `status` | official reported no keychain credential, lmstudio stopped, strata serving |
| `switch lmstudio` with no `settings.json` at all | file created, fake `lms server start` invoked, switch succeeded |
| `switch strata` | exactly the intended env keys written. `switch official` removed them |
| `backups` then `restore latest` | a `pre-restore` backup was taken first, then restored |
| malformed JSON | refused, file unchanged |
| `check strata` | HTTP 200 |
| `profile strata` | file written, command printed |
| log | a `grep` for the plaintext fixture secret returned 0 matches; tokens appear as `vmse…0000` or `****` |
| menu and CLI language | English on the English-locale VM, Korean on the Korean machine |

## C. VM, GUI by menu clicks

Evidence: the raw log `tests/vm_switch.jsonl`. The images published in `docs/assets/`
come from the 2026-11-18 Mac Studio capture described in H, not from this VM.

| Surface | Result |
| --- | --- |
| Status item | `switch.2` symbol plus state dot rendered; the loading symbol appeared during a refresh |
| Menu | every item rendered; English on this VM |
| Switch by click | `env` written, LM Studio server autostarted (curl 200 afterwards), header, check mark and result line updated |
| Server submenu | stop took 1234 down, start brought it back to 200 |
| Model submenu | both backends' detected model lists rendered |
| Restore submenu | listed the newest backups; choosing one restored the file and logged it |
| Copy new-session command | the log shows the clipboard write with the `claude --settings` command |
| Start at login | macOS 27 registration consent sheet appeared, log shows `enabled: true`, then off |
| Quit | process exited |

## D. Acceptance criteria from the design

| Criterion | Result |
| --- | --- |
| Strata round trip with a real local answer | pass (A4) |
| `settings.json` merge only | pass (A3) |
| Backups created and restorable | pass (A5, B, C) |
| Malformed JSON refused | pass (A5, B) |
| Running sessions unaffected | pass, by the nature of `env` plus the observation in A6 |

## E. Follow-ups recorded at the time, and their state

| Item | State |
| --- | --- |
| Hardcoded Korean strings such as "복원 완료:" | fixed 2026-11-18: they moved into the `STRINGS` table in `Core.swift` |
| macOS 27 `SMAppService` consent sheet | kept as is; the CLI reports `supported only from a .app bundle` when run outside a bundle |
| Menu coordinate automation for screenshots | still coordinate-based. It drives the app, it is not part of it. The status item is re-located before every click, because neighbouring menu bar text changes width and moves it by tens of pixels |
| Menu row for a declared endpoint labelled `Strata` | fixed 2026-11-18 while preparing `docs/assets/menu.png`: `rebuildMenu()` in `UIApp.swift` picked the `menu.strata` string for `BackendKind.custom`. A screenshot showed it; no CLI output ever did |
| Submenu screenshots | not published. `NSMenu` windows are invisible to `cua-driver`, so a row is clicked at measured coordinates; on one run the status item had drifted and the locator matched a neighbouring third-party item, opening that app's menu instead |
| `Set custom endpoint…` dialog: the address caption rendered partly hidden | fixed 2026-11-18: `doSetEndpoint` now sets `NSAlert.informativeText` to `T("dialog.base")` instead of putting that caption at the top of the accessory stack, and `endpointFields` sizes the stack from its own `fittingSize`. Captures before and after: before, the lower part of the caption was gone; after, all three captions render |
| `Set custom endpoint…` dialog: the value of the focused field renders clipped in `screencapture` images | open. It shows only in captures and only on the field that holds keyboard focus. Four layout changes (stack height 132 to `fittingSize`, a 16 point spacer row, 16 point `edgeInsets`, field height 22 to 28) left it unchanged, so it is not an overlap of the stack or of the alert's rows. No published image shows that dialog |
| `BackendKind.custom` detected but not switchable | fixed 2026-11-18, see F |
| LM Studio sessions given a Strata-derived KV budget | fixed 2026-11-18: `isLocalKind` takes the endpoint base, so a backend gets a budget only from measurements it produced |

## F. 2026-11-18, the declared endpoint and the guards re-run

Isolated dir `/tmp/ccswitch-verify` and `/tmp/ccdocs`, `tests/echo_server.py` on a test port,
then the built binary. The real `~/.claude/settings.json` was not touched; the app's own
`config.json` and `watch.json` were copied aside and restored afterwards.

| Check | Output |
| --- | --- |
| `custom set --base http://127.0.0.1:<port>/v1` | trailing `/v1` stripped, `declared: 127.0.0.1 http://127.0.0.1:<port>`, `serving: 1 models`, `echo-model n_ctx=65536` |
| `custom show` | `token: demo…7890` |
| `list` | `official lmstudio strata custom` |
| `status` | `custom serving`, model `echo-model (65536 ctx)` |
| `policy custom` | `window 56k / model 66k · ×2 [model window]`, publish line `settings autoCompactWindow=56000 + env CLAUDE_CODE_MAX_CONTEXT_TOKENS=65536`, warning `engine residency not measured` |
| `profile custom` | file written, `ls -l` shows `-rw-------` |
| `check custom` | `127.0.0.1: OK (HTTP 200) model=echo-model` |
| `statusline` fed a session JSON | `echo-model 52k/66k (79%)`, exit code 0 |
| switch against a closed port | exit code 1, message `Custom endpoint does not answer GET /v1/models.` |
| switch against truncated JSON | `settings.json is not valid JSON: refusing to modify`, exit code 1, md5 of the file identical before and after (`93e6968bdb19c6fb453d971ef4f34621`) |
| switch against a fixture user file | `top-level keys: ['env', 'hooks', 'model', 'permissions']`, and the fixture's own `env` key `MYPRESERVED` still present |
| log | `grep -c` for the plaintext fixture key in `switch.jsonl` returned 0 |

## G. Reproducing any of it

```sh
export CLAUDE_SWITCH_APPSUPPORT_DIR=/tmp/ccswitch-e2e/app
python3 tests/echo_server.py 19311 &
CLAUDE_CONFIG_DIR=/tmp/ccswitch-e2e claude-switch custom set --base http://127.0.0.1:19311
CLAUDE_CONFIG_DIR=/tmp/ccswitch-e2e claude-switch check custom
CLAUDE_CONFIG_DIR=/tmp/ccswitch-e2e claude-switch policy custom
CLAUDE_CONFIG_DIR=/tmp/ccswitch-e2e claude-switch profile custom
CLAUDE_CONFIG_DIR=/tmp/ccswitch-e2e claude --settings /tmp/ccswitch-e2e/app/profiles/claude/custom.json -p "say OK"
# expect ECHO_OK echo-model
CLAUDE_CONFIG_DIR=/tmp/ccswitch-e2e claude-switch switch custom
CLAUDE_CONFIG_DIR=/tmp/ccswitch-e2e claude-switch run -- -p "say OK"
# expect ECHO_OK echo-model
```

Run it from a shell outside Claude Code, or `unset CLAUDECODE` first.

Every command above aims at `/tmp/ccswitch-e2e`, so it writes neither the real `~/.claude` nor
the app's own `config.json`. Section I lists every variable that redirects a path.

## I. Isolating a run

Each variable below replaces one path or address. `Core.swift` `Paths` reads them.

| Variable | Replaces | Without it |
| --- | --- | --- |
| `CLAUDE_CONFIG_DIR` | the folder of `settings.json` and `.claude.json`, which claude-switch only reads | `~/.claude`, `~/.claude.json` |
| `CLAUDE_SWITCH_APPSUPPORT_DIR` | the app's `config.json`, `profiles/`, `switch.jsonl`, and the `backups/` of earlier versions | `~/Library/Application Support/ClaudeAPISwitch` |
| `CLAUDE_SWITCH_OMLX_HOME` | oMLX's `settings.json` and `logs/server.log` | `~/.omlx` |
| `CODEX_HOME` | where the Codex profile is written | `~/.codex` |
| `CLAUDE_SWITCH_STRATA_INSTANCES` | the folder of Strata instance files | `~/.strata/data/native-instances` |
| `CLAUDE_SWITCH_KEYCHAIN_FILE` | the Keychain items claude-switch keeps, as one JSON object `{"<service>": "<value>"}` (`ClaudeAPISwitch.console`, `.custom`, `.lmstudio`) | the login Keychain |
| `CLAUDE_SWITCH_CONSOLE_BASE` | the Console API address | `https://api.anthropic.com` |

An empty string is not treated as unset: `CLAUDE_SWITCH_OMLX_HOME=""` makes the path `""`, so give
every variable a real folder. LM Studio's files under `~/.lmstudio` have no variable;
claude-switch only reads them, and `lms server start` acts on the real server.
`CFFIXED_USER_HOME` moves the home folder itself, `~/.lmstudio` included.

A run that writes files sets at least the first four.

## J. Scripts that run a built executable

None of them is a unit test. Each takes the path of a built `claude-switch`, works in a temporary
folder, and prints no key value.

| Script | Usage | What it prints |
| --- | --- | --- |
| `tests/probe_backend_key.sh` | `zsh tests/probe_backend_key.sh <binary>` | per case of `backend-key <kind> --for <URL>` and of the old form without `--for`: exit code, stdout bytes, stderr bytes, how often the fake key occurs in stdout and stderr. Every source is a temporary copy; since card k30 no case reads the real `~/.omlx/settings.json` |
| `tests/probe_global_files_untouched.sh` | `zsh tests/probe_global_files_untouched.sh <binary> <label> <empty folder>` | section N: `switch`, `profile` and `run` for every backend, then sha256, mode, inode and mtime of `settings.json` and `.claude.json`; the arguments `run` passes; what `status` says about items an earlier version left; a real `claude -p` per backend and the mock it reached. Exit code = number of `FAIL` rows |
| `tests/probe_file_modes.sh` | `zsh tests/probe_file_modes.sh <binary> <label> <empty folder>` | the mode of every file claude-switch wrote and of the two global files |
| `tests/test_console_e2e.py` | `python3 tests/test_console_e2e.py`, with the executable at `src/.build/release/claude-switch` | the `console`, `hybrid`, `ask` and MCP paths against a mock Console API; `ALL_CONSOLE_E2E_ASSERTIONS_PASSED` and exit 0 |
| `tests/mock_cred_origin.py` | `python3 -I tests/mock_cred_origin.py <port> <name> <keys file> <log file>` | an Anthropic-compatible mock (also the oMLX GETs) that logs, per request, the name of the key in `x-api-key` and in `Authorization`, `empty`, `none`, or the length of an unknown value; never a value. `POST /v1/messages` answers 401 without a key from the keys file |
| `tests/probe_keychain_tokens.sh` | `zsh tests/probe_keychain_tokens.sh <binary> <label> <empty folder>` | section O: an earlier `config.json` with both tokens, what is left in it and in the Keychain file after one command; files under `<AppSupport>` and `CLAUDE_CONFIG_DIR` that hold a test key after `custom set`, `lmstudio token set`, `profile` and `switch`; the key name each mock received from a real `claude -p`; a failing Keychain write; `lmstudio token show` and `clear`, and its usage errors |
| `tests/probe_key_binding.sh` | `zsh tests/probe_key_binding.sh <binary> <label> <empty folder>` | section M: two `mock_cred_origin.py` on 127.0.0.1, a real `claude -p` per session, and which key name reached which mock |
| `tests/probe_cli_args.sh` | `zsh tests/probe_cli_args.sh <before binary> <after binary> <empty folder>` | section P: every subcommand with a normal call and its usage errors (unknown flag, valued flag without its value, unknown kind) on both binaries: exit code, first stdout and stderr line, whether stdout parses as JSON; then the stdout diff of every call with the folder, the port and JSON key order normalized |
| `tests/wait_port.py` | `python3 -I tests/wait_port.py <port>...` | nothing on success (exit 0 once every port accepts a connection on 127.0.0.1). Exit 1 and one stderr line naming each port that did not, after `WAIT_LIMIT_S` (10 seconds). The probe scripts call it after starting a mock in the background, in place of a fixed `sleep` (card k50) |
| `tests/probe_real_backends.sh` | `zsh tests/probe_real_backends.sh <binary> omlx\|lmstudio\|strata <model id> <empty folder>` | card k49: `switch`, `run <kind> -- -p` and the command `profile <kind>` prints against a **real** server, with the server's own count of requests and loaded models; one `PASS` or `FAIL` row per check, exit code = number of `FAIL` rows. Condition it keeps: one service holds a model at a time (the other two hold none before the run, `memory_pressure -Q` free percentage is printed), and the model is unloaded after the run, also when a check fails. It sends requests to the real oMLX, LM Studio or Strata, so run it only when the user asked for that service |
| `tests/probe_strata_live_key.sh` | `zsh tests/probe_strata_live_key.sh <binary> <label> <empty folder> [runs]` | card k51: which instance file's key `backend-key strata --for <base URL>` prints when several files name one port, the time it takes (min and max over `runs`) when the engine is live, refuses the connection or does not answer, and which key name `run strata -- -p` sent to the mock. Mocks only: `tests/mock_cred_origin.py` with `MOCK_MODELS_KEYED=1` and `tests/mock_strata_models.py` |
| `tests/probe_switch_model.sh` | `zsh tests/probe_switch_model.sh <binary> <label> <empty folder>` | card k54: the model `switch <kind>` reports against the model a session started by `run <kind>` asks the mock for, one real `claude -p` per kind. The mock is `tests/mock_cred_origin.py` with `MOCK_LOG_MODEL=1`, which ends the log line of each `POST /v1/messages` with `model=<model of the request body>`. Mocks only; every folder is under the work folder |
| `tests/probe_models_timeout.sh` | `zsh tests/probe_models_timeout.sh <binary> <label> <empty folder> [runs]` | card k55: exit code and wall time (min and max over `runs`) of `local command strata` and of `backend-key strata --for <URL>` with one or two instance files, against an engine that answers, answers 401, does not answer (`tests/mock_strata_models.py` with a 60 s delay: the connection is accepted, nothing is sent) and a port nothing listens on; then whether `local command strata` lists the models of an engine that answers 401 to `x-api-key` and 200 to Bearer (`tests/mock_cred_origin.py` with `MOCK_MODELS_BEARER_ONLY=1`, together with `MOCK_MODELS_KEYED=1`). The unanswering rows take 5 s per request on a build of card k55 and 15 s per request before it. Mocks only |
| `tests/mock_lmstudio.py` | `python3 -I tests/mock_lmstudio.py <port> with-window\|without-window` | card k52: an LM Studio-like server. `GET /v1/models` lists `loaded-model` and `idle-model` with no window field; `GET /api/v0/models` lists the same two, with `loaded_context_length` and `max_context_length` for `with-window` and without them for `without-window`. Any other path is 404 |
| `tests/gen_doc_outputs.sh` | `zsh tests/gen_doc_outputs.sh <binary> write\|check` | section Q: runs the commands whose outputs the documents print and writes them into, or compares them with, the regions between `<!-- generated:ID -->` markers. Exit 0 or 1; `check` prints the `diff` of each region that differs |
| `tests/splice_doc_outputs.py` | called by `gen_doc_outputs.sh` | the marker handling of that script: `write` replaces each region, `check` diffs it. A marker without a stored output, or a stored output without a marker, exits 1 |
| `tests/mock_omlx.py` | `python3 -I tests/mock_omlx.py <port> <key file>` | serves `GET /health`, `/v1/models/status`, `/api/status` from `tests/mock_omlx_*.json` and answers 400 to the two route probes |

To point claude-switch at the mock, write a `settings.json` into a temporary folder and pass that
folder as `CLAUDE_SWITCH_OMLX_HOME`. The key file holds the same string as `auth.api_key`:

```json
{"server": {"host": "127.0.0.1", "port": 18080},
 "auth": {"api_key": "test-key"},
 "claude_code": {"mode": "local",
                 "opus_model": "Qwen4-35B-A3B-oQ8e-mtp",
                 "sonnet_model": "Qwen4-35B-A3B-oQ4e-mtp",
                 "haiku_model": "Qwen4-35B-A3B-oQ4e-mtp"}}
```

## K. The menu bar menu, on the Mac mini

The procedure card k24 used for the oMLX items. It runs on the Mac mini, never on the Mac whose
screen is in use. Card k25 did not repeat it.

1. Build on the Mac Studio (`CCSWITCH_BUILD_DIR=~/Library/Developer/claude-switch-build zsh
   dist/build_app.sh`) and copy the `.app`, `tests/mock_omlx.py` and `tests/mock_omlx_*.json`
   into a folder made with `mktemp -d` on the Mac mini (`$T` below).
2. In `$T`: `omlx/settings.json` as in section J, the key file `testkey`, an empty `strata/`
   folder, and `bin/codex`, a script that answers `--version`, so the Codex item is enabled
   without a real Codex.
3. Take a vmq turn for the Mac mini desktop (skill `vmq:queue`).
4. Start the mock and the app:

   ```sh
   python3 -I $T/mock_omlx.py 18080 $T/testkey &
   open -n -g --env CLAUDE_CONFIG_DIR=$T/cfg --env CLAUDE_SWITCH_APPSUPPORT_DIR=$T/app \
     --env CLAUDE_SWITCH_OMLX_HOME=$T/omlx --env CODEX_HOME=$T/codex \
     --env CLAUDE_SWITCH_STRATA_INSTANCES=$T/strata --env CLAUDE_SWITCH_KEYCHAIN_FILE=$T/keychain.json \
     --env PATH=$T/bin:/usr/bin:/bin:/opt/homebrew/bin $T/ClaudeAPISwitch.app
   ```

5. Read and click the menu with System Events UI scripting. `cua-driver` answered
   `ax_unresolved` for the status item's menu. With the menu open, this chooses the item of
   "Local Engines" whose name contains the second argument (`osascript clickcopy.applescript
   <pid> "Claude Code"`):

   ```applescript
   on run argv
   	set thePid to (item 1 of argv) as integer
   	set part to item 2 of argv
   	tell application "System Events"
   		tell (first process whose unix id is thePid)
   			set sm to menu 1 of menu bar item 1 of menu bar 2
   			set loc to menu 1 of (first menu item of sm whose name starts with "Local Engines")
   			set mi to first menu item of loc whose name contains part
   			click mi
   			return name of mi
   		end tell
   	end tell
   end run
   ```

6. Save the clipboard before the copy items and restore it afterwards. For the failure case stop
   the mock: the item reads `(stopped)` and both copy items are disabled.
7. Quit the app and the mock, delete `$T`, `vmq release`. Screenshots show the Mac mini desktop,
   so they are not committed.

## L. 2026-12-14, oMLX, Codex and the `local` group (card k25)

Run on the Mac Studio against the real oMLX 0.8.6rc2, with `CLAUDE_CONFIG_DIR`,
`CLAUDE_SWITCH_APPSUPPORT_DIR`, `CLAUDE_SWITCH_OMLX_HOME` (a copy of `settings.json`) and
`CODEX_HOME` set to temporary folders. The key occurred 0 times in every output
(`grep -c -F -f <key file>`).

| What was run | Result |
| --- | --- |
| `models omlx`, `check omlx`, `policy omlx` | exit code 0; `oMLX: OK (HTTP 200) model=Qwen4-35B-A3B-oQ8e-mtp` |
| `switch omlx`, `switch official` | exit code 0; `apiKeyHelper` `backend-key omlx` (that day's form; since card k30 it is `backend-key omlx --for <base URL>` and the form without `--for` exits 1), no `ANTHROPIC_AUTH_TOKEN` |
| `profile omlx`, `profile omlx --tier sonnet`, `profile omlx --tool codex` | exit code 0; profile and Codex file mode 0600 |
| `local status --serving --json`, `local check omlx --json`, `local command omlx` for `claude` (shell and `--format json`) and `codex` | exit code 0 |
| `local run omlx --tool claude -p "Summarise README.md" -- --output-format json` | exit code 0 after 44 s, `subtype` `success` |
| `codex exec -p ccswitch-omlx "Reply with the single word OK."` | on `oQ8e-mtp` exit code 0 after 11 s; on `oQ4e-mtp` exit code 1, `max_output_tokens` |
| `local` exit codes | 64 unknown kind and a missing `--cwd`; 66 an empty Strata folder; 69 a closed port; 72 `--tool codex` on `lmstudio`; 73 a `profiles` that is a file; 76 `--timeout 0.001`; 77 a `settings.json` without `auth` |
| `tests/mock_omlx.py`, then stopped | `local status --kind omlx`: serving while it runs, `omlx stopped` after |

## M. 2026-12-15, a `backend-key` key only for its base URL (card k30)

Run on the Mac Studio with `zsh tests/probe_key_binding.sh <binary> <label> <empty folder>`, once
with the build of eb0fb3b and once with the build of card k30, Claude Code 2.1.346. Every folder
claude-switch and Claude Code use is under the work folder (`CLAUDE_CONFIG_DIR`,
`CLAUDE_SWITCH_APPSUPPORT_DIR`, `CLAUDE_SWITCH_OMLX_HOME`, `CODEX_HOME`,
`CLAUDE_SWITCH_STRATA_INSTANCES`, `CLAUDE_SWITCH_KEYCHAIN_FILE`). A and B are two
`tests/mock_cred_origin.py` on 127.0.0.1, A on the lower port. The keys are random per run: TA, TB
(custom), K1, K2 (Strata instance files on A's and B's port), KO (oMLX). The table gives the key
name the mock logged for `POST /v1/messages` (`x-api-key` and `Authorization` named the same key in
every row).

| Run | eb0fb3b | card k30 |
| --- | --- | --- |
| `custom set --base A --token TA`, `profile custom`, then `custom set --base B --token TB`; `claude -p` with the first profile | A received TB, exit 0 | the helper exited 1 with 0 bytes of stdout; A received `empty` 3 times (Claude Code 2.1.346 sends `x-api-key: ""` and `Authorization: Bearer` when the helper fails) and answered 401; `claude -p` exit 1, `Your apiKeyHelper script is failing` |
| `profile custom` again, `claude -p` | B received TB | B received TB |
| instance file on B's port (K2) only, `profile strata`; then an instance file on A's port (K1); `claude -p` | B received K1 | B received K2 |
| the instance file on B's port removed, same profile | B received K1 | helper exit 1, 0 bytes; B received `empty`, `claude -p` exit 1 |
| `profile omlx` with oMLX on A, helper of that profile | exit 0, KO | exit 0, KO |
| oMLX's `server.port` changed to B's port in the copy, same helper | exit 0, KO | exit 1, 0 bytes, stderr names `claude-switch profile omlx` |
| `backend-key custom`, `strata`, `omlx` without `--for` | exit 0, 32 bytes each | exit 1, 0 bytes each |
| Codex profile `auth.args` and `local command omlx --tool codex --format json` `secret.helper` | `["backend-key", "omlx"]` in both | `["backend-key", "omlx", "--for", "<A>/v1"]` in both, `<A>/v1` being the profile's `base_url` |
| every output, profile, Codex profile and the mock log, `grep -c -F -f` of the five keys | 0 | 0 |

Broken on purpose: `endpointMatches` changed to return true in a copy of the k30 sources and
built; that build gave the eb0fb3b column again (A received TB, B received K1).

One of four runs of the eb0fb3b build ended `profile strata` with `cannot write profile (backend
not serving?)`. The cause was not found: 15 `profile strata` runs of each build against one mock
all exited 0.

`tests/probe_backend_key.sh` with the k30 build: exit 0 for `--for` equal to the backend's address,
with a trailing `/`, with `/v1` appended, and with the scheme in capitals; exit 1 and 0 bytes of
stdout for another port, `localhost` for `127.0.0.1`, another path, a value that is not a URL, the
old form, a missing or empty key, and a Strata address no instance file has; exit 2 for a missing
kind or `--for` value. `tests/probe_apikeyhelper.py`: the `--for` form and the old form are both
recognised as claude-switch's helper (the user's own helper came back after `switch official`), and
`/opt/x backend-key omlx --for http://h` is kept as the user's.

## N. 2026-12-16, no global file is written (card k45)

Run on the Mac Studio with Claude Code 2.1.350 and `zsh tests/probe_global_files_untouched.sh`, once
with a build of 4d66d0f and once with the build of card k45. Every folder is under the work folder,
LM Studio's `~/.lmstudio` through `CFFIXED_USER_HOME`; every backend is a `tests/mock_cred_origin.py`
on 127.0.0.1 with its own random key.

| Check | 4d66d0f | card k45 |
| --- | --- | --- |
| exit code (number of `FAIL` rows) / `PASS` rows | 55 / 41 | 0 / 96 |
| sha256, mode, inode, mtime of `settings.json` and `.claude.json` after `switch`, `profile` and `run` for six backends and `official` | `settings.json` changed at every switch, `.claude.json` at `hybrid` | equal |
| the same commands in a folder without the two files | both were created | none created |
| `.ccswitch.lock`, new files in `backups/` | present | none |
| `claude-switch run` | no such command, exit 2 | starts `claude` with `--settings <profile>`; `hybrid` adds `--mcp-config <file>` before it |
| `run custom -- --settings x` | - | exit 64, `claude` not started |
| `run` and `switch` while the backend does not serve | `switch` exit 1 | both refuse; `claude` is not started and the selection is kept |
| `status` with managed `env` keys, `apiKeyHelper` and `console-credit` in the two files | no notice | names five items and how to remove them, no value in the notice, both files equal afterwards |
| real `claude -p`, `--settings <profile>` and `switch; run`, for `console`, `lmstudio`, `strata`, `custom`, `omlx` | `--settings` arrived | exit 0 in all ten; each request arrived at that backend's mock with that backend's key name |
| `run -- -p` with `hybrid` selected | - | `mcp_servers` of the init event lists `console-credit`; exit 1, because the folder has no login |
| test keys in any output | 0 | 0 |

Broken on purpose: one line in `selectBackend` that writes `settings.json` back with its own
content. That build gave 15 `FAIL` rows, the first being `global files after switch console`.

With the same k45 build, `probe_file_modes.sh`, `probe_profile_dir.sh`, `probe_key_binding.sh`,
`probe_backend_key.sh` and `test_console_e2e.py` exited 0. `test_console_e2e.py` had failed when it
was started inside a Claude Code session, because `ask` adds `--fork-session` when `CLAUDECODE` is
set; the script now removes that variable from its environment.

The wrapper script for VS Code in the README was run from a shell with the arguments the extension
passes: exit 0, stdout one JSON document. Not run: the menu bar menu of this build, VS Code,
JetBrains and Claude desktop. `tests/probe_apikeyhelper.py` was deleted: it tested the saving and
restoring of the user's `apiKeyHelper` in `settings.json`, which no longer happens.

## O. 2026-12-16, the custom key and the LM Studio token only in the Keychain (card k46)

Run on the Mac Studio with Claude Code 2.1.350 and `zsh tests/probe_keychain_tokens.sh`, once with
a build of 8e937f6 and once with the build of card k46. The Keychain is the stand-in file
`CLAUDE_SWITCH_KEYCHAIN_FILE`, outside `<AppSupport>`; LM Studio and the custom endpoint are two
`tests/mock_cred_origin.py` on 127.0.0.1 with their own random keys, and LM Studio's port comes from
a stand-in `lms` under `CFFIXED_USER_HOME`.

| Check | 8e937f6 | card k46 |
| --- | --- | --- |
| exit code (number of `FAIL` rows) / `PASS` rows | 12 / 9 | 0 / 21 |
| `config.json` with `lmstudioToken` and `custom.token`, then `status --json` | both stay in `config.json`; no Keychain file | neither in `config.json`; the Keychain file holds both; `custom.base` and `custom.model` kept |
| files under `<AppSupport>` and `CLAUDE_CONFIG_DIR` that hold a test key after `custom set --token`, `lmstudio token set --stdin`, `profile` and `switch` for `lmstudio` and `custom` (`grep -r -l -F -f`) | 2: `config.json`, `profiles/claude/lmstudio.json` | 0 |
| `lmstudio.json` | `apiKeyHelper` `""`, `ANTHROPIC_AUTH_TOKEN` the token | `apiKeyHelper` `backend-key lmstudio --for '<base URL>'`, `ANTHROPIC_AUTH_TOKEN` `""` |
| real `claude -p --settings <profile>` and `claude-switch run <kind> -- -p`, `lmstudio` | exit 0; `x-api-key` none, `Authorization` the LM Studio key | exit 0; `x-api-key` and `Authorization` both the LM Studio key |
| the same for `custom` | exit 0; both headers the custom key | exit 0; both headers the custom key |
| the Keychain file in a folder without write permission, `config.json` with both tokens, `list` | no message | `config.json` unchanged (sha256), one line on stderr naming the item and `config.json`, no key in it; `list` exit 0 |
| `lmstudio token show`, `clear`, `show` | no such command, exit 2 | `stored (Keychain ClaudeAPISwitch.lmstudio)` exit 0 with no part of the token; after `clear` the Keychain file has no `ClaudeAPISwitch.lmstudio` item; `none` exit 1 |
| `lmstudio token`, `lmstudio token set` with an empty stdin, `show --token x`, `set --token`, `remove`, `lmstudio` | exit 2, usage on stdout | exit 64, stdout empty, one line on stderr |
| test keys in any output | 0 | 0 |

Claude Code 2.1.350 sends an `apiKeyHelper` value in both `x-api-key` and `Authorization: Bearer`,
so LM Studio receives its token in `Authorization` as before. LM Studio itself was not run: a
test against the real server is left to a separate card, one local model service at a time.

Broken on purpose: `sessionCredential` with its old `lmstudio` case (the token in the profile). That
build gave 1 `FAIL` row, `files holding a test key: 1`, `<AppSupport>/profiles/claude/lmstudio.json`.
A build whose `lmstudio token show` prints `maskSecret` of the token gave 1 `FAIL` row, `show prints
neither the token nor its first or last four characters`.

`probe_backend_key.sh` gained `lmstudio` rows: the token is printed for the server config port and
for 1234, refused for another port and for the old form without `--for`. With the k46 build,
`probe_global_files_untouched.sh`, `probe_file_modes.sh`, `probe_profile_dir.sh`,
`probe_key_binding.sh`, `probe_backend_key.sh` and `test_console_e2e.py` exited 0; the four shell
probes write the stand-in Keychain file as a JSON object now.

The menu items Set LM Studio token… and Remove LM Studio token (added after the run above) were
built but not opened: the menu bar is not started on the Mac Studio. `probe_keychain_tokens.sh`
exited 0 with that build.

## P. 2026-12-16, one argument parser for every subcommand (card k47)

Run on the Mac Studio with Claude Code 2.1.350: `zsh tests/probe_cli_args.sh` with a build of
fb7161c and a build of card k47, 90 calls on each, one `tests/mock_strata_models.py` as Strata, the
Console base on a port nothing listens on. `tests/probe_strata_serving.sh` gave the three failure
conditions of `profile strata`.

| Check | fb7161c | card k47 |
| --- | --- | --- |
| unknown flag, on `list`, `switch`, `models`, `check`, `profile`, `install-cli`, `console set`, `sessions`, `watch`, `status`, `mcp-server` | ignored: the command ran, exit 0 or its own code | exit 64, stdout empty, one line on stderr |
| valued flag without its value (`switch --model`, `profile --model`, `install-cli --dir`, `console set --model`, `sessions --limit`, `watch --minutes`) | the flag ignored, the command ran | exit 64, `<flag> needs a value` on stderr |
| unknown kind on `switch`, `models`, `check`, `profile`, `backend-key`; `console nosuch`; an unknown command | exit 2, usage on stdout (`backend-key`: on stderr) | exit 64, `unknown kind: …` or `unknown subcommand: …` on stderr with the candidates |
| `switch unknown`, `models official`, `backend-key official` | exit 1 (`unsupported target`, `not serving`, `no key source`) | exit 64, a kind the command does not take |
| `profile strata --tool --model` | exit 2, `bad --tool: --model` on stdout | exit 64, on stderr |
| a valued flag followed by a flag name: `switch strata --model --no-autostart`, `profile strata --model --statusline` | exit 0, the flag name taken as the model id (`선택 완료 → Strata · --no-autostart`; the profile written) | exit 64, `--model needs a value` |
| `ask -s --json`, `local status --kind --json` | `ask`: exit 1, the Console key missing (`--json` taken as the session); `local status`: exit 64, `unknown kind: --json` | exit 64, JSON error document `-s needs a value` / `--kind needs a value` |
| `switch strata --model=--x`, `switch strata --model -1` | `=`-form not read (the model id left from the call before); `-1` taken | `--x` taken; `-1` taken |
| `--json` with a usage error, on `status`, `sessions`, `watch`, `ask` | `status`, `sessions`, `watch`: the normal JSON, exit 0; `ask`: a line on stderr | one JSON error document on stdout, exit 64 |
| stdout of the 30 calls with `--json` or `--format json` | - | every one parses with `python3 -m json.tool` |
| stdout of the normal calls, the two builds compared (`elapsed_ms` and time stamps replaced) | - | the same for every command but `help` (its text lists the new flags) |
| `profile strata`: no instance file / nothing listening / `profiles/claude` is a file | exit 1, `cannot write profile (backend not serving?)` on stdout, all three | exit 66 `not installed or not declared` / 69 `not serving at …` / 73 `cannot write …/strata.json`, on stderr |
| `help` | exit 2 | exit 0 |

Broken on purpose: a build whose parser takes any `BackendKind` value, and whose `profile` prints
the old message for every failure. `switch unknown` went back to exit 1 `unsupported target: unknown`,
`models official` to an `absent` failure, and the three `profile strata` conditions to the one old
message with exit 1. A build whose valued flag takes any next word again selected `Strata ·
--no-autostart` with exit 0 for `switch strata --model --no-autostart`.

With the k47 build, `probe_keychain_tokens.sh`, `probe_global_files_untouched.sh`,
`probe_file_modes.sh`, `probe_profile_dir.sh`, `probe_key_binding.sh`, `probe_backend_key.sh` and
`test_console_e2e.py` exited 0. In `probe_backend_key.sh` the rows for `official`, `console` and
`hybrid` exit 64 instead of 1. `probe_strata_serving.sh` counts a failed parallel `profile` by its
exit code now.

## Q. 2026-12-17, Documentation outputs: generated by running the binary (card k48)

A command output printed in a document used to be typed in. It went stale when the code changed
(the `backend-key <kind>` lines of section L and of `docs/04` 4.8 still showed the form that exits 1
since card k30) and it carried this Mac's account path. Now `tests/gen_doc_outputs.sh` runs the built
executable and writes each output into the document between two marker lines:

```
<!-- generated:en.profile-custom -->
(a fenced block)
<!-- /generated -->
```

`zsh tests/gen_doc_outputs.sh <binary> write` rewrites every region; run it after a change to a
command's output, then read `git diff`. `check` rewrites nothing and exits 1 with the `diff` of the
first region that differs (a run on a fresh clone of `main` is what the check of a pull request does).
The work folder is a new directory under `$TMPDIR` with `HOME`, `CLAUDE_CONFIG_DIR`,
`CLAUDE_SWITCH_APPSUPPORT_DIR`, `CLAUDE_SWITCH_OMLX_HOME`, `CODEX_HOME`,
`CLAUDE_SWITCH_STRATA_INSTANCES`, `CLAUDE_SWITCH_KEYCHAIN_FILE` and `CLAUDE_SWITCH_CONSOLE_BASE` set to
it, and `tests/mock_cred_origin.py` on a free port stands for oMLX, the custom endpoint and the Console
API. No real Strata or Anthropic server is asked. A real LM Studio is: `status` sends a
read (`GET /v1/models`, `GET /api/v0/models`) to port 1234. No command of the script starts a server or loads
a model (`startLMStudioServer` is reached only from `switch` and `run`), `lms` itself is not run because
`findLmsBinary` looks under the temporary `HOME`, and a region stores only the lines before the first
backend line of `status`. The language of the printed text is the `language` key of `config.json` (`en` for `README.md` and
`docs/04`, `ko` for `README.ko.md`).

Values that differ between runs are replaced by one fixed text in `norm` of the script: the work
folder by `/Users/you`, the path of the binary by `/Applications/ClaudeAPISwitch.app/Contents/MacOS/claude-switch`,
the mock's port by the port the document shows (19423 in `README*`, 8000 in `docs/04`, 18500 for the
Strata failure), `written` of a profile and `elapsed_ms`. The `claude` that `local command` names is a
stub on `PATH` shown as `/opt/homebrew/bin/claude`.

| Region id (`en.` and `ko.` in the READMEs) | Command | Where |
| --- | --- | --- |
| `switch-custom` | `switch custom` | `README*` "What changes when you switch" |
| `leftovers` | the part of `status` that lists items an older version left, with a temporary `settings.json` and `.claude.json` that hold them | `README*` "Items an earlier version left in the global files" |
| `statusline` | `statusline` with a session JSON on stdin | `README*` "In-session warning" |
| `profile-custom`, `profile-custom-mode` | `profile custom`, and the mode of the file it wrote | `README*` "Session profile" |
| `custom` | `custom set` and `custom show` | `README*` "Declaring an endpoint" |
| `help` | `help` without its first two lines | `README*` "CLI" |
| `en.profile-omlx-file` | the file `profile omlx` wrote | `docs/04` 4.3.6 |
| `en.codex-config` | the file `profile omlx --tool codex` wrote | `docs/04` 4.4.2 |
| `en.local-command-shell`, `en.local-command-json` | `local command omlx --tool claude`, and with `--mode oneshot --format json` | `docs/04` 4.5.3 |
| `en.local-check` | `local check omlx --json` | `docs/04` 4.5.5 |
| `en.local-failure` | `local command strata --format json` with an instance file whose port nothing listens on | `docs/04` 4.5.6 |

These outputs are not generated. Each has its run condition in the sentence before it in the document.

| Output | Where | Why not, and what it needs |
| --- | --- | --- |
| `policy strata` | `README*` "The context policy" | needs a Strata engine log (cache cap, prefill speed, parked records). The script never reads a real Strata |
| `watch` | `README*` "In-session warning", `docs/01` | the same engine log, and the session records of a session that ran |
| `policy lmstudio --json` with no window | `README*` "The context policy" | needs an LM Studio that answers without a window. The machine that runs the script has its own LM Studio on port 1234 (also when `HOME` is a temporary folder, checked on 2026-12-17: the answer carried the real models), so the output depends on that machine. `tests/mock_lmstudio.py without-window` stands in only on a machine with no LM Studio |
| `local status --json` | `docs/04` 4.5.2 | the same LM Studio, and a real Strata for the `strata` entry |
| the `curl` records | `docs/01` | recorded 2026-11-15 against a real LM Studio and a real Strata |
| screenshots and `demo.gif` | `README*`, `docs/assets/` | a screen of the menu bar app. The Mac Studio screen is not used for it, so the alt text says "earlier version" where the wording has changed since (card k52) |

Results of 2026-12-17 on the build `eabf7eb` plus this card:

| Run | Result |
| --- | --- |
| `write` twice, `git diff` after the second | 0 lines |
| `check` on the committed documents | exit 0 |
| one generated line of `README.md` changed (`echo-model` to `echo-modelX`) | exit 1, the `diff` of that region; restored, exit 0 |
| marker id of one region renamed | exit 1, "marker … has no stored output" and "stored output … is not marked" |
| `git grep -n "/Users/" -- README.md README.ko.md TESTING.md SECURITY.md docs \| grep -v "/Users/you" \| wc -l` | 0 (the account name of this Mac occurs 0 times in those files) |

## R. 2026-12-17, `fetchModels` stops after a request that timed out (card k55)

`fetchModels` (`src/Sources/claude-switch/HTTPKit.swift`) asks `GET /v1/models` with up to three header sets
(`x-api-key`, Bearer, none). An answer with another status than 200 moves on to the next set. A request
that ends by timeout (`HTTPResp.timedOut`, `URLError.timedOut` or the semaphore wait) ends the loop, since a
server that sent nothing for 5 s will send nothing to the next set. Run on the Mac Studio with
`zsh tests/probe_models_timeout.sh <binary> <label> <empty folder> 2`, a build of ab7f8c3 and a build of card k55; the timeout of 5 s
is unchanged.

| case (mock) | command | before, ms | after, ms | exit code |
|---|---|---|---|---|
| engine does not answer, one file | `local command strata` | 15024 | 5016 | 69 both |
| engine does not answer, two files | `backend-key strata --for <URL>` | 30036 | 10018 | 0 both |
| engine does not answer, one file | `backend-key strata --for <URL>` | 6 | 6 | 0 both |
| engine answers 401 | `local command strata` | 16 | 16 | 69 both |
| engine answers, live key | `local command strata` | 17 to 137 | 17 to 147 | 0 both |
| nothing listens | `local command strata` | 15 | 15 | 69 both |

An engine that answers 401 to `x-api-key` and 200 to Bearer: both builds list `mock-model`
(the mock saw one request per header set, in that order). Broken on purpose: the line `if r.timedOut { break }`
commented out gave 15 s again for `local command strata` on the unanswering engine `backend-key` with one instance file does not
call `fetchModels`, so its time did not change. `zsh tests/gen_doc_outputs.sh <binary> check` exited 0.

## H. 2026-11-18, the images in `docs/assets/`

The capture ran against an isolated instance, not against a real `~/.claude`. The instance
was started from a shell that had `CLAUDE_CONFIG_DIR` exported, and `ps -wwwE -p <pid>`
confirmed the running process carried `CLAUDE_CONFIG_DIR=/tmp/ccdemo`.

```sh
mkdir -p /tmp/ccdemo
# its settings.json holds hooks, permissions, a statusLine and one own env key MYPRESERVED
python3 tests/echo_server.py 19430 &
export CLAUDE_CONFIG_DIR=/tmp/ccdemo
claude-switch custom set --base http://127.0.0.1:19430 --token demokey1234567890 --model echo-model
open /Applications/ClaudeAPISwitch.app    # inherits CLAUDE_CONFIG_DIR from this shell
```

The app's own `~/Library/Application Support/ClaudeAPISwitch/config.json` was copied aside,
given `"language": "en"` for the run, and restored afterwards.

Clicks went through `cua-driver` at desktop coordinates, stills through
`screencapture -x -R<x,y,w,h>`, the recording through `screencapture -x -R<region> -V 17`.
`cua-driver` does not list `NSMenu` windows, so no accessibility route reaches the menu:
the status item's x was measured from a menu-bar strip capture before each click instead of
assumed, and the row offsets were taken from a menu with no result line. The gif is that
`demo.mov` re-encoded at 6 fps by a Swift script over AVFoundation and ImageIO
(`AVAssetImageGenerator` plus `CGImageDestination`); this machine has no ffmpeg.

After the capture the fixture instance was killed, `custom clear` removed the declared
endpoint, the echo server was stopped, `/tmp/ccdemo` was deleted, and the app's own
`config.json` was put back. The real `~/.claude/settings.json` md5 was
`d4d6f6681c7ff702eecbc9b0de0f5af4` before the run and `d4d6f6681c7ff702eecbc9b0de0f5af4`
after it, and its `env` still holds only `CLAUDE_CODE_EXPERIMENTAL_AGENT_TEAMS`.

One row click was mis-measured and hit `LM Studio (Bionic)` instead of a submenu parent. That
ran the autostart path against a real LM Studio on this Mac: the app started its server,
`switch.ok` logged `base: http://127.0.0.1:1234` together with
`model window unknown: /v1/models reports no n_ctx, so the real window cannot be stated`, and
`lms server stop` returned the server to the state it was in before the run. The instance
pointed at `/tmp/ccdemo`, so that switch wrote the fixture `settings.json`, not `~/.claude`.

The submenu captures stopped there: `NSMenu` cannot be read, the row offsets move once a result
line appears in the menu, and one re-locate of the status item matched a neighbouring menu bar
item and opened that application's menu. The `Model` and `Context / compaction` submenus are
described in the README tables instead of shown.
