#!/bin/sh
# platform: host-agnostic
# spec: scripts/policy/comment-mutation.sh -- prove an explicitly reviewed source deletion makes a real passing fixture fail for the expected reason.
set -eu
here=$(CDPATH='' cd "$(dirname "$0")/.." && pwd -P)
w=$(mktemp -d "${TMPDIR:-/tmp}/policy-comment-mutation.XXXXXX");trap 'rm -rf "$w"' EXIT
repo="$w/repo";mkdir -p "$repo/tests"
git -C "$repo" init -q
printf '%s\n' '#!/bin/sh' 'printf "warm\n"' 'printf "ready\n"' > "$repo/prepare.sh"
cat > "$repo/tests/prepare-test.sh" <<'TEST'
#!/bin/sh
# platform: host-agnostic
set -eu
output=$(sh prepare.sh)
if [ "$(printf '%s\n' "$output" | head -n 1)" != warm ];then
 printf 'FAIL: startup requires warming before ready\n'
 exit 1
fi
printf 'PASS: startup warms before ready\n'
TEST
git -C "$repo" add prepare.sh tests
git -C "$repo" -c user.name=Fixture -c user.email=fixture@example.invalid commit -qm fixture
fail() { printf 'FAIL: policy-comment-mutation: %s\n' "$*" >&2;exit 1; }
run() {
 wanted=$1;line=$2;reason=$3;out=$4
 rc=0
 sh "$here/scripts/policy/comment-mutation.sh" --root "$repo" --suite tests/prepare-test.sh --file prepare.sh --delete-line "$line" --failure "$reason" --out "$out" > "$w/command" 2>&1 || rc=$?
 [ "$rc" = "$wanted" ] || { cat "$w/command";fail "exit $rc, expected $wanted"; }
}
reason='FAIL: startup requires warming before ready'
run 0 2 "$reason" "$w/proof"
sh "$here/scripts/policy/format.sh" validate "$w/proof/report.tsv"
REVIEWED_REASON=$reason awk -F '\t' '
 $1=="result" && $2=="comment-why-retained" && $3=="pass" && $5==ENVIRON["REVIEWED_REASON"] {found=1}
 END{exit !found}' "$w/proof/report.tsv" || fail 'proof did not retain the reviewed test diagnostic'

grep -qxF 'PASS: startup warms before ready' "$w/proof/baseline.log" || fail 'missing completed passing baseline'
grep -qxF "$reason" "$w/proof/mutant.log" || fail 'missing exact reviewed regression'
awk -F '\t' '
 $1=="identity" && $2=="baseline-source-sha256" {before=$3}
 $1=="identity" && $2=="mutant-source-sha256" {after=$3}
 END{exit length(before)!=64 || length(after)!=64 || before==after}' "$w/proof/report.tsv" || fail 'mutation evidence lacks distinct source bindings'
ln -s "$repo" "$w/source-alias"
run 2 2 "$reason" "$w/source-alias/in-tree-proof"
[ ! -e "$repo/in-tree-proof" ] || fail 'a source-root alias allowed publishing inside the checkout'
run 1 3 "$reason" "$w/survived"
[ ! -e "$w/survived" ] || fail 'surviving mutation published proof'
run 1 2 'FAIL: this is a different property' "$w/wrong-reason"
[ ! -e "$w/wrong-reason" ] || fail 'unrelated failure published proof'
run 2 4 "$reason" "$w/no-line"
[ ! -e "$w/no-line" ] || fail 'missing source line published proof'
git -C "$repo" diff --exit-code || fail 'the source checkout was changed'
sed 's/exit 1/exit 77/' "$repo/tests/prepare-test.sh" > "$w/test-with-skip"
cp "$w/test-with-skip" "$repo/tests/prepare-test.sh"
git -C "$repo" add tests/prepare-test.sh
git -C "$repo" -c user.name=Fixture -c user.email=fixture@example.invalid commit -qm mutant-skip
run 2 2 "$reason" "$w/skipped"
[ ! -e "$w/skipped" ] || fail 'a skipped mutation published proof'
printf 'PASS: policy-comment-mutation\n'
