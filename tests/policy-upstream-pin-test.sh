#!/bin/sh
# platform: host-agnostic
# spec: scripts/policy/rules/upstream-pin.sh -- read only the committed default upstream pin for a declared consuming scheme.
set -eu
here=$(CDPATH='' cd "$(dirname "$0")/.." && pwd -P)
. "$here/tests/lib/policy_fixture.sh"
w=$(mktemp -d "${TMPDIR:-/tmp}/policy-upstream-pin.XXXXXX");trap 'rm -rf "$w"' EXIT
policy_fixture "$w/repo";r=$w/repo
printf '# Inputs\n\n## Versioning\n\n- port\n' > "$r/INGREDIENTS.md"
git -C "$r" add INGREDIENTS.md
run() {
 want=$1
 rc=0;sh "$here/scripts/policy-check.sh" --root "$r" --kind product --format records > "$w/report" 2> "$w/error" || rc=$?
 if [ "$rc" != "$2" ] || ! awk -F '\t' -v want="$want" '
  $1=="result" && $2=="upstream-pin" {count++;if($3==want&&$4=="UPSTREAM_VERSION")matched++}
  END{exit count!=1||matched!=1}
 ' "$w/report";then
  awk -F '\t' '$1=="result" && ($2=="upstream-pin" || $3~/^(fail|blocked)$/)' "$w/report"
  cat "$w/error";printf 'FAIL: expected upstream-pin %s and gate status %s, got %s\n' "$want" "$2" "$rc";exit 1
 fi
}
printf '1.4.2\n' > "$r/UPSTREAM_VERSION"
run fail 1
git -C "$r" add UPSTREAM_VERSION
run pass 0
printf 'v1.4.2\n' > "$r/UPSTREAM_VERSION"
run fail 1
printf '1.4.2\n2.5.3\n' > "$r/UPSTREAM_VERSION"
run fail 1
git -C "$r" rm -qf UPSTREAM_VERSION
mkdir "$r/build"
printf '1.4.2\n' > "$r/build/fixture-pin"
cat > "$r/build/derive-upstream-version.sh" <<'SCRIPT'
#!/bin/sh
# platform: host-agnostic
set -eu
SELF="$(cd "$(dirname "$0")" && pwd)"
ROOT="$(cd "$SELF/.." && pwd)"
value=$(cat "$ROOT/build/fixture-pin")
printf '%s\n' "$value" > "$ROOT/UPSTREAM_VERSION"
SCRIPT
git -C "$r" add build
run not-applicable 0
[ ! -e "$r/UPSTREAM_VERSION" ]
git -C "$r" rm -qf build/derive-upstream-version.sh
printf '# Inputs\n\n## Versioning\n\n- port components/pkg/version\n' > "$r/INGREDIENTS.md"
git -C "$r" add INGREDIENTS.md
run not-applicable 0
printf 'PASS: policy-upstream-pin\n'
