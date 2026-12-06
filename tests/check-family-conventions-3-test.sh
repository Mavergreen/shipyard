#!/bin/sh
# platform: host-agnostic
set -eu
here="$(cd "$(dirname "$0")" && pwd)"
. "$here/lib/conventions_fixture.sh"

# spec: SKILL.md "Conformance deviations" -- the same declared-exception shape
#       check-artifact-conformance.sh already uses, reused here for a swept repo that still wants
#       ONE stated exception rather than fixing the comment.
mkrepo "$work/cm4"
mkdir -p "$work/cm4/scripts"
printf '#!/bin/sh\n# an untagged comment\nexit 0\n' > "$work/cm4/scripts/x.sh"
printf 'platform\nspec\n' > "$work/cm4/comment-reasons"
printf '# Build ingredients\n\n## Versioning\n\n- port\n\n## Conformance deviations\n\n- comments: vendored verbatim from upstream, reformatting it would defeat the point of a byte-for-byte mirror\n' \
  > "$work/cm4/INGREDIENTS.md"
(cd "$work/cm4" && git add -A) >/dev/null 2>&1 || exit 1
(cd "$work/cm4" && sh "$S" >/dev/null) || { echo "FAIL: a declared deviation with a reason should pass"; exit 1; }

printf '%s\n' '- comments: another reason to skip the same check' >> "$work/cm4/INGREDIENTS.md"
if out="$(cd "$work/cm4" && sh "$S" 2>&1)"; then
  echo "FAIL: two repository-wide comment deviations were accepted: $out"
  exit 1
fi
printf '%s\n' "$out" | grep -q 'one repo-wide comments deviation'
if printf '%s\n' "$out" | grep -q 'DECLARED DEVIATION'; then
  echo "FAIL: a duplicate comment deviation was announced as accepted: $out"
  exit 1
fi

mkrepo "$work/cm5"
mkdir -p "$work/cm5/scripts"
printf '#!/bin/sh\n# an untagged comment\nexit 0\n' > "$work/cm5/scripts/x.sh"
printf 'platform\nspec\n' > "$work/cm5/comment-reasons"
printf '# Build ingredients\n\n## Versioning\n\n- port\n\n## Conformance deviations\n\n- comments:vendor/* upstream code, not ours to sweep\n' \
  > "$work/cm5/INGREDIENTS.md"
(cd "$work/cm5" && git add -A) >/dev/null 2>&1 || exit 1
if out="$(cd "$work/cm5" && sh "$S" 2>&1)"; then echo "FAIL: a scoped comments deviation was honoured -- the glob was swallowed as part of the reason and comment checking went off REPO-WIDE, which is exactly the drift nobody would ever notice: $out"; exit 1; fi
printf '%s\n' "$out" | grep -q 'repo-wide' \
  || { echo "FAIL: the rejection must say check 15's deviation is repo-wide, or the author just retries the same glob: $out"; exit 1; }
printf '%s\n' "$out" | grep -q -- '- comments: <reason>' \
  || { echo "FAIL: the rejection must name what to write instead: $out"; exit 1; }
printf '%s\n' "$out" | grep -q 'DECLARED DEVIATION' \
  && { echo "FAIL: a scoped deviation must not also be announced as accepted: $out"; exit 1; }

sed 's|comments:vendor/[*] upstream|comments:*: upstream|' "$work/cm5/INGREDIENTS.md" > "$work/cm5/ingredients-new"
mv "$work/cm5/ingredients-new" "$work/cm5/INGREDIENTS.md"
if out="$(cd "$work/cm5" && sh "$S" 2>&1)"; then
  echo "FAIL: a literal wildcard was accepted as an unscoped comments deviation: $out"
  exit 1
fi
printf '%s\n' "$out" | grep -q 'one repo-wide comments deviation'
if printf '%s\n' "$out" | grep -q 'DECLARED DEVIATION'; then
  echo "FAIL: a wildcard comment deviation was announced as accepted: $out"
  exit 1
fi

mkrepo "$work/cm6"
mkdir -p "$work/cm6/scripts"
printf '#!/bin/sh\n# an untagged comment\nexit 0\n' > "$work/cm6/scripts/x.sh"
printf 'platform\nspec\n' > "$work/cm6/comment-reasons"
printf '# Build ingredients\n\n## Versioning\n\n- port\n\n## Conformance deviations\n\n- comments :vendor/* upstream code, not ours to sweep\n' \
  > "$work/cm6/INGREDIENTS.md"
(cd "$work/cm6" && git add -A) >/dev/null 2>&1 || exit 1
if out="$(cd "$work/cm6" && sh "$S" 2>&1)"; then echo "FAIL: a scoped comments deviation with a space before the colon was honoured -- the parser that accepts the deviation line tolerates that space, and the rejection must too: $out"; exit 1; fi
printf '%s\n' "$out" | grep -q 'repo-wide' \
  || { echo "FAIL: the rejection must say check 15's deviation is repo-wide, or the author just retries the same glob: $out"; exit 1; }
printf '%s\n' "$out" | grep -q 'DECLARED DEVIATION' \
  && { echo "FAIL: a scoped deviation must not also be announced as accepted: $out"; exit 1; }

# spec: tests/check-comments-test.sh -- the ordinary gate must not skip a tracked Unicode comment path.
mkrepo "$work/cm-utf8"
utf_repo=$work/cm-utf8
utf_file=$(printf 'caf\303\251.yml')
printf 'platform\nspec\n' > "$utf_repo/comment-reasons"
printf 'key: fixture\n# untagged Unicode-path comment\n' > "$utf_repo/$utf_file"
git -C "$utf_repo" config core.quotePath true
git -C "$utf_repo" config core.precomposeunicode false
git -C "$utf_repo" add -A
if out=$(cd "$utf_repo" && sh "$S" 2>&1);then
  echo 'FAIL check 15: a tracked Unicode path with an untagged comment should fail'
  exit 1
fi
printf '%s\n' "$out" | grep -qF '# untagged Unicode-path comment'
printf '%s\n' "$out" | grep -qF 'a comment cites no reason'
printf 'key: fixture\n# spec: tests/check-comments-test.sh\n' > "$utf_repo/$utf_file"
(cd "$utf_repo" && sh "$S" >/dev/null) ||
  { echo 'FAIL check 15: a cited comment on the same tracked Unicode path should pass';exit 1; }

