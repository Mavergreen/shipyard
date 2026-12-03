#!/bin/sh
# platform: host-agnostic
# spec: scripts/policy/workflow/model.sh -- closure consumers rederive source/models instead of trusting editable self-hashes.
set -eu
here=$(CDPATH='' cd "$(dirname "$0")/.." && pwd)
. "$here/tests/lib/policy_fixture.sh"
w=$(mktemp -d "${TMPDIR:-/tmp}/closure-validation.XXXXXX");trap 'rm -rf "$w"' EXIT
policy_fixture "$w/repo";r=$w/repo
mkdir -p "$r/.github/workflows"
printf 'on: push\njobs:\n  ci:\n    uses: ./.github/workflows/lib.yml\n' > "$r/.github/workflows/ci.yml"
printf 'on: workflow_call\njobs:\n  test:\n    runs-on: ubuntu-latest\n    steps: [{run: "touch %s"}]\n' "$w/never-execute" > "$r/.github/workflows/lib.yml"
git -C "$r" add .
S=$here/scripts/policy/workflow/model.sh
sh "$here/scripts/policy/snapshot.sh" --root "$r" --out "$w/snapshot"
sh "$S" closure --root "$r" --snapshot "$w/snapshot" --entry .github/workflows/ci.yml --out "$w/closure"
validation_number=0
validate() {
 want=$1;rc=0;validation_number=$((validation_number+1));out=$w/validated-$validation_number
 sh "$S" validate-closure --root "$r" --snapshot "$w/snapshot" --entry .github/workflows/ci.yml --closure "$w/closure" --out "$out" > "$w/out" 2> "$w/error" || rc=$?
 [ "$rc" = "$want" ] || { echo "FAIL: closure validation $rc expected $want";cat "$w/error";exit 1; }
 if [ "$want" = 0 ];then cmp -s "$out/manifest.tsv" "$w/closure/manifest.tsv" || exit 1;else [ ! -e "$out" ] || exit 1;fi
 [ ! -e "$w/never-execute" ] || { echo 'FAIL: consumer executed product workflow';exit 1; }
}
validate 0
cp "$w/closure/sources/00000002.yml" "$w/source.saved"
printf '\n# tampered\n' >> "$w/closure/sources/00000002.yml"
validate 2
cp "$w/source.saved" "$w/closure/sources/00000002.yml"
cp "$w/closure/manifest.tsv" "$w/manifest.saved"
cp "$w/closure/models/00000002.tsv" "$w/model.saved"
sed 's/touch /false /' "$w/model.saved" > "$w/closure/models/00000002.tsv"
shasum -a 256 < "$w/closure/models/00000002.tsv" > "$w/hash";read -r hash rest < "$w/hash"
# spec: scripts/policy/workflow/validate-closure.sh -- Recomputing the attacker's manifest hash cannot make a forged model trusted.
awk -F '\t' -v hash="$hash" 'BEGIN{OFS="\t"} $1=="workflow" && $5=="models/00000002.tsv" {$6=hash} {print}' "$w/manifest.saved" > "$w/closure/manifest.tsv"
validate 2
cp "$w/model.saved" "$w/closure/models/00000002.tsv";cp "$w/manifest.saved" "$w/closure/manifest.tsv"
printf 'uncovered\n' > "$w/closure/extra"
validate 2
rm "$w/closure/extra"
ln -s "$w/source.saved" "$w/closure/sources/00000002.yml.link"
validate 2
rm "$w/closure/sources/00000002.yml.link"
validate 0
printf '# changed current source\n' >> "$r/.github/workflows/lib.yml"
validate 2
printf 'PASS: policy-workflow-closure-validation\n'
