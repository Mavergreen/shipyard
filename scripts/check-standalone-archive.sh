#!/bin/sh
# platform: host-agnostic -- Mach-O is read with the pinned clang22's llvm tools; --run starts programs only on a Mac of the archive's arch
#   usage: check-standalone-archive.sh [--run] [--plist PLIST] [--repo DIR] [--bundled-list FILE] [--defer-unused] ARCHIVE
#          Judges a standalone archive, SHORT-VERSION-macos-ARCH.tar.gz (ARCH universal, x86_64 or
#          arm64; SHORT runs to the first hyphen before a digit). Findings, each on its own line:
#          an entry outside the one top directory SHORT-VERSION/; the pkg's manifest
#          (mavergreen.plist), an updater (*-updater.app), a launchd job, or pkg install scripts or
#          metadata at the top; an AppleDouble entry; two paths that differ only by case; a symlink into /usr/local/mavergreen; a script
#          (#!) or other text file naming /usr/local/mavergreen; a Mach-O whose loads, rpaths or
#          install name are not under /usr/lib, /System, @rpath, @loader_path or @executable_path,
#          whatever --plist declares; an x86_64 file whose @rpath/NAME load only an rpath of its
#          own that is @loader_path (or, in an executable, @executable_path) with no slash after it
#          would find, since 10.9's dyld ignores that form (a dylib is judged alone, not by the rpaths
#          of what loads it; check-pkg-linkage.sh reads those); a Mach-O slice, a static archive's too, that does not record its
#          arch's pinned minos and SDK (scripts/sdk-pins.sh, read by macho-slices.sh), unless its bytes
#          are a pinned third-party file. --plist PLIST is the product's staged mavergreen.plist: a script
#          or text file may then name /usr/local/mavergreen/S where S, a whole path component, is in
#          its requires (SHORT or SHORT>=FLOOR, read by scripts/lib/requires.sh with fetch_stevedore.sh's
#          stevedore); naming the archive's own SHORT is a self-reference, and any other S an
#          undeclared dependency. /usr/local/mavergreen/etc/SHORT and var/SHORT, the product's own
#          config and state homes that upgrades keep (QUEUE 260), are no finding; another product's are. A Mach-O or other binary file holding the string, and documentation
#          naming it (under share/man, share/doc or share/info, or a README*, LICENSE*, NOTICE* or
#          CHANGELOG* at any depth), is a warning on stdout, never a finding. DIR's (default .)
#          INGREDIENTS.md, read by deviations.sh, may declare "- standalone-text:<glob>: <reason>": a
#          script's or text file's findings naming /usr/local/mavergreen, for an archive path (relative
#          to SHORT-VERSION/) the shell case pattern <glob> matches, or for the path the pkg installs it
#          at (scripts/lib/standalone-tree.sh), become warnings; no other finding is
#          excused, and an entry excusing nothing is a finding; with --defer-unused it is not, and each
#          entry used is named on stdout instead, "standalone-text used: <glob>", for a caller judging
#          several archives (artifact-facts.sh). "- standalone-install-name:<glob>: <reason>", matched
#          the same ways, turns a dylib's install-name finding into a warning when the name is the path
#          the pkg installs that file at. A required product declared in the bundled list owns
#          its mapped files at /usr/local/mavergreen/REQUIRE/<relative path>. Any other name stays a
#          finding, and its unused entries are judged as standalone-text's, "standalone-install-name
#          used: <glob>" with --defer-unused. "- sdk-pin:<glob>: <reason>" turns the SDK finding of a
#          Mach-O into a warning when <glob> matches SHORT-VERSION/<path>, as conformance spells it, or
#          the path the pkg installs it at. Mach-O is read by scripts/lib/mach-interface.sh and
#          macho-slices.sh, through scripts/lib/mach-readers.sh: each reader the caller did not set,
#          nor sits beside an llvm- one it did, nor an installed clang22 has, comes from the pinned
#          clang22 fetch_clang22.sh gives. --run, on a Mac that runs ARCH natively, unpacks
#          under a directory with a space and starts every bin/ entry with --version, finding any that
#          dyld cannot start; elsewhere it says it did not run them.
#          Exit 0 with no findings, 1 with any, 2 on a usage or naming error, a PLIST that cannot be
#          read, a DIR that is not one or declares an entry deviations.sh refuses, or a reader that
#          cannot read a Mach-O.
# spec: tests/check-standalone-archive-test.sh
set -eu
SELF="$(cd "$(dirname "$0")" && pwd)"
. "$SELF/lib/standalone-tree.sh"
usage='usage: check-standalone-archive.sh [--run] [--plist PLIST] [--repo DIR] [--bundled-list FILE] [--defer-unused] ARCHIVE'
run=no; plist=""; repo=.; bundled=""; defer=no
while [ $# -gt 1 ]; do
  case "$1" in
    --run) run=yes; shift ;;
    --defer-unused) defer=yes; shift ;;
    --bundled-list) [ -f "${2:-}" ] || { echo "$usage" >&2; exit 2; }; bundled="$2"; shift 2 ;;
    --plist) [ -n "${2:-}" ] || { echo "$usage" >&2; exit 2; }; plist="$2"; shift 2 ;;
    --repo) [ -n "${2:-}" ] || { echo "$usage" >&2; exit 2; }; repo="$2"; shift 2 ;;
    *) break ;;
  esac
