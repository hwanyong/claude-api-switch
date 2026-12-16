---
id: 28
type: bug
title: runProcess 가 하위 프로세스에 stdin 을 물려줘 local check 가 파이프에서 시간 제한
priority: medium
tags: [model:standard, effort:medium]
depends_on: []
created_at: 2026-12-15T03:25:54Z
updated_at: 2026-12-15T03:34:44Z
completed_at: 2026-12-15T03:34:44Z
status_history: [2026-12-15T03:25:54Z to-do, 2026-12-15T03:26:04Z in-progress, 2026-12-15T03:33:45Z in-review, 2026-12-15T03:34:44Z done]
session: fdf99faf-b139-4d57-b082-32be258925f6
session_started_at: 2026-12-15T03:26:03Z
commits: [eb0fb3bd1df58f4ab61f86d10c6d6a0285e1ec60]
---

## 목표

`runProcess`(`src/Sources/claude-switch/Core.swift:160`)가 하위 프로세스에 호출한 쪽의 stdin 을 그대로 물려주는 결함을 고친다. 그 때문에 stdin 이 열린 파이프인 자리(에이전트의 Bash 도구, `cmd | claude-switch …`)에서 `claude-switch local check omlx --tool codex` 가 120초 시간 제한으로 종료 코드 76 을 낸다.

## 배경 (카드 k16 c11 5절, HEAD 3f4ce0c)

- `local check` 의 왕복 시험(`src/Sources/claude-switch/LocalCLI.swift:660`)은 `runProcess` 로 도구를 띄운다. `runProcess` 는 `standardInput` 을 정하지 않는다.
- `codex exec` 는 stdin 이 터미널이 아니면 EOF 까지 읽는다(`Reading additional input from stdin...`). 열린 파이프에서는 EOF 가 오지 않아 oMLX 에 요청이 0건인 채 시간 제한에 걸렸다. `< /dev/null` 을 붙이면 9,978 ms 에 종료 코드 0 이었다.
- 카드 k22 의 첫 `local check omlx --tool claude` 도 120초를 넘겨 76 이었다(그때는 oMLX 의 다른 요청과 겹친 탓으로 적었다). `claude -p` 도 stdin 이 파이프이면 읽으므로 같은 원인일 수 있다. 이 카드에서 가른다.
- stdin 을 넘겨야 하는 호출은 따로 `runProcessStdin`(`Core.swift:187`)이 갖는다. `runProcess` 의 다른 호출(`security`, `lms`, `open`, `which`, `codex --version`)은 stdin 을 쓰지 않는다.

## 할 일

1. `runProcess` 에서 `standardInput` 을 `FileHandle.nullDevice` 로 둔다. 호출하는 자리마다 고치지 않는다(전역 규약 §1 · §2).
2. `git grep -n 'Process()' src` 로 `runProcess` · `runProcessStdin` 밖에서 하위 프로세스를 띄우는 자리를 찾고, stdin 을 물려줄 이유가 없는 자리가 있으면 `[result]` 에 적는다(고칠지는 `[question]`).
3. 빌드: `CCSWITCH_BUILD_DIR=~/Library/Developer/claude-switch-build zsh dist/build_app.sh`, 종료 코드 0.

## 실행으로 확인

설정 폴더는 임시 폴더로 준다(`CLAUDE_CONFIG_DIR` · `CLAUDE_SWITCH_APPSUPPORT_DIR` · `CODEX_HOME`). oMLX 에는 아래 확인에 필요한 왕복만 보낸다.

| 확인 | 기대 |
|---|---|
| 고치기 전 실행 파일: `sleep 600 \| claude-switch local check omlx --tool codex --json` | 종료 코드 76(재현) |
| 고친 실행 파일: 같은 명령 | 종료 코드 0, `elapsed_ms` 적기 |
| 고친 실행 파일: `sleep 600 \| claude-switch local check omlx --tool claude --json` | 종료 코드 0. 고치기 전 실행 파일의 같은 명령 결과도 적어 k22 의 76 이 같은 원인이었는지 가른다 |
| 고친 실행 파일: `local check omlx --tool codex --json < /dev/null` · 터미널 stdin 이 아닌 일반 실행 | 종료 코드 0 |
| `status` · `local status --kind omlx --json` 출력 | 고치기 전 실행 파일과 diff 0(시각처럼 실행마다 바뀌는 값은 거른 방법을 적는다) |

일부러 깨 보기: 1 의 줄을 빼고 빌드해 첫 줄의 76 이 다시 나오는 것을 보고 되돌린다(§8 ③).

## 하지 않을 것

