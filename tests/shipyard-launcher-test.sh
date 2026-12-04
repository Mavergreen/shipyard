#!/bin/sh
# platform: host-agnostic
#   usage: shipyard-launcher-test.sh
#          Drives scripts/shipyard-launcher.sh, installed as <root>/shipyard/bin/shipyard-{cmake,ctest,
#          cpack}, against stub tools in <root>/cmake/bin. Exit 0 clean, 1 on failure.
# spec: 2026-10-09 C4
set -eu
here="$(cd "$(dirname "$0")" && pwd)"; src="$(cd "$here/.." && pwd)"
L="$src/scripts/shipyard-launcher.sh"
_tmp="${TMPDIR:-/tmp}"
w="$(mktemp -d "${_tmp%/}/shipyard-launcher.XXXXXX")"; trap 'rm -rf "$w"' EXIT
# platform: the launcher resolves its own links physically, and macOS's TMPDIR is under /var, itself a
#           link to /private/var, so every expected path is the physical one.
w="$(cd -P "$w" && pwd)"
root="$w/mg"
fails=0
fail() { echo "FAIL: $*"; fails=$((fails + 1)); }

mkdir -p "$root/shipyard/bin" "$root/cmake/bin" "$root/bin"
runtime="$root/shipyard/share/cmake/MavericksShipyard/scripts/policy"
mkdir -p "$runtime"
cp "$src/scripts/policy/build-root-default.sh" "$runtime/"
without() (
  name=$1; shift
  unset "$name"
  exec env "$@"
)
for t in cmake ctest cpack; do
  cp "$L" "$root/shipyard/bin/shipyard-$t"; chmod +x "$root/shipyard/bin/shipyard-$t"
  cat > "$root/cmake/bin/$t" <<EOF
#!/bin/sh
echo "tool=$t"
for a in "\$@"; do echo "arg=[\$a]"; done
echo "CMAKE_PREFIX_PATH=\${CMAKE_PREFIX_PATH-<unset>}"
EOF
  chmod +x "$root/cmake/bin/$t"
  ln -s "shipyard-$t" "$root/shipyard/bin/$t"
  ln -s "../shipyard/bin/shipyard-$t" "$root/bin/shipyard-$t"
done
sy="$root/shipyard"

expect() {  # $1 = what  $2 = expected stdout; the rest is the command
  _what="$1"; _want="$2"; shift 2
  _rc=0; _got="$("$@" 2>&1)" || _rc=$?
  [ "$_rc" -eq 0 ] || { fail "$_what: exit $_rc: $_got"; return 0; }
  [ "$_got" = "$_want" ] || fail "$_what: got
$_got
want
$_want"
}
nl='
'
args_out="arg=[a b]${nl}arg=[]${nl}arg=[c]"

expect "shipyard-cmake runs cmake with its args intact and appends shipyard to an unset CMAKE_PREFIX_PATH" \
  "tool=cmake${nl}${args_out}${nl}CMAKE_PREFIX_PATH=$sy" \
  without CMAKE_PREFIX_PATH "$sy/bin/shipyard-cmake" "a b" "" c
expect "an empty CMAKE_PREFIX_PATH gets no leading colon" \
  "tool=cmake${nl}CMAKE_PREFIX_PATH=$sy" \
  env CMAKE_PREFIX_PATH= "$sy/bin/shipyard-cmake"
expect "a caller's CMAKE_PREFIX_PATH stays first" \
  "tool=cmake${nl}CMAKE_PREFIX_PATH=/dev/p:$sy" \
  env CMAKE_PREFIX_PATH=/dev/p "$sy/bin/shipyard-cmake"
for t in ctest cpack; do
  expect "shipyard-$t runs $t with its args intact and leaves CMAKE_PREFIX_PATH alone" \
    "tool=$t${nl}${args_out}${nl}CMAKE_PREFIX_PATH=/dev/p" \
    env CMAKE_PREFIX_PATH=/dev/p "$sy/bin/shipyard-$t" "a b" "" c
done

expect "through the farm link it still finds <root>/cmake" \
  "tool=cmake${nl}CMAKE_PREFIX_PATH=$sy" \
  without CMAKE_PREFIX_PATH "$root/bin/shipyard-cmake"
mkdir -p "$w/rust/bin"
ln -s "$root/bin/shipyard-cmake" "$w/rust/bin/shipyard-cmake"
ln -s shipyard-cmake "$w/rust/bin/cmake"
expect "through a second link in another directory (rust's <dir>/cmake -> shipyard-cmake) it still finds <root>/cmake" \
  "tool=cmake${nl}CMAKE_PREFIX_PATH=$sy" \
  without CMAKE_PREFIX_PATH "$w/rust/bin/cmake"
expect "found on PATH it still finds <root>/cmake" \
  "tool=ctest${nl}CMAKE_PREFIX_PATH=<unset>" \
  without CMAKE_PREFIX_PATH PATH="$root/bin:/usr/bin:/bin" shipyard-ctest
expect "run by a relative path it still finds <root>/cmake" \
  "tool=cmake${nl}CMAKE_PREFIX_PATH=$sy" \
  sh -c 'cd "$1" && unset CMAKE_PREFIX_PATH && exec ./shipyard-cmake' sh "$root/bin"
