---
id: 51
type: bug
title: 남은 Strata instance 파일이 같은 포트면 backend-key strata 가 이전 키를 낸다
priority: medium
tags: [model:standard, effort:high]
depends_on: [47]
created_at: 2026-12-17T04:42:40Z
updated_at: 2026-12-17T05:06:16Z
completed_at: 2026-12-17T05:06:16Z
status_history: [2026-12-17T04:42:40Z to-do, 2026-12-17T04:55:51Z in-progress, 2026-12-17T05:05:54Z in-review, 2026-12-17T05:06:16Z done]
session: 0a324f48-2d0a-4ccd-acc4-a011c4ce122b
session_started_at: 2026-12-17T04:55:51Z
commits: [58c5c742f9261216341123b901c2c20a17c37842]
---

## 목표

`claude-switch backend-key strata --for <base URL>` 가 지금 실행 중인 Strata 엔진의 키를 내게 한다. 같은 `port` 의 instance 파일이 여럿일 때(unload 없이 남은 파일) 디렉터리 목록 순서로 고르지 않고, `discoverStrata` 와 같은 판정으로 고른다. 그 판정 코드는 `discoverStrata` 와 `backendKey` 가 같은 함수로 쓴다(두 벌 두지 않는다).

## 알려진 사실(카드 k49 c4)

- Strata 는 모델을 load 할 때마다 `~/.strata/data/native-instances/<무작위 instance id>.json` 에 새 `api_key` 와 18500 부터 비어 있는 `port` 를 쓰고, unload 할 때 그 파일을 지운다. unload 없이 끝나면 파일이 남는다. 사용자의 Mac 에 12월 9일 파일 하나가 그렇게 남아 있다(port 18500).
- strata 프로필의 키는 apiKeyHelper `claude-switch backend-key strata --for 'http://127.0.0.1:18500'` 에서만 온다. `backendKey`(k49 시점 `Engine.swift:312`)는 base 가 맞는 첫 파일을 고른다.
- 재현: 빈 폴더 D 에 `{"host":"127.0.0.1","port":18500,"api_key":"LIVE",...}` 를 `77b3c05e.json`, 같은 내용에 `"STALE"` 을 `6fc95ef9.json` 으로 둔다. `CLAUDE_SWITCH_STRATA_INSTANCES=D claude-switch backend-key strata --for http://127.0.0.1:18500` → 기대 LIVE, 실제 STALE(3회). 파일 이름을 바꾸면 LIVE.
- 영향: `switch` · `profile` 은 serving 으로 보고하고(`discoverStrata` 는 키마다 `/v1/models` 를 시도해 맞는 쪽을 쓴다) Claude Code 의 요청만 이전 키로 나간다.
- `backend-key` 는 Claude Code 가 apiKeyHelper 로 부르므로, 판정에 요청을 더하면 세션의 요청이 그만큼 늦어진다. 파일이 하나일 때 요청을 더할지, 둘 이상일 때만 확인할지는 걸린 시간을 재고 정한다. 정한 것과 근거를 `[result]` 에 적는다.
- 관련 결함(이 카드 범위 밖): instance 파일을 다시 쓰는 도중에 읽으면 Strata 가 없다고 판정한다(k44 측정). 고치지 않는다.

## 하지 않을 것

- 실제 Strata 에 요청을 보내지 않는다. 확인은 모의 서버(`tests/mock_strata_models.py`, 필요하면 키를 확인하게 넓힌다)와 임시 instance 폴더로 한다.
- 사용자의 `~/.strata` 파일을 지우거나 고치지 않는다.

## 끝난 판정(공통 판정에 더해)

1. 위 재현을 두 가지 파일 이름 순서로 실행: 고치기 전 판은 한 순서에서 STALE, 고친 판은 두 순서 모두 LIVE.
2. 파일이 하나일 때 고치기 전 판과 고친 판의 출력이 같다.
3. `backend-key strata` 의 걸린 시간: 파일 하나 · 둘 · 엔진이 응답하지 않을 때, 고치기 전 판과 고친 판.
4. 모의 서버 앞에서 `run strata -- -p` 가 LIVE 키로 요청을 보낸다(모의 서버 로그로 확인, 키 값은 적지 않고 같은지만 적는다).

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

### c1 [assign] from=main to=k51 at=2026-12-17T04:55:51Z

claude --bg 로 시작했다. session=0a324f48-2d0a-4ccd-acc4-a011c4ce122b model=sonnet(model:standard) effort=high

### c2 [progress] from=k51 to=main at=2026-12-17T04:56:27Z

worktree-k51-strata-key-live 에 들어와 dc0045b 포함을 확인했다. Discovery.swift 의 strataInstances · discoverStrata 와 Engine.swift 의 backendKey 를 읽었다. 다음: 고치기 전 판(dc0045b)과 고친 판을 k51 빌드 폴더에 빌드하고, 재현과 걸린 시간을 잰다.

### c3 [result] from=k51 to=main at=2026-12-17T05:05:53Z

