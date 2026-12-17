---
id: 58
type: bug
title: 꺼진 LM Studio 를 상태 확인이 다시 띄우지 않게
priority: medium
tags: [model:standard, effort:medium]
depends_on: []
created_at: 2026-12-17T10:37:43Z
updated_at: 2026-12-17T12:32:53Z
completed_at: 2026-12-17T12:32:53Z
status_history: [2026-12-17T10:37:43Z to-do, 2026-12-17T10:37:46Z in-progress, 2026-12-17T10:40:12Z in-review, 2026-12-17T12:32:53Z done]
session: 88dbbca3-2a7d-4743-8cee-aca81693a2a0
session_started_at: 2026-12-17T10:37:46Z
commits: [ac6161c14e93cc0277f87eb861acd17371d5a452]
---

## 목표

LM Studio(이 Mac 의 앱 이름 `Bionic`)가 꺼져 있을 때 claude-switch 와 시험 스크립트가 LM Studio 를 띄우지 않게 한다. 사용자는 메모리를 아끼려고 쓰지 않는 로컬 모델 서비스를 종료해 둔다(사용자 지시 2026-12-17: 「사용이 끝난 모델과 서비스는 종료해서 메모리를 아껴」). 상태를 읽는 명령이 그 서비스를 다시 띄우면 그 지시가 무력해진다.

## 알려진 사실

- 카드 k57 의 관찰(c2 · c6): Bionic 이 꺼져 있을 때 `~/.lmstudio/bin/lms ps --json` 이 LM Studio 로컬 서비스를 스스로 띄웠다. k57 이 Bionic 을 종료한 뒤 Strata 차례의 시작 전 확인(`tests/probe_real_backends.sh` 의 `lms_loaded`, 53행 · 60행)에서 Bionic 이 다시 떴다(10:20:52Z, 부모 launchd, `--run-as-service`).
- 메인 세션이 10:34Z 에 Bionic 을 종료한 뒤 3분 동안은 저절로 다시 뜨지 않았다(그동안 claude-switch 명령 · 메뉴를 쓰지 않았다).
- claude-switch 는 LM Studio 포트 후보를 고를 때 `lms server status` 를 실행한다(Discovery.swift 의 `lmPortCandidates` → `runProcess(lms, ["server", "status"])`, 422~423행). 이 경로는 `status` · `switch` · `profile` · 메뉴 앱의 상태 갱신(UIApp.swift 의 `refreshAsync`, 메뉴를 열 때 15초가 지났으면 부름)에서 쓰인다. `lms server status` 가 꺼진 LM Studio 를 띄우는지는 아직 재지 않았다.
- `lms server start`(Discovery.swift 479행)는 사용자가 `switch lmstudio` 로 LM Studio 를 고를 때만 쓰는 의도된 시작이다. 이 카드는 그 동작을 바꾸지 않는다.

## 할 일

1. Bionic 이 꺼진 상태에서 다음 명령이 Bionic(또는 LM Studio 의 다른 프로세스)을 띄우는지 각각 잰다: `lms ps --json`, `lms server status`, 설치본 `claude-switch status`, `claude-switch local status --kind lmstudio --json`, `claude-switch profile lmstudio`(임시 설정 폴더). 각 측정 뒤 띄워진 프로세스는 `osascript -e 'quit app "Bionic"'` 로 종료하고 없어진 것을 확인한 뒤 다음 측정으로 넘어간다.
2. 띄우는 명령이 claude-switch 의 탐지 경로에 있으면, LM Studio 가 떠 있지 않을 때(프로세스가 없거나 포트가 닫혔을 때) 그 명령을 부르지 않게 고친다. 떠 있는지 판정하는 코드는 한 곳에 두고 탐지와 `lmPortCandidates` 가 함께 쓴다. LM Studio 가 꺼져 있으면 탐지 결과는 「stopped」 여야 한다.
3. `tests/probe_real_backends.sh` 의 LM Studio 상태 확인도 같은 원칙으로 고친다: LM Studio 가 떠 있지 않으면 `lms` 를 부르지 않고 `stopped` 로 적는다.

## 하지 않을 것

