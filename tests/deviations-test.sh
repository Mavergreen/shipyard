#!/bin/sh
# platform: host-agnostic
#   usage: deviations-test.sh
#          ONE parser for INGREDIENTS.md's "## Conformance deviations": the artifact checker and the
#          conventions gate must read a declared exception identically, and a deviation without a
#          reason is not a declaration.
set -eu
here="$(cd "$(dirname "$0")" && pwd)"; S="$here/../scripts/deviations.sh"
w="$(mktemp -d "${TMPDIR:-/tmp}/dev-test.XXXXXX")"; trap 'rm -rf "$w"' EXIT
cat > "$w/INGREDIENTS.md" <<'EOF'
# x
## Conformance deviations
- scheme: shipyard ports nothing
- enclosure-url:appcast.xml: the tag carries a v
- shipyard-cmake-only:build/legacy.sh: runs under the host cmake to bootstrap
- rosetta:build/cross.sh: gyp's host tools are x86_64 and run under Rosetta
## Next
- not-a-deviation: ignored
EOF
out="$(sh "$S" "$w")"
printf '%s\n' "$out" | grep -qx 'scheme \* shipyard ports nothing' || { echo "FAIL: unscoped entry; got:"; echo "$out"; exit 1; }
printf '%s\n' "$out" | grep -qx 'enclosure-url appcast.xml the tag carries a v' || { echo "FAIL: scoped entry; got:"; echo "$out"; exit 1; }
printf '%s\n' "$out" | grep -qx 'shipyard-cmake-only build/legacy.sh runs under the host cmake to bootstrap' || { echo "FAIL: path-scoped entry"; exit 1; }
# spec: SKILL.md "Family conventions" check 25 -- rosetta:<scope> is a deviation key like any
#       other; this parser accepts any check name, so the family-conventions gate's check 25 can
#       rely on it without deviations.sh naming rosetta specially.
printf '%s\n' "$out" | grep -qx 'rosetta build/cross.sh gyp'\''s host tools are x86_64 and run under Rosetta' || { echo "FAIL: rosetta:<path> entry must parse like any other scoped deviation; got:"; echo "$out"; exit 1; }
printf '%s\n' "$out" | grep -q 'not-a-deviation' && { echo "FAIL: entries outside the section must be ignored"; exit 1; }
printf '## Conformance deviations\n- scheme:\n' > "$w/INGREDIENTS.md"
if sh "$S" "$w" >/dev/null 2>&1; then echo "FAIL: an entry without a reason must fail"; exit 1; fi
printf '## Conformance deviations\n- scheme: ...\n' > "$w/INGREDIENTS.md"
if sh "$S" "$w" > "$w/reasons" 2> "$w/errors"; then
  echo 'FAIL: punctuation alone excused a deviation' >&2
  exit 1
fi
grep -qF 'declares no reason' "$w/errors"
[ ! -s "$w/reasons" ]

# spec: scripts/deviations.sh -- "- check:reason", no space after the colon, is the same declaration
#       written wrong: the grammar reads up to the SECOND colon as a glob, so this yields an EMPTY
#       glob and the reason's first word silently becomes the scope. It fails safe, which is exactly
#       what makes it worth rejecting.
printf '## Conformance deviations\n- scheme:shipyard ports nothing\n' > "$w/INGREDIENTS.md"
if out="$(sh "$S" "$w" 2>&1)"; then echo "FAIL: a missing space after the colon must fail; got: $out"; exit 1; fi
printf '%s\n' "$out" | grep -qi 'glob' || { echo "FAIL: should say what is wrong (an empty glob): $out"; exit 1; }

# spec: SKILL.md "Acceptance on real 10.9" -- a bare on-target stands in for the 10.9 acceptance job
#       and parses with scope "*"; on-target:<part> names one gap in the job's coverage and keeps its
#       part, which is how check 29 tells the two apart.
printf '## Conformance deviations\n- on-target: no 10.9 acceptance job yet\n- on-target:docker-vm: Fusion cannot nest in QEMU\n' > "$w/INGREDIENTS.md"
out="$(sh "$S" "$w")"
printf '%s\n' "$out" | grep -qx 'on-target \* no 10.9 acceptance job yet' || { echo "FAIL: a bare on-target must parse unscoped; got: $out"; exit 1; }
printf '%s\n' "$out" | grep -qx 'on-target docker-vm Fusion cannot nest in QEMU' || { echo "FAIL: on-target:<part> must keep its part; got: $out"; exit 1; }
for part in '*' 'docker-*' 'gui?'; do
  printf '## Conformance deviations\n- on-target:%s: a glob for a part\n' "$part" > "$w/INGREDIENTS.md"
  if out="$(sh "$S" "$w" 2>&1)"; then echo "FAIL: on-target:$part is a glob and must be refused; got: $out"; exit 1; fi
  printf '%s\n' "$out" | grep -q 'one word' || { echo "FAIL: refusing on-target:$part should say a part is one word: $out"; exit 1; }
