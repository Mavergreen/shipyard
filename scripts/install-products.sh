#!/bin/sh
# platform: host-agnostic -- stevedore reads the pkgs and manifests; the installer and provisioner commands run where it does
#   usage: install-products.sh [--root DIR] [--dry-run] [--pin SHORT@TAG]... SHORT@TAG...
#          install-products.sh --fetch-to DEST [--pin SHORT@TAG]... SHORT@TAG...
#          install-products.sh --resolve [--pin SHORT@TAG]... SHORT[>=FLOOR]...
#          Installs each named Mavergreen product at exactly its release TAG and, first, everything it
#          requires, transitively. A product's requires are the `requires` array of the mavergreen.plist
#          in its release pkg (SHORT or SHORT>=FLOOR); a require already installed under DIR (default /)
#          at or above its floor is kept, a provisioned one (scripts/product-provisioners, or
#          $MAVERGREEN_PRODUCT_PROVISIONERS) is set up by its provider's command, and any other resolves
#          to its repo's latest release, which must meet the highest floor any product declares. A named
#          product is kept only when its installed manifest version is the pinned release's.
#          A release's pkg is the one its appcast SHORT.xml names, else the only .pkg in its SHA256SUMS;
#          it is fetched into ${MAVERGREEN_PKG_CACHE:-$HOME/Library/Caches/mavergreen-pkgs}/REPO/TAG and
#          verified against that SHA256SUMS. Reading the mavergreen.plist out of a pkg's Payload needs
#          cpio (stevedore decompresses it), checked before the pkg is fetched; the plist is kept beside the pkg as
#          ASSET.SHORT.SHA256.mavergreen.plist, so a later run for that very pkg reads it there instead,
#          and on Linux does not fetch the pkg at all. Versions compare with scripts/lib/vercmp.sh.
#          The plan has one line per product in install order: `keep SHORT VERSION`,
#          `install SHORT VERSION` or `provision SHORT via COMMAND...`. --dry-run prints it on stdout;
#          otherwise each line is carried out and reported on stderr: install runs
#          `$INSTALLER -pkg PKG -target DIR` on the verified cached pkg (default `installer`, under
#          `sudo` unless root or no sudo is installed); provision runs COMMAND (under `sudo` likewise, and
#          on Linux only when `sudo -n true` succeeds, tried outside CI only when asked, MAVERGREEN_ALLOW_SUDO=1,
#          scripts/lib/sudo-opt-in.sh; SUDO= overrides) and then
#          requires DIR/usr/local/mavergreen/SHORT/mavergreen.plist to exist. After each product, kept
#          ones included, `SHORT VERSION` is appended to $MAVERGREEN_INSTALLED when set; the first
#          failing step stops the run, so the file lists only what completed.
#          Exit 1 when a product cannot be resolved, fetched or verified, or a floor cannot be met;
#          2 on a usage error. MAVERGREEN_RELEASES replaces https://github.com (the tests serve file://);
#          MAVERGREEN_PRODUCT_NAMES replaces the registry.
#          On Linux no installer runs. Each product goes to the same DIR/usr/local/mavergreen/SHORT as
#          its pkg, staged whole in DIR/usr/local/mavergreen/.install-products/SHORT (made with $SUDO mkdir
#          and chowned to the caller's numeric uid:gid, or, with no sudo, made directly, failing with exit 1
#          unless root or DIR/usr/local/mavergreen is writable) and then renamed into place, an older tree
#          renamed aside first and removed after, so the prefix never holds a partial tree: a release whose SHA256SUMS lists
#          SHORT-VERSION-linux-x86_64.tar.gz (shipyard_host_archive_name: TAG without a leading v) installs that archive (fetch_product_tar.sh, on an x86_64 host)
#          when every entry of it is opt/mavergreen/SHORT, beneath it or a parent of it (drydock 0.15.0's is not), and
#          any other its pkg's usr/local/mavergreen/SHORT payload (fetch_product_pkg.sh), and either way
#          the pkg's own mavergreen.plist marks it. An archive holding opt/mavergreen/SHORT/mavergreen.plist
#          supplies that manifest itself, the version and requires included, and its pkg is never
#          fetched; the archive is cached in ${MAVERGREEN_TAR_CACHE:-$HOME/.cache/mavergreen-tars}/REPO/TAG. An SDK product, shipyard_sdk_short of a pin in sdk-pins.sh (or its old sdk<digits> name),
#          is provisioned `via fetch_sdk.sh --arch ARCH` instead of by its provider: the pinned SDK,
#          with the SDKSettings.json longboat adds, lands in SHORT/SDKs/, marked as longboat's pkg
#          marks it at the latest release of SHORT's repo. An installed SDK product whose SDK has no
#          SDKSettings.json is stale and is never kept: one stderr line names it and the fix, then it is
#          provisioned again, and a provisioner that leaves it stale fails the run. Installs into one prefix take turns through
#          .install-products/SHORT/lock, created exclusively and holding the installer's pid (a lock
#          whose process is gone is taken over; a live one is waited on up to SHIPYARD_LOCK_WAIT
#          seconds, default 900), and one that finds the marker already at its version keeps the tree.
#          A product's `requires-on-host` entries (ARCH:SHORT[>=FLOOR]) join its requires by where the
#          install lands: on a Mac, every entry when DIR is not /, else those for the host's hardware arch
#          (hw.optional.arm64, never uname -m, which Rosetta translates; MAVERGREEN_HOST_ARCH replaces it);
#          on Linux, none.
#          INSTALL_PRODUCTS_HOST (linux or mac) replaces the host's own answer from uname -s.
#          --pin SHORT@TAG (repeatable) holds a product the named ones require, at any depth, at exactly
#          TAG instead of its latest release, without naming it for install: it is installed only if
#          something requires it, kept when already installed at that version, and must meet every floor,
#          as a named product must. A pin nothing requires is reported on stderr as an Actions ::warning:: and ignored. A product
#          resolved to its latest release is reported on stderr once the requires settle, one line each,
#          with the --pin that would hold it there, so a run log records every floating version.
#          --fetch-to DEST installs nothing: it plans for a fresh x86_64 Mac OS X 10.9 guest (nothing
#          installed, a Mac's pkgs, the x86_64 requires-on-host entries) on any host, prints the plan as
#          --dry-run does, copies each install line's verified pkg into DEST, and writes DEST/install.sh,
#          which the guest runs (`sh DEST/install.sh`) to carry out the plan in order, one line a step:
#          `sudo installer -pkg` for a pkg, and for a provisioned product its provider's command under
#          sudo, with install.sh's PATH, after which its mavergreen.plist must exist. install.sh reads MAVERGREEN_ROOT (default
#          /) and runs /usr/local/mavergreen/bin first on PATH; its first failing step stops it. A run
#          that fails leaves no DEST/install.sh. --root and --dry-run are usage errors with it.
#          --resolve installs nothing: it takes `requires` entries rather than pinned products, resolves
#          them for that same fresh guest as if one product required them all, and prints `SHORT TAG ASSET` for each,
#          in the order given: the release it would install and that release's pkg. Each one's own requires
#          are resolved too, so a floor among them counts and one that cannot be met fails. A provisioned
#          product has no release, so naming one fails. fetch_product_pkg.sh --with-deps is its caller.
#          --root, --dry-run and --fetch-to are usage errors with it.
set -eu
SELF="$(cd "$(dirname "$0")" && pwd)"
. "$SELF/mavericks_fetch.sh"
. "$SELF/cache-versions.sh"
. "$SELF/lib/vercmp.sh"
. "$SELF/lib/sudo-opt-in.sh"
. "$SELF/lib/requires.sh"
. "$SELF/lib/host-arch.sh"
. "$SELF/lib/host-archive.sh"
. "$SELF/sdk-pins.sh"
# spec: tests/install-products-test.sh -- which requires-on-host entries a run takes: none on Linux,
#       every one for a volume other than /, else the entries for the host's hardware arch.
# spec: tests/install-products-test.sh -- a Linux host's machine, for its x86_64-only archives: uname -m, or
#       MAVERGREEN_HOST_ARCH where given, as on a Mac, so a test that stands a Mac in for Linux (INSTALL_PRODUCTS_HOST)
#       says which machine it means rather than taking the Mac's (QUEUE 408)
linux_machine() {
  case "${MAVERGREEN_HOST_ARCH:-}" in x86_64|arm64) printf '%s\n' "$MAVERGREEN_HOST_ARCH" ;; *) uname -m ;; esac
}
requires_arch() {
  [ "$2" != linux ] || return 0
  [ -z "${FETCH:-}${RESOLVE:-}" ] || { mavergreen_host_arch; return; }
  case "$1" in ''|/) mavergreen_host_arch ;; *) echo all ;; esac
}
[ -z "${INSTALL_PRODUCTS_SOURCE_ONLY:-}" ] || return 0
usage() { echo "usage: install-products.sh [--root DIR] [--dry-run] SHORT@TAG... | --fetch-to DEST SHORT@TAG... | --resolve SHORT[>=FLOOR]..." >&2; exit 2; }
die() { echo "install-products: $*" >&2; exit 1; }
ROOT=/; DRY=""; PINS=""; FETCH=""; RESOLVE=""; rooted=""
while [ $# -gt 0 ]; do
  case "$1" in
    --root) [ $# -ge 2 ] && [ -n "$2" ] || usage; ROOT=$2; rooted=1; shift 2 ;;
    --dry-run) DRY=1; shift ;;
    --resolve) RESOLVE=1; shift ;;
    --fetch-to) [ $# -ge 2 ] && [ -n "$2" ] || usage; FETCH=$2; shift 2 ;;
    --pin) [ $# -ge 2 ] && [ -n "$2" ] || usage; PINS="$PINS $2"; shift 2 ;;
    --) shift; break ;;
    -*) usage ;;
    *) break ;;
  esac
