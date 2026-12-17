---
id: 44
type: task
title: profile strata 가 가끔 backend not serving 으로 끝나는 원인 조사
priority: medium
tags: [model:deep, effort:medium]
depends_on: []
created_at: 2026-12-17T01:59:50Z
updated_at: 2026-12-17T02:41:02Z
completed_at: 2026-12-17T02:41:02Z
status_history: [2026-12-17T01:59:50Z to-do, 2026-12-17T02:00:53Z in-progress, 2026-12-17T02:23:39Z in-review, 2026-12-17T02:40:05Z in-progress, 2026-12-17T02:40:31Z in-review, 2026-12-17T02:41:02Z done]
session: 8fa992c7-e49a-45f5-9d1d-a81c60f3296a
session_started_at: 2026-12-17T02:40:04Z
commits: [7f850970c98483aca36a5ad1ebd560e7e1ea5bde]
---

## 목표

`claude-switch profile strata` 가 가끔 `cannot write profile (backend not serving?)` 로 끝나는 원인을 찾는다. 고치지 않고 원인과 고칠 방법을 `[result]` 에 적는다.

## 알려진 사실

카드 k30 의 `[result]`(c4): eb0fb3b 실행 파일로 확인 표를 네 번 돌린 중 한 번 `profile strata` 가 위 메시지로 끝났다. 같은 모의 서버 하나에 두 실행 파일로 `profile strata` 를 15번씩 돌린 결과는 15/15 · 15/15 였다. 원인은 찾지 못했다.

## 할 일

1. `profile strata` 가 Strata 를 「serving」으로 판정하는 코드를 읽는다(instance 파일 발견, 포트 순서, 확인 요청, 시간 제한, 재시도). `file:line` 으로 적는다.
2. 실패 조건 후보를 세우고 모의 서버로 재현한다. 예: 응답 지연이 시간 제한을 넘는 경우, instance 파일과 서버 시작 순서, 포트 재사용, 같은 때에 다른 요청이 겹치는 경우. 재현 명령 · 반복 횟수 · 실패 횟수를 표로 적는다.
3. 재현한 조건으로 고칠 방법 2~3개와 각각의 대가를 적는다.

## 하지 않을 것

- `src/` 를 고치지 않는다. 재현 스크립트는 `tests/` 에 두어도 된다.
- 실제 Strata 에 요청을 보내지 않는다. `CLAUDE_SWITCH_STRATA_INSTANCES` 를 임시 폴더로 두고 모의 서버만 쓴다.

## 끝난 판정

1. 실패를 재현한 조건과 횟수(예: 20번 중 n번), 또는 재현하지 못했으면 시도한 조건 목록과 각 횟수.
2. 원인으로 판정한 근거(`file:line` · 실행 출력).
3. `[result]` 에 커밋 해시 · 브랜치(스크립트를 커밋했으면).


## 공통: 하지 않을 것

