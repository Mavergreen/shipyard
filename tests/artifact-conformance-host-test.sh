#!/bin/sh
# platform: host-agnostic
# spec: claude-plugins/mavergreen/skills/mavergreen-conventions/SKILL.md "Host archives" -- artifact-facts.sh
#       reads each <short>-<version>-<os>-<arch>.tar.gz's name and ELF headers, and check-artifact-conformance.sh
#       warns on a name, version, short or program that departs from the convention, naming a grandfathered
#       archive's line. Warning-first: no finding fails the release.
set -eu
unset GITHUB_REPOSITORY
here="$(cd "$(dirname "$0")" && pwd)"
w="$(mktemp -d "${TMPDIR:-/tmp}/host-archive-test.XXXXXX")"   # template: 10.9 BSD mktemp requires one
trap 'rm -rf "$w"' EXIT
cp -R "$here/../scripts" "$w/scripts"; rm -f "$w/scripts/conventions-grandfathered"
S="$w/scripts/check-artifact-conformance.sh"
fail() { echo "FAIL: $1"; exit 1; }

run() {  # $1 = facts; sets out and rc
  rc=0; out="$(printf '%s\nend-of-facts\n' "$1" | sh "$S" 2>&1)" || rc=$?
}
clean() {  # $1 = label, $2 = facts: passes with no host-archive warning
  run "$2"
  [ "$rc" -eq 0 ] || fail "$1: expected pass, got: $out"
  printf '%s\n' "$out" | grep -q 'host-archive' && fail "$1: expected no host-archive warning, got: $out"
  return 0
}
warns() {  # $1 = label, $2 = text the warning carries, $3 = facts: passes, warning
  run "$3"
  [ "$rc" -eq 0 ] || fail "$1: a host-archive finding warns, never fails: $out"
  printf '%s\n' "$out" | grep '^::warning::conformance: host-archive: ' | grep -qF "$2" \
    || fail "$1: expected a host-archive warning carrying '$2', got: $out"
}

A=fleet-1.0.0-linux-x86_64.tar.gz
BASE="expected 1.0.0
versioning * semver
asset $A 4096"
GOOD="$BASE
host-archive $A fleet 1.0.0 linux x86_64 tar.gz fleet
host-elf $A opt/mavergreen/fleet/bin/mavergreen-fleet 2 0 2 62"

clean "a conforming host archive" "$GOOD"
clean "every entry under opt/mavergreen/SHORT/" "$GOOD
host-root $A ok"
clean "another file's root is not this archive's" "$GOOD
host-root $A ok
host-root fleet-1.0.0-src.tar.gz stray fleet-1.0.0"
clean "a v-prefixed release tag" "expected v1.0.0
versioning * semver
asset $A 4096
host-archive $A fleet 1.0.0 linux x86_64 tar.gz fleet
host-elf $A opt/mavergreen/fleet/bin/mavergreen-fleet 2 0 2 62"
clean "OSABI GNU on Linux, as clang22 writes it" "$BASE
host-archive $A fleet 1.0.0 linux x86_64 tar.gz fleet
host-elf $A opt/mavergreen/fleet/bin/x 2 3 3 62"
clean "a shared object outside bin/ counts as the program" "$BASE
host-archive $A fleet 1.0.0 linux x86_64 tar.gz fleet
host-elf $A opt/mavergreen/fleet/lib/libLTO.so.22.1 2 0 3 62"
clean "a libexec/ program counts" "$BASE
host-archive $A fleet 1.0.0 linux x86_64 tar.gz fleet
host-elf $A opt/mavergreen/fleet/libexec/fleet/x 2 0 2 62"
# spec: SKILL.md "Host archives" -- go126-cross and go127-cross ship Go's own testdata: ELF for other
#       arches and OSes, executables among them, none under bin/ or libexec/, and relocatable objects anywhere.
clean "foreign testdata ELF outside bin/ is not judged" "$GOOD
host-elf $A opt/mavergreen/go/src/debug/elf/testdata/gcc-386-freebsd-exec 1 9 2 3
host-elf $A opt/mavergreen/go/src/runtime/pprof/testdata/test64be 2 0 2 21
host-elf $A opt/mavergreen/go/src/debug/dwarf/testdata/issue57046-clang.elf5 2 0 3 183"
clean "a file whose name only contains .so. is not a program" "$GOOD
host-elf $A opt/mavergreen/fleet/share/x.so.1a 2 0 3 183
host-elf $A opt/mavergreen/fleet/share/x.so.1/y 2 0 3 183"
clean "a relocatable object under bin/ is not a program" "$GOOD
host-elf $A opt/mavergreen/fleet/bin/x.o 2 9 1 183"
clean "a Mach-O target payload is judged as 10.9 output, not as a program" "$GOOD
macho $A opt/mavergreen/fleet/lib/rustlib/x86_64-apple-darwin/lib/libstd.dylib x86_64 DYLIB 10.9 10.9 aa"
clean "a tarball that is not a host archive is left alone" "expected 1.0.0
versioning * semver
asset fleet-1.0.0-src.tar.gz 4096"

