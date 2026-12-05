#!/bin/sh
# platform: host-agnostic -- reads Mach-O through NM, LIPO, OTOOL and AR (clang22's llvm-nm, llvm-lipo, llvm-otool and llvm-ar off macOS)
#   usage: [NM=<nm>] [LIPO=<lipo>] [OTOOL=<otool>] [AR=<ar>] macho-cxxabi.sh [--first-rpath] FILE
#          Prints, per slice of FILE, "<arch> defines <symbol> <visible|hidden>" for each symbol it defines
#          that matches scripts/cxxabi-machinery.txt, whether exported or not (a private external, or a
#          non-external symbol of a linked image, is hidden), and "<arch> loads <path>" for each dylib it
#          loads or re-exports whose basename starts libc++abi. A static archive is read member by member;
#          a member that is not Mach-O (an rlib's lib.rmeta) is skipped, a bitcode member exits 4, and an
#          archive with no Mach-O member is not Mach-O. An old toolchain's
#          "<symbol>.eh" frame label counts as <symbol>.
#          --first-rpath adds "<arch> first-rpath <path>" from the first LC_RPATH in each linked image slice.
#          Exit 0; 1 if FILE is not Mach-O; 2 on a usage error; 4 if a reader is missing or failed,
#          or a member with Mach-O magic could not be read.
set -eu
SELF="$(cd "$(dirname "$0")" && pwd)"
. "$SELF/lib/mach-nm.sh"
LIPO="$(shipyard_mach_tool lipo)"; OTOOL="$(shipyard_mach_tool otool)"; NM="$(shipyard_mach_nm)"; export NM
first_rpath=0
if [ "${1:-}" = --first-rpath ];then first_rpath=1;shift;fi
[ "$#" -eq 1 ] && [ -f "$1" ] || { echo 'usage: macho-cxxabi.sh [--first-rpath] FILE' >&2; exit 2; }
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
thin_arch() {
  set -- $(od -An -tx1 -N12 "$1")
  [ "$#" -eq 12 ] || return 1
  case "$1$2$3$4:$5$6$7$8" in
    cffaedfe:07000001) if [ "$9" = 08 ]; then echo x86_64h; else echo x86_64; fi ;;
    cffaedfe:0c000001) if [ "$9" = 02 ]; then echo arm64e; else echo arm64; fi ;;
    cefaedfe:07000000) echo i386 ;;
    *) return 1 ;;
  esac
}
is_bitcode() {
  case "$(od -An -tx1 -N4 "$1" 2>/dev/null | tr -d ' \n')" in 4243c0de|dec0170b) return 0 ;; esac
  return 1
}
is_macho() {
  case "$(od -An -tx1 -N4 "$1" 2>/dev/null | tr -d ' \n')" in
    cffaedfe|cefaedfe|feedfacf|feedface|cafebabe|bebafeca|cafebabf|bfbafeca) return 0 ;;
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
  awk -v a="$_a" -v first_rpath="${3:-$first_rpath}" '
    $1 == "cmd" {
      load = ($2 ~ /^LC_(LOAD|LOAD_WEAK|REEXPORT|LAZY_LOAD|LOAD_UPWARD)_DYLIB$/)
      rpath = first_rpath && !seen_rpath && $2=="LC_RPATH"
      if (rpath) seen_rpath=1
      next
    }
    rpath && $1 == "path" {
      p = $0; sub(/^[ \t]*path[ \t]+/, "", p); sub(/ \(offset [0-9]+\)$/, "", p)
      print a " first-rpath " p
      rpath = 0
    }
    load && $1 == "name" {
      p = $0; sub(/^[ \t]*name[ \t]+/, "", p); sub(/ \(offset [0-9]+\)$/, "", p)
      b = p; sub(/.*\//, "", b)
      if (index(b, "libc++abi") == 1) print a " loads " p
      load = 0
    }' "$t/l" | LC_ALL=C sort -u
}
read_member() {
if _ma="$(thin_arch "$1")"; then read_slice "$1" "$_ma" 0; return; fi
  _mi="$("$LIPO" -info "$1" 2>"$t/err")" || reader_died "$LIPO -info"
  _marchs="$(printf '%s\n' "$_mi" | sed -n 's/.*: //p' | xargs)"
  [ -n "$_marchs" ] || reader_died "$LIPO -info"
  for _ma in $_marchs; do
    _ms="$1"
    case "$_mi" in Architectures*) "$LIPO" -thin "$_ma" "$1" -output "$t/mt.$_ma" >/dev/null 2>"$t/err" || reader_died "$LIPO -thin $_ma"; _ms="$t/mt.$_ma" ;; esac
    read_slice "$_ms" "$_ma" 0
  done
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
info="$("$LIPO" -info "$f" 2>/dev/null)" || exit 1
archs="$(printf '%s\n' "$info" | sed -n 's/.*: //p' | xargs)"
[ -n "$archs" ] || exit 1
for a in $archs; do
  s="$f"
  case "$info" in Architectures*) "$LIPO" -thin "$a" "$f" -output "$t/$a" >/dev/null 2>"$t/err" || reader_died "$LIPO -thin $a"; s="$t/$a" ;; esac
  if is_archive "$s"; then _seen=0; read_archive "$s" > "$t/res"; [ "$_seen" -eq 1 ] || exit 1; LC_ALL=C sort -u "$t/res"; else read_slice "$s" "$a"; fi
done
