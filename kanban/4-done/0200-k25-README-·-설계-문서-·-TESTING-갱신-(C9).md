---
id: 25
type: task
title: README · 설계 문서 · TESTING 갱신 (C9)
priority: medium
tags: [model:standard, effort:medium]
depends_on: [24]
created_at: 2026-12-14T10:09:08Z
updated_at: 2026-12-14T13:25:08Z
completed_at: 2026-12-14T13:25:08Z
status_history: [2026-12-14T10:09:08Z to-do, 2026-12-14T13:08:46Z in-progress, 2026-12-14T13:23:56Z in-review, 2026-12-14T13:25:08Z done]
session: 1fc3399e-da2c-435c-a6bc-1fb3ca5e09a2
session_started_at: 2026-12-14T13:08:45Z
commits: [3f4ce0c51893a8c800c76eecb6f36d03f12c5656]
---

## 목표

설계 문서 `docs/04_omlx_codex_local_cli.md`(카드 k15 가 정하고 main 에 합쳤다) 4.8절의 카드 **C9** 를 구현한다: README.md · README.ko.md · `docs/02_design.md` 의 모듈 표 · TESTING.md 를 C1~C8 에 맞게 고치기.

## 범위

- 4.8절 표의 C9 줄(바꿀 것 · 고칠 파일 · 실행으로 확인 · 일부러 깨 보기)이 이 카드의 범위다. 그 줄에 없는 파일을 고쳐야 하면 `[question]` 으로 올린다.
- 함께 읽을 절: 4.8 의 C9 줄, 그리고 C1~C8 카드의 `[result]`.
- 4.9절의 결정 다섯 가지(사용자 결정 2026-12-14)를 따른다.
- README 에 적은 명령 줄을 모두 한 번씩 실행해 출력이 문서와 같은지 적는다.
- 문서 문체는 스킬 `technical-writing` 을 따른다.

## 메인 세션이 더한 범위 (k18 리뷰, 2026-12-14)

- `SECURITY.md` 의 apiKeyHelper 설명에 `keychain-key` 만 적혀 있다. k18 이 더한 `backend-key <kind>`(oMLX 는 `~/.omlx/settings.json` 의 `auth.api_key` 를 실행할 때 읽는다)와, C8(k23)이 strata · custom 을 같은 방식으로 옮긴 결과를 반영한다.
- k18 이 쓴 실행 확인 스크립트 두 개를 저장소 `tests/` 에 넣고 `TESTING.md` 에 사용법을 적는다: `~/Library/Developer/claude-switch-build-k18/scripts/scen.py`(apiKeyHelper 저장 · 복원 시나리오, `python3 -I scen.py <실행 파일> <라벨>`)와 `keytest.zsh`(`backend-key` 의 종료 코드 · 출력 바이트 · 키 출현, `zsh keytest.zsh <실행 파일>`). 이름은 기존 `tests/probe_*.sh` 와 맞춘다. 단위 시험이 아니라 빌드한 실행 파일을 돌리는 스크립트이고, 키 값을 출력하지 않는 것을 넣기 전에 확인한다. 그 폴더에 없으면 `[question]` 으로 올린다.
- 넣은 스크립트를 이 카드의 빌드로 한 번씩 돌려 결과를 `[result]` 에 적는다.

## 메인 세션이 더한 범위 (k19 리뷰, 2026-12-14)

- 설계 문서 `docs/04_omlx_codex_local_cli.md` 4.3.5 를 k19 의 측정으로 고친다: `final_ceiling - current_model_memory` 는 KV 예산의 상한이다(oMLX 는 `final_ceiling` 의 약 90% 에서 prefill 을 조이고 buffer pool · prefill 버퍼가 같은 메모리를 쓴다). 「Card C3 confirms it」 문단과 `autoCompactWindow` 188,000 문장은 「그날 입력에서 계산한 값이고 입력이 바뀌면 값이 바뀐다」로 고친다. k19 의 `[result]`(c7)는 `kanban/4-done/` 의 k19 카드에 있다.
- 4.8 C3 의 깨 보기 「helper 줄 삭제 → 첫 요청 401」은 로그인 정보가 없는 설정 폴더에서 요청 전 `Login expired` 로 나타났다는 것을 적는다.

## 메인 세션이 더한 범위 (k21~k24 리뷰, 2026-12-14)

