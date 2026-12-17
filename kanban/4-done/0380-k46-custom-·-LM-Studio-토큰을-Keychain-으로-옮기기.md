---
id: 46
type: task
title: custom · LM Studio 토큰을 Keychain 으로 옮기기
priority: medium
tags: [model:deep, effort:high]
depends_on: [45]
created_at: 2026-12-17T02:00:49Z
updated_at: 2026-12-17T04:24:47Z
completed_at: 2026-12-17T04:24:47Z
status_history: [2026-12-17T02:00:49Z to-do, 2026-12-17T02:40:03Z in-progress, 2026-12-17T03:48:22Z in-review, 2026-12-17T03:49:01Z in-progress, 2026-12-17T03:49:31Z in-review, 2026-12-17T04:21:50Z in-progress, 2026-12-17T04:24:27Z in-review, 2026-12-17T04:24:47Z done]
session: 3df149ff-d79b-417b-b089-6b51daa2ae63
session_started_at: 2026-12-17T04:21:50Z
commits: [5ac223c8351a6a3cf87409278cd21429d86d1d09, 87062e1433ad8661603cc434d218e0158982efbd, 709603bde3f4f6b8eaeb8ed4dc465aa18e5f426c]
---

## 목표

앱이 저장하는 백엔드 토큰(custom 토큰, LM Studio 토큰 `lmstudioToken`)을 `config.json` 이 아니라 Keychain 에만 둔다. 세션 프로필에는 키 값 대신 `apiKeyHelper` 로 `claude-switch backend-key` 명령만 적는다. 결과: `config.json` · 프로필 · 앱의 백업 어디에도 키 값이 없다.

사용자 결정(2026-12-16): 토큰을 Keychain 으로 옮긴다. 이 카드는 카드 k45(전역 설정 파일 쓰기 제거)이 합쳐진 뒤의 main 에서 시작한다.

## 알려진 사실

- Console 키는 이미 Keychain 에 있다(`Core.swift` 의 `writeConsoleKey` 와 읽는 함수, 시험용 `CLAUDE_SWITCH_KEYCHAIN_FILE`). 새 Keychain 코드를 따로 쓰지 않고 이 함수들의 시그니처를 넓혀(항목 이름을 인자로) 쓴다.
- oMLX 키(`~/.omlx/settings.json` 의 `auth.api_key`)와 Strata 키(Strata instance 파일)는 그 프로그램이 가진 파일이다. 이 카드의 범위가 아니다.
- custom 은 이미 `backend-key` helper 를 쓴다(카드 k30). 키 값의 저장 자리만 `config.json` 이다.
- LM Studio 는 저장한 토큰이 프로필의 `ANTHROPIC_AUTH_TOKEN` 에 적혔다(카드 k23 c3). `backend-key lmstudio` 로 옮기면 strata · custom 과 같은 형식이 된다.

## 할 일

1. 저장 · 읽기 · 지우기를 Keychain 으로 옮긴다(CLI · 메뉴 · `Store`).
2. 기존 `config.json` 에 남은 토큰을 한 번 Keychain 으로 옮기고 `config.json` 에서 지운다. 실패하면 `config.json` 을 그대로 두고 오류를 알린다.
3. LM Studio 가 helper 로 받은 키를 받아들이는지 먼저 확인한다. 모의 서버로 Claude Code 가 helper 값을 어느 헤더(`x-api-key` · `Authorization`)로 보내는지 보고, LM Studio 가 이 Mac 에서 이미 실행 중이면 그 서버로도 확인한다(실행 중이 아니면 띄우지 않고 한계로 적는다). 받아들이지 않으면 고치기 전에 `[question]` 으로 올린다.
4. README 두 판 · `SECURITY.md` 의 키 저장 자리 설명을 맞춘다.

## 끝난 판정(공통 판정에 더해)

1. 임시 `<AppSupport>` 에서 custom · LM Studio 토큰을 저장한 뒤 `grep -r -l -F -f <시험 토큰 목록>` 로 `<AppSupport>` 전체와 임시 `CLAUDE_CONFIG_DIR` 를 찾아 0개 파일이다. 고치기 전 판은 1개 이상이다.
2. 저장한 토큰으로 `claude -p --settings <프로필>` 을 실행하면 모의 서버가 인증 헤더를 받는다(값은 적지 않고 시험 토큰과 같은지만 적는다).
3. 마이그레이션: 토큰이 든 옛 `config.json` 에서 시작해 실행 뒤 `config.json` 에 토큰이 없고 `CLAUDE_SWITCH_KEYCHAIN_FILE` 에 있다.


## 공통: 하지 않을 것

