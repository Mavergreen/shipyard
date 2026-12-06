#!/bin/sh
# platform: host-agnostic
# spec: scripts/check-artifact-conformance.sh consumes a fact stream so it can be tested without
#       fabricating real .pkg files; the extraction that produces those facts
#       (scripts/artifact-facts.sh) is exercised for real in CI at package time.
set -eu
unset GITHUB_REPOSITORY
here="$(cd "$(dirname "$0")" && pwd)"
S="$here/../scripts/check-artifact-conformance.sh"

# spec: both helpers append the completion sentinel that artifact-facts.sh ends a successful run
#       with, so every fixture below stays about the one fact it is probing rather than restating
#       the sentinel. The sentinel's own behaviour is tested at the end of this file, by fixtures
#       that bypass these helpers -- appending it here would otherwise make "the checker requires
#       a sentinel" untestable through them.
ok() {  # facts on stdin must pass
  printf '%s\nend-of-facts\n' "$2" | sh "$S" >/dev/null 2>&1 || { echo "FAIL $1: expected pass"; exit 1; }
}
no() {
  no_stream "$1" "$2" "$(printf '%s\nend-of-facts' "$3")"
}
no_stream() {  # a real or fixture stream must fail, and name the check
  out="$(printf '%s\n' "$3" | sh "$S" 2>&1)" && { echo "FAIL $1: expected failure"; exit 1; }
  printf '%s\n' "$out" | grep -qi "$2" || { echo "FAIL $1: should mention '$2', got: $out"; exit 1; }
}

GOOD='expected 1.26.5-mavericks.5
pkg golang-1.26.5-native-mavericks.5.pkg 1.26.5-mavericks.5 10.9.5 dev.mavergreen.golang.go126
appcast appcast.xml 1.26.5-mavericks.5 golang-1.26.5-native-mavericks.5.pkg 4096 10.9.5
asset golang-1.26.5-native-mavericks.5.pkg 4096
asset appcast.xml 700'
ok "a coherent release" "$GOOD"

