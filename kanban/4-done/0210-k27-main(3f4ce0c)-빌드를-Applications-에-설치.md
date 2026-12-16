---
id: 27
type: task
title: main(3f4ce0c) 빌드를 /Applications 에 설치
priority: medium
tags: [model:standard, effort:medium]
depends_on: []
created_at: 2026-12-15T03:00:38Z
updated_at: 2026-12-15T03:03:02Z
completed_at: 2026-12-15T03:03:02Z
status_history: [2026-12-15T03:00:38Z to-do, 2026-12-15T03:01:13Z in-progress, 2026-12-15T03:02:17Z in-review, 2026-12-15T03:03:02Z done]
session: b777504b-890e-41d1-94e0-2b974d342c57
session_started_at: 2026-12-15T03:01:13Z
---

## 목표

main(3f4ce0c)을 빌드해 `/Applications/ClaudeAPISwitch.app` 을 바꿔 넣는다. 카드 k13 · k17~k26 의 변경(apiKeyHelper 보존, oMLX 백엔드, `backend-key`, Codex 프로필, `local` 명령 묶음, 메뉴바 oMLX 항목)이 설치본에 들어간다. 사용자가 2026-12-14 에 승인했다(「설치도 진행해」). push 는 승인 범위가 아니다.

## 배경

- 빌드 · 설치 방법(카드 k8 이 정했다): `CCSWITCH_BUILD_DIR=~/Library/Developer/claude-switch-build zsh dist/build_app.sh` 뒤 같은 변수로 `zsh install.sh`. 빌드 결과물은 로컬 디스크에 쓴다(전역 CLAUDE.md §19. 저장소는 SMB 위에 있다).
- `install.sh` 의 `open` 은 이미 떠 있는 앱을 다시 시작하지 않으므로 설치 전에 앱을 끝낸다.
- 카드 세션의 worktree 는 로컬 main 이 아니라 origin/main 에서 시작한다(`~/.claude/settings.json` 의 `worktree.baseRef` 가 `fresh`). origin/main 은 로컬 main 보다 16커밋 뒤다.
- 이 카드 뒤에 카드 k16 이 oMLX 실행 시험을 다시 한다. 이 카드는 oMLX 에 감지 요청만 보내고 세션 · 생성 요청을 보내지 않는다.

## 할 일

1. 빌드할 소스를 main 으로 맞춘다. worktree 안이면 `git switch --detach 3f4ce0c` 를 실행하고 `git rev-parse --short HEAD` 가 `3f4ce0c` 인지 본다. 다르면 빌드하지 말고 `[question]` 으로 올린다.
2. 빌드: 위 명령. 종료 코드 0 과 `codesign --verify --strict` 결과를 적는다. 빌드한 실행 파일의 `help` 에 `local status` · `backend-key omlx|strata|custom` 줄이 있는지 본다.
3. 백업: `ditto /Applications/ClaudeAPISwitch.app ~/Library/Developer/claude-switch-backup/ClaudeAPISwitch-20261214-pre-omlx.app`. 그 폴더의 기존 백업은 그대로 둔다.
4. 실행 중인 앱을 끝내고(`osascript -e 'quit app "ClaudeAPISwitch"'`, 안 끝나면 kill) 같은 변수로 `zsh install.sh` 를 실행한다. 옛 pid · 새 pid 를 `pgrep -lf ClaudeAPISwitch` 로 본다.
5. `~/.local/bin/claude-switch` 와 `~/.local/bin/cc-ask` 를 `ls -l` 로 본다. `/Applications/ClaudeAPISwitch.app` 안을 가리키는 링크면 그대로 둔다. 따로 복사된 파일이면 설치된 앱의 `install-cli` 를 실행하고 전후 `ls -l` 을 적는다.
6. 설치된 실행 파일로 확인한다. 실제 `~/.claude/settings.json` · `~/.omlx` · Keychain 은 읽기만 한다(아래 명령은 쓰지 않는다).
   - `claude-switch status` 첫 두 줄(지금 전역 모드). 설치 전 옛 실행 파일로 같은 명령을 실행해 둔 출력과 비교한다.
   - `claude-switch local status --kind omlx --json` 종료 코드 0 과 `python3 -m json.tool` 통과.
   - `claude-switch backend-key omlx > /dev/null; echo $?` 가 0. 출력 바이트 수만 적고 값은 적지 않는다.
   - `~/.claude/settings.json` 의 `apiKeyHelper` 값이 이 앱의 명령이면 그 명령을 설치된 실행 파일로 실행해 종료 코드가 0 인지 본다(stdout 은 `/dev/null`).
   - 위 모든 출력에서 `grep -c -F -f <키 파일>` 0건(키 파일은 mode 600 임시 파일, 끝나면 지운다).

