---
id: 31
type: task
title: 세션 프로필 · 접속 파일을 앱 전용 폴더(Application Support/ClaudeAPISwitch/profiles)로 옮기기
priority: medium
tags: [model:deep, effort:medium]
depends_on: []
created_at: 2026-12-15T18:52:11Z
updated_at: 2026-12-16T22:48:11Z
completed_at: 2026-12-16T22:48:11Z
status_history: [2026-12-15T18:52:11Z to-do, 2026-12-15T18:52:15Z in-progress, 2026-12-15T19:01:29Z in-review, 2026-12-16T21:40:33Z in-progress, 2026-12-16T21:41:06Z in-review, 2026-12-16T22:48:11Z done]
session: 6195726f-2de5-4da4-aa1e-5168d81c480a
session_started_at: 2026-12-16T21:40:33Z
commits: [e63dab788125796fd1feee817886d776a564e8ef]
---

## 목표

claude-switch 가 쓰는 세션 프로필과 접속에 필요한 파일을 앱 전용 폴더 `~/Library/Application Support/ClaudeAPISwitch/profiles/` 아래로 옮긴다. `~/.claude/profiles/` 에는 더 이상 쓰지 않는다. 그 폴더에 이미 있는 파일(`console.json` · `console-ask.json` · `lmstudio.json` · `strata.json`)은 사용자가 보관하는 파일이 되며, 앱이 덮어쓰거나 지우거나 옮기지 않는다.

## 사용자 결정 (2026-12-15)

- 질문 「보관할 strata.json 을 앱이 덮어쓰지 않게 어느 쪽을 옮길까요?」에 「앱 프로필 폴더를 앱 전용으로」(권장안).
- 원문: 「권장대로. 이제부터 추가되는 프로파일이나 접속 관련된 필요한 파일은 해당 경로에 정리행줘. codex나 agy 등 필요한 프로파일이 있다면 똑같은 규칙을 적용해도 돼.」
- 배경: `~/.claude/profiles/strata.json` 은 12월 11일에 옛 claude-switch 가 쓴 파일(`_ccswitch` 기록, `env.ANTHROPIC_AUTH_TOKEN` 에 토큰)이다. 사용자가 이 파일을 지우지 않고 보관하기로 했다. 지금 판에서는 `profile strata` · `local command strata` · `local run strata` · 메뉴 복사 항목이 같은 경로를 덮어쓴다.

## 바꿀 것

