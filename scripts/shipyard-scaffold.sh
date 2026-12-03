#!/bin/sh
# platform: host-agnostic
# spec: tests/shipyard-scaffold-test.sh -- generation and owned-file checks do not execute or overwrite editable recipes.
set -eu
umask 022
SELF=$(CDPATH='' cd "$(dirname "$0")" && pwd -P)
check=;out=;facts=;kind=;short=
if [ $# = 2 ] && [ "$1" = --check ];then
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
cp "$facts" "$w/facts"
tr -d '\000' < "$w/facts" > "$w/no-nul";cmp -s "$w/facts" "$w/no-nul" || exit 2
SCAFFOLD_KIND=$kind SCAFFOLD_SHORT=$short
export SCAFFOLD_KIND SCAFFOLD_SHORT SCAFFOLD_MODE
awk -f "$SELF/policy/scaffold-facts.awk" "$w/facts" > "$w/manifest" || exit 2
value() { awk -F '\t' -v key="$1" '$1=="identity" && $2==key {print $3}' "$w/manifest"; }
kind=$(value kind);short=$(value short);product=$(value product)
scheme=$(value versioning);upstream=$(value upstream-version)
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
if [ -n "$check" ];then
 [ ! -L "$check/.github" ] && [ ! -L "$check/build" ] || exit 2
 for path in .shipyard-scaffold.tsv .gitignore comment-reasons .github/renovate.json build/msc.sh build/release-plan.sh;do
  [ -f "$check/$path" ] && [ ! -L "$check/$path" ] || { echo "scaffold: missing owned file: $path" >&2;exit 1; }
  cmp -s "$w/tree/$path" "$check/$path" && [ "$(mode "$w/tree/$path")" = "$(mode "$check/$path")" ] || { echo "scaffold: owned file drift: $path" >&2;exit 1; }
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
