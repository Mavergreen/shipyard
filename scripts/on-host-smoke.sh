#!/bin/sh
# platform: host-agnostic -- runs on the host an archive is for: Linux (glibc or musl), FreeBSD, NetBSD or OpenBSD,
#   in shipyard's guest action or on a developer's own box of that OS and arch
#   usage: on-host-smoke.sh --sums FILE ARCHIVE -- COMMAND [ARG...]
#          Proves a host archive runs on its host before it publishes. ARCHIVE is SHORT-VERSION-OS-ARCH.tar.gz
#          (scripts/lib/host-archive.sh); FILE lists its SHA-256 as sha256sum writes it ("HASH  NAME" or
#          "HASH *NAME"). In order, each failure naming itself, exit 1:
#            1. this host is OS-ARCH (uname -s, and uname -m, or uname -p where -m names a board, as NetBSD's evbarm);
#            2. the archive is the one FILE lists, by SHA-256;
#            3. it unpacks at /opt/mavergreen/SHORT: in a guest (GUEST_OS set) or under CI (CI set) replacing what
#               is there; anywhere else only where nothing is, and removed again on exit;
#            3a. when its mavergreen.plist has a requires key (read as text, so an archive that requires
#               nothing needs no stevedore and no network), every product it requires, and theirs, each once,
#               is laid down beside it at /opt/mavergreen/REQ (a program may reach a require's libraries there
#               through its RUNPATH), by the same rules as step 3: REQ's repo's latest release (product-name.sh,
#               shipyard_latest_tag), its OS-ARCH archive fetched by fetch_product_tar.sh and verified against
#               that release's SHA256SUMS, whose manifest version must meet the highest floor any product laid
#               down names for it. Only on linux-x86_64, the one host fetch_stevedore.sh serves; a provisioned
#               require (scripts/product-provisioners, or an SDK product) is not supported. A require that
#               cannot be resolved, fetched, verified or met fails the smoke;
#            4. every program (an ELF executable or shared object under bin/ or libexec/, or any .so) resolves
#               its libraries on this host: one with no interpreter and no DT_NEEDED that is not a shared object
#               by name (.so, or .so.<digits and dots>) is static and passes, static PIE (e_type DYN, as OpenBSD's
#               cc -static writes) included, and a shared object by any other name that needs a library (a .node
#               addon) is checked as one; an executable's interpreter must exist; then, by OS, measured on each:
#                 linux    INTERP --list FILE (glibc's and musl's loader exit 127 for a missing library);
#                          a shared object through the loader of the archive's first executable, else the host's
#                 openbsd  ldd FILE (exits 1 for a missing library)
#                 netbsd   LD_TRACE_LOADED_OBJECTS=1 FILE for an executable (exits 1 for one); dlopen for a
#                          shared object
#                 freebsd  ldd -f '%p\n' FILE, each path tested with test -e (rtld prints "not found" in place of
#                          a path, and exits 0 either way), less the [vdso] line it adds whatever the format; dlopen
#                          for a shared object
#               dlopen is a probe compiled with the host's cc, opening FILE with RTLD_LAZY;
#            5. COMMAND exits 0.
#          Exit 0 when all pass, 1 when one fails, 64 on a usage error. ON_HOST_SMOKE_ROOT, for tests, puts
#          /opt under another directory.
# spec: claude-plugins/mavergreen/skills/mavergreen-conventions/SKILL.md "Host archives"
set -eu
SELF="$(cd "$(dirname "$0")" && pwd)"
. "$SELF/lib/host-archive.sh"
usage() { echo "usage: on-host-smoke.sh --sums FILE ARCHIVE -- COMMAND [ARG...]" >&2; exit 64; }
die() { echo "on-host-smoke: $*" >&2; exit 1; }
SUMS=
[ "${1:-}" = --sums ] && [ $# -ge 2 ] || usage
SUMS="$2"; shift 2
[ $# -ge 3 ] && [ "$2" = -- ] || usage
ARCHIVE="$1"; shift 2
[ -f "$ARCHIVE" ] || die "no archive $ARCHIVE"
[ -f "$SUMS" ] || die "no sums file $SUMS"
name="${ARCHIVE##*/}"
parsed="$(shipyard_host_archive_parse "$name")" || die "$name is not named SHORT-VERSION-OS-ARCH.tar.gz"
read -r short ver os arch ext <<EOF
$parsed
EOF
[ "$ext" = tar.gz ] || die "$name is a .$ext; a host archive is a .tar.gz"
# spec: scripts/lib/host-archive.sh -- the short, version, OS and arch the convention accepts, so a short
#       never names a path outside /opt/mavergreen
shipyard_host_archive_name "$short" "$ver" "$os" "$arch" > /dev/null 2>&1 \
  || die "$name: $(shipyard_host_archive_name "$short" "$ver" "$os" "$arch" 2>&1 > /dev/null)"

hs="$(uname -s | tr 'ABCDEFGHIJKLMNOPQRSTUVWXYZ' 'abcdefghijklmnopqrstuvwxyz')"
hm="$(uname -m)"
case "$hm" in x86_64|amd64|aarch64|arm64|riscv64) ;; *) hm="$(uname -p)" ;; esac
case "$hm" in x86_64|amd64) hm=x86_64 ;; aarch64|arm64) hm=arm64 ;; esac
[ "$hs-$hm" = "$os-$arch" ] || die "$name is for $os-$arch, and this host is $hs-$hm (uname -s $(uname -s), -m $(uname -m))"

