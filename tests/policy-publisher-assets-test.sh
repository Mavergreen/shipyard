#!/bin/sh
# platform: host-agnostic
# spec: .github/workflows/publish-release.yml -- run the real asset selection and checksum step against disposable artifacts.
set -eu
here=$(CDPATH='' cd "$(dirname "$0")/.." && pwd -P)
w=$(mktemp -d "${TMPDIR:-/tmp}/publisher-assets.XXXXXX");trap 'rm -rf "$w"' EXIT
sh "$here/scripts/policy/workflow/model.sh" read "$here/.github/workflows/publish-release.yml" --out "$w/model"
awk -F '\t' '
 $1=="scalar" && $2~/^[$]\/jobs\/[^\/]+\/steps\/[0-9]+\/id$/ && $4=="assets" {step=$2;sub(/\/id$/,"",step)}
 $1=="scalar" && $2~/\/run$/ {run[$2]=$4}
 END {if(step=="" || run[step "/run"]=="")exit 1;printf "%s", run[step "/run"]}
' "$w/model" > "$w/encoded"
sh "$here/scripts/policy/format.sh" decode < "$w/encoded" > "$w/step"
ln -s "$here" "$w/.shipyard"
mkdir "$w/dist" "$w/.caller"
git -C "$w/.caller" init -q
cat > "$w/dist/RELEASE_NOTES.md" <<'NOTES'
## Example 1.0.0

### What changed

- Prepare a release.
NOTES
printf 'Archive bytes\n' > "$w/dist/family-product.zip"
printf 'Stale checksum\n' > "$w/dist/SHA256SUMS"
run() {
 want=$1;mode=$2;name=$3;checksums=${4:-true}
 : > "$w/github-output"
 status=0
 (cd "$w" && NOTES=RELEASE_NOTES.md VERSION=v1.0.0 ASSETS="$mode" CHECKSUMS="$checksums" GITHUB_OUTPUT="$w/github-output" sh "$w/step") > "$w/out" 2> "$w/err" || status=$?
 [ "$status" = "$want" ] || { echo "FAIL: $name returned $status expected $want";cat "$w/out" "$w/err";exit 1; }
 if [ "$want" != 0 ];then [ ! -s "$w/github-output" ];fi
}
run 0 required valid-name
(cd "$w/dist" && shasum -a 256 -c SHA256SUMS) || exit 1
grep -qxF 'dist/family-product.zip' "$w/github-output"
grep -qxF 'dist/SHA256SUMS' "$w/github-output"
run 0 required explicit-no-checksums false
if grep -qxF 'dist/SHA256SUMS' "$w/github-output";then exit 1;fi
for unsupported_name in 'family product.zip' 'family[1].zip' 'family,1.zip' '.family.zip';do
 mv "$w/dist/family-product.zip" "$w/dist/$unsupported_name"
 run 1 required normalized-or-expanded-name
 mv "$w/dist/$unsupported_name" "$w/dist/family-product.zip"
done
rm "$w/dist/family-product.zip" "$w/dist/SHA256SUMS"
run 1 required empty-assets
cat > "$w/.caller/INGREDIENTS.md" <<'DECLARATION'
# Fixture

## Conformance deviations

- release-assets: none. The action is consumed by tag.
DECLARATION
run 1 none uncommitted-notes-only
git -C "$w/.caller" add INGREDIENTS.md
git -C "$w/.caller" -c user.name=fixture -c user.email=fixture@example.invalid commit -qm declaration
run 0 none declared-notes-only
printf 'Dirty note without a valid declaration.\n' > "$w/.caller/INGREDIENTS.md"
run 0 none committed-notes-only
[ ! -e "$w/dist/SHA256SUMS" ]
[ "$(cat "$w/github-output")" = "$(printf 'files<<EOF\n\nEOF')" ]
printf 'hidden\n' > "$w/dist/.hidden"
run 1 none hidden-extra
rm "$w/dist/.hidden"
printf 'bad notes\n' > "$w/dist/RELEASE_NOTES.md"
run 1 none refused-notes-body
original=$here/.github/workflows/publish-release.yml
verify() {
 want=$1;workflow=$2;name=$3;status=0
 sh "$here/scripts/policy/workflow/publisher-retry.sh" --contract release-assets-complete --workflow "$workflow" --out "$w/$name.report" || status=$?
 [ "$status" = "$want" ] || { cat "$w/$name.report";echo "FAIL: $name native proof returned $status expected $want";exit 1; }
 sh "$here/scripts/policy/format.sh" validate "$w/$name.report"
}
verify 0 "$original" published-artifact
sed '/fail_on_unmatched_files:/d' "$original" > "$w/optional-uploads.yml"
verify 1 "$w/optional-uploads.yml" optional-uploads
sed 's/body_path: dist/body_path: other/' "$original" > "$w/changed-body.yml"
verify 1 "$w/changed-body.yml" changed-body
awk '{print} /id: publish1$/ {print "        if: always()"}' "$original" > "$w/bypass.yml"
verify 1 "$w/bypass.yml" bypass-assets
sed 's/prepare-release-assets.sh .caller/prepare-release-assets.sh wrong/' "$original" > "$w/changed-caller.yml"
verify 1 "$w/changed-caller.yml" changed-caller
printf 'PASS: policy-publisher-assets\n'