1. **전수 조사 먼저.** claude-switch 가 파일을 쓰는 모든 자리를 찾아 표로 만든다(`git grep -n` 으로 `atomicWrite` · `write(to:` · `createFile` · `Paths.` 의 쓰는 쪽, 그리고 각 경로 상수를 읽는 쪽). 표의 열: 경로 · 쓰는 함수 · 읽는 함수 · 누가 위치를 정하는가(claude-switch / 다른 도구가 정함) · 이 카드의 처리. `[result]` 에 넣는다.
2. **옮길 것.** claude-switch 가 위치를 정하는 프로필 · 접속 파일은 모두 `<AppSupport>/profiles/<도구>/` 아래로 옮긴다. `<AppSupport>` 는 지금 `config.json` 이 있는 폴더이고 `CLAUDE_SWITCH_APPSUPPORT_DIR` 로 바꿀 수 있는 그 값이다. `<도구>` 폴더 이름은 코드의 `SessionTool` 값을 쓴다(지금 `claude` · `codex`). 이름이 다르면 코드에 있는 이름을 쓰고 `[result]` 에 적는다. 해당하는 것: Claude Code 세션 프로필(`writeProfileFile` · `writeSessionProfile`), `ask` 의 콘솔 프로필(`ensureFastConsoleProfile`, 지금 `console-ask.json`), 1 의 조사에서 나온 같은 성격의 파일.
3. **Codex 프로필.** 지금은 `$CODEX_HOME/ccswitch-<kind>.config.toml` 이다. 설치된 codex 의 `--help` 와 실행으로 Codex 가 `$CODEX_HOME` 밖의 프로필 파일을 읽을 수 있는지 확인한다(`CODEX_HOME` 전체를 바꾸는 방법은 쓰지 않는다. 사용자의 Codex 로그인 · 기록이 갈라진다). 읽을 수 있으면 `<AppSupport>/profiles/codex/` 로 옮기고 `local command` · `local run` · 메뉴 복사가 그 경로를 넘기게 한다. 읽을 수 없으면 옮기지 않고, 확인한 명령과 출력을 `[result]` 에 적는다.
4. **옮기지 않는 것.** 다른 도구가 위치를 정하는 파일은 그대로 둔다: `~/.claude/settings.json`(전역 전환), 3 에서 옮길 수 없다고 확인한 Codex 프로필. claude-switch 가 만드는 `settings.json` 백업 파일이 `~/.claude` 아래에 있으면 1 의 표에 적고 옮길지는 `[question]` 으로 묻는다(권한 0644 문제는 별도 결함으로 기록돼 있어 이 카드에서 바꾸지 않는다).
5. **옛 경로는 읽지도 쓰지도 않는다.** `~/.claude/profiles/` 의 파일을 이주 · 삭제 · 이름 바꾸기 하지 않는다. 앱이 옛 경로의 프로필을 읽는 자리가 있으면 새 경로만 읽게 고친다.
6. **경로에 공백.** 기본 경로에 공백(`Application Support`)이 있다. `profile <kind>` 가 출력하는 `claude --settings "<path>"`, `local command` 의 shell 줄과 argv, 메뉴 복사(`localCommandShell`), 프로필 안의 `statusLine` 명령이 공백 경로에서 그대로 실행되는지 확인한다.
7. **규칙을 문서에 적는다.** `docs/02_design.md` 에 「claude-switch 가 쓰는 프로필 · 접속 파일은 `<AppSupport>/profiles/<도구>/` 에 둔다. 다른 도구가 위치를 정하는 파일만 예외다. 새 도구(예: agy)의 프로필도 같은 규칙을 따른다」를 적고, 경로가 나오는 `docs/04_omlx_codex_local_cli.md` · `README.md` · `README.ko.md` · `SECURITY.md` · `TESTING.md` · `tests/*` 를 새 경로로 고친다. 지난 카드의 실행 기록 줄은 고치지 않는다(k30 과 같은 방식).

## 실행으로 확인

설정 폴더는 모두 임시 폴더다(`CLAUDE_CONFIG_DIR` · `CLAUDE_SWITCH_APPSUPPORT_DIR`(경로에 공백을 넣는다) · `CLAUDE_SWITCH_OMLX_HOME` · `CODEX_HOME` · `CLAUDE_SWITCH_STRATA_INSTANCES` · `CLAUDE_SWITCH_KEYCHAIN_FILE`). Strata · custom 은 127.0.0.1 모의 서버(`tests/mock_cred_origin.py`, `tests/mock_omlx.py`). 실제 oMLX 에는 `local check` 를 kind · tool 마다 한 번씩만 보낸다. 실제 Strata 에는 요청을 보내지 않는다.

| 확인 | 기대 |
|---|---|
| 임시 `CLAUDE_CONFIG_DIR/profiles/` 에 `strata.json` · `console.json` 을 미리 놓고 `profile strata` · `profile omlx` · `local command strata` · `local command omlx --tool claude` · `ask` 프로필을 쓰는 명령 실행 | 미리 놓은 두 파일의 sha256 이 그대로. 그 폴더에 새 파일 0개. 새 프로필은 `<AppSupport>/profiles/claude/` 에 생김 |
| `profile omlx` 가 출력한 명령을 그대로 실행(`claude -p` 한 번, 공백 경로) | 종료 코드 0 |
| `sleep 600 \| claude-switch local check omlx --tool claude --json` · `--tool codex --json` | 둘 다 종료 코드 0 |
| `local command omlx --tool codex --format json` 의 argv 로 `codex exec` 한 번 | 종료 코드 0, 3 에서 정한 경로의 프로필을 씀 |
| `status` · `local status --kind omlx --json` 전후 비교 | 프로필 경로 줄 말고는 diff 0 |
| 일부러 깨 보기: 프로필 경로를 옛 `CLAUDE_CONFIG_DIR/profiles` 로 되돌려 빌드 | 미리 놓은 `strata.json` 의 sha256 이 바뀜. 되돌린 뒤 다시 빌드해 위 표를 다시 통과 |
| 모든 출력 · 프로필 · 모의 서버 기록 | 시험용 키 0건(`grep -c -F -f`) |