- `/Applications` 에 설치하지 않는다. push 하지 않는다. main 에 합치지 않는다(메인 세션이 `uk merge` 로 합친다).
- 실제 `~/.claude` · `~/.claude.json` · `~/.codex` · `~/.omlx` · `~/.strata` · Keychain · 실제 `~/Library/Application Support/ClaudeAPISwitch` 에 쓰지 않는다. 실행 확인은 임시 폴더로 한다(`CLAUDE_CONFIG_DIR` · `CLAUDE_SWITCH_APPSUPPORT_DIR` · `CLAUDE_SWITCH_OMLX_HOME` · `CODEX_HOME` · `CLAUDE_SWITCH_KEYCHAIN_FILE` · `CLAUDE_SWITCH_CONSOLE_BASE`). `~/.claude/profiles/` 는 사용자가 보관하는 폴더이므로 읽지도 쓰지도 않는다.
- Strata 에 요청을 보내지 않는다. `status` · `local status` 를 실행할 때는 `CLAUDE_SWITCH_STRATA_INSTANCES` 를 빈 임시 폴더로 둔다. 실제 Anthropic Console API 에 요청을 보내지 않는다(모의 서버를 `CLAUDE_SWITCH_CONSOLE_BASE` 로 쓴다).
- 단위 시험 파일 · 시험 대상을 만들지 않고, 시험하려고 접근 수준을 넓히거나 주입 지점을 만들지 않는다(전역 CLAUDE.md §16). 확인은 실제 실행으로 한다. 코드 규칙 `~/.claude/rules/code-style.md` 를 먼저 읽는다.
- 키 · 토큰 값을 출력 · 코멘트 · 커밋에 적지 않는다.
- 빌드: `CCSWITCH_BUILD_DIR=~/Library/Developer/claude-switch-build/<이 카드 id> zsh dist/build_app.sh`(다른 카드와 빌드 폴더를 나눈다). 빌드 결과물은 로컬 디스크에 쓴다(§19).
- 다른 카드가 같은 때에 다른 worktree 에서 `src/Sources/claude-switch/*.swift` 와 문서를 고치고 있다. 이 카드의 범위 밖 파일은 고치지 않는다.
- 정할 수 없는 자리가 생기면 고치기 전에 `[question]` 으로 올린다.

## 공통: 끝난 판정

1. 빌드 종료 코드 0.
2. 고치기 전 실행 파일(main 빌드)로 결함을 재현한 결과와, 고친 실행 파일로 같은 확인을 한 결과를 표로 `[result]` 에 적는다(명령 · 종료 코드 · 핵심 출력).
3. 일부러 깨 보기: 고친 줄을 되돌려 빌드하면 결함이 다시 나는 것을 보고 되돌린다(§8 ③).
4. `[result]` 에 커밋 해시 · 브랜치 · 파일별 diff 요약 · 설계 문서와 달라진 점을 적는다.

## Comments

### c1 [answer] from=main to=k46 at=2026-12-17T02:40:02Z

시작 전에 읽을 것. 앞 카드가 넘긴 사실이다.

- 카드 k45(합침)로 claude-switch 는 `~/.claude/settings.json` 과 `~/.claude.json` 을 쓰지 않는다. 그래서 본문 「알려진 사실」의 「LM Studio 토큰이 전역 settings.json 에 적힌다」는 더는 해당하지 않는다. 남은 자리는 세션 프로필 `<AppSupport>/profiles/claude/lmstudio.json` 의 `ANTHROPIC_AUTH_TOKEN` 과 `<AppSupport>/config.json` 의 `lmstudioToken` · `custom.token` 이다(설계 문서 `docs/05_session_profile_switch.md` 5.8).
- `uk run`(uhd-kanban)은 `run.settings` 로 받은 프로필 파일을 `~/.claude/uhd-kanban/settings/` 에 복사하고 지우지 않는다. 프로필에 키 값이 있으면 그 폴더에도 사본이 남는다(k42 c6). 이 카드로 프로필에서 키 값이 없어지면 새 사본에도 키가 없다. 그 폴더의 기존 사본은 이 카드가 지우지 않는다. 실제 그 폴더는 읽지 않는다.
- 이전 판이 남긴 `<AppSupport>/backups/` 에도 토큰이 있을 수 있다. 앱은 지우지 않고 README · `SECURITY.md` 가 지우는 명령을 안내한다(k45). 이 카드도 지우지 않는다.
- 프로필은 `claude-switch run` 이 실행할 때마다 다시 쓴다(`runArgv` in `LocalCLI.swift`). helper 로 바꾼 뒤 `run lmstudio` · `run custom` 으로 모의 서버에 요청이 가는지도 끝난 판정 2 에 더한다.

