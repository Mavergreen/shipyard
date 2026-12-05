#!/bin/sh
# platform: host-agnostic
# spec: tests/policy-notes-transfer-test.sh -- bind the local release workflow's generated notes path to its selected publisher artifact.
#       usage: model.sh notes-transfer --root ROOT --entry .github/workflows/WORKFLOW --out REPORT
set -eu
LC_ALL=C;export LC_ALL
SELF=$(CDPATH='' cd "$(dirname "$0")" && pwd -P)
root=;entry=;out=
while [ $# -gt 0 ]; do
  [ $# -ge 2 ] && [ -n "$2" ] || exit 2
  case "$1" in
    --root) root=$2 ;;
    --entry) entry=$2 ;;
    --out) out=$2 ;;
    *) exit 2 ;;
  esac
  shift 2
done
[ -d "$root" ] && [ -n "$out" ] && [ ! -e "$out" ] && [ ! -L "$out" ] || exit 2
root=$(CDPATH='' cd "$root" && pwd -P)
name=${entry#.github/workflows/}
case "$entry" in
  .github/workflows/*.yml|.github/workflows/*.yaml) ;;
  *) exit 2 ;;
esac
case "$name" in .*|*[!A-Za-z0-9_.-]*) exit 2 ;; esac
case "$out" in /*) ;; *) out=$PWD/$out ;; esac
parent=$(CDPATH='' cd "$(dirname "$out")" && pwd -P);out=$parent/$(basename "$out")
case "$out/" in "$root/"*) exit 2 ;; esac
w=$(mktemp -d "${TMPDIR:-/tmp}/notes-transfer.XXXXXX")
pending=
trap 'rc=$?;rm -rf "$w";[ -z "$pending" ] || rm -f "$pending";exit "$rc"' EXIT
field() { printf '%s' "$1" | sh "$SELF/../format.sh" encode; }
hash_file() {
  shasum -a 256 < "$1" > "$w/hash" || return 2
  read -r hash rest < "$w/hash" || return 2
  [ "${#hash}" = 64 ] || return 2
  printf '%s\n' "$hash"
}
report() {
  printf 'result\tnotes-generator-only\t%s\t%s\t%s\t%s\n' "$1" "$(field "$entry")" "$(field "$2")" "$(field "$3")" >> "$w/report"
}
read_source() {
  sh "$SELF/../freeze-input.sh" "$root" "$w/snapshot" "$1" "$w/$2.yml" || return 2
  sh "$SELF/model.sh" read "$w/$2.yml" --out "$w/$2.tsv" || return 2
  sh "$SELF/../structured/bind-source.sh" "$w/$2.tsv" "$w/$2.yml" yaml
}
sh "$SELF/../snapshot.sh" --root "$root" --out "$w/snapshot" || exit 2
snapshot_sha=$(hash_file "$w/snapshot") || exit 2
printf 'schema\tshipyard-policy/v1\nidentity\tscope\tsource-routing\nidentity\tsource-snapshot-sha256\t%s\n' "$snapshot_sha" > "$w/report"

status=0
verify_transfer() {
  read_source "$entry" caller || { echo 'tracked release workflow source or native model unavailable'; return 2; }
  caller_sha=$(hash_file "$w/caller.yml") || return 2
  printf 'identity\tcaller-source-sha256\t%s\n' "$caller_sha" >> "$w/report"
  awk -v transfer_mode=1 -f "$SELF/notes-wiring.awk" "$w/caller.tsv" > "$w/generators" || return 2
  awk -f "$SELF/notes-transfer.awk" "$w/generators" "$w/caller.tsv" > "$w/binding" 2> "$w/error" ||
    { code=$?;cat "$w/error";return "$code"; }

  tab=$(printf '\t')
  IFS="$tab" read -r generator source upload artifact publish relative notes publisher_path < "$w/binding" || return 2
  if [ "$publisher_path" != ./.github/workflows/publish-release.yml ];then
    printf '%s produces %s and %s uploads it as %s/%s. The publisher source is unresolved outside the caller tracked tree\n' \
      "$generator" "$source" "$upload" "$artifact" "$relative"
    return 2
  fi
  preservation_status=0
  sh "$SELF/notes-preservation.sh" transfer "$root" "$w/snapshot" "$w/caller.tsv" \
    "$generator" "$upload" "$source" 2> "$w/preservation-error" || preservation_status=$?
  case "$preservation_status" in
    0);;
    3)cat "$w/preservation-error";return 1;;
    *)cat "$w/preservation-error";return 2;;
  esac
  read_source .github/workflows/publish-release.yml publisher || { echo 'tracked shared publisher source unavailable'; return 2; }
  publisher_sha=$(hash_file "$w/publisher.yml") || return 2
  printf 'identity\tpublisher-source-sha256\t%s\n' "$publisher_sha" >> "$w/report"
  if [ "$notes" = - ]; then
    notes=$(awk -F '\t' '$1=="scalar" && $2=="$/on/workflow_call/inputs/notes-file/default" && $3=="string" && $4~/^[A-Za-z0-9_][A-Za-z0-9_.-]*[.]md$/ {print $4;found=1} END{exit !found}' "$w/publisher.tsv") ||
      { echo 'literal default shared publisher notes-file input unavailable'; return 2; }
  fi
  [ "$notes" = "$relative" ] || { echo 'the downloaded generated notes path does not match the publisher notes-file input'; return 1; }
  awk -F '\t' '
    $1~/^(scalar|map|list)$/ {fields[$2]=$1}
    $1=="scalar" && $2~/^[$]\/jobs\/[^\/]+\/steps\/[0-9]+\/with\/path$/ && $4=="dist" {
      prefix=$2;sub(/path$/,"",prefix);paths[++count]=prefix
    }
    END{
      if(count!=1)exit 1
      for(path in fields)if(index(path,paths[1])==1 && path!=paths[1] "name" && path!=paths[1] "path")exit 1
    }
  ' "$w/publisher.tsv" || { echo 'the shared publisher must download the selected artifact from this run';return 1; }
  sh "$SELF/publisher-retry.sh" --contract release-assets-complete --workflow "$w/publisher.yml" --out "$w/publisher-proof" > "$w/output" 2> "$w/error" ||
    { code=$?;echo 'the shared publisher does not prove a required download and identical checked notes through every release attempt';return "$code"; }
  # spec: scripts/policy/workflow/publisher-retry-result.awk -- bind all proved scenarios and require the notes cases even when the publisher supports optional replay.
  awk -F '\t' '
    $1=="result" {
      if($2!="release-assets-complete" || $3!="pass" || $4=="" || seen[$4]++)invalid=1
      print
    }
    END{exit (invalid || seen["versioned-release-body"]!=1 ||
      seen["download-refused"]!=1 || seen["asset-preparation-refused"]!=1)}
  ' "$w/publisher-proof" > "$w/publisher-verdicts" ||
    { echo 'the shared publisher proof is incomplete';return 2; }
  proof_sha=$(hash_file "$w/publisher-verdicts") || return 2
  printf 'identity\tpublisher-verdicts-sha256\t%s\n' "$proof_sha" >> "$w/report"

  printf '%s produces %s; %s uploads it as %s/%s; %s publishes dist/%s\n' "$generator" "$source" "$upload" "$artifact" "$relative" "$publish" "$notes"
}
verify_transfer > "$w/detail" || status=$?
case "$status" in
  0) report pass "$(cat "$w/detail")" - ;;
  1) report fail "$(cat "$w/detail")" 'wire the direct notes output to the required selected publisher artifact' ;;
  *) status=2;report blocked "$(cat "$w/detail")" 'supply complete immutable workflow and supported artifact path evidence' ;;
esac
if ! sh "$SELF/../snapshot.sh" --root "$root" --out "$w/after" || ! cmp -s "$w/snapshot" "$w/after"; then
  status=2
  sed '/^result/d' "$w/report" > "$w/stale";mv "$w/stale" "$w/report"
  report blocked 'tracked source changed during notes transfer inspection' 'retry against unchanged source'
fi
printf 'end\t%s\n' "$(awk 'END{print NR-1}' "$w/report")" >> "$w/report"
sh "$SELF/../format.sh" validate "$w/report" || exit 2
pending=$(mktemp "$out.pending.XXXXXX");cp "$w/report" "$pending"
[ ! -e "$out" ] && [ ! -L "$out" ] || exit 2
mv "$pending" "$out";pending=
exit "$status"
