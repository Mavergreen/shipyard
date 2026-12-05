#!/bin/sh
# platform: host-agnostic
# spec: scripts/policy/explain/wrapper-closure.md -- fixture staging copies shared wrappers as a complete set.
set -eu
here=$(CDPATH='' cd "$(dirname "$0")/.." && pwd -P)
. "$here/tests/lib/policy_fixture.sh"
w=$(mktemp -d "${TMPDIR:-/tmp}/policy-wrapper-closure.XXXXXX");trap 'rm -rf "$w"' EXIT
r=$w/repo
policy_fixture "$r"
mkdir -p "$r/build" "$r/tests"
printf '#!/bin/sh\n# platform: host-agnostic\n. build/msc.sh\n' > "$r/build/version.sh"
cp "$here/scripts/templates/msc.sh" "$r/build/msc.sh"
fixture=$r/tests/wrappers.sh
printf '#!/bin/sh\n# platform: host-agnostic\n' > "$w/header"
cp "$w/header" "$fixture"
git -C "$r" add build tests
run() {
 name=$1;want=$2
 sh "$here/scripts/policy/snapshot.sh" --root "$r" --out "$w/$name.snapshot"
 sh "$here/scripts/policy/rules/wrapper-closure.sh" wrapper-closure --root "$r" --snapshot "$w/$name.snapshot" --kind product > "$w/$name.report"
 sh "$here/scripts/policy/format.sh" validate "$w/$name.report"
 awk -F '\t' -v want="$want" '$1=="result" && $2=="wrapper-closure" && $3==want {found=1} END{exit !found}' "$w/$name.report" || { cat "$w/$name.report";exit 1; }
}
write_fixture() {
 cat "$w/header" > "$fixture"
 printf '%s\n' "$@" >> "$fixture"
}
write_fixture 'cp "$ROOT/build/version.sh" "$work/repo/build/"'
run partial-copy fail
write_fixture 'cp "$ROOT/build/version.sh" "$ROOT/build/msc.sh" "$work/repo/build/"'
run enumerated-today fail
write_fixture 'cp "$ROOT"/build/*.sh "$work/repo/build/"'
run glob-closure pass
write_fixture 'cp "$ROOT/build/*.sh" "$work/repo/build/"'
run quoted-glob fail
write_fixture 'cp -R "$ROOT/build" "$work/repo/"'
run directory-closure pass
write_fixture 'cp -R "$ROOT/build/." "$work/repo/build/"'
run directory-contents-closure pass
write_fixture 'cp -R "$ROOT/build" "$work/repo/build/"'
run potentially-nested-directory blocked
write_fixture 'cp "$ROOT"/build/*.sh "$work/repo/build/"' 'cp "$ROOT/build/version.sh" "$work/other/build/"'
run separate-partial-destination fail
write_fixture 'cp "$ROOT"/build/*.sh "$work/repo/build/"' 'cp "$ROOT/build/version.sh" "$work/repo/build/"'
run separate-partial-copy fail
write_fixture 'echo "cp build/version.sh \"$work/repo/build/\""' '# cp build/version.sh "$work/repo/build/"' 'cp tests/example.sh "$work/repo/build/"'
run prose-and-test-data not-applicable
printf 'PASS: policy-wrapper-closure\n'
