---
id: 61
type: task
title: docs/05 의 uhd-kanban 프로필 표 이름을 profiles.json 으로
priority: medium
tags: [model:standard, effort:low]
depends_on: []
created_at: 2026-12-17T19:27:08Z
updated_at: 2026-12-17T19:34:45Z
completed_at: 2026-12-17T19:34:45Z
status_history: [2026-12-17T19:27:08Z to-do, 2026-12-17T19:27:10Z in-progress, 2026-12-17T19:27:39Z in-review, 2026-12-17T19:34:45Z done]
session: 3dddd4e4-9a58-49e7-85ab-53264c327d58
session_started_at: 2026-12-17T19:27:10Z
commits: [74843c019c70504e591c1bf5ec02af5cc0880b86]
---

## 목표

`docs/05_session_profile_switch.md` 89행이 uhd-kanban 의 프로필 표를 `profiles.v2.json` 으로 적고 있다. 2026-12-17 에 이 보드를 uhd-kanban 0.43.0 의 형식 4 로 바꾸면서(`uk migrate`) 그 파일이 `.uhd-kanban/profiles.json` 으로 옮겨졌다. 문서의 이름을 실제 파일 이름에 맞춘다.

## 할 일

1. 89행의 `profiles.v2.json` 을 `profiles.json` 으로 고친다(`models.<이름>.settings` 는 그대로). 같은 행의 근거 칸이 uhd-kanban `SKILL.md` 를 가리키므로, `/Users/uhd/LOCAL/01-01_Projects/skill-kanban/plugins/uhd-kanban/skills/uhd-kanban/SKILL.md` 를 읽어 형식 4 의 프로필 표 이름과 `models.<이름>.settings` 키가 맞는지 확인한다. 다르면 고치지 말고 `[question]` 으로 올린다.
2. 저장소의 다른 자리(`kanban/` 밖)에 `profiles.v2` 가 남았는지 `git grep -n 'profiles\.v2' -- . ':!kanban'` 로 본다. 0건이어야 한다.
3. `README.md` · `README.ko.md` · `docs/04` 의 생성 구역에 영향이 없으므로 `tests/gen_doc_outputs.sh` 는 돌리지 않아도 된다. 다만 docs/05 에 `<!-- generated:` 구역이 있으면 그 안은 고치지 않고 `[question]` 으로 올린다.

## 하지 않을 것

- `.uhd-kanban/` · `kanban/` 을 고치지 않는다. `src/` 를 고치지 않는다. push 하지 않는다. main 에 합치지 않는다.

## 끝난 판정

`[result]` 에 커밋 해시 · 브랜치 · diff(한 줄), 2 의 `git grep` 출력 줄 수, SKILL.md 에서 확인한 프로필 표 이름과 그 줄 번호.

## Comments

### c1 [assign] from=main to=k61 at=2026-12-17T19:27:10Z

claude --bg 로 시작했다. session=3dddd4e4-9a58-49e7-85ab-53264c327d58 model=sonnet(model:standard) effort=low

### c2 [result] from=k61 to=main at=2026-12-17T19:27:39Z

docs/05 89행의 profiles.v2.json 을 profiles.json 으로 고쳤다. 커밋 74843c0, 브랜치 worktree-k61-docs05-profiles, diff 1줄(+1 -1). git grep -n 'profiles\.v2' -- . ':!kanban' 출력 0줄. SKILL.md 확인: 프로필 표 이름 .uhd-kanban/profiles.json(SKILL.md:27, 형식 2·3 보드의 옛 이름이 profiles.v2.json), models.<프로필>.settings 키(SKILL.md:184, :191)가 문서와 일치한다. docs/05 에 '<!-- generated:' 구역은 0건이라 tests/gen_doc_outputs.sh 는 돌리지 않았다. 질문 없음.
