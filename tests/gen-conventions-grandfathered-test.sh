#!/bin/sh
# platform: host-agnostic
set -eu
here="$(cd "$(dirname "$0")" && pwd)"
work="$(mktemp -d "${TMPDIR:-/tmp}/gen-gf-test.XXXXXX")"; trap 'rm -rf "$work"' EXIT
python3 -c 'import yaml' 2>/dev/null || { echo "SKIP: needs a python3 with PyYAML"; exit 77; }

# spec: scripts/gen-conventions-grandfathered.sh -- a stand-in gh serves the org's repo list from
#       $FAKE_REPOS and clones from a local source repo, so the generator runs offline.
mkdir -p "$work/bin" "$work/root" "$work/src"
cp -R "$here/../scripts" "$work/root/scripts"; rm -f "$work/root/scripts/conventions-grandfathered"
mkdir -p "$work/root/components" && cp -R "$here/../components/fleet" "$work/root/components/"
G="$work/root/scripts/gen-conventions-grandfathered.sh"
cat > "$work/bin/gh" <<'SH'
#!/bin/sh
case "$1 $2" in
  "repo list") cat "$FAKE_REPOS" ;;
  "repo clone")
    name="${3#Mavergreen/}"; dir="$4"
    git clone -q "file://$FAKE_SRC/$name" "$dir" >/dev/null 2>&1
    git -C "$dir" config "url.file://$FAKE_SRC/$name.insteadOf" "https://github.com/Mavergreen/$name.git"
    git -C "$dir" remote set-url origin "https://github.com/Mavergreen/$name.git" ;;
  "release view")
    name="${4#Mavergreen/}"
    [ ! -f "$FAKE_SRC/$name.release-error" ] || { cat "$FAKE_SRC/$name.release-error" >&2; exit 1; }
    [ -d "$FAKE_SRC/$name.release" ] || { echo "release not found" >&2; exit 1; }
    cat "$FAKE_SRC/$name.release/.tag"; ls "$FAKE_SRC/$name.release" ;;
  "release download")
    name="${5#Mavergreen/}"; dir=""; out=""; pat=""
    for a in "$@"; do [ "${prev:-}" != --dir ] || dir="$a"; [ "${prev:-}" != --output ] || out="$a"; [ "${prev:-}" != --pattern ] || pat="$a"; prev="$a"; done
    [ "$3" = "$(cat "$FAKE_SRC/$name.release/.tag")" ] || { echo "fake gh: no release $3" >&2; exit 1; }
    if [ "$out" = - ]; then exec cat "$FAKE_SRC/$name.release/$pat"; fi
    [ -n "$dir" ] || exit 1
    mkdir -p "$dir"; cp "$FAKE_SRC/$name.release/"*.pkg "$dir/"
    for t in "$FAKE_SRC/$name.release/"*-macos-*.tar.gz; do [ ! -f "$t" ] || cp "$t" "$dir/"; done ;;
  *) echo "fake gh: $*" >&2; exit 1 ;;
esac
SH
cat > "$work/bin/lipo" <<'SH'
#!/bin/sh
printf 'Non-fat file: %s is architecture: arm64\n' "$2"
SH
cat > "$work/bin/otool" <<'SH'
#!/bin/sh
case "$1:$2" in -l:*/dangle) printf '%s:\nLoad command 0\n          cmd LC_LOAD_DYLIB\n         name @rpath/libgone.dylib (offset 24)\n' "$2"; exit 0 ;; esac
case "$1:$2" in
  -l:*/libpub.dylib) printf '%s:\nLoad command 0\n          cmd LC_ID_DYLIB\n         name @rpath/libpub.dylib (offset 24)\nLoad command 1\n          cmd LC_SYMTAB\nLoad command 2\n          cmd LC_DYSYMTAB\n    nlocalsym 1\n' "$2"; exit 0 ;;
  -l:*/libpriv.dylib) printf '%s:\nLoad command 0\n          cmd LC_ID_DYLIB\n         name @rpath/libpriv.dylib (offset 24)\nLoad command 1\n          cmd LC_SYMTAB\nLoad command 2\n          cmd LC_DYSYMTAB\n    nlocalsym 0\n' "$2"; exit 0 ;;
  -l:*/libji.dylib) printf '%s:\nLoad command 0\n          cmd LC_ID_DYLIB\n         name @rpath/libji.dylib (offset 24)\nLoad command 1\n          cmd LC_LOAD_DYLIB\n         name @rpath/libjv.dylib (offset 24)\nLoad command 2\n          cmd LC_SYMTAB\nLoad command 3\n          cmd LC_DYSYMTAB\n    nlocalsym 1\n' "$2"; exit 0 ;;
  -l:*/libjv.dylib) printf '%s:\nLoad command 0\n          cmd LC_ID_DYLIB\n         name @rpath/libjv.dylib (offset 24)\nLoad command 1\n          cmd LC_SYMTAB\nLoad command 2\n          cmd LC_DYSYMTAB\n    nlocalsym 1\n' "$2"; exit 0 ;;
  -l:*/libnhpub.dylib) printf '%s:\nLoad command 0\n          cmd LC_ID_DYLIB\n         name @rpath/libnhpub.dylib (offset 24)\nLoad command 1\n      cmd LC_SEGMENT_64\n  segname __TEXT\n   vmaddr 0x0000000000000000\nSection\n  sectname __text\n   segname __TEXT\n      addr 0x00000000000003a0\n      size 0x0000000000000010\n     flags 0x80000400\nLoad command 2\n          cmd LC_SYMTAB\nLoad command 3\n          cmd LC_DYSYMTAB\n    nlocalsym 0\nLoad command 4\n      cmd LC_FUNCTION_STARTS\n  cmdsize 16\n  dataoff 32\n datasize 4\n' "$2"; exit 0 ;;
  -hv:*/libpub.dylib|-hv:*/libpriv.dylib|-hv:*/libji.dylib|-hv:*/libjv.dylib|-hv:*/libnhpub.dylib) printf '%s:\nMach header\n      magic cputype cpusubtype  caps    filetype ncmds sizeofcmds      flags\nMH_MAGIC_64   ARM64        ALL  0x00       DYLIB     0          0 0x00000000\n' "$2"; exit 0 ;;
  -h:*/libpub.dylib|-h:*/libpriv.dylib|-h:*/libji.dylib|-h:*/libjv.dylib|-h:*/libnhpub.dylib) printf '%s:\nMach header\n      magic cputype cpusubtype  caps    filetype ncmds sizeofcmds      flags\n 0xfeedfacf 16777228          0  0x00           6     0          0 0x00000000\n' "$2"; exit 0 ;;
