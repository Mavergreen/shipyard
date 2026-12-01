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
printf 'PASS: package-inputs\n'
