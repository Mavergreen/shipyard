#!/bin/sh
# platform: host-agnostic
set -eu
here="$(cd "$(dirname "$0")" && pwd)"
. "$here/lib/conventions_fixture.sh"

A='--stage stage --product w --name W --version 1 --scripts-out scr'
pkcall "$work/pkif" "if sh \"\$SHIPYARD_SCRIPTS/stage_product.sh\" $A; then :; fi"
pkcall "$work/pkelif" "if false; then :
elif sh \"\$SHIPYARD_SCRIPTS/stage_product.sh\" $A; then :; fi"
pkcall "$work/pkwhile" "while sh \"\$SHIPYARD_SCRIPTS/stage_product.sh\" $A; do break; done"
pkcall "$work/pkuntil" "until sh \"\$SHIPYARD_SCRIPTS/stage_product.sh\" $A; do :; done"
pkcall "$work/pkbang" "! sh \"\$SHIPYARD_SCRIPTS/stage_product.sh\" $A || exit 1"
pkcall "$work/pkifbang" "if ! sh \"\$SHIPYARD_SCRIPTS/stage_product.sh\" $A; then exit 1; fi"
pkcall "$work/pkbinsh" "/bin/sh \"\$SHIPYARD_SCRIPTS/stage_product.sh\" $A"
pkcall "$work/pkshe" "sh -e \"\$SHIPYARD_SCRIPTS/stage_product.sh\" $A"
pkcall "$work/pkshex" "sh -ex \"\$SHIPYARD_SCRIPTS/stage_product.sh\" $A"
pkcall "$work/pkmidq" "sh \"\$SHIPYARD_SCRIPTS\"/stage_product.sh $A"
pkcall "$work/pkmidqpath" "\"\$SHIPYARD_SCRIPTS\"/stage_product.sh $A"

# spec: scripts/check-family-conventions.sh check 23 -- a variable that merely holds the script's
#       path is not a call, and neither is a keyword spelled inside an echo'd string.
mkrepo "$work/pkassign"
printf '#!/bin/sh\npkgbuild --root stage --identifier dev.mavergreen.w out.pkg\nSP="$SHIPYARD_SCRIPTS/stage_product.sh"\necho "if sh stage_product.sh"\necho "/bin/sh -e $SHIPYARD_SCRIPTS/stage_product.sh"\n' > "$work/pkassign/build/package.sh"
printf '      - run: sh "$SHIPYARD_SCRIPTS/artifact-facts.sh" dist "$FULL" | sh "$SHIPYARD_SCRIPTS/check-artifact-conformance.sh"\n' >> "$work/pkassign/.github/workflows/release.yml"
out="$(cd "$work/pkassign" && git add -A && sh "$S" 2>&1)" \
  && { echo "FAIL: an assignment of stage_product.sh's path, or an echo'd string spelling a call, must not satisfy check 23"; exit 1; }
printf '%s\n' "$out" | grep -q 'never calls stage_product.sh' \
  || { echo "FAIL: check 23 must be what fails when stage_product.sh's path is only assigned or echoed: $out"; exit 1; }

# spec: scripts/policy/rules/stage-product-caller.sh -- command separators inside one shell operand are still prose.
for stage_example in quoted heredoc; do
  case "$stage_example" in
    quoted) example='printf "%s\n" "example; sh ./stage_product.sh --stage stage"' ;;
    heredoc) example='cat <<EOF
sh ./stage_product.sh --stage stage
EOF' ;;
  esac
  example_repo=$work/pkexample-$stage_example
  mkrepo "$example_repo"
  printf '#!/bin/sh\npkgbuild --root stage --identifier dev.mavergreen.w out.pkg\n%s\n' "$example" > "$example_repo/build/package.sh"
  printf '      - run: sh "$SHIPYARD_SCRIPTS/artifact-facts.sh" dist "$FULL" | sh "$SHIPYARD_SCRIPTS/check-artifact-conformance.sh"\n' >> "$example_repo/.github/workflows/release.yml"
  git -C "$example_repo" add -A
  if out=$(cd "$example_repo" && sh "$S" 2>&1); then
    echo "FAIL: Check 23 accepted a stage_product.sh example in $stage_example"; exit 1
  fi
  printf '%s\n' "$out" | grep -F 'never calls stage_product.sh' >/dev/null
done

# spec: scripts/check-family-conventions.sh check 23 -- a shell syntax check does not stage a package.
mkrepo "$work/pksyntax"
printf '%s\n' '#!/bin/sh' 'pkgbuild --root stage --identifier dev.mavergreen.w out.pkg' \
  'sh -en "$SHIPYARD_SCRIPTS/stage_product.sh" --stage stage' > "$work/pksyntax/build/package.sh"
printf '%s\n' '      - run: sh "$SHIPYARD_SCRIPTS/artifact-facts.sh" dist "$FULL" | sh "$SHIPYARD_SCRIPTS/check-artifact-conformance.sh"' \
  >> "$work/pksyntax/.github/workflows/release.yml"
git -C "$work/pksyntax" add -A
if out=$(cd "$work/pksyntax" && sh "$S" 2>&1); then
  echo 'FAIL: Check 23 accepted a syntax-only shell invocation as package staging'
  exit 1
fi
printf '%s\n' "$out" | grep -F 'never calls stage_product.sh' >/dev/null
printf '%s\n' 'sh -e "$SHIPYARD_SCRIPTS/stage_product.sh" --stage stage' >> "$work/pksyntax/build/package.sh"
git -C "$work/pksyntax" add build/package.sh
(cd "$work/pksyntax" && sh "$S") || exit 1

mkrepo "$work/pkc"; printf '#!/bin/sh\npkgbuild --root stage out.pkg\n' > "$work/pkc/build/package.sh"
printf '      # - run: sh "$SHIPYARD_SCRIPTS/check-artifact-conformance.sh"\n' >> "$work/pkc/.github/workflows/release.yml"
(cd "$work/pkc" && git add -A && sh "$S" >/dev/null 2>&1) && { echo "FAIL: a commented-out conformance call must not count as wired"; exit 1; }
printf '\n- artifact-conformance: ships a disk image, not a Mavergreen pkg\n- product-layout: ships a disk image, not a Mavergreen pkg\n' >> "$work/pkc/INGREDIENTS.md"
(cd "$work/pkc" && git add -A && sh "$S" >/dev/null 2>&1) || { echo "FAIL: declared artifact-conformance and product-layout deviations should excuse it: $(cd "$work/pkc" && sh "$S" 2>&1)"; exit 1; }
# spec: scripts/check-family-conventions.sh check 21 -- syntax checking the consumer does not check a package.
mkrepo "$work/conformance-syntax"
conformance_repo=$work/conformance-syntax
pk_file=$conformance_repo/build/package.sh
release=$conformance_repo/.github/workflows/release.yml
printf '%s\n' '#!/bin/sh' 'pkgbuild --root stage --identifier dev.mavergreen.w out.pkg' \
  'sh "$SHIPYARD_SCRIPTS/stage_product.sh" --stage stage' > "$pk_file"
printf '%s\n' '      - run: sh "$SHIPYARD_SCRIPTS/artifact-facts.sh" dist "$FULL" | sh -en "$SHIPYARD_SCRIPTS/check-artifact-conformance.sh"' >> "$release"
git -C "$conformance_repo" add -A
if out=$(cd "$conformance_repo" && sh "$S" 2>&1); then
  echo 'FAIL: Check 21 accepted a syntax-only conformance consumer'
  exit 1
fi
printf '%s\n' "$out" | grep -F 'no workflow runs check-artifact-conformance.sh' >/dev/null
printf '%s\n' '      - run: sh "$SHIPYARD_SCRIPTS/artifact-facts.sh" dist "$FULL" | sh -e "$SHIPYARD_SCRIPTS/check-artifact-conformance.sh"' >> "$release"
git -C "$conformance_repo" add .github/workflows/release.yml
(cd "$conformance_repo" && sh "$S") || exit 1

