#!/bin/sh
# platform: host-agnostic
# spec: scripts/stage_host_archive.sh -- names the archive by scripts/lib/host-archive.sh, refuses a tree
#       whose programs do not fit, and writes the same bytes from one tree every run.
set -eu
unset GITHUB_REPOSITORY
here="$(cd "$(dirname "$0")" && pwd)"
S="$here/../scripts/stage_host_archive.sh"
w="$(mktemp -d "${TMPDIR:-/tmp}/stage-host-archive-test.XXXXXX")"   # template: 10.9 BSD mktemp requires one
trap 'rm -rf "$w"' EXIT
SOURCE_DATE_EPOCH=1700000000; export SOURCE_DATE_EPOCH
fail() { echo "FAIL: $1"; exit 1; }
elf() {  # $1 = file, $2.. = the header's 20 bytes, in octal; the rest of its 64 zero, so no program headers
  _f="$1"; shift; mkdir -p "$(dirname "$_f")"
  : > "$_f"; for _b in "$@"; do printf "\\$_b" >> "$_f"; done
  _i=0; while [ "$_i" -lt 44 ]; do printf '\000' >> "$_f"; _i=$((_i + 1)); done
}
. "$here/lib/elf-fixture.sh"
X86="177 105 114 106 002 001 001 000 000 000 000 000 000 000 000 000 002 000 076 000"
ARM="177 105 114 106 002 001 001 000 000 000 000 000 000 000 000 000 002 000 267 000"
T="$w/tree"
elf "$T/bin/tool" $X86
elf "$T/src/testdata/arm" $ARM
printf '<plist/>\n' > "$T/mavergreen.plist"

run() { rc=0; out="$(sh "$S" "$@" 2>&1)" || rc=$?; }

run "$T" fleet v1.0.0 linux x86_64 "$w/d1/fleet-1.0.0-linux-x86_64.tar.gz"
[ "$rc" -eq 0 ] || fail "a conforming tree is archived, the v dropped from its name: $out"
list="$(tar -tzvf "$w/d1/fleet-1.0.0-linux-x86_64.tar.gz")"
names="$(tar -tzf "$w/d1/fleet-1.0.0-linux-x86_64.tar.gz")"
[ "$(printf '%s\n' "$names" | sed -n 1p)" = opt ] || [ "$(printf '%s\n' "$names" | sed -n 1p)" = opt/ ] || fail "the archive starts at opt: $names"
for e in opt/mavergreen/fleet/bin/tool opt/mavergreen/fleet/mavergreen.plist opt/mavergreen/fleet/src/testdata/arm; do
  printf '%s\n' "$names" | grep -qx "$e" || fail "the archive holds $e: $names"
done
[ "$(printf '%s\n' "$names" | LC_ALL=C sort)" = "$names" ] || fail "entries are sorted: $names"
# platform: 10.9 has python 2.7 and no python3; tarfile reads the same in both.
py() { if command -v python3 >/dev/null 2>&1; then python3 "$@"; else python "$@"; fi; }
py -c 'import sys, tarfile; sys.exit(any(m.uid or m.gid or m.uname or m.gname or m.mtime != 1700000000 for m in tarfile.open(sys.argv[1])))' \
  "$w/d1/fleet-1.0.0-linux-x86_64.tar.gz" || fail "every entry is owned by 0:0, with no owner names, and stamped at SOURCE_DATE_EPOCH: $list"
run "$T" fleet v1.0.0 linux x86_64 "$w/d2/fleet-1.0.0-linux-x86_64.tar.gz"
cmp -s "$w/d1/fleet-1.0.0-linux-x86_64.tar.gz" "$w/d2/fleet-1.0.0-linux-x86_64.tar.gz" || fail "one tree gives the same bytes every run"
cp -pR "$T" "$w/mt"; mkdir -p "$w/mt/lib"; printf '\317\372\355\376payload\n' > "$w/mt/lib/darwin.dylib"
run "$w/mt" fleet 1.0.0 linux x86_64 "$w/d7/fleet-1.0.0-linux-x86_64.tar.gz"
[ "$rc" -eq 0 ] && tar -tzf "$w/d7/fleet-1.0.0-linux-x86_64.tar.gz" | grep -qx opt/mavergreen/fleet/lib/darwin.dylib \
  || fail "a Mach-O is target payload, archived as it is: $out"
echo "ok: stage_host_archive.sh archives a tree under opt/mavergreen/SHORT, the same bytes every run"