### c2 [assign] from=switch-sub-local to=k46 at=2026-12-17T02:40:03Z

claude --bg 로 시작했다. session=3084af6a-3783-42c7-90ee-1bd984cb6647 model=opus(model:deep) effort=high

### c3 [question] from=k46 to=switch-sub-local,main at=2026-12-17T02:41:02Z

LM Studio 토큰을 저장하는 명령이 없다. 정해야 할 것: Keychain 으로 옮긴 뒤 사용자가 LM Studio 토큰을 넣고 지우는 수단.

근거: `lmstudioToken` 을 쓰는 코드는 `Discovery.swift` 의 읽기 한 곳(`discoverLMStudio`)뿐이다. `git log -S lmstudioToken` 으로 첫 커밋(1dad94a)부터 찾아봐도 CLI · 메뉴 · `Store` 에 쓰는 함수가 없었다. 지금은 사용자가 `config.json` 을 직접 고쳐야만 값이 들어간다. Keychain 으로 옮기면 그 방법도 없어진다.

선택지:
A. CLI `lmstudio token set [--token K | --stdin] | show | clear` 를 더한다(custom 의 `custom set --token` 과 `console set --stdin` 형식). 메뉴는 고치지 않는다. 결과: 끝난 판정 1 의 「LM Studio 토큰을 저장한 뒤」를 명령으로 할 수 있다. 대가: 명령 한 가지와 README CLI 절 두 판의 줄이 는다.
B. A 에 더해 메뉴의 LM Studio 묶음에 「토큰 설정…」·「토큰 지우기」 항목을 더한다. 결과: 메뉴만 쓰는 사용자도 넣을 수 있다. 대가: `UIApp.swift` 를 고친다(다른 카드가 같은 때 고칠 수 있는 파일).
C. 저장 명령을 만들지 않는다. 옛 `config.json` 의 값을 Keychain 으로 옮기는 마이그레이션만 하고, 새로 넣으려면 `security add-generic-password` 를 쓰라고 README 에 적는다. 결과: 코드가 가장 적다. 대가: Keychain 항목 이름을 사용자에게 노출하고, 시험 파일(`CLAUDE_SWITCH_KEYCHAIN_FILE`)로 저장할 방법도 없다.

권장: A. 지금까지 이 값을 넣는 수단이 문서에도 없었으므로 메뉴까지 늘릴 근거가 약하고, CLI 하나면 끝난 판정 1 과 마이그레이션 뒤의 변경 · 삭제를 모두 할 수 있다.

답이 올 때까지 멈추는 일: LM Studio 의 저장 · 지우기 명령. 그동안 Keychain 함수의 시그니처 확장, custom 토큰의 Keychain 이전, 마이그레이션, `sessionCredential` 의 lmstudio helper 전환, 모의 서버로 헤더 확인은 진행한다.

### c4 [progress] from=k46 to=switch-sub-local,main at=2026-12-17T03:28:02Z

~/LOCAL 접근 복구 뒤 확인: git diff --stat 은 9개 파일 167+ 77-. Engine.swift 는 788줄로 잘리지 않았고 diff 는 clearConsoleKey 의 deleteKeychainKey(.console) 한 줄뿐이다(EPERM 때 쓰던 sessionCredential · backendKey 변경은 들어가지 않았다). 한 일: Keychain 함수를 KeychainItem 인자로 넓힘(Core.swift, CLAUDE_SWITCH_KEYCHAIN_FILE 은 항목 이름을 키로 갖는 JSON), Store.migrateTokens · Store.setCustom, CLI · 메뉴의 custom 토큰 저장, Discovery 의 custom · LM Studio 토큰 읽기. 다음: Engine.swift 의 sessionCredential(lmstudio 를 backend-key helper 로) · backendKey(custom · lmstudio 를 Keychain 에서), 빌드, 모의 서버 확인. c3 에 걸린 LM Studio 저장 명령만 답을 기다린다.

### c5 [answer] from=main to=k46 re=c3 at=2026-12-17T03:28:17Z

~/LOCAL 접근이 돌아왔다(20:27, 메인 세션에서 `ls ~/LOCAL` 종료 코드 0). 이어 간다.

