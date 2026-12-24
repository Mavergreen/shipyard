# platform: host-agnostic
#   usage: . scripts/lib/host-archive.sh
#          shipyard_host_archive_parse NAME
#                                              NAME's basename SHORT-VERSION-OS-ARCH.EXT, OS one of linux, freebsd,
#                                              netbsd, openbsd or darwin, EXT tar.gz, tgz, tar.xz or tar.bz2 (SHORT
#                                              runs to the first hyphen before a digit), prints "SHORT VERSION OS
#                                              ARCH EXT", VERSION "-" when NAME has none; 1 for any other name
#          shipyard_host_archive_findings SHORT VERSION OS ARCH EXT EXPECTED REPO THIS
#                                              one line per way the name departs from the convention: EXPECTED the
#                                              release's version, REPO the repo scripts/product-names registers
#                                              SHORT to (none when it registers none), THIS the repo releasing it
#                                              (empty when unknown)
#          shipyard_host_archive_name SHORT VERSION OS ARCH
#                                              the archive's name, SHORT-VERSION-OS-ARCH.tar.gz, VERSION without a
#                                              leading v; 1, naming why on stderr, for a SHORT, VERSION, OS or ARCH
#                                              the convention refuses
#          shipyard_host_archive_machine ARCH  the ELF e_machine an ARCH program carries; 1 for an unknown ARCH
#          shipyard_host_archive_osabis OS     the ELF EI_OSABI values an OS program may carry, space-separated
#          shipyard_host_archive_elf FILE      FILE's ELF header as "CLASS OSABI TYPE MACHINE" (EI_CLASS, EI_OSABI,
#                                              e_type, e_machine, in the byte order EI_DATA names), read with od;
#                                              1 when FILE is not ELF, 2 when its header cannot be read
#          shipyard_host_archive_elf_detail FILE
#                                              an ELFCLASS64 FILE's program interpreter and notes, one line each:
#                                              "interp PATH" for its PT_INTERP, "note OWNER TYPE" for every note
#                                              in its PT_NOTE segments (an OWNER byte outside printable ASCII, or a
#                                              ',' or '/', which would read as another note, is ?), and "needed N"
#                                              for the N DT_NEEDED entries of its PT_DYNAMIC, when it has any;
#                                              nothing for an ELFCLASS32 FILE; 2 when they cannot be read
#          shipyard_host_archive_program PATH TYPE
#                                              0 when an ELF file of e_type TYPE at PATH (relative, %20-encoded or
#                                              not) is one of the archive's programs: an executable or shared
#                                              object under a bin/ or libexec/ directory, or any .so
#          shipyard_host_archive_program_finding OS ARCH PATH CLASS OSABI MACHINE INTERP NOTES
#                                              one line when that program does not fit an OS-ARCH archive: INTERP
#                                              its PT_INTERP or -, NOTES its notes as OWNER/TYPE, comma-separated,
#                                              or -
#          shipyard_host_archive_near_miss NAME
#                                              0 when NAME's basename looks like a host archive's (a tar
#                                              extension, an OS token in any case or with a release number, and
#                                              an arch token) but is not one: shipyard_host_archive_parse reads
#                                              no OS-ARCH from it, and it is no -macos- standalone archive
#          shipyard_host_archive_guest_arch OS ARCH
#                                              the arch scripts/guest.sh names OS-ARCH's row by (amd64 for a BSD's
#                                              x86_64); 1 for an ARCH the convention refuses
#          shipyard_host_archive_runner OS ARCH PIN
#                                              0 when an on-host row can run an OS-ARCH archive: a guest row PIN
#                                              (guest-images.pin) names, by shipyard_host_archive_guest_arch
# spec: claude-plugins/mavergreen/skills/mavergreen-conventions/SKILL.md "Host archives" -- the one
#       reading of a host archive's name, shared by check-artifact-conformance.sh and
#       gen-conventions-grandfathered.sh so the gate and its grandfather list cannot disagree.

