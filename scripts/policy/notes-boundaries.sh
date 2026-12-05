#!/bin/sh
# platform: host-agnostic
# spec: tests/policy-notes-boundaries-test.sh -- require each notes boundary against the tracked route and the same stable artifact inputs.
set -eu
LC_ALL=C;export LC_ALL
SELF=$(CDPATH='' cd "$(dirname "$0")" && pwd -P)
SCRIPTS=$SELF/..
root=;entry=;dist=;notes=;appcast=;version=;out=
while [ "$#" -gt 0 ];do
 [ "$#" -ge 2 ] && [ -n "$2" ] || exit 2
 case "$1" in
  --root)root=$2;;--entry)entry=$2;;--dist)dist=$2;;--notes)notes=$2;;
  --appcast)appcast=$2;;--version)version=$2;;--out)out=$2;;*)exit 2;;
 esac
 shift 2
done
[ -d "$root" ] && [ -d "$dist" ] && [ ! -L "$dist" ] && [ -n "$entry" ] &&
 [ -n "$out" ] && [ ! -e "$out" ] && [ ! -L "$out" ] || exit 2
printf '%s\n' "$notes" "$appcast" "$version" | awk '
 NR==1 && $0~/^[A-Za-z0-9_][A-Za-z0-9_.-]*[.]md$/ {n++}
 NR==2 && $0~/^[A-Za-z0-9_][A-Za-z0-9_-]*[.]xml$/ {n++}
 NR==3 && $0~/^[A-Za-z0-9][A-Za-z0-9.+_-]*$/ {n++}
 END{exit !(NR==3 && n==3)}
