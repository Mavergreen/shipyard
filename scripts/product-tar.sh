#!/bin/sh
# platform: host-agnostic -- sh, tar, gzip, find, stat, cmp and readlink, so it runs on 10.9 with no python3 (--thin adds od and LIPO)
#   usage: product-tar.sh --top TOP [--thin ARCH | --clang22-siblings | --clang22-install PREFIX] ARCHIVE SHA DEST
#          product-tar.sh ARCHIVE SHORT SHA DEST      (TOP is opt/mavergreen/SHORT)
#          product-tar.sh --trusted SHA DEST
#          Unpacks TOP's contents from ARCHIVE, a pinned product archive whose sha256 the caller has
#          verified to be SHA, into DEST, replacing DEST whole and only once the new tree checks out.
#          SHA is what the stamps record: the digest, or one line beginning with it that also names
#          whatever else the tree depends on, such as a --thin arch. --thin ARCH (x86_64 or arm64), with
#          LIPO set, makes each unpacked file that is Mach-O with more than one arch (shipyard_mach_kind
#          and LIPO -info) ARCH alone (LIPO -thin) before the tree is compared or stamped; one without
#          ARCH is refused, naming it.
#          Refused, leaving DEST as it was: an absolute or .. entry, an entry listed twice, one outside
#          TOP (TOP's own parent directories excepted), anything but a file, directory or symlink, a
#          setuid, setgid or sticky bit, an entry beneath a symlink, a symlink that is absolute,
#          dangling or leads out of TOP, and a DEST that is a symlink. DEST already stamped with SHA
#          is kept, other files and all, once every entry of the archive matches it: type, file mode
#          and contents, link target, and no parent turned symlink. A tree that checks out is stamped
#          with SHA and its identity (each entry's name, mode, size, mtime, inode, ctime and link
#          target); --trusted exits 0 while both still match, reading no file's contents. A tree that
#          cannot be stamped still installs. Exit 1 on a refusal, 2 on a usage error.
#          --clang22-siblings is for a fresh Linux clang22 beside verified llvm22 and libcxx22 only.
#          It also accepts the relative forwarders listed in clang_link below.
#          --clang22-install PREFIX is internal to install-products.sh. It checks Linux clang22
#          links against the installed siblings in PREFIX while the compiler is still staged.
# spec: tests/fetch_product_tar.bats, tests/fetch-verify-stamp-test.sh
set -eu
STAMP=.mavergreen-archive-sha256
TRUST=.mavergreen-tree-verified
usage='usage: product-tar.sh --top TOP [--thin ARCH | --clang22-siblings | --clang22-install PREFIX] ARCHIVE SHA DEST | product-tar.sh ARCHIVE SHORT SHA DEST | product-tar.sh --trusted SHA DEST'
die() { echo "product-tar: $*" >&2; exit 1; }
tab="$(printf '\t')"

identity() {  # $1 = root: its entries, below it and less the trust stamp, one line each, sorted
  if stat -c %i / >/dev/null 2>&1; then set -- "$1" -c '%n|%f|%s|%Y|%i|%Z'; else set -- "$1" -f '%N|%p|%z|%m|%i|%c'; fi
  (cd "$1" && find . -mindepth 1 ! -path "./$TRUST*" -exec stat "$2" "$3" {} + \
    && find . -type l -exec sh -c 'for l; do printf "%s -> %s\n" "$l" "$(readlink "$l")"; done' x {} +) | LC_ALL=C sort
}

trusted() {  # $1 = digest, $2 = root
  [ -d "$2" ] && [ ! -L "$2" ] && [ -f "$2/$TRUST" ] && [ ! -L "$2/$TRUST" ] || return 1
  { printf '%s\n' "$1"; identity "$2"; } | cmp -s - "$2/$TRUST"
}

trust() {  # $1 = digest, $2 = root; a tree that cannot be stamped stays unstamped
  _tn="$(identity "$2" | awk -F'|' '$6 + 0 > n { n = $6 + 0 } END { print n + 0 }')" || return 0
  [ "$_tn" -lt "$(date +%s)" ] || sleep 1
  { { printf '%s\n' "$1"; identity "$2"; } > "$2/$TRUST.$$" && mv -f "$2/$TRUST.$$" "$2/$TRUST"; } 2>/dev/null \
    || rm -f "$2/$TRUST.$$" 2>/dev/null || :
}

