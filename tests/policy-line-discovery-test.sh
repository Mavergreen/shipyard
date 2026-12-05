#!/bin/sh
# platform: host-agnostic
# spec: scripts/policy/explain/line-discovery-by-consumer.md -- refuse the retired notification-only Go watcher and its Renovate producer.
set -eu
here=$(CDPATH='' cd "$(dirname "$0")/.." && pwd -P)
w=$(mktemp -d "${TMPDIR:-/tmp}/policy-line-discovery.XXXXXX");trap 'rm -rf "$w"' EXIT
r=$w/source
mkdir -p "$r/.github"
git -C "$r" init -q
printf '1.26.3\n' > "$r/UPSTREAM_VERSION"
git -C "$r" remote add origin https://github.com/Mavergreen/golang-126
config=$r/.github/renovate.json
cat > "$w/preferred" <<'JSON'
{
  "customManagers": [{
    "customType": "regex",
    "description": "The historical NEXT-LINE-WATCH was removed.",
    "managerFilePatterns": ["/^UPSTREAM_VERSION$/"],
    "matchStrings": ["^(?<currentValue>.+?)\\s*$"],
    "depNameTemplate": "go-126",
    "packageNameTemplate": "go",
    "datasourceTemplate": "golang-version"
  }]
}
JSON
cp "$w/preferred" "$config"
run() {
 label=$1;want=$2;detail=$3
 git -C "$r" add -A
 sh "$here/scripts/policy/snapshot.sh" --root "$r" --out "$w/$label.snapshot"
 sh "$here/scripts/policy/rules/line-bootstrap-cap.sh" line-discovery-by-consumer --root "$r" --kind product --snapshot "$w/$label.snapshot" > "$w/$label.report"
 sh "$here/scripts/policy/format.sh" validate "$w/$label.report"
 awk -F '\t' -v want="$want" -v detail="$detail" '
  $1=="result" && $2=="line-discovery-by-consumer" && $3==want && index($5,detail) {matches++}
  END{exit matches!=1}
 ' "$w/$label.report" || { cat "$w/$label.report";printf 'FAIL: %s expected %s for %s\n' "$label" "$want" "$detail";exit 1; }
}
run source-cap pass 'consumer build'
# spec: Mavergreen/golang-127 21aeb789 and 79efbbab -- recreate the retired watch file independently of its Renovate manager.
printf 'LATEST_GO=1.27.1\n' > "$r/NEXT-LINE-WATCH"
run retired-file fail 'tracked next-line watch file'
rm "$r/NEXT-LINE-WATCH"
cat > "$config" <<'JSON'
{
  "customManagers": [{
    "customType": "regex",
    "managerFilePatterns": ["/^NEXT-LINE-WATCH$/"],
    "matchStrings": ["LATEST_GO=(?<currentValue>[0-9][0-9.]*)"],
    "depNameTemplate": "go-latest",
    "packageNameTemplate": "go",
    "datasourceTemplate": "golang-version"
  }]
}
JSON
cp "$config" "$w/retired"
run dangling-manager fail 'notification-only Go release manager'
sed 's/NEXT-LINE-WATCH/other-pin/' "$w/retired" > "$config"
run relocated-manager fail 'notification-only Go release manager'
sed 's/NEXT-LINE-WATCH/other-pin/;s/go-latest/new-go-name/' "$w/retired" > "$config"
run renamed-manager fail 'notification-only Go release manager'
rm "$config"
run unavailable-config blocked 'could not be verified'
printf '[]\n' > "$config"
run known-go-nonobject blocked 'could not be verified'
git -C "$r" remote set-url origin https://github.com/Mavergreen/widget
run ordinary-nonobject not-applicable 'no declared Go release line'
rm "$config"
run ordinary-product not-applicable 'no declared Go release line'
printf 'PASS: policy-line-discovery\n'
