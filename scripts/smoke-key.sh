#!/bin/sh
# platform: host-agnostic -- pkg_read.sh (stevedore, gzip, cpio) reads each pkg; CI runs it on Linux and a Mac
#   usage: smoke-key.sh PKG...
#          Prints one sha256 for what modern-smoke tests: every PKG's metadata (each Distribution and
#          PackageInfo), each component's Payload listing (path, mode, uid, gid), every payload file's
#          bytes (a symlink's target) and every Scripts file's bytes, PKGs in any order and under any
#          name. Two builds of one tree differ only in the run's own version, so only metadata is
#          normalised: in Distribution and PackageInfo each component's version, and the
#          CFBundleVersion of a bundle whose CFBundleShortVersionString is a component's version,
#          become placeholders; in an XML .plist payload file, so does a <string> that is exactly one
#          of those; in dev.mavergreen.base's listing, so does a path segment that is its version.
#          No other byte is rewritten: a Mach-O or other file that embeds the version hashes as it is,
#          and so differs, and the smoke runs again. The Bom and every mtime are left out: both carry
#          SOURCE_DATE_EPOCH, the commit time, and a squash merge is a newer commit than the PR head.
#          With SMOKE_KEY_LINES=FILE, the lines hashed are written there too, so two runs can be diffed.
#          Exit 1 when a PKG cannot be read (nothing is printed), 2 on a usage error.
# spec: tests/smoke-key-test.sh
set -eu
LC_ALL=C; export LC_ALL
SELF="$(cd "$(dirname "$0")" && pwd)"
[ $# -ge 1 ] || { echo "usage: smoke-key.sh PKG..." >&2; exit 2; }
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

REPL='
function load(f,   l, t) {
  while ((getline l < f) > 0) { t = index(l, "\t"); n++; tok[n] = substr(l, 1, t - 1); ph[n] = substr(l, t + 1) }
}
function swap(s, a, b,   i, out) {
  out = ""
  while ((i = index(s, a)) > 0) { out = out substr(s, 1, i - 1) b; s = substr(s, i + length(a)) }
  return out s
}
BEGIN { load(TOKENS) }
{
  for (k = 1; k <= n; k++) {
    if (MODE == "text") $0 = swap($0, tok[k], ph[k])
    else if (MODE == "plist") $0 = swap($0, "<string>" tok[k] "</string>", "<string>" ph[k] "</string>")
  }
  print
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
  {
    for meta in "$d/x/Distribution" "$d/x/PackageInfo" "$d"/x/*/PackageInfo; do
      [ -f "$meta" ] || continue
      echo "meta ${meta#"$d/x/"}"
      awk -v TOKENS="$d/tokens" -v MODE=text "$REPL" "$meta"
    done
    printf '%s\n' "$facts" | awk '$1 == "component" && $3 == "version" { print $2 }' | while read -r id; do
      echo "component $id"
      lst="$(sh "$SELF/pkg_read.sh" list "$d/x" "$id")" || die "cannot list $id in $p"
      if [ "$id" = dev.mavergreen.base ] && [ -n "$base" ]; then
        printf '%s\n' "$lst" | awk -v b="$base" 'BEGIN { FS = OFS = "\t" } { n = split($1, s, "/"); o = s[1]; for (i = 2; i <= n; i++) o = o "/" (s[i] == b ? "@BASE@" : s[i]); $1 = o; print }'
      else
        printf '%s\n' "$lst"
      fi
      rm -rf "$d/p"
      sh "$SELF/pkg_read.sh" payload "$d/x" "$id" "$d/p" > /dev/null || die "cannot unpack $id in $p"
      (cd "$d/p" && find . -type f -o -type l) | sort | while IFS= read -r f; do
        shown=$f
        if [ "$id" = dev.mavergreen.base ] && [ -n "$base" ]; then
          shown="$(printf '%s\n' "$f" | awk -v b="$base" '{ n = split($0, s, "/"); o = s[1]; for (i = 2; i <= n; i++) o = o "/" (s[i] == b ? "@BASE@" : s[i]); print o }')"
        fi
        if [ -L "$d/p/$f" ]; then
          echo "link $shown $(readlink "$d/p/$f")"
        else
          case "$f" in
            (*.plist)
              if [ "$(head -c 5 "$d/p/$f")" = "<?xml" ]; then
                echo "plist $shown $(awk -v TOKENS="$d/tokens" -v MODE=plist "$REPL" "$d/p/$f" | sha)"
                continue
              fi ;;
          esac
          echo "file $shown $(sha < "$d/p/$f")"
        fi
      done
      for c in "$d"/x/*/PackageInfo; do
        [ -f "$c" ] || continue
        grep -q "identifier=\"$id\"" "$c" || continue
        s="$(dirname "$c")/Scripts"
        [ -d "$s" ] || continue
        (cd "$s" && find . -type f | sort) | while IFS= read -r f; do echo "script $id $f $(sha < "$s/$f")"; done
      done
      if [ -f "$d/x/PackageInfo" ] && [ -d "$d/x/Scripts" ]; then
        (cd "$d/x/Scripts" && find . -type f | sort) | while IFS= read -r f; do echo "script $id $f $(sha < "$d/x/Scripts/$f")"; done
      fi
    done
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
  pkg_key "$p" "$T/$i" >> "$T/keys" || : > "$T/failed"
  [ ! -e "$T/failed" ] || exit 1
done
sort "$T/keys" | sha
