#!/bin/sh
# platform: host-agnostic
# spec: tests/policy-upstream-link-test.sh -- verify the reviewed public Swift changelog or Ed25519 commit history from the tracked source pin.
set -eu
LC_ALL=C;export LC_ALL
SELF=$(CDPATH='' cd "$(dirname "$0")" && pwd -P)
[ "$#" = 4 ] && [ "$1" = --root ] && [ "$3" = --out ] || exit 2
root=$2;out=$4
[ -d "$root" ] && [ -n "$out" ] && [ ! -e "$out" ] && [ ! -L "$out" ] || exit 2
root=$(CDPATH='' cd "$root" && pwd -P)
case "$out" in /*);;*)out=$PWD/$out;;esac
parent=$(CDPATH='' cd "$(dirname "$out")" && pwd -P);out=$parent/$(basename "$out")
case "$out/" in "$root/"*)exit 2;;esac
evidence_root=$root
. "$SELF/test-evidence-library.sh"
evidence_prepare_path || exit 2
w=$(mktemp -d "${TMPDIR:-/tmp}/upstream-notes-link.XXXXXX");evidence_work=$w;pending=
trap 'rc=$?;rm -rf "$w";[ -z "$pending" ] || rm -f "$pending";exit "$rc"' EXIT
sh "$SELF/snapshot.sh" --root "$root" --out "$w/source" || exit 2
snapshot_sha=$(evidence_hash "$w/source") || exit 2
subject=.
field() { printf '%s' "$1" | sh "$SELF/format.sh" encode; }
problem() { printf '%s\n' "$2";return "$1"; }
request() {
 url=$1;destination=$2;shift 2
 if ! code=$(curl -q --silent --show-error --proto '=https' --connect-timeout 10 --max-time 25 \
    --max-filesize 2000000 --output "$destination" --write-out '%{http_code}' --url "$url" "$@" 2> "$w/transport");then
  problem 2 'the HTTPS request for the pinned public upstream could not complete'
  return 2
 fi
 case "$code" in
  200);;
  404|410)problem 1 'the selected public upstream destination is missing';;
  *)problem 2 "the public upstream returned HTTP $code instead of readable content";;
 esac
}
known_hook() {
 subject=$1
 sh "$SELF/freeze-input.sh" "$root" "$w/source" "$subject" "$w/hook" &&
  [ "$(evidence_hash "$w/hook")" = "$2" ]
}
verify_swift() {
 if [ -e "$root/build/upstream-release-notes-url.sh" ] || [ -L "$root/build/upstream-release-notes-url.sh" ] ||
    ! known_hook scripts/upstream-release-notes-url.sh 1587a9be5c6928e5acf3cc7e2d09e40941e64e020a7aa1e8bf571854a5b9ee76;then
  problem 2 'the active Swift upstream hook differs from the reviewed tagged changelog format'
  return 2
 fi
 if ! sh "$SELF/freeze-input.sh" "$root" "$w/source" scripts/derive-upstream-version.sh "$w/derive" ||
    [ "$(evidence_hash "$w/derive")" != c40608c06fc8d4c1664bae87b95c9dff37348d10fab30bd566e516651550f369 ];then
  problem 2 'the tracked Swift version derivation differs from the reviewed pin reader'
  return 2
 fi
 sh "$SELF/freeze-input.sh" "$root" "$w/source" pins.env "$w/pins" ||
  { problem 2 'the tracked Swift version and pin metadata are unavailable';return 2; }
 awk '
 {line=$0;sub(/[ \t]+#.*$/,"",line);sub(/[ \t]+$/,"",line)}
 /^SWIFT_VERSION=/ {
  if(line!~/^SWIFT_VERSION="(0|[1-9][0-9]*)[.](0|[1-9][0-9]*)[.](0|[1-9][0-9]*)"$/)bad=1
  version=line;sub(/^SWIFT_VERSION="/,"",version);sub(/"$/,"",version);versions++
 }
 /^SWIFT_TAG=/ {if(line!="SWIFT_TAG=\"swift-${SWIFT_VERSION}-RELEASE\"")bad=1;tags++}
 /^SWIFT_SHA=/ {
  pin=line;sub(/^SWIFT_SHA="/,"",pin);sub(/"$/,"",pin)
  if(line!~/^SWIFT_SHA="[0-9a-f]+"$/ || length(pin)!=40)bad=1
  pins++
 }
 END{if(bad || versions!=1 || tags!=1 || pins!=1)exit 2;print version,pin}
 ' "$w/pins" > "$w/pin-fields" || { problem 2 'the tracked Swift version, tag and commit are unsupported';return 2; }
 read -r swift_version pinned_commit < "$w/pin-fields" || return 2
 tag=swift-$swift_version-RELEASE
 link=https://github.com/swiftlang/swift/blob/$tag/CHANGELOG.md
 raw=https://raw.githubusercontent.com/swiftlang/swift
 request "$link" "$w/page" --head || return $?
 request "$raw/refs/tags/$tag/CHANGELOG.md" "$w/content" || return $?
 request "$raw/$pinned_commit/CHANGELOG.md" "$w/pinned-content" || return $?
 cmp -s "$w/content" "$w/pinned-content" ||
  { problem 1 'the tagged Swift changelog differs from the pinned commit changelog';return 1; }
 if ! awk '
   /^#[ \t]+[Cc][Hh][Aa][Nn][Gg][Ee][Ll][Oo][Gg]/ {heading=1;next}
   heading && !/^[ \t]*#/ && /[[:alpha:]][[:alpha:]][[:alpha:]]/ {text=1}
   END{exit !(heading && text)}
  ' "$w/content";then
  problem 1 'the selected Swift changelog lacks readable text'
  return 1
 fi
 printf '%s\n' 'the exact public Swift link resolves and the tagged changelog has readable content matching the tracked pin'
}
verify_ed25519() {
 known_hook build/upstream-release-notes-url.sh dad38f1ec0ee57d0fcc04b0314292743e1b86e68a4e156726aec21e9f6cbe887 ||
  { problem 2 'the active Ed25519 upstream hook differs from the reviewed commit history format';return 2; }
 sh "$SELF/freeze-input.sh" "$root" "$w/source" UPSTREAM_COMMIT "$w/pin" ||
  { problem 2 'the tracked Ed25519 upstream commit pin is unavailable';return 2; }
 pinned_commit=$(tr -d '[:space:]' < "$w/pin") || return 2
 case "$pinned_commit" in *[!0-9a-f]*)problem 2 'the tracked Ed25519 pin requires one exact commit';return 2;;esac
 [ "${#pinned_commit}" = 40 ] || { problem 2 'the tracked Ed25519 pin requires one exact commit';return 2; }
 link=https://github.com/orlp/ed25519/commits/$pinned_commit
 request "$link" "$w/page" --head || return $?
 request "https://api.github.com/repos/orlp/ed25519/commits?sha=$pinned_commit&per_page=1" "$w/content" || return $?
 sh "$SELF/structured/read.sh" read-json "$w/content" --out "$w/history" ||
  { problem 2 'the public Ed25519 history response could not be parsed';return 2; }
 awk -F '\t' -v pin="$pinned_commit" '
  $1=="scalar" && $2=="$/0/sha" && $3=="string" && $4==pin {commit++}
  $1=="scalar" && $2=="$/0/commit/message" && $3=="string" && $4~/[^[:space:]]/ {message++}
  END{exit !(commit==1 && message==1)}
 ' "$w/history" || { problem 1 'the public history lacks readable content at the pinned Ed25519 commit';return 1; }
 printf '%s\n' 'the exact public Ed25519 history link resolves and contains the pinned commit message'
}
verify() {
 origin=$(sh "$SELF/git-read.sh" "$root" github-repository) ||
  { problem 2 'the supported upstream notes repository origin is unavailable';return 2; }
 case "$(printf '%s' "$origin" | tr '[:upper:]' '[:lower:]')" in
  mavergreen/swift)verify_swift;;
  mavergreen/ed25519)verify_ed25519;;
  *)problem 2 'the active upstream notes recipe has no approved public destination reader';;
 esac
}
status=0;link=;pinned_commit=
verify > "$w/detail" || status=$?
if ! sh "$SELF/snapshot.sh" --root "$root" --out "$w/after" || ! cmp -s "$w/source" "$w/after";then
 status=2
 echo 'tracked source changed during the upstream link check' > "$w/detail"
fi
case "$status" in
 0)verdict=pass;remedy=-;;
 1)verdict=fail;remedy='restore a public readable destination for the exact upstream pin';;
 *)status=2;verdict=blocked;remedy='restore the supported tracked source or public HTTPS evidence and retry';;
esac
detail=$(cat "$w/detail")
[ -n "$detail" ] || detail='the upstream link check could not complete'
{
 printf 'schema\tshipyard-policy/v1\nidentity\texecution-authority\tnone\nidentity\tsource-snapshot-sha256\t%s\n' "$snapshot_sha"
 if [ "$status" = 0 ];then
  content_sha=$(evidence_hash "$w/content") || exit 2
  printf 'identity\tupstream-link\t%s\nidentity\tupstream-commit\t%s\nidentity\tupstream-content-sha256\t%s\n' \
   "$(field "$link")" "$pinned_commit" "$content_sha"
 fi
 printf 'result\tnotes-link-readable\t%s\t%s\t%s\t%s\n' "$verdict" "$(field "$subject")" "$(field "$detail")" "$(field "$remedy")"
} > "$w/report"
printf 'end\t%s\n' "$(awk 'END{print NR-1}' "$w/report")" >> "$w/report"
sh "$SELF/format.sh" validate "$w/report"
pending=$(mktemp "$out.pending.XXXXXX");cp "$w/report" "$pending"
ln "$pending" "$out" || exit 2
rm "$pending";pending=
exit "$status"
