#!/bin/sh
# platform: host-agnostic
# spec: tests/shipyard-scaffold-test.sh -- generation and owned-file checks do not execute or overwrite editable recipes.
set -eu
umask 022
SELF=$(CDPATH='' cd "$(dirname "$0")/../.." && pwd -P)
check=;out=;facts=;kind=;short=;snapshot=;line_bindings=0
if [ "${1-}" = --line-bindings ];then
 line_bindings=1
 shift
 set -- --check "$@"
fi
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
LC_ALL=C awk -f "$SELF/policy/scaffold-line.awk" -f "$SELF/policy/scaffold-facts.awk" "$w/facts" > "$w/manifest" || exit 2
value() { awk -F '\t' -v key="$1" '$1=="identity" && $2==key {print $3}' "$w/manifest"; }
kind=$(value kind);short=$(value short);product=$(value product)
scheme=$(value versioning);upstream=$(value upstream-version)
repository=$(value repository);line_basis=$(value line-basis);group=$(value group)
registry_repo=scaffold-validation;identifier=dev.mavergreen.$short
if [ -n "$line_basis" ];then
 printf '%s\n' "$upstream" | LC_ALL=C awk -v check_basis="$line_basis" -f "$SELF/policy/scaffold-line.awk" > "$w/initial-line" || exit 2
 tab=$(printf '\t')
 IFS="$tab" read -r line cap < "$w/initial-line"
 registry_repo=${repository#Mavergreen/}
 stem=${registry_repo%"-$line"}
 identifier=dev.mavergreen.$stem.$short
 if [ -n "$check" ];then
  if [ -n "$snapshot" ];then
   sh "$SELF/policy/freeze-input.sh" "$check" "$snapshot" UPSTREAM_VERSION "$w/upstream" --allow-candidate || exit 2
  else
   [ -f "$check/UPSTREAM_VERSION" ] && [ ! -L "$check/UPSTREAM_VERSION" ] || exit 2
   cp "$check/UPSTREAM_VERSION" "$w/upstream" || exit 2
  fi
  if ! LC_ALL=C awk -v check_basis="$line_basis" -f "$SELF/policy/scaffold-line.awk" "$w/upstream" > "$w/current-line";then
   echo 'scaffold: lined repo requires a single valid root UPSTREAM_VERSION' >&2;exit 1
  fi
  if ! cmp -s "$w/initial-line" "$w/current-line";then
   echo "scaffold: upstream line has changed from $repository; a new line needs its own repo" >&2;exit 1
  fi
 fi
fi
repository_kind="line repo"
if [ "$kind" = shared-port ];then repository=Mavergreen/$short;repository_kind="shared port repo";fi
if [ -n "$check" ] && [ -n "$repository" ];then
  if [ -e "$check/.git" ] || [ -L "$check/.git" ];then
   origin_status=0
   sh "$SELF/policy/git-read.sh" "$check" github-repository > "$w/origin" || origin_status=$?
   case "$origin_status" in
    0)
     if ! LC_ALL=C awk -v expected="$repository" 'NR==1 && tolower($0)==tolower(expected) {matches=1} END{exit !(NR==1 && matches)}' "$w/origin";then
      echo "scaffold: GitHub origin does not match $repository_kind $repository" >&2;exit 1
     fi;;
    1);;
    *)exit 2;;
   esac
  fi
fi
# spec: tests/shipyard-scaffold-test.sh -- the shared native validator owns reserved names; an empty retirement list forbids new cross products.
printf '%s %s %s\n' "$short" "$identifier" "$registry_repo" > "$w/names"
printf '# none\n' > "$w/retiring"
[ -f "$SELF/policy/registry-observation.awk" ] && [ ! -L "$SELF/policy/registry-observation.awk" ] || exit 2
registry_status=0
env -i PATH="$PATH" HOME="$w" LC_ALL=C TMPDIR="$w/" MAVERGREEN_PRODUCT_NAMES="$w/names" MAVERGREEN_RETIRING_CROSS_NAMES="$w/retiring" sh "$SELF/product-name.sh" observe > "$w/registry-observations" 2> "$w/registry-error" || registry_status=$?
if ! awk -F '\t' -v producer_status="$registry_status" -f "$SELF/policy/registry-observation.awk" "$w/registry-observations";then
 echo 'scaffold: complete shared name validation is unavailable' >&2;exit 2