done
[ $# -eq 1 ] || { echo "$usage" >&2; exit 2; }
case "$1" in -*) echo "$usage" >&2; exit 2 ;; esac
archive="$1"
[ -f "$archive" ] || { echo "check-standalone-archive: no archive at $archive" >&2; exit 2; }
b="${archive##*/}"
case "$b" in
  *-macos-universal.tar.gz) arch=universal ;;
  *-macos-x86_64.tar.gz) arch=x86_64 ;;
  *-macos-arm64.tar.gz) arch=arm64 ;;
  *) echo "check-standalone-archive: $b is not named <short>-<version>-macos-<universal|x86_64|arm64>.tar.gz" >&2; exit 2 ;;
esac
top="${b%-macos-$arch.tar.gz}"
short="$(printf '%s\n' "$top" | sed 's/-[0-9].*//')"
ver="${top#"$short"-}"
# platform: bash 3.2 (/bin/sh on 10.9 and on macOS) matches a range in a shell pattern by the locale's
#           collation: under en_US.UTF-8, a-z holds A to Y and A-Z holds b to z, so one case is spelled out (QUEUE 408)
case "$short" in ''|-*|*[!abcdefghijklmnopqrstuvwxyz0-9-]*) short="" ;; esac
[ -n "$short" ] && [ "$short" != "$top" ] && [ -n "$ver" ] \
  || { echo "check-standalone-archive: $b does not read as <short>-<version>: the short name is lowercase, and the version follows the first hyphen before a digit" >&2; exit 2; }

t="$(mktemp -d "${TMPDIR:-/tmp}/check-standalone.XXXXXX")"
trap 'chmod -R u+w "$t" 2>/dev/null; rm -rf "$t"' EXIT
: > "$t/findings"
: > "$t/warnings"
reqs=""
if [ -n "$plist" ]; then
  [ -f "$plist" ] || { echo "check-standalone-archive: no mavergreen.plist at $plist" >&2; exit 2; }
  . "$SELF/lib/requires.sh"
  STEVEDORE="$(sh "$SELF/fetch_stevedore.sh")" || { echo "check-standalone-archive: no stevedore to read $plist with" >&2; exit 2; }
  mavergreen_requires "$STEVEDORE" "$plist" "$t/err" all > "$t/requires" \
    || { echo "check-standalone-archive: $short$(cat "$t/err")" >&2; exit 2; }
  reqs="$(sed 's/>=.*//' "$t/requires" | tr '\n' ' ' | sed 's/ $//')"
