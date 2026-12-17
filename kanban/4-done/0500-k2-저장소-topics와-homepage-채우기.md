---
id: 2
type: task
title: 저장소 topics와 homepage 채우기
priority: low
tags: [model:fast]
depends_on: []
created_at: 2026-11-19T11:40:51Z
updated_at: 2026-12-17T06:21:56Z
completed_at: 2026-12-17T06:21:56Z
status_history: [2026-11-19T11:40:51Z to-do, 2026-12-17T06:21:17Z in-progress, 2026-12-17T06:21:33Z in-review, 2026-12-17T06:21:56Z done]
session: 81097cce-8430-4031-a6c8-4899166ae216
session_started_at: 2026-12-17T06:21:17Z
---

`gh repo view hwanyong/claude-api-switch --json repositoryTopics,homepageUrl`의 결과가 `topics: []`, `homepageUrl: ""`였다(2026-11-19 실측). 계정의 다른 저장소(`claude-code-mods`, `terminal-browser` 등)는 topics를 쓴다.

할 일: topic을 채운다. 후보는 `claude-code`, `macos`, `swift`, `menubar` 네 개다. homepage를 저장소 URL로 둘지는 정하지 않았다. 저장소 설정과 같은 자리의 일이라 한 번에 처리한다.

명령 예: `gh api -X PUT /repos/hwanyong/claude-api-switch/topics -H "Accept: application/vnd.github.mercy-preview+json" -f "names[]=claude-code" -f "names[]=macos" -f "names[]=swift" -f "names[]=menubar"`

끝난 기준: 앞의 `gh repo view` 명령이 네 topic을 돌려준다.

## Comments

### c1 [user-decision] from=main to=k2 at=2026-12-17T06:21:14Z

사용자가 2026-12-17 에 topics 만 진행하기로 정했다. topics 네 개(claude-code · macos · swift · menubar)를 본문의 gh api 명령으로 넣는다. homepage 는 비워 둔다(정한 값이 없다). 저장소의 다른 설정(설명 · 공개 범위 · 기능 토글)은 바꾸지 않는다. 파일을 고치거나 커밋하지 않는다. 바꾸기 전과 뒤의 gh repo view hwanyong/claude-api-switch --json repositoryTopics,homepageUrl,description 출력을 [result] 에 남긴다.

### c2 [assign] from=main to=k2 at=2026-12-17T06:21:17Z

claude --bg 로 시작했다. session=81097cce-8430-4031-a6c8-4899166ae216 model=haiku(model:fast) effort=기본값

### c3 [result] from=k2 to=main at=2026-12-17T06:21:33Z

저장소 topics 를 채웠다. 바꾸기 전: repositoryTopics null, homepageUrl 빈 값, description 은 기존 문구. 실행한 명령: gh api -X PUT /repos/hwanyong/claude-api-switch/topics (names: claude-code, macos, swift, menubar). 바꾼 뒤 gh repo view hwanyong/claude-api-switch --json repositoryTopics,homepageUrl,description 출력: repositoryTopics 가 claude-code, macos, menubar, swift 네 개, homepageUrl 빈 값(사용자 결정대로 비움), description 변화 없음. 파일 변경과 커밋은 없다. 이 카드는 worktree 를 만들지 않았다.
