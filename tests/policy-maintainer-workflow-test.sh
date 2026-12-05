#!/bin/sh
# platform: host-agnostic
# spec: .github/workflows/release.yml -- surface release-specific Mac suite obligations after publication succeeds.
set -eu
here=$(CDPATH='' cd "$(dirname "$0")/.." && pwd -P)
w=$(mktemp -d "${TMPDIR:-/tmp}/maintainer-workflow.XXXXXX");trap 'rm -rf "$w"' EXIT
r=$w/source
git init -q "$r"
git -C "$r" config user.email t@example.invalid
git -C "$r" config user.name t
mkdir -p "$r/tests" "$r/updater"
printf '10.9 tests/old.sh\ngolden-gate tests/new.sh\n' > "$r/tests/maintainer-tests"
printf '#!/bin/sh\n' > "$r/tests/old.sh"
cp "$r/tests/old.sh" "$r/tests/new.sh"
git -C "$r" add -A
git -C "$r" commit -qm base
git -C "$r" tag v1.0.1230
first=$(git -C "$r" rev-parse HEAD)
printf 'Documentation\n' > "$r/README.md"
git -C "$r" add -A
git -C "$r" commit -qm docs
git -C "$r" tag v1.0.1231
docs=$(git -C "$r" rev-parse HEAD)
printf 'New updater\n' > "$r/updater/main.m.in"
git -C "$r" add -A
git -C "$r" commit -qm updater
git -C "$r" tag v1.0.1232
release=$(git -C "$r" rev-parse HEAD)
git -C "$r" tag v1.0.1233
fail() { printf 'FAIL: policy-maintainer-workflow: %s\n' "$*" >&2;exit 1; }
summary() { sh "$here/scripts/policy/maintainer-release-summary.sh" "$r" "$1" "$2"; }
summary v1.0.1230 "$first" > "$w/first" || fail 'first published release could not plan native tests'
grep -F 'first published Shipyard release' "$w/first" >/dev/null &&
 grep -F 'tests/old.sh' "$w/first" >/dev/null && grep -F 'tests/new.sh' "$w/first" >/dev/null ||
 fail 'the first release did not list both exact box suites'
summary v1.0.1231 "$docs" > "$w/docs" || fail 'old published docs-only release could not use its actual predecessor'
grep -F 'No installed Shipyard paths changed' "$w/docs" >/dev/null || fail 'docs-only release scheduled host tests'
summary v1.0.1232 "$release" > "$w/updater" || fail 'published updater could not plan host tests'
grep -F 'tests/old.sh' "$w/updater" >/dev/null && grep -F 'tests/new.sh' "$w/updater" >/dev/null ||
 fail 'published updater did not list both exact box suites'
grep -F 'v1.0.1231' "$w/updater" >/dev/null || fail 'the baseline tag was not recorded'
if summary v1.0.1232 "$docs" > "$w/mismatched" 2>"$w/error";then fail 'the release tag did not bind its exact commit';fi
[ ! -s "$w/mismatched" ] || fail 'wrong release produced a visible plan'
sh "$here/scripts/policy/workflow/model.sh" read "$here/.github/workflows/release.yml" --out "$w/model"
awk -F '\t' '
 BEGIN{job="$/jobs/maintainer-hosts"}
 $1=="scalar" && $2~/^[$]\/jobs\/maintainer-hosts\/needs\/[0-9]+$/ {needs[$4]++;count++}
 $1=="scalar" && $2==job "/permissions/contents" && $4=="read" {read_only=1}
 $1=="scalar" && $2==job "/runs-on" && $4=="ubuntu-latest" {linux=1}
 $2==job "/if" || $2==job "/continue-on-error" {bad=1}
 $1=="scalar" && $2~/^[$]\/jobs\/maintainer-hosts\/steps\/[0-9]+\/run$/ &&
  $4=="sh scripts/policy/maintainer-release-summary.sh . \"$RELEASE_TAG\" \"$GITHUB_SHA\" >> \"$GITHUB_STEP_SUMMARY\"" {
   call=$2;sub(/\/run$/,"",call);steps++
  }
 $1=="scalar" && index($2,job "/steps/")==1 {values[$2]=$4}
 END{
  exit bad || count!=2 || needs["publish"]!=1 || needs["version-check"]!=1 || !read_only || !linux || steps!=1 ||
   values[call "/env/RELEASE_TAG"]!="${{ needs.version-check.outputs.tag }}"
 }
' "$w/model" || fail 'the dedicated post-publish Linux job does not call the plan'
printf 'PASS: policy-maintainer-workflow\n'
