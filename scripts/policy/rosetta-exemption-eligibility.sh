#!/bin/sh
# platform: host-agnostic
# spec: tests/policy-rosetta-exemption-eligibility-test.sh -- a supplied decision must bind one exact changed exemption and its committed use site.
set -eu
LC_ALL=C;GIT_NO_REPLACE_OBJECTS=1;GIT_GRAFT_FILE=/dev/null
export LC_ALL GIT_NO_REPLACE_OBJECTS GIT_GRAFT_FILE
SELF=$(CDPATH='' cd "$(dirname "$0")" && pwd -P)
arg_error() {
  echo 'usage: rosetta-exemption-eligibility.sh --root ROOT --base SHA --revision SHA --path PATH --maintainer LOGIN --maintainer-id ID [--decision FILE]' >&2
  exit 2
}
case "$#" in 12|14);;*)arg_error;;esac
[ "$1:$3:$5:$7:$9:${11}" = --root:--base:--revision:--path:--maintainer:--maintainer-id ] || arg_error
[ "$#" = 12 ] || [ "${13}" = --decision ] || arg_error
root=$(sh "$SELF/repository-root.sh" "$2") || exit 2
base=$4;tip=$6;path=$8;maintainer=${10};maintainer_id=${12};decision=${14:-}
for revision in "$base" "$tip";do
  case "${#revision}" in 40|64);;*)arg_error;;esac
  case "$revision" in *[!a-f0-9]*)arg_error;;esac
