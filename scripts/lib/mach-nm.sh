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
#          holds no slice or more than 44, or a slice that is empty, overlaps the header or another slice, or
#          runs past the end of the file, prints nothing, names the
#          reason on stderr and returns 1.
# spec: claude-plugins/mavergreen/skills/mavergreen-conventions/SKILL.md "SDK pinning" -- slices are cut by
#       their fat header, never by lipo -thin's arch names: llvm-lipo has none for some (12:17, armv8m.main).
shipyard_mach_nm() { shipyard_mach_tool nm; }
# platform: Apple's names: cctools-1035.1.102 libstuff/arch.c, first match in arch_flags (get_arch_name_if_known),
#       as 10.9's lipo prints them (armv7f, ppc970, pentium, pentpro not i686, armv8m.base); where macOS 27's
#       lipo -info names a pair, its name (arm64.x1, arm64e.x1, arm64 not arm64v8 for 16777228:1). A pair
#       neither names (12:13) prints CPU:SUB.
shipyard_mach_arch_name() {
  _an_s=$(( $2 & 16777215 ))
  case "$1:$_an_s" in
    7:3) echo i386 ;;
    7:4) echo i486 ;;
    7:132) echo i486SX ;;
    7:5) echo pentium ;;
    7:22) echo pentpro ;;
    7:54) echo pentIIm3 ;;
    7:86) echo pentIIm5 ;;
    7:10) echo pentium4 ;;
    16777223:3) echo x86_64 ;;
    16777223:8) echo x86_64h ;;
    12:0) echo arm ;;
    12:5) echo armv4t ;;
    12:6) echo armv6 ;;
    12:7) echo armv5 ;;
    12:8) echo xscale ;;
    12:9) echo armv7 ;;
    12:10) echo armv7f ;;
    12:11) echo armv7s ;;
    12:12) echo armv7k ;;
    12:14) echo armv6m ;;
    12:15) echo armv7m ;;
    12:16) echo armv7em ;;
    12:17) echo armv8m.main ;;
    12:18) echo armv8m.base ;;
    12:19) echo armv8.1m.main ;;
    16777228:0|16777228:1) echo arm64 ;;
    16777228:2) echo arm64e ;;
    16777228:3) echo arm64.x1 ;;
    16777228:12) echo arm64e.x1 ;;
    33554444:0|33554444:1) echo arm64_32 ;;
    18:0) echo ppc ;;
    18:1) echo ppc601 ;;
    18:3) echo ppc603 ;;
    18:4) echo ppc603e ;;
    18:5) echo ppc603ev ;;
    18:6) echo ppc604 ;;
    18:7) echo ppc604e ;;
    18:9) echo ppc750 ;;
    18:10) echo ppc7400 ;;
    18:11) echo ppc7450 ;;
    18:100) echo ppc970 ;;
    16777234:0) echo ppc64 ;;
    16777234:100) echo ppc970-64 ;;
    6:1) echo m68k ;;
    6:2) echo m68040 ;;
    6:3) echo m68030 ;;
    11:0) echo hppa ;;
    11:1) echo hppa7100LC ;;
    13:0) echo m88k ;;
    14:0) echo sparc ;;
    15:0) echo i860 ;;
    255:1) echo veo1 ;;
    255:2) echo veo ;;
    255:3) echo veo3 ;;
    255:4) echo veo4 ;;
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
#           a slice is cut by dd in two parts: up to the next 64 KiB boundary at the largest power of two
#           dividing both its offset and that length, then the rest at bs=65536. A whole slice at bs=4 (a fat
#           archive's 2^2 alignment) took 56 s per 100 MiB on 10.9, and 10.9's tail -c +N took 19 s.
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
        nm = "slice " i " (" be(o) ":" be(o + 4) ")"
        if (len == 0) bad(nm " is empty")
        if (off < 8 + k * w) bad(nm " overlaps the fat header: offset " off ", header " 8 + k * w " bytes")
        if (off + len > size) bad(nm " runs past the end: offset " off " size " len ", file " size " bytes")
        for (j = 0; j < i; j++) if (off < so[j] + sl[j] && so[j] < off + len) bad(nm " overlaps slice " j)
        so[i] = off; sl[i] = len
        line[i] = sprintf("%.0f %.0f %.0f %.0f", be(o), be(o + 4), off, len)
      }
      for (i = 0; i < k; i++) print line[i]
    }')" || { echo "shipyard_fat_slices: $_fs_f: $_fs_tab" >&2; return 1; }
  _fs_out=; _fs_i=0
  while read -r _fs_c _fs_s _fs_o _fs_l; do
    _fs_p="$_fs_d/slice.$_fs_i"; : > "$_fs_p"
    _fs_h=$(( (65536 - _fs_o % 65536) % 65536 )); [ "$_fs_h" -le "$_fs_l" ] || _fs_h="$_fs_l"
    if [ "$_fs_h" -gt 0 ]; then
      _fs_b=1
      while [ "$_fs_b" -lt 65536 ] && [ $(( _fs_o % (_fs_b * 2) )) -eq 0 ] && [ $(( _fs_h % (_fs_b * 2) )) -eq 0 ]; do _fs_b=$(( _fs_b * 2 )); done
      dd if="$_fs_f" bs="$_fs_b" skip=$(( _fs_o / _fs_b )) count=$(( _fs_h / _fs_b )) 2>/dev/null >> "$_fs_p"
    fi
    _fs_r=$(( _fs_l - _fs_h ))
    if [ "$_fs_r" -gt 0 ]; then
      dd if="$_fs_f" bs=65536 skip=$(( (_fs_o + _fs_h) / 65536 )) count=$(( (_fs_r + 65535) / 65536 )) 2>/dev/null | head -c "$_fs_r" >> "$_fs_p"
    fi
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