# spec: SKILL.md "SDK pinning" -- the sdk-pin rule over every shipped Mach-O slice.
M='macho golang-1.26.5-native-mavericks.5.pkg usr/local/go/bin/go'
ok "a pinned x86_64 slice" "$GOOD
$M x86_64 EXECUTE 10.9 10.9 aa"
no "an x86_64 slice linked against the runner's SDK" "sdk-pin" "$GOOD
$M x86_64 EXECUTE 10.9 26.5 aa"
ok "a pinned arm64 slice" "$GOOD
deviation arm64:usr/local/go/* developers on Apple Silicon run this toolchain to build Mavericks artifacts
$M arm64 EXECUTE 11.0 11.3 aa"
no "an arm64 slice on the runner's SDK" "sdk-pin" "$GOOD
$M arm64 EXECUTE 11.0 26.5 aa"
ok "a kext records no version" "$GOOD
$M x86_64 KEXTBUNDLE - - aa"
ok "a 10.9-SDK archive member records sdk n/a" "$GOOD
$M x86_64 OBJECT 10.9 n/a aa"
no "an i386 slice has no pin" "sdk-pin" "$GOOD
$M i386 OBJECT 10.7 26.5 aa"
ok "pinned Sparkle passes on its content" "$GOOD
macho p.pkg Library/X.app/Contents/Frameworks/Sparkle.framework/Versions/A/Sparkle x86_64 DYLIB 10.9 12.0 95ad6ce1558b1ffef550455bf9aa05ad6686d434279631d170ab92fb3747c93f"
no "a different Sparkle does not" "sdk-pin" "$GOOD
macho p.pkg Library/X.app/Contents/Frameworks/Sparkle.framework/Versions/A/Sparkle x86_64 DYLIB 10.9 12.0 bb"
ok "a declared sdk-pin deviation excuses the files its glob names" "$GOOD
deviation sdk-pin:usr/local/go/src/* Go's own race-detector and testdata objects, shipped verbatim in src/
macho p.pkg usr/local/go/src/runtime/race/race_darwin.syso x86_64 OBJECT 10.12 14.4 aa"
no "and only those" "sdk-pin" "$GOOD
deviation sdk-pin:usr/local/go/src/* Go's own race-detector and testdata objects, shipped verbatim in src/
macho p.pkg usr/local/go/bin/go x86_64 EXECUTE 10.9 26.5 aa"

# spec: SKILL.md "Standalone archive" -- a standalone archive is the pkg's tree, so a deviation declared
#       in pkg terms matches an archive entry at the path the pkg installs it; golang-127's cross archive.
SA=go127-cross-1.27.4-mavericks.14-macos-arm64.tar.gz
ST=go127-cross-1.27.4-mavericks.14
ok "a pkg-terms sdk-pin deviation excuses the archive entry the pkg installs there" "$GOOD
deviation sdk-pin:*/go127-cross/bin/* Go 1.27's linker stamps 13.0
deviation sdk-pin:*/go127-cross/pkg/tool/darwin_arm64/* Go 1.27's linker stamps 13.0
macho $SA $ST/bin/go arm64 EXECUTE 13.0 26.2 aa
macho $SA $ST/pkg/tool/darwin_arm64/link arm64 EXECUTE 13.0 26.2 aa"
no "an undeclared archive entry still fails" "sdk-pin: $SA installs $ST/bin/go (arm64)" "$GOOD
deviation sdk-pin:*/go127-cross/pkg/tool/darwin_arm64/* Go 1.27's linker stamps 13.0
macho $SA $ST/bin/go arm64 EXECUTE 13.0 26.2 aa"
ok "an archive-path glob still matches the raw entry" "$GOOD
deviation sdk-pin:$ST/bin/* the archive's own spelling
macho $SA $ST/bin/go arm64 EXECUTE 13.0 26.2 aa"
ok "an app at the archive's top maps to Applications" "$GOOD
deviation sdk-pin:Applications/Go.app/* the app the pkg installs in Applications
macho $SA $ST/Go.app/Contents/MacOS/Go arm64 EXECUTE 13.0 26.2 aa"
no "the mapping is the archive's own product's tree, not another's" "sdk-pin" "$GOOD
deviation sdk-pin:usr/local/mavergreen/go127/bin/* the native product's tree
macho $SA $ST/bin/go arm64 EXECUTE 13.0 26.2 aa"
no "an entry outside the archive's top is not mapped" "sdk-pin" "$GOOD
deviation sdk-pin:*/go127-cross/bin/* Go 1.27's linker stamps 13.0
macho $SA other/bin/go arm64 EXECUTE 13.0 26.2 aa"
no "a tarball that is not a standalone archive is not mapped" "sdk-pin" "$GOOD
deviation sdk-pin:usr/local/mavergreen/go127-cross/bin/* Go 1.27's linker stamps 13.0
macho go127-cross-1.27.4-mavericks.14-linux-x86_64.tar.gz $ST/bin/go arm64 EXECUTE 13.0 26.2 aa"
ok "a pkg-terms cxxabi deviation excuses the archive entry the pkg installs there" "$GOOD
deviation cxxabi:usr/local/mavergreen/go127-cross/bin/* vendored; exit: when it links libcxx22
cxxabi-defines $SA $ST/bin/go arm64 ___cxa_throw visible"
no "an undeclared archive entry still fails cxxabi" "cxxabi: $SA installs $ST/bin/go" "$GOOD
cxxabi-defines $SA $ST/bin/go arm64 ___cxa_throw visible"

# spec: SKILL.md "Family conventions" check 37 -- a pkg's arm64 slice is a declared deviation,
#       '- arm64:<glob>: <reason>' matched against the install path; a Sparkle updater's slices are
#       exempt, and a repo grandfathered as modern-smoke is warned rather than failed.
T='macho golang-1.26.5-native-mavericks.5.pkg usr/local/mavergreen/go126/bin/go'
U='sparkle golang-1.26.5-native-mavericks.5.pkg Library/Application%20Support/Mavergreen/go126-updater.app https://github.com/Mavergreen/golang-126/releases/latest/download/go126.xml
macho golang-1.26.5-native-mavericks.5.pkg Library/Application%20Support/Mavergreen/go126-updater.app/Contents/MacOS/go126-updater arm64 EXECUTE 11.0 11.3 aa'
no "an undeclared arm64 tool slice" "arm64: golang-1.26.5-native-mavericks.5.pkg installs usr/local/mavergreen/go126/bin/go" "$GOOD
$T x86_64 EXECUTE 10.9 10.9 aa
$T arm64 EXECUTE 11.0 11.3 aa"
ok "a declared arm64 tool slice" "$GOOD
deviation arm64:usr/local/mavergreen/go126/bin/* developers on Apple Silicon run this toolchain to build Mavericks artifacts
$T x86_64 EXECUTE 10.9 10.9 aa
$T arm64 EXECUTE 11.0 11.3 aa"
no "a declaration covers only the install paths its glob names" "arm64: golang-1.26.5-native-mavericks.5.pkg installs usr/local/mavergreen/go126/bin/go" "$GOOD
deviation arm64:build/build.sh a source path names nothing the pkg installs
$T arm64 EXECUTE 11.0 11.3 aa"
no "a declaration of another check does not cover it" "with an arm64 slice" "$GOOD
deviation sdk-pin:usr/local/mavergreen/go126/bin/* not an arm64 declaration
$T arm64 EXECUTE 11.0 11.3 aa"
ok "an updater-only arm64 slice needs no declaration" "$GOOD
$U"
ok "artifact-facts reports a payload's Mach-O before its bundles" "$GOOD
$(printf '%s\n' "$U" | sed -n 2p)
$(printf '%s\n' "$U" | sed -n 1p)"
no "the updater exemption is the updater's bundle, not a path beside it" "with an arm64 slice" "$GOOD
$U
macho golang-1.26.5-native-mavericks.5.pkg Library/Application%20Support/Mavergreen/go126-updater.app-helper/tool arm64 EXECUTE 11.0 11.3 aa"
no "another pkg's updater exempts nothing here" "with an arm64 slice" "$GOOD
pkg other-1.26.5-mavericks.5.pkg 1.26.5-mavericks.5 10.9.5 dev.mavergreen.golang.go126
sparkle other-1.26.5-mavericks.5.pkg Library/Application%20Support/Mavergreen/go126-updater.app https://github.com/Mavergreen/golang-126/releases/latest/download/go126.xml
macho golang-1.26.5-native-mavericks.5.pkg Library/Application%20Support/Mavergreen/go126-updater.app/Contents/MacOS/go126-updater arm64 EXECUTE 11.0 11.3 aa"
R='manifest golang-1.26.5-native-mavericks.5.pkg go126 dev.mavergreen.golang.go126 go126
registered go126 dev.mavergreen.golang.go126 golang-126
derived go126 dev.mavergreen.golang.go126.updater dev.mavergreen.golang.go126-updatecheck Library/Application%20Support/Mavergreen/go126-updater.app https://github.com/Mavergreen/golang-126/releases/latest/download/go126.xml'
_ro="$(printf '%s\n%s\n%s\nend-of-facts\n' "$GOOD" "$R" "$U" | sh "$S" 2>&1)" || :
printf '%s\n' "$_ro" | grep -q 'with an arm64 slice' && { echo "FAIL: the registry's updater is exempt: $_ro"; exit 1; }
printf '%s\n' "$_ro" | grep -q 'arm64: 0 declared, 0 undeclared' && { echo "FAIL: the arm64 summary prints only when there is something to count: $_ro"; exit 1; }
no "a product with a registered updater exempts only that bundle" "with an arm64 slice" "$GOOD
$R
sparkle golang-1.26.5-native-mavericks.5.pkg Applications/Vendor.app https://vendor.example/appcast.xml
macho golang-1.26.5-native-mavericks.5.pkg Applications/Vendor.app/Contents/MacOS/Vendor arm64 EXECUTE 11.0 11.3 aa"
ok "an x86_64-only pkg needs no declaration" "$GOOD
$T x86_64 EXECUTE 10.9 10.9 aa"
ok "a shipped tarball is not a pkg" "$GOOD
macho tools.tar.gz bin/go arm64 EXECUTE 11.0 11.3 aa"
no "arm64e is an arm64 slice" "with an arm64 slice" "$GOOD
$T arm64e EXECUTE 11.0 11.3 aa"

# spec: SKILL.md "Family conventions" check 37 -- an '- arm64-pure-go:<glob>: <reason>' slice is
#       declared like an arm64 one and needs no modern-smoke job, because conformance proves it on Linux:
#       a Go binary without cgo, linked by Go's own linker, loading only what Go's runtime loads, a macOS
#       LC_BUILD_VERSION at the arm64 floor, an x86_64 slice beside it, and an ad-hoc signature whose every
#       page hash matches. Any finding fails, and no deviation of the same name excuses it.
GP='golang-1.26.5-native-mavericks.5.pkg usr/local/mavergreen/go126/bin/gofmt'
GD='deviation arm64-pure-go:usr/local/mavergreen/go126/bin/gofmt gofmt runs on Apple Silicon development hosts'
GL='/usr/lib/libSystem.B.dylib,/usr/lib/libresolv.9.dylib,/System/Library/Frameworks/CoreFoundation.framework/Versions/A/CoreFoundation,/System/Library/Frameworks/Security.framework/Versions/A/Security'
GM="macho $GP x86_64 EXECUTE 10.9 10.9 aa
macho $GP arm64 EXECUTE 11.0 11.3 aa"
pg() {  # $1 cgo, $2 linker, $3 loads, $4 platform, $5 minos, $6 codesig
  printf 'pure-go %s arm64 %s %s %s %s %s %s' "$GP" "$1" "$2" "$3" "$4" "$5" "$6"
}
ok "a proven arm64-pure-go slice" "$GOOD
$GD
$GM
$(pg 0 internal "$GL" 1 11.0 ok)"
ok "a pure-go slice loading only libSystem" "$GOOD
$GD
$GM
$(pg 0 internal /usr/lib/libSystem.B.dylib 1 11.0 ok)"
_po="$(printf '%s\n%s\n%s\n%s\nend-of-facts\n' "$GOOD" "$GD" "$GM" "$(pg 0 internal "$GL" 1 11.0 ok)" | sh "$S" 2>&1)" || :
printf '%s\n' "$_po" | grep -q 'arm64: 1 declared, 0 undeclared' || { echo "FAIL: an arm64-pure-go slice counts as declared: $_po"; exit 1; }
printf '%s\n' "$_po" | grep -q 'arm64-pure-go: proved 1 arm64 slice' || { echo "FAIL: the pure-go proof is reported: $_po"; exit 1; }
no "a covered slice artifact-facts did not read" "arm64-pure-go: golang-1.26.5-native-mavericks.5.pkg installs usr/local/mavergreen/go126/bin/gofmt (arm64): no pure-go facts" "$GOOD
$GD
$GM"
no "a cgo slice" "arm64-pure-go: .*gofmt (arm64): built with cgo (CGO_ENABLED=1)" "$GOOD
$GD
$GM
$(pg 1 internal "$GL" 1 11.0 ok)"
no "a slice with no Go build info" "arm64-pure-go: .*gofmt (arm64): carries no Go build info" "$GOOD
$GD
$GM
$(pg not-go internal "$GL" 1 11.0 ok)"
no "a Go build info with no CGO_ENABLED" "arm64-pure-go: .*gofmt (arm64): built with cgo (CGO_ENABLED=none)" "$GOOD
$GD
$GM
$(pg none internal "$GL" 1 11.0 ok)"
no "an externally linked slice" "arm64-pure-go: .*gofmt (arm64): linked by an external linker" "$GOOD
$GD
$GM
$(pg 0 external "$GL" 1 11.0 ok)"
no "a slice loading another library" "arm64-pure-go: .*gofmt (arm64): loads /usr/local/lib/libfoo.dylib" "$GOOD
$GD
$GM
$(pg 0 internal "/usr/lib/libSystem.B.dylib,/usr/local/lib/libfoo.dylib" 1 11.0 ok)"
no "a slice with no LC_BUILD_VERSION" "arm64-pure-go: .*gofmt (arm64): records no LC_BUILD_VERSION" "$GOOD
$GD
$GM
$(pg 0 internal "$GL" none - ok)"
no "a slice built for another platform" "arm64-pure-go: .*gofmt (arm64): LC_BUILD_VERSION platform 2, not macOS (1)" "$GOOD
$GD
$GM
$(pg 0 internal "$GL" 2 11.0 ok)"
no "a slice above the arm64 floor" "arm64-pure-go: .*gofmt (arm64): minos 13.0, not the arm64 floor 11.0" "$GOOD
$GD
$GM
$(pg 0 internal "$GL" 1 13.0 ok)"
ok "an sdk-pin deviation lets minos stand above the floor, as for any slice" "$GOOD
$GD
deviation sdk-pin:usr/local/mavergreen/go126/bin/* Go's linker stamps its own minos; exit: the family's Go at 11.0
$GM
$(pg 0 internal "$GL" 1 13.0 ok)"
no "no deviation lets minos fall below the floor" "arm64-pure-go: .*gofmt (arm64): minos 10.15, below the arm64 floor 11.0" "$GOOD
$GD
deviation sdk-pin:usr/local/mavergreen/go126/bin/* Go's linker stamps its own minos; exit: the family's Go at 11.0
$GM
$(pg 0 internal "$GL" 1 10.15 ok)"
no "a slice with no x86_64 beside it" "arm64-pure-go: .*gofmt (arm64): has no x86_64 slice beside it" "$GOOD
$GD
macho $GP arm64 EXECUTE 11.0 11.3 aa
$(pg 0 internal "$GL" 1 11.0 ok)"
no "an unsigned slice" "arm64-pure-go: .*gofmt (arm64): ad-hoc code signature: unsigned" "$GOOD
$GD
$GM
$(pg 0 internal "$GL" 1 11.0 unsigned)"
no "a corrupted page" "arm64-pure-go: .*gofmt (arm64): ad-hoc code signature: page-3-hash-mismatch" "$GOOD
$GD
$GM
$(pg 0 internal "$GL" 1 11.0 page-3-hash-mismatch)"
no "the failure says the fix" "drop the arm64-pure-go declaration and run modern-smoke" "$GOOD
$GD
$GM
$(pg 1 internal "$GL" 1 11.0 ok)"
no "an arm64-pure-go declaration excuses only the paths it names" "arm64: golang-1.26.5-native-mavericks.5.pkg installs usr/local/mavergreen/go126/bin/go with an arm64 slice" "$GOOD
$GD
$T arm64 EXECUTE 11.0 11.3 aa"
ok "a slice under both arm64 and arm64-pure-go is still proven" "$GOOD
$GD
deviation arm64:usr/local/mavergreen/go126/bin/* developers on Apple Silicon run this toolchain
$GM
$(pg 0 internal "$GL" 1 11.0 ok)"
no "a slice under both arm64 and arm64-pure-go still fails its proof" "built with cgo" "$GOOD
$GD
deviation arm64:usr/local/mavergreen/go126/bin/* developers on Apple Silicon run this toolchain
$GM
$(pg 1 internal "$GL" 1 11.0 ok)"
ok "a tarball's slice is not judged" "$GOOD
deviation arm64-pure-go:bin/* a tarball's own path
macho tools.tar.gz bin/go arm64 EXECUTE 11.0 11.3 aa
pure-go tools.tar.gz bin/go arm64 1 external - none - unsigned"

# spec: SKILL.md "Artifact conformance" -- every Go binary in a pkg or archive, any arch, records
#       -trimpath=true, or Go's stamped CGO_* flags and host paths make builds differ by host;
#       '- go-trimpath:<glob>: <reason>' excuses the paths it names, in pkg terms for an archive too.
GT='go-trimpath golang-1.26.5-native-mavericks.5.pkg usr/local/mavergreen/go126/bin/go'
ok "a Go binary built with -trimpath" "$GOOD
$GT x86_64 yes
$GT arm64 yes"
no "a Go binary built without -trimpath" "go-trimpath: usr/local/mavergreen/go126/bin/go in golang-1.26.5-native-mavericks.5.pkg is a Go binary built without -trimpath; Go stamps CGO_\* flags and host paths into it, so builds differ by host -- build with go build -trimpath (or GOFLAGS=-trimpath)" "$GOOD
$GT x86_64 no"
no "one slice without -trimpath is enough" "built without -trimpath" "$GOOD
$GT x86_64 yes
$GT arm64 no"
no "unreadable Go build info" "go-trimpath: .*bin/go in golang-1.26.5-native-mavericks.5.pkg is a Go binary whose build info cannot be read" "$GOOD
$GT x86_64 unreadable"
no "an archive's Go binary too" "go-trimpath: bin/go in tools.tar.gz is a Go binary built without -trimpath" "$GOOD
go-trimpath tools.tar.gz bin/go x86_64 no"
ok "a go-trimpath deviation excuses the paths it names" "$GOOD
deviation go-trimpath:usr/local/mavergreen/go126/bin/* make.bash builds the toolchain; exit: when it passes -trimpath
$GT x86_64 no"
no "a go-trimpath deviation excuses only the paths it names" "built without -trimpath" "$GOOD
deviation go-trimpath:usr/local/mavergreen/go126/pkg/* the tools only
$GT x86_64 no"

_gfs="$(mktemp -d "${TMPDIR:-/tmp}/conformance-gf.XXXXXX")"   # template: 10.9 BSD mktemp requires one
cp -R "$here/../scripts" "$_gfs/scripts"
printf 'modern-smoke golang-126 release.yml:modern-smoke\n' > "$_gfs/scripts/conventions-grandfathered"
_gfo="$(printf '%s\n%s\n%s\nend-of-facts\n' "$GOOD" "repository Mavergreen/golang-126" "$T arm64 EXECUTE 11.0 11.3 aa" | sh "$_gfs/scripts/check-artifact-conformance.sh" 2>&1)" \
  || { echo "FAIL: a grandfathered repo's undeclared arm64 slice warns, never fails: $_gfo"; exit 1; }
printf '%s\n' "$_gfo" | grep -q '^::warning::conformance: arm64: golang-1.26.5-native-mavericks.5.pkg installs usr/local/mavergreen/go126/bin/go' \
  || { echo "FAIL: a grandfathered repo's undeclared arm64 slice is reported as a ::warning:: naming it: $_gfo"; exit 1; }
_gfo="$(printf '%s\n%s\n%s\nend-of-facts\n' "$GOOD" "repository Mavergreen/golang-127" "$T arm64 EXECUTE 11.0 11.3 aa" | sh "$_gfs/scripts/check-artifact-conformance.sh" 2>&1)" \
  && { echo "FAIL: another repo's modern-smoke line excuses nothing here: $_gfo"; exit 1; }
printf 'macos-runner golang-126 release.yml:modern-smoke\n' > "$_gfs/scripts/conventions-grandfathered"
_gfo="$(printf '%s\n%s\n%s\nend-of-facts\n' "$GOOD" "repository Mavergreen/golang-126" "$T arm64 EXECUTE 11.0 11.3 aa" | sh "$_gfs/scripts/check-artifact-conformance.sh" 2>&1)" \
  && { echo "FAIL: another check's grandfathered line excuses nothing here: $_gfo"; exit 1; }
rm -rf "$_gfs"

X='macho golang-1.26.5-native-mavericks.5.pkg usr/local/mavergreen/go126/bin/go x86_64 EXECUTE 10.9 10.9 aa'
C='golang-1.26.5-native-mavericks.5.pkg usr/local/mavergreen/go126/bin/go'
no "a program defining ___cxa_throw fails" "cxxabi: golang-1.26.5-native-mavericks.5.pkg installs usr/local/mavergreen/go126/bin/go (x86_64), which defines C++ runtime machinery beyond Recaulk's back-fills: ___cxa_throw" "$GOOD
$X
cxxabi-defines $C x86_64 ___cxa_throw visible"
no "the failure says how to declare it" "declare '- cxxabi:usr/local/mavergreen/go126/bin/go: <reason>; exit: " "$GOOD
$X
cxxabi-defines $C x86_64 ___cxa_throw visible"
_cxf="$GOOD
$X"
for _i in 1 2 3 4 5 6 7; do _cxf="$_cxf
cxxabi-defines $C x86_64 ___cxa_s$_i visible"; done
_cxo="$(printf '%s\nend-of-facts\n' "$_cxf" | sh "$S" 2>&1)" && { echo "FAIL: seven definitions fail"; exit 1; }
printf '%s\n' "$_cxo" | grep -q 'beyond Recaulk.s back-fills: ___cxa_s1 ___cxa_s2 ___cxa_s3 ___cxa_s4 ___cxa_s5 and 2 more' \
  || { echo "FAIL: a cxxabi failure names the first five symbols, then a count: $_cxo"; exit 1; }
[ "$(printf '%s\n' "$_cxo" | grep -c 'which defines')" = 1 ] \
  || { echo "FAIL: a cxxabi failure is reported once per artifact path: $_cxo"; exit 1; }
no "a hidden definition is a second runtime too" "beyond Recaulk's back-fills: ___cxa_throw(hidden) ___gxx_personality_v0(hidden) -- one process gets one C++ runtime, hidden or not" "$GOOD
$X
cxxabi-defines $C x86_64 ___cxa_throw hidden
cxxabi-defines $C x86_64 ___gxx_personality_v0 hidden"
_cxf="$GOOD
$X"
for _i in 1 2 3 4 5 6 7 8 9 10 11 12 13 14 15 16 17 18 19 20 21 22; do _cxf="$_cxf
cxxabi-defines p.pkg usr/local/mavergreen/go126/bin/t$_i x86_64 ___cxa_throw visible"; done
_cxo="$(printf '%s\nend-of-facts\n' "$_cxf" | sh "$S" 2>&1)" && { echo "FAIL: 22 violating files fail"; exit 1; }
[ "$(printf '%s\n' "$_cxo" | grep -c 'which defines')" = 20 ] && printf '%s\n' "$_cxo" | grep -q 'cxxabi: and 2 more files' \
  || { echo "FAIL: cxxabi failures are capped at 20 files, then a count: $_cxo"; exit 1; }
ok "a declared path passes" "$GOOD
deviation cxxabi:usr/local/mavergreen/go126/bin/* Go's cgo runtime links its own libc++abi; exit: when it links libcxx22
$X
cxxabi-defines $C x86_64 ___cxa_throw visible"
no "a cxxabi declaration covers only the paths its glob names" "cxxabi: golang" "$GOOD
deviation cxxabi:usr/local/mavergreen/go126/lib/* another path; exit: never
$X
cxxabi-defines $C x86_64 ___cxa_throw visible"
no "another check's declaration does not cover cxxabi" "cxxabi: golang" "$GOOD
deviation sdk-pin:usr/local/mavergreen/go126/bin/* not a cxxabi declaration
$X
cxxabi-defines $C x86_64 ___cxa_throw visible"
no "a definition in one slice of a fat binary fails" "go (arm64), which defines" "$GOOD
deviation arm64:usr/local/mavergreen/go126/bin/* developers on Apple Silicon run this toolchain
$X
macho $C arm64 EXECUTE 11.0 11.3 aa
cxxabi-defines $C arm64 ___cxa_throw visible"
no "loading a second libc++abi fails" "cxxabi: golang-1.26.5-native-mavericks.5.pkg installs usr/local/mavergreen/go126/bin/go (x86_64), which loads /opt/vendor/lib/libc++abi.1.dylib" "$GOOD
$X
cxxabi-loads $C x86_64 /opt/vendor/lib/libc++abi.1.dylib"
no "a load path with a space is decoded" "which loads @rpath/Vendor Runtime/libc++abi.dylib" "$GOOD
$X
cxxabi-loads $C x86_64 @rpath/Vendor%20Runtime/libc++abi.dylib"
ok "a declared load passes" "$GOOD
deviation cxxabi:usr/local/mavergreen/go126/* vendored; exit: when upstream links libcxx22
$X
cxxabi-loads $C x86_64 @rpath/libc++abi.dylib"

_gfs="$(mktemp -d "${TMPDIR:-/tmp}/conformance-gf.XXXXXX")"   # template: 10.9 BSD mktemp requires one
cp -R "$here/../scripts" "$_gfs/scripts"
gfrun() {  # $1 = the grandfathered file's one line, $2 = the repository; the facts are on stdin
  printf '%s\n' "$1" > "$_gfs/scripts/conventions-grandfathered"
  { printf '%s\nrepository Mavergreen/%s\n%s\n' "$GOOD" "$2" "$X"; cat; printf 'end-of-facts\n'; } | sh "$_gfs/scripts/check-artifact-conformance.sh" 2>&1
}
_gfo="$(printf 'cxxabi-defines %s x86_64 ___cxa_throw hidden\n' "$C" | gfrun 'cxxabi golang-126 usr/local/mavergreen/go126/bin/go' golang-126)" \
  || { echo "FAIL: a grandfathered repo's violation warns and passes: $_gfo"; exit 1; }
printf '%s\n' "$_gfo" | grep -q "^::warning::conformance: cxxabi: golang-1.26.5-native-mavericks.5.pkg installs usr/local/mavergreen/go126/bin/go (x86_64), which defines .*(grandfathered: cxxabi golang-126 usr/local/mavergreen/go126/bin/go)$" \
  || { echo "FAIL: a grandfathered cxxabi violation is a ::warning:: naming its line: $_gfo"; exit 1; }
_gfo="$(printf 'cxxabi-loads %s x86_64 /opt/vendor/lib/libc++abi.1.dylib\n' "$C" | gfrun 'cxxabi golang-126 usr/local/mavergreen/go126/bin/go' golang-126)" \
  || { echo "FAIL: a grandfathered repo's second libc++abi load warns and passes: $_gfo"; exit 1; }
printf '%s\n' "$_gfo" | grep -q '^::warning::conformance: cxxabi: .*which loads /opt/vendor/lib/libc++abi.1.dylib' \
  || { echo "FAIL: a grandfathered load is a ::warning::: $_gfo"; exit 1; }
_gfo="$(printf 'cxxabi-defines %s x86_64 ___cxa_throw visible\n' "$C" | gfrun 'cxxabi golang-127 usr/local/mavergreen/go126/bin/go' golang-126)" \
  && { echo "FAIL: another repo's cxxabi line excuses nothing here: $_gfo"; exit 1; }
_gfo="$(printf 'cxxabi-defines %s x86_64 ___cxa_throw visible\n' "$C" | gfrun 'cxxabi golang-126 usr/local/mavergreen/go126/bin/gofmt' golang-126)" \
  && { echo "FAIL: another path's cxxabi line excuses nothing here: $_gfo"; exit 1; }
_gfo="$(printf 'cxxabi-defines %s x86_64 ___cxa_throw visible\n' "$C" | gfrun 'modern-smoke golang-126 usr/local/mavergreen/go126/bin/go' golang-126)" \
  && { echo "FAIL: another check's grandfathered line excuses nothing here: $_gfo"; exit 1; }
_gfo="$(printf '%s\n%s\nrepository Mavergreen/golang-126\nmacho p.pkg usr/local/mavergreen/go126/bin/a%%20b x86_64 EXECUTE 10.9 10.9 aa\ncxxabi-defines p.pkg usr/local/mavergreen/go126/bin/a%%20b x86_64 ___cxa_throw visible\nend-of-facts\n' "$GOOD" "$X" \
  | { printf 'cxxabi golang-126 usr/local/mavergreen/go126/bin/a%%20b\n' > "$_gfs/scripts/conventions-grandfathered"; sh "$_gfs/scripts/check-artifact-conformance.sh" 2>&1; })" \
  || { echo "FAIL: a grandfathered path keeps its %20 encoding, one field per line: $_gfo"; exit 1; }
_gfo="$(printf 'cxxabi-defines %s %s/bin/go arm64 ___cxa_throw visible\n' "$SA" "$ST" | gfrun 'cxxabi golang-127 usr/local/mavergreen/go127-cross/bin/go' golang-127)" \
  || { echo "FAIL: a pkg-terms grandfathered cxxabi line covers the archive entry the pkg installs there: $_gfo"; exit 1; }
printf '%s\n' "$_gfo" | grep -q "^::warning::conformance: cxxabi: $SA installs $ST/bin/go .*(grandfathered: cxxabi golang-127 usr/local/mavergreen/go127-cross/bin/go)$" \
  || { echo "FAIL: an archive entry excused by a pkg-terms grandfathered line warns naming that line: $_gfo"; exit 1; }
rm -rf "$_gfs"

no "pkg version disagrees with the tag" "version" 'expected 1.26.5-mavericks.5
pkg p.pkg 1.26.5-mavericks.4 10.9.5 dev.mavergreen.golang.go126
asset p.pkg 10'

no "appcast version disagrees with the pkg" "version" 'expected 1.26.5-mavericks.5
pkg p.pkg 1.26.5-mavericks.5 10.9.5 dev.mavergreen.golang.go126
appcast appcast.xml 1.26.5-mavericks.4 p.pkg 10
asset p.pkg 10
asset appcast.xml 700'

no "appcast points at an asset that was not published" "enclosure" 'expected 1.0.0-mavericks.1
pkg p.pkg 1.0.0-mavericks.1 10.9.5 dev.mavergreen.x
appcast appcast.xml 1.0.0-mavericks.1 ghost.pkg 10
asset p.pkg 10
asset appcast.xml 700'

no "appcast enclosure length disagrees with the real file" "length" 'expected 1.0.0-mavericks.1
pkg p.pkg 1.0.0-mavericks.1 10.9.5 dev.mavergreen.x
appcast appcast.xml 1.0.0-mavericks.1 p.pkg 999
asset p.pkg 10
asset appcast.xml 700'

no "a .pkg without the 10.9.5 floor" "floor" 'expected 1.0.0-mavericks.1
pkg p.pkg 1.0.0-mavericks.1 10.13 dev.mavergreen.x
asset p.pkg 10'

no "an identifier outside the family scheme" "identifier" 'expected 1.0.0-mavericks.1
pkg p.pkg 1.0.0-mavericks.1 10.9.5 com.example.thing
asset p.pkg 10'

no "a version outside the family scheme" "scheme" 'expected 1.0.0
pkg p.pkg 1.0.0 10.9.5 dev.mavergreen.x
asset p.pkg 10'

# spec: SKILL.md "Versioning" -- a declared scheme sets the version's shape; per-product entries
#       apply to the products the release's manifests name.
scheme_ok() {
  out="$(printf '%s\nend-of-facts\n' "$2" | sh "$S" 2>&1)" || :
  printf '%s\n' "$out" | grep -q '^conformance: scheme: version' && { echo "FAIL $1: scheme should pass, got: $out"; exit 1; }
  :
}
scheme_no() {
  out="$(printf '%s\nend-of-facts\n' "$3" | sh "$S" 2>&1)" && { echo "FAIL $1: expected failure"; exit 1; }
  printf '%s\n' "$out" | grep '^conformance: scheme: ' | grep -qF -- "$2" || { echo "FAIL $1: the scheme check should say '$2', got: $out"; exit 1; }
}
for v in 1.0.0-mavericks.1 v1.0.0-mavericks.1; do
  ok "the undeclared port scheme accepts $v" "expected $v
pkg p.pkg $v 10.9.5 dev.mavergreen.x
asset p.pkg 10"
done
for v in 1.0.0-mavericks.1junk -mavericks.1; do
  scheme_no "the undeclared port scheme refuses $v" "version '$v' is not <upstream>-mavericks.N" "expected $v
pkg p.pkg $v 10.9.5 dev.mavergreen.x
asset p.pkg 10"
done
ok "an undeclared port scheme retains a stated deviation" 'expected 1.0.0-mavericks.1junk
deviation scheme this release retains the old suffix for compatibility
pkg p.pkg 1.0.0-mavericks.1junk 10.9.5 dev.mavergreen.x
asset p.pkg 10'
ok "a declared self-upstream-date version needs no deviation" 'expected 20261128.1
versioning * self-upstream-date
pkg p.pkg 20261128.1 10.9.5 dev.mavergreen.x
asset p.pkg 10'
scheme_no "a port version in a self-upstream-date repo" "version '1.0.0-mavericks.1' does not fit the scheme INGREDIENTS.md declares for what it ships: self-upstream-date" 'expected 1.0.0-mavericks.1
versioning * self-upstream-date
pkg p.pkg 1.0.0-mavericks.1 10.9.5 dev.mavergreen.x
asset p.pkg 10'
ok "a declared port version passes" 'expected 1.0.0-mavericks.1
versioning * port
pkg p.pkg 1.0.0-mavericks.1 10.9.5 dev.mavergreen.x
asset p.pkg 10'
scheme_no "a self-upstream-date version in a port repo" "does not fit the scheme INGREDIENTS.md declares for what it ships: port" 'expected 20261128.1
versioning * port
pkg p.pkg 20261128.1 10.9.5 dev.mavergreen.x
asset p.pkg 10'
for v in 1.0.974 v1.0.974; do
  ok "a counter version $v, with or without its v" "expected $v
versioning * counter
pkg p.pkg $v 10.9.5 dev.mavergreen.x
asset p.pkg 10"
done
scheme_no "a counter version is three numbers" "counter" 'expected 1.0
versioning * counter
pkg p.pkg 1.0 10.9.5 dev.mavergreen.x
asset p.pkg 10'
for v in 0.0.20261128.1 v0.0.20261128.1; do
  ok "a date-semver version $v" "expected $v
versioning * date-semver
pkg p.pkg $v 10.9.5 dev.mavergreen.x
asset p.pkg 10"
done
scheme_no "a bare date is not date-semver" "date-semver" 'expected 20261128.1
versioning * date-semver
pkg p.pkg 20261128.1 10.9.5 dev.mavergreen.x
asset p.pkg 10'
for v in 2.3.4 v2.3.4; do
  ok "a semver version $v" "expected $v
versioning * semver
pkg p.pkg $v 10.9.5 dev.mavergreen.x
asset p.pkg 10"
done
scheme_no "a self-upstream-date version takes no v" "self-upstream-date" 'expected v20261128.1
versioning * self-upstream-date
pkg p.pkg v20261128.1 10.9.5 dev.mavergreen.x
asset p.pkg 10'
ok "a scheme deviation still excuses a version its declared scheme refuses" 'expected 1.0.0-mavericks.1
versioning * self-upstream-date
deviation scheme this release is a one-off repackage
pkg p.pkg 1.0.0-mavericks.1 10.9.5 dev.mavergreen.x
asset p.pkg 10'
PER='versioning go126 port
versioning tool self-upstream-date'
scheme_ok "a per-product entry holds the product its manifest names" "expected 20261128.1
$PER
pkg tool.pkg 20261128.1 10.9.5 dev.mavergreen.tool
manifest tool.pkg tool dev.mavergreen.tool tool"
scheme_no "and refuses another product's shape" "version '1.26.5-mavericks.5' does not fit the scheme INGREDIENTS.md declares for what it ships: self-upstream-date" "expected 1.26.5-mavericks.5
$PER
pkg tool.pkg 1.26.5-mavericks.5 10.9.5 dev.mavergreen.tool
manifest tool.pkg tool dev.mavergreen.tool tool"
scheme_ok "the port product takes the port shape" "expected 1.26.5-mavericks.5
$PER
pkg go.pkg 1.26.5-mavericks.5 10.9.5 dev.mavergreen.golang.go126
manifest go.pkg go126 dev.mavergreen.golang.go126 go126"
scheme_no "and not the date shape" "port" "expected 20261128.1
$PER
pkg go.pkg 20261128.1 10.9.5 dev.mavergreen.golang.go126
manifest go.pkg go126 dev.mavergreen.golang.go126 go126"
ok "with no manifest naming a declared product, any declared scheme's shape passes" "expected 20261128.1
$PER
pkg p.pkg 20261128.1 10.9.5 dev.mavergreen.x
asset p.pkg 10"
scheme_no "and one that fits none fails" "version '2.3.4' fits none of the schemes INGREDIENTS.md declares: port self-upstream-date" "expected 2.3.4
$PER
pkg p.pkg 2.3.4 10.9.5 dev.mavergreen.x
asset p.pkg 10"

no "two pkgs of one release disagree about the version" "version" 'expected 1.0.0-mavericks.1
pkg native.pkg 1.0.0-mavericks.1 10.9.5 dev.mavergreen.x
pkg cross.pkg 1.0.0-mavericks.2 10.9.5 dev.mavergreen.x-cross
asset native.pkg 10
asset cross.pkg 10'

ok "a tools product with no updater ships no appcast, and that is fine" 'expected 20221003-mavericks.2
pkg ed25519-20221003-mavericks.2.pkg 20221003-mavericks.2 10.9.5 dev.mavergreen.ed25519
asset ed25519-20221003-mavericks.2.pkg 10'

# platform: a component .pkg (PackageInfo, no Distribution) has no os-version floor by
#           construction -- floors are a productbuild concept. Its effective minimum lives in
#           the appcast that ships it. golang's cross product is exactly this: it TARGETS 10.9
#           but RUNS on 11.0+, so demanding 10.9.5 of it would be wrong.
ok "a component pkg whose appcast declares the minimum" 'expected 1.26.5-mavericks.5
pkg golang-cross.pkg 1.26.5-mavericks.5 none dev.mavergreen.golang.go126-cross
appcast appcast-cross.xml 1.26.5-mavericks.5 golang-cross.pkg 10 11.0
asset golang-cross.pkg 10
asset appcast-cross.xml 700'

no "a component appcast with a malformed host minimum" "minimum system version" 'expected 1.26.5-mavericks.5
pkg golang-cross.pkg 1.26.5-mavericks.5 none dev.mavergreen.golang.go126-cross
appcast appcast-cross.xml 1.26.5-mavericks.5 golang-cross.pkg 10 11.future
asset golang-cross.pkg 10
asset appcast-cross.xml 700'

no "a same-shaped enclosure cannot lend a component its floor" "minimum system version for it" 'expected 1.26.5-mavericks.5
pkg golang-cross.pkg 1.26.5-mavericks.5 none dev.mavergreen.golang.go126-cross
appcast appcast-cross.xml 1.26.5-mavericks.5 golang-crossXpkg 10 11.0
asset golang-cross.pkg 10
asset golang-crossXpkg 10
asset appcast-cross.xml 700'

no "a pkg with no floor and no appcast to declare one" "floor" 'expected 1.0.0-mavericks.1
pkg orphan.pkg 1.0.0-mavericks.1 none dev.mavergreen.x
asset orphan.pkg 10'

ok "a product archive that does declare 10.9.5" 'expected 1.0.0-mavericks.1
pkg native.pkg 1.0.0-mavericks.1 10.9.5 dev.mavergreen.x
asset native.pkg 10'

no "an undeclared floor deviation still fails" "floor" 'expected 1.0.0-mavericks.1
pkg p.pkg 1.0.0-mavericks.1 11.0 dev.mavergreen.x
asset p.pkg 10'

ok "a declared floor deviation passes" 'expected 1.0.0-mavericks.1
deviation floor the cross toolchain runs on modern macOS and targets 10.9; it is not itself a 10.9 install
pkg p.pkg 1.0.0-mavericks.1 11.0 dev.mavergreen.x
asset p.pkg 10'

no "a deviation with no reason is not a deviation" "reason" 'expected 1.0.0-mavericks.1
deviation floor
pkg p.pkg 1.0.0-mavericks.1 11.0 dev.mavergreen.x
asset p.pkg 10'

no "a floor deviation is scoped to its own check and does not excuse a bad identifier" "identifier" 'expected 1.0.0-mavericks.1
deviation floor targets 10.9 rather than running on it
pkg p.pkg 1.0.0-mavericks.1 11.0 com.example.thing
asset p.pkg 10'

CROSS='expected 1.26.8-mavericks.7
deviation floor:golang-*-cross-*.pkg the cross toolchain runs on macOS 11 and later and only targets 10.9
pkg golang-1.26.8-cross-mavericks.7.pkg 1.26.8-mavericks.7 11.0 dev.mavergreen.golang.go126-cross
asset golang-1.26.8-cross-mavericks.7.pkg 10'
ok "a floor deviation scoped to the cross archive excuses its 11.0 floor" "$CROSS
pkg golang-1.26.8-native-mavericks.7.pkg 1.26.8-mavericks.7 10.9.5 dev.mavergreen.golang.go126
asset golang-1.26.8-native-mavericks.7.pkg 10"
_xerr="$(printf '%s\nend-of-facts\n' "$CROSS
pkg golang-1.26.8-native-mavericks.7.pkg 1.26.8-mavericks.7 11.0 dev.mavergreen.golang.go126
asset golang-1.26.8-native-mavericks.7.pkg 10" | sh "$S" 2>&1 >/dev/null)" \
  && { echo "FAIL: the cross archive's floor deviation must not excuse the native archive's 11.0 floor"; exit 1; }
printf '%s\n' "$_xerr" | grep -q 'golang-1.26.8-native-mavericks.7.pkg declares an install floor of 11.0' \
  || { echo "FAIL: the native archive must be the one named: $_xerr"; exit 1; }
printf '%s\n' "$_xerr" | grep -q 'cross-mavericks.7.pkg declares' \
  && { echo "FAIL: the cross archive is excused and must not be reported: $_xerr"; exit 1; }

# spec: scripts/check-artifact-conformance.sh -- each shipped Go/Clang pair's appcast keeps
#       its enclosure's own measured Distribution floor even after a package floor deviation.
PAIRED_GO="$CROSS
pkg golang-1.26.8-native-mavericks.7.pkg 1.26.8-mavericks.7 10.9.5 dev.mavergreen.golang.go126
asset golang-1.26.8-native-mavericks.7.pkg 10"
GO_FEEDS='appcast go126.xml 1.26.8-mavericks.7 golang-1.26.8-native-mavericks.7.pkg 10 10.9.5
appcast go126-cross.xml 1.26.8-mavericks.7 golang-1.26.8-cross-mavericks.7.pkg 10 11.0'
ok "paired notices retain independent appcast minima" "$PAIRED_GO
$GO_FEEDS"
ok "an equivalent spelling of the cross floor passes" "$PAIRED_GO
$(printf '%s\n' "$GO_FEEDS" | sed 's/ 11\.0$/ 11.0.0/')"
no "the cross appcast cannot advertise the flagship floor" 'go126-cross.xml.*10\.9\.5.*11\.0' "$PAIRED_GO
$(printf '%s\n' "$GO_FEEDS" | sed 's/ 11\.0$/ 10.9.5/')"
no "the flagship appcast cannot advertise the cross floor" 'go126.xml.*11\.0.*10\.9\.5' "$PAIRED_GO
$(printf '%s\n' "$GO_FEEDS" | sed 's/ 10\.9\.5$/ 11.0/')"
no "a paired cross appcast cannot omit its floor" 'go126-cross.xml.*11\.0' "$PAIRED_GO
$(printf '%s\n' "$GO_FEEDS" | sed 's/ 11\.0$/ -/')"
ok "a bare cross component still uses the appcast minimum" "$(printf '%s\n' "$PAIRED_GO" | sed 's/ 11\.0 dev.mavergreen.golang.go126-cross/ none dev.mavergreen.golang.go126-cross/')
$(printf '%s\n' "$GO_FEEDS" | sed 's/ 11\.0$/ 10.9.5/')"
ok "a standalone archive product's historical feed policy is unchanged" "$CROSS
$(printf '%s\n' "$GO_FEEDS" | sed -n 's/ 11\.0$/ 10.9.5/p')"
ok "unrelated package identifiers retain the generic appcast policy" "$(printf '%s\n' "$PAIRED_GO" | sed 's/dev\.mavergreen\.golang\.go126/dev.mavergreen.other/')
$(printf '%s\n' "$GO_FEEDS" | sed 's/ 11\.0$/ 10.9.5/')"

PAIRED_CLANG='expected 22.1.8-mavericks.37
deviation floor:clang-cross.pkg the cross toolchain runs on macOS 11 and targets 10.9
pkg clang-native.pkg 22.1.8-mavericks.37 10.9.5 dev.mavergreen.clang.clang22
pkg clang-cross.pkg 22.1.8-mavericks.37 11.0 dev.mavergreen.clang.clang22-cross
asset clang-native.pkg 10
asset clang-cross.pkg 10
appcast clang22.xml 22.1.8-mavericks.37 clang-native.pkg 10 10.9.5
appcast clang22-cross.xml 22.1.8-mavericks.37 clang-cross.pkg 10 11.0'
ok "paired Clang appcasts advertise their corresponding minima" "$PAIRED_CLANG"
no "a paired Clang feed cannot advertise an older cross minimum" 'clang22-cross.xml.*10\.9\.5.*11\.0' \
  "$(printf '%s\n' "$PAIRED_CLANG" | sed 's/clang-cross.pkg 10 11\.0$/clang-cross.pkg 10 10.9.5/')"

# spec: scripts/check-artifact-conformance.sh's scoped deviations -- swift-toolchain
#       republishes swift.org's .pkg verbatim so the correspondence with download.swift.org
#       stays checkable. Its version, floor and identifier are UPSTREAM's and must stay that way
#       -- but that must not excuse the artifacts we do build alongside it.
MIRROR='expected 6.3.3-mavericks.2
deviation version:upstream-swift-*.pkg mirrored verbatim from swift.org; the version is upstream own
deviation floor:upstream-swift-*.pkg same mirror
deviation identifier:upstream-swift-*.pkg same mirror
pkg upstream-swift-6.3.3-RELEASE-osx.pkg 6.3.3.20260625101 10.11 org.swift.633202606251a
asset upstream-swift-6.3.3-RELEASE-osx.pkg 10'
ok "a scoped deviation excuses the mirrored pkg" "$MIRROR"

no "the same scoped deviation does NOT excuse our own artifact" "version" 'expected 6.3.3-mavericks.2
deviation version:upstream-swift-*.pkg mirrored verbatim from swift.org
pkg ours.pkg 6.3.3-mavericks.1 10.9.5 dev.mavergreen.swift
asset ours.pkg 10'

# platform: an enclosure URL carries the release tag. If it names another release, Sparkle
#           serves users a different build than the one just published -- the feed and the
#           release silently disagree, and every other check still passes because both
#           artifacts are individually fine.
ok "an enclosure pointing at this release" 'expected 1.26.5-mavericks.5
pkg p.pkg 1.26.5-mavericks.5 10.9.5 dev.mavergreen.golang.go126
appcast appcast.xml 1.26.5-mavericks.5 p.pkg 10 10.9.5
enclosure-url appcast.xml https://github.com/Mavergreen/golang/releases/download/1.26.5-mavericks.5/p.pkg
asset p.pkg 10
asset appcast.xml 700'

no "an enclosure pointing at a DIFFERENT release" "enclosure-url" 'expected 1.26.5-mavericks.5
pkg p.pkg 1.26.5-mavericks.5 10.9.5 dev.mavergreen.golang.go126
appcast appcast.xml 1.26.5-mavericks.5 p.pkg 10 10.9.5
enclosure-url appcast.xml https://github.com/Mavergreen/golang/releases/download/1.26.5-mavericks.4/p.pkg
asset p.pkg 10
asset appcast.xml 700'

# spec: scripts/check-artifact-conformance.sh's build-info records -- the artifacts cannot
#       answer this: golang's native .pkg carries the CA bundle and the shim, its cross .pkg
#       legitimately does not (cross-built apps look at the native prefix). "Same shim, same CA"
#       is a claim about INPUTS, so each variant records what it used and conformance compares
#       the records.
ok "variants agreeing on their ingredients" 'expected 1.26.5-mavericks.5
build-info build-info-native.txt mls_version 1.5.2-mavericks.2
build-info build-info-native.txt ca_sha256 3ff344e30b9b
build-info build-info-cross.txt mls_version 1.5.2-mavericks.2
build-info build-info-cross.txt ca_sha256 3ff344e30b9b
pkg n.pkg 1.26.5-mavericks.5 10.9.5 dev.mavergreen.golang.go126
asset n.pkg 10'

no "variants built from DIFFERENT shim pins" "mls_version" 'expected 1.26.5-mavericks.5
build-info build-info-native.txt mls_version 1.5.2-mavericks.2
build-info build-info-cross.txt mls_version 1.5.2-mavericks.1
pkg n.pkg 1.26.5-mavericks.5 10.9.5 dev.mavergreen.golang.go126
asset n.pkg 10'

no "variants built from different CA bundles" "ca_sha256" 'expected 1.26.5-mavericks.5
build-info build-info-native.txt ca_sha256 3ff344e30b9b
build-info build-info-cross.txt ca_sha256 9a1c72b4aa0f
pkg n.pkg 1.26.5-mavericks.5 10.9.5 dev.mavergreen.golang.go126
asset n.pkg 10'

ok "keys that SHOULD differ per variant are not evidence of disagreement" 'expected 1.26.5-mavericks.5
build-info build-info-native.txt variant native
build-info build-info-native.txt arch x86_64
build-info build-info-native.txt prefix /usr/local/go126
build-info build-info-cross.txt variant cross
build-info build-info-cross.txt arch arm64
build-info build-info-cross.txt prefix /usr/local/go126-cross
pkg n.pkg 1.26.5-mavericks.5 10.9.5 dev.mavergreen.golang.go126
asset n.pkg 10'

ok "a single-variant product has nothing to compare against" 'expected 1.5.2-mavericks.2
build-info build-info.txt mls_version 1.5.2-mavericks.2
pkg p.pkg 1.5.2-mavericks.2 10.9.5 dev.mavergreen.legacysupport
asset p.pkg 10'

ok "a declared disagreement, with a reason" 'expected 1.26.5-mavericks.5
deviation ingredients the cross variant is deliberately built against the previous shim this once
build-info build-info-native.txt mls_version 1.5.2-mavericks.2
build-info build-info-cross.txt mls_version 1.5.2-mavericks.1
pkg n.pkg 1.26.5-mavericks.5 10.9.5 dev.mavergreen.golang.go126
asset n.pkg 10'

# spec: scripts/check-artifact-conformance.sh -- "ok" must not be indistinguishable from
#       "compared nothing". A check whose silence means both "agreed" and "there was nothing to
#       look at" cannot be trusted the day the records stop shipping.
out="$(printf '%s\n' 'expected 1.0.0-mavericks.1
build-info build-info-a.txt commit abc
build-info build-info-b.txt commit abc
pkg p.pkg 1.0.0-mavericks.1 10.9.5 dev.mavergreen.x
asset p.pkg 10
end-of-facts' | sh "$S")"
printf '%s\n' "$out" | grep -qi 'compared 2' \
  || { echo "FAIL should say how many records it compared; got: $out"; exit 1; }

out="$(printf '%s\n' 'expected 1.0.0-mavericks.1
pkg p.pkg 1.0.0-mavericks.1 10.9.5 dev.mavergreen.x
asset p.pkg 10
end-of-facts' | sh "$S")"
printf '%s\n' "$out" | grep -qi 'no build records' \
  || { echo "FAIL should say when there was nothing to compare; got: $out"; exit 1; }

AF="$here/../scripts/artifact-facts.sh"

# spec: both the appcast <description> and the Release body are built from dist/RELEASE_NOTES.md
#       today, which is exactly why the assertion is cheap and why a future change that breaks
#       the coupling should be loud: a 10.9 user reading the update dialog must not be told a
#       different story than the Release page.
# spec: scripts/check-artifact-conformance.sh -- the displayed install floor comes from the owning package, never the appcast.
NOTE_FLOOR='expected 1.0.0-mavericks.1
notes-floor RELEASE_NOTES.md 10.9.5
pkg p.pkg 1.0.0-mavericks.1 10.9.5 dev.mavergreen.x
asset p.pkg 10'
ok "notes floor follows the actual package" "$NOTE_FLOOR"
no "an incorrect notes floor cannot be excused by a conforming package" "notes-floor" "$(printf '%s\n' "$NOTE_FLOOR" | sed 's/^notes-floor RELEASE_NOTES.md 10.9.5$/notes-floor RELEASE_NOTES.md 10.9/')"
no "a notes floor cannot be vouched for without a release package" "notes-floor" 'expected 1.0.0-mavericks.1
notes-floor RELEASE_NOTES.md 10.9.5'
no "a mirror cannot vouch for the notes floor" "notes-floor" "$MIRROR
notes-floor RELEASE_NOTES.md 10.11"
ok "shared notes describe the flagship while the cross archive keeps its own floor" "$CROSS
pkg golang-1.26.8-native-mavericks.7.pkg 1.26.8-mavericks.7 10.9.5 dev.mavergreen.golang.go126
asset golang-1.26.8-native-mavericks.7.pkg 10
notes-floor RELEASE_NOTES.md 10.9.5"
no "cross archive alone cannot vouch for a lower floor" "notes-floor" "$CROSS
notes-floor RELEASE_NOTES.md 10.9.5"

ok "notes: agreement passes" 'expected 9.9p2-mavericks.6
notes-render RELEASE_NOTES.md aaaa1111
appcast-notes appcast.xml aaaa1111'

no "notes: disagreement fails" "notes" 'expected 9.9p2-mavericks.6
notes-render RELEASE_NOTES.md aaaa1111
appcast-notes appcast.xml bbbb2222'

no "notes: an appcast with no description fails, since an empty one is a defect (what a 10.9 user reads in the update dialog) not an absence to skip" "notes" 'expected 9.9p2-mavericks.6
notes-render RELEASE_NOTES.md aaaa1111
appcast-notes appcast.xml'

ok "notes: a product with no appcast at all (a component-only release) has nothing to compare" 'expected 9.9p2-mavericks.6
notes-render RELEASE_NOTES.md aaaa1111'

ok "notes: a declared deviation excuses it, with a reason, like every other check" 'expected 9.9p2-mavericks.6
deviation notes the swift.org pkg is republished verbatim with its own notes
notes-render RELEASE_NOTES.md aaaa1111
appcast-notes appcast.xml bbbb2222'

# spec: the notes file's basename is a per-repo INPUT (release-assets.sh's --notes-file), so a
#       product staging its body under a name artifact-facts.sh's RELEASE_NOTES.md case does not
#       recognize must not get a green run with this whole layer silently disabled. An
#       appcast-notes fact with NO notes-render to compare against is the same "records stopped
#       shipping" shape as an outright disagreement, and must not be quietly skipped.
no "notes: an appcast-notes fact with no notes-render is not silently skipped" "notes" 'expected 9.9p2-mavericks.6
appcast-notes appcast.xml aaaa1111'

# spec: scripts/gen_appcast.sh + scripts/artifact-facts.sh -- not a hand-written fixture. A
#       fixture that does not match what the renderer actually emits would let this check pass
#       while proving nothing about the real coupling. Build a real notes file, render a real
#       appcast from it with gen_appcast.sh (the same tool a release uses), then ask
#       artifact-facts.sh for both digests.
GA="$here/../scripts/gen_appcast.sh"
_nr="$(mktemp -d "${TMPDIR:-/tmp}/af-notes.XXXXXX")"
mkdir -p "$_nr/dist"
cat > "$_nr/dist/RELEASE_NOTES.md" <<'NOTES'
## Summary

Some bug fixes.

- Fixed a thing
- Fixed another thing

**Note:** upgrade recommended.

---

Requires 10.9.5 or later.
NOTES
sh "$GA" "Test Channel" "9.9p2-mavericks.6" "https://example.com/x.pkg" "10.9.5" \
  "$_nr/dist/RELEASE_NOTES.md" 'sparkle:edSignature="x" length="10"' > "$_nr/dist/appcast.xml"
_facts="$(sh "$AF" "$_nr/dist" 9.9p2-mavericks.6 "$_nr")"
# spec: scripts/artifact-facts.sh -- emitted facts retain the exact floor of the generated footer.
mkdir "$_nr/dist-floor"
sed 's/^Requires 10\.9\.5 or later\.$/Requires Mac OS X 10.9.5 or later./' "$_nr/dist/RELEASE_NOTES.md" > "$_nr/dist-floor/RELEASE_NOTES.md"
_floor_facts="$(sh "$AF" "$_nr/dist-floor" 9.9p2-mavericks.6 "$_nr")"
printf '%s\n' "$_floor_facts" | grep -qxF 'notes-floor RELEASE_NOTES.md 10.9.5' ||
  { echo 'FAIL: the notes footer did not become an exact floor fact';exit 1; }
_render_digest="$(printf '%s\n' "$_facts" | sed -n 's/^notes-render [^ ]* \(..*\)$/\1/p')"
_appcast_digest="$(printf '%s\n' "$_facts" | sed -n 's/^appcast-notes [^ ]* \(..*\)$/\1/p')"
[ -n "$_render_digest" ] \
  || { echo "FAIL: artifact-facts emitted no notes-render fact for a real notes file"; exit 1; }
[ "$_render_digest" = "$_appcast_digest" ] \
  || { echo "FAIL: notes-render and appcast-notes digests should agree for a real rendered pair; got '$_render_digest' vs '$_appcast_digest'"; exit 1; }

# spec: scripts/artifact-facts.sh -- a REAL appcast with its <description> emptied must extract
#       as "no digest". Not a hand-written appcast: start from the real one just built and
#       remove only its CDATA
#       content, leaving the <description></description> tags in place. This is the specific
#       shape that distinguishes "probe for a CDATA section" from "probe for a <description> tag"
#       (the latter would find the empty tags present, compute a digest of nothing, and fail for
#       the wrong reason -- a mismatch -- rather than reporting no digest at all). Assert directly
#       on the FACT LINE artifact-facts.sh emits, not just on the checker's downstream pass/fail,
#       since both probes lead to failure either way; only the fact itself tells them apart.
mkdir -p "$_nr/dist-nodesc"
cp "$_nr/dist/RELEASE_NOTES.md" "$_nr/dist-nodesc/RELEASE_NOTES.md"
awk '
  /<description>/ && /<!\[CDATA\[/ { print "      <description></description>"; skip = 1; next }
  skip && /<\/description>/ { skip = 0; next }
  skip { next }
  { print }
' "$_nr/dist/appcast.xml" > "$_nr/dist-nodesc/appcast.xml"
grep -q '<description></description>' "$_nr/dist-nodesc/appcast.xml" \
  || { echo "FAIL: test setup did not produce an empty <description> fixture"; exit 1; }
_nodesc_facts="$(sh "$AF" "$_nr/dist-nodesc" 9.9p2-mavericks.6 "$_nr")"
_nodesc_line="$(printf '%s\n' "$_nodesc_facts" | grep '^appcast-notes ')"
[ "$_nodesc_line" = "appcast-notes appcast.xml" ] \
  || { echo "FAIL: an emptied <description> should emit 'appcast-notes appcast.xml' with no digest field; got: $_nodesc_line"; exit 1; }
no_stream "notes: a real appcast with an emptied description fails" "notes" "$_nodesc_facts"

# spec: scripts/artifact-facts.sh -- a REAL appcast built from genuinely DIFFERENT notes must be
#       detected as a mismatch. Two real renders, not a hand-typed hash: this pins the digest
#       computation's sensitivity to actual content, not just its plumbing.
cat > "$_nr/dist/RELEASE_NOTES_B.md" <<'NOTES'
## Summary

Some bug fixes.

- Fixed a totally different thing

Requires 10.9.5 or later.
NOTES
sh "$GA" "Test Channel" "9.9p2-mavericks.6" "https://example.com/x.pkg" "10.9.5" \
  "$_nr/dist/RELEASE_NOTES_B.md" 'sparkle:edSignature="x" length="10"' > "$_nr/dist/appcast-b.xml"
mkdir -p "$_nr/dist-mismatch"
cp "$_nr/dist/RELEASE_NOTES.md" "$_nr/dist-mismatch/RELEASE_NOTES.md"     # notes-render from A
cp "$_nr/dist/appcast-b.xml" "$_nr/dist-mismatch/appcast.xml"             # appcast rendered from B
_mismatch_facts="$(sh "$AF" "$_nr/dist-mismatch" 9.9p2-mavericks.6 "$_nr")"
_a_digest="$(printf '%s\n' "$_mismatch_facts" | sed -n 's/^notes-render [^ ]* \(..*\)$/\1/p')"
_b_digest="$(printf '%s\n' "$_mismatch_facts" | sed -n 's/^appcast-notes [^ ]* \(..*\)$/\1/p')"
[ "$_a_digest" != "$_b_digest" ] \
  || { echo "FAIL: rendering two genuinely different notes files should not produce equal digests"; exit 1; }
no_stream "notes: a real appcast rendered from DIFFERENT notes is a mismatch" "notes" "$_mismatch_facts"

# spec: scripts/artifact-facts.sh -- the style line must be stripped by TAG, not by its literal
#       CSS text. Change the injected
#       <style>...</style> line's content in a real appcast (same tag, different CSS) and confirm
#       the digests still agree. If the extraction ever regresses to matching gen_appcast.sh's
#       specific "Helvetica Neue" string instead of the <style ...>...</style> shape, this is what
#       catches it -- gen_appcast.sh is free to change that CSS without this check caring.
mkdir -p "$_nr/dist-css"
cp "$_nr/dist/RELEASE_NOTES.md" "$_nr/dist-css/RELEASE_NOTES.md"
sed 's#<style>body{font-family:"Helvetica Neue",Helvetica,Arial,sans-serif;font-size:13px;}</style>#<style>body{color:red}</style>#' \
  "$_nr/dist/appcast.xml" > "$_nr/dist-css/appcast.xml"
grep -q '<style>body{color:red}</style>' "$_nr/dist-css/appcast.xml" \
  || { echo "FAIL: test setup did not change the injected CSS"; exit 1; }
_css_facts="$(sh "$AF" "$_nr/dist-css" 9.9p2-mavericks.6 "$_nr")"
_css_render_digest="$(printf '%s\n' "$_css_facts" | sed -n 's/^notes-render [^ ]* \(..*\)$/\1/p')"
_css_appcast_digest="$(printf '%s\n' "$_css_facts" | sed -n 's/^appcast-notes [^ ]* \(..*\)$/\1/p')"
[ "$_css_render_digest" = "$_css_appcast_digest" ] \
  || { echo "FAIL: changing the injected CSS content should not change the digest (tag-based stripping regressed to a literal string match)"; exit 1; }

rm -rf "$_nr"

# spec: scripts/artifact-facts.sh -- the style-line strip must be anchored, so it cannot
#       over-strip real content. esc()
#       HTML-escapes '<' before any of our own tags are injected, so no notes-derived line can
#       ever start with a literal "<style" -- but a legitimate content line CAN contain that
#       substring somewhere in the MIDDLE (e.g. prose mentioning an inline style). Hand-built, not
#       from the renderer: this probes the extraction awk's own precision (the ^ anchor), a
#       property the renderer's escaping makes it impossible to exercise through --render-notes
#       itself. Without the anchor, an unanchored /<style/ would strip this legitimate line too,
#       silently losing real content from the digest.
_m14="$(mktemp -d "${TMPDIR:-/tmp}/af-notes-m14.XXXXXX")"
mkdir -p "$_m14/dist"
# spec: no RELEASE_NOTES.md here -- this probes only appcast.xml's extraction, and an empty one
#       would now be refused outright by the F4 fix below (correctly) rather than silently
#       ignored.
ASIDE='<p>An aside: <style>tiny</style> shown inline, deliberately not at line start.</p>'
cat > "$_m14/dist/appcast.xml" <<XML
<?xml version="1.0" encoding="utf-8"?>
<rss version="2.0" xmlns:sparkle="http://www.andymatuschak.org/xml-namespaces/sparkle">
  <channel>
    <item>
      <sparkle:shortVersionString>9.9p2-mavericks.6</sparkle:shortVersionString>
      <description><![CDATA[
<style>body{font-family:"Helvetica Neue",Helvetica,Arial,sans-serif;font-size:13px;}</style>
<p>Ordinary paragraph line one.</p>
$ASIDE
]]></description>
    </item>
  </channel>
</rss>
XML
_m14_facts="$(sh "$AF" "$_m14/dist" 9.9p2-mavericks.6 "$_m14")"
_m14_digest="$(printf '%s\n' "$_m14_facts" | sed -n 's/^appcast-notes [^ ]* \(..*\)$/\1/p')"
_m14_expected="$(printf '%s\n%s\n' '<p>Ordinary paragraph line one.</p>' "$ASIDE" | shasum -a 256 | cut -d' ' -f1)"
rm -rf "$_m14"
[ -n "$_m14_digest" ] \
  || { echo "FAIL: M14 fixture emitted no appcast-notes digest at all"; exit 1; }
[ "$_m14_digest" = "$_m14_expected" ] \
  || { echo "FAIL: the boilerplate <style> line should be stripped but a mid-line '<style' occurrence in real content must survive; got '$_m14_digest', expected '$_m14_expected'"; exit 1; }

# spec: scripts/artifact-facts.sh -- a renderer failure must not be swallowed into a quiet
#       sha256-of-empty. `render-notes | shasum` (a pipeline) would let gen_appcast.sh's own
#       refusal of an empty notes file exit
#       non-zero while the pipeline's LAST command (shasum) still exits 0, so set -eu never fires
#       and artifact-facts.sh would keep going with a notes-render fact for nothing at all -- one
#       of two ways "both sides empty, therefore equal, therefore pass" could happen.
#       artifact-facts.sh itself must fail.
_empty="$(mktemp -d "${TMPDIR:-/tmp}/af-notes-empty.XXXXXX")"
mkdir -p "$_empty/dist"
: > "$_empty/dist/RELEASE_NOTES.md"
_empty_out="$(mktemp "${TMPDIR:-/tmp}/af-notes-empty-out.XXXXXX")"
if sh "$AF" "$_empty/dist" 9.9p2-mavericks.6 "$_empty" >"$_empty_out" 2>&1; then
  rm -rf "$_empty"; rm -f "$_empty_out"
  echo "FAIL: artifact-facts.sh should refuse an empty RELEASE_NOTES.md, not emit a notes-render fact for it"
  exit 1
fi
grep -qi 'render-notes' "$_empty_out" \
  || { echo "FAIL: artifact-facts.sh's failure on an empty notes file should name the renderer; got: $(cat "$_empty_out")"; rm -rf "$_empty"; rm -f "$_empty_out"; exit 1; }
rm -rf "$_empty"; rm -f "$_empty_out"

# platform: refusing the producer's known-bad exits is not enough -- the consumers run
#           `artifact-facts.sh dist "$VER" | check-artifact-conformance.sh` and a pipeline's exit
#       status is its LAST command's, with no consumer setting pipefail. The producer's exit
#       status is DISCARDED; dying only TRUNCATES the stream, and every check in the checker is a
#       "stay quiet when there are no records" check. So the checker requires the sentinel a
#       successful producer run ends with, and these fixtures bypass ok()/no() (which append it)
#       to say so. Every record present and correct, but the stream just stops: that must not be
#       a pass.
_trunc_out="$(printf '%s\n' 'expected 1.0.0-mavericks.1
pkg p.pkg 1.0.0-mavericks.1 10.9.5 dev.mavergreen.x
asset p.pkg 10' | sh "$S" 2>&1)" \
  && { echo "FAIL: a stream with no end-of-facts sentinel must not pass; got: $_trunc_out"; exit 1; }

for suffix in 'asset unmeasured 0' 'end-of-facts'; do
  _stream_rc=0
  printf '%s\nend-of-facts\n%s\n' "$GOOD" "$suffix" | sh "$S" > /dev/null 2>&1 || _stream_rc=$?
  [ "$_stream_rc" = 2 ] || { echo "FAIL: completion marker must appear exactly once as the last record ($suffix)"; exit 1; }
done

# spec: scripts/check-artifact-conformance.sh -- an `abort` record means the producer gave up,
#       so the stream is untrustworthy no matter what else it carries -- including a sentinel.
#       The two normally cannot coexist (a producer
#       that aborts never reaches its sentinel), so a stream with both has a completion marker
#       that did not come from a completed run: a dist/ file whose NAME contains a newline splits
#       its own `asset` record and forges a bare `end-of-facts`. Keying only on the sentinel read
#       that as "conformance: ok" while the producer was reporting failure.
_ab="$(printf 'expected 1.0.0-mavericks.1\nabort gen_appcast.sh --render-notes failed for RELEASE_NOTES.md\nend-of-facts\n' | sh "$S" 2>&1)" \
  && { echo "FAIL: a stream carrying an abort record must not pass, sentinel or not; got: $_ab"; exit 1; }
printf '%s\n' "$_ab" | grep -q 'aborted' \
  || { echo "FAIL: an aborted stream must name the producer's reason; got: $_ab"; exit 1; }

# spec: scripts/check-artifact-conformance.sh -- and the forged-sentinel shape itself, as a
#       real dist/ would emit it.
_fg="$(printf 'expected 1.0.0-mavericks.1\nasset A\nend-of-facts\nZ 0\nasset RELEASE_NOTES.md 0\nabort gen_appcast.sh --render-notes failed for RELEASE_NOTES.md\n' | sh "$S" 2>&1)" \
  && { echo "FAIL: a forged end-of-facts must not pass while an abort is present; got: $_fg"; exit 1; }
printf '%s\n' "$_trunc_out" | grep -qi 'incomplete' \
  || { echo "FAIL: a truncated stream should say it is incomplete; got: $_trunc_out"; exit 1; }

# spec: scripts/check-artifact-conformance.sh -- the human-readable cause must survive the
#       pipe. "The stream stopped" is true and useless; the operator needs to read WHY, which is
#       what the producer's `abort` record carries.
_abort_out="$(printf '%s\n' 'expected 1.0.0-mavericks.1
abort gen_appcast.sh --render-notes failed for RELEASE_NOTES.md' | sh "$S" 2>&1)" \
  && { echo "FAIL: a stream carrying an abort record must not pass; got: $_abort_out"; exit 1; }
printf '%s\n' "$_abort_out" | grep -qi 'render-notes failed for RELEASE_NOTES.md' \
  || { echo "FAIL: the checker should surface the abort reason; got: $_abort_out"; exit 1; }

# spec: INGREDIENTS.md -- a deviation must not be able to switch this off. Deviations are
#       emitted EARLY (before dist/ is walked) so they SURVIVE a truncation -- a product could
#       otherwise declare its way out of the one check that notices every other check was
#       skipped.
_dev_out="$(printf '%s\n' 'expected 1.0.0-mavericks.1
deviation end-of-facts we would rather not be checked, thanks
pkg p.pkg 1.0.0-mavericks.1 10.9.5 dev.mavergreen.x
asset p.pkg 10' | sh "$S" 2>&1)" \
  && { echo "FAIL: a deviation must not excuse a truncated stream; got: $_dev_out"; exit 1; }

# spec: scripts/artifact-facts.sh -- and the producer really does end a successful run with it,
#       as the LAST line.
_sent="$(mktemp -d "${TMPDIR:-/tmp}/af-sentinel.XXXXXX")"
mkdir -p "$_sent/dist"
printf 'a\n' > "$_sent/dist/some-asset.txt"
_sent_facts="$(sh "$AF" "$_sent/dist" 1.0.0-mavericks.1 "$_sent")"
rm -rf "$_sent"
[ "$(printf '%s\n' "$_sent_facts" | tail -1)" = "end-of-facts" ] \
  || { echo "FAIL: artifact-facts.sh must end a successful run with the sentinel; got: $(printf '%s\n' "$_sent_facts" | tail -1)"; exit 1; }

_ext="$(mktemp -d "${TMPDIR:-/tmp}/af-extract.XXXXXX")"
mkdir -p "$_ext/dist"
cat > "$_ext/dist/appcast.xml" <<'XML'
<?xml version="1.0" encoding="utf-8"?>
<rss version="2.0" xmlns:sparkle="http://www.andymatuschak.org/xml-namespaces/sparkle">
  <channel>
    <item>
      <sparkle:version>1000</sparkle:version>
      <sparkle:shortVersionString>1.0.0-mavericks.1</sparkle:shortVersionString>
      <sparkle:minimumSystemVersion>10.9.5</sparkle:minimumSystemVersion>
      <enclosure url="https://example.com/d/1.0.0-mavericks.1/p.pkg" length="4096" sparkle:edSignature="x" />
    </item>
  </channel>
</rss>
XML
cp "$_ext/dist/appcast.xml" "$_ext/dist/go126.xml"
_ext_facts="$(sh "$AF" "$_ext/dist" 1.0.0-mavericks.1 "$_ext")"
rm -rf "$_ext"
printf '%s\n' "$_ext_facts" | grep -qxF 'appcast appcast.xml 1.0.0-mavericks.1 p.pkg 4096 10.9.5' \
  || { echo "FAIL: the identifying version and the OS floor are ELEMENTS while the URL and the length are enclosure ATTRIBUTES, so reading either from the wrong half yields unknown/0 -- and the element to read is shortVersionString, not <sparkle:version> 1000, which is the orderable comparison key and deliberately not the release version. Expected 'appcast appcast.xml 1.0.0-mavericks.1 p.pkg 4096 10.9.5', got: $_ext_facts"; exit 1; }
printf '%s\n' "$_ext_facts" | grep -qxF 'appcast go126.xml 1.0.0-mavericks.1 p.pkg 4096 10.9.5' \
  || { echo "FAIL: a feed is named <short name>.xml, and any *.xml asset must be read as one: $_ext_facts"; exit 1; }

_rp="$(mktemp -d "${TMPDIR:-/tmp}/af-repository.XXXXXX")"
mkdir -p "$_rp/dist"; printf 'a\n' > "$_rp/dist/some-asset.txt"
_rp_set="$(GITHUB_REPOSITORY=Mavergreen/golang-126 sh "$AF" "$_rp/dist" 1.0.0-mavericks.1 "$_rp")"
_rp_unset="$(sh "$AF" "$_rp/dist" 1.0.0-mavericks.1 "$_rp")"
rm -rf "$_rp"
printf '%s\n' "$_rp_set" | grep -qx 'repository Mavergreen/golang-126' \
  || { echo "FAIL: artifact-facts reports \$GITHUB_REPOSITORY, which conformance holds each product's repo to: $_rp_set"; exit 1; }
printf '%s\n' "$_rp_unset" | grep -q '^repository ' \
  && { echo "FAIL: with no \$GITHUB_REPOSITORY there is nothing to compare, so no repository fact: $_rp_unset"; exit 1; }

# spec: RELEASE_NOTES.md -- END TO END, on the real failure rather than a fixture: the exact
#       dist that regressed. An empty RELEASE_NOTES.md kills the producer before dist/*'s later
#       entries (RELEASE_NOTES.md sorts first), so the appcast's unrelated description and its
#       enclosure naming a file in
#       ANOTHER release were never even described -- and the checker printed "conformance: ok".
#       Piped exactly as release.yml pipes it, with no pipefail, this must now be loud.
_e2e="$(mktemp -d "${TMPDIR:-/tmp}/af-e2e.XXXXXX")"
mkdir -p "$_e2e/dist"
: > "$_e2e/dist/RELEASE_NOTES.md"
cat > "$_e2e/dist/appcast.xml" <<'XML'
<?xml version="1.0" encoding="utf-8"?>
<rss version="2.0" xmlns:sparkle="http://www.andymatuschak.org/xml-namespaces/sparkle">
  <channel>
    <item>
      <sparkle:shortVersionString>9.9p2-mavericks.6</sparkle:shortVersionString>
      <sparkle:minimumSystemVersion>10.9.5</sparkle:minimumSystemVersion>
      <description><![CDATA[
<p>Text that is not this release's notes at all.</p>
]]></description>
      <enclosure url="https://github.com/Mavergreen/openssh/releases/download/9.9p2-mavericks.5/ghost.pkg" length="4096" sparkle:edSignature="x" />
    </item>
  </channel>
</rss>
XML
_e2e_out="$(sh "$AF" "$_e2e/dist" 9.9p2-mavericks.6 "$_e2e" 2>/dev/null | sh "$S" 2>&1)" \
  && { rm -rf "$_e2e"; echo "FAIL: a dist whose producer aborts must fail the pipeline, not pass it; got: $_e2e_out"; exit 1; }
printf '%s\n' "$_e2e_out" | grep -qi 'render-notes' \
  || { rm -rf "$_e2e"; echo "FAIL: the end-to-end failure should name the cause; got: $_e2e_out"; exit 1; }

# spec: scripts/artifact-facts.sh -- and a NORMAL dist still passes end to end, so the sentinel
#       is not just a way to fail everything.
mkdir -p "$_e2e/good"
cat > "$_e2e/good/RELEASE_NOTES.md" <<'NOTES'
## Summary

A real body.

- Fixed a thing
NOTES
# platform: a text file with a .pkg name would be reported `unreadable` by stevedore and fail for
#           a reason this fixture is not about, so it uses a .tgz instead. What it proves is
#           that a COMPLETE run reaches the sentinel and the checker accepts it -- the pkg
#           records have their own fixtures above. A real (if trivial) tarball, not a text file
#           wearing a .tgz name: artifact-facts.sh now extracts every shipped tarball looking for
#           Mach-O slices, and a non-tarball masquerading as one would abort for a reason this
#           fixture is not about, the same trap the comment above already names for .pkg.
mkdir -p "$_e2e/good-src"
printf 'payload\n' > "$_e2e/good-src/payload.txt"
( cd "$_e2e/good-src" && tar -czf "$_e2e/good/thing-9.9p2-mavericks.6.tgz" payload.txt ) || exit 1
rm -rf "$_e2e/good-src"
_good_len="$(wc -c < "$_e2e/good/thing-9.9p2-mavericks.6.tgz" | tr -d ' ')"
sh "$GA" "Test Channel" "9.9p2-mavericks.6" \
  "https://github.com/Mavergreen/openssh/releases/download/9.9p2-mavericks.6/thing-9.9p2-mavericks.6.tgz" \
  "10.9.5" "$_e2e/good/RELEASE_NOTES.md" "sparkle:edSignature=\"x\" length=\"$_good_len\"" \
  > "$_e2e/good/appcast.xml"
_good_out="$(sh "$AF" "$_e2e/good" 9.9p2-mavericks.6 "$_e2e" 2>&1 | sh "$S" 2>&1)" \
  || { rm -rf "$_e2e"; echo "FAIL: a normal dist must still pass end to end; got: $_good_out"; exit 1; }
printf '%s\n' "$_good_out" | grep -qi 'conformance: ok' \
  || { rm -rf "$_e2e"; echo "FAIL: a normal dist should report ok; got: $_good_out"; exit 1; }
rm -rf "$_e2e"

# spec: scripts/artifact-facts.sh "macho_facts" -- three ways a shipped Mach-O slice can be
#       unreadable, each of which must ABORT the stream (a record plus no end-of-facts) rather
#       than silently dropping the file and reporting a clean release.

# spec: scripts/macho-slices.sh -- a 5-byte "file" carrying the FEEDFACF magic and nothing else
#       is not a valid Mach-O anywhere: lipo -info rejects it on macOS, and lipo does not even
#       exist on Linux -- either way macho-slices.sh exits non-zero, and that failure must survive
#       as an abort record, not vanish as a skipped file.
_fc1="$(mktemp -d "${TMPDIR:-/tmp}/af-failclosed-a.XXXXXX")"
mkdir -p "$_fc1/src" "$_fc1/dist"
printf '\317\372\355\376x' > "$_fc1/src/tiny"
( cd "$_fc1/src" && tar -czf "$_fc1/dist/broken.tar.gz" tiny ) || exit 1
_fc1_facts="$(sh "$AF" "$_fc1/dist" 1.0.0-mavericks.1 "$_fc1" 2>/dev/null)" \
  && { rm -rf "$_fc1"; echo "FAIL: a tarball holding an unreadable Mach-O-magic file must abort, not succeed; got: $_fc1_facts"; exit 1; }
printf '%s\n' "$_fc1_facts" | grep -q '^abort cannot read a Mach-O' \
  || { rm -rf "$_fc1"; echo "FAIL: expected an 'abort cannot read a Mach-O' record; got: $_fc1_facts"; exit 1; }
printf '%s\n' "$_fc1_facts" | grep -qx 'end-of-facts' \
  && { rm -rf "$_fc1"; echo "FAIL: an aborted stream must not also carry end-of-facts; got: $_fc1_facts"; exit 1; }
printf '%s\n' "$_fc1_facts" | sh "$S" >/dev/null 2>&1 \
  && { rm -rf "$_fc1"; echo "FAIL: piping an aborted stream to the checker must not exit 0"; exit 1; }
rm -rf "$_fc1"

# spec: scripts/macho-slices.sh -- exit 1 is "not Mach-O", exit 4 a reader that failed. A fat binary (the
#       ambiguous cafebabe magic) skipped on 1 must still abort on 4: a failing OTOOL must not make the file
#       vanish from the stream. The verified cross tools build both arches on each supported host.
_fc4="$(mktemp -d "${TMPDIR:-/tmp}/af-failclosed-d.XXXXXX")"
mkdir -p "$_fc4/src" "$_fc4/dist" "$_fc4/bin"
printf 'int main(void){return 0;}\n' > "$_fc4/m.c"
# spec: scripts/fetch_clang22.sh and scripts/macho-slices.sh -- use the verified cross compiler/readers so this portable failure control runs on Linux and old macOS.
_fc4_cl="$(sh "$here/../scripts/fetch_clang22.sh" "$here/../components/clang22")" || { rm -rf "$_fc4";echo 'FAIL: pinned cross compiler is required for the fat-reader control';exit 1; }
"$_fc4_cl/bin/clang" --no-default-config -target x86_64-apple-macos10.9 -c "$_fc4/m.c" -o "$_fc4/x.o" || { rm -rf "$_fc4";exit 1; }
"$_fc4_cl/bin/clang" --no-default-config -target i386-apple-macos10.9 -c "$_fc4/m.c" -o "$_fc4/a.o" || { rm -rf "$_fc4";exit 1; }
"$_fc4_cl/bin/llvm-lipo" -create "$_fc4/x.o" "$_fc4/a.o" -output "$_fc4/src/fat" || { rm -rf "$_fc4";exit 1; }
( cd "$_fc4/src" && tar -czf "$_fc4/dist/fat.tar.gz" fat ) || exit 1
_fc4_positive="$(NM="$_fc4_cl/bin/llvm-nm" LIPO="$_fc4_cl/bin/llvm-lipo" OTOOL="$_fc4_cl/bin/llvm-otool" AR="$_fc4_cl/bin/llvm-ar" STRINGS="$_fc4_cl/bin/llvm-strings" sh "$AF" "$_fc4/dist" 1.0.0-mavericks.1 "$_fc4")" || { rm -rf "$_fc4";echo 'FAIL: real fat image positive control did not complete';exit 1; }
printf '%s\n' "$_fc4_positive" | awk '$1=="macho" && $2=="fat.tar.gz" {n++;if($4=="x86_64")x++;if($4=="i386")a++} END{exit n!=2 || x!=1 || a!=1}' || { rm -rf "$_fc4";echo 'FAIL: fat positive control did not measure both real slices';exit 1; }
for _fc4_sub in -l -hv; do
  printf '#!/bin/sh\ncase "$1" in %s) echo "otool: %s broke" >&2; exit 1 ;; esac\nexec "%s" "$@"\n' "$_fc4_sub" "$_fc4_sub" "$_fc4_cl/bin/llvm-otool" > "$_fc4/bin/otool"
  chmod +x "$_fc4/bin/otool"
  _fc4_facts="$(NM="$_fc4_cl/bin/llvm-nm" LIPO="$_fc4_cl/bin/llvm-lipo" OTOOL="$_fc4/bin/otool" AR="$_fc4_cl/bin/llvm-ar" STRINGS="$_fc4_cl/bin/llvm-strings" sh "$AF" "$_fc4/dist" 1.0.0-mavericks.1 "$_fc4" 2>/dev/null)" \
    && { rm -rf "$_fc4"; echo "FAIL: a fat binary whose reader fails must abort, not vanish from the stream; got: $_fc4_facts"; exit 1; }
  printf '%s\n' "$_fc4_facts" | grep -q '^abort cannot read a Mach-O' \
    || { rm -rf "$_fc4"; echo "FAIL: expected an 'abort cannot read a Mach-O' record for a failing reader; got: $_fc4_facts"; exit 1; }
  printf '%s\n' "$_fc4_facts" | grep -qx 'end-of-facts' \
    && { rm -rf "$_fc4"; echo "FAIL: an aborted stream must not also carry end-of-facts"; exit 1; }
done
printf 'artifact-conformance: checked fat-binary reader-failure controls\n'
rm -rf "$_fc4"

# spec: scripts/artifact-facts.sh "macho_facts" -- a file named *.tgz that is not actually a
#       tarball must abort extraction, not be silently skipped as though it carried no Mach-O.
_fc2="$(mktemp -d "${TMPDIR:-/tmp}/af-failclosed-b.XXXXXX")"
mkdir -p "$_fc2/dist"
printf 'not a tarball\n' > "$_fc2/dist/fake.tgz"
_fc2_facts="$(sh "$AF" "$_fc2/dist" 1.0.0-mavericks.1 "$_fc2" 2>/dev/null)" \
  && { rm -rf "$_fc2"; echo "FAIL: a .tgz that is not really a tarball must abort, not succeed; got: $_fc2_facts"; exit 1; }
printf '%s\n' "$_fc2_facts" | grep -q '^abort cannot extract' \
  || { rm -rf "$_fc2"; echo "FAIL: expected an 'abort cannot extract' record; got: $_fc2_facts"; exit 1; }
printf '%s\n' "$_fc2_facts" | grep -qx 'end-of-facts' \
  && { rm -rf "$_fc2"; echo "FAIL: an aborted stream must not also carry end-of-facts; got: $_fc2_facts"; exit 1; }
printf '%s\n' "$_fc2_facts" | sh "$S" >/dev/null 2>&1 \
  && { rm -rf "$_fc2"; echo "FAIL: piping an aborted stream to the checker must not exit 0"; exit 1; }
rm -rf "$_fc2"

# spec: scripts/artifact-facts.sh "macho_facts" -- a genuine Mach-O file this process cannot even
#       open (mode 000) must abort too, via the [ -r ] guard checked before reading the magic.
#       Skipped as root, which can read anything regardless of mode, so the fixture would prove
#       nothing there. Git's archive writer records mode000 from readable source objects on both BSD and GNU hosts.
if [ "$(id -u)" = 0 ]; then
  echo "artifact-conformance: running as root -- skipping the mode-000 fail-closed fixture (root can read anything)"
else
  _fc3="$(mktemp -d "${TMPDIR:-/tmp}/af-failclosed-c.XXXXXX")"
  mkdir -p "$_fc3/src" "$_fc3/dist"
  printf 'int mode_fixture(void){return 99;}\n' > "$_fc3/m.c"
  # spec: scripts/artifact-facts.sh -- Git writes unreadable archived modes without requiring an unreadable source; verify the extracted permission control before probing the producer.
  _fc3_cl="$(sh "$here/../scripts/fetch_clang22.sh" "$here/../components/clang22")" || { rm -rf "$_fc3";exit 1; }
  "$_fc3_cl/bin/clang" --no-default-config -target x86_64-apple-macos10.9 -c "$_fc3/m.c" -o "$_fc3/src/noperm" || { rm -rf "$_fc3";exit 1; }
  mkdir "$_fc3/readable-dist"
  (cd "$_fc3/src" && tar -czf "$_fc3/readable-dist/readable.tar.gz" noperm) || exit 1
  _fc3_positive="$(NM="$_fc3_cl/bin/llvm-nm" LIPO="$_fc3_cl/bin/llvm-lipo" OTOOL="$_fc3_cl/bin/llvm-otool" AR="$_fc3_cl/bin/llvm-ar" STRINGS="$_fc3_cl/bin/llvm-strings" sh "$AF" "$_fc3/readable-dist" 1.0.0-mavericks.1 "$_fc3")" || { rm -rf "$_fc3";echo 'FAIL: readable mode control did not contain a measurable valid Mach-O';exit 1; }
  printf '%s\n' "$_fc3_positive" | awk '$1=="macho" && $2=="readable.tar.gz" {n++} END{exit n!=1}' || { rm -rf "$_fc3";echo 'FAIL: readable mode control omitted native observation';exit 1; }
  git -C "$_fc3/src" init -q
  git -C "$_fc3/src" add noperm
  git -C "$_fc3/src" -c core.hooksPath=/dev/null -c commit.gpgsign=false -c user.name=Fixture -c user.email=fixture@example.invalid commit -qm fixture
  git -C "$_fc3/src" -c tar.umask=0777 archive --format=tar HEAD noperm > "$_fc3/mode000.tar"
  gzip -c < "$_fc3/mode000.tar" > "$_fc3/dist/noperm.tar.gz"
  mkdir "$_fc3/permission-control"
  tar -xzf "$_fc3/dist/noperm.tar.gz" -C "$_fc3/permission-control" || { rm -rf "$_fc3";exit 1; }
  if [ -r "$_fc3/permission-control/noperm" ];then rm -rf "$_fc3";echo 'FAIL: mode000 archive did not restore unreadability';exit 1;fi
  _fc3_facts="$(NM="$_fc3_cl/bin/llvm-nm" LIPO="$_fc3_cl/bin/llvm-lipo" OTOOL="$_fc3_cl/bin/llvm-otool" AR="$_fc3_cl/bin/llvm-ar" STRINGS="$_fc3_cl/bin/llvm-strings" sh "$AF" "$_fc3/dist" 1.0.0-mavericks.1 "$_fc3" 2>/dev/null)" \
    && { rm -rf "$_fc3"; echo "FAIL: a tarball holding an unreadable (mode 000) Mach-O-magic file must abort, not succeed; got: $_fc3_facts"; exit 1; }
  printf '%s\n' "$_fc3_facts" | grep -q '^abort ' \
    || { rm -rf "$_fc3"; echo "FAIL: expected an abort record; got: $_fc3_facts"; exit 1; }
  printf '%s\n' "$_fc3_facts" | grep -qx 'end-of-facts' \
    && { rm -rf "$_fc3"; echo "FAIL: an aborted stream must not also carry end-of-facts; got: $_fc3_facts"; exit 1; }
  printf '%s\n' "$_fc3_facts" | sh "$S" >/dev/null 2>&1 \
    && { rm -rf "$_fc3"; echo "FAIL: piping an aborted stream to the checker must not exit 0"; exit 1; }
  printf 'artifact-conformance: checked mode-000 unreadability control\n'
  rm -rf "$_fc3"
fi


# spec: scripts/check-artifact-conformance.sh -- a self-upstream product tags vX.Y.Z, so its
#       enclosure URL carries the v while the version does not; that is the same release.
ok "enclosure-url: a v-prefixed release tag is this release" 'expected 0.5.5
pkg p.pkg 0.5.5 10.9.5 dev.mavergreen.x
deviation scheme self-upstream, versioned vX.Y.Z
appcast appcast.xml 0.5.5 p.pkg 10 10.9.5
asset p.pkg 10
enclosure-url appcast.xml https://github.com/Mavergreen/magic-trackpad2/releases/download/v0.5.5/p.pkg'

no "enclosure-url: another release is still caught, v or no v" "enclosure-url" 'expected 0.5.5
pkg p.pkg 0.5.5 10.9.5 dev.mavergreen.x
deviation scheme self-upstream, versioned vX.Y.Z
appcast appcast.xml 0.5.5 p.pkg 10 10.9.5
asset p.pkg 10
enclosure-url appcast.xml https://github.com/Mavergreen/magic-trackpad2/releases/download/v0.5.4/p.pkg'

# spec: claude-plugins/mavergreen/skills/mavergreen-conventions/SKILL.md "Install layout and
#       identity" -- what a pkg installs carries the family's identity and lands where the family puts
#       things, unless a deviation scoped to that identifier or path says why not.
REL='expected 1.0.0-mavericks.1
pkg p.pkg 1.0.0-mavericks.1 10.9.5 dev.mavergreen.x
asset p.pkg 10'

LAYOUT='component p.pkg dev.mavergreen.base
component p.pkg dev.mavergreen.x
manifest p.pkg x dev.mavergreen.x x
registered x dev.mavergreen.x x
asset x-1.0.0-mavericks.1-macos-x86_64.tar.gz 10
standalone x-1.0.0-mavericks.1-macos-x86_64.tar.gz ok
derived x dev.mavergreen.x.updater dev.mavergreen.x-updatecheck Library/Application%20Support/Mavergreen/x-updater.app https://github.com/Mavergreen/x/releases/latest/download/x.xml
installs p.pkg usr/local/mavergreen/.base/1.0.9/mavergreen
installs p.pkg usr/local/mavergreen/x/mavergreen.plist'

alone() {  # facts must fail, and every failure reported must be check $2's -- no other check trips
  _err="$(printf '%s\nend-of-facts\n' "$3" | sh "$S" 2>&1 >/dev/null)" && { echo "FAIL $1: expected failure"; exit 1; }
  printf '%s\n' "$_err" | grep -v "^conformance: $2: " | grep -q . \
    && { echo "FAIL $1: only the $2 check should fail here, got: $_err"; exit 1; }
  return 0
}

ok "identity: family bundle, job and paths pass" "$REL
$LAYOUT
manifest-outside p.pkg Applications/Mavericks%20X.app
manifest-outside p.pkg Library/Application%20Support/Mavergreen/XUpdater.app
manifest-outside p.pkg Library/LaunchAgents/dev.mavergreen.x-updatecheck.plist
manifest-outside p.pkg Library/LaunchDaemons/dev.mavergreen.xd.plist
installs p.pkg usr/local/mavergreen/x/bin/x
installs p.pkg Applications/Mavericks%20X.app/Contents/MacOS/X
installs p.pkg Library/Application%20Support/Mavergreen/XUpdater.app/Contents/Info.plist
installs p.pkg Library/LaunchAgents/dev.mavergreen.x-updatecheck.plist
installs p.pkg Library/LaunchDaemons/dev.mavergreen.xd.plist
bundle p.pkg Library/Application%20Support/Mavergreen/XUpdater.app dev.mavergreen.XUpdater
launchd p.pkg Library/LaunchAgents/dev.mavergreen.x-updatecheck.plist dev.mavergreen.x-updatecheck"

no "install-path: loose files in /usr/local are no longer the family's" "install-path" "$REL
$LAYOUT
installs p.pkg usr/local/bin/x"

no "install-path: another product's tree is not this pkg's" "install-path" "$REL
$LAYOUT
installs p.pkg usr/local/mavergreen/y/bin/y"

no "install-path: .base is only for a pkg that carries the base component" "install-path" 'expected 1.0.0-mavericks.1
pkg p.pkg 1.0.0-mavericks.1 10.9.5 dev.mavergreen.x
component p.pkg dev.mavergreen.x
manifest p.pkg x dev.mavergreen.x x
registered x dev.mavergreen.x
installs p.pkg usr/local/mavergreen/x/mavergreen.plist
installs p.pkg usr/local/mavergreen/.base/1.0.9/mavergreen'

no "manifest: a pkg that installs a product must carry its manifest" "manifest" "$REL
component p.pkg dev.mavergreen.base
component p.pkg dev.mavergreen.x
installs p.pkg usr/local/mavergreen/x/bin/x"

no "manifest: the product must be registered to this identifier" "registered" "$REL
component p.pkg dev.mavergreen.base
component p.pkg dev.mavergreen.x
manifest p.pkg x dev.mavergreen.x x
registered x none
installs p.pkg usr/local/mavergreen/x/mavergreen.plist"

no "manifest: the manifest's product must match the tree it sits in" "manifest" "$REL
component p.pkg dev.mavergreen.base
component p.pkg dev.mavergreen.x
manifest p.pkg y dev.mavergreen.x x
registered y dev.mavergreen.x
installs p.pkg usr/local/mavergreen/x/mavergreen.plist"

no "manifest: something installed outside the tree must be listed in outside" "outside" "$REL
component p.pkg dev.mavergreen.base
component p.pkg dev.mavergreen.x
manifest p.pkg x dev.mavergreen.x x
registered x dev.mavergreen.x
installs p.pkg usr/local/mavergreen/x/mavergreen.plist
installs p.pkg Applications/X.app/Contents/MacOS/X"

no "manifest: an outside entry must name something the pkg installs" "outside" "$REL
component p.pkg dev.mavergreen.base
component p.pkg dev.mavergreen.x
manifest p.pkg x dev.mavergreen.x x
registered x dev.mavergreen.x
manifest-outside p.pkg Applications/Gone.app
installs p.pkg usr/local/mavergreen/x/mavergreen.plist"

no "manifest: a whole unlisted directory is reported capped, not once per file" "5 more files outside its tree" "$REL
$LAYOUT
$(awk 'BEGIN { for (i = 0; i < 25; i++) print "installs p.pkg usr/local/bin/f" i }')"

alone "manifest: an outside directory that is not a bundle covers nothing beneath it -- uninstall refuses to remove it" "manifest" "$REL
$LAYOUT
manifest-outside p.pkg Applications
installs p.pkg Applications/Stray.app/Contents/MacOS/Stray"

alone "manifest: a launchd directory listed as outside covers none of its jobs" "manifest" "$REL
$LAYOUT
manifest-outside p.pkg Library/LaunchDaemons
installs p.pkg Library/LaunchDaemons/dev.mavergreen.xd.plist"

alone "manifest: a plain support directory listed as outside covers none of its files" "manifest" "$REL
$LAYOUT
manifest-outside p.pkg Library/Application%20Support/Mavergreen/x
installs p.pkg Library/Application%20Support/Mavergreen/x/data"

for _bad in /Applications/X.app 'Applications/../X.app' 'Applications/./X.app' usr/local/mavergreen/x/bin/x usr/local/mavergreen ''; do
  _facts="$REL
$LAYOUT
manifest-outside p.pkg Applications/X.app
manifest-outside p.pkg $_bad
installs p.pkg Applications/X.app/Contents/MacOS/X"
  no "manifest: outside entry '$_bad' has a shape the helper refuses to uninstall" "shape the helper refuses" "$_facts"
  alone "manifest: outside entry '$_bad' has a shape the helper refuses to uninstall" "manifest" "$_facts"
done

ok "manifest: a bundle entry covers the files beneath it, and a file entry covers itself" "$REL
$LAYOUT
manifest-outside p.pkg Applications/X.app
manifest-outside p.pkg Library/LaunchDaemons/dev.mavergreen.xd.plist
installs p.pkg Applications/X.app/Contents/MacOS/X
installs p.pkg Applications/X.app/Contents/Info.plist
installs p.pkg Library/LaunchDaemons/dev.mavergreen.xd.plist"

ok "manifest: a .jdk bundle entry covers the Info.plist and Home link beneath it" "$REL
$LAYOUT
deviation install-path:Library/Java/JavaVirtualMachines/* 10.9's java_home looks only here
manifest-outside p.pkg Library/Java/JavaVirtualMachines/x.jdk
installs p.pkg Library/Java/JavaVirtualMachines/x.jdk/Contents/Info.plist
installs p.pkg Library/Java/JavaVirtualMachines/x.jdk/Contents/Home"

no "base: a product archive must carry dev.mavergreen.base first" "base" "$REL
component p.pkg dev.mavergreen.x
component p.pkg dev.mavergreen.base
manifest p.pkg x dev.mavergreen.x x
registered x dev.mavergreen.x
installs p.pkg usr/local/mavergreen/x/mavergreen.plist"

no "base: a bare component pkg cannot carry the helper, so it cannot install a product" "base" 'expected 1.0.0-mavericks.1
pkg p.pkg 1.0.0-mavericks.1 none dev.mavergreen.x
appcast appcast.xml 1.0.0-mavericks.1 p.pkg 10 11.0
asset p.pkg 10
asset appcast.xml 10
component p.pkg dev.mavergreen.x
manifest p.pkg x dev.mavergreen.x x
registered x dev.mavergreen.x
installs p.pkg usr/local/mavergreen/x/mavergreen.plist'

no "identity: a bundle outside the family" "bundle-id" "$REL
$LAYOUT
bundle p.pkg Applications/X.app com.example.x"
alone "identity: a bundle outside the family" "bundle-id" "$REL
$LAYOUT
bundle p.pkg Applications/X.app com.example.x"

ok "identity: a bundle deviation scoped to its identifier excuses it" "$REL
$LAYOUT
deviation bundle-id:com.example.* upstream's own kext, loaded by upstream's identifier
bundle p.pkg Applications/X.app com.example.x"

alone "identity: a bundle deviation for a DIFFERENT identifier excuses nothing" "bundle-id" "$REL
$LAYOUT
deviation bundle-id:org.other.* some other bundle
bundle p.pkg Applications/X.app com.example.x"

alone "identity: a launchd job outside the family" "launchd-label" "$REL
$LAYOUT
launchd p.pkg Library/LaunchDaemons/com.example.xd.plist com.example.xd"

no "identity: a launchd plist not named for its Label" "named <Label>.plist" "$REL
$LAYOUT
launchd p.pkg Library/LaunchDaemons/dev.mavergreen.a.plist dev.mavergreen.b"
alone "identity: a launchd plist not named for its Label" "launchd-label" "$REL
$LAYOUT
launchd p.pkg Library/LaunchDaemons/dev.mavergreen.a.plist dev.mavergreen.b"

alone "install-path: another vendor's shared dir is outside the family" "install-path" "$REL
$LAYOUT
manifest-outside p.pkg Library/Application%20Support/SomeoneElse/XUpdater.app
installs p.pkg Library/Application%20Support/SomeoneElse/XUpdater.app/Contents/Info.plist"

alone "install-path: a launchd plist with a foreign name is outside the family" "install-path" "$REL
$LAYOUT
manifest-outside p.pkg Library/LaunchDaemons/com.example.xd.plist
installs p.pkg Library/LaunchDaemons/com.example.xd.plist"

alone "install-path: an arbitrary system location" "install-path" "$REL
$LAYOUT
manifest-outside p.pkg Library/Extensions/X.kext
installs p.pkg Library/Extensions/X.kext/Contents/Info.plist"

ok "install-path: a deviation scoped to the path excuses it, and the glob spans spaces" "$REL
$LAYOUT
deviation install-path:Library/Extensions/* 10.9 loads kexts only from here
deviation install-path:Library/Some*Place/* where upstream expects it
manifest-outside p.pkg Library/Extensions/X.kext
manifest-outside p.pkg Library/Some%20Place/y
installs p.pkg Library/Extensions/X.kext/Contents/Info.plist
installs p.pkg Library/Some%20Place/y"

no "install-path: a path deviation excuses only the paths it names" "Library/PreferencePanes" "$REL
$LAYOUT
deviation install-path:Library/Extensions/* 10.9 loads kexts only from here
manifest-outside p.pkg Library/Extensions/X.kext
manifest-outside p.pkg Library/PreferencePanes/X.prefPane
installs p.pkg Library/Extensions/X.kext/Contents/Info.plist
installs p.pkg Library/PreferencePanes/X.prefPane/Contents/Info.plist"
alone "install-path: a path deviation excuses only the paths it names" "install-path" "$REL
$LAYOUT
deviation install-path:Library/Extensions/* 10.9 loads kexts only from here
manifest-outside p.pkg Library/Extensions/X.kext
manifest-outside p.pkg Library/PreferencePanes/X.prefPane
installs p.pkg Library/Extensions/X.kext/Contents/Info.plist
installs p.pkg Library/PreferencePanes/X.prefPane/Contents/Info.plist"

alone "install-path: a path deviation with no reason excuses nothing" "install-path" "$REL
$LAYOUT
deviation install-path
manifest-outside p.pkg Library/Extensions/X.kext
installs p.pkg Library/Extensions/X.kext/Contents/Info.plist"

ok "manifest: a scoped, reasoned deviation excuses a pkg with no manifest, like any other check" "$REL
deviation manifest:p.pkg upstream's own pkg, mirrored unmodified
deviation install-path:usr/local/upstream/* upstream's own layout
installs p.pkg usr/local/upstream/bin/u"

ok "manifest: a generated entry need not be in the payload" "$REL
$LAYOUT
manifest-generated p.pkg Applications/Linux%20X.app"

alone "manifest: an absolute generated entry fails manifest" "manifest" "$REL
$LAYOUT
manifest-generated p.pkg /Applications/X.app"

alone "manifest: a generated entry under usr/local/mavergreen fails manifest" "manifest" "$REL
$LAYOUT
manifest-generated p.pkg usr/local/mavergreen/y/bin/y"

alone "manifest: a generated entry ending in / fails manifest" "manifest" "$REL
$LAYOUT
manifest-generated p.pkg Applications/X.app/"

alone "manifest: a generated entry with an empty segment fails manifest" "manifest" "$REL
$LAYOUT
manifest-generated p.pkg Applications//X.app"

# spec: scripts/check-artifact-conformance.sh -- a requires-on-host entry names x86_64 or arm64 and a registered product, never the manifest's own.
ok "requires-on-host: a registered product on x86_64" "$GOOD
manifest-requires-on-host x.pkg x86_64 swift-runtime swift"
ok "requires-on-host: a registered product on arm64, with a floor" "$GOOD
manifest-requires-on-host x.pkg arm64 swift-runtime>=5 swift"
no "requires-on-host: the installed version floor must be orderable" "not an orderable version" "$GOOD
manifest-requires-on-host x.pkg x86_64 swift-runtime>=future swift"
no "requires-on-host: an empty installed version floor has no meaning" "not an orderable version" "$GOOD
manifest-requires-on-host x.pkg x86_64 swift-runtime>= swift"
no "requires-on-host: an arch that is neither" "requires-on-host: x.pkg requires swift-runtime on ppc, which is not x86_64 or arm64" "$GOOD
manifest-requires-on-host x.pkg ppc swift-runtime swift"
no "requires-on-host: a product the registry lacks" "requires-on-host: x.pkg requires nosuch on x86_64, which is not in shipyard's scripts/product-names" "$GOOD
manifest-requires-on-host x.pkg x86_64 nosuch none"
no "requires-on-host: the manifest's own product" "requires-on-host: x.pkg requires x on x86_64, which is its own product" "$GOOD
manifest x.pkg x dev.mavergreen.x x
manifest-requires-on-host x.pkg x86_64 x x"
ok "requires-on-host: a deviation excuses it" "$GOOD
deviation requires-on-host:x.pkg upstream's own pkg names it
manifest-requires-on-host x.pkg x86_64 nosuch none"

# spec: scripts/check-artifact-conformance.sh -- a product with fat host executables under bin/ or libexec/ declares slim-host.
no "slim-host: fat host executables and no slim-host" "slim-host: x.pkg has fat host executables under bin/ or libexec/ but declares no --slim-host; declare the paths that hold its host programs and the libraries they load" "$GOOD
manifest-fat-host x.pkg yes"
ok "slim-host: fat host executables with slim-host" "$GOOD
manifest-fat-host x.pkg yes
manifest-slim-host x.pkg bin/*"
no "slim-host: malformed declaration cannot cover a fat host binary" "invalid slim-host glob" "$GOOD
manifest-fat-host x.pkg yes
manifest-slim-host x.pkg bin/**"
ok "slim-host: no fat host executables needs no slim-host" "$GOOD
manifest-fat-host x.pkg no"
no "slim-host: another pkg's slim-host does not count" "slim-host: x.pkg has fat host" "$GOOD
manifest-fat-host x.pkg yes
manifest-slim-host y.pkg bin/*"
ok "slim-host: a deviation excuses it" "$GOOD
deviation slim-host:x.pkg its host and target files share every path
manifest-fat-host x.pkg yes"

alone "manifest: an outside entry ending in / fails manifest" "manifest" "$REL
$LAYOUT
manifest-outside p.pkg Applications/X.app/"

alone "manifest: an outside entry with an empty segment fails manifest" "manifest" "$REL
$LAYOUT
manifest-outside p.pkg Applications//X.app"

# spec: scripts/product-name.sh -- an updater's identity and feed are the registry's, carried by the
#       derived record, and a line is its version and its repo.
UPD="$LAYOUT
manifest-line p.pkg none
manifest-outside p.pkg Library/Application%20Support/Mavergreen/x-updater.app
manifest-outside p.pkg Library/LaunchAgents/dev.mavergreen.x-updatecheck.plist
installs p.pkg Library/Application%20Support/Mavergreen/x-updater.app/Contents/Info.plist
installs p.pkg Library/LaunchAgents/dev.mavergreen.x-updatecheck.plist
bundle p.pkg Library/Application%20Support/Mavergreen/x-updater.app dev.mavergreen.x.updater
sparkle p.pkg Library/Application%20Support/Mavergreen/x-updater.app https://github.com/Mavergreen/x/releases/latest/download/x.xml
launchd p.pkg Library/LaunchAgents/dev.mavergreen.x-updatecheck.plist dev.mavergreen.x-updatecheck
manifest-appcast p.pkg https://github.com/Mavergreen/x/releases/latest/download/x.xml"
FEED='asset x.xml 700
appcast x.xml 1.0.0-mavericks.1 p.pkg 10 10.9.5'

ok "updater: the registry's bundle id, app, label and feed pass" "$REL
$FEED
$UPD"
alone "feed: every updater the dist installs has its <short>.xml in the dist" "feed" "$REL
$UPD"
alone "feed: a manifest whose pkg ships an updater names the registry's feed" "feed" "$REL
$FEED
$(printf '%s\n' "$UPD" | sed 's|^manifest-appcast p.pkg .*|manifest-appcast p.pkg none|')"
ok "feed: a product with no updater has an empty appcast and needs no feed" "$REL
$LAYOUT
manifest-appcast p.pkg none"
alone "feed: a product with no updater names no feed -- it would 404" "feed" "$REL
$LAYOUT
manifest-appcast p.pkg https://github.com/Mavergreen/x/releases/latest/download/x.xml"
alone "updater: a bundle id the registry did not derive" "updater" "$REL
$FEED
$(printf '%s\n' "$UPD" | sed 's/ dev\.mavergreen\.x\.updater$/ dev.mavergreen.XUpdater/')"
alone "updater: an app the registry did not name" "updater" "$REL
$FEED
$(printf '%s\n' "$UPD" | sed '/^derived /!s|Mavergreen/x-updater\.app|Mavergreen/XUpdater.app|')"
alone "updater: an update-check label the registry did not derive" "updater" "$REL
$FEED
$(printf '%s\n' "$UPD" | sed '/^derived /!s/dev\.mavergreen\.x-updatecheck/dev.mavergreen.x.updatecheck/g')"
alone "feed: an updater polling a feed the registry did not derive" "feed" "$REL
$FEED
$(printf '%s\n' "$UPD" | sed '/^sparkle /s|download/x\.xml$|download/appcast.xml|')"
alone "feed: a release with feeds but not this updater's" "feed" "$REL
asset y.xml 700
appcast y.xml 1.0.0-mavericks.1 p.pkg 10 10.9.5
$UPD"
no "feed: appcast.xml is not a feed any updater polls" "x.xml" "$REL
asset appcast.xml 700
appcast appcast.xml 1.0.0-mavericks.1 p.pkg 10 10.9.5
$UPD"
ok "feed: a declared feed deviation excuses the URL and the name" "$REL
deviation feed porthole's releases were also consumed as an ingredient under a moving @vMAJOR tag, so /latest/ could name a release that is not the newest product release
asset appcast.xml 700
appcast appcast.xml 1.0.0-mavericks.1 p.pkg 10 10.9.5
$(printf '%s\n' "$UPD" | sed '/^sparkle /s|/releases/latest/download/x\.xml$|/releases/download/feed-x/appcast.xml|')"

# spec: scripts/check-artifact-conformance.sh -- a feed's enclosure names the pkg it describes;
#       two products' feeds naming EACH OTHER's pkg must fail through the enclosure-name check
#       alone: neither product carries a derived fact, so the per-updater checks never run.
SWAP='expected 1.26.8-mavericks.7
pkg go126.pkg 1.26.8-mavericks.7 10.9.5 dev.mavergreen.golang.go126
asset go126.pkg 10
component go126.pkg dev.mavergreen.base
component go126.pkg dev.mavergreen.golang.go126
manifest go126.pkg go126 dev.mavergreen.golang.go126 go126
registered go126 dev.mavergreen.golang.go126 golang-126
manifest-line go126.pkg 126
installs go126.pkg usr/local/mavergreen/go126/mavergreen.plist
pkg go126-cross.pkg 1.26.8-mavericks.7 10.9.5 dev.mavergreen.golang.go126-cross
asset go126-cross.pkg 10
component go126-cross.pkg dev.mavergreen.base
component go126-cross.pkg dev.mavergreen.golang.go126-cross
manifest go126-cross.pkg go126-cross dev.mavergreen.golang.go126-cross go126-cross
registered go126-cross dev.mavergreen.golang.go126-cross golang-126
manifest-line go126-cross.pkg 126-cross
installs go126-cross.pkg usr/local/mavergreen/go126-cross/mavergreen.plist
asset go126.xml 700
appcast go126.xml 1.26.8-mavericks.7 go126-cross.pkg 10 10.9.5
asset go126-cross.xml 700
appcast go126-cross.xml 1.26.8-mavericks.7 go126.pkg 10 10.9.5
asset go126-1.26.8-mavericks.7-macos-x86_64.tar.gz 10
standalone go126-1.26.8-mavericks.7-macos-x86_64.tar.gz ok
asset go126-cross-1.26.8-mavericks.7-macos-x86_64.tar.gz 10
standalone go126-cross-1.26.8-mavericks.7-macos-x86_64.tar.gz ok'
alone "feed: two updaters' feeds swap enclosures -- each is named for the pkg it actually describes" "feed" "$SWAP"

GO='expected 1.26.8-mavericks.7
pkg go.pkg 1.26.8-mavericks.7 10.9.5 dev.mavergreen.golang.go126
asset go.pkg 10
component go.pkg dev.mavergreen.base
component go.pkg dev.mavergreen.golang.go126
manifest go.pkg go126 dev.mavergreen.golang.go126 go126
registered go126 dev.mavergreen.golang.go126 golang-126
asset go126-1.26.8-mavericks.7-macos-x86_64.tar.gz 10
standalone go126-1.26.8-mavericks.7-macos-x86_64.tar.gz ok
installs go.pkg usr/local/mavergreen/go126/mavergreen.plist'
ok "line: go126 is Go 1.26, built in golang-126" "$GO
manifest-line go.pkg 126"
ok "line: the registered cross variant's line is the version plus -cross" "$(printf '%s\n' "$GO" | sed 's/go126/go126-cross/g')
manifest-line go.pkg 126-cross"
alone "line: the native product must not keep the transitional suffix" "line" "$GO
manifest-line go.pkg 126-cross"
alone "line: a line the version does not carry" "line" "$GO
manifest-line go.pkg 127"
alone "line: a product of a line repo whose manifest declares no line" "line" "$GO
manifest-line go.pkg none"
alone "line: a product of a line repo with no manifest-line fact at all" "line" "$GO"
alone "line: a line repo's product whose only line is a variant" "line" "$GO
manifest-line go.pkg cross"
alone "line: a lined product in a repo not named for its line" "line" "$(printf '%s\n' "$GO" | sed 's/ golang-126$/ golang/')
manifest-line go.pkg 126"
ok "line: one component can be the line (22.1.1 is clang 22)" 'expected 22.1.1-mavericks.5
pkg c.pkg 22.1.1-mavericks.5 10.9.5 dev.mavergreen.clang.clang22
asset c.pkg 10
asset clang22-22.1.1-mavericks.5-macos-x86_64.tar.gz 10
standalone clang22-22.1.1-mavericks.5-macos-x86_64.tar.gz ok
component c.pkg dev.mavergreen.base
component c.pkg dev.mavergreen.clang.clang22
manifest c.pkg clang22 dev.mavergreen.clang.clang22 clang22
registered clang22 dev.mavergreen.clang.clang22 clang-22
installs c.pkg usr/local/mavergreen/clang22/mavergreen.plist
manifest-line c.pkg 22'
ok "line: a variant-only line carries no version, so the product is not lined" "$REL
$LAYOUT
manifest-line p.pkg cross"
ok "repository: built in the repo the registry names" "$GO
manifest-line go.pkg 126
repository Mavergreen/golang-126"
alone "repository: built in any other repo" "repository" "$GO
manifest-line go.pkg 126
repository Mavergreen/golang"
ok "repository: the owner is not compared -- a fork runs the same check" "$GO
manifest-line go.pkg 126
repository someone/golang-126"

# spec: scripts/artifact-facts.sh "payload_facts" -- read from a REAL pkg, because the facts above
#       are only as good as the extraction: install-location, a nested framework that is not a
#       top-level bundle, a symlink, and a path with a space are each a way to report the wrong thing.
SD="$(sh "$here/../scripts/fetch_stevedore.sh")" || { echo "FAIL: fetch_stevedore.sh failed -- the real-pkg block is the only gate for artifact-facts reading a pkg, so it cannot be skipped"; exit 1; }
export STEVEDORE="$SD"
{
  _package_fixture_umask=$(umask)
  umask 022
  _pk="$(mktemp -d "${TMPDIR:-/tmp}/conformance-pkg.XXXXXX")"   # template: 10.9 BSD mktemp requires one
  _st="$_pk/stage"; _ap="$_st/Library/Application Support/Mavergreen/x-updater.app/Contents"
  mkdir -p "$_ap/MacOS" "$_ap/Frameworks/Sparkle.framework/Resources" "$_st/Library/LaunchAgents" "$_st/usr/local/mavergreen/x/bin" "$_pk/dist" "$_pk/comp" "$_pk/archive"
  _plist() { printf '<?xml version="1.0" encoding="UTF-8"?>\n<plist version="1.0"><dict><key>%s</key><string>%s</string></dict></plist>\n' "$1" "$2" > "$3"; }
  printf '<?xml version="1.0" encoding="UTF-8"?>\n<plist version="1.0"><dict><key>CFBundleIdentifier</key><string>dev.mavergreen.x.updater</string><key>CFBundleExecutable</key><string>x-updater</string><key>SUFeedURL</key><string>https://github.com/Mavergreen/x/releases/latest/download/x.xml</string></dict></plist>\n' > "$_ap/Info.plist"
  _plist CFBundleIdentifier org.sparkle-project.Sparkle "$_ap/Frameworks/Sparkle.framework/Resources/Info.plist"
  # spec: tests/policy-artifact-updater-agent-test.sh -- the archive contains the executable and arguments declared by its scheduled updater.
  printf '#!/bin/sh\nexit 99\n' > "$_ap/MacOS/x-updater"
  chmod 755 "$_ap/MacOS/x-updater"
  cat > "$_st/Library/LaunchAgents/dev.mavergreen.x-updatecheck.plist" <<'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<plist version="1.0"><dict>
<key>Label</key><string>dev.mavergreen.x-updatecheck</string>
<key>ProgramArguments</key><array>
<string>/Library/Application Support/Mavergreen/x-updater.app/Contents/MacOS/x-updater</string>
<string>--background</string>
</array>
</dict></plist>
PLIST
  echo x > "$_st/usr/local/mavergreen/x/bin/x"; ln -s bin/x "$_st/usr/local/mavergreen/x/link"
  _macho=""
  if [ "$(uname -s)" = Darwin ] && command -v cc >/dev/null 2>&1 && command -v lipo >/dev/null 2>&1; then
    _macho=1
    printf 'int main(void){return 0;}\n' > "$_pk/h.c"
    # platform: the runner's SDK would make this fixture fail the sdk-pin rule the archive assertion below now enforces; clang honours SDKROOT
    SDKROOT="$(sh "$here/../scripts/fetch_sdk.sh")" cc -arch x86_64 -mmacosx-version-min=10.9 "$_pk/h.c" -o "$_st/usr/local/mavergreen/x/bin/hello"
    ( cd "$_st/usr/local/mavergreen/x" && tar -czf "$_pk/dist/x-tools.tar.gz" bin/hello ) || exit 1
  fi
  cat > "$_st/usr/local/mavergreen/x/mavergreen.plist" <<'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<plist version="1.0"><dict>
<key>product</key><string>x</string>
<key>identifier</key><string>dev.mavergreen.x</string>
<key>version</key><string>1.0.0-mavericks.1</string>
<key>outside</key><array>
<string>Library/Application Support/Mavergreen/x-updater.app</string>
<string>Library/LaunchAgents/dev.mavergreen.x-updatecheck.plist</string>
</array>
<key>generated</key><array><string>Applications/Linux X.app</string></array>
<key>requires-on-host</key><array><string>x86_64:w&gt;=1</string><string>arm64:w</string></array>
<key>appcast</key><string>https://github.com/Mavergreen/x/releases/latest/download/x.xml</string>
</dict></plist>
PLIST
  printf 'x dev.mavergreen.x x\nw dev.mavergreen.w wrepo\n' > "$_pk/product-names"
  "$SD" component --root "$_st" --identifier dev.mavergreen.x --version 1.0.0-mavericks.1 --install-location / \
    --mtime 1700000000 --out "$_pk/dist/x-1.0.0-mavericks.1.pkg"
  "$SD" component --root "$_st/usr/local/mavergreen/x" --identifier dev.mavergreen.y --version 1.0.0-mavericks.1 \
    --install-location /usr/local/y --mtime 1700000000 --out "$_pk/dist/y-1.0.0-mavericks.1.pkg"
  "$SD" component --root "$_st" --identifier dev.mavergreen.z --version 1.0.0-mavericks.1 --install-location /opt/z \
    --mtime 1700000000 --out "$_pk/dist/z-1.0.0-mavericks.1.pkg"
  cp "$_pk/dist/x-1.0.0-mavericks.1.pkg" "$_pk/comp/x-component.pkg"
  sh "$here/../scripts/set_install_floor.sh" --identifier dev.mavergreen.x --title X --base-version 1.0.9 \
    --component "$_pk/comp/x-component.pkg" --out "$_pk/archive/x-1.0.0-mavericks.1.pkg" >/dev/null 2>&1 \
    || { echo "FAIL: set_install_floor.sh could not build the archive this fixture reads"; exit 1; }
  SOURCE_DATE_EPOCH=1700000000 sh "$here/../scripts/stage_standalone.sh" "$_st" x 1.0.0-mavericks.1 x86_64 "$_pk/archive/x-1.0.0-mavericks.1-macos-x86_64.tar.gz" >/dev/null 2>&1 \
    || { echo "FAIL: stage_standalone.sh could not build the standalone archive this fixture reads"; exit 1; }
  _f="$(MAVERGREEN_PRODUCT_NAMES="$_pk/product-names" sh "$AF" "$_pk/dist" 1.0.0-mavericks.1 "$_pk")"
  {
    printf '## Notes\n\n- x\n\n'
    . "$here/../scripts/lib/standalone-tree.sh"
    shipyard_standalone_notes "$_pk/archive/x-1.0.0-mavericks.1-macos-x86_64.tar.gz" 1.0.0-mavericks.1 x w
  } > "$_pk/archive/RELEASE_NOTES.md"
  _alen="$(wc -c < "$_pk/archive/x-1.0.0-mavericks.1.pkg" | tr -d ' ')"
  sh "$GA" X 1.0.0-mavericks.1 https://github.com/Mavergreen/x/releases/download/1.0.0-mavericks.1/x-1.0.0-mavericks.1.pkg \
    10.9.5 "$_pk/archive/RELEASE_NOTES.md" "sparkle:edSignature=\"x\" length=\"$_alen\"" > "$_pk/archive/x.xml"
  _fa="$(MAVERGREEN_PRODUCT_NAMES="$_pk/product-names" sh "$AF" "$_pk/archive" 1.0.0-mavericks.1 "$_pk")"
  mkdir -p "$_pk/rehearsal"; cp "$_pk/archive/x-1.0.0-mavericks.1.pkg" "$_pk/archive/x-1.0.0-mavericks.1-macos-x86_64.tar.gz" "$_pk/rehearsal/"
  MAVERGREEN_PRODUCT_NAMES="$_pk/product-names" sh "$here/../scripts/stand-in-feeds.sh" "$_pk/rehearsal" 1.0.0-mavericks.1 2>/dev/null \
    || { echo "FAIL: stand-in-feeds.sh must stage a feed for a build that signs nothing"; exit 1; }
  [ -f "$_pk/rehearsal/x.xml" ] && [ -s "$_pk/rehearsal/RELEASE_NOTES.md" ] \
    || { echo "FAIL: stand-in-feeds.sh writes x.xml for x's updater, and stand-in notes for its description"; exit 1; }
  grep -qxF '### Standalone archive' "$_pk/rehearsal/RELEASE_NOTES.md" ||
    { echo "FAIL: stand-in notes include the real standalone archive section"; exit 1; }
  _sum="$(cksum < "$_pk/rehearsal/x.xml")"
  MAVERGREEN_PRODUCT_NAMES="$_pk/product-names" sh "$here/../scripts/stand-in-feeds.sh" "$_pk/rehearsal" 1.0.0-mavericks.1 2>/dev/null
  [ "$(cksum < "$_pk/rehearsal/x.xml")" = "$_sum" ] || { echo "FAIL: stand-in-feeds.sh never overwrites a feed"; exit 1; }
  _fr="$(MAVERGREEN_PRODUCT_NAMES="$_pk/product-names" sh "$AF" "$_pk/rehearsal" 1.0.0-mavericks.1 "$_pk")"
  _nr=0; _fn="$(MAVERGREEN_PRODUCT_NAMES="$_pk/absent-registry" sh "$AF" "$_pk/dist" 1.0.0-mavericks.1 "$_pk" 2>"$_pk/err")" || _nr=$?
  [ "$_nr" -ne 0 ] || { echo "FAIL: artifact-facts must fail when the registry cannot be read, not report the product unregistered"; exit 1; }
  printf '%s\n' "$_fn" | grep -q '^registered x none' \
    && { echo "FAIL: an unreadable registry must not read as 'registered x none'"; exit 1; }
  grep -q "cannot look up x in shipyard's registry" "$_pk/err" && grep -q absent-registry "$_pk/err" \
    || { echo "FAIL: artifact-facts says the registry cannot be read, with product-name.sh's reason: $(cat "$_pk/err")"; exit 1; }
  printf '%s\n' "$_fn" | grep -q "^abort cannot look up x in shipyard's registry" \
    || { echo "FAIL: the fact stream carries why it stopped: $_fn"; exit 1; }
  rm -rf "$_pk"
  for want in \
    'installs x-1.0.0-mavericks.1.pkg Library/Application%20Support/Mavergreen/x-updater.app/Contents/Info.plist' \
    'installs x-1.0.0-mavericks.1.pkg usr/local/mavergreen/x/link' \
    'installs y-1.0.0-mavericks.1.pkg usr/local/y/bin/x' \
    'bundle x-1.0.0-mavericks.1.pkg Library/Application%20Support/Mavergreen/x-updater.app dev.mavergreen.x.updater' \
    'launchd x-1.0.0-mavericks.1.pkg Library/LaunchAgents/dev.mavergreen.x-updatecheck.plist dev.mavergreen.x-updatecheck' \
    'updater-agent-mode x-1.0.0-mavericks.1.pkg Library/LaunchAgents/dev.mavergreen.x-updatecheck.plist pass -' \
    'manifest x-1.0.0-mavericks.1.pkg x dev.mavergreen.x x' \
    'component x-1.0.0-mavericks.1.pkg dev.mavergreen.x' \
    'registered x dev.mavergreen.x x' \
    'manifest-outside x-1.0.0-mavericks.1.pkg Library/Application%20Support/Mavergreen/x-updater.app' \
    'manifest-outside x-1.0.0-mavericks.1.pkg Library/LaunchAgents/dev.mavergreen.x-updatecheck.plist' \
    'manifest-generated x-1.0.0-mavericks.1.pkg Applications/Linux%20X.app' \
    'sparkle x-1.0.0-mavericks.1.pkg Library/Application%20Support/Mavergreen/x-updater.app https://github.com/Mavergreen/x/releases/latest/download/x.xml' \
    'derived x dev.mavergreen.x.updater dev.mavergreen.x-updatecheck Library/Application%20Support/Mavergreen/x-updater.app https://github.com/Mavergreen/x/releases/latest/download/x.xml' \
    'manifest-line x-1.0.0-mavericks.1.pkg none' \
    'manifest-appcast x-1.0.0-mavericks.1.pkg https://github.com/Mavergreen/x/releases/latest/download/x.xml' \
    'manifest-requires-on-host x-1.0.0-mavericks.1.pkg x86_64 w>=1 wrepo' \
    'manifest-requires-on-host x-1.0.0-mavericks.1.pkg arm64 w wrepo' \
    'manifest-fat-host x-1.0.0-mavericks.1.pkg no'
  do
    printf '%s\n' "$_f" | grep -qxF "$want" || { echo "FAIL: payload facts should include: $want -- got: $_f"; exit 1; }
  done
  if [ -n "$_macho" ]; then
  printf '%s\n' "$_f" | grep -qE '^macho x-1\.0\.0-mavericks\.1\.pkg usr/local/mavergreen/x/bin/hello x86_64 EXECUTE 10\.9 10\.9 [0-9a-f]{64}$' \
    || { echo "FAIL: a Mach-O in a pkg payload must yield a macho fact -- got: $_f"; exit 1; }
  printf '%s\n' "$_f" | grep -qE '^macho x-tools\.tar\.gz bin/hello x86_64 EXECUTE 10\.9 10\.9 [0-9a-f]{64}$' \
    || { echo "FAIL: a Mach-O in a shipped tarball must yield a macho fact -- got: $_f"; exit 1; }
  fi
  printf '%s\n' "$_f" | grep -q '^macho .* usr/local/mavergreen/x/bin/x ' \
    && { echo "FAIL: a non-Mach-O file must not yield a macho fact: $_f"; exit 1; }
  printf '%s\n' "$_f" | grep -q 'org.sparkle-project' \
    && { echo "FAIL: a framework nested inside the updater is not a top-level bundle; its identifier is not the product's: $_f"; exit 1; }
  printf '%s\n' "$_f" | grep -q '^installs y-1.0.0-mavericks.1.pkg bin/' \
    && { echo "FAIL: payload paths must be read relative to the component's install-location, not to /: $_f"; exit 1; }
  printf '%s\n' "$_f" | grep -q '^manifest z-1.0.0-mavericks.1.pkg ' \
    && { echo "FAIL: a manifest is read only from a payload installed at /, where a product tree always lands: $_f"; exit 1; }
  for want in \
    'pkg x-1.0.0-mavericks.1.pkg 1.0.0-mavericks.1 10.9.5 dev.mavergreen.x' \
    'installs x-1.0.0-mavericks.1.pkg usr/local/mavergreen/.base/1.0.9/mavergreen'
  do
    printf '%s\n' "$_fa" | grep -qxF "$want" \
      || { echo "FAIL: a product archive's version and identity are the product's, not the base component's that precedes it: want $want -- got: $_fa"; exit 1; }
  done
  [ "$(printf '%s\n' "$_fa" | sed -n 's/^component x-1.0.0-mavericks.1.pkg //p' | tr '\n' ' ')" = 'dev.mavergreen.base dev.mavergreen.x ' ] \
    || { echo "FAIL: an archive's components are reported in Distribution order, base first: $_fa"; exit 1; }
  _ca="$(printf '%s\n' "$_fa" | sh "$S" 2>&1)" \
    || { echo "FAIL: an archive set_install_floor.sh built from a laid-out stage must pass conformance: $_ca"; exit 1; }
  _cr="$(printf '%s\n' "$_fr" | sh "$S" 2>&1)" \
    || { echo "FAIL: a build that signs nothing passes conformance once stand-in-feeds.sh has staged its feed: $_cr"; exit 1; }

  _un="$(mktemp -d "${TMPDIR:-/tmp}/conformance-unreadable.XXXXXX")"; echo "not a pkg" > "$_un/bad.pkg"
  mkdir "$_un/root"; echo x > "$_un/root/f"
  "$SD" component --root "$_un/root" --identifier dev.mavergreen.ok --version 1 --install-location / --mtime 1700000000 --out "$_un/good.pkg" >/dev/null \
    || { echo "FAIL: stevedore could not build the positive-control pkg"; exit 1; }
  rm -rf "$_un/root"
  _fu="$(sh "$AF" "$_un" 1.0.0-mavericks.1 "$_un")" && _ur=0 || _ur=$?
  rm -rf "$_un"
  [ "$_ur" -eq 0 ] && printf "%s\n" "$_fu" | grep -qxF "pkg bad.pkg unreadable none none" \
    && printf "%s\n" "$_fu" | grep -qxF end-of-facts && ! printf "%s\n" "$_fu" | grep -q "^abort" \
    && printf "%s\n" "$_fu" | grep -q "^pkg good.pkg 1 none dev.mavergreen.ok$" \
    || { echo "FAIL: unreadable pkg is a fact, not an abort: $_fu"; exit 1; }
  umask "$_package_fixture_umask"
}

{
  _fh="$(mktemp -d "${TMPDIR:-/tmp}/conformance-fathost.XXXXXX")"   # template: 10.9 BSD mktemp requires one
  _fh="$(cd -P "$_fh" && pwd)"
  mkdir -p "$_fh/dist"
  _fh_bin=$_fc4_cl/bin
  printf 'int fixture(void) { return 0; }\n' > "$_fh/tool.c"
  "$_fh_bin/clang" --no-default-config -target x86_64-apple-macos10.9 -c "$_fh/tool.c" -o "$_fh/x.o"
  "$_fh_bin/clang" --no-default-config -target i386-apple-macos10.9 -c "$_fh/tool.c" -o "$_fh/i.o"
  "$_fh_bin/llvm-lipo" -create "$_fh/x.o" "$_fh/i.o" -output "$_fh/fat"
  _fhplist() {
    { printf '<?xml version="1.0" encoding="UTF-8"?>\n<plist version="1.0"><dict>\n<key>product</key><string>%s</string>\n<key>identifier</key><string>dev.mavergreen.%s</string>\n' "$1" "$1"
      shift
      if [ $# -gt 0 ]; then printf '<key>slim-host</key><array>'; for _g in "$@"; do printf '<string>%s</string>' "$_g"; done; printf '</array>\n'; fi
      printf '</dict></plist>\n'; }
  }
  for _p in fa fb; do mkdir -p "$_fh/$_p/usr/local/mavergreen/$_p/bin" "$_fh/$_p/usr/local/mavergreen/$_p/libexec" "$_fh/$_p/usr/local/mavergreen/$_p/lib"; done
  cp "$_fh/fat" "$_fh/fa/usr/local/mavergreen/fa/libexec/tool"
  _fhplist fa 'bin/*' 'lib/a b' > "$_fh/fa/usr/local/mavergreen/fa/mavergreen.plist"
  cp "$_fh/fat" "$_fh/fb/usr/local/mavergreen/fb/lib/libx.dylib"
  { printf '\312\376\272\276\000\000\000\064'; dd if=/dev/zero bs=64 count=1 2>/dev/null; } > "$_fh/fb/usr/local/mavergreen/fb/bin/A.class"
  _fhplist fb > "$_fh/fb/usr/local/mavergreen/fb/mavergreen.plist"
  printf 'fa dev.mavergreen.fa fa\nfb dev.mavergreen.fb fb\n' > "$_fh/product-names"
  for _p in fa fb; do
    "$SD" component --root "$_fh/$_p" --identifier "dev.mavergreen.$_p" --version 1.0.0-mavericks.1 --install-location / \
      --mtime 1700000000 --out "$_fh/dist/$_p-1.0.0-mavericks.1.pkg" >/dev/null
  done
  _ff="$(LIPO="$_fh_bin/llvm-lipo" OTOOL="$_fh_bin/llvm-otool" NM="$_fh_bin/llvm-nm" AR="$_fh_bin/llvm-ar" \
    MAVERGREEN_PRODUCT_NAMES="$_fh/product-names" sh "$AF" "$_fh/dist" 1.0.0-mavericks.1 "$_fh")"
  rm -rf "$_fh"
  for want in \
    'manifest-slim-host fa-1.0.0-mavericks.1.pkg bin/*' \
    'manifest-slim-host fa-1.0.0-mavericks.1.pkg lib/a%20b' \
    'manifest-fat-host fa-1.0.0-mavericks.1.pkg yes' \
    'manifest-fat-host fb-1.0.0-mavericks.1.pkg no'
  do
    printf '%s\n' "$_ff" | grep -qxF "$want" || { echo "FAIL: fat-host payload facts should include: $want -- got: $_ff"; exit 1; }
  done
  printf '%s\n' "$_ff" | grep -q '^manifest-slim-host fb' && { echo "FAIL: a manifest with no slim-host yields no slim-host fact: $_ff"; exit 1; }
}

echo "PASS: artifact-conformance"
