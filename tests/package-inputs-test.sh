#!/bin/sh
# platform: host-agnostic
# spec: scripts/stage-package-inputs.sh -- original trees are refused before copying or normalization.
set -eu
here="$(CDPATH='' cd "$(dirname "$0")/.." && pwd)"
w="$(mktemp -d "${TMPDIR:-/tmp}/package-inputs.XXXXXX")"; trap 'rm -rf "$w"' EXIT
S="$here/scripts/stage-package-inputs.sh"
V="$here/scripts/validate-package-inputs.sh"
fail() { printf 'FAIL: package-inputs: %s\n' "$*" >&2; exit 1; }
run() { want=$1; shift; rc=0; "$@" > "$w/out" 2> "$w/err" || rc=$?; [ "$rc" = "$want" ] || fail "exit $rc, want $want: $(cat "$w/err")"; }
mkdir -p "$w/prefix/bin" "$w/Example App.app/Contents"
printf 'payload\n' > "$w/prefix/bin/program"; chmod 755 "$w/prefix/bin/program"
ln -s program "$w/prefix/bin/link"
printf '._ bytes\n' > "$w/prefix/._contamination"
run 1 sh "$S" --out "$w/dirty" --copy "$w/prefix" usr/local/mavergreen/widget
[ ! -e "$w/dirty" ] && [ -f "$w/prefix/._contamination" ] || fail 'dirty input was changed or published'
rm "$w/prefix/._contamination"
printf 'sidecar\n' > "$w/Example App.app/Contents/._Info.plist"
run 1 sh "$S" --out "$w/second-dirty" --copy "$w/prefix" usr/local/mavergreen/widget --copy "$w/Example App.app" 'Applications/Example App.app'
[ ! -e "$w/second-dirty" ] || fail 'the first copy published before validating the second input'
rm "$w/Example App.app/Contents/._Info.plist"
run 0 sh "$S" --out "$w/clean" --copy "$w/prefix" usr/local/mavergreen/widget --copy "$w/Example App.app" 'Applications/Example App.app'
cmp -s "$w/prefix/bin/program" "$w/clean/usr/local/mavergreen/widget/bin/program" || fail 'payload bytes changed'
[ -x "$w/clean/usr/local/mavergreen/widget/bin/program" ] || fail 'executable mode changed'
[ "$(readlink "$w/clean/usr/local/mavergreen/widget/bin/link")" = program ] || fail 'symlink changed'
run 2 sh "$S" --out "$w/clean" --copy "$w/prefix" .
[ -f "$w/clean/usr/local/mavergreen/widget/bin/program" ] || fail 'existing output was overwritten'
run 2 sh "$S" --out "$w/overlap" --copy "$w/prefix" usr --copy "$w/prefix" usr/bin
run 2 sh "$S" --out "$w/prefix/inside" --copy "$w/prefix" .
[ ! -e "$w/prefix/inside" ] || fail 'output-inside-input mutated source'
run 2 sh "$S" --out "$w/traversal" --copy "$w/prefix" ../outside
ln -s "$w/prefix" "$w/aliased-input"
run 2 sh "$S" --out "$w/escaped" --copy "$w/aliased-input" .
mkdir "$w/stubs"
printf '#!/bin/sh\nexit 42\n' > "$w/stubs/find"; chmod +x "$w/stubs/find"
run 2 env PATH="$w/stubs:$PATH" sh "$V" "$w/prefix"
rm "$w/stubs/find"
printf '#!/bin/sh\nexit 43\n' > "$w/stubs/cp"; chmod +x "$w/stubs/cp"
run 2 env PATH="$w/stubs:$PATH" sh "$S" --out "$w/failed-copy" --copy "$w/prefix" .
printf 'sidecar\n' > "$w/prefix/._before-copy"
run 1 env PATH="$w/stubs:$PATH" sh "$S" --out "$w/refused-before-cp" --copy "$w/prefix" .
rm "$w/prefix/._before-copy"
[ ! -e "$w/failed-copy" ] || fail 'copy failure published output'
printf 'sidecar\n' > "$w/prefix/._contamination"
chmod 777 "$w/prefix/bin/program"
run 1 sh "$here/scripts/build_component_pkg.sh" --root "$w/prefix" --identifier dev.mavergreen.widget --version 1 --install-location / --out "$w/no.pkg"
[ -w "$w/prefix/bin/program" ] || fail 'input changed unexpectedly'
if ! mode="$(stat -f '%Lp' "$w/prefix/bin/program" 2>/dev/null)"; then
  mode="$(stat -c '%a' "$w/prefix/bin/program")"