inside() {  # $1 = physical root, $2 = path: 0 when $2, every link followed, is an entry within $1
  _ip="$2"; _in=0
  while [ -L "$_ip" ]; do
    _in=$((_in + 1)); [ "$_in" -le 40 ] || return 1
    _it="$(readlink "$_ip")" || return 1
    case "$_it" in /*) return 1 ;; esac
    _ip="$(dirname "$_ip")/$_it"
  done
  [ -e "$_ip" ] || return 1
  if [ -d "$_ip" ]; then _ir="$(cd -P "$_ip" && pwd -P)" || return 1
  else _ir="$(cd -P "$(dirname "$_ip")" && pwd -P)/${_ip##*/}" || return 1; fi
  case "$_ir" in "$1"|"$1"/*) return 0 ;; esac
  return 1
}

# spec: tests/clang22-siblings-test.sh -- validate the whole group before wiring external SDKs.
if [ "${1-}" = --check-tree ]; then
  [ $# -eq 2 ] || exit 2
  root="$(cd -P "$2" && pwd -P)"
  list="$(mktemp "${TMPDIR:-/tmp}/clang-links.XXXXXX")"
  trap 'rm -f "$list"' EXIT
  find "$root" -type l > "$list"
  while IFS= read -r link; do
    inside "$root" "$link" || die "dangling or external link: $link"
  done < "$list"
  exit 0
fi
if [ "${1-}" = --stamp-group ]; then
  [ $# -eq 3 ] || exit 2
  trust "$2" "$3"
  trusted "$2" "$3"; exit
fi
if [ "${1-}" = --trusted ]; then
  [ $# -eq 3 ] || { echo "$usage" >&2; exit 2; }
  trusted "$2" "$3"; exit
fi
THIN=
SPLIT=
INSTALL_PREFIX=
if [ "${1-}" = --top ]; then
  [ $# -ge 2 ] || { echo "$usage" >&2; exit 2; }
  TOP="$2"; shift 2
  if [ "${1-}" = --clang22-siblings ]; then
    [ "$TOP" = opt/mavergreen/clang22 ] || die "expected the Linux clang22 prefix"
    SPLIT=yes; shift
  elif [ "${1-}" = --clang22-install ]; then
    [ "$TOP" = opt/mavergreen/clang22 ] && [ -n "${2:-}" ] || die "expected the Linux clang22 prefix"
    SPLIT=yes; INSTALL_PREFIX=$2; shift 2
  elif [ "${1-}" = --thin ]; then
    [ $# -ge 2 ] || { echo "$usage" >&2; exit 2; }
    case "$2" in x86_64|arm64) THIN="$2" ;; *) echo "product-tar: --thin takes x86_64 or arm64, not '$2'" >&2; exit 2 ;; esac
    [ -n "${LIPO:-}" ] || { echo "product-tar: --thin needs LIPO" >&2; exit 2; }
    shift 2
  fi
  [ $# -eq 3 ] || { echo "$usage" >&2; exit 2; }
else
  [ $# -eq 4 ] || { echo "$usage" >&2; exit 2; }
  TOP="opt/mavergreen/$2"; set -- "$1" "$3" "$4"
fi
ARCHIVE="$1"; SHA="$2"; DEST="$3"
while [ "${DEST%/}" != "$DEST" ]; do DEST="${DEST%/}"; done
[ -n "$DEST" ] || { echo "$usage" >&2; exit 2; }
[ -f "$ARCHIVE" ] || die "no archive: $ARCHIVE"
ARCHIVE="$(cd "$(dirname "$ARCHIVE")" && pwd -P)/${ARCHIVE##*/}"
[ ! -L "$DEST" ] || die 'destination must not be a symlink'
_dp="$(cd -P "$(dirname "$DEST")" 2>/dev/null && pwd -P)" || die "no parent directory for $DEST"
DEST="$_dp/${DEST##*/}"

siblings=$_dp
if [ -n "$INSTALL_PREFIX" ]; then
  # spec: tests/clang22-install-test.sh -- links will resolve from PREFIX/clang22 after commit.
  siblings="$(cd -P "$INSTALL_PREFIX" && pwd -P)" || die "no installation prefix"
  [ "${_dp%/*}" = "$siblings/.install-products/clang22" ] && [ "$DEST" = "$_dp/tree" ] &&
    [ ! -e "$DEST" ] || die "expected a fresh installer staging directory"
  triple=x86_64-unknown-linux-gnu
  for lib in "llvm22/$triple/lib/libLLVM.so" "libcxx22/lib/$triple/libc++.so.1" "libcxx22/lib/$triple/libc++abi.so.1"; do
    dir="$siblings/${lib%/*}"
    [ "$(cd -P "$dir" && pwd -P)" = "$dir" ] && inside "$dir" "$siblings/$lib" &&
      [ -f "$siblings/$lib" ] && [ -s "$siblings/$lib" ] || die "missing or invalid installed $lib"
  done
