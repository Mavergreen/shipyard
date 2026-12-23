#!/bin/sh
# platform: host-agnostic -- pkg_read.sh (stevedore, gzip, cpio) reads each pkg; CI runs it on Linux and a Mac
#   usage: smoke-key.sh FILE...
#          Prints one sha256 for what modern-smoke uses from the build: FILEs in any order and under any
#          name. A pkg (a xar archive) is keyed by its metadata (each Distribution and PackageInfo), each
#          component's Payload listing (path, mode, uid, gid), every payload file's bytes (a symlink's
#          target), every Scripts file and every other file the pkg carries (its Resources). Any other
#          FILE is keyed by its bytes.
#          Two builds of one tree differ only in the run's own version, so only these are normalised, each
#          to a placeholder, where the value is exactly a component's version or the CFBundleVersion of a
#          bundle whose CFBundleShortVersionString is one: in Distribution and PackageInfo, a version=,
#          CFBundleShortVersionString= or CFBundleVersion= attribute, and the text of <title>; in an XML
#          .plist payload file, the <string> of a CFBundleShortVersionString, CFBundleVersion or version
#          key; in dev.mavergreen.base's listing, a path segment that is its version. No other byte is
#          rewritten: a min-OS, a launchd argument or a binary that carries the version keys as it is, and
#          the smoke runs again. The Bom and every mtime are left out: both carry SOURCE_DATE_EPOCH, the
#          commit time, and a squash merge is a newer commit than the PR head.
#          A path holding a newline is refused, not keyed.
#          With SMOKE_KEY_LINES=FILE, the lines hashed are written there too, so two runs can be diffed.
#          Exit 1 when a FILE cannot be read (nothing is printed), 2 on a usage error.
# spec: tests/smoke-key-test.sh
set -eu
LC_ALL=C; export LC_ALL
SELF="$(cd "$(dirname "$0")" && pwd)"
[ $# -ge 1 ] || { echo "usage: smoke-key.sh FILE..." >&2; exit 2; }
T=""
die() { echo "smoke-key: $*" >&2; [ -z "$T" ] || : > "$T/failed"; exit 1; }
if command -v sha256sum > /dev/null 2>&1; then
  sha() { sha256sum | cut -d' ' -f1; }
elif command -v shasum > /dev/null 2>&1; then
  sha() { shasum -a 256 | cut -d' ' -f1; }
else
  die "needs sha256sum or shasum"
fi
_tmp="${TMPDIR:-/tmp}"
T="$(mktemp -d "${_tmp%/}/smoke-key.XXXXXX")" || die "cannot make a temporary directory"
trap 'rm -rf "$T"' EXIT
trap 'exit 130' INT
trap 'exit 143' TERM
NL='
'
filesha() {
  [ -f "$1" ] && [ -r "$1" ] || die "cannot read $1"
  sha < "$1"
}
walk() {
  _wd=$1; shift
  (cd "$_wd" && find . -name "*$NL*" -print) > "$T/nl" || die "cannot list $_wd"
  [ ! -s "$T/nl" ] || die "$_wd holds a path with a newline, which is not keyed"
  (cd "$_wd" && find . "$@" -print) | sort
}

REPL='
function load(f,   l, t) {
  while ((getline l < f) > 0) { t = index(l, "\t"); n++; tok[n] = substr(l, 1, t - 1); ph[n] = substr(l, t + 1) }
}
function swap(s, a, b,   i, out) {
  out = ""
  while ((i = index(s, a)) > 0) { out = out substr(s, 1, i - 1) b; s = substr(s, i + length(a)) }
  return out s
}
function attrs(s,   k, a) {
  for (k = 1; k <= n; k++)
    for (a = 1; a <= 3; a++) s = swap(s, " " at[a] "=\"" tok[k] "\"", " " at[a] "=\"" ph[k] "\"")
  return s
}
function title(s,   i, j, mid, k) {
  i = index(s, "<title>"); j = index(s, "</title>")
  if (i == 0 || j <= i) return s
  mid = substr(s, i + 7, j - i - 7)
  for (k = 1; k <= n; k++) mid = swap(mid, tok[k], ph[k])
  return substr(s, 1, i + 6) mid substr(s, j)
}
BEGIN { load(TOKENS); at[1] = "version"; at[2] = "CFBundleShortVersionString"; at[3] = "CFBundleVersion"
        keyed["version"] = keyed["CFBundleShortVersionString"] = keyed["CFBundleVersion"] = 1 }
MODE == "text" { print title(attrs($0)); next }
{
  line = $0; out = ""
  while (match(line, /<key>[^<]*<\/key>|<string>[^<]*<\/string>|<(true|false|integer|real|date|data|array|dict)[ \/>]/)) {
    m = substr(line, RSTART, RLENGTH); out = out substr(line, 1, RSTART - 1); line = substr(line, RSTART + RLENGTH)
    if (m ~ /^<key>/) { last = substr(m, 6, length(m) - 11); out = out m; continue }
    if (m ~ /^<string>/ && (last in keyed)) {
      v = substr(m, 9, length(m) - 17)
      for (k = 1; k <= n; k++) if (v == tok[k]) { m = "<string>" ph[k] "</string>"; break }
    }
    last = ""; out = out m
  }
  print out line
}'

pkg_key() {
  p=$1; d=$2
  sh "$SELF/pkg_read.sh" expand "$p" "$d/x" > /dev/null || die "cannot expand $p"
  facts="$(sh "$SELF/pkg_read.sh" facts "$d/x")" || die "cannot read the facts of $p"
  printf '%s\n' "$facts" | awk '$1 == "component" && $3 == "version" { print $2 "\t" $4 }' > "$d/versions"
  : > "$d/tok"
  while IFS="$(printf '\t')" read -r id v; do
    printf '%s\t@VERSION:%s@\n' "$v" "$id" >> "$d/tok"
    for info in "$d"/x/*/PackageInfo "$d/x/PackageInfo" "$d/x/Distribution"; do
      [ -f "$info" ] || continue
      awk -v v="$v" -v id="$id" '
        { s = $0
          while (match(s, /CFBundleShortVersionString="[^"]*" CFBundleVersion="[^"]*"/)) {
            m = substr(s, RSTART, RLENGTH); s = substr(s, RSTART + RLENGTH)
            split(m, q, "\"")
            if (q[2] == v) print q[4] "\t@BUNDLEVERSION:" id "@"
          } }' "$info" >> "$d/tok"
    done
  done < "$d/versions"
  awk -F '\t' '{ print length($1) "\t" $0 }' "$d/tok" | sort -u | sort -t "$(printf '\t')" -k1,1nr -k2 | cut -f2- > "$d/tokens"
  base="$(awk -F '\t' '$1 == "dev.mavergreen.base" { print $2 }' "$d/versions")"
  basepath='{ n = split($0, s, "/"); o = s[1]; for (i = 2; i <= n; i++) o = o "/" (s[i] == b ? "@BASE@" : s[i]); print o }'
  walk "$d/x" -type f > "$d/all"
  [ ! -e "$T/failed" ] || exit 1
  {
    for meta in "$d/x/Distribution" "$d/x/PackageInfo" "$d"/x/*/PackageInfo; do
      [ -f "$meta" ] || continue
      echo "meta ${meta#"$d/x/"}"
      awk -v TOKENS="$d/tokens" -v MODE=text "$REPL" "$meta"
    done
    while IFS= read -r f; do
      case "$f" in
        (./Distribution|./PackageInfo|./Payload|./Bom|./*/PackageInfo|./*/Payload|./*/Bom|./Scripts/*|./*/Scripts/*) continue ;;
      esac
      echo "extra $f $(filesha "$d/x/$f")"
    done < "$d/all"
    printf '%s\n' "$facts" | awk '$1 == "component" && $3 == "version" { print $2 }' > "$d/ids"
    while read -r id; do
      echo "component $id"
      lst="$(sh "$SELF/pkg_read.sh" list "$d/x" "$id")" || die "cannot list $id in $p"
      if [ "$id" = dev.mavergreen.base ] && [ -n "$base" ]; then
        printf '%s\n' "$lst" | awk -v b="$base" 'BEGIN { FS = OFS = "\t" } { n = split($1, s, "/"); o = s[1]; for (i = 2; i <= n; i++) o = o "/" (s[i] == b ? "@BASE@" : s[i]); $1 = o; print }'
      else
        printf '%s\n' "$lst"
      fi
      rm -rf "$d/p"
      sh "$SELF/pkg_read.sh" payload "$d/x" "$id" "$d/p" > /dev/null || die "cannot unpack $id in $p"
      walk "$d/p" \( -type f -o -type l \) > "$d/files"
      [ ! -e "$T/failed" ] || exit 1
      while IFS= read -r f; do
        shown=$f
        if [ "$id" = dev.mavergreen.base ] && [ -n "$base" ]; then
          shown="$(printf '%s\n' "$f" | awk -v b="$base" "$basepath")"
        fi
        if [ -L "$d/p/$f" ]; then
          echo "link $shown $(readlink "$d/p/$f")"
        else
          case "$f" in
            (*.plist)
              [ -f "$d/p/$f" ] || die "cannot read $f in $id"
              if [ "$(head -c 5 "$d/p/$f")" = "<?xml" ]; then
                echo "plist $shown $(awk -v TOKENS="$d/tokens" -v MODE=plist "$REPL" "$d/p/$f" | sha)"
                continue
              fi ;;
          esac
          echo "file $shown $(filesha "$d/p/$f")"
        fi
      done < "$d/files"
      for c in "$d"/x/*/PackageInfo "$d/x/PackageInfo"; do
        [ -f "$c" ] || continue
        grep -q "identifier=\"$id\"" "$c" || continue
        s="$(dirname "$c")/Scripts"
        [ -d "$s" ] || continue
        walk "$s" -type f > "$d/scripts"
        while IFS= read -r f; do echo "script $id $f $(filesha "$s/$f")"; done < "$d/scripts"
      done
    done < "$d/ids"
  } > "$d/lines"
  [ ! -e "$T/failed" ] || exit 1
  [ -z "${SMOKE_KEY_LINES:-}" ] || cat "$d/lines" >> "$SMOKE_KEY_LINES"
  sha < "$d/lines"
}

[ -z "${SMOKE_KEY_LINES:-}" ] || : > "$SMOKE_KEY_LINES"
i=0
for p in "$@"; do
  i=$((i + 1))
  mkdir "$T/$i"
  [ -f "$p" ] && [ -r "$p" ] || die "cannot read $p"
  if [ "$(head -c 4 "$p")" = "xar!" ]; then
    pkg_key "$p" "$T/$i" >> "$T/keys" || : > "$T/failed"
  else
    k="$(filesha "$p")" || : > "$T/failed"
    [ -z "${SMOKE_KEY_LINES:-}" ] || echo "other $k" >> "$SMOKE_KEY_LINES"
    printf 'other %s\n' "$k" | sha >> "$T/keys"
  fi
  [ ! -e "$T/failed" ] || exit 1
done
sort "$T/keys" | sha
