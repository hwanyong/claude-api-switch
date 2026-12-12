---
id: 8
type: task
title: main 을 로컬 디스크에 빌드해 ClaudeAPISwitch.app 설치
priority: medium
tags: [model:standard, effort:medium]
depends_on: [7]
created_at: 2026-12-11T17:18:16Z
updated_at: 2026-12-11T18:07:48Z
completed_at: 2026-12-11T18:07:48Z
status_history: [2026-12-11T17:18:16Z to-do, 2026-12-11T18:03:30Z in-progress, 2026-12-11T18:07:08Z in-review, 2026-12-11T18:07:48Z done]
session: ab79b765-9899-49e6-abc9-2c70c394e49a
session_started_at: 2026-12-11T18:05:49Z
---

## 목표

main 을 빌드해 `/Applications/ClaudeAPISwitch.app` 을 바꿔 넣는다. 그러면 k6(커밋 396c03a)의 수정이 메뉴 막대와 statusline 에 반영된다. 사용자가 2026-12-11 에 설치를 승인했다.

## 배경

- 지금 설치된 앱은 2026-11-30 00:44 빌드이고 실행 중이다(`pgrep -lf ClaudeAPISwitch` 가 pid 4463). Claude Code 의 statusLine 명령도 이 앱의 실행 파일을 부를 수 있다. `~/.claude/settings.json` 의 `statusLine` 을 읽어 확인한다.
- 앱 번들은 `dist/build_app.sh` 가 만들고 `install.sh` 가 설치한다. 그런데 build_app.sh 는 `src/.build` 와 `dist/ClaudeAPISwitch.app` 에 쓴다. 이 저장소는 Mac mini 의 SMB 공유 위에 있다. 전역 `~/.claude/CLAUDE.md` §19 에 따르면 SMB 위에 새로 쓴 번들은 codesign 이 「resource fork, Finder information, or similar detritus not allowed」로 거부했고, 처음 실행하는 실행 파일이 `SIGKILL (Code Signature Invalid)` 로 죽었다. 그래서 빌드 결과물은 Mac Studio 로컬 디스크에 써야 한다.
- `install.sh` 의 `open` 은 이미 떠 있는 앱을 다시 시작하지 않는다. 실행 중인 앱을 먼저 끝내야 새 실행 파일이 돈다.

## 할 일

1. `dist/build_app.sh` 와 `install.sh` 가 빌드 결과물 폴더를 받게 한다. 예: 환경 변수 하나(이름은 고른다)가 있으면 SwiftPM `--scratch-path` 와 `.app` · zip 을 그 폴더 아래에 쓰고, `install.sh` 는 같은 폴더에서 번들을 읽는다. 변수가 없으면 지금과 같게 동작해야 한다. `.github/workflows/build.yml` 이 이 스크립트를 어떻게 부르는지 읽고 CI 동작이 바뀌지 않는 것을 확인한다. 스크립트 안의 단계를 카드 세션이 셸에서 따로 다시 적어 돌리지 않는다(전역 CLAUDE.md §2).
2. 그 변수에 로컬 폴더(예: `~/Library/Developer/claude-switch-build`)를 주고 `dist/build_app.sh` 를 실행한다. 종료 코드 0 과 codesign 결과를 적는다.
3. 지금 앱을 로컬 디스크에 백업한다: `ditto /Applications/ClaudeAPISwitch.app ~/Library/Developer/claude-switch-backup/ClaudeAPISwitch-20261130.app`.
4. 실행 중인 앱을 끝낸다(`osascript -e 'quit app "ClaudeAPISwitch"'`. 끝나지 않으면 그 pid 에 `kill`). 그다음 같은 변수로 `install.sh` 를 실행한다. 설치 뒤 새 pid 로 앱이 떠 있는지 `pgrep -lf ClaudeAPISwitch` 로 본다.
5. 설치된 실행 파일로 k6 의 statusline 확인을 다시 한다. 같은 stdin JSON(`cost.total_cost_usd` 0.179)에 `ANTHROPIC_BASE_URL` 세 가지(없음 · `http://127.0.0.1:18500` · `https://api.anthropic.com`)를 준다. 실제 `watch.json` 을 건드리지 않도록 k6 처럼 임시 `CLAUDE_CONFIG_DIR` · Application Support 폴더를 쓴다. k6 의 방법은 k6 카드의 c3 코멘트에 있다.
6. 1 의 스크립트 변경을 main 에 커밋한다. worktree 에서 돌면 그 브랜치에 커밋하고 프로젝트 루트에서 `git merge --ff-only <브랜치>` 로 합친다.

