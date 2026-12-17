#!/bin/zsh
# Card k42 run: when the user settings file and the --settings file both set a key, which one does
# Claude Code use? Two mocks (tests/mock_cred_origin.py) on 127.0.0.1, one real `claude -p` per row.
# usage: zsh tests/probe_settings_precedence.sh <empty work folder>
# CLAUDE_CONFIG_DIR is in the work folder. Mock A is the address of the user settings, mock B the
# address of the --settings file. Prints server names, header names and key names, never a key value.
# Each row states the expected result and prints PASS or FAIL; the exit code is the number of FAIL rows.
T=$1
REPO=${0:A:h:h}
[[ -n $T && ( ! -e $T || -z "$(ls -A $T)" ) ]] || { echo "usage: $0 <empty work folder>" >&2; exit 2; }
mkdir -p $T/claude $T/out $T/cwd
T=${T:A}
read PA PB <<< "$(python3 -I -c 'import socket
s=[socket.socket() for _ in range(2)]
[x.bind(("127.0.0.1",0)) for x in s]
print(*[x.getsockname()[1] for x in s])')"
rnd() { python3 -I -c 'import secrets;print(secrets.token_hex(12))'; }
for k in UTOK UHELP PTOK PHELP SHTOK; do typeset $k=k42-$k-$(rnd); printf '%s\t%s\n' $k ${(P)k} >> $T/keys.tsv; done
cut -f2 $T/keys.tsv > $T/keys.only
for k in UHELP PHELP; do printf '#!/bin/sh\necho %s\n' ${(P)k} > $T/$k.sh; chmod 700 $T/$k.sh; done
A=http://127.0.0.1:$PA B=http://127.0.0.1:$PB
python3 -I $REPO/tests/mock_cred_origin.py $PA A $T/keys.tsv $T/mock.log & MA=$!
python3 -I $REPO/tests/mock_cred_origin.py $PB B $T/keys.tsv $T/mock.log & MB=$!
trap "kill $MA $MB 2>/dev/null" EXIT
python3 -I $REPO/tests/wait_port.py $PA $PB || exit 1
# The shell that runs this script may carry a gateway or a credential of its own.
for v in ${(k)parameters[(I)ANTHROPIC_*|CLAUDE_CODE_*|CLAUDECODE]}; do unset $v; done
export CLAUDE_CONFIG_DIR=$T/claude CLAUDE_CODE_DISABLE_NONESSENTIAL_TRAFFIC=1 DISABLE_AUTOUPDATER=1
FAILS=0 n=0
row() {  # row <label> <expected> <user settings JSON> <--settings JSON or -> [NAME=value for the claude process]
  local label=$1 want=$2 user=$3 prof=$4; shift 4
  n=$((n+1))
  print -r -- $user > $T/claude/settings.json; chmod 600 $T/claude/settings.json
  local -a args=()
  [[ $prof != - ]] && { print -r -- $prof > $T/p$n.json; chmod 600 $T/p$n.json; args=(--settings $T/p$n.json); }
  : > $T/mock.log
  (cd $T/cwd && env "$@" timeout 60 claude $args --model mock-model -p "say hi" < /dev/null > $T/out/$n.out 2> $T/out/$n.err)
  local rc=$?
  local got=$(grep ' POST /v1/messages' $T/mock.log | grep -v count_tokens | awk '{print $1" "$4" "$5}' | sort -u | paste -sd'|' -)
  local res=PASS; [[ ${got:-no request} == $want ]] || { res=FAIL; FAILS=$((FAILS+1)); }
  echo "$res $n. $label"
  echo "      exit $rc, request: ${got:-no request}"
  [[ $res == FAIL ]] && echo "      expected: $want"
  return 0
}
UT='"ANTHROPIC_AUTH_TOKEN":"'$UTOK'"' PT='"ANTHROPIC_AUTH_TOKEN":"'$PTOK'"'
UB='"ANTHROPIC_BASE_URL":"'$A'"' PB_='"ANTHROPIC_BASE_URL":"'$B'"'
UH='"apiKeyHelper":"'$T/UHELP.sh'"' PH='"apiKeyHelper":"'$T/PHELP.sh'"'
E='"ANTHROPIC_AUTH_TOKEN":"","ANTHROPIC_API_KEY":""'

echo "claude $(claude --version)"
row "user env only" "A x-api-key=none authorization=UTOK" "{\"env\":{$UB,$UT}}" -
row "env in both files" "B x-api-key=none authorization=PTOK" "{\"env\":{$UB,$UT}}" "{\"env\":{$PB_,$PT}}"
row "--settings sets only the base URL: the user token goes to the --settings address" \
  "B x-api-key=none authorization=UTOK" "{\"env\":{$UB,$UT}}" "{\"env\":{$PB_}}"
row "apiKeyHelper in both files" "B x-api-key=PHELP authorization=PHELP" "{$UH,\"env\":{$UB}}" "{$PH,\"env\":{$PB_}}"
row "user token, --settings helper without empty values: both go to the --settings address" \
  "B x-api-key=PHELP authorization=UTOK" "{\"env\":{$UB,$UT}}" "{$PH,\"env\":{$PB_}}"
row "user token, --settings helper with empty token values" \
  "B x-api-key=PHELP authorization=PHELP" "{\"env\":{$UB,$UT}}" "{$PH,\"env\":{$PB_,$E}}"
row "user helper, --settings token and apiKeyHelper empty" \
  "B x-api-key=none authorization=PTOK" "{$UH,\"env\":{$UB}}" "{\"apiKeyHelper\":\"\",\"env\":{$PB_,$PT}}"
row "no managed key in the user file (after migration), --settings helper" \
  "B x-api-key=PHELP authorization=PHELP" "{}" "{$PH,\"env\":{$PB_}}"
row "shell ANTHROPIC_BASE_URL and token, --settings env" "B x-api-key=none authorization=PTOK" \
  "{}" "{\"env\":{$PB_,$PT}}" ANTHROPIC_BASE_URL=$A ANTHROPIC_AUTH_TOKEN=$SHTOK
row "shell token, --settings helper with empty token values" "B x-api-key=PHELP authorization=PHELP" \
  "{}" "{$PH,\"env\":{$PB_,$E}}" ANTHROPIC_AUTH_TOKEN=$SHTOK

echo "lines with a test key in the outputs and the mock log: $(cat $T/out/* $T/mock.log | grep -c -F -f $T/keys.only)"
echo "FAIL rows: $FAILS"
exit $FAILS
