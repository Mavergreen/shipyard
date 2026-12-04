#!/bin/sh
# platform: host-agnostic
# spec: scripts/policy/release-inputs.sh -- prepared version facts bind source and refs while product hooks and configuration remain inert.
set -eu
here=$(CDPATH='' cd "$(dirname "$0")/.." && pwd)
. "$here/tests/lib/policy_fixture.sh"
w=$(mktemp -d "${TMPDIR:-/tmp}/policy-release-inputs.XXXXXX");trap 'rm -rf "$w"' EXIT
policy_fixture "$w/repo";r=$w/repo
printf '# Ingredients\n\n## Versioning\n\n- port\n' > "$r/INGREDIENTS.md"
mkdir -p "$r/build"
printf '#!/bin/sh\nprintf executed > "%s"\nprintf "9.9\\n" > "$MAVERICKS_ROOT/UPSTREAM_VERSION"\n' "$w/hook-ran" > "$r/build/derive-upstream-version.sh"
git -C "$r" add .
GIT_AUTHOR_DATE=2026-10-12T12:00:00Z GIT_COMMITTER_DATE=2026-10-12T12:00:00Z git -C "$r" -c user.name=fixture -c user.email=fixture@example.invalid -c commit.gpgsign=false -c core.hooksPath=/dev/null commit -qm fixture
git -C "$r" -c tag.gpgSign=false tag 8.8-mavericks.3
printf '8.8\n' > "$r/UPSTREAM_VERSION"
printf '#!/bin/sh\nprintf executed > "%s"\nprintf "\\000"\n' "$w/monitor-ran" > "$w/monitor"
chmod +x "$w/monitor"
git -C "$r" config core.fsmonitor "$w/monitor"
S=$here/scripts/policy/release-inputs.sh
run() {
 want=$1;name=$2;event=$3;local_release=$4
 sh "$here/scripts/policy/snapshot.sh" --root "$r" --out "$w/$name.snapshot"
 rc=0;sh "$S" --root "$r" --snapshot "$w/$name.snapshot" --product widget --event "$event" --local-release "$local_release" --out "$w/$name.facts" > "$w/out" 2> "$w/error" || rc=$?
 [ "$rc" = "$want" ] || { echo "FAIL: $name returned $rc expected $want";cat "$w/error";exit 1; }
 if [ "$want" = 0 ];then sh "$here/scripts/policy/format.sh" validate "$w/$name.facts";else [ ! -e "$w/$name.facts" ];fi
 [ ! -e "$w/hook-ran" ] && [ ! -e "$w/monitor-ran" ] || { echo 'FAIL: version planning executed product code';exit 1; }
}
version_is() {
 awk -F '\t' -v scheme="$2" -v mode="$3" -v version="$4" '$1=="identity" {v[$2]=$3} END{exit !(v["product"]=="widget" && v["scheme"]==scheme && v["version-mode"]==mode && v["release-version"]==version)}' "$w/$1.facts" || { echo "FAIL: $1 returned the wrong version or mode";cat "$w/$1.facts";exit 1; }
}
release_is() {
 awk -F '\t' -v expected="$2" '$1=="identity" && $2=="release" {n++;value=$3} END{exit !(n==1 && value==expected)}' "$w/$1.facts" || { echo "FAIL: $1 has wrong or missing release decision";exit 1; }
}
run 0 push push true
version_is push port auto 8.8-mavericks.3
release_is push no
run 0 dispatch workflow_dispatch true
version_is dispatch port local 8.8-mavericks.4
release_is dispatch yes
[ "$(cat "$r/UPSTREAM_VERSION")" = 8.8 ] || { echo 'FAIL: planning rewrote prepared version input';exit 1; }
# spec: scripts/policy/release-inputs.sh -- stale source data cannot reuse prior version facts.
printf '8.9\n' > "$r/UPSTREAM_VERSION"
rc=0;sh "$S" --root "$r" --snapshot "$w/push.snapshot" --product widget --event push --local-release false --out "$w/stale.facts" > "$w/out" 2> "$w/error" || rc=$?
[ "$rc" = 2 ] && [ ! -e "$w/stale.facts" ] || { echo 'FAIL: stale version input was accepted';exit 1; }
rm "$r/UPSTREAM_VERSION"
run 2 missing push false
printf '8.8\n' > "$r/UPSTREAM_VERSION"
sed 's/- port/- counter/' "$r/INGREDIENTS.md" > "$w/counter"
cp "$w/counter" "$r/INGREDIENTS.md"
git -C "$r" -c core.fsmonitor= -c tag.gpgSign=false tag v8.8.4
run 0 counter push false
version_is counter counter auto v8.8.5
release_is counter not-applicable
# spec: scripts/policy/release-inputs.sh -- a tag target moving during a successful query invalidates facts even when every tag name stays the same.
mkdir "$w/tools"
ln -s "$(command -v git)" "$w/tools/realgit"
printf '%s\n' "$r" > "$w/tools/root"
tree=$(git -C "$r" -c core.fsmonitor= rev-parse 'HEAD^{tree}')
printf 'unrelated\n' | git -C "$r" -c core.fsmonitor= -c user.name=fixture -c user.email=fixture@example.invalid -c commit.gpgsign=false -c core.hooksPath=/dev/null commit-tree "$tree" > "$w/tools/other"
cat > "$w/tools/git" <<'GIT'
#!/bin/sh
set -eu
bin=$(CDPATH='' cd "$(dirname "$0")" && pwd -P)
for argument;do
 if [ "$argument" = --merged ] && [ ! -e "$bin/repointed" ];then
  source_root=$(cat "$bin/root");other=$(cat "$bin/other")
  "$bin/realgit" -C "$source_root" -c core.fsmonitor= -c core.hooksPath=/dev/null -c tag.gpgSign=false tag -f v8.8.4 "$other" >/dev/null
  : > "$bin/repointed"
 fi