esac
case "$1" in
  -h) printf '%s:\nMach header\n      magic cputype cpusubtype  caps    filetype ncmds sizeofcmds      flags\n 0xfeedfacf 16777228          0  0x00           2     0          0 0x00000000\n' "$2" ;;
  -hv) printf '%s:\nMach header\n      magic cputype cpusubtype  caps    filetype ncmds sizeofcmds      flags\nMH_MAGIC_64   ARM64        ALL  0x00     EXECUTE     0          0 0x00000000\n' "$2" ;;
esac
SH
cat > "$work/bin/nm" <<'SH'
#!/bin/sh
case "$2" in
  */throws) printf '0000000100000f50 (__TEXT,__text) external ___cxa_throw\n' ;;
  */libpub.dylib) printf '0000000000002000 (__DATA,__bss) non-external __ZGVZNSt3__116generic_categoryEvE6helper\n00000000000003a0 (__TEXT,__text) external __ZN1a1fENSt3__112basic_stringIcEE\n' ;;
  */libpriv.dylib|*/libnhpub.dylib) printf '00000000000003a0 (__TEXT,__text) external __ZN1a1fENSt3__112basic_stringIcEE\n' ;;
  */libji.dylib|*/libjv.dylib) printf '0000000000002000 (__TEXT,__text) non-external __ZSt17__throw_bad_allocv\n                 (undefined) external __ZNSt3__14coutE (from libc++)\n' ;;
  */recaulk.o) printf '0000000000000000 (__TEXT,__text) external ___cxa_uncaught_exceptions\n' ;;
esac
SH
cat > "$work/bin/llvm-ar" <<'SH'
#!/bin/sh
case "$1" in
  t) echo recaulk.o ;;
  x) printf '\317\372\355\376\014\000\000\001\000\000\000\000' > "$3" ;;
esac
SH
chmod +x "$work/bin/lipo" "$work/bin/otool" "$work/bin/nm" "$work/bin/llvm-ar"
LIPO="$work/bin/lipo"; OTOOL="$work/bin/otool"; NM="$work/bin/nm"; AR="$work/bin/llvm-ar"; export LIPO OTOOL NM AR
STEVEDORE="$(sh "$here/../scripts/fetch_stevedore.sh")" || { echo "FAIL: fetch_stevedore.sh failed -- the generator reads each repo's released pkgs with it"; exit 1; }
export STEVEDORE
chmod +x "$work/bin/gh"
# spec: scripts/cxxabi-allowlist.sh -- the allow-list is read from the pinned Recaulk's librecaulk.a, served
#       here from a file:// release tree so the generator's cxxabi facts need no network.
rv="$(sed -n 's/^RECAULK_VERSION=//p' "$here/../scripts/recaulk.pin")"
rr="$work/rel/Mavergreen/recaulk/releases/download/$rv"; mkdir -p "$rr" "$work/rc/usr/local/mavergreen/recaulk/lib"
printf '!<arch>\n' > "$work/rc/usr/local/mavergreen/recaulk/lib/librecaulk.a"
"$STEVEDORE" component --root "$work/rc" --identifier dev.mavergreen.recaulk --version "$rv" --install-location / \
  --mtime 1700000000 --out "$work/rc.pkg" >/dev/null || { echo "FAIL: stevedore could not build the Recaulk fixture component"; exit 1; }