브랜치 worktree-k51-strata-key-live, 커밋 58c5c74. 빌드 종료 코드 0(`CCSWITCH_BUILD_DIR=~/Library/Developer/claude-switch-build/k51`).

변경: Discovery.swift 에 `liveStrataInstance(among:)` 를 더했다(GET /v1/models 가 200 인 첫 파일). `discoverStrata` 와 `backendKey` 가 이 함수 하나를 쓴다. `strataInstances` 정렬은 port, path 순(같은 port 에서 디렉터리 목록 순서가 남지 않게). Engine.swift 의 strata 분기는 이름이 맞는 파일이 하나면 요청 없이 그 키, 둘 이상이면 `liveStrataInstance`, 어느 키도 안 받아지면 첫 파일. docs/04 표의 strata 줄에 같은 설명. tests/probe_strata_live_key.sh 를 더했고 tests/mock_cred_origin.py 에 MOCK_MODELS_KEYED=1(GET /v1/models 도 키를 요구)을 더했다(mock_strata_models.py 는 건드리지 않았다. 키 확인과 POST /v1/messages 는 mock_cred_origin.py 가 이미 갖는다). 설계 문서와 달라진 점은 docs/04 의 그 한 줄뿐이다.

판정 1 · 2 (모의 서버 LIVE 키만 받음, 각 5회, stdout 을 키 파일과 cmp):

| 경우 | 고치기 전(dc0045b) | 고친 판 | 한 줄을 되돌린 판 |
|---|---|---|---|
| stale=6fc95ef9, live=77b3c05e | STALE x5 | LIVE x5 | STALE x5 |
| live=6fc95ef9, stale=77b3c05e | LIVE x5 | LIVE x5 | LIVE x5 |
| 파일 하나(live) | LIVE x5 | LIVE x5 | LIVE x5 |
| 파일 하나(stale 키) | STALE x5 | STALE x5 | STALE x5 |
| 둘 다 live 아님 | STALE x5 | STALE x5 | STALE x5 |
| 포트에 아무것도 안 뜸 | STALE x5 | STALE x5 | STALE x5 |

종료 코드는 전부 0. `tests/probe_backend_key.sh` 출력은 고치기 전 판과 고친 판이 diff 로 같다(46줄).

판정 3, `backend-key strata` 걸린 시간(ms, 최소~최대):

| 경우 | 고치기 전 | 고친 판 |
|---|---|---|
| 파일 하나, 엔진 응답 | 6 | 5~6 |
| 파일 둘, live 가 뒤 | 6~7 | 17~20 |
| 파일 둘, live 가 앞 | 5~6 | 13~14 |
| 파일 하나, 포트 닫힘 | 5~6 | 6 |
| 파일 둘, 포트 닫힘 | 6~7 | 15~17 |
| 파일 하나, 엔진이 응답 안 함(2회) | 6~7 | 7 |
| 파일 둘, 엔진이 응답 안 함(2회) | 6~7 | 30058~30068 |

정한 것: 파일이 하나면 요청을 더하지 않는다. 같은 파일 하나에 요청 한 번을 더한 비용을 `local command strata`(discoverStrata 한 번)로 쟀다: 엔진 응답 14~22 ms, 포트 닫힘 15~24 ms, 엔진이 응답 안 함 15031~15047 ms(fetchModels 가 헤더 세 가지를 5 초 제한으로 각각 시도). 파일이 하나일 때는 순서가 결과를 바꾸지 않으므로 얻는 것이 없고, 응답 없는 엔진 앞에서 apiKeyHelper 가 15 초 걸릴 수 있어 요청을 더하지 않는다. 둘 이상일 때만 확인하고, 응답 없는 엔진 앞에서는 파일마다 15 초(둘이면 30 초)가 든다. 그 엔진 앞에서는 Claude Code 의 요청도 어차피 실패하므로 받아들였다. 줄이려면 fetchModels 가 시간 초과 뒤 나머지 헤더 시도를 건너뛰어야 하는데 discoverStrata 에도 걸려 이 카드 밖이다.

판정 4: `run strata -- -p "say hi"`(파일 둘, 모의 서버가 LIVE 만 받음). 고치기 전: 종료 코드 124(60 초 제한), POST /v1/messages 7회, 전부 stale 키(길이 34, LIVE 는 33). 고친 판: 종료 코드 0, stdout MOCK_A_OK, POST /v1/messages 1회, x-api-key=LIVE authorization=LIVE. run stdout · stderr · 모의 서버 로그에서 키 값 grep -c 는 0.

일부러 깨 보기(§8 ③): Engine.swift 의 strata 줄을 `key = first.apiKey` 로 되돌려 빌드(k51-break)하면 위 표의 STALE x5 와 run 종료 코드 124 가 다시 나왔고 되돌렸다.

범위 밖에서 본 것: `strataResidency()`(Discovery.swift)와 `discoverStrata` 의 응답 없을 때 `insts.first` 도 같은 남은 파일을 고를 수 있다. 고치지 않았다. 실제 Strata 에 요청을 보내지 않았고 `~/.strata` 도 읽지 않았다.
