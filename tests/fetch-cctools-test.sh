#!/bin/sh
# platform: host-agnostic
#   usage: fetch-cctools-test.sh
# spec: scripts/fetch_cctools.sh header -- the pinned release's Linux archive, whose root is cctools/, is verified against the
#       release's SHA256SUMS and unpacked to DEST, which is then reused, with nothing fetched; a moved pin replaces it; a tampered or
#       unlisted archive, one without nmedit, a malformed pin and an unknown host fail. The release is a file:// fixture
#       tree (MAVERGREEN_RELEASES), so nothing reaches the network.
set -eu
HERE=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
ROOT=$(CDPATH= cd -- "$HERE/.." && pwd)
T=$(mktemp -d "${TMPDIR:-/tmp}/fetch-cctools.XXXXXX")
trap 'rm -rf "$T"' EXIT
T=$(cd "$T" && pwd -P)
fails=0
pass() { echo "PASS: $*"; }
fail() { echo "FAIL: $*"; [ ! -f "$T/err" ] || sed 's/^/    | /' "$T/err"; fails=$((fails + 1)); }
sha() { if command -v sha256sum >/dev/null 2>&1; then sha256sum "$1"; else shasum -a 256 "$1"; fi | cut -c1-64; }
MAVERGREEN_TAR_CACHE="$T/tars"; MAVERGREEN_RELEASES="file://$T/rel"; CCTOOLS_HOST=linux
export MAVERGREEN_TAR_CACHE MAVERGREEN_RELEASES CCTOOLS_HOST
serve() {  # serve VERSION TOOL...: a release whose Linux archive holds cctools/bin/TOOL, each printing VERSION
  v=$1; shift
  rel="$T/rel/Mavergreen/cctools/releases/download/$v"; asset="cctools-$v-linux-x86_64.tar.gz"
  rm -rf "$T/a" "$rel"; mkdir -p "$T/a/cctools/bin" "$rel"
  for t in "$@"; do printf '#!/bin/sh\necho %s\n' "$v" >"$T/a/cctools/bin/$t"; chmod +x "$T/a/cctools/bin/$t"; done
  (cd "$T/a" && tar -czf "$rel/$asset" cctools) || exit 1
  printf '%s  %s\n' "$(sha "$rel/$asset")" "$asset" >"$rel/SHA256SUMS"
}
fetch() { rc=0; out=$(env "$@" sh "$ROOT/scripts/fetch_cctools.sh" "$T/pin" "$T/out dir/cctools" 2>"$T/err") || rc=$?; }
mkdir -p "$T/pin"

serve 1.0-mavericks.1 ld nmedit
serve 1.0-mavericks.2 ld nmedit
echo 1.0-mavericks.1 >"$T/pin/version"
fetch
if [ "$rc" = 0 ] && [ "$out" = "$T/out dir/cctools" ] && [ "$("$out/bin/ld")" = 1.0-mavericks.1 ] && [ -x "$out/bin/nmedit" ]; then
  pass 'the pinned Linux archive is unpacked to DEST, which is all it prints'
else fail "Linux fetch: exit $rc, printed '$out'"; fi

mv "$T/rel" "$T/rel.x"; rm -rf "$T/tars"
fetch
[ "$rc" = 0 ] && [ "$out" = "$T/out dir/cctools" ] && pass 'a DEST at the pinned release is reused with nothing fetched' ||
  fail "reuse: exit $rc, printed '$out'"
cp -Rp "$T/out dir/cctools" "$T/copied"
rc=0; out=$(sh "$ROOT/scripts/fetch_cctools.sh" "$T/pin" "$T/copied" 2>"$T/err") || rc=$?
[ "$rc" = 0 ] && pass 'and so is a copy of one, as on a guest handed the tree' || fail "copied: exit $rc"
rm "$T/copied/bin/nmedit"
rc=0; out=$(sh "$ROOT/scripts/fetch_cctools.sh" "$T/pin" "$T/copied" 2>"$T/err") || rc=$?
[ "$rc" = 1 ] && pass 'a DEST that lost a tool is not reused' || fail "lost tool: exit $rc, want 1"
mv "$T/rel.x" "$T/rel"

for gone in nmedit ld; do
  mv "$T/out dir/cctools/bin/$gone" "$T/gone-$gone"
  fetch
  [ "$rc" = 0 ] && [ -x "$T/out dir/cctools/bin/ld" ] && [ -x "$T/out dir/cctools/bin/nmedit" ] &&
    pass "a DEST that lost bin/$gone is fetched again whole" || fail "repair of bin/$gone: exit $rc"