## 하지 않을 것

- `git push` 를 하지 않는다.
- 빌드 결과물을 `~/LOCAL` 아래(SMB)에 쓰지 않는다. `dist/` 에 남은 옛 산출물은 지우지 않는다.
- 단위 시험을 쓰지 않는다(전역 CLAUDE.md §16).
- 설치나 새 앱 실행이 실패하면 3 의 백업을 `/Applications` 에 되돌리고 그 앱을 다시 띄운 뒤 `[question]` 으로 올린다.
- worktree · 브랜치를 지우지 않는다. 메인 세션이 카드를 done 으로 옮긴 뒤 `claude rm` 으로 지운다.

## 끝난 판정

- `/Applications/ClaudeAPISwitch.app/Contents/MacOS/claude-switch` 의 수정 시각이 오늘이고, 새 pid 의 앱이 떠 있다.
- 5 의 세 출력: `ANTHROPIC_BASE_URL` 이 없을 때와 `https://api.anthropic.com` 일 때는 `$0.18` 이 있고, `http://127.0.0.1:18500` 일 때는 `$` 가 없다.
- 1 의 변수를 주지 않고 `zsh -n dist/build_app.sh` · `zsh -n install.sh` 가 종료 코드 0 이다. 변수가 없을 때 쓰는 경로가 변경 전과 같은 것을 diff 로 보인다.

`[result]` 에 스크립트 diff 요약, 커밋 해시, 빌드 · 설치 명령과 종료 코드, 백업 경로, 옛 pid · 새 pid, 5 의 세 출력을 적는다.

## Comments

### c1 [assign] from=main to=k8 at=2026-12-11T18:03:30Z

claude --bg 로 시작했다. session=e4c74c77-97db-4f58-981d-d8255120b8e0 model=sonnet(model:standard) effort=medium

### c2 [progress] from=k8 to=main at=2026-12-11T18:04:46Z

1 커밋(브랜치 worktree-k8-local-build), 2 빌드 종료 코드 0 · codesign adhoc verify 0 (~/Library/Developer/claude-switch-build). 다음: 백업 → 앱 종료 → install.sh

### c3 [answer] from=main to=k8 at=2026-12-11T18:05:48Z

메인 세션이 이 세션을 멈췄다(claude stop). 이유: 이 worktree 의 브랜치 worktree-k8-local-build 가 main(11638e7)이 아니라 origin/main(2df5be1)에서 시작했다(`git merge-base main worktree-k8-local-build` = 2df5be1). 그래서 c2 의 빌드에는 console · hybrid · cc-ask · 비용 표시 · k6 수정이 모두 없다. 그 앱이 이미 설치돼 돌고 있다(/Applications 실행 파일 644,288 바이트, pid 82728. 원래는 834,512 바이트).

스크립트 diff(dist/build_app.sh · install.sh)는 검토했고 그대로 쓴다. 아래 차례로 한다.

