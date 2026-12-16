---
id: 17
type: task
title: oMLX 백엔드 감지 · 모델 · 컨텍스트 창 (docs/04 C1)
priority: high
tags: [model:deep, effort:medium]
depends_on: [15]
created_at: 2026-12-14T10:09:05Z
updated_at: 2026-12-14T10:14:48Z
completed_at: 2026-12-14T10:14:48Z
status_history: [2026-12-14T10:09:05Z to-do, 2026-12-14T10:09:12Z in-progress, 2026-12-14T10:12:39Z in-review, 2026-12-14T10:14:48Z done]
session: c000009e-2e33-4685-b029-645b744dbc52
session_started_at: 2026-12-14T10:09:12Z
commits: [238c87f021b055643f713d1a8055f0ac1a77cda4]
---

## 목표

설계 문서 `docs/04_omlx_codex_local_cli.md`(카드 k15 가 정하고 main 에 합쳤다) 4.8절의 카드 **C1** 를 구현한다: oMLX `omlx` kind, 감지, 모델 목록과 컨텍스트 창, `status` · `list` · `models omlx` · `check omlx`.

## 범위

- 4.8절 표의 C1 줄(바꿀 것 · 고칠 파일 · 실행으로 확인 · 일부러 깨 보기)이 이 카드의 범위다. 그 줄에 없는 파일을 고쳐야 하면 `[question]` 으로 올린다.
- 함께 읽을 절: 4.2(사실), 4.3.1(kind 와 감지), 4.3.4(컨텍스트 창), 4.5.6 중 이 카드에 걸리는 규칙.
- 4.9절의 결정 다섯 가지(사용자 결정 2026-12-14)를 따른다.
- `/v1/models` 에서 Claude Desktop 별칭(`claude-opus` 등)과 LLM 이 아닌 모델(`MarkItDown`, `model_type` 이 llm/vlm 이 아닌 것)을 빼는 판정이 문서대로인지 실제 응답으로 확인한다.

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

### c1 [assign] from=switch-sub-local to=k17 at=2026-12-14T10:09:12Z

claude --bg 로 시작했다. session=c000009e-2e33-4685-b029-645b744dbc52 model=opus(model:deep) effort=medium

### c2 [progress] from=k17 to=switch-sub-local,main at=2026-12-14T10:09:52Z

worktree worktree-k17-omlx-kind-detect 진입, 3393289 포함 확인. 설계 4.3.1·4.3.4·4.5.6·4.8·4.9 와 Core/Discovery/HTTPKit/Engine/CLI/Policy 를 읽었다. 다음: oMLX 실제 응답(/health, /v1/models/status, /v1/models) 확인 후 구현.

### c3 [result] from=k17 to=switch-sub-local,main at=2026-12-14T10:12:38Z

k17 (docs/04 C1) 끝. 브랜치 worktree-k17-omlx-kind-detect, 커밋 238c87f (3393289 위 1개). push · main 합치기 · /Applications 설치는 하지 않았다.

1. 빌드: `CCSWITCH_BUILD_DIR=~/Library/Developer/claude-switch-build zsh dist/build_app.sh` 종료 코드 0, 컴파일 경고 0건(빌드 로그에서 `grep -iE 'error|warning: '` 0줄).