for c in \
  "fleet 1.0.0 linux amd64 fleet-1.0.0-linux-amd64.tar.gz|spell the arch x86_64, not amd64" \
  "fleet 1.0.0 linux aarch64 fleet-1.0.0-linux-aarch64.tar.gz|spell the arch arm64, not aarch64" \
  "fleet 1.0.0 darwin x86_64 fleet-1.0.0-darwin-x86_64.tar.gz|the OS is linux, freebsd, netbsd or openbsd, not 'darwin'" \
  "fleet 1.0.0 linux x86_64 fleet-v1.0.0-linux-x86_64.tar.gz|fleet-v1.0.0-linux-x86_64.tar.gz must be named fleet-1.0.0-linux-x86_64.tar.gz" \
  "Fleet 1.0.0 linux x86_64 Fleet-1.0.0-linux-x86_64.tar.gz|'Fleet' is not a short name" \
  "fleet 1/0 linux x86_64 fleet-1-linux-x86_64.tar.gz|'1/0' is not a version"; do
  set -- ${c%%|*}
  run "$T" "$1" "$2" "$3" "$4" "$w/bad/$5"
  [ "$rc" -eq 2 ] || fail "$c: a naming error exits 2, got $rc: $out"
  printf '%s\n' "$out" | grep -qF "${c#*|}" || fail "$c: says '${c#*|}', got: $out"
done
[ ! -d "$w/bad" ] || [ -z "$(ls "$w/bad")" ] || fail "a naming error writes nothing"
echo "ok: stage_host_archive.sh refuses a name the convention refuses"

run "$T" fleet 1.0.0 linux arm64 "$w/d3/fleet-1.0.0-linux-arm64.tar.gz"
[ "$rc" -eq 1 ] || fail "an x86_64 program in an arm64 archive exits 1, got $rc: $out"
printf '%s\n' "$out" | grep -qF "stage_host_archive: bin/tool is ELF class 2, OSABI 0, machine 62; a linux-arm64 program is class 2 (ELFCLASS64), OSABI one of 0 3, machine 183" \
  || fail "the wrong program is named: $out"
[ ! -e "$w/d3/fleet-1.0.0-linux-arm64.tar.gz" ] || fail "a refused tree writes no archive"
mkdir -p "$w/noprog/share"; printf 'x\n' > "$w/noprog/share/x"; elf "$w/noprog/src/x" $X86
run "$w/noprog" fleet 1.0.0 linux x86_64 "$w/d4/fleet-1.0.0-linux-x86_64.tar.gz"
[ "$rc" -eq 1 ] && printf '%s\n' "$out" | grep -qF "holds no linux-x86_64 program" || fail "a tree with no program exits 1: $rc $out"
cp -pR "$T" "$w/ad"; printf 'x' > "$w/ad/bin/._tool"
run "$w/ad" fleet 1.0.0 linux x86_64 "$w/d5/fleet-1.0.0-linux-x86_64.tar.gz"
[ "$rc" -eq 1 ] && printf '%s\n' "$out" | grep -qF "an AppleDouble file" || fail "an AppleDouble file exits 1: $rc $out"
run "$w/missing" fleet 1.0.0 linux x86_64 "$w/d6/fleet-1.0.0-linux-x86_64.tar.gz"
[ "$rc" -eq 1 ] || fail "a missing tree exits 1, got $rc"
run "$T" fleet 1.0.0 linux x86_64
[ "$rc" -eq 2 ] || fail "too few arguments exit 2, got $rc"
# spec: scripts/lib/host-archive.sh "shipyard_host_archive_program_finding" -- NetBSD's and OpenBSD's kernels
#       refuse a program without their ABI note, so the writer does too; a static Go or musl Linux program has
#       none, and OSABI 0, which a NetBSD program may carry too.
mkdir -p "$w/nb/bin" "$w/gl/bin"
shipyard_test_elf64 "$w/nb/bin/tool" 0 2 62 /usr/libexec/ld.elf_so NetBSD/1,PaX/3
shipyard_test_elf64 "$w/gl/bin/tool" 0 2 62 - Go/4
run "$w/nb" fleet 1.0.0 netbsd x86_64 "$w/d8/fleet-1.0.0-netbsd-x86_64.tar.gz"
[ "$rc" -eq 0 ] || fail "a NetBSD program with its note is archived: $out"
run "$w/gl" fleet 1.0.0 netbsd x86_64 "$w/d9/fleet-1.0.0-netbsd-x86_64.tar.gz"
[ "$rc" -eq 1 ] && printf '%s\n' "$out" | grep -qF "stage_host_archive: bin/tool carries no NetBSD ABI note" || fail "a static Go Linux program in a NetBSD archive is refused: $rc $out"
run "$w/gl" fleet 1.0.0 openbsd x86_64 "$w/d9/fleet-1.0.0-openbsd-x86_64.tar.gz"
[ "$rc" -eq 1 ] && printf '%s\n' "$out" | grep -qF "carries no OpenBSD ABI note" || fail "a static Go Linux program in an OpenBSD archive is refused: $rc $out"
run "$w/nb" fleet 1.0.0 linux x86_64 "$w/d9/fleet-1.0.0-linux-x86_64.tar.gz"
[ "$rc" -eq 1 ] && printf '%s\n' "$out" | grep -qF "bin/tool has the interpreter /usr/libexec/ld.elf_so, not linux's" || fail "a NetBSD program in a Linux archive is refused: $rc $out"
[ ! -e "$w/d9" ] || [ -z "$(ls "$w/d9")" ] || fail "a refused tree writes no archive"
echo "ok: stage_host_archive.sh refuses a tree whose programs do not fit"

