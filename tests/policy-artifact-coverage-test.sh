#!/bin/sh
# platform: host-agnostic
# spec: scripts/policy/artifact-fact-coverage.awk -- each planned artifact kind needs its own complete content observation, rather than another artifact's record or only an asset name.
set -eu
here=$(CDPATH='' cd "$(dirname "$0")/.." && pwd -P)
w=$(mktemp -d "${TMPDIR:-/tmp}/artifact-coverage.XXXXXX");trap 'rm -rf "$w"' EXIT
printf 'artifact\tpkg\tpackage\tp.pkg\tx86_64\t644\t-\nartifact\tarchive\tstandalone\tp.tar.gz\tx86_64\t644\t-\nartifact\tfeed\tfeed\tp.xml\t-\t644\t-\nartifact\tnotes\tnotes\tRELEASE_NOTES.md\t-\t644\t-\nartifact\tinfo\tbuild-info\tbuild-info.txt\t-\t644\t-\nartifact\tprogram\tprogram\tprogram\tx86_64\t755\taaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa\nartifact\tdata\tdata\tSHA256SUMS\t-\t644\t-\n' > "$w/inventory"
cat > "$w/facts" <<'FACTS'
asset p.pkg 10
asset p.tar.gz 20
asset p.xml 30
asset RELEASE_NOTES.md 40
asset build-info.txt 50
asset program 60
asset SHA256SUMS 70
pkg p.pkg 1.2-mavericks.1 10.9.5 dev.mavergreen.p
multipart-package-layout p.pkg not-applicable -
standalone p.tar.gz ok
standalone-checks p.tar.gz pass pass not-applicable pass
standalone-relocation p.tar.gz pass
standalone-notes-view p.tar.gz aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa
standalone-requires-view p.tar.gz none
appcast p.xml 1.2-mavericks.1 p.pkg 10 10.9.5
notes-render RELEASE_NOTES.md aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa
notes-standalone RELEASE_NOTES.md aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa
notes-standalone-requires RELEASE_NOTES.md p.tar.gz none
build-info build-info.txt variant release
macho program program x86_64 MH_EXECUTE 10.9 10.9 aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa
go-trimpath-scan program program
macho-signature program program x86_64 absent
FACTS
run() {
 expected=$1;file=$2;name=$3;rc=0
 awk -F '\t' -f "$here/scripts/policy/artifact-fact-coverage.awk" "$w/inventory" FS=' ' "$file" || rc=$?
 [ "$rc" = "$expected" ] || { echo "FAIL: $name coverage returned $rc expected $expected";exit 1; }
}
run 0 "$w/facts" complete
cat "$w/facts" > "$w/payload-macho"
cat >> "$w/payload-macho" <<'FACTS'
macho p.pkg bin/program x86_64 MH_EXECUTE 10.9 10.9 bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb
go-trimpath-scan p.pkg bin/program
macho-signature p.pkg bin/program x86_64 absent
macho p.tar.gz bin/program x86_64 MH_EXECUTE 10.9 10.9 bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb
go-trimpath-scan p.tar.gz bin/program
macho-signature p.tar.gz bin/program x86_64 absent
FACTS
run 0 "$w/payload-macho" inner-payload-digests
for observation in standalone-checks standalone-relocation standalone-notes-view standalone-requires-view notes-standalone notes-standalone-requires go-trimpath-scan macho-signature multipart-package-layout;do
 awk -v missing="$observation" '$1!=missing' "$w/facts" > "$w/missing-observation"
 run 2 "$w/missing-observation" "missing-$observation"
done
awk '$1=="standalone-relocation" {$3="not-applicable"} {print}' "$w/facts" > "$w/skipped-relocation"
run 2 "$w/skipped-relocation" 'accepted tree with missing relocation result'
awk '$1=="asset"' "$w/facts" > "$w/names"
run 2 "$w/names" names-only
awk '$1!="pkg"' "$w/facts" > "$w/missing-pkg"
run 2 "$w/missing-pkg" missing-package-observation
cat "$w/facts" > "$w/duplicate"
printf 'pkg p.pkg 1.2-mavericks.1 10.9.5 dev.mavergreen.p\n' >> "$w/duplicate"
run 2 "$w/duplicate" duplicate-package-observation
awk '$1!="macho"' "$w/facts" > "$w/truncated-program"
printf 'macho program\n' >> "$w/truncated-program"
run 2 "$w/truncated-program" truncated-program-observation
awk '$1!="notes-render"' "$w/facts" > "$w/invalid-notes"
printf 'notes-render RELEASE_NOTES.md -\n' >> "$w/invalid-notes"
run 2 "$w/invalid-notes" invalid-notes-observation
awk '$1!="standalone"' "$w/facts" > "$w/unknown-archive"
printf 'standalone p.tar.gz unknown\n' >> "$w/unknown-archive"
run 2 "$w/unknown-archive" unknown-archive-result
awk '$1=="macho" {$8="bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb"} {print}' "$w/facts" > "$w/wrong-program-hash"
run 2 "$w/wrong-program-hash" wrong-program-bytes
awk '$1=="macho" {$3="different-program"} {print}' "$w/facts" > "$w/wrong-program-path"
run 2 "$w/wrong-program-path" wrong-program-subject
cat "$w/facts" > "$w/duplicate-program"
printf 'macho program program x86_64 MH_EXECUTE 10.9 10.9 aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa\n' >> "$w/duplicate-program"
run 2 "$w/duplicate-program" duplicate-program-slice
cat "$w/facts" > "$w/unplanned-macho"
printf 'macho unplanned unplanned x86_64 MH_EXECUTE 10.9 10.9 aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa\n' >> "$w/unplanned-macho"
run 2 "$w/unplanned-macho" unplanned-artifact-observation
cat "$w/facts" > "$w/truncated-payload-macho"
printf 'macho p.pkg\n' >> "$w/truncated-payload-macho"
run 2 "$w/truncated-payload-macho" truncated-package-mach-o
awk '$1=="pkg" {$3="unreadable"} {print}' "$w/facts" > "$w/unreadable-package"
run 2 "$w/unreadable-package" unreadable-package
cp "$w/facts" "$w/wrong-bundle-owner"
printf 'bundle p.tar.gz Applications/Widget.app dev.mavergreen.widget\n' >> "$w/wrong-bundle-owner"
run 2 "$w/wrong-bundle-owner" wrong-bundle-owner
cp "$w/facts" "$w/duplicate-agent"
printf '%s\n' 'launchd p.pkg Library/LaunchAgents/agent.plist dev.mavergreen.agent' \
 'launchd p.pkg Library/LaunchAgents/agent.plist dev.mavergreen.agent' >> "$w/duplicate-agent"
run 2 "$w/duplicate-agent" duplicate-agent
printf 'PASS: policy-artifact-coverage\n'