fi
[ -d "$repo" ] || { echo "check-standalone-archive: --repo $repo is not a directory" >&2; exit 2; }
bundled=${bundled:-$repo/packaging/$short.standalone-bundled}
_devs="$(sh "$SELF/deviations.sh" "$repo")" || { echo "check-standalone-archive: $repo/INGREDIENTS.md declares an entry deviations.sh refuses" >&2; exit 2; }
printf '%s\n' "$_devs" | awk '$1 == "standalone-text" { print ++n " " $2 }' > "$t/textdevs"
printf '%s\n' "$_devs" | awk '$1 == "standalone-install-name" { print ++n " " $2 }' > "$t/namedevs"
: > "$t/nameused"
: > "$t/textused"
: > "$t/used"
finding() { printf '%s\n' "$*" >> "$t/findings"; }
unreadable() {
  sed 's/^/  /' "$t/err" >&2
  _why="$(shipyard_mach_why "$t/err")"
  echo "check-standalone-archive: $1${_why:+: $_why}" >&2
  exit 2
}
report() {
  sed "s|^|check-standalone-archive: $b: |" "$t/used" "$t/warnings"
  nf="$(wc -l < "$t/findings" | tr -d ' ')"
  if [ "$nf" -gt 0 ]; then
    head -50 "$t/findings" | sed "s|^|check-standalone-archive: $b: |" >&2
    [ "$nf" -le 50 ] || echo "check-standalone-archive: $b: ... and $((nf - 50)) more" >&2
    echo "check-standalone-archive: $b: $nf finding(s); a standalone archive is the product's tree alone, and runs from wherever it is unpacked" >&2
    exit 1
  fi
}

# platform: macOS's bsdtar (libarchive 3) folds a ._NAME entry into NAME's metadata as it lists or unpacks, so an
#           AppleDouble entry never shows; its '!mac-ext' option turns that off. GNU tar has no --options, and
#           shows the entry anyway; so the option is used only where this tar accepts it (QUEUE 408)
macext=""
! tar --options '!mac-ext' -tzf "$archive" > /dev/null 2>&1 || macext='!mac-ext'
tar ${macext:+--options "$macext"} -tzf "$archive" > "$t/list" 2> "$t/err" || { finding "tar cannot list it: $(head -1 "$t/err")"; report; }
awk -v top="$top" '
  { e = $0; sub(/\/$/, "", e) }
  e != top && index(e, top "/") != 1 { print "it holds " e ", outside " top "/"; next }
  { r = substr(e, length(top) + 2); n = split(r, c, "/"); base = c[n] }
  base ~ /^\._/ { print "it holds an AppleDouble entry: " e }
  base == "mavergreen.plist" { print "it holds the pkg manifest " e ": the archive is the tree without it" }
  {
    for (i = 1; i <= n; i++) if (c[i] ~ /-updater\.app$/) {
      u = top; for (j = 1; j <= i; j++) u = u "/" c[j]
      if (!(u in seen)) { seen[u] = 1; print "it holds an updater, " u ": the standalone form has no updater" }
    }
  }
  r ~ /(^|\/)Library\/Launch(Agents|Daemons)\// { print "it holds a launchd job, " e ": LaunchAgents and LaunchDaemons are the pkg'"'"'s" }
  n == 1 && (base == "preinstall" || base == "postinstall" || base == "Scripts" || base == "PackageInfo" || base == "Bom" || base == "Payload" || base == "Distribution") {
    print "it holds a pkg install script or package metadata at its top: " e
  }' "$t/list" >> "$t/findings"
awk '
  { e = $0; sub(/\/$/, "", e); n = split(e, c, "/"); p = "" }
  {
    for (i = 1; i <= n; i++) {
      p = (i == 1) ? c[1] : p "/" c[i]; k = tolower(p)
      if (!(k in first)) first[k] = p
      else if (first[k] != p && !((k, p) in said)) {
        said[k, p] = 1
        print first[k] " and " p " differ only by case: a case-insensitive volume, the default on a Mac, unpacks them as one, so one is lost or tar fails"
      }
    }
  }' "$t/list" >> "$t/findings"
entries="$(wc -l < "$t/list" | tr -d ' ')"
[ -n "$(awk -v top="$top" '{ e = $0; sub(/\/$/, "", e) } e == top || index(e, top "/") == 1 { print; exit }' "$t/list")" ] \
  || finding "it has no top directory $top/"

