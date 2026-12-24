#!/bin/sh
# platform: host-agnostic -- reads Mach-O through NM, LIPO and OTOOL (clang22's llvm-nm, llvm-lipo and llvm-otool off macOS)
#   usage: [NM=<nm>] [LIPO=<lipo>] [OTOOL=<otool>] macho-libcxx.sh FILE
#          Prints, per slice of FILE that is C++ (it defines or imports a std::__1 or __cxa_ symbol, or
#          loads a libc++ or libc++abi), one line
#            "<arch> image <install name|-> <guard|no-guard> <std exports> <symtab|no-symtab>"
#          and one "<arch> loads <path>" per dylib it loads or re-exports, its own install name aside.
#          guard: the slice carries a copy of libc++: it defines libc++'s generic_category
#          (__ZNSt3__116generic_categoryEv) or its guard (__ZGVZNSt3__116generic_categoryEvE...), or any symbol
#          in libcxx-own-exports.txt that libcxx-own-exports-inline.txt does not list. libcxx-own-exports.txt
#          is what libc++ itself exports and only its own .cpp files define: the names in
#          libcxx/lib/abi/{x86_64,arm64}-apple-darwin.libcxxabi.v1.stable.exceptions.nonew.abilist at
#          llvmorg-22.1.8 (gen-libcxx-own-exports.sh makes it) with is_defined True and a type other than I (libc++abi's, re-exported), less every
#          template instantiation (its llvm-cxxfilt demangling has a '<': a header emits those into any image
#          that uses them). A copy that pulls only template instantiations is not seen (a design limit).
#          stateless: the only such names it defines are new.cpp's std::__throw_bad_alloc() and std::nothrow,
#          which keep no identity or state, so a boundary between two such copies may be grandfathered;
#          std exports: how many
#          non-weak exported symbols name std::__1 (St3__1, so const members too; a weak one is a template
#          instantiation or typeinfo, never an API);
#          no-symtab: the slice keeps no local symbol, so a guard, always local, cannot be read.
#          A slice that is not C++ prints nothing. Exit 0; 1 if FILE is not a Mach-O image (a static
#          archive is not one); 2 on a usage error; 4 if a reader or a marker list is missing, or a reader failed.
set -eu
SELF="$(cd "$(dirname "$0")" && pwd)"
. "$SELF/lib/mach-nm.sh"
LIPO="$(shipyard_mach_tool lipo)"; OTOOL="$(shipyard_mach_tool otool)"; NM="$(shipyard_mach_nm)"; export NM
[ "$#" -eq 1 ] && [ -f "$1" ] || { echo "usage: macho-libcxx.sh FILE" >&2; exit 2; }
f="$1"
_tmp="${TMPDIR:-/tmp}"
t="$(mktemp -d "${_tmp%/}/macho-libcxx.XXXXXX")"; trap 'rm -rf "$t"' EXIT
reader_died() { echo "macho-libcxx: $1 could not read $f" >&2; cat "$t/err" >&2; exit 4; }
: > "$t/err"
for _r in "$NM" "$LIPO" "$OTOOL"; do
  command -v "$_r" >/dev/null 2>&1 || reader_died "$_r (not found)"
done
for _d in libcxx-own-exports.txt libcxx-own-exports-inline.txt; do
  [ -s "$SELF/$_d" ] || { echo "macho-libcxx: $SELF/$_d is missing or empty" >&2; exit 4; }
done
[ "$(dd if="$f" bs=8 count=1 2>/dev/null)" = '!<arch>' ] && exit 1
read_slice() {
  _s="$1"; _a="$2"
  "$NM" -m "$_s" > "$t/nm" 2>"$t/err" || reader_died "$NM -m"
  "$OTOOL" -l "$_s" > "$t/l" 2>"$t/err" || reader_died "$OTOOL -l"
  awk -v a="$_a" -v own="$SELF/libcxx-own-exports.txt" -v inl="$SELF/libcxx-own-exports-inline.txt" 'BEGIN {
      while ((getline x < own) > 0) if (x !~ /^#/) mark[x] = 1; close(own)
      while ((getline x < inl) > 0) if (x !~ /^#/) delete mark[x]; close(inl) }
    FNR == NR {
      n = $0; sub(/ \(from [^)]*\)$/, "", n); sub(/ \(for [^)]*\)$/, "", n); sub(/.* /, "", n)
      if (n ~ /St3__1/ || n ~ /^___cxa_/) cxx = 1
      if (/\(undefined\)/) next
      if (n ~ /^__ZGVZNSt3__116generic_categoryEvE/ || n == "__ZNSt3__116generic_categoryEv") guard = 1
      else if (n == "__ZSt17__throw_bad_allocv" || n == "__ZSt7nothrow") stateless = 1
      else if (n in mark) guard = 1
      if (n ~ /St3__1/ && / external / && !/non-external/ && !/private external/ && !/weak external/) nstd++
      next
    }
    $1 == "cmd" { c = $2; load = (c ~ /^LC_(LOAD|LOAD_WEAK|REEXPORT|LAZY_LOAD|LOAD_UPWARD)_DYLIB$/); if (c == "LC_SYMTAB") symtab = 1; next }
    $1 == "nlocalsym" { nlocal = $2 + 0; next }
    $1 == "name" && (load || c == "LC_ID_DYLIB") {
      p = $0; sub(/^[ \t]*name[ \t]+/, "", p); sub(/ \(offset [0-9]+\)$/, "", p)
      if (c == "LC_ID_DYLIB") id = p; else loads[++nl] = p
      b = p; sub(/.*\//, "", b); if (b ~ /^libc\+\+(abi)?[.0-9]*dylib$/) cxx = 1
      load = 0
    }
    END {
      if (!cxx) exit
      printf "%s image %s %s %d %s\n", a, (id == "" ? "-" : id), (guard ? "guard" : stateless ? "stateless" : "no-guard"), nstd, ((symtab && nlocal > 0) ? "symtab" : "no-symtab")
      for (i = 1; i <= nl; i++) if (loads[i] != id) print a " loads " loads[i]
    }' "$t/nm" "$t/l"
}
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
  [ "$(dd if="$s" bs=8 count=1 2>/dev/null)" = '!<arch>' ] && continue
  read_slice "$s" "$a"
done < "$t/slices"
