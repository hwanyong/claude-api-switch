# 5. 전역 설정 파일을 쓰지 않는 백엔드 전환 (설계)

카드 k42 의 설계 문서다. 조사한 날은 2026-12-16, Claude Code 는 2.1.350 이다.
`file:line` 은 main 커밋 `4ab3d66`(카드 k43 을 합친 뒤)의 줄 번호다.
구현은 카드 k45 가 한다. 사용자가 2026-12-16 에 5.2 · 5.4 · 5.6 의 안을 하나씩 채택했다.

이 문서에서 쓰는 이름:

- **전역 파일**: `~/.claude/settings.json` 과 `~/.claude.json`. `CLAUDE_CONFIG_DIR` 가 있으면 그 폴더의 두 파일.
- **세션 프로필**: `<AppSupport>/profiles/claude/<kind>.json`. `claude --settings <파일>` 로 읽는 설정 파일.
- **`<AppSupport>`**: `~/Library/Application Support/ClaudeAPISwitch`.
- 소스 경로는 `src/Sources/claude-switch/` 를 생략하고 파일 이름만 적는다.

## 5.0 결론

| 항목 | 결론 | 상태 |
|---|---|---|
| 전역 파일 쓰기 | 쓰는 함수는 `SettingsEditor` 의 `apply` · `restore` · `setManagedMcpServer` 세 개다. 모두 지운다 | 확정(A2) |
| 우선순위 | 세션 프로필의 값이 사용자 `settings.json` 의 같은 키보다 우선한다. 프로필에 없는 키는 사용자 값이 그대로 쓰인다 | 실측 |
| 실행 중 세션 | 사용자 `settings.json` 을 고치면 실행 중인 세션의 다음 요청부터 바뀐다. `--settings` 파일은 바뀌지 않는다 | 실측 |
| 전환 방식 | 선택을 `config.json` 에 저장하고 `claude-switch run` 이 그 프로필로 `claude` 를 실행한다 | 결정(2026-12-16) |
| 남은 전역 항목 | 앱은 읽어서 알리기만 하고, 지우는 것은 사용자가 한다 | 결정(2026-12-16) |
| 프로필을 전달할 수 없는 프로그램 | README 에 프로그램별 설정 방법과 잃는 것을 적는다. 앱 코드는 추가하지 않는다 | 결정(2026-12-16) |
| hybrid | 이미 쓰고 있는 `profiles/claude/hybrid.mcp.json` 을 `--mcp-config` 로 전달한다 | 확정 |

**지금 구조의 문제가 한 가지 더 확인됐다.** 앱은 「새로 시작하는 세션부터 적용됩니다」(`Core.swift:393`)라고 표시하고
README 도 같은 내용을 적었지만, 2.1.350 에서는 전역 전환이 이미 실행 중인 다른 세션의 주소와 자격 증명까지 바꾼다(5.3.2).
A2 를 적용하면 이 영향이 없어진다.

## 5.1 전역 파일을 쓰는 코드

`git grep` 으로 `SettingsEditor` · `switchTo` · `Paths.settings` · `Paths.claudeJson` 의 사용처를 찾고 각 파일을 읽었다.

### 쓰는 함수

| 함수 | 쓰는 파일 | A2 에서 |
|---|---|---|
| `SettingsEditor.apply` (`SettingsEditor.swift:116`) | `settings.json`, `config.json` 의 `savedApiKeyHelper` | 지운다 |
| `SettingsEditor.restore` (`:224`) | `settings.json` | 지운다 |
| `SettingsEditor.setManagedMcpServer` (`:244`) | `.claude.json`, `backups/mcp/*.bak` | 지운다 |
| `SettingsEditor.backupCurrent` (`:97`) | `backups/*.json` | 지운다 |
| `SettingsEditor.withLock` (`:43`) | `.ccswitch.lock` | 지운다. `Paths.lockFile`(`Core.swift:86`)도 지운다 |
| `SettingsEditor.listBackups` (`:91`) | 없음(읽기) | 지운다 |
| `Store.setSavedApiKeyHelper` (`Store.swift:52`) | `config.json` | 지운다 |
| `fileModeToKeep` (`Core.swift:146`) | 없음 | 지운다. 사용처가 `SettingsEditor.swift` 뿐이다 |
| `switchTo` (`Engine.swift:408`) · `switchToOMLX` (`:582`) | 위 함수를 호출 | `selectBackend` 로 바꾼다(5.4) |