shipyard_host_archive_parse() {
  _ha_n="${1##*/}"
  case "$_ha_n" in
    *.tar.gz) _ha_ext=tar.gz ;; *.tgz) _ha_ext=tgz ;; *.tar.xz) _ha_ext=tar.xz ;; *.tar.bz2) _ha_ext=tar.bz2 ;;
    *) return 1 ;;
  esac
  _ha_n="${_ha_n%."$_ha_ext"}"
  _ha_arch="${_ha_n##*-}"; _ha_rest="${_ha_n%-*}"
  [ "$_ha_rest" != "$_ha_n" ] || return 1
  _ha_os="${_ha_rest##*-}"; [ "$_ha_os" != "$_ha_rest" ] || return 1; _ha_rest="${_ha_rest%-*}"
  case "$_ha_os" in linux|freebsd|netbsd|openbsd|darwin) ;; *) return 1 ;; esac
  [ -n "$_ha_arch" ] && [ -n "$_ha_rest" ] || return 1
  _ha_short="$(printf '%s\n' "$_ha_rest" | sed 's/-[0-9].*//')"
  _ha_ver="${_ha_rest#"$_ha_short"}"; _ha_ver="${_ha_ver#-}"
  printf '%s %s %s %s %s\n' "$_ha_short" "${_ha_ver:--}" "$_ha_os" "$_ha_arch" "$_ha_ext"
}

shipyard_host_archive_findings() {
  _hf_s="$1"; _hf_v="$2"; _hf_os="$3"; _hf_a="$4"; _hf_e="$5"; _hf_x="$6"; _hf_r="$7"; _hf_t="$8"
  [ "$_hf_e" = tar.gz ] || echo "it is a .$_hf_e; a host archive is a .tar.gz"
  case "$_hf_os" in
    darwin) echo "darwin is not a host OS name: a Mac archive is the standalone $_hf_s-<version>-macos-<arch>.tar.gz" ;;
  esac
  case "$_hf_a" in
    x86_64|arm64|riscv64) ;;
    amd64) echo "spell the arch x86_64, not amd64" ;;
    aarch64) echo "spell the arch arm64, not aarch64" ;;
    *) echo "the arch is $_hf_a, not one of x86_64, arm64 or riscv64" ;;
  esac
  if [ "$_hf_v" = - ]; then echo "it carries no version, and the release is ${_hf_x#v}"
  elif [ "$_hf_v" != "$_hf_x" ] && [ "$_hf_v" != "${_hf_x#v}" ]; then echo "it carries version $_hf_v, and the release is ${_hf_x#v}"
  fi
  if [ "$_hf_r" = none ]; then
    echo "scripts/product-names registers no product $_hf_s"
  elif [ -n "$_hf_t" ] && [ "$_hf_r" != "$_hf_t" ]; then
    echo "scripts/product-names registers $_hf_s to $_hf_r, not $_hf_t"
  fi
  return 0
}

shipyard_host_archive_machine() {
  case "$1" in x86_64) echo 62 ;; arm64) echo 183 ;; riscv64) echo 243 ;; *) return 1 ;; esac
}

shipyard_host_archive_osabis() {
  # spec: https://refspecs.linuxfoundation.org/elf/gabi4+/ch4.eheader.html "EI_OSABI" -- 0 is
  #       ELFOSABI_NONE, which every toolchain writes unless told otherwise; clang22 and Recaulk's Linux
  #       programs carry 3 (ELFOSABI_GNU), FreeBSD's linker always writes 9.
  case "$1" in linux) echo "0 3" ;; freebsd) echo 9 ;; netbsd) echo "0 2" ;; openbsd) echo "0 12" ;; *) echo "" ;; esac
}

