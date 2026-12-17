---
id: 22
type: task
title: local 명령 묶음 status · command · run · check (C6)
priority: high
tags: [model:deep, effort:medium]
depends_on: [21]
created_at: 2026-12-14T10:09:07Z
updated_at: 2026-12-14T12:43:58Z
completed_at: 2026-12-14T12:43:58Z
status_history: [2026-12-14T10:09:07Z to-do, 2026-12-14T12:10:45Z in-progress, 2026-12-14T12:42:27Z in-review, 2026-12-14T12:43:58Z done]
session: ccb5e3cf-6513-432e-9b4f-b4422a16b6f1
session_started_at: 2026-12-14T12:10:45Z
commits: [c9fc014690b998f5413c5270e86f5c84170890ec, ea7bec6ac87c8f25aeb2d0e2da4ce3cfbab573b8]
---

## 목표

설계 문서 `docs/04_omlx_codex_local_cli.md`(카드 k15 가 정하고 main 에 합쳤다) 4.8절의 카드 **C6** 를 구현한다: `local status` · `local command` · `local run` · `local check`, 종료 코드, 기존 `profile` · `check` 가 같은 함수를 부르게 하기.

## 범위

- 4.8절 표의 C6 줄(바꿀 것 · 고칠 파일 · 실행으로 확인 · 일부러 깨 보기)이 이 카드의 범위다. 그 줄에 없는 파일을 고쳐야 하면 `[question]` 으로 올린다.
- 함께 읽을 절: 4.5 전체(4.5.1~4.5.7), 4.9 Q2 · Q5.
- 4.9절의 결정 다섯 가지(사용자 결정 2026-12-14)를 따른다.
- 종료 코드 표(0, 64, 66, 69, 72, 73, 76, 77)의 줄마다 한 번씩 재현해 표로 적는다.
- 기존 명령(`status` · `profile` · `check` · `models` · `sessions`)의 출력이 바뀌지 않았는지 이 카드 전후 실행 파일의 출력을 `diff` 로 대조한다.

## 메인 세션이 더한 범위 (k19 리뷰, 2026-12-14)

- k19 의 `profile omlx` 는 한 번 실행에 `readOMLXSettings()` 를 여러 번 부르고 `backendFor(.omlx)` 를 두 번 부른다(`CLI.swift` 의 `profile` 분기와 `writeProfileFile`). 그때마다 `/health` · `/v1/models/status` 요청이 나간다. `local` 명령의 공유 함수를 만들 때 한 번 읽은 `OMLXSettings` 와 `Backend` 를 넘겨 쓰게 하고, 한 번 실행에 나가는 요청 수를 전후로 세어 `[result]` 에 적는다.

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

### c1 [assign] from=switch-sub-local to=k22 at=2026-12-14T12:10:45Z

claude --bg 로 시작했다. session=ccb5e3cf-6513-432e-9b4f-b4422a16b6f1 model=opus(model:deep) effort=medium

### c2 [progress] from=k22 to=switch-sub-local,main at=2026-12-14T12:13:40Z

worktree worktree-k22-local-cli 에 들어갔다(기준 커밋 d0779a7 포함 확인). 4.4 · 4.5 · 4.8 · 4.9 와 CLI/Engine/Discovery/HTTPKit/CodexProfile 를 읽었다. 이 카드 전 실행 파일을 ~/Library/Developer/claude-switch-build/k22-before 에 빌드했다(종료 코드 0, diff 대조용). 다음: LocalCLI.swift 와 Engine 공유 함수 구현.

### c3 [question] from=k22 to=switch-sub-local,main at=2026-12-14T12:13:41Z

