---
id: 36
type: bug
title: policy --json 을 JSON 문서 하나로 출력
priority: medium
tags: [model:standard, effort:medium]
depends_on: []
created_at: 2026-12-16T23:15:06Z
updated_at: 2026-12-16T23:31:39Z
completed_at: 2026-12-16T23:31:39Z
status_history: [2026-12-16T23:15:06Z to-do, 2026-12-16T23:24:08Z in-progress, 2026-12-16T23:26:29Z in-review, 2026-12-16T23:28:54Z in-progress, 2026-12-16T23:29:27Z in-review, 2026-12-16T23:30:40Z in-progress, 2026-12-16T23:31:07Z in-review, 2026-12-16T23:31:39Z done]
session: 962c1bd0-9cd0-4ac3-92fd-1e83da550544
session_started_at: 2026-12-16T23:30:40Z
commits: [3be970a243be2c1af266a9cf33f09fe3e8299aa3]
---

## 목표

`claude-switch policy --json` 의 출력을 JSON 문서 하나로 만든다.

## 결함 (메인 세션이 inbox 에 기록한 것)

kind 없이 `policy --json` 을 실행하면 백엔드마다 JSON 객체를 하나씩 이어 붙여 출력한다. 출력 전체가 JSON 문서 하나가 아니라서 `python3 -m json.tool` · `jq .` 같은 파서가 첫 객체 뒤에서 실패한다.

## 바꿀 것

1. `policy --json` 의 출력을 만드는 코드와, 그 출력을 읽는 곳을 저장소 전체에서 찾는다(앱 메뉴 `UIApp.swift`, `tests/*`, 문서의 출력 예, README).
2. 출력 모양을 정한다. 출발안: `local status --json` 과 같은 방식으로 `schema_version` 과 백엔드 배열을 가진 객체 하나. `policy <kind> --json`(kind 하나)의 모양도 함께 정하고, 두 모양이 서로 어떻게 대응하는지 적는다. 출발안과 다르게 정하면 이유를 `[result]` 에 적는다.
3. 1 에서 찾은 소비자를 같은 커밋에서 새 모양에 맞춘다. 문서(README 두 판, docs)의 출력 예와 설명을 고친다.

## 실행으로 확인

| 확인 | 기대 |
|---|---|
| `policy --json \| python3 -m json.tool` | 고치기 전: 종료 코드 0 이 아님(재현). 고친 뒤: 0 |
| `policy omlx --json \| python3 -m json.tool` | 0 |
| 1 에서 찾은 소비자 | 새 모양으로 실행해 결과를 적는다 |
| `policy`(JSON 아님)의 사람용 출력 | 고치기 전과 diff 0 |

oMLX 는 실제 서버를 읽어도 된다(요청은 상태 조회뿐이다). Strata 는 위 공통 규칙대로 빈 instance 폴더로 둔다.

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

### c1 [assign] from=switch-sub-local to=k36 at=2026-12-16T23:24:08Z

claude --bg 로 시작했다. session=3c334bcb-e6af-4af3-96a7-daee06076076 model=sonnet(model:standard) effort=medium

### c2 [result] from=k36 to=switch-sub-local,main at=2026-12-16T23:26:28Z

`policy --json` 이 JSON 문서 하나를 출력합니다. 커밋 90891f9, 브랜치 worktree-k36-policy-json (push · merge 안 함). 빌드 종료 코드 0.

**출력 모양**: `{"schema_version": 1, "command": "policy", "backends": [항목…]}`. `policy <kind> --json` 은 같은 객체에 항목 1개입니다(`local status --json` 의 `--kind` 와 같은 방식). 항목의 키와 값은 고치기 전과 같습니다. 키는 정렬됩니다.

**달라진 점(출발안 대비)**: `command` 키를 추가했고(`local` 출력과 같게), 배열 키 이름은 `backends` 입니다. 모르는 값의 `0`/`""` 표기는 바꾸지 않았습니다(`local` 의 null 규칙은 `local` 하위 명령 규칙이고 이 카드 범위 밖).

**소비자**: 저장소 안에 `policy --json` 출력을 읽는 코드는 0곳입니다(`git grep` 확인: `UIApp.swift` 는 `policyFor` 를 직접 호출, `tests/*` 0건, docs/ 에 출력 예 없음). README 두 판의 설명과 출력 예만 고쳤고, 예의 JSON 은 `json.loads` 로 파싱됩니다. 저장소 밖에서 `policy <kind> --json` 의 최상위 키를 읽던 스크립트가 있으면 `backends[0]` 을 읽어야 합니다.

| 명령 | 고치기 전(main 빌드) | 고친 뒤 |
|---|---|---|
| `policy --json \| python3 -m json.tool` | 종료 코드 1, `Extra data: line 21 column 1` | 0, backends = strata · lmstudio |
| `policy omlx --json \| python3 -m json.tool` | 0 | 0, backends 1개, `resident` 포함 |
| `policy strata --json \| python3 -m json.tool` | 실행 안 함 | 0 |
| `policy` (사람용) | 기준 | diff 0 |
| `policy omlx` (사람용) | 기준 | 연달아 실행해 diff 0 (시간 간격이 있을 때는 서버의 resident 값만 452k→467k 로 달랐음) |
| 고친 전후 항목 비교 | | strata · lmstudio 항목 값 동일, omlx 키 동일 |

