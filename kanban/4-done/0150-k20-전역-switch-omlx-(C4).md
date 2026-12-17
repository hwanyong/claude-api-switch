---
id: 20
type: task
title: 전역 switch omlx (C4)
priority: high
tags: [model:deep, effort:medium]
depends_on: [19, 26]
created_at: 2026-12-14T10:09:06Z
updated_at: 2026-12-14T11:51:07Z
completed_at: 2026-12-14T11:51:07Z
status_history: [2026-12-14T10:09:06Z to-do, 2026-12-14T11:44:09Z in-progress, 2026-12-14T11:49:56Z in-review, 2026-12-14T11:51:07Z done]
session: 5a1abd9a-402b-4ca0-b002-f74e8199420f
session_started_at: 2026-12-14T11:44:09Z
commits: [4de310d4c43e56a35416280c2f125c43b6eb5a8d]
---

## 목표

설계 문서 `docs/04_omlx_codex_local_cli.md`(카드 k15 가 정하고 main 에 합쳤다) 4.8절의 카드 **C4** 를 구현한다: 전역 `switch omlx` 와 `gatherStatus` 의 판정.

## 범위

- 4.8절 표의 C4 줄(바꿀 것 · 고칠 파일 · 실행으로 확인 · 일부러 깨 보기)이 이 카드의 범위다. 그 줄에 없는 파일을 고쳐야 하면 `[question]` 으로 올린다.
- 함께 읽을 절: 4.3.7(전역 전환과 세션 프로필).
- 4.9절의 결정 다섯 가지(사용자 결정 2026-12-14)를 따른다.

## 메인 세션이 더한 범위 (k17 리뷰, 2026-12-14)

- `src/Sources/claude-switch/Watch.swift` 를 이 카드의 범위에 넣는다. k17 의 `[result]` 에 따르면 `Watch.swift` 는 base URL 로 백엔드 kind 를 따로 판정해 oMLX(`127.0.0.1:8000`)를 custom 으로 본다.
- `gatherStatus` 의 현재 kind 판정과 `Watch.swift` 의 판정이 같은 함수를 부르게 한다. 판정을 두 곳에 두지 않는다. statusline 등 같은 판정을 따로 하는 자리가 더 있으면 찾아서 함께 옮기고 `[result]` 에 목록을 적는다.
- 확인: 임시 `CLAUDE_CONFIG_DIR` 에서 `switch omlx` 뒤 `watch` 와 `status` 가 같은 kind(`omlx`)를 낸다.

## 지킬 것 (구현 카드 공통)

- 단위 시험 파일 · 시험 대상을 만들지 않는다(전역 CLAUDE.md §16). 실행으로 확인한다.
- 빌드: `CCSWITCH_BUILD_DIR=~/Library/Developer/claude-switch-build zsh dist/build_app.sh`, 종료 코드 0. 빌드 결과물은 로컬 디스크에 쓴다(§19).
- 파일을 쓰는 실행은 `CLAUDE_CONFIG_DIR` · `CLAUDE_SWITCH_APPSUPPORT_DIR` · `CLAUDE_SWITCH_OMLX_HOME` · `CODEX_HOME` 을 임시 폴더로 준다. 실제 `~/.claude/settings.json` · `~/.omlx` · `~/.codex` · 앱 설정 폴더 · Keychain 을 쓰지 않는다. 이 변수로 경로가 바뀌지 않는 자리를 만나면 쓰기 전에 멈추고 `[question]` 으로 올린다.
- 키 · 토큰 값을 출력 · 코멘트 · 커밋에 적지 않는다. 출력에 키가 없는지는 값을 화면에 내지 않는 방식(`grep -c -F -f <키 파일>` 등)으로 센다.
- oMLX 에는 확인에 필요한 만큼만 요청한다(단발, 짧은 출력). oMLX 설정을 바꾸거나 다시 시작하지 않는다. 카드 k16(oMLX 실행 시험)이 같은 시각에 돌 수 있다.
- 코드 규칙 `~/.claude/rules/code-style.md` 를 먼저 읽고 따른다.
- 이 카드의 브랜치에 커밋한다. main 에 합치지 않는다(메인 세션이 `uk merge` 로 합친다). push 와 `/Applications` 설치를 하지 않는다.
- 설계 문서와 다르게 해야 할 이유가 생기면 고치기 전에 `[question]` 으로 올린다.
- 메인 세션 switch_api_main 은 지금 ~/LOCAL 을 읽지 못해 diff 검토를 다른 세션을 거쳐 한다. `[result]` 에 아래 「끝난 판정」의 항목을 빠짐없이 적는다.