# spec: SKILL.md "Host archives" -- drydock v0.15.0's archive has drydock-0.15.0/ at its root, so install-products.sh
#       passes it over for the pkg.
warns "an entry outside opt/mavergreen/SHORT/" "fleet-1.0.0 is outside opt/mavergreen/fleet/, where a host archive's entries belong; install-products.sh installs fleet's pkg instead" "$GOOD
host-root $A stray fleet-1.0.0"
warns "an entry with a space outside opt/mavergreen/SHORT/" "a b is outside opt/mavergreen/fleet/" "$GOOD
host-root $A stray a%20b"
warns "nothing under opt/mavergreen/SHORT/" "it carries nothing under opt/mavergreen/fleet/" "$GOOD
host-root $A empty"
warns "darwin" "darwin is not a host OS name" "expected 1.0.0
versioning * semver
asset fleet-1.0.0-darwin-x86_64.tar.gz 4096
host-archive fleet-1.0.0-darwin-x86_64.tar.gz fleet 1.0.0 darwin x86_64 tar.gz fleet"
warns "amd64" "spell the arch x86_64, not amd64" "$BASE
host-archive fleet-1.0.0-linux-amd64.tar.gz fleet 1.0.0 linux amd64 tar.gz fleet
host-elf fleet-1.0.0-linux-amd64.tar.gz bin/x 2 0 2 62"
warns "aarch64" "spell the arch arm64, not aarch64" "$BASE
host-archive fleet-1.0.0-linux-aarch64.tar.gz fleet 1.0.0 linux aarch64 tar.gz fleet"
warns "an unknown arch" "the arch is mips64, not one of x86_64, arm64 or riscv64" "$BASE
host-archive fleet-1.0.0-linux-mips64.tar.gz fleet 1.0.0 linux mips64 tar.gz fleet"
warns "a .tar.xz" "it is a .tar.xz; a host archive is a .tar.gz" "$BASE
host-archive fleet-1.0.0-linux-x86_64.tar.xz fleet 1.0.0 linux x86_64 tar.xz fleet
host-elf fleet-1.0.0-linux-x86_64.tar.xz bin/x 2 0 2 62"
warns "another version" "it carries version 0.9, and the release is 1.0.0" "$BASE
host-archive fleet-0.9-linux-x86_64.tar.gz fleet 0.9 linux x86_64 tar.gz fleet
host-elf fleet-0.9-linux-x86_64.tar.gz bin/x 2 0 2 62"
warns "no version" "it carries no version, and the release is 1.0.0" "$BASE
host-archive fleet-linux-x86_64.tar.gz fleet - linux x86_64 tar.gz fleet
host-elf fleet-linux-x86_64.tar.gz bin/x 2 0 2 62"
warns "an unregistered short" "scripts/product-names registers no product llvm22-dev" "$BASE
host-archive llvm22-dev-1.0.0-linux-x86_64.tar.gz llvm22-dev 1.0.0 linux x86_64 tar.gz none
host-elf llvm22-dev-1.0.0-linux-x86_64.tar.gz llvm22-dev/bin/llvm-config 2 0 3 62"
warns "another repo's short" "scripts/product-names registers clang22 to clang-22, not fleet" "$BASE
repository Mavergreen/fleet
host-archive clang22-1.0.0-linux-x86_64.tar.gz clang22 1.0.0 linux x86_64 tar.gz clang-22
host-elf clang22-1.0.0-linux-x86_64.tar.gz bin/clang 2 0 2 62"
warns "no program at all" "it carries no linux-x86_64 program" "$BASE
host-archive $A fleet 1.0.0 linux x86_64 tar.gz fleet
host-elf $A opt/mavergreen/fleet/src/testdata/x 2 0 2 62"
warns "an arm64 program in an x86_64 archive" "bin/x is ELF class 2, OSABI 0, machine 183; a linux-x86_64 program is class 2 (ELFCLASS64), OSABI one of 0 3, machine 62" "$GOOD
host-elf $A opt/mavergreen/fleet/bin/x 2 0 2 183"
warns "a 32-bit program" "bin/x is ELF class 1" "$GOOD
host-elf $A opt/mavergreen/fleet/bin/x 1 0 2 62"
warns "a FreeBSD program in a Linux archive" "OSABI 9" "$GOOD
host-elf $A opt/mavergreen/fleet/bin/x 2 9 2 62"
warns "a Linux program in a FreeBSD archive" "a freebsd-x86_64 program is class 2 (ELFCLASS64), OSABI 9, machine 62" "$BASE
host-archive fleet-1.0.0-freebsd-x86_64.tar.gz fleet 1.0.0 freebsd x86_64 tar.gz fleet
host-elf fleet-1.0.0-freebsd-x86_64.tar.gz bin/x 2 3 2 62"
warns "a riscv64 archive of x86_64 programs" "a linux-riscv64 program is class 2 (ELFCLASS64), OSABI one of 0 3, machine 243" "$BASE
host-archive fleet-1.0.0-linux-riscv64.tar.gz fleet 1.0.0 linux riscv64 tar.gz fleet
host-elf fleet-1.0.0-linux-riscv64.tar.gz bin/x 2 0 2 62"
warns "a path with a space" "bin/a b is ELF" "$GOOD
host-elf $A opt/mavergreen/fleet/bin/a%20b 2 0 2 183"
run "$GOOD
$(i=0; while [ "$i" -lt 7 ]; do echo "host-elf $A bin/x$i 2 0 2 183"; i=$((i + 1)); done)"
[ "$(printf '%s\n' "$out" | grep -c 'is ELF class')" -eq 5 ] || fail "five findings are named: $out"
printf '%s\n' "$out" | grep -qF "$A: and 2 more such files" || fail "the rest are counted: $out"
echo "ok: check-artifact-conformance.sh warns on each departure from the host-archive convention"