printf '<?xml version="1.0" encoding="utf-8"?>\n<installer-gui-script minSpecVersion="1">\n  <pkg-ref id="dev.mavergreen.recaulk" version="%s">rc.pkg</pkg-ref>\n  <choices-outline><line choice="r"/></choices-outline>\n  <choice id="r"><pkg-ref id="dev.mavergreen.recaulk"/></choice>\n</installer-gui-script>\n' "$rv" > "$work/rc.xml"
"$STEVEDORE" product --distribution "$work/rc.xml" --package "$work/rc.pkg" --mtime 1700000000 --out "$rr/recaulk-$rv.pkg" >/dev/null \
  || { echo "FAIL: stevedore could not build the Recaulk fixture pkg"; exit 1; }
(cd "$rr" && shasum -a 256 "recaulk-$rv.pkg" > SHA256SUMS) || exit 1
# platform: fetch_fleet.sh downloads fleet on Linux, so it runs before MAVERGREEN_RELEASES names the fixture's releases.
MAVERGREEN_FLEET="$(sh "$here/../scripts/fetch_fleet.sh" "$here/../components/fleet")" \
  || { echo "FAIL: cannot get the pinned mavergreen-fleet the generator runs"; exit 1; }
export MAVERGREEN_FLEET
MAVERGREEN_RELEASES="file://$work/rel"; MAVERGREEN_PKG_CACHE="$work/cache"; export MAVERGREEN_RELEASES MAVERGREEN_PKG_CACHE
PATH="$work/bin:$PATH"; export PATH
FAKE_REPOS="$work/repos"; FAKE_SRC="$work/src"; export FAKE_REPOS FAKE_SRC

mksrc() {  # $1 = name, $2 = yes: has a release workflow that calls the gate and runs on macos, $3 = decl: declares an arm64 slice
  d="$work/src/$1"; mkdir -p "$d"
  [ "${3:-}" != decl ] || printf '# Build ingredients\n\n## Conformance deviations\n\n- arm64:usr/local/mavergreen/%s/bin/*: developers on Apple Silicon run it\n' "$1" > "$d/INGREDIENTS.md"
  [ "${3:-}" != cxxdecl ] || printf '# Build ingredients\n\n## Conformance deviations\n\n- cxxabi:usr/local/mavergreen/%s/bin/*: upstream vendors its runtime; exit: when it links libcxx22\n' "$1" > "$d/INGREDIENTS.md"
  if [ "$2" = yes ]; then
    mkdir -p "$d/.github/workflows"
    printf '# calls family-conventions.yml\nname: release\non: push\njobs:\n  build:\n    runs-on: macos-14\n    steps:\n      - run: true\n' > "$d/.github/workflows/release.yml"
  else
    printf 'x\n' > "$d/README"
  fi
  (cd "$d" && git init -q && git add -A && git -c user.name=t -c user.email=t@t commit -q -m init)
}
# spec: scripts/gen-conventions-grandfathered.sh -- modern-smoke is found two ways: the gate's own
#       static finding, and the latest release's pkgs read by artifact-facts.sh and the conformance
#       checker, since a repo that ships an undeclared arm64 slice and has no modern-smoke job passes
#       the static half.
mkrel() {  # $1 = name, $2 = tool|throws|dangle|updater|none: where the pkg's arm64 Mach-O is (throws: one that defines ___cxa_throw; dangle: one, beside its manifest, that loads a library nothing provides)
  r="$work/src/$1.release"; st="$work/stage-$1"; mkdir -p "$r" "$st"; printf 'v1\n' > "$r/.tag"
  case "$2" in
    tool|throws) mkdir -p "$st/usr/local/mavergreen/$1/bin"; m="$st/usr/local/mavergreen/$1/bin/$2" ;;
    dangle) mkdir -p "$st/usr/local/mavergreen/$1/bin"; m="$st/usr/local/mavergreen/$1/bin/$2"
      printf '<?xml version="1.0" encoding="UTF-8"?>\n<plist version="1.0"><dict><key>identifier</key><string>dev.mavergreen.%s</string><key>product</key><string>%s</string></dict></plist>\n' "$1" "$1" > "$st/usr/local/mavergreen/$1/mavergreen.plist" ;;
    updater)
      a="$st/Library/Application Support/Mavergreen/$1-updater.app/Contents"; mkdir -p "$a/MacOS"
      printf '<?xml version="1.0" encoding="UTF-8"?>\n<plist version="1.0"><dict><key>CFBundleIdentifier</key><string>dev.mavergreen.%s.updater</string><key>SUFeedURL</key><string>https://github.com/Mavergreen/%s/releases/latest/download/%s.xml</string></dict></plist>\n' "$1" "$1" "$1" > "$a/Info.plist"
      m="$a/MacOS/$1-updater" ;;
    none) printf 'x\n' > "$r/notes.txt"; return 0 ;;
  esac
  printf '\317\372\355\376\014\000\000\001\000\000\000\000\002\000\000\000\000\000\000\000\000\000\000\000\000\000\000\000\000\000\000\000' > "$m"
  "$STEVEDORE" component --root "$st" --identifier "dev.mavergreen.$1" --version 1 --install-location / \
    --mtime 1700000000 --out "$r/$1-1.pkg" >/dev/null || { echo "FAIL: stevedore could not build $1's fixture pkg"; exit 1; }
  [ "${3:-}" = archive ] || return 0
  ta="$work/tar-$1"; mkdir -p "$ta/$1-1/bin"; cp "$m" "$ta/$1-1/bin/$2"
  (cd "$ta" && tar -czf "$r/$1-1-macos-x86_64.tar.gz" "$1-1") || { echo "FAIL: could not build $1's fixture archive"; exit 1; }
}
mksrc alpha yes; mksrc bravo no; mksrc charlie yes
# spec: scripts/gen-conventions-grandfathered.sh -- linux-gate comes from fleet's findings: every
#       fixture's macOS build needs no Linux job, nor does charlie's modern-smoke.
printf '  publish:\n    needs: [build, modern-smoke]\n    if: needs.build.outputs.publish == '"'yes'"'\n    runs-on: ubuntu-latest\n    steps:\n      - run: true\n  modern-smoke:\n    needs: [build]\n    runs-on: macos-26\n    steps:\n      - run: true\n' \
  >> "$work/src/charlie/.github/workflows/release.yml"
