#!/bin/sh
# platform: host-agnostic
# spec: tests/source-provenance-test.sh -- render every verified source and patch, never a partial manifest.
set -eu
SELF="$(CDPATH='' cd "$(dirname "$0")" && pwd)"
manifest=; out=
while [ $# -gt 0 ]; do
  [ $# -ge 2 ] || exit 2
  case "$1" in --manifest) manifest=$2 ;; --out) out=$2 ;; *) exit 2 ;; esac; shift 2
done
[ -r "$manifest" ] && [ -n "$out" ] && [ ! -e "$out" ] && [ ! -L "$out" ] || exit 2
w="$(mktemp -d "${TMPDIR:-/tmp}/source-provenance.XXXXXX")"; pending=; finished=0
trap 'rc=$?; rm -rf "$w"; [ -z "$pending" ] || rm -f "$pending"; [ "$finished" = 1 ] || exit 2; exit "$rc"' EXIT
cp "$manifest" "$w/manifest" || exit 2
sh "$SELF/policy/source-inputs.sh" validate-manifest "$w/manifest" || exit 2
printf 'Verified source provenance (shipyard-sources/v1)\n\n' > "$w/rendered"
tab="$(printf '\t')"
while IFS="$tab" read -r tag a b c d e f g; do
  case "$tag" in
    source) printf 'Source %s: pin %s; verifier %s; prepared tree %s\n' "$a" "$b" "$c" "$d" >> "$w/rendered" ;;
    pin) printf 'Pin %s for %s: origin %s; commit %s; archive SHA256 %s; ref %s; pin SHA256 %s\n' "$b" "$a" "$d" "$e" "$f" "$g" "$c" >> "$w/rendered" ;;
    release-pin) printf 'Release pin %s for %s: origin %s; release %s; archive SHA256 %s; root %s; pin SHA256 %s\n' "$b" "$a" "$d" "$e" "$f" "$g" "$c" >> "$w/rendered" ;;
    release-version-pin) printf 'Release version pin %s for %s: pin SHA256 %s\n' "$b" "$a" "$c" >> "$w/rendered" ;;
    patch-set) printf 'Patch set %s for %s: %s\n' "$b" "$a" "$c" >> "$w/rendered" ;;
    patch) printf 'Patch %s for %s, order %s: %s\n' "$b" "$a" "$d" "$c" >> "$w/rendered" ;;
    excluded) printf 'Explicit exclusion %s: %s; decisions %s\n' "$a" "$b" "$c" >> "$w/rendered" ;;
  esac
done < "$w/manifest"
pending="$(mktemp "$out.pending.XXXXXX")" || exit 2
cp "$w/rendered" "$pending" || exit 2
[ ! -e "$out" ] && [ ! -L "$out" ] || exit 2
mv "$pending" "$out" || exit 2
pending=; finished=1
