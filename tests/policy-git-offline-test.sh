#!/bin/sh
# platform: host-agnostic
# spec: scripts/policy/git-read.sh -- missing promisor objects must fail offline without executing repository-configured transports.
set -eu
here=$(CDPATH='' cd "$(dirname "$0")/.." && pwd)
w=$(mktemp -d "${TMPDIR:-/tmp}/policy-git-offline.XXXXXX");trap 'rm -rf "$w"' EXIT
mkdir "$w/source"
git -C "$w/source" init -q
printf 'payload\n' > "$w/source/input"
git -C "$w/source" add input
git -C "$w/source" -c user.name=fixture -c user.email=fixture@example.invalid -c commit.gpgsign=false -c core.hooksPath=/dev/null commit -qm fixture
blob=$(git -C "$w/source" rev-parse HEAD:input)
git clone --quiet --no-hardlinks "$w/source" "$w/partial"
git -C "$w/partial" config core.repositoryformatversion 1
git -C "$w/partial" config extensions.partialClone origin
git -C "$w/partial" config remote.origin.promisor true
printf '#!/bin/sh\nprintf attempted > "%s"\nexit 1\n' "$w/transport-ran" > "$w/transport"
chmod +x "$w/transport"
git -C "$w/partial" config remote.origin.url "ext::$w/transport"
git -C "$w/partial" config protocol.ext.allow always
prefix=$(printf '%s' "$blob" | cut -c1-2);suffix=$(printf '%s' "$blob" | cut -c3-)
[ -f "$w/partial/.git/objects/$prefix/$suffix" ] || { echo 'FAIL: fixture missing-object setup is unavailable';exit 1; }
rm "$w/partial/.git/objects/$prefix/$suffix"
# spec: scripts/policy/git-read.sh -- the real unsafe control must invoke the inert fixture helper, proving that absence in the guarded run is meaningful.
rc=0;GIT_NO_LAZY_FETCH=0 GIT_ALLOW_PROTOCOL=ext GIT_TERMINAL_PROMPT=0 git -C "$w/partial" show HEAD:input > "$w/control-out" 2> "$w/control-error" || rc=$?
[ "$rc" != 0 ] && [ -f "$w/transport-ran" ] || { echo 'FAIL: unguarded control did not attempt a lazy fetch';cat "$w/control-error";exit 1; }
rm "$w/transport-ran"
rc=0;GIT_NO_LAZY_FETCH=0 GIT_ALLOW_PROTOCOL=ext GIT_TERMINAL_PROMPT=0 sh "$here/scripts/policy/git-read.sh" "$w/partial" show HEAD:input > "$w/out" 2> "$w/error" || rc=$?
[ ! -e "$w/transport-ran" ] || { echo 'FAIL: policy read executed a repository transport while fetching a missing object';exit 1; }
[ "$rc" != 0 ] && [ ! -s "$w/out" ] || { echo 'FAIL: missing Git data became a complete read';exit 1; }
[ -f "$w/source/.git/objects/$prefix/$suffix" ] || { echo 'FAIL: source fixture object was changed';exit 1; }
printf 'PASS: policy-git-offline\n'