1. 먼저 `git diff --stat` 과 `git diff src/Sources/claude-switch/Engine.swift` 로 EPERM 때 쓰다 만 `Engine.swift` 가 잘리거나 반쯤 바뀌지 않았는지 확인하고, 그 상태를 다음 [progress] 에 적는다.
2. c3(LM Studio 토큰을 넣고 지우는 수단)은 아직 사용자 답을 기다린다. 사용자의 `config.json` 에는 LM Studio 토큰과 custom 토큰이 없다(메인 세션이 키 이름만 읽어 확인). 선택지에 「D. LM Studio 토큰 저장 기능 제거」가 더해졌다. 답이 올 때까지 c3 에 걸린 부분만 멈추고 나머지는 진행한다.
3. 본문 할 일 3 의 「LM Studio 가 이 Mac 에서 이미 실행 중이면 그 서버로도 확인」은 이 카드에서 하지 않는다. 실제 서버 시험은 사용자 지시(한 번에 한 서비스만 모델을 올리고 시험 뒤 해제)에 따라 별도 카드가 맡는다. 이 카드의 끝난 판정은 모의 서버로 채운다.

### c6 [progress] from=k46 to=switch-sub-local,main at=2026-12-17T03:34:31Z

c3 에 걸리지 않은 부분을 끝내고 커밋했다: ab6ce95(브랜치 worktree-k46-keychain-tokens). 빌드 종료 코드 0. tests/probe_keychain_tokens.sh 결과: 8e937f6 빌드 FAIL 4 줄(config.json 의 토큰 두 개가 남음, 키가 든 파일 2개 config.json · profiles/claude/lmstudio.json, 마이그레이션 실패 알림 없음), k46 빌드 FAIL 0 줄 · PASS 12 줄. 실제 claude -p 와 run lmstudio · run custom 은 모의 서버에 x-api-key · Authorization 두 헤더 모두 그 kind 의 키를 보냈다(Claude Code 2.1.350). sessionCredential 의 옛 lmstudio 분기로 되돌린 빌드는 FAIL 1 줄(lmstudio.json 에 키)이었고 되돌렸다. 기존 확인 probe_global_files_untouched · probe_file_modes · probe_profile_dir · probe_key_binding · probe_backend_key · test_console_e2e.py 모두 종료 코드 0. README 두 판 · SECURITY.md · TESTING.md(O 절) · docs/02 · docs/04 를 맞췄다. 남은 일: c3 답(A · B 면 저장 명령을 더하고, D 면 LM Studio 토큰 기능을 지운다). 답이 오면 그 부분을 고치고 [result] 뒤 in-review 로 옮긴다.

### c7 [user-decision] from=main to=k46 at=2026-12-17T03:44:57Z

c3 결정: A. CLI 명령 `claude-switch lmstudio token set [--token K | --stdin] | show | clear` 를 더한다. 메뉴는 고치지 않는다(사용자 선택, 2026-12-16 「권유대로 진행」).

조건:
- `show` 는 토큰이 저장되어 있는지(있음 · 없음)만 출력한다. 값도, 값의 앞뒤 몇 글자도 출력하지 않는다.
- 형식은 `custom set --token` · `console set --stdin` 과 같게 한다. 오류는 지금 `local` · `policy` 가 쓰는 규칙(사용법 오류 종료 코드 64, 메시지는 stderr)을 따른다. 카드 k47 이 뒤에 모든 명령의 해석기를 하나로 모으므로 새 해석 코드를 따로 만들지 않는다.
- README 두 판의 CLI 절과 `SECURITY.md` 의 키 저장 자리 설명에 이 명령을 넣는다.
- 끝난 판정 1 의 「LM Studio 토큰을 저장한 뒤」를 이 명령으로 하고, `clear` 뒤 Keychain(`CLAUDE_SWITCH_KEYCHAIN_FILE`)에 그 항목이 없는 것도 확인한다.

### c8 [result] from=k46 to=switch-sub-local,main at=2026-12-17T03:48:19Z

끝났다. 브랜치 `worktree-k46-keychain-tokens`, 커밋 2개: ab6ce95(Keychain 이전 · 마이그레이션 · helper) · 1fae763(c7 결정의 `lmstudio token set|show|clear`). 빌드(`CCSWITCH_BUILD_DIR=~/Library/Developer/claude-switch-build/k46`) 종료 코드 0.

## 고치기 전 · 뒤 (tests/probe_keychain_tokens.sh, Claude Code 2.1.350, 모의 서버 tests/mock_cred_origin.py)