(cd "$work/src/charlie" && git add -A && git -c user.name=t -c user.email=t@t commit -q -m smoke) || exit 1
mksrc delta yes; mkrel delta tool
mksrc echo yes decl; mkrel echo none
mksrc foxtrot yes; mkrel foxtrot updater
# spec: scripts/gen-conventions-grandfathered.sh -- cxxabi is found in the latest release's pkgs, one
#       line per undeclared path; a cxxabi:<glob> declaration keeps a path off the list. A standalone
#       archive's entry is named by the path its pkg installs, as check-artifact-conformance.sh looks it up
#       (clang-22's libcxx22-22.1.8-mavericks.48/lib/libc++abi.1.dylib, 2026-12-22, was listed by its
#       archive path), so golf's archive adds no line and hotel's declaration covers its archive too.
mksrc golf yes; mkrel golf throws archive
mksrc hotel yes cxxdecl; mkrel hotel throws archive
mksrc lima yes; mkrel lima dangle
# spec: scripts/gen-conventions-grandfathered.sh -- libcxx-boundary is found in the latest release, one line per
#       path conformance fails as a std:: API, the one finding a line excuses: lima's libpub.dylib carries its own
#       libc++ under one; its libji.dylib links libjv.dylib, each over new.cpp's stateless pieces alone, the
#       one A a line may excuse; its libpriv.dylib, cannot-measure, fails conformance yet gets no line, and so does
#       its libnhpub.dylib, whose one function start is its std:: export: a possible copy, never a B (QUEUE 369).
ls="$work/stage-lima-lib"; mkdir -p "$ls/usr/local/mavergreen/lima/lib"
printf '\317\372\355\376\014\000\000\001\000\000\000\000\006\000\000\000\000\000\000\000\000\000\000\000\000\000\000\000\000\000\000\000' > "$ls/usr/local/mavergreen/lima/lib/libpub.dylib"
cp "$ls/usr/local/mavergreen/lima/lib/libpub.dylib" "$ls/usr/local/mavergreen/lima/lib/libpriv.dylib"
cp "$ls/usr/local/mavergreen/lima/lib/libpub.dylib" "$ls/usr/local/mavergreen/lima/lib/libji.dylib"
cp "$ls/usr/local/mavergreen/lima/lib/libpub.dylib" "$ls/usr/local/mavergreen/lima/lib/libjv.dylib"
# spec: scripts/macho-libcxx.sh "no-hidden-code" -- the stub's LC_FUNCTION_STARTS is at byte 32: one entry, ULEB128
#       0x3a0 (its export's address), then the terminator
{ cat "$ls/usr/local/mavergreen/lima/lib/libpub.dylib"; printf '\240\007\000\000'; } > "$ls/usr/local/mavergreen/lima/lib/libnhpub.dylib"
"$STEVEDORE" component --root "$ls" --identifier dev.mavergreen.lima.lib --version 1 --install-location / \
  --mtime 1700000000 --out "$work/src/lima.release/lima-lib-1.pkg" >/dev/null || { echo "FAIL: stevedore could not build lima's library pkg"; exit 1; }
