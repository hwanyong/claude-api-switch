---
id: 54
type: bug
title: switch 가 알리는 모델과 세션이 요청하는 모델을 같게
priority: medium
tags: [model:standard, effort:medium]
depends_on: []
created_at: 2026-12-17T05:36:34Z
updated_at: 2026-12-17T05:40:15Z
completed_at: 2026-12-17T05:40:15Z
status_history: [2026-12-17T05:36:34Z to-do, 2026-12-17T05:36:37Z in-progress, 2026-12-17T05:39:47Z in-review, 2026-12-17T05:40:15Z done]
session: 56781cec-a9de-44ff-bd16-caef531edb0b
session_started_at: 2026-12-17T05:36:36Z
commits: [ab7f8c31dc35832d587b8ce1b49979411cc8e7c0]
---

## 목표

`claude-switch switch <kind>` 가 「선택 완료 → <백엔드> · <모델>」로 알리는 모델이, 그 선택으로 시작한 세션(`claude-switch run <kind>`)이 실제로 요청하는 모델과 같게 한다. 세션이 티어(opus · sonnet · haiku)마다 다른 모델을 쓰면 그 대응을 그대로 알린다.

## 알려진 사실

- 카드 k49 · k53 의 실제 oMLX 시험(`tests/probe_real_backends.sh … omlx Qwen4-35B-A3B-oQ4e-mtp …`): `switch omlx` 출력은 `oMLX · Qwen4-35B-A3B-oQ8e-mtp` 를 선택했다고 적었고, 같은 시험의 `run omlx -- -p …` 결과 `modelUsage` 는 `Qwen4-35B-A3B-oQ4e-mtp` 였다.
- 사용자의 oMLX 설정 `claude_code` 는 opus 티어에 oQ8e, sonnet · haiku 티어에 oQ4e 를 둔다(Discovery.swift 의 `opusModel` 등이 읽는다). 세션 프로필은 `ANTHROPIC_MODEL` · `ANTHROPIC_DEFAULT_{OPUS,SONNET,HAIKU}_MODEL` 등을 쓴다(Engine.swift 의 `sessionProfileEnv` 주석).
- 원인은 아직 조사하지 않았다. 문구의 모델이 어느 값에서 오는지, 프로필이 `ANTHROPIC_MODEL` 에 무엇을 쓰는지, Claude Code 가 `-p` 의 주 모델로 어느 변수를 읽는지부터 확인한다.

## 할 일

1. 원인을 위 세 가지 값으로 밝힌다(`file:line` 과 실제 실행 결과).
2. 고칠 자리를 정한다. 문구가 틀렸으면 문구를, 프로필이 의도와 다른 모델을 요청하게 했으면 프로필을 고친다. 어느 쪽이 의도인지 코드 · 설계 문서(`docs/04_omlx_codex_local_cli.md`)로 정할 수 없으면 고치기 전에 `[question]` 으로 올린다.
3. oMLX 밖의 kind(strata · lmstudio · custom · console)에서도 같은 어긋남이 있는지 같은 방법으로 본다.

## 하지 않을 것

- 실제 oMLX · LM Studio · Strata 에 요청을 보내지 않는다. 확인은 모의 서버(`tests/mock_cred_origin.py` 처럼 받은 요청의 `model` 을 로그에 남기는 것)와 임시 폴더, 실제 `claude -p`(모의 서버로 요청)로 한다.

## 끝난 판정(공통 판정에 더해)

1. 모의 oMLX(티어마다 다른 모델) 앞에서 `switch omlx` 의 출력과, 같은 상태의 `run omlx -- -p "say hi"` 가 모의 서버로 보낸 요청의 `model`: 고치기 전 판과 고친 판. 고친 판은 출력이 알리는 모델과 요청한 모델이 같다.
2. 할 일 3 의 kind 마다 같은 비교 한 줄.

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

