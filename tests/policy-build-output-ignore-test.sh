#!/bin/sh
# platform: host-agnostic
# spec: scripts/policy/rules/build-outputs.sh -- ignore the checkout-relative CMake destinations actually written by tracked source.
set -eu
here=$(CDPATH='' cd "$(dirname "$0")/.." && pwd -P)
. "$here/tests/lib/policy_fixture.sh"
w=$(mktemp -d "${TMPDIR:-/tmp}/policy-build-output-ignore.XXXXXX");trap 'rm -rf "$w"' EXIT
policy_fixture "$w/product";r=$w/product
mkdir -p "$r/.github/workflows" "$r/build" "$r/scripts"
printf '/CMakeUserPresets.json\n' >> "$r/.gitignore"
cat > "$r/.github/workflows/ci.yml" <<'YAML'
on: workflow_dispatch
jobs:
  package:
    runs-on: ubuntu-latest
    steps:
      - name: example cmake -B narrative
        run: |
          echo 'cmake -B printed'
          cmake -E echo -B shown
          cmake -S . -B "build/folder with spaces"
YAML
cat > "$r/scripts/stage.sh" <<'SCRIPT'
#!/bin/sh
# platform: host-agnostic
shipyard-cmake -S . -B redundant \
  -Bbuild/staged
SCRIPT
cat > "$r/CMakePresets.json" <<'JSON'
{"version":6,"configurePresets":[{"name":"local","binaryDir":"${sourceDir}/preset-build"}]}
JSON
printf 'folder with spaces/\nstaged/\n' > "$r/build/.gitignore"
run() {
 want=$1;name=$2;subject=$3
 git -C "$r" add -A
 rc=0;sh "$here/scripts/policy-check.sh" --root "$r" --kind product --format records > "$w/report" 2> "$w/err" || rc=$?
 if [ "$rc" != 1 ];then
  awk -F '\t' '$1=="result" && ($2=="build-output-ignored" || $3~/^(fail|blocked)$/)' "$w/report"
  cat "$w/err";echo "FAIL: $name must reject the in-tree builds, exit was $rc";exit 1
 fi
 awk -F '\t' -v subject="$subject" -v want="$want" '
  $1=="result" && $2=="build-output-ignored" {results++}
  $1=="result" && $2=="build-output-ignored" && $4==subject && $3==(want?"fail":"pass") {n++}
  $1=="result" && $2=="build-outside-source" && $3=="fail" {outside++}
  END{exit n!=1 || results!=3 || outside!=3}
 ' "$w/report"
}
run 1 omitted-preset-directory preset-build
printf '/preset-build/\n' >> "$r/.gitignore"
run 0 tracked-ignore-rules 'build/folder with spaces'
printf '!staged/\n' >> "$r/build/.gitignore"
run 1 negated-build-directory build/staged
git -C "$r" rm -qf .github/workflows/ci.yml scripts/stage.sh CMakePresets.json
ln -s "$w/elsewhere" "$r/build-x86_64"
sh "$here/scripts/policy/snapshot.sh" --root "$r" --out "$w/link-snapshot"
sh "$here/scripts/policy/rules/build-outputs.sh" build-outside-source --root "$r" --snapshot "$w/link-snapshot" > "$w/link-report"
awk -F '\t' '$1=="result" && $2=="build-outside-source" && $3=="fail" && $4=="build-x86_64" {found=1} END{exit !found}' "$w/link-report"
rm "$r/build-x86_64"
mkdir -p "$r/scripts"
cat > "$r/scripts/stage.sh" <<'SCRIPT'
#!/bin/sh
# platform: host-agnostic
cd "$RUNNER_TEMP" && shipyard-cmake -S "$GITHUB_WORKSPACE" -B independent
SCRIPT
git -C "$r" add scripts/stage.sh
sh "$here/scripts/policy/snapshot.sh" --root "$r" --out "$w/cwd-snapshot"
sh "$here/scripts/policy/rules/build-outputs.sh" build-outside-source --root "$r" --snapshot "$w/cwd-snapshot" > "$w/cwd-report"
awk -F '\t' '$1=="result" && $2=="build-outside-source" && $3=="not-applicable" {found=1} END{exit !found}' "$w/cwd-report"
# spec: scripts/policy/rules/build-outputs.sh -- candidates alone cannot supply build-output destinations.
scope_repo=$w/source-scope
policy_fixture "$scope_repo"
mkdir -p "$scope_repo/.github/workflows"
cat > "$scope_repo/.github/workflows/troubleshooting.yml" <<'YML'
on: workflow_dispatch
jobs:
  trial:
    runs-on: ubuntu-latest
    steps:
      - run: shipyard-cmake -S . -B build/workflow-witness
