# Claude API Switch

[English](README.md) | [한국어](README.ko.md)

Claude Code 세션을 고른 API 대상으로 시작하는 macOS 메뉴바 앱이자 CLI 다. 공식 Anthropic API(구독 OAuth),
콘솔 API 크레딧(`apiKeyHelper` + macOS 키체인), 하이브리드 모드(메인 대화는 구독 OAuth 유지 + 무거운 작업은 내장 콘솔 MCP 에이전트 위임),
LM Studio, Strata 엔진, oMLX, 그리고 사용자가 선언한 Anthropic 호환 엔드포인트의 일곱 가지 대상을 지원한다.
Claude Code 의 전역 파일(`~/.claude/settings.json`, `~/.claude.json`)은 쓰지 않는다. 백엔드마다 세션 프로필을 만들고
`--settings` 로 전달한다. 로컬 엔진의 컨텍스트 창은 엔진이 실제로 RAM에 상주시킬 수 있는 분량에 맞춘다.
oMLX 에는 Codex 프로필도 만들고, `local` 명령 묶음으로 다른 에이전트가 로컬 모델 세션을 시작할 수 있다.

전환 도구 이상인 부분은 여기 있다. 엔진 자기 로그에서 빈 RAM에 들어가는 KV 캐시 분량과
콜드 프롬프트 재읽기 속도를 측정해, 그 두 값에서 나오는 컨텍스트 창을 세션 프로필에 쓴다.
Claude Code는 두 측정을 하지 않는다. 알지 못하는 모델 id에는 컨텍스트 창을 어림하고
그 어림을 강제한다.

![두 번 연 메뉴. 클릭 전에는 `Current: Official Claude API`이고 체크 표시가 `Official Claude API`에 있다.
클릭 후에는 `Current: custom · http://127.0.0.1:19430`이고 체크 표시가 `Custom endpoint`로 옮기며,
결과 줄에 `Switched → 127.0.0.1 · echo-model` 와 경고
`engine residency not measured: no conversation-cache lines in the engine log` 가 뜬다(이전 판 문구: 카드 k52 가 문구를 바꿨다)](docs/assets/demo.gif)

위 화면들은 엔드포인트를 `~/.claude/settings.json` 의 `env` 블록에 쓰던 이전 판으로 찍었다. 지금은 같은 클릭이
선택을 저장하고 세션 프로필을 쓰며, 머리줄은 `선택: …` 이고, `claude-switch run` 이 그 백엔드로 세션을 시작한다.
엔진 로그에 측정 근거가 없어 컨텍스트 창을 쓰지 않았으면 메뉴가 그 경고를 표시하는 것은 같다.
`docs/assets/menu.png` · `docs/assets/switched.png` 는 영어 문자열로 찍은 화면이다.
같은 메뉴는 한국어 문자열로도 렌더링된다.

## 무엇을 고치나

| 증상 | 원인 | 이 앱의 동작 |
| --- | --- | --- |
| 전환했는데 그대로다 | Claude Code는 설정 파일들의 `env` 를 키마다 병합하므로, `~/.claude/settings.json` 에 남은 `ANTHROPIC_API_KEY` 나 토큰이 새 주소와 함께 쓰인다 | 세션 프로필이 `MANAGED_KEYS` 열한 개를 모두 쓴다. 그 백엔드가 쓰지 않는 키는 `""` 이고, 이 값이 전역 값을 가린다 |
| 로컬 세션이 `prompt too long` 으로 죽는다 | Claude Code는 모르는 모델 id의 컨텍스트 창을 어림하고 그 값을 강제한다 | `CLAUDE_CODE_MAX_CONTEXT_TOKENS` 를 엔드포인트가 보고한 `meta.n_ctx` 로 지정한다 |
| 얼마 후 부쩍 느려진다 | 세션이 엔진이 상주시킬 수 있는 KV 캐시를 넘어, 대화가 추방되고 다음 요청마다 프롬프트 전체를 콜드로 재읽는다 | auto-compact 창을 실측 `bytes/token` 과 실측 prefill 속도에서 계산한다 |
| hooks · permissions · model 설정을 잃었다 | 설정 편집기가 파일 전체를 다시 썼다 | 전역 파일 두 개를 모두 쓰지 않는다. `tests/probe_global_files_untouched.sh` 가 명령 실행 전후의 sha256 · 권한 · inode · mtime 을 비교한다 |
| 실행 중인 세션의 백엔드가 바뀌었다 | Claude Code는 세션이 실행되는 동안에도 `~/.claude/settings.json` 을 다시 읽는다 | `--settings` 로 시작한 세션은 시작할 때의 주소와 키를 유지한다 |
| 이 세션이 로컬 모델인지 화면에 없다 | 표시하는 곳이 없다 | 메뉴바 아이콘, 그리고 세션 안에 Claude Code의 실측 used/window 줄 |

## 바로 쓰기

macOS 13+, Swift 5.9+, Claude Code 설치 필요.

```sh
zsh dist/build_app.sh          # 릴리스 빌드 + .app 번들 + ad-hoc 서명
zsh install.sh                 # /Applications 에 배치하고 실행
```

같은 바이너리가 CLI이기도 하다: `claude-switch status`. `.app` 번들 안에서는
`ClaudeAPISwitch.app/Contents/MacOS/claude-switch` 에 있다.