### 호출자

| 호출자 | 위치 | A2 에서 |
|---|---|---|
| CLI `switch` | `CLI.swift:267` | `selectBackend` 를 호출한다 |
| CLI `console clear` | `CLI.swift:204` | 선택이 console · hybrid 면 선택을 official 로 바꾼다 |
| CLI `backups` · `restore` | `CLI.swift:457` · `:461` | 명령을 지운다 |
| 메뉴 전환 | `UIApp.swift:582` · `:589` | `selectBackend` 를 호출한다 |
| 메뉴 Console 키 삭제 | `UIApp.swift:768` | `console clear` 와 같다 |
| 메뉴 「백업 복원」 | `UIApp.swift:481` · `:883` | 지운다 |

### 전역 파일을 쓰지 않는 코드

- MCP 서버의 도구는 `console_analyze`(`MCPServer.swift:24`) · `console_models`(`MCPServer.swift:51`) 두 개이고 전환 도구는 없다.
  카드 k43 이 `files` 인자를 지운 뒤로 파일을 열지 않으며, 전역 파일을 읽지도 않는다.
- `watch`(`Watch.swift`), `ask`(`SessionAsk.swift`), `local`(`LocalCLI.swift`), `profile`, `statusline` 은 전역 파일을 쓰지 않는다.
- Codex 프로필(`CodexProfile.swift`)은 `$CODEX_HOME/ccswitch-<kind>.config.toml` 만 쓴다. 이 설계의 대상이 아니다.

### 남기는 읽기

| 코드 | 남기는 이유 |
|---|---|
| `readDoc` · `currentEnv` · `currentHasManagedApiKeyHelper` · `currentHasManagedMcpServer` | 옵션 없이 실행한 `claude` 가 어느 백엔드로 요청하는지 표시하고, 이전 판이 남긴 항목을 찾는다 |
| `globalSelection` (`Engine.swift:43`) | `local status --json` 의 `global` 필드(`LocalCLI.swift:242`)가 이 값이다. `schema_version` 1 의 계약이라 지우지 않는다 |
| `userCompact` · `userStatusLineCommand` (`Engine.swift:339` · `:354`) | 프로필을 만들 때 사용자의 compact 값과 statusLine 을 읽는다 |

쓰기 함수를 지우면 `SettingsEditor` 라는 이름이 하는 일과 다르다. 파일과 타입을 `GlobalSettings` 로 바꾸고 읽기 함수만 둔다.
`MANAGED_KEY_HELPER_ARG` · `BACKEND_KEY_HELPER_ARG` · `BACKEND_KEY_FOR_ARG` 는 프로필의 helper 명령이 쓰므로 남긴다.

## 5.2 `claude` 를 실행하는 프로그램과 프로필 전달 방법