# spec: SKILL.md "Family conventions" check 16 -- nothing tracked reads the CMake user package
#       registry, because nothing writes it any more.
mkrepo "$work/r16"; printf '#!/bin/sh\ncat "$HOME/.cmake/packages/MavericksShipyard/"*\n' > "$work/r16/build/x.sh"
(cd "$work/r16" && git add -A) >/dev/null 2>&1 || exit 1
if (cd "$work/r16" && sh "$S" >/dev/null 2>&1); then echo "FAIL 16: a registry read should fail"; exit 1; fi
(cd "$work/r16" && sh "$S" 2>&1 | grep -q 'user package registry') || { echo "FAIL 16: should name the registry"; exit 1; }
printf '\n- registry-read:build/x.sh: a shim that leaves with the flag day\n' >> "$work/r16/INGREDIENTS.md"
(cd "$work/r16" && sh "$S" >/dev/null) || { echo "FAIL 16: a declared registry-read deviation should pass"; exit 1; }

mkrepo "$work/r16space"
printf '#!/bin/sh\ncat "$HOME/.cmake/packages/MavericksShipyard/"*\n' > "$work/r16space/build/old helper.sh"
(cd "$work/r16space" && git add -A) >/dev/null 2>&1 || exit 1
if out="$(cd "$work/r16space" && sh "$S" 2>&1)";then
  echo 'FAIL 16: a registry read in a tracked path with spaces should fail';exit 1
fi
printf '%s\n' "$out" | grep -qF 'build/old helper.sh reads the CMake user package registry'
printf '\n- registry-read:build/old*: a shim that leaves with the flag day\n' >> "$work/r16space/INGREDIENTS.md"
(cd "$work/r16space" && sh "$S" >/dev/null) || { echo "FAIL 16: the matching registry-read deviation should pass for a path with spaces";exit 1; }

# spec: scripts/policy/cmake-user-registry.sh -- the bounded shell reader joins adjacent literals
#       in one path operand while leaving separate words and a wholly computed path unresolved.
mkrepo "$work/r16words"
cat > "$work/r16words/build/read.sh" <<'SH'
#!/bin/sh
cat "$HOME/.cmake/" 'packages/MavericksShipyard'
cat "$selected"/pack'ages'
cat "$selected/.cmake/"'packages/MavericksShipyard'
printf '%s' "$HOME/.cmake/"'packages/MavericksShipyard'
SH
(cd "$work/r16words" && git add -A) || exit 1
(cd "$work/r16words" && sh "$S" >/dev/null) || { echo 'FAIL 16: unrelated or unresolved words should pass';exit 1; }
cat >> "$work/r16words/build/read.sh" <<'SH'
cat "$HOME/.cmake/"'packages/MavericksShipyard'
SH
if out="$(cd "$work/r16words" && sh "$S" 2>&1)";then
  echo 'FAIL 16: adjacent literals in a registry read should fail';exit 1
fi
printf '%s\n' "$out" | grep -qF 'build/read.sh reads the CMake user package registry'
printf '\n- registry-read:build/read.sh: an exact temporary exception\n' >> "$work/r16words/INGREDIENTS.md"
(cd "$work/r16words" && sh "$S" >/dev/null) || { echo 'FAIL 16: the exact scoped deviation should still pass';exit 1; }

# spec: tests/shipyard-release-workflow-test.sh -- a test asserting the registry is GONE has to be
#       able to name it, so check 16 reads what a repo SHIPS and not what it asserts about itself.
mkrepo "$work/r16ok"
printf '#!/bin/sh\ngrep -q "cmake/packages" out && { echo "the registry came back"; exit 1; }\n' \
  > "$work/r16ok/tests/registry-gone-test.sh"
printf '#!/bin/sh\n# We used to read "$HOME/.cmake/packages/MavericksShipyard"; msc.sh replaced it.\nexit 0\n' \
  > "$work/r16ok/build/history.sh"
(cd "$work/r16ok" && git add -A) >/dev/null 2>&1 || exit 1
(cd "$work/r16ok" && sh "$S" >/dev/null) || { echo "FAIL 16: a test asserting the registry is gone, and a comment about it, should pass"; exit 1; }

# spec: SKILL.md "Family conventions" check 17 -- a product's msc.sh is shipyard's canonical
#       template, byte for byte.
mkrepo "$work/m17"; cp "$here/../scripts/templates/msc.sh" "$work/m17/build/msc.sh"
(cd "$work/m17" && git add -A) >/dev/null 2>&1 || exit 1
(cd "$work/m17" && sh "$S" >/dev/null) || { echo "FAIL 17: the canonical msc.sh should pass"; exit 1; }
echo '# a local tweak' >> "$work/m17/build/msc.sh"
if (cd "$work/m17" && sh "$S" >/dev/null 2>&1); then echo "FAIL 17: a drifted msc.sh should fail"; exit 1; fi
(cd "$work/m17" && sh "$S" 2>&1 | grep -q 'canonical msc.sh') || { echo "FAIL 17: should name the canonical msc.sh"; exit 1; }
(cd "$work/m17" && sh "$S" 2>&1 | grep -q 'a local tweak') || { echo "FAIL 17: should show the first difference"; exit 1; }
printf '\n- msc-template:build/msc.sh: exercising the deviation path\n' >> "$work/m17/INGREDIENTS.md"
(cd "$work/m17" && sh "$S" >/dev/null) || { echo "FAIL 17: a declared msc-template deviation should pass"; exit 1; }

# spec: SKILL.md "Family conventions" check 17 -- only TRACKED copies count, the rule 7c/7d already
#       apply: an untracked build/msc.sh in a worktree is not what the repo ships, and failing on it
#       would make the gate unrunnable for the person mid-way through fixing it.
mkrepo "$work/m17u"
printf '# a drifted scratch copy nobody committed\n' > "$work/m17u/build/msc.sh"
(cd "$work/m17u" && sh "$S" >/dev/null) || { echo "FAIL 17: an UNTRACKED msc.sh must not fail the gate"; exit 1; }
(cd "$work/m17u" && git add -A) >/dev/null 2>&1 || exit 1
if (cd "$work/m17u" && sh "$S" >/dev/null 2>&1); then echo "FAIL 17: ...but once committed it counts"; exit 1; fi

