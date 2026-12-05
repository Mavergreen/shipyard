#!/bin/sh
# platform: host-agnostic
# spec: tests/policy-upstream-hook-fixture-test.sh -- run only the reviewed Tailscale hook and its tracked fixture, under a local-file transport.
set -eu
LC_ALL=C;export LC_ALL
SELF=$(CDPATH='' cd "$(dirname "$0")" && pwd -P)
SCRIPTS=$SELF/..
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
w=$(mktemp -d "${TMPDIR:-/tmp}/upstream-hook-fixture.XXXXXX");evidence_work=$w;pending=
trap 'rc=$?;rm -rf "$w";[ -z "$pending" ] || rm -f "$pending";exit "$rc"' EXIT
sh "$SELF/snapshot.sh" --root "$root" --out "$w/source" || exit 2
snapshot_sha=$(evidence_hash "$w/source") || exit 2
field() { printf '%s' "$1" | sh "$SELF/format.sh" encode; }
blocked() { printf '%s\n' "$1";return 2; }
offline() {
 env -i PATH="$w/bin:$PATH" LC_ALL=C TMPDIR="$w" SHIPYARD_SCRIPTS="$SCRIPTS" \
  SHIPYARD_HOOK_FIXTURE_CURL="$fixture_curl" TAILSCALE_CHANGELOG_SOURCE="$source_url" \
  SHIPYARD_FETCH_TRIES=1 SHIPYARD_FETCH_BACKOFF=0 sh "$@"
}
verify() {
 origin=$(sh "$SELF/git-read.sh" "$root" github-repository) ||
  { blocked 'the known Tailscale hook repository origin is unavailable';return 2; }
 if [ "$(printf '%s' "$origin" | tr '[:upper:]' '[:lower:]')" != mavergreen/tailscale ];then
  blocked 'this hook fixture is supported for the reviewed Tailscale repository'
  return 2
 fi
 fixture_curl=$(command -v curl) || { blocked 'curl with local-file protocol support is unavailable';return 2; }
 mkdir -p "$w/bin" "$w/staged/build" "$w/staged/tests/fixtures" || return 2
 # spec: tests/fixtures/policy/upstream-hook -- exact product inputs at Mavergreen/tailscale 6243522a6b24115899b1fafb298c9a375d891eb1.
 while read -r path expected;do
  if ! sh "$SELF/freeze-input.sh" "$root" "$w/source" "$path" "$w/staged/$path" ||
     [ "$(evidence_hash "$w/staged/$path")" != "$expected" ];then
   blocked 'supported frozen fixture inputs are missing or differ from the reviewed hook, launcher, test or changelog'
   return 2
  fi
 done <<EOF_INPUTS
build/msc.sh 31f2236e301c132994151d3c93768c63965c355e91b4b72809e81fd9caf61308
build/upstream-release-notes-url.sh 6840dd89756e602931e083292398b694d69604a51eefa001a11da37b3370935d
tests/upstream-release-notes-url-test.sh 063a63d716f9c78b6c55f3705596583b8b3dcee79ec21055d88fc4ba1756d9df
tests/fixtures/changelog.html 32cece38f9e19c2745132cf259cad9b440556a155a9786242b83cf31d03eefa8
EOF_INPUTS
 # spec: https://tailscale.com/changelog -- retained excerpt contains only the original client anchor and version heading markup.
 cp "$SELF/fixtures/tailscale-changelog-excerpt.html" "$w/excerpt.html" || return 2
 [ "$(evidence_hash "$w/excerpt.html")" = 686432e9869f876f98499ec21a1ffdcb31c0fbe44ac6585d0a29ccc362f06bf9 ] ||
  { blocked 'the reviewed public changelog excerpt is unavailable';return 2; }
 if ! sh "$SCRIPTS/check-shell-portability.sh" "$w/staged/build/upstream-release-notes-url.sh" \
      "$w/staged/tests/upstream-release-notes-url-test.sh" > "$w/shell-log" 2>&1;then
  echo 'the reviewed hook or its test fails the shared Mavericks shell portability check'
  return 1
 fi
 cat > "$w/bin/curl" <<'EOF_CURL'
#!/bin/sh
exec "$SHIPYARD_HOOK_FIXTURE_CURL" -q "$@" --proto '=file' --proto-redir '=file'
EOF_CURL
 chmod 755 "$w/bin/curl" || return 2
 source_url=file://"$w/excerpt.html"
 if ! offline "$w/staged/tests/upstream-release-notes-url-test.sh" > "$w/product-test" 2>&1;then
  echo 'the reviewed product hook fixture did not pass offline'
  return 1
 fi
 hook=$w/staged/build/upstream-release-notes-url.sh
 if ! offline "$hook" 1.104.5 > "$w/exact" 2> "$w/exact-log" ||
    [ "$(cat "$w/exact")" != 'https://tailscale.com/changelog#2026-11-02-client' ] || [ -s "$w/exact-log" ] ||
    ! offline "$hook" 1.104.3 > "$w/fallback" 2> "$w/fallback-log" ||
    [ "$(cat "$w/fallback")" != 'https://tailscale.com/changelog#client' ] ||
    ! grep -q 'no changelog entry' "$w/fallback-log";then
  echo 'the hook failed the real-page fixture exact anchor or missing-entry fallback'
  return 1
 fi
 echo 'the reviewed hook and committed offline tests pass the exact date anchor and diagnostic fallback'
}
status=0
verify > "$w/detail" || status=$?
if ! sh "$SELF/snapshot.sh" --root "$root" --out "$w/after" || ! cmp -s "$w/source" "$w/after";then
 status=2
 echo 'the tracked hook fixture inputs changed during verification' > "$w/detail"
fi
case "$status" in
 0)verdict=pass;remedy=-;;
 1)verdict=fail;remedy='restore the reviewed portable hook behavior and its offline fixture';;
 *)status=2;verdict=blocked;remedy='supply the exact tracked hook, launcher and product fixture';;
esac
detail=$(cat "$w/detail")
[ -n "$detail" ] || detail='native fixture verification could not complete'
printf 'schema\tshipyard-policy/v1\nidentity\texecution-authority\tnone\nidentity\tsource-snapshot-sha256\t%s\n' "$snapshot_sha" > "$w/report"
printf 'result\thook-fixture-tested\t%s\tbuild/upstream-release-notes-url.sh\t%s\t%s\nend\t3\n' \
 "$verdict" "$(field "$detail")" "$(field "$remedy")" >> "$w/report"
sh "$SELF/format.sh" validate "$w/report"
pending=$(mktemp "$out.pending.XXXXXX");cp "$w/report" "$pending"
ln "$pending" "$out" || exit 2
rm "$pending";pending=
exit "$status"