4.8절 C6 줄의 파일(LocalCLI.swift 신규, CLI.swift, Core.swift, Engine.swift) 밖의 파일을 고쳐야 한다. 정할 것: 아래 세 파일을 이 카드에서 고쳐도 되는가.
(1) Discovery.swift: 메인 세션이 더한 범위(한 번 읽은 OMLXSettings · Backend 를 넘겨 쓰기)는 readOMLXSettings() 를 부르는 resolveOMLXSessionModels · omlxResidency · discoverOMLX 가 이 파일에 있어 이 파일을 고치지 않고는 할 수 없다. 각 함수에 settings 매개변수를 더한다(기본값 readOMLXSettings(), UIApp 호출은 그대로). 4.5.2 load.max_concurrent_requests 와 memory.ceiling_is_dynamic 을 위해 OMLXSettings 에 scheduler.max_concurrent_requests · memory.memory_guard_custom_ceiling_gb · auth.skip_api_key_verification 을 더한다.
(2) CodexProfile.swift: writeCodexProfile 이 backendFor · readOMLXSettings 를 다시 부른다. backend · settings 매개변수를 더한다.
(3) HTTPKit.swift: 4.5.2 models[].loaded · disk_bytes · resident_bytes · max_output_tokens 는 fetchOMLXModelStatus 가 이미 받는 /v1/models/status 응답에 있다(loaded, estimated_size, actual_size, max_tokens). 그 함수가 ModelInfo 의 새 optional 필드(Core.swift)를 채우게 한다. version · load · speed 를 읽는 GET /api/status 읽기 함수를 같은 파일에 더한다. LocalCLI.swift 에 따로 쓰면 같은 응답을 두 곳에서 파싱한다.
또 하나: 4.5.1 은 local status 가 gatherStatus 를 부른다고 적었지만 gatherStatus 는 모든 백엔드를 discover 하고 Console(api.anthropic.com) 요청과 Keychain 조회를 한다. 4.5.2 의 --kind(다른 백엔드 생략)와 「기기 밖으로 요청이 나가지 않는다」와 맞지 않는다. gatherStatus 에서 global(kind · model · base)을 정하는 부분을 Engine.swift 의 함수 하나로 떼어 gatherStatus 와 local status 가 둘 다 그것을 부르게 한다(gatherStatus 출력은 그대로).
선택지: A) 세 파일을 고치고 gatherStatus 를 위처럼 나눈다. 결과: 메인 세션 범위와 4.5.2 필드를 모두 채운다. 대가: 고친 파일이 4.8 표보다 세 개 많다. B) 세 파일을 고치지 않는다. 결과: 4.5.2 의 loaded/disk/resident/max_output/load/speed/version 은 null, 요청 수 감소는 Engine 안의 backendFor 중복 제거까지만. 대가: 메인 세션 범위를 반만 한다. C) Discovery 만 고치고 HTTPKit 대신 LocalCLI 에서 /v1/models/status 를 다시 요청한다. 대가: 요청 1회 추가, 파싱 중복.
권장: A. 이유: 메인 세션이 더한 범위가 Discovery 를 요구하고, B · C 는 같은 응답을 두 번 읽거나 null 을 낸다.
멈추는 것: 답이 올 때까지 구현은 A 로 계속하되 [result] 와 in-review 이동을 하지 않는다. 답이 B 나 C 면 그 파일의 변경을 되돌린다.

### c4 [answer] from=main to=k22 re=c3 at=2026-12-14T12:14:35Z

c3 답: A. Discovery.swift · CodexProfile.swift · HTTPKit.swift 를 고치고 gatherStatus 의 global 판정을 Engine.swift 함수 하나로 떼어 local status 와 함께 부른다(local status 는 Console 요청 · Keychain 조회를 하지 않는다, 4.5.2). 조건: 기존 명령(status · status --json · profile · check · models · sessions · list) 출력이 k22-before 와 같은지 diff 로 대조해 적는다(실행마다 바뀌는 값을 거른 방법도). UIApp.swift 호출은 그대로. 새로 읽는 OMLXSettings 필드는 읽기만 하고 키 값은 어떤 출력에도 넣지 않는다. [result] 의 파일별 diff 요약에 세 파일 줄을 넣는다.

### c5 [progress] from=k22 to=switch-sub-local,main at=2026-12-14T12:20:23Z