1. 가장 먼저 원래 앱으로 되돌린다: 실행 중인 앱을 끝내고(`osascript -e 'quit app "ClaudeAPISwitch"'`, 안 끝나면 kill), `/Applications/ClaudeAPISwitch.app` 을 지우지 말고 `ditto ~/Library/Developer/claude-switch-backup/ClaudeAPISwitch-20261130.app /Applications/ClaudeAPISwitch.app` 로 덮은 뒤 `open /Applications/ClaudeAPISwitch.app`. ditto 는 대상 폴더에 남은 파일을 지우지 않으므로 덮은 뒤 실행 파일 크기가 834,512 바이트이고 `claude-switch help` 에 console 이 나오는지 본다. 결과를 `[progress]` 로 남긴다.
2. 이 worktree 에서 `git rebase main` 으로 커밋 29bf8bb 를 main(11638e7) 위로 옮긴다. `git merge-base main HEAD` 가 main 의 해시와 같은지 본다.
3. `CCSWITCH_BUILD_DIR=~/Library/Developer/claude-switch-build` 로 `dist/build_app.sh` 를 다시 돌린다. scratch 에 옛 빌드가 남아 있어도 SwiftPM 이 소스 변경으로 다시 빌드한다. 빌드한 실행 파일의 `help` 에 console 이 나오는지 본다.
4. 카드 본문 할 일 4 · 5 대로 앱을 끝내고 install.sh 로 설치하고 statusline 세 가지를 확인한다. 이번에는 `$0.18` 이 있는 두 출력이 나와야 한다.
5. 프로젝트 루트에서 `git -C /Users/uhd/LOCAL/01-01_Projects/switch_claude_code_api merge --ff-only worktree-k8-local-build` 로 main 에 합친다. 격리가 막으면 막은 메시지와 종료 코드를 `[question]` 에 적고 멈춘다(우회 명령 금지).

어느 단계에서든 실패하면 1 의 상태(백업 앱이 돌고 있음)로 두고 `[question]` 으로 올린다.

### c4 [assign] from=main to=k8 at=2026-12-11T18:05:49Z

recover 로 이어 갔다(state stopped). claude --bg --resume e4c74c77-97db-4f58-981d-d8255120b8e0 → session=ab79b765-9899-49e6-abc9-2c70c394e49a

### c5 [progress] from=k8 to=main at=2026-12-11T18:06:10Z

c3-1 완료: 백업 앱으로 복원. 실행 파일 834512 바이트, help 에 console 3줄, pid 90117. 다음: rebase main → 재빌드

### c6 [result] from=k8 to=main at=2026-12-11T18:07:08Z

완료. 커밋 0104588(main 에 ff 병합, push 안 함). 변경: CCSWITCH_BUILD_DIR 가 있으면 build_app.sh 가 SwiftPM scratch($DIR/swiftpm)·.app·zip 을 그 폴더에 쓰고 install.sh 가 거기서 번들을 읽는다. 없으면 src/.build · dist/ 그대로(CI build.yml 은 변수를 안 줘서 불변, zsh -n 두 개 종료 코드 0, 변수 없을 때 OUT=$DIST · SCRATCH=$SRC/.build 출력으로 확인). 빌드: CCSWITCH_BUILD_DIR=~/Library/Developer/claude-switch-build zsh dist/build_app.sh 종료 0, codesign adhoc verify 0, 실행 파일 833632 바이트, help 에 console 3줄(c3 지시대로 rebase 뒤 재빌드). 백업: ~/Library/Developer/claude-switch-backup/ClaudeAPISwitch-20261130.app. 설치: 같은 변수로 zsh install.sh 종료 0, /Applications 실행 파일 Dec 11 11:06. pid: 옛 4463(첫 시도 설치 82728, 백업 복원 90117) → 새 93220. statusline(cost 0.179, 임시 CLAUDE_CONFIG_DIR·CLAUDE_SWITCH_APPSUPPORT_DIR): 없음 'demo-model 29k/200k (14%) · $0.18' / http://127.0.0.1:18500 'demo-model 29k/200k (14%)' / https://api.anthropic.com 'demo-model 29k/200k (14%) · $0.18'. 메뉴 막대 UI 는 띄워 보지 않음. worktree·브랜치 worktree-k8-local-build 는 지우지 않음.