- `/Applications` 에 설치하지 않는다. push 하지 않는다. main 에 합치지 않는다(메인 세션이 `uk merge` 로 합친다).
- 실제 `~/.claude` · `~/.claude.json` · `~/.codex` · `~/.omlx` · `~/.strata` · Keychain · 실제 `~/Library/Application Support/ClaudeAPISwitch` 에 쓰지 않는다. 실행 확인은 임시 폴더로 한다(`CLAUDE_CONFIG_DIR` · `CLAUDE_SWITCH_APPSUPPORT_DIR` · `CLAUDE_SWITCH_OMLX_HOME` · `CODEX_HOME` · `CLAUDE_SWITCH_KEYCHAIN_FILE` · `CLAUDE_SWITCH_CONSOLE_BASE`). `~/.claude/profiles/` 는 사용자가 보관하는 폴더이므로 읽지도 쓰지도 않는다.
- Strata 에 요청을 보내지 않는다. `status` · `local status` 를 실행할 때는 `CLAUDE_SWITCH_STRATA_INSTANCES` 를 빈 임시 폴더로 둔다. 실제 Anthropic Console API 에 요청을 보내지 않는다(모의 서버를 `CLAUDE_SWITCH_CONSOLE_BASE` 로 쓴다).
- 단위 시험 파일 · 시험 대상을 만들지 않고, 시험하려고 접근 수준을 넓히거나 주입 지점을 만들지 않는다(전역 CLAUDE.md §16). 확인은 실제 실행으로 한다. 코드 규칙 `~/.claude/rules/code-style.md` 를 먼저 읽는다.
- 키 · 토큰 값을 출력 · 코멘트 · 커밋에 적지 않는다.
- 빌드: `CCSWITCH_BUILD_DIR=~/Library/Developer/claude-switch-build/<이 카드 id> zsh dist/build_app.sh`(다른 카드와 빌드 폴더를 나눈다). 빌드 결과물은 로컬 디스크에 쓴다(§19).
- 다른 카드가 같은 때에 다른 worktree 에서 `src/Sources/claude-switch/*.swift` 와 문서를 고치고 있다. 이 카드의 범위 밖 파일은 고치지 않는다.
- 정할 수 없는 자리가 생기면 고치기 전에 `[question]` 으로 올린다.

## Comments

### c1 [assign] from=switch-sub-local to=k44 at=2026-12-17T02:00:53Z

claude --bg 로 시작했다. session=4e9ec083-b6c8-45f9-b2b1-f393c7266c4c model=opus(model:deep) effort=medium

### c2 [progress] from=k44 to=switch-sub-local,main at=2026-12-17T02:02:11Z

1단계 끝: serving 판정은 Discovery.swift:62 discoverStrata 가 instance 파일(Discovery.swift:26, 포트 순)마다 HTTPKit.swift:69 fetchModels(GET /v1/models, 헤더 세 가지, 시간 제한 5초 HTTPKit.swift:13) 로 정한다. 재시도 없음. CLI.swift:327 은 .usage 밖의 모든 SessionFailure 를 같은 문구로 바꾼다. 후보: tests/probe_key_binding.sh 13-16줄의 포트 고르기와 22-25줄 모의 서버 B 시작 실패(B 는 strata 단계에서 처음 요청을 받는다). 다음: 빌드 후 후보별 재현.

### c3 [result] from=k44 to=switch-sub-local,main at=2026-12-17T02:23:30Z

커밋 1e21aa6(브랜치 worktree-k44-strata-not-serving). src/ 는 고치지 않았다. 새 파일 두 개: tests/mock_strata_models.py(GET /v1/models 를 지정한 ms 만큼 늦게 답하는 모의 서버), tests/probe_strata_serving.sh(조건별 반복 · 실패 · local command 오류 코드 표).

## 결론
k30 의 한 번 실패는 claude-switch 가 아니라 확인 스크립트의 대기 방식에서 났다. tests/probe_key_binding.sh 는 모의 서버 두 개를 띄운 뒤 `sleep 1`(k30 판본 25줄, 지금 26줄)만 기다린다. 모의 서버가 1초 안에 listen 하지 못하면 custom 두 번과 strata 가 모두 연결 거부로 실패하고, profile 은 그것을 `cannot write profile (backend not serving?)` 로 출력한다. 모의 서버를 1.5초 늦게 띄운 k30 판본 스크립트로 3/3 재현했고 출력이 k30 의 실패한 실행 b2 와 같았다(아래 근거). 그 실행에서 모의 서버가 왜 늦게 떴는지는 재지 못했다. 평소 시작 시간은 SMB 위 mock_cred_origin.py 기준 60번 중 최소 145 · 중앙값 183 · 최대 226 ms 이고 1초를 넘은 경우는 0번이다.

