#!/bin/sh
# platform: host-agnostic
# spec: tests/package-inputs-test.sh -- inspect all original inputs, then publish one validated staged tree.
set -eu
SELF="$(CDPATH='' cd "$(dirname "$0")" && pwd)"
OUT=
w="$(mktemp -d "${TMPDIR:-/tmp}/package-stage-plan.XXXXXX")"
trap 'st=$?; rm -rf "$w"; [ -z "${stage:-}" ] || rm -rf "$stage"; [ -z "${publish_lock:-}" ] || rmdir "$publish_lock"; if [ "$st" = 0 ] && [ "${finished:-}" != 1 ]; then exit 2; fi' EXIT
: > "$w/copies"
die() { printf 'stage-package-inputs: %s\n' "$*" >&2; exit 2; }
while [ $# -gt 0 ]; do
  case "$1" in
    --out) [ $# -ge 2 ] || die '--out needs a directory'; OUT=$2; shift 2 ;;
    --copy)
      [ $# -ge 3 ] || die '--copy needs source and destination'
      source=$2; destination=$3
      case "$destination" in .) ;; ''|/*|../*|*/../*|*/..|..|./*|*/./*|*/.|*//*) die "unsafe relative destination: $destination" ;; esac
      case "$source$destination" in *"$(printf '\t')"*|*"$(printf '\r')"*) die 'unsupported path encoding' ;; esac
      [ "$(printf '%s' "$source$destination" | wc -l | tr -d ' ')" = 0 ] || die 'unsupported newline in path'
      [ ! -L "$source" ] || die "copy source is a symlink: $source"
      rc=0; sh "$SELF/validate-package-inputs.sh" "$source" || rc=$?
      [ "$rc" = 0 ] || exit "$rc"
      source="$(CDPATH='' cd "$source" && pwd -P)"
      find "$source" -type l -print > "$w/links" || die 'cannot enumerate source links'
      while IFS= read -r link; do
        [ -L "$link" ] || die "unsupported link path: $link"
        hops=0; current=$link
        while [ -L "$current" ]; do
          hops=$((hops+1)); [ "$hops" -le 40 ] || die "cyclic source link: $link"
          readlink "$current" > "$w/target" || die "unreadable source link: $link"
          [ "$(wc -l < "$w/target" | tr -d ' ')" = 1 ] || die "unsupported link target: $link"
          IFS= read -r target < "$w/target"
          case "$target" in ''|/*) die "non-relative source link: $link" ;; esac
          proposed="${current%/*}/$target"
          physical_parent="$(CDPATH='' cd "${proposed%/*}" && pwd -P)" || die "unresolved source link: $link"
          case "$physical_parent/" in "$source/"*) ;; *) die "source link escapes input: $link" ;; esac
          case "${proposed##*/}" in
            .|..) physical_target="$(CDPATH='' cd "$proposed" && pwd -P)" || die "unresolved directory link: $link"
              case "$physical_target/" in "$source/"*) ;; *) die "source link escapes input: $link" ;; esac
              current=$physical_target ;;
            *) current="$physical_parent/${proposed##*/}" ;;
          esac
        done
      done < "$w/links"
      printf '%s\t%s\n' "$source" "$destination" >> "$w/copies"
      shift 3 ;;
    *) die "unknown option $1" ;;
  esac
done
[ -n "$OUT" ] && [ -s "$w/copies" ] || die 'need --out and at least one --copy'
[ ! -e "$OUT" ] && [ ! -L "$OUT" ] || die "output already exists: $OUT"
case "$OUT" in /*) ;; *) OUT="$PWD/$OUT" ;; esac
OUT="$(printf '%s' "$OUT" | sed 's://*:/:g')"
case "$OUT" in */../*|*/..|*/./*|*/.|*//*) die 'output must be normalized' ;; esac
# spec: tests/package-inputs-test.sh -- prove the proposed output is outside every original before making directories.
ancestor=${OUT%/*}; suffix=${OUT##*/}
while [ ! -d "$ancestor" ]; do
  [ "$ancestor" != / ] || die 'output has no existing ancestor'
  suffix="${ancestor##*/}/$suffix"; ancestor=${ancestor%/*}; [ -n "$ancestor" ] || ancestor=/
done
physical="$(CDPATH='' cd "$ancestor" && pwd -P)"; OUT="${physical%/}/$suffix"
awk -F '\t' '
  { for(i=1;i<NR;i++) if($2=="." || d[i]=="." || $2==d[i] || index($2,d[i] "/")==1 || index(d[i],$2 "/")==1) bad=1; d[NR]=$2 }
  END {exit bad ? 2 : 0}' "$w/copies" || die 'copy destinations overlap'
tab="$(printf '\t')"
while IFS="$tab" read -r source destination; do
  case "$OUT/" in "$source/"*) die "output is inside original input: $source" ;; esac
done < "$w/copies"
parent=${OUT%/*}; mkdir -p "$parent" || die 'cannot create output parent'
proposed_lock="$OUT.package-stage-lock"
(umask 077; mkdir "$proposed_lock") || die "output is reserved by another staging operation: $OUT"
publish_lock=$proposed_lock
[ ! -e "$OUT" ] && [ ! -L "$OUT" ] || die 'output appeared before staging reservation'
stage="$(mktemp -d "$parent/.package-stage.XXXXXX")" || die 'cannot stage beside output'
mkdir "$stage/root"
COPYFILE_DISABLE=1; export COPYFILE_DISABLE
while IFS="$tab" read -r source destination; do
  target="$stage/root"; [ "$destination" = . ] || target="$target/$destination"
  mkdir -p "$target" || die 'cannot create destination'
  cp -pRP "$source/." "$target/" || die "copy failed: $source"
done < "$w/copies"
rc=0; sh "$SELF/validate-package-inputs.sh" "$stage/root" || rc=$?
[ "$rc" = 0 ] || exit "$rc"
[ ! -e "$OUT" ] && [ ! -L "$OUT" ] || die 'output appeared while staging'
mv "$stage/root" "$OUT" || die 'cannot publish staged inputs'
printf '%s\n' "$OUT"
finished=1
