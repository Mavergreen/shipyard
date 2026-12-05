#!/bin/sh
# platform: host-agnostic -- review captured receipt and process observations without stopping either process.
# spec: tests/policy-updater-stall-review-test.sh -- require the exact installed version and the same two observed process instances.
set -eu
LC_ALL=C; export LC_ALL
here=$(CDPATH='' cd "$(dirname "$0")" && pwd -P)
scripts=$here/..
[ "$#" = 4 ] || { printf 'usage: updater-stall-review.sh PRODUCT EXPECTED_VERSION RECEIPT_PLIST SAMPLES\n' >&2; exit 2; }
product=$1; expected=$2; receipt=$3; samples=$4
case "$expected" in ''|*[!A-Za-z0-9._+-]*) exit 2;; esac
id=$(sh "$scripts/product-name.sh" identifier "$product") || exit 2
relative=$(sh "$scripts/product-name.sh" updater-app "$product") || exit 2
for input in "$receipt" "$samples";do [ -f "$input" ] && [ ! -L "$input" ] || exit 2;done
w=$(mktemp -d "${TMPDIR:-/tmp}/updater-stall-review.XXXXXX")
trap 'rm -rf "$w"' EXIT
digest() { hash=$(shasum -a 256 < "$1") || return 2; printf '%s\n' "${hash%% *}"; }
cat < "$receipt" > "$w/receipt" && cat < "$samples" > "$w/samples" || exit 2
receipt_sha=$(digest "$w/receipt") && samples_sha=$(digest "$w/samples") || exit 2
installed=-; installer_pid=-; updater_pid=-
report() {
  verdict=$1; reason=$2; fix=$3
  {
    printf 'schema\tshipyard-policy/v1\nidentity\tscope\tretained-sparkle-installer-stall-observations\nidentity\texecution-authority\tnone\n'
    printf 'identity\tinstalled-receipt-sha256\t%s\nidentity\tprocess-samples-sha256\t%s\n' "$receipt_sha" "$samples_sha"
    printf 'identity\trequested-version\t%s\nidentity\tinstalled-version\t%s\n' "$expected" "$installed"
    printf 'identity\tinstaller-pid\t%s\nidentity\tautoupdate-pid\t%s\n' "$installer_pid" "$updater_pid"
    printf 'result\tupdater-deadlock-observable\t%s\t%s\t%s\t%s\nend\t9\n' "$verdict" "$product" "$reason" "$fix"
  } > "$w/report"
  sh "$here/format.sh" validate "$w/report" || exit 2
  cat "$w/report"
  case "$verdict" in blocked)exit 2;; *)exit 0;; esac
}
reader=$(sh "$scripts/fetch_stevedore.sh") ||
  report blocked 'cannot locate the package receipt reader' 'use the pinned plist reader'
actual_id=$("$reader" plist get "$w/receipt" pkgid) &&
  actual_version=$("$reader" plist get "$w/receipt" pkg-version) &&
  volume=$("$reader" plist get "$w/receipt" volume) ||
  report blocked 'cannot read the boot-volume package receipt' 'supply the retained pkgutil plist'
case "$actual_version" in ''|*[!A-Za-z0-9._+-]*)
  report blocked 'the package receipt has an invalid version' 'supply the retained pkgutil plist';;
esac
[ "$actual_id:$volume" = "$id:/" ] ||
  report blocked 'the receipt is for a different package or volume' 'supply the retained pkgutil plist for the selected product'
installed=$actual_version
[ "$installed" = "$expected" ] ||
  report not-applicable 'the boot-volume receipt is not yet the requested version' '-'
tr -d '\000' < "$w/samples" > "$w/text" && cmp -s "$w/samples" "$w/text" ||
  report blocked 'the retained samples are unreadable' 'record two comparable observations'
if ! awk -F '\t' -v app="/$relative" -v receipt="$receipt_sha" '
  function start(s) {return length(s)==64 && s~/^[0-9a-f]+$/}
  function pid(s) {return length(s)<=10 && s~/^[1-9][0-9]*$/}
  NR==1 {if(NF!=2 || $1!="schema" || $2!="shipyard-updater-stall-samples/v1")bad=1;next}
  complete {bad=1;next}
  $1=="end" {if(NF!=2 || $2!="2" || samples!=2)bad=1;complete=1;next}
  {
    if(NF!=9 || $1!="sample" || $2!~/^[1-9][0-9]*$/ || length($2)>13 || $2+0<=time ||
       !pid($3) || !start($4) || !pid($5) || !start($6) || $3==$5 || $7!=app || $9!=receipt ||
       $8!~/^verbose-installer-(socket-write-blocked|progressing)$/)bad=1
    processes=$3 ":" $4 ":" $5 ":" $6
    if(samples && processes!=original)bad=1
    if($8=="verbose-installer-socket-write-blocked")stalls++
    original=processes;time=$2+0;installer=$3;updater=$5;samples++
  }
  END {
    if(bad || !complete)exit 2
    print stalls,installer,updater
  }' "$w/samples" > "$w/facts";then
  report blocked 'the samples do not identify the same installer and Autoupdate with this receipt' 'record two comparable observations'
fi
cmp -s "$receipt" "$w/receipt" && cmp -s "$samples" "$w/samples" ||
  report blocked 'the receipt or process samples changed during verification' 'supply stable retained evidence'
read -r stalls installer_pid updater_pid < "$w/facts"
if [ "$stalls" = 2 ];then
  report pass 'the same installer remained blocked writing to its socket after the selected receipt was current' \
    'consider quitting the identified Autoupdate after confirming it is still the same process'
fi
report not-applicable 'the samples do not show a persistent socket write block' '-'
