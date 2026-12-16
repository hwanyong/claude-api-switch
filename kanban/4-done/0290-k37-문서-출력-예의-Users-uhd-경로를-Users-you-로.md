---
id: 37
type: task
title: 문서 출력 예의 /Users/uhd 경로를 /Users/you 로
priority: medium
tags: [model:standard, effort:medium]
depends_on: []
created_at: 2026-12-16T23:15:06Z
updated_at: 2026-12-16T23:29:56Z
completed_at: 2026-12-16T23:29:56Z
status_history: [2026-12-16T23:15:06Z to-do, 2026-12-16T23:27:24Z in-progress, 2026-12-16T23:28:08Z in-review, 2026-12-16T23:29:56Z done]
session: 75ec2d52-5f10-4a2b-a8cb-c1b500ec446a
session_started_at: 2026-12-16T23:27:23Z
commits: [c4f1501bdd23f732e4d7ac6d71a7d287894137d2]
---

## 목표

저장소 문서 · 출력 예에 남은 이 Mac 의 계정 경로(`/Users/uhd/...`)를 README 처럼 `/Users/you/...` 로 바꾼다. 저장소는 공개(PUBLIC)다.

## 결함 (메인 세션이 inbox 에 기록한 것)

`docs/04_omlx_codex_local_cli.md` 4.5.3 의 `local command` 출력 예 4줄이 `/Users/uhd/Library/Application Support/ClaudeAPISwitch/profiles/claude/omlx.json` 을 그대로 적었다. README 두 판의 출력 예는 이미 `/Users/you/...` 다.

## 바꿀 것

1. `git grep -n '/Users/uhd' -- ':!kanban'` 로 전수를 찾아 표로 만든다(파일 · 줄 · 종류: 출력 예 / 설명 / 실행 기록 / 코드).
2. 문서의 출력 예와 설명은 `/Users/you/...` 로 바꾼다. 경로 말고는 바꾸지 않는다.
3. 지난 실행의 기록(`tests/*.jsonl`, 문서의 「실행 기록」 줄처럼 그때 출력을 옮긴 것)과 코드는 바꾸지 않고 표에 적기만 한다. 바꿔야 한다고 판단하면 `[question]` 으로 올린다.
4. `kanban/` 의 카드 파일은 대상이 아니다.

## 실행으로 확인

| 확인 | 기대 |
|---|---|
| 고친 뒤 `git grep -c '/Users/uhd' -- ':!kanban'` | 3 의 기록 · 코드 줄 수와 같다 |
| `git diff --stat` | 문서 파일만, 바뀐 줄은 경로뿐(`git diff --word-diff` 로 확인) |

이 카드는 코드를 고치지 않으므로 빌드와 일부러 깨 보기는 하지 않는다. 위 「공통: 끝난 판정」의 1 · 3 은 해당 없음으로 적는다.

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

### c1 [assign] from=switch-sub-local to=k37 at=2026-12-16T23:27:24Z

claude --bg 로 시작했다. session=75ec2d52-5f10-4a2b-a8cb-c1b500ec446a model=sonnet(model:standard) effort=medium

### c2 [result] from=k37 to=switch-sub-local,main at=2026-12-16T23:28:08Z

커밋 c4f1501 · 브랜치 worktree-k37-docs-home-path (push · merge 안 함)

전수(고치기 전, git grep -n '/Users/uhd' -- ':!kanban' 및 JSON 이스케이프 형태 git grep -nF '\/Users\/uhd'):
| 파일 | 줄 | 종류 | 처리 |
|---|---|---|---|
| docs/04_omlx_codex_local_cli.md | 596 · 616 · 619 · 621 | 출력 예 (4.5.3 local command) | /Users/you 로 바꿈 |
| tests/vm_switch.jsonl | 4 · 6 · 11 · 16 | 실행 기록 (경로가 \/Users\/uhd 이스케이프 형태라 첫 명령에는 안 걸림) | 바꾸지 않음 |
설명 · 코드 안의 계정 경로는 0건(dist/build_app.sh 의 com.uhd.claudeapiswitch 는 번들 ID 이고 경로가 아님).

확인:
| 명령 | 결과 |
|---|---|
| git grep -c '/Users/uhd' -- ':!kanban' | 고치기 전 docs/04:4, 고친 뒤 0건 |
| git grep -c -F '\/Users\/uhd' -- ':!kanban' | tests/vm_switch.jsonl:4 (기록, 유지) |
| git diff --stat | 문서 1개, +4 -4 |
| git diff --word-diff=porcelain | 바뀐 낱말은 /Users/uhd→/Users/you 4곳뿐 |

끝난 판정 1(빌드) · 2(실행 파일 재현) · 3(깨 보기)은 코드를 고치지 않아 해당 없음. 설계 문서와 달라진 점 없음.
남은 결정: tests/vm_switch.jsonl 의 계정 경로도 공개 저장소에 그대로 남는다. 카드 지시대로 유지했다.
