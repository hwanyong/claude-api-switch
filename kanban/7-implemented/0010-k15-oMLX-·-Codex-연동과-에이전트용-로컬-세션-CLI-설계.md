---
id: 15
type: decision
title: oMLX · Codex 연동과 에이전트용 로컬 세션 CLI 설계
priority: high
tags: [model:top, effort:medium]
depends_on: []
created_at: 2026-12-14T09:50:38Z
updated_at: 2026-12-14T13:25:19Z
status_history: [2026-12-14T09:50:38Z to-do, 2026-12-14T09:50:45Z in-progress, 2026-12-14T10:05:30Z decided, 2026-12-14T13:25:19Z implemented]
session: c141dec3-bac1-4e26-a223-a7b02e2369d7
session_started_at: 2026-12-14T09:50:45Z
commits: [e58135071b1bec5f18611244e96e549667072d14, 3393289e3ffdf307b69a444fccc9483cf40b3bef]
---

## 목표

claude-switch 에 세 가지 기능을 넣기 위한 설계 문서를 쓰고, 사용자가 정할 것을 `[question]` 으로 올린다. 답을 받은 뒤 설계 문서를 확정해 이 카드의 브랜치에 커밋한다. 구현은 하지 않는다.

## 사용자 요청 (2026-12-14, 원문)

「두가지 통합 방식이 switch 앱에 적절히 적용되길 원해. 그리고 외부 프로그램이 사용 가능한 로컬 AI 세션이 있는지 CLI로 확인하는 기능과 세션 실행 코드를 얻어갈 수 있는 기능이 필요해. 즉 AI가 shell 명령어를 통해 로컬 세션을 조사해서 직접 실행할 수 있는 다양한 CLI 기능이 필요한거야.」

「두 가지 통합 방식」은 사용자가 같은 날 보낸 oMLX 「Integrations」 화면의 Claude Code 와 Codex 다.

- Claude Code: `'/Applications/oMLX.app/Contents/MacOS/omlx-cli' launch claude`. Mode Local. Opus tier `Qwen4-35B-A3B-oQ8e-mtp`, Sonnet tier · Haiku tier `Qwen4-35B-A3B-oQ4e-mtp`(Haiku 는 화면 설명이 「Used for background tasks and tool calls」). 화면의 launcher 값: `ANTHROPIC_BASE_URL='http://127.0.0.1:8000'` · `ANTHROPIC_AUTH_TOKEN`(가려짐) · `ANTHROPIC_DEFAULT_OPUS_MODEL` · `ANTHROPIC_DEFAULT_SONNET_MODEL` · `ANTHROPIC_DEFAULT_HAIKU_MODEL` · `API_TIMEOUT_MS=3000000` · `CLAUDE_CODE_DISABLE_NONESSENTIAL_TRAFFIC=1` · `claude --disallowedTools LSP`. Claude Desktop 스위치 켬(claude-opus / claude-sonnet / claude-haiku 별칭), `omlx-cli launch claude_desktop`.
- Codex: Default model 은 선택하지 않았다. CLI `omlx-cli launch codex`, Desktop app `omlx-cli launch codex_app`.
- 두 연동이 함께 쓰는 MCP 「Config Path」(비어 있다).
- 티어 값은 `~/.omlx/settings.json` 의 `claude_code.mode` · `opus_model` · `sonnet_model` · `haiku_model` · `desktop_enabled` 에 있다(메인 세션이 2026-12-14 에 읽었다).

## 배경