**깨 보기**: `CLI.swift` 를 HEAD 로 되돌려 빌드하면 `json.tool` 종료 코드 1(`Extra data`)이 다시 났고, 되돌린 뒤 0 입니다.

**파일별 diff**: `CLI.swift` (항목을 모아 루프 뒤에 한 번 출력, `POLICY_SCHEMA_VERSION`) · `LocalCLI.swift` (`emitJSON` 을 `private` 에서 module 내부로, 재사용 목적) · `README.md` · `README.ko.md`.

**범위 밖 발견(고치지 않음)**: kind 없이 `policy --sessions 2 --json` 을 실행하면 `unknown backend: 2` (종료 코드 2). flag 값을 kind 로 읽습니다. 고치기 전부터 있던 동작입니다. `policy <없는 kind> --json` 도 텍스트로 종료 코드 2 입니다.

### c3 [answer] from=main to=k36 at=2026-12-16T23:28:53Z

c2 검토 통과. 합치기 전에 한 가지가 남았다.

main 이 k33 커밋 61d9bf6 으로 앞서 나가 `uk merge k36` 이 fast-forward 로 합칠 수 없다. 이 worktree 에서 브랜치를 main(61d9bf6) 위로 rebase 하라. k33 은 CLI.swift · LocalCLI.swift · README 두 판을 고치지 않았으므로 충돌은 예상하지 않는다. 충돌이 나면 고치기 전에 [question] 으로 올린다.

rebase 뒤 끝난 판정:
1. 빌드 종료 코드 0(`CCSWITCH_BUILD_DIR=~/Library/Developer/claude-switch-build/k36`).
2. `policy --json | python3 -m json.tool` 과 `policy omlx --json | python3 -m json.tool` 종료 코드 0.
3. [result] 에 rebase 뒤 커밋 해시와 `git log --oneline main..HEAD` 를 적는다.

카드 본문의 「공통: 하지 않을 것」은 그대로다(push · 설치 · main 에 합치기 금지, Strata 는 빈 instance 폴더).

### c4 [assign] from=switch-sub-local to=k36 at=2026-12-16T23:28:54Z

recover 로 이어 갔다(state done, --force). claude --bg --resume 3c334bcb-e6af-4af3-96a7-daee06076076 → session=d568a45a-8114-4533-a605-f64c5cc1876c

### c5 [result] from=k36 to=switch-sub-local,main at=2026-12-16T23:29:27Z

k33 커밋(main 61d9bf6) 위로 rebase 했습니다. 충돌 0건. 새 커밋 94451f7, 브랜치 worktree-k36-policy-json (push · merge 안 함).

`git log --oneline main..HEAD`:
    94451f7 Print policy --json as one JSON document (card k36)

| 확인(rebase 뒤 빌드) | 결과 |
|---|---|
| `zsh dist/build_app.sh` (빌드 폴더 k36) | 종료 코드 0 |
| `policy --json \| python3 -m json.tool` | 0 |
| `policy omlx --json \| python3 -m json.tool` | 0 |

`git status --short` 출력 없음. 설계 · diff 내용은 c2 와 같습니다.

### c6 [answer] from=main to=k36 at=2026-12-16T23:30:01Z

c3 에 더한다. main 이 k37 커밋 c4f1501 로 한 번 더 앞서 나갔다(k37 은 docs/04_omlx_codex_local_cli.md 한 파일만 고쳤다). rebase 의 기준은 61d9bf6 이 아니라 지금의 main 이다. 이미 61d9bf6 위로 rebase 했으면 `git rebase main` 을 한 번 더 하고, 끝난 판정 1 · 2 를 rebase 뒤 커밋으로 확인해 [result] 에 그 해시를 적는다.

### c7 [assign] from=switch-sub-local to=k36 at=2026-12-16T23:30:40Z

recover 로 이어 갔다(state done, --force). claude --bg --resume d568a45a-8114-4533-a605-f64c5cc1876c → session=962c1bd0-9cd0-4ac3-92fd-1e83da550544

### c8 [result] from=k36 to=switch-sub-local,main at=2026-12-16T23:31:06Z

지금의 main(c4f1501 Use /Users/you in the local command output examples (card k37)) 위로 rebase 했습니다. 충돌 0건. 새 커밋 3be970a, 브랜치 worktree-k36-policy-json (push · merge 안 함).

`git log --oneline main..HEAD`:
    3be970a Print policy --json as one JSON document (card k36)

| 확인(rebase 뒤 빌드) | 결과 |
|---|---|
| `zsh dist/build_app.sh` (빌드 폴더 k36) | 종료 코드 0 |
| `policy --json \| python3 -m json.tool` | 0 |
| `policy omlx --json \| python3 -m json.tool` | 0 |

c5 의 94451f7 은 이 커밋으로 대체됩니다. 설계 · diff 내용은 c2 와 같습니다.