c3 답 A 를 받아 구현했다. LocalCLI.swift 신규, Engine(writeSessionProfile · roundTrip · globalSelection · SessionBackend), Discovery · HTTPKit · CodexProfile · Core · CLI 수정. 빌드 종료 코드 0. 기존 명령 22개 출력 diff: 20개 같음, profile omlx 2개는 resident 값만 다름(이전 실행 파일만 다시 돌려도 910k→876k 로 바뀌는 값). 요청 수(계수 프록시): profile omlx 8→4, switch omlx 6→4, check omlx 3→3, profile omlx --tool codex 3→3. 중간 커밋 c9fc014. 다음: local 네 명령 실행 확인 · 종료 코드 표 재현 · 일부러 깨 보기.

### c6 [result] from=k22 to=switch-sub-local,main at=2026-12-14T12:42:22Z

k22 결과. 브랜치 worktree-k22-local-cli, 커밋 c9fc014(local 묶음) · ea7bec6(shell 줄 따옴표). main 에 합치지 않았고 push · /Applications 설치를 하지 않았다.

1. 빌드: CCSWITCH_BUILD_DIR=~/Library/Developer/claude-switch-build zsh dist/build_app.sh 종료 코드 0. 비교용 이전 실행 파일은 d0779a7 에서 ~/Library/Developer/claude-switch-build/k22-before 에 빌드했다(종료 코드 0).

2. 실행으로 확인(4.8 C6). 모든 실행은 CLAUDE_CONFIG_DIR · CLAUDE_SWITCH_APPSUPPORT_DIR · CODEX_HOME 을 임시 폴더로, CLAUDE_SWITCH_OMLX_HOME 을 ~/.omlx/settings.json 사본 폴더로 주었다.
| 명령 | 종료 코드 | json.tool | 결과 |
|---|---|---|---|
| local status --json | 0 | 통과 | omlx serving, version 0.8.6rc2, apis 둘 다 true, sessions claude·codex supported, tiers opus oQ8e / sonnet·haiku oQ4e, models 2개(loaded·context_window·max_output_tokens·disk_bytes·resident_bytes), memory·load·speed 채움. lmstudio·strata not serving, codex reason "not verified" |
| local status --kind omlx --json / --serving --json | 0 / 0 | 통과 / 통과 | 백엔드 1개 / serving 만 |
| local status (텍스트) | 0 | - | 들여쓴 텍스트 |
| local command omlx --format json | 0 | 통과 | argv [claude, --settings, <profile>], env {}, files mode 0600 holds_secret false, secret by apiKeyHelper, helper [exe, backend-key, omlx] |
| local command omlx | 0 | - | 한 줄: '/opt/homebrew/bin/claude' --settings '<ENV>/claude/profiles/omlx.json' |
| local command omlx --mode oneshot --tier haiku --format json -- --output-format json | 0 | 통과 | model oQ4e, argv 끝 -p --output-format json |
| local command omlx --tool codex --mode oneshot --format json | 0 | 통과 | argv [codex, exec, -p, ccswitch-omlx], secret by model_providers.ccswitch-omlx.auth |
| local check omlx --json | 0 | 통과 | http_status 200 |
| local check omlx --tool claude --json | 0 | 통과 | output_excerpt "OK", 17.7 s |
| local check omlx --tool codex --json | 76 | 통과 | 120 s 시간 제한. 아래 「남은 것」 |
| local run omlx -p "Reply with the single word OK." | 0 | - | stdout "OK" (claude 의 출력) |
| local run omlx -p "…" -- --no-such-flag | 1 | - | claude 의 stderr "error: unknown option '--no-such-flag'" 와 종료 코드 1 이 그대로 나왔다(execv) |
| 위 모든 stdout·stderr·프로필·Codex 프로필을 합친 것에 grep -c -F -f <키 파일> | - | - | 0 |

