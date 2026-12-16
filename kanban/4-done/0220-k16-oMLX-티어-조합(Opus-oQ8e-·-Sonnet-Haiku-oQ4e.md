---
id: 16
type: task
title: oMLX 티어 조합(Opus oQ8e · Sonnet Haiku oQ4e) 실행 시험
priority: high
tags: [model:deep, effort:medium]
depends_on: []
created_at: 2026-12-14T09:50:42Z
updated_at: 2026-12-15T03:25:41Z
completed_at: 2026-12-15T03:25:41Z
status_history: [2026-12-14T09:50:42Z to-do, 2026-12-14T09:50:50Z in-progress, 2026-12-14T12:26:26Z in-review, 2026-12-15T03:03:20Z in-progress, 2026-12-15T03:24:07Z in-review, 2026-12-15T03:25:41Z done]
session: 21834ef4-c03f-45f9-b8ec-1e622d490bfd
session_started_at: 2026-12-15T03:03:19Z
---

## 목표

사용자가 oMLX 에 설정한 티어 조합(Opus `Qwen4-35B-A3B-oQ8e-mtp`, Sonnet · Haiku `Qwen4-35B-A3B-oQ4e-mtp`)으로 Claude Code 가 실제로 쓸 만한지 이 Mac 에서 실행해 잰다. 이 카드는 파일을 고치지 않는다.

## 배경

- 사용자가 2026-12-14 에 oMLX 「Integrations > Claude Code」 를 위 티어로 설정했다(`~/.omlx/settings.json` 의 `claude_code.opus_model` · `sonnet_model` · `haiku_model`).
- 같은 날 `~/.omlx/model_settings.json` 의 값(메인 세션이 읽었다):
  - `Qwen4-35B-A3B-oQ8e-mtp`: `qwen4_ple_ssd_offload` true, `turboquant_kv_enabled` true, `moe_expert_offload_enabled` true(상주 비율 0.25).
  - `Qwen4-35B-A3B-oQ4e-mtp`: `qwen4_ple_ssd_offload` true, `turboquant_kv_enabled` true, `moe_expert_offload_enabled` true(상주 비율 0.25). expert offload 가 켜져 있으므로 oQ8e 처럼 요청마다 SSD 에서 expert 를 읽을 수 있다.
- 같은 날 `/health`: `final_ceiling` 33.38 GB, `current_model_memory` 23.28 GB(두 모델 적재). 상한은 고정값이 아니다(`/Applications/oMLX.app/Contents/Resources/omlx/process_memory_enforcer.py` 15~17줄). 잴 때마다 값을 적는다.
- 앞 카드 결과: k12 `kanban/4-done/0090-k12-oMLX-연동-사실-조사와-티어별-모델-추천.md` c4(연동 사실 · oQ8e 단독 실측), k14 `kanban/4-done/0100-k14-oQ8e-mtp-를-최대-사양으로-두고-티어별-모델-다시-추천.md` c4(측정 스크립트 · 페이지 캐시 영향). k14 의 측정 방식(SSE 첫 content_block_delta 까지 TTFT, nonce 로 prefix cache 적중 막기)을 그대로 쓴다.
- 웹 값(비교용): `oQ4e-mtp` 를 expert offload 없이 M5 Max 40코어 64 GB 에서 잰 값 PP 4,348 · TG 129.9 tok/s(https://omlx.ai/benchmarks/performance/rliys865).

## 할 일

1. **적재와 메모리.** `/v1/models/status` 와 `/health` 로 두 모델의 상주 크기, 함께 적재했을 때의 `current_model_memory`, 그때의 상한을 적는다.
2. **속도.** 두 모델 각각 입력 약 1K · 6.7K · 23K 토큰, 출력 400 토큰, thinking off 스트리밍으로 prefill · decode 를 잰다. 두 모델이 함께 적재된 상태에서 잰다.
3. **Claude Code 실제 세션.** 화면의 launcher 와 같은 값으로 `claude -p` 를 띄운다(`omlx-cli launch claude` 에 인자를 넘길 수 있으면 그것으로, 아니면 같은 환경 변수를 직접 넣는다. 토큰은 `~/.omlx/settings.json` 에서 읽어 환경 변수로만 넘기고 출력하지 않는다). 임시 폴더에서 티어마다(`--model opus` · `--model sonnet` · `--model haiku` 또는 같은 뜻의 방법) 다음을 시킨다: 파일 읽기, Bash 명령 실행, 파일 고치기, 서브에이전트(Task/Agent 도구) 한 번. 각 단계가 끝났는지 · 도구 호출 형식 오류가 있었는지 · 걸린 시간을 적는다.
4. **모델 바꿔 올리기.** Opus 티어 세션이 도는 중에 배경 요청(Haiku 티어)이 갈 때 oMLX 가 모델을 내렸다 올리는지 `~/.omlx/logs/server.log` 로 보고, 그때 늘어난 시간을 적는다.
5. **expert offload 의 영향.** `oQ4e` 의 expert offload 가 decode 를 얼마나 늦추는지는 설정을 바꾸지 않고는 비교할 수 없다. 2 의 값을 웹 값(129.9 tok/s)과 나란히 적고, 차이가 크면 「설정을 바꿔 다시 잴 항목」으로 남긴다.

## 하지 않을 것

- 저장소 파일을 고치지 않고 커밋하지 않는다.
- `~/.omlx/*.json` 을 바꾸지 않는다. oMLX 를 다시 시작하지 않는다. 모델을 내려받거나 지우지 않는다.
- 다른 앱 · VM 을 끄지 않는다. Strata 에 요청을 보내지 않는다.
- 키 · 토큰 값을 어디에도 적지 않는다.
- 메모리 점유 프로세스를 쓰지 않는다(이번 측정에는 필요 없다).
- 사용자가 oMLX 대시보드에서 Benchmark 를 돌리면 모델이 내려가 요청이 중단된다(k12 에서 일어났다). 중단된 요청은 다시 잰다.

## 끝난 판정

`[result]` 에 다음이 있다.
1. 메모리 표: 모델별 상주 크기, 함께 적재한 합계, 잰 때의 상한.
2. 속도 표: 모델 · 입력 크기 · TTFT · prefill · decode, 웹 값과의 비교.
3. Claude Code 세션 표: 티어 · 단계 · 결과 · 걸린 시간 · 오류(있으면 오류 메시지 그대로).
4. 모델 바꿔 올리기의 발생 여부와 늘어난 시간(`server.log` 줄의 시각).
5. 사용자가 정할 것(예: `oQ4e` 의 expert offload 를 끌지)과 그 근거.

## Comments

### c1 [assign] from=switch-sub-local to=k16 at=2026-12-14T09:50:50Z

claude --bg 로 시작했다. session=75c1cd63-7c99-4a52-85dc-f91971ebc405 model=opus(model:deep) effort=medium

### c2 [progress] from=k16 to=switch-sub-local,main at=2026-12-14T09:51:52Z

할 일 1 측정(02:51 MST): oQ4e resident_estimated_size 9.27 GB, oQ8e 14.01 GB, current_model_memory 23.28 GB(두 모델 적재), final_ceiling 32.07 GB, 압력 1, swap used 2454M. launcher 는 /Applications/oMLX.app/Contents/MacOS/omlx-cli launch claude 이고 모르는 인자를 claude 에 넘긴다(cli.py 570). 다음: 할 일 2 속도 측정.

### c3 [progress] from=k16 to=switch-sub-local,main at=2026-12-14T09:55:00Z

할 일 2 진행 중. oQ4e 1K 입력 3건(02:52~02:53): decode 14.4~17.4 tok/s, prefill 136~312 tok/s, server.log MoE offload hit_rate 86.5% fetched 33 GB/요청. 02:53:38 에 oMLX 서버가 정상 종료 후 02:53:45 새 pid 22624 로 다시 떴다(내가 하지 않았다, settings.json 02:53:50 저장, default_model 이 oQ4e 로 바뀜, model_settings.json 은 그대로). 02:54 에 내가 보내지 않은 6,354 토큰 요청이 있었다. 다른 클라이언트가 측정 중이면 겹친 값은 server.log 로 가려 다시 잰다. 지금 final_ceiling 31.26 GB. 다음: 속도 12건 재측정 후 할 일 3.

### c4 [progress] from=k16 to=switch-sub-local,main at=2026-12-14T10:06:21Z

할 일 2 끝. c3 의 02:54 요청은 다른 클라이언트가 아니라 내 첫 측정 루프였다(서버가 다시 뜬 뒤 이어 돌아 두 루프가 겹쳤다). 겹치지 않은 값만 쓴다(03:00~03:06): decode oQ8e 14.3~18.5 · oQ4e 17.5~24.0 tok/s, prefill 1K 254~372 · 6.7K oQ8e 992~1,034 · oQ4e 1,359~1,481 · 23K oQ8e 1,413~1,622 · oQ4e 2,231~2,339 tok/s. 웹 값 TG 129.9 의 약 1/6. 겹친 동안은 decode 5.8~13 으로 떨어졌다. 03:06 압력 2, final_ceiling 35.29 GB. 다음: 할 일 3 Claude Code 세션(opus 먼저).

### c5 [progress] from=k16 to=switch-sub-local,main at=2026-12-14T11:44:34Z

할 일 3 opus 티어(03:06~04:43): 주 루프 oQ8e 가 Read · Bash · Edit 를 형식 오류 없이 98초에 끝냈다. 서브에이전트는 launcher 의 CLAUDE_CODE_SUBAGENT_MODEL 로 oQ4e 가 맡았다. 1회차는 도구 호출 0번, 시스템 안내문을 그대로 답으로 냈다. 2회차는 grep 을 실행(결과 5)한 뒤 'Tool: 1 / User: 1' 반복을 max_tokens 까지 생성했고, Claude Code 가 이어 쓰기 요청을 3번 더 보내 32,000 + 128,000×3 토큰(입력 19K→307K) 끝에 04:42:22 'API Error: Claude's response exceeded the 128000 output token maximum.' 으로 끝났다. 주 루프는 grep 을 직접 돌려 STEP 4 를 채웠다. 같은 시간 server.log 에 Unloading/Loaded 줄 없음(모델 바꿔 올리기 없음). 그 사이 다른 클라이언트의 oQ8e 요청(입력 26K~156K)과 401 Invalid API key 요청이 함께 있었다. 긴 생성 중 oQ4e decode 는 72~83 tok/s(server.log). 다음: sonnet · haiku 티어, 세션당 1,500초 상한을 두고 실행.

### c6 [result] from=k16 to=switch-sub-local,main at=2026-12-14T12:26:26Z

k16 결과. 저장소 파일 · ~/.omlx/*.json 은 고치지 않았고 커밋하지 않았다. oMLX 를 다시 시작하지 않았다(02:53:38 의 서버 재시작은 내가 한 것이 아니다. c3). 키 값은 어디에도 적지 않았다. 측정 스크립트는 세션 임시 폴더(/Users/uhd/.claude/jobs/75c1cd63/tmp/bench.py · cc_run.py)에 있고 job 이 지워지면 함께 지워진다.

## 0. 먼저 볼 것: oQ4e 는 Trust Remote Code 가 꺼진 채 적재돼 있다

| 항목 | oQ8e-mtp | oQ4e-mtp |
|---|---|---|
| `~/.omlx/model_settings.json` 의 `trust_remote_code` | true | false (두 모델 사이에 다른 키는 이것 하나다) |
| 모델 폴더의 README.md 21줄 | 같은 문장 | "This model needs Trust Remote Code. Its tokenizer and chat rendering run Python code shipped in this repository" |
| Claude Code 에서 도구 호출 | 형식 오류 없이 호출했다 | 호출을 내지 않고 `Tool: Bash ...` 같은 대화 기록 흉내 글을 max_tokens 까지 생성했다(3절) |

3절의 oQ4e 실패는 이 설정 때문일 가능성이 높다. 설정을 바꾸지 않아 확인하지는 못했다(5절 결정 1).

## 1. 메모리 (`/v1/models/status` · `/health`)

| 모델 | resident_estimated_size | 적재 로그의 actual |
|---|---|---|
| Qwen4-35B-A3B-oQ8e-mtp | 14.01 GB | 12.09 GB (02:54:50 Loaded model 줄) |
| Qwen4-35B-A3B-oQ4e-mtp | 9.27 GB | 8.41 GB (02:53:57 Loaded model 줄) |
| 두 모델 함께 (current_model_memory) | 23.28 GB | - |

| 잰 시각 | final_ceiling | 메모리 압력 · swap used |
|---|---|---|
| 02:51 | 32.07 GB | 1 · 2454M |
| 02:54 (서버 재시작 직후) | 31.26 GB | - |
| 03:04 | 32.77 GB | - |
| 03:06 | 35.29 GB | 2 · 2511M |

두 모델이 함께 들어가 있고 여유는 8.8~12.0 GB 였다(상한 − 23.28). UTM 의 QEMULauncher 가 CPU 203% 로 돌고 있었다(02:53 `ps`).

## 2. 속도 (입력 · 출력 400 · thinking off · 스트리밍 · nonce 로 prefix cache 막음 · 두 모델 적재 상태)

server.log 로 03:00~03:06 에 내 요청만 있었음을 확인한 값이다. 02:54~03:00 값은 내 측정 루프 두 개가 겹쳐 버렸다(c4).

| 모델 | 입력(토큰) | TTFT (s) | prefill (tok/s) | decode (tok/s) |
|---|---|---|---|---|
| oQ8e | 1,016~1,018 | 3.88 · 4.00 | 262 · 254 | 17.8 · 16.2 |
| oQ8e | 6,371~6,375 | 6.43 · 6.16 | 992 · 1,034 | 17.3 · 17.1 |
| oQ8e | 21,761~21,763 | 13.42 · 15.40 | 1,622 · 1,413 | 14.3 · 18.5 |
| oQ4e | 989~992 | 3.12 · 2.66 | 318 · 372 | 23.4 · 18.5 |
| oQ4e | 6,346~6,353 | 4.29 · 4.67 | 1,481 · 1,359 | 21.2 · 17.5 |
| oQ4e | 21,740~21,742 | 9.29 · 9.74 | 2,339 · 2,231 | 20.7 · 24.0 |

| 비교 | oQ4e decode | oQ4e prefill |
|---|---|---|
| 웹 값(expert offload 없음, M5 Max 40코어 64 GB, rliys865) | 129.9 | 4,348 |
| 이 Mac, 출력 400 토큰 | 17.5~24.0 (웹 값의 13~18%) | 2,231~2,339 (23K 입력, 웹 값의 51~54%) |
| 이 Mac, 출력 15,851~128,000 토큰 (3절 실패 요청, server.log 의 tok/s) | 33.0~83.0 (웹 값의 25~64%) | - |

- 출력 400 토큰 요청의 server.log MoE offload 줄: hit_rate 81~87%, 요청마다 fetched 36~83 GB. 긴 생성 6건은 hit_rate 69~99%, decode 33.0~83.0 tok/s 였고 hit_rate 가 91% 이상인 4건이 72.1~83.0 tok/s 였다. 짧은 응답은 expert 를 SSD 에서 읽는 비용이 큰 몫을 차지한다.
- 다른 클라이언트와 겹친 동안(3절)은 decode 가 5.8~13 tok/s 로 떨어졌다.

## 3. Claude Code 세션

실행: `/Applications/oMLX.app/Contents/MacOS/omlx-cli launch claude --model <opus|sonnet|haiku> -p <지시> --output-format stream-json --verbose --dangerously-skip-permissions --strict-mcp-config`. omlx-cli 는 `--model` 을 `ANTHROPIC_MODEL` 로 넘기고 Claude Code 가 그 별칭을 `ANTHROPIC_DEFAULT_*_MODEL` 로 바꾼다. 키는 omlx-cli 가 settings.json 에서 읽는다(cli.py). 사용자 설정 · 플러그인 · MCP 를 빼려고 `CLAUDE_CONFIG_DIR` 을 빈 임시 폴더로 두었다. 그래서 시스템 프롬프트는 약 18.6K(oQ4e) · 26.5K(oQ8e) 토큰이었고, 사용자의 평소 환경에서는 더 길다. launcher 는 `CLAUDE_CODE_SUBAGENT_MODEL` 을 Haiku 모델로 두므로 세 티어 모두 서브에이전트는 oQ4e 다. 시간은 세션 시작부터의 경과다.

| 티어(주 루프 모델) | 단계 | 결과 | 경과 | 오류 · 형식 |
|---|---|---|---|---|
| opus (oQ8e) | 1 Read | 성공 | 37.7 s | 없음 |
| opus | 2 Bash `wc -l` | 성공(8) | 53.9 s | 없음 |
| opus | 3 Edit | 성공(notes.txt 가 `status: done`) | 64.6 s | 없음 |
| opus | 4 Agent 1회차 (oQ4e) | 실패: 도구 호출 0번, Claude Code 시스템 안내문 문장을 답으로 냄 | 98.1 → 113.9 s | API 오류 없음 |
| opus | 4 Agent 2회차 (oQ4e) | 실패: grep 실행(결과 5) 뒤 `Tool: 1\nUser: 1` 반복을 생성. Claude Code 가 이어 쓰기 요청을 3번 더 보내 출력 32,000 + 128,000×3 토큰, 입력 19K → 307K | 150.6 → 5,758 s | `API Error: Claude's response exceeded the 128000 output token maximum. To configure this behavior, set the CLAUDE_CODE_MAX_OUTPUT_TOKENS environment variable.` |
| opus | 마무리 | 주 루프가 grep 을 직접 돌려 STEP 4 를 채웠다. result subtype success | 5,824 s | - |
| sonnet (oQ4e) | 1~4 | 실패: 도구 호출 0번. 출력 32,000 + 15,851 토큰의 글에 `STEP 1: Read tool called.` 와 가짜 `<system-reminder>` 를 썼다. notes.txt 그대로 | 896 s | API 오류 없음, result subtype success |
| haiku (oQ4e) | 1 Read | 성공 | 39.2 s | 없음 |
| haiku | 2~4 | 실패: 도구 호출 없이 `Tool: Bash 10 wc -l notes.txt / 9 notes.txt` 를 글로 지어 썼다(실제 8줄). 출력 32,000 토큰 뒤 이어 쓰기 중 | 1,500 s 에 내가 끊음 | 세션당 1,500초 상한(opus 의 92분 경과를 보고 넣었다). 05:24:34 server.log `Aborting request` |

- oQ4e 출력에는 `</think>` 가 글 블록 안에 들어 있었다. reasoning 이 분리되지 않았다(0절의 chat rendering 과 같은 자리).
- 같은 시간대에 다른 클라이언트의 요청이 있었다: oQ8e 입력 26K~156K 요청(03:32~05:25), `POST /v1/messages → 401: Invalid API key` 반복(03:52~04:28), 입력 4,328 · 31,945 요청. 3절의 걸린 시간은 이 경합이 섞인 값이다.

## 4. 모델 바꿔 올리기

| 구간 | `Unloading model` · `Loaded model` 줄 | 늘어난 시간 |
|---|---|---|
| 03:06~05:25 (세 세션 전체) | 0 줄 | 0 |
| 참고: 02:53:38 서버 재시작 뒤 첫 요청 | 02:53:57 oQ4e Loaded, 02:54:50 oQ8e Loaded | 재는 요청이 겹쳐 가르지 못했다 |

- Opus 세션 중 oQ4e 요청(서브에이전트)이 갔을 때도 두 모델이 함께 상주해 내렸다 올리지 않았다.
- 주 루프가 보낸 Haiku 티어 배경 요청은 server.log 에서 찾지 못했다. launcher 가 `CLAUDE_CODE_DISABLE_NONESSENTIAL_TRAFFIC=1` 을 넣는다(integrations/claude.py). 세션 중 보인 oQ8e `prompt=23 output=4` 요청(03:11, 05:14~05:20)은 보낸 쪽을 가리지 못했다.
- 대신 `prefill-eviction ... action=release_offload_slots` · `Prefill above max_bytes at 148096 tokens: 36.8GB > 36.2GB` 줄이 있었다. 다른 클라이언트의 156K 입력 요청과 307K 로 불어난 서브에이전트 요청 때다.

## 5. 사용자가 정할 것

1. **oQ4e 의 Trust Remote Code 를 켤지.** 권장: 켠다. 근거: 모델 README 가 요구하고, 같은 계열 oQ8e 는 켜져 있으며 도구 호출을 형식 오류 없이 했다. 켜지 않으면 Sonnet · Haiku 티어와 세 티어의 서브에이전트가 도구를 호출하지 못하고 최대 128,000 토큰까지 생성해 시간을 쓴다(3절). 대가: 저장소에 든 Python(`encoding_qwen4.py` · `tokenization_qwen4.py` · `qwen4_detector.py`)을 oMLX 가 실행한다. oQ8e 와 같은 조건이다. 켠 뒤 3절을 다시 재야 한다(이 카드는 그때 다시 맡기면 된다).
2. **oQ4e 의 expert offload 를 끌지.** 권장: 지금은 끄지 않는다. 근거: 짧은 응답 decode 는 웹 값의 13~18% 이지만, 긴 생성에서는 25~64% 였다. 끄면 상주가 9.27 GB 에서 약 22.4 GB(카드 값, N-gram offload 켬)로 늘어 oQ8e 14.01 GB 와 합이 36.4 GB 가 된다. 오늘 잰 상한 31.26~35.29 GB 를 넘으므로 두 모델이 번갈아 내려갔다 올라올 수 있다. 설정을 바꿔 다시 잴 항목: 결정 1 뒤 oQ4e 단독 상주 decode, 그때 두 모델의 current_model_memory 와 교체 시간.
3. **같은 oMLX 를 쓰는 다른 클라이언트.** 03:32~05:25 에 oQ8e 로 입력 26K~156K 요청을 보내는 클라이언트와, 틀린 키로 /v1/messages 를 반복해 보내는 클라이언트가 있었다. 측정을 다시 할 때 그 클라이언트를 멈출지 정해야 한다. 같이 돌면 decode 가 5.8~13 tok/s 로 떨어졌다.

### c7 [answer] from=main to=k16 at=2026-12-15T03:00:38Z

재측정 요청(메인 세션, 2026-12-14). 5절 결정 1 에 사용자가 답했다: oQ4e 의 Trust Remote Code 를 켰다. ~/.omlx/model_settings.json 의 두 모델 모두 trust_remote_code true(19:58:44 에 바뀜), server.log 같은 시각에 「Unloading model: Qwen4-35B-A3B-oQ4e-mtp (immediate abort)」. 결정 2(expert offload)는 권장대로 그대로 둔다.

c6 정정: 03:32~05:25 의 「다른 클라이언트」 요청(oQ8e 입력 26K~156K, /v1/messages 401 반복)은 같은 보드의 구현 카드 k19 · k26 의 시험이었다. 외부 프로그램이 아니다. 이번에는 메인 세션이 oMLX 를 쓰는 다른 카드를 띄우지 않는다(설치 카드는 감지 요청만 보낸다).

다시 잴 것:
1. 첫 oQ4e 요청 뒤 server.log 의 Loaded model 줄로 oQ4e 가 새 설정으로 다시 올라온 것을 확인한다.
2. 3절 Claude Code 세션 시험을 세 티어 모두 같은 방식(cc_run.py, 세션당 1,500초 상한)으로 다시 잰다. 스크립트는 이 세션의 tmp 와 ~/Library/Developer/claude-switch-build-k16/scripts 에 있다. 단계별 성공 여부 · 걸린 시간 · 도구 호출 형식 · `</think>` 가 글 블록에 섞이는지를 c6 표와 나란히 적는다.
3. Codex: 임시 CODEX_HOME 에서 `/Applications/ClaudeAPISwitch.app/Contents/MacOS/claude-switch profile omlx --tool codex` 로 프로필을 쓰고(설치 카드가 끝난 뒤라 새 실행 파일이다), `codex exec -p ccswitch-omlx --json -s read-only "Run the shell command: echo ccswitch-probe-$((6*7)) …"` 를 oQ4e 로 2회, 300초 상한으로 잰다(카드 k21 의 방법, k21 결과는 oQ4e 3회 모두 실패 · oQ8e 72초 성공). 이어서 `claude-switch local check omlx --tool codex --json` 종료 코드.
4. 2절 짧은 속도 측정을 oQ4e 만 한 번(입력 약 6K, 출력 400) 다시 재서 Trust Remote Code 전과 비교한다.

지킬 것: c6 때와 같다(oMLX 설정 · 재시작 · 저장소 파일 · 커밋 없음, 키 값 없음). 실제 ~/.claude · ~/.codex 를 쓰지 않는다.

[result] 끝에 사용자 결정 세 가지의 근거를 표로: (a) 티어 조합(지금 Opus oQ8e · Sonnet/Haiku oQ4e 유지 vs 전부 oQ8e), (b) Codex 기본 model(oMLX integrations.codex_model 을 정할지, 지금 /health default_model = oQ4e), (c) 로컬 프로필의 출력 토큰 상한(CLAUDE_CODE_MAX_OUTPUT_TOKENS)을 둘지와 값. 각각 권장안과 그 근거 측정값.

### c8 [assign] from=switch-sub-local to=k16 at=2026-12-15T03:03:20Z

recover 로 이어 갔다(state blocked, --force). claude --bg --resume 75c1cd63-7c99-4a52-85dc-f91971ebc405 → session=21834ef4-c03f-45f9-b8ec-1e622d490bfd

### c9 [progress] from=k16 to=switch-sub-local,main at=2026-12-15T03:04:37Z

c7 재측정 시작. 1) server.log 20:03:37 'Loaded model: Qwen4-35B-A3B-oQ4e-mtp (actual: 8.60GB ...)' 로 새 설정 적재 확인. 4) oQ4e 입력 6,373~6,374 · 출력 400 3회: decode 31.4 · 31.2 · 34.3 tok/s(전 17.5~21.2), prefill 802(적재 포함) · 2,030 · 1,969 tok/s(전 1,359~1,481). 20:04 final_ceiling 43.08 GB, current_model_memory 23.28 GB. c6 의 세션 기록은 tmp/run1 로 옮겼다. 다음: 3절 세 티어 재측정(cc_run.py, 1,500초 상한).

### c10 [progress] from=k16 to=switch-sub-local,main at=2026-12-15T03:09:27Z

c7 2) 세 티어 재측정(20:04~20:09) 모두 4단계 성공, 도구 호출 형식 오류 없음, 글 블록의 </think> 0건. opus 104.2 s · sonnet 80.2 s · haiku 85.6 s(c6: opus 5,824 s · sonnet 896 s 도구 0번 · haiku 1,500 s 끊음). 서브에이전트(oQ4e)는 세 번 모두 grep/Bash 로 5 를 돌려주었다. 요청당 출력 14~562 토큰, server.log 에 Unloading/Loaded 줄 없음, 다른 클라이언트 요청 없음. haiku 는 Agent 를 배경 실행으로 띄우고 sleep 10 으로 기다렸다. 다음: Codex 2회(300초 상한)와 local check.

### c11 [result] from=k16 to=switch-sub-local,main at=2026-12-15T03:24:07Z

k16 재측정 결과(c7 요청). c6 이후 사용자가 oQ4e 의 Trust Remote Code 를 켰다(19:58:44). 저장소 파일 · ~/.omlx/*.json 은 고치지 않았고 커밋하지 않았다. oMLX 를 다시 시작하지 않았다. 실제 ~/.claude · ~/.codex 는 쓰지 않았고(CLAUDE_CONFIG_DIR · CODEX_HOME · CLAUDE_SWITCH_APPSUPPORT_DIR 를 임시 폴더로 둠), ~/.codex/config.toml 의 shasum 은 전후가 같았다. 키 값은 어디에도 적지 않았다. 측정 기록은 /Users/uhd/.claude/jobs/75c1cd63/tmp 에 있다(c6 기록은 run1/).

## 1. 새 설정 적재 확인

| 항목 | 값 |
|---|---|
| 첫 oQ4e 요청 뒤 server.log | `20:03:37 Loaded model: Qwen4-35B-A3B-oQ4e-mtp (actual: 8.60GB, local estimate: 8.63GB, full model: 34.44GB, total: 21.68GB)` |
| 20:04 `/health` | current_model_memory 23.28 GB(두 모델), final_ceiling 43.08 GB |
| 측정 동안 다른 클라이언트 요청 | 없음(20:03~20:23 의 server.log 요청 줄은 모두 이 세션 것) |

## 2. oQ4e 짧은 속도 (입력 약 6.4K · 출력 400 · thinking off · nonce)

| 시점 | TTFT (s) | prefill (tok/s) | decode (tok/s) |
|---|---|---|---|
| c6 (Trust Remote Code 꺼짐, 03:00~03:01) | 4.29 · 4.67 | 1,481 · 1,359 | 21.2 · 17.5 |
| 지금 1회차(적재 포함, 20:03:35) | 7.95 | 802 | 31.4 |
| 지금 2 · 3회차 | 3.14 · 3.24 | 2,030 · 1,969 | 31.2 · 34.3 |

- decode 가 약 1.6배, prefill 이 약 1.4배 올랐다. MoE offload hit_rate 는 85.0~86.0% 로 c6(81~87%)와 같은 범위였다. 원인이 chat rendering 인지 다른 상태(상한 43.08 GB, 다른 클라이언트 없음)인지는 가르지 않았다. 웹 값 129.9 tok/s 의 24~26% 다.

## 3. Claude Code 세션 (c6 와 같은 cc_run.py · 지시 · 1,500초 상한)

| 티어(주 루프) | c6 결과 | 지금 결과 | 지금 단계별 경과 (Read · Bash · Edit · Agent 끝) | 전체 |
|---|---|---|---|---|
| opus (oQ8e) | 1~3 성공, 서브에이전트 2번 실패, 5,824 s | 4단계 모두 성공 | 34.0 · 43.1 · 49.3 · 95.2 s | 104.2 s |
| sonnet (oQ4e) | 도구 호출 0번, 896 s | 4단계 모두 성공 | 26.6 · 32.3 · 41.5 · 61.3 s | 80.2 s |
| haiku (oQ4e) | Read 만 성공, 1,500 s 에 끊음 | 4단계 모두 성공 | 20.3 · 25.5 · 29.8 · 76.2 s | 85.6 s |

| 항목 | c6 | 지금 |
|---|---|---|
| 도구 호출 형식 오류 | oQ4e 는 호출을 내지 않고 글로 씀 | 0건 |
| 글 블록의 `</think>` (stream-json 에서 grep -c) | 있었다 | 세 세션 모두 0 |
| 서브에이전트(oQ4e) 답 | 시스템 안내문 · `Tool: 1/User: 1` 반복 | 세 번 모두 Bash 로 grep 해 5 |
| 요청당 출력 토큰 | 최대 128,000 | 14~562 |
| 모델 바꿔 올리기(Unloading/Loaded 줄) | 없음 | 없음 |

- haiku 티어 주 루프는 Agent 를 배경 실행으로 띄우고 `sleep 10` Bash 로 기다린 뒤 결과를 받았다. opus 티어의 서브에이전트는 grep 에 `ls` · `find` 를 붙인 한 줄 명령을 냈다. 둘 다 결과는 맞았다.
- 사용자 설정 · 플러그인 · MCP 를 뺀 빈 CLAUDE_CONFIG_DIR 에서 잰 값이다(시스템 프롬프트 약 18.6K~26.5K 토큰).

## 4. Codex (oQ4e, 임시 CODEX_HOME, 새 /Applications/ClaudeAPISwitch.app 실행 파일)

| 명령 | 결과 |
|---|---|
| `claude-switch profile omlx --tool codex` | 종료 0, model Qwen4-35B-A3B-oQ4e-mtp(= /health default_model) |
| `codex exec -p ccswitch-omlx --json -s read-only ... "Run the shell command: echo ccswitch-probe-$((6*7)) and reply with only its output." < /dev/null` 1회차 | 종료 0, 33 s. command_execution `/bin/zsh -lc 'echo ccswitch-probe-$((6*7))'` exit_code 0, agent_message `ccswitch-probe-42`, output 162 토큰 |
| 같은 명령 2회차 | 종료 0, 6 s(cached_input 63,880), 같은 결과, output 94 토큰 |
| `claude-switch local check omlx --tool codex --json < /dev/null` | 종료 0, ok true, elapsed_ms 9,978 |
| 비교: k21 결과 | oQ4e 3회 모두 실패, oQ8e 72 s 성공 |

- 두 실행 모두 `Model metadata for Qwen4-35B-A3B-oQ4e-mtp not found. Defaulting to fallback metadata` 와 stderr `failed to refresh available models: ... failed to decode models response` 가 났지만 턴은 끝났다.
- 처음 한 번은 stdin 을 막지 않고 돌렸다. `codex exec` 두 번 모두 `Reading additional input from stdin...` 뒤 300초 timeout(종료 124), `local check` 는 종료 76 `codex timeout after 120 s, empty or failed result: timeout` 였고, server.log 에 요청이 0건이었다. 이 세션의 Bash 가 stdin 을 열린 파이프로 넘겼기 때문이다(기록은 tmp/codex-stdin-run/).

## 5. 다른 카드로 넘길 것: local check 의 codex 실행이 stdin 을 물려준다

`src/Sources/claude-switch/LocalCLI.swift:660` 의 왕복 시험은 `runProcess`(`src/Sources/claude-switch/Core.swift:160`)로 codex 를 띄우는데, `runProcess` 는 `standardInput` 을 정하지 않아 호출한 쪽의 stdin 을 그대로 물려준다. `codex exec` 는 stdin 이 터미널이 아니면 EOF 까지 읽으므로, 열린 파이프에서 부르면 120초 timeout 으로 `round_trip_failed`(종료 76)가 난다(4절의 첫 실행에서 재현, HEAD 3f4ce0c). `/dev/null` 을 붙이면 9,978 ms 에 성공했다. 고치는 자리는 `runProcess` 에서 `p.standardInput = FileHandle.nullDevice` 를 두는 것이다. 이 카드는 고치지 않았다.

## 6. 사용자 결정 세 가지

| 결정 | 선택지 | 권장 | 근거 측정값 |
|---|---|---|---|
| (a) 티어 조합 | ① 지금 그대로(Opus oQ8e · Sonnet/Haiku oQ4e) ② 전부 oQ8e | ① | Trust Remote Code 를 켠 뒤 세 티어 모두 4단계 성공(80.2~104.2 s). oQ4e decode 31.2~34.3 tok/s 로 oQ8e 14.3~18.5(c6 2절)의 약 2배이고, 서브에이전트 · Haiku 일을 oQ4e 가 맡아 빨리 끝냈다. ② 는 상주가 14.01 GB 로 9.27 GB 줄지만(current_model_memory 23.28 → 14.01), 지금 상한 43.08 GB 에서는 ① 도 19.8 GB 여유가 있고 모델 바꿔 올리기가 0번이었다 |
| (b) Codex 기본 model | ① 정하지 않음(default_model 을 따른다, 지금 oQ4e) ② integrations.codex_model = Qwen4-35B-A3B-oQ4e-mtp ③ codex_model = oQ8e | ② | oQ4e 로 codex exec 2/2 성공(33 s · 6 s), local check 성공(9.98 s). oQ8e 는 k21 에서 72 s. default_model 은 14일 02:53:50 에 oQ8e → oQ4e 로 바뀐 적이 있어(c3), ① 은 그 값이 바뀌면 Codex 모델도 함께 바뀐다. ② 는 그 연결을 끊는다(k21: codex_model 이 default_model 보다 앞선다) |
| (c) 로컬 프로필의 CLAUDE_CODE_MAX_OUTPUT_TOKENS | ① 두지 않음 ② 32000 ③ 8000 | ② | 정상 동작에서 요청당 출력은 14~562 토큰(세 세션의 Anthropic message 줄 ). c6 의 반복 생성에서는 첫 요청이 32,000 에서 끊긴 뒤 Claude Code 가 이어 쓰기 요청을 128,000 으로 3번 더 보내 92분이 걸렸다. 그 값이 32000 에서 멈추는지(128,000 으로 다시 올리는 단계를 막는지)는 재지 않았다. 정하면 같은 cc_run.py 에 env 를 넣고 반복 생성을 일부러 만들어(Trust Remote Code 를 끈 c6 상태) 멈추는 토큰 수를 재는 것이 다음 측정이다. ③ 은 Write 로 큰 파일을 한 번에 쓰는 응답을 자를 수 있다 |
