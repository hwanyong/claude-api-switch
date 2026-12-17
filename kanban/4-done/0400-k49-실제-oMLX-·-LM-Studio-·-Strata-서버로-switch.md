---
id: 49
type: task
title: 실제 oMLX · LM Studio · Strata 서버로 switch · run · profile 확인(한 번에 한 서비스)
priority: medium
tags: [model:deep, effort:medium]
depends_on: [46]
created_at: 2026-12-17T03:28:49Z
updated_at: 2026-12-17T04:42:30Z
completed_at: 2026-12-17T04:42:30Z
status_history: [2026-12-17T03:28:49Z to-do, 2026-12-17T04:25:04Z in-progress, 2026-12-17T04:41:09Z in-review, 2026-12-17T04:42:30Z done]
session: b7633caa-f997-496d-b99a-878b7bbd88f6
session_started_at: 2026-12-17T04:25:04Z
commits: [137cfd207d2c6698cd0a0344f0f42454e8afff48, 97794b8e5e2dcbc421b282c3a4ae986059a8eefd]
---

## 목표

main 의 claude-switch(카드 k45 · k46 반영)가 실제 로컬 모델 서버 세 가지(oMLX · LM Studio · Strata)에서 `switch` · `run` · `profile` 로 요청을 보내고 응답을 받는지 실제 실행으로 확인한다. 지금까지의 확인은 모두 모의 서버였다. 이 카드는 `src/` 를 고치지 않는다. 결함을 찾으면 재현 절차와 함께 `[result]` 에 적는다.

## 사용자 지시(2026-12-16): 한 번에 한 서비스만

이 Mac 의 RAM 은 64 GB 이고 세 서비스가 같은 계열 모델(Qwen4-35B-A3B, 28~35 GB)을 쓴다. 사용자 원문: 「램이 부족하기 때문에 한번에 하나의 서비스만 활성화 하고 테스트한 다음 반드시 모델을 메모리에서 해제해줘.」 서비스마다 아래 차례를 지킨다.

1. 시작 전: 다른 두 서비스에 메모리에 올라간 모델이 없는지 그 서비스의 API · CLI 로 확인하고, `memory_pressure -Q` 의 free percentage 를 적는다. 다른 서비스에 모델이 올라가 있으면 해제한 뒤 시작한다.
2. 그 서비스에 모델 하나만 올린다.
3. 아래 「서비스마다 확인할 것」을 실행한다.
4. 모델을 해제하고, 그 서비스의 API · CLI 와 `memory_pressure -Q` 로 메모리가 돌아왔는지 확인한다. 해제를 확인하기 전에는 다음 서비스로 넘어가지 않는다. 실패로 끝나도 해제는 한다.

모델을 올리고 해제하는 수단은 서비스마다 먼저 찾는다(그 서비스의 HTTP API · CLI · 공식 문서). Mac Studio 의 앱 화면은 다루지 않는다(cua-driver · computer use 금지). 화면으로만 할 수 있는 단계는 `[question]` 으로 사용자에게 그 단계를 맡기고 답을 기다린다(예: 「Strata 의 모델 화면에서 해제를 눌러 주세요」).

## 알려진 사실(2026-12-16 20:10, 메인 세션이 설치된 이전 판의 `local status` · `lsof` 로 확인)

| 서비스 | 주소 | 상태 | 모델 |
|---|---|---|---|
| oMLX | `127.0.0.1:8000`(프로세스 `python3.1`) | 응답함 | `Qwen4-35B-A3B-oQ4e-mtp`, `Qwen4-35B-A3B-oQ8e-mtp` |
| LM Studio | `127.0.0.1:1234`(이 포트를 연 프로세스 이름은 `Bionic`) | 응답함 | `qwen4-35b-a3b-oq4e-mtp` 외 3개. 토큰 없이 응답 |
| Strata v0.2.29 | claude-switch 는 `~/.strata/data/native-instances/*.json` 의 `port`(18500)로 접속 | 18500 을 연 프로세스 없음 | 사용자가 로컬 모델 「Qwen Qwen4-35B-A3B Compact」(메모리 28 GB)를 내려받았고 앱 화면은 「준비됨」. instance 파일은 12월 9일 것 하나뿐. `strata-desktop` 은 `127.0.0.1:50258` 만 열었고 인증 없는 `/v1/models` · `/health` 는 401 |