LL=llvm22-dev-1.0.0-linux-x86_64.tar.gz
UNREG="expected 1.0.0
versioning * semver
repository Mavergreen/clang-22
asset $LL 4096
host-archive $LL llvm22-dev 1.0.0 linux x86_64 tar.gz none
host-elf $LL llvm22-dev/bin/llvm-config 2 0 3 62"
printf 'host-archive clang-22 llvm22-dev-linux-x86_64\n' > "$w/scripts/conventions-grandfathered"
warns "a grandfathered archive" "registers no product llvm22-dev (grandfathered: host-archive clang-22 llvm22-dev-linux-x86_64)" "$UNREG"
printf 'host-archive clang-22 llvm22-dev-linux-arm64\n' > "$w/scripts/conventions-grandfathered"
run "$UNREG"
printf '%s\n' "$out" | grep -q 'grandfathered' && fail "another arch's line grandfathers nothing: $out"
printf 'host-archive fleet llvm22-dev-linux-x86_64\n' > "$w/scripts/conventions-grandfathered"
run "$UNREG"
printf '%s\n' "$out" | grep -q 'grandfathered' && fail "another repo's line grandfathers nothing: $out"
rm -f "$w/scripts/conventions-grandfathered"
echo "ok: a grandfathered host archive's warning names its line"