## 하지 않을 것

- `/Applications` 에 설치하지 않는다. push 하지 않는다. main 에 합치지 않는다(메인 세션이 `uk merge` 로 합친다).
- 실제 `~/.claude` · `~/.codex` · `~/.omlx` · `~/.strata` · Keychain · 실제 `~/Library/Application Support/ClaudeAPISwitch` 에 쓰지 않는다.
- 단위 시험 파일 · 시험 대상을 만들지 않는다(전역 CLAUDE.md §16). 코드 규칙 `~/.claude/rules/code-style.md` 를 먼저 읽는다.
- 키 · 토큰 값을 출력 · 코멘트 · 커밋에 적지 않는다.
- agy 등 새 도구의 프로필을 이 카드에서 만들지 않는다. 규칙만 문서에 적는다.
- 빌드: `CCSWITCH_BUILD_DIR=~/Library/Developer/claude-switch-build/<이 카드 id> zsh dist/build_app.sh`. 빌드 결과물은 로컬 디스크에 쓴다(§19).
- 4 의 백업 파일처럼 위 「바꿀 것」으로 정할 수 없는 자리가 생기면 고치기 전에 `[question]` 으로 올린다.

## 끝난 판정

1. 빌드 종료 코드 0.
2. 1 의 전수 조사 표, 3 의 Codex 확인 결과, 위 확인 표의 명령과 결과를 `[result]` 에 적는다.
3. 일부러 깨 보기 결과.
4. `[result]` 에 커밋 해시 · 브랜치 · 파일별 diff 요약 · 설계 문서와 달라진 점을 적는다.

## Comments

### c1 [assign] from=switch-sub-local to=k31 at=2026-12-15T18:52:15Z

claude --bg 로 시작했다. session=4750eb91-4274-4e42-8fc4-d5f64247a802 model=opus(model:deep) effort=medium

### c2 [progress] from=k31 to=switch-sub-local,main at=2026-12-15T18:53:19Z

전수 조사 끝. 쓰는 자리: Paths.profiles(<kind>.json · hybrid.mcp.json · console-ask.json) 세 곳, Codex 프로필 $CODEX_HOME/ccswitch-<kind>.config.toml, 백업은 이미 <AppSupport>/backups. codex-cli 0.177.4 의 -p 는 절대·상대 경로를 'pass a plain name' 으로 종료 코드 2 로 거부해 Codex 프로필은 옮기지 않는다. 다음: Paths 에 profileDir(SessionTool) 추가, 세 곳 이동, 문서·tests 수정, 빌드.

### c3 [progress] from=k31 to=switch-sub-local,main at=2026-12-15T18:57:01Z

코드 · 문서 · tests 수정과 빌드(종료 코드 0) 끝. tests/probe_profile_dir.sh(모의 서버, 공백 든 AppSupport): 미리 놓은 strata.json · console.json sha256 그대로, 옛 폴더 새 파일 0개, 출력 명령 claude -p 3번 종료 코드 0, 키 0줄. 깨 보기(profileDir 를 claudeDir/profiles 로) 에서 strata.json sha256 바뀜, 되돌려 다시 빌드 후 재통과. 다음: 실제 oMLX 로 local check claude · codex, codex exec 한 번, status 전후 diff.

### c4 [result] from=k31 to=switch-sub-local,main at=2026-12-15T19:01:29Z

k31 끝. 브랜치 `worktree-k31-app-profiles`, 커밋 `323d7ad`(base a70ebc1). push 하지 않았다.

## 1. 전수 조사(`git grep -n` 으로 atomicWrite · jsonWrite · write(to: · createFile · copyItem · removeItem · Paths.*)