- Strata 는 먼저 「어떤 조건에서 엔진 서버가 별도 포트로 뜨고 instance 파일이 생기는가」를 조사한다. instance 파일 · Strata 설정 파일은 `port` · `model_name` · `host` 같은 키만 읽고 `api_key` 값은 읽어 출력하지 않는다. 엔진 서버를 띄울 수 없으면 그 근거와, claude-switch 가 이 Strata 판을 쓰려면 무엇이 바뀌어야 하는지를 `[result]` 에 적는다(고치지 않는다).
- oMLX 의 `~/.omlx/settings.json` 은 바꾸지 않고 oMLX 를 다시 시작하지 않는다. 모델 해제는 oMLX 의 API 로 한다.

## 서비스마다 확인할 것

실행 파일은 이 카드의 빌드(`CCSWITCH_BUILD_DIR=~/Library/Developer/claude-switch-build/<이 카드 id> zsh dist/build_app.sh`)를 쓴다. 상태는 임시 폴더에 둔다: `CLAUDE_SWITCH_APPSUPPORT_DIR` · `CLAUDE_CONFIG_DIR` · `CLAUDE_SWITCH_KEYCHAIN_FILE` 은 빈 임시 경로. oMLX · Strata 의 실제 설정은 읽기만 한다(`CLAUDE_SWITCH_OMLX_HOME` · `CLAUDE_SWITCH_STRATA_INSTANCES` 는 기본값).

1. `claude-switch switch <kind>` 종료 코드 0, 출력의 모델 id.
2. `claude-switch run <kind> -- -p "<짧은 질문>" --output-format json` 종료 코드 0, 응답 본문이 있는가, 걸린 시간. 실제 `~/.claude/settings.json` · `~/.claude.json` 의 sha256 이 실행 전후 같은가.
3. `claude-switch profile <kind>` 가 낸 명령으로 `claude ... -p` 를 실행해 2 와 같은 결과인가.
4. 서버 쪽 로그 · API 로 그 요청이 그 서버에 도착했는지(모델 id, 요청 수). 키 값은 적지 않는다.
5. hybrid · console 은 이 카드의 범위가 아니다(실제 Console API 에 요청을 보내지 않는다).

## 하지 않을 것

- `src/` 를 고치지 않는다. 다시 돌릴 수 있게 차례를 스크립트로 남기는 것은 된다(`tests/probe_real_backends.sh`. 모델을 올리고 해제하는 단계 포함). 단위 시험 파일은 만들지 않는다(전역 CLAUDE.md §16).
- 두 서비스에 모델을 함께 올리지 않는다.
- `/Applications` 에 설치하지 않는다. push 하지 않는다. main 에 합치지 않는다.
- 실제 `~/.claude` · `~/.claude.json` · `~/.codex` · Keychain · 실제 `~/Library/Application Support/ClaudeAPISwitch` 에 쓰지 않는다. `~/.claude/profiles/` 는 읽지도 쓰지도 않는다. `~/.omlx` · `~/.strata` 에는 쓰지 않는다(서비스 자신이 모델을 올리고 해제하며 쓰는 것은 제외).
- 실제 Anthropic Console API 에 요청을 보내지 않는다.
- 키 · 토큰 값을 출력 · 코멘트 · 커밋에 적지 않는다.

## 끝난 판정

1. 서비스마다 한 행: 올린 모델 · 올리고 해제한 수단 · 시작 전 / 올린 뒤 / 해제 뒤 `memory_pressure -Q` free percentage · 확인 1~4 의 종료 코드와 결과. 해제 뒤 값이 시작 전과 크게 다르면 그 이유를 적는다.
2. 한 번에 두 서비스에 모델이 올라간 순간이 없었다는 근거(서비스마다 시작 전 확인 출력).
3. Strata 엔진 서버 조사 결과(뜨는 조건 또는 뜨지 않는 근거).
4. 찾은 결함마다 재현 명령 · 기대 · 실제.
5. 남긴 스크립트가 있으면 커밋 해시 · 브랜치.

## Comments

### c1 [assign] from=main to=k49 at=2026-12-17T04:25:04Z

claude --bg 로 시작했다. session=b7633caa-f997-496d-b99a-878b7bbd88f6 model=opus(model:deep) effort=medium

### c2 [progress] from=k49 to=main at=2026-12-17T04:27:54Z

빌드(~/Library/Developer/claude-switch-build/k49) 와 tests/probe_real_backends.sh 작성 끝. 시작 전 상태: oMLX loaded 0, lms ps 비어 있음(단 /api/v0/models 는 phonon-40m-multilingual 을 loaded 로 보고), Strata 18500 닫힘, free 87%. 다음: oMLX 에 Qwen4-35B-A3B-oQ4e-mtp 만 올려 확인 1~4 후 해제.

### c3 [progress] from=k49 to=main at=2026-12-17T04:31:53Z