elif [ -n "$SPLIT" ]; then
  [ "$DEST" = "$_dp/clang22" ] && [ ! -e "$DEST" ] || die "expected a fresh clang22 destination"
fi

tmp="$(mktemp -d "$_dp/${DEST##*/}.tmp.XXXXXX")" || die "cannot make a scratch directory beside $DEST"
trap 'chmod -R u+w "$tmp" 2>/dev/null; rm -rf "$tmp"' EXIT
trap 'exit 130' INT
trap 'exit 143' TERM

tar -tzf "$ARCHIVE" > "$tmp/names" 2> "$tmp/err" || die "cannot list $ARCHIVE: $(head -1 "$tmp/err")"
tar -tvzf "$ARCHIVE" 2> "$tmp/err" | awk '{ print $1 }' > "$tmp/modes" || die "cannot list $ARCHIVE: $(head -1 "$tmp/err")"
[ "$(wc -l < "$tmp/names")" -eq "$(wc -l < "$tmp/modes")" ] || die "the archive's listings disagree (a name with a newline?)"
awk -v top="$TOP" -v stamp="$STAMP" -v out="$tmp/entries" '
  function norm(s) {
    while (sub(/^\.\//, "", s)) {}
    while (sub(/\/\.\//, "/", s)) {}
    while (sub(/\/\/+/, "/", s)) {}
    sub(/\/\.$/, "", s); sub(/\/$/, "", s)
    return s
  }
  function no(msg) { print msg; bad = 1; exit 1 }
  NR == FNR { mode[FNR] = $0; next }
  {
    raw = $0; n = norm(raw); m = mode[FNR]; ty = substr(m, 1, 1)
    if (n ~ /^\// || ("/" n "/") ~ /\/\.\.\//) no("unsafe or duplicate archive entry: " raw)
    if (n in seen) no("unsafe or duplicate archive entry: " raw)
    seen[n] = 1
    if (ty == "d" && n != top && index(top "/", n "/") == 1) next
    if (n == top) rel = "."
    else if (index(n, top "/") == 1) rel = substr(n, length(top) + 2)
    else no("entry outside product prefix: " raw)
    if (rel == "." && ty != "d") no("product prefix is not a directory")
    if (rel == stamp || (ty != "-" && ty != "d" && ty != "l")) no("unsupported archive entry: " raw)
    if (substr(m, 4, 1) ~ /[sS]/ || substr(m, 7, 1) ~ /[sS]/ || substr(m, 10, 1) ~ /[tT]/) no("special permission bits: " raw)
    sel[n] = ty; rels[++k] = rel; types[k] = ty; modes[k] = m; names[k] = n
  }
  END {
    if (bad) exit 1
    if (k == 0) { print "empty product archive"; exit 1 }
    for (i = 1; i <= k; i++) {
      p = names[i]
      while (sub(/\/[^\/]*$/, "", p)) if (sel[p] == "l") { print "entry beneath a symlink: " names[i]; exit 1 }
      print types[i] "\t" modes[i] "\t" rels[i] > out
    }
  }' "$tmp/modes" "$tmp/names" > "$tmp/why" || die "$(head -1 "$tmp/why")"

mkdir "$tmp/x"
(cd "$tmp/x" && tar -xzf "$ARCHIVE") 2> "$tmp/err" || die "cannot unpack $ARCHIVE: $(head -1 "$tmp/err")"
new="$tmp/x/$TOP"
[ -d "$new" ] && [ ! -L "$new" ] || die 'product prefix is not a directory'
if [ -n "$THIN" ]; then
  . "$(cd "$(dirname "$0")" && pwd)/lib/mach-interface.sh"
  while IFS="$tab" read -r ty mo rel; do
    [ "$ty" = - ] && [ "$(shipyard_mach_kind "$new/$rel")" = fat ] || continue
    _ta="$("$LIPO" -info "$new/$rel" 2> "$tmp/err")" || die "$LIPO -info cannot read $rel: $(head -1 "$tmp/err")"
    _ta="$(printf '%s\n' "$_ta" | sed -n 's/.*: //p')"
    set -- $_ta
    [ $# -gt 1 ] || continue
    case " $_ta " in *" $THIN "*) ;; *) die "$rel has no $THIN slice, only $*" ;; esac
    "$LIPO" "$new/$rel" -thin "$THIN" -output "$tmp/thin" 2> "$tmp/err" || die "$LIPO -thin $THIN failed on $rel: $(head -1 "$tmp/err")"
    chmod u+w "$new/$rel" && cat "$tmp/thin" > "$new/$rel" || die "cannot thin $rel in place"
    rm -f "$tmp/thin"
  done < "$tmp/entries"
fi
while IFS="$tab" read -r ty mo rel; do
  [ "$ty" = - ] || continue
  chmod "$(printf '%s\n' "$mo" | awk '{ s = ""; split("u g o", w, " "); for (i = 0; i < 3; i++) { b = substr($0, 2 + 3 * i, 3); gsub(/-/, "", b); s = s (i ? "," : "") w[i + 1] "=" b } print s }')" "$new/$rel"
done < "$tmp/entries"

# spec: tests/clang22-links-test.sh -- validate the final location while the new tree is still private
clang_link() {
  [ -n "$SPLIT" ] || return 1
  _owner=llvm22
  _triple=x86_64-unknown-linux-gnu
  case "$2" in
    bin/*/*) return 1 ;;
    bin/*)
      if [ "$2" = bin/lipo ] || [ "$2" = bin/strip ]; then
        _entry="$_triple/bin/llvm-${2#bin/}"
      else
        _entry="$_triple/$2"
      fi ;;
    include/llvm|include/llvm-c|lib/libLTO.so|lib/libLLVM.so.22.1) _entry="$_triple/$2" ;;
    lib/libc++.so.1|lib/libc++abi.so.1) _owner=libcxx22; _entry="lib/$_triple/${2#lib/}" ;;
    *) return 1 ;;
  esac
  _base="$siblings/$_owner/$_triple"
  if [ "$_owner" = libcxx22 ]; then _base="$siblings/$_owner/lib/$_triple"; fi
  if [ -n "$INSTALL_PREFIX" ]; then
    case "$2" in
      bin/*) [ -f "$siblings/$_owner/$_entry" ] && [ -x "$siblings/$_owner/$_entry" ] || return 1 ;;
    esac
  fi
  [ "$(readlink "$1/$2")" = "../../$_owner/$_entry" ] &&
    [ "$(cd -P "$_base" && pwd -P)" = "$_base" ] &&
    inside "$_base" "$siblings/$_owner/$_entry"
}

links() {
  _lr="$(cd -P "$1" && pwd -P)"
  while IFS="$tab" read -r ty mo rel; do
    [ "$ty" = l ] || continue
    case "$(readlink "$1/$rel")" in /*) die "absolute symlink: $rel" ;; esac
    inside "$_lr" "$1/$rel" || clang_link "$1" "$rel" || die "symlink escapes product: $rel"
  done < "$tmp/entries"
}

compare() {  # $1 = cached tree: every archive entry in it matches the unpacked archive
  _cr="$(cd -P "$1" && pwd -P)"
  while IFS="$tab" read -r ty mo rel; do
    [ "$rel" != . ] || continue
    p="$1/$rel"; q="${rel%/*}"
    while [ "$q" != "$rel" ] && [ -n "$q" ]; do
      [ ! -L "$1/$q" ] || die "cached parent became a symlink: $rel"
      case "$q" in */*) q="${q%/*}" ;; *) break ;; esac
    done
    case "$ty" in
      l) [ -L "$p" ] && [ "$(readlink "$p")" = "$(readlink "$new/$rel")" ] || die "cached link changed: $rel" ;;
      d) [ -d "$p" ] && [ ! -L "$p" ] || die "cached directory changed: $rel" ;;
      -) [ -f "$p" ] && [ ! -L "$p" ] && [ "$(ls -ld "$p" | cut -c1-10)" = "$(ls -ld "$new/$rel" | cut -c1-10)" ] \
           || die "cached file type/mode changed: $rel"
         inside "$_cr" "$p" || die "cached parent escapes product: $rel"
         cmp -s "$new/$rel" "$p" || die "cached file contents changed: $rel" ;;
    esac
  done < "$tmp/entries"
  links "$1"
}

links "$new"
if [ -f "$DEST/$STAMP" ] && [ ! -L "$DEST/$STAMP" ] && [ "$(cat "$DEST/$STAMP")" = "$SHA" ]; then
  compare "$DEST"
  trust "$SHA" "$DEST"
  exit 0
fi
printf '%s\n' "$SHA" > "$new/$STAMP"
if [ -e "$DEST" ]; then mv "$DEST" "$tmp/old" || die "cannot move $DEST aside"; fi
if ! mv "$new" "$DEST"; then
  [ ! -e "$tmp/old" ] || mv "$tmp/old" "$DEST"
  die "cannot move the new tree to $DEST"
fi
trust "$SHA" "$DEST"