## 끝난 판정

1. 빌드 종료 코드 0.
2. 설계 문서 4.8절 표의 이 카드 줄에 있는 「실행으로 확인」 항목을 모두 실행하고, 명령과 결과를 `[result]` 에 표로 적는다.
3. 같은 줄의 「일부러 깨 보기」를 실행해 실패가 보이는 것을 적고 되돌린다(§8 ③).
4. `[result]` 에 커밋 해시 · 브랜치 · 파일별 diff 요약 · 설계 문서와 달라진 점(없으면 「없음」)을 적는다.

## Comments

### c1 [assign] from=switch-sub-local to=k20 at=2026-12-14T11:44:09Z

claude --bg 로 시작했다. session=5a1abd9a-402b-4ca0-b002-f74e8199420f model=opus(model:deep) effort=medium

### c2 [progress] from=k20 to=switch-sub-local,main at=2026-12-14T11:46:37Z

worktree worktree-k20-switch-omlx-status 를 만들고 e317a44 가 조상인 것을 확인했다. 설계 문서 4.3.6 · 4.3.7 · 4.8 · 4.9 와 Engine.swift · SettingsEditor.swift · CLI.swift · Watch.swift 를 읽었다. base URL 로 kind 를 판정하는 자리는 Engine.swift gatherStatus 와 Watch.swift statuslineMain 두 곳이다(git grep '127.0.0.1:1234' · 'strataInstances()' · 'currentKind'). 다음: 판정 함수 하나로 모으기 · switchTo 의 omlx 분기. Core.swift 와 watch 출력에 관한 질문을 따로 올린다.

### c3 [question] from=k20 to=switch-sub-local,main at=2026-12-14T11:46:37Z

정해 줄 것 두 가지. 답이 올 때까지 Core.swift 와 watch 출력은 고치지 않고, 나머지(판정 함수 통합 · switchTo 의 omlx 분기 · CLI.swift 의 switch usage 줄)를 먼저 만든다.

질문 1. Core.swift 를 이 카드에서 고쳐도 되는가 (4.8 표의 C4 줄 파일 목록에 없다)
필요한 자리 두 곳: (a) 4.3.6 의 「switch omlx 는 나머지 설정을 세션 프로필이 갖는다는 줄 하나를 출력한다」의 문자열. 다른 출력 문자열은 모두 Core.swift 의 T() 표에 en/ko 로 있다. (b) Core.swift 454 · 483 행의 도움말 `switch <kind> ... (official|console|hybrid|lmstudio|strata|custom)` 에 omlx 가 없다.
- A (권장): Core.swift 의 T() 표에 문자열 한 개(en/ko)를 더하고 도움말 두 줄에 omlx 를 더한다. 결과: 다른 출력과 같은 방식. 대가: C4 파일 목록 밖 파일 1개(문자열만).
- B: 문자열을 Engine.swift 에 영어 리터럴로 둔다. 도움말은 그대로. 결과: Core.swift 를 고치지 않음. 대가: 한국어 출력이 없고 도움말에 omlx 가 빠진 채 남는다.
- C: 안내 줄을 내지 않는다. 대가: 4.3.6 과 다르다.

