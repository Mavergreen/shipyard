#!/bin/sh
# platform: host-agnostic
#   usage: repackage-caller.sh --root ROOT --out NEW_REPORT
# spec: tests/policy-repackage-caller-test.sh -- discover the actual repackage caller and prove its tracked trigger and dispatch target.
set -eu
LC_ALL=C;export LC_ALL
SELF=$(CDPATH='' cd "$(dirname "$0")" && pwd -P)
[ "$#" = 4 ] && [ "$1" = --root ] && [ "$3" = --out ] || exit 2
root=$(sh "$SELF/../repository-root.sh" "$2")
[ -n "$4" ] && [ ! -e "$4" ] && [ ! -L "$4" ] || exit 2
parent=$(CDPATH='' cd "$(dirname "$4")" && pwd -P)
out=$parent/$(basename "$4")
case "$out/" in "$root/"*)exit 2;;esac
w=$(mktemp -d "${TMPDIR:-/tmp}/policy-repackage-caller.XXXXXX");pending=
trap 'rm -rf "$w";[ -z "$pending" ] || rm -f "$pending"' EXIT
field() { printf '%s' "$1" | sh "$SELF/../format.sh" encode; }
regular_model() {
 sh "$SELF/../freeze-input.sh" "$root" "$w/snapshot" "$1" "$w/$2" &&
 sh "$SELF/model.sh" read "$w/$2" --out "$w/$2.model" &&
 sh "$SELF/../structured/bind-source.sh" "$w/$2.model" "$w/$2" yaml
}
declared_inputs() {
 : > "$w/declared"
 if awk -F '\t' '$1=="subject" && $2=="INGREDIENTS.md" && $7=="tracked" {found=1} END{exit !found}' "$w/snapshot";then
  sh "$SELF/../freeze-input.sh" "$root" "$w/snapshot" INGREDIENTS.md "$w/INGREDIENTS.md" &&
  sh "$SELF/../../declared-state.sh" "$w" > "$w/declared" || return 2
 fi
}
discover() {
 canonical=.github/workflows/repackage-on-ingredient-bump.yml
 : > "$w/callers"
 awk -F '\t' -v canonical="$canonical" '
  $1=="subject" && $7=="tracked" && $2~/^[.]github\/workflows\/[^\/]+[.]ya?ml$/ {
   if($2==canonical)print $2;else other[++n]=$2
  }
  END {for(i=1;i<=n;i++)print other[i]}
 ' "$w/snapshot" > "$w/workflows" || return 2
 while IFS= read -r candidate;do
  rm -f "$w/candidate" "$w/candidate.model"
  regular_model "$candidate" candidate || return 2
  status=0
  awk -v inspect=discover -f "$SELF/../structured/json-library.awk" -f "$SELF/expressions.awk" -f "$SELF/repackage-caller.awk" "$w/candidate.model" > "$w/jobs" || status=$?
  [ "$status" = 0 ] || return "$status"
  [ -s "$w/jobs" ] || continue
  if [ "$candidate" = "$canonical" ];then printf '%s\n' "$candidate" > "$w/callers";return 0;fi
  printf '%s\n' "$candidate" >> "$w/callers"
 done < "$w/workflows"
}
verify() {
 if [ "$(awk 'END{print NR}' "$w/callers")" -gt 1 ];then
  printf 'multiple nonconventional workflows call the shared repackage workflow: %s\n' "$(paste -s -d ' ' "$w/callers")" >&2;return 1
 fi
 if [ ! -s "$w/callers" ];then
  if awk -F '\t' '$1!="upstream" {found=1} END{exit !found}' "$w/declared";then
   echo 'declared release ingredients have no shared repackage caller' >&2;return 1
  fi
  printf 'not-applicable\t.\tno repackage caller or declared release-moving ingredients\n'
  return 0
 fi
 IFS= read -r caller < "$w/callers"
 regular_model "$caller" caller || return 2
 awk -v inspect=caller -f "$SELF/../structured/json-library.awk" -f "$SELF/expressions.awk" -f "$SELF/repackage-caller.awk" "$w/caller.model" > "$w/dispatch" || return $?
 tab=$(printf '\t')
 IFS="$tab" read -r release input < "$w/dispatch" || return 2
 [ "$release" != "${caller##*/}" ] || { echo 'repackage must dispatch a distinct release workflow' >&2;return 1; }
 if ! awk -F '\t' -v path=".github/workflows/$release" '$1=="subject" && $2==path && $7=="tracked" {found=1} END{exit !found}' "$w/snapshot";then
  echo "repackage dispatch workflow $release is untracked or missing" >&2;return 1
 fi
 regular_model ".github/workflows/$release" release || return 2
 awk -v inspect=release -v input="$input" -f "$SELF/../structured/json-library.awk" -f "$SELF/expressions.awk" \
     -f "$SELF/repackage-caller.awk" "$w/release.model" || return $?
 (cd "$root" && sh "$SELF/../../ingredient-pins.sh" "$w/caller") > "$w/pins" || return 2
 if [ ! -s "$w/pins" ];then echo 'shared repackage caller watches no tracked ingredient pins' >&2;return 1;fi
 awk -F '\t' '
  FILENAME==ARGV[1] {path=$0;sub(/:.*/,"",path);selected[path]=$0;next}
  {
   path=$2;sub(/:.*/,"",path)
   if($1=="upstream" && (path in selected) && (selected[path]!=$2 || index($2,":")==0)) {
    print "the caller still treats the declared own upstream as an ingredient: " $2 > "/dev/stderr";bad=1
   } else if($1!="upstream" && !(path in selected)) {
    print "declared ingredient is absent from the caller filter: " $2 > "/dev/stderr";bad=1
   }
  }
  END {exit bad?1:0}
 ' "$w/pins" "$w/declared" || return 1
 awk -F '\t' -f "$SELF/../structured/json-library.awk" -f "$SELF/expressions.awk" -f /dev/stdin "$w/snapshot" > "$w/ci-paths" <<'AWK' || return 2
$1=="subject" && $7=="tracked" && $2~/^[.]github\// {print decode($2)}
AWK
 sh "$SELF/model.sh" applicable --model "$w/caller.model" --event push --ref refs/heads/main \
  --default-ref refs/heads/main --paths "$w/ci-paths" > "$w/ci" || return 2
 if ! awk -F '\t' '$1=="applicable" {n++;verdict=$2} END{exit !(n==1 && verdict=="no")}' "$w/ci";then
  echo 'the repackage trigger includes a tracked CI-only GitHub configuration file' >&2;return 1
 fi
 printf 'pass\t%s\tshared caller covers its tracked release pins on main and dispatches %s with a declared %s input\n' "$caller" "$release" "$input"
}
printf 'schema\tshipyard-policy/v1\n' > "$w/report"
status=0
if sh "$SELF/../snapshot.sh" --root "$root" --out "$w/snapshot";then
 shasum -a 256 < "$w/snapshot" > "$w/hash";read -r digest rest < "$w/hash"
 printf 'identity\tsnapshot-sha256\t%s\n' "$digest" >> "$w/report"
 { declared_inputs && discover && verify; } > "$w/result" 2> "$w/error" || status=$?
 if ! sh "$SELF/../snapshot.sh" --root "$root" --out "$w/current" || ! cmp -s "$w/snapshot" "$w/current";then
  echo 'source changed during repackage caller inspection' > "$w/error";status=2
 fi
else
 echo 'tracked source snapshot is unavailable' > "$w/error";status=2
fi
case "$status" in
 0)
  tab=$(printf '\t')
  IFS="$tab" read -r verdict subject reason < "$w/result" || exit 2
  remedy=- ;;
 1)verdict=fail;subject=.;reason=$(cat "$w/error");remedy='restore the main-only shared caller, ingredient filter and dispatch input' ;;
 *)status=2;verdict=blocked;subject=.;reason=$(cat "$w/error");remedy='restore complete source-bound caller and release workflow declarations' ;;
esac
[ -n "$reason" ] || reason='native repackage inspection could not complete'
printf 'result\trepackage-caller\t%s\t%s\t%s\t%s\n' "$verdict" "$(field "$subject")" "$(field "$reason")" "$remedy" >> "$w/report"
printf 'end\t%s\n' "$(awk 'END{print NR-1}' "$w/report")" >> "$w/report"
sh "$SELF/../format.sh" validate "$w/report"
pending=$(mktemp "$out.pending.XXXXXX");cp "$w/report" "$pending"
[ ! -e "$out" ] && [ ! -L "$out" ] || exit 2
mv "$pending" "$out";pending=
exit "$status"