# platform: a relative $0 with no leading ./ resolves to bin/../shipyard/bin, which an exported CDPATH
#           would send to the decoy's copy of that path, printing it.
mkdir -p "$w/decoy/bin" "$w/decoy/shipyard/bin"
expect "run by a relative path with CDPATH exported it still finds <root>/cmake" \
  "tool=cmake${nl}CMAKE_PREFIX_PATH=$sy" \
  sh -c 'cd "$1" && CDPATH="$2" && export CDPATH && unset CMAKE_PREFIX_PATH && exec bin/shipyard-cmake' sh "$root" "$w/decoy"
for t in cmake ctest cpack; do
  want="tool=$t${nl}CMAKE_PREFIX_PATH=<unset>"
  [ "$t" != cmake ] || want="tool=cmake${nl}CMAKE_PREFIX_PATH=$sy"
  expect "the compatibility link shipyard/bin/$t behaves as shipyard-$t" "$want" \
    without CMAKE_PREFIX_PATH "$sy/bin/$t"
done

rc=0; out="$(sh "$L" 2>&1)" || rc=$?
[ "$rc" -eq 2 ] || fail "run under any name but the three, the launcher must exit 2; got $rc: $out"

mv "$root/cmake" "$w/cmake-aside"
for t in cmake ctest cpack; do
  rc=0; out="$(SHIPYARD_LAUNCHER_HOST=mac "$root/bin/shipyard-$t" --version 2>"$w/err")" || rc=$?
  want="shipyard-$t: shipyard needs the Mavergreen cmake product, which isn't installed: https://github.com/Mavergreen/cmake/releases/latest -- install it, then run this again."
  [ "$rc" -eq 1 ] || fail "with no cmake product, shipyard-$t must exit 1; got $rc"
  [ -z "$out" ] || fail "with no cmake product, shipyard-$t must print nothing on stdout; got: $out"
  [ "$(cat "$w/err")" = "$want" ] || fail "with no cmake product, shipyard-$t must say exactly
$want
got
$(cat "$w/err")"
done

mkdir -p "$w/host/bin"
for t in cmake ctest cpack; do
  sed "s/^echo \"tool=/echo \"host-tool=/" "$w/cmake-aside/bin/$t" > "$w/host/bin/$t"; chmod +x "$w/host/bin/$t"
done
hp="$sy/bin:$w/rust/bin:$root/bin:$w/host/bin:/usr/bin:/bin"
expect "on Linux with no cmake product, shipyard-cmake runs the cmake on PATH, skipping links to launchers" \
  "host-tool=cmake${nl}${args_out}${nl}CMAKE_PREFIX_PATH=$sy" \
  without CMAKE_PREFIX_PATH SHIPYARD_LAUNCHER_HOST=linux PATH="$hp" "$root/bin/shipyard-cmake" "a b" "" c
for t in ctest cpack; do
  expect "on Linux with no cmake product, shipyard-$t runs the $t on PATH" \
    "host-tool=$t${nl}CMAKE_PREFIX_PATH=<unset>" \
    without CMAKE_PREFIX_PATH SHIPYARD_LAUNCHER_HOST=linux PATH="$hp" "$sy/bin/$t"
done
mkdir -p "$w/tools"
for t in readlink uname; do ln -s "$(command -v "$t")" "$w/tools/$t"; done
rc=0; out="$(env SHIPYARD_LAUNCHER_HOST=linux PATH="$sy/bin:$w/rust/bin:$root/bin:$w/tools" "$root/bin/shipyard-cmake" 2>"$w/err")" || rc=$?
[ "$rc" -eq 1 ] && [ -z "$out" ] && grep -q "no cmake on PATH" "$w/err" \
  || fail "on Linux with no cmake product and only launchers on PATH, shipyard-cmake must refuse, not run itself; got $rc: $out $(cat "$w/err")"
mkdir -p "$w/copy/bin"
cp "$L" "$w/copy/bin/cmake"; chmod +x "$w/copy/bin/cmake"
expect "on Linux a copy of the launcher named cmake on PATH is passed over, not run" \
  "host-tool=cmake${nl}CMAKE_PREFIX_PATH=$sy" \
  without CMAKE_PREFIX_PATH SHIPYARD_LAUNCHER_HOST=linux PATH="$w/copy/bin:$w/host/bin:/usr/bin:/bin" "$root/bin/shipyard-cmake"
mkdir -p "$w/standin/bin" "$w/forkin/bin" "$w/nest/bin"
printf '#!/bin/sh\nexec "%s" "$@"\n' "$root/bin/shipyard-cmake" > "$w/standin/bin/cmake"
printf '#!/bin/sh\n"%s" "$@"\n' "$root/bin/shipyard-cmake" > "$w/forkin/bin/cmake"
chmod +x "$w/standin/bin/cmake" "$w/forkin/bin/cmake"
for s in standin forkin; do
  rc=0; out="$(env SHIPYARD_LAUNCHER_HOST=linux PATH="$w/$s/bin:$w/host/bin:/usr/bin:/bin" "$root/bin/shipyard-cmake" 2>"$w/err")" || rc=$?
  [ "$rc" -eq 1 ] && [ -z "$out" ] && [ "$(wc -l < "$w/err" | tr -d ' ')" = 1 ] \
    && command grep -q "loop" "$w/err" && command grep -qF "$w/$s/bin/cmake" "$w/err" \
    || fail "a stand-in cmake ($s) that runs shipyard-cmake must be refused in one line naming the loop and $w/$s/bin/cmake; got $rc: $out $(cat "$w/err")"
