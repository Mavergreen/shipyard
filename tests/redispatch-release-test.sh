#!/bin/sh
# platform: host-agnostic
# spec: scripts/redispatch-release.sh -- QUEUE 343: recaulk's cut-release run 51112438148 lost its modern-smoke
#       runner, and retry-release.yml re-dispatched it (51127646042) without the original's repackage=true, so
#       release-decision.sh held it and nothing published. A retry carries the original dispatch's inputs.
set -eu
here="$(cd "$(dirname "$0")" && pwd)"
S="$here/../scripts/redispatch-release.sh"
_tmp="${TMPDIR:-/tmp}"
w="$(mktemp -d "${_tmp%/}/redispatch-release-test.XXXXXX")"; trap 'rm -rf "$w"' EXIT
mkdir -p "$w/bin"
printf '#!/bin/sh\nfor a in "$@"; do printf "%%s\\n" "$a"; done > "$FAKE_ARGS"\n' > "$w/bin/gh"
chmod +x "$w/bin/gh"
FAKE_ARGS="$w/args"; export FAKE_ARGS
GITHUB_REPOSITORY=acme/widget; export GITHUB_REPOSITORY
fail() { echo "FAIL: $1"; sed 's/^/    | /' "$w/args" "$w/err" 2>/dev/null; exit 1; }
run() {  # $1 = event, $2 = the original run's github.event.inputs as JSON
  rm -f "$w/args"
  PATH="$w/bin:$PATH" EVENT="$1" DISPATCH_INPUTS="$2" sh "$S" release.yml > "$w/out" 2> "$w/err"
}
want() {  # $1 = what it proves, $2 = the gh arguments, one per line
  [ "$(cat "$w/args")" = "$2" ] || { echo "FAIL: $1"; echo "    want: $(printf '%s' "$2" | tr '\n' ' ')"; echo "    got:  $(tr '\n' ' ' < "$w/args")"; exit 1; }
  echo "PASS $1"
}
base="workflow
run
release.yml
--repo
acme/widget
--ref
main"

run workflow_dispatch '{"repackage":"true","reason":"cut 20261222.1"}' || fail "a dispatch's retry runs"
want "a dispatched original's inputs are carried through, each as one -f" "$base
-f
reason=cut 20261222.1
-f
repackage=true"
run workflow_dispatch '{"repackage":true,"local_release":false}' || fail "boolean inputs"
want "a boolean input is passed as true or false" "$base
-f
local_release=false
-f
repackage=true"
run push '' || fail "a push's retry runs"
want "a push-triggered original has no inputs to carry" "$base"
run push 'null' || fail "a push's retry, null inputs"
want "null inputs are none" "$base"
run workflow_dispatch '{"reconcile":"true"}' || fail "a reconcile retry runs"
want "a reconcile=true original keeps reconcile" "$base
-f
reconcile=true"
run workflow_dispatch '{}' || fail "an empty dispatch"
want "a dispatch with no inputs passes none" "$base"
# spec: scripts/retry-of-cut.sh -- QUEUE 360: given RETRY_OF (the caller declares a retry_of input), a dispatched
#       original's retry also names the run it retries, replacing any retry_of the original carried
RETRY_OF=51309696093; export RETRY_OF
run workflow_dispatch '{"repackage":true}' || fail "a retry naming its original runs"
want "RETRY_OF adds retry_of, sorted with the original's inputs" "$base
-f
repackage=true
-f
retry_of=51309696093"
run workflow_dispatch '{"repackage":true,"retry_of":"1"}' || fail "a retry_of in the original"
want "and replaces a retry_of the original carried" "$base
-f
repackage=true
-f
retry_of=51309696093"
run push '' || fail "a push's retry with RETRY_OF"
want "a push-triggered original gets no retry_of: only a dispatch is a cut" "$base"
RETRY_OF=7x; export RETRY_OF
run workflow_dispatch '{"repackage":true}' && fail "a RETRY_OF that is not a run id must fail"
[ ! -e "$w/args" ] || fail "a bad RETRY_OF must dispatch nothing"
echo "PASS a RETRY_OF that is not a run id dispatches nothing"
unset RETRY_OF
run workflow_dispatch 'not json' && fail "unreadable inputs must fail, not drop them"
grep -q 'redispatch-release:' "$w/err" || fail "the failure names the script"
[ ! -e "$w/args" ] || fail "unreadable inputs must dispatch nothing"
echo "PASS unreadable inputs dispatch nothing"
echo "redispatch-release-test: ok"