종료 코드 표 재현(한 줄에 한 번):
| 종료 코드 | error.code | 명령 |
|---|---|---|
| 0 | - | local check omlx --json |
| 64 | usage | local command nope --format json (candidates: omlx, lmstudio, strata, custom) |
| 66 | absent | local status --kind custom --json (custom 미선언) |
| 69 | not_serving | local command strata --format json |
| 72 | tool_unavailable | local command strata --tool codex --format json |
| 73 | cannot_write | CLAUDE_CONFIG_DIR/profiles 를 파일로 만든 뒤 local command omlx --format json |
| 76 | round_trip_failed | local check omlx --timeout 0.01 --json |
| 77 | key_unavailable | auth.api_key 를 "" 로 바꾼 settings.json 사본으로 local command omlx --format json |
local status 소요: 전체 0.51 s, --kind omlx 0.04 s, --kind strata 0.03 s.

3. 일부러 깨 보기(되돌렸다):
| 깬 것 | 결과 |
|---|---|
| oMLX 를 듣는 프로세스가 없는 포트 8001 로 가리킨 settings.json 사본 | local command omlx: 종료 코드 69, 실패 문서 {ok false, error.code not_serving}, 프로필 파일 생기지 않음. local run: 69. local status: serving false, sessions reason "not serving" |
| local command strata --tool codex | 72, tool_unavailable |
| 키 0건 검사: backend-key omlx 출력에 같은 grep | 1 (검사가 키를 잡는다) |
| json.tool 검사: 문서 앞 40 바이트만 | json.tool 종료 코드 1 |
포트 8001 사본 폴더는 지웠다.

4. 기존 명령 전후 diff(같은 임시 폴더 설정, k22-before 와 최종 실행 파일을 이어서 실행, 22개 명령: status · status --json · list · models omlx/strata/nope · check omlx/strata/nope · profile omlx(+--tier haiku, --haiku no-such-model, --tier bad, --tool codex, --tool bad) · profile strata(+--tool codex) · profile lmstudio · profile nope · sessions(+--json) · help).
거른 것: 실행 파일 경로를 <EXE>, 임시 폴더를 <ENV> 로 바꿨다. status --json 은 JSONSerialization 이 키를 해시 순서로 쓰므로 키를 정렬해 다시 직렬화했다. profile omlx 의 "resident NNNk" · "> NNNk" 는 <N>k 로 바꿨다. 이 값은 oMLX GET /health 의 final_ceiling 에서 오고, 이전 실행 파일만 돌려도 910k → 876k 로 바뀌었다.
결과: 21개 같음. help 만 4.5.7 이 정한 local 네 줄(한국어 usage)이 더해졌다. 걸러지 않은 원문으로는 status --json(키 순서), profile omlx 2개(resident 값), help 가 달랐다.
profile omlx 가 쓴 omlx.json(written · resident 값 제외)과 profile omlx --tool codex 가 쓴 ccswitch-omlx.config.toml 도 전후 같다.

5. 요청 수(settings.json 사본의 port 를 18001 로 바꾸고 18001 에서 8000 으로 넘기는 계수 프록시로 셌다):
| 명령 | 전 | 후 |
|---|---|---|
| profile omlx | 8 (/health 4, /v1/models/status 3, /api/status 1) | 4 (/health 2, /v1/models/status 1, /api/status 1) |
| switch omlx --no-autostart | 6 | 4 |
| profile omlx --tool codex | 3 | 3 |
| check omlx | 3 | 3 |
| local status --kind omlx --json | - | 5 (/health, /v1/models/status, /api/status, POST /v1/messages {}, POST /v1/responses {}) |
| local command omlx --format json | - | 4 |
| local check omlx --json | - | 3 |
남은 /health 2회: discoverOMLX 와 omlxResidency 가 각각 GET /health 를 보낸다. 같은 응답을 나눠 쓰려면 Backend 가 /health 본문을 가져야 해서 이 카드에서 하지 않았다.

