# platform: host-agnostic
#   usage: . scripts/lib/mach-nm.sh; NM="$(shipyard_mach_nm)"; LIPO="$(shipyard_mach_tool lipo)"
#          The Mach-O tool for one of nm, lipo, otool, ar, strip, strings or install-name-tool: its variable (NM,
#          LIPO, OTOOL, AR, STRIP, STRINGS, INSTALL_NAME_TOOL) when set; else the llvm- tool beside an llvm- tool
#          the caller chose as OTOOL, LIPO, NM or AR. Then on macOS, Apple's own name (for nm, an
#          installed clang22's llvm-nm first: the 10.9 CLT nm cannot read arm64 slices). Off macOS, an
#          installed clang22's (SHIPYARD_MG_PREFIX, default /usr/local/mavergreen), else the bare llvm-
#          name, never the host's: GNU ar and nm cannot read Mach-O, and GNU ar mangles Darwin archives
#          whose members share a name. shipyard_mach_nm is shipyard_mach_tool nm. SHIPYARD_MACH_HOST
#          replaces uname -s (test-only).
#          shipyard_mach_arch_name CPU SUB prints the arch Apple's lipo names for a cputype and cpusubtype
#          (capability bits masked off), or "CPU:SUB" for one it has no name for, which a caller still reads.
#          shipyard_mach_thin_arch FILE names a thin Mach-O from its own header; shipyard_mach_header_arch
#          names the first header row of `otool -h` (an archive's first member) read on stdin.
#          shipyard_fat_slices FILE DIR cuts each slice of a fat file (32- or 64-bit fat header) into DIR
#          and prints "<arch><TAB><path>" per slice, in header order. A header that is not fat, truncated,
#          holds no slice or more than 44, or a slice past the end of the file, prints nothing, names the
#          reason on stderr and returns 1.
# spec: claude-plugins/mavergreen/skills/mavergreen-conventions/SKILL.md "SDK pinning" -- slices are cut by
#       their fat header, never by lipo -thin's arch names: llvm-lipo has none for some (12:17, armv8m.main).
shipyard_mach_nm() { shipyard_mach_tool nm; }
# platform: Apple's spelling, from lipo -info on macOS 27; it prints "unknown" for the rest.
shipyard_mach_arch_name() {
  _an_s=$(( $2 & 16777215 ))
  case "$1:$_an_s" in
    7:3) echo i386 ;;
    16777223:3) echo x86_64 ;;
    16777223:8) echo x86_64h ;;
    12:5) echo armv4t ;;
    12:6) echo armv6 ;;
    12:9) echo armv7 ;;
    12:11) echo armv7s ;;
    12:12) echo armv7k ;;
    12:14) echo armv6m ;;
    12:15) echo armv7m ;;
    12:16) echo armv7em ;;
    12:17) echo armv8m.main ;;
    12:19) echo armv8.1m.main ;;
    16777228:0|16777228:1) echo arm64 ;;
    16777228:2) echo arm64e ;;
    16777228:3) echo arm64.x1 ;;
    33554444:0|33554444:1) echo arm64_32 ;;
    18:0) echo ppc ;;
    *) echo "$1:$_an_s" ;;
  esac
}
# platform: a Mach header's magic says its byte order: feedface/feedfacf big-endian, cefaedfe/cffaedfe little.
shipyard_mach_thin_arch() {
  _ta="$(od -An -tu1 -v -N12 "$1" 2>/dev/null | awk '
    { for (i = 1; i <= NF; i++) b[n++] = $i }
    function be(o) { return ((b[o] * 256 + b[o+1]) * 256 + b[o+2]) * 256 + b[o+3] }
    function le(o) { return ((b[o+3] * 256 + b[o+2]) * 256 + b[o+1]) * 256 + b[o] }
    END {
      if (n < 12) exit 1
      m = sprintf("%02x%02x%02x%02x", b[0], b[1], b[2], b[3])
      if (m == "feedface" || m == "feedfacf") printf "%.0f %.0f\n", be(4), be(8)
      else if (m == "cefaedfe" || m == "cffaedfe") printf "%.0f %.0f\n", le(4), le(8)
      else exit 1
    }')" || return 1
  shipyard_mach_arch_name ${_ta% *} ${_ta#* }
}
shipyard_mach_header_arch() {
  _ha="$(awk '$1 ~ /^0x(feedfac[ef]|cefaedfe|cffaedfe)$/ { print $2, $3; exit }')"
  [ -n "$_ha" ] || return 1
  shipyard_mach_arch_name ${_ha% *} ${_ha#* }
}
# platform: od -tu1 prints bytes, so every field is assembled big-endian in awk the same on Linux and 10.9;
#           dd's bs is the largest power of two (at most 64 KiB) dividing the slice's offset, so skip is exact.
shipyard_fat_slices() {
  _fs_f="$1"; _fs_d="$2"
  _fs_n="$(wc -c < "$_fs_f" 2>/dev/null | tr -d ' ')" || _fs_n=
  [ -n "$_fs_n" ] || { echo "shipyard_fat_slices: $_fs_f: cannot be read" >&2; return 1; }
  _fs_tab="$(od -An -tu1 -v -N$(( 8 + 44 * 32 )) "$_fs_f" 2>/dev/null | awk -v size="$_fs_n" '
    { for (i = 1; i <= NF; i++) b[n++] = $i }
    function be(o) { return ((b[o] * 256 + b[o+1]) * 256 + b[o+2]) * 256 + b[o+3] }
    function bad(why) { print why; exit 1 }
    END {
      if (n < 8) bad("truncated: " size " bytes is shorter than a fat header")
      m = be(0); w = (m == 3405691582) ? 20 : (m == 3405691583) ? 32 : 0
      if (!w) bad("not a fat file")
      k = be(4)
      if (k < 1 || k > 44) bad("nfat_arch " k " is not 1 to 44")
      if (8 + k * w > size) bad("truncated: " k " slices need a " 8 + k * w "-byte header, the file has " size " bytes")
      for (i = 0; i < k; i++) {
        o = 8 + i * w
        if (w == 20) { off = be(o + 8); len = be(o + 12) }
        else { off = be(o + 8) * 4294967296 + be(o + 12); len = be(o + 16) * 4294967296 + be(o + 20) }
        if (off + len > size) bad("slice " i " (" be(o) ":" be(o + 4) ") runs past the end: offset " off " size " len ", file " size " bytes")
        printf "%.0f %.0f %.0f %.0f\n", be(o), be(o + 4), off, len
      }
    }')" || { echo "shipyard_fat_slices: $_fs_f: $_fs_tab" >&2; return 1; }
  _fs_out=; _fs_i=0
  while read -r _fs_c _fs_s _fs_o _fs_l; do
    _fs_b=1
    while [ "$_fs_b" -lt 65536 ] && [ $(( _fs_o % (_fs_b * 2) )) -eq 0 ]; do _fs_b=$(( _fs_b * 2 )); done
    _fs_p="$_fs_d/slice.$_fs_i"
    dd if="$_fs_f" bs="$_fs_b" skip=$(( _fs_o / _fs_b )) count=$(( (_fs_l + _fs_b - 1) / _fs_b )) 2>/dev/null | head -c "$_fs_l" > "$_fs_p"
    [ "$(wc -c < "$_fs_p" | tr -d ' ')" = "$_fs_l" ] \
      || { echo "shipyard_fat_slices: $_fs_f: slice $_fs_i could not be cut ($_fs_l bytes at $_fs_o)" >&2; return 1; }
    _fs_out="$_fs_out$(shipyard_mach_arch_name "$_fs_c" "$_fs_s")	$_fs_p
"
    _fs_i=$(( _fs_i + 1 ))
  done <<EOF_FS
$_fs_tab
EOF_FS
  printf '%s' "$_fs_out"
}
shipyard_mach_tool() {
  case "$1" in
    # platform: guarded macOS-only call -- a name, not a call: Apple's tool runs only where uname -s is Darwin
    nm|lipo|otool|ar|strip|strings|install-name-tool) : ;;
    *) echo "shipyard_mach_tool: no Mach-O tool named '$1'" >&2; return 2 ;;
  esac
  _mt_n="$(printf '%s' "$1" | tr 'a-z-' 'A-Z_')"
  eval "_mt_v=\${$_mt_n:-}"
  _mt_a="$(printf '%s' "$1" | tr '-' '_')"
  if [ -n "$_mt_v" ]; then printf '%s\n' "$_mt_v"; return 0; fi
  for _mt_r in "${OTOOL:-}" "${LIPO:-}" "${NM:-}" "${AR:-}"; do
    case "$_mt_r" in
      */llvm-*) [ -x "${_mt_r%/*}/llvm-$1" ] && { printf '%s\n' "${_mt_r%/*}/llvm-$1"; return 0; } ;;
    esac
  done
  _mt_h=${SHIPYARD_MACH_HOST:-$(uname -s)}
  if [ "$_mt_h" != Darwin ] || [ "$1" = nm ]; then
    for _mt_d in clang22 clang22-cross; do
      _mt_t="${SHIPYARD_MG_PREFIX:-/usr/local/mavergreen}/$_mt_d/bin/llvm-$1"
      [ -x "$_mt_t" ] && { printf '%s\n' "$_mt_t"; return 0; }
    done
  fi
  if [ "$_mt_h" = Darwin ]; then printf '%s\n' "$_mt_a"; else printf 'llvm-%s\n' "$1"; fi
}