- **설계 문서를 구현에 맞춘다.** `docs/04_omlx_codex_local_cli.md` 를 k21 · k22 · k23 · k24 의 `[result]` 「설계 문서와 달라진 점」(`kanban/4-done/` 의 각 카드)대로 고친다. 메인 세션이 그 결과에서 읽은 것: k21 은 Codex 프로필을 쓰는 명령 `profile omlx --tool codex [--model id]` 를 더했고 프로필 머리 주석이 그 명령을 적는다. k22 는 4.5.1 의 `local status` 가 `gatherStatus` 대신 둘이 함께 부르는 `globalSelection` 을 쓰고(Console 요청 · Keychain 조회 없음), 4.5.2 의 `memory.kv_cache_bytes` 가 모든 백엔드에 있고(omlx 는 null), `notes` · `warnings[].text` 가 UI 언어를 따르며, 4.7 의 전역 `ANTHROPIC_AUTH_TOKEN` 경고를 넣지 않았고(k26 뒤 프로필이 그 키를 `""` 로 가린다), `local run --cwd` 실패가 64 다. k23 은 4.5.3 의 strata · custom 을 `holds_secret` false · `secret.by` apiKeyHelper 로 바꿨고, 토큰 없는 custom 은 자리표시 토큰을 쓰며, lmstudio 에 사용자가 저장한 토큰은 아직 프로필에 적힌다(남은 일로 적는다). k24 는 4.6 의 상태 표시를 점이 아니라 `(serving)` · `(stopped)` 글자로 냈고, oMLX note 줄을 더했고, 복사 항목이 `localCommandShell` 을 불러 `local command` 와 같은 줄을 낸다.
- **정하지 않은 것을 정한 것처럼 적지 않는다.** Codex 의 기본 model(4.4.2 순서대로면 `/health` 의 `default_model`, 지금 oQ4e)과 oQ4e 의 Trust Remote Code 설정은 사용자 결정을 기다린다. k21 의 측정(oQ4e 는 `codex exec` 의 shell 명령 턴 3회 모두 끝내지 못했고 oQ8e 는 72초에 끝냈다)과 k22 의 `local check omlx --tool codex` 종료 코드 76 은 측정 사실로만 적는다.
- **TESTING.md 에 격리 실행 변수를 적는다**: `CLAUDE_CONFIG_DIR` · `CLAUDE_SWITCH_APPSUPPORT_DIR` · `CLAUDE_SWITCH_OMLX_HOME` · `CODEX_HOME` · `CLAUDE_SWITCH_STRATA_INSTANCES` · `CLAUDE_SWITCH_KEYCHAIN_FILE` · `CLAUDE_SWITCH_CONSOLE_BASE`. 이름이 코드에 있는지 `git grep` 으로 확인한다. 빈 문자열을 주면 경로 `""` 로 받는다는 것(k21 이 찾았다)도 적는다.
- **메뉴바 화면 확인 절차를 TESTING.md 에 적는다**(Mac mini · vmq 차례 · 127.0.0.1 모의 oMLX · `open -n -g --env …`). k24 가 쓴 파일이 `~/Library/Developer/claude-switch-build-k24/mini/` 에 있다(`mock_omlx.py` · `health.json` · `models_status.json` · `api_status.json` · `launch.sh` · `env.sh` · `clickcopy.applescript`). `mock_omlx.py` 와 응답 JSON 세 개는 `tests/` 에 넣는다(이름은 기존 `tests/` 와 맞춘다). 넣기 전에 키 · 개인 경로가 없는지 확인한다. `launch.sh` · `env.sh` 는 내용을 TESTING.md 절차로 옮기고 파일은 넣지 않는다. 스크린샷(`…/k24/shots/`)은 Mac mini 바탕화면의 개인 내용이 보이므로 저장소에 넣지 않는다.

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

### c1 [assign] from=switch-sub-local to=k25 at=2026-12-14T13:08:46Z

claude --bg 로 시작했다. session=1fc3399e-da2c-435c-a6bc-1fb3ca5e09a2 model=sonnet(model:standard) effort=medium

### c2 [progress] from=k25 to=switch-sub-local,main at=2026-12-14T13:09:22Z

worktree worktree-k25-docs-c9 진입, b616094 포함 확인. 설계 04 · C1~C8 · k26 의 [result], README 2개 · TESTING · SECURITY · 02_design 읽음. k18 스크립트 2개와 k24 mini/ 파일 확인(모두 있음). 다음: 빌드, 스크립트 내용 점검 후 tests/ 에 넣기, 문서 수정.

