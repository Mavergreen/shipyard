#!/bin/sh
# platform: host-agnostic -- Mach-O is read with the pinned clang22's llvm tools; --run starts programs only on a Mac of the archive's arch
#   usage: check-standalone-archive.sh [--run | --native-execution-out NEW_FILE] [--plist PLIST] [--repo DIR] [--defer-unused] [--extract-out NEW_DIR] [--checks-out NEW_FILE] ARCHIVE
#          Judges a standalone archive, SHORT-VERSION-macos-ARCH.tar.gz (ARCH universal, x86_64 or
#          arm64; SHORT runs to the first hyphen before a digit). Findings, each on its own line:
#          an entry outside the one top directory SHORT-VERSION/; the pkg's manifest
#          (mavergreen.plist), an updater (*-updater.app), a launchd job, or pkg install scripts or
#          metadata at the top; an AppleDouble entry; a symlink into /usr/local/mavergreen; a script
#          (#!) or other text file naming /usr/local/mavergreen; a Mach-O whose loads, rpaths or
#          install name are not under /usr/lib, /System, @rpath, @loader_path or @executable_path,
#          whatever --plist declares; a Mach-O slice, a static archive's too, that does not record its
#          arch's pinned minos and SDK (scripts/sdk-pins.sh, read by macho-slices.sh), unless its bytes
#          are a pinned third-party file. --plist PLIST is the product's staged mavergreen.plist: a script
#          or text file may then name /usr/local/mavergreen/S where S, a whole path component, is in
#          its requires (SHORT or SHORT>=FLOOR, read by scripts/lib/requires.sh with fetch_stevedore.sh's
#          stevedore); naming the archive's own SHORT is a self-reference, and any other S an
#          undeclared dependency. A Mach-O or other binary file holding the string, and documentation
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
#          the pkg installs that file at, /usr/local/mavergreen/SHORT/<path>; any other name stays a
#          finding, and its unused entries are judged as standalone-text's, "standalone-install-name
#          used: <glob>" with --defer-unused. "- sdk-pin:<glob>: <reason>" turns the SDK finding of a
#          Mach-O into a warning when <glob> matches SHORT-VERSION/<path>, as conformance spells it, or
#          the path the pkg installs it at. Mach-O is read by scripts/lib/mach-interface.sh and
#          macho-slices.sh; with no OTOOL, LIPO or NM set and no installed clang22, the
#          pinned one comes from fetch_clang22.sh. --run, on a Mac that runs ARCH natively, unpacks
#          under a directory with a space and starts every bin/ entry with --version, finding any that
#          dyld cannot start. Execution requires matching measured hardware and process architectures.
#          Elsewhere it reports the skip; an unknown Darwin hardware architecture blocks execution.
#          Exit 0 with no findings, 1 with any, 2 on a usage or naming error, a PLIST that cannot be
#          read, a DIR that is not one or declares an entry deviations.sh refuses, or a reader that
#          cannot read a Mach-O.
#          --extract-out exposes the validated top directory only after all checks succeed,
#          preserving extracted modes; an existing destination is never replaced.
#          --checks-out captures completed shape, text, install-name, requirement and relocation verdicts before the aggregate exit.
#          --native-execution-out runs only physical, direct Mach-O bin/ entries and binds their
#          launch outcomes to the frozen archive digest and observed host. Its x86_64 scope is Mavericks.
# spec: tests/check-standalone-archive-test.sh and tests/policy-standalone-extract-test.sh
set -eu
SELF="$(cd "$(dirname "$0")" && pwd)"
. "$SELF/lib/standalone-tree.sh"
. "$SELF/lib/tree-entries.sh"
usage='usage: check-standalone-archive.sh [--run | --native-execution-out NEW_FILE] [--plist PLIST] [--repo DIR] [--defer-unused] [--extract-out NEW_DIR] [--checks-out NEW_FILE] ARCHIVE'
run=no; plist=""; repo=.; defer=no; extract_out=;checks_out=;native_out=;out_lock=
while [ $# -gt 1 ]; do
  case "$1" in
    --native-execution-out) [ -n "${2:-}" ] && [ -z "$native_out" ] && [ "$run" = no ] || { echo "$usage" >&2;exit 2; };native_out=$2;run=native;shift 2;;
    --checks-out) [ -n "${2:-}" ] && [ -z "$checks_out" ] || { echo "$usage" >&2;exit 2; };checks_out=$2;shift 2;;
    --extract-out) [ -n "${2:-}" ] && [ -z "$extract_out" ] || { echo "$usage" >&2;exit 2; };extract_out=$2;shift 2;;
    --run) [ "$run" != native ] || { echo "$usage" >&2;exit 2; };run=yes; shift ;;
    --defer-unused) defer=yes; shift ;;
    --plist) [ -n "${2:-}" ] || { echo "$usage" >&2; exit 2; }; plist="$2"; shift 2 ;;
    --repo) [ -n "${2:-}" ] || { echo "$usage" >&2; exit 2; }; repo="$2"; shift 2 ;;
    *) break ;;
  esac
