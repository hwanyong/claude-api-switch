#!/bin/zsh
# Card k44 run: under which conditions `claude-switch profile strata` fails (before card k47 every
# failure printed "cannot write profile (backend not serving?)"). One Strata-like mock (tests/mock_strata_models.py)
# on 127.0.0.1; CLAUDE_SWITCH_STRATA_INSTANCES and every claude-switch folder are under the work
# folder, so the real ~/.strata is not read and no request goes to a real Strata.
# usage: zsh tests/probe_strata_serving.sh <claude-switch binary> <empty work folder> [runs]
# Prints one line per condition: name, runs, failures, and the `local command` error codes seen.
BIN=$1 T=$2 N=${3:-20}
REPO=${0:A:h:h}
[[ -x $BIN && -n $T && ( ! -e $T || -z "$(ls -A $T)" ) ]] || { echo "usage: $0 <binary> <empty work folder> [runs]" >&2; exit 2; }
mkdir -p $T/strata $T/app $T/claude $T/omlx $T/codex
export CLAUDE_CONFIG_DIR=$T/claude CLAUDE_SWITCH_APPSUPPORT_DIR=$T/app CLAUDE_SWITCH_STRATA_INSTANCES=$T/strata \
  CLAUDE_SWITCH_OMLX_HOME=$T/omlx CODEX_HOME=$T/codex CLAUDE_SWITCH_KEYCHAIN_FILE=$T/kc
free_port() { python3 -I -c 'import socket;s=socket.socket();s.bind(("127.0.0.1",0));print(s.getsockname()[1])'; }
inst() {  # inst <port>: the instance file body, padded to about 20 KB like an args-heavy Strata file
  print -r -- '{"host":"127.0.0.1","port":'$1',"api_key":"k44-test","model_name":"mock-model","args":["--max-context","200000"],"pad":"'${(l:20000::x:)}'"}'
}
mock() {  # mock <port> <delay ms>: starts the mock, waits until it accepts a connection
  python3 -I $REPO/tests/mock_strata_models.py $1 $2 $T/mock.log 2>>$T/mock.err & MOCK=$!
  python3 -I $REPO/tests/wait_port.py $1 || exit 1
}
# codes <name> <runs>: runs `local command strata` (the function `profile` calls, docs/04 4.5.1) and
# counts its error codes; for conditions that change between a failed `profile` and a second call.
codes() {
  local name=$1 n=$2 fail=0 i c; local -A seen
  for i in $(seq 1 $n); do
    c=$($BIN local command strata --format json 2>/dev/null | python3 -I -c 'import json,sys
d=json.load(sys.stdin); print("ok" if d["ok"] else d["error"]["code"])')
    [[ $c == ok ]] && continue
    fail=$((fail+1)); seen[$c]=$(( ${seen[$c]:-0} + 1 ))
  done
  local out=""; for k v in ${(kv)seen}; do out+="$k=$v "; done
  echo "| $name (local command) | $n | $fail | ${out:--} |"
}
# run <name> <runs>: runs `profile strata`; on a failure, `local command strata` names the error code.
run() {
  local name=$1 n=$2 fail=0 i; local -A codes
  for i in $(seq 1 $n); do
    $BIN profile strata > $T/out 2>&1 && continue
    fail=$((fail+1))
    local c=$($BIN local command strata --format json 2>/dev/null | python3 -I -c 'import json,sys
try: print(json.load(sys.stdin)["error"]["code"])
except Exception: print("ok-on-recheck")')
    codes[$c]=$(( ${codes[$c]:-0} + 1 ))
  done
  local seen=""; for k v in ${(kv)codes}; do seen+="$k=$v "; done
  echo "| $name | $n | $fail | ${seen:--} |"
}

echo "| condition | runs | failures | local command codes on failure |"
echo "|---|---|---|---|"

P=$(free_port); inst $P > $T/strata/p.json; mock $P 0
run "mock up, no delay" $N
kill $MOCK; wait $MOCK 2>/dev/null

P=$(free_port); inst $P > $T/strata/p.json; mock $P 4500
run "delay 4500 ms (under the 5 s timeout)" 3
kill $MOCK; wait $MOCK 2>/dev/null
P=$(free_port); inst $P > $T/strata/p.json; mock $P 5500
run "delay 5500 ms (over the 5 s timeout)" 3
kill $MOCK; wait $MOCK 2>/dev/null

P=$(free_port); inst $P > $T/strata/p.json
run "instance file, nothing listening on its port" 3

P=$(free_port); inst $P > $T/strata/p.json
python3 -I $REPO/tests/mock_strata_models.py $P 0 $T/mock.log 2>>$T/mock.err & MOCK=$!
run "mock started, no wait before the run" 1
kill $MOCK; wait $MOCK 2>/dev/null

# A mock that starts listening <late> seconds after it is started, with the fixed `sleep 1` the probe
# scripts had before card k50 (a reproduction of that wait, so this `sleep 1` stays) and with
# tests/wait_port.py, which the probe scripts use now.
for late in 0.8 1.5; do
  for how in "sleep 1" "wait_port.py"; do
    fail=0
    for i in 1 2 3; do
      P=$(free_port); inst $P > $T/strata/p.json
      (sleep $late; exec python3 -I $REPO/tests/mock_strata_models.py $P 0 $T/mock.log 2>>$T/mock.err) & MOCK=$!
      if [[ $how == wait_port.py ]]; then python3 -I $REPO/tests/wait_port.py $P || exit 1; else sleep 1; fi
      $BIN profile strata > $T/out 2>&1 || fail=$((fail+1))
      kill $MOCK; wait $MOCK 2>/dev/null
    done
    echo "| mock listens ${late} s after start, run after $how | 3 | $fail | - |"
  done
done

P=$(free_port); inst $P > $T/strata/p.json; mock $P 0
pids=(); fail=0
# Each run's exit code goes to its own file: since card k47 `profile` names the cause on stderr, so
# the failure is counted by the exit code, not by one message.
for k in $(seq 1 $N); do ( $BIN profile strata > $T/par.$k 2>&1; echo $? > $T/par.$k.rc ) & pids+=($!); done
wait $pids
for k in $(seq 1 $N); do [[ $(<$T/par.$k.rc) == 0 ]] || fail=$((fail+1)); done
echo "| $N runs at the same time on one mock | $N | $fail | - |"

# The instance file is rewritten in place (open with O_TRUNC, then write) while the runs read it.
body=$(inst $P)
( while :; do print -r -- "$body" > $T/strata/p.json; done ) & W=$!
run "instance file rewritten in place during the runs" $N
codes "instance file rewritten in place during the runs" $N
kill $W; wait $W 2>/dev/null

# Same, but each rewrite goes to a temporary file in the folder and is renamed over the old one.
( while :; do print -r -- "$body" > $T/strata/.p.tmp; mv -f $T/strata/.p.tmp $T/strata/p.json; done ) & W=$!
run "instance file replaced by rename during the runs" $N
kill $W; wait $W 2>/dev/null
kill $MOCK; wait $MOCK 2>/dev/null
exit 0
