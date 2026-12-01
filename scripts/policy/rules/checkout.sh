#!/bin/sh
# platform: host-agnostic
# spec: tests/policy-check-test.sh -- initial checkout rules read source facts, never workflow token presence.
set -eu
SELF="$(CDPATH='' cd "$(dirname "$0")/.." && pwd)"
id=${1:-}; [ $# -gt 0 ] && shift
ROOT=.; SNAPSHOT=; KIND=auto
while [ $# -gt 0 ]; do
  [ $# -ge 2 ] || exit 2
  case "$1" in --root) ROOT=$2 ;; --snapshot) SNAPSHOT=$2 ;; --kind) KIND=$2 ;; *) exit 2 ;; esac
  shift 2
done
[ -r "$SNAPSHOT" ] || exit 2
encode() { printf '%s' "$1" | sh "$SELF/format.sh" encode; }
w="$(mktemp -d "${TMPDIR:-/tmp}/policy-checkout.XXXXXX")"
trap 'st=$?; rm -rf "$w"; if [ "$st" = 0 ] && [ "${finished:-}" != 1 ]; then exit 2; fi' EXIT
: > "$w/results"
result() {
  printf 'result\t%s\t%s\t%s\t%s\t%s\n' "$id" "$1" "$(encode "$2")" "$(encode "$3")" "$(encode "$4")" >> "$w/results"
}
case "$id" in
 ingredients-present)
  case "$KIND" in
    non-product) result not-applicable . 'explicit non-product context' '-' ;;
    product) if [ -f "$ROOT/INGREDIENTS.md" ]; then result pass INGREDIENTS.md present '-'
             else result fail INGREDIENTS.md missing 'document the product inputs in INGREDIENTS.md'; fi ;;
    *) result blocked . 'product classification unavailable' 'declare --kind product or --kind non-product' ;;
  esac ;;
 version-untracked)
  if awk -F '\t' '$1=="subject" && $2=="VERSION" && $7=="tracked" {found=1} END {exit !found}' "$SNAPSHOT"; then
    result fail VERSION 'tracked build product' 'remove VERSION from the index and ignore /VERSION'
  else result pass VERSION 'no tracked version build product' '-'; fi ;;
 working-files-private)
  for dir in .superpowers .idea; do
    if [ ! -f "$ROOT/.gitignore" ] || ! grep -qxE "/?\\$dir/?" "$ROOT/.gitignore"; then
      result fail .gitignore "$dir is not explicitly ignored" "add $dir/ to .gitignore"
    fi
  done
  awk -F '\t' '$1=="subject" && $7=="tracked" {print $2}' "$SNAPSHOT" > "$w/tracked"
  while IFS= read -r encoded; do
    p="$(printf '%s' "$encoded" | sh "$SELF/format.sh" decode)"
    case "$p" in .superpowers/*|docs/superpowers/*|.idea/*)
      result fail "$p" 'private work is tracked' 'remove this working file from the index'; continue ;;
    esac
    base=${p##*/}
    if printf '%s\n' "$base" | grep -qiE '^(backlog|queue|todo)([.](md|markdown|txt))?$'; then
      result fail "$p" 'tracked work queue' 'move work items into ignored .superpowers/QUEUE.md'; continue
    fi
    if [ -f "$ROOT/$p" ] && LC_ALL=C awk '
      held && /^[[:space:]]*#[0-9]/ {found=1}
      /(BACKLOG|QUEUE)([.]md)? ?#[0-9]/ {found=1}
      {held=/(BACKLOG|QUEUE)([.]md)?[[:space:]]*$/}
      END {exit !found}' "$ROOT/$p"; then
      result fail "$p" 'reference to an inaccessible queue entry' 'write the underlying reason in the tracked file'
    fi
  done < "$w/tracked"
  [ -s "$w/results" ] || result pass . 'working files are private' '-'
  ;;
 *) result blocked . 'unknown checkout rule' 'repair the trusted rule registry' ;;
esac
printf 'schema\tshipyard-policy/v1\n'
cat "$w/results"
printf 'end\t%s\n' "$(wc -l < "$w/results" | tr -d ' ')"
finished=1
