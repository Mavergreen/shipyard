#!/bin/sh
# platform: host-agnostic
#   usage: fetch-transient-test.sh
#          fetch-release-pkg.sh and fetch_drydock.sh against a fake curl: an HTTP 618 or a reset once, then
#          success, passes after one retry; a 404 or 403 is not retried; every failure names its curl exit
#          and HTTP status.
set -eu
here="$(cd "$(dirname "$0")" && pwd)"
SC="$here/../scripts"
passed=
work="$(mktemp -d "${TMPDIR:-/tmp}/fetch-transient-test.XXXXXX")"
trap 'rc=$?; rm -rf "$work"; [ "$rc" -ne 0 ] || [ -n "$passed" ] || rc=1; exit $rc' EXIT

fail() { echo "FAIL: fetch-transient-test: $*" >&2; [ ! -f "$work/err" ] || sed 's/^/    | /' "$work/err" >&2; exit 1; }
sha() { if command -v sha256sum >/dev/null 2>&1; then sha256sum "$1"; else shasum -a 256 "$1"; fi | cut -c1-64; }

mkdir -p "$work/bin" "$work/files"
cat > "$work/bin/curl" <<'STUB'
#!/bin/sh
n=$(( $(wc -l < "$FAKE/calls") + 1 ))
printf '%s\n' "$*" >> "$FAKE/args"
out=; url=
while [ $# -gt 0 ]; do
  case $1 in -o) out=$2; shift ;; -*) ;; *) url=$1 ;; esac
  shift