done
[ $# -eq 1 ] || { echo "$usage" >&2; exit 2; }
case "$1" in -*) echo "$usage" >&2; exit 2 ;; esac
archive="$1"
[ -f "$archive" ] || { echo "check-standalone-archive: no archive at $archive" >&2; exit 2; }
if [ -n "$native_out" ];then
  native_parent=$(CDPATH='' cd "$(dirname "$native_out")" && pwd -P) || exit 2
  native_out=$native_parent/$(basename "$native_out")
  [ -w "$native_parent" ] && [ ! -e "$native_out" ] && [ ! -L "$native_out" ] || { echo 'check-standalone-archive: native execution output already exists' >&2;exit 2; }
fi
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
case "$short" in ''|-*|*[!a-z0-9-]*) short="" ;; esac
[ -n "$short" ] && [ "$short" != "$top" ] && [ -n "$ver" ] \
  || { echo "check-standalone-archive: $b does not read as <short>-<version>: the short name is lowercase, and the version follows the first hyphen before a digit" >&2; exit 2; }

if [ -n "$extract_out" ];then
  case "$extract_out" in /*);;*)extract_out=$PWD/$extract_out;;esac
  out_parent=$(CDPATH='' cd "$(dirname "$extract_out")" && pwd -P) || exit 2
  extract_out=$out_parent/$(basename "$extract_out")
  [ ! -e "$extract_out" ] && [ ! -L "$extract_out" ] || { echo 'check-standalone-archive: extraction output already exists' >&2;exit 2; }
  t=$(mktemp -d "$out_parent/.standalone-validated.XXXXXX") || exit 2
else t="$(mktemp -d "${TMPDIR:-/tmp}/check-standalone.XXXXXX")";fi
trap 'rc=$?;chmod -R u+w "$t" 2>/dev/null || :;rm -rf "$t";[ -z "$out_lock" ] || rmdir "$out_lock";exit "$rc"' EXIT
if [ -n "$extract_out" ];then
  mkdir "$extract_out.standalone-extract-lock" 2>/dev/null || { echo 'check-standalone-archive: extraction output is reserved' >&2;exit 2; }
  out_lock=$extract_out.standalone-extract-lock
  trap 'exit 130' INT
  trap 'exit 143' TERM
  [ ! -e "$extract_out" ] && [ ! -L "$extract_out" ] || exit 2
fi
if [ -n "$extract_out$native_out" ];then
  source_archive=$archive
  cp "$archive" "$t/observed.tar.gz" || exit 2
  archive=$t/observed.tar.gz
fi
if [ -n "$native_out" ];then
  source_digest=$(shasum -a 256 < "$archive") || exit 2
  source_digest=${source_digest%% *}
  : > "$t/native-results"
  native_os=-;native_release=-;native_kernel=-;native_process=-;native_hardware=-
fi
: > "$t/findings"
: > "$t/warnings"
: > "$t/text-findings"
: > "$t/name-findings"
shape=fail;text=not-applicable;name_result=not-applicable;requires_macho=pass
relocation_links=not-applicable;relocation_loads=pass;relocation_start=pass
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
_devs="$(sh "$SELF/deviations.sh" "$repo")" || { echo "check-standalone-archive: $repo/INGREDIENTS.md declares an entry deviations.sh refuses" >&2; exit 2; }
printf '%s\n' "$_devs" | awk '$1 == "standalone-text" { print ++n " " $2 }' > "$t/textdevs"
printf '%s\n' "$_devs" | awk '$1 == "standalone-install-name" { print ++n " " $2 }' > "$t/namedevs"
: > "$t/nameused"
: > "$t/textused"
: > "$t/used"
finding() { printf '%s\n' "$*" >> "$t/findings"; }
unreadable() {
  sed 's/^/  /' "$t/err" >&2
  _why="$(sed -n '/[^ ]/{s/^ *//;p;q;}' "$t/err")"
  echo "check-standalone-archive: $1${_why:+: $_why}" >&2
  exit 2
}
# spec: tests/check-standalone-archive-test.sh -- bind direct launch verdicts to an exact copied archive and ambient hardware.
native_result() {
  [ -z "$native_out" ] || printf 'result\trosetta-none\t%s\t%s\t%s\t%s\n' "$1" "$2" "$3" "$4" >> "$t/native-results"
}
native_report() {
  [ -n "$native_out" ] || return 0
  confirmed=$(shasum -a 256 < "$source_archive") || exit 2
  archived=$(shasum -a 256 < "$archive") || exit 2
  [ "${confirmed%% *}" = "$source_digest" ] && [ "${archived%% *}" = "$source_digest" ] || { echo 'check-standalone-archive: source archive changed during native execution review' >&2;exit 2; }
  [ -s "$t/native-results" ] || native_result blocked bin 'no launch could be observed after static verification' 'supply a statically valid archive'
  {
    printf 'schema\tshipyard-policy/v1\nidentity\tscope\tstandalone-direct-mach-o-launch\n'
    printf 'identity\tarchive-sha256\t%s\nidentity\tarchive-architecture\t%s\n' "$source_digest" "$arch"
    printf 'identity\thost-os\t%s\nidentity\thost-release\t%s\nidentity\thost-kernel\t%s\nidentity\thost-process-architecture\t%s\nidentity\thost-hardware-architecture\t%s\n' \
      "$native_os" "$native_release" "$native_kernel" "$native_process" "$native_hardware"
    cat "$t/native-results"
    awk 'END {printf "end\t%d\n", NR+8}' "$t/native-results"
  } > "$t/native-report"
  sh "$SELF/policy/format.sh" validate "$t/native-report" || exit 2
  (set -C; cat "$t/native-report" > "$native_out") || exit 2
}
report() {
  native_report
  if [ -n "$checks_out" ];then
    case "$shape:$text:$requires_macho" in
      fail:*) requires_result=not-applicable ;;
      *:fail:*) requires_result=fail ;;
      *:fail) requires_result=fail ;;
      *:exempt-with-record:*) requires_result=exempt-with-record ;;
      *:exempt-with-record) requires_result=exempt-with-record ;;
      *) requires_result=pass ;;
    esac
    case "$relocation_links:$text:$relocation_loads:$relocation_start" in
      *fail*) relocation=fail ;;
      not-applicable:*) relocation=not-applicable ;;
      *exempt-with-record*) relocation=exempt-with-record ;;
      *) relocation=pass ;;
    esac
    (set -C; printf '%s %s %s %s %s\n' "$shape" "$text" "$name_result" "$requires_result" "$relocation" > "$checks_out") || exit 2
  fi
  sed "s|^|check-standalone-archive: $b: |" "$t/used" "$t/warnings"
  nf="$(wc -l < "$t/findings" | tr -d ' ')"
  if [ "$nf" -gt 0 ]; then
    head -50 "$t/findings" | sed "s|^|check-standalone-archive: $b: |" >&2
    [ "$nf" -le 50 ] || echo "check-standalone-archive: $b: ... and $((nf - 50)) more" >&2
    echo "check-standalone-archive: $b: $nf finding(s); a standalone archive is the product's tree alone, and runs from wherever it is unpacked" >&2
    exit 1
  fi
}

