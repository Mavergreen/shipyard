#!/bin/sh
# platform: host-agnostic -- reads Mach-O through NM, LIPO, OTOOL and AR (clang22's llvm-nm, llvm-lipo, llvm-otool and llvm-ar off macOS)
#   usage: [NM=<nm>] [LIPO=<lipo>] [OTOOL=<otool>] [AR=<ar>] macho-cxxabi.sh FILE
#          Prints, per slice of FILE, "<arch> defines <symbol> <visible|hidden>" for each symbol it defines
#          that matches scripts/cxxabi-machinery.txt, whether exported or not (a private external, or a
#          non-external symbol of a linked image, is hidden), and "<arch> loads <path>" for each dylib it
#          loads or re-exports whose basename starts libc++abi. A static archive is read member by member;
#          a member that is not Mach-O (an rlib's lib.rmeta) is skipped, a bitcode member exits 4, and an
#          archive with no Mach-O member is not Mach-O. An old toolchain's
#          "<symbol>.eh" frame label counts as <symbol>.
#          Exit 0; 1 if FILE is not Mach-O; 2 on a usage error; 4 if a reader is missing or failed,
#          or a member with Mach-O magic could not be read.
set -eu
SELF="$(cd "$(dirname "$0")" && pwd)"
. "$SELF/lib/mach-nm.sh"
LIPO="$(shipyard_mach_tool lipo)"; OTOOL="$(shipyard_mach_tool otool)"; NM="$(shipyard_mach_nm)"; export NM
[ "$#" -eq 1 ] && [ -f "$1" ] || { echo "usage: macho-cxxabi.sh FILE" >&2; exit 2; }
f="$1"
_tmp="${TMPDIR:-/tmp}"
t="$(mktemp -d "${_tmp%/}/macho-cxxabi.XXXXXX")"; trap 'rm -rf "$t"' EXIT
reader_died() { echo "macho-cxxabi: $1 could not read $f" >&2; cat "$t/err" >&2; exit 4; }
: > "$t/err"
AR="$(shipyard_mach_tool ar)"
nm_flags=; case "$("$NM" --version 2>/dev/null)" in *LLVM*) nm_flags=--no-llvm-bc ;; esac
for _r in "$NM" "$LIPO" "$OTOOL"; do
  command -v "$_r" >/dev/null 2>&1 || reader_died "$_r (not found)"
