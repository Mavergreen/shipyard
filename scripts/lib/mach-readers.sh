# platform: host-agnostic
#   usage: . scripts/lib/mach-readers.sh
#          shipyard_mach_readers_resolve: sets NM, OTOOL, LIPO and AR for shipyard_mach_interface, each on
#          its own: the caller's value (AR only when it is an llvm-ar, whose "xN" the interface runs: Apple's
#          ar refuses N, so another AR is ignored); else the llvm- tool beside an llvm- tool the caller set
#          as one of the four; else an installed clang22's or clang22-cross's (SHIPYARD_MG_PREFIX, default
#          /usr/local/mavergreen). Exports each it set, and leaves the names it could not resolve,
#          space-separated, in SHIPYARD_MACH_UNRESOLVED (empty when none).
#          shipyard_mach_readers_fetch SCRIPTS ERRFILE: gives each unresolved name the pinned clang22's
#          llvm- tool, fetched once with SCRIPTS/fetch_clang22.sh, whose stderr goes to ERRFILE; returns 1
#          when the fetch fails.
#          shipyard_mach_why ERRFILE: prints the reader's own complaint from a failed
#          shipyard_mach_interface's stderr, its first indented line, else its first line; for a failed
#          fetch, fetch_clang22.sh's die line (its last "fetch_clang22: " line), not a line it forwarded.

shipyard_mach_readers_resolve() {
  _mr_sib=""
  _mr_a="${AR:-}"
  case "${_mr_a##*/}" in *llvm-ar*) ;; *) AR="" ;; esac
  for _mr_v in "${OTOOL:-}" "${LIPO:-}" "${NM:-}" "${AR:-}"; do
    case "$_mr_v" in */llvm-*) _mr_sib="$_mr_sib ${_mr_v%/*}" ;; esac
  done
  SHIPYARD_MACH_UNRESOLVED=""
  for _mr_t in NM OTOOL LIPO AR; do
    eval "_mr_v=\${$_mr_t:-}"
    if [ -z "$_mr_v" ]; then
      _mr_l="llvm-$(printf '%s' "$_mr_t" | tr 'A-Z' 'a-z')"
      for _mr_d in $_mr_sib "${SHIPYARD_MG_PREFIX:-/usr/local/mavergreen}/clang22/bin" \
          "${SHIPYARD_MG_PREFIX:-/usr/local/mavergreen}/clang22-cross/bin"; do
        [ -x "$_mr_d/$_mr_l" ] && { _mr_v="$_mr_d/$_mr_l"; break; }
      done
    fi
    if [ -n "$_mr_v" ]; then eval "$_mr_t=\$_mr_v; export $_mr_t"; else SHIPYARD_MACH_UNRESOLVED="$SHIPYARD_MACH_UNRESOLVED $_mr_t"; fi
  done
  SHIPYARD_MACH_UNRESOLVED="${SHIPYARD_MACH_UNRESOLVED# }"
  [ -n "${AR:-}" ] || unset AR
}

shipyard_mach_readers_fetch() {
  [ -n "$SHIPYARD_MACH_UNRESOLVED" ] || return 0
  _mr_cl="$(sh "$1/fetch_clang22.sh" "$1/../components/clang22" 2> "$2")" || return 1
  for _mr_t in $SHIPYARD_MACH_UNRESOLVED; do
    eval "$_mr_t=\$_mr_cl/bin/llvm-$(printf '%s' "$_mr_t" | tr 'A-Z' 'a-z'); export $_mr_t"
  done
  SHIPYARD_MACH_UNRESOLVED=""
}

shipyard_mach_why() {
  _mr_w="$(sed -n '/^fetch_clang22: /h; ${x;s/^fetch_clang22: /&/p;}' "$1")"
  [ -n "$_mr_w" ] || _mr_w="$(sed -n '/^[ 	][ 	]*[^ 	]/{s/^[ 	]*//;p;q;}' "$1")"
  [ -n "$_mr_w" ] || _mr_w="$(sed -n '/[^ 	]/{s/^[ 	]*//;p;q;}' "$1")"
  printf '%s\n' "$_mr_w"
}
