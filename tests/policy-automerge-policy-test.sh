#!/bin/sh
# platform: host-agnostic
# spec: scripts/policy/rules/renovate.sh -- defaults come from the source-bound shared preset and cannot be silently weakened in scoped overrides.
set -eu
here=$(CDPATH='' cd "$(dirname "$0")/.." && pwd -P)
. "$here/tests/lib/policy_fixture.sh"
w=$(mktemp -d "${TMPDIR:-/tmp}/policy-renovate-automerge.XXXXXX");trap 'rm -rf "$w"' EXIT
policy_fixture "$w/product";r=$w/product
mkdir -p "$r/.github" "$r/scripts"
printf '%s\n' '{"$schema":"https://docs.renovatebot.com/renovate-schema.json","extends":["github>Mavergreen/shipyard"]}' > "$r/.github/renovate.json"
cp "$here/scripts/renovate.pin" "$r/scripts/renovate.pin"
run() {
 want=$1;expected=$2
 git -C "$r" add -A
 rc=0;sh "$here/scripts/policy-check.sh" --root "$r" --format records > "$w/report" 2> "$w/error" || rc=$?
 if [ "$rc" != "$want" ] || ! awk -F '\t' -v expected="$expected" '
  $1=="result" && $2=="automerge-policy" {n++;if($3==expected && $4=="default.json")matches++}
  END{exit n!=1 || matches!=1}
 ' "$w/report";then
  awk -F '\t' '$1=="result" && ($2=="automerge-policy" || $3~/^(fail|blocked)$/)' "$w/report"
  cat "$w/error";echo "FAIL: automerge-policy expected $expected ($want), got gate status $rc";exit 1
 fi
}
preset() { printf '%s\n' "$1" > "$r/default.json"; }
preset '{"automerge":true,"ignoreTests":false,"extends":["config:recommended"]}'
run 0 pass
preset '{"automerge":"true","ignoreTests":false,"extends":["config:recommended"]}'
run 1 fail
preset '{"automerge":true,"ignoreTests":true,"extends":["config:recommended"]}'
run 1 fail
preset '{"automerge":true,"ignoreTests":false,"extends":["config:recommended"],"packageRules":[{"matchUpdateTypes":["major"],"automerge":false}]}'
run 1 fail
preset '{"automerge":true,"ignoreTests":false,"extends":["config:recommended"],"major":{"ignoreTests":true}}'
run 1 fail
preset '{"automerge":true,"ignoreTests":false,"extends":["config:recommended"],"packageRules":[{"matchUpdateTypes":["major"],"description":"Documentation mentioning automerge and ignoreTests"}]}'
run 0 pass
# spec: scripts/check-family-conventions.sh -- merely having an untracked
#       validation pin in a consumer does not opt it into exporter policy.
git -C "$r" rm -f --cached scripts/renovate.pin >/dev/null
preset '{"automerge":true,"ignoreTests":true,"extends":["config:recommended"]}'
(cd "$r" && sh "$here/scripts/check-family-conventions.sh") > "$w/ordinary" 2>&1 ||
  { cat "$w/ordinary"; echo 'FAIL: untracked exporter pin changed ordinary consumer behavior'; exit 1; }
printf 'PASS: policy-automerge-policy\n'