done

# spec: SKILL.md "Family conventions" check 41 -- toolchain exceptions name one path and its exit condition.
for bad in '- toolchain-names: migrate next release, exit next migration' \
           '- toolchain-names:build/*.sh: keep an old call, exit during migration' \
           '- toolchain-names:build/x.sh: keep an old call' \
           '- toolchain-names:build/x.sh: keep an old call; exit: ...' \
           '- toolchain-names:build/x.sh: ...; exit: drop the old SDK';do
  printf '## Conformance deviations\n%s\n' "$bad" > "$w/INGREDIENTS.md"
  if out="$(sh "$S" "$w" 2>&1)";then echo "FAIL: '$bad' must be refused; got: $out";exit 1;fi
  printf '%s\n' "$out" | grep -q 'toolchain-names'
done
printf '## Conformance deviations\n- toolchain-names:build/x.sh: keep an old call, exit during next migration\n' > "$w/INGREDIENTS.md"
sh "$S" "$w" | grep -qx 'toolchain-names build/x.sh keep an old call, exit during next migration'
printf '## Conformance deviations\n- toolchain-names:MavericksMode.cmake: the cached variable refusal. Reconsider when check 41 retires.\n' > "$w/INGREDIENTS.md"
sh "$S" "$w" | grep -qx 'toolchain-names MavericksMode.cmake the cached variable refusal. Reconsider when check 41 retires.'

printf '## Conformance deviations\n- scheme:a/b.pkg: a real scope\n' > "$w/INGREDIENTS.md"
sh "$S" "$w" | grep -qx 'scheme a/b.pkg a real scope' || { echo "FAIL: a scoped entry must still parse"; exit 1; }
# spec: SKILL.md "Release notes" -- unlinked: is scoped to a pin, and a pin is a file plus its KEY,
#       so a scope may end in :KEY (uppercase, as the pin's assignment spells it).
printf '## Conformance deviations\n- unlinked:components/boot2docker/version:BASE: no notes for a digest refresh\n' > "$w/INGREDIENTS.md"
sh "$S" "$w" | grep -qx 'unlinked components/boot2docker/version:BASE no notes for a digest refresh' \
  || { echo "FAIL: a KEY-qualified scope must keep its KEY; got: $(sh "$S" "$w")"; exit 1; }
# spec: SKILL.md "Conformance deviations" -- only unlinked: scopes a pin, so only it takes a :KEY;
#       on any other kind the KEY could never match a subject, and would excuse nothing in silence.
printf '## Conformance deviations\n- rosetta:build/x.sh:FOO: runs translated\n' > "$w/INGREDIENTS.md"
if out="$(sh "$S" "$w" 2>&1)"; then echo "FAIL: a :KEY scope on rosetta must fail; got: $out"; exit 1; fi
printf '%s\n' "$out" | grep -q 'unlinked' || { echo "FAIL: should say only unlinked: takes a :KEY: $out"; exit 1; }

# spec: SKILL.md "Release notes" -- unlinked: excuses named pins; an unscoped or "*" one would switch
#       the rule off for the whole repo, which is drift, not a declaration.
for bad in '- unlinked: no notes anywhere' '- unlinked:*: no notes anywhere' '- unlinked:**: every path' \
            '- unlinked:**/*:BASE: every BASE pin' '- unlinked:?: wildcard-only scope'; do
  printf '## Conformance deviations\n%s\n' "$bad" > "$w/INGREDIENTS.md"
  if out="$(sh "$S" "$w" 2>&1)"; then echo "FAIL: '$bad' must be refused; got: $out"; exit 1; fi