# platform: `cmp -s` against a nonexistent file is "different", so a template that MOVED would redden
#           all fifteen repos at once with the real cause nowhere in the message. A missing template
#           must name itself instead.
mkrepo "$work/m17t"; cp "$here/../scripts/templates/msc.sh" "$work/m17t/build/msc.sh"
(cd "$work/m17t" && git add -A) >/dev/null 2>&1 || exit 1
fake="$work/fakeshipyard"; mkdir -p "$fake"
for g in "$here"/../scripts/*.sh; do cp "$g" "$fake/"; done
mkdir -p "$fake/templates"   # ...but no msc.sh in it
out="$(cd "$work/m17t" && sh "$fake/check-family-conventions.sh" 2>&1 || true)"
printf '%s\n' "$out" | grep -q 'canonical msc.sh at' \
  || { echo "FAIL 17: a missing template must name the template, not the repo: $out"; exit 1; }
printf '%s\n' "$out" | grep -q 'is not shipyard' \
  && { echo "FAIL 17: a missing template must NOT be reported as the repo's msc.sh being wrong"; exit 1; }

# spec: SKILL.md "Family conventions" check 18 -- configure, test and package with
#       shipyard-cmake/ctest/cpack, in workflows and in committed build scripts.
mkrepo "$work/p18"; printf '      - run: cmake -S . -B "$RUNNER_TEMP/b"\n' >> "$work/p18/.github/workflows/release.yml"
(cd "$work/p18" && git add -A) >/dev/null 2>&1 || exit 1
if (cd "$work/p18" && sh "$S" >/dev/null 2>&1); then echo "FAIL 18: plain cmake in a workflow should fail"; exit 1; fi
(cd "$work/p18" && sh "$S" 2>&1 | grep -q 'shipyard-cmake') || { echo "FAIL 18: should say shipyard-cmake"; exit 1; }
mkrepo "$work/p18b"; printf '#!/bin/sh\ncd x && ctest --test-dir b\n' > "$work/p18b/build/t.sh"
(cd "$work/p18b" && git add -A) >/dev/null 2>&1 || exit 1
if (cd "$work/p18b" && sh "$S" >/dev/null 2>&1); then echo "FAIL 18: plain ctest in a build script should fail"; exit 1; fi
mkrepo "$work/p18ok"; printf '      - run: shipyard-cmake -S . -B "$RUNNER_TEMP/b"   # not plain cmake\n' >> "$work/p18ok/.github/workflows/release.yml"
printf '#!/bin/sh\n# cmake -S would be wrong here, but this is a comment\n' > "$work/p18ok/build/c.sh"
(cd "$work/p18ok" && git add -A) >/dev/null 2>&1 || exit 1
(cd "$work/p18ok" && sh "$S" >/dev/null) || { echo "FAIL 18: shipyard-cmake and comments should pass"; exit 1; }
printf '\n- shipyard-cmake-only:build/t.sh: exercising the deviation path\n' >> "$work/p18b/INGREDIENTS.md"
(cd "$work/p18b" && sh "$S" >/dev/null) || { echo "FAIL 18: a declared shipyard-cmake-only deviation should pass"; exit 1; }

# spec: scripts/check-family-conventions.sh check 18 -- use the tracked path as written in the source scan.
mkrepo "$work/p18utf8"
launcher_repo=$work/p18utf8
git -C "$launcher_repo" config core.quotePath true
git -C "$launcher_repo" config core.precomposeunicode false
launcher_path=$(printf 'build/caf\303\251.sh')
printf '#!/bin/sh\nshipyard-cmake --version\n' > "$launcher_repo/$launcher_path"
git -C "$launcher_repo" add -A
launcher_index_path=$(git -C "$launcher_repo" -c core.quotePath=false ls-files -- 'build/caf*.sh')
test -n "$launcher_index_path"
if ! out=$(cd "$launcher_repo" && sh "$S" 2>&1);then
  printf 'FAIL check 18: a launcher on a tracked Unicode path should pass\n%s\n' "$out"
  exit 1
fi
printf '#!/bin/sh\nctest --version\n' > "$launcher_repo/$launcher_path"
if out=$(cd "$launcher_repo" && sh "$S" 2>&1);then
  echo 'FAIL check 18: a plain launcher command on a tracked Unicode path should fail'
  exit 1
fi
printf '%s\n' "$out" | grep -qF "$launcher_index_path runs plain cmake/ctest/cpack" ||
  { printf '%s\n' "$out";exit 1; }
printf '\n- shipyard-cmake-only:%s: exercise an exact scoped launcher deviation\n' "$launcher_index_path" >> "$launcher_repo/INGREDIENTS.md"
launcher_test_path=$(printf 'tests/caf\303\251.sh')
printf '#!/bin/sh\nctest --version\n' > "$launcher_repo/$launcher_test_path"
git -C "$launcher_repo" add -A
if ! out=$(cd "$launcher_repo" && sh "$S" 2>&1);then
  printf 'FAIL check 18: a scoped deviation and a test-only command should pass\n%s\n' "$out"
  exit 1
fi
printf '#!/bin/sh\nexit 0\n' > "$launcher_repo/build/has\"quote.sh"
git -C "$launcher_repo" add -A
if out=$(cd "$launcher_repo" && sh "$S" 2>&1);then
  echo 'FAIL check 18: a still-quoted tracked shell path should fail'
  exit 1
fi
printf '%s\n' "$out" | grep -qF 'check 18 cannot inspect a quoted tracked shell path'

# spec: SKILL.md "Check 18" -- the shapes a whole-org survey turned up that are NOT an invocation.
#       Each was a false positive on a first draft and would have put a compliant repo on the
#       migration queue: CMake language in a probe heredoc; a prose word in a message, variable, URL
#       or path; a longer identifier (cmake_policy, ctest_start); an assignment or a --flag value;
#       and `(cmake --build <dir>)` inside an error message -- the survey's real catch, the only hit
#       in container-tools, openssh and swift-runtime, three compliant files each telling a human
#       what to run, flagged because the first draft read a bare `(` as command position.
mkrepo "$work/p18ok2"
cat > "$work/p18ok2/build/shapes.sh" <<'SH'
#!/bin/sh
printf '%s\n' 'cmake_minimum_required(VERSION 3.16)' 'project(p NONE)' > "$d/CMakeLists.txt"
echo "install any cmake, then re-run"
url=https://cmake.org/files/v4.4/cmake-4.4.3.tar.gz
CMAKE_BIN=shipyard-cmake
"$CMAKE_BIN" -S . -B b
test -x /usr/local/bin/shipyard-ctest || echo "no ctest here"
[ -f "$A" ] || { echo "build the shim first (cmake --build <dir>); need $A"; exit 2; }
[ -d "$UPD_APP" ] || { echo "FATAL: updater not built at $UPD_APP (cmake --build build/updater)" >&2; exit 1; }
[ -d "$SH" ] || { echo "shipyard not found"; echo "       install it (cmake --install) or set SHIPYARD_SCRIPTS." >&2; exit 4; }
SH
(cd "$work/p18ok2" && git add -A) >/dev/null 2>&1 || exit 1
(cd "$work/p18ok2" && sh "$S" >/dev/null) || {
  echo "FAIL 18: non-invocation shapes should pass:"; (cd "$work/p18ok2" && sh "$S" 2>&1 | grep 'plain cmake') || exit 1; exit 1; }

# spec: SKILL.md "Check 18" -- the tightening must not go so far that a real call hides behind a
#       paren: a command substitution IS a call, and a subshell announces itself with the `&&` after
#       the cd. The -B is out of tree so check 7d does not additionally demand a .gitignore for it,
#       here or in THIS file, itself a tracked *.sh that 7d sweeps.
for shape in 'v="$(cmake --version | head -1)"' '(cd sub && cmake -S . -B /tmp/b)'; do
  mkrepo "$work/p18bad"
  printf '#!/bin/sh\n%s\n' "$shape" > "$work/p18bad/build/call.sh"
  (cd "$work/p18bad" && git add -A) >/dev/null 2>&1 || exit 1
  if (cd "$work/p18bad" && sh "$S" >/dev/null 2>&1); then
    echo "FAIL 18: a real call should still fail: $shape"; exit 1
  fi
  rm -rf "$work/p18bad"
done

# spec: SKILL.md "Check 18" -- indentation is not command position: a tab-indented call is still a
#       call, and a tab-indented comment is still a comment. Pinned so the single-pass line filter
#       cannot drift from reading `^[[:space:]]*` the way the shell-per-line filter did.
mkrepo "$work/p18tab"
printf '#!/bin/sh\nif true; then\n\tcmake -S . -B b\nfi\n' > "$work/p18tab/build/x.sh"
(cd "$work/p18tab" && git add -A) >/dev/null 2>&1 || exit 1
if (cd "$work/p18tab" && sh "$S" >/dev/null 2>&1); then echo "FAIL 18: a tab-indented call should fail"; exit 1; fi
(cd "$work/p18tab" && sh "$S" 2>&1 | grep -q 'build/x.sh runs plain cmake') \
  || { echo "FAIL 18: a tab-indented call should be named as build/x.sh"; exit 1; }
mkrepo "$work/p18tabc"
printf '#!/bin/sh\n\t# cmake -S . -B b\nexit 0\n' > "$work/p18tabc/build/x.sh"
(cd "$work/p18tabc" && git add -A) >/dev/null 2>&1 || exit 1
(cd "$work/p18tabc" && sh "$S" >/dev/null) || { echo "FAIL 18: a tab-indented comment should pass"; exit 1; }

# spec: scripts/check-family-conventions.sh -- distinguish executable commands from
#       references in tracked shell source while preserving the workflow runner boundary.
lim18() {
  if (cd "$1" && sh "$S" >/dev/null 2>&1); then
    echo "FAIL 18: $2 must fail the ordinary launcher gate"; exit 1; fi
  (cd "$1" && sh "$S" 2>&1 | grep -q 'runs plain cmake/ctest/cpack') \
    || { echo "FAIL 18: $2 failed, but not on check 18 -- the assertion is not testing what it says"; exit 1; }
}

mkrepo "$work/p18lim"
cat > "$work/p18lim/build/prose.sh" <<'SH'
#!/bin/sh
echo "to rebuild: cmake -S . -B /tmp/b; cmake --build /tmp/b"
SH
(cd "$work/p18lim" && git add -A) >/dev/null 2>&1 || exit 1
(cd "$work/p18lim" && sh "$S" >/dev/null) || {
  echo "FAIL 18: a quoted message separated by ';' should pass"; exit 1; }

mkrepo "$work/p18lim2"
cat > "$work/p18lim2/build/prose.sh" <<'SH'
#!/bin/sh
echo "or: shipyard-cmake -S . -B /tmp/b && cmake --build /tmp/b"
SH
(cd "$work/p18lim2" && git add -A) >/dev/null 2>&1 || exit 1
(cd "$work/p18lim2" && sh "$S" >/dev/null) || {
  echo "FAIL 18: a quoted message separated by '&&' should pass"; exit 1; }

mkrepo "$work/p18lim3"
printf '#!/bin/sh\nprintf %s\n' "'try \`cmake --version\` first\\n'" > "$work/p18lim3/build/prose.sh"
(cd "$work/p18lim3" && git add -A) >/dev/null 2>&1 || exit 1
(cd "$work/p18lim3" && sh "$S" >/dev/null) || {
  echo "FAIL 18: a backtick-quoted command in prose should pass"; exit 1; }

mkrepo "$work/p18lim4"
cat > "$work/p18lim4/build/prose.sh" <<'SH'
#!/bin/sh
usage() { cat <<EOF
  cmake -S . -B build
  cmake --build build
EOF
}
SH
(cd "$work/p18lim4" && git add -A) >/dev/null 2>&1 || exit 1
(cd "$work/p18lim4" && sh "$S" >/dev/null) || {
  echo "FAIL 18: a usage() heredoc listing commands should pass"; exit 1; }

# spec: scripts/policy/explain/launcher-only.md -- literal command paths, subshells
#       and recognized executable prefixes use the same parser as strict checkout.
for shape in '(cmake -S . -B /tmp/xyz) || exit 1' '/usr/local/bin/cmake -S . -B /tmp/b' \
  'sudo cmake --install /tmp/b' 'env FOO=1 cmake -S . -B /tmp/b' \
  'command cmake -S . -B /tmp/b' 'xcrun cmake -S . -B /tmp/b' 'time cmake -S . -B /tmp/b'; do
  mkrepo "$work/p18nested"
  printf '#!/bin/sh\n%s\n' "$shape" > "$work/p18nested/build/hidden.sh"
  (cd "$work/p18nested" && git add -A) >/dev/null 2>&1 || exit 1
  lim18 "$work/p18nested" "$shape"
  rm -rf "$work/p18nested"
done
mkrepo "$work/p18unknown"
printf '#!/bin/sh\n%s\n' '"$CMAKE" -S . -B /tmp/b' > "$work/p18unknown/build/hidden.sh"
(cd "$work/p18unknown" && git add -A) >/dev/null 2>&1 || exit 1
(cd "$work/p18unknown" && sh "$S" >/dev/null) || {
  echo "FAIL 18: a variable-selected executable has no literal command to check"; exit 1; }

# spec: scripts/policy/workflow/launcher-runs.awk -- ordinary workflow commands use
#       the bound effective interpreter. Opaque interpreter commands retain the legacy check.
launcher_workflow() {
  name=$1
  shell=$2
  body=$3
  expected=$4
  mkrepo "$work/$name"
  printf 'name: CI\njobs:\n  build:\n    runs-on: macos-26\n    steps:\n      - shell: %s\n        run: |\n          %s\n' \
    "$shell" "$body" > "$work/$name/.github/workflows/ci.yml"
  git -C "$work/$name" add -A
  rc=0
  (cd "$work/$name" && sh "$S") > "$work/$name.log" 2>&1 || rc=$?
  found=no
  if grep -Fq '.github/workflows/ci.yml runs plain cmake/ctest/cpack' "$work/$name.log"; then
    found=yes
  fi
  if [ "$found" != "$expected" ] || [ "$rc" -gt 1 ]; then
    echo "FAIL 18: expected workflow launcher finding $expected for $name"
    cat "$work/$name.log"
    exit 1
  fi
}
launcher_workflow p18workflowpath bash '/usr/local/bin/cmake --version' yes
launcher_workflow p18workflowprefix bash 'command ctest --output-on-failure' yes
launcher_workflow p18workflowhelp sh "printf '%s\\n' 'for help use; cmake --help'" no
launcher_workflow p18workflowpython python 'cmake --help' no
launcher_workflow p18workflowunknown 'custom {0}' 'cmake --help' yes

# platform: a step's `run:` is not necessarily a STRING -- YAML reads an unquoted `run: true` as a
#           bool, and `(st.get("run") or "").splitlines()` then dies on it, taking the whole gate
#           down with a traceback against a repo whose only sin is an odd-looking step.
mkrepo "$work/p18yaml"
printf '      - run: true\n      - run: 42\n' >> "$work/p18yaml/.github/workflows/release.yml"
(cd "$work/p18yaml" && git add -A) >/dev/null 2>&1 || exit 1
out="$(cd "$work/p18yaml" && sh "$S" 2>&1 || true)"
printf '%s\n' "$out" | grep -qi 'Traceback' && { echo "FAIL 18: a non-string run: must not crash the gate: $out"; exit 1; }
(cd "$work/p18yaml" && sh "$S" >/dev/null) || { echo "FAIL 18: a non-string run: should simply be skipped: $out"; exit 1; }

# platform: off macOS shipyard-cmake runs the host's own cmake, so a job that demonstrably runs
#           off macOS must be allowed plain cmake -- requiring it there broke container-tools'
#           ubuntu jobs twice, most recently during the 2026-09-16 cutover. The macOS case must
#           still fail, or the skip would have switched check 18 off altogether.
mkrepo "$work/p18linux"
printf 'name: CI\njobs:\n  iso:\n    runs-on: ubuntu-latest\n    steps:\n      - run: cmake --preset iso\n' \
  > "$work/p18linux/.github/workflows/ci.yml"
(cd "$work/p18linux" && git add -A) >/dev/null 2>&1 || exit 1
(cd "$work/p18linux" && sh "$S" >/dev/null 2>&1) \
  || { echo "FAIL 18: a ubuntu-latest job using plain cmake must be allowed"; exit 1; }

mkrepo "$work/p18mac"
printf 'name: CI\njobs:\n  build:\n    runs-on: macos-26\n    steps:\n      - run: cmake --preset cross\n' \
  > "$work/p18mac/.github/workflows/ci.yml"
(cd "$work/p18mac" && git add -A) >/dev/null 2>&1 || exit 1
lim18 "$work/p18mac" "a macos-26 job using plain cmake"

mkrepo "$work/p18expr"
printf 'name: CI\njobs:\n  build:\n    runs-on: ${{ matrix.os }}\n    steps:\n      - run: cmake --preset cross\n' \
  > "$work/p18expr/.github/workflows/ci.yml"
(cd "$work/p18expr" && git add -A) >/dev/null 2>&1 || exit 1
lim18 "$work/p18expr" "an unresolvable runs-on expression (checked, not skipped)"

# spec: scripts/policy/workflow/launcher-runs.awk -- the normal family entry point checks native run blocks without PyYAML.
mkdir "$work/no-pyyaml"
cat > "$work/no-pyyaml/python3" <<'SH'
#!/bin/sh
case "${1-}:${2-}" in '-c:import yaml') exit 1;; esac
[ -n "$SHIPYARD_TEST_PYTHON3" ] || exit 127
exec "$SHIPYARD_TEST_PYTHON3" "$@"
SH
chmod +x "$work/no-pyyaml/python3"
(
  SHIPYARD_TEST_PYTHON3=$(command -v python3 || :)
  PATH=$work/no-pyyaml:$PATH
  export PATH SHIPYARD_TEST_PYTHON3
  lim18 "$work/p18mac" 'a macOS run block with PyYAML unavailable'
  lim18 "$work/p18expr" 'an ambiguous runner with PyYAML unavailable'
  (cd "$work/p18linux" && sh "$S" >/dev/null) || { echo 'FAIL 18: Linux launcher exemption changed without PyYAML'; exit 1; }
) || exit 1

# spec: scripts/check-family-conventions.sh -- a failure reading check 18's command list has to name that check.
mkdir -p "$work/badawk"
SHIPYARD_FIXTURE_AWK=$(command -v awk)
export SHIPYARD_FIXTURE_AWK
cat > "$work/badawk/awk" <<'SH'
#!/bin/sh
for argument do
  case "$argument" in */conventions-cmds.*) exit 1 ;; esac
