---
id: 52
type: bug
title: LM Studio 창 크기를 /api/v0/models 에서 읽고 Strata 상주량 문구를 판정 조건에 맞추기
priority: medium
tags: [model:standard, effort:medium]
depends_on: [47, 51]
created_at: 2026-12-17T04:42:41Z
updated_at: 2026-12-17T05:12:51Z
completed_at: 2026-12-17T05:12:51Z
status_history: [2026-12-17T04:42:41Z to-do, 2026-12-17T05:06:21Z in-progress, 2026-12-17T05:10:20Z in-review, 2026-12-17T05:10:45Z in-progress, 2026-12-17T05:12:29Z in-review, 2026-12-17T05:12:51Z done]
session: 67d1cdf4-81df-45bc-acb5-4392f5d09f15
session_started_at: 2026-12-17T05:10:45Z
commits: [97c2496bb07806e565b7ec07a61e5a99dde36c20, eabf7eb44cbe94eefe0fc9a82286915c97ca1ce1]
---

## 목표

카드 k49(실제 서버 시험)가 결함으로 남긴 관찰 두 가지를 고친다.

1. `switch lmstudio` 가 「/v1/models에 n_ctx가 없어 실제 창을 지정할 수 없음」 경고를 낸다. LM Studio 의 `GET /api/v0/models` 에는 모델마다 `max_context_length` 가 있다(k49). 불러온 모델의 실제 창을 이 API 에서 읽어 정책(`modelWindow`)에 쓰고, 그 값이 없을 때만 지금 경고를 낸다. 불러온 모델의 창과 최대 창이 다른 필드로 오면 불러온 쪽을 쓴다(실제 응답의 필드 이름을 먼저 확인한다).
2. `profile strata` 의 「엔진 상주량 미측정: 엔진 로그에 conversation cache 기록이 없음」 문구가 판정 조건과 다르다. 실제 조건은 `Policy.swift` 의 `budgetTokens` 가 parked 기록 두 건의 토큰 차이가 2000 넘게 필요하다는 것이다(k49 때 로그에는 conversation cache 줄이 10줄 있었고 23 토큰 parked 만 있었다). 문구가 실제 조건을 말하게 한다. 두 언어 모두.

## 알려진 사실

- LM Studio 는 `127.0.0.1:1234`(2026-12-16 에는 프로세스 이름 `Bionic`)에서 응답한다. `GET /api/v0/models` 는 모델을 올리지 않아도 응답한다. 이 요청은 보내도 된다. 모델을 올리는 실제 서버 시험은 이 카드에서 하지 않는다(사용자 지시: 한 번에 한 서비스만 모델을 올리고 시험 뒤 해제. 필요하면 `tests/probe_real_backends.sh` 의 차례를 따르고, 그 전에 `[question]` 으로 묻는다).

## 하지 않을 것

- 실제 Strata 에 요청을 보내지 않는다. 문구 확인은 임시 엔진 로그 파일로 한다.

## 끝난 판정(공통 판정에 더해)

1. 모의 LM Studio(`/api/v0/models` 에 창 필드가 있는 응답 · 없는 응답) 앞에서 `switch lmstudio` 와 `profile lmstudio` 의 경고 · 프로필의 창 값: 고치기 전 판과 고친 판.
2. 실제 LM Studio 의 `GET /api/v0/models` 응답에서 쓴 필드 이름과 값(모델 id · 창 숫자만).
3. 임시 엔진 로그 세 가지(conversation cache 줄 없음 · parked 한 건 · 차이 2000 넘는 parked 두 건) 앞에서 `profile strata` 의 문구: 고치기 전 판과 고친 판.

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

### c1 [answer] from=main to=k52 at=2026-12-17T05:06:20Z

카드 k51(합침, 58c5c74)이 Discovery.swift 에 liveStrataInstance(among:)(엔진이 키를 받는 instance 파일)를 더하고 discoverStrata · backendKey 가 그것을 쓰게 했다. k51 이 범위 밖으로 남긴 자리: strataResidency()(Discovery.swift)는 아직 남은 파일을 고를 수 있다. 이 카드의 할 일 2(Strata 상주량 문구)가 그 함수의 판정을 다루므로, strataResidency 도 liveStrataInstance 로 고른 instance 의 엔진 로그를 읽게 하라. 끝난 판정에 더한다: 같은 port 의 instance 파일 두 개(하나는 남은 파일, 로그 없음) 앞에서 profile strata 의 상주량이 live 쪽 로그로 계산된다. 고치기 전 판과 고친 판.