## 하지 않을 것

- 파일을 고치거나 커밋하지 않는다. `git push` 를 하지 않는다.
- 빌드 결과물을 `~/LOCAL` 아래(SMB)에 쓰지 않는다.
- `claude-switch switch …` 로 전역 모드를 바꾸지 않는다. oMLX 설정을 바꾸거나 다시 시작하지 않는다. oMLX 에 세션 · 생성 요청을 보내지 않는다.
- 설치나 새 앱 실행이 실패하면 3 의 백업을 `/Applications` 에 되돌리고 다시 띄운 뒤 `[question]` 으로 올린다.
- worktree 를 지우지 않는다. 메인 세션이 카드를 done 으로 옮긴 뒤 `claude rm` 으로 지운다.

## 끝난 판정

- `/Applications/ClaudeAPISwitch.app/Contents/MacOS/claude-switch` 가 2 에서 빌드한 실행 파일과 같다(`cmp` 종료 코드 0).
- 새 pid 의 앱이 떠 있다.
- 6 의 확인이 기대대로다.

`[result]` 에 1 의 HEAD 해시, 빌드 · 설치 명령과 종료 코드, 백업 경로, 옛 pid · 새 pid, 5 의 결과, `cmp` 결과, 6 의 출력(키 값 없이)을 적는다.

## Comments

### c1 [assign] from=switch-sub-local to=k27 at=2026-12-15T03:01:13Z

claude --bg 로 시작했다. session=b777504b-890e-41d1-94e0-2b974d342c57 model=sonnet(model:standard) effort=medium

### c2 [progress] from=k27 to=switch-sub-local,main at=2026-12-15T03:01:52Z

1·2단계 완료: HEAD 3f4ce0c, 빌드 종료 코드 0, codesign --verify --strict 통과, help 에 local status · backend-key 있음. 다음: 백업 · 앱 종료 · install.sh

### c3 [result] from=k27 to=switch-sub-local,main at=2026-12-15T03:02:17Z

설치 완료. main 3f4ce0c 빌드가 /Applications/ClaudeAPISwitch.app 에 들어갔다. 파일 수정 · 커밋 · push 없음.

1. HEAD: 3f4ce0c (프로젝트 루트 main checkout, tracked 파일 변경 0. worktree 는 만들지 않음).
2. 빌드: CCSWITCH_BUILD_DIR=~/Library/Developer/claude-switch-build zsh dist/build_app.sh → 종료 0. codesign --verify --strict 종료 0. help 에 `local status [--kind K] [--serving] [--json]` · `backend-key omlx|strata|custom` 있음.
3. 백업: ~/Library/Developer/claude-switch-backup/ClaudeAPISwitch-20261214-pre-omlx.app (ditto 종료 0, 옛 실행 파일과 cmp 0). 기존 백업 2개 그대로.
4. osascript quit 종료 0 → 같은 변수로 zsh install.sh 종료 0. 옛 pid 9362 → 새 pid 61792.
5. ~/.local/bin/claude-switch · cc-ask 는 심볼릭 링크가 아니라 /Applications 안 실행 파일을 exec 하는 sh 래퍼. install.sh 가 install-cli 를 실행해 다시 썼다. 크기 85 · 89 바이트 그대로, mtime Dec 11 22:19 → Dec 14 20:01.
cmp: 빌드 실행 파일 ↔ 설치 실행 파일 종료 0. 설치본 codesign --verify --strict 종료 0.
6. status 첫 두 줄: `current: official` / `  official serving` (설치 전 출력과 diff 0).
- local status --kind omlx --json: 종료 0, python3 -m json.tool 통과, stderr 0바이트. omlx present=true serving=true version=0.8.6rc2, sessions claude · codex supported=true, global.kind=official.
- backend-key omlx: 종료 0, stdout 33바이트, stderr 0바이트.
- ~/.claude/settings.json 에 apiKeyHelper 없음 → 실행 대상 없음. settings.json 의 SHA-256 은 확인 전후 같음.
- 키 검색: grep -c -F -f <mode 600 키 파일, 1줄> 이 6 의 출력 · 빌드 로그에서 0건. 키 파일은 지움.

확인하지 않은 것: 메뉴바의 oMLX 항목 표시(화면을 캡처 · 조작하지 않음).