## 판정 코드 (file:line)
- instance 파일: Discovery.swift:26 strataInstances. Paths.strataInstances(Core.swift:89, CLAUDE_SWITCH_STRATA_INSTANCES)의 *.json 을 읽고, JSON 이 아니거나 host · port 가 없는 파일은 건너뛴다(Discovery.swift:33). 포트 오름차순(Discovery.swift:45).
- serving 판정: Discovery.swift:62 discoverStrata. instance 마다 HTTPKit.swift:69 fetchModels(GET /v1/models). 헤더를 x-api-key · Bearer · 없음 세 가지 차례로 보내고 200 이 오면 serving. 하나도 안 되면 present 만 참.
- 시간 제한: HTTPKit.swift:13 httpRequest timeout 5초(timeoutIntervalForRequest 5, 세마포어 7초). 헤더 세 가지라 지연 서버에서는 약 15초 뒤 실패한다. 재시도 없음.
- 실패 코드: Engine.swift:816 absent(instance 파일 0개), Engine.swift:822 notServing, Engine.swift:840 cannotWrite.
- 출력: CLI.swift:327-328 은 .usage 밖의 모든 SessionFailure 를 같은 문구로 바꾼다. 그래서 absent · not_serving · cannot_write 를 출력으로 가를 수 없다. `local command strata --format json` 은 code 를 낸다(LocalCLI.swift:19, not_serving 69 · absent 66).

## 재현 표
명령: `zsh tests/probe_strata_serving.sh <HEAD 빌드 claude-switch> <빈 폴더> 50` (HEAD 1c63804 위 빌드, ~/Library/Developer/claude-switch-build/k44)

| 조건 | 반복 | 실패 | 실패 때 local command 코드 |
|---|---|---|---|
| 모의 서버 떠 있음, 지연 0 | 50 | 0 | - |
| 응답 지연 4500 ms | 3 | 0 | - |
| 응답 지연 5500 ms | 3 | 3 | not_serving=3 |
| instance 파일만 있고 포트에 listen 없음 | 3 | 3 | not_serving=3 |
| 모의 서버 시작 직후 대기 없이 실행 | 1 | 1 | not_serving=1 |
| 모의 서버가 0.8 s 뒤 listen, sleep 1 뒤 실행 | 3 | 0 | - |
| 모의 서버가 1.5 s 뒤 listen, sleep 1 뒤 실행 | 3 | 3 | - |
| 같은 모의 서버에 50개 동시 실행 | 50 | 0 | - |
| instance 파일을 제자리에서 다시 쓰는 중(O_TRUNC 후 write) | 50 | 11 | absent=3 (나머지 8 은 다시 볼 때 이미 성공) |
| 같은 조건, local command 로 셈 | 50 | 12 | absent=12 |
| instance 파일을 임시 파일 + rename 으로 바꾸는 중 | 50 | 0 | - |

k30 방식 재현(작업 폴더 $CLAUDE_JOB_DIR/tmp, 커밋하지 않음):

| 명령 | 반복 | strata 실패 |
|---|---|---|
| a70ebc1 판본 probe_key_binding.sh, k30 · k30-base 실행 파일을 쌍으로 연달아 | 20 | 0 |
| 같은 스크립트, 모의 서버 시작을 `(sleep 0.8; exec python3 ...)` 로 늦춤, k30-base | 3 | 0 |
| 같은 스크립트, 1.5 초 늦춤, k30-base | 3 | 3 |
| 같은 스크립트, 2.5 초 늦춤, k30-base | 3 | 3 |
| 포트 두 개 고른 뒤 모의 서버 시작, bind 실패 | 600 | 0 |

## 원인으로 판정한 근거
k30 세션 기록(~/.claude/projects/...k30-backend-key-base-binding/8674de79-....jsonl, 2026-12-15T18:12:18Z · 18:12:21Z)의 b2 출력과 1.5 초 늦춘 재현 출력을 대조했다.