want="$(awk -v n="$name" '{ f = $2; sub(/^\*/, "", f); sub(/.*\//, "", f) } f == n { print $1; exit }' "$SUMS")"
[ -n "$want" ] || die "$SUMS does not list $name"
if command -v sha256sum > /dev/null 2>&1; then got="$(sha256sum "$ARCHIVE" | awk '{ print $1 }')"
elif command -v sha256 > /dev/null 2>&1; then got="$(sha256 -q "$ARCHIVE")"
elif command -v shasum > /dev/null 2>&1; then got="$(shasum -a 256 "$ARCHIVE" | awk '{ print $1 }')"
elif command -v openssl > /dev/null 2>&1; then got="$(openssl dgst -sha256 "$ARCHIVE" | awk '{ print $NF }')"
else die "this host has no sha256sum, sha256, shasum or openssl to check $name with"; fi
[ "$got" = "$want" ] || die "$name has SHA-256 $got, and $SUMS lists $want"

R="${ON_HOST_SMOKE_ROOT:-}"
P="$R/opt/mavergreen/$short"
work="$(mktemp -d "${TMPDIR:-/tmp}/on-host-smoke.XXXXXX")" || die "cannot make a temporary directory"
own=""
cleanup() {
  if [ -n "$own" ]; then
    rm -rf "$P"
    [ ! -f "$work/laid" ] || while IFS= read -r l; do rm -rf "$R/opt/mavergreen/$l"; done < "$work/laid"
  fi
  rm -rf "$work"
}
trap cleanup EXIT
trap 'exit 129' HUP; trap 'exit 130' INT; trap 'exit 143' TERM
tar -xzf "$ARCHIVE" -C "$work" || die "cannot unpack $name"
[ -d "$work/opt/mavergreen/$short" ] || die "$name holds nothing at opt/mavergreen/$short/"
if [ -n "${GUEST_OS:-}" ] || [ -n "${CI:-}" ]; then
  rm -rf "$P"
elif [ -e "$P" ] || [ -L "$P" ]; then
  die "$P exists: outside a guest or CI this installs only where nothing is, so it never replaces a product you use; move it aside, or run in shipyard's guest (scripts/guest.sh)"
fi
mkdir -p "$R/opt/mavergreen" 2> /dev/null || die "cannot make $R/opt/mavergreen: run as a user who may, or in shipyard's guest"
own=yes
mv "$work/opt/mavergreen/$short" "$P" || die "cannot move $short's tree to $P"
echo "on-host-smoke: $name at $P, on $hs-$hm" >&2

