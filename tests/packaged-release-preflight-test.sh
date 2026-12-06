#!/bin/sh
# platform: host-agnostic
# spec: scripts/packaged-release-preflight.sh -- preserve the packaged release decision across events, mode, shipping changes, and reconcile state.
set -eu
here=$(CDPATH='' cd "$(dirname "$0")/.." && pwd -P)
scripts=${SHIPYARD_TEST_SCRIPTS:-"$here/scripts"}
. "$here/tests/lib/policy_fixture.sh"
w=$(mktemp -d "${TMPDIR:-/tmp}/packaged-release-preflight.XXXXXX")
trap 'rm -rf "$w"' EXIT
r=$w/repo
policy_fixture "$r"
commit() {
 git -C "$r" add -A
 git -C "$r" -c user.name=fixture -c user.email=fixture@example.invalid -c commit.gpgsign=false -c core.hooksPath=/dev/null commit -qm "$1"
}
printf '# Ingredients\n\n## Versioning\n\n- port\n\n## Declared state\n\n- upstream: UPSTREAM_VERSION\n' > "$r/INGREDIENTS.md"
printf '1.2\n' > "$r/UPSTREAM_VERSION"
printf 'original payload\n' > "$r/package.txt"
for version in 1.2-mavericks.2 1.2-mavericks.3; do
 mkdir -p "$r/release-notes/$version/changes"
 printf 'Keep the package usable on Mavericks.\n' > "$r/release-notes/$version/changes/package"
done
commit baseline
tagged=$(git -C "$r" rev-parse HEAD)
git -C "$r" -c tag.gpgSign=false tag 1.2-mavericks.1
printf 'Maintainer documentation.\n' > "$r/README.md"
commit docs-only
git -C "$r" -c tag.gpgSign=false tag 1.2-mavericks.2
head_sha=$(git -C "$r" rev-parse HEAD)
mkdir "$w/bin" "$r/.shipyard"
printf '.shipyard/\n' >> "$r/.git/info/exclude"
printf 'Installed helper location.\n' > "$r/.shipyard/install-marker"
printf '#!/bin/sh\n: > "$0.attempted"\nexit 99\n' > "$w/bin/gh"
chmod +x "$w/bin/gh"
: > "$w/empty"
marker=$(sh "$scripts/release-state.sh" --root "$r")
printf 'published-tag\tfalse\tMavergreen-State: %s\n' "$marker" > "$w/matching"
printf 'published-tag\tfalse\tMavergreen-State: v2:unknown\n' > "$w/unreadable"
printf 'draft-tag\ttrue\tMavergreen-State: %s\n' "$marker" > "$w/draft"
printf 'bad-response\tunexpected\tmissing\n' > "$w/malformed"
run() {
 name=$1;expected=$2;mode=$3;version=$4;publish=$5;shift 5
 rc=0
 PATH="$w/bin:$PATH" MAVERICKS_RELEASES_RAW=ambient sh "$scripts/packaged-release-preflight.sh" \
  --root "$r" --product widget --sha "${probe_sha:-$head_sha}" "$@" > "$w/out" 2> "$w/error" || rc=$?
 [ "$rc" = "$expected" ] || { printf 'FAIL: %s exit %s, want %s\n' "$name" "$rc" "$expected";cat "$w/error";exit 1; }
 if [ "$expected" = 0 ];then
  printf 'version=%s\npublish=%s\nmode=%s\n' "$version" "$publish" "$mode" > "$w/wanted"
  cmp -s "$w/wanted" "$w/out" || { printf 'FAIL: %s output mismatch\n' "$name";cat "$w/out";exit 1; }
 else
  [ ! -s "$w/out" ] || { printf 'FAIL: %s emitted job output\n' "$name";exit 1; }
 fi
}
run docs-only-main 0 auto 1.2-mavericks.2 no --event push --ref refs/heads/main
# spec: scripts/packaged-release-preflight.sh -- ignored caller tools cannot supply the release decision's host commands.
mkdir "$r/.shipyard/bin"
cat > "$r/.shipyard/bin/dirname" <<'SH'
#!/bin/sh
: > "${0%/*}/invoked"
exit 91
SH
for host_tool in awk git gh;do cp "$r/.shipyard/bin/dirname" "$r/.shipyard/bin/$host_tool";done
chmod 755 "$r/.shipyard/bin/"*
( PATH="$r/.shipyard/bin:$PATH" run caller-tools 0 auto 1.2-mavericks.2 no --event push --ref refs/heads/main ) || exit "$?"
[ ! -e "$r/.shipyard/bin/invoked" ]
cp "$r/INGREDIENTS.md" "$w/committed-ingredients"
printf '\n# Working-copy declaration\n' >> "$r/INGREDIENTS.md"
run dirty-ingredients 2 - - - --event push --ref refs/heads/main
grep -F 'tracked checkout differs from the committed source' "$w/error" >/dev/null
cp "$w/committed-ingredients" "$r/INGREDIENTS.md"
# spec: scripts/packaged-release-preflight.sh -- the committed bytes decide even when Git status hides a tracked edit.
for hint in assume-unchanged skip-worktree;do
 git -C "$r" update-index "--$hint" -- package.txt
 printf 'hidden payload edit\n' > "$r/package.txt"
 observed_status=$(git -C "$r" status --porcelain=v1 --untracked-files=no) || exit 1
 [ -z "$observed_status" ] || exit 1
 run "hidden-$hint" 2 - - - --event pull_request --ref refs/pull/1/merge
 grep -F 'tracked checkout differs from the committed source' "$w/error" >/dev/null
 printf 'original payload\n' > "$r/package.txt"
 git -C "$r" update-index "--no-$hint" -- package.txt
