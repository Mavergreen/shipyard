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
printf '## Example 1.0.0\n\n### What changed\n\n- Prepare a release.\n' > "$w/dist/RELEASE_NOTES.md"
allowed_commit=$(git -C "$w/.caller" rev-parse HEAD)
git -C "$w/.caller" rm -q -f INGREDIENTS.md
git -C "$w/.caller" -c user.name=fixture -c user.email=fixture@example.invalid commit -qm 'No declaration'
git -C "$w/.caller" replace HEAD "$allowed_commit"
run 1 none replacement-declaration
# spec: scripts/prepare-release-assets.sh -- an explicit missing replay directory cannot fall through to ordinary publication.
mkdir "$w/missing-replay"
printf 'Archive bytes\n' > "$w/dist/family-product.zip"
if PUBLISHER_FINAL_BYTE_REPLAY="$w/missing-replay" GITHUB_OUTPUT="$w/replay-output" \
 sh "$here/scripts/prepare-release-assets.sh" "$w/.caller" "$w/dist" RELEASE_NOTES.md 1.0.0 required false > "$w/replay-log" 2>&1;then
 echo 'FAIL: requested final-byte replay completed without proof inputs';exit 1
fi
grep -qF 'complete final-byte replay bundle' "$w/replay-log" || { cat "$w/replay-log";exit 1; }
[ ! -e "$w/replay-output" ] || { echo 'FAIL: blocked final-byte replay exposed upload paths';exit 1; }
# spec: scripts/prepare-release-assets.sh -- changing the downloaded tree during its private copy cannot authorize an upload.
mkdir "$w/missing-replay/before" "$w/missing-replay/final" "$w/replay-race-bin"
printf 'before\n' > "$w/missing-replay/plan.tsv"
real_cp=$(command -v cp)
cat > "$w/replay-race-bin/cp" <<'RACE'
#!/bin/sh
set -eu
"$REPLAY_REAL_CP" "$@"
replay_source=$(CDPATH='' cd "$PUBLISHER_FINAL_BYTE_REPLAY" && pwd -P)
if [ "$#" = 3 ] && [ "$2" = "$replay_source/." ];then
 printf 'concurrent change\n' >> "$replay_source/plan.tsv"
fi
RACE
chmod 755 "$w/replay-race-bin/cp"
if PUBLISHER_FINAL_BYTE_REPLAY="$w/missing-replay" GITHUB_OUTPUT="$w/replay-output" \
 REPLAY_REAL_CP="$real_cp" PATH="$w/replay-race-bin:$PATH" \
 sh "$here/scripts/prepare-release-assets.sh" "$w/.caller" "$w/dist" RELEASE_NOTES.md 1.0.0 required false > "$w/replay-log" 2>&1;then
 echo 'FAIL: changing the replay bundle exposed a successful asset selection';exit 1
fi
grep -qF 'Final-byte replay bundle changed while freezing' "$w/replay-log" || { cat "$w/replay-log";exit 1; }
[ ! -e "$w/replay-output" ] || { echo 'FAIL: changing the replay bundle exposed upload paths';exit 1; }
original=$here/.github/workflows/publish-release.yml
verify() {
 contract=$1;want=$2;workflow=$3;name=$4;status=0
 sh "$here/scripts/policy/workflow/publisher-retry.sh" --contract "$contract" --workflow "$workflow" --out "$w/$name.report" || status=$?
 [ "$status" = "$want" ] || { if [ -r "$w/$name.report" ];then cat "$w/$name.report";fi;echo "FAIL: $name native proof returned $status expected $want";exit 1; }
 sh "$here/scripts/policy/format.sh" validate "$w/$name.report"
}
verify release-assets-complete 0 "$original" published-artifact
awk -F '\t' '$1=="result" && $3=="pass" {seen[$4]++}
 END{exit seen["requested-final-byte-replay"]!=1 || seen["final-byte-replay-download-refused"]!=1 ||
   seen["final-byte-replay-readers-refused"]!=1 || seen["final-byte-replay-refused"]!=1}' "$w/published-artifact.report" ||
 { echo 'FAIL: requested final-byte replay does not prove required reader provisioning';exit 1; }
sed '/id: final-replay-readers/s/final-replay-readers/missing-reader-step/' "$original" > "$w/missing-reader-step.yml"
verify release-assets-complete 1 "$w/missing-reader-step.yml" missing-reader-step
awk '/^        id: final-replay-readers$/ {print; getline; print "        if: always()"; next} {print}' "$original" > "$w/unguarded-readers.yml"
verify release-assets-complete 1 "$w/unguarded-readers.yml" unguarded-readers
awk '{print} /^        id: final-replay-readers$/ {print "        continue-on-error: true"}' "$original" > "$w/optional-readers.yml"
verify release-assets-complete 1 "$w/optional-readers.yml" optional-readers
awk '{print} /^          path: [.]final-byte-replay$/ {print "          run-id: 42"}' "$original" > "$w/foreign-final-replay.yml"
verify release-assets-complete 1 "$w/foreign-final-replay.yml" foreign-final-replay
sed '/PUBLISHER_FINAL_REPLAY_MODE:/d' "$original" > "$w/unbound-final-replay.yml"
verify release-assets-complete 1 "$w/unbound-final-replay.yml" unbound-final-replay
for foreign_input in 'run-id: 42' 'repository: Other/Project' 'artifact-ids: 123';do
 awk -v input="$foreign_input" '{print} /^          name: [$][{][{] inputs[.]artifact [}][}]$/ {print "          " input}' \
  "$original" > "$w/foreign-artifact.yml"
 verify release-assets-complete 1 "$w/foreign-artifact.yml" foreign-artifact
 rm "$w/foreign-artifact.report"
done
sed '/fail_on_unmatched_files:/d' "$original" > "$w/optional-uploads.yml"
verify release-assets-complete 1 "$w/optional-uploads.yml" optional-uploads
sed 's/body_path: dist/body_path: other/' "$original" > "$w/changed-body.yml"
verify release-assets-complete 1 "$w/changed-body.yml" changed-body
awk '{print} /id: publish1$/ {print "        if: always()"}' "$original" > "$w/bypass.yml"
verify release-assets-complete 1 "$w/bypass.yml" bypass-assets
sed 's/prepare-release-assets.sh .caller/prepare-release-assets.sh wrong/' "$original" > "$w/changed-caller.yml"
verify release-assets-complete 1 "$w/changed-caller.yml" changed-caller
verify notes-only-declared 0 "$original" notes-only-declaration
awk -F '\t' '$1=="result" && $2=="notes-only-declared" && $3=="pass" {seen[$4]++}
 END{exit seen["declared-notes-only"]!=1 || seen["declaration-refused"]!=1 || seen["target-checkout-fails"]!=1 || seen["helper-checkout-fails"]!=1}' "$w/notes-only-declaration.report"
awk '{print} /id: publish1$/ {print "        if: inputs.assets != \047none\047"}' "$original" > "$w/skipped-notes-only.yml"
verify notes-only-declared 1 "$w/skipped-notes-only.yml" skipped-notes-only
sed 's/ref: ${{ inputs.target-commitish || github.sha }}/ref: ${{ github.sha }}/' "$original" > "$w/other-target.yml"
verify notes-only-declared 1 "$w/other-target.yml" wrong-declaration-target
sed 's/default: required/default: none/' "$original" > "$w/implicit-notes-only.yml"
verify notes-only-declared 1 "$w/implicit-notes-only.yml" implicit-notes-only
verify notes-only-declared 1 "$w/bypass.yml" bypass-declaration
printf 'PASS: policy-publisher-assets\n'