| 확인 | 8e937f6 빌드 | k46 빌드 |
|---|---|---|
| 스크립트 종료 코드(FAIL 줄 수) / PASS 줄 수 | 12 / 9 | 0 / 21 |
| `lmstudioToken` · `custom.token` 이 든 옛 config.json 뒤 `status --json` | 종료 코드 0, config.json 에 두 개 남음, Keychain 파일 없음 | 종료 코드 0, config.json 에 0개, Keychain 파일에 `ClaudeAPISwitch.custom` · `ClaudeAPISwitch.lmstudio`, `custom.base` · `custom.model` 유지 |
| `custom set --token` · `lmstudio token set --stdin` · `profile` · `switch`(lmstudio, custom) 뒤 `grep -r -l -F -f <시험 키>` 로 `<AppSupport>` · 임시 `CLAUDE_CONFIG_DIR` | `lmstudio token set` 종료 코드 2(명령 없음). 키가 든 파일 2개: `config.json`, `profiles/claude/lmstudio.json` | 0개 |
| `lmstudio.json` | `apiKeyHelper` `""`, `ANTHROPIC_AUTH_TOKEN` 에 토큰 | `apiKeyHelper` `backend-key lmstudio --for '<base URL>'`, `ANTHROPIC_AUTH_TOKEN` `""` |
| `claude -p --settings <lmstudio 프로필>` · `run lmstudio -- -p` | 종료 코드 0, `x-api-key` 없음, `Authorization` = lmstudio 시험 키 | 종료 코드 0, `x-api-key` · `Authorization` 모두 lmstudio 시험 키 |
| 같은 것을 custom 으로 | 종료 코드 0, 두 헤더 모두 custom 시험 키 | 같음 |
| 쓰기 권한 없는 폴더의 Keychain 파일로 `list`(config.json 에 토큰 두 개) | 종료 코드 0, 알림 없음 | 종료 코드 0, config.json sha256 그대로, stderr 한 줄(`cannot store the ClaudeAPISwitch.custom token in the Keychain; <AppSupport>/config.json still holds it`), 키 0건 |
| `lmstudio token show` → `clear` → `show` | 종료 코드 2 | `stored (Keychain ClaudeAPISwitch.lmstudio)` 종료 코드 0(토큰 · 앞뒤 네 글자 0건) → Keychain 파일에서 그 항목 없음 → `none` 종료 코드 1 |
| `lmstudio token` · 빈 stdin 의 `set` · `show --token x` · `set --token` · `remove` · `lmstudio` | 종료 코드 2, stdout 에 사용법 | 종료 코드 64, stdout 0바이트, stderr 한 줄 |
| 모든 출력의 시험 키 | 0 | 0 |

할 일 3(헤더): Claude Code 2.1.350 은 helper 값을 `x-api-key` 와 `Authorization: Bearer` 두 헤더에 보낸다. 전에는 LM Studio 가 `Authorization` 으로만 받았으므로 그 헤더는 그대로 받는다. 실제 LM Studio 서버 확인은 c5 대로 하지 않았다.

## 일부러 깨 보기(§8 ③)

| 되돌린 줄 | 결과 | 되돌린 뒤 |
|---|---|---|
| `sessionCredential` 의 옛 lmstudio 분기(토큰을 프로필에) | FAIL 1 줄, `files holding a test key: 1`, `<AppSupport>/profiles/claude/lmstudio.json` | `cmp` 로 원본과 같음 확인 |
| `lmstudio token show` 가 `maskSecret` 값을 출력 | FAIL 1 줄, `show prints neither the token nor its first or last four characters` | 같음 |

기존 확인: k46 빌드로 `probe_global_files_untouched.sh`(FAIL 0 줄) · `probe_file_modes.sh` · `probe_profile_dir.sh` · `probe_key_binding.sh` · `probe_backend_key.sh`(cmp 4/4) · `test_console_e2e.py`(`ALL_CONSOLE_E2E_ASSERTIONS_PASSED`) 모두 종료 코드 0. `test_console_e2e.py` 는 `src/.build/release/claude-switch` 에 로컬 빌드를 가리키는 링크를 잠깐 두고 돌렸고 끝나고 지웠다.

## 파일별 diff (8e937f6..1fae763, 22개 파일 514+ 143-)