| 항목 | k30 b2 | 1.5 초 늦춘 재현 | 정상(20/20) |
|---|---|---|---|
| `profile strata -> exit` 줄 번호 | 22 | 22 | 14 |
| `profile custom -> exit 1` 줄 수 | (22번째 앞 8줄이 더 있음) | 2 | 0 |
| out/ 의 앞 20개 파일 이름 | 1.cs.err … 12.claude.err | 같음 | 12.claude.out 가 더 있음 |
| 8.cs.out | cannot write profile (backend not serving?) | 같음 | 프로필 경로 |
| mock.log 끝 5줄(POST 제외) | A /health · A /v1/models/status ×2 · B /v1/models TB | 같음 | 같음 |

더한 8줄은 profile custom 이 두 번 실패하면 생기는 줄(cp 오류 1줄 + shape 의 traceback 3줄 + helper 의 traceback 3줄 + 두 번째 cp 오류 1줄)이고, 재현에서 그대로 나왔다. mock.log 끝 5줄은 omlx 단계 이후 요청이라 그때는 모의 서버가 떠 있었다. 판본 a70ebc1 과 HEAD 사이 HTTPKit.swift 차이는 0줄이고 discoverStrata 는 base 문자열을 inst.base 로 옮긴 것뿐이라 두 실행 파일의 판정은 같다.

## 따로 찾은 실패 조건: instance 파일을 제자리에서 다시 쓰는 경우
Strata 가 instance 파일을 제자리에서 다시 쓰면(O_TRUNC 후 write) 그 사이에 읽은 profile strata 가 50번 중 11~12번 absent 로 끝난다(Discovery.swift:33 이 반쯤 쓰인 파일을 건너뛰어 instance 0개). rename 으로 바꾸면 0/50. 실제 Strata 가 어떻게 쓰는지는 확인하지 않았다(실제 ~/.strata 를 보지 않는다는 카드 조건).

## 고칠 방법과 대가
| 방법 | 고치는 것 | 대가 |
|---|---|---|
| A. 확인 스크립트의 `sleep 1` 을 「포트가 연결을 받을 때까지 기다리고, 몇 초 안에 안 되면 종료 코드 1 로 끝내는」 대기로 바꾼다(tests/probe_strata_serving.sh 의 mock() 과 같은 방식). 대상: tests/probe_key_binding.sh:26 · tests/probe_file_modes.sh:27 · tests/probe_profile_dir.sh:25 | k30 의 실패. 모의 서버가 늦으면 표 대신 「모의 서버가 뜨지 않았다」로 끝난다 | tests/ 세 파일만 바뀐다. claude-switch 동작은 그대로 |
| B. CLI.swift:327-328 이 SessionFailure 의 message 를 그대로 출력한다(`strata: not serving at http://… (…)` · `strata: not installed or not declared`) | 같은 문구로 뭉개진 absent · not_serving · cannot_write 를 출력에서 가른다. 이번 조사도 이 문구 때문에 세션 기록 대조가 필요했다 | profile 의 출력 문구가 바뀐다. git grep 으로 이 문구를 쓰는 곳은 CLI.swift:328 하나이고 문서 · 시험은 0곳. 종료 코드 1 은 그대로 둘 수 있다 |
| C. strataInstances 가 JSON 이 아닌 instance 파일을 만나면 짧게(예: 50 ms 뒤 한 번) 다시 읽는다 | instance 파일 제자리 재작성 중 absent(11~12/50) | 읽기 경로에 대기가 생긴다. 실제 Strata 가 제자리에서 쓰는지 확인하기 전에는 근거가 약하다. 연결 거부 재시도(fetchModels)는 권하지 않는다: 실제로 꺼진 백엔드의 실패가 늦어지고 모든 kind 에 걸린다 |

권장: A 와 B. A 는 이번 실패의 원인 자리이고, B 는 다음에 같은 문구가 나올 때 코드로 바로 가른다. C 는 실제 Strata 의 쓰기 방식을 확인한 뒤 정한다.