shipyard_host_archive_name() {
  # platform: the letters are spelled out, since [a-z] spans capitals in some shells' locales.
  case "$1" in ''|-*|*[!abcdefghijklmnopqrstuvwxyz0123456789-]*) echo "host-archive: '$1' is not a short name" >&2; return 1 ;; esac
  _hn_v="${2#v}"
  case "$_hn_v" in ''|.*|*[!A-Za-z0-9._+-]*) echo "host-archive: '$2' is not a version" >&2; return 1 ;; esac
  case "$3" in linux|freebsd|netbsd|openbsd) ;; *) echo "host-archive: the OS is linux, freebsd, netbsd or openbsd, not '$3'" >&2; return 1 ;; esac
  _hn_f="$(shipyard_host_archive_findings "$1" "$_hn_v" "$3" "$4" tar.gz "$_hn_v" "-" "")"
  [ -z "$_hn_f" ] || { printf 'host-archive: %s\n' "$_hn_f" >&2; return 1; }
  printf '%s-%s-%s-%s.tar.gz\n' "$1" "$_hn_v" "$3" "$4"
}

shipyard_host_archive_elf() {
  # platform: od alone reads the magic: OpenBSD's head has no -c (measured on 8.0)
  [ "$(od -An -tx1 -N 4 "$1" 2>/dev/null | tr -d ' \n')" = 7f454c46 ] || return 1
  # platform: od -tu1 prints one decimal per byte, so the header's fields are words of one line.
  set -- $(od -An -tu1 -N 20 "$1" | tr '\n' ' ')
  [ "$#" -eq 20 ] || return 2
  if [ "$6" = 2 ]; then printf '%s %s %s %s\n' "$5" "$8" $((${17} * 256 + ${18})) $((${19} * 256 + ${20}))
  else printf '%s %s %s %s\n' "$5" "$8" $((${18} * 256 + ${17})) $((${20} * 256 + ${19})); fi
}

# spec: claude-plugins/mavergreen/skills/mavergreen-conventions/SKILL.md "Host archives" -- SHORT < LISTING: true when
#       every entry is opt/mavergreen/SHORT, beneath it or one of its parents, and one is SHORT's own; prints the
#       first entry that is none of these.
shipyard_host_archive_layout() {
  awk -v t="opt/mavergreen/$1" '{ n = $0; sub(/^\.\//, "", n); sub(/\/$/, "", n)
    if (n == "" || n == "." || n == "opt" || n == "opt/mavergreen") next
    if (n == t || index(n, t "/") == 1) { ok = 1; next }
    print n; bad = 1; exit } END { exit !(ok && !bad) }'
}