옵션의 근거는 `claude --help`(2.1.350)의 `--settings <file-or-json>` · `--mcp-config <configs...>` 와
[CLI reference](https://code.claude.com/docs/en/cli-reference) 다.

| 실행하는 프로그램 | `--settings` | `--mcp-config` | 방법 또는 잃는 것 | 근거 |
|---|---|---|---|---|
| 터미널 `claude` | 가능 | 가능 | `claude-switch run`, 또는 옵션을 직접 적는다 | `claude --help` |
| `~/.local/bin/cc-ask` | 이미 전달 | 쓰지 않음 | 바뀌는 것이 없다 | `SessionAsk.swift:427` |
| 메뉴의 명령 복사, `profile <kind>` | 이미 전달 | hybrid 만 전달 | 옵션 순서를 고쳐야 한다(5.5) | `Engine.swift:748` |
| `local run <kind>` | 이미 전달 | 쓰지 않음 | 바뀌는 것이 없다 | `LocalCLI.swift:431` |
| `claude --bg`, `claude agents` | 가능 | 가능 | 실측에서 모의 서버 요청 4건이 모두 프로필의 주소 · 키였고 MCP 서버가 1회 시작했다 | 실측, [agent view](https://code.claude.com/docs/en/agent-view) |
| `uk run`(uhd-kanban) | 가능 | 불가 | `.uhd-kanban/config.json` 의 `run.settings`, 또는 `profiles.v2.json` 의 `models.<이름>.settings` 에 프로필 경로를 적는다. hybrid 는 쓸 수 없다 | uhd-kanban `SKILL.md`, `lib/*.mjs` 에 `mcp-config` 0건 |
| VS Code 확장 | 래퍼로 가능(미실행) | 래퍼로 가능(미실행) | 전용 설정이 없다. `claudeCode.claudeProcessWrapper` 에 래퍼 실행 파일을 지정하거나, `claudeCode.useTerminal` 을 켠다 | [VS Code settings](https://code.claude.com/docs/en/vs-code-settings), 확장 2.1.351 의 `extension.js` 에 `--settings` 0건 |
| JetBrains 플러그인 | 가능(미실행) | 가능(미실행) | 설정 「Claude command」 에 `claude-switch run --` 을 적는다 | [JetBrains](https://code.claude.com/docs/en/jetbrains) |
| Claude desktop 앱의 Code 탭 | 문서에 방법 없음 | 문서에 방법 없음 | 아래 문단 | [Desktop](https://code.claude.com/docs/en/desktop) |

**결정(2026-12-16): README 안.** README 에 위 표의 프로그램별 설정 방법과 잃는 것을 적고 앱 코드는 추가하지 않는다.
채택하지 않은 안은 두 가지다: VS Code 용 래퍼 명령을 claude-switch 에 추가하는 안, 지원하지 않는다고만 적는 안.

**Claude desktop 앱에서 잃는 것.** Desktop 은 `ANTHROPIC_BASE_URL` 을 직접 정하므로 로컬 백엔드 전환은 지금도 적용되지 않는다.
A2 뒤에 잃는 것은 hybrid 의 `console-credit` MCP 서버다. 사용자가 `claude mcp add-json` 으로 직접 등록하면 계속 쓸 수 있다.
전역 `apiKeyHelper`(console 전환)가 Desktop 세션에서 쓰이는지는 확인하지 않았다.

**미실행의 뜻.** VS Code 확장과 JetBrains IDE 가 이 Mac 에 설치되어 있지 않아 문서와 확장 파일만 읽었고 실행 확인은 하지 않았다.

`~/.local/bin/claude` 를 래퍼로 바꾸는 방법은 쓰지 않는다. 공식 설치 프로그램이 쓰는 경로이고, 바꾸면 자동 업데이트가
그 파일을 관리하지 않는다([corporate launcher](https://code.claude.com/docs/en/corporate-launcher) 의 Note).

## 5.3 설정 우선순위 실측

공식 문서의 순서는 managed, `--settings`, project local, shared project, user 다
([settings precedence](https://code.claude.com/docs/en/settings#settings-precedence)).
아래는 임시 `CLAUDE_CONFIG_DIR` 와 모의 서버 `tests/mock_cred_origin.py` 로 받은 요청이다.

### 5.3.1 사용자 `settings.json` 과 `--settings` 파일

`zsh tests/probe_settings_precedence.sh <폴더>`: 10행 PASS, 종료 코드 0. 첫 실행에서는 5행의 기대값이 틀려
FAIL 1건 · 종료 코드 1 이었고, 실제 동작에 맞게 기대값을 고쳤다.

| 행 | 사용자 `settings.json` | `--settings` 파일 | 요청을 받은 주소 | 전송된 자격 증명 |
|---|---|---|---|---|
| 1 | 주소 · 토큰 | 없음 | 사용자 | 사용자 토큰 |
| 2 | 주소 · 토큰 | 주소 · 토큰 | 프로필 | 프로필 토큰 |
| 3 | 주소 · 토큰 | 주소만 | 프로필 | **사용자 토큰** |
| 4 | 주소 · helper | 주소 · helper | 프로필 | 프로필 helper |
| 5 | 주소 · 토큰 | 주소 · helper | 프로필 | `x-api-key` 는 프로필 helper, **`authorization` 은 사용자 토큰** |
| 6 | 주소 · 토큰 | 5행에 관리 키의 `""` 추가 | 프로필 | 프로필 helper 만 |
| 7 | 주소 · helper | 주소 · 토큰, `apiKeyHelper: ""` | 프로필 | 프로필 토큰만 |
| 8 | 빈 파일 | 주소 · helper | 프로필 | 프로필 helper |
| 9 | 셸 변수에 주소 · 토큰 | 주소 · 토큰 | 프로필 | 프로필 토큰 |
| 10 | 셸 변수에 토큰 | 주소 · helper, 관리 키의 `""` | 프로필 | 프로필 helper 만 |

**3행과 5행이 설계 조건이다.** `env` 는 키마다 병합되므로, 프로필이 빈 값을 적지 않은 키는 사용자 값이 쓰인다.
그 결과 사용자의 토큰이 프로필의 주소로 전송된다. `sessionProfileEnv`(`Engine.swift:123`)가 `MANAGED_KEYS` 전부를 `""` 로 채우는
동작은 A2 뒤에도 남긴다. `docs/02_design.md` 2.5 의 「`--settings` replaces rather than merges the env block」은 실측과 다르므로 고친다.

### 5.3.2 실행 중인 세션에 적용되는가

`python3 -I tests/probe_settings_reload.py <폴더>`: 종료 코드 0. `-p` stream-json 세션의 두 요청 사이에 파일을 고치고 5초를 기다렸다.

| 고친 파일 | 두 번째 요청 |
|---|---|
| 사용자 `settings.json` 의 주소 · 토큰 | 새 주소 · 새 토큰 |
| 사용자 `settings.json` 의 주소 · `apiKeyHelper` | 새 주소 · 새 helper 의 키 |
| `--settings` 파일의 주소 · 토큰 | 처음 주소 · 처음 토큰 |

[When edits take effect](https://code.claude.com/docs/en/settings#when-edits-take-effect) 의 목록에도 `--settings` 파일은 없다.

### 5.3.3 MCP 서버와 옵션 순서

같은 이름 `console-credit` 이 `.claude.json` 과 `--mcp-config` 파일에 함께 있으면 `--mcp-config` 의 항목만 시작했다
(`tests/probe_settings_reload.py`).

`zsh tests/probe_cli_options.sh <폴더>`: 9행 PASS, 종료 코드 0.

| 명령 | 종료 코드 | 요청 수 |
|---|---|---|
| `claude --settings p … --mcp-config m "say hi"` | 1 | 0 |
| `claude --mcp-config m --settings p … "say hi"` | 0 | 1 |
| `claude --settings p --mcp-config=m "say hi" …` | 0 | 1 |
| `claude --settings p --settings '{…}' … "say hi"` | 1 (`Not logged in`) | 0 |
| `claude --mcp-config m --settings p mcp list` · `agents --json` | 0 | 0 |
| `claude mcp remove console-credit -s user` | 0, 다른 서버는 남음 | 0 |

여기서 두 가지 조건이 나온다.

1. `--mcp-config` 는 값을 여러 개 받으므로 뒤에 오는 프롬프트를 파일 이름으로 읽는다. 지금 `writeProfileFile` 이 내는 hybrid 명령은
   `--mcp-config "<파일>"` 로 끝나서(`Engine.swift:748`), 사용자가 프롬프트를 이어 적으면 종료 코드 1 이다.
   `--mcp-config` 를 `--settings` 앞에 적는다.
2. `--settings` 를 두 번 적으면 뒤의 것만 쓰인다. `claude-switch run` 은 전달받은 인자에 `--settings` 가 있으면 실행하지 않고 사용법 오류를 낸다.

## 5.4 메뉴 전환이 바꿀 것

**결정(2026-12-16): 가 안.** 앱은 고른 백엔드를 `config.json` 의 `selected` 에 저장하고, `claude-switch run` 이 그 프로필로 `claude` 를 실행한다.
나 · 다 안은 채택하지 않았고 비교 기록으로 남긴다.

| 안 | 메뉴가 하는 일 | 사용자가 `claude` 를 실행하는 방법 |
|---|---|---|
| **가 (채택)** | 선택한 종류를 `config.json` 의 `selected` 에 저장한다 | `claude-switch run`. 원하면 `alias claude='claude-switch run --'` 를 직접 등록한다 |
| 나 | 전환 메뉴를 없애고 종류별 명령 복사만 남긴다 | 복사한 `claude --settings …` 명령 |
| 다 | 고정 파일 `profiles/claude/current.json` 을 고른 종류의 내용으로 덮어쓴다 | 언제나 `claude --settings <current.json>` |

| 비교 | 가 | 나 | 다 |
|---|---|---|---|
| 메뉴 한 번으로 다음 세션의 백엔드가 바뀐다 | 예 | 아니요 | 예 |
| hybrid 의 `--mcp-config` | `run` 이 붙인다 | 복사한 명령에 있다 | 사용자가 명령을 따로 써야 한다 |
| official | 옵션 없이 `claude` 실행 | 옵션 없이 `claude` 실행 | 빈 설정 파일이 필요하다 |
| 경로 하나만 받는 프로그램(`uk run`) | 종류별 파일 경로를 적는다. 메뉴 선택을 따르지 않는다 | 같다 | 메뉴 선택을 따른다(hybrid 제외) |
| 선택을 따르지 않는 실행 | alias 를 쓰지 않은 `claude`, IDE, Desktop, `uk run`, `cc-ask` | 전부 | alias 를 쓰지 않은 `claude`, IDE, Desktop, `cc-ask` |

**가 안의 근거.** 메뉴로 고르는 사용법이 남고, hybrid 와 official 을 같은 명령으로 실행하며, 종류별 파일이 따로라서
다른 종류를 골라도 이미 만든 프로필의 내용이 바뀌지 않는다.

### 가 안의 동작

- `selectBackend(kind, model:, autoStart:)`: 지금 `switchTo` 의 앞부분을 그대로 쓴다(서버 확인, LM Studio · Strata 자동 시작, 모델 저장).
  전역 파일 쓰기 대신 `writeSessionProfile` 을 호출하고, 성공하면 `StoreConfig.selected` 를 저장한다. 서버가 응답하지 않으면 선택을 바꾸지 않는다.
- `claude-switch switch <kind> [model]`: 이름을 남긴다. 성공하면 선택한 종류와 실행 명령을 출력한다.
- `claude-switch run [<kind>] [-- <claude 인자>]`: 종류를 적지 않으면 `selected`, 저장된 값이 없으면 official 이다.
  - official: `execv(claude, 인자)`.
  - 그 밖의 종류: 프로필을 새로 쓰고 `execv(claude, [--mcp-config <파일>,] --settings <프로필>, 인자)`. 새로 쓰는 이유는 포트와 모델이 바뀌었을 수 있기 때문이다.
  - 서버가 응답하지 않으면 실행하지 않고 오류를 낸다. 공식 백엔드로 대신 실행하지 않는다.
  - `localRun`(`LocalCLI.swift:531`)의 `execv` 부분을 함수로 나눠 함께 쓴다. `local run` 은 `LOCAL_KINDS` 네 종류와 Codex 를 맡으므로 그대로 둔다.
- 명령 복사 메뉴와 `profile <kind>` 는 남는다.
- `status` 는 두 값을 나눠 적는다: 선택한 백엔드(`selected`), 옵션 없이 실행한 `claude` 의 백엔드(`globalSelection`).
  `status --json` 의 `current` 는 지금처럼 전역 파일에서 읽은 값으로 두고 `selected` 를 추가한다.
  `local status --json` 은 `global` 을 그대로 두고 `selected` 를 추가한다. 필드 추가는 `schema_version` 을 올리지 않는다(`docs/04_omlx_codex_local_cli.md` 4.5.6).
- 앱은 `~/.zshrc` 를 쓰지 않는다. alias 는 README 와 `switch` 출력에 안내만 한다.

**대가.** 실행 중인 세션의 백엔드를 메뉴로 바꾸는 동작이 없어진다. 세션을 다시 시작해야 한다.
alias 를 등록하지 않은 사용자는 메뉴에서 고른 뒤에도 `claude` 가 자신의 전역 설정대로 실행된다. 첫 전환 때 메뉴와 `switch` 출력이 이것을 알린다.

## 5.5 hybrid

- 카드가 적은 `<AppSupport>/profiles/hybrid.mcp.json` 의 실제 경로는 `<AppSupport>/profiles/claude/hybrid.mcp.json` 이다.
  `writeProfileFile`(`Engine.swift:685`)이 이미 권한 0600 으로 쓰고 있으므로 새 파일을 만들지 않는다.
- 내용은 `.claude.json` 에 넣던 `console-credit` 항목과 같다: `command` 는 이 실행 파일, `args` 는 `mcp-server`, `env` 는 `mcpExtraEnv()`. 키 값은 없다.
- 명령의 옵션 순서를 `--mcp-config` 다음 `--settings` 로 바꾼다(5.3.3).
- `--strict-mcp-config` 는 붙이지 않는다. 붙이면 사용자가 등록한 다른 MCP 서버를 읽지 않는다.
- `uk run` 으로는 hybrid 를 쓸 수 없다. `mcpServers` 를 넣을 옵션을 전달하지 않기 때문이다.

## 5.6 이전 판이 남긴 전역 항목

**결정(2026-12-16): 안내 안.** 앱은 지우지 않고 `status` 와 메뉴에 남은 항목의 이름과 지우는 방법만 표시한다.
자동 · 명령 안은 채택하지 않았고 비교 기록으로 남긴다.

남을 수 있는 것은 `settings.json` 의 `env` 안 `MANAGED_KEYS` 11개(`Core.swift:22`), 앱이 쓴 `apiKeyHelper`, `.claude.json` 의 `mcpServers.console-credit` 이다.

**남았을 때의 영향.** 프로필로 실행한 세션에는 영향이 없다(5.3.1 의 2 · 4 · 6 · 7행, 5.3.3). 옵션 없이 실행한 `claude` 는 계속 이전 백엔드로 요청한다.

**앱이 확실히 판정할 수 있는 항목과 없는 항목.**

| 항목 | 앱이 썼는지 판정 |
|---|---|
| `apiKeyHelper` | 가능. `isManagedApiKeyHelper`(`SettingsEditor.swift:19`)가 명령 형식으로 판정한다 |
| `mcpServers.console-credit` | 가능. `isManagedMcpServerEntry`(`:31`)가 `args` 의 `mcp-server` 로 판정한다 |
| `env` 의 `ANTHROPIC_MODEL` 등 | **불가.** 사용자가 직접 적은 값과 형식이 같다 |

**이 Mac 의 상태.** 2026-12-16 에 실제 두 파일을 읽어 항목 이름만 확인했다. `MANAGED_KEYS` 0개, `apiKeyHelper` 없음, `console-credit` 없음.
이 Mac 에서는 지울 것이 없다. Mac mini 는 확인하지 않았다.

| 안 | 하는 일 | 대가 |
|---|---|---|
| 자동 | 새 판을 처음 실행할 때 앱이 두 파일을 한 번 고친다 | 전역 파일을 쓰는 코드가 남는다. `env` 의 사용자 값을 지울 수 있다. 고치는 순간 실행 중인 세션의 백엔드가 바뀐다(5.3.2) |
| 명령 | 사용자가 `claude-switch migrate` 를 실행하면 지울 항목을 보여 주고 확인을 받아 한 번 쓴다 | 사용자가 항목을 확인한다. 전역 파일을 쓰는 코드와 symlink · 권한 · 경합 처리가 남는다 |
| **안내 (채택)** | `status` 와 메뉴가 남은 항목의 이름과 지우는 방법을 표시한다. 앱은 쓰지 않는다 | 사용자가 `settings.json` 을 편집기로 고친다. `.claude.json` 은 명령 한 줄로 끝난다 |

**안내 안의 근거.** 전역 파일을 쓰는 함수가 0개가 되어 A2 의 채택 근거를 그대로 지키고, 사용자 값인지 앱이 판정할 수 없는 `env` 항목을 사용자가 판단한다.

표시 조건은 `env` 에 값이 있는 `MANAGED_KEYS`, 관리 `apiKeyHelper`, `console-credit` 가운데 하나라도 있는 것이다. 이름만 표시하고 값은 표시하지 않는다.
`env` 항목에는 사용자가 직접 적은 값일 수 있다고 함께 적는다.

안내 문구의 내용:

1. 새 판으로 바꾸기 전: 이전 판에서 `claude-switch switch official` 을 실행한다. 이전 판의 코드가 세 항목을 지우고 사용자의 원래 `apiKeyHelper` 를 되돌린다.
2. 이미 새 판이면: `claude mcp remove console-credit -s user` 를 실행하고(실측 종료 코드 0, 다른 서버는 남음), `settings.json` 에서 표시된 항목을 지운다.
   `config.json` 에 `savedApiKeyHelper` 가 있으면 그 값을 `apiKeyHelper` 에 다시 적는다.

`StoreConfig.savedApiKeyHelper` 는 읽기 필드로 남긴다. 필드를 지우면 `config.json` 을 다음에 저장할 때 사용자의 원래 값이 없어진다.
관리 `apiKeyHelper` 가 전역 파일에 없으면 이 값은 쓸 곳이 없으므로 안내하지 않는다.

**기존 백업.** `<AppSupport>/backups/` 는 앱이 지우지 않는다. 사용자의 이전 설정을 되돌릴 유일한 사본일 수 있기 때문이다.
전역 파일의 전체 사본이라 토큰이 있을 수 있으므로 README 와 `SECURITY.md` 에 경로와 지우는 명령을 적는다.
`restrictAppSupport`(`Core.swift:122`)의 `Paths.backups` 는 이 파일들의 권한을 0600 으로 유지하려고 남긴다.

## 5.7 지울 코드와 문서 목록

### 코드

| 파일 | 지울 것 | 바꿀 것 |
|---|---|---|
| `SettingsEditor.swift` | `withLock` · `listBackups` · `backupCurrent` · `apply` · `restore` · `setManagedMcpServer` · `SettingsFailure` | 읽기 함수만 남기고 `GlobalSettings.swift` 로 이름을 바꾼다 |
| `Store.swift` | `setSavedApiKeyHelper`. `savedApiKeyHelper()` 는 5.6 의 안내가 읽으므로 남긴다 | `StoreConfig` 에 `selected` 추가 |
| `Engine.swift` | `switchTo` · `switchToOMLX` 의 전역 쓰기, `SwitchResult.backup` | `selectBackend`, `rewriteCommands`(`:262`)의 안내 문구, `writeProfileFile` 의 옵션 순서, `status` 값 |
| `CLI.swift` | `backups` · `restore` | `switch` · `console clear` · `status` · `run` 추가 |
| `LocalCLI.swift` | 없음 | `selected` 추가, `execv` 부분을 함수로 분리 |
| `UIApp.swift` | 「백업 복원」 메뉴와 `doRestore` | 전환 항목의 동작과 결과 문구. 「settings.json 열기」 는 5.6 의 안내에 쓰므로 남긴다 |
| `Core.swift` | `Paths.lockFile` · `fileModeToKeep`, `STRINGS` 의 `menu.restore` · `ui.restored` · `switch.omlx.profile` | `state.newsession` · `switch.ok` · `cli.usage` |

`git grep` 결과 `SettingsFailure` 의 사용처는 `SettingsEditor.swift` · `Engine.swift` · `CLI.swift` · `UIApp.swift` 의 전역 쓰기 호출뿐이고, `SwitchResult.backup` 을 읽는 코드는 0곳이다.

### 시험 스크립트

| 파일 | 처리 |
|---|---|
| `tests/probe_apikeyhelper.py` | 지운다. 전역 `apiKeyHelper` 저장 · 되돌리기만 확인한다 |
| `tests/probe_file_modes.sh` 59–81줄 | `switch` · `restore` 로 전역 파일 권한을 보는 부분을 지운다 |
| `tests/test_console_e2e.py` 128–150 · 176–189 · 311–321줄 | 전역 파일 대신 프로필의 내용과 전역 파일 불변을 확인한다 |
| `tests/probe_settings_precedence.sh` · `probe_settings_reload.py` · `probe_cli_options.sh` | 이 카드가 만들었다. Claude Code 판이 바뀌면 다시 실행한다 |

### 문서

README 의 「Hybrid mode: what `console_analyze` sends」 와 `SECURITY.md` 의 「`console_analyze` input」 은 k43 이 새로 쓴 절이고 전역 파일 쓰기를 적지 않으므로 고치지 않는다.

| 파일 | 절 |
|---|---|
| `README.md` · `README.ko.md` | 첫 문단, 「What changes when you switch」, 「Session profile: one terminal, no global change」, 「oMLX」, 「Menu」, 「CLI」, 「Secrets」, 「Known limitations」, 「Tests」 를 고친다. 「Writing settings.json without losing anything」 은 지우고 5.2 의 표와 5.6 의 안내를 넣는다 |
| `SECURITY.md` | 「What the binary touches」 의 전역 파일 쓰기 줄과 잠금 파일 줄, 「Secret handling」 의 `settings.json` · 백업 줄, 「Things this app will not do」 에 「전역 파일을 쓰지 않는다」 추가 |
| `docs/02_design.md` | 2.1 · 2.2 · 2.3 · 2.5 · 2.5.1 · 2.8 · 2.9 를 고친다. 2.4 「Writing settings.json (as built)」 는 이 문서를 가리키는 한 줄로 바꾼다 |
| `docs/04_omlx_codex_local_cli.md` | 4.3.3 · 4.3.6 · 4.3.7 의 전역 전환 부분, 4.6 의 Switch 행, 4.5.2 에 `selected` 추가 |
| `TESTING.md` | 이미 실행한 기록(A · C · D · K · L · M)은 고치지 않는다. 재현 절차(G · I · J)에서 없어진 명령을 고치고 k45 의 실행 결과를 새 절로 적는다 |

## 5.8 키 값이 적히는 자리

프로필의 키 값은 `apiKeyHelper` 명령으로 대신한다. 지금 값이 그대로 적히는 자리는 다음 다섯 곳이다. 코드를 읽어 찾았고 실제 파일의 값은 읽지 않았다.

| 자리 | 조건 | A2 뒤 |
|---|---|---|
| `<AppSupport>/profiles/claude/lmstudio.json` 의 `ANTHROPIC_AUTH_TOKEN` | LM Studio 토큰을 저장했을 때(`sessionCredential`, `Engine.swift:159`) | 남는다. k46 이 없앤다 |
| `settings.json` 의 `ANTHROPIC_AUTH_TOKEN` | 위 조건에서 `switch lmstudio` | 새로 쓰지 않는다 |
| `<AppSupport>/backups/*.json` | 전환할 때의 `settings.json` 전체 사본 | 새로 쓰지 않는다. 기존 파일은 남는다 |
| `<AppSupport>/backups/mcp/*.bak` | hybrid 를 켜고 끌 때의 `.claude.json` 전체 사본 | 새로 쓰지 않는다. 기존 파일은 남는다 |
| `<AppSupport>/config.json` 의 `lmstudioToken` · `custom.token` | 토큰을 저장했을 때 | 남는다. k46 이 없앤다 |

console · omlx 프로필은 helper 명령만 적는다. strata · custom 은 키가 있으면 helper 명령, 없으면 자리 표시 값을 적는다.
`switch.jsonl` 은 이름에 `key` · `token` 이 있는 필드를 `maskSecret` 으로 가린다(`Core.swift:311`).

**k46 의 근거가 한 가지 더 있다.** `uk run` 은 `run.settings` 로 받은 파일을 `~/.claude/uhd-kanban/settings/` 에 복사하고 지우지 않는다.
프로필에 키 값이 있으면 그 폴더에도 사본이 남는다.

## 5.9 구현 확인 방법 (카드 k45)

확인 스크립트 `tests/probe_global_files_untouched.sh <폴더>` 를 만든다. 환경 변수 `CLAUDE_CONFIG_DIR` · `CLAUDE_SWITCH_APPSUPPORT_DIR` ·
`CLAUDE_SWITCH_OMLX_HOME` · `CODEX_HOME` · `CLAUDE_SWITCH_KEYCHAIN_FILE` · `CLAUDE_SWITCH_CONSOLE_BASE` · `CLAUDE_SWITCH_STRATA_INSTANCES` 를 모두 임시 폴더로 둔다.

| 확인 | 통과 조건 |
|---|---|
| 종류마다 `switch` · `profile` · `run`, 이어서 `console clear` | 전역 파일 두 개의 sha256 · 권한 · inode · mtime 이 실행 전과 같다 |
| 같은 실행 뒤의 폴더 | `.ccswitch.lock` 과 새 `backups/` 파일이 없다 |
| 전역 파일이 없는 폴더에서 같은 실행 | claude-switch 가 전역 파일을 만들지 않는다. `run` 은 `claude` 자신이 `.claude.json` 을 쓰므로 `PATH` 앞에 인자만 출력하는 대역 실행 파일을 둔다 |
| `run -- -p "say hi"` | 모의 서버가 고른 종류의 주소에서 요청 1건을 받는다 |
| hybrid 의 `run -- -p "say hi"` | 종료 코드 0, `console-credit` 이 시작한다 |
| `run -- --settings x` | 사용법 오류, `claude` 를 실행하지 않는다 |
| 이전 판 항목이 있는 전역 파일에서 `status` | 남은 항목의 이름을 표시하고 파일은 그대로다. 값은 출력하지 않는다 |
| 일부러 깨 보기 | `selectBackend` 에 전역 파일 쓰기 한 줄을 넣어 빌드하면 첫 확인이 실패한다. 확인한 뒤 되돌린다 |

## 5.10 확인하지 못한 것

- VS Code 확장의 `claudeProcessWrapper` 와 JetBrains 의 「Claude command」 로 실행한 세션.
- Claude desktop 앱이 전역 `apiKeyHelper` 를 쓰는지.
- `--settings` 파일을 고친 뒤 대화형 세션에서의 동작. 실측은 `-p` stream-json 세션이다.
- `claude --bg` 세션이 다시 시작할 때 프로필 파일의 새 내용을 읽는지. 문서는 옵션이 유지된다고만 적었다.
- Mac mini 의 전역 파일에 남은 항목.
