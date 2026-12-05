#!/bin/sh
# platform: host-agnostic
# spec: scripts/policy/explain/shipyard-pin-explicit.md -- a cited published patch, exact workflow replacement, reason and exit are review evidence only.
set -eu
here=$(CDPATH='' cd "$(dirname "$0")/.." && pwd -P)
. "$here/tests/lib/policy_fixture.sh"
w=$(mktemp -d "${TMPDIR:-/tmp}/consumer-pin-review-test.XXXXXX");trap 'rm -rf "$w"' EXIT
# spec: scripts/policy/registry.tsv -- publish this exact temporary pin review scope.
sh "$here/scripts/policy-check.sh" --list > "$w/registry"
awk -F '\t' '$1=="shipyard-pin-explicit" && $2=="implemented" {n++} END{exit n!=1}' "$w/registry" || {
 echo 'FAIL: shipyard-pin-explicit is absent from implemented policy coverage'
 exit 1
}
policy_fixture "$w/product";r=$w/product
path=.github/workflows/conventions.yml
uses=Mavergreen/shipyard/.github/workflows/family-conventions.yml
commit() { git -C "$r" -c core.hooksPath=/dev/null -c commit.gpgsign=false -c user.name=Fixture -c user.email=fixture@example.invalid commit -qm "$1"; }
mkdir -p "$r/.github/workflows" "$w/evidence"
cat > "$r/$path" <<YAML
name: Conventions
on: [push, pull_request]
jobs:
  conventions:
    uses: $uses@v1
YAML
git -C "$r" add -- "$path";commit baseline
base=$(git -C "$r" rev-parse HEAD)
tag=v1.0.1013;release_commit=5e7d71153a60827caecc144bd29195ca332ccd86
sed "s/@v1\$/@$tag/" "$r/$path" > "$w/workflow";cp "$w/workflow" "$r/$path"
git -C "$r" add -- "$path";commit temporary-pin
make_review() {
 revision=$(git -C "$r" rev-parse HEAD)
 rm -f "$w/source"
 sh "$here/scripts/policy/snapshot.sh" --root "$r" --out "$w/source"
 shasum -a 256 < "$w/source" > "$w/hash";read -r snapshot rest < "$w/hash"
 {
  printf 'schema\tshipyard-lifecycle-proposal/v1\nidentity\toperation\tpush\nidentity\trepository\tMavergreen/widget\nidentity\trepository-id\t42\nidentity\tref\trefs/heads/main\n'
  printf 'identity\tbase-revision\t%s\nidentity\trevision\t%s\nidentity\tsnapshot-sha256\t%s\nidentity\tmutation-scope\tgit-push\nend\t8\n' "$base" "$revision" "$snapshot"
 } > "$w/proposal"
 epoch=$(date +%s)
 {
  printf 'schema\tshipyard-lifecycle-observation/v1\nidentity\trepository\tMavergreen/widget\nidentity\trepository-id\t42\nidentity\tref\trefs/heads/main\nidentity\trevision\t%s\nidentity\tsampled-at\t%s\n' "$base" "$epoch"
  printf 'coverage\tpulls\tcomplete\ncoverage\tissues\tcomplete\ncoverage\truns\tcomplete\nend\t8\n'
 } > "$w/observed"
 {
  printf 'schema\tshipyard-consumer-pin-intent/v1\nidentity\tbase-revision\t%s\nidentity\trevision\t%s\nidentity\tsampled-at\t%s\n' "$base" "$revision" "$epoch"
  printf 'identity\tworkflow\t%s\nidentity\tuses\t%s\nidentity\ttag\t%s\nidentity\tcommit\t%s\n' "$path" "$uses" "$tag" "$release_commit"
  printf 'identity\treason\tThe current family gate blocks the documented Linux test profile\nidentity\texit-ref\t@v1\nidentity\texit\tRestore @v1 once the Linux gate fix is released\nend\t10\n'
 } > "$w/evidence/intent.tsv"
}
cat > "$w/evidence/release.json" <<JSON
{"id":469838892,"tag_name":"$tag","target_commitish":"$release_commit","published_at":"2026-12-04T23:35:02Z","draft":false,"prerelease":false,"immutable":false,"html_url":"https://github.com/Mavergreen/shipyard/releases/tag/$tag","url":"https://api.github.com/repos/Mavergreen/shipyard/releases/469838892"}
JSON
cat > "$w/evidence/ref.json" <<JSON
{"ref":"refs/tags/$tag","url":"https://api.github.com/repos/Mavergreen/shipyard/git/refs/tags/$tag","object":{"sha":"$release_commit","type":"commit","url":"https://api.github.com/repos/Mavergreen/shipyard/git/commits/$release_commit"}}
JSON
make_review
run() {
 name=$1;want=$2;verdict=$3;shift 3
 rc=0
 sh "$here/scripts/lifecycle-preflight.sh" --operation push --root "$r" --observed "$w/observed" --proposal "$w/proposal" --out "$w/$name" "$@" || rc=$?
 [ "$rc" = "$want" ] || { echo "FAIL: $name returned $rc, expected $want"; [ ! -f "$w/$name" ] || cat "$w/$name";exit 1; }
 sh "$here/scripts/policy/format.sh" validate "$w/$name"
 awk -F '\t' -v verdict="$verdict" '
  $1=="identity" && $2=="execution-authority" && $3=="none" {authority++}
  $1=="result" && $2=="shipyard-pin-explicit" {n++;if($3==verdict)matched++}
  END{exit !(authority==1 && (verdict=="absent"?!n:(n==1 && matched==1)))}' "$w/$name"
}
run legacy 0 absent
run observed-pin 0 pass --shipyard-pin-review "$w/evidence"
awk -F '\t' -v commit="$release_commit" -v tag="$tag" '
 $1=="result" && $2=="shipyard-pin-explicit" && index($5,commit) && index($5,tag) && index($6,"Restore @v1") {n++}
 END{exit n!=1}' "$w/observed-pin"