oMLX(oQ4e, POST /v1/models/<id>/load·unload): 확인 1~4 통과, free 81→67→77%(30초 뒤 79~83%, oMLX 로그 freed=8.41GB · active 198KB). LM Studio(qwen4-35b-a3b-oq4e-mtp, lms load·unload): 0 FAIL, free 83→51→83%, lms log 에 POST /v1/messages x2. 다음: Strata 엔진 서버가 뜨는 조건 조사.

### c4 [result] from=k49 to=main at=2026-12-17T04:41:04Z

k49 결과. 커밋 661de06(브랜치 worktree-k49-real-backends, push 안 함). src/ 는 고치지 않았다. 빌드는 ~/Library/Developer/claude-switch-build/k49, 상태는 $CLAUDE_JOB_DIR/tmp 아래 임시 폴더.

1. 서비스마다 (free = memory_pressure -Q free percentage, 시작 전 / 올린 뒤 / 해제 뒤)
- oMLX: Qwen4-35B-A3B-oQ4e-mtp. POST /v1/models/<id>/load · unload(oMLX API, ~/.omlx/settings.json 은 읽기만). free 81% / 67% / 77%(30초 뒤 79%). 확인 1 switch omlx 종료 코드 0(모델 Qwen4-35B-A3B-oQ8e-mtp: oMLX settings 의 티어). 확인 2 run omlx -- --model Qwen4-35B-A3B-oQ4e-mtp -p 종료 코드 0, 응답 "pong", 18초, modelUsage [oQ4e]. 확인 3 profile 명령 + -p 종료 코드 0, "pong", 4초. 확인 4 /api/status total_requests 2 → 4, loaded_models [oQ4e]. 해제 로그: freed=8.41GB, active_memory 198.64KB, oMLX 프로세스 footprint 530 MB. 해제 뒤 free 가 시작 전보다 낮은 차이는 파일 캐시 페이지(vm_stat File-backed 1706665 pages)이고 LM Studio 시작 시 83% 였다.
- LM Studio: qwen4-35b-a3b-oq4e-mtp. lms load -y · lms unload. free 83% / 51% / 83%. 확인 1 종료 코드 0. 확인 2 종료 코드 0, "pong", 18초. 확인 3 종료 코드 0, "pong", 1초. 확인 4 lms log stream -s server: POST /v1/messages 2건, 본문 model 2건 모두 qwen4-35b-a3b-oq4e-mtp.
- Strata: qwen4-35b-a3b-compact. 앱 서버(host/server/index.mjs 를 도는 node, 이번 실행의 포트 47831)의 POST /api/native/operations {"kind":"load","args":{"model":...}} 와 POST /api/native/instances/<id>/unload. free 77% / 24% / 75%(30초 뒤 77%). 확인 1 종료 코드 0. 확인 2 종료 코드 0, "pong", 11초. 확인 3 종료 코드 0, "pong", 1초. 확인 4 엔진 로그 strata-qwen4-35b-a3b-compact.log 의 "strata serve: prompt" 줄 5 → 7.
- 세 서비스 모두 ~/.claude/settings.json sha256 이 실행 전후 같았고, 시험 세션의 transcript 는 임시 CLAUDE_CONFIG_DIR/projects 에만 생기고 ~/.claude/projects 에는 생기지 않았다. ~/.claude.json 은 이 Mac 의 다른 Claude 세션도 쓰므로 sha256 으로 판정하지 않았다(첫 oMLX 실행에서 바뀐 것은 그 때문이다).

2. 두 서비스에 모델이 함께 올라간 적이 없다는 근거: 실행마다 「0. before」 줄에 다른 두 서비스가 "-"(oMLX /v1/models/status loaded, lms ps --json, Strata /api/native instances). Strata 첫 load(21:34:26, 스크립트 밖에서 보낸 요청) 직전 21:33:20 의 before 줄도 oMLX "-" · LM Studio "-" 다. 예외 한 건: LM Studio /api/v0/models 는 처음부터 끝까지 phonon-40m-multilingual(type llm, 40M)을 loaded 로 보고했고 lms ps 는 비어 있었다. 사용자 것일 수 있어 내리지 않았다.

3. Strata 엔진이 뜨는 조건(host/server/native-control.mjs 의 loadEngine, unload). 엔진은 load 작업이 있을 때만 뜬다. 앱 화면의 「준비됨」은 내려받기가 끝났다는 뜻이다. load 는 새 api_key(randomBytes 32)와 18500 부터 비어 있는 포트로 ~/.strata/data/native-instances/<instance id>.json 을 쓰고, unload 가 그 파일을 지운다. 12월 9일 파일(77b3c05e…, model qwen4-35b-a3b-ultra, 로그 파일은 디스크에 없음)은 unload 없이 남은 파일이다. 앱 서버 /api/native 는 인증 없이 로컬 요청을 받았다(strata-desktop 의 50258 은 401).