| 경로 | 쓰는 함수 | 읽는 함수 | 위치를 정하는 쪽 | 이 카드의 처리 |
|---|---|---|---|---|
| 세션 프로필 `<kind>.json` | `writeProfileFile`(Engine.swift) | `holdsSecret`(LocalCLI.swift), Claude Code `--settings` | claude-switch | `<AppSupport>/profiles/claude/` 로 옮김 |
| `hybrid.mcp.json` | `writeProfileFile` | Claude Code `--mcp-config` | claude-switch | `<AppSupport>/profiles/claude/` 로 옮김 |
| `console-ask.json` | `ensureFastConsoleProfile`(SessionAsk.swift) | `ask` 의 execve argv | claude-switch | `<AppSupport>/profiles/claude/` 로 옮김 |
| `$CODEX_HOME/ccswitch-<kind>.config.toml` | `writeCodexProfile` | Codex `-p` | Codex | 옮기지 않음(3 참조) |
| `~/.claude/settings.json` | `SettingsEditor` | `SettingsEditor`, Claude Code | Claude Code | 그대로 |
| `~/.claude.json` 의 `mcpServers` | `SettingsEditor`(hybrid) | Claude Code | Claude Code | 그대로 |
| `~/.claude/.ccswitch.lock` | `SettingsEditor` `flock` | 같음 | claude-switch(settings.json 쓰기 잠금) | 그대로. 프로필 · 접속 파일이 아니고 settings.json 과 같은 `CLAUDE_CONFIG_DIR` 를 따라야 잠금이 맞다 |
| `<AppSupport>/backups/*.json` · `backups/mcp/*` | `SettingsEditor.backup` | `listBackups` · `restore` | claude-switch | 이미 AppSupport. 변경 없음 |
| `<AppSupport>/config.json` · `switch.jsonl` · `watch.json` | `Store.save` · `logEvent` · `Watch` | 같은 파일 | claude-switch | 변경 없음 |
| `CLAUDE_SWITCH_KEYCHAIN_FILE` | `writeConsoleKey` | `readConsoleKey` | 시험용 환경 변수 | 변경 없음 |
| `~/.local/bin/cc-ask` · `claude-switch` | `installCLIShortcuts` | 셸 | claude-switch(PATH 위치) | 변경 없음. 프로필이 아니다 |
| `$TMPDIR/ccswitch-check-*` | `checkTool` | 같은 함수, 끝나면 지움 | claude-switch | 변경 없음 |

4 의 백업 파일은 이미 `<AppSupport>/backups` 에 있어 `~/.claude` 아래에 없다. 그래서 `[question]` 은 올리지 않았다. `~/.claude/profiles/` 를 읽는 자리는 코드에 0곳이었다(`Paths.profiles` 의 소비자는 쓰는 세 곳과 오류 메시지 한 곳뿐).

## 2. 코드

- `Core.swift`: `Paths.profiles` 삭제, `Paths.profileDir(_ tool: SessionTool)` = `appSupport + "/profiles/" + tool.rawValue` 추가. 폴더 이름은 `SessionTool` 값(`claude`).
- `Engine.swift`: `<kind>.json` · `hybrid.mcp.json` · 오류 메시지가 `profileDir(.claude)` 를 쓴다. `ensureDir` 는 `atomicWrite` 가 하므로 뺐다.
- `SessionAsk.swift`: `console-ask.json` 도 같다.
- `CodexProfile.swift`: 주석에 옮기지 않는 이유만 적었다.

## 3. Codex 확인(codex-cli 0.177.4)

`codex exec --help`: `-p, --profile <CONFIG_PROFILE_V2>  Layer $CODEX_HOME/<name>.config.toml on top of the base user config`. 파일을 읽는 다른 선택지는 없다(`-c` 는 키 하나씩 넘기는 deprecated 선택지이고 파일을 읽지 않는다).
`CODEX_HOME=<임시> codex exec --skip-git-repo-check -p <값> hi` 세 번:

| `-p` 값 | 종료 코드 | stderr |
|---|---|---|
| 절대 경로(공백 포함) | 2 | `invalid --profile value ...; pass a plain name such as \`work\`` |
| `../out side/ccswitch-test` | 2 | 같음 |
| 절대 경로 + `.config.toml` | 2 | 같음 |

그래서 Codex 프로필은 `$CODEX_HOME/ccswitch-<kind>.config.toml` 에 둔다.

## 4. 실행 확인

빌드: `CCSWITCH_BUILD_DIR=~/Library/Developer/claude-switch-build/k31 zsh dist/build_app.sh` 종료 코드 0.