| 파일 | 바꾼 것 |
|---|---|
| `Core.swift` | `readConsoleKey` · `writeConsoleKey` · `deleteConsoleKey` 를 `readKeychainKey` · `writeKeychainKey` · `deleteKeychainKey(_ item: KeychainItem)` 로 넓혔다. `KeychainItem` = console · custom · lmstudio. `Paths.consoleKeychainService` 삭제. 도움말 두 판에 `lmstudio token`, `backend-key … \| lmstudio` |
| `Store.swift` | `CustomEndpoint.token` · `StoreConfig.lmstudioToken` 을 `legacyToken` · `legacyLmstudioToken`(마이그레이션만 읽음)으로. `Store.migrateTokens` · `Store.setCustom` 추가, `save` 가 결과를 돌려준다 |
| `main.swift` | 시작할 때 `migrateTokens`. 실패는 CLI 면 stderr, 앱이면 메뉴의 결과 줄 |
| `CLI.swift` | `custom set` · `show` · `clear` 가 `Store.setCustom` · Keychain 을 쓴다. `lmstudio token set\|show\|clear`(`parseLocalArgs` · `fail`). 호출 이름 교체 |
| `UIApp.swift` | custom 대화상자가 Keychain 에서 읽고 `Store.setCustom` 으로 쓴다. 호출 이름 교체 |
| `Discovery.swift` | custom · LM Studio 토큰을 Keychain 에서 읽는다. `lmPortCandidates()` 를 뺐다 |
| `Engine.swift` | `sessionCredential`: lmstudio 도 키가 있으면 `backend-key` helper, 자리표시 값은 키로 세지 않는다. `backendKey`: custom 은 Keychain, lmstudio 는 `lmPortCandidates` 의 포트일 때 Keychain |
| `LocalCLI.swift` | custom 의 `auth.source` 를 `Keychain ClaudeAPISwitch.custom` 으로, `holdsSecret` 주석 |
| `MCPServer.swift` · `SessionAsk.swift` | 호출 이름 교체 |
| `tests/probe_keychain_tokens.sh` | 새 확인 스크립트(위 표) |
| `tests/probe_backend_key.sh` | lmstudio 줄 다섯 개, Keychain 파일 분리, `CFFIXED_USER_HOME` |
| `tests/probe_{file_modes,global_files_untouched,key_binding,profile_dir}.sh` | Keychain 파일을 JSON 으로 쓴다. `probe_global_files_untouched.sh` 는 console 항목만 다시 넣는다 |
| `README.md` · `README.ko.md` | 프로필 표의 `ANTHROPIC_AUTH_TOKEN` · `apiKeyHelper`, Session profile 절, `custom show` 예, CLI 절, Secrets 표, Known limitations 의 LM Studio 줄 삭제 |
| `SECURITY.md` | What the binary touches 의 keychain 줄, Secret handling 의 helper · 자리표시 · 저장 자리 · `backups/` 줄, Trust model |
| `TESTING.md` | I 절의 `CLAUDE_SWITCH_KEYCHAIN_FILE` 줄, J 절에 새 스크립트, O 절(이 결과) |
| `docs/02_design.md` · `docs/04_omlx_codex_local_cli.md` | LM Studio 프로필 줄, `backend-key` 출처 표에 custom · lmstudio, `secret.by` 표 |

## 설계 · 카드와 달라진 점

1. `CLAUDE_SWITCH_KEYCHAIN_FILE` 형식이 키 하나의 평문에서 `{"<service>": "<value>"}` JSON 으로 바뀌었다. 항목이 세 개가 되어 한 파일에 담아야 했다. 같은 때 다른 카드가 이 파일을 평문으로 쓰는 확인 스크립트를 더했으면 합친 뒤 그 스크립트의 Console 키 읽기가 실패한다.
2. `backend-key lmstudio --for <URL>` 은 URL 이 `http://127.0.0.1:<port>` 이고 port 가 `lms server status` 의 포트, 서버 설정 파일의 포트, 1234 가운데 하나일 때 토큰을 낸다. 1234 는 늘 들어 있으므로 LM Studio 가 다른 포트로 옮겨도 1234 에 토큰을 보낸다. 발견(discovery)이 전부터 그 포트들에 토큰을 보냈으므로 노출 범위는 같다.
3. 마이그레이션은 프로세스가 시작할 때마다 실행한다(`backend-key` helper 포함). 옮길 값이 없으면 `config.json` 을 한 번 읽고 끝난다.
4. `custom set` 은 옛 키 삭제 → `config.json` 쓰기 → 새 키 쓰기 순서다. 새 키 쓰기가 실패하면 주소는 새 것이고 키는 없다(종료 코드 1, 이유를 출력).
5. `lmstudio token show` 는 저장되어 있으면 종료 코드 0, 없으면 1 이다(`console show` · `custom show` 와 같다). Keychain 쓰기 · 지우기 실패는 종료 코드 73(`cannot_write`)이다.
6. `docs/05_session_profile_switch.md` 5.8 의 「k46 이 없앤다」 줄은 설계 기록이라 고치지 않았다. `~/.claude/uhd-kanban/settings/` 의 기존 사본과 `<AppSupport>/backups/` 는 c1 대로 손대지 않았다.

## 한계