done
exec "$SHIPYARD_FIXTURE_AWK" "$@"
SH
chmod +x "$work/badawk/awk"
mkrepo "$work/p18awk"
(cd "$work/p18awk" && git add -A) >/dev/null 2>&1 || exit 1
if out="$(cd "$work/p18awk" && PATH="$work/badawk:$PATH" sh "$S" 2>&1)"; then
  echo "FAIL 18: an awk that fails must fail the gate, not pass as 'no hits'"; exit 1; fi
printf '%s\n' "$out" | grep -q 'check 18 could not scan shell lines (awk failed)' \
  || { echo "FAIL 18: a failing awk must be named as check 18's: $out"; exit 1; }
printf '%s\n' "$out" | grep -q 'command -v awk' \
  || { echo "FAIL 18: a failing awk must come with a fix line naming command -v awk: $out"; exit 1; }

# spec: scripts/check-family-conventions.sh check 19 -- the baseline (tests/lib/conventions_fixture.sh) now CALLS the
#       assertion, so this case is built by stripping the two calls out again. That direction
#       is forced: the fixture's whole premise is a repo that satisfies every check, so the
#       compliant state has to be the default and each case turns exactly one thing off.
mkrepo "$work/noassert"
grep -v 'assert-tree-clean' "$work/ok/.github/workflows/release.yml" \
  > "$work/noassert/.github/workflows/release.yml"
