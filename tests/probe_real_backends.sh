#!/bin/zsh
# Card k49 run: claude-switch against a real local model server, one service at a time.
# usage: zsh tests/probe_real_backends.sh <claude-switch binary> omlx|lmstudio|strata <model id> <empty work folder>
#
# Order (the user's rule of 2026-12-16: one service holds a model at a time, and the model is
# unloaded after the run, also when a check fails):
#   0. the other two services hold no model, `memory_pressure -Q` free percentage
#   1. load <model id> on <kind>: oMLX POST /v1/models/<id>/load, LM Studio `lms load`
#   2. `switch <kind>`, `run <kind> -- -p`, the command `profile <kind>` prints with `-p`
#   3. the server's own count of requests and loaded models
#   4. unload: oMLX POST /v1/models/<id>/unload, LM Studio `lms unload`, then the same reads as 0
# Strata (v0.2.29) loads through its app server, the node process running
# /Applications/Strata.app/Contents/Resources/host/server/index.mjs on a port it picks per launch:
# POST /api/native/operations {"kind":"load","args":{"model":<id>}} starts the engine and writes
# ~/.strata/data/native-instances/<instance id>.json, POST /api/native/instances/<id>/unload stops it
# and deletes that file (host/server/native-control.mjs loadEngine, unload).
# claude-switch state is under the work folder; oMLX and Strata settings are read, never written.
# Keys are read into variables and never printed. Exit code = number of FAIL rows.
BIN=$1 KIND=$2 MODEL=$3 T=$4
[[ -x $BIN && $KIND == (omlx|lmstudio|strata) && -n $MODEL && -n $T && ( ! -e $T || -z "$(ls -A $T)" ) ]] ||
  { echo "usage: $0 <binary> omlx|lmstudio|strata <model id> <empty work folder>" >&2; exit 2; }
mkdir -p $T/app $T/cfg $T/out $T/cwd; T=${T:A}
LMS=~/.lmstudio/bin/lms
OMLX=http://127.0.0.1:$(python3 -I -c 'import json,os;print(json.load(open(os.path.expanduser("~/.omlx/settings.json")))["server"]["port"])')
OKEY=$(python3 -I -c 'import json,os;print(json.load(open(os.path.expanduser("~/.omlx/settings.json")))["auth"]["api_key"])')
# Strata app server port: the listening port of the node process that runs host/server/index.mjs.
SAPP=$(for p in $(pgrep -f 'Strata.app/Contents/Resources/host/server/index.mjs'); do
  lsof -nP -a -p $p -iTCP -sTCP:LISTEN 2>/dev/null | awk 'NR>1{sub(/.*:/,"",$9);print $9;exit}'; done)
