#!/bin/sh
# platform: host-agnostic
# spec: .github/workflows/repackage-on-ingredient-bump.yml -- rehearse its actual dispatch step with a local Git history and an argv recorder.
set -eu
here=$(CDPATH='' cd "$(dirname "$0")/.." && pwd -P)
w=$(mktemp -d "${TMPDIR:-/tmp}/policy-ingredient-propagation.XXXXXX");trap 'rm -rf "$w"' EXIT
original=$here/.github/workflows/repackage-on-ingredient-bump.yml
model=$w/repackage.model
runner=$here/scripts/policy/workflow/repackage-propagation.sh
report() {
 name=$1;file=$2;want=$3;verdict=$4;status=0
 sh "$runner" --workflow "$file" --out "$w/$name.report" || status=$?
 if [ "$status" != "$want" ];then
  printf '%s returned %s, expected %s\n' "$name" "$status" "$want"
  if [ -f "$w/$name.report" ];then cat "$w/$name.report";fi
  exit 1
 fi
 sh "$here/scripts/policy/format.sh" validate "$w/$name.report"
 awk -F '\t' -v verdict="$verdict" '$1=="result" && $2=="ingredient-propagation" && $3==verdict {found=1} END{exit !found}' "$w/$name.report"
}
report canonical "$original" 0 pass
sed 's/SKIP=\*) exit 0/SKIP=*) :/' "$original" > "$w/unconditional.yml"
report unconditional "$w/unconditional.yml" 1 fail
sed 's/--ref main /--ref other /' "$original" > "$w/wrong-ref.yml"
report wrong-ref "$w/wrong-ref.yml" 1 fail
sed 's/gh workflow run "$DISPATCH_WORKFLOW".*/git push origin "refs\/tags\/$DISPATCH_FIELD"/' "$original" > "$w/tag.yml"
report tag "$w/tag.yml" 1 fail
sed 's/github.event.before/github.sha/' "$original" > "$w/changed-baseline.yml"
report changed-baseline "$w/changed-baseline.yml" 1 fail
sed 's/fetch-depth: 0/fetch-depth: 1/' "$original" > "$w/shallow.yml"
report shallow "$w/shallow.yml" 1 fail
sed 's/refs\/heads\/main/refs\/heads\/other/' "$original" > "$w/wrong-branch.yml"
report wrong-branch "$w/wrong-branch.yml" 1 fail
sed 's/refs\/heads\/main/refs\/heads\/m ain/' "$original" > "$w/spaced-branch.yml"
report spaced-branch "$w/spaced-branch.yml" 1 fail
awk '/valid[+][+]/ {print "            # " sprintf("%c",39) " quote boundary"} {print}' "$original" > "$w/quote.yml"
report shell-quotes "$w/quote.yml" 1 fail
sed 's/^          gh workflow run/          echo gh workflow run/' "$original" > "$w/prose.yml"
report prose "$w/prose.yml" 1 fail

sed 's/release dispatch needs a workflow filename/choose a workflow filename/' "$original" > "$w/diagnostic.yml"
report diagnostic "$w/diagnostic.yml" 0 pass
sed 's/required: false/required: true/' "$original" > "$w/required.yml"
report required "$w/required.yml" 1 fail
sh "$here/scripts/policy/workflow/model.sh" read "$original" --out "$model"
sh "$here/scripts/policy/structured/bind-source.sh" "$model" "$original" yaml
awk -F '\t' '$1=="identity" && ($2=="workflow-source-sha256" || $2=="source-sha256") {print $3}' \
 "$model" "$w/canonical.report" > "$w/hashes"