- k12 의 `[result]`(c4): `kanban/4-done/0090-k12-oMLX-연동-사실-조사와-티어별-모델-추천.md`. oMLX API 사실(`/v1/messages` · tool_use · thinking · count_tokens 200, 인증 헤더, 키 위치 `~/.omlx/settings.json` 의 `auth.api_key`, `/v1/models` · `/v1/models/status` · `/api/status` · `/health` 형식, launcher 가 넣는 값과 이유)과 §5 「구현 카드에 필요한 결정」 일곱 가지의 권장안.
- k14 의 `[result]`(c4): `kanban/4-done/0100-k14-oQ8e-mtp-를-최대-사양으로-두고-티어별-모델-다시-추천.md`. 모델 크기 · 속도.
- 메인 세션의 정정(2026-12-12): oMLX 메모리 상한은 고정값이 아니다. `/Applications/oMLX.app/Contents/Resources/omlx/process_memory_enforcer.py` 15~17줄이 `Ceiling = min(static_ceiling, dynamic_ceiling, metal_cap_effective)`, `dynamic_ceiling = omlx_phys + free + inactive + active file cache` 로 적는다. 잰 값은 31.6~48.4 GB 였다. k12 의 「고정값」 문장은 틀렸다.
- 지금 CLI(`claude-switch help`, 설치본): `status [--json]` · `list` · `switch <kind>` · `ask` · `sessions [--all] [--json]`(Claude Code 세션 ID 목록, `cc-ask -s` 용) · `install-cli` · `console …` · `keychain-key` · `mcp-server` · `custom …` · `models <kind>` · `check <kind>` · `profile <kind> [--model id]`(세션 프로파일 생성 + 명령 출력) · `policy` · `watch` · `statusline` · `backups` · `restore`.
- Codex: `/opt/homebrew/bin/codex`, `codex-cli 0.177.4`. `/Applications/Codex.app` 은 없다.
- oMLX 연동 코드: `/Applications/oMLX.app/Contents/Resources/omlx/integrations/` 의 `base.py` · `claude.py` · `claude_desktop.py` · `claude_desktop_app.py` · `codex.py` · `codex_app.py`.

## 할 일

1. 읽는다: claude-switch 소스(`src/Sources/claude-switch/` 의 `CLI.swift` · `Engine.swift` · `Discovery.swift` · `Policy.swift` · `Store.swift` · `HTTPKit.swift` · `SessionAsk.swift` 등), oMLX 의 위 연동 코드, Codex CLI 의 설정 방식(`codex --help`, `~/.codex/config.toml` 형식. 키 값은 출력하지 않는다).
2. 설계 문서를 쓴다. 경로는 `docs/` 의 기존 번호(`git ls-files docs`)를 이어 정한다. 문서가 다룰 것:
   - **a. Claude Code 의 oMLX 백엔드.** kind 이름, 감지, 티어 모델의 SSOT(oMLX 의 `claude_code.*` 를 읽을지, claude-switch `Store` 에 둘지), 키(apiKeyHelper 로 그 자리에서 읽기), 컨텍스트 창(`/v1/models/status` 의 `max_context_window`, 티어 모델의 최솟값), 컨텍스트 정책 입력, launcher 와 같은 설정(LSP deny · `useAutoModeDuringPlan` false · NONESSENTIAL_TRAFFIC 미사용), 전역 전환과 세션별 프로필의 관계. k12 §5 의 권장안을 표로 옮기고 바꾼 것은 이유를 적는다.
   - **b. Codex 연동.** `omlx-cli launch codex` 가 Codex 를 oMLX 로 향하게 하는 방법(설정 파일 · provider · 환경 변수 · API 형식), Codex 가 쓸 수 있는 claude-switch 백엔드(oMLX, 그리고 LM Studio · Strata · custom 은 Codex 가 요구하는 API 를 내는지 확인한 것만), claude-switch 가 만들 것(Codex 프로필 · 실행 명령), `codex_app` 이 하는 일(Codex.app 은 설치되어 있지 않다).
   - **c. 에이전트용 CLI.** AI 가 shell 명령으로 (1) 지금 쓸 수 있는 로컬 백엔드와 상태(serving 여부, 모델, 티어 배정, 컨텍스트 창, 메모리 상한과 사용량, 처리 중 · 대기 요청 수, 동시 요청 수)를 조회하고, (2) 백엔드별로 claude · codex 세션의 실행 명령을 shell 줄과 JSON(env · argv) 두 형식으로 얻고, (3) 세션을 직접 띄우고(대화형 · `claude -p` · `codex exec` 같은 단발), (4) 왕복을 확인하는 명령. 명령 이름과 플래그(기존 `sessions` 는 Claude Code 세션 ID 목록이므로 겹치지 않게), JSON 의 형식(버전 필드 포함), 종료 코드, 비대화형 동작(묻지 않음 · 출력 형식 고정), 비밀 처리(키 값을 출력하지 않는다. 실행 명령은 실행할 때 키를 얻는다), 기존 `profile` · `status --json` · `models` · `check` 를 넓힐지 새로 만들지, 에이전트가 claude-switch 자체를 찾는 방법(`install-cli` 의 `~/.local/bin`).
   - **d. 구현 카드 나누기.** 카드마다 고칠 파일, 같은 파일을 고치는 카드의 순서, 실행으로 확인할 방법(단위 시험을 쓰지 않는다. 전역 CLAUDE.md §16).
   - 문서의 JSON 예시는 지금 이 Mac 의 실제 응답 모양으로 쓴다. 키 값은 가린다.