(cd "$work/noassert" && git add -A) >/dev/null 2>&1 || exit 1
if (cd "$work/noassert" && sh "$S" >/dev/null 2>&1); then
  echo "FAIL: a repo whose CI builds but never asserts the tree should fail"; exit 1; fi
(cd "$work/noassert" && sh "$S" 2>&1 | grep -q 'assert-tree-clean') \
  || { echo "FAIL: check 19 should name assert-tree-clean.sh"; exit 1; }

# spec: check 19 greps with comment lines stripped (ci_mentions), so a commented-out call is
#       not a call. Without this case the check would accept a repo that had disabled the
#       assertion and left the line behind as documentation.
mkrepo "$work/assertcomment"
sed 's|^\( *\)- run: sh "$SHIPYARD_SCRIPTS/assert-tree-clean.sh"|\1# - run: sh "$SHIPYARD_SCRIPTS/assert-tree-clean.sh"|; s|^\( *\)- run: sh "$SHIPYARD_SCRIPTS/assert-tree-clean.sh" --record|\1# - run: sh "$SHIPYARD_SCRIPTS/assert-tree-clean.sh" --record|' \
  "$work/ok/.github/workflows/release.yml" > "$work/assertcomment/.github/workflows/release.yml"
(cd "$work/assertcomment" && git add -A) >/dev/null 2>&1 || exit 1
if (cd "$work/assertcomment" && sh "$S" >/dev/null 2>&1); then
  echo "FAIL: a commented-out assertion call should not satisfy check 19"; exit 1; fi