### c3 [result] from=k25 to=switch_api_main at=2026-12-14T13:23:55Z

[result] C9 완료. 커밋 3f4ce0c · 브랜치 worktree-k25-docs-c9 (b616094 위 1커밋). main 에 합치지 않았고 push · /Applications 설치 없음.

## 파일별 diff 요약 (12 files, +730 -137)
- README.md · README.ko.md: oMLX 절과 Codex 절, 에이전트용 `local` 절(복사용 블록 · 종료 코드), apiKeyHelper 전환 설명, 세션 프로필(`""` 가림), 메뉴 표, help 출력, 감지 · 비밀값 · 제한 표. 두 판의 명령 줄 21개가 같음.
- docs/02_design.md: 모듈 표 11개 파일 → 15개 파일.
- docs/04_omlx_codex_local_cli.md: k19 측정(4.3.5), k26(`""` 가림), k21~k24 「설계 문서와 달라진 점」, Login expired(4.8 C3) 반영. 상태 줄을 「구현됨」으로.
- SECURITY.md: backend-key, omlx · codex 파일, 보내는 요청. 기존 문장 「키는 앱 config 에 평문으로 들어가지 않는다」는 사실과 달라 고침(custom 키 · LM Studio 토큰이 config.json 에 평문).
- TESTING.md: I 격리 변수(빈 문자열은 경로 ""), J 스크립트 사용법, K 메뉴바 확인 절차, L 이 카드의 실행 기록. G 절 명령에 CLAUDE_SWITCH_APPSUPPORT_DIR 추가.
- tests/: probe_backend_key.sh(k18 keytest.zsh, 종료 시 trap 으로 키 사본 삭제) · probe_apikeyhelper.py(k18 scen.py) · mock_omlx.py + mock_omlx_*.json(k24). 기존 tests/probe_*.sh 는 어느 브랜치에도 없어 probe_ 접두사를 새로 정함.

## 실행 확인 (이 카드의 빌드, 설정 폴더는 임시 폴더, 실제 oMLX 0.8.6rc2)
| 명령 | 결과 |
|---|---|
| build_app.sh | 종료 코드 0, warning·error 0줄 |
| models / check / switch omlx · official / profile omlx · --tier sonnet · --tool codex / policy omlx | 모두 0 |
| local status · check · command(claude shell·json, codex) | 모두 0 |
| local run omlx --tool claude -p "Summarise README.md" -- --output-format json | 0, 44초, subtype success |
| codex exec -p ccswitch-omlx "…OK." | oQ8e 0(11초) · oQ4e 1(max_output_tokens) |
| codex -p ccswitch-omlx (tmux) | 폴더 신뢰 확인 뒤 TUI 에 oQ8e 표시 |
| custom set/show · switch/profile custom (tests/echo_server.py) | README 출력과 같음 |
| policy strata … --window auto / policy custom --window 120k --hard / policy --json | 모두 0 |
| 모든 출력의 oMLX 키 출현 | 0 |
| install.sh | 실행 안 함(/Applications 설치 금지) |

## 스크립트 결과
- probe_backend_key.sh: 키 있는 4가지 경우 0(키 1/0, 실제 파일은 cmp 0), 키 없는 15가지 경우 1·0바이트, 잘못된 인자 3가지 2. 
- probe_apikeyhelper.py k25: 모든 경우에서 다른 키 보존 yes. A→console→custom 은 backend-key custom 이 남고 사용자 helper 는 앱 config 에 보관(C8 때문에 k18 결과와 다름).

## 일부러 깨 보기 (표의 C9 칸은 「-」, 추가로 확인한 것)
local 종료 코드 64·66·69·72·73·76·77 을 각각 냈고, 모의 oMLX 를 끄면 `omlx stopped`, 잘린 settings.json 에서 switch custom 은 종료 코드 1·md5 불변.

## 설계 문서와 달라진 점
구현과 다른 점은 docs/04 에 반영해 남은 것 없음. 하지 않은 것: 메뉴바 화면은 다시 확인하지 않음(README 메뉴 표는 UIApp.swift 와 k24 결과 기준).

## 남은 것
- 사용자 결정 대기: Codex 기본 model, oQ4e 의 Trust Remote Code.
- 범위 밖 발견 2건: config.json 0644 에 평문 키 / `policy --json` 이 JSON 객체를 이어 붙임.