done
case "$path" in ''|/*|*//*|*/|*[!A-Za-z0-9/._+-]*)arg_error;;esac
case "/$path/" in */./*|*/../*)arg_error;;esac
case "$maintainer" in ''|-*|*-|*[!A-Za-z0-9-]*)arg_error;;esac
case "$maintainer_id" in ''|0*|*[!0-9]*)arg_error;;esac
tmp=$(CDPATH='' cd "${TMPDIR:-/tmp}" && pwd -P) || exit 2
case "$tmp/" in "${root%/}/"*)echo 'rosetta-exemption-eligibility: scratch overlaps the repository' >&2;exit 2;;esac
w=$(mktemp -d "$tmp/rosetta-exemption.XXXXXX")
trap 'rm -rf "$w"' EXIT
mkdir "$w/base" "$w/tip"
git_read() { sh "$SELF/git-read.sh" "$root" "$@"; }
digest() { hash=$(shasum -a 256 < "$1") || return 2;printf '%s\n' "${hash%% *}"; }
encode() { printf '%s' "$1" | sh "$SELF/format.sh" encode; }

repository=$(git_read github-repository) || exit 2
proposal=-;selected_hash=-;source_hash=-;decision_hash=-;reason=-;exit_condition=-
report() {
  {
    printf 'schema\tshipyard-policy/v1\nidentity\tscope\trosetta-exemption-eligibility\n'
    printf 'identity\texecution-authority\tnone\nidentity\tapproval-provenance\tsupplied\n'
    printf 'identity\trepository\t%s\nidentity\tbase\t%s\nidentity\trevision\t%s\nidentity\tpath\t%s\n' "$repository" "$base" "$tip" "$path"
    printf 'identity\tmaintainer-login\t%s\nidentity\tmaintainer-id\t%s\n' "$maintainer" "$maintainer_id"
    printf 'identity\tdeclaration-sha256\t%s\nidentity\tuse-site-sha256\t%s\nidentity\tproposal-sha256\t%s\n' "$selected_hash" "$source_hash" "$proposal"
    printf 'identity\tdecision-sha256\t%s\nidentity\treason\t%s\nidentity\texit-condition\t%s\n' "$decision_hash" "$reason" "$exit_condition"
    printf 'result\trosetta-exception-approved\t%s\t%s\t%s\t%s\nend\t16\n' "$1" "$path" "$2" "$3"
  } > "$w/report"
  sh "$SELF/format.sh" validate "$w/report" || exit 2
  cat "$w/report"
  case "$1" in blocked)exit 2;;fail)exit 1;;*)exit 0;;esac
}
blocked() { report blocked "$1" 'supply exact committed source and a matching decision from the named maintainer'; }
fail() { report fail "$1" 'record one literal path with its reason and exit'; }
git_read ancestor "$base" "$tip" || blocked 'the exact baseline is not a verified ancestor'
[ "$base" != "$tip" ] || report not-applicable 'baseline and proposal are the same commit' -

# spec: tests/policy-rosetta-exemption-eligibility-test.sh -- read regular immutable blobs without evaluating the use-site program.
read_blob() {
  git_read ls-tree "$1" -- "$2" > "$w/entry" || return 2
  [ -s "$w/entry" ] || return 1
  awk -F '\t' -v p="$2" '
    {if(NF==2 && $2==p && $1~/^100(644|755) blob [0-9a-f]+$/)ok++}
    END{exit !(NR==1 && ok==1)}
  ' "$w/entry" || return 2
  git_read show "$1:$2" > "$3" || return 2
}
base_status=0
read_blob "$base" INGREDIENTS.md "$w/base/INGREDIENTS.md" || base_status=$?
[ "$base_status" != 2 ] || blocked 'the baseline ingredient declaration is unreadable'
tip_status=0
read_blob "$tip" INGREDIENTS.md "$w/tip/INGREDIENTS.md" || tip_status=$?
case "$tip_status" in
  0);;
  1)report not-applicable 'the proposed source declares no exemption for this path' -;;
  *)blocked 'the proposed ingredient declaration is unreadable';;
esac
for side in base tip;do
  sh "$SELF/../deviations.sh" "$w/$side" > "$w/$side.deviations" || blocked 'a source revision has an invalid deviation declaration'
  awk -v p="$path" '$1=="rosetta" && $2==p' "$w/$side.deviations" > "$w/$side.selected" || exit 2
  [ "$(awk 'END{print NR+0}' "$w/$side.selected")" -le 1 ] || fail 'the exact path occurs in multiple exemption declarations'
done
[ -s "$w/tip.selected" ] || report not-applicable 'the proposed source declares no exact exemption for this path' -
site_status=0
read_blob "$tip" "$path" "$w/use-site" || site_status=$?
case "$site_status" in
  0);;
  1)fail 'the scoped path is absent from the proposed revision';;
  *)blocked 'cannot verify a regular committed use site';;
esac
if cmp -s "$w/base.selected" "$w/tip.selected" &&
   read_blob "$base" "$path" "$w/base-site" && cmp -s "$w/base-site" "$w/use-site";then
  report not-applicable 'the scoped declaration and use site already exist unchanged in the baseline' -
fi
awk -v path="$path" '
  {
    claim=substr($0,length("rosetta " path " ")+1)
    count=split(claim, fields, /;[ ]+exit:[ ]+/)
    if(count!=2 || fields[1]!~/[[:alnum:]]/ || fields[2]!~/[[:alnum:]]/)exit 1
    print fields[1];print fields[2]
  }
' "$w/tip.selected" > "$w/claim" || fail 'the exact path declaration lacks one substantive reason and explicit exit'
selected_hash=$(digest "$w/tip.selected") || exit 2
source_hash=$(digest "$w/use-site") || exit 2
reason=$(encode "$(sed -n '1p' "$w/claim")") || exit 2
exit_condition=$(encode "$(sed -n '2p' "$w/claim")") || exit 2
{
  printf '%s\n' rosetta-exemption-proposal/v1 "$repository" "$base" "$tip" "$path"
  printf '%s\n' "$selected_hash" "$source_hash" "$maintainer" "$maintainer_id"
} > "$w/proposal"
proposal=$(digest "$w/proposal") || exit 2
[ -n "$decision" ] && [ -f "$decision" ] && [ ! -L "$decision" ] || blocked 'no independent approval decision was supplied'
parent=$(CDPATH='' cd "$(dirname "$decision")" && pwd -P) || blocked 'cannot locate the supplied decision'
case "$parent/" in "${root%/}/"*)blocked 'the supplied decision must be outside the candidate repository';;esac
decision=$parent/$(basename "$decision")
cp "$decision" "$w/decision" || blocked 'cannot retain the supplied decision'
decision_hash=$(digest "$w/decision") || exit 2
sh "$SELF/format.sh" validate "$w/decision" && awk -F '\t' -v p="$proposal" '
  NR==1 || $1=="end" {next}
  $1!="identity" || seen[$2]++ {bad=1;next}
  $2=="scope" && $3=="rosetta-exemption-decision" {n++;next}
  $2=="proposal-sha256" && $3==p {n++;next}
  $2=="decision" && $3=="approve" {n++;next}
  ($2=="guest-unavailable" || $2=="native-alternative-unavailable") {
    reason=$3;gsub(/%25|%09|%0A|%0D/,"",reason)
    if(reason~/[[:alnum:]]/)n++;else bad=1
    next
  }
  {bad=1}
  END{exit bad || n!=5}
' "$w/decision" || blocked 'the supplied decision lacks the exact proposal or both unavailable-alternative reasons'
[ ! -L "$decision" ] && cmp -s "$decision" "$w/decision" &&
  [ "$(git_read github-repository)" = "$repository" ] || blocked 'the repository or supplied decision changed during review'
report pass 'the supplied named decision matches the proposed scoped exemption' 'authenticate the named approval separately'
