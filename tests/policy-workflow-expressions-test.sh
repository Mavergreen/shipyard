#!/bin/sh
# platform: host-agnostic
# spec: scripts/policy/workflow/expressions.sh -- typed conditions, boolean coercion and status calls cannot degrade to string matching.
set -eu
here=$(CDPATH='' cd "$(dirname "$0")/.." && pwd)
w=$(mktemp -d "${TMPDIR:-/tmp}/workflow-expressions.XXXXXX");trap 'rm -rf "$w"' EXIT
S=$here/scripts/policy/workflow/expressions.sh
cat > "$w/context" <<'JSON'
{"github":{"event_name":"pull_request","ref":"refs/pull/12/merge","event":{"pull_request":{"head":{"repo":{"fork":true}}}}},"inputs":{"publish":false,"MixedCase":"retained"},"needs":{"build":{"result":"success","outputs":{"publish":"yes"}},"test":{"result":"skipped"}},"status":{"success":false,"failure":false,"cancelled":false}}
JSON
check() {
 expr=$1;type=$2;want=$3
 printf '%s\n' "$expr" > "$w/expression"
 sh "$S" --expression "$w/expression" --context "$w/context" --out "$w/result"
 awk -F '\t' -v type="$type" -v want="$want" '$1=="value" && $2==type && $3==want {ok=1} $1=="end" {end=1} END {exit !(ok && end)}' "$w/result" || { echo "FAIL: expression $expr";cat "$w/result";exit 1; }
 rm "$w/result"
}
check "github.event_name == 'PULL_REQUEST' && github.event.pull_request.head.repo.fork" boolean true
check "!github.event.pull_request.head.repo.fork || inputs.publish" boolean false
check "needs.build.outputs.publish == 'yes' && (needs.test.result == 'success' || needs.test.result == 'skipped')" boolean true
check "false || 'build'" string build
check "'0' && 'yes' || 'no'" string yes
check "0 && 'yes' || 'no'" string no
check "'' == false" boolean true
check "null == 0" boolean true
check "'12' == 12" boolean true
check "' 12 ' == 12" boolean true
check "'012' == 12" boolean true
check "'+12' == 12" boolean true
check "'0xff' == 255" boolean true
check "'0o10' == 8" boolean true
check "'12' == '012'" boolean false
check "'not a number' == 0" boolean false
check "always() && !cancelled() && !success() && !failure()" boolean true
check "startsWith(github.ref, 'refs/PULL/')" boolean true
check "contains(needs.*.result, 'skipped')" boolean true
check "needs.*.result == needs.*.result" boolean false
check "join(needs.*.result, ',')" string success,skipped
check "format('release-{0}-{1}', github.event_name, needs.build.outputs.publish)" string release-pull_request-yes
check "needs['build'].outputs['publish']" string yes
check "needs.build.outputs.absent == ''" boolean true
check "toJSON(inputs.MixedCase)" string '"retained"'
check "toJSON(inputs)" string '{%0A  "publish": false,%0A  "MixedCase": "retained"%0A}'
check "toJSON(inputs.publish)" string false
check "fromJSON('true')" boolean true
check "fromJSON('false')" boolean false
check "fromJSON('3')" number 3
check "fromJSON('null')" null null
check "fromJSON('[true,false]')[1]" boolean false
check "fromJSON('{\"present\":true}').present" boolean true
check "fromJSON(toJSON(inputs)).publish" boolean false
check "fromJSON('true') && fromJSON('true')" boolean true
check "fromJSON('{\"nested\":[{\"ok\":true}]}').nested[0].ok" boolean true

check "toJSON(needs.build.outputs)" string '{%0A  "publish": "yes"%0A}'
for expr in "format('{0}', needs.*.result)" 'unknownFunction()'  'undeclared.producer == true' "github.ref == 'unterminated" 'true trailing' 'success(1)' 'hashFiles('"'**/*.pin'"')';do
 printf '%s\n' "$expr" > "$w/expression";rc=0
 sh "$S" --expression "$w/expression" --context "$w/context" --out "$w/no" > "$w/out" 2> "$w/error" || rc=$?
 [ "$rc" = 2 ] && [ ! -e "$w/no" ] || { echo "FAIL: unsupported expression accepted: $expr";exit 1; }
done
for payload in '' 'true trailing' '01' '{"a":1,"a":2}' '{"a":1,"A":2}' '"\u0000"' '"\uD800"' '[true,]' '{"a":}';do
 printf "fromJSON('%s')\n" "$payload" > "$w/expression";rc=0
 sh "$S" --expression "$w/expression" --context "$w/context" --out "$w/no" > "$w/out" 2> "$w/error" || rc=$?
 [ "$rc" = 2 ] && [ ! -e "$w/no" ] || { echo 'FAIL: invalid or ambiguous JSON value published';exit 1; }
done
printf 'PASS: policy-workflow-expressions\n'