done
[ $# -gt 0 ] || usage
[ -z "$FETCH$RESOLVE" ] || { [ -z "$DRY" ] && [ -z "$rooted" ]; } || usage
if [ -n "$RESOLVE" ]; then
  [ -z "$FETCH" ] || usage
  for p in "$@"; do
    mavergreen_require_short "$p" > /dev/null || { echo "install-products: '$p' names no product" >&2; usage; }
    case "$p" in *'>=') echo "install-products: '$p' names no floor" >&2; usage ;; esac
  done
fi
seen=" "
# spec: tests/install-products-test.sh "pin" -- a --pin is checked as a named product is, and the two
#       may not disagree about one product's tag
for p in $PINS "$@"; do
  # spec: tests/install-products-test.sh "resolve" -- its entries were checked above, and name no tag
  case "$RESOLVE:$p" in 1:*@*|:*) : ;; *) continue ;; esac
  s="${p%%@*}"; t="${p#*@}"
  case "$p" in *@*) : ;; *) echo "install-products: '$p' is not SHORT@TAG" >&2; usage ;; esac
  # spec: tests/sh-pattern-ranges-test.sh -- a shell pattern's letters are spelled out, never a range (QUEUE 408)
  case "$s" in ''|-*|*[!abcdefghijklmnopqrstuvwxyz0-9-]*) echo "install-products: '$p' names no product" >&2; usage ;; esac
  case "$t" in ''|.|..|latest|*[!A-Za-z0-9._+-]*) echo "install-products: '$p' names no release tag" >&2; usage ;; esac
  case "$seen" in
    *" $s@$t "*) : ;;
    *" $s@"*) echo "install-products: $s is named at two tags" >&2; usage ;;
  esac
  seen="$seen$s@$t "