fi
[ "$mode" = 777 ] || fail 'component normalized permissions before refusing contamination'
[ ! -e "$w/no.pkg" ] || fail 'component produced a contaminated package'
rm "$w/prefix/._contamination"
ln -s /etc/passwd "$w/prefix/escape"
run 2 sh "$S" --out "$w/link-escape" --copy "$w/prefix" .
[ ! -e "$w/link-escape" ] || fail 'escaping symlink was published'
rm "$w/prefix/escape"
ln -s ../../elsewhere "$w/prefix/bin/escape"
run 2 sh "$S" --out "$w/relative-escape" --copy "$w/prefix" .
rm "$w/prefix/bin/escape"
ln -s .. "$w/prefix/bin/parent"
run 0 sh "$S" --out "$w/internal-dir-link" --copy "$w/prefix" .
[ "$(readlink "$w/internal-dir-link/bin/parent")" = .. ] || fail 'internal directory link changed'
mkdir "$w/publish-stub"
mkfifo "$w/publish-ready" "$w/publish-release"
cat > "$w/publish-stub/mv" <<'STUB'
#!/bin/sh
printf 'ready\n' > "$POLICY_READY"
IFS= read -r release < "$POLICY_RELEASE"
exec "$POLICY_REAL_MV" "$@"
STUB
chmod +x "$w/publish-stub/mv"
POLICY_REAL_MV="$(command -v mv)" POLICY_READY="$w/publish-ready" POLICY_RELEASE="$w/publish-release" PATH="$w/publish-stub:$PATH" sh "$S" --out "$w/concurrent" --copy "$w/prefix" . > "$w/first-out" 2> "$w/first-err" &
publisher=$!
IFS= read -r ready < "$w/publish-ready"
second=0; sh "$S" --out "$w/concurrent" --copy "$w/prefix" . > "$w/second-out" 2> "$w/second-err" || second=$?
printf 'go\n' > "$w/publish-release"
first=0; wait "$publisher" || first=$?
[ "$second" = 2 ] && [ "$first" = 0 ] || fail "concurrent publisher results $first/$second, want 0/2"
[ ! -d "$w/concurrent/root" ] || fail 'second publisher nested a stage into the complete output'
mkdir "$w/held.package-stage-lock"
run 2 sh "$S" --out "$w/held" --copy "$w/prefix" .
[ -d "$w/held.package-stage-lock" ] || fail 'foreign publication reservation was removed'
# spec: scripts/policy/restore-executable-tree.sh -- verify a complete received suite before restoring the declared modes in a separate destination.
restore=$here/scripts/policy/restore-executable-tree.sh
snapshot=$here/scripts/policy/snapshot.sh
mkdir -p "$w/suite/bin" "$w/suite/ariel-tests/vterm"
set -- bin/prospero_test bin/prospero_fonttest bin/prospero-desktop-test bin/ariel_test bin/ariel_fuzzcheck
for probe in "$@";do printf '%s\n' "$probe" > "$w/suite/$probe";chmod 755 "$w/suite/$probe";done
printf 'graphemes\n' > "$w/suite/ariel-tests/grapheme.txt"
printf 'terminal fixture\n' > "$w/suite/ariel-tests/vterm/input.test"
sh "$snapshot" --tree --root "$w/suite" --out "$w/producer.tsv"
cp -pR "$w/suite" "$w/downloaded"
chmod 644 "$w/downloaded"/bin/*
sh "$snapshot" --tree --root "$w/downloaded" --out "$w/downloaded.tsv"
run 0 sh "$restore" "$w/downloaded" "$w/producer.tsv" "$w/restored" "$@"
sh "$snapshot" --tree --root "$w/restored" --out "$w/restored.tsv"
cmp -s "$w/producer.tsv" "$w/restored.tsv" || fail 'restored suite differs from the producer'
for variant in missing extra changed linked;do
 cp -pR "$w/downloaded" "$w/$variant"
 case "$variant" in
  missing) rm "$w/$variant/ariel-tests/grapheme.txt" ;;
  extra) printf 'unselected\n' > "$w/$variant/ariel-tests/extra.txt" ;;
  changed) printf 'different bytes\n' >> "$w/$variant/ariel-tests/grapheme.txt" ;;
  linked) rm "$w/$variant/bin/prospero_test";ln -s ../ariel-tests/grapheme.txt "$w/$variant/bin/prospero_test" ;;
 esac
 run 2 sh "$restore" "$w/$variant" "$w/producer.tsv" "$w/$variant-dest" "$@"
 [ ! -e "$w/$variant-dest" ] || fail "$variant suite was published"
done
mkdir "$w/fail-publish-bin"
cat > "$w/fail-publish-bin/mv" <<'STUB'
#!/bin/sh
[ "$2" != "$FAIL_SUITE_OUTPUT" ] || exit 83
exec "$REAL_SUITE_MV" "$@"
STUB
chmod +x "$w/fail-publish-bin/mv"
# spec: scripts/stage-package-inputs.sh -- the publisher passes a canonical destination to mv, including with a trailing slash in TMPDIR.
failed_output="$(CDPATH='' cd "$w" && pwd -P)/failed-dest"
FAIL_SUITE_OUTPUT="$failed_output" REAL_SUITE_MV="$(command -v mv)" PATH="$w/fail-publish-bin:$PATH" \
 run 2 sh "$restore" "$w/downloaded" "$w/producer.tsv" "$w/failed-dest" "$@"
grep -q 'cannot publish staged inputs' "$w/err"
[ ! -e "$w/failed-dest" ] && [ ! -e "$w/failed-dest.package-stage-lock" ] || fail 'failed publication left output or a lock'
sh "$snapshot" --tree --root "$w/downloaded" --out "$w/downloaded-after.tsv"
cmp -s "$w/downloaded.tsv" "$w/downloaded-after.tsv" || fail 'the downloaded input was changed'
printf 'PASS: package-inputs\n'
