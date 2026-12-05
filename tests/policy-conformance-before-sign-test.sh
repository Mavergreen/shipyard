#!/bin/sh
# platform: host-agnostic
# spec: scripts/check-artifact-conformance.sh -- only an exact source-declared feed may defer in explicitly before-sign agreement; final conformance keeps requiring the real feed.
set -eu
here=$(CDPATH='' cd "$(dirname "$0")/.." && pwd -P)
scripts=${SHIPYARD_TEST_SCRIPTS:-$here/scripts}
. "$here/tests/lib/policy_fixture.sh"
. "$here/tests/lib/release_fixture.sh"
w=$(mktemp -d "${TMPDIR:-/tmp}/conformance-before-sign.XXXXXX");trap 'rm -rf "$w"' EXIT
release_fixture "$w";r=$w/product
printf '1.26.5\n' > "$r/UPSTREAM_VERSION"
printf 'package\tpackage\tgo126-{version}.pkg\tx86_64\nstandalone\tstandalone\tgo126-{version}-macos-x86_64.tar.gz\tx86_64\nfeed\tfeed\tgo126.xml\t-\n' > "$r/release-artifacts.tsv"
awk -F '\t' 'BEGIN{OFS="\t"} $1=="identity" && $2=="product" {$3="go126"} $1=="identity" && $2=="repository" {$3="Mavergreen/golang-126"} {print}' "$w/context" > "$w/go-context"
git -C "$r" add .
sh "$scripts/release-plan.sh" --root "$r" --context "$w/go-context" --out "$w/plan"
sh "$scripts/policy/release-phase-inventory.sh" --root "$r" --plan "$w/plan" --phase before-sign --out "$w/request"
mkdir "$w/dist"
for asset in go126-1.26.5-mavericks.1.pkg go126-1.26.5-mavericks.1-macos-x86_64.tar.gz;do
 dd if=/dev/zero of="$w/dist/$asset" bs=4096 count=1 2> "$w/dd-error"
done
sh "$scripts/policy/artifact-inventory.sh" --root "$r" --plan "$w/plan" --dist "$w/dist" --phase before-sign --out "$w/inventory"
cp "$r/release-artifacts.tsv" "$w/good-declarations"
cat > "$w/facts" <<'FACTS'
expected 1.26.5-mavericks.1
repository Mavergreen/golang-126
pkg go126-1.26.5-mavericks.1.pkg 1.26.5-mavericks.1 10.9.5 dev.mavergreen.golang.go126
asset go126-1.26.5-mavericks.1.pkg 4096
component go126-1.26.5-mavericks.1.pkg dev.mavergreen.base
component go126-1.26.5-mavericks.1.pkg dev.mavergreen.golang.go126
multipart-package-layout go126-1.26.5-mavericks.1.pkg not-applicable -
standalone go126-1.26.5-mavericks.1-macos-x86_64.tar.gz ok
standalone-checks go126-1.26.5-mavericks.1-macos-x86_64.tar.gz pass pass not-applicable pass
standalone-relocation go126-1.26.5-mavericks.1-macos-x86_64.tar.gz pass
standalone-notes-view go126-1.26.5-mavericks.1-macos-x86_64.tar.gz aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa
standalone-requires-view go126-1.26.5-mavericks.1-macos-x86_64.tar.gz none
asset go126-1.26.5-mavericks.1-macos-x86_64.tar.gz 4096
manifest-line go126-1.26.5-mavericks.1.pkg 126
manifest go126-1.26.5-mavericks.1.pkg go126 dev.mavergreen.golang.go126 go126
registered go126 dev.mavergreen.golang.go126 golang-126
derived go126 dev.mavergreen.golang.go126.updater dev.mavergreen.golang.go126-updatecheck Library/Application%20Support/Mavergreen/go126-updater.app https://github.com/Mavergreen/golang-126/releases/latest/download/go126.xml
bundle go126-1.26.5-mavericks.1.pkg Library/Application%20Support/Mavergreen/go126-updater.app dev.mavergreen.golang.go126.updater
sparkle go126-1.26.5-mavericks.1.pkg Library/Application%20Support/Mavergreen/go126-updater.app https://github.com/Mavergreen/golang-126/releases/latest/download/go126.xml
launchd go126-1.26.5-mavericks.1.pkg Library/LaunchAgents/dev.mavergreen.golang.go126-updatecheck.plist dev.mavergreen.golang.go126-updatecheck
end-of-facts
FACTS
run() {
 name=$1;expected=$2;shift 2;rc=0
 sh "$scripts/check-artifact-conformance.sh" "$@" < "$w/facts" > "$w/out" 2> "$w/error" || rc=$?
 [ "$rc" = "$expected" ] || { echo "FAIL: before-sign conformance $name exit $rc expected $expected";cat "$w/error" "$w/out";exit 1; }
}
run default-needs-feed 1
grep -q 'dist carries no go126.xml' "$w/error" || { echo 'FAIL: default did not require actual updater feed';cat "$w/error";exit 1; }
run missing-byte-inventory 2 --before-sign-request "$w/request"
run declared-deferred-feed 0 --before-sign-request "$w/request" --inventory "$w/inventory"
grep -q 'before-sign' "$w/out" || { echo 'FAIL: partial agreement claimed unqualified final conformance';exit 1; }
cp "$w/request" "$w/good-request"
cp "$w/inventory" "$w/good-inventory"
for mutation in truncated wrong-version wrong-feed wrong-phase unknown;do
 cp "$w/good-request" "$w/request";cp "$w/good-inventory" "$w/inventory"
 case "$mutation" in
  truncated)sed '$d' "$w/good-request" > "$w/request";;
  wrong-version)awk -F '\t' 'BEGIN{OFS="\t"} $1=="identity" && $2=="version" {$3="1.26.5-mavericks.2"} {print}' "$w/good-request" > "$w/request";;
  wrong-feed)
   sed 's/go126.xml/another.xml/g' "$w/good-declarations" > "$r/release-artifacts.tsv"
   sh "$scripts/release-plan.sh" --root "$r" --context "$w/go-context" --out "$w/wrong-feed-plan"
   rm "$w/request" "$w/inventory"
   sh "$scripts/policy/release-phase-inventory.sh" --root "$r" --plan "$w/wrong-feed-plan" --phase before-sign --out "$w/request"
   sh "$scripts/policy/artifact-inventory.sh" --root "$r" --plan "$w/wrong-feed-plan" --dist "$w/dist" --phase before-sign --out "$w/inventory"
   cp "$w/good-declarations" "$r/release-artifacts.tsv";;
  wrong-phase)sed 's/before-sign/final/g' "$w/good-request" > "$w/request";;
  unknown)sed 's/complete-inventory-sha256/unknown-binding/' "$w/good-request" > "$w/request";;
 esac
 expected=2;[ "$mutation" != wrong-feed ] || expected=1
 run "$mutation" "$expected" --before-sign-request "$w/request" --inventory "$w/inventory"