# spec: tests/on-host-smoke-test.sh (QUEUE 377) -- a program may reach a require's libraries beside its prefix
#       (llvm22's RUNPATH names ../../../libcxx22), so step 3a lays the requires down before step 4
: > "$work/laid"; mkdir -p "$work/ver"
if [ -f "$P/mavergreen.plist" ] && grep -q '<key>requires</key>' "$P/mavergreen.plist"; then
  # platform: fetch_stevedore.sh serves Linux only as x86_64 (and Darwin), so a guest of another OS or arch
  #           has no stevedore to read the requires with
  [ "$os-$arch" = linux-x86_64 ] \
    || die "$short requires other products, and on-host-smoke lays requires down only on linux-x86_64, the one host fetch_stevedore.sh serves; this archive is for $os-$arch"
  . "$SELF/lib/requires.sh"; . "$SELF/lib/vercmp.sh"; . "$SELF/mavericks_fetch.sh"; . "$SELF/sdk-pins.sh"
  STEVEDORE="$(sh "$SELF/fetch_stevedore.sh")" || die "cannot fetch stevedore to read $short's requires with"
  provisioned() {  # $1 = short: 0 when install-products.sh would provision it rather than install a release
    _prc=0; sh "$SELF/product-name.sh" provisioner "$1" > /dev/null 2>&1 || _prc=$?
    case "$_prc" in 0) return 0 ;; 1) ;; *) die "the registry cannot look up the provisioner of $1" ;; esac
    for _a in x86_64 arm64; do
      _pin="$(shipyard_sdk_pin "$_a")" || continue
      _sv="${_pin##* }"; _sv="${_sv#MacOSX}"; _sv="${_sv%.sdk}"
      [ "$(shipyard_sdk_short "$_sv")" != "$1" ] && [ "sdk$(printf '%s' "$_sv" | tr -d .)" != "$1" ] || return 0
    done
    return 1
  }
  meets() {  # $1 = short, $2 = its version, $3 = floor, $4 = who requires it, $5 = its tag
    [ -n "$3" ] || return 0
    _c="$(mavergreen_vercmp "$2" "$3")" || die "$1: cannot order version $2 against $3"
    [ "$_c" -ge 0 ] || die "$1>=$3 (required by $4) cannot be met: the latest release of $1 is $5, version $2"
  }
  printf '%s %s\n' "$P" "$short" > "$work/queue"; qn=1; qi=0
  while [ "$qi" -lt "$qn" ]; do
    qi=$((qi + 1)); read -r qp qs <<EOF
$(sed -n "${qi}p" "$work/queue")
EOF
    mavergreen_requires "$STEVEDORE" "$qp/mavergreen.plist" "$work/rqerr" > "$work/rq" || die "$qs$(cat "$work/rqerr")"
    while IFS= read -r r; do
      rs="${r%%>=*}"; rf=""; case "$r" in *'>='*) rf="${r#*>=}" ;; esac
      [ "$rs" != "$short" ] || continue
      # spec: tests/on-host-smoke-test.sh -- every product's floor is checked against the one release laid
      #       down, so the highest wins, as install-products.sh's resolve does
      if grep -qx "$rs" "$work/laid"; then
        read -r v tag < "$work/ver/$rs"; meets "$rs" "$v" "$rf" "$qs" "$tag"; continue
      fi
      ! provisioned "$rs" || die "$rs (required by $qs): provisioned require not supported in on-host-smoke (install-products.sh provisions it; there is no archive to lay down)"
      repo="$(sh "$SELF/product-name.sh" repo "$rs")" || die "$rs (required by $qs) is not a registered product"
      tag="$(shipyard_latest_tag "$repo")" || die "$rs (required by $qs): no latest release of Mavergreen/$repo"
      sh "$SELF/fetch_product_tar.sh" --platform "$os-$arch" "$rs" "$tag" "$work/req/$rs" >&2 \
        || die "cannot fetch and verify $rs $tag's $os-$arch archive (required by $qs)"
      rm -f "$work/req/$rs/.mavergreen-archive-sha256" "$work/req/$rs/.mavergreen-tree-verified"
      v="$("$STEVEDORE" plist get "$work/req/$rs/mavergreen.plist" version 2> /dev/null)" \
        || die "$rs $tag's archive has no mavergreen.plist version (required by $qs)"
      meets "$rs" "$v" "$rf" "$qs" "$tag"
      D="$R/opt/mavergreen/$rs"
      if [ -n "${GUEST_OS:-}" ] || [ -n "${CI:-}" ]; then rm -rf "$D"
      elif [ -e "$D" ] || [ -L "$D" ]; then die "$D exists, and $short requires $rs: outside a guest or CI this installs only where nothing is"
      fi
      mv "$work/req/$rs" "$D" || die "cannot move $rs's tree to $D"
      echo "$rs" >> "$work/laid"; printf '%s %s\n' "$v" "$tag" > "$work/ver/$rs"
      echo "on-host-smoke: $rs $tag at $D (required by $qs)" >&2
      printf '%s %s\n' "$D" "$rs" >> "$work/queue"; qn=$((qn + 1))
    done < "$work/rq"
  done
fi