2. 실행으로 확인 (CLAUDE_CONFIG_DIR · CLAUDE_SWITCH_APPSUPPORT_DIR 는 임시 폴더, ~/.omlx 는 읽기만 했다)
| 명령 | 결과 |
|---|---|
| `claude-switch status` | `omlx serving`, base `http://127.0.0.1:8000`, `Qwen4-35B-A3B-oQ4e-mtp (1048576 ctx)`, `Qwen4-35B-A3B-oQ8e-mtp (1048576 ctx)`. 종료 코드 0 |
| `claude-switch list` | official console hybrid lmstudio strata omlx |
| `claude-switch models omlx` | 두 줄(위 두 모델, n_ctx=1048576). `grep -c claude-` 0, `grep -c MarkItDown` 0 |
| `claude-switch check omlx` | `oMLX: OK (HTTP 200) model=Qwen4-35B-A3B-oQ8e-mtp`, 종료 코드 0 (max_tokens 4 요청 1건) |
| `claude-switch status --json` 의 omlx 항목 | present true, serving true, token "", notes [] |
| `claude-switch policy omlx` | model window 1048576 (4.3.4 의 최솟값), residency 없음 경고(C3 범위) |
| 출력 전체의 키 | `grep -c -F -f <키 파일>` 0, 커밋 diff 에서도 0 |
필터 판정 대조: 같은 키로 `GET /v1/models/status` 는 3건(oQ4e vlm, oQ8e vlm, MarkItDown `model_type` markitdown), `GET /v1/models` 는 6건(위 3건 + claude-opus/sonnet/haiku)이었다. 별칭은 /v1/models/status 에 없고 MarkItDown 은 model_type 으로 빠진다. 문서 4.3.1 판정대로다.

3. 일부러 깨 보기 (CLAUDE_SWITCH_OMLX_HOME = settings.json 사본, 끝난 뒤 사본 삭제)
| 깨뜨린 것 | 결과 |
|---|---|
| server.port 8001 | `omlx stopped`, base :8001, note `oMLX 가 GET /health 에 응답하지 않습니다.`; `check omlx` → `omlx: not serving` 종료 코드 1 |
| auth.api_key 를 틀린 값으로 | `omlx stopped`, note `401`; `models omlx` → `not serving` 종료 코드 1 |
| 되돌림(변수 없이 다시 실행) | `omlx serving` |
덧붙여 base 규칙: host `0.0.0.0, 10.0.0.1` → 127.0.0.1:8000, `::1` → `[::1]:8000`, `10.10.10.2,127.0.0.1` → 10.10.10.2:8000, TLS on → 127.0.0.1:8000. omlx-cli launch 규칙과 같다.

4. 파일별 diff (+127 / -7)
| 파일 | 바꾼 것 |
|---|---|
| Core.swift | `BackendKind.omlx`; `Paths.omlxHomeOverride/omlxHome/omlxSettings/omlxApp`(CLAUDE_SWITCH_OMLX_HOME); 문자열 `menu.omlx`, `note.omlx.down`, `note.omlx.nokey` |
| Discovery.swift | `OMLXSettings`, `readOMLXSettings()`(파싱 실패 시 한 번 더 읽음, 4.7), launcher 규칙의 base 계산, `discoverOMLX()` |
| HTTPKit.swift | `fetchOMLXModelStatus` (Bearer, llm/vlm · is_hidden false, ctx = max_context_window) |
| Engine.swift | gatherStatus 목록에 omlx(strata 다음), `backendFor(.omlx)`, `modelWindow` 의 omlx 분기(본 모델 + 세 tier 의 최솟값), `checkBackend` 가 omlx 키를 요청 시점에 읽음 |
| Policy.swift | `isLocalKind` · `kindTitle` 에 omlx |
| CLI.swift | `list` 에 omlx, `models` · `check` usage 줄 |

설계 문서와 달라진 점
- 4.3.1 notes 표에는 `401` 과 `claude_code.mode` 만 있다. 이 두 가지 외에 /health 무응답(`note.omlx.down`)과 settings.json 에 auth.api_key 없음(`note.omlx.nokey`) 두 가지 note 를 더했다. stopped 의 원인을 status 에 남기려는 것이다. mode note 의 글자는 `claude_code.mode <값>`.
- 그 밖에는 없음.

이 카드 밖으로 남긴 것(뒤 카드의 범위, 지금 동작)
- `switch omlx` → `unsupported target: omlx`(C4), `profile omlx` → 거부(C3), gatherStatus 의 현재 kind 판정(C4), Core `cli.usage` 의 switch 줄(C4).
- Watch.swift 는 base 로 kind 를 판정해 127.0.0.1:8000 을 custom 으로 본다. 4.8 표의 어느 카드 Files 열에도 Watch.swift 가 없다. C4 나 C7 에 넣을지 메인 세션이 정할 일이다.
