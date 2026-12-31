#!/bin/sh
# platform: host-agnostic
#   usage: check-pkg-linkage-test.sh
#          scripts/check-pkg-linkage.sh on payloads of Mach-O fixtures built at test time with the
#          pinned clang22 and 10.9 SDK: system loads, @rpath loads through the file's own rpath, its
#          loading chain's or a sibling's install name, @executable_path in a bundle and hashed names
#          pass; an unresolved load, a dead, repeated or undeclared-product rpath, and an absolute load
#          the payload lacks fail; rpaths into declared requires pass; with --bundled-list, an rpath into
#          the archive's bundled path of a declared require passes, and one of an undeclared require, or
#          not in the list, fails; macho-upstream-path passes a
#          declared symlink and fails a missing or unused one; scripts/upstream-paths passes a load
#          or rpath at or under a declared require's registered path, fails one registered to a
#          product not required, naming it, and holds a product's own lines equal to its
#          declarations, which count as used; target slices do not use host rpaths,
#          and with --line cross trust registered products' prefixes; the pinned Sparkle's bytes are
#          not judged while a changed copy is; build-machine paths always fail; artifact-facts.sh
#          turns findings into linkage facts. Without clang22: SKIP, exit 77.
set -eu
here="$(cd "$(dirname "$0")" && pwd)"
C="$here/../scripts/check-pkg-linkage.sh"
w="$(cd -P "$(mktemp -d "${TMPDIR:-/tmp}/check-pkg-linkage.XXXXXX")" && pwd)"; trap 'chmod -R u+w "$w" 2>/dev/null; rm -rf "$w"' EXIT
fail() { echo "FAIL: check-pkg-linkage: $*"; exit 1; }
plist() {  # $1 = file, then each require
  _f="$1"; shift
  { printf '<?xml version="1.0" encoding="UTF-8"?>\n<plist version="1.0">\n<dict>\n  <key>product</key>\n  <string>w</string>\n'
    printf '  <key>identifier</key>\n  <string>dev.mavergreen.w</string>\n  <key>version</key>\n  <string>1.0-mavericks.1</string>\n'
    if [ $# -gt 0 ]; then
      printf '  <key>requires</key>\n  <array>\n'
      for _r in "$@"; do printf '    <string>%s</string>\n' "$_r"; done
      printf '  </array>\n'
    fi
    printf '</dict>\n</plist>\n'; } > "$_f"
}
P="$w/mavergreen.plist"; plist "$P"
printf '# none\n' > "$w/up-none"; MAVERGREEN_UPSTREAM_PATHS="$w/up-none"; export MAVERGREEN_UPSTREAM_PATHS
mkdir -p "$w/empty"
repo() {  # $1 = directory, then each deviation line
  _d="$1"; shift; rm -rf "$_d"; mkdir -p "$_d"; printf '# x\n## Conformance deviations\n' > "$_d/INGREDIENTS.md"
  for _e in "$@"; do printf -- '- %s\n' "$_e" >> "$_d/INGREDIENTS.md"; done
}
R="$w/empty"
judge() {  # $1 = expected exit, $2 = label, $3 = phrase (or -), then extra arguments; the payload is $w/p at /
  _want="$1"; _l="$2"; _ph="$3"; shift 3
  rc=0; sh "$C" --plist "$P" --repo "$R" "$@" "=$w/p" > "$w/out" 2>&1 || rc=$?
  [ "$rc" -eq "$_want" ] || fail "$_l: exit $rc, want $_want: $(cat "$w/out")"
  [ "$_ph" = - ] || grep -q -- "$_ph" "$w/out" || fail "$_l: should say '$_ph': $(cat "$w/out")"
}

rc=0; sh "$C" > /dev/null 2>&1 || rc=$?; [ "$rc" -eq 2 ] || fail "no argument: exit $rc, want 2"
rc=0; sh "$C" "=$w/empty" > /dev/null 2>&1 || rc=$?; [ "$rc" -eq 2 ] || fail "no --plist: exit $rc, want 2"
rc=0; sh "$C" --plist "$P" "$w/empty" > /dev/null 2>&1 || rc=$?; [ "$rc" -eq 2 ] || fail "a part with no LOC=: exit $rc, want 2"
rc=0; sh "$C" --plist "$P" "=$w/none" > /dev/null 2>&1 || rc=$?; [ "$rc" -eq 2 ] || fail "a part that is no directory: exit $rc, want 2"
rc=0; sh "$C" --plist "$w/none.plist" "=$w/empty" > /dev/null 2>&1 || rc=$?; [ "$rc" -eq 2 ] || fail "a missing manifest: exit $rc, want 2"
repo "$w/r-bad" "macho-upstream-path:*: everything"
rc=0; sh "$C" --plist "$P" --repo "$w/r-bad" "=$w/empty" > /dev/null 2>&1 || rc=$?; [ "$rc" -eq 2 ] || fail "a refused deviation: exit $rc, want 2"
rc=0; sh "$C" --plist "$P" "=$w/empty" > "$w/out" 2>&1 || rc=$?; [ "$rc" -eq 0 ] || fail "a payload with no Mach-O: exit $rc: $(cat "$w/out")"
rc=0; MAVERGREEN_UPSTREAM_PATHS="$w/none" sh "$C" --plist "$P" "=$w/empty" > "$w/out" 2>&1 || rc=$?
[ "$rc" -eq 2 ] && grep -q "cannot read the upstream-paths registry" "$w/out" || fail "a missing upstream-paths registry: exit $rc, want 2: $(cat "$w/out")"
echo "ok: usage"

CL="$(sh "$here/../scripts/fetch_clang22.sh" "$here/../components/clang22" 2>/dev/null)" || { echo "SKIP: no clang22"; exit 77; }
SDK="$(sh "$here/../scripts/fetch_sdk.sh" 2>/dev/null)" || fail "no pinned 10.9 SDK"
OTOOL="$CL/bin/llvm-otool"; LIPO="$CL/bin/llvm-lipo"; NM="$CL/bin/llvm-nm"; export OTOOL LIPO NM
cc() { "$CL/bin/clang" --no-default-config -target x86_64-apple-macos10.9 -isysroot "$SDK" "$@" 2> "$w/ccerr" || fail "cc $*: $(cat "$w/ccerr")"; }
printf 'int lib(void) { return 0; }\n' > "$w/lib.c"
printf 'int lib(void);\nint liby(void) { return lib(); }\n' > "$w/liby.c"
printf 'int lib(void);\nint main(void) { return lib(); }\n' > "$w/main.c"
printf 'int main(void) { return 0; }\n' > "$w/plain.c"
W=usr/local/mavergreen/w
fresh() { chmod -R u+w "$w/p" 2>/dev/null || :; rm -rf "$w/p"; mkdir -p "$w/p/$W/bin" "$w/p/$W/lib"; }
lib() {  # $1 = payload path, $2 = install name, then extra args
  _o="$1"; _i="$2"; shift 2; mkdir -p "$(dirname "$w/p/$_o")"
  cc -dynamiclib -install_name "$_i" "$w/lib.c" -o "$w/p/$_o" "$@"
}
tool() {  # $1 = payload path, then link args
  _o="$1"; shift; mkdir -p "$(dirname "$w/p/$_o")"
  cc "$w/main.c" -o "$w/p/$_o" "$@"
}

fresh; cc "$w/plain.c" -o "$w/p/$W/bin/tool"
judge 0 "a tool loading only the system" "Mach-O files read"
printf '\312\376\272\276\000\000\000\002\001\000\000\007\000\000\000\000' > "$w/p/$W/lib/notmacho"
judge 0 "a file with the fat magic that lipo cannot read is not Mach-O" "1 Mach-O files read"
fresh; lib $W/lib/libx.dylib @rpath/libx.dylib; tool $W/bin/tool "$w/p/$W/lib/libx.dylib" -Wl,-rpath,@loader_path/../lib
judge 0 "an @rpath load through the file's own rpath" -
fresh; lib $W/lib/libx.dylib @rpath/libx.dylib; tool $W/bin/tool "$w/p/$W/lib/libx.dylib"
judge 1 "an executable's @rpath load with no rpath" "$W/bin/tool (x86_64): load @rpath/libx.dylib does not resolve"
fresh; lib $W/lib/libx.dylib @rpath/libx.dylib
cc -dynamiclib -install_name @rpath/liby.dylib "$w/liby.c" "$w/p/$W/lib/libx.dylib" -o "$w/p/$W/lib/liby.dylib"
printf 'int liby(void);\nint main(void) { return liby(); }\n' > "$w/mainy.c"
cc "$w/mainy.c" "$w/p/$W/lib/liby.dylib" -Wl,-rpath,@loader_path/../lib -o "$w/p/$W/bin/tool"
judge 0 "an @rpath load through the loading chain's rpath" -
rm "$w/p/$W/bin/tool"
judge 0 "a library for others loading an @rpath sibling the payload ships" -
rm "$w/p/$W/lib/libx.dylib"
judge 1 "a library for others loading an @rpath name nothing ships" "lib/liby.dylib (x86_64): load @rpath/libx.dylib does not resolve: .*no file in the payload has the install name"
fresh; lib $W/lib/libstd-0123456789abcdef.dylib @rpath/libstd-0123456789abcdef.dylib
tool $W/bin/tool "$w/p/$W/lib/libstd-0123456789abcdef.dylib" -Wl,-rpath,@loader_path/../lib
judge 0 "a hashed name, read as -H., resolves to its file" -
fresh; lib w.app/Contents/Frameworks/libx.dylib @executable_path/../Frameworks/libx.dylib; tool w.app/Contents/MacOS/w "$w/p/w.app/Contents/Frameworks/libx.dylib"
judge 0 "@executable_path in a bundle's executable" -
fresh; lib w.app/Contents/Frameworks/libx.dylib @executable_path/../Frameworks/libx.dylib
cc -dynamiclib -install_name @rpath/liby.dylib "$w/liby.c" "$w/p/w.app/Contents/Frameworks/libx.dylib" -o "$w/p/w.app/Contents/Frameworks/liby.dylib"
mkdir -p "$w/p/w.app/Contents/MacOS"; cc "$w/plain.c" -o "$w/p/w.app/Contents/MacOS/w"
judge 0 "@executable_path in a dylib nothing loads resolves against its bundle's executables" -
rm -rf "$w/p/w.app/Contents/MacOS"
judge 1 "@executable_path with no executable at all" "load @executable_path/../Frameworks/libx.dylib does not resolve: no executable"
for r in loader executable; do
  fresh; lib $W/bin/libx.dylib @rpath/libx.dylib; tool $W/bin/tool "$w/p/$W/bin/libx.dylib" -Wl,-rpath,"@${r}_path"
  judge 1 "a bare @${r}_path rpath alone" "load @rpath/libx.dylib does not resolve: .*10.9's dyld ignores a bare @${r}_path rpath; write @${r}_path/"
  tool $W/bin/tool "$w/p/$W/bin/libx.dylib" -Wl,-rpath,"@${r}_path/"
  judge 0 "an @${r}_path/ rpath" -
  tool $W/bin/tool "$w/p/$W/bin/libx.dylib" -Wl,-rpath,"@${r}_path/." -Wl,-rpath,"@${r}_path"
  judge 0 "a bare @${r}_path rpath beside one that works" -
done
fresh; lib $W/lib/libx.dylib @rpath/libx.dylib
cc -dynamiclib -install_name @rpath/liby.dylib "$w/liby.c" "$w/p/$W/lib/libx.dylib" -Wl,-rpath,@loader_path -o "$w/p/$W/lib/liby.dylib"
judge 1 "a library nothing loads, with a bare rpath to its sibling" "lib/liby.dylib (x86_64): load @rpath/libx.dylib does not resolve: .*10.9's dyld ignores a bare @loader_path rpath"
cc -dynamiclib -install_name @rpath/liby.dylib "$w/liby.c" "$w/p/$W/lib/libx.dylib" -Wl,-rpath,@loader_path/ -o "$w/p/$W/lib/liby.dylib"
judge 0 "the same with the slash" -
echo "ok: loads resolve through rpaths, loading chains, siblings and bundles"

fresh; lib $W/lib/libx.dylib @rpath/libx.dylib; tool $W/bin/tool "$w/p/$W/lib/libx.dylib" -Wl,-rpath,@loader_path/../lib -Wl,-rpath,@loader_path/../nowhere
judge 1 "a dead rpath" "rpath @loader_path/../nowhere is dead: it leads to /$W/nowhere"
fresh; lib $W/lib/libx.dylib @rpath/libx.dylib; tool $W/bin/tool "$w/p/$W/lib/libx.dylib" -Wl,-rpath,@loader_path/../lib -Wl,-rpath,@loader_path/../deps/clang22/lib
printf 'clang22 deps/clang22\n' > "$w/bundled"; printf 'clang22 deps/other\n' > "$w/bundled-other"
plist "$P" clang22
judge 0 "--bundled-list: an rpath into the archive's bundled require, declared in the pkg" - --bundled-list "$w/bundled"
judge 1 "the same rpath without --bundled-list" "rpath @loader_path/../deps/clang22/lib is dead: it leads to /$W/deps/clang22/lib"
judge 1 "--bundled-list: a deps path the list does not name" "rpath @loader_path/../deps/clang22/lib is dead" --bundled-list "$w/bundled-other"
plist "$P"
judge 1 "--bundled-list: the bundled product is not a declared require" "rpath @loader_path/../deps/clang22/lib leads to /$W/deps/clang22/lib, where the archive bundles clang22, but clang22 is not a declared require" --bundled-list "$w/bundled"
judge 2 "--bundled-list: no such file" "no bundled list at" --bundled-list "$w/nolist"
printf 'Clang22 deps/x\n' > "$w/bundled-bad"; judge 2 "--bundled-list: a bad line" "is not a short name" --bundled-list "$w/bundled-bad"
fresh; lib $W/lib/libx.dylib @rpath/libx.dylib; tool $W/bin/tool "$w/p/$W/lib/libx.dylib" -Wl,-rpath,@loader_path/../lib -Wl,-rpath,@loader_path/../deps/clang22x/lib
plist "$P" clang22
judge 1 "--bundled-list: a sibling whose name only starts with the bundled path" "rpath @loader_path/../deps/clang22x/lib is dead: it leads to /$W/deps/clang22x/lib" --bundled-list "$w/bundled"
# spec: scripts/check-pkg-linkage.sh "requires-on-host does not excuse" -- an arch-scoped require is not a
#       plain declared require, so it never excuses a bundled path.
fresh; lib $W/lib/libx.dylib @rpath/libx.dylib; tool $W/bin/tool "$w/p/$W/lib/libx.dylib" -Wl,-rpath,@loader_path/../lib -Wl,-rpath,@loader_path/../deps/clang22/lib
{ printf '<?xml version="1.0" encoding="UTF-8"?>\n<plist version="1.0">\n<dict>\n  <key>product</key>\n  <string>w</string>\n'
  printf '  <key>identifier</key>\n  <string>dev.mavergreen.w</string>\n  <key>version</key>\n  <string>1.0-mavericks.1</string>\n'
  printf '  <key>requires-on-host</key>\n  <array>\n    <string>x86_64:clang22</string>\n  </array>\n</dict>\n</plist>\n'; } > "$P"
judge 1 "--bundled-list: requires-on-host x86_64:clang22 does not excuse" "where the archive bundles clang22, but clang22 is not a declared require" --bundled-list "$w/bundled"
# spec: scripts/check-pkg-linkage.sh "every expansion" -- an @executable_path rpath expands once per executable
#       that loads the image; it is excused only when every expansion is under a bundled path.
fresh; mkdir -p "$w/p/$W/libexec/sub"
lib $W/lib/libx.dylib /$W/lib/libx.dylib -Wl,-rpath,@executable_path/../deps/clang22/lib
tool $W/bin/tool "$w/p/$W/lib/libx.dylib"; tool $W/libexec/sub/tool "$w/p/$W/lib/libx.dylib"
plist "$P" clang22
printf 'clang22 deps/clang22\nclang22 libexec/deps/clang22\n' > "$w/bundled-both"; printf 'clang22 libexec/deps/clang22\n' > "$w/bundled-second"
judge 0 "--bundled-list: both expansions of an @executable_path rpath are bundled" - --bundled-list "$w/bundled-both"
judge 1 "--bundled-list: one expansion of an @executable_path rpath is not bundled" "rpath @executable_path/../deps/clang22/lib is dead: it leads to /$W/libexec/deps/clang22/lib" --bundled-list "$w/bundled"
judge 1 "--bundled-list: the other expansion is not bundled" "rpath @executable_path/../deps/clang22/lib is dead: it leads to /$W/deps/clang22/lib" --bundled-list "$w/bundled-second"
fresh; lib $W/lib/libx.dylib @rpath/libx.dylib; tool $W/bin/tool "$w/p/$W/lib/libx.dylib" -Wl,-rpath,@loader_path/../lib -Wl,-rpath,@loader_path/../liQ
perl -0777 -pi -e 's{\@loader_path/\.\./liQ}{\@loader_path/../lib}g' "$w/p/$W/bin/tool" || fail "perl could not repeat the rpath"
judge 1 "a repeated rpath" "rpath @loader_path/../lib appears more than once"
fresh; lib $W/lib/libx.dylib @rpath/libx.dylib; tool $W/bin/tool "$w/p/$W/lib/libx.dylib" -Wl,-rpath,@loader_path/../lib -Wl,-rpath,/usr/local/mavergreen/clang22/lib
plist "$P" 'clang22>=22.1'
judge 0 "an rpath into a declared require" "requires clang22"
plist "$P"
judge 1 "an rpath into an undeclared product" "rpath /usr/local/mavergreen/clang22/lib leads into /usr/local/mavergreen/clang22/, a product neither this one (w) nor a declared require"
fresh; lib $W/lib/libx.dylib @rpath/libx.dylib; tool $W/bin/tool "$w/p/$W/lib/libx.dylib" -Wl,-rpath,@loader_path/../../clang22/lib
plist "$P" clang22
judge 0 "a relative rpath into a declared require" -
plist "$P"
fresh; lib $W/lib/libx.dylib /$W/lib/libx.dylib; tool $W/bin/tool "$w/p/$W/lib/libx.dylib"
judge 0 "an absolute load into the payload" -
fresh; lib $W/lib/libx.dylib /$W/lib/libgone.dylib; tool $W/bin/tool "$w/p/$W/lib/libx.dylib"
judge 1 "an absolute load the payload lacks" "load /$W/lib/libgone.dylib does not resolve: it leads to /$W/lib/libgone.dylib, which the payload does not have"
fresh; lib $W/lib/libx.dylib /usr/local/mavergreen/clang22/lib/libx.dylib; tool $W/bin/tool "$w/p/$W/lib/libx.dylib"
plist "$P" clang22
judge 0 "an absolute load into a declared require" -
plist "$P"
judge 1 "an absolute load into an undeclared product" "leads into /usr/local/mavergreen/clang22/, a product neither"
echo "ok: rpaths lead into the payload or a declared require, once each"

HV=/Library/Frameworks/Hypervisor.framework/Versions/A/Hypervisor
fresh; lib $W/lib/libx.dylib "$HV"; tool $W/bin/tool "$w/p/$W/lib/libx.dylib"
plist "$P"
judge 1 "undeclared Hypervisor" "load $HV does not resolve"
plist "$P" x86_64:hypervisor
sed 's/<key>requires<\/key>/<key>requires-on-host<\/key>/' "$P" > "$w/scoped"
mv "$w/scoped" "$P"
judge 1 "host-scoped Hypervisor" "load $HV does not resolve"
plist "$P" hypervisor
judge 0 "plain Hypervisor requirement" "requires hypervisor"
fresh; lib $W/lib/libx.dylib "${HV}Other"; tool $W/bin/tool "$w/p/$W/lib/libx.dylib"
judge 1 "a sibling of the required Hypervisor binary" "load ${HV}Other does not resolve"
plist "$P"
echo "ok: only the exact Hypervisor install name with a plain requirement"

U=/usr/local/lib/libx.dylib
upstream() {  # $1 = yes to place the payload's symlink at $U
  fresh; lib $W/lib/libx.dylib $U; tool $W/bin/tool "$w/p/$W/lib/libx.dylib"
  [ "$1" != yes ] || { mkdir -p "$w/p/usr/local/lib"; ln -s ../mavergreen/w/lib/libx.dylib "$w/p$U"; }
}
UPW="$w/up-w"; printf 'w %s\n' "$U" > "$UPW"
upstream yes; R="$w/r-up"; repo "$R" "macho-upstream-path:$U: libfuse's upstream ABI path"
MAVERGREEN_UPSTREAM_PATHS="$UPW"
judge 0 "a declared, registered upstream path with its symlink" -
rc=0; sh "$C" --plist "$P" --repo "$R" --defer-unused "=$w/p" > "$w/out" 2>&1 || rc=$?
[ "$rc" -eq 0 ] && grep -qx "check-pkg-linkage: macho-upstream-path used: $U" "$w/out" || fail "--defer-unused names a used declaration: exit $rc: $(cat "$w/out")"
MAVERGREEN_UPSTREAM_PATHS="$w/up-none"
judge 1 "a declaration the registry lacks" "$U (-): macho-upstream-path:$U is declared, but shipyard's scripts/upstream-paths does not register it to w"
R="$w/empty"
judge 1 "an undeclared upstream path through a payload symlink" "resolves only through the payload symlink $U, which INGREDIENTS.md does not declare as macho-upstream-path:$U"
MAVERGREEN_UPSTREAM_PATHS="$UPW"
judge 1 "a registered path INGREDIENTS.md does not declare" "$U (-): shipyard's scripts/upstream-paths registers $U to w, but INGREDIENTS.md does not declare macho-upstream-path:$U"
upstream no; R="$w/r-up"
judge 1 "a declared upstream path without its symlink" "$U (-): macho-upstream-path:$U is declared, but the payload has no symlink at $U"
upstream yes; cc "$w/plain.c" -o "$w/p/$W/bin/tool"
judge 0 "a registered declaration nothing in its own payload loads is published, not unused" -
rc=0; sh "$C" --plist "$P" --repo "$R" --defer-unused "=$w/p" > "$w/out" 2>&1 || rc=$?
[ "$rc" -eq 0 ] && grep -qx "check-pkg-linkage: macho-upstream-path used: $U" "$w/out" || fail "--defer-unused names a registered declaration used: exit $rc: $(cat "$w/out")"
MAVERGREEN_UPSTREAM_PATHS="$w/up-none"
fresh; cc "$w/plain.c" -o "$w/p/$W/bin/tool"
judge 1 "a declared upstream path nothing uses" "macho-upstream-path:$U is reached by no load or rpath"
rc=0; sh "$C" --plist "$P" --repo "$R" --defer-unused "=$w/p" > "$w/out" 2>&1 || rc=$?
grep -q 'reached by no load' "$w/out" && fail "--defer-unused: an unused declaration is no finding here: $(cat "$w/out")"
grep -q 'used:' "$w/out" && fail "--defer-unused: an unused declaration is not named used: $(cat "$w/out")"
R="$w/empty"
echo "ok: macho-upstream-path declares a payload symlink at an upstream path, registered to the product"

mkdir -p "$w/ext"; MF=/Library/Filesystems/macfuse.fs
cc -dynamiclib -install_name /usr/local/lib/libfuse3.4.dylib "$w/lib.c" -o "$w/ext/libfuse.dylib"
cc -dynamiclib -install_name $MF/Contents/Frameworks/MFMount.framework/Versions/A/MFMount "$w/lib.c" -o "$w/ext/MFMount"
cc -dynamiclib -install_name ${MF}x/libx.dylib "$w/lib.c" -o "$w/ext/libnear.dylib"
printf 'macfuse %s\nmacfuse /usr/local/lib/libfuse3.4.dylib\n' "$MF" > "$w/up-macfuse"
MAVERGREEN_UPSTREAM_PATHS="$w/up-macfuse"
fresh; tool $W/bin/tool "$w/ext/libfuse.dylib"
plist "$P" macfuse
judge 0 "a load at a path a declared require registers" "requires macfuse"
plist "$P" clang22
judge 1 "a load at a path registered to a product not required" "load /usr/local/lib/libfuse3.4.dylib does not resolve: it leads to /usr/local/lib/libfuse3.4.dylib, registered to macfuse, which this pkg does not require"
fresh; tool $W/bin/tool "$w/ext/MFMount" -Wl,-rpath,$MF/Contents/Frameworks
plist "$P" macfuse
judge 0 "a load and an rpath under a path a declared require registers" -
plist "$P"
judge 1 "an rpath under a path registered to a product not required" "rpath $MF/Contents/Frameworks leads to $MF/Contents/Frameworks, registered to macfuse, which this pkg does not require"
grep -q "load $MF/Contents/Frameworks/MFMount.framework/Versions/A/MFMount does not resolve: .*registered to macfuse" "$w/out" || fail "the load is refused too, naming macfuse: $(cat "$w/out")"
fresh; tool $W/bin/tool "$w/ext/libnear.dylib"
plist "$P" macfuse
judge 1 "a path beside a registered one is not under it" "load ${MF}x/libx.dylib does not resolve: it leads to ${MF}x/libx.dylib, which the payload does not have"
printf 'macfuse /tmp/x\n' > "$w/up-tmp"; MAVERGREEN_UPSTREAM_PATHS="$w/up-tmp"
fresh; lib $W/lib/libx.dylib /tmp/x/libx.dylib; tool $W/bin/tool "$w/p/$W/lib/libx.dylib"
judge 1 "a registered path does not excuse a build-machine path" "load /tmp/x/libx.dylib is a build-machine path"
plist "$P"; MAVERGREEN_UPSTREAM_PATHS="$w/up-none"
echo "ok: scripts/upstream-paths publishes a product's upstream paths to the pkgs requiring it"

cc -dynamiclib -install_name @rpath/libssl.dylib "$w/lib.c" -o "$w/ext/libssl.dylib"
deps() {  # $1 = the target of the payload symlink $W/deps/openssl35, $2 = the rpath
  fresh; mkdir -p "$w/p/$W/deps"; ln -s "$1" "$w/p/$W/deps/openssl35"; tool $W/bin/tool "$w/ext/libssl.dylib" -Wl,-rpath,"$2"
}
plist "$P" openssl35
deps ../../openssl35 @executable_path/../deps/openssl35/lib
judge 0 "an rpath through a relative payload symlink into a declared require's prefix" -
plist "$P"
judge 1 "the same symlink into a product not required" "load @rpath/libssl.dylib does not resolve"
plist "$P" openssl35
deps ../../nowhere @executable_path/../deps/openssl35/lib
judge 1 "a dangling payload symlink" "rpath @executable_path/../deps/openssl35/lib is dead"
fresh; mkdir -p "$w/p/$W/deps"; ln -s b "$w/p/$W/deps/a"; ln -s a "$w/p/$W/deps/b"; tool $W/bin/tool "$w/ext/libssl.dylib" -Wl,-rpath,@executable_path/../deps/a/lib
judge 1 "a payload symlink loop" "rpath @executable_path/../deps/a/lib leads through a payload symlink loop"
cc -dynamiclib -install_name /$W/deps/a/libssl.dylib "$w/lib.c" -o "$w/ext/libabs.dylib"
fresh; mkdir -p "$w/p/$W/deps"; ln -s b "$w/p/$W/deps/a"; ln -s a "$w/p/$W/deps/b"; tool $W/bin/tool "$w/ext/libabs.dylib"
judge 1 "an absolute load through a payload symlink loop" "load /$W/deps/a/libssl.dylib does not resolve: it leads through a payload symlink loop"
deps ../../../../../../../../.. @executable_path/../deps/openssl35/usr/lib
judge 1 "a payload symlink that climbs above /" "rpath @executable_path/../deps/openssl35/usr/lib leads through a payload symlink that climbs above /"
plist "$P"
echo "ok: payload symlinks resolve into a declared require's prefix, never through a loop or above /"

appdep() {  # $1 = resource directory, $2 = link target, $3 = rpath
  fresh; mkdir -p "$w/p/$1"; ln -s "$2" "$w/p/$1/openssl35"
  tool "$1/tool" "$w/ext/libssl.dylib" -Wl,-rpath,"$3"
}
resources="Applications/Test App.app/Contents/Resources"
prefix=/usr/local/mavergreen/openssl35
rp=@loader_path/openssl35/lib
plist "$P" openssl35
appdep "$resources" "$prefix" "$rp"
judge 0 "an app resource link to its namesake require serves both rpath and load" -
plist "$P"
judge 1 "an app resource link needs a declared require" "load @rpath/libssl.dylib does not resolve"
grep -q "rpath $rp is dead" "$w/out" || fail "undeclared app resource rpath passed"
plist "$P" openssl35 clang22
appdep "$resources" /usr/local/mavergreen/clang22 "$rp"
judge 1 "the app resource must name its require" "only through the payload symlink"
appdep "$resources" "$prefix/lib" "$rp"
judge 1 "the app resource must point to the require root" "only through the payload symlink"
appdep "$resources" "$prefix" @loader_path/openssl35/../clang22/lib
judge 1 "an app resource cannot traverse into another require" "only through the payload symlink"
appdep "$resources/nested" "$prefix" "$rp"
judge 1 "only immediate app resources qualify" "only through the payload symlink"
appdep "$resources" "$prefix" "$rp"
mkdir -p "$w/p$prefix"; ln -s /usr/local/mavergreen/clang22/lib "$w/p$prefix/lib"
judge 1 "an app resource cannot chain through a second link" "only through the payload symlink"
plist "$P"
echo "ok: direct app resource links lead only into the matching declared require"

T=$W/lib/swift/macosx
fresh; lib $W/lib/libh.dylib @rpath/libh.dylib
mkdir -p "$w/p/$T"; cc -dynamiclib -install_name @rpath/libt.dylib "$w/liby.c" "$w/p/$W/lib/libh.dylib" -o "$w/p/$T/libt.dylib"
printf 'int liby(void);\nint lib(void);\nint main(void) { return liby() + lib(); }\n' > "$w/mainty.c"
cc "$w/mainty.c" "$w/p/$T/libt.dylib" "$w/p/$W/lib/libh.dylib" -Wl,-rpath,@loader_path/../lib -Wl,-rpath,@loader_path/../lib/swift/macosx -o "$w/p/$W/bin/tool"
judge 1 "a target slice does not use its host loader's rpaths" "$T/libt.dylib (x86_64): load @rpath/libh.dylib does not resolve"
grep -q "bin/tool" "$w/out" && fail "the host tool's own loads resolve: $(cat "$w/out")"
fresh; mkdir -p "$w/p/$T"; lib $T/libh.dylib @rpath/libh.dylib
cc -dynamiclib -install_name @rpath/libt.dylib "$w/liby.c" "$w/p/$T/libh.dylib" -o "$w/p/$T/libt.dylib"
judge 0 "a target slice loading a target sibling" -
mkdir -p "$w/cxx"; cc -dynamiclib -install_name @rpath/libc++.1.dylib "$w/lib.c" -o "$w/cxx/libc++.1.dylib"
cross() {  # $1 = the product the rpath climbs into
  fresh; mkdir -p "$w/p/$T"
  cc -dynamiclib -install_name @rpath/libt.dylib "$w/liby.c" "$w/cxx/libc++.1.dylib" -Wl,-rpath,@loader_path/../../../../../mavergreen/$1/lib -o "$w/p/$T/libt.dylib"
}
cross libcxx22
judge 0 "a cross line's link-only target slice trusts a registered product's prefix" "line cross" --line cross
judge 1 "the same target slice judged by (a) and (b) without --line cross" "rpath @loader_path/../../../../../mavergreen/libcxx22/lib leads into /usr/local/mavergreen/libcxx22/, a product neither"
judge 1 "the same target slice on another line" "does not resolve" --line 22
cross zzunregistered
judge 1 "a cross line's target slice climbing into an unregistered product" "leads into /usr/local/mavergreen/zzunregistered/, a product shipyard does not register" --line cross
grep -q "load @rpath/libc++.1.dylib does not resolve" "$w/out" || fail "its @rpath load does not resolve either: $(cat "$w/out")"
fresh; mkdir -p "$w/p/$T"; cc -dynamiclib -install_name @rpath/libt.dylib "$w/liby.c" "$w/ext/libfuse.dylib" -o "$w/p/$T/libt.dylib"
MAVERGREEN_UPSTREAM_PATHS="$w/up-macfuse"; plist "$P" macfuse
judge 0 "a link-only target slice loading a path a declared require registers" "line cross" --line cross
plist "$P"
judge 1 "a link-only target slice loading a path registered to a product not required" "load /usr/local/lib/libfuse3.4.dylib does not resolve: a link-only target slice loads only" --line cross
MAVERGREEN_UPSTREAM_PATHS="$w/up-none"
echo "ok: target slices are their own payload, and link-only on a cross line"

fw="$w/sp/Sparkle.framework"; mkdir -p "$fw/Versions/A"
cc -dynamiclib -install_name @rpath/Sparkle.framework/Versions/A/Sparkle "$w/lib.c" -Wl,-rpath,@loader_path/Frameworks -o "$fw/Versions/A/Sparkle"
ln -s A "$fw/Versions/Current"; ln -s Versions/Current/Sparkle "$fw/Sparkle"
(cd "$w/sp" && tar -czf "$w/sparkle.tar" ./Sparkle.framework) || fail "tar could not build the pinned Sparkle"
MT2_SPARKLE_CACHE="$w/spc"; MAVERICKS_SPARKLE_URL="file://$w/sparkle.tar"
MAVERICKS_SPARKLE_SHA256="$(shasum -a 256 "$w/sparkle.tar" | awk '{ print $1 }')"; export MT2_SPARKLE_CACHE MAVERICKS_SPARKLE_URL MAVERICKS_SPARKLE_SHA256
UP="Library/Application Support/Mavergreen"
updater() {
  fresh; chmod -R u+w "$w/p2" 2>/dev/null || :; rm -rf "$w/p2"; mkdir -p "$w/p2/w-updater.app/Contents/Frameworks" "$w/p2/w-updater.app/Contents/MacOS"
  cp -R "$fw" "$w/p2/w-updater.app/Contents/Frameworks/"
  printf 'int lib(void);\nint main(void) { return lib(); }\n' > "$w/u.c"
  cc "$w/u.c" "$fw/Versions/A/Sparkle" -Wl,-rpath,@executable_path/../Frameworks -o "$w/p2/w-updater.app/Contents/MacOS/w-updater"
}
updater
rc=0; sh "$C" --plist "$P" "=$w/p" "$UP=$w/p2" > "$w/out" 2>&1 || rc=$?
[ "$rc" -eq 0 ] || fail "the pinned Sparkle's bytes are not judged: exit $rc: $(cat "$w/out")"
printf 'x' >> "$w/p2/w-updater.app/Contents/Frameworks/Sparkle.framework/Versions/A/Sparkle"
rc=0; sh "$C" --plist "$P" "=$w/p" "$UP=$w/p2" > "$w/out" 2>&1 || rc=$?
[ "$rc" -eq 1 ] && grep -q "/$UP/w-updater.app/Contents/Frameworks/Sparkle.framework/Versions/A/Sparkle (x86_64): rpath @loader_path/Frameworks is dead" "$w/out" \
  || fail "a changed Sparkle is judged like anything else: exit $rc: $(cat "$w/out")"
unset MT2_SPARKLE_CACHE MAVERICKS_SPARKLE_URL MAVERICKS_SPARKLE_SHA256
echo "ok: the pinned Sparkle is recognised by its bytes alone"

for b in /home/runner /Users/runner /private/var/folders /var/folders /tmp /private/tmp /var/tmp; do
  fresh; lib $W/lib/libx.dylib @rpath/libx.dylib; tool $W/bin/tool "$w/p/$W/lib/libx.dylib" -Wl,-rpath,@loader_path/../lib -Wl,-rpath,$b/work/lib
  judge 1 "an rpath under $b" "rpath $b/work/lib is a build-machine path"
done
fresh; lib $W/lib/libx.dylib /home/runner/work/libx.dylib; tool $W/bin/tool "$w/p/$W/lib/libx.dylib"
judge 1 "a build-machine install name and load" "lib/libx.dylib (x86_64): install name /home/runner/work/libx.dylib is a build-machine path"
grep -q "bin/tool (x86_64): load /home/runner/work/libx.dylib is a build-machine path" "$w/out" || fail "the load is its own finding: $(cat "$w/out")"
fresh; lib $W/lib/libx.dylib /tmp/x/libx.dylib; tool $W/bin/tool "$w/p/$W/lib/libx.dylib"
mkdir -p "$w/p/tmp"; ln -s ../$W/lib "$w/p/tmp/x"
R="$w/r-tmp"; repo "$R" "macho-upstream-path:/tmp/x: a declaration cannot excuse a build-machine path"
judge 1 "a declaration does not excuse a build-machine path" "load /tmp/x/libx.dylib is a build-machine path"
R="$w/empty"
echo "ok: build-machine paths always fail"

echo "-- each reader on its own: a caller's OTOOL alone, with no installed clang22"
fresh; lib $W/lib/libx.dylib @rpath/libx.dylib; tool $W/bin/tool "$w/p/$W/lib/libx.dylib" -Wl,-rpath,@loader_path/../lib
mkdir -p "$w/own"; : > "$w/own/used"
printf '#!/bin/sh\necho "$*" >> "%s"\nexec "%s" "$@"\n' "$w/own/used" "$CL/bin/llvm-otool" > "$w/own/otool"; chmod 755 "$w/own/otool"
rc=0; ( unset NM LIPO AR; OTOOL="$w/own/otool" SHIPYARD_MG_PREFIX=/nonexistent; export OTOOL SHIPYARD_MG_PREFIX
  sh "$C" --plist "$P" --repo "$R" "=$w/p" ) > "$w/out" 2>&1 || rc=$?
[ "$rc" -eq 0 ] || fail "OTOOL set, NM, LIPO and AR unset, no installed clang22: exit $rc, want 0 (each unset reader comes from the pinned clang22): $(cat "$w/out")"
[ -s "$w/own/used" ] || fail "the caller's OTOOL is set, but was never run"
rc=0; ( NM="$w/own/no-nm" SHIPYARD_MG_PREFIX=/nonexistent; export NM SHIPYARD_MG_PREFIX
  sh "$C" --plist "$P" --repo "$R" "=$w/p" ) > "$w/out" 2>&1 || rc=$?
[ "$rc" -eq 2 ] || fail "an NM that does not run: exit $rc, want 2: $(cat "$w/out")"
tail -n 1 "$w/out" | grep "cannot read the Mach-O /$W/.*: .*no-nm" | grep -qv 'mach-interface: cannot read' \
  || fail "the last line names the Mach-O and the reader's own complaint, as a caller keeping only that line shows it: $(cat "$w/out")"
rc=0; ( unset NM LIPO AR; OTOOL="$CL/bin/llvm-otool" SHIPYARD_MG_PREFIX=/nonexistent CLANG22_HOST=none
  export OTOOL SHIPYARD_MG_PREFIX CLANG22_HOST; sh "$C" --plist "$P" --repo "$R" "=$w/p" ) > "$w/out" 2>&1 || rc=$?
[ "$rc" -eq 0 ] || fail "an llvm-otool alone, no installed clang22, no fetch: exit $rc, want 0 (the rest are beside it): $(cat "$w/out")"
rc=0; ( unset NM LIPO AR; OTOOL="$w/own/otool" SHIPYARD_MG_PREFIX=/nonexistent CLANG22_HOST=none
  export OTOOL SHIPYARD_MG_PREFIX CLANG22_HOST; sh "$C" --plist "$P" --repo "$R" "=$w/p" ) > "$w/out" 2>&1 || rc=$?
[ "$rc" -eq 2 ] || fail "readers missing and no fetch: exit $rc, want 2: $(cat "$w/out")"
tail -n 1 "$w/out" | grep -q "no Mach-O reader for NM LIPO AR: .*: fetch_clang22: CLANG22_HOST is 'none'" \
  || fail "the last line names the readers missing and why the fetch failed: $(cat "$w/out")"
fresh; mkdir -p "$w/p/$W/lib"; printf '\312\376\272\276\000\000\000\001not a fat file\n' > "$w/p/$W/lib/fatmagic"
printf '#!/bin/sh\nexit 1\n' > "$w/own/lipo"; chmod 755 "$w/own/lipo"
rc=0; ( unset NM OTOOL AR; LIPO="$w/own/lipo" SHIPYARD_MG_PREFIX=/nonexistent CLANG22_HOST=none
  export LIPO SHIPYARD_MG_PREFIX CLANG22_HOST; sh "$C" --plist "$P" --repo "$R" "=$w/p" ) > "$w/out" 2>&1 || rc=$?
[ "$rc" -eq 0 ] || fail "a fat-magic file the given LIPO cannot read is not Mach-O, so nothing is fetched: exit $rc, want 0: $(cat "$w/out")"
echo "ok: readers resolve one by one, beside an llvm- one given, and an unreadable Mach-O says why on its last line"

ST="$(sh "$here/../scripts/fetch_stevedore.sh")" || fail "no stevedore"
fresh; lib $W/lib/libx.dylib @rpath/libx.dylib; tool $W/bin/tool "$w/p/$W/lib/libx.dylib" -Wl,-rpath,@loader_path/../lib
plist "$w/p/$W/mavergreen.plist"; mkdir -p "$w/dist" "$w/repo"
"$ST" component --root "$w/p" --identifier dev.mavergreen.w --version 1.0-mavericks.1 --install-location / --mtime 1700000000 --out "$w/dist/w-1.0-mavericks.1.pkg" > /dev/null \
  || fail "stevedore could not build the pkg"
facts="$(sh "$here/../scripts/artifact-facts.sh" "$w/dist" 1.0-mavericks.1 "$w/repo" 2> "$w/err")" || fail "artifact-facts.sh failed: $(cat "$w/err")"
printf '%s\n' "$facts" | grep -qx 'linkage w-1.0-mavericks.1.pkg ok' || fail "artifact-facts.sh judges a pkg's linkage ok: $facts"
tool $W/bin/tool "$w/p/$W/lib/libx.dylib" -Wl,-rpath,@loader_path/../lib -Wl,-rpath,@loader_path/../deps/clang22/lib
plist "$w/p/$W/mavergreen.plist" clang22
"$ST" component --root "$w/p" --identifier dev.mavergreen.w --version 1.0-mavericks.1 --install-location / --mtime 1700000000 --out "$w/dist/w-1.0-mavericks.1.pkg" > /dev/null \
  || fail "stevedore could not build the pkg"
facts="$(sh "$here/../scripts/artifact-facts.sh" "$w/dist" 1.0-mavericks.1 "$w/repo" 2> "$w/err")" || fail "artifact-facts.sh failed: $(cat "$w/err")"
printf '%s\n' "$facts" | grep -q '^linkage w-1.0-mavericks.1.pkg fail .*deps/clang22/lib%20is%20dead' || fail "an archive's deps rpath with no bundled list is dead: $facts"
mkdir -p "$w/repo/packaging"; printf 'clang22 deps/clang22\n' > "$w/repo/packaging/w.standalone-bundled"
# spec: scripts/artifact-facts.sh "stale bundled list" -- a list with no standalone archive in the dist excuses nothing.
facts="$(sh "$here/../scripts/artifact-facts.sh" "$w/dist" 1.0-mavericks.1 "$w/repo" 2> "$w/err")" || fail "artifact-facts.sh failed: $(cat "$w/err")"
printf '%s\n' "$facts" | grep -q '^linkage w-1.0-mavericks.1.pkg fail .*deps/clang22/lib%20is%20dead' || fail "a stale bundled list, with no standalone archive in the dist, excuses nothing: $facts"
mkdir -p "$w/sa/w-1.0-mavericks.1/bin"; printf 'w\n' > "$w/sa/w-1.0-mavericks.1/bin/README"
(cd "$w/sa" && tar -czf "$w/dist/w-1.0-mavericks.1-macos-x86_64.tar.gz" w-1.0-mavericks.1) || fail "cannot build the standalone archive"
facts="$(sh "$here/../scripts/artifact-facts.sh" "$w/dist" 1.0-mavericks.1 "$w/repo" 2> "$w/err")" || fail "artifact-facts.sh failed: $(cat "$w/err")"
printf '%s\n' "$facts" | grep -qx 'linkage w-1.0-mavericks.1.pkg ok' || fail "artifact-facts.sh passes packaging/w.standalone-bundled to the linkage check when the dist ships w's standalone archive: $facts"
rm -rf "$w/repo/packaging" "$w/dist/w-1.0-mavericks.1-macos-x86_64.tar.gz"; plist "$w/p/$W/mavergreen.plist"
tool $W/bin/tool "$w/p/$W/lib/libx.dylib" -Wl,-rpath,@loader_path/../lib -Wl,-rpath,/home/runner/lib -Wl,-rpath,@loader_path/../gone
"$ST" component --root "$w/p" --identifier dev.mavergreen.w --version 1.0-mavericks.1 --install-location / --mtime 1700000000 --out "$w/dist/w-1.0-mavericks.1.pkg" > /dev/null \
  || fail "stevedore could not build the pkg"
printf '# x\n## Conformance deviations\n- macho-upstream-path:/usr/local/lib/libnone.dylib: nothing uses it\n' > "$w/repo/INGREDIENTS.md"
facts="$(sh "$here/../scripts/artifact-facts.sh" "$w/dist" 1.0-mavericks.1 "$w/repo" 2> "$w/err")" || fail "artifact-facts.sh failed: $(cat "$w/err")"
printf '%s\n' "$facts" | grep -q "^linkage w-1.0-mavericks.1.pkg fail $W/bin/tool (x86_64)%20rpath%20@loader_path/../gone%20is%20dead" || fail "a finding is a linkage fail fact: $facts"
printf '%s\n' "$facts" | grep -q "^linkage w-1.0-mavericks.1.pkg buildpath $W/bin/tool (x86_64)%20rpath%20/home/runner/lib%20is%20a%20build-machine%20path" || fail "a build-machine path is a linkage buildpath fact: $facts"
printf '%s\n' "$facts" | grep -qx 'linkage-upstream-unused /usr/local/lib/libnone.dylib' || fail "an unused declaration is a linkage-upstream-unused fact: $facts"
printf '%s\n' "$facts" | grep -q '^linkage w-1.0-mavericks.1.pkg ok' && fail "a pkg with findings is not ok: $facts"
echo "ok: artifact-facts.sh carries each pkg's linkage"

echo "PASS: check-pkg-linkage"