3. 사용자가 정할 것을 `[question]` 으로 올린다. 질문마다 선택지 2~4개, 각 선택지의 결과와 대가, 권장안과 이유. 후보: 티어 모델의 SSOT, CLI 명령 이름, 실행 명령에 키를 넣을지, Codex 가 쓸 백엔드 범위, claude-switch 가 세션을 직접 띄울지 명령만 낼지.
4. 답을 받으면 문서를 고쳐 이 세션의 브랜치에 커밋한다. main 에 합치지 않는다(메인 세션이 `uk merge` 로 합친다).

## 하지 않을 것

- 구현 코드를 쓰지 않는다. `~/.omlx` · `~/.codex` · `~/.claude/settings.json` 을 바꾸지 않는다. 모델을 내려받지 않는다. push · 설치를 하지 않는다.
- 키 · 토큰 값을 어디에도 적지 않는다.
- Strata 에 요청을 보내지 않는다.

## 끝난 판정

- 설계 문서가 이 카드의 브랜치에 커밋되어 있고, 모든 `[question]` 의 답이 반영되어 있다.
- `[result]` 에 커밋 해시 · 문서 경로 · 정한 것의 표 · 구현 카드 나누기 안이 있다.

## Comments

### c1 [assign] from=switch-sub-local to=k15 at=2026-12-14T09:50:45Z

claude --bg 로 시작했다. session=c141dec3-bac1-4e26-a223-a7b02e2369d7 model=fable(model:top) effort=medium

### c2 [progress] from=k15 to=switch-sub-local,main at=2026-12-14T09:52:07Z

읽기 1차 끝: claude-switch 의 CLI.swift · Engine.swift · Discovery.swift · Core.swift · Policy.swift · Store.swift · HTTPKit.swift, oMLX integrations 의 base.py · claude.py · codex.py · codex_app.py · claude_desktop_app.py 와 cli.py launch_command, oMLX /health · /v1/models · /v1/models/status · /api/status 응답(키 값은 적지 않음), codex 0.177.4 도움말과 ~/.codex/config.toml 키 이름. 다음: Codex 가 provider 설정으로 보내는 요청 경로를 loopback 수신기로 확인(oMLX 에 생성 요청을 보내지 않는다), SessionAsk.swift · SettingsEditor.swift 읽기, 그 뒤 docs/04 설계 문서 초안.

### c3 [question] from=k15 to=switch-sub-local,main at=2026-12-14T09:59:08Z

설계 문서 초안을 커밋했다: 브랜치 `worktree-k15-omlx-codex-agent-cli-design` 의 e581350, `docs/04_omlx_codex_local_cli.md`. 아래 다섯 가지를 정해 주면 4.9절을 답으로 바꿔 확정한다. 답은 `Q1 A, Q2 A, …` 꼴이면 된다. 답이 올 때까지 문서 확정 커밋 · `[result]` · `uk move k15 decided` 를 멈춘다. 답과 무관한 일은 남아 있지 않다.

**Q1. 티어별 모델(opus · sonnet · haiku)의 소유자** (문서 4.3.2)
- A (권장): oMLX 의 `~/.omlx/settings.json` `claude_code.*` 를 쓸 때마다 읽는다. claude-switch 는 저장하지 않고 `--opus/--sonnet/--haiku` 는 그 호출 한 번에만 적용한다. 결과: 소유자가 한 곳이고 oMLX 화면에서 바꾸면 다음 프로필에 반영된다. 대가: claude-switch 메뉴에서 티어를 바꿀 수 없다(표시만 한다).
- B: claude-switch 의 `config.json`(`StoreConfig`)에 저장한다(k12 §5 의 원래 권장). 결과: 메뉴 · CLI 에서 바꿀 수 있다. 대가: oMLX 의 값과 어긋날 수 있고, oMLX 의 `claude-opus` 등 별칭(Claude Desktop 용)은 oMLX 값을 따르므로 두 도구가 다른 모델을 쓴다.
- C: oMLX 값이 기본이고 claude-switch 에 재정의 값이 있으면 그것을 쓴다. 결과: 둘 다 된다. 대가: 어느 값이 적용됐는지 `tiers.source` 로 매번 확인해야 하고 구현 · 확인 항목이 늘어난다.
- 권장 이유: 사용자가 2026-12-14 에 oMLX 화면에서 이미 정했고, 같은 값을 두 파일에 두면 한쪽만 바뀌는 날 조용히 어긋난다.