## 정할 것
- A · B 를 각각 카드로 만들지. C 를 위해 실제 Strata 가 instance 파일을 어떻게 쓰는지 확인할지(실제 ~/.strata 를 읽는 일이라 사용자 결정).

### c4 [progress] from=k44 to=switch-sub-local,main at=2026-12-17T02:23:39Z

c3 의 줄 번호 정정(grep -n 으로 다시 확인): absent 는 Engine.swift:818, notServing 은 Engine.swift:825, cannotWrite 는 Engine.swift:839, 읽지 못한 instance 파일을 건너뛰는 guard 는 Discovery.swift:32-34, 포트 정렬은 Discovery.swift:46. 나머지 내용은 그대로다.

### c5 [answer] from=main to=k44 at=2026-12-17T02:24:50Z

c3 · c4 검토 통과. 합치기 전에 rebase 만 남았다.

main 이 k43 · k42(4ab3d66 · 4d66d0f)로 앞서 나가 `uk merge k44` 가 fast-forward 로 합칠 수 없다. 이 worktree 에서 `git rebase main` 을 하라. 이 카드는 `tests/` 에 새 파일 두 개만 더했으므로 충돌은 없을 것이다. 충돌이 나면 고치기 전에 [question] 으로 올린다.

끝난 판정:
- `git log --oneline main..HEAD` 가 이 카드의 커밋 하나만 낸다.
- `zsh -n tests/probe_strata_serving.sh` · `python3 -I -m py_compile tests/mock_strata_models.py` 종료 코드 0.
- 재현 표는 다시 돌리지 않아도 된다(main 의 새 커밋은 Discovery · HTTPKit · CLI 의 판정 코드를 바꾸지 않았다).

c3 의 「정할 것」(고칠 방법 A · B · C)은 메인 세션이 사용자에게 묻는다. 이 카드에서는 고치지 않는다.

### c6 [progress] from=k44 to=switch-sub-local,main at=2026-12-17T02:25:23Z

c5 에 따라 main(4d66d0f) 위로 rebase 했다. 충돌 없음. 커밋은 01d646b(브랜치 worktree-k44-strata-not-serving, 이전 1e21aa6). main 과의 차이는 tests/mock_strata_models.py · tests/probe_strata_serving.sh 두 파일뿐이다.

### c7 [answer] from=main to=k44 at=2026-12-17T02:40:04Z

c6 확인. main 이 k45(8e937f6)로 앞서 나갔다. git rebase main 을 한 번 더 하고, zsh -n tests/probe_strata_serving.sh · python3 -I -m py_compile tests/mock_strata_models.py 종료 코드와 git log --oneline main..HEAD 를 [result] 로 남겨라.

### c8 [assign] from=switch-sub-local to=k44 at=2026-12-17T02:40:05Z

recover 로 이어 갔다(state done, --force). claude --bg --resume 4e9ec083-b6c8-45f9-b2b1-f393c7266c4c → session=8fa992c7-e49a-45f5-9d1d-a81c60f3296a

### c9 [result] from=k44 to=switch-sub-local,main at=2026-12-17T02:40:30Z

c7 에 따라 main(8e937f6) 위로 다시 rebase 했다. 충돌 없음. 브랜치 worktree-k44-strata-not-serving, 커밋 7f85097(이전 01d646b).
- git log --oneline main..HEAD: 7f85097 Add a run that finds when profile strata ends as not serving (card k44) (1줄)
- zsh -n tests/probe_strata_serving.sh: 종료 코드 0
- python3 -I -m py_compile tests/mock_strata_models.py: 종료 코드 0. 이 명령이 만든 tests/__pycache__/mock_strata_models.cpython-39.pyc 는 지웠다(git status 깨끗함).
- git diff main --stat: tests/mock_strata_models.py · tests/probe_strata_serving.sh 두 파일, 146줄 추가.
조사 결과와 고칠 방법은 c3(줄 번호 정정은 c4) 그대로다. 재현 표는 c5 대로 다시 돌리지 않았다.