# spec: scripts/check-family-conventions.sh check 19 -- recording the baseline leaves the
#       after-build comparison to a separate call.
mkrepo "$work/recordonly"
grep -v 'assert-tree-clean\.sh"$' "$work/ok/.github/workflows/release.yml" \
  > "$work/recordonly/.github/workflows/release.yml"
(cd "$work/recordonly" && git add -A) >/dev/null 2>&1 || exit 1
if out="$(cd "$work/recordonly" && sh "$S" 2>&1)"; then
  echo "FAIL: a repo that calls only --record should not satisfy check 19"; exit 1; fi
printf '%s\n' "$out" | grep -qF 'assert-tree-clean.sh after the build to compare the finished tree with the baseline captured by --record' \
  || { echo "FAIL: the --record-only repair should name the after-build comparison: $out"; exit 1; }

# spec: scripts/check-family-conventions.sh check 19 -- the other half. With no recording the bare
#       call falls back to "every untracked or ignored path counts", which is a different and
#       stricter assertion than the one this convention describes.
mkrepo "$work/bareonly"
grep -v -e 'assert-tree-clean\.sh" --record' "$work/ok/.github/workflows/release.yml" \
  > "$work/bareonly/.github/workflows/release.yml"
(cd "$work/bareonly" && git add -A) >/dev/null 2>&1 || exit 1
if (cd "$work/bareonly" && sh "$S" >/dev/null 2>&1); then
  echo "FAIL: a repo that never records the tree should not satisfy check 19"; exit 1; fi

# spec: scripts/check-family-conventions.sh check 19 -- a step NAME is not a call. ci_mentions
#       strips whole-line comments only, so before check 19 required the call shape a workflow
#       that merely spelled the script name in its step titles passed.
mkrepo "$work/assertname"
sed 's|- run: sh "$SHIPYARD_SCRIPTS/assert-tree-clean.sh"|- name: assert-tree-clean.sh|' \
  "$work/ok/.github/workflows/release.yml" > "$work/assertname/.github/workflows/release.yml"
(cd "$work/assertname" && git add -A) >/dev/null 2>&1 || exit 1
if (cd "$work/assertname" && sh "$S" >/dev/null 2>&1); then
  echo "FAIL: a step name mentioning the script should not satisfy check 19"; exit 1; fi