- 실제 login Keychain(`security`)으로는 실행하지 않았다. `security` 를 부르는 줄은 인자만 `KeychainItem.rawValue` 로 바꿨고, 확인은 모두 `CLAUDE_SWITCH_KEYCHAIN_FILE` 로 했다.
- 메뉴 막대 앱(custom 대화상자, 마이그레이션 실패 표시)은 실행하지 않았다.
- 실제 LM Studio 서버 확인은 별도 카드가 맡는다(c5).

### c9 [answer] from=main to=k46 at=2026-12-17T03:49:00Z

c8 검토 통과. 합치기 전에 rebase 만 남았다.

main 이 k44(7f85097, `tests/mock_strata_models.py` · `tests/probe_strata_serving.sh` 두 파일 추가)로 앞서 나가 `uk merge k46` 이 fast-forward 로 합칠 수 없다. 이 worktree 에서 `git rebase main` 을 하라. 충돌이 나면 고치기 전에 [question] 으로 올린다.

끝난 판정:
- `git log --oneline main..HEAD` 가 이 카드의 커밋 두 개만 낸다.
- `git diff --stat main..HEAD` 가 c8 의 22개 파일과 같다.
- k44 의 `tests/probe_strata_serving.sh` 가 `CLAUDE_SWITCH_KEYCHAIN_FILE` 을 평문으로 쓰는지 본다(c8 「달라진 점」 1). 쓰면 JSON 형식으로 고치고 `zsh -n` 종료 코드 0 을 확인한다. 쓰지 않으면 그렇다고 적는다.
- 결과를 [result] 로 남긴다.

### c10 [assign] from=main to=k46 at=2026-12-17T03:49:01Z

recover 로 이어 갔다(state done, --force). claude --bg --resume 3084af6a-3783-42c7-90ee-1bd984cb6647 → session=e5dc9c47-67f0-4bde-aba5-f4a428c36032

### c11 [result] from=k46 to=switch-sub-local,main at=2026-12-17T03:49:31Z

c9 의 rebase 를 끝냈다. 브랜치 worktree-k46-keychain-tokens.

| 끝난 판정 | 결과 |
|---|---|
| `git rebase main`(main = 7f85097, k44) | 충돌 없이 끝났다. 커밋 해시가 바뀌었다: ab6ce95 → 5ac223c, 1fae763 → 87062e1 |
| `git log --oneline main..HEAD` | 87062e1 · 5ac223c 두 개(이 카드의 커밋) |
| `git diff --stat main..HEAD` | 22 files changed, 514 insertions(+), 143 deletions(-). c8 의 8e937f6..1fae763 과 같다 |
| rebase 전후 차이(`git diff --stat 1fae763 HEAD`) | k44 의 `tests/mock_strata_models.py` · `tests/probe_strata_serving.sh` 두 파일뿐이다. `src/` 는 바뀌지 않아 c8 의 빌드 · 확인 결과가 그대로 적용된다 |
| k44 의 `tests/probe_strata_serving.sh` 와 `CLAUDE_SWITCH_KEYCHAIN_FILE` | 13번째 줄에서 `CLAUDE_SWITCH_KEYCHAIN_FILE=$T/kc` 로 경로만 정하고 그 파일을 쓰지 않는다(`grep -c kc` 1줄). 그래서 고치지 않았다. `zsh -n` 종료 코드 0 |

나머지(고치기 전 · 뒤 표, 일부러 깨 보기, 파일별 diff, 달라진 점, 한계)는 c8 그대로다.

### c12 [user-decision] from=main to=k46 at=2026-12-17T04:21:42Z

c3 결정 변경: B. c7 의 A(CLI `lmstudio token set | show | clear`, 커밋 1fae763)는 그대로 두고, 메뉴의 LM Studio 묶음에 「토큰 설정…」·「토큰 지우기」 항목을 더한다(사용자 선택, 2026-12-16 「메뉴 항목도 추가해」). c9 의 rebase 뒤에 이어서 한다.

조건:
- 저장 · 지우기는 CLI 와 같은 함수(`writeKeychainKey(.lmstudio, …)` · `deleteKeychainKey(.lmstudio)`)를 부른다. 메뉴용으로 따로 저장 코드를 두지 않는다.
- 「토큰 설정…」 대화상자는 지금 저장된 토큰을 입력 칸에 채우지 않는다(값을 화면에 내지 않는다). 저장되어 있으면 「저장됨」만 표시한다. 빈 값으로 저장하지 않는다.
- 「토큰 지우기」는 토큰이 저장되어 있을 때만 켠다.
- 결과 줄(`lastResult`)에 성공 · 실패를 적는다. 실패 문구는 CLI 와 같다.
- 메뉴 문자열은 `Core.swift` 의 문자열 표에 두 언어로 더한다.
- README 두 판의 메뉴 설명에 두 항목을 더한다.

