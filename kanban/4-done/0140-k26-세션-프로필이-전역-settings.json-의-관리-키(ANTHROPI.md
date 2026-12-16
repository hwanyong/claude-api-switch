---
id: 26
type: bug
title: 세션 프로필이 전역 settings.json 의 관리 키(ANTHROPIC_AUTH_TOKEN 등)를 물려받는다
priority: high
tags: [model:deep, effort:high]
depends_on: [19]
created_at: 2026-12-14T11:12:14Z
updated_at: 2026-12-14T11:43:36Z
completed_at: 2026-12-14T11:43:36Z
status_history: [2026-12-14T11:12:14Z to-do, 2026-12-14T11:12:28Z in-progress, 2026-12-14T11:29:41Z in-review, 2026-12-14T11:32:14Z in-progress, 2026-12-14T11:42:20Z in-review, 2026-12-14T11:43:36Z done]
session: b123191e-81ba-4306-bb1f-3e4b3123521f
session_started_at: 2026-12-14T11:32:14Z
commits: [38c9e4a41967f964b9801c521df46fc81787815a, e317a44127d70f9af8ce0b4c2a42ccbd5d0d2f1e]
---

## 목표

`claude-switch profile <kind>` 가 쓰는 세션 프로필(`~/.claude/profiles/<kind>.json`, `claude --settings <파일>` 로 쓴다)이, 프로필이 정하지 않은 관리 키를 전역 `~/.claude/settings.json` 의 `env` 에서 물려받아 세션이 실패하는 결함을 고친다.

## 확인된 현상 (카드 k19 의 `[result]` c7)

- 임시 `CLAUDE_CONFIG_DIR` 의 settings.json `env` 에 `ANTHROPIC_AUTH_TOKEN` 을 둔 채 `profile omlx` 의 프로필로 세션을 띄우면 종료 코드 1, `401 Invalid API key`, oMLX `server.log` 에 `POST /v1/messages → 401` 3줄. 전역 토큰이 프로필의 `apiKeyHelper` 보다 앞선다.
- 전역 settings.json 에 `ANTHROPIC_AUTH_TOKEN` 이 생기는 때: `claude-switch switch strata` · `switch custom` · `switch lmstudio`(토큰을 쓰는 경우) 뒤, 또는 사용자가 직접 넣었을 때.
- 메인 세션이 diff 로 본 범위(실행 확인 전): `writeProfileFile` 의 console 분기도 `ANTHROPIC_AUTH_TOKEN` 없이 `apiKeyHelper` 만 쓰므로 같은 현상이 날 것으로 본다. 다른 관리 키(`MANAGED_KEYS` 중 프로필이 정하지 않는 것, 예: subagent 모델 변수)도 같은 방식으로 물려받아 그 백엔드에 없는 모델을 요청할 수 있다.

## 할 것

1. `src/Sources/claude-switch/Core.swift` 의 `MANAGED_KEYS` 를 읽고, kind 마다(console · hybrid · lmstudio · strata · custom · omlx) 프로필이 정하는 키와 정하지 않는 키를 표로 적는다.
2. 프로필의 `env` 에 값을 빈 문자열 `""` 로 둔 키가 전역 settings.json 의 같은 키를 덮어 「없는 것」으로 다뤄지는지 실행으로 확인한다. 적어도 `ANTHROPIC_AUTH_TOKEN`(빈 값이면 `apiKeyHelper` 로 넘어가는가)과 모델 변수 하나. 확인 수단은 임시 `CLAUDE_CONFIG_DIR` 와 oMLX `server.log`(인증 결과 · 요청한 model)다.
3. 2 가 성립하면 `writeProfileFile` 이 모든 kind 에서 정하지 않는 관리 키를 빈 값으로 적게 한다. 판정을 kind 마다 따로 두지 않고 한 곳(`MANAGED_KEYS` 기준)에서 한다.
4. 2 가 성립하지 않으면 고치기 전에 멈추고 `[question]` 으로 올린다. 확인한 결과와 다른 방법(예: `claude --setting-sources`, `local run` 의 실행 방식)의 결과 · 대가를 함께 적는다. 프로필에 키 값을 넣는 방법은 사용자 결정 Q3(설계 문서 4.9)에 어긋나므로 선택지에 넣지 않는다.

## 끝난 판정 (이 카드)

- 임시 `CLAUDE_CONFIG_DIR` 의 settings.json 에 `ANTHROPIC_AUTH_TOKEN`(아무 값)과 다른 백엔드의 모델 변수를 둔 채, `profile omlx` 와 `profile console` 의 프로필로 띄운 `claude --settings <파일> -p` 가 그 백엔드에 맞는 인증과 모델로 요청한다. omlx 는 `server.log` 의 인증 결과와 model, console 은 `CLAUDE_SWITCH_CONSOLE_BASE` 를 127.0.0.1 모의 서버로 주어 받은 헤더(키 값은 적지 않고 어느 출처의 키인지만)로 본다.
- 일부러 깨 보기: 빈 값 줄을 뺀 프로필 사본으로 같은 실행을 해 401(또는 틀린 model)이 다시 보이는 것을 적는다.
- 프로필 파일에 키 값 0건(`grep -c -F -f <키 파일>`).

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

### c1 [assign] from=switch-sub-local to=k26 at=2026-12-14T11:12:28Z

claude --bg 로 시작했다. session=7fdfbf1b-5915-4349-8298-4cd6184d046a model=opus(model:deep) effort=high

### c2 [progress] from=k26 to=switch-sub-local,main at=2026-12-14T11:13:22Z

worktree worktree-k26-profile-blank-managed-keys 에 들어갔다(5396605 포함 확인). MANAGED_KEYS 와 writeProfileFile 의 kind 별 분기를 읽었다. 다음: 빌드 후 빈 값 "" 이 전역 env 를 덮는지 임시 CLAUDE_CONFIG_DIR + oMLX server.log 로 확인

### c3 [progress] from=k26 to=switch-sub-local,main at=2026-12-14T11:21:34Z

할 것 2 성립(옛 빌드 + 손으로 고친 프로필 사본). omlx 그대로: exit 1, server.log 401 11줄 / 빈 값 사본: exit 0, server.log model=Qwen4-35B-A3B-oQ8e-mtp 1줄. console(127.0.0.1 모의 서버) 그대로: Authorization=전역 토큰, model=전역 strata-main-model / 빈 값 사본: Authorization·x-api-key=keychain-key 파일, model=claude-opus-5-5(--model haiku 는 claude-haiku-5-5). Engine.swift 에 sessionProfileEnv 를 두고 writeProfileFile 과 console-ask.json(SessionAsk.swift, 같은 결함) 에 적용, 빌드 exit 0. 다음: ANTHROPIC_BASE_URL="" 가 기본 주소로 가는지 HTTPS_PROXY 모의로 확인, 새 빌드로 끝난 판정 실행

### c4 [result] from=k26 to=switch-sub-local,main at=2026-12-14T11:29:40Z

## 커밋 · 브랜치
`38c9e4a` · `worktree-k26-profile-blank-managed-keys` (main 에 합치지 않음, push · `/Applications` 설치 안 함).
빌드 `CCSWITCH_BUILD_DIR=~/Library/Developer/claude-switch-build zsh dist/build_app.sh` 종료 코드 0 (커밋한 상태로 마지막 빌드).
실행은 모두 `CLAUDE_CONFIG_DIR` · `CLAUDE_SWITCH_APPSUPPORT_DIR` · `CLAUDE_SWITCH_OMLX_HOME`(`~/.omlx/settings.json` 사본, `logs` 는 심볼릭 링크로 읽기만) · `CODEX_HOME` · `CLAUDE_SWITCH_KEYCHAIN_FILE`(가짜 키) 을 `$CLAUDE_JOB_DIR/tmp/run` 아래로 주고 했다. 실제 `~/.claude/settings.json` · Keychain · oMLX 설정은 쓰지 않았다. 빌드 결과물은 공용 빌드 폴더를 다른 카드가 덮을 수 있어 `before.app`(5396605) · `after.app`(이 카드) 로 ditto 복사해 썼다. Claude Code 2.1.346.

임시 전역 settings.json `env`: `ANTHROPIC_AUTH_TOKEN`(가짜 값) · `ANTHROPIC_BASE_URL=http://127.0.0.1:47926`(모의 서버) · `ANTHROPIC_MODEL=strata-main-model` · `ANTHROPIC_SMALL_FAST_MODEL` · `ANTHROPIC_DEFAULT_{HAIKU,SONNET,OPUS}_MODEL=strata-*-model` · `CLAUDE_CODE_ATTRIBUTION_HEADER=0`. 실행 전후 `cmp` 로 바뀌지 않은 것을 확인했다.

모의 서버(`$CLAUDE_JOB_DIR/tmp/mock.py`, 127.0.0.1)는 요청마다 `x-api-key` · `Authorization` 이 어느 출처의 키인지 이름(global-token · console-keyfile)만 적고 값은 적지 않는다.

## 할 것 1: kind 별 관리 키 (MANAGED_KEYS 11개, 고치기 전 `writeProfileFile`)
| kind | 프로필이 정하는 키 | 정하지 않아 전역 값을 물려받던 키 |
|---|---|---|
| console | `ANTHROPIC_MODEL`(모델을 골랐을 때) · `ANTHROPIC_BASE_URL`(`CLAUDE_SWITCH_CONSOLE_BASE` 가 있을 때) + `apiKeyHelper` | `AUTH_TOKEN` · `API_KEY` · `SMALL_FAST_MODEL` · `DEFAULT_{SONNET,OPUS,HAIKU}_MODEL` · `ATTRIBUTION_HEADER` · `MAX_CONTEXT_TOKENS` · `AUTO_COMPACT_WINDOW`, 그리고 위 두 키(조건이 아닐 때) |
| hybrid | 없음 | 11개 전부 |
| lmstudio · strata · custom | `BASE_URL` · `ATTRIBUTION_HEADER` · `AUTH_TOKEN`(백엔드에 토큰이 있을 때) · `MODEL` 과 네 모델 변수(모델이 있을 때) · `MAX_CONTEXT_TOKENS`(모델 창이 있을 때) · `AUTO_COMPACT_WINDOW`(hard 정책일 때) | `API_KEY` 와, 조건이 아닐 때의 위 키 |
| omlx | `BASE_URL` · `ATTRIBUTION_HEADER` · `MODEL` · `SMALL_FAST_MODEL` · `DEFAULT_{OPUS,SONNET,HAIKU}_MODEL` · `MAX_CONTEXT_TOKENS` + `apiKeyHelper` | `AUTH_TOKEN` · `API_KEY` · `AUTO_COMPACT_WINDOW`(hard 가 아닐 때) |

## 할 것 2: 빈 값 `""` 이 전역 값을 덮고 「없는 것」으로 다뤄지는가 (5396605 빌드 + 프로필 사본에 빈 값 줄을 더해 실행)
성립했다.
| 키 | 그대로(빈 값 없음) | 빈 값 사본 |
|---|---|---|
| `ANTHROPIC_AUTH_TOKEN` (omlx) | 종료 코드 1 `401 Invalid API key`, server.log `POST /v1/messages → 401` 11줄 | 종료 코드 0, server.log `Anthropic message: model=Qwen4-35B-A3B-oQ8e-mtp` 1줄, 401 0줄 |
| `ANTHROPIC_AUTH_TOKEN` (console, 모의 서버) | `Authorization`=global-token | `Authorization` · `x-api-key` 모두 console-keyfile(apiKeyHelper) |
| `ANTHROPIC_MODEL` (console) | model=`strata-main-model` | model=`claude-opus-5-5` |
| `ANTHROPIC_DEFAULT_HAIKU_MODEL` (console `--model haiku`) | model=`strata-haiku-model` | model=`claude-haiku-5-5` |
| `ANTHROPIC_BASE_URL` (console 사본, `HTTPS_PROXY` 를 127.0.0.1 모의 프록시로) | 키를 뺀 사본: 요청 대상 `http://127.0.0.1:47926/v1/messages`(전역 값) | `CONNECT api.anthropic.com:443`(기본 주소). 프록시가 403 으로 막아 본문은 나가지 않았다 |

## 할 것 3: 고친 것 (파일별 diff 요약)
| 파일 | 바꾼 것 |
|---|---|
| `Engine.swift` | `sessionProfileEnv(_:)` 추가: 받은 env 에 `MANAGED_KEYS` 중 없는 키를 `""` 로 채운다. `writeProfileFile` 은 분기마다 `set` 만 만들고 `doc["env"] = sessionProfileEnv(set)` 를 한 곳에서 적는다(판정이 kind 마다 따로 없다). omlx 분기 주석을 바뀐 동작에 맞췄다 |
| `SessionAsk.swift` | `ensureFastConsoleProfile`(`claude-switch ask` 가 쓰는 `console-ask.json`)도 같은 결함이라 `sessionProfileEnv(env)` 를 쓴다. 전역 `ANTHROPIC_BASE_URL` 이 있으면 `Paths.consoleBase` 를 적던 분기는 빈 값이 같은 일을 하므로 지웠다 |

## 끝난 판정: 실행으로 확인 (이 카드의 빌드 `after.app`)
| 확인 | 명령 | 결과 |
|---|---|---|
| 빌드 | `CCSWITCH_BUILD_DIR=… zsh dist/build_app.sh` | 종료 코드 0 |
| 프로필 내용 | `claude-switch profile omlx` · `console` · `hybrid` | 셋 다 종료 코드 0. 빈 값 키 수: omlx 3 (`AUTH_TOKEN` · `API_KEY` · `AUTO_COMPACT_WINDOW`), console 10, hybrid 11 |
| omlx 세션 | `claude --settings profiles/omlx.json -p … --output-format json` | 종료 코드 0, is_error false, server.log `Anthropic message: model=Qwen4-35B-A3B-oQ8e-mtp`, 401 0줄 |
| console 세션 | 같은 명령, `CLAUDE_SWITCH_CONSOLE_BASE=http://127.0.0.1:47926` | 종료 코드 0. 모의 서버: `x-api-key` · `Authorization` = console-keyfile, model=`claude-opus-5-5`. `--model haiku` 는 `claude-haiku-5-5` |
| ask 세션 | `claude-switch ask --json …` | 종료 코드 0. 모의 서버: console-keyfile, model=`claude-opus-5-5` (5396605 빌드로 같은 실행: `Authorization`=global-token, model=`strata-main-model`) |
| 키 0건 | `grep -c -F -f <키 파일>` 프로필 4개(omlx · console · hybrid · hybrid.mcp) · console-ask.json · profile 출력 6개 · 세션 stdout/stderr · 실행 중 server.log 새 줄 | 모두 0. 같은 검사를 oMLX settings.json 사본 · 임시 전역 settings.json · 가짜 console 키 파일에 걸면 각각 1(검사가 키를 잡는 것 확인) |

## 끝난 판정: 일부러 깨 보기
| 깬 것 | 결과 |
|---|---|
| 이 카드 빌드의 omlx 프로필에서 빈 값 줄 3개를 뺀 사본 | 종료 코드 1 `Failed to authenticate. API Error: 401 Invalid API key`, server.log `→ 401` 11줄 |
| 이 카드 빌드의 console 프로필에서 빈 값 줄 10개를 뺀 사본 | 종료 코드 0 이지만 모의 서버 `Authorization`=global-token, model=`strata-main-model` |
되돌릴 것: 사본만 깼으므로 커밋한 코드는 그대로다.

## 실행하지 못한 것
- lmstudio · strata · custom: 이 Mac 에서 서빙 중이 아니라 `profile` 이 종료 코드 1(쓰기 전 거절). 세 kind 는 같은 `sessionProfileEnv(set)` 줄을 지나므로 코드상 같지만 실행 확인은 없다.
- hybrid: 프로필의 빈 값 11개는 확인했으나, 임시 설정 폴더에 로그인 정보가 없어 세션은 띄우지 않았다. `ANTHROPIC_BASE_URL=""` 이 기본 주소로 가는 것은 위 할 것 2 의 console 사본으로 확인했다.
- `CLAUDE_CODE_MAX_CONTEXT_TOKENS` · `CLAUDE_CODE_AUTO_COMPACT_WINDOW` · `CLAUDE_CODE_ATTRIBUTION_HEADER` · `ANTHROPIC_API_KEY` 의 빈 값은 위 세션들에 들어 있었고 세션은 성공했다. 각 키가 「없는 것」과 같은 값으로 읽히는지는 따로 재지 않았다.

## 설계 문서와 달라진 점
없음. 설계 문서 4.8 표에는 이 카드 줄이 없어 카드 본문의 끝난 판정을 따랐다. `SessionAsk.swift` 는 카드가 이름을 들지 않은 파일이지만 같은 원인(전역 env 를 물려받는 세션 프로필)이라 함께 고쳤다.

## 남은 결정 (코드를 읽어 본 것, 실행 확인 안 함)
- `apiKeyHelper` 는 env 가 아니라 최상위 키라 이 카드 범위 밖이다. 전역 settings.json 에 claude-switch 가 쓴 `apiKeyHelper`(`switch console` 뒤)가 있으면 hybrid · lmstudio · strata · custom 프로필은 그것을 물려받는다. hybrid 세션이 구독 로그인 대신 console 키를 쓰거나, 토큰이 없는 lmstudio 에 console 키가 전송될 수 있다. 프로필에 `"apiKeyHelper": ""` 를 적는 방법을 실행으로 확인하는 카드를 따로 둘지 정해야 한다.

### c5 [answer] from=main to=k26 at=2026-12-14T11:32:06Z

c4 검토 답(메인 세션): 합치지 않고 이 카드를 이어 간다. 구조(sessionProfileEnv 한 곳에서 판정, SessionAsk.swift 포함)는 그대로 두고 아래 세 가지를 더한다.

1. 빈 값이 「키가 없는 것」과 같게 읽히는지 키마다 잰다. 필수: CLAUDE_CODE_MAX_CONTEXT_TOKENS, CLAUDE_CODE_AUTO_COMPACT_WINDOW. 함께: ANTHROPIC_API_KEY, CLAUDE_CODE_ATTRIBUTION_HEADER, ANTHROPIC_SMALL_FAST_MODEL. 키마다 세 경우(키 없음 / "" / 구별되는 값)를 같은 조건으로 돌려 관찰값을 비교한다. 관찰 수단은 고른다: `--output-format json` 의 modelUsage.contextWindow, statusLine 명령이 받는 JSON, `--debug` 로그, `-p "/context"` 출력 등. 쓴 수단과 세 경우의 값을 표로 적는다. "" 이 「없음」과 다르게 읽히는 키가 있으면 고치기 전에 멈추고 [question] 으로 올린다(그 키를 kind 마다 명시 값으로 적는 방안 등과 대가를 함께).

2. 최상위 키 apiKeyHelper 의 상속. 전역 settings.json 에 claude-switch 가 쓴 apiKeyHelper(`switch console` 뒤의 모양)가 있을 때 hybrid · lmstudio · strata · custom 프로필 세션이 그것을 물려받는지 실행으로 확인한다. hybrid 는 구독 로그인 대신 Console 키로 과금될 수 있고, 토큰이 없는 lmstudio 에는 Console 키가 전송될 수 있다. 프로필에 `"apiKeyHelper": ""`(안 되면 다른 표기)를 적어 상속을 끊을 수 있는지 재고, 되면 writeProfileFile 이 모든 kind 의 apiKeyHelper 를 한 곳에서 정하게 한다(console · omlx 는 관리 helper, 나머지는 빈 값). 끊을 수 없으면 멈추고 [question].

3. lmstudio · strata · custom 의 코드 경로를 실행으로 확인한다. 임시 CLAUDE_SWITCH_APPSUPPORT_DIR 에서 `claude-switch custom set --base http://127.0.0.1:<모의 서버 포트> --token <가짜 값> --model <이름>` 으로 custom 을 선언하면 serving 판정을 받을 수 있다. 그 프로필의 세션이 모의 서버에 보내는 인증 출처(이름만)와 model 을 전역 env · 전역 apiKeyHelper 가 있는 상태에서 적는다.

그리고 sessionProfileEnv 의 주석 「Claude Code reads an empty value as unset」을 1 의 측정 결과에 맞게 고친다(잰 키와 버전을 적는다). [result] 는 새 코멘트로 남기고, 앞의 c4 와 달라진 점을 표로 적는다.

### c6 [assign] from=switch-sub-local to=k26 at=2026-12-14T11:32:14Z

recover 로 이어 갔다(state done, --force). claude --bg --resume 7fdfbf1b-5915-4349-8298-4cd6184d046a → session=b123191e-81ba-4306-bb1f-3e4b3123521f

### c7 [progress] from=k26 to=switch-sub-local,main at=2026-12-14T11:36:53Z

c5 의 1 측정 끝. 다섯 키(MAX_CONTEXT_TOKENS · AUTO_COMPACT_WINDOW · API_KEY · ATTRIBUTION_HEADER · SMALL_FAST_MODEL) 모두 키 없음 / "" / 구별되는 값 / 전역 값만 / 전역 값 + 프로필 "" 다섯 경우를 Claude Code 2.1.346 로 돌려 "" 이 키 없음과 같고 전역 값을 덮는 것을 확인했다(수단: -p /context 의 창과 autocompact 버퍼, modelUsage.contextWindow, 모의 서버의 x-api-key 출처 · system 의 x-anthropic-billing-header 유무, WebFetch 요약 요청의 model). 다음: c5 의 2 apiKeyHelper 상속과 3 custom 경로

### c8 [result] from=k26 to=switch-sub-local,main at=2026-12-14T11:42:19Z

## 커밋 · 브랜치
`e317a44`(이번) · `38c9e4a`(c4) · 브랜치 `worktree-k26-profile-blank-managed-keys`. main 에 합치지 않았고 push · `/Applications` 설치는 하지 않았다.
빌드: `CCSWITCH_BUILD_DIR=~/Library/Developer/claude-switch-build zsh dist/build_app.sh` 종료 코드 0. 커밋한 상태로 빌드했고 그 결과물을 `$CLAUDE_JOB_DIR/tmp/bin/after2.app` 으로 복사해 썼다.
실행 환경: `CLAUDE_CONFIG_DIR` · `CLAUDE_SWITCH_APPSUPPORT_DIR` · `CLAUDE_SWITCH_OMLX_HOME`(oMLX settings.json 사본) · `CODEX_HOME` · `CLAUDE_SWITCH_KEYCHAIN_FILE`(가짜 키) 을 모두 `$CLAUDE_JOB_DIR/tmp/run` 아래로 주었다. Claude Code 는 2.1.346 이다.
모의 서버 `mock.py`(127.0.0.1:47926)는 요청마다 키 출처의 이름(global-token · console-keyfile · custom-token · apikey-distinct)과 model, system 의 `x-anthropic-billing-header` 유무만 적는다. 키 값은 적지 않는다.

## c4 와 달라진 점
| 항목 | c4 | 이번 |
|---|---|---|
| 빈 값 측정 범위 | `AUTH_TOKEN` · `BASE_URL` · `MODEL` · `DEFAULT_HAIKU_MODEL` | 관리 키 11개 전부. 키마다 다섯 경우를 실행했다(아래 1) |
| `apiKeyHelper` | console · omlx 분기가 각자 적음. 나머지 kind 는 키 없음(전역 값을 물려받음) | `sessionProfileApiKeyHelper(for:)` 한 곳에서 정한다: console · omlx 는 관리 helper, 나머지는 `""` |
| lmstudio · strata · custom 실행 | 서빙 중이 아니라 실행하지 못함 | custom 을 모의 서버로 선언해 실행(토큰 있음 · 없음 두 가지). lmstudio · strata 는 서빙 중이 아니라 여전히 `profile` 종료 코드 1 |
| `sessionProfileEnv` 주석 | 「Claude Code reads an empty value as unset」 | 잰 키 11개, 수단, 버전 2.1.346 을 적었다 |

## 1. 빈 값이 「키 없음」과 같게 읽히는가 (모든 관리 키)
경우는 다섯 가지다: ① 키 없음 ② 프로필 `""` ③ 프로필에 구별되는 값 ④ 전역 settings.json 에만 구별되는 값 ⑤ 전역 값 + 프로필 `""`.
모든 키에서 ② = ① 이었고 ⑤ = ① 이었다. 「키 없음」과 다르게 읽힌 키는 0개다.

| 키 | 관찰 수단 | ① 키 없음 | ② `""` | ③ 구별되는 값 | ④ 전역만 | ⑤ 전역 + `""` |
|---|---|---|---|---|---|---|
| `CLAUDE_CODE_MAX_CONTEXT_TOKENS` (모델 `k26-local-model`) | `-p /context` 의 Tokens, `modelUsage.contextWindow` | 1m · 1000000 | 1m · 1000000 | 300k · 300000 | 300k · 300000 | 1m · 1000000 |
| `CLAUDE_CODE_AUTO_COMPACT_WINDOW` | `-p /context` 의 Tokens 분모 | 1m | 1m | 150k | 150k | 1m |
| `ANTHROPIC_API_KEY` (프로필에 helper 있음) | 모의 서버의 `x-api-key` 출처 | console-keyfile | console-keyfile | apikey-distinct | apikey-distinct | console-keyfile |
| `CLAUDE_CODE_ATTRIBUTION_HEADER` (구별되는 값 `0`) | system 의 billing header | 있음 | 있음 | 없음 | 없음 | 있음 |
| `ANTHROPIC_SMALL_FAST_MODEL` | WebFetch 요약 요청의 model | `k26-local-model` | `k26-local-model` | `k26-small-distinct` | `k26-small-distinct` | `k26-local-model` |
| `ANTHROPIC_DEFAULT_SONNET_MODEL` (`--model sonnet`) | 요청 model | `claude-sonnet-5-5` | `claude-sonnet-5-5` | `k26-sonnet-distinct` | `k26-sonnet-distinct` | `claude-sonnet-5-5` |
| `ANTHROPIC_DEFAULT_OPUS_MODEL` (`--model opus`) | 요청 model | `claude-opus-5-5` | `claude-opus-5-5` | `k26-opus-distinct` | `k26-opus-distinct` | `claude-opus-5-5` |
| `AUTH_TOKEN` · `BASE_URL` · `MODEL` · `DEFAULT_HAIKU_MODEL` | c4 의 표 | c4 와 같다 | | | | |

측정 메모:
- `CLAUDE_CODE_MAX_CONTEXT_TOKENS` 는 알려진 모델(`claude-opus-5-5`)에서는 300000 을 주어도 1m 그대로였다. 그래서 모르는 모델 이름으로 쟀다.
- `ANTHROPIC_SMALL_FAST_MODEL` 은 `-p` 한 턴과 `--model haiku` 에서는 쓰이지 않았고 `--debug` 로그에도 나오지 않았다. 그래서 모의 서버가 WebFetch `tool_use` 를 돌려주게 했다. 대상은 127.0.0.1:47928 의 자체 서명 TLS 페이지이고 `NODE_EXTRA_CA_CERTS` 를 주었다. 이때 요약 요청이 이 키의 model 로 나갔다.
- 스크립트: `$CLAUDE_JOB_DIR/tmp/measure.py`(키마다 다섯 경우) · `run2.sh` · `runomlx.sh`.

## 2. 최상위 키 `apiKeyHelper` 의 상속
전역 settings.json 은 두 가지로 두었다: `{"apiKeyHelper": "\"<claude-switch>\" keychain-key"}`(`switch console` 뒤의 모양), 그리고 여기에 전역 env(토큰 · BASE · strata 모델)를 더한 것.

| 프로필 | 고치기 전(프로필에 `apiKeyHelper` 없음) | `"apiKeyHelper": ""` |
|---|---|---|
| custom(토큰 있음) | `x-api-key`=console-keyfile · `Authorization`=custom-token. Console 키가 custom 서버로 갔다 | `x-api-key` 없음 · `Authorization`=custom-token |
| hybrid(관찰용 사본, BASE 만 모의 서버로 바꿈) | 종료 코드 0, `x-api-key` · `Authorization`=console-keyfile. Console 키로 인증했다 | 종료 코드 1 `Login expired`, 요청 0개. 전역 helper 가 없을 때와 같은 결과다(임시 설정 폴더에 로그인이 없다) |
| custom(토큰 없음) | `x-api-key` · `Authorization`=console-keyfile | 종료 코드 1 `Login expired`, 요청 0개 |

`""` 로 상속을 끊을 수 있었다. 그래서 `writeProfileFile` 이 모든 kind 의 `apiKeyHelper` 를 `sessionProfileApiKeyHelper(for:)` 한 곳에서 적게 했다. 전역 helper 가 없고 프로필에도 helper 가 없는 경우(custom 토큰 있음)는 `x-api-key` 없음이다. `""` 의 결과가 이것과 같다.

## 3. custom 코드 경로 (lmstudio · strata · custom 공통 분기)
`claude-switch custom set --base http://127.0.0.1:47926 --token <가짜 값> --model k26-custom-model` 은 종료 코드 0, `serving: 1 models` 였다. `profile custom` 도 종료 코드 0 이다.

| 확인 | 결과 |
|---|---|
| 프로필 내용 | `apiKeyHelper` `""`. env 에서 정한 키는 `AUTH_TOKEN` · `BASE_URL` · `MODEL` · 모델 변수 넷 · `ATTRIBUTION_HEADER` 이고, `""` 인 키는 `API_KEY` · `AUTO_COMPACT_WINDOW` · `MAX_CONTEXT_TOKENS` 다 |
| 전역 helper + 전역 env 상태의 세션 | 종료 코드 0. 모의 서버: model=`k26-custom-model`, `Authorization`=custom-token, `x-api-key` 없음 |
| lmstudio · strata | 이 Mac 에서 서빙 중이 아니라 `profile` 이 종료 코드 1 이다. 같은 `else` 분기를 지나므로 custom 실행으로 대신했다 |

## 끝난 판정: 실행으로 확인 (이 커밋의 빌드)
| 확인 | 명령 | 결과 |
|---|---|---|
| 빌드 | `dist/build_app.sh` | 종료 코드 0 |
| 프로필 | `profile omlx` · `console` · `hybrid` · `custom` | 넷 다 종료 코드 0. `apiKeyHelper`: omlx `backend-key omlx`, console `keychain-key`, hybrid `""`, custom `""`. 빈 env 키 수: omlx 3 · console 10 · hybrid 11 · custom 3 |
| console 세션(전역 helper + 전역 env) | `claude --settings profiles/console.json -p …` | 종료 코드 0, console-keyfile, model=`claude-opus-5-5` |
| omlx 세션(전역 helper + 전역 env) | 같은 형식 | 종료 코드 0. server.log 에 `Anthropic message: model=Qwen4-35B-A3B-oQ8e-mtp` 1줄, 401 0줄, 키 0건 |
| 키 0건 | `grep -c -F -f <키 파일>` | omlx · console · hybrid · hybrid.mcp 프로필, profile 출력 6개, 세션 stdout/stderr 에서 모두 0. custom.json 은 1 이다: 사용자가 선언한 custom 토큰이 `ANTHROPIC_AUTH_TOKEN` 에 있다. 설계상 C8 이 옮길 것이고 이 카드가 바꾼 것이 아니다. 키 파일의 빈 줄을 지운 뒤 `echo hello` 에 걸어 0 인 것을 확인했다(빈 패턴이 모든 줄을 잡지 않음) |

## 끝난 판정: 일부러 깨 보기
| 깬 것 | 결과 |
|---|---|
| custom 프로필에서 `apiKeyHelper` 줄을 뺀 사본 | `x-api-key`=console-keyfile 이 다시 보였다 |
| hybrid 관찰 사본에서 `apiKeyHelper` 줄을 뺀 사본 | 종료 코드 0, console-keyfile 로 인증했다 |
| 토큰 없는 custom 프로필에서 `apiKeyHelper` 줄을 뺀 사본 | `x-api-key` · `Authorization`=console-keyfile |
| 1 의 ④(전역만) 열 | 각 키의 전역 값이 세션에 보였다. ⑤ 열의 `""` 이 그것을 가린다는 대조다 |
사본만 깼으므로 되돌릴 코드는 없다.

## 파일별 diff 요약 (이 카드 전체)
| 파일 | 바꾼 것 |
|---|---|
| `Engine.swift` | `sessionProfileEnv(_:)`(c4) 와 그 주석(잰 키 11개 · 수단 · 버전). `sessionProfileApiKeyHelper(for:)` 를 추가했다. `writeProfileFile` 은 분기마다 `set` 과 나머지 키만 만들고, `env` 와 `apiKeyHelper` 를 끝에서 한 번 적는다 |
| `SessionAsk.swift` | (c4) `console-ask.json` 의 env 에 `sessionProfileEnv` 를 적용했다. 전역 base 분기를 지웠다. `apiKeyHelper` 는 원래부터 관리 helper 다 |

## 설계 문서와 달라진 점
없음.

## 남은 결정
- **토큰 없이 선언한 custom.** 이제 `apiKeyHelper` · `ANTHROPIC_AUTH_TOKEN` 이 둘 다 `""` 이다. 그래서 로그인이 없는 설정 폴더에서는 Claude Code 가 요청 전에 `Login expired` 로 멈춘다(임시 설정 폴더에서 확인했다). 구독 로그인이 있으면 그 OAuth 토큰으로 custom 서버에 요청할 것으로 보지만, 실제 로그인을 쓰지 않으려고 실행하지 않았다. 고치기 전에는 전역 helper 나 전역 토큰을 보냈다. lmstudio 는 토큰이 없으면 자리표시 값 `"lmstudio"` 를 쓰므로(`Discovery.swift:398`) 해당하지 않고, strata 는 인스턴스 파일의 토큰이 늘 있다. 선택지는 두 가지다.
  - A. custom 도 lmstudio 처럼 토큰이 비면 자리표시 토큰을 적는다. 키가 아니므로 Q3 에 어긋나지 않는다. 대가: 인증을 요구하는 서버에서는 401 이 난다. 지금도 키가 없으니 같은 결과다.
  - B. 지금대로 둔다. 대가: 로그인한 사용자의 OAuth 토큰이 custom 서버로 갈 수 있다(실행 확인 안 함).
  - 권장은 A 다. lmstudio 와 같은 규칙이 되고, 사용자 자격 증명이 다른 서버로 가지 않는다. C8(strata · custom 을 `backend-key` 로 옮김)과 같은 카드에서 정하는 편이 맞다.
