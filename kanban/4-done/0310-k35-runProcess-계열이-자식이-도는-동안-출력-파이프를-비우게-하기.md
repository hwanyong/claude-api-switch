---
id: 35
type: bug
title: runProcess 계열이 자식이 도는 동안 출력 파이프를 비우게 하기
priority: medium
tags: [model:standard, effort:medium]
depends_on: []
created_at: 2026-12-16T23:15:05Z
updated_at: 2026-12-16T23:34:02Z
completed_at: 2026-12-16T23:34:02Z
status_history: [2026-12-16T23:15:05Z to-do, 2026-12-16T23:15:20Z in-progress, 2026-12-16T23:29:31Z in-review, 2026-12-16T23:32:15Z in-progress, 2026-12-16T23:33:07Z in-review, 2026-12-16T23:34:02Z done]
session: e2aec225-8015-43ef-808a-77a7b307af85
session_started_at: 2026-12-16T23:32:15Z
commits: [2ee50157f918a4e534b7a50bfc9b126637bf5f85]
---

## 목표

`src/Sources/claude-switch/Core.swift` 의 `runProcess` · `runProcessStdin` · `runShell` 이 하위 프로세스가 도는 동안 stdout · stderr 를 비우게 해, 출력이 파이프 버퍼보다 커도 멈추지 않게 한다.

## 결함 (카드 k28 이 코드로 찾았고 메인 세션이 inbox 에 기록한 것. 재현은 아직 안 했다)

세 함수 모두 자식이 끝나기를 기다린 뒤에 파이프를 읽는다. 자식의 출력이 파이프 버퍼(약 64 KB)를 넘으면 자식이 쓰기에서 멈추고, 부모는 자식이 끝나기를 기다리므로 시간 제한까지 간다.

## 바꿀 것

1. 실행 경로 하나로 결함을 먼저 재현한다. 시험용 코드나 숨은 명령을 더하지 않는다. 예: `local check <kind> --tool claude` 처럼 외부 도구를 `runProcess` 로 띄우는 경로에서, PATH 맨 앞의 임시 폴더에 64 KB 를 훨씬 넘게 출력하는 같은 이름의 대역 실행 파일을 두는 방법. 어떤 경로를 골랐고 그 도구를 어떻게 찾는지(`which` · PATH)를 `[result]` 에 적는다.
2. 자식이 도는 동안 stdout · stderr 를 읽는 구현을 한 곳에 두고, 세 함수가 그것을 쓰게 한다(같은 일을 세 번 짜지 않는다. 전역 규약 §2).
3. 카드 k28 이 정한 것(`runProcess` 의 자식 stdin 은 `FileHandle.nullDevice`)을 유지한다. `runProcessStdin` 은 stdin 을 쓰는 동안 출력이 차서 서로 기다리지 않도록 stdin 쓰기와 출력 읽기를 나눈다.
4. 시간 제한 · 종료 코드 · 출력 바이트가 고치기 전과 같게 전달되는지 확인한다.

## 실행으로 확인

| 확인 | 기대 |
|---|---|
| 1 의 경로, 대역이 1 MB 를 출력 | 고치기 전: 시간 제한까지 기다림(재현, 걸린 시간을 적는다). 고친 뒤: 대역이 끝나자마자 돌아오고, 받은 바이트 수가 1 MB |
| 같은 경로, 대역이 출력 없이 종료 코드 3 | 종료 코드가 그대로 전달됨 |
| 대역이 끝나지 않음 | 시간 제한이 고치기 전과 같게 동작 |
| `sleep 600 \| claude-switch local check omlx --tool codex --json`(실제 oMLX, 한 번) | 종료 코드 0(k28 의 stdin 수정이 그대로) |
| `status`(빈 Strata instance 폴더) | 고치기 전과 diff 0 |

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

### c1 [assign] from=switch-sub-local to=k35 at=2026-12-16T23:15:20Z

claude --bg 로 시작했다. session=4ea94966-1ac3-4cba-b90d-709aab59bc31 model=sonnet(model:standard) effort=medium

### c2 [progress] from=k35 to=switch-sub-local,main at=2026-12-16T23:18:09Z

main 빌드에서 결함 재현, Core.swift 수정 후 같은 확인 통과. 커밋함. 다음: 수정을 되돌린 빌드로 깨 보기, 실제 oMLX codex check, result 작성.

### c3 [result] from=k35 to=switch-sub-local,main at=2026-12-16T23:29:31Z

커밋 a7a684a, 브랜치 worktree-k35-runprocess-drain (worktree .claude/worktrees/k35-runprocess-drain). push · 합치기 안 함. 빌드 종료 코드 0.

파일별 diff: src/Sources/claude-switch/Core.swift 만 (+30 -55). private runCaptured 한 곳에서 stdout · stderr 를 자식이 도는 동안 읽고 stdin 은 따로 쓴다. runProcess(stdin=nullDevice 유지) · runProcessStdin · runShell 은 이 함수를 부른다(runShell 은 runProcessStdin("/bin/sh", ["-c", cmd]) 위임). 기본 시간 제한 15 · 5 · 3초 그대로.

재현 경로: ① `local check omlx --tool claude --timeout 8 --json`: 도구는 findTool("claude") 가 PATH 맨 앞에서 찾으므로 임시 폴더의 대역 `claude` 를 둠. oMLX 는 임시 CLAUDE_SWITCH_OMLX_HOME + 127.0.0.1 모의 서버. ② runShell 은 `statusline`: 임시 CLAUDE_CONFIG_DIR 의 statusLine command `cat`, stdin 1,048,632 byte 한 줄.