fi
[ "$registry_status" = 0 ] || { echo "scaffold: product short name is not allowed: $short" >&2;cat "$w/registry-error" >&2;exit 2; }
if [ "$line_bindings" = 1 ];then
 [ -n "$line_basis" ] || exit 2
 printf '%s\t%s\t%s\t%s\t%s\n' "$short" "$group" "$line" "$repository" "$cap"
 exit 0
fi
mkdir -p "$w/tree/.github" "$w/tree/build"
cp "$w/manifest" "$w/tree/.shipyard-scaffold.tsv"
printf '/VERSION\n.superpowers/\n.idea/\n/_build/\n' > "$w/tree/.gitignore"
printf 'platform\nspec\n' > "$w/tree/comment-reasons"
owned_files='.shipyard-scaffold.tsv .gitignore comment-reasons .github/renovate.json build/msc.sh build/release-plan.sh'
skill_discovery=$(value skill-discovery)
if [ -n "$skill_discovery" ];then
 mkdir "$w/tree/.claude"
 cat > "$w/tree/.claude/settings.json" <<'JSON'
{
  "extraKnownMarketplaces": {
    "mavergreen": {
      "source": { "source": "github", "repo": "Mavergreen/shipyard" }
    }
  },
  "enabledPlugins": {
    "mavergreen@mavergreen": true
  }
}
JSON
 owned_files="$owned_files .claude/settings.json"
fi
build_host=$(value build-host)
port_version=$(value shared-port-version)
if [ -n "$build_host" ];then
 case "$build_host" in linux) build_runner=ubuntu-latest;;modern-macos) build_runner=macos-latest;;*) exit 2;;esac
 [ -f "$SELF/templates/scaffold-build.yml.in" ] && [ ! -L "$SELF/templates/scaffold-build.yml.in" ] || exit 2
 mkdir "$w/tree/.github/workflows"
 sed "s/@build-runner@/$build_runner/" "$SELF/templates/scaffold-build.yml.in" > "$w/tree/.github/workflows/ci.yml" || exit 2
 owned_files="$owned_files .github/workflows/ci.yml"
fi
if [ "$kind" = shared-port ];then
 for template in scaffold-port-release.yml.in scaffold-port-archive.sh.in;do
  [ -f "$SELF/templates/$template" ] && [ ! -L "$SELF/templates/$template" ] || exit 2
 done
 mkdir "$w/tree/.github/workflows"
 sed -e "s/@port@/$short/g" -e "s/@display@/$product/g" "$SELF/templates/scaffold-port-release.yml.in" > "$w/tree/.github/workflows/release.yml" || exit 2
 sed "s/@port@/$short/g" "$SELF/templates/scaffold-port-archive.sh.in" > "$w/tree/build/source-archive.sh" || exit 2
 chmod 755 "$w/tree/build/source-archive.sh"
 owned_files="$owned_files .github/workflows/release.yml build/source-archive.sh"
 cat > "$w/tree/PORT.md" <<'PORT'
# Shared port changes

## What changes

TODO: Describe the changes carried in the port.

## Why

TODO: Explain why those changes are shared by multiple upstream lines.

## What has to stay true

TODO: Record the invariant that each line relies on.

## When to reconsider

TODO: Explain what would allow the shared changes to be removed.
PORT
fi