done
cp "$w/good-request" "$w/request";cp "$w/good-inventory" "$w/inventory"
cp "$w/facts" "$w/good-facts"
awk '$1!="multipart-package-layout"' "$w/good-facts" > "$w/facts"
run missing-package-layout-result 2 --before-sign-request "$w/request" --inventory "$w/inventory"
grep -q 'do not cover every measured selected subject' "$w/error" || { echo 'FAIL: missing package layout result failed for unrelated reason';cat "$w/error";exit 1; }
cp "$w/good-facts" "$w/facts"
for mutation in truncated dropped;do
 case "$mutation" in
  truncated)sed '$d' "$w/good-inventory" > "$w/inventory";;
  dropped)awk -F '\t' 'BEGIN{OFS="\t"} $1=="artifact" && !dropped {dropped=1;next} $1=="end" {$2--} {print}' "$w/good-inventory" > "$w/inventory";;
 esac
 run "inventory-$mutation" 2 --before-sign-request "$w/request" --inventory "$w/inventory"
done
cp "$w/good-inventory" "$w/inventory"
awk '$1!="asset" && $1!="pkg" && $1!="standalone" {print}' "$w/good-facts" > "$w/facts"
run no-selected-observations 2 --before-sign-request "$w/request" --inventory "$w/inventory"
grep -q 'do not cover every measured selected subject' "$w/error" || { echo 'FAIL: empty selected observations failed for unrelated reason';cat "$w/error";exit 1; }
cp "$w/good-facts" "$w/facts"
printf '\000' >> "$w/request"
run nul-request 2 --before-sign-request "$w/request" --inventory "$w/inventory"
cp "$w/good-request" "$w/request"
run empty-request 2 --before-sign-request '' --inventory "$w/inventory"
sed 's/10.9.5 dev.mavergreen/10.10 dev.mavergreen/' "$w/good-facts" > "$w/facts"
run other-artifact-violation 1 --before-sign-request "$w/request" --inventory "$w/inventory"
sed '$d' "$w/good-facts" > "$w/facts"
run truncated-native-facts 2 --before-sign-request "$w/request" --inventory "$w/inventory"
sed '$d' "$w/good-facts" > "$w/facts"
printf 'appcast go126.xml 1.26.5-mavericks.1 go126-1.26.5-mavericks.1.pkg 4096 10.9.5\nasset go126.xml 700\nend-of-facts\n' >> "$w/facts"
run actual-final-feed 0
grep -Fq 'conformance: ok — 1.26.5-mavericks.1' "$w/out" || { echo 'FAIL: default final conformance summary changed';exit 1; }
if grep -q before-sign "$w/out";then echo 'FAIL: final default mode acquired partial qualification';exit 1;fi
printf 'PASS: policy-conformance-before-sign\n'
