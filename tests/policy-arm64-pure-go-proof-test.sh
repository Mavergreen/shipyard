#!/bin/sh
# platform: host-agnostic
# spec: scripts/check-artifact-conformance.sh -- one complete measured proof per scoped package slice gates the no-smoke route.
set -eu
unset GITHUB_REPOSITORY
here=$(CDPATH='' cd "$(dirname "$0")/.." && pwd -P)
w=$(mktemp -d "${TMPDIR:-/tmp}/policy-arm64-pure-go.XXXXXX"); trap 'rm -rf "$w"' EXIT
p=golang-1.26.5-native-mavericks.5.pkg
subject="usr/local/mavergreen/go126/bin/gofmt"
header="expected 1.26.5-mavericks.5
pkg $p 1.26.5-mavericks.5 10.9.5 dev.mavergreen.golang.go126
asset $p 4096
macho $p $subject x86_64 EXECUTE 10.9 10.9 aa
macho $p $subject arm64 EXECUTE 11.0 11.3 aa"
pure="deviation arm64-pure-go:$subject gofmt runs on Apple Silicon development hosts"
ordinary="deviation arm64:$subject gofmt runs on Apple Silicon development hosts"
evidence() {
  printf 'pure-go %s %s arm64 %s internal /usr/lib/libSystem.B.dylib 1 11.0 ok\n' "$p" "$subject" "$1"
}
verify() {
  label=$1; wanted=$2; wanted_rc=$3; declaration=$4; shift 4
  rc=0
  printf '%s\n' "$header" "$declaration" "$@" end-of-facts |
    sh "$here/scripts/check-artifact-conformance.sh" --identity-observations "$w/$label" > "$w/stdout" 2> "$w/error" || rc=$?
  if [ "$rc" != "$wanted_rc" ] || ! awk -F '\t' -v want="$wanted" '
    $1=="result" && $2=="arm64-pure-go-proof" && $3==want {n++}
    END {exit n!=1}
  ' "$w/$label"; then
    cat "$w/stdout" "$w/error"
    printf 'FAIL: expected a typed %s with status %s for %s, got %s\n' "$wanted" "$wanted_rc" "$label" "$rc"
    exit 1
  fi
}
verify measured pass 0 "$pure" "$(evidence 0)"
verify cgo fail 1 "$pure" "$(evidence 1)"
grep -qF 'built with cgo' "$w/error"
verify duplicate fail 1 "$pure" "$(evidence 0)" "$(evidence 1)"
grep -qF 'ambiguous pure-go facts' "$w/error"
verify unavailable fail 1 "$pure"
grep -qF 'artifact-facts.sh did not read it' "$w/error"
verify ordinary not-applicable 0 "$ordinary"
printf 'PASS: policy-arm64-pure-go-proof\n'