shipyard_host_archive_program() {
  case "$2" in 2|3) ;; *) return 1 ;; esac
  case "/$1" in */bin/*|*/libexec/*|*.so) return 0 ;; *.so.*) ;; *) return 1 ;; esac
  _hp_v="${1##*.so.}"
  case "$_hp_v" in ''|*[!0123456789.]*) return 1 ;; esac
}

# spec: https://refspecs.linuxfoundation.org/elf/gabi4+/ch5.pheader.html "Program Header" -- PT_INTERP (3)
#       names the program interpreter and PT_NOTE (4) holds notes: a namesz, descsz and type word each, then
#       the owner's name and the descriptor, each padded to 4 bytes. Read with od and awk alone, so the writer
#       and the facts read a program the same way on 10.9, a modern Mac and Linux.
shipyard_host_archive_elf_detail() {
  _hd_f="$1"
  _hd_h="$(od -An -v -tu1 -N 64 "$_hd_f" 2>/dev/null | tr '\n' ' ')"
  # platform: one awk reads a little- or big-endian word of N bytes from field S; the fields are the bytes.
  _hd_w='function w(s, n,   v, i) { v = 0; for (i = 0; i < n; i++) v = v * 256 + (le ? $(s + n - 1 - i) : $(s + i)); return v }'
  _hd_t="$(printf '%s\n' "$_hd_h" | LC_ALL=C awk "$_hd_w"'
    NF != 64 { print "bad"; exit } $5 != 2 { print "none"; exit }
    { le = ($6 == 1); print le, w(33, 8), w(55, 2), w(57, 2) }')"
  case "$_hd_t" in bad|'') return 2 ;; none) return 0 ;; esac
  set -- $_hd_t; _hd_le="$1"; _hd_n=$(($3 * $4))
  [ "$_hd_n" -le 65536 ] || return 2
  [ "$_hd_n" -gt 0 ] || return 0
  _hd_s="$(od -An -v -tu1 -j "$2" -N "$_hd_n" "$_hd_f" 2>/dev/null | tr '\n' ' ' \
    | LC_ALL=C awk -v le="$_hd_le" -v ent="$3" -v num="$4" "$_hd_w"'
      NF != ent * num { print "bad"; exit }
      { for (i = 0; i < num; i++) { b = i * ent; t = w(b + 1, 4); if (t == 2 || t == 3 || t == 4) print t, w(b + 9, 8), w(b + 33, 8) } }')"
  case "$_hd_s" in *bad*) return 2 ;; esac
  printf '%s\n' "$_hd_s" | while read -r _hd_y _hd_o _hd_z; do
    [ -n "$_hd_y" ] || continue
    [ "$_hd_z" -le 65536 ] || { echo bad; continue; }
    [ "$_hd_z" -gt 0 ] || continue
    od -An -v -tu1 -j "$_hd_o" -N "$_hd_z" "$_hd_f" 2>/dev/null | tr '\n' ' ' \
      | LC_ALL=C awk -v le="$_hd_le" -v typ="$_hd_y" -v sz="$_hd_z" "$_hd_w"'
        function str(s, n, own,   r, i, c) { r = ""; for (i = 0; i < n; i++) { c = $(s + i); if (c == 0) break
          r = r ((c > 32 && c < 127 && !(own && (c == 44 || c == 47))) ? sprintf("%c", c) : "?") } return r }
        NF != sz { print "bad"; exit }
        typ == 3 { print "interp " str(1, NF, 0); exit }
        typ == 2 { k = 0; for (p = 1; p + 15 <= NF; p += 16) { g = w(p, 8); if (g == 0) break; if (g == 1) k++ }
          if (k > 0) print "needed " k; exit }
        { p = 1; while (p + 12 <= NF + 1) { ns = w(p, 4); ds = w(p + 4, 4); t = w(p + 8, 4)
            if (p + 12 + ns > NF + 1) { print "bad"; exit }
            o = str(p + 12, ns, 1); print "note " (o == "" ? "-" : o) " " t
            p += 12 + int((ns + 3) / 4) * 4 + int((ds + 3) / 4) * 4 } }'
  done | {
    _hd_out="$(cat)"
    case "$_hd_out" in *bad*) exit 2 ;; esac
    [ -z "$_hd_out" ] || printf '%s\n' "$_hd_out"
  }
}

# spec: claude-plugins/mavergreen/skills/mavergreen-conventions/SKILL.md "Host archives" -- what tells a
#       program's OS, measured on FreeBSD 15.2, NetBSD 11.1 and OpenBSD 8.0 guests: NetBSD's and OpenBSD's
#       kernels refuse a program without their own ABI note (owner NetBSD or OpenBSD, type 1) whatever its
#       EI_OSABI, and Go's linker writes it; FreeBSD's runs one with EI_OSABI 9 and no note. Linux's kernel
#       refuses nothing by note, and Go's and musl's static programs carry no GNU ABI tag (GNU, type 1;
#       type 3 is a build id, which BSD programs carry too), so a Linux program is one with no BSD's note.
_shipyard_ha_interp_ok() {  # OS INTERP
  case "$1:$2" in
    *:-) return 0 ;;
    freebsd:/libexec/ld-elf.so.1|netbsd:/usr/libexec/ld.elf_so|openbsd:/usr/libexec/ld.so) return 0 ;;
    linux:/lib/*|linux:/lib64/*) ;;
    *) return 1 ;;
  esac
  # platform: a case pattern's * matches /, so the loader's own name is matched apart from its directory
  case "${2%/*}:${2##*/}" in
    /lib:ld-linux*.so.*|/lib64:ld-linux*.so.*|/lib:ld-musl-*.so.1) return 0 ;;
  esac
  return 1
}
shipyard_host_archive_program_finding() {
  _hp_m="$(shipyard_host_archive_machine "$2")" || return 0
  _hp_a="$(shipyard_host_archive_osabis "$1")"; [ -n "$_hp_a" ] || return 0
  _hp_i="${7:--}"; _hp_n=",${8:--},"
  case " $_hp_a " in *" $5 "*) _hp_ok=yes ;; *) _hp_ok=no ;; esac
  case "$_hp_a" in *" "*) _hp_one="one of $_hp_a" ;; *) _hp_one="$_hp_a" ;; esac
  _hp_w=""
  [ "$4" = 2 ] && [ "$6" = "$_hp_m" ] && [ "$_hp_ok" = yes ] \
    || _hp_w="is ELF class $4, OSABI $5, machine $6; a $1-$2 program is class 2 (ELFCLASS64), OSABI $_hp_one, machine $_hp_m"
  _shipyard_ha_interp_ok "$1" "$_hp_i" || _hp_w="${_hp_w:+$_hp_w; }has the interpreter $_hp_i, not $1's"
  case "$1" in
    netbsd) case "$_hp_n" in *,NetBSD/1,*) ;; *) _hp_w="${_hp_w:+$_hp_w; }carries no NetBSD ABI note (owner NetBSD, type 1), without which NetBSD's kernel refuses it" ;; esac ;;
    openbsd) case "$_hp_n" in *,OpenBSD/1,*) ;; *) _hp_w="${_hp_w:+$_hp_w; }carries no OpenBSD ABI note (owner OpenBSD, type 1), without which OpenBSD's kernel refuses it" ;; esac ;;
  esac
  for _hp_o in FreeBSD NetBSD OpenBSD; do
    [ "$_hp_o" != "$(printf '%s' "$1" | sed 's/bsd$/BSD/; s/^free/Free/; s/^net/Net/; s/^open/Open/')" ] || continue
    case "$_hp_n" in *",$_hp_o/"*) _hp_w="${_hp_w:+$_hp_w; }carries $_hp_o's note, so it is $_hp_o's program, not $1's" ;; esac
  done
  [ -z "$_hp_w" ] || echo "$3 $_hp_w"
}