done
ROOT="${ROOT%/}"
HOST="${INSTALL_PRODUCTS_HOST:-}"
if [ -z "$HOST" ]; then
  case "$(uname -s)" in Linux) HOST=linux ;; *) HOST=mac ;; esac
fi
case "$HOST" in linux|mac) : ;; *) echo "install-products: INSTALL_PRODUCTS_HOST is '$HOST', not linux or mac" >&2; exit 2 ;; esac
if [ -n "$FETCH$RESOLVE" ]; then HOST=mac; MAVERGREEN_HOST_ARCH=x86_64; [ -z "$FETCH" ] || rm -f "$FETCH/install.sh"; fi
STEVEDORE="$(sh "$SELF/fetch_stevedore.sh")" || die "no stevedore to read the pkgs with"
T="$(mktemp -d "${TMPDIR:-/tmp}/install-products.XXXXXX")"
stg=""; lk=""
trap 'rm -rf "$T" ${stg:+"$stg"} ${lk:+"$lk"}' EXIT
trap 'exit 130' INT
trap 'exit 143' TERM
mkdir "$T/pin" "$T/carry" "$T/m" "$T/w" "$T/pkg" "$T/tag"
mkdir "$T/pinonly" "$T/float"
if [ -n "$FETCH$RESOLVE" ]; then mkdir "$T/guest"; ROOT="$T/guest"; fi
for p in $PINS; do printf '%s\n' "${p#*@}" > "$T/pin/${p%%@*}"; : > "$T/pinonly/${p%%@*}"; done
[ -n "$RESOLVE" ] || for p in "$@"; do printf '%s\n' "${p#*@}" > "$T/pin/${p%%@*}"; rm -f "$T/pinonly/${p%%@*}"; done
pinned() { if [ -f "$T/pinonly/$1" ]; then echo pinned; else echo named; fi; }

