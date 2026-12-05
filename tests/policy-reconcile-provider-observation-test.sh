#!/bin/sh
# platform: host-agnostic
# spec: scripts/policy/reconcile-provider-observation.sh -- observe only complete stub provider pagination bound to the exact request and checkout.
set -eu
here=$(CDPATH='' cd "$(dirname "$0")/.." && pwd -P)
. "$here/tests/lib/policy_fixture.sh"
w=$(mktemp -d "${TMPDIR:-/tmp}/reconcile-provider-observation.XXXXXX")
trap 'rm -rf "$w"' EXIT
r=$w/repo
policy_fixture "$r"
git -C "$r" -c user.name=fixture -c user.email=fixture@example.invalid -c commit.gpgsign=false -c core.hooksPath=/dev/null commit -qm fixture
git -C "$r" remote add origin https://github.com/Mavergreen/widget.git
sha=$(git -C "$r" rev-parse HEAD)
cat > "$w/request" <<JSON
{"schema":"shipyard-reconcile-provider-request/v1","repository":"Mavergreen/widget","repository_id":223,"owner_id":19,"account":"reviewer","account_id":71,"event":"workflow_dispatch","ref":"refs/heads/topic","sha":"$sha","run_id":81,"run_attempt":2}
JSON
cat > "$w/transcript" <<JSON
{
 "schema":"shipyard-reconcile-provider-stub/v1",
 "account":{"login":"reviewer","id":71,"type":"User"},
 "repository":{"full_name":"Mavergreen/widget","id":223,"owner":{"id":19}},
 "run":{"id":81,"run_attempt":2,"event":"workflow_dispatch","head_sha":"$sha","head_branch":"topic","repository":{"id":223},"head_repository":{"id":223}},
 "completed":true,
 "pages":[
  {"url":"https://api.github.com/repos/Mavergreen/widget/releases?per_page=100&page=1","status":200,"next":"https://api.github.com/repositories/223/releases?per_page=100&page=2","body":[{"id": 301,"tag_name":"v1","draft":true,"body":"LEAK-ME raw text"}]},
  {"url":"https://api.github.com/repositories/223/releases?per_page=100&page=2","status":200,"next":null,"body":[{"id": 302,"tag_name":"v2","draft":false,"body":null}]}
 ]
}
JSON
mkdir "$w/bin"
cat > "$w/bin/gh" <<'GH'
#!/bin/sh
: > "$0.called"
exit 99
GH
chmod +x "$w/bin/gh"
run() {
 name=$1;expected=$2;message=$3;shift 3
 rc=0
 PATH="$w/bin:$PATH" GH_TOKEN=fake-token-never-logged GH_DEBUG=api MAVERICKS_GH="$w/bin/gh" \
  sh "$here/scripts/policy/reconcile-provider-observation.sh" --root "$r" --request "$w/request" --out "$w/$name" \
  "$@" > "$w/stdout" 2> "$w/stderr" || rc=$?
 [ "$rc" = "$expected" ] && grep -F "$message" "$w/$name" >/dev/null || {
  printf 'FAIL: %s exit %s, want %s with %s\n' "$name" "$rc" "$expected" "$message"
  if [ -f "$w/$name" ];then cat "$w/$name";fi
  cat "$w/stderr"
  exit 1
 }
 [ ! -s "$w/stdout" ] && [ ! -e "$w/bin/gh.called" ] || exit 1
 ! grep -E 'LEAK-ME|fake-token-never-logged' "$w/$name" "$w/stderr" || exit 1
 sh "$here/scripts/policy/format.sh" validate "$w/$name"
}
variant() { sed "$1" "$w/transcript" > "$w/variant"; }
run complete 0 'stub response traversal is complete' --stub-transcript "$w/transcript"
grep -Fx "$(printf 'identity\tevidence-kind\tstub-transcript')" "$w/complete" >/dev/null
grep -Fx "$(printf 'identity\texecution-authority\tnone')" "$w/complete" >/dev/null
grep -Fx "$(printf 'identity\tpage-count\t2')" "$w/complete" >/dev/null
grep -Fx "$(printf 'identity\tpublished-release-count\t1')" "$w/complete" >/dev/null
grep -Fx "$(printf 'identity\tterminal-page-observed\ttrue')" "$w/complete" >/dev/null
awk '!/"tag_name":"v2"/' "$w/transcript" | sed 's/"next":.*$/"next":null,"body":[]} /' > "$w/variant"
run terminal-empty 0 'stub response traversal is complete' --stub-transcript "$w/variant"
grep -Fx "$(printf 'identity\tpublished-release-count\t0')" "$w/terminal-empty" >/dev/null
run no-provider 2 'authenticated provider observation is unsupported in this prototype'
variant 's/"completed":true/"completed":false/'
run aborted-traversal 2 'provider traversal is incomplete' --stub-transcript "$w/variant"
variant 's/"status":200,"next":null/"status":403,"error":"LEAK-ME provider failure","next":null/'
run failed-later-page 2 'provider traversal is incomplete' --stub-transcript "$w/variant"
variant '/"tag_name":"v2"/d; s/\(raw text"}]\)},/\1}/'
run missing-later-page 2 'provider traversal is incomplete' --stub-transcript "$w/variant"
variant 's/"next":null/"next":"https:\/\/evil.invalid\/LEAK-ME"/'
run foreign-link 2 'provider traversal is incomplete' --stub-transcript "$w/variant"
variant 's@https://api.github.com/repositories/@https://evil.invalid/repositories/@g'
run foreign-followed-page 2 'provider traversal is incomplete' --stub-transcript "$w/variant"
variant 's/"next":"[^"]*page=2"/"next":null/'
run nonterminal-data-after-close 2 'provider traversal is incomplete' --stub-transcript "$w/variant"
variant 's/\("next":"[^\"]*page=\)2/\11/'
run repeated-page 2 'provider traversal is incomplete' --stub-transcript "$w/variant"
variant 's/"id": 302/"id": 301/'
run duplicate-release 2 'provider release records are invalid' --stub-transcript "$w/variant"
variant 's/"body":null/"body":42/'
run malformed-release-body 2 'provider release records are invalid' --stub-transcript "$w/variant"
variant 's/"run_attempt":2/"run_attempt":3/'
run wrong-attempt 2 'provider request identity differs' --stub-transcript "$w/variant"
variant 's/"head_branch":"topic"/"head_branch":"other"/'
run wrong-ref 2 'provider request identity differs' --stub-transcript "$w/variant"
variant 's/"run":{"id":81/"run":{"id":82/'
run wrong-run 2 'provider request identity differs' --stub-transcript "$w/variant"
variant 's/"login":"reviewer"/"login":"other"/'
run wrong-account 2 'provider request identity differs' --stub-transcript "$w/variant"
variant 's/"type":"User"/"type":"Bot"/'
run unsupported-principal-kind 2 'provider request identity differs' --stub-transcript "$w/variant"
variant 's/"owner":{"id":19}/"owner":{"id":20}/'
run wrong-owner 2 'provider request identity differs' --stub-transcript "$w/variant"
variant 's/"repository":{"id":223}/"repository":{"id":224}/'
run wrong-repository 2 'provider request identity differs' --stub-transcript "$w/variant"
variant "s/$sha/0000000000000000000000000000000000000000/"
run wrong-revision 2 'provider request identity differs' --stub-transcript "$w/variant"
printf '{"LEAK-ME":' > "$w/variant"
run malformed-transcript 2 'provider transcript cannot be decoded' --stub-transcript "$w/variant"
git -C "$r" -c user.name=fixture -c user.email=fixture@example.invalid -c commit.gpgsign=false -c core.hooksPath=/dev/null commit --allow-empty -qm changed-head
run wrong-checkout-sha 2 'checkout identity differs' --stub-transcript "$w/transcript"
git -C "$r" rev-parse HEAD > "$w/bin/drift-target"
git -C "$r" -c advice.detachedHead=false checkout --quiet --detach "$sha"
command -v git > "$w/bin/git-path"
cat > "$w/bin/git" <<'GIT'
#!/bin/sh
set -eu
fixture=${0%/*}
IFS= read -r reader < "$fixture/git-path"
case " $* " in
 *' rev-parse --verify HEAD '*)
  "$reader" "$@"
  if [ ! -e "$fixture/drifted" ];then
   IFS= read -r target < "$fixture/drift-target"
   "$reader" -C "$fixture/../repo" -c advice.detachedHead=false checkout --quiet --detach "$target"
   : > "$fixture/drifted"
   printf 'LEAK-ME checkout side channel\n' >&2
  fi ;;
 *) exec "$reader" "$@" ;;
esac
GIT
chmod +x "$w/bin/git"
run checkout-drift 2 'checkout identity differs' --stub-transcript "$w/transcript"
[ -e "$w/bin/drifted" ] || exit 1
rm "$w/bin/git"
git -C "$r" -c advice.detachedHead=false checkout --quiet --detach "$sha"
git -C "$r" remote set-url origin https://github.com/Mavergreen/other.git
run wrong-origin 2 'checkout identity differs' --stub-transcript "$w/transcript"
printf 'PASS: policy-reconcile-provider-observation\n'