**Q2. 에이전트용 CLI 명령 이름** (문서 4.5.1)
- A (권장): 새 그룹 `local`: `local status` · `local command` · `local run` · `local check`. 기존 `status` · `profile` · `check` · `models` · `sessions` 의 출력은 그대로 두고 같은 함수를 부른다. 대가: 명령이 네 개 늘어난다.
- B: 그룹 이름만 `agent` 로 한다(`agent status` …). 결과: 쓰는 쪽이 누구인지 이름에 보인다. 대가: 대상(로컬 백엔드)이 이름에 없고, 사람이 써도 되는 명령인데 이름이 그렇게 읽히지 않는다.
- C: 그룹을 만들지 않고 기존 명령을 넓힌다(`status --json` 에 버전 필드, `profile --format json`, `check --json`, 새 최상위 `run`). 결과: 명령 수가 가장 적다. 대가: `status --json` 의 지금 형식(빈 값이 `""` · `0`, 버전 없음)을 유지하면 새 규칙과 섞이고, 바꾸면 지금 읽는 쪽이 깨진다. official · console · hybrid 가 같은 출력에 들어온다.
- 권장 이유: 「로컬 세션을 조사해 실행한다」는 요청의 범위가 이름 하나에 모이고, 새 출력 규칙(버전 필드 · null · 종료 코드)을 기존 출력과 섞지 않는다.

**Q3. 실행 명령 출력에 키를 넣을지** (문서 4.3.3 · 4.5.3)
- A (권장): 어디에도 넣지 않는다. 출력 · 프로필 파일 · env 모두 키가 없고, Claude Code 는 `apiKeyHelper`, Codex 는 `model_providers.<id>.auth.command` 가 실행 시점에 `claude-switch backend-key <kind>` 를 불러 얻는다. strata · custom 의 프로필에 지금 적히는 토큰도 별도 카드(C8)로 같은 방식으로 옮긴다. 대가: 세션을 실행하는 Mac 에 claude-switch 가 있어야 한다(다른 호스트로 명령을 복사해 쓸 수 없다).
- B: 기본은 A, `--with-secret` 을 주면 env 에 키를 넣어 낸다. 결과: claude-switch 가 없는 환경으로 명령을 넘길 수 있다. 대가: 에이전트의 대화 기록 · 로그에 키가 남는 호출이 생긴다.
- C: omlx 만 A 로 하고 strata · custom 은 지금처럼 프로필 파일(0600)에 토큰을 둔다. 결과: C8 카드가 없다. 대가: 백엔드마다 비밀 처리가 다르고 `files[].holds_secret` 이 true 인 파일이 남는다.
- 권장 이유: 이 명령의 출력은 에이전트의 문맥과 로그에 그대로 들어간다. Codex 가 명령으로 키를 얻는 것은 loopback 수신기로 확인했다.

**Q4. Codex 세션을 제공할 백엔드 범위** (문서 4.4.1)
- A (권장): oMLX 만. 나머지는 `sessions.codex.supported=false`(`not verified`)로 보고하고, 백엔드마다 실제 Codex 왕복을 확인하는 카드를 거쳐 연다. 대가: Strata · LM Studio 에서는 당장 Codex 를 띄울 수 없다.
- B: 서비스 중인 백엔드에 `POST /v1/responses` 빈 본문 탐침을 보내 경로가 있으면 자동으로 제공한다. 결과: 카드 없이 넓어진다. 대가: 경로가 있다는 것과 도구 호출이 든 Codex 턴이 끝난다는 것은 다르다. 확인하지 않은 조합을 「된다」고 보고한다.
- C: 전부 제공하고 실패는 Codex 의 오류에 맡긴다. 대가: `local status` 가 거짓을 보고한다.
- 권장 이유: 오늘 확인한 것은 oMLX 의 경로 존재(422)뿐이고 Strata · LM Studio 는 서버가 꺼져 있었다.