reg() {
  _rv="$(sh "$SELF/product-name.sh" "$1" "$2")" && return 0
  case $? in
    1) die "$2 is not registered in shipyard's scripts/product-names${3:+ (required by $3)}" ;;
    *) die "the registry cannot look up the $1 of $2" ;;
  esac
}
ge() {
  _c="$(mavergreen_vercmp "$1" "$2")" || die "$3: cannot order version $1 against $2 (see scripts/lib/vercmp.sh)"
  [ "$_c" -ge 0 ]
}
mver() {
  _v="$("$STEVEDORE" plist get "$1" version 2>/dev/null)" && [ -n "$_v" ] || die "$2: $1 has no version"
}
listed() {
  _ls="$(awk -v f="$2" '$2 == f || $2 == "*" f { print $1 }' "$1")"
  case "$_ls" in *[!0123456789abcdef]*|'') return 1 ;; esac
  [ "${#_ls}" -eq 64 ]
}
enclosures() {
  awk '{ s = s $0 " " }
    END { while (match(s, /<enclosure[^>]*>/)) {
            e = substr(s, RSTART, RLENGTH); s = substr(s, RSTART + RLENGTH)
            if (match(e, /url="[^"]*"/)) print substr(e, RSTART + 5, RLENGTH - 6) } }' "$1" | sort -u
}

sdkarch() {
  _sa=""; _sdir=""; _sver=""
  for _a in x86_64 arm64; do
    _pin="$(shipyard_sdk_pin "$_a")" || continue
    _sd="${_pin##* }"; _sv="${_sd#MacOSX}"; _sv="${_sv%.sdk}"
    _sk_old="sdk$(printf '%s' "$_sv" | tr -d .)"
    # platform: sdk109/sdk113 install until every released toolchain requires sdk10-9; then this goes
    if [ "$(shipyard_sdk_short "$_sv")" = "$1" ] || [ "$_sk_old" = "$1" ]; then
      _sdir=$_sd; _sver=$_sv; [ "$HOST" != linux ] || _sa=$_a; return 0
    fi
  done
}
sdkstale() {
  [ -n "$_sdir" ] && [ ! -f "$ROOT/usr/local/mavergreen/$1/SDKs/$_sdir/SDKSettings.json" ]
}

manifest() {
  _mf="$T/m/$1@$3.plist"
  [ ! -f "$_mf" ] || return 0
  _base="${MAVERGREEN_RELEASES:-https://github.com}/Mavergreen/$2/releases/download/$3"
  _cache="${MAVERGREEN_PKG_CACHE:-$HOME/Library/Caches/mavergreen-pkgs}/$2/$3"
  _w="$T/w/$1@$3"
  rm -rf "$_w"; mkdir -p "$_w" "$_cache" || die "$1 $3: cannot make $_w or $_cache"
  shipyard_curl --quiet "$_base/SHA256SUMS" "$_w/SHA256SUMS" || die "$1 $3: could not fetch $_base/SHA256SUMS: $shipyard_curl_why"
  _tar="$(shipyard_host_archive_name "$1" "$3" linux x86_64)" || die "$1 $3: no host archive name for this tag"
  if [ "$HOST" = linux ] && [ "$(linux_machine)" = x86_64 ] && listed "$_w/SHA256SUMS" "$_tar"; then
    _tc="${MAVERGREEN_TAR_CACHE:-$HOME/.cache/mavergreen-tars}/$2/$3"
    shipyard_fetch_verified "$_base/$_tar" "$_ls" "$_tc" "$_tar" || die "$1 $3: could not fetch and verify $_base/$_tar${shipyard_fetch_why:+: $shipyard_fetch_why}"
    mkdir "$_w/t" || die "$1 $3: cannot make $_w/t"
  fi
  if [ -d "$_w/t" ] && ! tar -tzf "$_tc/$_tar" | shipyard_host_archive_layout "$1" > /dev/null; then
    echo "install-products: $_tar is not laid out under opt/mavergreen/$1/, so $1 $3 installs from its pkg" >&2
  elif [ -d "$_w/t" ]; then
    : > "${_mf%.plist}.tar"
    if tar -xzf "$_tc/$_tar" -C "$_w/t" "opt/mavergreen/$1/mavergreen.plist" 2>/dev/null \
      && [ -f "$_w/t/opt/mavergreen/$1/mavergreen.plist" ]; then
      [ "$("$STEVEDORE" plist get "$_w/t/opt/mavergreen/$1/mavergreen.plist" identifier 2>/dev/null || :)" = "$4" ] \
        || die "$1 $3: the mavergreen.plist in $_tar is not $4's"
      mv "$_w/t/opt/mavergreen/$1/mavergreen.plist" "$_mf" || die "$1 $3: cannot keep the mavergreen.plist in $_tar"
      : > "${_mf%.plist}.pkgpath"
      cp "$_w/SHA256SUMS" "${_mf%.plist}.sums" || die "$1 $3: cannot keep $_base/SHA256SUMS"
      rm -rf "$_w"; return 0
    fi
    _cache="${MAVERGREEN_PKG_CACHE:-$HOME/Library/Caches/mavergreen-pkgs}/$2/$3"
  fi
  shipyard_cache_stamp "${_cache%/*}" "$3"; shipyard_cache_prune "${_cache%/*}" "$3"
  reg feed "$1"; _xml="${_rv##*/}"
  if listed "$_w/SHA256SUMS" "$_xml"; then
    shipyard_fetch_verified "$_base/$_xml" "$_ls" "$_cache" "$_xml" || die "$1 $3: could not fetch and verify $_base/$_xml${shipyard_fetch_why:+: $shipyard_fetch_why}"
    cp "$_cache/$_xml" "$_w/appcast" || die "$1 $3: cannot copy $_xml"
  elif shipyard_curl --quiet "$_base/$_xml" "$_w/appcast" 2>/dev/null; then
    die "$1 $3: $_xml is not listed (once) in $_base/SHA256SUMS"
  else
    case "$?:$shipyard_curl_http" in
      22:404|37:*) rm -f "$_w/appcast" ;;
      *) die "$1 $3: could not fetch $_base/$_xml: $shipyard_curl_why" ;;
    esac
  fi
  if [ -f "$_w/appcast" ]; then
    _u="$(enclosures "$_w/appcast")"
    case "$_u" in
      ''|*"
"*) die "$1 $3: $_base/$_xml does not name exactly one pkg" ;;
    esac
    _asset="${_u##*/}"
  else
    _asset="$(awk '$2 ~ /\.pkg$/ { sub(/^\*/, "", $2); print $2 }' "$_w/SHA256SUMS" | sort -u)"
    case "$_asset" in
      ''|*"
"*) die "$1 $3: the release has no $_xml and not exactly one .pkg in $_base/SHA256SUMS" ;;
    esac
  fi
  case "$_asset" in ''|.|..|*[!A-Za-z0-9._+-]*) die "$1 $3: '$_asset' is not a release asset name" ;; esac
  listed "$_w/SHA256SUMS" "$_asset" || die "$1 $3: $_asset is not listed (once) in $_base/SHA256SUMS"
  _pc="$_cache/$_asset.$1.$_ls.mavergreen.plist"
  if [ -f "$_pc" ] && [ "$("$STEVEDORE" plist get "$_pc" identifier 2>/dev/null || :)" = "$4" ]; then
    [ "$HOST" = linux ] || shipyard_fetch_verified "$_base/$_asset" "$_ls" "$_cache" "$_asset" \
      || die "$1 $3: could not fetch and verify $_base/$_asset${shipyard_fetch_why:+: $shipyard_fetch_why}"
    cp "$_pc" "$_mf" || die "$1 $3: cannot copy $_pc"
    printf '%s\n' "$_cache/$_asset" > "${_mf%.plist}.pkgpath"
    cp "$_w/SHA256SUMS" "${_mf%.plist}.sums" || die "$1 $3: cannot keep $_base/SHA256SUMS"
    rm -rf "$_w"; return 0
  fi
  command -v cpio > /dev/null 2>&1 || die "$1 $3: needs cpio to read the mavergreen.plist in $_asset; install the cpio package"
  shipyard_fetch_verified "$_base/$_asset" "$_ls" "$_cache" "$_asset" \
    || die "$1 $3: could not fetch and verify $_base/$_asset${shipyard_fetch_why:+: $shipyard_fetch_why}"
  sh "$SELF/pkg_read.sh" expand "$_cache/$_asset" "$_w/x" || die "$1 $3: could not expand $_cache/$_asset"
  printf '%s\n' "$_cache/$_asset" > "${_mf%.plist}.pkgpath"
  cp "$_w/SHA256SUMS" "${_mf%.plist}.sums" || die "$1 $3: cannot keep $_base/SHA256SUMS"
  sh "$SELF/pkg_read.sh" payload "$_w/x" "$4" "$_w/p" "*usr/local/mavergreen/$1/mavergreen.plist" \
    || die "$1 $3: could not read the mavergreen.plist of $4 in $_asset"
  [ -f "$_w/p/usr/local/mavergreen/$1/mavergreen.plist" ] \
    || die "$1 $3: $4 in $_asset installs no usr/local/mavergreen/$1/mavergreen.plist"
  cp "$_w/p/usr/local/mavergreen/$1/mavergreen.plist" "$_pc.$$" && mv -f "$_pc.$$" "$_pc" || rm -f "$_pc.$$"
  mv "$_w/p/usr/local/mavergreen/$1/mavergreen.plist" "$_mf" || die "$1 $3: cannot keep the mavergreen.plist of $4"
  rm -rf "$_w"
}