done
is_archive() { [ "$(dd if="$1" bs=8 count=1 2>/dev/null)" = '!<arch>' ]; }
is_fat() { case "$(od -An -tx1 -N4 "$1" 2>/dev/null | tr -d ' \n')" in cafebabe|cafebabf) return 0 ;; esac; return 1; }
is_bitcode() {
  case "$(od -An -tx1 -N4 "$1" 2>/dev/null | tr -d ' \n')" in 4243c0de|dec0170b) return 0 ;; esac
  return 1
}
is_macho() {
  case "$(od -An -tx1 -N4 "$1" 2>/dev/null | tr -d ' \n')" in
    cffaedfe|cefaedfe|feedfacf|feedface|cafebabe|bebafeca) return 0 ;;
  esac
  return 1
}
read_slice() {
  _s="$1"; _a="$2"
  "$NM" $nm_flags -Um "$_s" > "$t/nm" 2>"$t/err" || reader_died "$NM -Um"
  awk '/^[0-9a-f ]*\(/ && !/\):$/ {
         n = $0; sub(/ \(for [^)]*\)$/, "", n); sub(/.* /, "", n); sub(/\.eh$/, "", n)
         print n, ((/ external / && !/ private external /) ? "visible" : "hidden") }' "$t/nm" \
    | grep -E -f "$SELF/cxxabi-machinery.txt" | LC_ALL=C sort -u | sed "s/^/$_a defines /"
  "$OTOOL" -l "$_s" > "$t/l" 2>"$t/err" || reader_died "$OTOOL -l"
  awk -v a="$_a" '
    $1 == "cmd" { load = ($2 ~ /^LC_(LOAD|LOAD_WEAK|REEXPORT|LAZY_LOAD|LOAD_UPWARD)_DYLIB$/); next }
    load && $1 == "name" {
      p = $0; sub(/^[ \t]*name[ \t]+/, "", p); sub(/ \(offset [0-9]+\)$/, "", p)
      b = p; sub(/.*\//, "", b)
      if (index(b, "libc++abi") == 1) print a " loads " p
      load = 0
    }' "$t/l" | LC_ALL=C sort -u
}
read_member() {
  if ! is_fat "$1"; then
    _ma="$(shipyard_mach_thin_arch "$1")" || { : > "$t/err"; reader_died "its Mach header (member $1)"; }
    read_slice "$1" "$_ma"; return
  fi
  _md="$(mktemp -d "$t/mf.XXXXXX")"
  shipyard_fat_slices "$1" "$_md" > "$_md.list" 2>"$t/err" || reader_died "the fat header of member $1"
  while IFS='	' read -r _ma _ms; do read_slice "$_ms" "$_ma"; done < "$_md.list"
}
read_archive() {
  case "$1" in /*) _ar="$1" ;; *) _ar="$PWD/$1" ;; esac
  "$AR" t "$_ar" > "$t/members" 2>"$t/err" || reader_died "$AR t"
  awk 'NR == FNR { n[$0]++; next } { c[$0]++; print c[$0] "\t" n[$0] "\t" $0 }' "$t/members" "$t/members" > "$t/members.n"
  _src="$_ar"
  if awk -F'\t' '$2 > 1 { d = 1 } END { exit !d }' "$t/members.n"; then _src="$t/dups.a"; cp "$_ar" "$_src"; fi
  while IFS='	' read -r _c _n _name; do
    _d="$(mktemp -d "$t/m.XXXXXX")"
    ( cd "$_d" && "$AR" x "$_src" "$_name" ) 2>"$t/err" || reader_died "$AR x $_name"
    if [ "$_c" -lt "$_n" ]; then "$AR" d "$_src" "$_name" 2>"$t/err" || reader_died "$AR d $_name"; fi
    for _m in "$_d"/* "$_d"/.[!.]*; do
      [ -f "$_m" ] || continue
      if is_bitcode "$_m"; then echo "macho-cxxabi: bitcode member $_name of $f cannot be measured" >&2; exit 4; fi
      if is_macho "$_m"; then _seen=1; read_member "$_m"; fi
    done
  done < "$t/members.n"
}
if is_archive "$f"; then
  _seen=0; read_archive "$f" > "$t/res"; [ "$_seen" -eq 1 ] || exit 1
  LC_ALL=C sort -u "$t/res"
  exit 0
fi
# spec: tests/macho-cxxabi-archive-test.sh "signal" -- a LIPO that refuses the file says it is not Mach-O (exit 1), but one that
#       dies by a signal (status over 128) is a reader that died: apt's llvm-lipo 21.1.8 segfaults on LLVM IR members
shipyard_lipo_should_ask "$f" || exit 1
_li=0; info="$("$LIPO" -info "$f" 2>"$t/err")" || _li=$?
if [ "$_li" -gt 128 ]; then reader_died "$LIPO -info (killed by signal $((_li - 128)))"; fi
[ "$_li" -eq 0 ] || exit 1
: > "$t/err"
case "$info" in
  Architectures*) shipyard_fat_slices "$f" "$t" > "$t/slices" 2>"$t/err" || reader_died "its fat header" ;;
  *) a="$(shipyard_mach_thin_arch "$f")" || exit 1; printf '%s\t%s\n' "$a" "$f" > "$t/slices" ;;
esac
while IFS='	' read -r a s; do
  if is_archive "$s"; then _seen=0; read_archive "$s" > "$t/res"; [ "$_seen" -eq 1 ] || exit 1; LC_ALL=C sort -u "$t/res"; else read_slice "$s" "$a"; fi
done < "$t/slices"