YML
cat > "$scope_repo/CMakePresets.json" <<'JSON'
{"version":6,"configurePresets":[{"name":"scratch","binaryDir":"${sourceDir}/preset-witness"}]}
JSON
scope_result() {
 sh "$here/scripts/policy/snapshot.sh" --root "$scope_repo" --out "$w/scope-$1.snapshot"
 sh "$here/scripts/policy/rules/build-outputs.sh" build-output-ignored --root "$scope_repo" \
   --snapshot "$w/scope-$1.snapshot" > "$w/scope-$1.report"
}
scope_result candidates
awk -F '\t' '$1=="result" {n++;if($2!="build-output-ignored" || $3!="not-applicable")bad=1} END{exit n!=1 || bad}' "$w/scope-candidates.report"
git -C "$scope_repo" add .github/workflows/troubleshooting.yml CMakePresets.json
scope_result staged
awk -F '\t' '$1=="result" {n++;if($2=="build-output-ignored" && $3=="fail"){seen[$4]++}} END{exit n!=2 || seen["build/workflow-witness"]!=1 || seen["preset-witness"]!=1}' "$w/scope-staged.report"
# spec: scripts/policy/build-output-reader.sh -- join a literal successful cd to the typed workflow working directory.
cwd_repo=$w/direct-cwd
policy_fixture "$cwd_repo"
mkdir -p "$cwd_repo/.github/workflows"
printf '/out/\n/stage/out/\n' >> "$cwd_repo/.gitignore"
printf '#!/bin/sh\ncd build && shipyard-cmake -S .. -B out\n' > "$cwd_repo/configure.sh"
cat > "$cwd_repo/.github/workflows/build-directory.yml" <<'YML'
on: workflow_dispatch
jobs:
  configure:
    runs-on: ubuntu-latest
    steps:
      - working-directory: stage
        run: cd 'nested dir' && shipyard-cmake -S ../.. -B out
YML
git -C "$cwd_repo" add .gitignore .github/workflows/build-directory.yml configure.sh
cwd_result() {
  sh "$here/scripts/policy/snapshot.sh" --root "$cwd_repo" --out "$w/direct-cwd-$1.snapshot"
  for rule in build-output-ignored build-outside-source;do
    sh "$here/scripts/policy/rules/build-outputs.sh" "$rule" --root "$cwd_repo" \
      --snapshot "$w/direct-cwd-$1.snapshot" > "$w/direct-cwd-$1-$rule.report"
  done
}
cwd_result exact
for rule in build-output-ignored build-outside-source;do
  awk -F '\t' '$1=="result" {n++;if($3=="fail"){seen[$4]++}} END{exit n!=2 || seen["build/out"]!=1 || seen["stage/nested dir/out"]!=1}' \
    "$w/direct-cwd-exact-$rule.report" || { echo "FAIL: $rule must name the literal resolved destinations";exit 1; }
done
git -C "$cwd_repo" rm -qf .github/workflows/build-directory.yml
printf '#!/bin/sh\ncd build; shipyard-cmake -S .. -B out\n' > "$cwd_repo/configure.sh"
cwd_result ambiguous
awk -F '\t' '$1=="result" {n++;if($3!="pass" || $4!="out")bad=1} END{exit n!=1 || bad}' "$w/direct-cwd-ambiguous-build-output-ignored.report"
awk -F '\t' '$1=="result" {n++;if($3!="not-applicable")bad=1} END{exit n!=1 || bad}' "$w/direct-cwd-ambiguous-build-outside-source.report"
printf 'PASS: policy-build-output-ignore\n'