resolve() {
  s=$1; fl=$2; stack=$3; by="${stack##* }"
  case " $stack " in
    *" $s "*)
      _cy=""
      for _x in $stack; do [ -z "$_cy" ] && [ "$_x" != "$s" ] || _cy="$_cy$_x -> "; done
      die "a cycle of requires: $_cy$s" ;;
  esac
  if [ -f "$T/floor/$s" ]; then
    _old="$(cat "$T/floor/$s")"
    if [ -z "$fl" ] || ! ge "$fl" "$_old" "$s"; then fl=$_old; fi
  fi
  [ -z "$fl" ] || printf '%s\n' "$fl" > "$T/floor/$s"
  if [ -f "$T/done/$s" ]; then
    v="$(cat "$T/done/$s")"
    if [ -z "$fl" ] || [ "$v" = - ] || ge "$v" "$fl" "$s"; then return 0; fi
    [ ! -f "$T/pin/$s" ] || die "$s is $(pinned "$s") at $(cat "$T/pin/$s") (version $v), below $s>=$fl${by:+ required by $by}"
    printf '%s\n' "$fl" > "$T/carry/$s"
    exit 3
  fi
  reg repo "$s" "$by"; repo=$_rv
  reg identifier "$s" "$by"; id=$_rv
  prov="$(sh "$SELF/product-name.sh" provisioner "$s")" || case $? in
    1) prov="" ;;
    *) die "the registry cannot look up the provisioner of $s" ;;
  esac
  sdkarch "$s"
  [ -z "$_sa" ] || prov="fetch_sdk.sh --arch $_sa"
  inst=""; ip="$ROOT/usr/local/mavergreen/$s/mavergreen.plist"
  if [ -f "$ip" ]; then mver "$ip" "$s"; inst=$_v; fi
  # spec: tests/install-products-test.sh -- an SDK with no SDKSettings.json makes clang22 record sdk
  #       n/a in C objects, so it is provisioned again rather than kept.
  if [ -n "$inst" ] && sdkstale "$s"; then
    [ -f "$T/stale.$s" ] || echo "install-products: $s: $ROOT/usr/local/mavergreen/$s/SDKs/$_sdir has no SDKSettings.json, so it is stale: sudo longboat sdk install $_sver" >&2
    : > "$T/stale.$s"; inst=""
  fi
  src=""
  if [ -f "$T/pin/$s" ]; then
    [ -z "$prov" ] || die "$s is set up by '$prov', not released: name its provider instead"
    tag="$(cat "$T/pin/$s")"
    manifest "$s" "$repo" "$tag" "$id"; src=$_mf; cp "${_mf%.plist}.pkgpath" "$T/pkg/$s"
    printf '%s\n' "$tag" > "$T/tag/$s"
    mver "$src" "$s"; v=$_v
    [ -z "$fl" ] || ge "$v" "$fl" "$s" || die "$s is $(pinned "$s") at $tag (version $v), below $s>=$fl${by:+ required by $by}"
    if [ "$inst" = "$v" ]; then act=keep; else act=install; fi
  elif [ -n "$inst" ] && { [ -z "$fl" ] || ge "$inst" "$fl" "$s"; }; then
    act=keep; v=$inst; src=$ip
  elif [ -n "$prov" ]; then
    [ -n "$_sa" ] || ( resolve "${prov%% *}" "" "$stack $s" ) || exit $?
    act=provision; v=-
  else
    tag="$(shipyard_latest_tag "$repo")" || die "$s: no latest release of Mavergreen/$repo${by:+ (required by $by)}"
    manifest "$s" "$repo" "$tag" "$id"; src=$_mf; cp "${_mf%.plist}.pkgpath" "$T/pkg/$s"
    printf '%s\n' "$tag" > "$T/tag/$s"
    mver "$src" "$s"; v=$_v
    [ -z "$fl" ] || ge "$v" "$fl" "$s" \
      || die "$s>=$fl${by:+ (required by $by)} cannot be met: the latest release of Mavergreen/$repo is $tag, version $v"
    printf '%s %s\n' "$tag" "$by" > "$T/float/$s"
    act=install
  fi
  if [ -n "$src" ]; then
    _ra="$(requires_arch "$ROOT" "$HOST")" || die "cannot tell which requires-on-host entries apply here"
    mavergreen_requires "$STEVEDORE" "$src" "$T/err" "$_ra" > "$T/req.$s" || die "$s$(cat "$T/err")"
    while IFS= read -r r <&3; do
      rn="${r%%>=*}"; rf=""
      case "$r" in *'>='*) rf="${r#*>=}" ;; esac
      ( resolve "$rn" "$rf" "$stack $s" ) 3<&- || exit $?
    done 3< "$T/req.$s"
  fi
  printf '%s\n' "$v" > "$T/done/$s"
  case "$act" in
    provision) printf 'provision %s via %s\n' "$s" "$prov" ;;
    *) printf '%s %s %s\n' "$act" "$s" "$v" ;;
  esac >> "$T/plan"
}