probe=""
mkprobe() {  # the dlopen probe, built once with this host's cc; run outside a redirection, so its die is seen
  [ -z "$probe" ] || return 0
  command -v cc > /dev/null 2>&1 || die "this host has no cc to build the dlopen probe that checks a shared object"
  printf '%s\n' '#include <dlfcn.h>' '#include <stdio.h>' \
    'int main(int c, char **v) { if (!dlopen(v[1], RTLD_LAZY)) { fprintf(stderr, "%s\n", dlerror()); return 1; } return 0; }' > "$work/dl.c"
  cc -o "$work/dl" "$work/dl.c" 2> "$work/cc.err" || cc -o "$work/dl" "$work/dl.c" -ldl 2> "$work/cc.err" \
    || die "cannot build the dlopen probe: $(cat "$work/cc.err")"
  probe="$work/dl"
}
(cd "$P" && find . -type f) | sed 's|^\./||' | LC_ALL=C sort > "$work/files"
: > "$work/progs"
while IFS= read -r f; do
  rc=0; h="$(shipyard_host_archive_elf "$P/$f")" || rc=$?
  case "$rc" in 0) ;; 1) continue ;; *) die "cannot read the ELF header of $P/$f" ;; esac
  read -r _cls _abi typ _mch <<EOF
$h
EOF
  shipyard_host_archive_program "$f" "$typ" || continue
  d="$(shipyard_host_archive_elf_detail "$P/$f")" || die "cannot read the program headers of $P/$f"
  i="$(printf '%s\n' "$d" | sed -n 's/^interp //p' | head -1)"
  k="$(printf '%s\n' "$d" | sed -n 's/^needed //p' | head -1)"
  printf '%s\t%s\t%s\t%s\n' "$typ" "${i:--}" "${k:-0}" "$f" >> "$work/progs"
done < "$work/files"
[ -s "$work/progs" ] || die "$name carries no program to run"
loader="$(awk -F '\t' '$2 != "-" { print $2; exit }' "$work/progs")"
if [ -z "$loader" ] && [ "$os" = linux ]; then
  for l in /lib64/ld-linux-*.so.2 /lib/ld-linux-*.so.1 /lib/ld-musl-*.so.1; do [ -e "$l" ] && { loader="$l"; break; }; done
fi
n=0; bad=0
while IFS="$(printf '\t')" read -r typ interp needed f; do
  F="$P/$f"
  lib=""
  case "/$f" in *.so) lib=yes ;; *.so.*) case "${f##*.so.}" in ''|*[!0123456789.]*) ;; *) lib=yes ;; esac ;; esac
  if [ "$interp" = - ] && [ "$needed" = 0 ] && { [ "$typ" = 2 ] || [ -z "$lib" ]; }; then echo "on-host-smoke: $f is static" >&2; continue; fi
  n=$((n + 1)); ok=yes
  if [ "$interp" != - ] && ! test -e "$interp"; then
    echo "on-host-smoke: $f needs the interpreter $interp, which this host lacks" >&2; bad=$((bad + 1)); continue
  fi
  case "$os:$interp" in
    linux:-) [ -n "$loader" ] && "$loader" --list "$F" > "$work/out" 2>&1 || ok=no ;;
    linux:*) "$interp" --list "$F" > "$work/out" 2>&1 || ok=no ;;
    openbsd:*) ldd "$F" > "$work/out" 2>&1 || ok=no ;;
    netbsd:-|freebsd:-) mkprobe; "$probe" "$F" > "$work/out" 2>&1 || ok=no ;;
    netbsd:*) LD_TRACE_LOADED_OBJECTS=1 "$F" < /dev/null > "$work/out" 2>&1 || ok=no ;;
    freebsd:*)
      ldd -f '%p\n' "$F" > "$work/out" 2>&1 || ok=no
      # platform: FreeBSD's rtld adds "\t[vdso] (ADDRESS)" whatever the format (measured on 15.2)
      while IFS= read -r p; do
        case "$p" in "$(printf '\t')[vdso]"*) continue ;; esac
        test -e "$p" || ok=no
      done < "$work/out" ;;
  esac
  [ "$ok" = yes ] || { echo "on-host-smoke: $f does not resolve its libraries on $os-$arch:" >&2; sed 's/^/  /' "$work/out" >&2; bad=$((bad + 1)); }
done < "$work/progs"
[ "$bad" -eq 0 ] || die "$bad of $name's programs do not resolve their libraries"
echo "on-host-smoke: $n dynamic programs resolve their libraries" >&2

"$@" || die "$* exited $?"
echo "on-host-smoke: ok: $name runs on $os-$arch" >&2