- `/Applications` 에 설치하지 않는다(설치는 사용자 승인을 따로 받는다). push 하지 않는다.
- oMLX 설정을 바꾸거나 다시 시작하지 않는다. 실제 `~/.claude` · `~/.codex` 를 쓰지 않는다.
- 단위 시험 파일 · 시험 대상을 만들지 않는다(전역 CLAUDE.md §16). 코드 규칙 `~/.claude/rules/code-style.md` 를 먼저 읽는다.
- 키 · 토큰 값을 출력 · 코멘트 · 커밋에 적지 않는다.

## 끝난 판정

1. 빌드 종료 코드 0.
2. 위 표의 확인을 모두 실행하고 명령 · 결과를 `[result]` 에 표로 적는다.
3. 일부러 깨 보기 결과.
4. `[result]` 에 커밋 해시 · 브랜치 · diff 요약 · 2 의 조사 결과를 적는다. 이 카드의 브랜치에 커밋하고 main 에 합치지 않는다.

## Comments

### c1 [assign] from=switch-sub-local to=k28 at=2026-12-15T03:26:04Z

claude --bg 로 시작했다. session=fdf99faf-b139-4d57-b082-32be258925f6 model=sonnet(model:standard) effort=medium

### c2 [progress] from=k28 to=switch-sub-local,main at=2026-12-15T03:29:41Z

고치기 전 빌드로 codex 파이프 76 재현(120006 ms), claude 파이프는 고치기 전에도 rc 0. Core.swift runProcess 에 nullDevice 추가·빌드 rc 0. 다음: 고친 실행 파일 확인 표, 깨 보기, 커밋.

### c3 [result] from=k28 to=switch-sub-local,main at=2026-12-15T03:33:44Z

끝. 커밋 eb0fb3b, 브랜치 worktree-k28-runprocess-stdin (main 에 합치지 않음, push 안 함).
diff: src/Sources/claude-switch/Core.swift 2줄 추가. runProcess 에 주석 1줄 + p.standardInput = FileHandle.nullDevice.
빌드: CCSWITCH_BUILD_DIR=~/Library/Developer/claude-switch-build zsh dist/build_app.sh → 종료 코드 0. /Applications 설치 안 함.

확인 (CLAUDE_CONFIG_DIR · CLAUDE_SWITCH_APPSUPPORT_DIR · CODEX_HOME · CLAUDE_SWITCH_KEYCHAIN_FILE 은 임시 폴더, oMLX 설정은 읽기만)
| 실행 파일 · 명령 · stdin | rc | elapsed_ms |
|---|---|---|
| 고치기 전 · local check omlx --tool codex --json · sleep 600 파이프 | 76 (timeout after 120 s) | 120006 |
| 고치기 전 · --tool claude · 파이프 | 0 (OK) | 28984 |
| 고친 뒤 · --tool codex · 파이프 | 0 (OK) | 13793 |
| 고친 뒤 · --tool claude · 파이프 | 0 (OK) | 44697 |
| 고친 뒤 · --tool codex · < /dev/null | 0 (OK) | 6773 |
| 고친 뒤 · --tool codex · 리다이렉트 없음(Bash 도구, tty 아님) | 0 (OK) | 4701 |
| status (전/후) | 0/0 | stdout·stderr diff 0 |
| local status --kind omlx --json (전/후) | 0/0 | grep -vE '\"(exe|generated_at)\"' 로 두 줄을 거른 뒤 diff 0. stderr diff 0 |

k22 의 76: 고치기 전에도 claude 는 파이프에서 rc 0 이었으므로, 열린 파이프만으로는 claude 의 76 이 나지 않는다. codex 와 같은 원인이 아니다. k22 당시 원인은 이 카드에서 더 확인하지 않았다.

깨 보기: nullDevice 줄을 지우고 빌드(rc 0) → codex 파이프 rc 76, elapsed_ms 120001. 되돌려 다시 빌드 rc 0, 실행 파일 SHA-256 이 확인에 쓴 것과 같다.

할 일 2 (git grep -n 'Process()' src): runProcess · runProcessStdin 밖은 Core.swift 의 runShell 한 곳이고 stdin 을 Pipe 로 지정한다. execv(LocalCLI.swift local run) · execve(SessionAsk.swift)는 도구가 이 프로세스를 대체하므로 stdin 을 물려주는 것이 의도다. 고칠 곳 없음, 질문 없음.

범위 밖 발견(고치지 않음): runProcess · runProcessStdin · runShell 은 자식 종료 뒤에야 파이프를 읽어, 출력이 파이프 버퍼를 넘으면 timeout 이 될 수 있다. 코드로 확인, 재현 안 함.