# spec: tests/install-products-test.sh -- a pass's floors come only from the requirers it chose,
#       plus those that forced a restart
pass=0
while :; do
  pass=$((pass + 1))
  [ "$pass" -le 50 ] || die "the requires did not settle after 50 passes: $(cd "$T/carry" && for f in *; do printf '%s>=%s ' "$f" "$(cat "$f")"; done)"
  rm -rf "$T/done" "$T/floor" "$T/float"; mkdir "$T/done" "$T/float"; cp -R "$T/carry" "$T/floor"; : > "$T/plan"
  rc=0
  for p in "$@"; do
    pf=""; pn="${p%%@*}"
    if [ -n "$RESOLVE" ]; then pn="${p%%>=*}"; case "$p" in *'>='*) pf="${p#*>=}" ;; esac; fi
    ( resolve "$pn" "$pf" "" ) || { rc=$?; break; }
  done
  [ "$rc" -eq 3 ] || break
done
[ "$rc" -eq 0 ] || exit 1
for f in "$T/float"/*; do
  [ -f "$f" ] || continue
  read -r _ft _fb < "$f"; _fs="${f##*/}"
  echo "install-products: $_fs is at its latest release, $_ft${_fb:+ (required by $_fb)}; --pin $_fs@$_ft holds it there" >&2
done
for f in "$T/pinonly"/*; do
  [ -f "$f" ] || continue
  [ -f "$T/done/${f##*/}" ] || echo "::warning::install-products: --pin ${f##*/}@$(cat "$T/pin/${f##*/}"): nothing here requires ${f##*/}, so the pin is unused" >&2
done
if [ -n "$DRY" ]; then cat "$T/plan"; exit 0; fi
if [ -n "$RESOLVE" ]; then
  for p in "$@"; do
    s="${p%%>=*}"
    [ -f "$T/tag/$s" ] && [ "$(cat "$T/done/$s")" != - ] || die "$s is provisioned, not released, so it resolves to no pkg"
    pkg="$(cat "$T/pkg/$s")"
    printf '%s %s %s\n' "$s" "$(cat "$T/tag/$s")" "${pkg##*/}"
  done > "$T/resolved"
  cat "$T/resolved"; exit 0
fi
if [ -n "$FETCH" ]; then
  cat "$T/plan"
  mkdir -p "$FETCH" || die "cannot make $FETCH"
  {
    printf '%s\n' '#!/bin/sh' "# Written by shipyard's install-products.sh --fetch-to; the guest runs it with sh." \
      'd="$(cd "$(dirname "$0")" && pwd)" || exit 1' 'r="${MAVERGREEN_ROOT:-}"' \
      'PATH="$r/usr/local/mavergreen/bin:$PATH"; export PATH'
  } > "$T/install.sh"
  while read -r act s rest; do
    case "$act" in
      install) pkg="$(cat "$T/pkg/$s")"; cp "$pkg" "$FETCH/" || die "$s: cannot copy $pkg to $FETCH"
        printf 'sudo installer -pkg "$d/%s" -target "${r:-/}" || exit 1\n' "${pkg##*/}" >> "$T/install.sh" ;;
      provision) cmd="${rest#via }"
        printf 'sudo env PATH="$PATH" %s || exit 1\n' "$cmd" >> "$T/install.sh"
        printf '[ -f "$r/usr/local/mavergreen/%s/mavergreen.plist" ] || { echo "install.sh: %s left no $r/usr/local/mavergreen/%s/mavergreen.plist" >&2; exit 1; }\n' "$s" "$cmd" "$s" >> "$T/install.sh" ;;
      *) die "$s: a fresh guest has nothing to $act" ;;
    esac
  done < "$T/plan"
  mv "$T/install.sh" "$FETCH/install.sh" || die "cannot write $FETCH/install.sh"
  exit 0