**Q5. claude-switch 가 세션을 직접 띄울지** (문서 4.5.4)
- A (권장): `local command`(명령만 출력)와 `local run`(프로필을 쓰고 `execve` 로 도구를 실행, 종료 코드 전달) 둘 다. 서버 · 앱은 띄우지 않는다(백엔드가 꺼져 있으면 종료 코드 69).
- B: `local command` 만. 결과: claude-switch 는 무엇도 실행하지 않는다. 대가: 에이전트가 JSON 을 해석해 직접 실행해야 하고 「직접 실행할 수 있는」 요청의 절반을 호출자에게 넘긴다.
- C: 단발(`-p`)만 `local run` 으로 하고 대화형은 명령만 낸다. 대가: 규칙이 모드마다 달라진다.
- 권장 이유: 요청이 「조사해서 직접 실행」이고, `execve` 라 claude-switch 가 중간에 남지 않아 stdin · stdout · 신호 · 종료 코드가 도구의 것 그대로다.

### c4 [user-decision] from=main to=k15 re=c3 at=2026-12-14T10:04:39Z

c3 결정: Q1 A, Q2 A, Q3 A, Q4 A, Q5 A (사용자 선택, 2026-12-14 「권유대로 진행」). Q1 티어 모델은 oMLX 의 ~/.omlx/settings.json claude_code.* 를 쓸 때마다 읽는다. Q2 새 명령 묶음 local(status · command · run · check). Q3 키는 어디에도 넣지 않고 실행 시점에 backend-key 로 얻는다(strata · custom 토큰 이전 카드 포함). Q4 Codex 는 omlx 만, 나머지는 각자 확인 카드 뒤에. Q5 local command 와 local run 둘 다.

### c5 [result] from=k15 to=switch-sub-local,main at=2026-12-14T10:05:29Z

설계 문서를 확정했다. 구현은 하지 않았다.

- 확정 커밋: 3393289 (초안 e581350 위). 브랜치 `worktree-k15-omlx-codex-agent-cli-design`. main 에 합치지 않았고 push 하지 않았다.
- 문서: `docs/04_omlx_codex_local_cli.md` (영어, 4.1~4.9절). 결정은 4.9절, 구현 카드는 4.8절.
- 점검: `grep -c` 로 em dash 0건 · oMLX 키 값 0건, JSON 블록 5개 `json.loads` 통과.
- 바꾸지 않은 것: `~/.omlx` · `~/.codex` · `~/.claude/settings.json`. Strata 에 요청을 보내지 않았다.

## 정한 것 (사용자 결정 2026-12-14, Q1~Q5 모두 A)

| # | 정한 것 | 내용 |
|---|---|---|
| Q1 | 티어 모델의 소유자 | oMLX. `~/.omlx/settings.json` `claude_code.*` 를 쓸 때마다 읽는다. claude-switch 는 저장하지 않는다. `--opus/--sonnet/--haiku` 는 그 호출에만 적용한다 |
| Q2 | CLI 이름 | 새 그룹 `local`: `status` · `command` · `run` · `check`. 기존 명령의 출력은 그대로다 |
| Q3 | 키 | 출력 · 프로필 · env 에 넣지 않는다. 실행 시점에 `claude-switch backend-key <kind>` 로 얻는다(Claude Code 는 `apiKeyHelper`, Codex 는 `model_providers.<id>.auth.command`). strata · custom 은 C8 에서 옮긴다 |
| Q4 | Codex 백엔드 | `omlx` 만. 나머지는 `sessions.codex.supported=false`(`not verified`), 종료 코드 72 |
| Q5 | 세션 실행 | `local command`(출력만)와 `local run`(`execve`) 둘 다. 서버 · 앱은 띄우지 않는다 |

## 문서가 정한 그 밖의 것