# spec: scripts/gen-conventions-grandfathered.sh -- lima's publish waits only on a job whose runs-on fleet cannot
#       read, which fleet reports as an info: line, never grandfathered: no retry-release-called lima line.
printf '  probe:\n    runs-on: ${{ needs.build.outputs.runner }}\n    steps:\n      - run: true\n  publish:\n    needs: [probe]\n    runs-on: ubuntu-latest\n    steps:\n      - run: true\n' >> "$work/src/lima/.github/workflows/release.yml"
(cd "$work/src/lima" && git add -A && git -c user.name=t -c user.email=t@t commit -q -m probe) || exit 1
# spec: scripts/gen-conventions-grandfathered.sh -- standalone is found in the latest release: india's pkg
#       installs its product with no standalone archive beside it; juliet's carries one.
{ cat "$here/../scripts/product-names"; printf 'india dev.mavergreen.india india\njuliet dev.mavergreen.juliet juliet\n'; } > "$work/product-names"
MAVERGREEN_PRODUCT_NAMES="$work/product-names"; export MAVERGREEN_PRODUCT_NAMES
mkprod() {  # $1 = name, $2 = yes: the release carries its standalone archive
  r="$work/src/$1.release"; st="$work/stage-$1"; t="$st/usr/local/mavergreen/$1"; mkdir -p "$r" "$t/bin"; printf 'v1\n' > "$r/.tag"
  printf '#!/bin/sh\necho %s\n' "$1" > "$t/bin/$1"; chmod 755 "$t/bin/$1"
  printf '<?xml version="1.0" encoding="UTF-8"?>\n<plist version="1.0"><dict><key>identifier</key><string>dev.mavergreen.%s</string><key>product</key><string>%s</string></dict></plist>\n' "$1" "$1" > "$t/mavergreen.plist"
  "$STEVEDORE" component --root "$st" --identifier "dev.mavergreen.$1" --version 1 --install-location / \
    --mtime 1700000000 --out "$r/$1-1.pkg" >/dev/null || { echo "FAIL: stevedore could not build $1's fixture pkg"; exit 1; }
  [ "$2" = yes ] || return 0
  SOURCE_DATE_EPOCH=1700000000 sh "$here/../scripts/stage_standalone.sh" "$st" "$1" 1 x86_64 "$r/$1-1-macos-x86_64.tar.gz" >/dev/null 2>&1 \
    || { echo "FAIL: stage_standalone.sh could not build $1's archive"; exit 1; }
}
mksrc india yes; mkprod india no
mksrc juliet yes; mkprod juliet yes
# spec: scripts/gen-conventions-grandfathered.sh -- host-archive is judged by name, then by layout: juliet's
#       release carries a conforming Linux archive, one spelled amd64, one whose short nothing registers
#       (neither of those two is downloaded: they are empty), and one rooted at juliet-1/, as drydock's is.
for n in juliet-1-linux-amd64.tar.gz jdev-1-linux-x86_64.tar.gz; do : > "$work/src/juliet.release/$n"; done
mkdir -p "$work/ha/opt/mavergreen/juliet/bin" "$work/ha/juliet-1/bin"; : > "$work/ha/opt/mavergreen/juliet/bin/j"; : > "$work/ha/juliet-1/bin/j"
(cd "$work/ha" && tar -czf "$work/src/juliet.release/juliet-1-linux-x86_64.tar.gz" opt && tar -czf "$work/src/juliet.release/juliet-1-linux-arm64.tar.gz" juliet-1) || exit 1
# spec: scripts/gen-conventions-grandfathered.sh -- kilo has one finding of each kind fleet's newer rules
#       grandfather: a test that spells out the upstream version, a step that runs one test file, a build
#       script that names Apple's clang, a vendored clone_pinned.sh, a step that asks release-needed.sh
#       itself and records no state, a deviation no rule reads, a hook that exits, a macOS job the
#       Linux gate does not run the notes for, a Renovate template with an optional v, a preinstall
#       hook that checks for another product by hand and runs launchctl outside the root guard, and a
#       workflow that reads tags from a shallow checkout, sets MAVERICKS_UPSTREAM_FILE in one job but
#       not another, and records state after sign_and_appcast.sh; a job named ver, a macOS job with no
#       timeout on push, a guest job that installs a registered product's pkg by hand, no ## Trust, and a
#       version check that never asks whether a merge publishes, a script that names a retired SDK, and a
#       publish that waits on a macOS job with no retry-release.yml caller (charlie's does too), and, run on
#       pull requests too, a 10.9 guest job that runs only when the run publishes, and a Linux host archive
#       no on-host job runs, which publish accepts skipped where its gate held.
#       lima ships a tool that loads a library nothing provides.
mksrc kilo yes; k="$work/src/kilo"; mkdir -p "$k/tests" "$k/build" "$k/scripts"
printf '1.2.3\n' > "$k/UPSTREAM_VERSION"
printf '#!/bin/sh\ngrep -qx 1.2.3 UPSTREAM_VERSION\n' > "$k/tests/version-test.sh"
printf '      - run: sh tests/version-test.sh\n' >> "$k/.github/workflows/release.yml"
printf '      - run: sh "$SHIPYARD_SCRIPTS/release-needed.sh" --digest x\n' >> "$k/.github/workflows/release.yml"
printf '      - run: sh "$SHIPYARD_SCRIPTS/check-release-version.sh" --product kilo --version 1 --sha x --publishing no\n' >> "$k/.github/workflows/release.yml"
printf '  publish:\n    needs: [build, on-mavericks]\n    if: needs.on-mavericks.result == '"'success'"' || needs.on-mavericks.result == '"'skipped'"'\n    runs-on: ubuntu-latest\n    steps:\n      - run: true\n' >> "$k/.github/workflows/release.yml"
printf '  on-mavericks:\n    needs: [build]\n    if: needs.build.outputs.publish == '"'yes'"'\n    runs-on: ubuntu-latest\n    steps:\n      - uses: Mavergreen/mavericks-vm@v1\n' >> "$k/.github/workflows/release.yml"
sed 's/^on: push$/on: [push, pull_request]/' "$k/.github/workflows/release.yml" > "$k/release.yml.tmp" && mv "$k/release.yml.tmp" "$k/.github/workflows/release.yml"
printf '#!/bin/sh\n/usr/bin/clang -c x.c\n' > "$k/build/build.sh"
printf '#!/bin/sh\ntar -czf "dist/kilo-$VER-linux-x86_64.tar.gz" opt\n' > "$k/build/package-linux.sh"
printf '#!/bin/sh\n' > "$k/scripts/clone_pinned.sh"
printf '#!/bin/sh\nls /usr/local/mavergreen/sdk%s\n' 109 > "$k/scripts/old-sdk.sh"
printf '# Build ingredients\n\n## Conformance deviations\n\n- no-such-check: a key no rule reads\n' > "$k/INGREDIENTS.md"
printf '#!/bin/sh\nsh "$SHIPYARD_SCRIPTS/stage_product.sh" --product kilo --preinstall-hook build/preinstall-hook.sh --postinstall-hook build/postinstall-hook.sh\n' > "$k/build/package.sh"
printf '#!/bin/sh\n_rc=0\n[ -f "$ROOT/usr/local/mavergreen/lima/mavergreen.plist" ] || _rc=1\nlaunchctl load /Library/LaunchDaemons/kilo.plist || _rc=1\n[ "$_rc" -eq 0 ]\n' > "$k/build/preinstall-hook.sh"
cat > "$k/.github/workflows/publish.yml" <<'YML'
name: publish
on: push
jobs:
  notes:
    runs-on: ubuntu-latest
    env:
      MAVERICKS_UPSTREAM_FILE: UPSTREAM_VERSION
    steps:
      - uses: actions/checkout@v4
      - run: sh "$SHIPYARD_SCRIPTS/version.sh"
  appcast:
    runs-on: ubuntu-latest
    steps:
      - run: sh "$SHIPYARD_SCRIPTS/version.sh"
      - run: sh "$SHIPYARD_SCRIPTS/sign_and_appcast.sh" --notes-file notes.md
      - run: sh "$SHIPYARD_SCRIPTS/release-state-record.sh" --notes-file notes.md
