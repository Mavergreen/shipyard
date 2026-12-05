#!/bin/sh
# platform: host-agnostic
#   usage: check-preset-icon-source.sh CALLER_CHECKOUT PRESET_CONF [PACKAGED_CONF]
# spec: tests/policy-preset-icon-source-test.sh -- inspect the checked-out preset and its immutable native workflow source.
set -eu
case "$#" in 2|3);;*)exit 2;;esac
SELF=$(CDPATH='' cd "$(dirname "$0")" && pwd -P)
. "$SELF/lib/standalone-tree.sh"
root=$(sh "$SELF/policy/repository-root.sh" "$1") || exit 2
conf=$2
packaged=${3:-}
case "$conf" in ''|*[!A-Za-z0-9._/-]*)exit 2;;esac
shipyard_standalone_relative_path "$conf" || exit 2
GIT_NO_REPLACE_OBJECTS=1;export GIT_NO_REPLACE_OBJECTS
git_read() { sh "$SELF/policy/git-read.sh" "$root" "$@"; }
head=$(git_read rev-parse --verify 'HEAD^{commit}') || exit 2
w=$(mktemp -d "${TMPDIR:-/tmp}/preset-icon-source.XXXXXX")
trap 'rm -rf "$w"' EXIT
refuse() { printf 'check-preset-icon-source: %s\n' "$1" >&2;exit "$2"; }
git_read ls-tree "$head" -- "$conf" > "$w/conf-tree" || exit 2
LC_ALL=C awk -F '\t' -v path="$conf" '
  NF==2 && $2==path && $1~/^100(644|755) blob / {found++}
  END{exit !(NR==1 && found==1)}
' "$w/conf-tree" || refuse "$conf must name a committed preset config" 2
git_read show "$head:$conf" > "$w/config" || exit 2
[ -f "$root/$conf" ] && [ ! -L "$root/$conf" ] && cmp -s "$w/config" "$root/$conf" ||
  refuse "$conf differs from the selected commit" 2
if [ -n "$packaged" ];then
  [ -f "$packaged" ] && [ ! -L "$packaged" ] || refuse "the packaged $conf must be a regular file" 1
  # spec: tests/policy-preset-icon-source-test.sh -- compare the installed provider declarations without evaluating the preset shell source.
  LC_ALL=C awk -F '=' '
    /^(APT_REPO|APT_KEY_URL|APT_PKGS|ICON_URL|ICON_GLOB)=/ {
      value=substr($0,length($1)+2); sub(/\r$/,"",value)
      if(value=="" || value=="\047\047" || value=="\"\"")bad=1
      if(FILENAME==ARGV[1]) {if($1 in configured)bad=1;configured[$1]=value;next}
      if(!($1 in configured) || value!=configured[$1] || installed[$1]++)bad=1
    }
    END{for(key in configured){n++;if(installed[key]!=1)bad=1};exit bad || n!=5}
  ' "$w/config" "$packaged" || refuse "the packaged $conf selects different or unavailable icon sources" 1
  # spec: tests/policy-preset-icon-source-test.sh -- bind each accepted declaration to the source selected by the recurring check.
  LC_ALL=C awk '
    {
      line=$0
      sub(/\r$/,"",line)
      sub(/^[ \t]*/,"",line)
      sub(/^(export|readonly)[ \t]+/,"",line)
      if(line!~/^ICON_URL_(FINGERPRINT|SOURCE|ARCHIVE)=/)next
      field=line;sub(/=.*/,"",field)
      value=substr(line,length(field)+2)
      if(FILENAME==ARGV[1]) {
        if(field in recorded)bad=1
        recorded[field]=value
      } else if(!(field in recorded) || value!=recorded[field] || installed[field]++)bad=1
    }
    END{for(field in recorded)if(installed[field]!=1)bad=1;exit bad}
  ' "$w/config" "$packaged" || refuse "the packaged $conf changes the recorded accepted icon evidence" 1
fi
git_read ls-tree -r "$head" -- .github/workflows > "$w/tree" || exit 2
LC_ALL=C awk -F '\t' '
  NF==2 && $1~/^100(644|755) blob / && $2~/^[.]github\/workflows\/[A-Za-z0-9_.-]+[.]ya?ml$/ {print $2}
' "$w/tree" > "$w/workflows"
printf '%s\n' "$conf" > "$w/paths"
shared=Mavergreen/shipyard/.github/workflows/preset-icons.yml@v1
while IFS= read -r workflow;do
  git_read show "$head:$workflow" > "$w/workflow" || exit 2
  grep -qF 'Mavergreen/shipyard/.github/workflows/preset-icons.yml@' "$w/workflow" || continue
  rm -f "$w/model"
  sh "$SELF/policy/workflow/model.sh" read "$w/workflow" --out "$w/model" ||
    refuse "cannot model the selected preset caller $workflow" 2
  status=0
  LC_ALL=C awk -v conf="$conf" -v shared="$shared" -f "$SELF/policy/workflow/preset-icon-source.awk" "$w/model" || status=$?
  case "$status" in 0);;3)continue;;*)refuse "cannot classify the selected preset caller $workflow" 2;;esac
  sh "$SELF/policy/workflow/model.sh" applicable --model "$w/model" --event push --ref refs/heads/main \
    --default-ref refs/heads/main --paths "$w/paths" > "$w/push" || refuse "cannot measure push triggers for $workflow" 2
  awk -F '\t' '$1=="applicable" && $2=="yes" {valid++} END{exit valid!=1}' "$w/push" || continue
  [ "$(git_read rev-parse --verify 'HEAD^{commit}')" = "$head" ] && cmp -s "$w/config" "$root/$conf" ||
    refuse 'the selected source changed during workflow validation' 2
  printf 'check-preset-icon-source: %s calls the shared icon workflow for %s on push and at least weekly\n' "$workflow" "$conf"
  exit 0
done < "$w/workflows"
refuse "$conf has no committed $shared caller covering a config push and at least a weekly schedule" 1