done
# spec: SKILL.md "Versioning" -- a self-upstream-exclude: that names nothing, or only "*" and "/",
#       would make no change own code.
for bad in '- self-upstream-exclude: no own code' '- self-upstream-exclude:*: x' '- self-upstream-exclude:**: x' '- self-upstream-exclude:*/**: x'; do
  printf '## Conformance deviations\n%s\n' "$bad" > "$w/INGREDIENTS.md"
  if out="$(sh "$S" "$w" 2>&1)"; then echo "FAIL: '$bad' must be refused; got: $out"; exit 1; fi
  printf '%s\n' "$out" | grep -q 'self-upstream-exclude' || { echo "FAIL: '$bad': the refusal names self-upstream-exclude: $out"; exit 1; }
done
# spec: SKILL.md "Release notes" -- pin:<glob> declares ingredient pins the default list misses; one
#       that names nothing, or only "*" and "/", would make every change a pin.
printf '## Conformance deviations\n- pin:scripts/*.pin: Renovate bumps them\n' > "$w/INGREDIENTS.md"
sh "$S" "$w" | grep -qx 'pin scripts/\*.pin Renovate bumps them' || { echo "FAIL: pin:<glob> parses; got: $(sh "$S" "$w" 2>&1)"; exit 1; }
for bad in '- pin: every pin' '- pin:*: x' '- pin:**: x'; do
  printf '## Conformance deviations\n%s\n' "$bad" > "$w/INGREDIENTS.md"
  if out="$(sh "$S" "$w" 2>&1)"; then echo "FAIL: '$bad' must be refused; got: $out"; exit 1; fi
  printf '%s\n' "$out" | grep -q -- '- pin:<glob>: <reason>' || { echo "FAIL: '$bad': the refusal names the form: $out"; exit 1; }
done
# spec: scripts/assert_binary_compatible.sh header -- objc-api:<artifact glob> names one artifact scope and points at
#       one reviewed evidence record, evidence=<repo-relative file>#<record id>, then gives the review reason; an
#       unscoped, all-wildcard, evidence-less, record-less or reasonless one would excuse sends in silence.
printf '## Conformance deviations\n- objc-api:bin/codex: evidence=compat/objc-exceptions.json#ws-launch guarded by respondsToSelector:\n' > "$w/INGREDIENTS.md"
sh "$S" "$w" | grep -qx 'objc-api bin/codex evidence=compat/objc-exceptions.json#ws-launch guarded by respondsToSelector:' \
  || { echo "FAIL: an objc-api entry must parse; got: $(sh "$S" "$w" 2>&1)"; exit 1; }
for bad in '- objc-api: evidence=compat/x.json#r every artifact' '- objc-api:*: evidence=compat/x.json#r every artifact' \
  '- objc-api:*/**: evidence=compat/x.json#r every artifact' '- objc-api:bin/codex: reviewed by hand' \
  '- objc-api:bin/codex: evidence=compat/x.json no record' '- objc-api:bin/codex: evidence=compat/x.json#r' \
  '- objc-api:bin/codex: evidence=#r no file' '- objc-api:bin/codex: evidence=compat/x.json#a#b two records'; do
  printf '## Conformance deviations\n%s\n' "$bad" > "$w/INGREDIENTS.md"
  if out="$(sh "$S" "$w" 2>&1)"; then echo "FAIL: '$bad' must be refused; got: $out"; exit 1; fi
  printf '%s\n' "$out" | grep -q 'objc-api' || { echo "FAIL: '$bad': the refusal names objc-api: $out"; exit 1; }
done
printf '## Conformance deviations\n- unlinked:components/*: a glob covers every KEY of every file under it\n' > "$w/INGREDIENTS.md"
sh "$S" "$w" | grep -qx 'unlinked components/\* a glob covers every KEY of every file under it' \
  || { echo "FAIL: a file glob is a scope"; exit 1; }
# spec: SKILL.md "Family conventions" checks 35 and 36 -- packager names one path and macos-runner one
#       <workflow file>:<job>; a bare form or a wildcard would excuse everything, so it is refused.
for line in '- packager: every path' '- packager:*: every path' '- packager:build/*: every path' \
            '- macos-runner: every job' '- macos-runner:*: every job' '- macos-runner:ci.yml:*: every job' \
            '- macos-runner:ci.yml: no job named' '- macos-runner:build: bare job id'; do
  printf '## Conformance deviations\n%s\n' "$line" > "$w/INGREDIENTS.md"
  if sh "$S" "$w" >/dev/null 2>&1; then echo "FAIL: [$line] must be refused"; exit 1; fi