u="$t/with space"
mkdir "$u"
tar ${macext:+--options "$macext"} -xzf "$archive" -C "$u" 2> "$t/err" || { finding "tar cannot unpack it: $(head -1 "$t/err")"; report; }
X="$u/$top"
if [ -d "$X" ]; then
  (cd "$X" && find . -type l | LC_ALL=C sort) > "$t/links" || exit 1
  while IFS= read -r l; do
    tg="$(readlink "$X/$l")" || continue
    case "$tg" in /usr/local/mavergreen|/usr/local/mavergreen/*) finding "${l#./} links to $tg, which only the pkg installs" ;; esac
  done < "$t/links"
  (cd "$X" && find . -type f | LC_ALL=C sort) > "$t/files" || exit 1
else
  : > "$t/files"
fi

mg_strings() {  # $1 = path within the archive
  LC_ALL=C grep -q -F '/usr/local/mavergreen' "$X/$1" 2>/dev/null || return 0
  _hit="$(LC_ALL=C tr -c '[:print:]' '\n' < "$X/$1" | grep -F '/usr/local/mavergreen' | head -1 | cut -c1-120)" || _hit=""
  [ -z "$_hit" ] || printf 'warning: %s holds the string %s\n' "$1" "$_hit" >> "$t/warnings"
}
. "$SELF/lib/mach-nm.sh"
. "$SELF/lib/mach-interface.sh"
. "$SELF/lib/mach-readers.sh"
: > "$t/machos"
: > "$t/pinned"
while IFS= read -r f; do
  r="${f#./}"
  case "$(shipyard_mach_kind "$X/$r")" in
    thin|fat) printf '%s\n' "$r" >> "$t/machos"; printf '%s\n' "$r" >> "$t/pinned"; mg_strings "$r"; continue ;;
    archive) printf '%s\n' "$r" >> "$t/pinned"; mg_strings "$r"; continue ;;
  esac
  LC_ALL=C grep -q -F '/usr/local/mavergreen' "$X/$r" 2>/dev/null || continue
  if [ "$(dd if="$X/$r" bs=2 count=1 2>/dev/null)" = '#!' ]; then
    kind=script
  elif LC_ALL=C tr -d '\000' < "$X/$r" | cmp -s - "$X/$r"; then
    kind=text
  else
    mg_strings "$r"; continue
  fi
  doc=no
  case "$r" in share/man/*|share/doc/*|share/info/*) doc=yes ;; esac
  case "${r##*/}" in README*|LICENSE*|NOTICE*|CHANGELOG*) doc=yes ;; esac
  if [ "$doc" = yes ]; then
    _hit="$(LC_ALL=C grep -n -F '/usr/local/mavergreen' "$X/$r" 2>/dev/null | head -1 | cut -c1-120)" || _hit=""
    printf 'warning: %s is documentation naming /usr/local/mavergreen (line %s)\n' "$r" "$(printf '%s' "$_hit" | sed 's/:/: /')" >> "$t/warnings"
    continue
  fi
  LC_ALL=C grep -n -F '/usr/local/mavergreen' "$X/$r" 2>/dev/null \
    | awk -v r="$r" -v kind="$kind" -v short="$short" -v reqs="$reqs" -v plist="$plist" '
      {
        n = index($0, ":"); ln = substr($0, 1, n - 1); s = substr($0, n + 1)
        if (plist == "") {
          if (!done) {
            done = 1
            if (kind == "script") print r " is a script naming /usr/local/mavergreen, which only the pkg installs (line " ln ": " substr(s, 1, 120) ")"
            else print r " names /usr/local/mavergreen, which only the pkg installs (line " ln ": " substr(s, 1, 120) ")"
          }
          next
        }
        rest = s
        while ((i = index(rest, "/usr/local/mavergreen")) > 0) {
          rest = substr(rest, i + 21); c = substr(rest, 1, 1)
          if (c ~ /[A-Za-z0-9._+-]/) continue
          S = ""
          if (c == "/") { match(substr(rest, 2), /^[A-Za-z0-9._+-]*/); S = substr(rest, 2, RLENGTH) }
          if (S != "" && index(" " reqs " ", " " S " ") > 0) continue
          if (S == "etc" || S == "var") {
            T = ""; r2 = substr(rest, 2 + RLENGTH)
            if (substr(r2, 1, 1) == "/") { match(substr(r2, 2), /^[A-Za-z0-9._+-]*/); T = substr(r2, 2, RLENGTH) }
            if (T == short) continue
            S = S "/" T
          }
          k = (S == short) ? "self" : "undeclared"
          if ((k SUBSEP S) in seen) continue
          seen[k SUBSEP S] = 1
          where = "line " ln ": " substr(s, 1, 120)
          if (k == "self") print r " names /usr/local/mavergreen/" S ", the product'"'"'s own prefix: a self-reference (relocation bug) (" where ")"
          else if (S == "") print r " names /usr/local/mavergreen itself: an undeclared dependency (" where ")"
          else if (S ~ /^(etc|var)\//) print r " names /usr/local/mavergreen/" S ", which is not this product'"'"'s own " substr(S, 1, 3) " directory (" short "): an undeclared dependency (" where ")"
          else print r " names /usr/local/mavergreen/" S ": an undeclared dependency; add " S " to the requires or drop the path (" where ")"
        }
      }' > "$t/hits"
  [ -s "$t/hits" ] || continue
  ex=""
  pr="$(shipyard_standalone_pkg_path "$short" "$r")"
  set -f
  while read -r _en _eg; do
    case "$r" in $_eg) ;; *) case "$pr" in $_eg) ;; *) continue ;; esac ;; esac
    echo "$_en" >> "$t/textused"
    [ -n "$ex" ] || ex="$_eg"
  done < "$t/textdevs"
  set +f
  if [ -n "$ex" ]; then
    sed "s|^|warning: excused by standalone-text:$ex: |" "$t/hits" >> "$t/warnings"
  else
    cat "$t/hits" >> "$t/findings"
  fi
