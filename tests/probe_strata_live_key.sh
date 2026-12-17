#!/bin/zsh
# Card k51 run: which instance file's key `backend-key strata --for <base URL>` prints when several
# files name one port (a file left by an engine that did not unload), how long it takes, and which
# key `run strata -- -p` sends. The engine is tests/mock_cred_origin.py with MOCK_MODELS_KEYED=1
# (GET /v1/models and POST /v1/messages need the LIVE key); the hung engine is
# tests/mock_strata_models.py. CLAUDE_SWITCH_STRATA_INSTANCES and every claude-switch and Claude Code
# folder are under the work folder, so the real ~/.strata is not read and no request goes to a real
# Strata. No key value is printed: stdout is compared with the key file by cmp, and the mock log
# holds key names.
# usage: zsh tests/probe_strata_live_key.sh <claude-switch binary> <label> <empty work folder> [runs]
BIN=$1 LABEL=$2 T=$3 N=${4:-5}
REPO=${0:A:h:h}
[[ -x $BIN && -n $T && ( ! -e $T || -z "$(ls -A $T)" ) ]] || { echo "usage: $0 <binary> <label> <empty work folder> [runs]" >&2; exit 2; }
mkdir -p $T/claude $T/app $T/omlx $T/codex $T/out
zmodload zsh/datetime
free_port() { python3 -I -c 'import socket;s=socket.socket();s.bind(("127.0.0.1",0));print(s.getsockname()[1])'; }
LIVE=k51-LIVE-$(python3 -I -c 'import secrets;print(secrets.token_hex(12))')
STALE=k51-STALE-$(python3 -I -c 'import secrets;print(secrets.token_hex(12))')
print -r -- $LIVE > $T/live.key
print -r -- $STALE > $T/stale.key
printf 'LIVE\t%s\n' $LIVE > $T/keys.tsv
print -r -- '{"ClaudeAPISwitch.console":"kc-unused"}' > $T/kc
export CLAUDE_CONFIG_DIR=$T/claude CLAUDE_SWITCH_APPSUPPORT_DIR=$T/app CLAUDE_SWITCH_OMLX_HOME=$T/omlx \
  CODEX_HOME=$T/codex CLAUDE_SWITCH_KEYCHAIN_FILE=$T/kc CLAUDE_CODE_DISABLE_NONESSENTIAL_TRAFFIC=1 DISABLE_AUTOUPDATER=1
P=$(free_port) PC=$(free_port)   # PC: nothing listens (connection refused)
PH=$(free_port)                  # PH: the hung engine
URL=http://127.0.0.1:$P
MOCKS=()
trap 'kill $MOCKS 2>/dev/null' EXIT
MOCK_MODELS_KEYED=1 python3 -I $REPO/tests/mock_cred_origin.py $P A $T/keys.tsv $T/mock.log & MOCKS+=($!)
python3 -I $REPO/tests/mock_strata_models.py $PH 60000 $T/hung.log 2> $T/hung.err & MOCKS+=($!)
python3 -I $REPO/tests/wait_port.py $P $PH || exit 1

body() {  # body <port> <key>
  print -r -- '{"host":"127.0.0.1","port":'$1',"api_key":"'$2'","model_name":"mock-model"}'
}
files() {  # files <port> <name:key file> ...: a fresh instance folder
  local port=$1; shift; rm -rf $T/strata; mkdir -p $T/strata
  local f; for f in "$@"; do body $port "$(<${f#*:})" > $T/strata/${f%%:*}.json; done
  export CLAUDE_SWITCH_STRATA_INSTANCES=$T/strata
}
which_key() {  # which_key <stdout file>: LIVE, STALE or other, by cmp against the key files
  if cmp -s $1 $T/live.key; then echo LIVE; elif cmp -s $1 $T/stale.key; then echo STALE; else echo "other($(wc -c < $1 | tr -d ' ') bytes)"; fi
}
key_rows() {  # key_rows <case> <port>: N runs of backend-key
  local i k; local -A seen
  for i in $(seq 1 $N); do
    $BIN backend-key strata --for http://127.0.0.1:$2 > $T/out/k.out 2> $T/out/k.err; k="exit $?, $(which_key $T/out/k.out)"
    seen[$k]=$(( ${seen[$k]:-0} + 1 ))
  done
  local out=""; for k v in ${(kv)seen}; do out+="$k x$v; "; done
  echo "| $1 | $out|"
}
time_rows() {  # time_rows <case> <port> <runs>: backend-key wall time, ms
  local i t0 ts=() ; for i in $(seq 1 $3); do
    t0=$EPOCHREALTIME; $BIN backend-key strata --for http://127.0.0.1:$2 > /dev/null 2>&1
    ts+=($(( (EPOCHREALTIME - t0) * 1000 )))
  done
  printf '| %s | %s | %.0f | %.0f |\n' $1 $3 ${${(on)ts}[1]} ${${(on)ts}[-1]}
}
cost_rows() {  # cost_rows <case> <port> <runs>: `local command strata` = one discoverStrata, ms (what a probe adds)
  local i t0 ts=() ; for i in $(seq 1 $3); do
    t0=$EPOCHREALTIME; $BIN local command strata --format json > /dev/null 2>&1
    ts+=($(( (EPOCHREALTIME - t0) * 1000 )))
  done
  printf '| %s | %s | %.0f | %.0f |\n' $1 $3 ${${(on)ts}[1]} ${${(on)ts}[-1]}
}

