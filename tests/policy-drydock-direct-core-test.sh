#!/bin/sh
# platform: host-agnostic
# spec: scripts/policy/drydock-direct-core.sh -- symbol definitions and mentions alone cannot witness the reviewed direct calls.
set -eu
here=$(CDPATH='' cd "$(dirname "$0")/.." && pwd -P)
w=$(mktemp -d "${TMPDIR:-/tmp}/drydock-direct-core-test.XXXXXX")
trap 'rm -rf "$w"' EXIT
awk_check() { awk -v arch="$1" -f "$here/scripts/policy/drydock-direct-core.awk" "$2"; }
cat > "$w/disassembly" <<'EDGE'
0000000100001000 <_main>:
100001020: callq <_me_run>
0000000100003000 <_me_run>:
100003020: callq <_me_statements>
0000000100005000 <_me_statements>:
100005020: callq <_me_apply>
0000000100006000 <_me_apply>:
100006020: callq <_mr_apply_image>
EDGE
awk_check x86_64 "$w/disassembly"
sed 's/callq /bl /' "$w/disassembly" > "$w/arm"
awk_check arm64 "$w/arm"
sed 's/callq <_me_apply>/callq *%rax # <_me_apply>/' "$w/disassembly" > "$w/indirect"
if awk_check x86_64 "$w/indirect";then exit 1;fi
sed 's/100005020: bl <_me_apply>/100005020: b <_me_apply+0x10>/' "$w/arm" > "$w/interior"
if awk_check arm64 "$w/interior";then exit 1;fi
printf 'different bytes\n' > "$w/not-a-release.pkg"
rc=0
sh "$here/scripts/policy/drydock-direct-core.sh" x86_64 "$w" "$w/not-a-release.pkg" "$w/not-a-release.pkg" \
  > "$w/out" 2> "$w/error" || rc=$?
[ "$rc" = 2 ] && [ ! -s "$w/out" ] && grep -Fq 'package differs from the reviewed Drydock v0.10.0 release' "$w/error"
printf 'PASS: policy-drydock-direct-core\n'
