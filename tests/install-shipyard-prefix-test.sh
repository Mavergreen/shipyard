#!/bin/sh
# platform: host-agnostic
#   usage: install-shipyard-prefix-test.sh
#          scripts/install-shipyard-prefix.sh links bin/ less the manifest's exports-exclude, as the
#          mavergreen helper does: a plain entry matches one name exactly, and the entry bin/ keeps
#          every name out. The cmake build is stubbed; tests/linux-shipyard-prefix-test.sh runs it for real.
#          Exit 0 clean, 1 on failure.
set -eu
here="$(cd "$(dirname "$0")" && pwd)"
w="$(mktemp -d "${TMPDIR:-/tmp}/install-shipyard-prefix.XXXXXX")"; trap 'rm -rf "$w"' EXIT
fail() { echo "FAIL: $1"; exit 1; }
fake="$w/scripts"; mkdir -p "$fake"
cp "$here/../scripts/install-shipyard-prefix.sh" "$here/../scripts/mavericks_fetch.sh" "$fake/"
mkdir "$fake/lib"; cp "$here/../scripts/lib/sudo-opt-in.sh" "$fake/lib/"
cat > "$fake/stage-shipyard-prefix.sh" <<'EOF'
#!/bin/sh
set -eu
mkdir -p "$2"; printf '%s\n' "$2"
EOF
cat > "$fake/package-pkg.sh" <<'EOF'
#!/bin/sh
set -eu
while [ $# -gt 0 ]; do
  case "$1" in --tree-only) t="$2" ;; esac
  shift
done
mkdir -p "$t/bin"
for c in cmake ctest shipyard-cmake; do printf '#!/bin/sh\n' > "$t/bin/$c"; done
{ printf '<?xml version="1.0" encoding="UTF-8"?>\n<plist version="1.0">\n<dict>\n'
  printf '  <key>exports-exclude</key>\n  <array>\n'
  printf '%s' "$ISP_EXCLUDE" | while IFS= read -r e; do printf '    <string>%s</string>\n' "$e"; done
  printf '  </array>\n</dict>\n</plist>\n'; } > "$t/mavergreen.plist"
EOF
nl='
'
farm() {  # $1 = case name, $2 = newline-separated exclude entries: the names linked into the farm, space-separated
  ISP_EXCLUDE="$2" SUDO= sh "$fake/install-shipyard-prefix.sh" --root "$w/$1" --version 1 > /dev/null 2> "$w/$1.err" \
    || fail "$1: install-shipyard-prefix failed: $(cat "$w/$1.err")"
  _l="$(cd "$w/$1/usr/local/mavergreen/bin" && ls)" || fail "$1: no farm bin directory"
  printf '%s' "$_l" | tr '\n' ' '
}
got="$(farm plain "bin/cmake${nl}bin/ctest$nl")" || exit 1
[ "$got" = "shipyard-cmake" ] || fail "plain entries keep exactly their names out: got [$got]"
got="$(farm dir "bin/$nl")" || exit 1
[ "$got" = "" ] || fail "the entry bin/ keeps every name in bin out of the farm: got [$got]"
got="$(farm noslash "bin$nl")" || exit 1
[ "$got" = "cmake ctest shipyard-cmake" ] || fail "the entry bin, without a trailing /, names no directory and excludes nothing: got [$got]"
got="$(farm prefix "bin/c$nl")" || exit 1
[ "$got" = "cmake ctest shipyard-cmake" ] || fail "a plain entry is not a prefix: bin/c must not exclude bin/cmake: got [$got]"
echo "PASS: install-shipyard-prefix"