done
printf 'local output\n' > "$r/untracked-output"
run untracked-output 0 auto 1.2-mavericks.2 no --event pull_request --ref refs/pull/1/merge
rm "$r/untracked-output"
run plain-dispatch-without-shipping 0 auto 1.2-mavericks.2 no --event workflow_dispatch --ref refs/heads/topic
run explicit-local-topic 0 local 1.2-mavericks.3 yes --event workflow_dispatch --ref refs/heads/topic --local-release true
run reconcile-without-shipping 0 local 1.2-mavericks.3 no --event workflow_dispatch --ref refs/heads/main --reconcile true
probe_sha=$tagged
run wrong-head 2 - - - --event pull_request --ref refs/pull/1/merge
unset probe_sha
run mistyped-boolean 2 - - - --event workflow_dispatch --ref refs/heads/main --local-release True
printf 'updated payload\n' > "$r/package.txt"
commit shipping
head_sha=$(git -C "$r" rev-parse HEAD)
run existing-upstream-shipping-main 0 auto 1.2-mavericks.2 yes --event push --ref refs/heads/main
run nonmain-push 0 auto 1.2-mavericks.2 no --event push --ref refs/heads/topic --local-release true
run tag-push 0 auto 1.2-mavericks.2 no --event push --ref refs/tags/1.2-mavericks.2
run pull-request 0 auto 1.2-mavericks.2 no --event pull_request --ref refs/pull/1/merge
run plain-off-main-dispatch 0 auto 1.2-mavericks.2 yes --event workflow_dispatch --ref refs/heads/topic
run reconcile-unseen 0 local 1.2-mavericks.3 yes --event workflow_dispatch --ref refs/heads/main --reconcile true --release-inventory "$w/empty"
run reconcile-matching-off-main 0 local 1.2-mavericks.3 no --event workflow_dispatch --ref refs/heads/topic --reconcile true --release-inventory "$w/matching"
run reconcile-precedes-local-override 0 local 1.2-mavericks.3 no --event workflow_dispatch --ref refs/heads/main --local-release true --reconcile true --release-inventory "$w/matching"
run reconcile-unknown-marker 0 local 1.2-mavericks.3 no --event workflow_dispatch --ref refs/heads/main --reconcile true --release-inventory "$w/unreadable"
run draft-is-not-published 0 local 1.2-mavericks.3 yes --event workflow_dispatch --ref refs/heads/main --reconcile true --release-inventory "$w/draft"
run reconcile-unavailable 2 - - - --event workflow_dispatch --ref refs/heads/main --reconcile true
run reconcile-malformed 2 - - - --event workflow_dispatch --ref refs/heads/main --reconcile true --release-inventory "$w/malformed"

