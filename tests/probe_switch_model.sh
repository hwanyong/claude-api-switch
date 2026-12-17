#!/bin/zsh
# Card k54 run: the model `switch <kind>` reports against the model a session started by `run <kind>`
# asks the mock for (tests/mock_cred_origin.py with MOCK_LOG_MODEL=1), one real `claude -p` per kind.
# usage: zsh tests/probe_switch_model.sh <claude-switch binary> <label> <empty work folder>
# Every claude-switch and Claude Code folder is under the work folder; nothing real is written or asked.
BIN=$1 LABEL=$2 T=$3
REPO=${0:A:h:h}
[[ -x $BIN && -n $T && ( ! -e $T || -z "$(ls -A $T)" ) ]] || { echo "usage: $0 <binary> <label> <empty work folder>" >&2; exit 2; }
mkdir -p $T/claude $T/app $T/omlx $T/codex $T/strata $T/out
P=$(python3 -I -c 'import socket;s=socket.socket();s.bind(("127.0.0.1",0));print(s.getsockname()[1])')
KEY=k54-$(python3 -I -c 'import secrets;print(secrets.token_hex(12))')
printf 'K\t%s\n' $KEY > $T/keys.tsv
print -r -- '{"ClaudeAPISwitch.console":"kc-unused"}' > $T/kc
MOCK_LOG_MODEL=1 python3 -I $REPO/tests/mock_cred_origin.py $P M $T/keys.tsv $T/mock.log & MP=$!
trap "kill $MP 2>/dev/null" EXIT
python3 -I $REPO/tests/wait_port.py $P || exit 1
B=http://127.0.0.1:$P
export CLAUDE_CONFIG_DIR=$T/claude CLAUDE_SWITCH_APPSUPPORT_DIR=$T/app CLAUDE_SWITCH_OMLX_HOME=$T/omlx \
  CODEX_HOME=$T/codex CLAUDE_SWITCH_STRATA_INSTANCES=$T/strata CLAUDE_SWITCH_KEYCHAIN_FILE=$T/kc \
  CLAUDE_SWITCH_CONSOLE_BASE=$B CLAUDE_CODE_DISABLE_NONESSENTIAL_TRAFFIC=1 DISABLE_AUTOUPDATER=1
echo "## $LABEL"
compare() {  # compare <kind>: switch's notice and the models of the session's /v1/messages requests
  local kind=$1
  $BIN switch $kind > $T/out/$kind.switch 2> $T/out/$kind.switch.err; local rc1=$?
  : > $T/mock.log
  (cd $T && timeout 90 $BIN run $kind -- -p "say hi" < /dev/null > $T/out/$kind.run 2> $T/out/$kind.run.err); local rc2=$?
  echo "### $kind: switch exit $rc1, run exit $rc2"
  echo "  switch says: $(head -1 $T/out/$kind.switch)"
  echo "  session requested: $(grep ' POST /v1/messages' $T/mock.log | sed 's/.* model=//' | sort | uniq -c | tr '\n' ';')"
}
print -r -- '{"server":{"port":'$P'},"auth":{"api_key":"'$KEY'"},"claude_code":{"opus_model":"Qwen4-35B-A3B-oQ8e-mtp","sonnet_model":"Qwen4-35B-A3B-oQ4e-mtp","haiku_model":"Qwen4-35B-A3B-oQ4e-mtp"}}' > $T/omlx/settings.json
compare omlx
for tier in opus sonnet haiku; do  # a session reaches each tier's model through its alias (`--model <tier>`)
  : > $T/mock.log
  (cd $T && timeout 90 $BIN run omlx -- --model $tier -p "say hi" < /dev/null > $T/out/omlx.$tier.run 2> $T/out/omlx.$tier.run.err)
  echo "  session with --model $tier requested: $(grep ' POST /v1/messages' $T/mock.log | sed 's/.* model=//' | sort | uniq -c | tr '\n' ';')"
done
$BIN custom set --base $B --token $KEY --model mock-model > /dev/null 2>&1
compare custom
print -r -- '{"host":"127.0.0.1","port":'$P',"api_key":"'$KEY'","model_name":"mock-model"}' > $T/strata/p1.json
compare strata
rm $T/strata/p1.json
$BIN console set --key $KEY --model mock-model > /dev/null 2>&1
compare console