' || exit 2
root=$(CDPATH='' cd "$root" && pwd -P)
dist=$(CDPATH='' cd "$dist" && pwd -P)
case "$out" in /*);;*)out=$PWD/$out;;esac
parent=$(CDPATH='' cd "$(dirname "$out")" && pwd -P);out=$parent/$(basename "$out")
case "$out/" in "$root/"*|"$dist/"*)exit 2;;esac
evidence_root=$root
. "$SELF/test-evidence-library.sh"
. "$SCRIPTS/lib/appcast-notes.sh"
evidence_prepare_path "$dist" || exit 2
w=$(mktemp -d "${TMPDIR:-/tmp}/notes-boundaries.XXXXXX");evidence_work=$w;pending=
trap 'rc=$?;rm -rf "$w";[ -z "$pending" ] || rm -f "$pending";exit "$rc"' EXIT
field() { printf '%s' "$1" | sh "$SELF/format.sh" encode; }
result() {
 printf 'result\tnotes-three-boundaries\t%s\t%s\t%s\t%s\n' "$2" "$1" "$(field "$3")" "$(field "$4")" >> "$w/results"
 case "$2" in blocked)status=2;;fail)[ "$status" = 2 ] || status=1;;esac
}
regular() { [ -f "$1" ] && [ ! -L "$1" ] && [ -r "$1" ]; }
freeze() {
 if regular "$dist/$1";then cp "$dist/$1" "$w/$1";fi
}
unchanged() {
 if [ -f "$w/$1" ];then regular "$dist/$1" && cmp -s "$w/$1" "$dist/$1"
 else ! regular "$dist/$1";fi
}
sh "$SELF/snapshot.sh" --root "$root" --out "$w/source" || exit 2
snapshot_sha=$(evidence_hash "$w/source") || exit 2
freeze "$notes" && freeze "$appcast" || exit 2
: > "$w/results";status=0
source_boundary() {
 rc=0
 sh "$SELF/workflow/ingredient-notes-route.sh" --root "$root" --entry "$entry" --out "$w/route" || rc=$?
 if [ ! -s "$w/route" ] || ! sh "$SELF/format.sh" validate "$w/route" ||
    ! awk -F '\t' -v sha="$snapshot_sha" '$1=="identity" && $2=="source-snapshot-sha256" && $3==sha {n++} END{exit n!=1}' "$w/route";then
  result source-wiring blocked 'the tracked generator and selected publisher route could not be bound to this snapshot' 'restore the supported tracked workflow and native source evidence'
  return
 fi
 case "$rc" in
  0)
   if awk -F '\t' -v notes="$notes" -v appcast="$appcast" '
     $1=="identity" && $2=="selected-notes-file" && $3==notes {body++}
     $1=="identity" && $2=="selected-appcast-file" && $3==appcast {feed++}
     $1=="result" && $2=="ingredient-changes-reported" && $3=="pass" {pass++}
     END{exit !(body==1 && feed==1 && pass==1)}
    ' "$w/route";then
    result source-wiring pass 'the tracked generator feeds the selected shared publisher body and appcast' '-'
   else
    result source-wiring fail 'the measured filenames differ from the source-selected publisher body and appcast' 'supply the exact source-selected body and appcast'
   fi;;
  1)result source-wiring fail 'the tracked route fails to establish one generated body for the appcast and shared publisher' 'repair the selected generator and publisher route';;
  *)result source-wiring blocked 'the tracked producer, appcast or shared publisher is unresolved' 'supply the supported local shared publisher and required generator evidence';;
 esac
}
publisher_boundary() {
 if [ ! -f "$w/$notes" ];then
  result publisher-body blocked 'the release body is unavailable as a regular readable file' 'supply the selected publisher body'
 elif sh "$SCRIPTS/check-release-notes.sh" "$w/$notes" "$version" > "$w/body-log" 2>&1;then
  result publisher-body pass 'the selected release body passes the publisher shape check for this version' '-'
 else
  result publisher-body fail 'the selected release body fails the publisher shape check for this version' 'restore the generated body and exact version title'
 fi
}
artifact_boundary() {
 if [ ! -f "$w/$notes" ] || [ ! -f "$w/$appcast" ];then
  result artifact-description blocked 'the release body or required appcast is unavailable' 'supply both selected artifact files'
  return
 fi
 if ! command -v python3 >/dev/null 2>&1 && ! command -v python >/dev/null 2>&1;then
  result artifact-description blocked 'the native appcast XML reader is unavailable' 'restore the supported XML reader'
  return
 fi
 if ! sh "$SELF/sparkle-appcast-read.sh" --artifact "$w/$appcast" > "$w/feed" 2> "$w/feed-error";then
  result artifact-description fail 'the selected feed lacks a readable release enclosure or description' 'supply the selected Sparkle release appcast'
  return
 fi
 if ! read -r url length display_version floor description < "$w/feed";then
  result artifact-description blocked 'the native appcast reader did not return a complete observation' 'restore the supported XML reader'
  return
 fi
 if [ "${display_version#v}" != "${version#v}" ];then
  result artifact-description fail 'the appcast names a different release version' 'supply the appcast for the same release'
  return
 fi
 if ! rendered=$(sh "$SCRIPTS/gen_appcast.sh" --render-notes "$w/$notes");then
  result artifact-description blocked 'the selected release body could not be rendered' 'restore the native renderer and retry'
  return
 fi
 printf '%s\n' "$rendered" > "$w/rendered"
 rendered_sha=$(evidence_hash "$w/rendered") || exit 2
 if [ "$description" = - ];then description=;fi
 printf 'notes-render %s %s\nappcast-notes %s %s\n' \
  "$notes" "$rendered_sha" "$appcast" "$description" > "$w/facts"
 notes_conformance=0
 notes_failure() { notes_conformance=1; }
 if ! shipyard_appcast_notes_check "$w/facts" notes_failure > "$w/conformance";then
  result artifact-description blocked 'the native notes conformance check could not complete' 'restore the artifact readers and remeasure the selected inputs'
 elif [ "$notes_conformance" = 0 ];then
  result artifact-description pass 'the appcast description matches the rendered publisher body' '-'
 else
  result artifact-description fail 'the appcast description differs from the rendered publisher body or is empty' 'render the appcast from the selected release body'
 fi
}
source_boundary
publisher_boundary
artifact_boundary
if ! sh "$SELF/snapshot.sh" --root "$root" --out "$w/after" ||
   ! cmp -s "$w/source" "$w/after" || ! unchanged "$notes" || ! unchanged "$appcast";then
 : > "$w/results"
 for boundary in source-wiring publisher-body artifact-description;do
  result "$boundary" blocked 'tracked source or selected artifact bytes changed during verification' 'retry against stable source and artifact inputs'
 done
fi
{
 printf 'schema\tshipyard-policy/v1\nidentity\tscope\tthree-release-notes-boundaries\nidentity\texecution-authority\tnone\n'
 printf 'identity\tsource-snapshot-sha256\t%s\nidentity\trelease-version\t%s\n' "$snapshot_sha" "$version"
 if [ -f "$w/$notes" ];then
  body_sha=$(evidence_hash "$w/$notes") || exit 2
  printf 'identity\tpublisher-body-sha256\t%s\n' "$body_sha"
 fi
 if [ -f "$w/$appcast" ];then
  appcast_sha=$(evidence_hash "$w/$appcast") || exit 2
  printf 'identity\tappcast-sha256\t%s\n' "$appcast_sha"
 fi
 cat "$w/results"
} > "$w/report"
printf 'end\t%s\n' "$(awk 'END{print NR-1}' "$w/report")" >> "$w/report"
sh "$SELF/format.sh" validate "$w/report"
pending=$(mktemp "$out.pending.XXXXXX");cp "$w/report" "$pending"
ln "$pending" "$out" || exit 2
rm "$pending";pending=
exit "$status"