echo "## $LABEL"
echo "### backend-key strata: which key (exit code, key by cmp against the key files)"
echo "| case | result |"; echo "|---|---|"
files $P 6fc95ef9:$T/stale.key 77b3c05e:$T/live.key;  key_rows "stale file 6fc95ef9, live file 77b3c05e" $P
files $P 6fc95ef9:$T/live.key  77b3c05e:$T/stale.key; key_rows "live file 6fc95ef9, stale file 77b3c05e" $P
files $P 6fc95ef9:$T/live.key;                         key_rows "one file (live)" $P
files $P 6fc95ef9:$T/stale.key;                        key_rows "one file (stale key)" $P
files $P 6fc95ef9:$T/stale.key 77b3c05e:$T/stale.key; key_rows "two files, neither live" $P
files $PC 6fc95ef9:$T/stale.key 77b3c05e:$T/live.key; key_rows "two files, nothing listens on the port" $PC
echo
echo "### backend-key strata: wall time (ms)"
echo "| case | runs | min | max |"; echo "|---|---|---|---|"
files $P 6fc95ef9:$T/live.key;                         time_rows "one file, live engine" $P $N
files $P 6fc95ef9:$T/stale.key 77b3c05e:$T/live.key;  time_rows "two files, live second" $P $N
files $P 6fc95ef9:$T/live.key 77b3c05e:$T/stale.key;  time_rows "two files, live first" $P $N
files $PC 6fc95ef9:$T/live.key;                        time_rows "one file, nothing listens" $PC $N
files $PC 6fc95ef9:$T/stale.key 77b3c05e:$T/live.key; time_rows "two files, nothing listens" $PC $N
files $PH 6fc95ef9:$T/live.key;                        time_rows "one file, engine does not answer" $PH 2
files $PH 6fc95ef9:$T/stale.key 77b3c05e:$T/live.key; time_rows "two files, engine does not answer" $PH 2
echo
echo "### cost of one request round by discoverStrata (local command strata), ms: what a probe on one file would add"
echo "| case | runs | min | max |"; echo "|---|---|---|---|"
files $P 6fc95ef9:$T/live.key;                         cost_rows "one file, live engine" $P $N
files $PC 6fc95ef9:$T/live.key;                        cost_rows "one file, nothing listens" $PC $N
files $PH 6fc95ef9:$T/live.key;                        cost_rows "one file, engine does not answer" $PH 2
echo
echo "### run strata -- -p: key names the mock saw on POST /v1/messages"
files $P 6fc95ef9:$T/stale.key 77b3c05e:$T/live.key
: > $T/mock.log
(cd $T && timeout 60 $BIN run strata -- -p "say hi" < /dev/null > $T/out/run.out 2> $T/out/run.err); echo "run exit $?, stdout: $(head -c 60 $T/out/run.out | tr '\n' ' ')"
grep -E ' POST /v1/messages' $T/mock.log | awk '{print $1": "$4" "$5}' | sort | uniq -c
[[ -s $T/mock.log ]] || echo "(no request)"
echo "key values in run stdout, run stderr, mock log (grep -c -F -f): $(cat $T/out/run.out $T/out/run.err $T/mock.log | grep -c -F -f $T/live.key -f $T/stale.key)"