YML
printf '#!/bin/sh\nexit 0\n' > "$k/build/postinstall-hook.sh"
printf '{"customManagers": [{"customType": "regex", "datasourceTemplate": "github-releases", "extractVersionTemplate": "^v?(?<version>.+)$"}]}\n' > "$k/.github/renovate.json"
cat > "$k/.github/workflows/shape.yml" <<'YML'
name: shape
on: push
jobs:
  ver:
    runs-on: ubuntu-latest
    steps:
      - run: echo
  mac:
    runs-on: macos-15
    steps:
      - run: echo
  on-mavericks:
    runs-on: ubuntu-latest
    steps:
      - uses: Mavergreen/mavericks-vm@v1
        with:
          run: sudo installer -pkg deps/cmake-1.pkg -target /
YML
(cd "$k" && git add -A && git -c user.name=t -c user.email=t@t commit -q -m kinds) || exit 1
printf '.github\nalpha\nbravo\ncharlie\ndelta\necho\nfoxtrot\ngolf\nhotel\nindia\njuliet\nkilo\nlima\n' > "$work/repos"

out="$(sh "$G" "$work/clones" 2>"$work/err")" || { echo "FAIL: generator failed: $(cat "$work/err")"; exit 1; }
want='apple-clang kilo build/build.sh
checkout-full-history kilo publish.yml:notes
clone-pinned kilo scripts/clone_pinned.sh
cxxabi golf usr/local/mavergreen/golf/bin/throws
deviations-valid kilo no-such-check
hook-no-exit kilo build/postinstall-hook.sh
hook-root-guard kilo build/preinstall-hook.sh
host-archive juliet jdev-linux-x86_64
host-archive juliet juliet-linux-amd64
host-archive juliet juliet-linux-arm64
job-name kilo shape.yml:ver
libcxx-boundary lima A-stateless:usr/local/mavergreen/lima/lib/libji.dylib
libcxx-boundary lima B:usr/local/mavergreen/lima/lib/libpub.dylib
linux-gate alpha release.yml:build
linux-gate charlie release.yml:build
linux-gate charlie release.yml:modern-smoke
linux-gate delta release.yml:build
linux-gate echo release.yml:build
linux-gate foxtrot release.yml:build
linux-gate golf release.yml:build
linux-gate hotel release.yml:build
linux-gate india release.yml:build
linux-gate juliet release.yml:build
linux-gate kilo release.yml:build
linux-gate kilo shape.yml:mac
linux-gate lima release.yml:build
linux-gate-runs-notes alpha release.yml:build
linux-gate-runs-notes charlie release.yml:build
linux-gate-runs-notes charlie release.yml:modern-smoke
linux-gate-runs-notes delta release.yml:build
linux-gate-runs-notes echo release.yml:build
linux-gate-runs-notes foxtrot release.yml:build
linux-gate-runs-notes golf release.yml:build
linux-gate-runs-notes hotel release.yml:build
linux-gate-runs-notes india release.yml:build
linux-gate-runs-notes juliet release.yml:build
linux-gate-runs-notes kilo release.yml:build
linux-gate-runs-notes lima release.yml:build
macho-linkage lima usr/local/mavergreen/lima/bin/dangle
macos-long alpha release.yml:build
macos-long charlie release.yml:build
macos-long charlie release.yml:modern-smoke
macos-long delta release.yml:build
macos-long echo release.yml:build
macos-long foxtrot release.yml:build
macos-long golf release.yml:build
macos-long hotel release.yml:build
macos-long india release.yml:build
macos-long juliet release.yml:build
macos-long kilo release.yml:build
macos-long kilo shape.yml:mac
macos-long lima release.yml:build
macos-runner alpha release.yml:build
macos-runner charlie release.yml:build
macos-runner charlie release.yml:modern-smoke
macos-runner delta release.yml:build
macos-runner echo release.yml:build
macos-runner foxtrot release.yml:build
macos-runner golf release.yml:build
macos-runner hotel release.yml:build
macos-runner india release.yml:build
macos-runner juliet release.yml:build
macos-runner kilo release.yml:build
macos-runner kilo shape.yml:mac
macos-runner lima release.yml:build
macos-unscoped alpha release.yml:build
macos-unscoped charlie release.yml:build
macos-unscoped charlie release.yml:modern-smoke
macos-unscoped delta release.yml:build
macos-unscoped echo release.yml:build
macos-unscoped foxtrot release.yml:build
macos-unscoped golf release.yml:build
macos-unscoped hotel release.yml:build
macos-unscoped india release.yml:build
macos-unscoped juliet release.yml:build
macos-unscoped kilo release.yml:build
macos-unscoped kilo shape.yml:mac
macos-unscoped lima release.yml:build
modern-smoke charlie release.yml:modern-smoke
modern-smoke delta release.yml:modern-smoke
modern-smoke echo release.yml:modern-smoke
modern-smoke golf release.yml:modern-smoke
modern-smoke hotel release.yml:modern-smoke
modern-smoke lima release.yml:modern-smoke
no-handwritten-requires kilo build/preinstall-hook.sh
on-host kilo linux-x86_64
publish-needs-on-pr kilo on-mavericks
release-decision kilo .github/workflows/release.yml
renovate-extract-literal kilo .github/renovate.json
renovate-runs-once kilo .github/workflows/release.yml
retry-release-called charlie .github/workflows/release.yml
retry-release-called kilo .github/workflows/release.yml
sdk-names kilo scripts/old-sdk.sh
skipped-need kilo publish.on-mavericks
standalone india india
state-recorded kilo .github/workflows/release.yml
state-recorded-before-appcast kilo .github/workflows/publish.yml
tests-enumerated kilo .github/workflows/release.yml
trust-line echo INGREDIENTS.md
trust-line hotel INGREDIENTS.md
trust-line kilo INGREDIENTS.md
upstream-file-both-places kilo .github/workflows/publish.yml
upstream-literal kilo tests/version-test.sh
version-check-if-merged kilo .github/workflows/release.yml
vm-hand-list kilo .github/workflows/shape.yml'
[ "$out" = "$want" ] || { echo "FAIL: a repo with no workflows must not swallow the repos after it; delta ships an undeclared arm64 tool, echo declares one with no job, foxtrot's arm64 is its updater's; the generator lists golf, whose latest release defines ___cxa_throw, and not hotel, which declares it; india ships its product with no standalone archive, juliet with one, and two Linux archives misnamed; kilo has one line of each newer kind: got [$out]"; exit 1; }
[ -f "$work/clones/.gen-conventions-grandfathered" ] || { echo "FAIL: the generator must mark the directory it owns"; exit 1; }

