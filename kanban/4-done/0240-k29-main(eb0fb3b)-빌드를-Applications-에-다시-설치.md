---
id: 29
type: task
title: main(eb0fb3b) 빌드를 /Applications 에 다시 설치
priority: medium
tags: [model:standard, effort:medium]
depends_on: []
created_at: 2026-12-15T17:51:43Z
updated_at: 2026-12-15T17:55:24Z
completed_at: 2026-12-15T17:55:24Z
status_history: [2026-12-15T17:51:43Z to-do, 2026-12-15T17:51:50Z in-progress, 2026-12-15T17:54:59Z in-review, 2026-12-15T17:55:24Z done]
session: da38611a-24ce-47ac-84e3-4e64399aa91c
session_started_at: 2026-12-15T17:51:49Z
---

## 목표

main(eb0fb3b)을 빌드해 `/Applications/ClaudeAPISwitch.app` 을 바꿔 넣는다. 카드 k28 의 수정(`runProcess` 가 하위 프로세스에 stdin 을 물려주지 않음)이 설치본에 들어간다. 사용자가 2026-12-15 에 승인했다(「모두 권유대로 승인」, 질문 「stdin 수정(eb0fb3b)을 /Applications 에 다시 설치할까요?」).

## 배경

- 지금 설치본은 카드 k27 이 2026-12-14 20:01 에 설치한 main 3f4ce0c 빌드다. 3f4ce0c 와 eb0fb3b 의 차이는 `src/Sources/claude-switch/Core.swift` 2줄이다.
- 빌드 · 설치 방법(카드 k8 · k27): `CCSWITCH_BUILD_DIR=~/Library/Developer/claude-switch-build zsh dist/build_app.sh` 뒤 같은 변수로 `zsh install.sh`. 빌드 결과물은 로컬 디스크에 쓴다(전역 CLAUDE.md §19).
- `install.sh` 의 `open` 은 이미 떠 있는 앱을 다시 시작하지 않으므로 설치 전에 앱을 끝낸다. `install.sh` 가 `~/.local/bin` 의 sh 래퍼도 다시 쓴다(k27 c3).
- 카드 세션이 worktree 에서 돌면 그 worktree 는 origin/main 에서 시작한다. 이 카드를 띄우는 시각에 메인 세션이 main 을 origin 에 push 할 수 있으니 HEAD 를 해시로 맞춘다.

## 할 일

1. 빌드할 소스를 eb0fb3b 로 맞춘다(worktree 안이면 `git switch --detach eb0fb3b`). `git rev-parse --short HEAD` 가 `eb0fb3b` 가 아니면 빌드하지 말고 `[question]` 으로 올린다.
2. 빌드: 위 명령. 종료 코드 0, `codesign --verify --strict` 결과.
3. 백업: `ditto /Applications/ClaudeAPISwitch.app ~/Library/Developer/claude-switch-backup/ClaudeAPISwitch-20261215-pre-stdin.app`. 기존 백업은 그대로 둔다.
4. 실행 중인 앱을 끝내고(`osascript -e 'quit app "ClaudeAPISwitch"'`, 안 끝나면 kill) 같은 변수로 `zsh install.sh`. 옛 pid · 새 pid 를 `pgrep -lf ClaudeAPISwitch` 로 본다.
5. 설치된 실행 파일로 확인한다. 실제 `~/.claude/settings.json` · `~/.omlx` · Keychain 은 읽기만 한다.
   - `claude-switch status` 첫 두 줄을 설치 전 출력과 비교한다.
   - `sleep 600 | claude-switch local check omlx --tool codex --json` 종료 코드 0 과 `elapsed_ms`(k28 이 고친 것. 설정 폴더 `CLAUDE_CONFIG_DIR` · `CLAUDE_SWITCH_APPSUPPORT_DIR` · `CODEX_HOME` 은 임시 폴더).
   - `claude-switch backend-key omlx > /dev/null; echo $?` 가 0(값은 적지 않는다).
   - 위 출력에서 `grep -c -F -f <키 파일>` 0건(키 파일은 mode 600 임시 파일, 끝나면 지운다).

## 하지 않을 것

- 파일을 고치거나 커밋하지 않는다. `git push` 를 하지 않는다.
- 빌드 결과물을 `~/LOCAL` 아래(SMB)에 쓰지 않는다.
- `claude-switch switch …` 로 전역 모드를 바꾸지 않는다. oMLX 설정을 바꾸거나 다시 시작하지 않는다. oMLX 에는 위 `local check` 한 번 말고 요청을 보내지 않는다.
- 설치나 새 앱 실행이 실패하면 3 의 백업을 `/Applications` 에 되돌리고 다시 띄운 뒤 `[question]` 으로 올린다.

## 끝난 판정

- `/Applications/ClaudeAPISwitch.app/Contents/MacOS/claude-switch` 가 2 에서 빌드한 실행 파일과 같다(`cmp` 종료 코드 0).
- 새 pid 의 앱이 떠 있다.
- 5 의 확인이 기대대로다.

`[result]` 에 1 의 HEAD 해시, 빌드 · 설치 명령과 종료 코드, 백업 경로, 옛 pid · 새 pid, `cmp` 결과, 5 의 출력(키 값 없이)을 적는다.

## Comments

### c1 [assign] from=switch-sub-local to=k29 at=2026-12-15T17:51:50Z

claude --bg 로 시작했다. session=da38611a-24ce-47ac-84e3-4e64399aa91c model=sonnet(model:standard) effort=medium

### c2 [progress] from=k29 to=switch-sub-local,main at=2026-12-15T17:52:05Z

HEAD=eb0fb3b 확인(프로젝트 루트, main, 추적 파일 변경 없음). 옛 pid 61792. 다음: 빌드

### c3 [result] from=k29 to=switch-sub-local,main at=2026-12-15T17:54:56Z

완료. HEAD eb0fb3b(프로젝트 루트, main). 빌드: CCSWITCH_BUILD_DIR=~/Library/Developer/claude-switch-build zsh dist/build_app.sh 종료 0, codesign --verify --strict 종료 0. 백업: ~/Library/Developer/claude-switch-backup/ClaudeAPISwitch-20261215-pre-stdin.app(ditto 종료 0). 앱 종료 후 같은 변수로 zsh install.sh 종료 0. pid 옛 61792 -> 새 23220. cmp /Applications/.../MacOS/claude-switch 와 빌드 산출물 종료 0. 확인: status 첫 두 줄(current: official / official serving)이 설치 전과 동일. sleep 600 | local check omlx --tool codex --json(임시 CLAUDE_CONFIG_DIR·CLAUDE_SWITCH_APPSUPPORT_DIR·CODEX_HOME) 종료 0, ok true, elapsed_ms 12169, model Qwen4-35B-A3B-oQ4e-mtp, output_excerpt OK(stdin 을 물려받았다면 sleep 600 에 걸렸을 자리). backend-key omlx 종료 0. 출력 2개(stdout, stderr)에서 키 파일 grep -c -F -f 0건. 키 파일·임시 폴더 삭제함. 참고: 파이프라인 전체는 sleep 600 이 끝나야 종료되므로 sleep 을 pkill 로 끝냈다(check 자체는 12초에 끝남). 파일 수정·커밋·push 없음.