[Release](https://github.com/hwanyong/claude-api-switch/releases)에는 미리 지은 `ClaudeAPISwitch.app.zip` 이 붙는다. 이 번들은 **ad-hoc 서명**이고
Developer ID 서명과 공증이 없으므로, 다운로드본은 `install.sh` 를 돌려 격리 플래트를
지우기까지 Gatekeeper가 막는다. 소스에서 직접 빌드하면 이 단계가 없다.

## 전환하면 무엇이 바뀌나

<!-- generated:ko.switch-custom -->
```
$ claude-switch switch custom
선택 완료 → 127.0.0.1 · echo-model
이 백엔드로 세션 시작: claude-switch run
옵션 없이 실행한 `claude` 는 계속 사용자의 전역 설정을 쓰고, 실행 중인 세션의 백엔드는 바뀌지 않습니다. `claude` 가 선택한 백엔드를 쓰게 하려면 ~/.zshrc 에 추가하세요: alias claude='claude-switch run --'
```
<!-- /generated -->

```sh
claude-switch run                        # 선택한 백엔드로 claude 시작
claude-switch run omlx -- -p "say OK"    # 이번 한 번만 다른 백엔드로 시작
```

메뉴나 CLI 로 전환하면 앱은 백엔드가 응답하는지 확인하고, 그 백엔드의 세션 프로필을 쓰고, 고른 종류를 앱의
`config.json` 에 `selected` 로 저장한다. `~/.claude/settings.json` 과 `~/.claude.json` 은 쓰지 않는다.
`switch` 출력의 마지막 줄은 처음 선택할 때만 나온다. 앱은 `~/.zshrc` 를 고치지 않는다.

`claude-switch run` 은 포트나 모델이 바뀌었을 수 있으므로 프로필을 다시 쓴 뒤, 자기 프로세스를
`claude --settings <프로필>`(하이브리드는 `claude --mcp-config <파일> --settings <프로필>`)로 바꾼다. 그래서
stdin · stdout · 종료 코드는 Claude Code 의 것이다. `official` 을 골랐거나 아직 고른 것이 없으면 옵션을 더하지 않고
`claude` 를 실행한다. 백엔드가 응답하지 않으면 이유를 출력하고 아무것도 시작하지 않는다. 공식 API 로 대신 시작하지
않는다. Claude Code 는 명령줄의 `--settings` 가운데 마지막 것만 쓰므로, `official` 이 아닌 종류에서는 `run` 이
사용자가 준 `--settings` 를 거부한다(종료 코드 64).

| 프로필의 키 | 로컬 엔드포인트 |
| --- | --- |
| `ANTHROPIC_BASE_URL` | 엔드포인트 주소, 끝의 `/v1` 없음 |
| `ANTHROPIC_AUTH_TOKEN` | oMLX, 그리고 키가 있는 Strata · 커스텀 엔드포인트 · LM Studio: `""`. 키가 없는 Strata · 커스텀 · LM Studio: 키가 아닌 자리표시 문자열(kind 이름) |
| `ANTHROPIC_MODEL`, `ANTHROPIC_SMALL_FAST_MODEL`, `ANTHROPIC_DEFAULT_SONNET_MODEL`, `ANTHROPIC_DEFAULT_OPUS_MODEL`, `ANTHROPIC_DEFAULT_HAIKU_MODEL` | 고른 모델 id. oMLX: 그 `settings.json` 의 티어 모델 |
| `CLAUDE_CODE_ATTRIBUTION_HEADER` | `0` (LM Studio 공식 권장값) |
| `ANTHROPIC_API_KEY` | `""`. 전역에 있는 값을 쓰지 않게 한다 |
| `CLAUDE_CODE_MAX_CONTEXT_TOKENS` | 모델의 실제 `n_ctx` |
| `CLAUDE_CODE_AUTO_COMPACT_WINDOW` | `--hard` 일 때 계산한 창, 아니면 `""` |
| `apiKeyHelper`(최상위) | oMLX, 키가 있는 Strata · 커스텀 · LM Studio: `"<app>" backend-key <kind> --for '<base URL>'` |

`status` 는 두 값을 모두 출력한다. `selected:` 는 `claude-switch run` 이 시작할 백엔드이고, `current:` 는 옵션 없이
실행한 `claude` 가 쓰는 백엔드로 사용자의 전역 파일에서 읽는다. `status --json` 에는 같은 두 값이 `selected` 와
`current` 로, 아래 「이전 판이 전역 파일에 남긴 항목」 의 이름이 `leftovers` 로 들어 있다.

### `claude` 를 실행하는 프로그램

선택은 프로필을 전달받은 세션에만 적용된다. 프로그램마다 정할 것은 다음과 같다:

| 프로그램 | 백엔드를 정하는 방법 | 되지 않는 것 |
| --- | --- | --- |
| 터미널 | `claude-switch run`, 위의 alias, 또는 `claude-switch profile <kind>` 가 출력하는 명령 | - |
| `cc-ask` | 언제나 콘솔 프로필을 쓴다. 정할 것이 없다 | 선택을 따르지 않는다 |
| `claude-switch local run <kind>` | 정할 것이 없다 | 선택을 따르지 않는다 |
| `claude --bg`, agent view | `claude-switch run -- --bg "<프롬프트>"` | - |
| `uk run`(uhd-kanban 플러그인) | `.uhd-kanban/config.json` 의 `run.settings` 에 프로필 경로를 적는다 | 하이브리드. `--mcp-config` 를 전달할 방법이 없다 |
| VS Code 확장 | `claudeCode.claudeProcessWrapper` 에 아래 스크립트를 지정하거나, `claudeCode.useTerminal` 을 켜고 alias 를 쓴다 | 래퍼를 지정했을 때의 제한은 [VS Code 설정 문서](https://code.claude.com/docs/en/vs-code-settings)에 있다 |
| JetBrains 플러그인 | 「Claude command」 에 `/Applications/ClaudeAPISwitch.app/Contents/MacOS/claude-switch run --` 을 적는다 | - |
| Claude desktop 앱의 Code 탭 | 공식 문서에서 찾지 못했다 | 로컬 백엔드. Desktop 이 `ANTHROPIC_BASE_URL` 을 직접 정한다. 하이브리드. 이전 판이 전역에 등록하던 `console-credit` 서버를 더는 등록하지 않는다(아래 참조) |

VS Code 는 확장에 들어 있는 `claude` 의 경로를 첫 인자로 전달하므로 래퍼가 그것을 뺀다:

```sh
#!/bin/sh
shift
exec /Applications/ClaudeAPISwitch.app/Contents/MacOS/claude-switch run -- "$@"
```

이 스크립트는 2026-12-16 에 셸에서 같은 인자 형식으로 실행해 확인했다. VS Code 확장과 JetBrains 플러그인 자체는
실행하지 않았다. 시험한 Mac 에 두 IDE 가 설치되어 있지 않다.

Claude desktop 세션에서 `console_analyze` 를 계속 쓰려면 서버를 직접 등록한다. 이것은 `~/.claude.json` 에 든
사용자의 항목이고, `status` 는 아래 절의 항목들과 함께 이것도 표시한다:

```sh
claude mcp add-json console-credit -s user \
  '{"type":"stdio","command":"/Applications/ClaudeAPISwitch.app/Contents/MacOS/claude-switch","args":["mcp-server"]}'
```

### 이전 판이 전역 파일에 남긴 항목

이전 판은 백엔드를 `~/.claude/settings.json` 에, 하이브리드의 MCP 서버를 `~/.claude.json` 에 썼다. 세션 프로필은 거기
남은 값을 가린다. 옵션 없이 실행한 `claude` 는 계속 그 값을 쓰고, `official` 을 고른 `claude-switch run` 도 옵션 없는
`claude` 이므로 같다. 이때 `switch official` 이 경고를 출력한다. `status` 와 메뉴는 남은 항목의 이름만 표시하고 값은
표시하지 않으며, 항목을 고치지 않는다:

<!-- generated:ko.leftovers -->
```
이전 판 claude-switch 가 전역 파일에 남긴 항목. 옵션 없이 실행한 `claude` 는 계속 이 값을 씁니다
  - settings.json env.ANTHROPIC_BASE_URL
  - settings.json env.ANTHROPIC_MODEL
  - settings.json apiKeyHelper
  - .claude.json mcpServers.console-credit
  지우는 방법(claude-switch 는 이 파일들을 쓰지 않습니다):
    claude mcp remove console-credit -s user
    위의 settings.json 항목을 지울 파일: /Users/you/.claude/settings.json
    env 항목은 사용자가 직접 적은 값일 수 있습니다. 그런 값은 남기세요
    또는 이전 판이 아직 설치되어 있으면 이전 판에서: claude-switch switch official
```
<!-- /generated -->

새 판으로 바꾸기 전이라면 이전 판에서 `claude-switch switch official` 을 실행한다. 이전 판이 이 항목들을 모두 지우고
사용자의 원래 `apiKeyHelper` 를 되돌린다.

이전 판은 두 파일의 전체 사본도 `~/Library/Application Support/ClaudeAPISwitch/backups/` 에 남겼다. 사본에는 토큰이
들어 있을 수 있다. 지금 판은 새 사본을 만들지 않고, 있던 사본을 지우지도 않는다. 이전 설정의 유일한 기록일 수 있기
때문이다. 더 필요하지 않으면 다음 명령으로 지운다:

```sh
rm -r "$HOME/Library/Application Support/ClaudeAPISwitch/backups"
```

## 하이브리드 모드: `console_analyze` 가 보내는 것

`console_analyze` 는 파일을 읽지 않는다. `files` 인자가 없다. 도구가 선언하지 않은 인자(`files`,
또는 철자가 틀린 `prompt`)를 준 `tools/call` 은 JSON-RPC 오류 `-32602` 로 거절되며 아무것도 보내지
않는다. 서버는 받은 `prompt` 텍스트만 Console API 로 보내므로,
보낼 수 있는 내용은 Claude 가 Read 도구로 읽을 수 있는 것과 같고 그 범위는 Claude Code 의 권한
규칙이 정한다. 밖으로 나가면 안 되는 파일은 `settings.json` 의 `permissions.deny` 에
`Read(<패턴>)` 으로 적는다.

대가는 파일 내용이 전송 전에 메인 세션의 문맥을 거친다는 것이다.

규칙과 한계는 [SECURITY.md](SECURITY.md#console_analyze-input) 에 있다.

## 컨텍스트 정책

모델을 실은 Mac Studio에서 `claude-switch policy strata` 를 돌린 출력이다. 엔진 로그가 있어야 나오는 출력이라 `tests/gen_doc_outputs.sh` 가 생성하지 않고 그 실행에서 옮겨 적었다(TESTING.md 「Documentation outputs」):

```
strata: window 56k / model 524k · resident 206k/4 slots · 17kB/tok · 194 tok/s cold · ×2  [cold re-read 300s @ 194 tok/s, resident 206k / 2, model window]
  publish: settings autoCompactWindow=56000 + env CLAUDE_CODE_MAX_CONTEXT_TOKENS=524288
  ⚠ engine evictions=75 since start, parked=1/4
  ⚠ model window exceeds resident budget: 524k > 206k
```

위의 수는 전부 설정값이 아니라 엔진에서 읽었다.

| 양 | 출처 | 이 회의의 값 |
| --- | --- | --- |
| 빈 RAM이 주는 KV 캐시 한도와 파킹 대화 수 | `conversation cache sized from the free RAM: N MiB for up to M parked` | 3584 MiB, 슬롯 4개 |
| 토큰당 KV 바이트 | `snapshot_bytes` 증가량 / 파킹 토큰 증가량, 중앙값 | 17 kB/token |
| 콜드 prefill 속도 | `+ N read in M ms (X tok/s)`, 중앙값 | 194 tok/s |
| 상주 예산 | `cap × 1 MiB ÷ bytesPerToken` | 206k 토큰 |
| 모델 창 | `GET /v1/models` 의 `meta.n_ctx` | 524288 |

쓰는 창은 아래 세 갈래 중 가장 작은 값이고, 4000 눈금으로 내림, 하한 32000, 모델 창을 넘지 않는다.

| 경계 | 기본값 | 이 회의 |
| --- | --- | --- |
| 콜드 재읽기 허용 시간: `coldPrefillSeconds × tok/s` | 300초 | 58.2k |
| 상주 KV 예산의 세션당 몫: `budget / sessions` | 세션 2개 | 103k |
| 모델 창에서 왕복 여유를 뺀 값: `n_ctx − 8000` | - | 516k |

그래서 이 기계에서는 56000 이 채택되고, 옆에 채택 근거가 적힌다(`cold re-read 300s @ 194 tok/s`).
56000 토큰을 194 tok/s 로 재읽는 시간이 약 4.8분이고, 그것이 추방 뒤 콜드 재읽기 한 번의 비용이다.

입력을 덮어써도 계산은 정직하게 남는다:

```sh
claude-switch policy strata --sessions 3 --wait 120 --window auto   # 창은 쓰지 않고 경고만
claude-switch policy custom --window 120k --hard                    # env 형태 고정(/autocompact 보다 우선)
claude-switch policy --json                                         # 기계 판독 출력(JSON 문서 하나)
```

`policy --json` 은 `{"schema_version": 1, "command": "policy", "backends": [...]}` 객체 하나를
출력한다. `backends` 는 백엔드마다 항목 하나를 가지며, `policy <kind> --json` 은 같은 객체에 그
항목 하나만 담는다. 키는 정렬된다. 알 수 없는 수는 `0`, 알 수 없는 `model` 은 `""` 이다.
`resident` 는 엔진 상주량을 측정했을 때만 있다.

저장된 정책을 바꾸는 플래그(`--window`, `--sessions`, `--wait`, `--hard`, `--soft`, `--statusline`,
`--no-statusline`)에는 `<kind>` 가 필요하다. 없으면 `policy` 는 종료 코드 64 로 끝나고 아무것도 저장하지
않는다. 없는 `<kind>`, 없는 플래그, 잘못된 값도 종료 코드 64 다. `--json` 이면 stdout 에
`{"schema_version": 1, "command": "policy", "ok": false, "error": {...}}` 문서 하나가 나오고(`error` 키는
`local` 과 같다), 아니면 stderr 에 한 줄이 나온다.

아래 형태는 창 길이를 알리지 않는 LM Studio 서버에 대한 `policy lmstudio --json` 이다. 생성하지 않는다: `tests/gen_doc_outputs.sh` 를 돌리는 기계의 LM Studio 는 자기 모델과 창으로 답한다(TESTING.md 「Documentation outputs」).

```json
{
  "backends" : [
    {
      "cold_prefill_seconds" : 300,
      "compact_window" : 0,
      "hard" : false,
      "kind" : "lmstudio",
      "model" : "",
      "model_window" : 0,
      "reason" : "auto",
      "sessions" : 2,
      "warnings" : [
        {
          "level" : "caution",
          "text" : "모델 컨텍스트 창 미확인: 백엔드가 컨텍스트 길이(n_ctx · loaded_context_length · max_context_length)를 알리지 않아 실제 창을 지정할 수 없음"
        },
        {
          "level" : "info",
          "text" : "이 백엔드의 엔진 상주량은 측정하지 않음: claude-switch 가 여기서는 엔진 상주량을 읽지 않으므로 모델 창만 컨텍스트를 제한함"
        }
      ]
    }
  ],
  "command" : "policy",
  "schema_version" : 1
}
```

지어내지 않고 거부하는 경우:

| 상황 | 동작 |
| --- | --- |
| `GET /v1/models` 가 `n_ctx` 를 보고하지 않음 | `model window unknown` 경고, 창을 지정하지 않음 |
| 엔진 상주량을 읽지 못함(Strata: 엔진 로그에 conversation cache 줄이 없음, oMLX: `/health` 메모리 상한이나 `KV override` 줄이 없음, LM Studio · custom: 읽지 않음) | `engine residency not measured` 경고(LM Studio · custom 은 `engine residency is not measured for this backend`), 모델 창 경계만 적용 |
| 사용자 `settings.json` 에 `autoCompactEnabled: false` | 창을 쓰지 않음: 세션을 막는 장치가 없는데 창 값을 쓰면 거짓이 된다 |
| 사용자의 `autoCompactWindow` 가 이미 더 좁음 | 그대로 두고 근거 줄에 그 사실을 적음 |
| 엔드포인트가 다른 기계에 있음 | 상주 예산 없음: 원격 엔진의 RAM 한도를 여기서 읽을 방법이 없다 |

residency 줄은 Strata 엔진 로그에서 산다. LM Studio와 루프백 커스텀 엔드포인트는
모델 창 경계와 콜드 재읽기 경계만 받고 상주 예산 경고를 받지 않는다. 그 두 엔진은
근거가 되는 측정을 내놓지 않는다.

oMLX 는 자기 수치를 보고한다: `GET /api/status` 의 `avg_prefill_tps`(서버 시작 뒤 모든 요청의
평균)와 `GET /health` 의 `final_ceiling - current_model_memory` 다. 이 차는 KV 예산의
상한이다. oMLX 는 `final_ceiling` 의 약 90% 에서 prefill 을 조이고, buffer pool 과 prefill
버퍼가 같은 메모리를 쓴다. 창은 프로필을 쓰는 시점의 수치를 따른다.

## 세션 안의 경고

세션 프로파일이 Claude Code의 `statusLine` 명령으로 `claude-switch statusline` 을 넣는다.
Claude Code가 세션 JSON을 stdin으로 보내고, 앱은 그 실측 값으로 한 줄을 출력한다.
종료 코드는 항상 0 이어서 status line이 세션을 멈추지 않는다. 이미 있던 사용자의
`statusLine` 명령은 대체하지 않고 앞에 이어 붙인다.

<!-- generated:ko.statusline -->
```
echo-model 53k/200k (26%)
```
<!-- /generated -->

상주 예산을 넘으면 `⛔ resident 141% of budget: /compact now`, 80퍼센트에서
`⚠ resident 84% of 103k` 가 된다.

`claude-switch watch` 는 보이는 세션 전부의 같은 수치를 낸다. 출처는 두 갈래다:
status line이 남기는 기록, 그리고 프로파일로 시작하지 않은 세션을 찾기 위한
`~/.claude/projects/*/*.jsonl` 뒷부분 스캔.
아래 출력은 Strata 엔진을 실은 Mac Studio 에서 돌린 것이다. 그 엔진의 로그가 있어야 나오므로 생성하지 않는다(TESTING.md 「Documentation outputs」).

```
engine: cap 3584 MiB, slots 4, 17 kB/token, cold 193 tok/s
resident budget: 206k tokens (parked 1 conversations, evictions 75)
  switch_claude_code_api  145k/524k budget 103k (141%) ⛔ /compact now  iq3_s
```

## 세션 프로필

<!-- generated:ko.profile-custom -->
```
$ claude-switch profile custom
/Users/you/Library/Application Support/ClaudeAPISwitch/profiles/claude/custom.json
claude --settings "/Users/you/Library/Application Support/ClaudeAPISwitch/profiles/claude/custom.json"
  window 192k / model 200k · ×2  (model window)
  ⚠ 이 백엔드의 엔진 상주량은 측정하지 않음: claude-switch 가 여기서는 엔진 상주량을 읽지 않으므로 모델 창만 컨텍스트를 제한함
```
<!-- /generated -->

파일은 완전한 Claude Code settings 파일이다(`env`, `apiKeyHelper`, `autoCompactWindow`,
`statusLine`, 그리고 어떤 값을 썼는지 남기는 `_ccswitch` 블록). Claude Code 는 이 파일을 전역
settings 위에 키 단위로 겹치므로, 프로필은 자기가 정하지 않는 관리 키를 모두 `""` 로 쓴다.
그래서 전역의 토큰 · 모델 · 창 값이 이 세션에 적용되지 않는다. 파일에 엔드포인트 키는 없다.
oMLX, 그리고 키가 있는 Strata · 커스텀 엔드포인트 · LM Studio 는 `apiKeyHelper` 가
`claude-switch backend-key <kind> --for <base URL>` 이고, Claude Code 가 요청할 때 그 명령이 키를
읽는다. 그 백엔드의 주소가 프로필의 base URL 그대로일 때만 키를 낸다. 백엔드의 주소를 바꿨으면
(`custom set --base`, oMLX 의 port, 다른 Strata instance) `claude-switch profile <kind>` 로 프로필을
다시 쓴다. 옛 claude-switch 가 쓴 프로필(helper 에 `--for` 가 없다)도 같다. 파일 모드는 0600 이고, 위치는
`~/Library/Application Support/ClaudeAPISwitch/profiles/claude/` 다(`CLAUDE_SWITCH_APPSUPPORT_DIR` 로
바꿀 수 있다). `~/.claude/profiles/` 는 사용자의 폴더이고 claude-switch 는 그 안을 읽지도 쓰지도 않는다:

<!-- generated:ko.profile-custom-mode -->
```
-rw-------  /Users/you/Library/Application Support/ClaudeAPISwitch/profiles/claude/custom.json
```
<!-- /generated -->

종류마다 파일이 따로라서 다른 백엔드를 골라도 이미 쓴 프로필은 바뀌지 않는다. 터미널 두 개에서
서로 다른 백엔드를 동시에 쓸 수 있다.

## oMLX

oMLX 설정의 주인은 oMLX 다. claude-switch 는 명령마다 `~/.omlx/settings.json` 을 읽고 쓰지
않는다: host, port, `auth.api_key`, 티어 모델 `claude_code.opus_model` · `sonnet_model` ·
`haiku_model`. oMLX 서버를 시작하지 않는다.

```sh
claude-switch models omlx                  # oMLX 가 서비스하는 모델 id 와 n_ctx
claude-switch check omlx                   # POST /v1/messages 왕복 한 번
claude-switch switch omlx                  # `claude-switch run` 이 쓸 백엔드로 선택
claude-switch switch official              # 되돌리기
claude-switch run omlx                     # 선택을 바꾸지 않고 claude 시작
claude-switch profile omlx                 # 프로필 쓰기: opus 티어 모델
claude-switch profile omlx --tier sonnet   # 프로필 쓰기: sonnet 티어 모델
claude-switch policy omlx                  # 계산한 컨텍스트 창
```

`--opus` · `--sonnet` · `--haiku` · `--model` 로 바꾼 티어는 프로필을 다시 쓸 때까지만
남는다. `run` 과 `switch` 는 그때마다 oMLX 의 티어를 읽는다. 그래서 `switch omlx --model` 은 거부하고,
세션 하나에만 지정할 때는 `claude-switch run omlx -- --model <id>` 를 쓴다. 프로필에는 엔드포인트 · 모델 · 창
키와 함께 `API_TIMEOUT_MS`, `CLAUDE_CODE_AUTO_MODE_SERVER`, `LSP` 를 막는 `permissions.deny`,
`useAutoModeDuringPlan` 이 들어간다.

### Codex

`claude-switch profile omlx --tool codex` 는 `$CODEX_HOME/ccswitch-omlx.config.toml`
(기본 `~/.codex`, 모드 0600)을 쓴다. 사용자의 `config.toml` 은 바꾸지 않는다. 파일에 키가
없다. Codex 가 `claude-switch backend-key omlx --for <base_url>` 을 실행해 키를 얻는다.

```sh
claude-switch profile omlx --tool codex --model Qwen4-35B-A3B-oQ8e-mtp   # `models omlx` 가 낸 id
codex -p ccswitch-omlx                     # 대화형 세션
codex exec -p ccswitch-omlx "Reply with the single word OK."
```

`--model` 이 없으면 oMLX 의 `integrations.codex_model`, 그것도 없으면 `GET /health` 의
`default_model` 이다. Codex 세션은 oMLX 에만 제공한다. 2026-12-14 Codex 0.177.4 로 측정한
결과: `Qwen4-35B-A3B-oQ4e-mtp` 에서는 shell 명령을 실행해야 하는 `codex exec` 턴이 3회 중
3회 끝나지 않았고, 한 낱말 답변도 1회 중 1회가 `max_output_tokens` 로 끝났다.
`Qwen4-35B-A3B-oQ8e-mtp` 에서는 shell 명령 턴이 72초, 한 낱말 답변이 11초에 끝났다. 프로필이
기본으로 고를 모델은 아직 정하지 않았으므로 `--model` 을 준다.

## 에이전트용: `local` 명령

아래 블록을 에이전트의 지시 파일(`CLAUDE.md`, `AGENTS.md`)에 복사해 넣는다:

```markdown
## claude-switch 로 로컬 모델 쓰기

1. `claude-switch local status --serving --json`: 지금 응답하는 로컬 백엔드와 모델, 컨텍스트 창,
   부하를 낸다.
2. `claude-switch local check omlx --json`: 요청 하나를 보내고 성공하면 종료 코드 0 이다.
3. `claude-switch local command omlx --tool claude`: 세션 프로필을 쓰고 그 모델로 Claude Code 를
   시작하는 명령 줄을 출력한다. 아무것도 시작하지 않는다.
4. `claude-switch local run omlx --tool claude -p "Summarise README.md" -- --output-format json`:
   프로필을 쓰고 Claude Code 를 실행한다. 종료 코드는 도구의 것이다.

이 명령들의 종료 코드: 0 성공, 64 잘못된 하위 명령 · kind · 옵션 · 값, 66 백엔드가 설치 또는
선언되어 있지 않음, 69 백엔드가 응답하지 않음, 72 도구가 설치되어 있지 않거나 그 백엔드에
제공하지 않음, 73 프로필 파일을 쓰지 못함, 76 `local check` 가 받은 응답이 통과하지 못함,
77 백엔드가 키를 요구하는데 읽지 못함.
```

`--json`(또는 `--format json`)을 주면 성공과 실패 모두 stdout 에 JSON 문서 하나만 나오고 그
`schema_version` 은 1 이다. 어느 출력에도 키가 없다. `<kind>` 는 `omlx` · `lmstudio` ·
`strata` · `custom` 이다. `--tool codex` 는 `omlx` 에서만 된다.

| 명령 | 쓰는 파일 | 보내는 요청 |
| --- | --- | --- |
| `local status [--kind K] [--serving] [--json]` | 없음 | 로컬 백엔드마다 감지 요청 |
| `local command <kind> [--tool claude\|codex] [--mode interactive\|oneshot] [--format shell\|json]` | 세션 프로필 | 감지 요청 |
| `local run <kind> [--tool claude\|codex] [-p PROMPT\|--stdin] [--cwd DIR] [-- 도구 인자]` | 세션 프로필 | 도구가 보내는 것 |
| `local check <kind> [--tool api\|claude\|codex] [--model id] [--timeout S] [--json]` | `--tool` 이 `claude` · `codex` 일 때 세션 프로필 | 요청 하나 |

## 엔드포인트 선언

`POST /v1/messages` 를 Anthropic 응답 꼴로 받는 것이면 무엇이든 된다: llama.cpp 서버,
다른 기계의 LM Link, LiteLLM, 사내 게이트웨이, 시험 픽스처.

<!-- generated:ko.custom -->
```
$ claude-switch custom set --base http://127.0.0.1:19423 --token demokey1234567890 --model echo-model
declared: 127.0.0.1 http://127.0.0.1:19423
serving: 4 models
  mock-model n_ctx=200000
  Qwen4-35B-A3B-oQ4e-mtp n_ctx=200000
  Qwen4-35B-A3B-oQ8e-mtp n_ctx=200000
  MarkItDown n_ctx=200000
$ claude-switch custom show
base: http://127.0.0.1:19423
token: keychain demo…7890
model: echo-model
```
<!-- /generated -->

끝의 `/v1` 은 지운다. Claude Code가 `/v1/messages` 를 스스로 붙이기 때문이다. 키는 이 앱의
config에 저장되고 화면에는 마스킹된 꼴로만 나온다. 메뉴에도 같은 항목이 있다:
**Set custom endpoint…**(커스텀 엔드포인트 설정). 직접 선언한 엔드포인트도 감지는 실시간으로
한다: `GET /v1/models` 가 응답 여부를 정하고, 그 응답의 `meta.n_ctx` 가 모델 창을 정한다.
이 앱이 시작할 방법을 모르는 서버는 시작하려 하지 않는다.

![이전 판에서 클릭한 뒤의 메뉴. 머리줄은 `Current: custom · http://127.0.0.1:19430`, `Applies to NEW claude sessions`,
결과 줄은 `✓ Switched → 127.0.0.1 · echo-model ⚠ engine residency not measured: no conversation-cache
lines in the engine log`(이전 판 문구). 체크 표시는 `Custom endpoint`에 있고 `Official Claude API`,
`LM Studio (Bionic) (stopped)`, `Strata` 는 체크되지 않았다](docs/assets/switched.png)

이 ⚠ 줄은 측정이 없을 때 창을 쓰지 않는 규칙의 결과다. 측정된 `bytes/token` 과 측정된
프롬프트 재읽기 속도가 없으므로 이 엔드포인트에는 `CLAUDE_CODE_AUTO_COMPACT_WINDOW` 를 쓰지 않는다.

## 메뉴

![전환 전의 메뉴 전체. 머리줄: `Claude API Switch`, `Current: Official Claude API`,
`Applies to NEW claude sessions`, `⛔ Live token load 168%`. 엔드포인트 항목:
`✓ Official Claude API`, `LM Studio (Bionic) (stopped)`, `Strata`, `Custom endpoint`,
`Set custom endpoint…`, `Remove custom endpoint`. 서브메뉴: `Model`, `Context / compaction`,
`Server`. 부가기능 항목: `Check status now ⌘R`, `Copy new-session command`, `Restore backup`,
`Open settings.json`, `Open log`, `✓ Start at login`, `Quit ⌘Q`](docs/assets/menu.png)

위 화면은 이전 판에서 찍었다. 항목이 묶음 없이 한 줄씩 나열되고, 머리줄이 `Current` 이며, `Restore backup` 이
있다. 지금 메뉴는 다음과 같다:

| 항목 | 동작 |
| --- | --- |
| 머리줄 | 선택한 백엔드 · 모델 · 주소, 마지막 작업 결과, 토큰 부하 80퍼센트 경고 |
| ⚠ Left in the global files … | 이전 판이 남긴 항목이 있을 때만 표시한다. 항목의 이름과 지우는 방법 |
| Official Claude API | 선택 |
| Console API Credit | 전체 세션 · 하이브리드 선택, 그 모델 선택, Copy new-session command, `cc-ask` 항목, API 키 설정 · 삭제 |
| Local Engines | LM Studio · Strata · oMLX 를 `(serving)` 또는 `(stopped)` 와 함께 표시. oMLX 아래에 티어 모델 세 개, 감지가 남긴 note, 복사 항목 두 개(Claude Code, Codex). 그 아래에 Model, Server, LM Studio 토큰 설정…(키체인에 토큰이 있으면 `(저장됨)` 표시. 입력 칸은 비어 있고 빈 값은 저장하지 않는다), LM Studio 토큰 지우기(토큰이 저장되어 있을 때만 켜진다), Context / compaction, Copy new-session command(LM Studio, Strata) |
| Custom endpoint | 백엔드 선택, 모델 선택, Copy new-session command, 엔드포인트 설정 · 삭제 |
| Check status now | 감지를 다시 실행 |
| Tools & History | 실시간 토큰 부하, Open settings.json(텍스트 편집기로 열기), Open log, CLI 단축 명령 설치 |
| Start at login(`SMAppService`), Quit | |

oMLX 의 복사 항목은 세션 프로필을 쓰고 `local command` 가 출력하는 것과 같은 줄을 클립보드에
넣는다. oMLX 가 응답하지 않으면 비활성이고, Codex 항목은 `codex` 가 `PATH` 에 없어도
비활성이다. 실패하면 클립보드를 바꾸지 않고 결과 줄에 표시한다.

메뉴바 자리는 `switch.2` SF Symbol이고 상태 점이 뒤따른다(oMLX 는 teal). 작업이 도는 동안에는
`hourglass` 로 바뀐다.

## CLI

`claude-switch help` 출력(UI 언어가 한국어일 때. 영어일 때는 영어로 나온다):

<!-- generated:ko.help -->
```
  status [--json]                  선택한 백엔드, 옵션 없는 `claude` 의 백엔드, 감지 결과
  list                             지원 백엔드
  switch <kind> [--model id|auto] [--no-autostart]
                                   `run` 이 시작할 백엔드 선택
                                   (official|console|hybrid|lmstudio|strata|omlx|custom)
  run [<kind>] [-- claude 인자]    선택한 백엔드 또는 <kind> 로 claude 시작
  ask [-s <세션ID>] "<질문>"       특정 세션 단발 콘솔 크레딧 질문 (별칭: cc-ask)
  sessions [--all] [--limit N] [--json]
                                   세션 ID 목록 조회 (-s 지정용)
  install-cli [--dir DIR]          ~/.local/bin 에 cc-ask · claude-switch 설치
  console set [--key K|--stdin] [--model id]
                                   콘솔 API 키를 macOS 키체인에 저장
  console show | console clear     콘솔 API 키 상태 출력 / 삭제
  keychain-key                     (claude apiKeyHelper: 키체인 키 출력)
  backend-key lmstudio|strata|omlx|custom --for <base URL>
                                   (claude apiKeyHelper: 그 백엔드의 키를 그 파일이나 키체인에서 출력.
                                    그 백엔드의 주소가 <base URL> 일 때만)
  mcp-server                       (하이브리드 모드용 stdio MCP 서버)
  custom set --base URL [--token K] [--model id] [--title NAME]
                                   Anthropic 호환 엔드포인트 하나 선언
  custom show | custom clear       선언된 엔드포인트 출력 / 삭제
  lmstudio token set [--token K|--stdin]
                                   LM Studio API 토큰을 macOS 키체인에 저장
  lmstudio token show | clear      저장 여부 출력 / 삭제
  models <kind>                    감지된 모델 목록 (컨텍스트 크기 포함)
  check <kind>                     POST /v1/messages 왕복 확인
  profile <kind> [--model id] [--statusline|--no-statusline]
                                   세션 프로파일 생성 + 명령 출력
  profile omlx [--tier opus|sonnet|haiku] [--opus id] [--sonnet id] [--haiku id]
                                   티어는 oMLX settings.json 에서 읽음, 플래그는 이 프로파일에만 적용
  profile omlx --tool codex [--model id]
                                   `codex -p ccswitch-omlx` 용 $CODEX_HOME/ccswitch-omlx.config.toml 생성
  local status [--kind K] [--serving] [--json]
                                   에이전트용 로컬 백엔드 보고 (JSON schema_version 1)
  local command <kind> [--tool claude|codex] [--mode interactive|oneshot] [--format shell|json]
                                   세션 프로필을 쓰고 시작 명령을 출력 (아무것도 시작하지 않음)
  local run <kind> [--tool claude|codex] [-p PROMPT|--stdin] [--cwd DIR] [-- 도구 인자]
                                   프로필을 쓰고 도구를 exec (종료 코드는 도구의 것)
  local check <kind> [--tool api|claude|codex] [--model id] [--timeout S] [--json]
                                   왕복 요청 한 번. 종료 코드 0, 64, 66, 69, 72, 73, 76, 77
  policy [kind] [flags] [--json]   auto-compact 창/상주 예산
                                   (--window 120k|auto, --sessions N, --wait S, --hard/--soft)
  watch [--minutes N] [--json]     세션별 컨텍스트 토큰 부하
  statusline                       (claude statusLine 훅: stdin JSON → 한 줄)

사용법 오류(없는 명령·플래그, 값이 빠진 값 플래그, 그 명령이 받지 않는 kind)는 종료 코드 64 로
끝나고 stderr 에 한 줄을 낸다. --json(local command 는 --format json)이면 대신 stdout 에 JSON
오류 문서 하나를 낸다. 값 플래그는 --flag=value 로도 받는다. 그 명령의 플래그 이름과 같은 값은
= 뒤에만 적는다.
```
<!-- /generated -->

`src/Sources/claude-switch/CLIArgs.swift` 의 명령 표(`CLICommand`)가 하위 명령마다 값을 받는 플래그,
값이 없는 플래그, `<kind>` 를 받는지를 적고, 해석기 하나가 그 표를 읽어 모든 하위 명령의 인자를 나눈다. 사용법
오류(없는 명령 · 하위 명령 · 플래그, 값이 빠진 값 플래그, 그 명령이 받지 않는 kind, 남는 인자)는
종료 코드 64 로 끝나고 stderr 에 한 줄을 낸다. `--json` 을 받는 명령(`local command` 는
`--format json`)은 대신 stdout 에 JSON 오류 문서 하나를 낸다(`ok: false`, `error.code: "usage"`).
값 플래그는 `--flag=value` 로도 받는다. 값 플래그는 `--` 나 그 명령의 플래그 이름을 값으로 받지 않는다
(`switch strata --model --no-autostart` 는 사용법 오류다). 그런 값은 `=` 뒤에 적는다. `ask` 에서 `-` 로 시작하는 질문 낱말은 `--` 뒤에 둔다. 이
목록의 kind 이름은 `BackendKind` 의 case 에서 만든다. `profile` · `models` · `check` 는 백엔드가 없음
(종료 코드 66)과 응답 없음(69)을 서로 다른 stderr 줄로 내고, `profile` 은 프로필을 쓸 수 없음(73)도
따로 낸다. 종료 코드는 `local` 명령들의 것과 같다.

멀티 세션 환경에서 특정 세션 ID(전체 UUID 또는 고유 앞자리)를 지정해 콘솔 크레딧(`-p` 단발 호출)으로 질문하려면 `install.sh` 또는 `claude-switch install-cli`가 `~/.local/bin`에 설치하는 `cc-ask` 단축 명령을 쓴다:

```bash
cc-ask -l                                   # 현재 프로젝트/워크트리의 세션 ID·브랜치·최근 프롬프트 조회
cc-ask -s 17c91624 "이어서 분석해줘"         # 특정 세션 ID(또는 고유 앞자리)에 이어서 질문
cc-ask -s 17c91624 -f "읽기 전용 질문"       # 원본 세션 기록을 수정하지 않고 맥락만 복제해 질문
! cc-ask -s 17c91624 "열린 창 내부 질문"     # 열린 Claude Code 대화창(!) 내부 호출 (자동 --fork-session)
```

`CLAUDE_CONFIG_DIR` 는 Claude Code가 따르는 것과 같은 규칙으로 따른다. 시험 절차가
실제 `~/.claude` 대신 픽스처를 상대로 도는 방법이 이것이다.

백엔드별 감지:

| 백엔드 | 찾는 방법 |
| --- | --- |
| official | 키체인 항목 `Claude Safe Storage` 유무로 로그인 상태를 표시(읽기 전용) |
| LM Studio | 포트는 `lms server status` → `~/.lmstudio/.internal/http-server-config.json` → 1234 순서. 이 기계에서는 저장된 포트(8234)와 실제 청취 포트(1234)가 어긋나 있어서 저장값은 참고만 한다. 기본 키 `lmstudio` |
| Strata | `~/.strata/data/native-instances/*.json` 에서 host, port, 키, 모델 id, 엔진 로그 경로를 읽는다. 키가 필수: 없으면 서버가 `authentication_error` 로 답한다 |
| oMLX | `~/.omlx/settings.json`(host, port, `auth.api_key`, 티어)을 읽고 `GET /health` 와 `GET /v1/models/status` 를 보낸다. 그 파일이나 `/Applications/oMLX.app` 이 있으면 설치된 것으로 본다 |
| custom | `custom set` 이나 메뉴로 선언한 값을 실시간으로 프로브 |

## 시크릿

| 규칙 | 코드 위치 |
| --- | --- |
| 키는 프로필에 복사하지 않는다. `apiKeyHelper`(Codex 는 `auth.command`)가 `claude-switch backend-key <kind> --for <base URL>` 을 실행하고, 그 명령이 요청 시점에 키를 읽어(oMLX · Strata 는 그 백엔드의 파일, 커스텀 · LM Studio 는 키체인), 그 백엔드의 주소가 `--for` URL 그대로일 때만 낸다 | `sessionCredential`, `backendKey` |
| 콘솔 키, 커스텀 엔드포인트 키, LM Studio 토큰은 로그인 키체인에 일반 암호 항목 하나씩으로 둔다: `ClaudeAPISwitch.console`, `ClaudeAPISwitch.custom`, `ClaudeAPISwitch.lmstudio`. 저장은 `console set`, `custom set --token`, `lmstudio token set` 으로 한다. `config.json` 에는 어느 것도 없고, `lmstudio token show` 는 토큰이 저장되어 있는지만 출력한다 | `Core.swift` 의 `KeychainItem` |
| 이전 판이 쓴 `config.json` 에는 `custom.token` · `lmstudioToken` 이 있을 수 있다. 다음 시작(앱이나 CLI) 때 그 값을 키체인에 쓰고 나서 `config.json` 에서 지운다. 키체인 쓰기가 실패하면 `config.json` 을 그대로 두고 오류를 stderr 나 메뉴에 알린다 | `Store.migrateTokens` |
| 이 앱의 로그와 config에는 평문으로 남기지 않는다: `logEvent` 는 키 이름에 `token` 이나 `key` 가 들어간 필드를 마스킹한다 | `Core.swift` |
| 메뉴와 CLI는 `first4…last4`, 8자 이하는 `****` 로 출력한다 | `maskSecret` |
| Claude Code 의 키체인 항목(`Claude Safe Storage`)은 로그인 상태를 알려고 한 번 읽기만 하고 쓰지 않는다 | `check official`, `gatherStatus` |

## 알려진 한계

- macOS 전용이다. 메뉴바는 AppKit `NSStatusItem` 이고, CLI 쪽은 GUI 없이도 되지만 macOS 보조 도구에 기대는 부분이 있다(`security`, `lms`, `SMAppService`).
- 선택은 `claude-switch run` 으로 시작한 세션에 적용된다. 실행 중인 세션의 백엔드는 바뀌지 않으므로 세션을 다시 시작한다.
- 옵션 없이 실행한 `claude`, IDE 확장, Claude desktop 앱은 「`claude` 를 실행하는 프로그램」 대로 설정하지 않으면 선택을 따르지 않는다.
- 상주 KV 예산은 Strata 엔진 로그 규식을 파싱해 얻는다. 다른 엔진에는 모델 창 경계와 콜드 재읽기 경계만 적용하고, 어림 대신 `engine residency not measured` 라고 적는다.
- 컨텍스트 창 진실은 엔드포인트가 `meta.n_ctx` 를 보고하는지에 달려 있다. 보고하지 않는 엔드포인트는 경고하고 창을 쓰지 않는다.
- Claude Code 는 세션 프로필을 전역 settings 위에 키 단위로 겹친다. 프로필은 정하지 않는 관리 키를 비우지만, 사용자가 추가한 다른 `env` 키는 적용된 채로 남는다.
- Codex 세션은 oMLX 에만 제공한다. 다른 백엔드에는 Codex 턴을 돌려 보지 않았다.
- `.app` 번들은 ad-hoc 서명이다. Gatekeeper가 막고, 공증은 없다.
- Strata 인스턴스 JSON 규식은 디스크의 파일에서 역공학한 것이다. 앱 갱신으로 규식이 바뀌면 감지가 실패한다.

## 시험

`TESTING.md` 에 무엇을 어디서 돌렸는지 적었다. Mac Studio에서 실제 로컬 서버를
상대로, 클린 macOS VM에서 가짜 `lms` 와 에코 픽스처를 상대로, 그리고 GUI는 메뉴 클릭으로 조작해
확인했다. `tests/probe_global_files_untouched.sh` 는 백엔드마다 `switch` · `profile` · `run` 을 픽스처 폴더에서
실행하고 전역 파일이 바뀌면 실패한다. `tests/echo_server.py` 는
`TESTING.md`의 절차가 쓰는 Anthropic 호환 픽스처로, 실제 모델 없이 전환만 미리 시험해 볼
가장 빠른 방법이다.
이 파일과 `README.md`, `docs/04_omlx_codex_local_cli.md` 에 적힌 명령 출력은 생성한 것이다.
`zsh tests/gen_doc_outputs.sh <실행 파일> check` 가 실행 파일을 다시 돌려, 문서가 다르면 `diff` 와 함께 종료 코드 1 로 끝난다(TESTING.md 절 Q).

## 문서

| 파일 | 내용 |
| --- | --- |
| `docs/01_findings.md` | 설계가 기대는 실측. Claude Code가 API 대상을 어디서 읽는지, 각 로컬 서버가 실제로 무엇에 응답하는지, 그것을 입증한 curl 세션 |
| `docs/02_design.md` | 구조, 내린 결정, 단계 계획 |
| `docs/04_omlx_codex_local_cli.md` | oMLX 백엔드, Codex 프로필, `local` 명령 묶음의 설계 |
| `docs/05_session_profile_switch.md` | 전환이 전역 파일을 쓰지 않는 이유, 설정 우선순위 실측, 이전 판이 남긴 항목 |
| `TESTING.md` | 실행한 시험 기록과 다시 실행하는 절차 |
| `SECURITY.md` | 바이너리가 건드리는 자원과 시크릿 처리 |
| `docs/assets/` | `menu.png`(클릭 전의 메뉴), `switched.png`(클릭 한 번 뒤의 메뉴), `demo.gif`(같은 클릭을 녹화한 것). 셋 모두 macOS 27에서 격리 인스턴스를 상대로 찍었다. 그 인스턴스의 `CLAUDE_CONFIG_DIR`는 픽스처 디렉터리였고, UI 문자열은 영어로 선택한 상태였다 |

## 라이선스

MIT. [LICENSE](LICENSE) 참조.
