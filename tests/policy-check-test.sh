#!/bin/sh
# platform: host-agnostic
# spec: scripts/policy-check.sh -- fast explicit checkout coverage, no legacy-gate dependency.
set -eu
here="$(CDPATH='' cd "$(dirname "$0")/.." && pwd)"
. "$here/tests/lib/policy_fixture.sh"
w="$(mktemp -d "${TMPDIR:-/tmp}/policy-check.XXXXXX")"; trap 'rm -rf "$w"' EXIT
C="$here/scripts/policy-check.sh"
fail() { printf 'FAIL: policy-check: %s\n' "$*" >&2; exit 1; }
run() { want=$1; shift; rc=0; sh "$C" "$@" > "$w/out" 2> "$w/err" || rc=$?; [ "$rc" = "$want" ] || fail "exit $rc, want $want: $(cat "$w/out" "$w/err")"; }
policy_fixture "$w/product"
p="$w/product"
printf '1.0\n' > "$p/UPSTREAM_VERSION"; git -C "$p" add UPSTREAM_VERSION
run 0 --root "$p"
grep -q 'checkout slice passed' "$w/out" || fail 'must limit success claim to checkout slice'
grep -q 'deferred' "$w/out" || fail 'remaining coverage must be visible'
cp "$p/INGREDIENTS.md" "$w/ingredients-before-vendor"
printf '\n## Conformance deviations\n\n- vendored:upstream: vendor-input: immutable upstream source\n' >> "$p/INGREDIENTS.md"
mkdir -p "$p/upstream" "$p/components/vendor-input"
printf 'upstream work queue\n' > "$p/upstream/QUEUE.md"
printf 'TREE_SHA256=%064d\n' 0 > "$p/components/vendor-input/version"
git -C "$p" add INGREDIENTS.md upstream components
run 2 --root "$p"
grep -q 'working-files-private: blocked' "$w/out" || fail 'unknown vendor ownership must not become an authored-source violation'
grep -q 'local-compat-decision: blocked' "$w/out" || fail 'compatibility ownership must not be guessed'
git -C "$p" rm -r -q --cached upstream components
rm -rf "$p/upstream" "$p/components"
cp "$w/ingredients-before-vendor" "$p/INGREDIENTS.md"; git -C "$p" add INGREDIENTS.md
printf '1.0\n' > "$p/VERSION"; git -C "$p" add -f VERSION
run 1 --root "$p"
grep -q 'version-untracked' "$w/out" || fail 'tracked VERSION must fail without release.yml'
git -C "$p" rm -q --cached VERSION; rm "$p/VERSION"
rm "$p/INGREDIENTS.md"; git -C "$p" rm -q --cached INGREDIENTS.md
run 1 --root "$p"
grep -q 'ingredients-present' "$w/out" || fail 'missing ingredients must name the rule'
printf 'ingredients\n' > "$p/INGREDIENTS.md"; git -C "$p" add INGREDIENTS.md
mkdir -p "$p/.superpowers"; printf 'private\n' > "$p/.superpowers/QUEUE.md"
git -C "$p" add -f .superpowers/QUEUE.md
run 1 --root "$p"
grep -q 'working-files-private' "$w/out" || fail 'staged private file was hidden by snapshot exclusions'
git -C "$p" rm -q --cached .superpowers/QUEUE.md
run 0 --root "$p"
run 0 --root "$p" --format records
sh "$here/scripts/policy/format.sh" validate "$w/out" || fail 'record report must be complete'
# spec: scripts/policy/rules/checkout.sh -- root ignores must remain effective after explicit negations.
cp "$p/.gitignore" "$w/private-ignore-baseline"
printf '!/.superpowers/\n!/.idea/\n' >> "$p/.gitignore"
printf '.superpowers/\n.idea/\n' >> "$p/.git/info/exclude"
git -C "$p" add .gitignore
run 1 --root "$p"
for directory in .superpowers .idea; do
  grep -Fq "working-files-private: fail at .gitignore: $directory/ is re-included" "$w/out" ||
    fail "private rule did not name the reopened $directory/"
done
cp "$w/private-ignore-baseline" "$p/.gitignore"
git -C "$p" add .gitignore
run 2 --explain no-such-rule
policy_fixture "$w/nonproduct"; rm "$w/nonproduct/INGREDIENTS.md"; git -C "$w/nonproduct" rm -q --cached INGREDIENTS.md
run 0 --root "$w/nonproduct" --kind non-product
run 2 --root "$w/nonproduct"
mkdir "$w/stubs"
for cmd in python3 curl gh mavericks-vm; do printf '#!/bin/sh\nexit 99\n' > "$w/stubs/$cmd"; chmod +x "$w/stubs/$cmd"; done
PATH="$w/stubs:$PATH" sh "$C" --root "$p" > "$w/offline" || fail 'fast checks must not require Python/network/GitHub'
printf 'Reason: QUEUE.md\n#123\n' > "$p/reason.txt"; git -C "$p" add reason.txt
run 1 --root "$p"
grep -q 'working-files-private' "$w/out" || fail 'wrapped queue citation was missed'
rm "$p/reason.txt"; git -C "$p" rm -q --cached reason.txt
printf '%s %s\n' 'QUEUE.md' '#123' > "$w/outside-document"
ln -s "$w/outside-document" "$p/linked-document"; git -C "$p" add linked-document
run 0 --root "$p"
git -C "$p" rm -q --cached linked-document; rm "$p/linked-document"
queue_target="$(printf '%s %s' 'QUEUE.md' '#123')"
ln -s "$queue_target" "$p/queued-link"; git -C "$p" add queued-link
run 1 --root "$p"
grep -q 'working-files-private: fail at queued-link' "$w/out" || fail 'the tracked link blob must not hide an inaccessible citation'
git -C "$p" rm -q --cached queued-link; rm "$p/queued-link"
mkdir -p "$w/broken/scripts"
cp -R "$here/scripts/policy" "$w/broken/scripts/policy"
cp "$C" "$w/broken/scripts/policy-check.sh"
mkdir "$w/broken/scripts/lib"
cp "$here/scripts/deviations.sh" "$w/broken/scripts/"
cp "$here/scripts/lib/vendored.sh" "$w/broken/scripts/lib/"
printf '#!/bin/sh\nexit 0\n' > "$w/broken/scripts/policy/rules/checkout.sh"
rc=0; sh "$w/broken/scripts/policy-check.sh" --root "$p" > "$w/crash" || rc=$?
[ "$rc" = 2 ] || fail 'empty runner success must block'
grep -q '^ingredients-present: blocked' "$w/crash" || fail 'incomplete checkout runner must give its own blocked evidence'
printf '1\n' > "$p/VERSION"; git -C "$p" add -f VERSION
sh "$here/scripts/policy/snapshot.sh" --root "$p" --write-export "$w/export-tracked"
run 1 --root "$p" --export-manifest "$w/export-tracked"
grep -q 'version-untracked: fail' "$w/out" || fail 'export hid tracked VERSION'
git -C "$p" rm -q --cached VERSION; rm "$p/VERSION"
printf 'work\n' > "$p/QUEUE.md"; git -C "$p" add QUEUE.md
sh "$here/scripts/policy/snapshot.sh" --root "$p" --write-export "$w/export-private"
run 1 --root "$p" --export-manifest "$w/export-private"
grep -q 'working-files-private: fail' "$w/out" || fail 'export hid tracked queue'
printf 'PASS: policy-check\n'
