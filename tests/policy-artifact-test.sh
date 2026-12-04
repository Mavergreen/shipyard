#!/bin/sh
# platform: host-agnostic
# spec: scripts/policy/artifact-observation.sh -- actual package conformance observes complete source-planned files, records producer status first, and rejects truncated or changed measurements.
set -eu
here=$(CDPATH='' cd "$(dirname "$0")/.." && pwd -P)
. "$here/tests/lib/policy_fixture.sh"
. "$here/tests/lib/release_fixture.sh"
w=$(mktemp -d "${TMPDIR:-/tmp}/artifact-observation.XXXXXX");trap 'rm -rf "$w"' EXIT
release_fixture "$w";r=$w/product
sed 's/widget/sdl3/g' "$w/context" > "$w/sdl3-context"
printf 'package\tpackage\tsdl3-{version}.pkg\tx86_64\nstandalone\tstandalone\tsdl3-{version}-macos-x86_64.tar.gz\tx86_64\n' > "$r/release-artifacts.tsv"
mkdir -p "$w/payload/usr/local/mavergreen/sdl3/share/doc" "$w/dist"
printf 'artifact observation fixture\n' > "$w/payload/usr/local/mavergreen/sdl3/share/doc/README"
sh "$here/scripts/stage_product.sh" --stage "$w/payload" --product sdl3 --name SDL3 --version 1.2-mavericks.1 --scripts-out "$w/install-scripts" > "$w/staging.log" 2>&1
package() {
 version=$1
 SOURCE_DATE_EPOCH=1700000000 sh "$here/scripts/build_component_pkg.sh" --root "$w/payload" --identifier dev.mavergreen.sdl3 --version "$version" --install-location / --scripts "$w/install-scripts" --out "$w/component.pkg" > "$w/package.log" 2>&1
 SOURCE_DATE_EPOCH=1700000000 sh "$here/scripts/set_install_floor.sh" --identifier dev.mavergreen.sdl3 --title SDL3 --component "$w/component.pkg" --out "$w/dist/sdl3-1.2-mavericks.1.pkg" --host-arch x86_64 >> "$w/package.log" 2>&1
}
package 1.2-mavericks.1
SOURCE_DATE_EPOCH=1700000000 sh "$here/scripts/stage_standalone.sh" "$w/payload" sdl3 1.2-mavericks.1 x86_64 "$w/dist/sdl3-1.2-mavericks.1-macos-x86_64.tar.gz" > "$w/standalone.log" 2>&1
cp "$w/dist/sdl3-1.2-mavericks.1.pkg" "$w/original.pkg"
cat > "$w/selected-nm" <<'READER'
#!/bin/sh
printf invoked > "${0}.ran"
exit 0
READER
chmod +x "$w/selected-nm"
cp "$w/selected-nm" "$w/original-nm"
NM=$w/selected-nm;export NM
run() {
 scripts=$1;name=$2;expected=$3
 sh "$scripts/release-plan.sh" --root "$r" --context "$w/sdl3-context" --out "$w/$name.plan"
 rc=0;sh "$scripts/policy/artifact-observation.sh" produce --root "$r" --plan "$w/$name.plan" --dist "$w/dist" --evidence "$w/$name.evidence" > "$w/out" 2> "$w/error" || rc=$?
 [ "$rc" = "$expected" ] || { echo "FAIL: $name producer returned $rc expected $expected";cat "$w/error";if [ -f "$w/$name.evidence/observation.tsv" ];then cat "$w/$name.evidence/observation.tsv";fi;exit 1; }
}
verify() {
 scripts=$1;name=$2;expected=$3;report=$4
 rc=0;sh "$scripts/policy/artifact-observation.sh" verify --root "$r" --plan "$w/$name.plan" --dist "$w/dist" --evidence "$w/$name.evidence" --out "$w/$report.report" > "$w/out" 2> "$w/error" || rc=$?
 [ "$rc" = "$expected" ] || { echo "FAIL: $report consumer returned $rc expected $expected";cat "$w/error";if [ -f "$w/$name.evidence/observation.tsv" ];then cat "$w/$name.evidence/observation.tsv";fi;exit 1; }
}
run "$here/scripts" actual 0
verify "$here/scripts" actual 0 verified
[ ! -e "$w/selected-nm.ran" ] || { echo 'FAIL: unused reader was executed merely to collect metadata';exit 1; }
printf '\n# changed reader bytes\n' >> "$w/selected-nm"
verify "$here/scripts" actual 2 changed-reader
cp "$w/original-nm" "$w/selected-nm"
awk -F '\t' '$1=="identity" && $2=="producer-status" && $3==0 {producer=1} $1=="result" && $2=="artifact-conformance" && $3=="pass" {passed=1} END{exit !(producer && passed)}' "$w/actual.evidence/observation.tsv" || { echo 'FAIL: real artifact conformance was not recorded';exit 1; }
awk -F '\t' '
 $1=="result" && $2=="identifier" && $3=="pass" {pkg=1}
 $1=="result" && $2=="bundle-id" && $3=="not-applicable" {bundle=1}
 $1=="result" && $2=="launchd-label" && $3=="not-applicable" {agent=1}
 END{exit !(pkg && bundle && agent)}