# spec: scripts/packaged-release-preflight.sh -- reconciliation reads the bound repository from GitHub without ambient inventory overrides.
git -C "$r" remote add origin https://github.com/Mavergreen/widget.git
mv "$w/bin/gh" "$w/bin/offline-gh"
cat > "$w/bin/gh" <<'GH'
#!/bin/sh
set -eu
fixture=${0%/*}
[ "${GH_TOKEN-}" = exact-fixture-read-token ] || exit 95
[ "${GH_HOST-}" = github.com ] && [ "${GH_PROMPT_DISABLED-}" = 1 ] && [ -d "${GH_CONFIG_DIR-}" ] || exit 96
[ "${MAVERICKS_RELEASES_RAW+x}${MAVERICKS_RELEASES+x}${MAVERICKS_GH+x}" = '' ] || exit 96
[ "$#" = 5 ] && [ "$1" = api ] && [ "$2" = 'repos/Mavergreen/widget/releases?per_page=100' ] &&
 [ "$3" = --paginate ] && [ "$4" = --jq ] || exit 97
printf '%s\n' "$2" >> "$fixture/provider-calls"
cat "$fixture/provider-rows"
if [ -e "$fixture/provider-unavailable" ];then
 printf '%s\n' simulated-provider-diagnostic >&2
 exit 98
fi
if [ -e "$fixture/provider-move-origin" ];then
 git -C "$fixture/../repo" remote set-url origin https://github.com/Mavergreen/other.git
fi
GH
chmod +x "$w/bin/gh"
cp "$w/matching" "$w/bin/provider-rows"
GH_TOKEN= run provider-no-token 2 - - - --event workflow_dispatch --ref refs/heads/main --reconcile true --github-repository Mavergreen/widget
grep -F 'GitHub reconciliation requires a scoped read token' "$w/error" > /dev/null
GH_TOKEN='exact-fixture-read-token
unauthorized-second-line' run provider-multiline-token 2 - - - --event workflow_dispatch --ref refs/heads/main --reconcile true --github-repository Mavergreen/widget
[ ! -e "$w/bin/provider-calls" ]
GH_TOKEN=exact-fixture-read-token run provider-wrong-repo 2 - - - --event workflow_dispatch --ref refs/heads/main --reconcile true --github-repository Mavergreen/other
[ ! -e "$w/bin/provider-calls" ]
GH_TOKEN=exact-fixture-read-token run provider-mixed-ingress 2 - - - --event workflow_dispatch --ref refs/heads/main --reconcile true --github-repository Mavergreen/widget --release-inventory "$w/empty"
[ ! -e "$w/bin/provider-calls" ]
GH_TOKEN=exact-fixture-read-token MAVERICKS_GH=disallowed MAVERICKS_RELEASES=untrusted run provider-matching 0 local 1.2-mavericks.3 no --event workflow_dispatch --ref refs/heads/main --reconcile true --github-repository Mavergreen/widget
: > "$w/bin/provider-rows"
GH_TOKEN=exact-fixture-read-token run provider-complete-empty 0 local 1.2-mavericks.3 yes --event workflow_dispatch --ref refs/heads/main --reconcile true --github-repository Mavergreen/widget
cp "$w/matching" "$w/bin/provider-rows"
: > "$w/bin/provider-unavailable"
GH_TOKEN=exact-fixture-read-token run provider-unavailable 2 - - - --event workflow_dispatch --ref refs/heads/main --reconcile true --github-repository Mavergreen/widget
provider_diagnostic_visible=no
if grep -Fq simulated-provider-diagnostic "$w/error";then
 printf '%s\n' 'FAIL: the provider diagnostic escaped the release decision'
 provider_diagnostic_visible=yes
fi
rm "$w/bin/provider-unavailable"
: > "$w/bin/provider-rows"
: > "$w/bin/provider-move-origin"
GH_TOKEN=exact-fixture-read-token run provider-origin-drift 2 - - - --event workflow_dispatch --ref refs/heads/main --reconcile true --github-repository Mavergreen/widget
grep -F 'the GitHub origin changed during release observation' "$w/error" > /dev/null
git -C "$r" remote set-url origin https://github.com/Mavergreen/widget.git
[ "$(awk 'END{print NR}' "$w/bin/provider-calls")" = 4 ]
[ "$provider_diagnostic_visible" = no ]
mv "$w/bin/offline-gh" "$w/bin/gh"
printf '9.9\n' > "$r/UPSTREAM_VERSION"
run modified-upstream 2 - - - --event pull_request --ref refs/pull/1/merge
printf '1.2\n' > "$r/UPSTREAM_VERSION"
printf 'invalid\000inventory\n' > "$w/nul"
run reconcile-nul 2 - - - --event workflow_dispatch --ref refs/heads/main --reconcile true --release-inventory "$w/nul"
command -v git > "$w/bin/git-path"
cat > "$w/bin/git" <<'GIT'
#!/bin/sh
set -eu
fixture=${0%/*}
IFS= read -r reader < "$fixture/git-path"
case " $* " in
 *' --no-renames --name-only refs/tags/'*)
  "$reader" "$@"
  if [ -e "$fixture/change-ref" ];then
   "$reader" -C "$fixture/../repo" -c tag.gpgSign=false tag unrelated-branch-race
  else
   printf 'Changed during the shipping check.\n' >> "$fixture/../repo/README.md"
  fi
  : > "$fixture/mutated" ;;
 *) exec "$reader" "$@" ;;
esac
GIT
chmod +x "$w/bin/git"
run checkout-drift 2 - - - --event push --ref refs/heads/main
[ -e "$w/bin/mutated" ] || exit 1
grep -F 'tracked checkout differs from the committed source' "$w/error" >/dev/null
git -C "$r" show HEAD:README.md > "$r/README.md"
: > "$w/bin/change-ref"
run ref-drift 2 - - - --event push --ref refs/heads/main
grep -F 'release refs changed during the decision' "$w/error" >/dev/null
rm "$w/bin/git"
git -C "$r" tag -d unrelated-branch-race >/dev/null
printf '\n- ignored-fixture: .shipyard/install-marker\n' >> "$r/INGREDIENTS.md"
commit untracked-declared-state
head_sha=$(git -C "$r" rev-parse HEAD)
run uncommitted-state-pin 2 - - - --event workflow_dispatch --ref refs/heads/main --reconcile true --release-inventory "$w/empty"
grep -F "which $head_sha's tree does not have" "$w/error" >/dev/null
rm "$r/release-notes/1.2-mavericks.3/changes/package"
commit missing-notes
head_sha=$(git -C "$r" rev-parse HEAD)
run final-gate-refusal 1 - - - --event workflow_dispatch --ref refs/heads/topic --local-release true
grep -F 'no release notes for 1.2-mavericks.3' "$w/error" >/dev/null
[ ! -e "$w/bin/gh.attempted" ] || exit 1
printf 'PASS: packaged-release-preflight\n'