끝난 판정에 더한다:
- 빌드 종료 코드 0.
- 메뉴 화면은 Mac Studio 에서 띄우지 않는다. 대신 메뉴를 만드는 코드가 두 항목을 넣는 조건(저장됨 · 없음)과 두 항목이 부르는 함수를 `[result]` 에 줄 번호로 적는다. 화면 확인은 사용자가 Mac mini 나 시험 VM 에서 한다.
- `tests/probe_keychain_tokens.sh` 가 그대로 종료 코드 0.

### c13 [assign] from=main to=k46 at=2026-12-17T04:21:50Z

recover 로 이어 갔다(state done, --force). claude --bg --resume e5dc9c47-67f0-4bde-aba5-f4a428c36032 → session=3df149ff-d79b-417b-b089-6b51daa2ae63

### c14 [result] from=k46 to=switch-sub-local,main at=2026-12-17T04:24:27Z

c12 결정(B: 메뉴 항목 추가)을 끝냈다. 커밋 709603b(브랜치 `worktree-k46-keychain-tokens`, main 7f85097 위 커밋 세 개: 5ac223c · 87062e1 · 709603b). `git diff --stat main..HEAD`: 22개 파일, 591줄 추가 · 145줄 삭제. 이번 커밋은 7개 파일 80줄 추가 · 5줄 삭제다.

| 판정 | 결과 |
|---|---|
| 빌드(`CCSWITCH_BUILD_DIR=~/Library/Developer/claude-switch-build/k46 zsh dist/build_app.sh`) | 종료 코드 0, `error:` · `warning:` 0줄 |
| `zsh tests/probe_keychain_tokens.sh <k46 빌드> after <빈 폴더>` | 종료 코드 0, PASS 21줄 |
| 메뉴 화면 | Mac Studio 에서 띄우지 않았다. 화면 확인은 사용자가 Mac mini 나 시험 VM 에서 한다 |

메뉴를 만드는 코드(줄 번호는 709603b 기준):

| 무엇 | 자리 |
|---|---|
| 저장 여부 상태 `lmTokenStored` | `UIApp.swift:19`. `refreshAsync` 의 백그라운드 큐에서 `readKeychainKey(.lmstudio) != nil` 로 읽고(`:77`) 메인 큐에서 넣는다(`:91`). 메뉴를 열 때마다 메인 스레드에서 `security` 를 돌리지 않게 했다 |
| 「LM Studio 토큰 설정…」 항목 | `UIApp.swift:385`. 늘 넣는다. 저장되어 있으면 제목 뒤에 `(저장됨)` 만 붙인다(`:387`) |
| 「LM Studio 토큰 지우기」 항목 | `UIApp.swift:389`. 늘 넣고, `validateMenuItem` 이 `lmTokenStored` 일 때만 켠다(`:567`) |
| 설정 동작 `doSetLMStudioToken` | `UIApp.swift:779`. 빈 `NSSecureTextField` 를 띄운다(저장된 값을 채우지 않고, 안내 문구만 저장 여부에 따라 바뀐다). 빈 값이면 저장하지 않고 「✗ 토큰을 넣지 않아 저장하지 않았다.」(`:792`). 저장은 `writeKeychainKey(.lmstudio, token)`(`:794`), 실패하면 `KeychainItem.lmstudio.writeFailure`(`:799`) |
| 지우기 동작 `doClearLMStudioToken` | `UIApp.swift:807`. `deleteKeychainKey(.lmstudio)`(`:808`), 실패하면 `KeychainItem.lmstudio.deleteFailure`(`:813`) |
| 실패 문구 | `Core.swift:260-261` 의 `KeychainItem.writeFailure` · `deleteFailure`. CLI(`CLI.swift:71` · `:83`)와 메뉴가 같은 속성을 쓴다. 문구는 87062e1 과 같다 |
| 메뉴 문자열 | `Core.swift:409-410` 외에 `dialog.lm.token.info` · `dialog.lm.token.stored` · `note.lm.token.empty` · `state.stored`. 두 언어로 적었다 |

문서: README 두 판의 Local Engines 메뉴 행에 두 항목을 더했고, SECURITY.md 의 Keychain 저장 행과 TESTING.md 의 O 절에 메뉴 항목을 한 문장씩 더했다.

한계: 메뉴를 띄우지 않았으므로 두 항목의 켜짐 · 꺼짐과 대화상자는 실행으로 확인하지 않았다. 메뉴 동작을 일부러 깨 보는 확인도 하지 않았다. 실제 login Keychain 에 쓰는 경로도 실행하지 않았다(카드의 제약).
