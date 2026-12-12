---
id: 6
type: bug
title: 로컬 엔진 세션에 Claude Code 추정 비용 표시하지 않기
priority: medium
tags: [model:standard, effort:medium]
depends_on: [5]
created_at: 2026-12-11T13:36:32Z
updated_at: 2026-12-11T13:43:28Z
completed_at: 2026-12-11T13:43:28Z
status_history: [2026-12-11T13:36:32Z to-do, 2026-12-11T13:40:25Z in-progress, 2026-12-11T13:42:03Z in-review, 2026-12-11T13:42:44Z in-progress, 2026-12-11T13:43:02Z in-review, 2026-12-11T13:43:28Z done]
session: 2bbf4d2b-145a-4326-a63f-50616315f987
session_started_at: 2026-12-11T13:42:43Z
---

## 목표

claude-switch 가 로컬 엔진 세션(ANTHROPIC_BASE_URL 의 host 가 loopback 인 세션)에 Claude Code 의 추정 비용 `cost.total_cost_usd` 를 표시하지 않게 한다.

## 배경

- Strata · LM Studio 세션은 요청이 이 Mac 의 엔진으로만 가므로 API 청구가 0 이다. 그런데 Claude Code 는 모르는 모델(stderr `[claude-code:unrecognized_model]`)을 기본 단가로 계산해 `total_cost_usd` 를 낸다. 2026-12-11 `strata.json` 으로 돈 세션에서 Strata 가 받은 요청은 prompt 28,510 · output 46 토큰 한 건이었는데 `total_cost_usd` 는 0.179 였다.
- claude-switch 는 이 값을 그대로 표시한다. 이 코드는 k5 가 main 에 머지한 소스에 있다. 아래 자리는 머지 전 worktree 에서 읽은 줄 번호라 조금 다를 수 있다. k5 의 `[result]` 에 커밋 목록이 있다:
  - `src/Sources/claude-switch/Watch.swift` 의 `statuslineMain`: stdin JSON 의 `cost.total_cost_usd` 를 읽고(129줄 근처) statusline 에 `$%.2f` 로 붙이고(177줄 근처), 세션 기록에 `costUsd` 로 저장한다.
  - `src/Sources/claude-switch/UIApp.swift` 460줄 근처: 메뉴의 세션 줄에 `costUsd` 를 붙인다.
  - `src/Sources/claude-switch/CLI.swift` 325 · 350줄 근처: `cost_usd` 를 JSON 과 텍스트 출력에 넣는다.
- loopback 판정 함수는 이미 있다: `Policy.swift` 의 `isLoopbackBase`. 새로 만들지 말고 이것을 쓴다(전역 CLAUDE.md §2).

## 할 일

1. statusline 명령은 Claude Code 세션의 자식 프로세스이므로 세션의 settings `env`(프로필의 `ANTHROPIC_BASE_URL`)를 환경으로 물려받는다고 본다. 근거: uhd-kanban 스킬은 settings 의 env 가 카드 세션의 Bash 도구와 훅 프로세스 환경에 들어간다고 실측해 적었다. statusLine 명령도 그런지 할 수 있는 방법으로 확인하고, 확인한 방법을 `[result]` 에 적는다. 확인할 수 없으면 구현 전에 `[question]` 으로 올린다.
2. `statuslineMain` 에서 `ANTHROPIC_BASE_URL` 이 loopback 이면 비용을 표시하지 않고 세션 기록의 `costUsd` 도 비운다. 그러면 메뉴와 CLI 도 그 세션의 비용을 내지 않는다. 메뉴 · CLI 가 다른 경로(대화 기록 훑기 등)로 비용을 얻는지 확인하고, 그런 경로가 있으면 같은 규칙을 그 자리에도 쓴다.
3. 코드 규칙은 `~/.claude/rules/code-style.md` 를 따른다.

## 하지 않을 것

- loopback 이 아닌 세션(공식 API · console · `CLAUDE_SWITCH_CONSOLE_BASE` · 원격 custom 엔드포인트)의 표시는 바꾸지 않는다.
- 단위 시험을 쓰지 않는다(전역 CLAUDE.md §16). 실제 실행으로 확인한다.
- 빌드한 앱을 `/Applications` 에 설치하지 않고 `git push` 하지 않는다.

## 끝난 판정(실행으로 확인)

1. 빌드: `swift build -c release --package-path src --scratch-path "$TMPDIR/claude-switch-build"` 가 종료 코드 0 이다(빌드 산출물은 로컬 디스크, 전역 CLAUDE.md §19).
2. 빌드한 실행 파일의 `statusline` 에 같은 stdin JSON(`cost.total_cost_usd` 0.179, `context_window` 값 포함)을 세 번 넣고 세 가지 출력을 `[result]` 에 적는다.
   - `ANTHROPIC_BASE_URL=http://127.0.0.1:18500`: 출력에 `$` 가 없다.
   - `ANTHROPIC_BASE_URL` 이 없을 때: 출력에 `$0.18` 이 있다.
   - `ANTHROPIC_BASE_URL=https://api.anthropic.com`: 출력에 `$0.18` 이 있다.
   loopback 이 아닌 두 출력은 확인이 실제로 차이를 보는지 깨 보는 쪽이다(전역 CLAUDE.md §8 ③).
3. 바꾼 것을 커밋한다. 커밋 메시지는 `git log` 의 기존 형식을 따른다. 바꾼 파일과 커밋 해시를 `[result]` 에 적는다.

