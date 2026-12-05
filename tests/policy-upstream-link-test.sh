#!/bin/sh
# platform: host-agnostic
# spec: scripts/policy/explain/notes-link-readable.md -- require the source-bound public destination and readable tagged Markdown or pinned history.
set -eu
here=$(CDPATH='' cd "$(dirname "$0")/.." && pwd -P)
scripts="${SHIPYARD_TEST_SCRIPTS:-$here/scripts}"
w=$(mktemp -d "${TMPDIR:-/tmp}/upstream-link-test.XXXXXX")
trap 'rm -rf "$w"' EXIT
fixtures=$here/tests/fixtures/policy/upstream-link
repo=$w/product
mkdir -p "$repo/build" "$repo/scripts" "$w/bin"
git -C "$repo" init -q
git -C "$repo" remote add origin https://github.com/Mavergreen/swift.git
swift_sha=83eb12448e4323abbf81b0153dced2faff02d22f
ed_sha=b1f19fab4aebe607805620d25a5e42566ce46a0e
{
 printf 'SWIFT_VERSION="6.4.2" # Renovate pin\n'
 printf 'SWIFT_TAG="swift-${SWIFT_VERSION}-RELEASE"\n'
 printf 'SWIFT_SHA="%s"\n' "$swift_sha"
} > "$repo/pins.env"
cp "$fixtures/swift.source" "$repo/scripts/upstream-release-notes-url.sh"
cp "$fixtures/swift-derive.source" "$repo/scripts/derive-upstream-version.sh"
git -C "$repo" add .
cat > "$w/bin/curl" <<'CURL'
#!/bin/sh
set -eu
out=;url=;https=no;head=no
while [ "$#" -gt 0 ];do
 case "$1" in
  --proto)[ "$2" = '=https' ] && https=yes;shift;;
  --head)head=yes;;
  --output)out=$2;shift;;
  --url)url=$2;shift;;
 esac
 shift
done
[ "$https" = yes ] && [ -n "$out" ] || exit 2
case "$url" in
 https://github.com/swiftlang/swift/blob/swift-6.4.2-RELEASE/CHANGELOG.md|https://github.com/orlp/ed25519/commits/b1f19fab4aebe607805620d25a5e42566ce46a0e)
  [ "$head" = yes ] || exit 2
  : > "$out";;
 https://raw.githubusercontent.com/swiftlang/swift/refs/tags/swift-6.4.2-RELEASE/CHANGELOG.md)
  if [ "$LINK_FIXTURE_MODE" = no-text ];then
   printf '# CHANGELOG\n\n' > "$out"
  else
   printf '# CHANGELOG\n\n- Published release entry\n' > "$out"
  fi;;
 https://raw.githubusercontent.com/swiftlang/swift/83eb12448e4323abbf81b0153dced2faff02d22f/CHANGELOG.md)
  if [ "$LINK_FIXTURE_MODE" = moved-tag ];then
   printf '# CHANGELOG\n\n- Different release entry\n' > "$out"
  else
   printf '# CHANGELOG\n\n- Published release entry\n' > "$out"
  fi;;
 'https://api.github.com/repos/orlp/ed25519/commits?sha=b1f19fab4aebe607805620d25a5e42566ce46a0e&per_page=1')
  printf '[{"sha":"b1f19fab4aebe607805620d25a5e42566ce46a0e","commit":{"message":"Published commit"}}]\n' > "$out";;
 *)exit 2;;
esac
case "$LINK_FIXTURE_MODE" in outage)exit 7;;missing)printf 404;;*)printf 200;;esac
CURL
chmod 755 "$w/bin/curl"
run() {
 name=$1;mode=$2;want=$3;verdict=$4;status=0
 PATH="$w/bin:$PATH" LINK_FIXTURE_MODE="$mode" \
  sh "$scripts/upstream-notes.sh" --verify-link --root "$repo" --out "$w/$name.report" || status=$?
 if [ "$status" != "$want" ];then
  echo "FAIL: $name returned $status, expected $want"
  if [ -f "$w/$name.report" ];then cat "$w/$name.report";fi
  exit 1
 fi
 sh "$scripts/policy/format.sh" validate "$w/$name.report"
 awk -F '\t' -v verdict="$verdict" '
  $1=="result" && $2=="notes-link-readable" && $3==verdict {n++}
  $1=="identity" && $2=="execution-authority" && $3=="none" {authority++}
  END{exit !(n==1 && authority==1)}
 ' "$w/$name.report"
}
run swift-tagged-markdown normal 0 pass
run empty-changelog no-text 1 fail
run moved-tag-content moved-tag 1 fail
run missing-changelog missing 1 fail
run provider-outage outage 2 blocked
printf '\nexit 99\n' >> "$repo/scripts/derive-upstream-version.sh"
run changed-swift-derivation normal 2 blocked
cp "$fixtures/swift-derive.source" "$repo/scripts/derive-upstream-version.sh"
printf '\nexit 99\n' >> "$repo/scripts/upstream-release-notes-url.sh"
run changed-swift-hook normal 2 blocked
git -C "$repo" remote set-url origin https://github.com/Mavergreen/ed25519.git
cp "$fixtures/ed25519.source" "$repo/build/upstream-release-notes-url.sh"
printf '%s\n' "$ed_sha" > "$repo/UPSTREAM_COMMIT"
git -C "$repo" add -A
run ed25519-pinned-history normal 0 pass
printf 'missing-sha\n' > "$repo/UPSTREAM_COMMIT"
run unknown-ed25519-pin normal 2 blocked
sh "$scripts/policy-check.sh" --list > "$w/registry"
awk -F '\t' '$1=="notes-link-readable" && $2=="implemented" {n++} END{exit n!=1}' "$w/registry"
printf 'PASS: policy-upstream-link\n'