mkrepo "$work/pks"; printf '      - run: sh "$SHIPYARD_SCRIPTS/sign_and_appcast.sh" --product w --feed-dir dist --pkg dist/x.pkg\n  scan:\n    uses: Mavergreen/shipyard/.github/workflows/scan-for-key.yml@v1\n' >> "$work/pks/.github/workflows/release.yml"
(cd "$work/pks" && git add -A && sh "$S" 2>&1) | grep -q 'check-artifact-conformance.sh' || { echo "FAIL: a repo that signs an appcast builds a pkg, and must run conformance"; exit 1; }
mkrepo "$work/pkt"; printf '#!/bin/sh\npkgbuild --root x t.pkg\n' > "$work/pkt/tests/fixture.sh"
(cd "$work/pkt" && git add -A && sh "$S" >/dev/null 2>&1) || { echo "FAIL: a pkgbuild in tests/ is a fixture, not a product: $(cd "$work/pkt" && sh "$S" 2>&1)"; exit 1; }

# spec: SKILL.md "Family conventions" check 22 -- delegated to check-host-tools.sh, whose own
#       test covers the rule; this proves the gate CALLS it. The baseline declares no host, so it
#       has not adopted the split and passes (the baseline case, first in
#       tests/check-family-conventions-1-test.sh); one declared script adopts it.
mkrepo "$work/host"; printf '#!/bin/sh\n# platform: host-agnostic\notool -L x\n' > "$work/host/tests/a-test.sh"
printf '#!/bin/sh\n# platform: host-agnostic\nprintf "https://example.com/v%%s\\n" "$1"\n' > "$work/host/build/upstream-release-notes-url.sh"
(cd "$work/host" && git add -A) >/dev/null 2>&1 || exit 1
out="$(cd "$work/host" && sh "$S" 2>&1)" && { echo "FAIL: a host-agnostic script running otool should fail check 22"; exit 1; }
printf '%s\n' "$out" | grep -q 'check-host-tools' || { echo "FAIL: check 22 should report through check-host-tools: $out"; exit 1; }
printf '#!/bin/sh\n# platform: host-agnostic\nexit 0\n' > "$work/host/tests/a-test.sh"
(cd "$work/host" && git add -A && sh "$S" >/dev/null 2>&1) || { echo "FAIL: a clean, declared repo should pass check 22: $(cd "$work/host" && sh "$S" 2>&1)"; exit 1; }

# spec: scripts/check-host-tools.sh -- ordinary Check 22 reads literal root file names too.
for script in --probe.py probe=helper.py; do
  printf '# platform: host-agnostic\npass\n' > "$work/host/$script"
  git -C "$work/host" add -- "$script"
  out="$(cd "$work/host" && sh "$S" </dev/null 2>&1)" \
    || { echo "FAIL: check 22 should accept compliant $script: $out"; exit 1; }
  printf '# platform: host-agnostic\notool - L\n' > "$work/host/$script"
  out="$(cd "$work/host" && sh "$S" </dev/null 2>&1)" \
    && { echo "FAIL: check 22 must inspect $script"; exit 1; }
  printf '%s\n' "$out" | grep -F -- "check-host-tools: $script:2:" >/dev/null \
    || { echo "FAIL: check 22 should identify $script: $out"; exit 1; }
  git -C "$work/host" rm -f -- "$script" >/dev/null
done

# spec: scripts/check-family-conventions.sh check 24 -- the registry check applies to a repo that
#       builds a .pkg and already satisfies checks 21 and 23, so $work/pk is the compliant pkg repo
#       from the check 21/23 cases, rebuilt here because those cases live in another file.
mkrepo "$work/pk"; printf '#!/bin/sh\npkgbuild --root stage --identifier dev.mavergreen.w out.pkg\n' > "$work/pk/build/package.sh"
printf 'sh "$SHIPYARD_SCRIPTS/stage_product.sh" --stage stage --product w --name W --version 1 --scripts-out scr\n' >> "$work/pk/build/package.sh"
printf '      - run: sh "$SHIPYARD_SCRIPTS/artifact-facts.sh" dist "$FULL" | sh "$SHIPYARD_SCRIPTS/check-artifact-conformance.sh"\n' >> "$work/pk/.github/workflows/release.yml"
(cd "$work/pk" && git add -A) >/dev/null 2>&1 || exit 1

# spec: SKILL.md "Family conventions" check 24 -- a pkg-building repo is one scripts/product-names
#       assigns products to, compared by name (a fork runs the same gate).
out="$(cd "$work/pk" && GITHUB_REPOSITORY=Mavergreen/nobody-registered-this sh "$S" 2>&1)" \
  && { echo "FAIL: check 24: a pkg repo the registry does not name must fail"; exit 1; }
printf '%s\n' "$out" | grep -q 'scripts/product-names' || { echo "FAIL: check 24 should name the registry: $out"; exit 1; }
(cd "$work/pk" && GITHUB_REPOSITORY=Mavergreen/golang-126 sh "$S" >/dev/null 2>&1) \
  || { echo "FAIL: check 24: a registered repo passes: $(cd "$work/pk" && GITHUB_REPOSITORY=Mavergreen/golang-126 sh "$S" 2>&1)"; exit 1; }
(cd "$work/pk" && GITHUB_REPOSITORY=someone/golang-126 sh "$S" >/dev/null 2>&1) \
  || { echo "FAIL: check 24 compares the repo's name, not its owner"; exit 1; }
(cd "$work/ok" && GITHUB_REPOSITORY=Mavergreen/nobody-registered-this sh "$S" >/dev/null 2>&1) \
  || { echo "FAIL: check 24: a repo that builds no pkg ships no short name, and is not asked"; exit 1; }
out="$(cd "$work/pk" && MAVERGREEN_PRODUCT_NAMES="$work/absent-registry" GITHUB_REPOSITORY=Mavergreen/golang-126 sh "$S" 2>&1)" \
  && { echo "FAIL: check 24: a registry that cannot be read must fail the gate"; exit 1; }
printf '%s\n' "$out" | grep -q "cannot look up golang-126 in shipyard's registry" \
  || { echo "FAIL: check 24 must say the registry cannot be read, not that the repo is unregistered: $out"; exit 1; }
printf '%s\n' "$out" | grep -q 'absent-registry' \
  || { echo "FAIL: check 24 must pass on product-name.sh's own reason: $out"; exit 1; }
printf '%s\n' "$out" | grep -q 'assigns no product' \
  && { echo "FAIL: check 24 must not call an unreadable registry an unregistered repo: $out"; exit 1; }