done < "$t/files"
while read -r _en _eg; do
  if [ "$defer" = yes ]; then
    grep -qx "$_en" "$t/textused" && printf 'standalone-text used: %s\n' "$_eg" >> "$t/used"
    continue
  fi
  grep -qx "$_en" "$t/textused" || finding "INGREDIENTS.md's standalone-text:$_eg excuses nothing in this archive; drop it"
done < "$t/textdevs"

nmacho="$(wc -l < "$t/machos" | tr -d ' ')"
shipyard_mach_readers_resolve
if [ -s "$t/pinned" ] && [ -n "$SHIPYARD_MACH_UNRESOLVED" ]; then
  shipyard_mach_readers_fetch "$SELF" "$t/err" \
    || unreadable "no Mach-O reader for $SHIPYARD_MACH_UNRESOLVED: none set or beside one set, no installed clang22, and fetch_clang22.sh could not fetch the pinned one"
fi
bare_rpaths() {  # $1 = a Mach-O's path under $X; reads $t/mi
  _d="$X/$(dirname "$1")"
  for _a in $(awk '$1 ~ /^x86_64/ && $2 == "rpath" && NF == 4 && $4 ~ /^@(loader|executable)_path$/ && !s[$1]++ { print $1 }' "$t/mi"); do
    awk -v a="$_a" '
      function rest(k,   s, i) { s = ""; for (i = k; i <= NF; i++) s = s (s == "" ? "" : " ") $i; return s }
      $1 != a { next }
      $2 == "id" { lib = 1 }
      $2 == "rpath" { rp[++n] = rest(4) }
      $2 == "dylib" { p = rest(5); if (p ~ /^@rpath\//) ld[++m] = substr(p, 8) }
      END {
        for (i = 1; i <= n; i++) if (rp[i] ~ /^@loader_path(\/|$)/ || (!lib && rp[i] ~ /^@executable_path(\/|$)/)) {
          x = rp[i]; k = (x ~ /\//) ? "R" : "B"; sub(/^@(loader|executable)_path/, "", x); print k, (k == "B" ? rp[i] : x)
        }
        for (i = 1; i <= m; i++) print "L", ld[i]
      }' "$t/mi" > "$t/bare"
    _b="$(sed -n 's/^B //p' "$t/bare" | head -1)"
    [ -n "$_b" ] || continue
    sed -n 's/^L //p' "$t/bare" > "$t/bareld"
    sed -n 's/^R //p' "$t/bare" > "$t/barerp"
    while IFS= read -r _l; do
      [ -e "$_d/$_l" ] || continue
      _found=no
      while IFS= read -r _s; do [ ! -e "$_d$_s/$_l" ] || _found=yes; done < "$t/barerp"
      [ "$_found" = yes ] || echo "$1 ($_a) loads @rpath/$_l, which only its rpath $_b would find, and 10.9's dyld ignores it; write $_b/" >> "$t/findings"
    done < "$t/bareld"
  done
}
while IFS= read -r r; do
  rc=0; shipyard_mach_interface "$X/$r" > "$t/mi" 2> "$t/err" || rc=$?
  case "$rc" in
    0) ;;
    1) continue ;;
    *) unreadable "cannot read the Mach-O $r" ;;
  esac
  pr="$(shipyard_standalone_pkg_path "$short" "$r")"
  _nn=""; _ng=""
  set -f
  while read -r _en _eg; do
    case "$r" in $_eg) ;; *) case "$top/$r" in $_eg) ;; *) case "$pr" in $_eg) ;; *) continue ;; esac ;; esac ;; esac
    _nn="$_en"; _ng="$_eg"; break
  done < "$t/namedevs"
  set +f
  own="/$pr"
  if [ -n "$_ng" ] && [ -n "$reqs" ] && [ -f "$bundled" ]; then
    mapped=""
    while read -r dep dir || [ -n "$dep" ]; do
      [ -n "$dep" ] && shipyard_bundled_path "$dir" || continue
      case "$dep" in -*|*[!abcdefghijklmnopqrstuvwxyz0-9-]*) continue ;; esac
      case " $reqs " in *" $dep "*) ;; *) continue ;; esac
      case "$r" in "$dir"/*)
        [ -z "$mapped" ] || { echo "check-standalone-archive: $r has overlapping bundled owners" >&2; exit 2; }
        mapped="/$(shipyard_standalone_pkg_path "$dep" "${r#"$dir"/}")" ;;
      esac
    done < "$bundled"
    own=${mapped:-$own}
  fi
  awk -v r="$r" -v dg="$_ng" -v own="$own" '
    function ok(p) { return p ~ /^(\/usr\/lib\/|\/System\/|@rpath\/|@loader_path(\/|$)|@executable_path(\/|$))/ }
    function rest(k,   s, i) { s = ""; for (i = k; i <= NF; i++) s = s (s == "" ? "" : " ") $i; return s }
    $2 == "dylib" { p = rest(5); w = "loads " p }
    $2 == "id" { p = rest(3); w = "has the install name " p }
    $2 == "rpath" { p = rest(4); w = "has the rpath " p }
    ($2 == "dylib" || $2 == "id" || $2 == "rpath") && !ok(p) {
      if (!(w in a)) {
        o[++m] = w; a[w] = $1; c[w] = "F"
        if ($2 == "id" && dg != "") { used = 1; c[w] = (p == own) ? "W" : "A" }
      } else if (index(" " a[w] " ", " " $1 " ") == 0) a[w] = a[w] "," $1
    }
    END {
      if (used) print "U"
      for (i = 1; i <= m; i++) {
        x = r " (" a[o[i]] ") " o[i]
        if (c[o[i]] == "W") print "W warning: " x ", excused by standalone-install-name:" dg
        else if (c[o[i]] == "A") print "F " x ": standalone-install-name:" dg " excuses only the file'"'"'s own install path; the name must be the file'"'"'s own install path " own
        else print "F " x ", outside /usr/lib, /System, @rpath, @loader_path and @executable_path"
      }
    }' "$t/mi" > "$t/mj"
  [ -z "$_nn" ] || ! grep -qx U "$t/mj" || echo "$_nn" >> "$t/nameused"
  sed -n 's/^F //p' "$t/mj" >> "$t/findings"
  sed -n 's/^W //p' "$t/mj" >> "$t/warnings"
  bare_rpaths "$r"
done < "$t/machos"
while read -r _en _eg; do
  if [ "$defer" = yes ]; then
    grep -qx "$_en" "$t/nameused" && printf 'standalone-install-name used: %s\n' "$_eg" >> "$t/used"
    continue
  fi
  grep -qx "$_en" "$t/nameused" || finding "INGREDIENTS.md's standalone-install-name:$_eg excuses nothing in this archive; drop it"
done < "$t/namedevs"
. "$SELF/sdk-pins.sh"
. "$SELF/deviation-reason.sh"
printf '%s\n' "$_devs" | shipyard_deviation_facts > "$t/devfacts"
while IFS= read -r r; do
  rc=0; sh "$SELF/macho-slices.sh" "$X/$r" > "$t/slices" 2> "$t/err" || rc=$?
  case "$rc" in
    0) ;;
    1) continue ;;
    *) unreadable "cannot read the minos and SDK of the Mach-O $r" ;;
  esac
  shipyard_sdk_exempt_sha256 "$(shasum -a 256 "$X/$r" | awk '{print $1}')" && continue
  ex="$(shipyard_deviation_reason "$t/devfacts" sdk-pin "$top/$r")"
  [ -n "$ex" ] || ex="$(shipyard_deviation_reason "$t/devfacts" sdk-pin "$(shipyard_standalone_pkg_path "$short" "$r")")"
  while read -r _a _ft _mn _sd; do
    why="$(shipyard_sdk_rule "$_a" "$_ft" "$_mn" "$_sd")" && continue
    if [ -n "$ex" ]; then printf 'warning: %s: %s, excused by sdk-pin: %s\n' "$r" "$why" "$ex" >> "$t/warnings"
    else finding "$r: $why (sdk-pin)"; fi
  done < "$t/slices"
done < "$t/pinned"

ran=""
if [ "$run" = yes ]; then
  host=""
  if [ "$(uname -s)" = Darwin ]; then
    case "$(uname -m):$arch" in x86_64:universal|x86_64:x86_64|arm64:universal|arm64:arm64) host=yes ;; esac
  fi
  if [ -z "$host" ]; then
    echo "check-standalone-archive: $b: --run: bin/ entries not run: this host ($(uname -s) $(uname -m)) does not run $arch macOS programs natively"
  elif [ -d "$X/bin" ]; then
    mkdir "$t/cwd"
    nran=0
    for f in "$X"/bin/*; do
      [ -f "$f" ] && [ -x "$f" ] || continue
      r="bin/${f##*/}"
      rm -f "$t/timeout"
      (cd "$t/cwd" && exec env -i HOME="$t" PATH=/usr/bin:/bin "$f" --version) < /dev/null > "$t/o" 2>&1 &
      pid=$!
      (i=0; while kill -0 "$pid" 2>/dev/null; do i=$((i + 1)); if [ "$i" -gt 20 ]; then : > "$t/timeout"; kill -KILL "$pid" 2>/dev/null; exit 0; fi; sleep 1; done) &
      wd=$!
      rc=0; wait "$pid" || rc=$?
      kill "$wd" 2>/dev/null || :; wait "$wd" 2>/dev/null || :
      nran=$((nran + 1))
      if [ -f "$t/timeout" ]; then
        echo "check-standalone-archive: $b: --run: $r was still running after 20s and was stopped; it started"
      elif grep -q -E 'dyld|Library not loaded|image not found|Symbol not found' "$t/o" || [ "$rc" -eq 133 ] || [ "$rc" -eq 134 ]; then
        finding "$r did not start from $u (exit $rc): $(grep -m 1 -E 'dyld|Library not loaded|image not found|Symbol not found' "$t/o" || head -1 "$t/o")"
      else
        echo "check-standalone-archive: $b: --run: $r --version started (exit $rc)"
      fi
    done
    ran=", $nran bin/ entries started"
  fi
fi

report
echo "check-standalone-archive: ok — $b: $short $ver ($arch), $entries entries, $nmacho Mach-O files read$ran${reqs:+, requires $reqs}"