. "$w/scripts/lib/host-archive.sh"
for c in \
  "fleet-20261223.3-linux-x86_64.tar.gz|fleet 20261223.3 linux x86_64 tar.gz" \
  "go126-cross-1.26.12-mavericks.17-linux-x86_64.tar.gz|go126-cross 1.26.12-mavericks.17 linux x86_64 tar.gz" \
  "llvm22-dev-22.1.8-mavericks.49-darwin-arm64.tar.gz|llvm22-dev 22.1.8-mavericks.49 darwin arm64 tar.gz" \
  "dist/clang22-22.1.8-mavericks.49-freebsd-riscv64.tgz|clang22 22.1.8-mavericks.49 freebsd riscv64 tgz" \
  "fleet-linux-x86_64.tar.gz|fleet - linux x86_64 tar.gz" \
  "fleet-1.0.0-openbsd-amd64.tar.bz2|fleet 1.0.0 openbsd amd64 tar.bz2"; do
  got="$(shipyard_host_archive_parse "${c%%|*}")" || fail "${c%%|*} is a host archive"
  [ "$got" = "${c#*|}" ] || fail "${c%%|*} parses as '${c#*|}', got '$got'"
done
for n in fleet-1.0.0-macos-x86_64.tar.gz fleet-1.0.0-x86_64.tar.gz fleet-1.0.0-src.tar.gz fleet-1.0.0-linux-x86_64.zip \
    linux-x86_64.tar.gz fleet-1.0.pkg; do
  shipyard_host_archive_parse "$n" >/dev/null && fail "$n is not a host archive"
done
echo "ok: shipyard_host_archive_parse reads a host archive's name, and no other"

# spec: scripts/artifact-facts.sh "host_elf_facts" -- headers written byte by byte, both byte orders, so
#       the od reading is checked without a compiler.
elf() {  # $1 = file, $2.. = the header's 20 bytes, in octal
  _f="$1"; shift; mkdir -p "$(dirname "$_f")"
  : > "$_f"; for _b in "$@"; do printf "\\$_b" >> "$_f"; done; printf 'padding\n' >> "$_f"
}
T="$w/tree/opt/mavergreen/fleet"
elf "$T/bin/mavergreen-fleet" 177 105 114 106 002 001 001 000 000 000 000 000 000 000 000 000 002 000 076 000
elf "$T/bin/big endian" 177 105 114 106 002 002 001 011 000 000 000 000 000 000 000 000 000 003 000 025
elf "$T/src/testdata/riscv" 177 105 114 106 002 001 001 000 000 000 000 000 000 000 000 000 001 000 363 000
printf 'not elf\n' > "$T/README"
mkdir -p "$w/dist" "$w/repo"
printf '# Build ingredients\n\n## Versioning\n\n- semver\n' > "$w/repo/INGREDIENTS.md"
(cd "$w/tree" && tar -czf "$w/dist/$A" opt) || exit 1
(cd "$w/tree" && tar -czf "$w/dist/fleet-1.0.0-src.tar.gz" opt) || exit 1
(cd "$w/tree" && tar -czf "$w/dist/llvm22-dev-1.0.0-darwin-arm64.tar.gz" opt) || exit 1
mkdir -p "$w/stray/fleet-1.0.0/bin" "$w/empty/opt/mavergreen"; : > "$w/stray/fleet-1.0.0/bin/x"
(cd "$w/stray" && tar -czf "$w/dist/fleet-1.0.0-linux-arm64.tar.gz" fleet-1.0.0) || exit 1
(cd "$w/empty" && tar -czf "$w/dist/fleet-1.0.0-freebsd-x86_64.tar.gz" opt) || exit 1
mkdir -p "$w/beside/opt/mavergreen/fleet" "$w/beside/opt/mavergreen/fleetx"; : > "$w/beside/opt/mavergreen/fleet/x"
(cd "$w/beside" && tar -czf "$w/dist/fleet-1.0.0-netbsd-x86_64.tar.gz" opt) || exit 1
facts="$(sh "$w/scripts/artifact-facts.sh" "$w/dist" 1.0.0 "$w/repo" 2>"$w/err")" || fail "artifact-facts.sh failed: $(cat "$w/err")"
printf '%s\n' "$facts" | grep -qx "host-archive $A fleet 1.0.0 linux x86_64 tar.gz fleet" || fail "the host-archive fact: $facts"
printf '%s\n' "$facts" | grep -qx "host-archive llvm22-dev-1.0.0-darwin-arm64.tar.gz llvm22-dev 1.0.0 darwin arm64 tar.gz none" \
  || fail "an unregistered short is none: $facts"