# spec: SKILL.md "Family conventions" checks 21, 24 and 29 -- they ask what a repo PUBLISHES. A
#       build-chain library holds the pkg-building code other repos run and releases a tarball; it
#       declares "- pkg-builder-library: <reason>", which the gate refuses once any workflow names a
#       .pkg, signs an appcast, or runs a pkg build, directly or through a script that does.
LIBREG=Mavergreen/nobody-registered-this
lib() {  # $1 = dir, $2 = extra workflow lines (optional), $3 = declare (optional)
  mkrepo "$1" novm
  printf '#!/bin/sh\nsh "$SHIPYARD_SCRIPTS/stage_product.sh" --stage stage --product w --name W --version 1 --scripts-out scr\nsh "$SHIPYARD_SCRIPTS/build_component_pkg.sh" --root stage --identifier dev.mavergreen.w out.pkg\n' > "$1/build/package.sh"
  printf '#!/bin/sh\ngit archive --format=tar HEAD build | gzip -n > "$1/lib-1.0.0.tar.gz"\n' > "$1/build/tarball.sh"
  printf '      - run: sh build/tarball.sh dist\n' >> "$1/.github/workflows/release.yml"
  [ -z "${2:-}" ] || printf '%s\n' "$2" >> "$1/.github/workflows/release.yml"
  [ -z "${3:-}" ] || printf '\n- pkg-builder-library: holds build/package.sh for the lines to run; its release is a tarball\n' >> "$1/INGREDIENTS.md"
  (cd "$1" && git add -A) >/dev/null 2>&1
}
libgate() { (cd "$1" && GITHUB_REPOSITORY="$LIBREG" sh "$S" 2>&1); }
lib_fails() {  # $1 = label, $2 = dir, $3 = phrase
  out="$(libgate "$2")" && { echo "FAIL: $1 must fail"; exit 1; }
  printf '%s\n' "$out" | grep -q -- "$3" || { echo "FAIL: $1 should fail with '$3': $out"; exit 1; }
}
lib "$work/lib" '' declare
out="$(libgate "$work/lib")" || { echo "FAIL: a declared pkg-builder library that publishes a tarball must pass: $out"; exit 1; }
lib "$work/lib-undeclared"
lib_fails "an undeclared library is judged by the code it holds" "$work/lib-undeclared" 'assigns no product'
PUB='      - run: cp "$OUT"/*.pkg dist/'
lib "$work/lib-pub" "$PUB"
lib_fails "a repo that publishes a .pkg, unregistered" "$work/lib-pub" 'assigns no product'
lib_fails "a repo that publishes a .pkg, without conformance" "$work/lib-pub" 'no workflow runs check-artifact-conformance.sh'
lib_fails "a repo that publishes a .pkg, with no 10.9 job" "$work/lib-pub" 'mavericks-vm'
lib "$work/lib-pub-decl" "$PUB" declare
lib_fails "pkg-builder-library on a repo that publishes a .pkg" "$work/lib-pub-decl" 'pkg-builder-library is declared, but'
lib_fails "a refused pkg-builder-library still asks for a product" "$work/lib-pub-decl" 'assigns no product'
lib_fails "a refused pkg-builder-library still asks for conformance" "$work/lib-pub-decl" 'no workflow runs check-artifact-conformance.sh'
lib "$work/lib-wrap" '      - run: sh build/release.sh dist' declare
printf '#!/bin/sh\nsh build/package.sh "$1"\n' > "$work/lib-wrap/build/release.sh"; (cd "$work/lib-wrap" && git add -A) >/dev/null 2>&1 || exit 1
lib_fails "pkg-builder-library on a workflow that runs the pkg build through a wrapper" "$work/lib-wrap" 'pkg-builder-library is declared, but'

lib "$work/lib-wrap-spaced" '' declare
(cd "$work/lib-wrap-spaced" && git mv build/package.sh 'build/package builder.sh') || exit 1
out="$(libgate "$work/lib-wrap-spaced")" ||
  { echo "FAIL: a declared package library with a spaced source path should pass: $out";exit 1; }
printf '#!/bin/sh\nsh "build/package builder.sh" "$1"\n' > "$work/lib-wrap-spaced/build/release driver.sh"
printf '      - run: sh "build/release driver.sh" dist\n' >> "$work/lib-wrap-spaced/.github/workflows/release.yml"
(cd "$work/lib-wrap-spaced" && git add -A) || exit 1
lib_fails "pkg-builder-library on a workflow that reaches packaging through spaced tracked paths" \
  "$work/lib-wrap-spaced" 'pkg-builder-library is declared, but .github/workflows/release.yml builds a pkg'
lib "$work/lib-sign" '      - run: sh "$SHIPYARD_SCRIPTS/sign_and_appcast.sh" --product w --feed-dir dist --pkg "$P"' declare
lib_fails "pkg-builder-library on a workflow that signs an appcast" "$work/lib-sign" 'pkg-builder-library is declared, but'

# spec: SKILL.md "Family conventions" check 23 -- a line that builds through a pinned build-chain
#       library never names stage_product.sh itself; "- staged-by:<library>: <reason>" excuses check 23
#       alone, and only while components/<library>/version is tracked and non-empty.
line() {  # $1 = dir, $2 = deviation line or empty, $3 = pin contents, or "empty", or omitted
  mkrepo "$1"
  printf '#!/bin/sh\nsh "$PORT/build/package.sh" "$1"\n' > "$1/build/line.sh"
  printf '      - run: sh build/line.sh dist\n      - run: sh "$SHIPYARD_SCRIPTS/artifact-facts.sh" dist "$FULL" | sh "$SHIPYARD_SCRIPTS/check-artifact-conformance.sh"\n      - run: sh "$SHIPYARD_SCRIPTS/sign_and_appcast.sh" --product go127 --feed-dir dist --pkg "$P"\n  scan:\n    uses: Mavergreen/shipyard/.github/workflows/scan-for-key.yml@v1\n' >> "$1/.github/workflows/release.yml"
  [ -z "${2:-}" ] || printf '\n%s\n' "$2" >> "$1/INGREDIENTS.md"
  if [ -n "${3:-}" ]; then
    mkdir -p "$1/components/golang-port"
    if [ "$3" = empty ]; then : > "$1/components/golang-port/version"; else printf '%s\n' "$3" > "$1/components/golang-port/version"; fi
  fi
  (cd "$1" && git add -A) >/dev/null 2>&1
}
linegate() { (cd "$1" && GITHUB_REPOSITORY="Mavergreen/$2" sh "$S" 2>&1); }
STAGED="- staged-by:golang-port: the pinned golang-port tarball's build/package.sh calls stage_product.sh"
line "$work/line" "$STAGED" 1.2.0
out="$(linegate "$work/line" golang-127)" || { echo "FAIL: staged-by:golang-port with its pin excuses check 23: $out"; exit 1; }
out="$(linegate "$work/line" nobody-registered-this)" && { echo "FAIL: staged-by must not excuse check 24"; exit 1; }
printf '%s\n' "$out" | grep -q 'assigns no product' || { echo "FAIL: check 24 still runs under staged-by: $out"; exit 1; }
printf '%s\n' "$out" | grep -q 'never calls stage_product.sh' && { echo "FAIL: a verified staged-by excuses check 23: $out"; exit 1; }
line "$work/line-nopin" "$STAGED"
line "$work/line-emptypin" "$STAGED" empty
for d in line-nopin line-emptypin; do
  out="$(linegate "$work/$d" golang-127)" && { echo "FAIL: $d: staged-by without a non-empty pin must be refused"; exit 1; }
  printf '%s\n' "$out" | grep -q 'staged-by:golang-port is declared, but components/golang-port/version' || { echo "FAIL: $d: a refused staged-by names the pin path: $out"; exit 1; }
  printf '%s\n' "$out" | grep -q 'never calls stage_product.sh' || { echo "FAIL: $d: a refused staged-by leaves check 23 running: $out"; exit 1; }