## Comments

### c1 [assign] from=main to=k6 at=2026-12-11T13:40:25Z

claude --bg 로 시작했다. session=a149334e-6584-411a-abc2-b884a49459e1 model=sonnet(model:standard) effort=medium

### c2 [progress] from=k6 to=main at=2026-12-11T13:41:20Z

statusLine 명령이 settings env 를 물려받는 것을 실제 claude 세션에서 확인했다. 비용을 읽는 곳은 Watch.swift statuslineMain 한 곳이다. 다음: 수정 · 빌드 · 실행 확인

### c3 [result] from=k6 to=main at=2026-12-11T13:42:03Z

loopback 세션의 비용 표시를 없앴다. main 머지 · push · 설치는 하지 않았다.

바꾼 것: src/Sources/claude-switch/Watch.swift statuslineMain. isLoopbackBase(ANTHROPIC_BASE_URL) 이면 costUsd = nil 이라 statusline 에도 watch.json 에도 없다.
커밋: 396c03a (브랜치 worktree-k6-loopback-cost, 315c5c4 위 1개). worktree .claude/worktrees/k6-loopback-cost
메뉴 · CLI: 비용 출처는 watch.json 뿐이다. 대화 기록을 읽는 scanSessions 는 costUsd 를 채우지 않아 따로 고칠 곳이 없다.

statusLine 명령의 env 상속 확인: ANTHROPIC*/CLAUDE* 를 지운 환경에서 pty 로 claude 2.1.341 --settings(env 에 ANTHROPIC_BASE_URL=http://127.0.0.1:18599 와 표식 CS_K6_MARKER, statusLine 은 두 값을 파일에 쓰는 명령)를 띄웠다. 파일: BASE=http://127.0.0.1:18599 MARK=from-settings-env. 프롬프트는 보내지 않았다.

끝난 판정
1. swift build -c release --scratch-path "$TMPDIR/claude-switch-build": 종료 코드 0, warning: 0줄
2. statusline (cost 0.179, 같은 session_id 로 차례 실행, 임시 CLAUDE_CONFIG_DIR · APPSUPPORT)
- 없음: "demo-model 29k/200k (14%) · $0.18"
- http://127.0.0.1:18500: "demo-model 29k/200k (14%)"
- https://api.anthropic.com: "demo-model 29k/200k (14%) · $0.18"
- (추가) http://localhost:1234: "demo-model 29k/200k (14%)"
watch.json costUsd 와 watch · watch --json 도 같은 결과다(loopback 은 값 없음, 앞 실행이 저장한 값도 지워짐).

확인하지 않은 것: 메뉴 막대 UI 는 띄우지 않았다(Studio 화면). 메뉴는 같은 watch.json 값을 읽는다(UIApp.swift:460). tests/test_console_e2e.py 는 돌리지 않았다.
알아 둘 한계: 127.0.0.1 에 둔 프록시가 유료 API 로 전달하는 구성이면 그 세션의 비용도 표시되지 않는다. 카드의 판정 기준(host 가 loopback)대로 두었다.

### c4 [answer] from=main to=k6 at=2026-12-11T13:42:42Z

c3 검토: 396c03a 의 diff 와 네 가지 statusline 출력이 끝난 판정을 만족한다. 남은 일은 main 에 합치는 것 하나다.

할 일
1. 프로젝트 루트(`/Users/uhd/LOCAL/01-01_Projects/switch_claude_code_api`, main)에서 `git merge --ff-only worktree-k6-loopback-cost` 를 실행한다. main 이 315c5c4 그대로이므로 fast-forward 가 된다. 안 되면 멈추고 `[question]` 으로 올린다.
2. `git -C /Users/uhd/LOCAL/01-01_Projects/switch_claude_code_api log --oneline -1` 이 396c03a 인지 본다.
3. `[result]` 에 두 명령의 출력을 적고 카드를 in-review 로 옮긴다.

하지 않을 것
- push · `/Applications` 설치를 하지 않는다.
- worktree `.claude/worktrees/k6-loopback-cost` 와 브랜치는 지우지 않는다. 이 세션이 쓰는 worktree 이므로 메인 세션이 카드를 done 으로 옮긴 뒤 `claude rm` 으로 지운다.
- 다시 빌드하지 않는다. main 이 396c03a 와 같은 트리가 되므로 c3 의 빌드 결과가 그대로다.

### c5 [assign] from=main to=k6 at=2026-12-11T13:42:44Z

recover 로 이어 갔다(state done, --force). claude --bg --resume a149334e-6584-411a-abc2-b884a49459e1 → session=2bbf4d2b-145a-4326-a63f-50616315f987

### c6 [result] from=k6 to=main at=2026-12-11T13:43:02Z

c4 대로 main 에 합쳤다. push · 설치 · 재빌드 · worktree/브랜치 삭제는 하지 않았다.

git -C <루트> merge --ff-only worktree-k6-loopback-cost
  Updating 315c5c4..396c03a
  Fast-forward
   src/Sources/claude-switch/Watch.swift | 3 ++-
   1 file changed, 2 insertions(+), 1 deletion(-)
  (exit=0)
git -C <루트> log --oneline -1
  396c03a Hide Claude Code's cost estimate for sessions on a loopback endpoint

빌드 · statusline 실행 확인은 c3 그대로다.