shipyard_host_archive_near_miss() {
  _nm_n="${1##*/}"
  case "$_nm_n" in *.tar.gz|*.tgz|*.tar.xz|*.tar.bz2) ;; *) return 1 ;; esac
  case "$_nm_n" in *-macos-x86_64.tar.gz|*-macos-arm64.tar.gz|*-macos-universal.tar.gz) return 1 ;; esac
  shipyard_host_archive_parse "$_nm_n" >/dev/null && return 1
  # platform: the letters are spelled out, since [A-Z] spans lower case in some shells' locales.
  _nm_l="$(printf '%s\n' "$_nm_n" | tr 'ABCDEFGHIJKLMNOPQRSTUVWXYZ' 'abcdefghijklmnopqrstuvwxyz')"
  _nm_l="${_nm_l%.tar.gz}"; _nm_l="${_nm_l%.tgz}"; _nm_l="${_nm_l%.tar.xz}"; _nm_l="${_nm_l%.tar.bz2}"
  printf '%s\n' "$_nm_l" | grep -Eq '(^|[-_.])(linux|freebsd|netbsd|openbsd)[0-9.]*([-_.]|$)' || return 1
  printf '%s\n' "$_nm_l" | grep -Eq '(^|[-_.])(x86_64|x86-64|amd64|arm64|aarch64|riscv64)([-_.]|$)'
}

shipyard_host_archive_guest_arch() {
  case "$1:$2" in
    linux:x86_64|linux:arm64|linux:riscv64) echo "$2" ;;
    freebsd:x86_64|netbsd:x86_64|openbsd:x86_64) echo amd64 ;;
    freebsd:arm64|netbsd:arm64|openbsd:arm64|freebsd:riscv64|netbsd:riscv64|openbsd:riscv64) echo "$2" ;;
    *) return 1 ;;
  esac
}

shipyard_host_archive_runner() {
  _hr_g="$(shipyard_host_archive_guest_arch "$1" "$2")" || return 1
  awk -v o="$1" -v a="$_hr_g" '$1 == o && $2 == a { f = 1 } END { exit !f }' "$3" 2>/dev/null
}