done
# spec: scripts/policy/rules/stage-product-caller.sh -- the exception reads one indexed regular pin without following links.
printf '%s\n' 1.2.0 > "$work/staged-by-pin"
for pin_kind in tracked-link worktree-link linked-parent linked-components directory missing untracked dirty-empty; do
  line_repo=$work/line-$pin_kind
  line "$line_repo" "$STAGED" 1.2.0
  file=components/golang-port/version
  case "$pin_kind" in
    tracked-link) rm "$line_repo/$file"; ln -s "$work/staged-by-pin" "$line_repo/$file"; git -C "$line_repo" add -- "$file" ;;
    worktree-link) rm "$line_repo/$file"; ln -s "$work/staged-by-pin" "$line_repo/$file" ;;
    linked-parent) mv "$line_repo/components/golang-port" "$work/staged-by-parent"; ln -s "$work/staged-by-parent" "$line_repo/components/golang-port" ;;
    linked-components) mv "$line_repo/components" "$work/staged-by-components"; ln -s "$work/staged-by-components" "$line_repo/components" ;;
    directory) rm "$line_repo/$file"; mkdir "$line_repo/$file"; printf '%s\n' 1.2.0 > "$line_repo/$file/child"; git -C "$line_repo" add -A ;;
    missing) rm "$line_repo/$file" ;;
    untracked) git -C "$line_repo" rm -q --cached -- "$file" ;;
    dirty-empty) : > "$line_repo/$file" ;;
  esac
  if out=$(linegate "$line_repo" golang-127); then
    echo "FAIL: Check 23 accepted a $pin_kind staged-by pin"; exit 1
  fi
  printf '%s\n' "$out" | grep -F 'staged-by:golang-port is declared, but components/golang-port/version' >/dev/null
  printf '%s\n' "$out" | grep -F 'never calls stage_product.sh' >/dev/null
done
line "$work/line-alias" '- staged-by:..: fixtures exercise a normalized index alias'
mkdir -p "$work/line-alias/components"
printf '%s\n' 1.2.0 > "$work/line-alias/version"
git -C "$work/line-alias" add -f -- version
if out=$(linegate "$work/line-alias" golang-127); then
  echo 'FAIL: Check 23 accepted a version outside the declared library directory'; exit 1
fi
printf '%s\n' "$out" | grep -F 'never calls stage_product.sh' >/dev/null
line "$work/line-dirty" "$STAGED" 1.2.0
printf '%s\n' 1.2.1 > "$work/line-dirty/components/golang-port/version"
out=$(linegate "$work/line-dirty" golang-127) || { echo "FAIL: Check 23 should read a modified regular pin: $out"; exit 1; }

line "$work/line-bare" '- staged-by: the library stages it'
out="$(linegate "$work/line-bare" golang-127)" && { echo "FAIL: an unscoped staged-by must be rejected"; exit 1; }
printf '%s\n' "$out" | grep -q 'staged-by:<library>' || { echo "FAIL: rejecting an unscoped staged-by names the form: $out"; exit 1; }
line "$work/line-undeclared" '' 1.2.0
out="$(linegate "$work/line-undeclared" golang-127)" && { echo "FAIL: a library-staged line with no declaration fails check 23"; exit 1; }
printf '%s\n' "$out" | grep -q 'never calls stage_product.sh' || { echo "FAIL: check 23 is what fails undeclared: $out"; exit 1; }
printf '%s\n' "$out" | grep -q 'staged-by:<library>' || { echo "FAIL: check 23 hints at staged-by: $out"; exit 1; }

# spec: SKILL.md "Family conventions" check 25 -- the family is retiring Rosetta (see the
#       conventions skill, "Rosetta"). An undeclared translated-arch call must fail, naming
#       rosetta and the declaration form; a declared rosetta:<path> deviation must excuse it; a
#       comment-only mention must pass undeclared; and there is no tests/ exemption -- a call
#       there must fail undeclared and pass declared, exactly like one anywhere else.
# spec: scripts/check-family-conventions.sh check 25's own self-match-avoidance rule -- these two
#       pieces, joined only through %s at printf time, keep this file's own source from spelling
#       the flag contiguously (the same avoidance check 16 makes by writing "package[s]").
_arch="arch"; _x64="-x86_64"
mkrepo "$work/rosetta"
printf '#!/bin/sh\narch -x86_64 ./host-tool\n' > "$work/rosetta/build/cross.sh"
(cd "$work/rosetta" && git add -A) >/dev/null 2>&1 || exit 1
out="$(cd "$work/rosetta" && sh "$S" 2>&1)" && { echo "FAIL: check 25: an undeclared translated-arch call must fail"; exit 1; }
printf '%s\n' "$out" | grep -q 'rosetta' || { echo "FAIL: check 25 should name rosetta: $out"; exit 1; }
printf '%s\n' "$out" | grep -q 'Rosetta' || { echo "FAIL: check 25 should point at the SKILL \"Rosetta\" section: $out"; exit 1; }
printf '\n- rosetta:build/cross.sh: the cross build runs a host tool under Rosetta; reconsider when an arm64 host tool exists, and at the latest before macOS 28\n' >> "$work/rosetta/INGREDIENTS.md"
(cd "$work/rosetta" && git add -A && sh "$S" >/dev/null 2>&1) \
  || { echo "FAIL: check 25: a declared rosetta:<path> deviation should excuse it: $(cd "$work/rosetta" && sh "$S" 2>&1)"; exit 1; }

mkrepo "$work/rosettaspace"
printf '#!/bin/sh\narch -x86_64 ./host-tool\n' > "$work/rosettaspace/build/cross mode.sh"
(cd "$work/rosettaspace" && git add -A) >/dev/null 2>&1 || exit 1
if out="$(cd "$work/rosettaspace" && sh "$S" 2>&1)";then
  echo 'FAIL: check 25: a Rosetta call at a tracked source path with spaces must fail';exit 1
fi
printf '%s\n' "$out" | grep -qF 'build/cross mode.sh depends on Rosetta translation'
printf '\n- rosetta:build/cross*: revisit when the host tool builds natively\n' >> "$work/rosettaspace/INGREDIENTS.md"
(cd "$work/rosettaspace" && git add -A && sh "$S" >/dev/null 2>&1) ||
  { echo 'FAIL: check 25: a matching scoped Rosetta declaration must cover a path with spaces';exit 1; }

# spec: scripts/check-family-conventions.sh check 25 -- the tracked path must reach the existing renderer as written.
mkrepo "$work/rosetta-utf8"
rosetta_repo="$work/rosetta-utf8"
git -C "$rosetta_repo" config core.quotePath true
git -C "$rosetta_repo" config core.precomposeunicode false
rosetta_file=$(printf 'tests/ros\303\251.yaml')
printf 'probe: %s %s ./host-tool\n' "$_arch" "$_x64" > "$rosetta_repo/$rosetta_file"
git -C "$rosetta_repo" add -A
rosetta_index_path=$(git -C "$rosetta_repo" -c core.quotePath=false ls-files -- 'tests/ros*.yaml')
test -n "$rosetta_index_path"
if out=$(cd "$rosetta_repo" && sh "$S" 2>&1);then
  echo 'FAIL check 25: a translated call on a tracked Unicode path should fail'
  exit 1
fi
printf '%s\n' "$out" | grep -qF "$rosetta_index_path depends on Rosetta translation" || { printf '%s\n' "$out";exit 1; }
printf '\n- rosetta:%s: fixture expects this translated command\n' "$rosetta_index_path" >> "$rosetta_repo/INGREDIENTS.md"
git -C "$rosetta_repo" add INGREDIENTS.md
if ! out=$(cd "$rosetta_repo" && sh "$S" 2>&1);then
  printf '%s\n' "$out";exit 1
fi
if printf '%s\n' "$out" | grep -qF 'No such file or directory';then
  printf '%s\n' "$out";exit 1
fi
printf 'key: fixture\n' > "$rosetta_repo/tests/has\"quote.yaml"
git -C "$rosetta_repo" add -A
if out=$(cd "$rosetta_repo" && sh "$S" 2>&1);then
  echo 'FAIL check 25: a Git-quoted source path should leave the inventory unavailable'
  exit 1
fi
printf '%s\n' "$out" | grep -qF 'cannot inspect a quoted tracked Rosetta path'