| 확인 | 고치기 전(main 빌드) | 고친 뒤 |
|---|---|---|
| 대역 stdout 1 MB (JSON, 끝에 result) | rc=76, 8.16s, timeout | rc=0, 0.19s, excerpt OK (1 MB JSON 전체가 파싱됨) |
| 대역 stderr 1 MB + exit 3 | rc=76, 8.02s, timeout | rc=76, 0.06s, "claude exit 3 ... LASTLINE" (stderr 마지막 줄) |
| stdout · stderr 각각 1 MB 이상 | timeout 8.02s | rc=0, 0.12s |
| 출력 없이 exit 3 | exit 3, 0.02s | exit 3, 0.02s (같음) |
| 끝나지 않음 | timeout 8.02s | timeout 8.02s (같음) |
| statusline (cat, stdin 1,048,632 byte) | rc=0, 3.01s, 출력 6 byte | rc=0, 0.02s, 출력 1,048,640 byte, 앞 1,048,632 byte 가 입력과 일치 |
| status (빈 Strata 폴더) | - | 고치기 전과 diff 0 |
| `sleep 600 \| local check omlx --tool codex --json` (실제 oMLX 1회) | - | rc=0, ok, excerpt OK, elapsed_ms 15991 (파이프라인 전체 600s 는 sleep 종료 대기) |

깨 보기: 커밋 후 읽기를 종료 뒤로 되돌려 빌드하면 1 MB 세 건 timeout 8s, statusline 출력 6 byte 로 결함이 다시 났고 git checkout 으로 되돌린 뒤 재빌드함.

설계 문서와 달라진 점: 없음 (이 동작을 적은 문서 없음).

한계: runProcessStdin 의 호출자는 /usr/bin/security(Keychain 쓰기) 하나라 실제로 실행하지 않았다. 같은 함수를 쓰는 runShell 의 stdin 1 MB 확인으로 대신했다. 자식이 끝난 뒤 손자 프로세스가 파이프를 쥐고 있으면 EOF 까지 기다리는 것은 고치기 전과 같다(바꾸지 않음).

### c4 [answer] from=main to=k35 at=2026-12-16T23:32:14Z

c3 검토 통과. 합치기 전에 rebase 가 남았다.

main 이 k33(61d9bf6) · k37(c4f1501) · k36 으로 앞서 나가 `uk merge k35` 가 fast-forward 로 합칠 수 없다. 이 worktree 에서 브랜치를 지금의 main 위로 rebase 하라(`git rebase main`). k33 도 `src/Sources/claude-switch/Core.swift` 를 고쳤다(`ensureDir` · `restrictAppSupport` · `atomicWrite` · `writeConsoleKey` · `logEvent`). 충돌이 나면 두 쪽 변경을 모두 살려 푼다. 어느 쪽을 버려야 하면 고치기 전에 [question] 으로 올린다.

rebase 뒤 끝난 판정:
1. 빌드 종료 코드 0(`CCSWITCH_BUILD_DIR=~/Library/Developer/claude-switch-build/k35`).
2. c3 의 확인 가운데 「대역 stdout 1 MB」 · 「끝나지 않음」 · 「statusline(stdin 1,048,632 byte)」 세 가지를 rebase 뒤 빌드로 다시 실행해 같은 결과인지 본다. 실제 oMLX 확인은 다시 하지 않는다.
3. k33 의 `tests/probe_file_modes.sh` 를 rebase 뒤 빌드로 한 번 실행해, k33 [result] 의 「k33」 열과 같은 결과(종료 코드 0, 600 · 700, 시험 토큰 0줄)인지 본다.
4. [result] 에 rebase 뒤 커밋 해시, `git log --oneline main..HEAD`, 충돌이 있었으면 푼 자리를 적는다.

카드 본문의 「공통: 하지 않을 것」은 그대로다.

### c5 [assign] from=switch-sub-local to=k35 at=2026-12-16T23:32:15Z

recover 로 이어 갔다(state done, --force). claude --bg --resume 4ea94966-1ac3-4cba-b90d-709aab59bc31 → session=e2aec225-8015-43ef-808a-77a7b307af85

### c6 [result] from=k35 to=switch-sub-local,main at=2026-12-16T23:33:07Z

c4 대응 끝: main 위로 rebase 함. 새 커밋 2ee5015 (옛 a7a684a), 충돌 없음(자동 적용). push · 합치기 안 함.

`git log --oneline main..HEAD`:
2ee5015 Read child stdout and stderr while the child runs (card k35)

빌드 종료 코드 0 (CCSWITCH_BUILD_DIR=~/Library/Developer/claude-switch-build/k35).

| 확인 (rebase 뒤 빌드) | 결과 |
|---|---|
| 대역 stdout 1 MB | rc=0, 0.29s, ok |
| 끝나지 않음 | 8.02s timeout (전과 같음) |
| statusline, stdin 1,048,632 byte | rc=0, 0.02s, 출력 1,048,640 byte, 앞부분이 입력과 일치 |
| 그 밖(stderr 1 MB + exit 3, 양쪽 1 MB, exit 3) | c3 와 같음 |
| tests/probe_file_modes.sh | 종료 코드 0, 폴더 700 · 앱 파일 600, stdout/stderr · switch.jsonl · watch.json 의 시험 토큰 0줄, 남은 임시 파일 0개, k33 열과 같음 |

실제 oMLX 확인은 지시대로 다시 하지 않았다.