# spec: scripts/check-family-conventions.sh check 19 -- a TRAILING comment is not a call either,
#       and ci_mentions cannot strip one without guessing where a YAML run: line's shell quoting
#       ends. Requiring the call shape makes the guess unnecessary.
mkrepo "$work/asserttrailing"
sed 's|- run: sh "$SHIPYARD_SCRIPTS/assert-tree-clean.sh"|- run: make all   # we should add assert-tree-clean.sh|' \
  "$work/ok/.github/workflows/release.yml" > "$work/asserttrailing/.github/workflows/release.yml"
(cd "$work/asserttrailing" && git add -A) >/dev/null 2>&1 || exit 1
if (cd "$work/asserttrailing" && sh "$S" >/dev/null 2>&1); then
  echo "FAIL: a trailing comment mentioning the script should not satisfy check 19"; exit 1; fi

# spec: scripts/check-family-conventions.sh check 19 -- shipyard's own workflows call the script
#       by repo-relative path, with no quotes and no $SHIPYARD_SCRIPTS, because in shipyard the
#       scripts ARE the repo. Both spellings are in use across the family and both must pass.
mkrepo "$work/assertunquoted"
sed 's|sh "$SHIPYARD_SCRIPTS/assert-tree-clean.sh"|sh scripts/assert-tree-clean.sh|' \
  "$work/ok/.github/workflows/release.yml" > "$work/assertunquoted/.github/workflows/release.yml"
(cd "$work/assertunquoted" && git add -A) >/dev/null 2>&1 || exit 1
(cd "$work/assertunquoted" && sh "$S" >/dev/null) \
  || { echo "FAIL: the unquoted repo-relative spelling should satisfy check 19"; exit 1; }

# spec: scripts/check-family-conventions.sh check 20 -- CMakeUserPresets.json is the
#       per-developer build-location override, because a preset's own `environment` block is
#       applied after the real environment and therefore beats an exported variable. It must be
#       gitignored or it pollutes git status and gets committed by accident.
mkrepo "$work/nouser"
printf '{ "version": 6 }\n' > "$work/nouser/CMakePresets.json"
(cd "$work/nouser" && git add -A) >/dev/null 2>&1 || exit 1
if (cd "$work/nouser" && sh "$S" >/dev/null 2>&1); then
  echo "FAIL: a preset repo not ignoring CMakeUserPresets.json should fail"; exit 1; fi
(cd "$work/nouser" && sh "$S" 2>&1 | grep -q 'CMakeUserPresets') \
  || { echo "FAIL: check 20 should name CMakeUserPresets.json"; exit 1; }

mkrepo "$work/withuser"
printf '{ "version": 6 }\n' > "$work/withuser/CMakePresets.json"
printf 'CMakeUserPresets.json\n' >> "$work/withuser/.gitignore"
(cd "$work/withuser" && git add -A) >/dev/null 2>&1 || exit 1
(cd "$work/withuser" && sh "$S" >/dev/null) \
  || { echo "FAIL: a preset repo that ignores the override should pass"; exit 1; }

mkrepo "$work/user-exclude"
printf '{ "version": 6 }\n' > "$work/user-exclude/CMakePresets.json"
(cd "$work/user-exclude" && git add CMakePresets.json) || exit 1
printf 'CMakeUserPresets.json\n' >> "$work/user-exclude/.git/info/exclude"
if out="$(cd "$work/user-exclude" && sh "$S" 2>&1)";then
  echo 'FAIL 20: a clone-local exclude cannot protect user presets in a fresh checkout';exit 1
fi
printf '%s\n' "$out" | grep -qF CMakeUserPresets.json
printf 'CMakeUserPresets.json\n' > "$work/global-excludes"
printf '# empty checkout-local excludes\n' > "$work/user-exclude/.git/info/exclude"
(cd "$work/user-exclude" && git config core.excludesFile "$work/global-excludes") || exit 1
if out="$(cd "$work/user-exclude" && sh "$S" 2>&1)";then
  echo 'FAIL 20: a Git excludesFile cannot protect user presets in a fresh checkout';exit 1
fi
printf '%s\n' "$out" | grep -qF CMakeUserPresets.json

mkrepo "$work/user-no-release"
printf '{ "version": 6 }\n' > "$work/user-no-release/CMakePresets.json"
(cd "$work/user-no-release" && git rm -fq .github/workflows/release.yml && git add CMakePresets.json) || exit 1
if out="$(cd "$work/user-no-release" && sh "$S" 2>&1)";then
  echo 'FAIL 20: tracked shared presets need the ignore rule even without release.yml';exit 1
fi
printf '%s\n' "$out" | grep -qF CMakeUserPresets.json
printf '/CMakeUserPresets.json\n' >> "$work/user-no-release/.gitignore"
(cd "$work/user-no-release" && git add .gitignore && sh "$S" >/dev/null) ||
  { echo 'FAIL 20: tracked root ignore should protect presets without release.yml';exit 1; }
printf '{ "version": 6 }\n' > "$work/user-no-release/CMakeUserPresets.json"
(cd "$work/user-no-release" && git add -f CMakeUserPresets.json) || exit 1
if out="$(cd "$work/user-no-release" && sh "$S" 2>&1)";then
  echo 'FAIL 20: a forced tracked override cannot be private';exit 1
fi
printf '%s\n' "$out" | grep -qF CMakeUserPresets.json

# spec: check 20 keys on a COMMITTED CMakePresets.json. A repo with no presets has no override
#       channel to protect, and the baseline (tests/lib/conventions_fixture.sh) is exactly that repo -- it passes already,
#       which is what makes the two cases above attributable to the presets file.
mkrepo "$work/untrackedpresets"
printf '{ "version": 6 }\n' > "$work/untrackedpresets/CMakePresets.json"
(cd "$work/untrackedpresets" && sh "$S" >/dev/null) \
  || { echo "FAIL: an UNTRACKED CMakePresets.json is not the committed override channel"; exit 1; }