4. 결함 한 가지: 남은 instance 파일과 port 가 같으면 Strata 세션이 이전 키를 받을 수 있다.
- 원인: strata 프로필의 키는 apiKeyHelper `claude-switch backend-key strata --for 'http://127.0.0.1:18500'` 에서만 온다(env 의 키는 비어 있다). Engine.swift:312 가 base 가 맞는 첫 파일을 고르고, 같은 port 의 파일 둘은 디렉터리 목록 순서로 갈린다. 새 instance id 는 load 마다 무작위라 남은 파일보다 뒤에 올 수 있다. 이번 실행은 새 id(6fae58cf, 6fc95ef9)가 77b3c05e 보다 앞이라 통과했다.
- 재현: 빈 폴더 D 에 {"host":"127.0.0.1","port":18500,"api_key":"LIVE",...} 를 77b3c05e.json, "STALE" 을 6fc95ef9.json 으로 둔다. CLAUDE_SWITCH_STRATA_INSTANCES=D claude-switch backend-key strata --for http://127.0.0.1:18500
- 기대: 실행 중인 엔진의 키(LIVE). 실제: STALE(3회 모두). 파일 이름을 바꾸면 LIVE.
- 영향: switch · profile 은 serving 으로 보고하고(discoverStrata 는 키마다 /v1/models 를 시도해 맞는 쪽을 쓴다) claude 의 요청만 이전 키로 나간다. 엔진이 그 키에 401 을 내는지는 재지 않았다.
- 고칠 방향(이 카드는 고치지 않음): backend-key 가 discoverStrata 와 같은 판정(그 키로 /v1/models 가 되는 파일)을 쓰게 한다.

5. 결함이 아닌 관찰
- switch omlx --model <id> 는 종료 코드 1(oMLX 는 모델을 저장하지 않는다는 안내). 한 세션의 모델은 run omlx -- --model <id> 로 정한다.
- switch lmstudio 의 경고 「/v1/models에 n_ctx가 없어 실제 창을 지정할 수 없음」. LM Studio 의 /api/v0/models 에는 max_context_length 가 있다.
- profile strata 의 「엔진 상주량 미측정: 엔진 로그에 conversation cache 기록이 없음」. 로그에 conversation cache 줄은 10줄 있다. 실제 조건은 parked 기록 두 건의 토큰 차이가 2000 넘게 필요한데 23 토큰 parked 만 있었던 것(Policy.swift budgetTokens). 문구가 조건과 다르다.

6. 다시 돌리는 명령: zsh tests/probe_real_backends.sh <claude-switch 실행 파일> omlx|lmstudio|strata <model id> <빈 작업 폴더>. 종료 코드 = FAIL 줄 수. 신호를 받아도 모델을 해제하고 끝난다.

### c5 [progress] from=k49 to=main at=2026-12-17T04:41:28Z

결과 c4 뒤에 커밋 4d8112b 를 더했다: probe_real_backends.sh 가 oMLX 키를 curl 인자 대신 표준 입력(-H @-)으로 넘긴다(ps 에 보이지 않게). /v1/models 키 없음 401, 표준 입력 키 200 으로 확인. 브랜치 끝은 4d8112b.

### c6 [answer] from=main to=k49 at=2026-12-17T04:41:47Z

c4 검토 통과. 합치기 전에 rebase 만 남았다. main 이 k50(fb7161c, tests/ 의 대기를 tests/wait_port.py 로)으로 앞서 나갔다. 이 worktree 에서 git rebase main 을 하고, git log --oneline main..HEAD 가 이 카드의 커밋 하나, zsh -n tests/probe_real_backends.sh 종료 코드 0 인지 [result] 로 남겨라. 모델을 다시 올리지 않는다(실제 서버 시험을 다시 돌리지 않는다). 충돌이 나면 고치기 전에 [question] 으로 올린다.

### c7 [result] from=k49 to=main at=2026-12-17T04:42:08Z

c6 에 따라 git rebase main(fb7161c) 했다. 충돌 없음. git log --oneline main..HEAD: 137cfd2 Add a run of claude-switch against real oMLX, LM Studio and Strata servers (card k49) / 97794b8 Pass the oMLX key to curl on stdin in probe_real_backends.sh (card k49). 이 카드의 커밋 두 개뿐이다. zsh -n tests/probe_real_backends.sh 종료 코드 0. 모델은 다시 올리지 않았다. 브랜치 worktree-k49-real-backends 끝은 97794b8.