| 항목 | 내용 |
|---|---|
| kind | `omlx`(메뉴 표시 `oMLX`). present = `~/.omlx/settings.json` 또는 `/Applications/oMLX.app`, serving = `/health` 200 과 키로 `/v1/models/status` 200 |
| 컨텍스트 창 | `/v1/models/status` 의 `max_context_window`, 주 모델과 티어 모델 세 개의 최솟값(지금 1,048,576) |
| 정책 입력 | prefillTps = `/api/status avg_prefill_tps`, bytesPerToken = `~/.omlx/logs/server.log` 의 `KV override` 줄, capMib = `final_ceiling - current_model_memory`. 상한은 동적이므로 프로필은 쓴 시각의 값이다 |
| launcher 대응 | 세션 프로필: `permissions.deny ["LSP"]` · `useAutoModeDuringPlan false` · `API_TIMEOUT_MS` · `CLAUDE_CODE_AUTO_MODE_SERVER=0`. `CLAUDE_CODE_DISABLE_NONESSENTIAL_TRAFFIC` 과 `CLAUDE_CODE_SUBAGENT_MODEL` 은 넣지 않는다. 전역 `switch omlx` 는 `MANAGED_KEYS` 와 apiKeyHelper 만 쓴다 |
| Codex | `$CODEX_HOME/ccswitch-omlx.config.toml`(0600)을 쓰고 `codex -p ccswitch-omlx` · `codex exec -p ccswitch-omlx`. provider id `ccswitch-omlx`. `~/.codex/config.toml` 은 쓰지 않는다. `codex_app` · Claude Desktop gateway 는 구현하지 않는다 |
| JSON | `schema_version: 1`, 모르는 값은 `null`, 단위는 키 이름(`_bytes` · `_tokens` · `_ms` · `_tps`), `--json` 이면 stdout 에 JSON 문서 하나(실패 포함) |
| 종료 코드 | 0, 64 usage, 66 absent, 69 not_serving, 72 tool_unavailable, 73 cannot_write, 76 round_trip_failed, 77 key_unavailable. `local run` 은 도구의 종료 코드 |
| 새 override | `CLAUDE_SWITCH_OMLX_HOME`(확인할 때 `~/.omlx` 대신 쓸 폴더) |

## 구현 카드 나누기 (문서 4.8절)

단위 시험은 쓰지 않는다. 빌드는 `CCSWITCH_BUILD_DIR` 로 로컬 폴더에 쓰고, 파일을 쓰는 실행은 `CLAUDE_CONFIG_DIR` · `CLAUDE_SWITCH_APPSUPPORT_DIR` · `CLAUDE_SWITCH_OMLX_HOME` · `CODEX_HOME` 을 임시 폴더로 준다. 파일 경로는 `src/Sources/claude-switch/` 아래다.