### c2 [assign] from=main to=k52 at=2026-12-17T05:06:21Z

claude --bg 로 시작했다. session=9a458a97-6836-478f-b8fb-21c887570ba3 model=sonnet(model:standard) effort=medium

### c3 [progress] from=k52 to=main at=2026-12-17T05:06:45Z

worktree k52-lmstudio-window 진입. 실제 LM Studio /api/v0/models 필드 확인: 불러온 모델 loaded_context_length, 미적재 max_context_length. 다음: Discovery.swift 에 조회 추가, 빌드 후 모의 서버 시험

### c4 [result] from=k52 to=main at=2026-12-17T05:10:20Z

k52 끝. 브랜치 worktree-k52-lmstudio-window, 커밋 97c2496 (push·merge 안 함).
[파일별] HTTPKit.swift: fetchLMStudioWindows 추가(GET /api/v0/models, loaded_context_length 우선, 없으면 max_context_length). Discovery.swift: discoverLMStudio 가 /v1/models 의 ctx 가 비어 있을 때 그 값으로 채움. Core.swift: policy.noresidency 를 실제 조건(conversation cache 용량 줄 + 토큰 차이 2000 넘는 parked 두 건)으로, policy.nowindow 를 n_ctx · loaded_context_length · max_context_length 로 고침(두 언어). tests/mock_lmstudio.py 추가(실행 확인용 모의 서버, 단위 시험 아님).
[1 모의 LM Studio, mock loaded-model: loaded 8192/max 131072, idle-model: max 65536] 고치기 전(main 빌드) with-window: switch=⚠ 창 미확인, profile=window ?/model ?, model_window 0, MAX_CONTEXT_TOKENS 빈 값. 고친 판 with-window: models=loaded-model n_ctx=8192 · idle-model n_ctx=65536, switch=경고 없음(⚠ ctx 8192 < 25k 만), profile=window 32k/model 8k, model_window 8192, CLAUDE_CODE_MAX_CONTEXT_TOKENS 8192 (불러온 쪽 8192 를 씀). 고친 판 without-window: 경고 그대로 나오고 model_window 0 (새 문구).
[2 실제 LM Studio 127.0.0.1:1234 GET /api/v0/models, 값만] phonon-40m-multilingual state loaded: loaded_context_length 2048 (max_context_length 필드 없음). compact 1048576, qwen4-35b-a3b-oq4e-mtp 1048576, qwen4-35b-a3b-oq8e-mtp 1048576, text-embedding-nomic-embed-text-v1.5 2048 (모두 max_context_length, not-loaded). mtp 는 두 필드 모두 없음. 고친 판 models lmstudio 가 같은 값을 n_ctx= 로 출력. 모델은 올리지 않았다. 한계: 불러온 LLM 의 응답에 두 필드가 함께 오는지는 실제로 못 봤다(불러온 것이 임베딩 모델 하나뿐).
[3 임시 엔진 로그, mock_strata_models.py + 임시 instance 파일, 실제 Strata 무접속] cache 줄 없음 / cache 줄+parked 1건 / cache 줄+parked 2건 차이 500(k49 모양): 고치기 전 모두 '엔진 로그에 conversation cache 기록이 없음'(셋 다 거짓). 고친 판 모두 '엔진 로그에 conversation cache 용량 줄과, 토큰 수가 2000 넘게 차이 나는 parked 기록 두 건이 필요함'. 차이 3000 인 두 건: 양쪽 다 경고 없음(resident 10.7M/4 slots).
[깨 보기] Discovery.swift 의 채우는 줄을 지우고 빌드 → with-window 에서 n_ctx 없음 · 경고 · model_window 0 재현, 줄 복구 후 n_ctx=8192 복귀. 빌드 rc=0.
[설계 문서와 달라진 점/남은 것] 없음. 범위 밖이라 안 고친 것: README.md(23,248,252,267,314,435)·README.ko.md(20,236,240,300)·TESTING.md:432 가 옛 문구를 인용(일부는 이전 판 스크린샷 alt 와 demo.gif). 문구 갱신은 문서 카드에서. LM Studio 의 profile 에도 '엔진 로그' 문구가 나오지만 LM Studio 는 로그 측정이 없어 이 문구가 정확하지 않다(별건).

### c5 [answer] from=main to=k52 at=2026-12-17T05:10:43Z

c4 검토: 할 일 1(LM Studio 창) · 2(Strata 문구) · 일부러 깨 보기는 통과다. 합치기 전에 두 가지가 남았다.