done
# spec: scripts/deviations.sh -- an exact Mac job requires both a reason and an exit.
for blocker in 'Foundation tool is required' 'Exit: tool becomes portable' 'Foundation tool; exit:'; do
  printf '## Conformance deviations\n- macos-runner:ci.yml:build: %s\n' "$blocker" > "$w/INGREDIENTS.md"
  if sh "$S" "$w" > "$w/out" 2> "$w/error"; then
    echo "FAIL: a Mac runner blocker without a complete reason and exit passed: $blocker"
    exit 1
  fi
  grep -qF 'needs a reason and exit' "$w/error" || { cat "$w/error"; exit 1; }
done
printf '## Conformance deviations\n- packager:build/package.sh: oracle; exit when stevedore is it\n- macos-runner:ci.yml:build: needs macOS; exit when Linux\n' > "$w/INGREDIENTS.md"
sh "$S" "$w" | grep -qx 'packager build/package.sh oracle; exit when stevedore is it' || { echo "FAIL: a named packager path is a scope"; exit 1; }
sh "$S" "$w" | grep -qx 'macos-runner ci.yml:build needs macOS; exit when Linux' || { echo "FAIL: macos-runner scopes <file>:<job>"; exit 1; }
# spec: SKILL.md "Family conventions" check 37 -- arm64 names the install paths it covers; a bare
#       form or a glob of nothing but wildcards would declare the whole pkg universal, so it is refused.
for line in '- arm64: every path' '- arm64:*: every path' '- arm64:*/*: every path' '- arm64:**: every path' '- arm64:?: every path' '- arm64:[a-z]*/[a-z]*: every path' '- arm64:usr/local/one two: ambiguous selector'; do
  printf '## Conformance deviations\n%s\n' "$line" > "$w/INGREDIENTS.md"
  if sh "$S" "$w" >/dev/null 2>&1; then echo "FAIL: [$line] must be refused"; exit 1; fi
done
printf '## Conformance deviations\n- arm64:usr/local/mavergreen/cmake/*: developers on Apple Silicon run it\n' > "$w/INGREDIENTS.md"
sh "$S" "$w" | grep -qx 'arm64 usr/local/mavergreen/cmake/\* developers on Apple Silicon run it' || { echo "FAIL: an install-path glob is an arm64 scope"; exit 1; }
# spec: SKILL.md "Family conventions" check 37 -- arm64-pure-go is an arm64 declaration that
#       conformance proves statically, so it names install paths as narrowly as arm64 does.
for line in '- arm64-pure-go: every path' '- arm64-pure-go:*: every path' '- arm64-pure-go:*/*: every path'; do
  printf '## Conformance deviations\n%s\n' "$line" > "$w/INGREDIENTS.md"
  if sh "$S" "$w" >/dev/null 2>&1; then echo "FAIL: [$line] must be refused"; exit 1; fi
done
printf '## Conformance deviations\n- arm64-pure-go:usr/local/mavergreen/fleet/bin/*: maintainers run fleet on Apple Silicon\n' > "$w/INGREDIENTS.md"
sh "$S" "$w" | grep -qx 'arm64-pure-go usr/local/mavergreen/fleet/bin/\* maintainers run fleet on Apple Silicon' || { echo "FAIL: an install-path glob is an arm64-pure-go scope"; exit 1; }
# spec: SKILL.md "Artifact conformance" -- go-trimpath names the Go binaries it excuses, never all of them.
for line in '- go-trimpath: every binary' '- go-trimpath:*: every binary' '- go-trimpath:*/*: every binary' \
  '- go-trimpath:bin/go: needs a reason and exit' '- go-trimpath:bin/go: reason; exit: '; do
  printf '## Conformance deviations\n%s\n' "$line" > "$w/INGREDIENTS.md"
  if sh "$S" "$w" >/dev/null 2>&1; then echo "FAIL: [$line] must be refused"; exit 1; fi