# spec: scripts/check-family-conventions.sh check 25 -- the other two spellings the gate scans for.
mkrepo "$work/rosetta2"; printf '#!/bin/sh\narch -arch x86_64 ./host-tool\n' > "$work/rosetta2/build/cross.sh"
(cd "$work/rosetta2" && git add -A) >/dev/null 2>&1 || exit 1
(cd "$work/rosetta2" && sh "$S" >/dev/null 2>&1) && { echo "FAIL: check 25: undeclared 'arch -arch x86_64' must fail"; exit 1; }
mkrepo "$work/rosetta3"; printf '#!/bin/sh\n/usr/bin/arch -x86_64 ./host-tool\n' > "$work/rosetta3/build/cross.sh"
(cd "$work/rosetta3" && git add -A) >/dev/null 2>&1 || exit 1
(cd "$work/rosetta3" && sh "$S" >/dev/null 2>&1) && { echo "FAIL: check 25: undeclared '/usr/bin/arch -x86_64' must fail"; exit 1; }

# spec: scripts/check-family-conventions.sh check 25 -- a comment-only mention is prose, not a call.
mkrepo "$work/rosettac"
printf '#!/bin/sh\n# %s %s ./host-tool -- no longer true, kept as a note\nexit 0\n' "$_arch" "$_x64" > "$work/rosettac/build/cross.sh"
(cd "$work/rosettac" && git add -A && sh "$S" >/dev/null 2>&1) \
  || { echo "FAIL: check 25: a comment-only mention of the flag must not fail: $(cd "$work/rosettac" && sh "$S" 2>&1)"; exit 1; }

# spec: SKILL.md "Family conventions" check 25 -- there is no tests/ exemption, per "Rosetta",
#       above: a best-effort test that SKIPs (77) without Rosetta still runs translated when it
#       doesn't skip, so a hit under tests/ fails undeclared and passes declared, like any other.
mkrepo "$work/rosettat"
printf '#!/bin/sh\narch -x86_64 ./product --version\n' > "$work/rosettat/tests/rosetta-smoke.sh"
(cd "$work/rosettat" && git add -A) >/dev/null 2>&1 || exit 1
(cd "$work/rosettat" && sh "$S" >/dev/null 2>&1) \
  && { echo "FAIL: check 25: a call under tests/ must fail undeclared: $(cd "$work/rosettat" && sh "$S" 2>&1)"; exit 1; }
printf '\n- rosetta:tests/rosetta-smoke.sh: best-effort smoke that runs the shipped x86_64 product under Rosetta when present, SKIPping (77) otherwise; reconsider when an arm64 test box exists, and at the latest before macOS 28\n' >> "$work/rosettat/INGREDIENTS.md"
(cd "$work/rosettat" && git add -A && sh "$S" >/dev/null 2>&1) \
  || { echo "FAIL: check 25: a declared rosetta:tests/rosetta-smoke.sh deviation should excuse it: $(cd "$work/rosettat" && sh "$S" 2>&1)"; exit 1; }

# spec: SKILL.md "Family conventions" check 25 -- the regex matches anywhere on a non-comment
#       line, not just at command position (unlike check 23). A trailing " #..." remark is
#       stripped before matching, so an unrelated command with one does not force a bogus
#       declaration; a quoted MENTION on an otherwise-real command line still counts, because
#       excluding quotes reliably is not practical in BWK awk/sed -- both cases the checks table's
#       row 25 now says explicitly.
mkrepo "$work/rosettatrail"
printf '#!/bin/sh\necho hello there # not Rosetta, just mentions arch -x86_64 in a note\n' > "$work/rosettatrail/build/cross.sh"
(cd "$work/rosettatrail" && git add -A && sh "$S" >/dev/null 2>&1) \
  || { echo "FAIL: check 25: a trailing # remark mentioning arch -x86_64 must not force a declaration: $(cd "$work/rosettatrail" && sh "$S" 2>&1)"; exit 1; }
mkrepo "$work/rosettaquote"
printf '#!/bin/sh\necho "legacy builds used %s %s here"\n' "$_arch" "$_x64" > "$work/rosettaquote/build/cross.sh"
(cd "$work/rosettaquote" && git add -A && sh "$S" >/dev/null 2>&1) \
  && { echo "FAIL: check 25: a quoted mention of the flag on a real command line must still count (documented limitation)"; exit 1; }

# spec: SKILL.md "Family conventions" check 25 -- a workflow's YAML run: block is scanned like any
#       other tracked file; the check does no YAML parsing, so indentation inside the block scalar
#       does not matter.
mkrepo "$work/rosettayml"
printf 'jobs:\n  build:\n    steps:\n      - run: |\n          %s %s ./cross-tool\n' "$_arch" "$_x64" > "$work/rosettayml/.github/workflows/x.yml"
(cd "$work/rosettayml" && git add -A) >/dev/null 2>&1 || exit 1
out="$(cd "$work/rosettayml" && sh "$S" 2>&1)" && { echo "FAIL: check 25: an undeclared translated-arch call inside a workflow run: block must fail"; exit 1; }
printf '%s\n' "$out" | grep -q 'rosetta' || { echo "FAIL: check 25 should name rosetta for a workflow-file hit: $out"; exit 1; }
printf '\n- rosetta:.github/workflows/x.yml: the release job cross-builds a host tool under Rosetta\n' >> "$work/rosettayml/INGREDIENTS.md"
(cd "$work/rosettayml" && git add -A && sh "$S" >/dev/null 2>&1) \
  || { echo "FAIL: check 25: a declared rosetta:.github/workflows/x.yml deviation should excuse the workflow hit: $(cd "$work/rosettayml" && sh "$S" 2>&1)"; exit 1; }

# spec: SKILL.md "Family conventions" check 25 -- softwareupdate --install-rosetta is the plainest
#       Rosetta dependency there is: it installs the translator itself.
mkrepo "$work/rosettainstall"
printf '#!/bin/sh\nsoftwareupdate --install-rosetta --agree-to-license\n' > "$work/rosettainstall/build/prep.sh"
(cd "$work/rosettainstall" && git add -A) >/dev/null 2>&1 || exit 1
out="$(cd "$work/rosettainstall" && sh "$S" 2>&1)" && { echo "FAIL: check 25: an undeclared softwareupdate Rosetta-install call must fail"; exit 1; }
printf '%s\n' "$out" | grep -q 'rosetta' || { echo "FAIL: check 25 should name rosetta for a softwareupdate Rosetta-install hit: $out"; exit 1; }
printf '\n- rosetta:build/prep.sh: installs Rosetta so a later step can run x86_64 tools\n' >> "$work/rosettainstall/INGREDIENTS.md"
(cd "$work/rosettainstall" && git add -A && sh "$S" >/dev/null 2>&1) \
  || { echo "FAIL: check 25: a declared rosetta:<path> deviation should excuse softwareupdate --install-rosetta: $(cd "$work/rosettainstall" && sh "$S" 2>&1)"; exit 1; }

# spec: scripts/check-family-conventions.sh -- recognize literal translated commands with quoted or intervening operands.
mkrepo "$work/rosetta-argv"
printf '%s\n' '#!/bin/sh' '/usr/bin/arch "-x86_64" ./host-tool' > "$work/rosetta-argv/build/cross.sh"
printf '%s\n' 'jobs:' '  build:' '    steps:' '      - run: |' "          $_arch -e KEY=value $_x64 ./host-tool" > "$work/rosetta-argv/.github/workflows/x.yml"
printf '%s\n' 'execute_process(COMMAND softwareupdate "--install-rosetta")' > "$work/rosetta-argv/build/probe.cmake"
printf '%s\n' 'echo "a -x86_64 operand"' 'arch -arm64 ./host-tool -x86_64' > "$work/rosetta-argv/build/other.sh"
(cd "$work/rosetta-argv" && git add -A) >/dev/null 2>&1 || exit 1
out="$(cd "$work/rosetta-argv" && sh "$S" 2>&1)" && { echo 'FAIL: literal Rosetta argv must fail'; exit 1; }
for f in build/cross.sh .github/workflows/x.yml build/probe.cmake;do
  printf '%s\n' "$out" | grep -Fq "$f depends on Rosetta" || { echo "FAIL: check 25 missed $f: $out"; exit 1; }
  printf '\n- rosetta:%s: fixture expects a translated command\n' "$f" >> "$work/rosetta-argv/INGREDIENTS.md"
