#!/bin/sh
# platform: host-agnostic
# spec: scripts/policy/clang-default-config.sh -- test the link plan and opt-out on the actual pinned C and C++ drivers.
set -eu
here=$(CDPATH='' cd "$(dirname "$0")/.." && pwd -P)
w=$(mktemp -d "${TMPDIR:-/tmp}/clang-default-config.XXXXXX"); trap 'rm -rf "$w"' EXIT
checker=$here/scripts/policy/clang-default-config.sh
mkdir -p "$w/compiler/bin"
cat > "$w/compiler/bin/clang" <<'DRIVER'
#!/bin/sh
# platform: host-agnostic
# spec: clang-default-config-test.sh -- produce bad link plans to exercise the operation's verdict boundary.
if [ "${1-}" = --no-default-config ]; then
  printf '%s\n' ' "/tool/ld64.lld" "/scratch/probe-input.o" "-lSystem"'
  exit 0
fi
printf '%s\n' ' "/tool/ld64.lld" "/scratch/probe-input.o" "-lSystem" "/tool/librecaulk.a"'
DRIVER
cp "$w/compiler/bin/clang" "$w/compiler/bin/clang++"
chmod 755 "$w/compiler/bin/clang" "$w/compiler/bin/clang++"
rc=0
sh "$checker" "$w/compiler" > "$w/out" 2> "$w/err" || rc=$?
if [ "$rc" -ne 1 ] || ! grep -qF 'librecaulk.a must follow the object and precede -lSystem' "$w/err"; then
  cat "$w/err"
  printf 'FAIL: expected a rejected default link plan, got exit %s\n' "$rc"
  exit 1
fi
cp "$w/compiler/bin/clang" "$w/template"
sed 's/"-lSystem" "\/tool\/librecaulk.a"/"\/tool\/librecaulk.a" "-lSystem"/
     s/"\/scratch\/probe-input.o" "-lSystem"/"\/scratch\/probe-input.o" "\/tool\/librecaulk-libsystem.a" "-lSystem"/' \
  "$w/template" > "$w/compiler/bin/clang"
cp "$w/compiler/bin/clang" "$w/compiler/bin/clang++"
rc=0
sh "$checker" "$w/compiler" > "$w/out" 2> "$w/err" || rc=$?
if [ "$rc" -ne 1 ] || ! grep -qF -- '--no-default-config must omit the Recaulk inputs' "$w/err"; then
  cat "$w/err"
  printf 'FAIL: expected a rejected probe link plan, got exit %s\n' "$rc"
  exit 1
fi
cat > "$w/compiler/bin/clang" <<'DRIVER'
#!/bin/sh
# platform: host-agnostic
# spec: tests/policy-clang-default-config-test.sh -- report valid link plans but the wrong default when configuration is disabled.
case " $* " in
  *' -c '*)
    triple=x86_64-apple-macosx10.9.0
    [ "${1-}" != --no-default-config ] || triple=arm64-apple-macosx11.0.0
    printf ' "/tool/clang" "-cc1" "-triple" "%s"\n' "$triple" ;;
  *)
    case "${1-}" in
      --no-default-config) printf '%s\n' ' "/tool/ld64.lld" "/scratch/probe-input.o" "-lSystem"';;
      *) printf '%s\n' ' "/tool/ld64.lld" "/scratch/probe-input.o" "/tool/librecaulk.a" "-lSystem"';;
    esac ;;
esac
DRIVER
cp "$w/compiler/bin/clang" "$w/compiler/bin/clang++"
rc=0
sh "$checker" "$w/compiler" > "$w/out" 2> "$w/err" || rc=$?
if [ "$rc" -ne 1 ] || ! grep -qF 'default target arm64-apple-macosx11.0.0 with --no-default-config' "$w/err";then
  cat "$w/err"
  printf 'FAIL: expected a rejected built-in target, got exit %s\n' "$rc"
  exit 1
fi
cl=$(sh "$here/scripts/fetch_clang22.sh" "$here/components/clang22")
sh "$checker" "$cl"
printf 'PASS: policy-clang-default-config\n'
