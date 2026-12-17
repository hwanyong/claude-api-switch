#!/bin/zsh
# Card k55 run: how long `local command strata` (one discoverStrata) and `backend-key strata --for <URL>`
# (one or two instance files) take when the engine answers, answers 401, does not answer (accepts the
# connection, sends nothing), or nothing listens; and whether fetchModels still reaches the second
# header (Bearer) when the engine answers 401 to the first (x-api-key). Mocks only:
# tests/mock_cred_origin.py (MOCK_MODELS_KEYED=1, and MOCK_MODELS_BEARER_ONLY=1 for the second engine)
# and tests/mock_strata_models.py. CLAUDE_SWITCH_STRATA_INSTANCES and every claude-switch folder are
# under the work folder, so the real ~/.strata is not read. No key value is printed.
# usage: zsh tests/probe_models_timeout.sh <claude-switch binary> <label> <empty work folder> [runs]
BIN=$1 LABEL=$2 T=$3 N=${4:-3}
REPO=${0:A:h:h}
[[ -x $BIN && -n $T && ( ! -e $T || -z "$(ls -A $T)" ) ]] || { echo "usage: $0 <binary> <label> <empty work folder> [runs]" >&2; exit 2; }
mkdir -p $T/claude $T/app $T/omlx $T/codex $T/out
zmodload zsh/datetime
free_port() { python3 -I -c 'import socket;s=socket.socket();s.bind(("127.0.0.1",0));print(s.getsockname()[1])'; }
LIVE=k55-LIVE-$(python3 -I -c 'import secrets;print(secrets.token_hex(12))')
STALE=k55-STALE-$(python3 -I -c 'import secrets;print(secrets.token_hex(12))')
print -r -- $LIVE > $T/live.key
print -r -- $STALE > $T/stale.key
printf 'LIVE\t%s\n' $LIVE > $T/keys.tsv
print -r -- '{"ClaudeAPISwitch.console":"kc-unused"}' > $T/kc
export CLAUDE_CONFIG_DIR=$T/claude CLAUDE_SWITCH_APPSUPPORT_DIR=$T/app CLAUDE_SWITCH_OMLX_HOME=$T/omlx \
  CODEX_HOME=$T/codex CLAUDE_SWITCH_KEYCHAIN_FILE=$T/kc CLAUDE_CODE_DISABLE_NONESSENTIAL_TRAFFIC=1 DISABLE_AUTOUPDATER=1
PN=$(free_port) PB=$(free_port) PC=$(free_port) PH=$(free_port)  # PN normal, PB Bearer only, PC closed, PH hung
MOCKS=()
trap 'kill $MOCKS 2>/dev/null' EXIT
MOCK_MODELS_KEYED=1 python3 -I $REPO/tests/mock_cred_origin.py $PN N $T/keys.tsv $T/mock-n.log & MOCKS+=($!)
MOCK_MODELS_KEYED=1 MOCK_MODELS_BEARER_ONLY=1 python3 -I $REPO/tests/mock_cred_origin.py $PB B $T/keys.tsv $T/mock-b.log & MOCKS+=($!)
python3 -I $REPO/tests/mock_strata_models.py $PH 60000 $T/hung.log 2> $T/hung.err & MOCKS+=($!)
python3 -I $REPO/tests/wait_port.py $PN $PB $PH || exit 1

files() {  # files <port> <name:key file> ...: a fresh instance folder
  local port=$1; shift; rm -rf $T/strata; mkdir -p $T/strata
  local f; for f in "$@"; do print -r -- '{"host":"127.0.0.1","port":'$port',"api_key":"'$(<${f#*:})'","model_name":"mock-model"}' > $T/strata/${f%%:*}.json; done
  export CLAUDE_SWITCH_STRATA_INSTANCES=$T/strata
}
rows() {  # rows <case> <port> <runs> <command words...>: wall time ms and exit codes of the command
  local c=$1 port=$2 n=$3; shift 3
  local i t0 ts=() codes=()
  for i in $(seq 1 $n); do
    t0=$EPOCHREALTIME; $BIN "$@" > $T/out/o.out 2> $T/out/o.err; codes+=($?)
    ts+=($(( (EPOCHREALTIME - t0) * 1000 )))
  done
  printf '| %s | %s | %s | %.0f | %.0f | %s |\n' $c "${(j: :)@[1,2]}" ${(j:,:)${(u)codes}} ${${(on)ts}[1]} ${${(on)ts}[-1]} "$(head -c 70 $T/out/o.out | tr '\n' ' ' | sed 's/k55-[A-Z]*-[0-9a-f]*/<key>/g')"
}
echo "## $LABEL"
echo "| engine | command | exit codes | min ms | max ms | first stdout |"; echo "|---|---|---|---|---|---|"
files $PN 6fc95ef9:$T/live.key;                        rows "answers, live key, one file" $PN $N local command strata
files $PN 6fc95ef9:$T/stale.key;                       rows "answers 401 (stale key), one file" $PN $N local command strata
files $PC 6fc95ef9:$T/live.key;                        rows "nothing listens, one file" $PC $N local command strata
files $PH 6fc95ef9:$T/live.key;                        rows "does not answer, one file" $PH 1 local command strata
files $PN 6fc95ef9:$T/live.key;                        rows "answers, live key, one file" $PN $N backend-key strata --for http://127.0.0.1:$PN
files $PN 6fc95ef9:$T/stale.key 77b3c05e:$T/live.key;  rows "answers, stale then live file" $PN $N backend-key strata --for http://127.0.0.1:$PN
files $PN 6fc95ef9:$T/stale.key;                       rows "answers 401 (stale key), one file" $PN $N backend-key strata --for http://127.0.0.1:$PN
files $PC 6fc95ef9:$T/live.key;                        rows "nothing listens, one file" $PC $N backend-key strata --for http://127.0.0.1:$PC
files $PH 6fc95ef9:$T/live.key;                        rows "does not answer, one file" $PH 1 backend-key strata --for http://127.0.0.1:$PH
files $PH 6fc95ef9:$T/stale.key 77b3c05e:$T/live.key;  rows "does not answer, two files" $PH 1 backend-key strata --for http://127.0.0.1:$PH
echo
echo "### 401 on x-api-key, 200 on Bearer (second header): models listed?"
files $PB 6fc95ef9:$T/live.key
: > $T/mock-b.log
$BIN local command strata --format json > $T/out/b.json 2> $T/out/b.err; echo "exit $?, mock-model in stdout: $(grep -c mock-model $T/out/b.json)"
echo "requests the mock saw (key names only):"; awk '{print $2, $3, $4, $5}' $T/mock-b.log | sort | uniq -c
echo "key values in stdout, stderr, mock logs (grep -c -F -f): $(cat $T/out/b.json $T/out/b.err $T/mock-n.log $T/mock-b.log | grep -c -F -f $T/live.key -f $T/stale.key)"