done
(cd "$work/rosetta-argv" && git add -A && sh "$S") || { echo 'FAIL: declared translated commands must pass'; exit 1; }

# spec: scripts/check-family-conventions.sh check 25 -- adjacent quoted shell pieces form one literal translator option.
mkrepo "$work/rosetta-adjacent"
adjacent_repo=$work/rosetta-adjacent
printf '%s\n' '#!/bin/sh' 'ar"ch" -x86_"64" ./host-tool' > "$adjacent_repo/build/cross.sh"
printf '%s\n' '#!/bin/sh' 'soft"wareupdate" --install-"rosetta"' > "$adjacent_repo/tests/prepare-test.sh"
printf '%s\n' '#!/bin/sh' 'printf "%s\n" "ar""ch" "-x86""_64"' > "$adjacent_repo/build/example.sh"
git -C "$adjacent_repo" add -A
if out=$(cd "$adjacent_repo" && sh "$S" 2>&1);then
  echo 'FAIL: Check 25 missed literal translated commands assembled from adjacent quoted pieces'
  exit 1
fi
for f in build/cross.sh tests/prepare-test.sh;do
  printf '%s\n' "$out" | grep -Fq "$f depends on Rosetta translation" || { printf '%s\n' "$out";exit 1; }
  printf '\n- rosetta:%s: fixture expects a translated command\n' "$f" >> "$adjacent_repo/INGREDIENTS.md"
done
git -C "$adjacent_repo" add INGREDIENTS.md
(cd "$adjacent_repo" && sh "$S") || { echo 'FAIL: adjacent quoted examples as data and covered commands should pass';exit 1; }

# spec: SKILL.md "Family conventions" check 26 -- a Renovate config tracked anywhere but
#       .github/renovate.json fails, naming the path and the git mv. The baseline (only
#       .github/renovate.json) passes in the first case of
#       tests/check-family-conventions-1-test.sh. Each location Renovate itself searches
#       is a case; a repo holding BOTH fails (one is dead config); an UNTRACKED stray is not the
#       repo's (check 7's rule); a declared renovate-path:<path> deviation excuses exactly that path.
for loc in renovate.json renovate.json5 .renovaterc .renovaterc.json .renovaterc.json5 \
           .github/renovate.json5 .gitlab/renovate.json .gitlab/renovate.json5; do
  d="$work/rp-$(printf '%s' "$loc" | tr '/.' '__')"
  mkrepo "$d"
  mkdir -p "$d/$(dirname "$loc")"; printf '{"$schema":"https://docs.renovatebot.com/renovate-schema.json","extends":["github>Mavergreen/shipyard"]}\n' > "$d/$loc"
  (cd "$d" && git add -A) >/dev/null 2>&1 || exit 1
  out="$(cd "$d" && sh "$S" 2>&1)" && { echo "FAIL: check 26: tracked $loc beside .github/renovate.json must fail"; exit 1; }
  printf '%s\n' "$out" | grep -q "$loc is a tracked Renovate config" || { echo "FAIL: check 26 should name $loc: $out"; exit 1; }
  printf '%s\n' "$out" | grep -q 'git mv .* .github/renovate.json' || { echo "FAIL: check 26 should say to git mv to .github/renovate.json: $out"; exit 1; }
done

# spec: SKILL.md "Family conventions" check 26 -- the OTHER way round: the alternate path alone (no
#       .github/renovate.json), the very shape that exempts a repo from checks 4, 4b and 13, fails too.
mkrepo "$work/rp-only"
git -C "$work/rp-only" mv .github/renovate.json renovate.json
out="$(cd "$work/rp-only" && sh "$S" 2>&1)" && { echo "FAIL: check 26: a root renovate.json alone must fail"; exit 1; }
printf '%s\n' "$out" | grep -q 'renovate.json is a tracked Renovate config' || { echo "FAIL: check 26 should name the root renovate.json: $out"; exit 1; }

mkrepo "$work/rp-untracked"; printf '{}\n' > "$work/rp-untracked/renovate.json"
(cd "$work/rp-untracked" && sh "$S" >/dev/null 2>&1) \
  || { echo "FAIL: check 26: an UNTRACKED renovate.json is not the repo's and must not fail: $(cd "$work/rp-untracked" && sh "$S" 2>&1)"; exit 1; }

printf '\n- renovate-path:renovate.json: legacy consumer config read by an external bot; move before the next release\n' >> "$work/rp-renovate_json/INGREDIENTS.md"
(cd "$work/rp-renovate_json" && git add -A && sh "$S" >/dev/null 2>&1) \
  || { echo "FAIL: check 26: a declared renovate-path:renovate.json deviation should excuse it: $(cd "$work/rp-renovate_json" && sh "$S" 2>&1)"; exit 1; }
(cd "$work/rp-renovate_json5" && git add -A && sh "$S" >/dev/null 2>&1) \
  && { echo "FAIL: check 26: a deviation for renovate.json must not excuse renovate.json5"; exit 1; }

# spec: SKILL.md "Family conventions" check 27 -- .superpowers/ and .idea/ are ignored, and nothing is
#       tracked under .superpowers/, docs/superpowers/ or .idea/, no backlog file is tracked, and no tracked line cites a queue entry by number. The baseline (mkrepo) is the positive control.
for form in '.superpowers/' '/.superpowers/' '.superpowers' '/.superpowers'; do
  d="$work/sp-ok$(printf '%s' "$form" | tr -c 'A-Za-z' _)"; mkrepo "$d"
  printf '/VERSION\n%s\n.idea/\n' "$form" > "$d/.gitignore"
  (cd "$d" && sh "$S" >/dev/null 2>&1) || { echo "FAIL: check 27: ignore line '$form' should pass: $(cd "$d" && sh "$S" 2>&1)"; exit 1; }
done
for form in '.idea/' '/.idea/' '.idea' '/.idea'; do
  d="$work/idea-ok$(printf '%s' "$form" | tr -c 'A-Za-z' _)"; mkrepo "$d"
  printf '/VERSION\n.superpowers/\n%s\n' "$form" > "$d/.gitignore"
  (cd "$d" && sh "$S" >/dev/null 2>&1) || { echo "FAIL: check 27: ignore line '$form' should pass: $(cd "$d" && sh "$S" 2>&1)"; exit 1; }
done

# spec: scripts/check-family-conventions.sh check 27 -- a checked-in override can reopen both private roots.
mkrepo "$work/sp-negated"
printf '/VERSION\n.superpowers/\n.idea/\n!/.superpowers/\n!/.idea/\n' > "$work/sp-negated/.gitignore"
printf '.superpowers/\n.idea/\n' >> "$work/sp-negated/.git/info/exclude"
git -C "$work/sp-negated" add .gitignore
out="$(cd "$work/sp-negated" && sh "$S" 2>&1)" &&
  { echo "FAIL: check 27 must refuse explicit overrides that reopen private directories"; exit 1; }
for directory in .superpowers .idea; do
  printf '%s\n' "$out" | grep -Fq "$directory/ is re-included by the tracked root .gitignore" ||
    { printf 'FAIL: check 27 must report the reopened %s/: %s\n' "$directory" "$out"; exit 1; }
done

mkrepo "$work/sp1"; printf '/VERSION\n.idea/\n' > "$work/sp1/.gitignore"
out="$(cd "$work/sp1" && sh "$S" 2>&1)" && { echo "FAIL: check 27: no .superpowers/ ignore line must fail"; exit 1; }
printf '%s\n' "$out" | grep -q "add a line '.superpowers/' to .gitignore" || { echo "FAIL: check 27 should say to add .superpowers/: $out"; exit 1; }