| 카드 | 바꿀 것 | 고칠 파일 | 실행으로 확인 | 일부러 깨 보기 |
|---|---|---|---|---|
| C1 | `omlx` kind · 감지 · 모델과 창. `status` · `list` · `models omlx` · `check omlx` | `Core.swift` · `Discovery.swift` · `HTTPKit.swift` · `Engine.swift` · `CLI.swift` · `Policy.swift` | `status` 에 `omlx serving` 과 모델 2개(1048576 ctx). `models omlx` 에 `claude-opus` · `MarkItDown` 없음. `check omlx` 가 `OK (HTTP 200)` | `CLAUDE_SWITCH_OMLX_HOME` 의 사본에 port 8001: `stopped`. 틀린 키: note `401` |
| C2 | `backend-key <kind>`, managed helper 를 두 하위 명령 모두로 인식 | `CLI.swift` · `Core.swift` · `SettingsEditor.swift` · `Engine.swift` | `backend-key omlx \| wc -c` 가 1 초과, 종료 0. 사용자 `apiKeyHelper` 가 `switch console` 왕복 뒤 남는다(k13 실행 반복) | `auth.api_key` 없는 OMLX_HOME: 출력 없음, 종료 1 |
| C3 | `envSet` 의 티어 형식, `writeProfileFile` 의 omlx 분기(4.3.6), oMLX Residency, `profile omlx` · `policy omlx` | `Engine.swift` · `Policy.swift` · `Discovery.swift` · `CLI.swift` | 프로필에 키 0건(`grep -c`). `claude --settings <file> -p` 가 opus · sonnet · haiku 로 답하고 `server.log` 에 그 티어의 모델 id. 세션 도구 목록에 LSP 없음. 긴 세션 전후 `/health` 로 capMib 가정 대조. 전역 `ANTHROPIC_AUTH_TOKEN` 이 있을 때의 우선순위 확인 | `--haiku no-such-model`: 쓰기 전에 거절. helper 줄을 뺀 프로필: 첫 요청 401 |
| C4 | 전역 `switch omlx` 와 `gatherStatus` 판정 | `Engine.swift` · `SettingsEditor.swift` · `CLI.swift` | 임시 `CLAUDE_CONFIG_DIR` 에서 `switch omlx` → `current: omlx` → `switch official` → 원본과 `diff` 가 빈다 | 사본의 port 를 바꾸고 `switch omlx`: 거절, 파일 그대로 |
| C5 | Codex 프로필 쓰기 | 새 `CodexProfile.swift` · `Core.swift`(`Paths.codexHome`) | 임시 `CODEX_HOME`(config.toml 사본)에서 `codex exec -p ccswitch-omlx` 가 shell 명령 1개를 실행하는 턴을 끝낸다. `config.toml` 바이트 동일. 프로필에 키 0건. 카탈로그 없이 되는지 기록 | `auth.args` 를 없는 kind 로: Codex 가 401 또는 명령 실패를 보고 |
| C6 | `local status · command · run · check`, 종료 코드, `profile` · `check` 가 공유 함수 호출 | 새 `LocalCLI.swift` · `CLI.swift` · `Core.swift` · `Engine.swift` | 모든 JSON 이 `python3 -m json.tool` 통과. 종료 코드 표의 줄마다 1회 재현. `local run omlx -p` 가 도구의 출력과 종료 코드를 낸다. 전체 출력에 키 0건 | 꺼진 백엔드: 69 와 실패 문서. strata 에 `--tool codex`: 72 |
| C7 | 메뉴 항목(4.6절) | `UIApp.swift` · `Core.swift` | Mac mini 또는 시험 VM 에서 vmq 차례를 받고 cua-driver 로 메뉴를 읽는다: oMLX 줄과 복사 항목 2개 | 그 Mac 에서 oMLX 에 접속되지 않을 때: `stopped`, 복사 항목 비활성 |
| C8 | strata · custom 의 프로필과 전역 전환을 `backend-key` 로 | `Engine.swift` · `CLI.swift` · `Discovery.swift` | `profile strata` 에 `ANTHROPIC_AUTH_TOKEN` 없음, 그 프로필의 세션이 답한다(Strata 서비스 중이어야 한다) | 인스턴스 파일 이름 변경: `backend-key strata` 종료 1 |
| C9 | README.md · README.ko.md · `docs/02_design.md` 모듈 표 · TESTING.md | 문서만 | README 절의 명령 줄을 모두 한 번씩 실행 | - |

순서: `Engine.swift` 와 `CLI.swift` 를 C1 · C2 · C3 · C4 · C6 · C8 이 모두 고치므로 이 여섯 장은 C1 → C2 → C3 → C4 → C6 → C8 로 하나씩 한다. C5 는 새 파일과 `Core.swift` 의 `Paths` 만 고치므로 C2 가 합쳐진 뒤 C3 · C4 와 함께 진행할 수 있고 C6 전에 합친다. C7 은 C6 뒤, C9 는 마지막이다.

## 구현 카드로 넘긴 미확인 사항

- oMLX 에서 Codex 의 실제 왕복(도구 호출 포함)은 돌리지 않았다(k16 측정 중이었다). 확인한 것은 `POST /v1/responses` 빈 본문 422 와 loopback 수신기로 본 Codex 의 요청 형식 · `auth.command` 동작이다. → C5
- `permissions.deny ["LSP"]` 가 `--disallowedTools LSP` 와 같은 결과인지, `final_ceiling - current_model_memory` 가 KV 캐시 예산인지. → C3
- 문서의 `autoCompactWindow` 188,000 은 실측 입력으로 계산한 수이고 실행 출력이 아니다. → C3
- LM Studio · Strata 의 `/v1/responses` 는 서버가 꺼져 있어 확인하지 못했다. → Q4 의 백엔드별 확인 카드
