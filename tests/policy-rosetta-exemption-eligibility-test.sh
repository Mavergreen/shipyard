#!/bin/sh
# platform: host-agnostic
# spec: scripts/policy/rosetta-exemption-eligibility.sh -- approval eligibility follows one committed declaration and the supplied decision.
set -eu
here=$(CDPATH='' cd "$(dirname "$0")/.." && pwd -P)
w=$(mktemp -d "${TMPDIR:-/tmp}/rosetta-exemption-test.XXXXXX")
trap 'rm -rf "$w"' EXIT
r=$w/source
git init -q "$r"
git -C "$r" config user.name 'Rosetta fixture'
git -C "$r" config user.email 'rosetta-fixture@example.invalid'
git -C "$r" remote add origin https://github.com/Mavergreen/rosetta-fixture.git
mkdir "$r/tests"
path=tests/compat.sh
printf '#!/bin/sh\n: > "%s"\n' "$w/source-ran" > "$r/$path"
printf '## Conformance deviations\n' > "$r/INGREDIENTS.md"
git -C "$r" add .
git -C "$r" commit -qm base
base=$(git -C "$r" rev-parse HEAD)
printf '%s\n' '- rosetta:tests/compat.sh: runs the x86_64 compatibility suite; exit: move execution to the Mavericks guest' >> "$r/INGREDIENTS.md"
git -C "$r" add INGREDIENTS.md
git -C "$r" commit -qm exemption
tip=$(git -C "$r" rev-parse HEAD)
review() {
  expected=$1;verdict=$2;shift 2;rc=0
  sh "$here/scripts/policy/rosetta-exemption-eligibility.sh" --root "$r" --base "$base" --revision "$tip" \
    --path "$path" --maintainer maintainer-login --maintainer-id 123 "$@" > "$w/report" 2> "$w/error" || rc=$?
  [ "$rc" = "$expected" ] && sh "$here/scripts/policy/format.sh" validate "$w/report" &&
    awk -F '\t' -v verdict="$verdict" '$1=="result" && $2=="rosetta-exception-approved" && $3==verdict{ok=1}END{exit !ok}' "$w/report" ||
    { cat "$w/report" "$w/error" >&2;exit 1; }
}
review 2 blocked
proposal=$(awk -F '\t' '$1=="identity" && $2=="proposal-sha256"{print $3}' "$w/report")
[ "${#proposal}" = 64 ]
{
  printf 'schema\tshipyard-policy/v1\nidentity\tscope\trosetta-exemption-decision\nidentity\tproposal-sha256\t%s\n' "$proposal"
  printf 'identity\tdecision\tapprove\nidentity\tguest-unavailable\tguest lacks the supported test instrument\n'
  printf 'identity\tnative-alternative-unavailable\tno native fixture emits the required protocol trace\nend\t5\n'
} > "$w/decision"
review 0 pass --decision "$w/decision"
sed 's/guest lacks the supported test instrument/%09/' "$w/decision" > "$w/empty-reason"
review 2 blocked --decision "$w/empty-reason"
original=$base;base=$tip
git -C "$r" commit -q --allow-empty -m unrelated
tip=$(git -C "$r" rev-parse HEAD)
review 0 not-applicable
base=$original
cp "$w/decision" "$r/approval"
review 2 blocked --decision "$r/approval"
printf 'extra\n' >> "$r/$path"
git -C "$r" add "$path"
git -C "$r" commit -qm 'Change the scoped source'
baseline=$tip;tip=$(git -C "$r" rev-parse HEAD)
review 2 blocked --decision "$w/decision"
base=$baseline
review 2 blocked
base=$original
printf '%s\n' '## Conformance deviations' '- rosetta:tests/compat.sh: a reason with no exit' > "$r/INGREDIENTS.md"
git -C "$r" add INGREDIENTS.md
git -C "$r" commit -qm 'Remove the exit'
tip=$(git -C "$r" rev-parse HEAD)
review 1 fail --decision "$w/decision"
[ ! -e "$w/source-ran" ]
printf 'PASS: policy-rosetta-exemption-eligibility\n'