tar -tzf "$archive" > "$t/list" 2> "$t/err" || { finding "tar cannot list it: $(head -1 "$t/err")"; report; }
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
entries="$(wc -l < "$t/list" | tr -d ' ')"
[ -n "$(awk -v top="$top" '{ e = $0; sub(/\/$/, "", e) } e == top || index(e, top "/") == 1 { print; exit }' "$t/list")" ] \
  || finding "it has no top directory $top/"

u="$t/with space"
mkdir "$u"
extract_flags=-xzf
# spec: tests/stage-pkg-from-archive-test.sh -- the validated handoff retains the modes that ordinary package staging previously extracted.
[ -z "$extract_out" ] || extract_flags=-xpzf
tar "$extract_flags" "$archive" -C "$u" 2> "$t/err" || { finding "tar cannot unpack it: $(head -1 "$t/err")"; report; }
X="$u/$top"
if [ ! -d "$X" ] || [ -L "$X" ];then finding "top directory $top is not a real directory";report;fi
shipyard_assert_known_tree_entries "$X" "$t/unsupported" || exit 2
if [ -d "$X" ]; then
  relocation_links=pass
  (cd "$X" && find . -type l) > "$t/link-paths" 2> "$t/err" || unreadable "cannot enumerate standalone links"
  LC_ALL=C sort "$t/link-paths" > "$t/links" || exit 2
  while IFS= read -r l; do
    tg="$(readlink "$X/$l" 2> "$t/err")" || unreadable "cannot read standalone link $l"
    relative=${l#./}
    case "$tg" in
      /usr/local/mavergreen|/usr/local/mavergreen/*)
        finding "$relative links to $tg, which only the pkg installs"; relocation_links=fail; continue ;;
      /System/*|/bin/*|/sbin/*|/usr/bin/*|/usr/sbin/*|/usr/lib/*) :;;
      /*) case "$relative" in bin/*)
        finding "$relative links to absolute path $tg; standalone bin links to product files must be relative"
        relocation_links=fail; continue ;;
      esac ;;
    esac
    case "$relative" in bin/*)
      if ! shipyard_standalone_resolve_link "$X" "$relative" archive > /dev/null;then
        finding "$relative links to $tg, which does not resolve inside the standalone tree or to a standard system path"
        relocation_links=fail
      fi ;;
    esac
  done < "$t/links"
  (cd "$X" && find . -type f) > "$t/file-paths" 2> "$t/err" || unreadable "cannot enumerate standalone files"
  LC_ALL=C sort "$t/file-paths" > "$t/files" || exit 2
else
  : > "$t/files"
fi
[ -s "$t/findings" ] || shape=pass

mg_strings() {  # $1 = path within the archive
  LC_ALL=C grep -q -F '/usr/local/mavergreen' "$X/$1" 2>/dev/null || return 0
  _hit="$(LC_ALL=C tr -c '[:print:]' '\n' < "$X/$1" | grep -F '/usr/local/mavergreen' | head -1 | cut -c1-120)" || _hit=""
  [ -z "$_hit" ] || printf 'warning: %s holds the string %s\n' "$1" "$_hit" >> "$t/warnings"
}
. "$SELF/lib/mach-nm.sh"
. "$SELF/lib/mach-interface.sh"
: > "$t/machos"
: > "$t/pinned"
while IFS= read -r f; do
  r="${f#./}"
  case "$(shipyard_mach_kind "$X/$r")" in
    thin|fat) printf '%s\n' "$r" >> "$t/machos"; printf '%s\n' "$r" >> "$t/pinned"; mg_strings "$r"; continue ;;
    archive) printf '%s\n' "$r" >> "$t/pinned"; mg_strings "$r"; continue ;;
  esac
  text_search_status=0
  LC_ALL=C grep -q -F '/usr/local/mavergreen' "$X/$r" 2> "$t/err" || text_search_status=$?
  case "$text_search_status" in
    0);;
    1)continue;;
    *)unreadable "cannot inspect standalone text $r";;
  esac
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
          k = (S == short) ? "self" : "undeclared"
          if ((k SUBSEP S) in seen) continue
          seen[k SUBSEP S] = 1
          where = "line " ln ": " substr(s, 1, 120)
          if (k == "self") print r " names /usr/local/mavergreen/" S ", the product'"'"'s own prefix: a self-reference (relocation bug) (" where ")"
          else if (S == "") print r " names /usr/local/mavergreen itself: an undeclared dependency (" where ")"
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
    cat "$t/hits" >> "$t/text-findings"
  fi
done < "$t/files"
while read -r _en _eg; do
  if [ "$defer" = yes ]; then
    grep -qx "$_en" "$t/textused" && printf 'standalone-text used: %s\n' "$_eg" >> "$t/used"
    continue
  fi
  grep -qx "$_en" "$t/textused" || printf "INGREDIENTS.md's standalone-text:%s excuses nothing in this archive; drop it\n" "$_eg" >> "$t/text-findings"
done < "$t/textdevs"
if [ -s "$t/text-findings" ];then
  cat "$t/text-findings" >> "$t/findings"
  text=fail
elif [ -s "$t/textused" ];then
  text=exempt-with-record
else
  text=pass
fi

nmacho="$(wc -l < "$t/machos" | tr -d ' ')"
if [ -s "$t/pinned" ] && [ -z "${OTOOL:-}${LIPO:-}${NM:-}" ] \
  && [ ! -x "${SHIPYARD_MG_PREFIX:-/usr/local/mavergreen}/clang22/bin/llvm-otool" ] \
  && [ ! -x "${SHIPYARD_MG_PREFIX:-/usr/local/mavergreen}/clang22-cross/bin/llvm-otool" ]; then
  cl="$(sh "$SELF/fetch_clang22.sh" "$SELF/../components/clang22" 2> "$t/err")" \
    || unreadable "no Mach-O reader: no OTOOL, no installed clang22, and fetch_clang22.sh could not fetch the pinned one"
  OTOOL="$cl/bin/llvm-otool"; LIPO="$cl/bin/llvm-lipo"; NM="$cl/bin/llvm-nm"; export OTOOL LIPO NM
fi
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
  awk -v r="$r" -v dg="$_ng" -v own="/$pr" '
    function ok(p) { return p ~ /^(\/usr\/lib\/|\/System\/|@rpath\/|@loader_path(\/|$)|@executable_path(\/|$))/ }
    function rest(k,   s, i) { s = ""; for (i = k; i <= NF; i++) s = s (s == "" ? "" : " ") $i; return s }
    $2 == "dylib" { p = rest(5); w = "loads " p }
    $2 == "id" { p = rest(3); w = "has the install name " p; has_id = 1 }
    $2 == "rpath" { p = rest(4); w = "has the rpath " p }
    ($2 == "dylib" || $2 == "id" || $2 == "rpath") && !ok(p) {
      if (!(w in a)) {
        o[++m] = w; a[w] = $1; c[w] = "F"
        family_path[w] = (p == "/usr/local/mavergreen" || index(p, "/usr/local/mavergreen/") == 1)
        if ($2 == "id") {
          c[w] = "D"
          if (dg != "") { used = 1; c[w] = (p == own) ? "W" : "A" }
        }
      } else if (index(" " a[w] " ", " " $1 " ") == 0) a[w] = a[w] "," $1
    }
    END {
      if (has_id) print "I"
      if (used) print "U"
      for (i = 1; i <= m; i++) {
        x = r " (" a[o[i]] ") " o[i]
        if (family_path[o[i]]) print "R " (c[o[i]] == "W" ? "exempt-with-record" : "fail")
        if (c[o[i]] == "W") print "W warning: " x ", excused by standalone-install-name:" dg
        else if (c[o[i]] == "A") print "D " x ": standalone-install-name:" dg " excuses only the file'"'"'s own install path; the name must be the file'"'"'s own install path " own
        else print c[o[i]] " " x ", outside /usr/lib, /System, @rpath, @loader_path and @executable_path"
      }
    }' "$t/mi" > "$t/mj"
  [ -z "$_nn" ] || ! grep -qx U "$t/mj" || echo "$_nn" >> "$t/nameused"
  sed -n 's/^F //p' "$t/mj" >> "$t/findings"
  sed -n 's/^D //p' "$t/mj" >> "$t/name-findings"
  sed -n 's/^W //p' "$t/mj" >> "$t/warnings"
  if grep -q '^[FD] ' "$t/mj";then relocation_loads=fail
  elif [ "$relocation_loads" = pass ] && grep -q '^W ' "$t/mj";then relocation_loads=exempt-with-record;fi
  if grep -qx 'R fail' "$t/mj";then requires_macho=fail
  elif [ "$requires_macho" = pass ] && grep -qx 'R exempt-with-record' "$t/mj";then requires_macho=exempt-with-record;fi
  if grep -q '^W ' "$t/mj";then name_result=exempt-with-record
  elif [ "$name_result" = not-applicable ] && grep -qx I "$t/mj";then name_result=pass;fi
done < "$t/machos"
while read -r _en _eg; do
  if [ "$defer" = yes ]; then
    grep -qx "$_en" "$t/nameused" && printf 'standalone-install-name used: %s\n' "$_eg" >> "$t/used"
    continue
  fi
  grep -qx "$_en" "$t/nameused" || printf "INGREDIENTS.md's standalone-install-name:%s excuses nothing in this archive; drop it\n" "$_eg" >> "$t/name-findings"
done < "$t/namedevs"
if [ -s "$t/name-findings" ];then
  cat "$t/name-findings" >> "$t/findings"
  name_result=fail
fi
for _d in clang22 clang22-cross; do
  _b="${SHIPYARD_MG_PREFIX:-/usr/local/mavergreen}/$_d/bin"
  [ -n "${OTOOL:-}" ] || [ ! -x "$_b/llvm-otool" ] || OTOOL="$_b/llvm-otool"
  [ -n "${LIPO:-}" ] || [ ! -x "$_b/llvm-lipo" ] || LIPO="$_b/llvm-lipo"
done
[ -z "${OTOOL:-}" ] || export OTOOL
[ -z "${LIPO:-}" ] || export LIPO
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
if [ "$run" != no ]; then
  # spec: tests/check-standalone-archive-test.sh -- only run tools from archives that pass static checks.
  [ ! -s "$t/findings" ] || report
  : > "$t/err"
  host_os=$(/usr/bin/uname -s 2> "$t/err") && host_process=$(/usr/bin/uname -m 2> "$t/err") || unreadable 'cannot identify the archive execution host'
  native_status=1
  if [ "$host_os" = Darwin ]; then
    . "$SELF/lib/host-arch.sh"
    native_status=0
    mavergreen_can_run_mach_native "$host_process" "$arch" /usr/sbin/sysctl 2> "$t/err" || native_status=$?
  fi
  case "$native_status" in 0|1) ;; *) unreadable 'cannot establish native hardware for archive execution' ;; esac
  if [ -n "$native_out" ];then
    native_os=$host_os;native_process=$host_process
    [ "$native_status" != 0 ] || native_hardware=$host_process
    native_kernel=$(/usr/bin/uname -r) || exit 2
    if [ "$host_os" = Darwin ];then
      # platform: guarded macOS-only call -- record the Darwin release only after observing Darwin.
      native_release=$(/usr/bin/sw_vers -productVersion) || exit 2
      if [ "$host_process" = x86_64 ];then
        sh "$SELF/policy/mavericks-runtime-host.sh" "$host_os" "$native_release" "$native_kernel" "$host_process" x86_64 ||
          native_status=1
      fi
    fi
  fi
  if [ "$native_status" = 1 ]; then
    native_result not-applicable bin 'this host is outside the archive native execution scope' -
    echo "check-standalone-archive: $b: --run: bin/ entries not run: this host ($host_os $host_process) does not run $arch macOS programs natively"
  elif [ -d "$X/bin" ]; then
    if [ -n "$native_out" ];then
      [ ! -L "$X/bin" ] || { native_result blocked bin 'bin is a symlink rather than a physical directory' 'select a physical bin directory';report;exit 2; }
      set -- "$X"/bin/* "$X"/bin/.[!.]* "$X"/bin/..?*
      : > "$t/native-executable-digests"
    else
      set -- "$X"/bin/*
    fi
    # spec: tests/check-standalone-archive-test.sh -- an archive filename cannot authorize starting a translated executable.
    native_index=0
    for f in "$@"; do
      native_index=$((native_index + 1))
      [ -f "$f" ] && [ -x "$f" ] || continue
      [ -z "$native_out" ] || [ ! -L "$f" ] || continue
      case "$(shipyard_mach_kind "$f")" in
        thin|fat)
          r="bin/${f##*/}"
          sh "$SELF/macho-slices.sh" --require-readable "$f" > "$t/slices" 2> "$t/err" || unreadable "cannot identify the executable slices of $r"
          if ! awk -v native="$host_process" '$1==native && $2=="EXECUTE"{found=1}END{exit !found}' "$t/slices"; then
            relocation_start=fail
            finding "$r has no native $host_process executable slice"
            if [ -n "$native_out" ];then
              encoded=$(printf '%s' "$r" | sh "$SELF/policy/format.sh" encode) || exit 2
              native_result fail "$encoded" 'the direct Mach-O program lacks a native executable slice' 'select an archive with the required architecture'
            fi
          elif [ -n "$native_out" ];then
            image_digest=$(shasum -a 256 < "$f") || exit 2
            printf '%s\t%s\n' "$native_index" "${image_digest%% *}" >> "$t/native-executable-digests"
          fi;;
      esac
    done
    [ ! -s "$t/findings" ] || report
    mkdir "$t/cwd"
    nran=0;native_incomplete=0;native_index=0
    for f in "$@"; do
      native_index=$((native_index + 1))
      r="bin/${f##*/}"
      if [ -n "$native_out" ];then
        evidence=$(awk -F '\t' -v n="$native_index" '$1==n{print $2}' "$t/native-executable-digests") || exit 2
        [ -n "$evidence" ] || continue
        encoded=$(printf '%s' "$r" | sh "$SELF/policy/format.sh" encode) || exit 2
        image_digest=
        if [ -f "$f" ] && [ -x "$f" ] && [ ! -L "$f" ];then image_digest=$(shasum -a 256 < "$f") || exit 2;fi
        if [ "${image_digest%% *}" != "$evidence" ];then
          native_result blocked "$encoded" 'a verified Mach-O program changed before execution' 'review an unchanged archive'
          report
          exit 2
        fi
      else
        [ -f "$f" ] && [ -x "$f" ] || continue
      fi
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
        if [ -n "$native_out" ];then
          native_result blocked "$encoded" 'the direct Mach-O launch did not complete before the timeout' 'review the execution separately'
          native_incomplete=1
        fi
      elif grep -q -E 'dyld|Library not loaded|image not found|Symbol not found' "$t/o" || [ "$rc" -ge 126 ]; then
        relocation_start=fail
        native_result fail "${encoded:-bin}" 'the direct Mach-O launch failed' 'review the startup diagnostic'
        finding "$r did not start from $u (exit $rc): $(grep -m 1 -E 'dyld|Library not loaded|image not found|Symbol not found' "$t/o" || head -1 "$t/o")"
      else
        native_result pass "${encoded:-bin}" 'the direct Mach-O program started with a native executable slice' -
        echo "check-standalone-archive: $b: --run: $r --version started (exit $rc)"
      fi
    done
    ran=", $nran bin/ entries started"
    [ "$nran" != 0 ] || native_result not-applicable bin 'the archive has no physical direct Mach-O bin entry' -
    [ "$native_incomplete" = 0 ] || { report;exit 2; }
  else
    native_result not-applicable bin 'the archive has no physical direct Mach-O bin entry' -
  fi
fi

report
if [ -n "$extract_out" ];then
  [ -d "$X" ] && [ ! -L "$X" ] && [ ! -e "$extract_out" ] && [ ! -L "$extract_out" ] || exit 2
  mv "$X" "$extract_out" || exit 2
fi
echo "check-standalone-archive: ok — $b: $short $ver ($arch), $entries entries, $nmacho Mach-O files read$ran${reqs:+, requires $reqs}"