if [ -n "$line_basis" ];then
 renovate_dependency=$(value renovate-dependency)
 renovate_dependency=${renovate_dependency:-$group}-$line
 renovate_package=$(value renovate-package)
 renovate_datasource=$(value renovate-datasource)
 renovate_prefix=$(value renovate-tag-prefix)
 {
  printf '%s\n' '{' '  "$schema":"https://docs.renovatebot.com/renovate-schema.json",' '  "extends":["github>Mavergreen/shipyard"],'
  printf '%s\n' '  "customManagers":[{' '    "customType":"regex",' '    "managerFilePatterns":["/^UPSTREAM_VERSION$/"],'
  printf '%s\n' '    "matchStrings":["^(?<currentValue>\\S+)\\s*$"],'
  printf '    "depNameTemplate":"%s","packageNameTemplate":"%s",\n' "$renovate_dependency" "$renovate_package"
  if [ -n "$renovate_prefix" ];then printf '    "extractVersionTemplate":"^%s(?<version>.+)$",\n' "$renovate_prefix";fi
  printf '    "datasourceTemplate":"%s"\n' "$renovate_datasource"
  if [ -n "$port_version" ];then
   shared_port=$stem-port
   printf '  },{"customType":"regex","managerFilePatterns":["/^components/%s/version$/"],\n' "$shared_port"
   printf '%s\n' '    "matchStrings":["^(?<currentValue>\\S+)\\s*$"],'
   printf '    "depNameTemplate":"Mavergreen/%s","datasourceTemplate":"github-releases","extractVersionTemplate":"^v(?<version>.+)$"\n' "$shared_port"
  fi
  printf '%s\n' '  }],'
  printf '  "packageRules":[{"matchDepNames":["%s"],"allowedVersions":"%s"}]\n' "$renovate_dependency" "$cap"
  printf '%s\n' '}'
 } > "$w/tree/.github/renovate.json"
 [ -f "$SELF/templates/line-stage-product.sh" ] && [ ! -L "$SELF/templates/line-stage-product.sh" ] || exit 2
 cp -p "$SELF/templates/line-stage-product.sh" "$w/tree/build/stage-product.sh"
 owned_files="$owned_files build/stage-product.sh"
 if [ -n "$port_version" ];then
  shared_port=$stem-port
  for template in scaffold-line-port-source.sh.in scaffold-line-port-repackage.yml.in;do
   [ -f "$SELF/templates/$template" ] && [ ! -L "$SELF/templates/$template" ] || exit 2
  done
  mkdir -p "$w/tree/components/$shared_port" "$w/tree/.github/workflows"
  printf '%s\n' "$port_version" > "$w/tree/components/$shared_port/version"
  sed "s/@port@/$shared_port/g" "$SELF/templates/scaffold-line-port-source.sh.in" > "$w/tree/build/resolve-port-source.sh" || exit 2
  sed "s/@port@/$shared_port/g" "$SELF/templates/scaffold-line-port-repackage.yml.in" > "$w/tree/.github/workflows/repackage-on-ingredient-bump.yml" || exit 2
  chmod 755 "$w/tree/build/resolve-port-source.sh"
  owned_files="$owned_files build/resolve-port-source.sh .github/workflows/repackage-on-ingredient-bump.yml"
  if [ -n "$check" ];then
   pin_path=components/$shared_port/version
   [ ! -L "$check/components" ] && [ ! -L "$check/components/$shared_port" ] || exit 2
   if [ -n "$snapshot" ];then
    sh "$SELF/policy/freeze-input.sh" "$check" "$snapshot" "$pin_path" "$w/port-pin" --allow-candidate || exit 2
   else
    [ -f "$check/$pin_path" ] && [ ! -L "$check/$pin_path" ] || exit 2
    cp "$check/$pin_path" "$w/port-pin" || exit 2
   fi
   if ! LC_ALL=C awk 'NR==1 && /^[0-9]+[.][0-9]+[.][0-9]+$/ {valid=1} END{exit !(NR==1 && valid)}' "$w/port-pin";then
    echo 'scaffold: the shared port dependency must be pinned to a bare semver release' >&2;exit 1
   fi
  fi
 fi
else
 printf '%s\n' '{"$schema":"https://docs.renovatebot.com/renovate-schema.json","extends":["github>Mavergreen/shipyard"]}' > "$w/tree/.github/renovate.json"