printf '%s\n' "$facts" | grep -qx "host-root $A ok" || fail "an archive under opt/mavergreen/fleet/: $facts"
printf '%s\n' "$facts" | grep -qx "host-root fleet-1.0.0-linux-arm64.tar.gz stray fleet-1.0.0" || fail "an archive rooted elsewhere: $facts"
printf '%s\n' "$facts" | grep -qx "host-root fleet-1.0.0-netbsd-x86_64.tar.gz stray opt/mavergreen/fleetx" || fail "a prefix that only begins with SHORT: $facts"
printf '%s\n' "$facts" | grep -qx "host-root fleet-1.0.0-freebsd-x86_64.tar.gz empty" || fail "an archive with nothing under its prefix: $facts"
printf '%s\n' "$facts" | grep -qx "host-root llvm22-dev-1.0.0-darwin-arm64.tar.gz stray opt/mavergreen/fleet" || fail "another short's prefix: $facts"
printf '%s\n' "$facts" | grep -qx "host-elf $A opt/mavergreen/fleet/bin/mavergreen-fleet 2 0 2 62" || fail "a little-endian header: $facts"
printf '%s\n' "$facts" | grep -qx "host-elf $A opt/mavergreen/fleet/bin/big%20endian 2 9 3 21" || fail "a big-endian header, its path encoded: $facts"
printf '%s\n' "$facts" | grep -qx "host-elf $A opt/mavergreen/fleet/src/testdata/riscv 2 0 1 243" || fail "every ELF file is a fact: $facts"
[ "$(printf '%s\n' "$facts" | grep -c "^host-elf $A ")" -eq 3 ] || fail "a file that is not ELF is no fact: $facts"
printf '%s\n' "$facts" | grep -q '^host-.* fleet-1.0.0-src.tar.gz' && fail "only a host archive is read for host facts: $facts"
printf '%s\n' "$facts" | tail -1 | grep -qx end-of-facts || fail "the stream ends: $facts"
rc=0; out="$(printf '%s\n' "$facts" | sh "$S" 2>&1)" || rc=$?
[ "$rc" -eq 0 ] || fail "the dist passes: $out"
printf '%s\n' "$out" | grep -qF "::warning::conformance: host-archive: $A: opt/mavergreen/fleet/bin/big endian is ELF class 2, OSABI 9, machine 21" \
  || fail "the checker reads what artifact-facts.sh wrote: $out"
echo "ok: artifact-facts.sh emits each host archive's name and ELF headers"
