#!/bin/sh
# platform: host-agnostic
# spec: tests/require_key_scan.bats -- bind the clean scan to one release inventory and GitHub run attempt.
set -eu
SELF=$(CDPATH='' cd "$(dirname "$0")" && pwd -P)
mode=${1:-}; [ $# -gt 0 ] && shift
case "$mode:$#" in scan:3) logs=$1;shift;; verify:2);;*)exit 2;;esac
dist=$1;record=$2
run_id=${GITHUB_RUN_ID:-};attempt=${GITHUB_RUN_ATTEMPT:-}
case "$run_id" in ''|0|*[!0-9]*)exit 2;;esac
case "$attempt" in ''|0|*[!0-9]*)exit 2;;esac
w=$(mktemp -d "${TMPDIR:-/tmp}/key-scan-record.XXXXXX");pending=
trap 'rc=$?; rm -rf "$w"; [ -z "$pending" ] || rm -f "$pending"; exit "$rc"' EXIT
capture() {
  directory=$1; inventory=$2
  sh "$SELF/regular-output-tree.sh" "$directory" || return 2
  find "$directory" -type f -print > "$w/file-list" || return 2
  : > "$inventory" || return 2
  if [ -s "$w/file-list" ];then
    sh "$SELF/snapshot.sh" --tree --root "$directory" --out "$inventory.snapshot" || return 2
    LC_ALL=C awk -F '\t' '$1=="subject" && $3=="file" {print $2 "\t" $5}' "$inventory.snapshot" > "$inventory" || return 2
    [ -s "$inventory" ] || return 2
  fi
}
digest() {
  shasum -a 256 < "$1" > "$w/hash" || return 2
  read -r hash rest < "$w/hash" || return 2
  printf '%s\n' "$hash"
}
capture "$dist" "$w/dist" || exit 2
dist_count=$(awk 'END{print NR}' "$w/dist") || exit 2
dist_hash=$(digest "$w/dist") || exit 2
case "$mode" in
  scan)
    [ ! -e "$record" ] && [ ! -L "$record" ] || exit 2
    capture "$logs" "$w/logs" && [ -s "$w/logs" ] || exit 2
    scanner_status=0
    python3 "$SELF/../scan_for_key.py" "$logs" "$dist" || scanner_status=$?
    case "$scanner_status" in 0);;1)exit 1;;*)exit 2;;esac
    unset SPARKLE_PRIVATE_KEY
    capture "$logs" "$w/logs-after" && capture "$dist" "$w/dist-after" &&
      cmp -s "$w/logs" "$w/logs-after" && cmp -s "$w/dist" "$w/dist-after" || exit 2
    log_count=$(awk 'END{print NR}' "$w/logs") || exit 2
    log_hash=$(digest "$w/logs") || exit 2
    pending=$(mktemp "$record.pending.XXXXXX") || exit 2
    printf 'schema\tshipyard-key-scan/v1\nrun\t%s\nattempt\t%s\nlogs\t%s\t%s\ndist\t%s\t%s\nend\t4\n' \
      "$run_id" "$attempt" "$log_count" "$log_hash" "$dist_count" "$dist_hash" > "$pending" || exit 2
    ln "$pending" "$record" || exit 2
    ;;
  verify)
    [ -f "$record" ] && [ ! -L "$record" ] || exit 2
    LC_ALL=C tr -d '\000' < "$record" > "$w/record" || exit 2
    cmp -s "$record" "$w/record" || exit 2
    LC_ALL=C awk -F '\t' -v run="$run_id" -v attempt="$attempt" -v count="$dist_count" -v hash="$dist_hash" '
      NR==1 {if(NF!=2 || $1!="schema" || $2!="shipyard-key-scan/v1")bad=1}
      NR==2 {if(NF!=2 || $1!="run" || "r" $2!="r" run)bad=1}
      NR==3 {if(NF!=2 || $1!="attempt" || "a" $2!="a" attempt)bad=1}
      NR==4 {
        if(NF!=3 || $1!="logs" || $2!~/^[1-9][0-9]*$/ || length($3)!=64 || $3~/[^a-f0-9]/)bad=1
        logs=$2
      }
      NR==5 {if(NF!=3 || $1!="dist" || "n" $2!="n" count || $3!=hash)bad=1}
      NR==6 {if(NF!=2 || $1!="end" || $2!="4")bad=1}
      END {
        if(NR!=6 || bad)exit 2
        printf "signing-key scan: scanned %s finished job log(s) and %s release file(s) of run %s attempt %s\n",logs,count,run,attempt
      }
    ' "$w/record" || exit 2
    ;;
esac
