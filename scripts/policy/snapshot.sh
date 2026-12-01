#!/bin/sh
# platform: host-agnostic
# spec: tests/policy-snapshot-test.sh -- complete current Git subjects or a verified export, never an empty fallback.
set -eu
SELF="$(CDPATH='' cd "$(dirname "$0")" && pwd)"
ROOT=.; OUT=; IMPORT=; EXPORT=; REQUIRED=
nl='
'
while [ $# -gt 0 ]; do
  [ $# -ge 2 ] || { echo 'policy-snapshot: option needs value' >&2; exit 2; }
  case "$1" in
    --require) REQUIRED="$REQUIRED$2$nl" ;;
    --root) ROOT=$2 ;; --out) OUT=$2 ;; --export-manifest) IMPORT=$2 ;; --write-export) EXPORT=$2 ;;
    *) echo "policy-snapshot: unknown option $1" >&2; exit 2 ;;
  esac
  shift 2
done
[ -z "$EXPORT" ] || { [ -z "$OUT$IMPORT" ] || { echo 'policy-snapshot: export conflicts with input/output options' >&2; exit 2; }; OUT=$EXPORT; }
[ -n "$OUT" ] && [ -d "$ROOT" ] || { echo 'policy-snapshot: needs --root DIR and --out FILE (or --write-export FILE)' >&2; exit 2; }
case "$OUT" in /*) ;; *) OUT="$PWD/$OUT" ;; esac
[ ! -e "$OUT" ] && [ ! -L "$OUT" ] || { echo "policy-snapshot: output already exists: $OUT" >&2; exit 2; }
[ -z "$IMPORT" ] || case "$IMPORT" in /*) ;; *) IMPORT="$PWD/$IMPORT" ;; esac
w="$(mktemp -d "${TMPDIR:-/tmp}/policy-snapshot.XXXXXX")"
trap 'st=$?; rm -rf "$w"; if [ "$st" = 0 ] && [ "${finished:-}" != 1 ]; then exit 2; fi' EXIT
ROOT="$(CDPATH='' cd "$ROOT" && pwd -P)"
cd "$ROOT"
die() { printf 'policy-snapshot: %s\n' "$*" >&2; exit 2; }
encode() { printf '%s' "$1" | sh "$SELF/format.sh" encode; }
decode() { printf '%s' "$1" | sh "$SELF/format.sh" decode; }
valid_path() {
  case "$1" in ''|/*|.|..|../*|*/../*|*/..|*/./*|./*|*//*) return 1 ;; esac
  case "$1" in *'\'*|*'"'*) return 1 ;; esac
  [ "$(printf '%s' "$1" | wc -l | tr -d ' ')" = 0 ] || return 1
  case "$1" in *"$(printf '\t')"*|*"$(printf '\r')"*) return 1 ;; esac
}
inspect() {
  p=$1
  valid_path "$p" || die "unsupported or unsafe path: $p"
  parent=${p%/*}; [ "$parent" != "$p" ] || parent=.
  physical="$(CDPATH='' cd "./$parent" && pwd -P)" || die "unreadable parent: $p"
  case "$physical/" in "$ROOT/"*) ;; *) die "parent escapes source root: $p" ;; esac
  target=-
  if [ -L "$p" ]; then
    kind=symlink; mode=777
    readlink "./$p" > "$w/link" || die "cannot read link: $p"
    [ "$(wc -l < "$w/link" | tr -d ' ')" = 1 ] || die "unsupported link target: $p"
    IFS= read -r target < "$w/link"
    printf '%s' "$target" > "$w/content"
    shasum -a 256 "$w/content" > "$w/hash" || die "cannot hash link: $p"
  elif [ -f "$p" ] && [ -r "$p" ]; then
    kind=file
    if stat -f '%Lp' "./$p" > "$w/mode" 2>/dev/null; then :
    else stat -c '%a' "./$p" > "$w/mode" 2>/dev/null || die "cannot stat $p"; fi
    IFS= read -r mode < "$w/mode"
    case "$mode" in ''|*[!0-7]*) die "unsupported mode for $p" ;; esac
    shasum -a 256 "./$p" > "$w/hash" || die "cannot hash $p"
  else die "missing or unreadable input: $p"; fi
  read -r digest rest < "$w/hash"
  case "$digest" in ''|*[!a-f0-9]*) die "invalid digest for $p" ;; esac
  [ "${#digest}" = 64 ] || die "invalid digest length: $p"
}
printf 'schema\tshipyard-policy/v1\n' > "$w/result"
count=0
tab="$(printf '\t')"
if [ -n "$IMPORT" ]; then
  sh "$SELF/format.sh" validate "$IMPORT" || die 'invalid export manifest'
  : > "$w/seen"
  while IFS="$tab" read -r tag ep ek em eh et origin; do
    case "$tag" in
      schema|end|identity|index-diff) continue ;;
      subject) ;;
      *) die "unexpected export record: $tag" ;;
    esac
    p="$(decode "$ep")" || die 'invalid path encoding'
    valid_path "$p" || die "unsafe export path: $p"
    if grep -qxF -e "$ep" "$w/seen"; then die "duplicate export path: $p"; fi
    printf '%s\n' "$ep" >> "$w/seen"
    inspect "$p"
    [ "$kind" = "$ek" ] && [ "$mode" = "$em" ] && [ "$digest" = "$eh" ] && [ "$(encode "$target")" = "$et" ] || die "export changed: $p"
    case "$origin" in tracked|candidate) ;; *) die "export lacks tracked/candidate provenance: $p" ;; esac
    printf 'subject\t%s\t%s\t%s\t%s\t%s\t%s\n' "$ep" "$kind" "$mode" "$digest" "$et" "$origin" >> "$w/result"
    count=$((count+1))
  done < "$IMPORT"
else
  git -c core.precomposeunicode=false -c core.quotePath=false ls-files --cached > "$w/tracked" || die 'Git cannot enumerate tracked files (use a verified export without Git)'
  git -c core.precomposeunicode=false -c core.quotePath=false ls-files --others --exclude-standard > "$w/candidates" || die 'Git cannot enumerate candidate files'
  git -c core.precomposeunicode=false -c core.quotePath=false diff --name-only > "$w/changed" || die 'Git cannot compare the index'
  printf '%s' "$REQUIRED" > "$w/required"
  while IFS= read -r required; do
    [ -n "$required" ] || continue
    valid_path "$required" || die "unsafe required input: $required"
    ignored=0; git check-ignore -q -- "$required" || ignored=$?
    case "$ignored" in 0) die "ignored reference: $required" ;; 1) ;; *) die "cannot inspect ignored reference: $required" ;; esac
    [ -f "$required" ] || [ -L "$required" ] || die "missing reference: $required"
  done < "$w/required"
  cat "$w/tracked" "$w/candidates" > "$w/raw" || die 'cannot combine subjects'
  LC_ALL=C sort -u "$w/raw" > "$w/paths" || die 'cannot sort subjects'
  while IFS= read -r p; do
    [ -n "$p" ] || continue
    origin=candidate
    if grep -qxF -e "$p" "$w/tracked"; then origin=tracked; fi
    case "$origin:$p" in candidate:.superpowers/*|candidate:.idea/*|candidate:._*|candidate:*/._*) continue ;; esac
    inspect "$p"
    ep="$(encode "$p")"; et="$(encode "$target")"
    printf 'subject\t%s\t%s\t%s\t%s\t%s\t%s\n' "$ep" "$kind" "$mode" "$digest" "$et" "$origin" >> "$w/result"
    count=$((count+1))
  done < "$w/paths"
  while IFS= read -r p; do
    [ -n "$p" ] || continue
    ep="$(encode "$p")"
    printf 'index-diff\t%s\tworktree differs from index\n' "$ep" >> "$w/result"
    count=$((count+1))
  done < "$w/changed"
fi
if [ -n "$IMPORT" ]; then
  printf '%s' "$REQUIRED" > "$w/required"
  while IFS= read -r required; do
    [ -n "$required" ] || continue
    valid_path "$required" || die "unsafe required reference: $required"
    encoded_required="$(encode "$required")"
    grep -qxF -e "$encoded_required" "$w/seen" || die "required reference absent from export: $required"
  done < "$w/required"
fi
[ "$count" -gt 0 ] || die 'no source subjects examined'
source_mode=git; [ -z "$IMPORT" ] || source_mode=export
printf 'identity\tmode\t%s\n' "$source_mode" >> "$w/result"
count=$((count+1))
printf 'end\t%s\n' "$count" >> "$w/result"
sh "$SELF/format.sh" validate "$w/result" || die 'incomplete snapshot'
mkdir -p "$(dirname "$OUT")" || die 'output directory unavailable'
cp "$w/result" "$OUT.pending.$$" || die 'cannot stage manifest'
mv "$OUT.pending.$$" "$OUT" || die 'cannot publish manifest'
finished=1