mkrepo "$work/sp-dot"; printf '/VERSION\nxsuperpowers/\nxidea/\n' > "$work/sp-dot/.gitignore"
out="$(cd "$work/sp-dot" && sh "$S" 2>&1)" && { echo "FAIL: check 27: xsuperpowers/ and xidea/ must not count as ignoring the dotted dirs"; exit 1; }
printf '%s\n' "$out" | grep -q "add a line '.superpowers/'" && printf '%s\n' "$out" | grep -q "add a line '.idea/'" || { echo "FAIL: check 27 should fail both for the undotted lines: $out"; exit 1; }

mkrepo "$work/sp2"; printf '/VERSION\n.superpowers/\n' > "$work/sp2/.gitignore"
out="$(cd "$work/sp2" && sh "$S" 2>&1)" && { echo "FAIL: check 27: no .idea/ ignore line must fail"; exit 1; }
printf '%s\n' "$out" | grep -q "add a line '.idea/' to .gitignore" || { echo "FAIL: check 27 should say to add .idea/: $out"; exit 1; }

for dir in .superpowers docs/superpowers .idea; do
  tracked="$dir/sub/f.txt"
  d="$work/tr-$(printf '%s' "$dir" | tr -c 'A-Za-z' _)"; mkrepo "$d"
  mkdir -p "$d/$dir/sub"; printf 'x\n' > "$d/$tracked"
  (cd "$d" && git add -f "$tracked") >/dev/null 2>&1 || exit 1
  out="$(cd "$d" && sh "$S" 2>&1)" && { echo "FAIL: check 27: a file tracked under $dir must fail"; exit 1; }
  printf '%s\n' "$out" | grep -q "git rm -r --cached $dir " || { echo "FAIL: check 27 should say git rm -r --cached $dir: $out"; exit 1; }
done

# spec: scripts/check-family-conventions.sh check 27 -- an exact private root is reserved even when it is a file or link.
mkrepo "$work/sp-root"
d=$work/sp-root
mkdir -p "$d/docs" "$d/examples/.idea"
ln -s private-notes "$d/.superpowers"
printf 'IDE preferences\n' > "$d/.idea"
ln -s old-plan "$d/docs/superpowers"
printf 'public example\n' > "$d/.idea-template"
printf 'public guide\n' > "$d/docs/superpowers-guide.md"
printf 'nested example\n' > "$d/examples/.idea/settings"
git -C "$d" add -f -- .superpowers .idea docs/superpowers .idea-template docs/superpowers-guide.md examples/.idea/settings
if out="$(cd "$d" && sh "$S" 2>&1)";then
  echo 'FAIL: a tracked entry occupying a private root must fail';exit 1
fi
for dir in .superpowers .idea docs/superpowers;do
  printf '%s\n' "$out" | grep -F "git rm -r --cached $dir " >/dev/null ||
    { printf '%s\n' "$out";exit 1; }
done
git -C "$d" rm -q --cached -- .superpowers .idea docs/superpowers
(cd "$d" && sh "$S" >/dev/null) ||
  { echo 'FAIL: untracked private roots, names sharing a prefix, and nested examples are outside this tracked-root check';exit 1; }

for f in BACKLOG.md docs/TODO.md notes/queue.txt Backlog; do
  d="$work/bl-$(printf '%s' "$f" | tr -c 'A-Za-z' _)"; mkrepo "$d"
  mkdir -p "$(dirname "$d/$f")"; printf 'x\n' > "$d/$f"
  (cd "$d" && git add "$f") >/dev/null 2>&1 || exit 1
  out="$(cd "$d" && sh "$S" 2>&1)" && { echo "FAIL: check 27: a tracked $f must fail"; exit 1; }
  printf '%s\n' "$out" | grep -q "$f is a tracked backlog" || { echo "FAIL: check 27 should name the tracked $f: $out"; exit 1; }
done
mkrepo "$work/bl-near"; mkdir -p "$work/bl-near/tests"
printf 'x\n' > "$work/bl-near/tests/backlog_test.sh"; printf 'x\n' > "$work/bl-near/QUEUES.md"
(cd "$work/bl-near" && git add -A && sh "$S" >/dev/null 2>&1) \
  || { echo "FAIL: check 27: backlog_test.sh and QUEUES.md are not backlogs: $(cd "$work/bl-near" && sh "$S" 2>&1)"; exit 1; }
mkrepo "$work/bl-untracked"; printf 'x\n' > "$work/bl-untracked/BACKLOG.md"
(cd "$work/bl-untracked" && sh "$S" >/dev/null 2>&1) || { echo "FAIL: check 27: an untracked BACKLOG.md must pass"; exit 1; }

q="QUEUE"; b="BACKLOG"
for cite in "$q #12" "$q.md #3" "shipyard $b #30" "$q#7"; do
  d="$work/ci-$(printf '%s' "$cite" | tr -c 'A-Za-z0-9' _)"; mkrepo "$d"
  printf '# wait for %s before this\n' "$cite" > "$d/notes.sh"
  (cd "$d" && git add notes.sh) >/dev/null 2>&1 || exit 1
  out="$(cd "$d" && sh "$S" 2>&1)" && { echo "FAIL: check 27: a tracked line citing '$cite' must fail"; exit 1; }
  printf '%s\n' "$out" | grep -q "notes.sh:1 cites a queue entry" || { echo "FAIL: check 27 should name notes.sh:1 for '$cite': $out"; exit 1; }
done
for wrap in md sh; do
  d="$work/ci-wrap-$wrap"; mkrepo "$d"
  case $wrap in
    md) printf 'a fetcher (shipyard %s\n#52), never by hand\n' "$q" > "$d/notes.$wrap" ;;
    sh) printf '# a fetcher (shipyard %s\n#   #52), never by hand\necho\n' "$b" > "$d/notes.$wrap" ;;
  esac
  (cd "$d" && git add "notes.$wrap") >/dev/null 2>&1 || exit 1
  out="$(cd "$d" && sh "$S" 2>&1)" && { echo "FAIL: check 27: a citation wrapped across lines in notes.$wrap must fail"; exit 1; }
  printf '%s\n' "$out" | grep -q "notes.$wrap:1 cites a queue entry" || { echo "FAIL: check 27 should name notes.$wrap:1: $out"; exit 1; }
done
# spec: scripts/check-family-conventions.sh check 27 -- private records use literal tracked paths.
mkrepo "$work/private-literal"
d=$work/private-literal
git -C "$d" config core.precomposeunicode false
git -C "$d" config core.quotePath true
private_dir=$(printf 'notes-e\314\201')
mkdir -p "$d/$private_dir"
printf 'an obsolete list\n' > "$d/$private_dir/BACKLOG.md"
git -C "$d" add -- "$private_dir/BACKLOG.md"
if out="$(cd "$d" && sh "$S" 2>&1)";then
  echo 'FAIL: a tracked UTF-8 directory does not excuse a backlog';exit 1
fi
printf '%s\n' "$out" | grep -F "$private_dir/BACKLOG.md is a tracked backlog" >/dev/null ||
  { printf '%s\n' "$out";exit 1; }
git -C "$d" rm -q --cached "$private_dir/BACKLOG.md"

for f in "$private_dir/notes.md" -review.md fixture=review.md;do
  printf 'reference to %s\n#52\n' "$q" > "$d/$f"
done
git -C "$d" add -- "$private_dir/notes.md" -review.md fixture=review.md
if out="$(cd "$d" && sh "$S" 2>&1)";then
  echo 'FAIL: literal tracked filenames must not hide wrapped citations';exit 1