done
exec "$bin/realgit" "$@"
GIT
chmod +x "$w/tools/git"
sh "$here/scripts/policy/snapshot.sh" --root "$r" --out "$w/race.snapshot"
rc=0;PATH="$w/tools:$PATH" sh "$S" --root "$r" --snapshot "$w/race.snapshot" --product widget --event push --local-release false --out "$w/race.facts" > "$w/out" 2> "$w/error" || rc=$?
[ "$rc" = 2 ] && [ ! -e "$w/race.facts" ] && [ -f "$w/tools/repointed" ] || { echo 'FAIL: moving tag target was accepted as stable version evidence';cat "$w/error";exit 1; }
# spec: scripts/policy/release-inputs.sh -- ambient graft configuration must not alter the metadata identity of a calculation run in the minimal Git environment.
git -C "$r" -c core.fsmonitor= config advice.graftFileDeprecated false
run 0 clean-environment push false
head=$(git -C "$r" -c core.fsmonitor= rev-parse HEAD)
other=$(cat "$w/tools/other")
printf '%s %s\n' "$head" "$other" > "$w/host-graft"
GIT_GRAFT_FILE="$w/host-graft" sh "$here/scripts/policy/snapshot.sh" --root "$r" --out "$w/ambient.snapshot"
cmp "$w/clean-environment.snapshot" "$w/ambient.snapshot" || { echo 'FAIL: graft fixture changed the source subject snapshot';exit 1; }
rc=0;GIT_GRAFT_FILE="$w/host-graft" sh "$S" --root "$r" --snapshot "$w/ambient.snapshot" --product widget --event push --local-release false --out "$w/ambient.facts" > "$w/out" 2> "$w/error" || rc=$?
[ "$rc" = 0 ] || { echo 'FAIL: irrelevant ambient graft prevented pure version resolution';cat "$w/error";exit 1; }
cmp "$w/clean-environment.facts" "$w/ambient.facts" || { echo 'FAIL: ambient graft changed hermetic version facts';exit 1; }
# spec: scripts/policy/release-inputs.sh -- a legacy helper's successful fallback cannot hide a failed Git read.
cp "$r/INGREDIENTS.md" "$w/before-error-declaration"
printf '# Ingredients\n\n## Versioning\n\n- port\n' > "$r/INGREDIENTS.md"
mkdir "$w/error-tools"
ln -s "$(command -v git)" "$w/error-tools/realgit"
cat > "$w/error-tools/git" <<'GIT'
#!/bin/sh
set -eu
bin=$(CDPATH='' cd "$(dirname "$0")" && pwd -P)
for argument;do
 if [ "$argument" = '8.8-mavericks.*' ];then : > "$bin/query-failed";exit 1;fi
