#!/bin/sh
# platform: host-agnostic
# spec: scripts/policy/rules/trust-declared.sh -- a product declares its trust model in exactly one attested line.
set -eu
here=$(CDPATH='' cd "$(dirname "$0")/.." && pwd -P)
. "$here/tests/lib/policy_fixture.sh"
w=$(mktemp -d "${TMPDIR:-/tmp}/policy-trust-declared.XXXXXX");trap 'rm -rf "$w"' EXIT
policy_fixture "$w/product"
root=$w/product
run() {
 expected=$1;kind=${2:-product}
 git -C "$root" add -A
 rm -f "$w/snapshot"
 sh "$here/scripts/policy/snapshot.sh" --root "$root" --out "$w/snapshot"
 sh "$here/scripts/policy/rules/trust-declared.sh" trust-declared --root "$root" --snapshot "$w/snapshot" --kind "$kind" > "$w/report"
 sh "$here/scripts/policy/format.sh" validate "$w/report"
 awk -F '\t' -v want="$expected" '$1=="result" && $2=="trust-declared" && $3==want {n++} END{exit n!=1}' "$w/report" ||
  { printf 'FAIL: trust-declared expected %s\n' "$expected";cat "$w/report";exit 1; }
}
declare_trust() { printf 'ingredients\n\n## Trust\n%s\n' "$1" > "$root/INGREDIENTS.md"; }
run not-applicable
git -C "$root" remote add origin https://github.com/Mavergreen/fd.git
run fail
run not-applicable non-product
declare_trust '- trust: none: fd makes no TLS connections and reads no certificates'
run pass
declare_trust '- trust: none: .'
run fail
declare_trust '- trust: deviates: QUEUE 12 tracks the bundle-only gap'
run pass
declare_trust '- trust: keychain-union: tests/trust-test.sh'
run fail
printf '#!/bin/sh\n:\n' > "$root/tests-trust-placeholder";mkdir -p "$root/tests";mv "$root/tests-trust-placeholder" "$root/tests/trust-test.sh"
run pass
declare_trust '- trust: keychain-union: ../outside.sh'
run fail
declare_trust '- trust: pinned-only: the client pins one certificate'
run fail
declare_trust "$(printf '%s\n%s' '- trust: none: no TLS' '- trust: deviates: QUEUE 12')"
run fail
printf 'ingredients\n\n## Conformance deviations\n- trust: none: placed among the deviations\n' > "$root/INGREDIENTS.md"
run fail
printf 'PASS: policy-trust-declared\n'