done
printf '#!/bin/sh\necho "host-tool=cmake"\n"%s" "$@"\n' "$root/bin/shipyard-ctest" > "$w/nest/bin/cmake"
chmod +x "$w/nest/bin/cmake"
expect "a real cmake that runs shipyard-ctest as a child is not a loop" \
  "host-tool=cmake${nl}host-tool=ctest${nl}CMAKE_PREFIX_PATH=$sy" \
  without CMAKE_PREFIX_PATH SHIPYARD_LAUNCHER_HOST=linux PATH="$w/nest/bin:$w/host/bin:/usr/bin:/bin" "$root/bin/shipyard-cmake"
mkdir -p "$w/tmpd/bin"
printf '#!/bin/sh\necho "TMPDIR=${TMPDIR-<unset>}"\n' > "$w/tmpd/bin/cmake"; chmod +x "$w/tmpd/bin/cmake"
tp="$w/tmpd/bin:/usr/bin:/bin"
expect "with TMPDIR unset the launcher gives the tool /tmp" "TMPDIR=/tmp" \
  without TMPDIR SHIPYARD_LAUNCHER_HOST=linux PATH="$tp" "$root/bin/shipyard-cmake"
expect "with TMPDIR empty the launcher gives the tool /tmp" "TMPDIR=/tmp" \
  env TMPDIR= SHIPYARD_LAUNCHER_HOST=linux PATH="$tp" "$root/bin/shipyard-cmake"
expect "a caller's TMPDIR reaches the tool unchanged" "TMPDIR=$w/mine" \
  env TMPDIR="$w/mine" SHIPYARD_LAUNCHER_HOST=linux PATH="$tp" "$root/bin/shipyard-cmake"
# spec: tests/mavericks-presets-test.sh -- binaryDir reads MAVERICKS_BUILD_ROOT, and presets have no
#       default.
mkdir -p "$w/broot/bin"
printf '#!/bin/sh\necho "MAVERICKS_BUILD_ROOT=${MAVERICKS_BUILD_ROOT-<unset>}"\n' > "$w/broot/bin/cmake"; chmod +x "$w/broot/bin/cmake"
bp="$w/broot/bin:/usr/bin:/bin"
expect "with MAVERICKS_BUILD_ROOT unset the launcher gives the tool TMPDIR/mm-build" "MAVERICKS_BUILD_ROOT=$w/mine/mm-build" \
  without MAVERICKS_BUILD_ROOT TMPDIR="$w/mine/" SHIPYARD_LAUNCHER_HOST=linux PATH="$bp" "$root/bin/shipyard-cmake"
expect "with MAVERICKS_BUILD_ROOT empty and TMPDIR unset the launcher gives the tool /tmp/mm-build" "MAVERICKS_BUILD_ROOT=/tmp/mm-build" \
  without TMPDIR MAVERICKS_BUILD_ROOT= SHIPYARD_LAUNCHER_HOST=linux PATH="$bp" "$root/bin/shipyard-cmake"
expect "a caller's MAVERICKS_BUILD_ROOT reaches the tool unchanged" "MAVERICKS_BUILD_ROOT=$w/elsewhere" \
  env MAVERICKS_BUILD_ROOT="$w/elsewhere" SHIPYARD_LAUNCHER_HOST=linux PATH="$bp" "$root/bin/shipyard-cmake"
mv "$w/cmake-aside" "$root/cmake"
cp "$root/cmake/bin/ctest" "$w/ctest.sh"
printf '\317\372\355\376' > "$root/cmake/bin/ctest"; chmod +x "$root/cmake/bin/ctest"
expect "on Linux a Mach-O cmake product beside shipyard is passed over for the host's" \
  "host-tool=ctest${nl}CMAKE_PREFIX_PATH=<unset>" \
  without CMAKE_PREFIX_PATH SHIPYARD_LAUNCHER_HOST=linux PATH="$w/host/bin:/usr/bin:/bin" "$root/bin/shipyard-ctest"
cp "$w/ctest.sh" "$root/cmake/bin/ctest"
expect "on Linux a cmake product beside shipyard still wins over PATH" \
  "tool=ctest${nl}CMAKE_PREFIX_PATH=<unset>" \
  without CMAKE_PREFIX_PATH SHIPYARD_LAUNCHER_HOST=linux PATH="$w/host/bin:/usr/bin:/bin" "$root/bin/shipyard-ctest"

[ "$fails" -eq 0 ] || { echo "FAIL: $fails case(s) in shipyard-launcher"; exit 1; }
echo "PASS: shipyard-launcher"
