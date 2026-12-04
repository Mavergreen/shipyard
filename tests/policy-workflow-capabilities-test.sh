#!/bin/sh
# platform: host-agnostic
# spec: scripts/policy/remote-export.sh -- actual parsed workflow uses and credential expressions derive scoped configuration requirements.
set -eu
here=$(CDPATH='' cd "$(dirname "$0")/.." && pwd)
. "$here/tests/lib/policy_fixture.sh"
w=$(mktemp -d "${TMPDIR:-/tmp}/workflow-capabilities.XXXXXX");trap 'rm -rf "$w"' EXIT
policy_fixture "$w/repo";r=$w/repo
mkdir -p "$r/.github/workflows"
cat > "$w/workflow" <<'YAML'
on: push
jobs:
  test:
    runs-on: ubuntu-latest
    steps:
      - uses: Mavergreen/mavericks-vm@v1
      - uses: actions/create-github-app-token@v3
        with:
          client-id: ${{ vars.PINS_BOT_CLIENT_ID }}
          private-key: ${{ secrets.PINS_BOT_PRIVATE_KEY }}
          permission-contents: write
      - run: sign
        env:
          KEY: ${{ secrets.SPARKLE_PRIVATE_KEY }}
YAML
run() {
 want=$1;name=$2
 git -C "$r" add .
 sh "$here/scripts/policy/snapshot.sh" --root "$r" --out "$w/$name.snapshot"
 rc=0;sh "$here/scripts/policy/workflow/model.sh" capabilities --root "$r" --snapshot "$w/$name.snapshot" --out "$w/$name.report" > "$w/out" 2> "$w/error" || rc=$?
 [ "$rc" = "$want" ] || { echo "FAIL: $name returned $rc expected $want";cat "$w/error";exit 1; }
 if [ "$want" = 2 ];then [ ! -e "$w/$name.report" ];else grep '^end' "$w/$name.report" >/dev/null;fi
}
cp "$w/workflow" "$r/.github/workflows/ci.yml"
run 0 direct
awk -F '\t' '$1=="requirement" {n++;r[$2]=$3} END{exit !(n==3 && r["github-secret-eligibility"]=="organization" && r["github-app-access"]=="mavergreen-pins-bot" && r["github-package-access"]=="mavericks-vm-images:write")}' "$w/direct.report"
cat > "$r/.github/workflows/ci.yml" <<'YAML'
# uses: Mavergreen/mavericks-vm@v1
on: push
jobs:
  pins-bot:
    runs-on: ubuntu-latest
    steps:
      - run: echo 'Mavergreen/mavericks-vm@v1 secrets.SPARKLE_PRIVATE_KEY'
YAML
run 0 comments-names-shell-text-not-uses
[ "$(awk -F '\t' '$1=="requirement" {n++} END{print n+0}' "$w/comments-names-shell-text-not-uses.report")" = 0 ]
sed 's/secrets.SPARKLE_PRIVATE_KEY/secrets[vars.KEY_NAME]/' "$w/workflow" > "$r/.github/workflows/ci.yml"
run 2 dynamic-secret-not-empty
sed 's/PINS_BOT_CLIENT_ID/OTHER_CLIENT_ID/' "$w/workflow" > "$r/.github/workflows/ci.yml"
run 2 pins-key-with-unbound-app-identity
sed 's/vars.PINS_BOT_CLIENT_ID/true || vars.PINS_BOT_CLIENT_ID/' "$w/workflow" > "$r/.github/workflows/ci.yml"
run 2 transformed-app-identity
sed 's/secrets.PINS_BOT_PRIVATE_KEY/true || secrets.PINS_BOT_PRIVATE_KEY/' "$w/workflow" > "$r/.github/workflows/ci.yml"
run 2 transformed-app-key
sed 's/on: push/on: workflow_call/' "$w/workflow" > "$r/.github/workflows/lib.yml"
printf 'on: push\njobs:\n  test:\n    runs-on: ubuntu-latest\n    steps: [{run: "true"}]\n' > "$r/.github/workflows/ci.yml"
run 0 uncalled-library-does-not-grant-owner
[ "$(awk -F '\t' '$1=="requirement" {n++} END{print n+0}' "$w/uncalled-library-does-not-grant-owner.report")" = 0 ] || { echo 'FAIL: hosted reusable library granted its owner caller credentials';exit 1; }
printf 'on: push\njobs:\n  call:\n    uses: ./.github/workflows/lib.yml\n' > "$r/.github/workflows/ci.yml"
run 0 called-local-library
sed 's/on: workflow_call/on: push/' "$r/.github/workflows/lib.yml" > "$w/not-callable"
cp "$w/not-callable" "$r/.github/workflows/lib.yml"
run 2 called-workflow-must-be-callable
sed 's/on: push/on: workflow_call/' "$w/workflow" > "$r/.github/workflows/lib.yml"
[ "$(awk -F '\t' '$1=="requirement" {n++} END{print n+0}' "$w/called-local-library.report")" = 3 ]
rm "$r/.github/workflows/lib.yml"
cp "$w/workflow" "$r/.github/workflows/ci.yml"
printf '\n    env: {KEY: "${{ secrets['\''SPARKLE_PRIVATE_KEY'\''] }}"}\n' >> "$r/.github/workflows/ci.yml"
run 0 equivalent-key-reference
cp "$w/workflow" "$r/.github/workflows/ci.yml"
git -C "$r" add .;git -C "$r" -c user.name=fixture -c user.email=fixture@example.invalid commit -qm capabilities
rev=$(git -C "$r" rev-parse HEAD)
sh "$here/scripts/policy/remote.sh" export --root "$r" --repo Mavergreen/demo --revision "$rev" > "$w/export"
if ! awk -F '\t' -v revision="$rev" '
 BEGIN {
  expected["github-secret-eligibility"]="organization"
  expected["github-app-access"]="mavergreen-pins-bot"
  expected["github-package-access"]="mavericks-vm-images:write"
 }
 NR==1 {if(NF!=2 || $1!="schema" || $2!="shipyard-remote/v1")bad=1;next}
 end {bad=1;next}
 $1=="desired" && ($2 in expected || $4 in expected) {
  if(NF!=7 || $2!=$4 || $3!="Mavergreen/demo" || $5!=expected[$4] ||
     $6!="repository" || $7!=revision || seen[$4]++)bad=1
 }
 $1=="end" {if(NF!=2 || $2!=NR-2)bad=1;end=1}
 END {for(name in expected)if(seen[name]!=1)bad=1;exit bad || !end}
' "$w/export";then
 cat "$w/export"
 echo 'FAIL: exported workflow credential requirements do not match their source scopes'
 exit 1
fi
printf 'PASS: policy-workflow-capabilities\n'
