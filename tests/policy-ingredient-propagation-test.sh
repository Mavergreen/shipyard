#!/bin/sh
# platform: host-agnostic
# spec: .github/workflows/repackage-on-ingredient-bump.yml -- rehearse its actual dispatch step with a local Git history and an argv recorder.
set -eu
here=$(CDPATH='' cd "$(dirname "$0")/.." && pwd -P)
w=$(mktemp -d "${TMPDIR:-/tmp}/policy-ingredient-propagation.XXXXXX");trap 'rm -rf "$w"' EXIT
original=$here/.github/workflows/repackage-on-ingredient-bump.yml
model=$w/repackage.model
sh "$here/scripts/policy/workflow/model.sh" read "$original" --out "$model"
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