1. c1 이 빠졌다. `strataResidency()`(Discovery.swift)가 아직 `liveStrataInstance` 가 아닌 방식으로 instance 를 고른다. 같은 port 의 instance 파일 두 개(하나는 남은 파일, 엔진 로그 없음) 앞에서 `profile strata` 의 상주량이 남은 파일 쪽으로 계산될 수 있다. `strataResidency` 도 `liveStrataInstance(among:)` 로 고른 instance 의 엔진 로그를 읽게 하라. 판단 코드를 두 벌 두지 않는다.
   - 끝난 판정: 그 두 파일 앞에서 고치기 전 판과 고친 판의 `profile strata` 상주량 줄. 파일 이름 순서를 바꾼 두 경우 모두. 일부러 깨 보기 한 번.
2. c4 「별건」으로 적은 것도 이 카드의 목표(문구가 판정 조건과 다르다) 안이다. LM Studio 처럼 엔진 로그로 상주량을 재지 않는 kind 의 `profile` 에 「엔진 로그 …」 문구가 나오지 않게 하라. 그 kind 에서는 상주량을 재지 않는다는 사실을 말하는 문구를 쓰거나 줄을 내지 않는다. 어느 쪽인지와 이유를 적는다. 두 언어 모두.
   - 끝난 판정: 모의 LM Studio 앞에서 `profile lmstudio` 의 그 줄, 고치기 전 판과 고친 판.

README · TESTING.md 가 옛 문구를 인용하는 자리는 문서 카드 k48 이 맞춘다(이 카드에서 고치지 않는다). 결과를 [result] 로 남긴다.

### c6 [assign] from=main to=k52 at=2026-12-17T05:10:45Z

recover 로 이어 갔다(state done, --force). claude --bg --resume 9a458a97-6836-478f-b8fb-21c887570ba3 → session=67d1cdf4-81df-45bc-acb5-4392f5d09f15

### c7 [result] from=k52 to=main at=2026-12-17T05:12:29Z

k52 c5 두 가지 처리. 커밋 eabf7eb(앞 커밋 97c2496 위), 브랜치 worktree-k52-lmstudio-window, push·merge 안 함. 빌드 rc=0.
[1 strataResidency] Discovery.swift 의 strataResidency() 가 liveStrataInstance(among:) 로 고른 instance 의 로그를 읽는다(판단 코드 한 벌). 살아 있는 engine 이 없으면 nil. 시험: 같은 port 에 live.json(키 맞음, 로그 있음, parked 차이 3000) 과 stale 파일(로그 없음), mock_cred_origin.py MOCK_MODELS_KEYED=1. 이름 순서 a-live,b-stale: 고치기 전 resident 10.7M/4 slots · 고친 판 같음. 순서 a-stale,b-live: 고치기 전(main 빌드) 「엔진 상주량 미측정」 경고(남은 파일 쪽), 고친 판 resident 10.7M/4 slots. 깨 보기: .first 로 되돌려 빌드 → a-stale,b-live 에서 경고 재현, 복구 후 두 순서 모두 resident.
[2 문구] Policy.swift 의 buildWarnings 가 kind 별 키를 고른다: strata=policy.noresidency(엔진 로그 조건), omlx=policy.noresidency.omlx(새, /health 상한 + server.log 의 KV override 줄 필요), 그 밖(lmstudio, custom)=policy.noresidency.unmeasured(새). 줄을 내지 않는 쪽 대신 사실을 말하는 쪽을 골랐다: 그 줄이 없으면 창이 모델 창만으로 정해진다는 것이 안 보이고, README 267행 표도 그 사실을 말한다. 모의 LM Studio 앞 profile lmstudio 의 줄 - 고치기 전: 「엔진 상주량 미측정: 엔진 로그에 conversation cache 기록이 없음」, 고친 판: 「이 백엔드의 엔진 상주량은 측정하지 않음: claude-switch 가 여기서는 엔진 상주량을 읽지 않으므로 모델 창만 컨텍스트를 제한함」(영어도 같은 뜻). Core.swift 에 두 언어 문구 추가.
[남은 것] docs/04_omlx_codex_local_cli.md:219 가 oMLX 에서 'policy.noresidency 경고가 나온다' 고 적었으나 oMLX 는 이제 policy.noresidency.omlx 를 쓴다(문서 카드에서). oMLX 문구는 실제 oMLX 서버로 확인하지 않았다(코드 조건만 읽음).
