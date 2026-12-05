#!/bin/sh
# platform: host-agnostic
# spec: scripts/policy/rules/renovate.sh -- refuse unexplained automerge overrides and require source evidence for bypassing checks.
set -eu
here=$(CDPATH='' cd "$(dirname "$0")/.." && pwd -P)
. "$here/tests/lib/policy_fixture.sh"
w=$(mktemp -d "${TMPDIR:-/tmp}/policy-automerge-exception.XXXXXX");trap 'rm -rf "$w"' EXIT
policy_fixture "$w/product";r=$w/product
mkdir -p "$r/.github"
set_config() {
 printf '{"$schema":"https://docs.renovatebot.com/renovate-schema.json","extends":["github>Mavergreen/shipyard"]%s}\n' "$1" > "$r/.github/renovate.json"
 git -C "$r" add -A
}
run() {
 want=$1;expected=$2
 rc=0;sh "$here/scripts/policy-check.sh" --root "$r" --format records > "$w/report" 2> "$w/error" || rc=$?
 if [ "$rc" != "$want" ] || ! awk -F '\t' -v want="$expected" '
  $1=="result" && $2=="automerge-exception" {n++;if($3==want && $4==".github/renovate.json")matched++}
  END{exit n!=1 || matched!=1}
 ' "$w/report";then
  awk -F '\t' '$1=="result" && ($2=="automerge-exception" || $3~/^(blocked|fail)$/)' "$w/report"
  cat "$w/error";printf 'FAIL: expected %s and exit %s, got %s\n' "$expected" "$want" "$rc";exit 1
 fi
}
set_config ',"packageRules":[{"matchDepNames":["acme/swift"],"automerge":false}]'
run 1 fail
set_config ',"packageRules":[{"matchDepNames":["acme/swift"],"automerge":false,"description":" \t\n "}]'
run 1 fail
set_config ',"packageRules":[{"matchDepNames":["acme/swift"],"automerge":false,"description":"A minor bump compiles with the wrong LLVM branch before both pins move."}]'
run 0 pass
set_config ',"packageRules":[{"automerge":false,"description":"A minor bump needs the matching LLVM branch."}]'
run 1 fail
set_config ',"packageRules":[{"description":"Text containing automerge:false and ignoreTests:true."}]'
run 0 pass
set_config ',"ignoreTests":true'
run 0 pass
mkdir -p "$r/.github/workflows"
cat > "$r/.github/workflows/ci.yml" <<'YAML'
on: pull_request
jobs:
  build:
    runs-on: ubuntu-latest
    steps:
      - run: cmake --build package
YAML
git -C "$r" add .github/workflows/ci.yml
run 2 blocked
printf 'PASS: policy-automerge-exception\n'
