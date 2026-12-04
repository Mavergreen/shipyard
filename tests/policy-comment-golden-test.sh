#!/bin/sh
# platform: host-agnostic
# spec: scripts/policy/comment-golden.sh -- verify exact byte output of an explicitly selected producer against a tracked golden fixture.
set -eu
here=$(CDPATH='' cd "$(dirname "$0")/.." && pwd -P)
w=$(mktemp -d "${TMPDIR:-/tmp}/policy-comment-golden.XXXXXX");trap 'rm -rf "$w"' EXIT
repo="$w/repo";mkdir -p "$repo/scripts" "$repo/tests/fixtures"
git -C "$repo" init -q
printf '%s\n' '#!/bin/sh' 'printf "%s\000\n" "$1"' > "$repo/scripts/emit.sh"
printf 'exact payload\000\n' > "$repo/tests/fixtures/wire.bin"
git -C "$repo" add . && git -C "$repo" -c user.name=Fixture -c user.email=fixture@example.invalid commit -qm fixture
fail() { printf 'FAIL: policy-comment-golden: %s\n' "$*" >&2;exit 1; }
reason='FAIL: the updater requires the NUL-terminated wire payload'
run() {
 wanted=$1;out=$2;value=$3;golden=$4
 rc=0
 sh "$here/scripts/policy/comment-conversion.sh" wire --root "$repo" --producer scripts/emit.sh --golden "$golden" --failure "$reason" --out "$out" -- "$value" > "$w/command" 2>&1 || rc=$?
 [ "$rc" = "$wanted" ] || { cat "$w/command";fail "exit $rc, expected $wanted"; }
}
run 0 "$w/proof" 'exact payload' tests/fixtures/wire.bin
sh "$here/scripts/policy/format.sh" validate "$w/proof/report.tsv"
REVIEWED_REASON=$reason awk -F '\t' '
 $1=="result" && $2=="comment-why-retained" && $3=="pass" && $5==ENVIRON["REVIEWED_REASON"] {found=1}
 END{exit !found}' "$w/proof/report.tsv" || fail 'proof did not retain the reviewed test diagnostic'

cmp -s "$w/proof/actual.bin" "$repo/tests/fixtures/wire.bin" || fail 'proof did not preserve exact emitted bytes'
run 1 "$w/changed" 'exact payload ' tests/fixtures/wire.bin
[ ! -e "$w/changed" ] || fail 'changed wire bytes published success evidence'
grep -qxF "$reason" "$w/command" || fail 'wire comparison lost the reviewed rationale'
run 2 "$w/missing" 'exact payload' tests/fixtures/missing.bin
[ ! -e "$w/missing" ] || fail 'missing golden fixture published evidence'
git -C "$repo" diff --exit-code || fail 'the source checkout was changed'
printf 'PASS: policy-comment-golden\n'