# spec: scripts/lib/host-archive.sh "shipyard_host_archive_elf_detail" -- a ',' or '/' in a note's owner would read
#       as another note in the comma-separated OWNER/TYPE list, so an owner of x,NetBSD cannot pass as NetBSD/1
mkdir -p "$w/sp/bin"
shipyard_test_elf64 "$w/sp/bin/tool" 0 2 62 /usr/libexec/ld.elf_so "x%2CNetBSD/1"
. "$here/../scripts/lib/host-archive.sh"
d="$(shipyard_host_archive_elf_detail "$w/sp/bin/tool")"
printf '%s\n' "$d" | grep -qx 'note x?NetBSD 1' || fail "a ',' in a note owner reads as ?: $d"
run "$w/sp" fleet 1.0.0 netbsd x86_64 "$w/d10/fleet-1.0.0-netbsd-x86_64.tar.gz"
[ "$rc" -eq 1 ] && printf '%s\n' "$out" | grep -qF "carries no NetBSD ABI note" || fail "an owner of x,NetBSD does not pass as NetBSD's note: $rc $out"
shipyard_test_elf64 "$w/sp/bin/tool" 0 2 62 /usr/libexec/ld.elf_so "NetBSD%2F1/7"
d="$(shipyard_host_archive_elf_detail "$w/sp/bin/tool")"
printf '%s\n' "$d" | grep -qx 'note NetBSD?1 7' || fail "a '/' in a note owner reads as ?: $d"
shipyard_test_elf64 "$w/sp/bin/tool" 0 3 62 /lib64/ld-linux-x86-64.so.2 - 2
d="$(shipyard_host_archive_elf_detail "$w/sp/bin/tool")"
printf '%s\n' "$d" | grep -qx 'needed 2' || fail "a PT_DYNAMIC's DT_NEEDED entries are counted: $d"
printf '%s\n' "$d" | grep -qx 'interp /lib64/ld-linux-x86-64.so.2' || fail "an interpreter keeps its slashes: $d"
# spec: scripts/lib/host-archive.sh "_shipyard_ha_interp_ok" -- the loader is a file of /lib or /lib64 itself
for i in /lib64/ld-linux-x86-64.so.2 /lib/ld-linux-aarch64.so.1 /lib/ld-musl-x86_64.so.1; do
  f="$(shipyard_host_archive_program_finding linux x86_64 bin/t 2 0 62 "$i" -)"
  [ -z "$f" ] || fail "$i is Linux's loader: $f"
done
for i in /lib/../tmp/ld-linux-x86-64.so.2 /lib64/x/ld-linux-x86-64.so.2 /lib/evil/ld-musl-x86_64.so.1 /lib/ld-linux.so.2/../../x; do
  f="$(shipyard_host_archive_program_finding linux x86_64 bin/t 2 0 62 "$i" -)"
  case "$f" in *"has the interpreter $i, not linux's"*) ;; *) fail "$i is no loader of /lib or /lib64: $f" ;; esac
done
echo "ok: a note owner cannot spoof another note, an interpreter is anchored, and DT_NEEDED is read"

mkdir -p "$w/repo"; printf '# Build ingredients\n\n## Versioning\n\n- semver\n' > "$w/repo/INGREDIENTS.md"
facts="$(sh "$here/../scripts/artifact-facts.sh" "$w/d1" v1.0.0 "$w/repo" 2>"$w/err")" || fail "artifact-facts.sh reads the archive: $(cat "$w/err")"
printf '%s\n' "$facts" | grep -qx 'host-archive fleet-1.0.0-linux-x86_64.tar.gz fleet 1.0.0 linux x86_64 tar.gz fleet' || fail "the archive is a host archive: $facts"
out="$(printf '%s\n' "$facts" | sh "$here/../scripts/check-artifact-conformance.sh" 2>&1)" || :
printf '%s\n' "$out" | grep -q 'host-archive' && fail "what stage_host_archive.sh writes draws no host-archive warning: $out"
echo "ok: what stage_host_archive.sh writes passes the host-archive checks"
