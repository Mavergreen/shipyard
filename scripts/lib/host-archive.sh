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
#          shipyard_host_archive_machine ARCH  the ELF e_machine an ARCH program carries; 1 for an unknown ARCH
#          shipyard_host_archive_osabis OS     the ELF EI_OSABI values an OS program may carry, space-separated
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