done

echo 1.0-mavericks.2 >"$T/pin/version"
fetch
[ "$rc" = 0 ] && [ "$("$T/out dir/cctools/bin/ld")" = 1.0-mavericks.2 ] && pass 'a moved pin replaces DEST' || fail "moved pin: exit $rc"

serve 1.0-mavericks.3 ld nmedit
echo 1.0-mavericks.3 >"$T/pin/version"
echo tampered >>"$rel/$asset"
fetch
[ "$rc" = 1 ] && [ -z "$out" ] && grep -q "could not fetch and verify" "$T/err" && pass 'an archive that does not match its SHA256SUMS digest fails' || fail "tampered: exit $rc, printed '$out', want 1"
: >"$rel/SHA256SUMS"
fetch
[ "$rc" = 1 ] && [ -z "$out" ] && grep -q "$asset is not listed" "$T/err" && pass 'an archive SHA256SUMS does not list fails, naming it' ||
  fail "unlisted: exit $rc"

serve 1.0-mavericks.4 ld
echo 1.0-mavericks.4 >"$T/pin/version"
fetch
[ "$rc" = 1 ] && [ -z "$out" ] && grep -q 'bin/nmedit' "$T/err" && pass 'a release without nmedit fails, naming it' || fail "no nmedit: exit $rc"

printf '../evil\n' >"$T/pin/version"
fetch
[ "$rc" = 2 ] && [ -z "$out" ] && pass 'a malformed pin is a usage error' || fail "malformed pin: exit $rc, want 2"
echo 1.0-mavericks.2 >"$T/pin/version"
fetch CCTOOLS_HOST=beos
[ "$rc" = 2 ] && pass 'an unknown CCTOOLS_HOST is a usage error' || fail "unknown host: exit $rc, want 2"

# spec: scripts/fetch_cctools.sh header -- a Mac's pkg comes through fetch_product_pkg.sh, which a stub stands in for here:
#       like the real one it keeps a DEST its DEST.stamp vouches for, whatever DEST has lost
mkdir -p "$T/s"
cp "$ROOT/scripts/"*.sh "$T/s/"
cat >"$T/s/fetch_product_pkg.sh" <<'S'
#!/bin/sh
echo "$*" >>"$STUB_LOG"
[ ! -f "$3.stamp" ] || { echo "already extracted" >&2; exit 0; }
sleep 1
mkdir -p "$3/bin"
for t in ld nmedit; do printf '#!/bin/sh\necho mac %s\n' "$2" >"$3/bin/$t"; chmod +x "$3/bin/$t"; done
echo stamp >"$3.stamp"
S
STUB_LOG="$T/log"; export STUB_LOG
: >"$STUB_LOG"
M="$T/mac/cctools"
macfetch() { rc=0; out=$(CCTOOLS_HOST=${1:-mac} sh "$T/s/fetch_cctools.sh" "$T/pin" "$M" 2>"$T/err") || rc=$?; }
pids=
for i in 1 2 3 4; do (CCTOOLS_HOST=mac sh "$T/s/fetch_cctools.sh" "$T/pin" "$M" >"$T/par$i" 2>&1) & pids="$pids $!"; done
rc=0; for p in $pids; do wait "$p" || rc=1; done
[ "$rc" = 0 ] && [ "$(cat "$STUB_LOG")" = "cctools 1.0-mavericks.2 $M" ] && [ "$(cat "$T/par4")" = "$M" ] &&
  pass "a Mac takes the pinned release's pkg, once however many calls ask at a time" || { fail "parallel Mac calls: exit $rc"; cat "$STUB_LOG"; }
mv "$M/bin/nmedit" "$T/gone-mac"
macfetch
[ "$rc" = 0 ] && [ -x "$M/bin/nmedit" ] && pass 'a Mac DEST that lost a tool is fetched again whole' || fail "Mac repair: exit $rc"
macfetch linux
[ "$rc" = 0 ] && [ "$("$M/bin/ld")" = 1.0-mavericks.2 ] && macfetch && [ "$rc" = 0 ] && [ "$("$M/bin/ld")" = 'mac 1.0-mavericks.2' ] &&
  pass "a DEST made for the other host is replaced, each way" || fail "host switch: exit $rc"

[ "$fails" = 0 ] || { echo "$fails failed"; exit 1; }