done
printf '## Conformance deviations\n- go-trimpath:usr/local/mavergreen/go126/bin/*: make.bash builds the toolchain; exit: when it passes -trimpath\n' > "$w/INGREDIENTS.md"
sh "$S" "$w" | grep -qx 'go-trimpath usr/local/mavergreen/go126/bin/\* make.bash builds the toolchain; exit: when it passes -trimpath' || { echo "FAIL: an install-path glob is a go-trimpath scope"; exit 1; }
for line in '- cxxabi: a bare cxxabi deviation; exit: never' '- cxxabi:*: every path; exit: never' '- cxxabi:*/*: every path; exit: never' '- cxxabi:**: every path; exit: never'; do
  printf '## Conformance deviations\n%s\n' "$line" > "$w/INGREDIENTS.md"
  if out="$(sh "$S" "$w" 2>&1)"; then echo "FAIL: a bare cxxabi deviation is refused: [$line] got: $out"; exit 1; fi
  printf '%s\n' "$out" | grep -q 'cxxabi:<install-path glob>' || { echo "FAIL: refusing [$line] names the form: $out"; exit 1; }
done
printf '## Conformance deviations\n- cxxabi:usr/local/mavergreen/libcxx22/lib/libc++abi.1.dylib: the family runtime; exit: none, it is the runtime\n' > "$w/INGREDIENTS.md"
sh "$S" "$w" | grep -qx 'cxxabi usr/local/mavergreen/libcxx22/lib/libc++abi.1.dylib the family runtime; exit: none, it is the runtime' || { echo "FAIL: an install-path glob is a cxxabi scope; got: $(sh "$S" "$w" 2>&1)"; exit 1; }
# spec: scripts/policy/explain/compat-exception-scoped.md -- a scoped runtime exception records a reason and its retirement condition.
for line in '- cxxabi:bin/tool: vendor runtime' '- cxxabi:bin/tool: vendor runtime; exit:' \
            '- cxxabi:bin/tool: ; exit: replace it' '- cxxabi:lib/vendor path: a runtime; exit: replace it';do
  printf '## Conformance deviations\n%s\n' "$line" > "$w/INGREDIENTS.md"
  if sh "$S" "$w" > "$w/out" 2> "$w/error";then echo "FAIL: [$line] must be refused";exit 1;fi
  grep -q 'cxxabi' "$w/error"
done
for reason in 'A vendor runtime; exit: link the family runtime.' \
              'The released family forwarder. Exit when the checker recognizes the runtime identity.' \
              'This is the verified family ABI forwarder. Retire with the matching libcxx22 declaration.';do
  printf '## Conformance deviations\n- cxxabi:lib/libc++abi.1.dylib: %s\n' "$reason" > "$w/INGREDIENTS.md"
  sh "$S" "$w" | grep -qxF "cxxabi lib/libc++abi.1.dylib $reason"
done
# spec: scripts/policy/explain/exception-scoped.md -- identity and artifact-neighbor exceptions must select actual subjects.
for declaration in '- version: every package' '- floor:?: every feed' '- bundle-id:[a-z]*: every identifier' \
                   '- install-path:Library/Bad Place/*: truncated scope' '- registry-read: every source path';do
  printf '## Conformance deviations\n%s\n' "$declaration" > "$w/INGREDIENTS.md"
  if sh "$S" "$w" > "$w/out" 2> "$w/error";then echo "FAIL: [$declaration] must be refused";exit 1;fi
done
# spec: SKILL.md "Conformance deviations" (build-equivalence) -- build-equivalence and build-equivalence-interface name the payload
#       paths they excuse; a bare form or a glob of nothing but wildcards would excuse every difference.
for kind in build-equivalence build-equivalence-interface; do
  for line in "- $kind: everything" "- $kind:*: everything" "- $kind:*/?: everything"; do
    printf '## Conformance deviations\n%s\n' "$line" > "$w/INGREDIENTS.md"
    if out="$(sh "$S" "$w" 2>&1)"; then echo "FAIL: [$line] must be refused"; exit 1; fi
    printf '%s\n' "$out" | grep -q -- "- $kind:<payload-path glob>: <reason; revisit: " || { echo "FAIL: refusing [$line] names the form: $out"; exit 1; }
  done
  printf '## Conformance deviations\n- %s:usr/local/mavergreen/rust/*: crate hashes follow the build triple\n' "$kind" > "$w/INGREDIENTS.md"
  sh "$S" "$w" | grep -qx "$kind usr/local/mavergreen/rust/\\* crate hashes follow the build triple" || { echo "FAIL: a payload-path glob is a $kind scope; got: $(sh "$S" "$w" 2>&1)"; exit 1; }