fi

record() { [ -z "${MAVERGREEN_INSTALLED:-}" ] || printf '%s %s\n' "$1" "$2" >> "$MAVERGREEN_INSTALLED"; }
if [ "$(id -u)" -eq 0 ] || ! command -v sudo > /dev/null 2>&1; then _sudo=""; _inst=installer; else _sudo=sudo; _inst="sudo installer"; fi
_unasked=""
if [ "${SUDO+set}" != set ] && [ -n "$_sudo" ] && [ "$HOST" = linux ] && ! shipyard_sudo_n; then
  _sudo=""; shipyard_sudo_asked || _unasked="; $SHIPYARD_SUDO_HINT"
fi
SUDO="${SUDO-$_sudo}"; INSTALLER="${INSTALLER:-$_inst}"
prefix() {
  P="$ROOT/usr/local/mavergreen/$1"; _wd="$ROOT/usr/local/mavergreen/.install-products/$1"
  if [ ! -d "$_wd" ] || [ ! -w "$_wd" ]; then
    if [ -n "$SUDO" ]; then
      $SUDO mkdir -p "$_wd" && $SUDO chown "$(id -u):$(id -g)" "$_wd" || die "$1: cannot make $_wd, owned by $(id -u):$(id -g)"
    else
      { mkdir -p "$_wd" 2> /dev/null && [ -w "$_wd" ]; } \
        || die "$1: cannot make $P: install-products needs root, sudo, or a writable $ROOT/usr/local/mavergreen$_unasked"
    fi
  fi
  _ps=""
  if [ ! -w "${P%/*}" ] || { [ -d "$P" ] && [ ! -w "$P" ]; }; then
    [ -n "$SUDO" ] || die "$1: cannot replace $P: install-products needs root, sudo, or a writable $ROOT/usr/local/mavergreen$_unasked"
    _ps=$SUDO
  fi
  _lf="$_wd/lock"; _wt=0
  until ( set -C; echo $$ > "$_lf" ) 2>/dev/null; do
    _hp="$(cat "$_lf" 2>/dev/null || :)"
    case "$_hp" in
      ''|*[!0-9]*) : ;;
      *) ps -p "$_hp" > /dev/null 2>&1 || { [ "$(cat "$_lf" 2>/dev/null || :)" != "$_hp" ] || rm -f "$_lf"; continue; } ;;
    esac
    [ "$_wt" -lt "${SHIPYARD_LOCK_WAIT:-900}" ] || die "$1: $_lf is still held${_hp:+ by process $_hp} after ${_wt}s"
    sleep 1; _wt=$((_wt + 1))
  done
  lk=$_lf
  if [ -z "${3:-}" ] && [ "$("$STEVEDORE" plist get "$P/mavergreen.plist" version 2>/dev/null || :)" = "$2" ]; then
    echo "install-products: $1 $2 is already at $P" >&2
    rm -f "$lk"; lk=""; return 1
  fi
  stg="$(mktemp -d "$_wd/stage.XXXXXX")" || die "$1: cannot stage in $_wd"
}
commit() {
  [ -f "$stg/tree/mavergreen.plist" ] || die "$1: the staged tree has no mavergreen.plist"
  chmod 755 "$stg/tree" || die "$1: cannot open the staged tree to every user"
  if [ -e "$P" ] || [ -h "$P" ]; then $_ps mv "$P" "$stg/old" || die "$1: cannot move the old $P aside"; fi
  if ! $_ps mv "$stg/tree" "$P"; then
    [ ! -e "$stg/old" ] || $_ps mv "$stg/old" "$P" || :
    die "$1: cannot move the new tree into $P"
  fi
  rm -rf "$stg" 2> /dev/null || [ -z "$_ps" ] || $_ps rm -rf "$stg" || :
  stg=""
  rm -f "$lk"; lk=""
}
linux_install() {
  _tag="$(cat "$T/tag/$1")"; _pkg="$(cat "$T/pkg/$1")"; _tar="$(shipyard_host_archive_name "$1" "$_tag" linux x86_64)" || die "$1 $_tag: no host archive name for this tag"
  prefix "$1" "$2" || return 0
  if listed "$T/m/$1@$_tag.sums" "$_tar" && [ "$(linux_machine)" != x86_64 ]; then
    die "$1 $2: the release's Linux archive is $_tar, and this host is $(linux_machine)"
  elif [ -f "$T/m/$1@$_tag.tar" ]; then
    echo "install-products: installing $1 $2 from $_tar into $P" >&2
    # spec: tests/clang22-install-test.sh -- opt in only after resolving both pinned floors.
    _split=
    if [ "$1" = clang22 ] && grep -q '^llvm22>=[0-9]' "$T/req.$1" && grep -q '^libcxx22>=[0-9]' "$T/req.$1"; then
      _split=${P%/*}
    fi
    sh "$SELF/fetch_product_tar.sh" ${_split:+--clang22-install "$_split"} "$1" "$_tag" "$stg/tree" > /dev/null || die "$1 $2: could not fetch, verify and unpack $_tar"
    if [ -n "$_split" ] && grep -Eq '^sdk10-9(>=.*)?$' "$T/req.$1"; then
      [ -f "$_split/sdk10-9/SDKs/MacOSX10.9.sdk/SDKSettings.json" ] &&
        [ ! -e "$stg/tree/SDKs" ] && [ ! -L "$stg/tree/SDKs" ] &&
        ln -s ../sdk10-9/SDKs "$stg/tree/SDKs" || die "cannot wire $1 to sdk10-9"
    fi
    rm -f "$stg/tree/.mavergreen-archive-sha256" "$stg/tree/.mavergreen-tree-verified"
    cp "$T/m/$1@$_tag.plist" "$stg/tree/mavergreen.plist" || die "$1 $2: cannot copy its mavergreen.plist"
  else
    echo "install-products: installing $1 $2 from the payload of $_pkg into $P" >&2
    sh "$SELF/fetch_product_pkg.sh" --asset "${_pkg##*/}" "$1" "$_tag" "$stg/tree" > /dev/null \
      || die "$1 $2: the release lists no $_tar, and fetch_product_pkg.sh could not extract usr/local/mavergreen/$1 from $_pkg"
  fi
  commit "$1"
}
linux_sdk() {
  sdkarch "$1"
  reg repo "$1"; _tag="$(shipyard_latest_tag "$_rv")" || die "$1: no latest release of Mavergreen/$_rv to version it by"
  case "$_sver" in 10.[0-9]|10.1[01]) _sn="Mac OS X $_sver SDK" ;; *) _sn="macOS $_sver SDK" ;; esac
  prefix "$1" "$_tag" "$([ ! -f "$T/stale.$1" ] || echo replace)" || return 0
  _sdk="$(MAVERICKS_SDK_SETTINGS_JSON='' sh "$SELF/fetch_sdk.sh" --arch "$_sa")" || die "$1: fetch_sdk.sh --arch $_sa failed"
  _st="$stg/root/usr/local/mavergreen/$1"
  mkdir -p "$_st/SDKs" && cp -RP "$_sdk" "$_st/SDKs/$_sdir" || die "$1: cannot copy $_sdk"
  if _js="$(shipyard_sdk_settings_json "$_sa")"; then
    printf '%s\n' "$_js" > "$_st/SDKs/$_sdir/SDKSettings.json" && chmod 644 "$_st/SDKs/$_sdir/SDKSettings.json" \
      || die "$1: cannot write SDKSettings.json"
  fi
  sh "$SELF/render-manifest.sh" --stage "$stg/root" --product "$1" --name "$_sn" --version "$_tag" >&2 \
    || die "$1: cannot write its mavergreen.plist"
  mv "$_st" "$stg/tree" || die "$1: cannot stage its tree"
  commit "$1"
}
while read -r act s rest; do
  case "$act" in
    keep) v=$rest ;;
    install)
      v=$rest; pkg="$(cat "$T/pkg/$s")"
      if [ "$HOST" = linux ]; then linux_install "$s" "$v"; record "$s" "$v"; continue; fi
      echo "install-products: installing $s $v from $pkg into ${ROOT:-/}" >&2
            $INSTALLER -pkg "$pkg" -target "${ROOT:-/}" < /dev/null >&2 || die "$s $v: the installer failed on $pkg"
      ;;
    provision)
      cmd="${rest#via }"
      echo "install-products: provisioning $s via $cmd" >&2
      pm="$ROOT/usr/local/mavergreen/$s/mavergreen.plist"
      if [ "$HOST" = linux ] && [ "${cmd%% *}" = fetch_sdk.sh ]; then
        linux_sdk "$s"
      else
        before=""; [ ! -f "$pm" ] || before="$(cksum < "$pm")"
                $SUDO $cmd < /dev/null >&2 || die "$s: '$cmd' failed"
        [ -f "$pm" ] || die "$s: '$cmd' left no $pm"
        sdkarch "$s"
        if [ -f "$T/stale.$s" ]; then
          ! sdkstale "$s" || die "$s: '$cmd' left it stale, and nothing here can fetch a fresh $_sdir"
        else
          [ -z "$before" ] || [ "$before" != "$(cksum < "$pm")" ] || die "$s: '$cmd' left the existing $pm unchanged"
        fi
      fi
      mver "$pm" "$s"; v=$_v
      if [ -f "$T/floor/$s" ]; then
        fl="$(cat "$T/floor/$s")"
        ge "$v" "$fl" "$s" || die "$s>=$fl cannot be met: '$cmd' provisioned version $v"
      fi
      ;;
  esac
  record "$s" "$v"
done < "$T/plan"