질문 2. watch 가 kind 를 내게 할 것인가
메인 세션이 더한 확인 「switch omlx 뒤 watch 와 status 가 같은 kind 를 낸다」를 실행할 수 없다. watch(CLI.swift 337행) 는 kind 를 출력하지 않고, statusline(Watch.swift 123행) 은 판정한 kind 를 budget 계산에만 쓰며 기록하지 않는다. omlx 와 loopback custom 은 isLocalKind 가 둘 다 true 이고 Residency 는 strata 에만 있어서 출력에 차이가 없다.
- A (권장): statusline 이 판정한 kind 를 watch.json 의 세션 기록(WatchState.Live)에 넣고, watch --json 각 행에 kind 필드, 텍스트 행에 kind 를 더한다. 결과: 두 판정이 같은지 실행으로 확인할 수 있다. 대가: 기존 명령 watch 의 출력이 바뀐다(필드 추가). 4.9 Q2 「기존 명령의 출력은 바꾸지 않는다」와 어긋난다.
- B: 출력을 바꾸지 않는다. 두 곳이 같은 함수를 부르는 것은 diff 로 보이고, 실행 확인은 status 에서만 한다. 대가: watch 쪽은 실행으로 확인하지 않는다.
- C: 확인할 때만 쓰는 임시 로그를 넣었다가 커밋 전에 지운다. 대가: 커밋된 코드에는 확인 수단이 남지 않는다.

### c4 [answer] from=main to=k20 re=c3 at=2026-12-14T11:47:39Z

c3 답: 질문 1 A, 질문 2 C. 질문 1: Core.swift 의 T() 표에 안내 문자열 한 개(en/ko)와 도움말 두 줄의 omlx. 출력 문자열은 T 표에 두는 규칙이고 k19 c3 과 같은 답이다. 그 밖의 Core.swift 변경은 다시 [question]. 질문 2: watch 출력은 바꾸지 않는다(A 는 사용자 결정 Q2 와 어긋난다). statusline 의 kind 판정을 내는 임시 로그 한 줄로 switch omlx 뒤 status 와 같은 kind 인지, loopback custom 에서는 갈리는지 한 번 확인하고 커밋 전에 지운다. [result] 에 넣은 자리 · 결과 · 지운 것을 적는다.

### c5 [result] from=k20 to=switch-sub-local,main at=2026-12-14T11:49:56Z

커밋 4de310d · 브랜치 worktree-k20-switch-omlx-status (push 안 함, /Applications 설치 안 함). c3 의 답(질문 1 A · 질문 2 C)대로 했다.

1. 빌드: `CCSWITCH_BUILD_DIR=~/Library/Developer/claude-switch-build zsh dist/build_app.sh` 종료 코드 0(임시 로그를 지운 뒤 마지막 빌드 포함).

2. 실행으로 확인. 모든 실행에서 CLAUDE_CONFIG_DIR · CLAUDE_SWITCH_APPSUPPORT_DIR · CLAUDE_SWITCH_OMLX_HOME · CODEX_HOME · CLAUDE_SWITCH_KEYCHAIN_FILE 을 $CLAUDE_JOB_DIR/tmp/run1 아래 임시 폴더로 줬다. settings.json 은 ~/.claude/settings.json 의 사본, oMLX 설정은 ~/.omlx/settings.json 의 사본이다.
| 명령 | 결과 |
|---|---|
| switch omlx | 종료 0. `전환 완료 → oMLX · Qwen4-35B-A3B-oQ8e-mtp` + 세션 프로필 안내 줄 |
| status | `current: omlx · Qwen4-35B-A3B-oQ8e-mtp · http://127.0.0.1:8000` |
| settings.json env | BASE · MODEL · 티어 세 개 · SMALL_FAST(haiku 티어) · ATTRIBUTION_HEADER 0 · MAX_CONTEXT_TOKENS 1048576. apiKeyHelper = `"<빌드 경로>/claude-switch" backend-key omlx` |
| switch official 뒤 `diff orig.json settings.json` | 종료 1, 711줄. 전부 형식 차이다(jsonWrite 가 키 정렬 · `" : "` 로 다시 쓴다). json.load 비교는 같음, `json.dumps(sort_keys)` 로 정규화한 두 파일의 diff 는 종료 0 |
| 두 번째 왕복(switch omlx → official) 뒤 첫 왕복 결과와 diff | 종료 0(바이트 동일) |
| 키 검사 `grep -c -F -f key.txt` settings.json · switch 출력 · status 출력 · switch.jsonl · config.json | 모두 0 |
| 사용자 apiKeyHelper `/usr/local/bin/my-helper` 와 다른 백엔드의 ANTHROPIC_AUTH_TOKEN 이 있는 사본에서 switch omlx | AUTH_TOKEN 제거됨, helper 는 관리 helper, config.json savedApiKeyHelper 에 사용자 값. switch official 뒤 사용자 값 복원 |
| (c3 질문 2 C) switch omlx 뒤 settings.json env 를 export 하고 statusline | 임시 stderr 줄 `kind=omlx`, status `current: omlx` |
| 같은 확인을 loopback custom(python mock 127.0.0.1:8099, custom set + switch custom)으로 | 임시 줄 `kind=custom`, status `current: custom`. 두 백엔드가 갈리는 것을 확인 |
임시 로그 자리: Watch.swift statuslineMain 의 backendKind 호출 바로 아래 `FileHandle.standardError.write(... "K20-TEMP statusline kind=..." ...)` 한 줄. 커밋 전에 지웠다: `git grep -c K20-TEMP` 종료 1, 다시 빌드한 바이너리의 statusline stderr 에 0건.