cp "$w/evidence/release.json" "$w/original-release"
sed 's/"draft":false/"draft":true/' "$w/original-release" > "$w/evidence/release.json"
run draft-release 1 fail --shipyard-pin-review "$w/evidence"
cp "$w/original-release" "$w/evidence/release.json"
cp "$w/evidence/ref.json" "$w/original-ref"
sed "s/$release_commit/0000000000000000000000000000000000000000/g" "$w/original-ref" > "$w/evidence/ref.json"
run moved-tag 1 fail --shipyard-pin-review "$w/evidence"
rm "$w/evidence/ref.json"
run no-tag-observation 2 blocked --shipyard-pin-review "$w/evidence"
cp "$w/original-ref" "$w/evidence/ref.json"
cp "$w/evidence/intent.tsv" "$w/original-intent"
awk -F '\t' 'BEGIN{OFS="\t"} $2=="exit-ref" {$3="@v1.0.1013"} {print}' "$w/original-intent" > "$w/evidence/intent.tsv"
run no-exit 1 fail --shipyard-pin-review "$w/evidence"
cp "$w/original-intent" "$w/evidence/intent.tsv"
stale_epoch=$(($(date +%s)-301))
awk -F '\t' -v epoch="$stale_epoch" 'BEGIN{OFS="\t"} $2=="sampled-at" {$3=epoch} {print}' "$w/original-intent" > "$w/evidence/intent.tsv"
run stale-evidence 2 blocked --shipyard-pin-review "$w/evidence"
cp "$w/original-intent" "$w/evidence/intent.tsv"
sed "s/@$tag/@v1.0.9/" "$w/workflow" > "$r/$path"
git -C "$r" add -- "$path";commit substituted-pin
make_review
run different-source-pin 1 fail --shipyard-pin-review "$w/evidence"
printf '%s\n' 'PASS: policy-consumer-pin-review'