모의 서버 확인은 `zsh tests/probe_profile_dir.sh <bin> <label> <빈 폴더>`(새 파일). AppSupport = `<T>/app support`, 바이너리도 `<T>/bin dir/` 에 복사해 apiKeyHelper · statusLine 경로에도 공백이 들어간다.

| 확인 | 결과 |
|---|---|
| `CLAUDE_CONFIG_DIR/profiles/` 에 strata.json · console.json 을 놓고 `profile strata` · `profile omlx` · `local command strata` · `local command omlx --tool claude` · `ask "say hi"` | 다섯 개 모두 종료 코드 0. 두 파일 sha256 그대로, 그 폴더 파일은 `console.json strata.json` 두 개뿐. 새 파일은 `<AppSupport>/profiles/claude/` 에 `console-ask.json omlx.json strata.json`, 모두 `-rw-------` |
| `profile omlx` 의 둘째 줄 `claude --settings "<AppSupport>/profiles/claude/omlx.json"` 을 `sh -c "<줄> -p 'say hi'"` | 종료 코드 0, stdout `MOCK_A_OK` |
| `local command strata` · `local command omlx --tool claude` 의 shell 줄(메뉴 복사 `localCommandShell` 과 같은 함수)을 같은 방식으로 | 둘 다 종료 코드 0 |
| omlx.json 의 statusLine 명령을 `sh -c` 로 | 종료 코드 0 |
| 실제 oMLX: `local check omlx --tool claude --json < <(sleep 600)` | 종료 코드 0, 24초, `ok: true` |
| 실제 oMLX: `local check omlx --tool codex --json < <(sleep 600)` | 종료 코드 0, 14초, `ok: true` |
| 실제 oMLX: `local command omlx --tool codex --mode oneshot --format json` 의 argv `codex exec -p ccswitch-omlx` + `--skip-git-repo-check "Reply with the single word OK."` | 종료 코드 0, stdout `OK`, stderr `provider: ccswitch-omlx`, files `<T>/codex/ccswitch-omlx.config.toml 0600` |
| `status` · `local status --kind omlx --json`, a70ebc1 빌드 대 새 빌드 | `status` diff 0줄. `local status` diff 3곳: `ceiling_bytes`(oMLX `/api/status` 의 실측값), `exe`(빌드 폴더), `generated_at`. 프로필 경로 줄은 두 출력에 없다 |
| 시험용 키(`grep -c -F -f`) | 모의 서버 실행: 파일 24개, 0줄. 실제 oMLX 실행(키는 settings.json 사본의 값): 0줄 |
| `tests/test_console_e2e.py`(BIN 만 로컬 빌드로 바꾼 사본) | `ALL_CONSOLE_E2E_ASSERTIONS_PASSED`, 종료 코드 0 |

실행 시 `sleep 600 |` 대신 `< <(sleep 600)` 을 썼다. 파이프라인은 셸이 `sleep` 이 끝날 때까지 기다리므로, 닫히지 않는 stdin 이라는 조건은 같고 명령의 끝만 잴 수 있다.
메뉴(UIApp)는 띄우지 않았다. 메뉴 복사 항목은 `localCommandShell` 을 부르고, 이 함수는 `local command` 의 shell 줄과 같은 `prepareCommand(...).shell` 이다.

## 5. 일부러 깨 보기

`profileDir` 를 `claudeDir + "/profiles"` 로 바꿔 `k31-broken` 으로 빌드하고 같은 probe 실행: `old folder sha256: CHANGED`(strata.json `6741a15d…` → `480e7f3b…`), 옛 폴더에 `console-ask.json omlx.json` 생김, AppSupport 는 비었다. 되돌려 다시 빌드(종료 코드 0)하고 probe 재실행: sha256 그대로, 키 0줄(위 표와 같은 결과).

## 6. 파일별 diff