fi
[ -f "$SELF/templates/msc.sh" ] && [ ! -L "$SELF/templates/msc.sh" ] || exit 2
cp -p "$SELF/templates/msc.sh" "$w/tree/build/msc.sh"
printf '# %s\n\n**This README has not been read or edited by a human yet.** Until it has, this project cannot cut its first release.\n' "$product" > "$w/tree/README.md"
printf '# Ingredients\n\n## Versioning\n\n- %s\n\n## Declared state\n\n- upstream: UPSTREAM_VERSION\n' "$scheme" > "$w/tree/INGREDIENTS.md"
printf '%s\n' "$upstream" > "$w/tree/UPSTREAM_VERSION"
if [ -n "$port_version" ];then
 printf '\n## Build ingredients\n\n| Ingredient | Pin | Renovate | On a bump |\n| --- | --- | --- | --- |\n' >> "$w/tree/INGREDIENTS.md"
 printf '| %s | `components/%s/version` | GitHub releases | Repackage this line |\n' "$shared_port" "$shared_port" >> "$w/tree/INGREDIENTS.md"
fi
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

# spec: tests/policy-action-version-current-test.sh -- check native parsed workflow steps before publishing the staged scaffold.
for path in $owned_files;do
 case "$path" in .github/workflows/*.yml|.github/workflows/*.yaml);;*)continue;;esac
 catalog=$SELF/policy/action-majors.tsv
 [ -f "$catalog" ] && [ ! -L "$catalog" ] || exit 2
 if ! sh "$SELF/policy/workflow/model.sh" read "$w/tree/$path" --out "$w/action-model" ||
    ! sh "$SELF/policy/structured/bind-source.sh" "$w/action-model" "$w/tree/$path" yaml ||
    ! LC_ALL=C awk -v workflow="$path" -f "$SELF/policy/workflow/action-version-current.awk" \
      "$catalog" "$w/action-model";then
  exit 2
 fi
 rm -f "$w/action-model"
done

mode() { ls -ld "$1" | cut -c1-10; }
missing_owned() { echo "scaffold: missing owned file: $1" >&2;exit 1; }
if [ -n "$check" ];then
 [ ! -L "$check/.github" ] && [ ! -L "$check/build" ] || exit 2
 [ -z "$skill_discovery" ] || [ ! -L "$check/.claude" ] || exit 2
 # spec: tests/policy-scaffold-drift-test.sh -- use the declared marketplace for the family skill.
 if [ -n "$skill_discovery" ];then
  local_skill=.claude/skills/mavergreen-conventions/SKILL.md
  if [ -e "$check/$local_skill" ] || [ -L "$check/$local_skill" ];then
   printf 'scaffold: local conventions skill shadows the Mavergreen marketplace: %s\n' "$local_skill" >&2;exit 1
  fi
 fi
 if [ -n "$build_host" ] || [ "$kind" = shared-port ] || [ -n "$port_version" ];then
  [ ! -L "$check/.github/workflows" ] || exit 2
 fi
 for path in $owned_files;do
  observed=$check/$path
  if [ -z "$snapshot" ];then
   [ -f "$observed" ] && [ ! -L "$observed" ] || missing_owned "$path"
  else
   captured_mode=$(awk -F '\t' -v path="$path" '
    $1=="subject" && $2==path {
      n++
      if($7=="candidate")mode="candidate"
      else if($7=="tracked" && $3=="file" && $4~/^[0-7][0-7]?[0-7]?[0-7]?$/)mode=$4
    }
    END{if(n>1 || (n==1 && mode==""))exit 2;print mode}
   ' "$snapshot") || exit 2
   if [ "$captured_mode" = candidate ];then
    printf 'scaffold: owned file must be tracked: %s\n' "$path" >&2;exit 1
   fi
   if [ -z "$captured_mode" ];then
    [ ! -e "$observed" ] && [ ! -L "$observed" ] || exit 2
    missing_owned "$path"
   fi
   if [ "$path" = .shipyard-scaffold.tsv ];then
    observed=$w/facts
   else
    observed=$w/owned
    sh "$SELF/policy/freeze-input.sh" "$check" "$snapshot" "$path" "$observed" || exit 2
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
