#!/bin/sh
# platform: host-agnostic -- reads ELF through NM and READOBJ (clang22's llvm-nm and llvm-readobj: its Linux archive has no llvm-readelf)
#   usage: [NM=<nm>] [READOBJ=<llvm-readobj>] elf-libcxx.sh FILE
#          NM as scripts/lib/mach-nm.sh finds it; READOBJ (an llvm-readobj or llvm-readelf, run with
#          --elf-output-style=GNU) when set, else the llvm-readobj beside an llvm- NM, else an installed
#          clang22's, else llvm-readobj on PATH. Each reader not given and not found that way (an NM that is no
#          llvm-nm counts as not found) is taken from shipyard's pinned clang22, fetched once through
#          fetch_clang22.sh ../components/clang22; a given NM or READOBJ is never replaced, and a failed fetch exits 4.
#          macho-libcxx.sh's twin for an ELF executable or shared object (QUEUE 380), so conformance's
#          libcxx-boundary kinds judge a Linux or BSD host archive as they judge a pkg. When FILE is C++ (it
#          defines or imports a std::__1 symbol, __gxx_personality_v0, or a __cxa_ symbol that is not the C library's own
#          __cxa_atexit, __cxa_finalize or __cxa_thread_atexit(_impl), or NEEDs a libc++.so or libc++abi.so; a .dynsym
#          name is read less its @version), it prints
#            "<arch> image <soname|-> <guard|stateless|no-guard> <std exports> <symtab|no-symtab>"
#          and one "<arch> loads <soname>" per DT_NEEDED entry, in order. arch is x86_64, arm64 or riscv64
#          (e_machine 62, 183, 243), as conformance names them.
#          guard, stateless and std exports read as in macho-libcxx.sh, from the same libcxx-own-exports.txt
#          less libcxx-own-exports-inline.txt, each name less its Mach-O leading underscore: guard, it defines
#          generic_category or its guard, or one of those own exports, in .symtab or .dynsym; stateless, the
#          only such names it defines are new.cpp's; std exports, its global non-weak defined .dynsym symbols
#          that name St3__1. A copy that brought only template instantiations is not seen: the design limit
#          macho-libcxx.sh states, shared. So is a stripped program that links libc++ and libc++abi statically with
#          every C++ symbol hidden: it imports nothing that marks it C++. libstdc++ defines some of the same names
#          (std::logic_error's constructors and the like), so a static libstdc++ reads as a copy: a second C++
#          runtime all the same, under libc++'s name.
#          no-symtab: it keeps no defined local symbol (no .symtab, or strip -x left its globals alone; the linker's own
#          _DYNAMIC and the like aside), so a guard, always local, cannot be read. ELF has no
#          LC_FUNCTION_STARTS, so there is no no-hidden-code here.
#          Exit 0; 1 if FILE is not an ELF executable or shared object (a static archive or an object is not
#          one); 2 on a usage error; 4 if a reader or a marker list is missing, or a reader failed.
#          Seeded from llvm-22's build/check-images-linux.sh (d89b802), which consumes this in its place.
set -eu
SELF="$(cd "$(dirname "$0")" && pwd)"
. "$SELF/lib/host-archive.sh"
[ "$#" -eq 1 ] && [ -f "$1" ] || { echo "usage: elf-libcxx.sh FILE" >&2; exit 2; }
f="$1"
. "$SELF/lib/mach-nm.sh"
_nm_given="${NM:-}"; _ro_given="${READOBJ:-}"
NM="$(shipyard_mach_nm)"
# spec: scripts/lib/mach-nm.sh "beside an llvm- tool" -- READOBJ when set, else the llvm-readobj beside an llvm-nm,
#       else an installed clang22's, else the bare name
if [ -z "${READOBJ:-}" ]; then
  READOBJ=llvm-readobj
  case "$NM" in */llvm-*) [ -x "${NM%/*}/llvm-readobj" ] && READOBJ="${NM%/*}/llvm-readobj" ;; esac
  if [ "$READOBJ" = llvm-readobj ]; then
    for _d in clang22 clang22-cross; do
      _t="${SHIPYARD_MG_PREFIX:-/usr/local/mavergreen}/$_d/bin/llvm-readobj"
      [ -x "$_t" ] && { READOBJ="$_t"; break; }
    done
  fi
fi
# spec: scripts/elf-libcxx.sh "QUEUE 380" -- a release job need not have clang22 (a Go or C product's; clang-22's collect,
#       whose NM is an llvm-nm alone in a directory; a Mac's, whose nm has no llvm-readobj beside it): each reader not
#       given and not found is taken from shipyard's own pinned clang22, fetched at most once; a given one is never replaced
_cl=""
fetched() {
  [ -n "$_cl" ] && return 0
  _cl="$(sh "$SELF/fetch_clang22.sh" "$SELF/../components/clang22")" \
    || { echo "elf-libcxx: no $1 found, and fetch_clang22.sh could not fetch shipyard's clang22" >&2; exit 4; }
}
if [ -z "$_nm_given" ] && { ! command -v "$NM" >/dev/null 2>&1 || case "$NM" in *llvm-nm) false ;; *) true ;; esac; }; then
  fetched llvm-nm; NM="$_cl/bin/llvm-nm"