sapi() {  # sapi <path> [<POST body> [<timeout s>]]
  local post=(); [[ -n $2 ]] && post=(-X POST -H 'content-type: application/json' -d "$2")
  curl -s -m${3:-15} $post http://127.0.0.1:$SAPP$1; }
strata_instances() {  # "<id> <apiModelId> <status> <port>" per engine the app holds
  sapi /api/native | python3 -I -c 'import json,sys
try: d=json.load(sys.stdin)
except Exception: print("<no answer>"); sys.exit()
for i in d.get("instances",[]): print(i.get("id"),i.get("apiModelId"),i.get("status"),i.get("port"))'; }
for v in ${(k)parameters[(I)ANTHROPIC_*|CLAUDE*]}; do unset $v; done
export CLAUDE_SWITCH_APPSUPPORT_DIR=$T/app CLAUDE_CONFIG_DIR=$T/cfg CLAUDE_SWITCH_KEYCHAIN_FILE=$T/kc \
  CLAUDE_CODE_DISABLE_NONESSENTIAL_TRAFFIC=1 DISABLE_AUTOUPDATER=1
PROMPT="Reply with the single word: pong"
fails=0
check() { if (( $2 == 0 )); then echo "PASS  $1"; else echo "FAIL  $1"; (( fails++ )); fi; }
free_pct() { memory_pressure -Q | sed -n 's/.*free percentage: //p'; }
# The key goes to curl on stdin (-H @-), so it is not in the argument list `ps` shows.
okey() { print -r -- "Authorization: Bearer $OKEY"; }
oget() { okey | curl -s -m10 -H @- $OMLX$1; }
omlx_loaded() {  # model ids oMLX holds, helper engines (size 0) left out
  oget /v1/models/status | python3 -I -c 'import json,sys
try: d=json.load(sys.stdin)
except Exception: print("<no answer>"); sys.exit()
print(" ".join(m["id"] for m in d["models"] if m["loaded"] and m.get("engine_type")!="markitdown") or "-")'
}
# `lms ps` starts LM Studio's local service (Bionic --run-as-service) when it is not running (card k58: the app
# was off, `lms ps --json` started it, 10:20:52Z). So it is asked only while the app's main process exists.
lms_running() { pgrep -qf '/(Bionic|LM Studio)\.app/Contents/MacOS/'; }
lms_loaded() { lms_running || { print -r -- stopped; return; }
  $LMS ps --json 2>/dev/null | python3 -I -c 'import json,sys
try: d=json.load(sys.stdin)
except Exception: print("<no answer>"); sys.exit()
print(" ".join(m.get("identifier") or m.get("modelKey","?") for m in d) or "-")'; }
strata_serving() { local s=$(strata_instances | tr '\n' ';'); echo "${s:--} | instance files: $(ls ~/.strata/data/native-instances/*.json(N) | wc -l | tr -d ' ')"; }
state() {  # one line per service + memory
  echo "    omlx:     $(omlx_loaded)"
  echo "    lmstudio: $(lms_loaded)"
  echo "    strata:   $(strata_serving)"
  echo "    memory_pressure free: $(free_pct)"
}
gsig() { shasum -a 256 ~/.claude/settings.json 2>/dev/null | cut -c1-64; }
# Other Claude sessions on this Mac write ~/.claude.json at any time, so its hash says nothing about
# the session under test. That session runs in $T/cwd, and Claude Code writes its transcript to
# <config dir>/projects/<cwd with / and . as ->/: there under $T/cfg and not under ~/.claude means
# it used the work folder's config dir and not the real one.
slug() { print -r -- ${${1//\//-}//./-}; }
cwd_in_global() { [[ -d ~/.claude/projects/$(slug $T/cwd) ]]; }
cwd_in_ours() { [[ -n $(print -r -- $T/cfg/projects/$(slug $T/cwd)/*.jsonl(N)) ]]; }
requests() {  # server-side request count for <kind>, where the server reports one
  case $KIND in
    omlx) oget /api/status | python3 -I -c 'import json,sys;print(json.load(sys.stdin)["total_requests"])' ;;
    # the engine writes one "strata serve: prompt" line per request to the log its instance file names
    strata) local log=$(python3 -I -c 'import json,glob,os
fs=sorted(glob.glob(os.path.expanduser("~/.strata/data/native-instances/*.json")),key=os.path.getmtime)
print(json.load(open(fs[-1])).get("log","") if fs else "")')
      [[ -f $log ]] && grep -c 'strata serve: prompt ' $log || print -r -- - ;;
    *) print -r -- - ;;   # zsh echo takes a lone "-" as the end of its options and prints nothing
  esac
}
load() {
  case $KIND in
    omlx) okey | curl -s -m900 -X POST -H @- $OMLX/v1/models/$MODEL/load ;;
    lmstudio) $LMS load $MODEL -y 2>&1 | tail -2 ;;
    strata) sapi /api/native/operations '{"kind":"load","args":{"model":"'$MODEL'"}}' | head -c 300; echo
      local i; for i in {1..120}; do   # engine_ready_s of a Qwen4 instance is up to 960 s
        sleep 10; [[ $(strata_instances) == *" ready "* ]] && break
      done ;;
  esac
}
unload() {
  case $KIND in
    omlx) okey | curl -s -m120 -X POST -H @- $OMLX/v1/models/$MODEL/unload ;;
    lmstudio) $LMS unload $MODEL 2>&1 | tail -1 ;;
    strata) local id; for id in $(strata_instances | awk '$1!="<no"{print $1}'); do sapi /api/native/instances/$id/unload '{}' 120 | head -c 200; echo; done ;;
  esac
}
unloaded=0
cleanup() { (( unloaded )) && return; unloaded=1; echo "### 4. unload"; unload; echo; sleep 5; state; }
trap cleanup EXIT
trap 'cleanup; exit 130' INT TERM   # a handled signal would otherwise let the script go on

# claude -p --output-format json: exit code, is_error, result text and the models claude counted.
claude_json() {  # claude_json <label> <out file> <rc> <seconds>
  python3 -I - $2 <<'PY' | sed 's/^/    /'
import json,sys
try: d=json.load(open(sys.argv[1]))
except Exception as e: print("no json:", e); sys.exit()
print("is_error:", d.get("is_error"), "| result:", repr((d.get("result") or "")[:80]), "| modelUsage:", list((d.get("modelUsage") or {}).keys()))
PY
  [[ $3 == 0 ]] && python3 -I -c 'import json,sys;d=json.load(open(sys.argv[1]));sys.exit(0 if not d.get("is_error") and (d.get("result") or "").strip() else 1)' $2 2>/dev/null
  check "$1 -> exit $3, body present, ${4}s" $?
}

echo "## $KIND · $MODEL · $(date '+%F %T')"
echo "### 0. before"
state
echo "### 1. load"
t0=$SECONDS; load; echo; echo "    load took $((SECONDS-t0))s"
state

echo "### 2. claude-switch"
G0=$(gsig) R0=$(requests)
lpid=; [[ $KIND == lmstudio ]] && { $LMS log stream -s server --json > $T/out/lms.log 2>&1 & lpid=$!; sleep 1; }
sw=(--model $MODEL); [[ $KIND == omlx ]] && sw=()   # `switch omlx --model` refuses: oMLX settings own the tiers
$BIN switch $KIND $sw > $T/out/switch.out 2>&1; rc=$?
sed 's/^/    /' $T/out/switch.out | head -3
check "switch $KIND -> exit $rc" $rc
extra=(); [[ $KIND == omlx ]] && extra=(--model $MODEL)   # oMLX keeps no model: one session at a time
cd $T/cwd
t0=$SECONDS; $BIN run $KIND -- $extra -p "$PROMPT" --output-format json < /dev/null > $T/out/run.json 2> $T/out/run.err; rc=$?
claude_json "run $KIND -- -p" $T/out/run.json $rc $((SECONDS-t0))
[[ $(gsig) == $G0 ]]; check "~/.claude/settings.json sha256 unchanged after run" $?
! cwd_in_global; check "~/.claude/projects has no transcript of the test cwd after run" $?
cwd_in_ours; check "<work>/cfg/projects has the transcript of the test cwd" $?
$BIN profile $KIND > $T/out/profile.out 2>&1; rc=$?
check "profile $KIND -> exit $rc" $rc
cmd=$(grep -m1 '^claude ' $T/out/profile.out)
echo "    command: ${cmd//$T/<work>}"
t0=$SECONDS; eval "$cmd" $extra -p '"$PROMPT"' --output-format json < /dev/null > $T/out/profile.json 2> $T/out/profile.err; rc=$?
claude_json "profile command -p" $T/out/profile.json $rc $((SECONDS-t0))
[[ $(gsig) == $G0 ]]; check "~/.claude/settings.json sha256 unchanged after profile command" $?
! cwd_in_global; check "~/.claude/projects has no transcript of the test cwd after profile command" $?
cd $OLDPWD

echo "### 3. server side"
R1=$(requests)
echo "    requests before $R0, after $R1"
case $KIND in
  omlx) (( R1 - R0 >= 2 )); check "oMLX counted >= 2 requests" $?
        oget /api/status | python3 -I -c 'import json,sys;print("    loaded_models:", json.load(sys.stdin)["loaded_models"])' ;;
  lmstudio) sleep 1; kill $lpid 2>/dev/null
        n=$(grep -c 'Received request: POST to /v1/messages' $T/out/lms.log)
        echo "    lms log: POST /v1/messages x$n, models in bodies: $(grep -o '\\"model\\": *\\"[^\\]*' $T/out/lms.log | sed 's/.*\\"//' | sort | uniq -c | tr '\n' ' ')"
        (( n >= 2 )); check "LM Studio log shows >= 2 POST /v1/messages" $?
        echo "    lms ps: $(lms_loaded)" ;;
  strata) (( R1 - R0 >= 2 )); check "Strata engine log has >= 2 new prompt lines" $?
        echo "    strata: $(strata_serving)" ;;
esac
cleanup
echo "fails=$fails"
exit $fails
