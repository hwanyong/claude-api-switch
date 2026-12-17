---
id: 55
type: bug
title: 응답 없는 엔진 앞에서 fetchModels 가 헤더마다 5초씩 기다리지 않게
priority: medium
tags: [model:standard, effort:medium]
depends_on: [54]
created_at: 2026-12-17T05:36:35Z
updated_at: 2026-12-17T05:44:38Z
completed_at: 2026-12-17T05:44:38Z
status_history: [2026-12-17T05:36:35Z to-do, 2026-12-17T05:40:26Z in-progress, 2026-12-17T05:44:07Z in-review, 2026-12-17T05:44:38Z done]
session: 837e0cea-74f4-4219-8852-e718fb3d67b3
session_started_at: 2026-12-17T05:40:26Z
commits: [90cb31572f0d18b949abe106797d80bef0674834]
---

## 목표

응답하지 않는 엔진 앞에서 `fetchModels`(HTTPKit.swift)가 인증 헤더 세 가지를 시도마다 5초씩 기다려 15초가 걸리는 것을 줄인다. 첫 시도가 시간 초과로 끝나면(연결은 됐는데 응답이 없음) 같은 base 에 대한 나머지 헤더 시도를 하지 않는다. 401 · 403 처럼 응답이 온 실패는 지금처럼 다음 헤더를 시도한다.

## 알려진 사실(카드 k51 측정)

- `local command strata`(discoverStrata 한 번): 엔진 응답 14~22 ms, 포트 닫힘 15~24 ms, 엔진이 응답하지 않음 15031~15047 ms.
- 같은 port 의 Strata instance 파일이 둘이고 엔진이 응답하지 않으면 `backend-key strata`(Claude Code 의 apiKeyHelper)가 30058~30068 ms 걸린다.
- `fetchModels` 를 부르는 자리: discoverStrata · liveStrataInstance(Discovery.swift) 외 다른 kind 의 탐지도 쓴다. 바꾼 동작이 모든 호출 자리에 맞는지 본다.

## 하지 않을 것

- 실제 Strata · oMLX · LM Studio 에 요청을 보내지 않는다. 응답하지 않는 엔진은 연결을 받고 아무것도 보내지 않는 모의 서버로 만든다.
- 시간 제한 값(5초) 자체를 바꾸지 않는다. 바꿔야 한다고 판단하면 측정값과 함께 `[question]` 으로 올린다.

## 끝난 판정(공통 판정에 더해)

1. 엔진이 응답하지 않을 때 · 401 을 낼 때 · 정상일 때 · 포트가 닫혔을 때, `local command strata` 와 `backend-key strata`(파일 하나 · 둘)의 걸린 시간과 결과: 고치기 전 판과 고친 판.
2. 401 을 내다가 두 번째 헤더에서 200 을 내는 모의 서버 앞에서 고친 판도 모델 목록을 받는다.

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

### c1 [answer] from=main to=k55 at=2026-12-17T05:40:25Z

카드 k54(합침, ab7f8c3)가 tests/probe_switch_model.sh 를 더하고 tests/mock_cred_origin.py 에 MOCK_LOG_MODEL=1(요청의 model 을 로그에 남김)을 더했다. 그 둘은 TESTING.md 에 아직 없다. 이 카드가 TESTING.md 의 시험 스크립트 표에 tests/probe_switch_model.sh 와 이 카드가 더하는 확인 스크립트를 함께 적는다(사용법 · 무엇을 확인하는지). 끝난 판정에 더한다: zsh tests/gen_doc_outputs.sh <이 카드 빌드> check 종료 코드 0(k54 의 switch 문구가 문서의 생성 구역과 어긋나지 않는지).

### c2 [assign] from=main to=k55 at=2026-12-17T05:40:26Z

claude --bg 로 시작했다. session=837e0cea-74f4-4219-8852-e718fb3d67b3 model=sonnet(model:standard) effort=medium

### c3 [progress] from=k55 to=main at=2026-12-17T05:40:54Z

worktree k55-fetchmodels-timeout 진입, 기준 커밋 확인. HTTPResp 에 timedOut 을 더하고 fetchModels 가 시간 초과면 나머지 헤더를 건너뛰게 고칠 예정. 다음: main 빌드로 고치기 전 측정

### c4 [result] from=k55 to=main at=2026-12-17T05:44:06Z

커밋 90cb315 · 브랜치 worktree-k55-fetchmodels-timeout. 빌드 종료 코드 0. 고침: HTTPKit.swift HTTPResp.timedOut 추가(URLError.timedOut · 세마포어 시간 초과에서 참), fetchModels 가 시간 초과면 다음 헤더를 건너뜀(401·403 은 지금처럼 다음 헤더). 5초 값 불변. 호출 자리 6곳(discoverStrata·liveStrataInstance·custom·console 캐시·LM Studio 탐지·기동 대기)은 모두 ok 여부만 쓰므로 동작이 맞음. 측정(tests/probe_models_timeout.sh, 모의 서버, 고치기 전 ab7f8c3 빌드 / 고친 빌드): 응답 없음 local command strata 15024→5016 ms(종료 69 동일) · backend-key strata 파일 둘 30036→10018 ms · 파일 하나 6→6 ms(fetchModels 안 부름) · 401 16→16 ms 종료 69 · 정상 17~137→17~147 ms 종료 0 · 포트 닫힘 15→15 ms. 401(x-api-key)→200(Bearer) 모의 서버: 고친 판도 mock-model 을 받음. 일부러 깨기: break 줄을 주석 처리해 빌드하면 15 s 로 되돌아옴 확인 후 복원. gen_doc_outputs.sh check 종료 코드 0. 파일: HTTPKit.swift(+9) · tests/mock_cred_origin.py(MOCK_MODELS_BEARER_ONLY=1, +6) · tests/probe_models_timeout.sh(신규) · TESTING.md(시험 스크립트 표에 probe_switch_model.sh · probe_models_timeout.sh 추가, 섹션 R). 설계 문서와 달라진 점 없음. 남은 사실: 응답 없는 엔진은 요청 한 번당 5초가 남으므로 backend-key 파일 둘은 10초, 시간 제한 값은 바꾸지 않음.
