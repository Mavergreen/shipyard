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
# spec: tests/policy-user-presets-test.sh -- Evaluate only the frozen root declaration; ambient user/repository excludes cannot satisfy a family source contract. Git owns pattern/negation semantics.

effective_ignore() {
  mkdir "$w/empty-template" "$w/ignore-repo" || return 2
  ignore_git() {
    env -i PATH="$PATH" HOME="$w" LC_ALL=C GIT_CONFIG_NOSYSTEM=1 GIT_CONFIG_GLOBAL=/dev/null GIT_TEMPLATE_DIR="$w/empty-template" git -c core.excludesFile=/dev/null -C "$w/ignore-repo" "$@"
  }
  ignore_git init -q || return 2
  cp "$w/ignore-input" "$w/ignore-repo/.gitignore" || return 2
  ignore_git check-ignore -q --no-index -- "$1"
}
case "$id" in
 ingredients-present)
  case "$KIND" in
    non-product) result not-applicable . 'explicit non-product context' '-' ;;
    product) if [ -f "$ROOT/INGREDIENTS.md" ]; then result pass INGREDIENTS.md present '-'
             else result fail INGREDIENTS.md missing 'document the product inputs in INGREDIENTS.md'; fi ;;
    *) result blocked . 'product classification unavailable' 'declare --kind product or --kind non-product' ;;
  esac ;;
 version-output-ignored)
  case "$KIND" in
   non-product) result not-applicable VERSION 'explicit non-product context' '-' ;;
   product)
    if ! awk -F '\t' '$1=="subject" && $2==".gitignore" {found=1} END{exit !found}' "$SNAPSHOT";then
      result fail .gitignore 'generated VERSION has no tracked ignore declaration' 'add /VERSION to the tracked root .gitignore'
    elif ! sh "$SELF/freeze-input.sh" "$ROOT" "$SNAPSHOT" .gitignore "$w/ignore-input";then
      result blocked .gitignore 'ignore declarations are not unchanged regular tracked source' 'restore the source-bound root .gitignore'
    elif ! grep -qxE '/?VERSION' "$w/ignore-input";then
      result fail .gitignore 'generated VERSION has no explicit root-file ignore declaration' 'add /VERSION to the tracked root .gitignore'
    else
      ignore_status=0;effective_ignore VERSION || ignore_status=$?
      case "$ignore_status" in
       0) result pass VERSION 'explicit source-bound declaration effectively ignores generated VERSION' '-' ;;
       1) result fail .gitignore 'generated VERSION is re-included by the ignore rules' 'keep /VERSION effective after all negated patterns' ;;
       *) result blocked .gitignore 'native Git could not evaluate ignore declarations' 'restore readable supported ignore declarations and Git' ;;
      esac
    fi ;;
   *) result blocked VERSION 'product classification unavailable' 'declare --kind product or --kind non-product' ;;
  esac ;;
 user-presets-private)
  if ! awk -F '\t' '$1=="subject" && $2=="CMakePresets.json" && $7=="tracked" {found=1} END{exit !found}' "$SNAPSHOT";then
    result not-applicable CMakeUserPresets.json 'no tracked root shared presets' '-'
  elif ! sh "$SELF/freeze-input.sh" "$ROOT" "$SNAPSHOT" CMakePresets.json "$w/shared-presets";then
    result blocked CMakePresets.json 'shared preset source is unavailable or changed' 'restore unchanged regular tracked shared presets'
  elif awk -F '\t' '$1=="subject" && $2=="CMakeUserPresets.json" && $7=="tracked" {found=1} END{exit !found}' "$SNAPSHOT";then
    result fail CMakeUserPresets.json 'per-developer preset override is tracked' 'remove the local override from the index and ignore it'
  elif ! awk -F '\t' '$1=="subject" && $2==".gitignore" && $7=="tracked" {found=1} END{exit !found}' "$SNAPSHOT";then
    result fail .gitignore 'local preset override has no tracked ignore declaration' 'ignore CMakeUserPresets.json in the root .gitignore'
  elif ! sh "$SELF/freeze-input.sh" "$ROOT" "$SNAPSHOT" .gitignore "$w/ignore-input";then
    result blocked .gitignore 'ignore declarations are unavailable or changed' 'restore unchanged regular tracked ignore declarations'
  else
    ignore_status=0;effective_ignore CMakeUserPresets.json || ignore_status=$?
    case "$ignore_status" in
     0) result pass CMakeUserPresets.json 'source-bound ignore declarations protect the local preset override' '-' ;;
     1) result fail .gitignore 'local preset override is not effectively ignored' 'keep CMakeUserPresets.json ignored after all negated patterns' ;;
     *) result blocked .gitignore 'native Git could not evaluate ignore declarations' 'restore readable supported ignore declarations and Git' ;;
    esac
  fi ;;
 version-untracked)
  if awk -F '\t' '$1=="subject" && $2=="VERSION" && $7=="tracked" {found=1} END {exit !found}' "$SNAPSHOT"; then
    result fail VERSION 'tracked build product' 'remove VERSION from the index and ignore /VERSION'
  else result pass VERSION 'no tracked version build product' '-'; fi ;;
 working-files-private|no-queue-citations)
  if ! sh "$SELF/source-scope.sh" "$ROOT" "$SNAPSHOT" --out "$w/authored-snapshot"; then
    result blocked . 'authored-source ownership is unavailable' 'restore matching tracked vendored tree pins and supported ownership evidence; keep existing gates'
  else
  if [ "$id" = working-files-private ]; then
    if ! awk -F '\t' '$1=="subject" && $2==".gitignore" && $7=="tracked" {found=1} END{exit !found}' "$SNAPSHOT"; then
      result fail .gitignore 'private working directories have no tracked ignore declaration' 'ignore .superpowers/ and .idea/ in the tracked root .gitignore'
    elif ! sh "$SELF/freeze-input.sh" "$ROOT" "$SNAPSHOT" .gitignore "$w/ignore-input" ||
         ! . "$SELF/build-output-ignore.sh" || ! policy_build_ignore_view "$w" || ! cp "$w/ignore-input" "$w/git/.gitignore"; then
      result blocked .gitignore 'private ignore declarations are not available to native Git' 'restore the unchanged regular tracked root .gitignore and native Git reader'
    else
      for dir in .superpowers .idea; do
        ignore_status=0
        policy_explicit_directory_ignored "$w" "$dir" || ignore_status=$?
        case "$ignore_status" in
          0) ;;
          1) result fail .gitignore "$dir/ is re-included by the tracked root .gitignore" "keep $dir/ ignored after all negated patterns" ;;
          3) result fail .gitignore "$dir is not explicitly ignored" "add $dir/ to .gitignore" ;;
          *) result blocked .gitignore "native Git could not check whether $dir/ is ignored" 'restore readable supported ignore declarations and Git' ;;
        esac
      done
    fi
  fi
  awk -F '\t' -v rule="$id" '
    BEGIN {private_root="^([.]superpowers|docs/superpowers|[.]idea)"}
    $1=="subject" && $7=="tracked" {
      p=$2; base=p; sub(/^.*\//,"",base)
      category="other"
      if(p ~ (private_root "/") || (rule=="working-files-private" && p ~ (private_root "$")))category="private"
      else if(tolower(base) ~ /^(backlog|queue|todo)([.](md|markdown|txt))?$/)category="queue"
      else if($3=="symlink" && $6 ~ /(BACKLOG|QUEUE)([.]md)? ?#[0-9]/)category="link-citation"
      else if($3=="file")category="source"
      print category "\t" p
    }' "$w/authored-snapshot" > "$w/tracked"
  : > "$w/sources0"
  tab="$(printf '\t')"
  while IFS="$tab" read -r category encoded; do
    case "$encoded" in *%*) p="$(printf '%s' "$encoded" | sh "$SELF/format.sh" decode)" ;; *) p=$encoded ;; esac
    case "$category" in
      private)
        if [ "$id" = working-files-private ]; then
          result fail "$p" 'private work is tracked' 'remove this working file from the index'
        fi ;;
      queue)
        if [ "$id" = working-files-private ]; then
          result fail "$p" 'tracked work queue' 'move work items into the ignored working queue'
        fi ;;
      link-citation) result fail "$p" 'tracked link references an inaccessible queue entry' 'write the underlying reason in the tracked file' ;;
      source)
        [ -f "$ROOT/$p" ] && [ ! -L "$ROOT/$p" ] || exit 2
        printf './%s\000' "$p" >> "$w/sources0" ;;
    esac
  done < "$w/tracked"
  : > "$w/possible-citations"
  if [ -s "$w/sources0" ]; then
    (cd "$ROOT" && xargs -0 sh -c '
      rc=0
      LC_ALL=C grep -IlE "(BACKLOG|QUEUE)([.]md)?( ?#[0-9]|[[:space:]]*$)" "$@" || rc=$?
      case "$rc" in 0|1) exit 0 ;; *) exit 2 ;; esac
    ' sh < "$w/sources0" > "$w/possible-citations") || exit 2
  fi
  while IFS= read -r file; do
    p=${file#./}; rc=0
    LC_ALL=C awk '
      held && /^[[:space:]]*((#|\/\/|[*]|--|;)[[:space:]]*)?#[0-9]/ {found=1}
      /(BACKLOG|QUEUE)([.]md)? ?#[0-9]/ {found=1}
      {held=/(BACKLOG|QUEUE)([.]md)?[[:space:]]*$/}
      END {exit !found}' "$ROOT/$p" || rc=$?
    case "$rc" in
      0) result fail "$p" 'reference to an inaccessible queue entry' 'write the underlying reason in the tracked file' ;;
      1) ;; *) exit 2 ;;
    esac
  done < "$w/possible-citations"
  if [ "$id" = no-queue-citations ]; then
    mode=$(awk -F '\t' '$1=="identity" && $2=="mode" {print $3}' "$SNAPSHOT")
    set -- --root "$ROOT" --out "$w/current"
    case "$mode" in
      git) ;;
      export) set -- "$@" --export-manifest "$SNAPSHOT" ;;
      *) exit 2 ;;
    esac
    if ! sh "$SELF/snapshot.sh" "$@" || ! cmp -s "$SNAPSHOT" "$w/current"; then
      : > "$w/results"
      result blocked . 'source changed during queue citation inspection' 'check a fresh complete source snapshot'
    fi
    [ -s "$w/results" ] || result pass . 'no inaccessible queue citations in tracked authored source' '-'
  else
    [ -s "$w/results" ] || result pass . 'working files are private' '-'
  fi
  fi
  ;;
 *) result blocked . 'unknown checkout rule' 'repair the trusted rule registry' ;;
esac
printf 'schema\tshipyard-policy/v1\n'
cat "$w/results"
printf 'end\t%s\n' "$(wc -l < "$w/results" | tr -d ' ')"
finished=1