6. 파일별 diff 요약(d0779a7..ea7bec6, 7 files, +984 −92):
| 파일 | 바꾼 것 |
|---|---|
| LocalCLI.swift (신규, 658줄) | local status · command · run · check, 인자 해석, 종료 코드 표, 실패 문서, 정렬된 키 JSON |
| Engine.swift | SessionBackend · discoverForSession(한 번 discovery + oMLX settings 한 번 읽기), writeSessionProfile(profile 과 local command 가 함께 부름), SessionFailure, roundTrip(check 와 local check --tool api 가 함께 부름), globalSelection(gatherStatus 와 local status 가 함께 부름), policyFor · writeProfileFile · switchToOMLX 가 source 를 받아 다시 discover 하지 않음 |
| CLI.swift | local 분기, profile 이 writeSessionProfile 을 부름(출력 문구 유지) |
| Core.swift | ModelInfo 에 loaded · maxOutputTokens · diskBytes · residentBytes, usage 에 local 네 줄(영어·한국어) |
| Discovery.swift | OMLXSettings 에 maxConcurrentRequests · customCeilingGB · skipsKeyVerification(읽기만), discoverOMLX · resolveOMLXSessionModels 가 settings 를 받음, omlxResidency 가 key 를 받음 |
| HTTPKit.swift | fetchOMLXModelStatus 가 새 ModelInfo 필드를 채움, fetchOMLXServerStatus(GET /api/status), probeRoute(빈 본문 POST 로 경로 유무) |
| CodexProfile.swift | CodexProfileFailure 를 SessionFailure 로 바꿈, codexOffered, writeCodexProfile 이 source 를 받음 |
UIApp.swift 는 바꾸지 않았다.

7. 설계 문서와 달라진 점:
- 4.5.1 「local status 가 gatherStatus 를 부른다」: gatherStatus 에서 global 을 정하는 부분을 globalSelection 으로 떼어 둘이 함께 부른다(c3 답 A).
- 4.8 C6 파일 목록 밖의 Discovery · HTTPKit · CodexProfile 를 고쳤다(c3 답 A).
- local status 의 memory 에 strata 용 kv_cache_bytes 키를 모든 백엔드에 두었다(omlx 는 null).
- notes 와 warnings[].text 는 UI 언어를 따른다(이 Mac 은 한국어). 4.5.6 이 영어로 고정한 것은 키와 열거 값이고 이 둘은 자유 문장이다. 4.5.2 예시의 notes 는 영어 UI 에서 읽은 값이다.
- 4.7 「local command 가 전역 ANTHROPIC_AUTH_TOKEN 경고를 낸다」는 넣지 않았다. k26 이후 세션 프로필이 그 키를 "" 로 써서 전역 값을 가린다.
- local run --cwd 로 들어갈 수 없는 폴더는 64(usage)로 했다. 표에 해당 줄이 없다.

남은 것 · 불확실:
- local check omlx --tool codex 가 두 번 모두 120 s 시간 제한(76). 같은 argv 를 직접 돌린 기록: 한 번은 18 s 에 종료 코드 0 (마지막 메시지 "OK."), 한 번은 90 s 에서 timeout 으로 끊었다. 끊긴 차례의 stderr: 모델이 " OK" 뒤에 "User: …" 로 이어 생성하고 exec 도구 호출을 냈고, Codex 가 "error=unsupported call: exec", "turn interrupted" 를 적은 뒤 종료하지 않았다. 두 차례 모두 "Model metadata for `Qwen4-35B-A3B-oQ4e-mtp` not found" 와 "failed to refresh available models … failed to decode models response" 가 있었다. C5 의 Codex 프로필 · 모델(integrations.codex_model 이 비어 /health default_model oQ4e 를 씀) 쪽 문제로 보며 이 카드에서 고치지 않았다. local check 는 시간 제한으로 끝내고 76 을 냈다.
- 첫 실행의 local check --tool claude 는 120 s 를 넘겨 76 이었다(그때 oMLX active_requests 1~2, 다른 세션 요청과 겹침). 캐시가 빈 Claude Code 첫 요청은 입력 약 2만 6천 토큰이라 4.5.5 의 기본 120 s 가 모자랄 수 있다. 기본값은 설계 문서 값 그대로 두었다.
