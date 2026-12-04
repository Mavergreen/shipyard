#!/bin/sh
# platform: host-agnostic
# spec: tests/shipyard-scaffold-test.sh -- generation and owned-file checks do not execute or overwrite editable recipes.
set -eu
umask 022
SELF=$(CDPATH='' cd "$(dirname "$0")" && pwd -P)
check=;out=;facts=;kind=;short=;snapshot=
if [ "${1-}" = --check ];then
 case $# in
  2);;
  4) [ "$3" = --snapshot ] && [ -f "$4" ] || exit 2;snapshot=$4;;
  *)exit 2;;
 esac
 check=$(CDPATH='' cd "$2" && pwd -P) || exit 2
 [ -f "$check/.shipyard-scaffold.tsv" ] && [ ! -L "$check/.shipyard-scaffold.tsv" ] || exit 2
 facts=$check/.shipyard-scaffold.tsv;SCAFFOLD_MODE=manifest
else
 [ $# = 6 ] && [ "$3" = --out ] && [ "$5" = --facts ] || exit 2
 kind=$1;short=$2;out=$4;facts=$6;SCAFFOLD_MODE=facts
 [ -n "$out" ] && [ ! -e "$out" ] && [ ! -L "$out" ] || exit 2
 parent=$(CDPATH='' cd "$(dirname "$out")" && pwd -P) || exit 2
 out=$parent/$(basename "$out")
fi
[ -f "$facts" ] && [ ! -L "$facts" ] || exit 2
w=$(mktemp -d "${TMPDIR:-/tmp}/shipyard-scaffold.XXXXXX");published=0;owned=0
trap 'rc=$?;rm -rf "$w";if [ "$owned" = 1 ] && [ "$published" != 1 ];then rm -rf "$out";fi;exit "$rc"' EXIT
if [ -n "$snapshot" ];then
 sh "$SELF/policy/freeze-input.sh" "$check" "$snapshot" .shipyard-scaffold.tsv "$w/facts" || exit 2
else
 cp "$facts" "$w/facts"
fi
tr -d '\000' < "$w/facts" > "$w/no-nul";cmp -s "$w/facts" "$w/no-nul" || exit 2
SCAFFOLD_KIND=$kind SCAFFOLD_SHORT=$short
export SCAFFOLD_KIND SCAFFOLD_SHORT SCAFFOLD_MODE
awk -f "$SELF/policy/scaffold-facts.awk" "$w/facts" > "$w/manifest" || exit 2
value() { awk -F '\t' -v key="$1" '$1=="identity" && $2==key {print $3}' "$w/manifest"; }
kind=$(value kind);short=$(value short);product=$(value product)
scheme=$(value versioning);upstream=$(value upstream-version)
# spec: tests/shipyard-scaffold-test.sh -- the shared native validator owns reserved names; an empty retirement list forbids new cross products.
printf '%s dev.mavergreen.%s scaffold-validation\n' "$short" "$short" > "$w/names"
printf '# none\n' > "$w/retiring"
[ -f "$SELF/policy/registry-observation.awk" ] && [ ! -L "$SELF/policy/registry-observation.awk" ] || exit 2
registry_status=0
env -i PATH="$PATH" HOME="$w" LC_ALL=C TMPDIR="$w/" MAVERGREEN_PRODUCT_NAMES="$w/names" MAVERGREEN_RETIRING_CROSS_NAMES="$w/retiring" sh "$SELF/product-name.sh" observe > "$w/registry-observations" 2> "$w/registry-error" || registry_status=$?
if ! awk -F '\t' -v producer_status="$registry_status" -f "$SELF/policy/registry-observation.awk" "$w/registry-observations";then
 echo 'scaffold: complete shared name validation is unavailable' >&2;exit 2
fi
[ "$registry_status" = 0 ] || { echo "scaffold: product short name is not allowed: $short" >&2;cat "$w/registry-error" >&2;exit 2; }
mkdir -p "$w/tree/.github" "$w/tree/build"
cp "$w/manifest" "$w/tree/.shipyard-scaffold.tsv"
printf '/VERSION\n.superpowers/\n.idea/\n/_build/\n' > "$w/tree/.gitignore"
printf 'platform\nspec\n' > "$w/tree/comment-reasons"
printf '%s\n' '{"$schema":"https://docs.renovatebot.com/renovate-schema.json","extends":["github>Mavergreen/shipyard"]}' > "$w/tree/.github/renovate.json"
[ -f "$SELF/templates/msc.sh" ] && [ ! -L "$SELF/templates/msc.sh" ] || exit 2
cp -p "$SELF/templates/msc.sh" "$w/tree/build/msc.sh"
printf '# %s\n\n**This README has not been read or edited by a human yet.** Until it has, this project cannot cut its first release.\n' "$product" > "$w/tree/README.md"
printf '# Ingredients\n\n## Versioning\n\n- %s\n\n## Declared state\n\n- upstream: UPSTREAM_VERSION\n' "$scheme" > "$w/tree/INGREDIENTS.md"
printf '%s\n' "$upstream" > "$w/tree/UPSTREAM_VERSION"
cat > "$w/tree/build/build.sh" <<'RECIPE'
#!/bin/sh
# platform: host-agnostic
# spec: scripts/shipyard-scaffold.sh -- product compilation remains product-owned and must be implemented before use.
set -eu
echo 'build: implement the product recipe and its applicable proof collection' >&2
exit 2
RECIPE
chmod 755 "$w/tree/build/build.sh"
cat > "$w/tree/build/release-plan.sh" <<'PLANNER'
#!/bin/sh
# platform: host-agnostic
# spec: release-plan.sh -- delegate the closed context and complete source to the shared pure planner.
set -eu
[ $# = 4 ] && [ "$1" = --context ] && [ "$3" = --out ] || exit 2
SELF=$(CDPATH='' cd "$(dirname "$0")" && pwd -P)
ROOT=$(CDPATH='' cd "$SELF/.." && pwd -P)
. "$SELF/msc.sh"
exec sh "$SHIPYARD/release-plan.sh" --root "$ROOT" --context "$2" --out "$4"
PLANNER
chmod 755 "$w/tree/build/release-plan.sh"

mode() { ls -ld "$1" | cut -c1-10; }
missing_owned() { echo "scaffold: missing owned file: $1" >&2;exit 1; }
if [ -n "$check" ];then
 [ ! -L "$check/.github" ] && [ ! -L "$check/build" ] || exit 2
 for path in .shipyard-scaffold.tsv .gitignore comment-reasons .github/renovate.json build/msc.sh build/release-plan.sh;do
  observed=$check/$path
  if [ -z "$snapshot" ];then
   [ -f "$observed" ] && [ ! -L "$observed" ] || missing_owned "$path"
  else
   captured_mode=$(awk -F '\t' -v path="$path" '
    $1=="subject" && $2==path {n++;if($3=="file" && $4~/^[0-7][0-7]?[0-7]?[0-7]?$/)mode=$4}
    END{if(n>1 || (n==1 && mode==""))exit 2;print mode}
   ' "$snapshot") || exit 2
   if [ -z "$captured_mode" ];then
    [ ! -e "$observed" ] && [ ! -L "$observed" ] || exit 2
    missing_owned "$path"
   fi
   if [ "$path" = .shipyard-scaffold.tsv ];then
    observed=$w/facts
   else
    observed=$w/owned
    sh "$SELF/policy/freeze-input.sh" "$check" "$snapshot" "$path" "$observed" --allow-candidate || exit 2
   fi
   chmod "$captured_mode" "$observed" || exit 2
  fi
  cmp -s "$w/tree/$path" "$observed" && [ "$(mode "$w/tree/$path")" = "$(mode "$observed")" ] || { echo "scaffold: owned file drift: $path" >&2;exit 1; }
  [ "$observed" != "$w/owned" ] || rm "$observed"
 done
 operation=check
else
 # spec: tests/shipyard-scaffold-test.sh -- exclusive creation refuses an existing destination; all bytes are prepared before exposure.
 mkdir "$out" || exit 2
 owned=1
 cp -pR "$w/tree/." "$out/" || exit 2
 published=1;operation=create
fi
printf 'schema\tshipyard-scaffold-result/v1\nidentity\toperation\t%s\nidentity\tkind\t%s\nidentity\tshort\t%s\nidentity\tscope\tinitialization\nidentity\texecution-authority\tnone\nidentity\tadoption-readiness\tincomplete\nend\t6\n' "$operation" "$kind" "$short"