' "$w/actual.evidence/observation.tsv" || { echo 'FAIL: no complete identity measurement for the real package';exit 1; }
package 1.3-mavericks.1
run "$here/scripts" wrong-version 1
verify "$here/scripts" wrong-version 1 rejected-version
verify "$here/scripts" actual 2 changed-package
cp "$w/original.pkg" "$w/dist/sdl3-1.2-mavericks.1.pkg"
cp -R "$here/scripts" "$w/trusted"
cp "$w/trusted/check-artifact-conformance.sh" "$w/trusted/check-artifact-conformance-original.sh"
cat > "$w/trusted/check-artifact-conformance.sh" <<'CHECKER'
#!/bin/sh
SELF=$(CDPATH='' cd "$(dirname "$0")" && pwd -P)
printf consumed > "$SELF/../consumer-ran"
exec sh "$SELF/check-artifact-conformance-original.sh" "$@"
CHECKER
cat > "$w/trusted/artifact-facts.sh" <<'PRODUCER'
#!/bin/sh
printf 'expected %s\nend-of-facts\n' "$2"
exit 1
PRODUCER
run "$w/trusted" producer-failed 2
awk -F '\t' '$1=="identity" && $2=="producer-status" && $3==1 {producer=1} $1=="identity" && $2=="consumer-status" && $3=="not-run" {consumer=1} END{exit !(producer && consumer)}' "$w/producer-failed.evidence/observation.tsv" || { echo 'FAIL: failed producer status was discarded or consumed';exit 1; }
[ ! -e "$w/consumer-ran" ] || { echo 'FAIL: failed producer reached the conformance consumer';exit 1; }
verify "$w/trusted" producer-failed 2 rejected-producer
[ ! -e "$w/consumer-ran" ] || { echo 'FAIL: verification trusted a failed producer';exit 1; }
sed '$d' "$w/actual.evidence/facts.txt" > "$w/trusted/truncated-facts.txt"
cat > "$w/trusted/artifact-facts.sh" <<'PRODUCER'
#!/bin/sh
SELF=$(CDPATH='' cd "$(dirname "$0")" && pwd -P)
cat "$SELF/truncated-facts.txt"
exit 0
PRODUCER
run "$w/trusted" truncated 2
sh "$here/scripts/policy/format.sh" validate "$w/truncated.evidence/observation.tsv"
awk -F '\t' '$1=="identity" && $2=="producer-status" && $3==0 {producer=1} $1=="identity" && $2=="consumer-status" && $3==2 {consumer=1} $1=="result" && $2=="artifact-conformance" && $3=="blocked" && $5=="conformance-unavailable" {stream=1} END{exit !(producer && consumer && stream)}' "$w/truncated.evidence/observation.tsv" || { echo 'FAIL: truncated producer stream did not fail through shared conformance validation';exit 1; }
[ -e "$w/consumer-ran" ] || { echo 'FAIL: complete subject coverage did not reach the shared stream validator';exit 1; }
verify "$w/trusted" truncated 2 rejected-truncated
rm "$w/consumer-ran"
cat > "$w/trusted/artifact-facts.sh" <<'PRODUCER'
#!/bin/sh
printf 'expected %s\n' "$2"
for file in "$1"/*;do printf 'asset %s %s\n' "${file##*/}" "$(wc -c < "$file" | tr -d ' ')";done
printf 'end-of-facts\n'
PRODUCER
run "$w/trusted" unmeasured-contents 2
[ ! -e "$w/consumer-ran" ] || { echo 'FAIL: names-only producer reached conformance without content observations';exit 1; }
printf 'PASS: policy-artifact\n'