out="$(sh "$G" "$work/clones" 2>"$work/err")" || { echo "FAIL: a rerun in an owned directory must refresh: $(cat "$work/err")"; exit 1; }
[ "$out" = "$want" ] || { echo "FAIL: rerun differs: [$out]"; exit 1; }

printf 'HTTP 502: Bad Gateway\n' > "$work/src/charlie.release-error"
sh "$G" "$work/clones" >/dev/null 2>"$work/err" && { echo "FAIL: a release that cannot be read must fail the generator, not read as no release"; exit 1; }
grep -q 'charlie' "$work/err" || { echo "FAIL: the failure should name the repo: $(cat "$work/err")"; exit 1; }
rm -f "$work/src/charlie.release-error"

mkdir "$work/foreign"; printf 'mine\n' > "$work/foreign/file"
sh "$G" "$work/foreign" >/dev/null 2>&1 && { echo "FAIL: a non-empty directory without the sentinel must be refused"; exit 1; }
[ "$(cat "$work/foreign/file")" = mine ] && [ ! -e "$work/foreign/.gen-conventions-grandfathered" ] \
  || { echo "FAIL: a refused directory must be left untouched"; exit 1; }

mkdir "$work/nofleet"
MAVERGREEN_FLEET="$work/bin/absent" sh "$G" "$work/nofleet" >/dev/null 2>"$work/err" && { echo "FAIL: with no mavergreen-fleet the generator must fail, not print a list without macos-runner and linux-gate"; exit 1; }
grep -q 'cannot get the pinned mavergreen-fleet' "$work/err" || { echo "FAIL: the failure should name mavergreen-fleet: $(cat "$work/err")"; exit 1; }