awk 'NR==1 {first=$0} NR==2 {same=first==$0} END{exit !(NR==2 && same)}' "$w/hashes"
awk -F '\t' '$1=="scalar" && $2~/^[$]\/jobs\/repackage\/steps\/[0-9]+\/run$/ {n++;printf "%s",$4} END{exit n!=1}' "$model" > "$w/run-encoded"
sh "$here/scripts/policy/format.sh" decode < "$w/run-encoded" > "$w/dispatch"
mkdir "$w/product" "$w/bin" "$w/invalid-shipyard"
cat > "$w/bin/gh" <<'STUB'
#!/bin/sh
printf '%s\n' "$@" > "$DISPATCH_ARGS"
STUB
chmod +x "$w/bin/gh"
cat > "$w/invalid-shipyard/repackage-decision.sh" <<'STUB'
#!/bin/sh
printf 'unknown decision\n'
STUB

repo=$w/product
git -C "$repo" init -q
printf '1.0\n' > "$repo/UPSTREAM_VERSION"
mkdir -p "$repo/components/compiler"
printf '8.0\n' > "$repo/components/compiler/version"
git -C "$repo" -c user.name=fixture -c user.email=fixture@example.invalid add .
git -C "$repo" -c user.name=fixture -c user.email=fixture@example.invalid commit -qm baseline
before=$(git -C "$repo" rev-parse HEAD)
printf '8.1\n' > "$repo/components/compiler/version"
git -C "$repo" -c user.name=fixture -c user.email=fixture@example.invalid commit -qam ingredient
ingredient=$(git -C "$repo" rev-parse HEAD)
run() {
 want=$1;sample=$2;helper=$3;field=$4
 status=0
 rm -f "$w/args"
 (cd "$repo" && PATH="$w/bin:$PATH" DISPATCH_ARGS="$w/args" SHIPYARD_SCRIPTS="$helper" \
  OWN_UPSTREAM_PATHS=UPSTREAM_VERSION BEFORE="$sample" DISPATCH_WORKFLOW=release.yml \
  DISPATCH_FIELD="$field" GITHUB_REPOSITORY=Mavergreen/demo sh "$w/dispatch") > "$w/out" 2> "$w/err" || status=$?
 [ "$status" = "$want" ] || { echo "FAIL: producer returned $status expected $want";cat "$w/out" "$w/err";exit 1; }
}
run 0 "$before" "$here/scripts" local_release=true
printf '%s\n' workflow run release.yml --repo Mavergreen/demo --ref main -f local_release=true > "$w/expected"
cmp "$w/expected" "$w/args"
run 0 "$before" "$here/scripts" repackage=true
grep -qxF repackage=true "$w/args"
run 1 "$before" "$w/invalid-shipyard" local_release=true
[ ! -e "$w/args" ]
run 1 "$before" "$here/scripts" local_release=false
[ ! -e "$w/args" ]
run 1 "$before" "$here/scripts" "$(printf 'local_release=true\nreconcile=true')"
[ ! -e "$w/args" ]
run 0 "$ingredient" "$here/scripts" local_release=true
[ ! -e "$w/args" ]
printf '1.1\n' > "$repo/UPSTREAM_VERSION"
git -C "$repo" -c user.name=fixture -c user.email=fixture@example.invalid commit -qam upstream
run 0 "$before" "$here/scripts" local_release=true
[ ! -e "$w/args" ]

cat > "$w/contexts" <<'JSON'
{"cases":[
 {"name":"main","context":{"github":{"event_name":"push","ref":"refs/heads/main"}},"outcomes":{"repackage":"success"},"outputs":{},"cancelled":false},
 {"name":"branch","context":{"github":{"event_name":"push","ref":"refs/heads/topic"}},"outcomes":{"repackage":"success"},"outputs":{},"cancelled":false},
 {"name":"manual","context":{"github":{"event_name":"workflow_dispatch","ref":"refs/heads/main"}},"outcomes":{"repackage":"success"},"outputs":{},"cancelled":false}
]}
JSON
sh "$here/scripts/policy/workflow/model.sh" evaluate --model "$model" --contexts "$w/contexts" --out "$w/selection"
awk -F '\t' '
 $1=="job" && $3=="repackage" {result[$2]=$4}
 END{exit result["main"]!="success" || result["branch"]!="skipped" || result["manual"]!="skipped"}
' "$w/selection"
printf 'PASS: policy-ingredient-propagation\n'