fi
for f in "$private_dir/notes.md" -review.md fixture=review.md;do
  printf '%s\n' "$out" | grep -F -- "$f:1 cites a queue entry" >/dev/null ||
    { printf '%s\n' "$out";exit 1; }
done
git -C "$d" rm -q --cached -- "$private_dir/notes.md" -review.md fixture=review.md
(cd "$d" && sh "$S" >/dev/null) ||
  { echo 'FAIL: untracked private records beyond the explicitly ignored roots are outside these scans';exit 1; }

quoted_queue_source='review "notes".md'
printf 'reference to %s\n#52\n' "$q" > "$d/$quoted_queue_source"
git -C "$d" add -- "$quoted_queue_source"
if out="$(cd "$d" && sh "$S" 2>&1)";then
  echo 'FAIL: a Git-escaped citation candidate must not be skipped';exit 1
fi
printf '%s\n' "$out" | grep -F 'could not inspect a tracked source for a wrapped queue citation' >/dev/null ||
  { printf '%s\n' "$out";exit 1; }

# spec: scripts/check-family-conventions.sh check 27 -- a tracked link's literal target is source text, while its destination is outside the scan.
mkrepo "$work/private-link"
d=$work/private-link
git -C "$d" config core.precomposeunicode false
mkdir -p "$d/$private_dir"
printf '%s %s\n' "$q" '#52' > "$work/external-text"
for f in "$private_dir/link" -review-link fixture=review-link;do
  ln -s "$work/external-text" "$d/$f"
done
ln -s "$b #12" "$d/untracked-link"
git -C "$d" add -- "$private_dir/link" -review-link fixture=review-link
(cd "$d" && sh "$S" >/dev/null) ||
  { echo 'FAIL: links to external files and untracked links are outside the citation scan';exit 1; }
rm "$d/$private_dir/link" "$d/-review-link"
ln -s "$q.md #52" "$d/$private_dir/link"
ln -s "$b#32" "$d/-review-link"
if out="$(cd "$d" && sh "$S" 2>&1)";then
  echo 'FAIL: a tracked link target citing a queue entry must fail';exit 1
fi
for f in "$private_dir/link" -review-link;do
  printf '%s\n' "$out" | grep -F -- "$f cites a queue entry" >/dev/null ||
    { printf '%s\n' "$out";exit 1; }
done

mkrepo "$work/ci-near"
printf '# the run queue #ofjobs, a %s of work, TODO #4, the %s\n# #ofthem\n' "$b" "$q" > "$work/ci-near/notes.sh"
(cd "$work/ci-near" && git add notes.sh && sh "$S" >/dev/null 2>&1) \
  || { echo "FAIL: check 27: lowercase queue, a bare $b and TODO #n cite no queue entry: $(cd "$work/ci-near" && sh "$S" 2>&1)"; exit 1; }

mkrepo "$work/sp-untracked"; mkdir -p "$work/sp-untracked/.idea"; printf 'x\n' > "$work/sp-untracked/.idea/misc.xml"
(cd "$work/sp-untracked" && sh "$S" >/dev/null 2>&1) || { echo "FAIL: check 27: an untracked, ignored .idea/ must pass"; exit 1; }

mkrepo "$work/sp-nogit"; rm -rf "$work/sp-nogit/.git"
out="$(cd "$work/sp-nogit" && sh "$S" 2>&1)" && { echo "FAIL: check 27: outside a git checkout must fail (cannot verify)"; exit 1; }
printf '%s\n' "$out" | grep -q 'cannot check .superpowers/' || { echo "FAIL: check 27 should say it cannot verify: $out"; exit 1; }

# spec: SKILL.md "Family conventions" check 28 -- a fetch that takes whatever is newest, rather than a
#       pinned version, fails unless an unpinned:<path> deviation declares it. The sample lines are
#       joined through %s at printf time so this file's own source spells none of the forms it tests.
_g="gh"; _r="release"; _l="latest"
unpinned() {  # $1 = name, $2 = file, $3 = line: undeclared must fail naming unpinned; declared must pass
  d="$work/unp-$1"; mkrepo "$d"; mkdir -p "$(dirname "$d/$2")"
  git -C "$d" config core.precomposeunicode false
  git -C "$d" config core.quotePath true
  printf '%s\n' "$3" > "$d/$2"
  (cd "$d" && git add -A) >/dev/null 2>&1 || return 1
  out="$(cd "$d" && sh "$S" 2>&1)" && { echo "FAIL: check 28: $1 must fail undeclared: $3"; exit 1; }
  printf '%s\n' "$out" | grep -q "unpinned:$2" || { echo "FAIL: check 28 should name unpinned:$2 for $1: $out"; exit 1; }
  printf '\n- unpinned:%s: a canary of the newest release on purpose; reconsider if it ever gates a release\n' "$2" >> "$d/INGREDIENTS.md"
  (cd "$d" && git add -A && sh "$S" >/dev/null 2>&1) \
    || { echo "FAIL: check 28: a declared unpinned:$2 should excuse $1: $(cd "$d" && sh "$S" 2>&1)"; exit 1; }
}
unpinned download build/fetch.sh "$(printf '%s %s download -R Mavergreen/x --pattern "*.pkg"' "$_g" "$_r")"
unpinned view build/fetch.sh "$(printf 'lb="$(%s %s view -R Mavergreen/x --json tagName --jq .tagName)"' "$_g" "$_r")"
unpinned redirect build/fetch.sh "$(printf 'curl -fsSL -o /dev/null -w "%%{url_effective}" https://github.com/Mavergreen/x/releases/%s' "$_l")"
unpinned api build/fetch.sh "$(printf 't="$(%s api repos/Mavergreen/x/releases/%s --jq .tag_name)"' "$_g" "$_l")"
unpinned npm tests/e2e.sh "$(printf 'npm install -g some-tool@%s' "$_l")"
unpinned image docker/Dockerfile "$(printf 'FROM alpine:%s' "$_l")"
# spec: scripts/check-family-conventions.sh check 28 -- the Git path identity and shell reader operand are separate.
utf8_fetch=$(printf 'build/fetch-e\314\201.sh')
unpinned utf8 "$utf8_fetch" "$(printf 'curl https://example.invalid/releases/%s' "$_l")"
unpinned assignment source=fetch.sh "$(printf 'curl https://example.invalid/releases/%s' "$_l")"
unpinned option -fetch.bash "$(printf 'curl https://example.invalid/releases/%s' "$_l")"
mkrepo "$work/untracked-fetch"
printf 'curl https://example.invalid/releases/%s\n' "$_l" > "$work/untracked-fetch/build/fetch.sh"
(cd "$work/untracked-fetch" && sh "$S" >/dev/null) || { echo 'FAIL: Check 28 inspected an untracked fetch'; exit 1; }

pinned() {  # $1 = name, $2 = line: must pass undeclared
  d="$work/pin-$1"; mkrepo "$d"; printf '%s\n' "$2" > "$d/build/fetch.sh"
  (cd "$d" && git add -A && sh "$S" >/dev/null 2>&1) \
    || { echo "FAIL: check 28: $1 is pinned or no fetch, and must pass: $(cd "$d" && sh "$S" 2>&1)"; exit 1; }
}
pinned tagged "$(printf '%s %s download "$v" -R Mavergreen/x --pattern "*.pkg"' "$_g" "$_r")"
pinned own-view "$(printf 'b="$(%s %s view --json body --jq .body)"' "$_g" "$_r")"
pinned feed-url "$(printf 'feed=https://github.com/Mavergreen/x/releases/%s/download/x.xml' "$_l")"
pinned comment "$(printf '# was: %s %s download -R Mavergreen/x' "$_g" "$_r")"
pinned npm-word "$(printf 'for spec in npm npm@%s corepack; do wrap "$spec"; done' "$_l")"

echo "PASS: check-family-conventions-4"