mkdir "$work/empty"; sh "$G" "$work/empty" >/dev/null 2>&1 || { echo "FAIL: an empty directory is the generator's to use"; exit 1; }

git -C "$work/clones/alpha" sparse-checkout set --no-cone /nothing >/dev/null 2>&1
sh "$G" "$work/clones" >/dev/null 2>"$work/err" && { echo "FAIL: a sparse clone must be refused, or its absent files' lines read as unused"; exit 1; }
grep -q 'alpha hides tracked files' "$work/err" || { echo "FAIL: the refusal should name the clone: $(cat "$work/err")"; exit 1; }
git -C "$work/clones/alpha" sparse-checkout disable >/dev/null 2>&1
f="$(git -C "$work/clones/alpha" ls-files | head -1)"; git -C "$work/clones/alpha" update-index --assume-unchanged "$f"; rm -f "$work/clones/alpha/$f"
sh "$G" "$work/clones" >/dev/null 2>"$work/err" && { echo "FAIL: a clone missing a tracked file the reset cannot restore must be refused"; exit 1; }
grep -q 'alpha hides tracked files' "$work/err" || { echo "FAIL: the refusal should name the clone: $(cat "$work/err")"; exit 1; }
git -C "$work/clones/alpha" update-index --no-assume-unchanged "$f"; git -C "$work/clones/alpha" checkout -q -- "$f"
sh "$G" "$work/clones" >/dev/null 2>"$work/err" || { echo "FAIL: a restored clone must pass: $(cat "$work/err")"; exit 1; }

git -C "$work/clones/alpha" remote set-url origin https://github.com/Somebody/alpha.git
printf 'dirty\n' > "$work/clones/alpha/keep"
sh "$G" "$work/clones" >/dev/null 2>"$work/err" && { echo "FAIL: a clone whose origin is not Mavergreen/<name> must be refused"; exit 1; }
grep -q 'not Mavergreen/alpha' "$work/err" || { echo "FAIL: the refusal should name the origin: $(cat "$work/err")"; exit 1; }
[ -f "$work/clones/alpha/keep" ] || { echo "FAIL: a refused clone must not be reset or removed"; exit 1; }

git -C "$work/clones/alpha" remote set-url origin https://github.com/Mavergreen/alpha.git
rm -rf "$work/clones/bravo"; mkdir "$work/clones/bravo"; printf 'x\n' > "$work/clones/bravo/f"
sh "$G" "$work/clones" >/dev/null 2>&1 && { echo "FAIL: a non-git directory where a clone belongs must be refused"; exit 1; }
[ -f "$work/clones/bravo/f" ] || { echo "FAIL: that directory must be left alone"; exit 1; }

# spec: scripts/gen-conventions-grandfathered.sh -- git walks up from a non-git directory, so an outer
#       checkout whose origin is Mavergreen/<name> must not pass for the clone and be reset.
mkdir -p "$work/outer/clones/alpha"; : > "$work/outer/clones/.gen-conventions-grandfathered"
git clone -q "file://$work/src/alpha" "$work/outer/co" >/dev/null 2>&1
mv "$work/outer/co/.git" "$work/outer/.git"; rm -rf "$work/outer/co"
git -C "$work/outer" remote set-url origin https://github.com/Mavergreen/alpha.git
git -C "$work/outer" -c user.name=t -c user.email=t@t commit -q --allow-empty -m local
printf 'dirty\n' > "$work/outer/keep"; head="$(git -C "$work/outer" rev-parse HEAD)"
printf 'alpha\n' > "$work/repos"
sh "$G" "$work/outer/clones" >/dev/null 2>"$work/err" && { echo "FAIL: a non-git directory inside an outer checkout must be refused"; exit 1; }
grep -q 'not itself a git checkout' "$work/err" || { echo "FAIL: the refusal should say why: $(cat "$work/err")"; exit 1; }
[ "$(git -C "$work/outer" rev-parse HEAD)" = "$head" ] && [ -f "$work/outer/keep" ] \
  || { echo "FAIL: the outer checkout must not be reset"; exit 1; }

printf 'alpha\n../escape\n' > "$work/repos"
sh "$G" "$work/clones2" >/dev/null 2>&1 && { echo "FAIL: a repo name that is a path must be refused"; exit 1; }

echo "PASS: gen-conventions-grandfathered"