fi
if [ -z "$_ro_given" ] && ! command -v "$READOBJ" >/dev/null 2>&1; then
  fetched llvm-readobj; READOBJ="$_cl/bin/llvm-readobj"
fi
_tmp="${TMPDIR:-/tmp}"
t="$(mktemp -d "${_tmp%/}/elf-libcxx.XXXXXX")" || exit 4; trap 'rm -rf "$t"' EXIT  # template: 10.9 BSD mktemp requires one
: > "$t/err"
reader_died() { echo "elf-libcxx: $1 could not read $f" >&2; cat "$t/err" >&2; exit 4; }
for _r in "$NM" "$READOBJ"; do
  command -v "$_r" >/dev/null 2>&1 || reader_died "$_r (not found)"
done
for _d in libcxx-own-exports.txt libcxx-own-exports-inline.txt; do
  [ -s "$SELF/$_d" ] || { echo "elf-libcxx: $SELF/$_d is missing or empty" >&2; exit 4; }
done
_rc=0; h="$(shipyard_host_archive_elf "$f")" || _rc=$?
case "$_rc" in 0) ;; 1) exit 1 ;; *) reader_died "its ELF header" ;; esac
set -- $h
# spec: https://refspecs.linuxfoundation.org/elf/gabi4+/ch4.eheader.html "e_type" -- ET_EXEC (2), ET_DYN (3)
case "$3" in 2|3) ;; *) exit 1 ;; esac
a=""
for _c in x86_64 arm64 riscv64; do [ "$(shipyard_host_archive_machine "$_c")" = "$4" ] && a="$_c"; done
[ -n "$a" ] || a="machine$4"
"$READOBJ" --elf-output-style=GNU -d -S -W "$f" > "$t/re" 2>"$t/err" || reader_died "$READOBJ"
"$NM" -D "$f" > "$t/dyn" 2>"$t/err" || reader_died "$NM -D"
: > "$t/sym"
if grep -q '^ *\[ *[0-9]*\] \.symtab ' "$t/re"; then
  "$NM" "$f" > "$t/sym" 2>"$t/err" || reader_died "$NM"
fi
awk -v a="$a" -v own="$SELF/libcxx-own-exports.txt" -v inl="$SELF/libcxx-own-exports-inline.txt" '
  BEGIN { while ((getline x < own) > 0) if (x !~ /^#/) { sub(/^_/, "", x); mark[x] = 1 } close(own)
          while ((getline x < inl) > 0) if (x !~ /^#/) { sub(/^_/, "", x); delete mark[x] } close(inl) }
  FILENAME ~ /\/re$/ {
    if ($0 ~ /\((NEEDED|SONAME)\)/ && match($0, /\[.*\]$/)) {
      v = substr($0, RSTART + 1, RLENGTH - 2)
      if ($0 ~ /\(SONAME\)/) id = v; else { loads[++nl] = v; if (v ~ /^libc\+\+(abi)?\.so(\.[0-9]+)*$/) cxx = 1 } }
    next }
  { n = $NF; t = (NF >= 3) ? $(NF - 1) : $1; sub(/@.*/, "", n)
    # spec: scripts/elf-libcxx.sh "C library" -- an ELF C image imports the C library'"'"'s own __cxa_ functions (crtbegin'"'"'s
    #       __cxa_finalize, atexit'"'"'s __cxa_atexit, Rust'"'"'s __cxa_thread_atexit_impl), so only the others mark C++
    if (n ~ /St3__1/ || n == "__gxx_personality_v0" || (n ~ /^__cxa_/ && n !~ /^__cxa_(atexit|finalize|thread_atexit(_impl)?)$/)) cxx = 1
    # spec: scripts/elf-libcxx.sh "no-symtab" -- strip -x keeps .symtab with its globals alone: a guard is readable only
    #       where a defined local symbol is kept, the linker'"'"'s own (_DYNAMIC and the like) aside
    if (FILENAME ~ /\/sym$/ && t ~ /^[a-z]$/ && t != "w" && t != "v" && n !~ /^(_DYNAMIC|_GLOBAL_OFFSET_TABLE_|__GNU_EH_FRAME_HDR|_TLS_MODULE_BASE_|__dso_handle)$/) symtab = 1
    if (t == "U" || t == "w" || t == "v") next
    if (n ~ /^_ZGVZNSt3__116generic_categoryEvE/ || n == "_ZNSt3__116generic_categoryEv") guard = 1
    else if (n == "_ZSt17__throw_bad_allocv" || n == "_ZSt7nothrow") stateless = 1
    else if (n in mark) guard = 1
    if (FILENAME ~ /\/dyn$/ && n ~ /St3__1/ && t ~ /^[A-Z]$/ && t != "W" && t != "V" && !(n in seen)) { seen[n] = 1; nstd++ } }
  END {
    if (!cxx) exit
    printf "%s image %s %s %d %s\n", a, (id == "" ? "-" : id), (guard ? "guard" : stateless ? "stateless" : "no-guard"), nstd, (symtab ? "symtab" : "no-symtab")
    for (i = 1; i <= nl; i++) print a " loads " loads[i] }' "$t/re" "$t/dyn" "$t/sym"
