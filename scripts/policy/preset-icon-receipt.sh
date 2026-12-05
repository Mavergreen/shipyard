#!/bin/sh
# platform: host-agnostic
# spec: tests/policy-preset-icon-receipt-test.sh -- bind retained icon evidence to an exact preset revision and upload bytes.
set -eu
LC_ALL=C;export LC_ALL
GIT_NO_REPLACE_OBJECTS=1;export GIT_NO_REPLACE_OBJECTS
SELF=$(CDPATH='' cd "$(dirname "$0")" && pwd -P)
. "$SELF/preset-literal.sh"
[ "$#" = 4 ] && [ -d "$1" ] && [ -d "$4" ] || {
 printf '%s\n' 'usage: preset-icon-receipt.sh ROOT COMMIT PRESET ARTIFACT_DIR' >&2;exit 2;
}
root=$1;revision=$2;preset=$3;upload=$4
case "$revision" in ''|-*)exit 2;;esac
case "$preset" in /*|./*|*/./*|../*|*/../*|*//*|*[!A-Za-z0-9_./-]*)exit 2;; *.conf);;*)exit 2;;esac
w=$(mktemp -d "${TMPDIR:-/tmp}/preset-icon-receipt.XXXXXX")
trap 'rm -rf "$w"' EXIT
blocked() { printf 'preset-icon-receipt: %s\n' "$1" >&2;exit 2; }
observe_git() { sh "$SELF/git-read.sh" "$root" "$@"; }
hash() { shasum -a 256 < "$1" > "$w/hash" && read -r value rest < "$w/hash" && printf '%s\n' "$value"; }
commit=$(observe_git rev-parse --verify "$revision^{commit}") || blocked 'cannot resolve the expected preset commit'
observe_git ls-tree "$commit" -- "$preset" > "$w/tree" &&
 awk -F '\t' 'NR==1 && $1~/^100(644|755) blob [a-f0-9]+$/ {found=1} END{exit !(NR==1 && found)}' "$w/tree" &&
 observe_git show "$commit:$preset" > "$w/preset" || blocked 'the committed preset is not a regular file'
source_sha=$(hash "$w/preset") || exit 2
fingerprint=$(shipyard_preset_declaration ICON_URL_FINGERPRINT "$w/preset") &&
 source=$(shipyard_preset_declaration ICON_URL_SOURCE "$w/preset") &&
 archive=$(shipyard_preset_declaration ICON_URL_ARCHIVE "$w/preset") || blocked 'the accepted icon declarations cannot be read literally'
accepted=${fingerprint%% *}
case "$accepted" in sha256:*)accepted=${accepted#sha256:};;*)accepted=-;;esac
case "$accepted" in *[!0-9a-f]*)accepted=-;;esac
[ "${#accepted}" = 64 ] || accepted=-
case "$source" in '' )source_kind=unrecorded;; 'none '*)source_kind=different-design;;*)source_kind=recorded;;esac
archive_kind=unrecorded
[ -z "$archive" ] || archive_kind=recorded
receipt=$upload/evidence.tsv
[ -f "$receipt" ] && [ ! -L "$receipt" ] && cp "$receipt" "$w/receipt" &&
 sh "$SELF/format.sh" validate "$w/receipt" || blocked 'the uploaded evidence report is unavailable or invalid'
icon_sha=-
if [ -e "$upload/icon.png" ] || [ -L "$upload/icon.png" ];then
 [ -f "$upload/icon.png" ] && [ ! -L "$upload/icon.png" ] &&
  icon_sha=$(hash "$upload/icon.png") || blocked 'the retained icon is not a readable regular file'
fi
verdict=$(awk -F '\t' -v commit="$commit" -v preset="$preset" -v source_sha="$source_sha" -v icon="$icon_sha" \
 -v accepted="$accepted" -v source_kind="$source_kind" -v archive_kind="$archive_kind" '
 function digest(value) {return length(value)==64 && value~/^[0-9a-f]+$/}
 function binding(kind, state, hash) {
  if(kind=="unrecorded")return state==kind && hash=="-"
  if(kind=="different-design")return (state==kind || state=="invalid") && hash=="-"
  if(state=="verified")return digest(hash)
  if(state=="mismatch")return hash=="-" || digest(hash)
  return state~/^(invalid|unavailable)$/ && hash=="-"
 }
 BEGIN {
  n=split("scope execution-authority source-commit preset-path preset-sha256 current-icon-sha256 current-package-member-sha256 accepted-icon-sha256 accepted-source accepted-source-sha256 accepted-archive accepted-archive-sha256 status",required," ")
  for(i=1;i<=n;i++)known[required[i]]=1
 }
 $1=="schema" || $1=="end" {next}
 $1=="identity" && ($2 in known) && !seen[$2]++ {v[$2]=$3;rows++;next}
 {bad=1}
 END{
  source_state=v["accepted-source"];archive_state=v["accepted-archive"]
  source_hash=v["accepted-source-sha256"];archive_hash=v["accepted-archive-sha256"]
  member_hash=v["current-package-member-sha256"]
  status=v["status"]
  if(bad || rows!=n || v["scope"]!="preset-icon-measurements" || v["execution-authority"]!="none" ||
     v["source-commit"]!=commit || v["preset-path"]!=preset || v["preset-sha256"]!=source_sha ||
     v["current-icon-sha256"]!=icon || v["accepted-icon-sha256"]!=accepted ||
     (member_hash!="-" && !digest(member_hash)) || (accepted!="-" && !digest(accepted)) ||
     !binding(source_kind,source_state,source_hash) || !binding(archive_kind,archive_state,archive_hash) ||
     (archive_state=="verified" && archive_hash!=accepted) ||
     (archive_state=="mismatch" && (!digest(archive_hash) || archive_hash==accepted)) || status!~/^[01]$/)exit 2
  if(source_state~/^(mismatch|invalid)$/ || archive_state~/^(mismatch|invalid)$/) {
   if(status!=1)exit 2
   print "fail"
  } else if(status==1)print "fail"
  else if(icon=="-" || accepted=="-" || source_state=="unavailable" || archive_state=="unavailable")print "blocked"
  else print "pass"
 }
' "$w/receipt") || blocked 'the report does not match the expected preset, accepted declarations and uploaded icon'
case "$verdict" in
 pass)status=0;reason='the selected preset and retained icon match the scoped evidence report';remedy=-;;
 fail)status=1;reason='the matching report recorded a failed icon check';remedy='restore the recorded accepted source or update the preset with verified evidence';;
 blocked)status=2;reason='the matching report lacks a complete accepted icon observation';remedy='replay the source check when its required observations are available';;
 *)exit 2;;
esac
receipt_sha=$(hash "$w/receipt") || exit 2
{
 printf 'schema\tshipyard-policy/v1\nidentity\texecution-authority\tnone\n'
 printf 'identity\tsource-commit\t%s\nidentity\tsupplied-receipt-sha256\t%s\n' "$commit" "$receipt_sha"
 printf 'result\tpreset-icon-evidence\t%s\t%s\t%s\t%s\nend\t4\n' "$verdict" "$preset" "$reason" "$remedy"
} > "$w/result"
sh "$SELF/format.sh" validate "$w/result" || exit 2
cat "$w/result"
exit "$status"