done
printf '%s\n' "$url" >> "$FAKE/calls"
line=$(sed -n "${n}p" "$FAKE/plan"); [ -n "$line" ] || line="0 200"
rc=${line%% *}; http=${line#* }
if [ "$rc" = 0 ]; then cat "$FAKE/files/${url##*/}" > "$out"; else printf 'partial' > "$out"; fi
printf '%s %s' "$http" "${FAKE_AT:-$url}"
[ "$rc" != 22 ] || echo "curl: (22) The requested URL returned error: $http" >&2
exit "$rc"
STUB
chmod +x "$work/bin/curl"

printf 'the pkg\n' > "$work/files/x-1.pkg"
printf '%s  x-1.pkg\n' "$(sha "$work/files/x-1.pkg")" > "$work/files/SHA256SUMS"
REL=https://example.invalid
export FAKE="$work" PATH="$work/bin:$PATH" SHIPYARD_FETCH_BACKOFF=0 MAVERGREEN_RELEASES="$REL"

plan() { printf '%s\n' "$@" > "$work/plan"; : > "$work/calls"; rm -rf "$work/dl"; }
calls() { wc -l < "$work/calls" | tr -d ' '; }
pkg() { rc=0; sh "$SC/fetch-release-pkg.sh" x 1 x-1.pkg "$work/dl" >"$work/out" 2>"$work/err" || rc=$?; }
SUMS="$REL/Mavergreen/x/releases/download/1/SHA256SUMS"
PKG="$REL/Mavergreen/x/releases/download/1/x-1.pkg"

plan "22 618" "0 200" "0 200"
pkg
[ "$rc" -eq 0 ] || fail "an HTTP 618 once, then success: exit $rc"
[ "$(calls)" -eq 3 ] || fail "an HTTP 618 once: $(calls) curl calls, want 3"
grep -qx "shipyard_curl: $SUMS: HTTP 618; retry 1 of 7 in 2s" "$work/err" || fail "an HTTP 618 once: no retry line"
[ "$(sed -n 1p "$work/calls")" = "$SUMS" ] && [ "$(sed -n 2p "$work/calls")" = "$SUMS" ] \
  || fail "the retry of an HTTP 618 does not restart from the release URL"

plan "0 200" "56 000" "0 200"
pkg
[ "$rc" -eq 0 ] || fail "a reset once, then success: exit $rc"
[ "$(calls)" -eq 3 ] || fail "a reset once: $(calls) curl calls, want 3"
grep -qx "shipyard_curl: $PKG: curl exit 56; retry 1 of 7 in 2s" "$work/err" || fail "a reset once: no retry line"

plan "0 200" "22 404" "0 200"
pkg
[ "$rc" -eq 1 ] || fail "a 404 on the pkg: exit $rc, want 1"
[ "$(calls)" -eq 2 ] || fail "a 404 was retried: $(calls) curl calls, want 2"
grep -qx "fetch-release-pkg: could not fetch and verify $PKG: curl exit 22, HTTP 404" "$work/err" \
  || fail "a 404 on the pkg does not name its cause"

plan "22 403" "0 200"
pkg
[ "$rc" -eq 1 ] || fail "a 403 on SHA256SUMS: exit $rc, want 1"
[ "$(calls)" -eq 1 ] || fail "a 403 was retried: $(calls) curl calls, want 1"
grep -qx "fetch-release-pkg: could not fetch $SUMS: curl exit 22, HTTP 403" "$work/err" \
  || fail "a 403 on SHA256SUMS does not name its cause"

plan "22 618" "22 618" "22 618" "22 618" "22 618" "22 618" "22 618"
pkg
[ "$rc" -eq 1 ] || fail "an HTTP 618 that never clears: exit $rc, want 1"
[ "$(calls)" -eq 7 ] || fail "an HTTP 618 that never clears: $(calls) curl calls, want 7"
grep -qx "fetch-release-pkg: could not fetch $SUMS: curl exit 22, HTTP 618" "$work/err" \
  || fail "an HTTP 618 that never clears does not name its cause"

plan "22 618" "22 618" "22 618" "22 618" "22 618" "22 618" "22 618"
FAKE_AT='https://objects.example.invalid/x-1.pkg?jwt=secret'; export FAKE_AT; pkg; unset FAKE_AT
grep -qx "fetch-release-pkg: could not fetch $SUMS: curl exit 22, HTTP 618, at https://objects.example.invalid/x-1.pkg" "$work/err" \
  || fail "a failure after a redirect does not name where it ended, without the query"
grep -q "Cache-Control: no-cache" "$work/args" || fail "shipyard_curl does not ask for an uncached answer"
[ "$(sort -u "$work/calls")" = "$SUMS" ] || fail "a retry did not restart from the release URL"

mkdir -p "$work/a/drydock-9.9.9/bin" "$work/pin"
printf '#!/bin/sh\n' > "$work/a/drydock-9.9.9/bin/drydock-objc"; chmod +x "$work/a/drydock-9.9.9/bin/drydock-objc"
asset=drydock-9.9.9-linux-x86_64.tar.gz
(cd "$work/a" && tar -czf "$work/files/$asset" drydock-9.9.9) || fail "cannot make the drydock fixture"
printf '%s  %s\n' "$(sha "$work/files/$asset")" "$asset" > "$work/files/SHA256SUMS"
printf 'v9.9.9\n' > "$work/pin/version"
drydock() {
  rc=0
  env MAVERGREEN_DRYDOCK_HOST=linux MAVERGREEN_DRYDOCK_CACHE="$work/dcache" \
    sh "$SC/fetch_drydock.sh" "$work/pin" >"$work/out" 2>"$work/err" || rc=$?
  rm -rf "$work/dcache"
}
DURL="$REL/Mavergreen/drydock/releases/download/v9.9.9"

plan "0 200" "22 618" "0 200"
drydock
[ "$rc" -eq 0 ] || fail "fetch_drydock, an HTTP 618 once on the archive: exit $rc"
grep -qx "shipyard_curl: $DURL/$asset: HTTP 618; retry 1 of 7 in 2s" "$work/err" || fail "fetch_drydock: no retry line for an HTTP 618"

plan "0 200" "22 403"
drydock
[ "$rc" -eq 1 ] || fail "fetch_drydock, a 403 on the archive: exit $rc, want 1"
[ "$(calls)" -eq 2 ] || fail "fetch_drydock retried a 403: $(calls) curl calls, want 2"
grep -qx "fetch_drydock: could not fetch and verify $DURL/$asset: curl exit 22, HTTP 403" "$work/err" \
  || fail "fetch_drydock: a 403 on the archive does not name its cause"

plan "7 000" "7 000" "7 000" "7 000" "7 000" "7 000" "7 000"
drydock
[ "$rc" -eq 1 ] || fail "fetch_drydock, SHA256SUMS unreachable: exit $rc, want 1"
grep -qx "shipyard_fetch: could not fetch $DURL/SHA256SUMS: curl exit 7, HTTP 000" "$work/err" \
  || fail "fetch_drydock: an unreachable SHA256SUMS does not name its cause"

passed=1; echo "PASS: fetch-transient-test"