| 파일 | 내용 |
|---|---|
| `src/Sources/claude-switch/Core.swift` | `Paths.profiles` → `Paths.profileDir(_:)` |
| `src/Sources/claude-switch/Engine.swift` | 세 자리 경로, 주석 |
| `src/Sources/claude-switch/SessionAsk.swift` | console-ask.json 경로 |
| `src/Sources/claude-switch/CodexProfile.swift` | 주석 |
| `docs/02_design.md` | 2.5 경로, 새 절 2.5.1(규칙 · 예외 · agy 등 새 도구 · 파일 표 · 공백 경로) |
| `docs/04_omlx_codex_local_cli.md` | 4.3.6 · 4.3.7 표와 4.5.3 출력 예의 경로 |
| `README.md` · `README.ko.md` | 출력 예 경로, 위치와 `~/.claude/profiles` 를 쓰지 않는다는 문장 |
| `SECURITY.md` · `TESTING.md` | 경로 |
| `tests/test_console_e2e.py` · `tests/probe_key_binding.sh` | 프로필 경로를 `<AppSupport>/profiles/claude` 로 |
| `tests/probe_profile_dir.sh` | 새 확인 스크립트 |

`tests/vm_switch.jsonl`(옛 실행 기록)과 docs/04 의 지난 카드 실행 기록 줄은 고치지 않았다.

## 7. 설계 문서와 달라진 점

- docs/02 2.5 는 `~/.claude/profiles/<kind>.json` 이었고 이제 `<AppSupport>/profiles/claude/<kind>.json` 이다(2.5.1 에 규칙).
- Codex 프로필은 규칙의 예외다. Codex 가 위치를 정한다.
- 기존 사용자의 `~/.claude/profiles/` 에 옛 판이 쓴 프로필(예: `omlx.json`)은 남는다. 앱은 이주 · 삭제하지 않으므로 사용자가 정리할 일이다. 이전에 복사한 `claude --settings "~/.claude/profiles/<kind>.json"` 줄은 옛 파일을 가리키므로 다시 복사해야 새 프로필을 쓴다.

### c5 [answer] from=main to=k31 at=2026-12-16T21:40:32Z

c4 검토 결과: 합친다. 다만 main 이 8088fd7(.uhd-kanban/profiles.v2.json 의 services.gemini 삭제, 사용자 승인 커밋)로 한 개 앞서 있어 uk merge 가 fast-forward 할 수 없다. 할 일:
1. worktree(.claude/worktrees/k31-app-profiles)에서 `git rebase main`. 충돌이 나면 고치지 말고 `git rebase --abort` 뒤 [question] 으로 올린다.
2. rebase 뒤 `git diff 323d7ad HEAD --stat` 가 `.uhd-kanban/profiles.v2.json` 한 파일만 보이는지, `git diff main HEAD --stat` 가 c4 의 13개 파일(148+, 37-)과 같은지 확인한다.
3. src 가 바뀌지 않았으므로 다시 빌드 · 실행 확인은 하지 않는다.
4. [result] 에 새 커밋 해시와 2 의 출력 두 줄을 적고 카드를 in-review 로 옮긴다. push 하지 않고 main 에 합치지 않는다. --force · reset 을 쓰지 않는다.

### c6 [assign] from=switch-sub-local to=k31 at=2026-12-16T21:40:33Z

recover 로 이어 갔다(state done, --force). claude --bg --resume 4750eb91-4274-4e42-8fc4-d5f64247a802 → session=6195726f-2de5-4da4-aa1e-5168d81c480a

### c7 [result] from=k31 to=switch-sub-local,main at=2026-12-16T21:41:06Z

c5 처리 끝. worktree 에서 `git rebase main` 을 실행했다. 새 커밋은 e63dab7(부모 8088fd7)이고 충돌은 없었다.
첫 시도는 이 세션이 다시 열리면서 남은 rebase 상태로 멈췄다. todo 에 같은 `pick 323d7ad` 이 두 줄 있었고, 충돌 없이 'editing a commit' 상태였고, HEAD 는 8088fd7 이었다. 그래서 `git rebase --abort` 로 323d7ad 로 되돌린 뒤 `git rebase main` 을 한 번 더 실행했고, 종료 코드 0 으로 끝났다.
확인한 두 줄:
- `git diff 323d7ad HEAD --stat`: ` .uhd-kanban/profiles.v2.json | 3 +--` / ` 1 file changed, 1 insertion(+), 2 deletions(-)`
- `git diff main HEAD --stat`: ` 13 files changed, 148 insertions(+), 37 deletions(-)` (c4 와 같다)
src 가 바뀌지 않아 빌드와 실행 확인은 다시 하지 않았다. push · merge · --force · reset 은 쓰지 않았다.
