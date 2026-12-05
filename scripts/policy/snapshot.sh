#!/bin/sh
# platform: host-agnostic
# spec: tests/policy-snapshot-test.sh -- complete current Git subjects or a verified export, never an empty fallback.
set -eu
SELF="$(CDPATH='' cd "$(dirname "$0")" && pwd)"
ROOT=.; OUT=; IMPORT=; EXPORT=; REQUIRED=; TREE=0; TRACKED_ONLY=0
nl='
'
tab="$(printf '\t')"; cr="$(printf '\r')"
while [ $# -gt 0 ]; do
  if [ "$1" = --tree ]; then TREE=1; shift; continue; fi
  if [ "$1" = --tracked-only ]; then TRACKED_ONLY=1; shift; continue; fi
  [ $# -ge 2 ] || { echo 'policy-snapshot: option needs value' >&2; exit 2; }
  case "$1" in
    --require) REQUIRED="$REQUIRED$2$nl" ;;
    --root) ROOT=$2 ;; --out) OUT=$2 ;; --export-manifest) IMPORT=$2 ;; --write-export) EXPORT=$2 ;;
    *) echo "policy-snapshot: unknown option $1" >&2; exit 2 ;;
  esac
  shift 2
done
[ "$TREE" = 0 ] || [ -z "$IMPORT$EXPORT$REQUIRED" ] || exit 2
[ "$TRACKED_ONLY" = 0 ] || { [ "$TREE" = 0 ] && [ -z "$IMPORT$EXPORT$REQUIRED" ]; } || exit 2
[ -z "$EXPORT" ] || { [ -z "$OUT$IMPORT" ] || { echo 'policy-snapshot: conflicting export options' >&2; exit 2; }; OUT=$EXPORT; }
[ -n "$OUT" ] && [ -d "$ROOT" ] || { echo 'policy-snapshot: needs --root DIR and --out FILE (or --write-export FILE)' >&2; exit 2; }
case "$OUT" in /*) ;; *) OUT="$PWD/$OUT" ;; esac
[ ! -e "$OUT" ] && [ ! -L "$OUT" ] || { echo "policy-snapshot: output already exists: $OUT" >&2; exit 2; }
[ -z "$IMPORT" ] || case "$IMPORT" in /*) ;; *) IMPORT="$PWD/$IMPORT" ;; esac
w="$(mktemp -d "${TMPDIR:-/tmp}/policy-snapshot.XXXXXX")"; pending=
trap 'st=$?; rm -rf "$w"; [ -z "$pending" ] || rm -f "$pending"; if [ "$st" = 0 ] && [ "${finished:-}" != 1 ]; then exit 2; fi' EXIT
ROOT="$(CDPATH='' cd "$ROOT" && pwd -P)"; cd "$ROOT"
die() { printf 'policy-snapshot: %s\n' "$*" >&2; exit 2; }
# spec: tests/policy-snapshot-test.sh -- keep canonical escaping while handling ordinary paths in the collection shell.
encode() {
  encoded=$1
  case "$1" in *%*|*"$tab"*|*"$cr"*|*"$nl"*) encoded="$(printf '%s' "$1" | sh "$SELF/format.sh" encode)" ;; esac
}
decode() {
  decoded=$1
  case "$1" in *%*) decoded="$(printf '%s' "$1" | sh "$SELF/format.sh" decode)" ;; esac
}
valid_path() {
  case "$1" in ''|/*|.|..|../*|*/../*|*/..|*/./*|./*|*//*) return 1 ;; esac
  case "$1" in *'\'*|*'"'*|*"$tab"*|*"$cr"*|*"$nl"*) return 1 ;; esac
}
: > "$w/changed"; : > "$w/expected"
if [ "$TREE" = 1 ]; then
  find . \( -type f -o -type l \) -print > "$w/found" || die 'cannot enumerate prepared tree'
  LC_ALL=C sed 's|^[.]/||' "$w/found" > "$w/relative" || die 'cannot name prepared subjects'
  LC_ALL=C sort "$w/relative" > "$w/paths" || die 'cannot sort prepared subjects'
  awk '{print $0 "\tcandidate"}' "$w/paths" > "$w/input" || die 'cannot classify prepared subjects'
elif [ -n "$IMPORT" ]; then
  sh "$SELF/format.sh" validate "$IMPORT" || die 'invalid export manifest'
  : > "$w/input"
  while IFS="$tab" read -r tag ep kind mode hash target origin; do
    case "$tag" in schema|end|identity|index-diff) continue ;; subject) ;; *) die "unexpected export record: $tag" ;; esac
    decode "$ep" || die 'invalid path encoding'
    p=$decoded
    valid_path "$p" || die "unsafe export path: $p"
    case "$origin" in tracked|candidate) ;; *) die "export lacks tracked/candidate provenance: $p" ;; esac
    printf '%s\t%s\n' "$p" "$origin" >> "$w/input"
    printf 'subject\t%s\t%s\t%s\t%s\t%s\t%s\n' "$ep" "$kind" "$mode" "$hash" "$target" "$origin" >> "$w/expected"
  done < "$IMPORT"
else
  sh "$SELF/git-read.sh" "$ROOT" ls-files --cached > "$w/tracked" || die 'Git cannot enumerate tracked files (use a verified export without Git)'
  if [ "$TRACKED_ONLY" = 1 ];then
    : > "$w/candidates"
  else
    sh "$SELF/git-read.sh" "$ROOT" ls-files --others --exclude-standard > "$w/candidates" || die 'Git cannot enumerate candidate files'
  fi
  sh "$SELF/git-read.sh" "$ROOT" diff --name-only > "$w/changed" || die 'Git cannot compare the index'
  cat "$w/tracked" "$w/candidates" > "$w/raw" || die 'cannot combine subjects'
  LC_ALL=C sort -u "$w/raw" > "$w/paths" || die 'cannot sort subjects'
  awk 'FILENAME==ARGV[1] {tracked[$0]=1; next} {print $0 "\t" (tracked[$0] ? "tracked" : "candidate")}' "$w/tracked" "$w/paths" > "$w/input" || die 'cannot classify subjects'
fi
awk -F '\t' '{if(NF!=2 || seen[$1]++)bad=1} END {exit bad ? 2 : 0}' "$w/input" || die 'duplicate or malformed source path'
printf '%s' "$REQUIRED" > "$w/required"
while IFS= read -r required; do
  [ -n "$required" ] || continue
  valid_path "$required" || die "unsafe required reference: $required"
  if [ -n "$IMPORT" ]; then
    awk -F '\t' -v p="$required" '$1==p {found=1} END {exit !found}' "$w/input" || die "required reference absent from export: $required"
  else
    ignored=0; sh "$SELF/git-read.sh" "$ROOT" check-ignore -q -- "$required" || ignored=$?
    case "$ignored" in 0) die "ignored reference: $required" ;; 1) ;; *) die "cannot inspect ignored reference: $required" ;; esac
    [ -f "$required" ] || [ -L "$required" ] || die "missing reference: $required"
  fi
done < "$w/required"
: > "$w/subjects"; : > "$w/files0"; previous_parent=
while IFS="$tab" read -r p origin; do
  [ -n "$p" ] || continue
  if [ "$TREE" = 0 ]; then
    case "$origin:$p" in candidate:.superpowers/*|candidate:.idea/*|candidate:._*|candidate:*/._*) continue ;; esac
  fi
  valid_path "$p" || die "unsupported or unsafe path: $p"
  parent=${p%/*}; [ "$parent" != "$p" ] || parent=.
  if [ "$parent" != "$previous_parent" ]; then
    physical="$(CDPATH='' cd "./$parent" && pwd -P)" || die "unreadable parent: $p"
    case "$physical/" in "$ROOT/"*) ;; *) die "parent escapes source root: $p" ;; esac
    previous_parent=$parent
  fi
  encode "$p" || die "cannot encode source path: $p"
  ep=$encoded
  if [ -L "$p" ]; then
    readlink -n "./$p" > "$w/link" || die "cannot read link: $p"
    [ -s "$w/link" ] && [ "$(wc -l < "$w/link" | tr -d ' ')" = 0 ] || die "unsupported link target: $p"
    printf '\n' >> "$w/link"
    IFS= read -r target < "$w/link" || die "empty link target: $p"
    printf '%s' "$target" > "$w/content"
    shasum -a 256 "$w/content" > "$w/link-hash" || die "cannot hash link: $p"
    read -r hash rest < "$w/link-hash" || die "missing link digest: $p"
    case "$hash" in *[!a-f0-9]*) die "invalid link digest: $p" ;; esac
    [ "${#hash}" = 64 ] || die "invalid link digest length: $p"
    encode "$target" || die "cannot encode link target: $p"
    et=$encoded
    printf '%s\t%s\tsymlink\t777\t%s\t%s\t%s\n' "$p" "$ep" "$hash" "$et" "$origin" >> "$w/subjects"
  elif [ -f "$p" ] && [ -r "$p" ]; then
    printf './%s\000' "$p" >> "$w/files0"
    printf '%s\t%s\tfile\t-\t-\t-\t%s\n' "$p" "$ep" "$origin" >> "$w/subjects"
  else die "missing or unreadable input: $p"; fi
done < "$w/input"
[ -s "$w/subjects" ] || die 'no source subjects examined'
: > "$w/modes"; : > "$w/hashes"
if [ -s "$w/files0" ]; then
  if stat -f '%Lp' . > "$w/probe" 2>/dev/null; then
    format="$(printf '%%Lp\t%%N')"
    xargs -0 stat -f "$format" < "$w/files0" > "$w/modes" || die 'cannot collect source modes'
  else
    format="$(printf '%%a\t%%n')"
    xargs -0 stat -c "$format" < "$w/files0" > "$w/modes" || die 'cannot collect source modes'
  fi
  xargs -0 shasum -a 256 < "$w/files0" > "$w/hashes" || die 'cannot hash complete source set'
fi
awk -F '\t' '
  function bad(s) {print "policy-snapshot: " s > "/dev/stderr"; errors=1}
  FILENAME==ARGV[1] {
    p=substr($2,3)
    if(NF!=2 || substr($2,1,2)!="./" || $1 !~ /^[0-7]+$/ || modes[p]!="")bad("invalid or duplicate source mode")
    modes[p]=$1; next
  }
  FILENAME==ARGV[2] {
    hash=substr($0,1,64); path=substr($0,67); p=substr(path,3)
    if(length(hash)!=64 || hash ~ /[^a-f0-9]/ || substr($0,65,2)!="  " || substr(path,1,2)!="./" || hashes[p]!="")bad("invalid or duplicate source digest")
    hashes[p]=hash; next
  }
  {
    if(NF!=7) {bad("malformed collected subject"); next}
    mode=$4; hash=$5
    if($3=="file") {
      if(!($1 in modes) || !($1 in hashes)) {bad("missing mode or digest for " $1); next}
      mode=modes[$1]; hash=hashes[$1]; used[$1]=1
    }
    printf "subject\t%s\t%s\t%s\t%s\t%s\t%s\n",$2,$3,mode,hash,$6,$7
  }
  END {
    for(p in modes)if(!used[p])bad("unexpected mode subject")
    for(p in hashes)if(!used[p])bad("unexpected digest subject")
    exit errors ? 2 : 0
  }
' "$w/modes" "$w/hashes" "$w/subjects" > "$w/actual" || die 'incomplete collected facts'
if [ -n "$IMPORT" ]; then
  LC_ALL=C sort "$w/actual" > "$w/actual-sorted" || die 'cannot sort verified subjects'
  LC_ALL=C sort "$w/expected" > "$w/expected-sorted" || die 'cannot sort export subjects'
  cmp -s "$w/actual-sorted" "$w/expected-sorted" || die 'export changed: path, type, mode, digest, target or provenance differs'
fi
printf 'schema\tshipyard-policy/v1\n' > "$w/result"
cat "$w/actual" >> "$w/result"
while IFS= read -r p; do
  [ -n "$p" ] || continue
  valid_path "$p" || die "unsupported index path: $p"
  encode "$p" || die "cannot encode index path: $p"
  printf 'index-diff\t%s\tworktree differs from index\n' "$encoded" >> "$w/result"
done < "$w/changed"
source_mode=git; [ -z "$IMPORT" ] || source_mode=export
[ "$TREE" = 0 ] || source_mode=tree
printf 'identity\tmode\t%s\n' "$source_mode" >> "$w/result"
printf 'end\t%s\n' "$(($(wc -l < "$w/result") - 1))" >> "$w/result"
sh "$SELF/format.sh" validate "$w/result" || die 'incomplete snapshot'
mkdir -p "$(dirname "$OUT")" || die 'output directory unavailable'
pending="$(mktemp "$OUT.pending.XXXXXX")" || die 'cannot reserve staged manifest'
cp "$w/result" "$pending" || die 'cannot stage manifest'
[ ! -e "$OUT" ] && [ ! -L "$OUT" ] || die 'output appeared during collection'
mv "$pending" "$OUT" || die 'cannot publish manifest'
pending=; finished=1