done
exec "$bin/realgit" "$@"
GIT
chmod +x "$w/error-tools/git"
sh "$here/scripts/policy/snapshot.sh" --root "$r" --out "$w/git-error.snapshot"
rc=0;PATH="$w/error-tools:$PATH" sh "$S" --root "$r" --snapshot "$w/git-error.snapshot" --product widget --event push --local-release false --out "$w/git-error.facts" > "$w/out" 2> "$w/error" || rc=$?
[ "$rc" = 2 ] && [ ! -e "$w/git-error.facts" ] && [ -f "$w/error-tools/query-failed" ] || { echo 'FAIL: swallowed Git error yielded version facts';cat "$w/error";exit 1; }
grep 'suppressed a Git observation failure' "$w/error" >/dev/null || { echo 'FAIL: swallowed Git error was not diagnosed';cat "$w/error";exit 1; }
cp "$w/before-error-declaration" "$r/INGREDIENTS.md"
sed 's/- counter/- unsupported/' "$r/INGREDIENTS.md" > "$w/unknown"
cp "$w/unknown" "$r/INGREDIENTS.md"
run 2 unknown push false
printf '# Ingredients\n\n## Versioning\n\n- port\n' > "$r/INGREDIENTS.md"
rm "$r/UPSTREAM_VERSION"
printf '8.8\n' > "$w/outside-version"
ln -s "$w/outside-version" "$r/UPSTREAM_VERSION"
run 2 linked push false
rm "$r/UPSTREAM_VERSION"
printf '8.8\n' > "$r/UPSTREAM_VERSION"
printf '# Ingredients\n\n## Versioning\n\n- self-upstream-date\n' > "$r/INGREDIENTS.md"
run 0 own-date push false
version_is own-date self-upstream-date auto 20261012.1
printf '# Ingredients\n\n## Versioning\n\n- date-semver\n' > "$r/INGREDIENTS.md"
run 0 date-semver push false
version_is date-semver date-semver auto v0.0.20261012.1
# spec: scripts/self-upstream-version.sh -- the hermetic policy planner freezes the repackage workflow before it classifies the selected source history.
mkdir -p "$r/.github/workflows"
cat > "$r/.github/workflows/repackage-on-ingredient-bump.yml" <<'YAML'
on:
  push:
    paths: [pins.env]
jobs:
  repackage:
    uses: Mavergreen/shipyard/.github/workflows/repackage-on-ingredient-bump.yml@v1
    with:
      own-upstream-paths: pins.env:OWN_VERSION
YAML
printf 'OWN_VERSION=1.0\nLIB_VERSION=2\n' > "$r/pins.env"
git -C "$r" -c core.fsmonitor= add -- .github/workflows/repackage-on-ingredient-bump.yml pins.env
GIT_AUTHOR_DATE=2026-10-12T13:00:00Z GIT_COMMITTER_DATE=2026-10-12T13:00:00Z git -C "$r" -c user.name=fixture -c user.email=fixture@example.invalid -c commit.gpgsign=false -c core.fsmonitor= -c core.hooksPath=/dev/null commit -qm 'declare shared pin'
git -C "$r" -c tag.gpgSign=false tag v0.0.20261012.4
printf 'OWN_VERSION=1.0\nLIB_VERSION=3\n' > "$r/pins.env"
git -C "$r" -c core.fsmonitor= add -- pins.env
GIT_AUTHOR_DATE=2026-10-19T13:00:00Z GIT_COMMITTER_DATE=2026-10-19T13:00:00Z git -C "$r" -c user.name=fixture -c user.email=fixture@example.invalid -c commit.gpgsign=false -c core.fsmonitor= -c core.hooksPath=/dev/null commit -qm 'update shared pin'
run 0 date-semver-keyed push false
version_is date-semver-keyed date-semver auto v0.0.20261012.5
printf '# Ingredients\n\n## Versioning\n\n- semver\n' > "$r/INGREDIENTS.md"
mkdir -p "$r/release-notes/next"
printf 'minor\n' > "$r/release-notes/next/kind"
git -C "$r" -c core.fsmonitor= -c tag.gpgSign=false tag v1.2.3
run 0 semver push false
version_is semver semver auto v1.3.0
mkdir -p "$r/release-notes/widget/next"
printf 'major\n' > "$r/release-notes/widget/next/kind"
run 0 product-semver push false
version_is product-semver semver auto v2.0.0
# spec: scripts/policy/release-inputs.sh -- ignored active kind inputs cannot disappear into the default patch step.
rm "$r/release-notes/widget/next/kind"
rmdir "$r/release-notes/widget/next" "$r/release-notes/widget"
printf '\nrelease-notes/next/kind\n' >> "$r/.gitignore"
run 2 ignored-kind push false
printf 'PASS: policy-release-inputs\n'
