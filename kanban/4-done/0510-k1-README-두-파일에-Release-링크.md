---
id: 1
type: task
title: README 두 파일에 Release 링크
priority: medium
tags: [model:standard, effort:low]
depends_on: []
created_at: 2026-11-19T11:40:51Z
updated_at: 2026-12-17T06:22:19Z
completed_at: 2026-12-17T06:22:19Z
status_history: [2026-11-19T11:40:51Z to-do, 2026-12-17T06:21:16Z in-progress, 2026-12-17T06:22:03Z in-review, 2026-12-17T06:22:19Z done]
session: 11e1f67b-5397-414b-ac8a-b9cab0eba5b3
session_started_at: 2026-12-17T06:21:16Z
commits: [ed373de389b38f0f54a2c98709584575d639c9a2]
---

`README.md:47-48`과 `README.ko.md:46`이 태그 push → GitHub Actions → Release 흐름을 설명하지만 Releases 페이지 링크는 없다. `grep -n -i -E "release|download|badge" README.md README.ko.md`로 재니 링크 줄이 0건이었다(2026-11-19 실측). 미리 지어 온 zip을 받으려는 독자가 Release 페이지를 스스로 찾아야 한다.

할 일: 두 파일의 그 문장에 https://github.com/hwanyong/claude-api-switch/releases 를 링크로 붙인다. 영어판과 한국어판 같은 자리에 같은 링크로, 두 벌이 어긋나지 않게.

끝난 기준: `grep -n "releases" README.md README.ko.md`에 두 파일 각각 한 줄 이상이 나오고, `git diff`에서 표와 목록의 줄바꿈이 깨지지 않았음을 확인한다. ad-hoc 서명과 격리 플래트 각 설명은 그대로 옆에 남아야 한다.

## Comments

### c1 [user-decision] from=main to=k1 at=2026-12-17T06:21:14Z

사용자가 2026-12-17 에 이 카드 진행을 승인했다. 지킬 것: 이 카드의 worktree 에서 커밋까지만 한다(push · main 에 합치기는 메인 세션이 한다). README.md · README.ko.md 에는 tests/gen_doc_outputs.sh 가 채우는 생성 구역(<!-- generated:ID --> … <!-- /generated -->)이 있다. 링크는 생성 구역 밖에 넣고, 빌드한 실행 파일로 zsh tests/gen_doc_outputs.sh <실행 파일> check 종료 코드 0 을 확인한다(빌드는 CCSWITCH_BUILD_DIR=~/Library/Developer/claude-switch-build/k1 zsh dist/build_app.sh). 커밋 메시지 끝에는 이 세션의 Co-Authored-By · Claude-Session 줄을 붙인다. 결과는 [result] 로 커밋 해시 · 두 파일의 grep 결과 · check 종료 코드를 남긴다.

### c2 [assign] from=main to=k1 at=2026-12-17T06:21:16Z

claude --bg 로 시작했다. session=11e1f67b-5397-414b-ac8a-b9cab0eba5b3 model=sonnet(model:standard) effort=low

### c3 [progress] from=k1 to=main at=2026-12-17T06:21:35Z

두 README 에 Release 링크 추가함. 다음: 빌드 후 gen_doc_outputs.sh check

### c4 [result] from=k1 to=main at=2026-12-17T06:22:03Z

커밋 ed373de (브랜치 worktree-k1). grep releases: README.md:56 · README.ko.md:51 각 1줄, 생성 구역 밖, ad-hoc 서명·격리 플래그 설명 그대로. gen_doc_outputs.sh check 종료 코드 0 (생성 구역을 일부러 깨면 1 로 실패함을 확인한 뒤 되돌림).