- LM Studio 에 모델을 올리지 않는다. oMLX · Strata 를 건드리지 않는다(oMLX 와 그 `MarkItDown` 은 그대로 둔다).
- 측정 때문에 띄워진 Bionic 은 측정마다 종료한다. 카드를 끝낼 때 Bionic 이 꺼져 있게 둔다(사용자가 다시 띄운다).
- 사용자의 `~/Library/Application Support/ClaudeAPISwitch` 에서 `switch` 를 실행하지 않는다. `profile` · `switch` 는 임시 폴더(`CLAUDE_SWITCH_APPSUPPORT_DIR` · `CLAUDE_CONFIG_DIR` · `CLAUDE_SWITCH_KEYCHAIN_FILE`)로 실행한다.
- `/Applications` 에 설치하지 않는다. push 하지 않는다. main 에 합치지 않는다.
- 단위 시험을 만들지 않는다(전역 CLAUDE.md §16). 코드 규칙 `~/.claude/rules/code-style.md` 를 먼저 읽는다.
- 빌드: `CCSWITCH_BUILD_DIR=~/Library/Developer/claude-switch-build/<이 카드 id> zsh dist/build_app.sh`.
- 키 · 토큰 값을 출력 · 코멘트에 적지 않는다.

## 끝난 판정

1. 빌드 종료 코드 0.
2. 할 일 1 의 표: 명령마다 고치기 전 판(설치본)과 고친 판에서 Bionic 이 떴는지(pid · 시작 시각), 그 명령의 출력에서 lmstudio 줄.
3. Bionic 이 떠 있을 때 고친 판의 `status` · `local status --kind lmstudio` 가 고치기 전 판과 같은 lmstudio 결과(serving · 포트 · 모델 수)를 낸다(모델은 올리지 않은 상태로).
4. 일부러 깨 보기: 고친 판정을 되돌려 빌드하면 꺼진 상태에서 Bionic 이 다시 뜨는 것을 보고 되돌린다.
5. `[result]` 에 커밋 해시 · 브랜치 · 파일별 diff 요약, 카드를 끝낼 때 Bionic 이 꺼져 있는 것(pgrep 결과).

## Comments

### c1 [assign] from=main to=k58 at=2026-12-17T10:37:46Z

claude --bg 로 시작했다. session=88dbbca3-2a7d-4743-8cee-aca81693a2a0 model=sonnet(model:standard) effort=medium

### c2 [result] from=k58 to=main at=2026-12-17T10:40:11Z

결과: 브랜치 worktree-k58 커밋 ac6161c. 파일 1개 tests/probe_real_backends.sh (+5 -1): lms_loaded 가 Bionic|LM Studio 앱 주 프로세스(pgrep)가 없으면 lms 를 부르지 않고 stopped 를 적는다. src 는 바꾸지 않았다(빌드 안 함, 고칠 대상이 없었다).
측정(앱 꺼진 상태, 매 측정 뒤 osascript quit 로 종료·pgrep 0 확인): | 명령 | Bionic 뜸 | | lms ps --json | 뜸(pid 93029, 03:38:18 로컬, --run-as-service, 출력 'Starting local model service...' 뒤 []) | | lms server status | 안 뜸('The server is not running.') | | 설치본 claude-switch status | 안 뜸(lmstudio stopped) | | 설치본 local status --kind lmstudio --json | 안 뜸 | | 설치본 profile lmstudio(임시 폴더) | 안 뜸('not serving at http://127.0.0.1:8234'). 즉 claude-switch 의 탐지 경로(lmPortCandidates → lms server status)는 꺼진 LM Studio 를 띄우지 않고, 띄운 것은 lms ps 이며 그 호출은 tests/probe_real_backends.sh 의 lms_loaded 에만 있다(git grep 로 src 에 'ps' 호출 0건 확인). 그래서 할 일 2(탐지 코드)는 해당 없음, 할 일 3 만 고쳤다. k57 의 10:20:52Z 재기동은 probe 의 lms_loaded 로 설명된다.
고친 뒤: 앱 꺼짐에서 lms_loaded 는 stopped, 6초 뒤 프로세스 0. 일부러 깨 보기(HEAD 의 옛 함수): 같은 조건에서 Bionic 이 pid 533(03:39:41)으로 다시 뜸, 종료함. 앱 켜짐에서 고친 함수는 -(모델 없음) 를 낸다. 앱 켜짐 상태 claude-switch status 는 lmstudio serving, local status 는 base 127.0.0.1:1234 serving true(src 무변경이라 고치기 전과 동일). 끝난 시점 pgrep Bionic|.lmstudio/apps 0건(꺼져 있음).