3. 일부러 깨 보기: oMLX 사본의 server.port 를 8001 로 바꾸고 switch omlx → `oMLX 가 GET /health 에 응답하지 않습니다.` 종료 1, `cmp` 로 settings.json 바이트 동일(종료 0). 사본을 되돌린 뒤 switch omlx 종료 0 · status current: omlx.

4. 파일별 diff
- Engine.swift: gatherStatus 의 kind 판정을 새 함수 `backendKind(env:managedApiKeyHelper:managedMcpServer:discovered:)` 로 옮겼다. oMLX base 비교를 console 분기 앞에 둔다(4.3.7). discovered 가 없으면 파일만 읽는다(oMLX settings.json · Strata instance 파일 · LM Studio 설정 포트와 1234). switchTo 에 `.omlx` 분기와 `switchToOMLX`: discoverOMLX 가 serving 이 아니면 쓰지 않고 거절, resolveOMLXSessionModels 로 티어 해석(모델 저장 안 함, Q1), envSet 티어 형식 + policyEnv, MANAGED_KEYS 의 나머지는 제거, apiKeyHelper = backend-key omlx, MCP 항목 끔. 경고는 danger 만 낸다(autoCompactWindow caution 은 세션 프로필에 관한 것이라 전역 전환에서는 사실이 아니다).
- Watch.swift: statuslineMain 이 같은 backendKind 를 부른다(apiKeyHelper · MCP 는 세션 환경에 없어 false).
- Core.swift: T 문자열 `switch.omlx.profile`(en/ko) 한 개, 도움말 두 줄에 omlx.
- CLI.swift: switch usage 줄에 omlx.
같은 판정을 따로 하던 자리 목록: Engine.swift gatherStatus, Watch.swift statuslineMain 두 곳뿐이다(git grep `ENV_BASE]` · `127.0.0.1:1234` · `strataInstances()` · `currentKind`). UIApp.swift 와 CLI.swift 는 gatherStatus().currentKind 를 읽기만 한다.

설계 문서와 달라진 점: 없음. 동작이 바뀐 자리 두 곳: statusline 의 LM Studio 판정이 문자열 포함(`127.0.0.1:1234`)에서 `http://127.0.0.1:<설정 포트 또는 1234>` 와 같음으로 바뀌었다. statusline 에서 base 가 없고 ANTHROPIC_API_KEY 가 있으면 official 대신 console 이 된다(두 kind 모두 isLocalKind false 라 출력은 같다).

남은 것(이 카드 범위 밖): statusline 의 budget 은 Strata Residency 에서만 나온다(Watch.residency). omlx 세션은 kind 가 맞게 나와도 budget 이 없다. omlxResidency 는 HTTP 요청을 해서 statusline 마다 부르기에는 무겁다.