done
# spec: SKILL.md "Standalone archive" -- standalone-text names the archive paths whose text it excuses;
#       a bare form or a glob of nothing but wildcards would excuse every script in the archive.
for line in '- standalone-text: every script' '- standalone-text:*: every script' '- standalone-text:*/*: every script'; do
  printf '## Conformance deviations\n%s\n' "$line" > "$w/INGREDIENTS.md"
  if out="$(sh "$S" "$w" 2>&1)"; then echo "FAIL: [$line] must be refused"; exit 1; fi
  printf '%s\n' "$out" | grep -q -- '- standalone-text:<archive-path glob>: <reason>' || { echo "FAIL: refusing [$line] names the form: $out"; exit 1; }
done
printf '## Conformance deviations\n- standalone-text:src/crypto/x509/root_keychainunion_darwin*.go: CA paths the built programs read\n' > "$w/INGREDIENTS.md"
sh "$S" "$w" | grep -qx 'standalone-text src/crypto/x509/root_keychainunion_darwin\*.go CA paths the built programs read' || { echo "FAIL: an archive-path glob is a standalone-text scope; got: $(sh "$S" "$w" 2>&1)"; exit 1; }
# spec: SKILL.md "Standalone archive" -- standalone-install-name names the dylibs whose absolute
#       install name it lets stand; a bare form or a glob of nothing but wildcards would excuse every dylib.
for line in '- standalone-install-name: every dylib' '- standalone-install-name:*: every dylib' '- standalone-install-name:*/*: every dylib'; do
  printf '## Conformance deviations\n%s\n' "$line" > "$w/INGREDIENTS.md"
  if out="$(sh "$S" "$w" 2>&1)"; then echo "FAIL: [$line] must be refused"; exit 1; fi
  printf '%s\n' "$out" | grep -q -- '- standalone-install-name:<archive-path glob>: <reason>' || { echo "FAIL: refusing [$line] names the form: $out"; exit 1; }
done
printf '## Conformance deviations\n- standalone-install-name:*/libcxx22/lib/libc++abi.1.dylib: one libc++abi per process\n' > "$w/INGREDIENTS.md"
sh "$S" "$w" | grep -qxF 'standalone-install-name */libcxx22/lib/libc++abi.1.dylib one libc++abi per process' || { echo "FAIL: an archive-path glob is a standalone-install-name scope; got: $(sh "$S" "$w" 2>&1)"; exit 1; }
# spec: SKILL.md "Family conventions" check 23 -- staged-by names the pinned library whose release
#       stages the pkg; the gate reads components/<library>/version, so the scope is one repo name.
for line in '- staged-by: the library stages it' '- staged-by:*: every library' '- staged-by:golang-*: a glob' '- staged-by:components/golang-port: a path'; do
  printf '## Conformance deviations\n%s\n' "$line" > "$w/INGREDIENTS.md"
  if out="$(sh "$S" "$w" 2>&1)"; then echo "FAIL: [$line] must be refused"; exit 1; fi
  printf '%s\n' "$out" | grep -q -- '- staged-by:<library>: <reason>' || { echo "FAIL: refusing [$line] names the form: $out"; exit 1; }
done
printf '## Conformance deviations\n- staged-by:golang-port: its build/package.sh stages the pkg\n' > "$w/INGREDIENTS.md"
sh "$S" "$w" | grep -qx 'staged-by golang-port its build/package.sh stages the pkg' || { echo "FAIL: a library name is a staged-by scope; got: $(sh "$S" "$w" 2>&1)"; exit 1; }
mkdir "$w/failing-reader"
printf '#!/bin/sh\nexit 42\n' > "$w/failing-reader/sed"; chmod +x "$w/failing-reader/sed"
rc=0; PATH="$w/failing-reader:$PATH" sh "$S" "$w" > "$w/failed-out" 2> "$w/failed-err" || rc=$?
[ "$rc" = 2 ] && [ ! -s "$w/failed-out" ] || { echo "FAIL: failed deviation reader became empty success ($rc)"; exit 1; }
echo "PASS: deviations"
