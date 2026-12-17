#!/bin/zsh
# Card k42 run: option order and repetition of --settings / --mcp-config, and
# `claude mcp remove` on a leftover console-credit entry.
# Usage: zsh tests/probe_cli_options.sh <work dir that does not exist yet>
# Everything runs under <work dir> (CLAUDE_CONFIG_DIR) against tests/mock_cred_origin.py.
# Exit code = number of FAIL rows.
setopt no_unset pipe_fail
R=${0:A:h}
T=${1:?work dir}
[[ -e $T ]] && { echo "exists: $T" >&2; exit 64; }
mkdir -p $T/claude $T/cwd
T=${T:A}
P=$(python3 -I -c 'import socket;s=socket.socket();s.bind(("127.0.0.1",0));print(s.getsockname()[1])')
K=k42-options-$RANDOM
printf 'K\t%s\n' $K > $T/keys.tsv
python3 -I $R/mock_cred_origin.py $P B $T/keys.tsv $T/mock.log &
M=$!
trap "kill $M" EXIT
python3 -I $R/wait_port.py $P || exit 1
for v in ${(k)parameters[(I)ANTHROPIC_*|CLAUDE*]}; do unset $v; done
export CLAUDE_CONFIG_DIR=$T/claude DISABLE_AUTOUPDATER=1 CLAUDE_CODE_DISABLE_NONESSENTIAL_TRAFFIC=1
print -r -- '{"env":{"ANTHROPIC_BASE_URL":"http://127.0.0.1:'$P'","ANTHROPIC_AUTH_TOKEN":"'$K'"}}' > $T/p.json
print -r -- '{"mcpServers":{}}' > $T/m.json
cd $T/cwd
fails=0

# row <name> <expected exit> <expected POST /v1/messages count> <claude args...>
row() {
  local name=$1 want_rc=$2 want_n=$3 rc n
  shift 3
  : > $T/mock.log
  claude "$@" < /dev/null > $T/out.txt 2>&1
  rc=$?
  n=$(grep -c 'POST /v1/messages' $T/mock.log)
  if (( rc == want_rc && n == want_n )); then echo "PASS  $name: exit $rc, requests $n"
  else
    echo "FAIL  $name: exit $rc (want $want_rc), requests $n (want $want_n)"
    head -3 $T/out.txt | cut -c1-200
    (( fails++ ))
  fi
}

M1=(--model mock-model -p)
row "prompt right after --mcp-config <file>"  1 0 --settings $T/p.json $M1 --mcp-config $T/m.json "say hi"
row "--mcp-config before --settings"          0 1 --mcp-config $T/m.json --settings $T/p.json $M1 "say hi"
row "--mcp-config=<file>"                     0 1 --settings $T/p.json --mcp-config=$T/m.json "say hi" $M1
row "second --settings replaces the first"    1 0 --settings $T/p.json --settings '{"env":{"ANTHROPIC_MODEL":"x"}}' $M1 "say hi"
row "options before 'mcp list'"               0 0 --mcp-config $T/m.json --settings $T/p.json mcp list
row "options before 'agents --json'"          0 0 --mcp-config $T/m.json --settings $T/p.json agents --json
print -r -- '{"mcpServers":{"console-credit":{"command":"true","args":["mcp-server"]},"mine":{"command":"true"}}}' > $T/claude/.claude.json
row "mcp remove console-credit"               0 0 mcp remove console-credit -s user
left=$(python3 -I -c 'import json,sys;print(*json.load(open(sys.argv[1]))["mcpServers"])' $T/claude/.claude.json)
if [[ $left == mine ]]; then echo "PASS  servers left: $left"; else echo "FAIL  servers left: $left"; (( fails++ )); fi
row "mcp remove, entry absent"                1 0 mcp remove console-credit -s user
claude --version
exit $fails