### c1 [assign] from=main to=k54 at=2026-12-17T05:36:37Z

claude --bg 로 시작했다. session=56781cec-a9de-44ff-bd16-caef531edb0b model=sonnet(model:standard) effort=medium

### c2 [progress] from=k54 to=main at=2026-12-17T05:37:35Z

worktree 진입, switch 문구 모델(storeSelection→selectedBackend→b.model=opusModel)과 run 주 모델(resolveOMLXSessionModels tier opus)을 코드로 대조함. probe_real_backends.sh:131 이 run omlx 에 --model 을 넘기는 것이 실측 차이의 후보. 다음: 모의 서버로 재현.

### c3 [result] from=k54 to=main at=2026-12-17T05:39:46Z

결론: switch 문구의 주 모델과 세션이 요청하는 주 모델은 어긋나지 않았다. 카드 k49 · k53 의 어긋남은 tests/probe_real_backends.sh:131 이 `run omlx -- --model $MODEL` 로 claude 에 주 모델을 직접 넘긴 탓이다(switch 줄에는 --model 이 없다). 실제 결함은 다른 쪽이다: switch omlx 문구가 opus 티어의 모델만 알려서 sonnet · haiku 티어의 oQ4e 가 안 보였다. 고침: 티어 모델이 서로 다르면 `opus=…, sonnet=…, haiku=…` 로 알린다.
원인(file:line): 문구 모델 = Engine.swift storeSelection → selectedBackend → b.model(Discovery.swift:229 opusModel). 세션 주 모델 = ANTHROPIC_MODEL = resolveOMLXSessionModels(tier .opus)(Engine.swift 의 writeProfileFile omlx 분기). 티어 변수 ANTHROPIC_DEFAULT_{OPUS,SONNET,HAIKU}_MODEL 은 envSet(tiers:) 가 쓴다.
확인(모의 oMLX opus=oQ8e, sonnet=haiku=oQ4e, claude 2.1.350, tests/probe_switch_model.sh <bin> <label> <빈 폴더>, 종료 코드는 모두 0):
| 대상 | 고치기 전(main 빌드) switch 문구 | 고친 판 switch 문구 | 세션 요청 model |
|---|---|---|---|
| omlx | oMLX · oQ8e | oMLX · opus=oQ8e, sonnet=oQ4e, haiku=oQ4e | 기본 oQ8e. --model opus oQ8e, sonnet oQ4e, haiku oQ4e (고치기 전 · 후 같다) |
| custom | 127.0.0.1 · mock-model | 같다 | mock-model |
| strata | Strata · mock-model | 같다 | mock-model |
| console | 콘솔 API 크레딧 · mock-model | 같다 | mock-model |
lmstudio 는 모의 서버로 시험하지 않았다. 코드상 custom · strata 와 같은 분기(envSet 한 모델, sel = model ?? cfg.modelFor ?? b.model)이고 티어 구분이 없다.
깨 보기: 조건을 count > 99 로 바꿔 빌드하면 omlx 문구가 `oMLX · oQ8e` 로 돌아오는 것을 보고 복구했다.
커밋 ab7f8c3, 브랜치 worktree-k54-switch-model-notice. diff: src/Sources/claude-switch/Engine.swift(storeSelection 에 tiers 인자, selectBackend 가 profile.tiers 를 넘김), tests/mock_cred_origin.py(MOCK_LOG_MODEL=1 이면 POST /v1/messages 로그 줄 끝에 model= 추가, 기본 로그는 그대로), tests/probe_switch_model.sh(신규). 설계 문서와 달라진 점 없음(docs 에 oMLX switch 문구 예시가 없다).
남은 일: tests/probe_real_backends.sh 의 omlx `--model` 은 주 모델을 바꾸므로 그 시험의 modelUsage 와 switch 문구를 대조하지 않는 것으로 두었다(이 카드 범위 밖이라 고치지 않았다). 빌드 종료 코드 0.