# spec: SKILL.md "Family conventions" check 21 -- a repo that builds a .pkg must run artifact
#       conformance, or the identity and install-path rules never see its payload.
mkrepo "$work/pk"; printf '#!/bin/sh\npkgbuild --root stage --identifier dev.mavergreen.w out.pkg\n' > "$work/pk/build/package.sh"
(cd "$work/pk" && git add -A) >/dev/null 2>&1 || exit 1
out="$(cd "$work/pk" && sh "$S" 2>&1)" && { echo "FAIL: a repo that runs pkgbuild without artifact conformance should fail"; exit 1; }
printf '%s\n' "$out" | grep -q 'check-artifact-conformance.sh' || { echo "FAIL should name check-artifact-conformance.sh: $out"; exit 1; }
printf '      - run: sh "$SHIPYARD_SCRIPTS/artifact-facts.sh" dist "$FULL" | sh "$SHIPYARD_SCRIPTS/check-artifact-conformance.sh"\n' >> "$work/pk/.github/workflows/release.yml"
(cd "$work/pk" && git add -A) >/dev/null 2>&1 || exit 1

# spec: SKILL.md "Family conventions" check 23 -- a pkg-building repo gets its install scripts and
#       manifest from stage_product.sh, or the layout conformance enforces has no one generating it.
#       Running conformance satisfies check 21 but not check 23, which needs the call itself.
out="$(cd "$work/pk" && sh "$S" 2>&1)" && { echo "FAIL: a pkg repo that never calls stage_product.sh should fail check 23"; exit 1; }
printf '%s\n' "$out" | grep -q 'check-artifact-conformance.sh' && { echo "FAIL: a pkg repo that runs artifact conformance should no longer fail check 21: $out"; exit 1; }
printf '%s\n' "$out" | grep -q 'stage_product.sh' || { echo "FAIL: check 23 should name stage_product.sh: $out"; exit 1; }
printf 'sh "$SHIPYARD_SCRIPTS/stage_product.sh" --stage stage --product w --name W --version 1 --scripts-out scr\n' >> "$work/pk/build/package.sh"
(cd "$work/pk" && git add -A && sh "$S" >/dev/null 2>&1) || { echo "FAIL: a pkg repo that calls stage_product.sh should pass: $(cd "$work/pk" && sh "$S" 2>&1)"; exit 1; }

# spec: scripts/check-family-conventions.sh check 23 -- matches a CALL shape ANCHORED to command
#       position (check 18's anchor set: line start, ; & | a backtick, "$(", then/do/exec, plus
#       YAML "run:" and CMake "COMMAND"), not a bare mention -- the same distinction check 19 pins
#       for assert-tree-clean.sh (assertname, asserttrailing above). A step name, an echo'd string
#       whose payload merely spells "sh stage_product.sh" or a path to it, and a trailing comment
#       all put "stage_product.sh" textually next to "/" or "sh " with no COMMAND-POSITION anchor
#       in front of it, so none of them is a call.
mkrepo "$work/pkm"
printf '#!/bin/sh\npkgbuild --root stage --identifier dev.mavergreen.w out.pkg   # sh stage_product.sh\necho "sh stage_product.sh"\necho "use $SHIPYARD_SCRIPTS/stage_product.sh --stage x"\n' \
  > "$work/pkm/build/package.sh"
printf '      - name: stage_product.sh already ran earlier\n        run: echo done\n' >> "$work/pkm/.github/workflows/release.yml"
printf '      - run: sh "$SHIPYARD_SCRIPTS/artifact-facts.sh" dist "$FULL" | sh "$SHIPYARD_SCRIPTS/check-artifact-conformance.sh"\n' >> "$work/pkm/.github/workflows/release.yml"
out="$(cd "$work/pkm" && git add -A && sh "$S" 2>&1)" && { echo "FAIL: a step name, an echo'd mention, or a trailing comment naming stage_product.sh must not satisfy check 23: $out"; exit 1; }
printf '%s\n' "$out" | grep -q 'stage_product.sh' || { echo "FAIL: check 23 should still name stage_product.sh when only mentioned: $out"; exit 1; }

# spec: scripts/check-family-conventions.sh check 23 -- a call inside a YAML "run: |" block scalar
#       is still a call: its continuation lines are their own physical lines, indented but
#       otherwise ordinary shell, so the plain line-start anchor covers them with no special case.
mkrepo "$work/pkblock"; printf '#!/bin/sh\npkgbuild --root stage --identifier dev.mavergreen.w out.pkg\n' > "$work/pkblock/build/package.sh"
printf '      - run: |\n          sh "$SHIPYARD_SCRIPTS/artifact-facts.sh" dist "$FULL" | sh "$SHIPYARD_SCRIPTS/check-artifact-conformance.sh"\n          sh "$SHIPYARD_SCRIPTS/stage_product.sh" --stage stage --product w --name W --version 1 --scripts-out scr\n' \
  >> "$work/pkblock/.github/workflows/release.yml"
(cd "$work/pkblock" && git add -A && sh "$S" >/dev/null 2>&1) \
  || { echo "FAIL: a stage_product.sh call inside a YAML run: | block should satisfy check 23: $(cd "$work/pkblock" && sh "$S" 2>&1)"; exit 1; }

# spec: scripts/check-family-conventions.sh check 23 -- CMake's own command position is the
#       COMMAND keyword inside execute_process()/add_custom_command(), the same anchor check 18
#       does not need because check 18 only ever scans *.sh files and extracted YAML run: lines.
mkrepo "$work/pkcmake"; printf '#!/bin/sh\npkgbuild --root stage --identifier dev.mavergreen.w out.pkg\n' > "$work/pkcmake/build/package.sh"
printf '      - run: sh "$SHIPYARD_SCRIPTS/artifact-facts.sh" dist "$FULL" | sh "$SHIPYARD_SCRIPTS/check-artifact-conformance.sh"\n' >> "$work/pkcmake/.github/workflows/release.yml"
printf 'execute_process(COMMAND sh ${SHIPYARD_SCRIPTS}/stage_product.sh --stage stage --product w --name W --version 1 --scripts-out scr)\n' > "$work/pkcmake/CMakeLists.txt"
(cd "$work/pkcmake" && git add -A && sh "$S" >/dev/null 2>&1) \
  || { echo "FAIL: a stage_product.sh call via CMake's COMMAND keyword should satisfy check 23: $(cd "$work/pkcmake" && sh "$S" 2>&1)"; exit 1; }

echo "PASS: check-family-conventions-3"
