#!/bin/sh
# platform: host-agnostic
#   usage: input-key-test.sh
#          scripts/lib/input-key.sh: input_key / input_key_explain derive an exact content key from a
#          file's "# inputs:" header plus toolchain and host identity. Each case builds its own
#          scratch repo. Exit 0 clean, 1 on failure.
set -eu
here="$(cd "$(dirname "$0")" && pwd)"
LIB="$here/../scripts/lib/input-key.sh"
# spec: scripts/lib/input-key.sh header -- a sourced library cannot name its own file under dash, so
#       the caller says where it lives; the helper:input-key line hashes that file.
INPUT_KEY_LIB="$LIB"; export INPUT_KEY_LIB
unset CC CXX AR NM LIPO LD OTOOL SHIPYARD_KEY_TOOLS SDKROOT FOO_DIR CI SHIPYARD_TEST_DEPTH SHIPYARD_NO_CACHE || true
. "$LIB"

W="$(mktemp -d "${TMPDIR:-/tmp}/input-key-test.XXXXXX")"
trap 'chmod -R u+rwx "$W" 2>/dev/null; rm -rf "$W"' EXIT
fails=0
pass() { printf 'PASS: input-key: %s\n' "$1"; }
fail() { printf 'FAIL: input-key: %s\n' "$1"; fails=$((fails + 1)); }
check() { # name, then a command that must succeed
  _n="$1"; shift
  if "$@"; then pass "$_n"; else fail "$_n"; fi
}
repo() { rm -rf "$W/$1"; mkdir -p "$W/$1"; }
key() { (cd "$W/$1" && input_key "${2:-decl.sh}"); }
explain() { (cd "$W/$1" && input_key_explain "${2:-decl.sh}"); }
decl() { # repo, header lines (printed verbatim, one # inputs: per argument)
  _r="$1"; shift
  { printf '#!/bin/sh\n'; for _l in "$@"; do printf '# inputs: %s\n' "$_l"; done; printf 'echo body\n'; } > "$W/$_r/decl.sh"
}
is_hex64() { case "$1" in *[!0-9a-f]*) return 1;; esac; [ "${#1}" -eq 64 ]; }
# platform: a bare "! cmd" is banned by the portability lint, and "sh -c" would not see the functions --
#           failing REPO REASON runs input_key in-process and wants rc 1 with REASON on stderr.
failing() {
  if _e="$( (cd "$W/$1" && input_key "${3:-decl.sh}") 2>&1 >/dev/null )"; then return 1; fi
  printf '%s\n' "$_e" | grep -q -F -e "$2"
}
differ() { [ "$1" != "$2" ]; }
same_() { [ "$1" = "$2" ]; }

repo sk; echo 1 > "$W/sk/f"; decl sk 'f'
mg="$W/mg"; mkdir -p "$mg/sdk10-9/SDKs/MacOSX10.9.sdk"
echo '<plist>10.9 13F34</plist>' > "$mg/sdk10-9/SDKs/MacOSX10.9.sdk/SDKSettings.plist"
echo '<version>20261202.11</version>' > "$mg/sdk10-9/mavergreen.plist"
s1="$(SHIPYARD_KEY_MAVERGREEN="$mg" key sk)"
echo '<version>20261202.12</version>' > "$mg/sdk10-9/mavergreen.plist"
s2="$(SHIPYARD_KEY_MAVERGREEN="$mg" key sk)"
check sdk-marker-tag-ignored same_ "$s1" "$s2"
echo '<plist>10.9 13F1066</plist>' > "$mg/sdk10-9/SDKs/MacOSX10.9.sdk/SDKSettings.plist"
s3="$(SHIPYARD_KEY_MAVERGREEN="$mg" key sk)"
check sdk-settings-change differ "$s2" "$s3"

repo same; mkdir "$W/same/a"; echo one > "$W/same/a/x.c"; decl same 'a/*.c'
k1="$(key same)"; k2="$(key same)"
check same is_hex64 "$k1"; check same-stable same_ "$k1" "$k2"

echo onf > "$W/same/a/x.c"; k3="$(key same)"
check content differ "$k1" "$k3"

repo rename; mkdir "$W/rename/a"; echo one > "$W/rename/a/x.c"; decl rename 'a/*'
r1="$(key rename)"; mv "$W/rename/a/x.c" "$W/rename/a/y.c"; r2="$(key rename)"
check rename differ "$r1" "$r2"

repo gs; mkdir -p "$W/gs/a/b"; echo 1 > "$W/gs/a/x.c"; echo 2 > "$W/gs/a/b/y.c"
decl gs 'a/*.c'; e="$(explain gs)"
check glob-star sh -c 'echo "$1" | grep -q "  a/x.c\$" && ! echo "$1" | grep -q "a/b/y.c"' sh "$e"
decl gs 'a/**'; e="$(explain gs)"
check glob-dstar sh -c 'echo "$1" | grep -q "  a/x.c\$" && echo "$1" | grep -q "  a/b/y.c\$"' sh "$e"

repo sp; mkdir -p "$W/sp/d i r" "$W/sp/dir"; echo 1 > "$W/sp/d i r/f 1.c"; echo 1 > "$W/sp/dir/f 1.c"
decl sp 'd\ i\ r/**'; ea="$(explain sp | grep -e ' d i r/f 1.c$' | cut -c1-64)"
decl sp 'dir/**'; eb="$(explain sp | grep -e ' dir/f 1.c$' | cut -c1-64)"
check spaces sh -c '[ -n "$1" ] && [ "$1" = "$2" ]' sh "$ea" "$eb"

repo sl; mkdir "$W/sl/a"; echo real > "$W/sl/t.txt"; ln -s ../t.txt "$W/sl/a/l.txt"; decl sl 'a/*'
s1="$(key sl)"; echo changed > "$W/sl/t.txt"; s2="$(key sl)"
check symlink differ "$s1" "$s2"
e="$(explain sl | grep -e ' a/l.txt$' | cut -c1-64)"
check symlink-digest-is-target sh -c '[ "$1" = "$2" ]' sh "$e" "$(ik_sum < "$W/sl/t.txt")"

repo lp; mkdir "$W/lp/a"; echo 1 > "$W/lp/a/x"; ln -s . "$W/lp/a/loop"; decl lp 'a/**'
check symlink-loop failing lp 'symlink loop'
repo l2; mkdir "$W/l2/a" "$W/l2/b"; echo 1 > "$W/l2/a/x"; echo 2 > "$W/l2/b/y"
ln -s ../b "$W/l2/a/l1"; ln -s ../a "$W/l2/b/l2"; decl l2 'a/**'
check symlink-loop-2 failing l2 'symlink loop'
repo l3; mkdir "$W/l3/a" "$W/l3/real"; echo 1 > "$W/l3/real/x"; ln -s ../real "$W/l3/a/r"; ln -s .. "$W/l3/real/up"
decl l3 'a/**'
check symlink-loop-under-link failing l3 'symlink loop'
repo l4; mkdir "$W/l4/d"; echo 1 > "$W/l4/d/x"; ln -s d "$W/l4/dl"; ln -s .. "$W/l4/d/up"; decl l4 '$FOO_DIR/**'
var_root_link() ( FOO_DIR="$W/l4/dl"; failing l4 'symlink loop' )
check symlink-loop-var-root-link var_root_link

repo eg; decl eg 'nope/*'
err="$(cd "$W/eg" && input_key decl.sh 2>&1 >/dev/null)" && rc=0 || rc=$?
check empty-glob sh -c '[ "$1" -eq 1 ] && echo "$2" | grep -q -F "nope/*"' sh "$rc" "$err"

repo ed; mkdir "$W/ed/emptydir"; decl ed 'emptydir/**'
check empty-dir failing ed 'no file matches'

if [ "$(id -u)" -ne 0 ]; then
  repo ur; mkdir "$W/ur/a"; echo 1 > "$W/ur/a/secret.c"; chmod 000 "$W/ur/a/secret.c"; decl ur 'a/*.c'
  err="$(cd "$W/ur" && input_key decl.sh 2>&1 >/dev/null)" && rc=0 || rc=$?
  check unreadable sh -c '[ "$1" -eq 1 ] && echo "$2" | grep -q -F "secret.c"' sh "$rc" "$err"
  repo sd; echo 1 > "$W/sd/f"; decl sd 'f'; mkdir "$W/sdk"; echo '<plist/>' > "$W/sdk/SDKSettings.plist"; chmod 000 "$W/sdk/SDKSettings.plist"
  sdk_unreadable() ( SDKROOT="$W/sdk"; failing sd 'SDKSettings.plist' )
  check unreadable-auto-line sdk_unreadable
else
  printf 'SKIP: input-key: unreadable (running as root)\n'
fi

repo ex; mkdir -p "$W/ex/x"; echo 1 > "$W/ex/x/real.c"; decl ex 'x/**'
x1="$(key ex)"
mkdir -p "$W/ex/x/mc" "$W/ex/x/ModuleCache" "$W/ex/x/deep/mc"; echo 2 > "$W/ex/x/mc/a"; echo 3 > "$W/ex/x/ModuleCache/b"
echo 4 > "$W/ex/x/a.pcm"; echo 5 > "$W/ex/x/deep/mc/c"
check excluded same_ "$x1" "$(key ex)"

repo va; mkdir -p "$W/d1/sub" "$W/d2/sub"; echo 1 > "$W/d1/sub/f"; echo 1 > "$W/d2/sub/f"; decl va '$FOO_DIR/**'
v1="$(cd "$W/va" && FOO_DIR="$W/d1" input_key decl.sh)"; v2="$(cd "$W/va" && FOO_DIR="$W/d2/" input_key decl.sh)"
check var same_ "$v1" "$v2"
e="$(cd "$W/va" && FOO_DIR="$W/d1" input_key_explain decl.sh)"
check var-name sh -c 'echo "$1" | grep -q -F "  \$FOO_DIR/sub/f"' sh "$e"

var_unset() ( unset FOO_DIR; failing va 'unset or empty' )
check var-unset var_unset
var_empty() ( FOO_DIR=; failing va 'unset or empty' )
check var-empty var_empty
repo vb; decl vb '$foo/x'
var_bad() ( foo=/tmp; failing vb 'bad variable' )
check var-bad var_bad

repo dc; echo 1 > "$W/dc/f"; decl dc 'f'; d1="$(key dc)"; echo '# more' >> "$W/dc/decl.sh"; d2="$(key dc)"
check decl differ "$d1" "$d2"

repo tl; echo 1 > "$W/tl/f"; decl tl 'f'; echo 'tool v1' > "$W/tool.bin"; chmod +x "$W/tool.bin"
t0="$(key tl)"; t1="$(cd "$W/tl" && CC="$W/tool.bin" input_key decl.sh)"; echo 'tool v2' > "$W/tool.bin"
t2="$(cd "$W/tl" && CC="$W/tool.bin" input_key decl.sh)"
check tools-set differ "$t0" "$t1"; check tools-content differ "$t1" "$t2"
mkdir -p "$W/tdir/mc"; echo 1 > "$W/tdir/a"; echo 9 > "$W/tdir/mc/z"
u1="$(cd "$W/tl" && SHIPYARD_KEY_TOOLS="$W/tdir" input_key decl.sh)"
echo 9 > "$W/tdir/mc/z2"; u2="$(cd "$W/tl" && SHIPYARD_KEY_TOOLS="$W/tdir" input_key decl.sh)"
echo 2 > "$W/tdir/a"; u3="$(cd "$W/tl" && SHIPYARD_KEY_TOOLS="$W/tdir" input_key decl.sh)"
check tooldir-excluded same_ "$u1" "$u2"; check tooldir-content differ "$u2" "$u3"

e="$(explain tl)"
check host sh -c 'echo "$1" | grep -q "  host:"' sh "$e"
check helper sh -c 'echo "$1" | grep -q "  helper:input-key\$"' sh "$e"

repo ml; echo 1 > "$W/ml/p"; echo 2 > "$W/ml/q"; decl ml 'p' 'q'
e="$(explain ml)"
check multi-line sh -c 'echo "$1" | grep -q "  p\$" && echo "$1" | grep -q "  q\$"' sh "$e"

# spec: scripts/lib/input-key.sh ik_glob "dstar-zero" -- "**/" is zero or more directories, so a
#       file directly under the static prefix is an input too; missing it keys a stale pass.
repo dz; mkdir -p "$W/dz/a/b"; echo 1 > "$W/dz/a/x.c"; echo 2 > "$W/dz/a/b/y.c"; echo 3 > "$W/dz/x.c"
decl dz 'a/**/*.c'; e="$(explain dz)"
check dstar-zero-dirs sh -c 'echo "$1" | grep -q "  a/x.c\$" && echo "$1" | grep -q "  a/b/y.c\$"' sh "$e"
check dstar-zero-dirs-not-top sh -c '! echo "$1" | grep -q "  x.c\$"' sh "$e"
z1="$(key dz)"; echo changed > "$W/dz/a/x.c"; z2="$(key dz)"
check dstar-zero-edit differ "$z1" "$z2"
decl dz '**/*.c'; e="$(explain dz)"
check dstar-zero-top sh -c 'echo "$1" | grep -q "  x.c\$" && echo "$1" | grep -q "  a/b/y.c\$"' sh "$e"

# spec: scripts/lib/input-key.sh ik_toolpath "tools-one-word" -- only the first word of a
#       multi-word tool variable could be keyed (ccache, not the clang it runs), so none is.
repo tw; echo 1 > "$W/tw/f"; decl tw 'f'
tool_multi() ( CC="$W/tool.bin $W/tool.bin"; failing tw 'CC has more than one word; set it to a single path' )
check tools-multi-word tool_multi
mkdir -p "$W/sp ace"; echo 'spaced' > "$W/sp ace/cc1"; chmod +x "$W/sp ace/cc1"
tool_space() ( PATH="$W/sp ace:$PATH"; CC=cc1; failing tw 'CC is a path with a space' )
check tools-path-space tool_space

# spec: scripts/lib/input-key.sh ik_glob "bare-dir" -- a directory named without a glob matches no
#       file, so the reason says what to write instead.
repo bd; mkdir -p "$W/bd/src"; echo 1 > "$W/bd/src/x.c"; decl bd 'src'
check bare-dir failing bd 'src is a directory; use src/**'

# spec: scripts/lib/input-key.sh ik_lines_main "dotdot" -- an input outside the repo (or the $VAR
#       tree) is refused like an absolute one.
repo dd; mkdir -p "$W/dd/a/..x"; echo 1 > "$W/dd/a/x"; echo 1 > "$W/dd/a/..x/f"; echo 1 > "$W/outside"
decl dd '../outside'; check dotdot-lead failing dd '.. in input ../outside'
decl dd 'a/../a/x'; check dotdot-mid failing dd '.. in input a/../a/x'
decl dd 'a/..'; check dotdot-tail failing dd '.. in input a/..'
dotdot_var() ( FOO_DIR="$W/dd/a"; decl dd '$FOO_DIR/../outside'; failing dd '.. in input $FOO_DIR/../outside' )
check dotdot-var dotdot_var
decl dd 'a/..x/*'; check dotdot-name-ok is_hex64 "$(key dd)"

# spec: scripts/lib/input-key.sh ik_lines_main "key-no-inputs" -- a header naming no input would key
#       only the declaring file and the host, so a change to whatever it reads would reuse a stale
#       result; every caller of the key gets the refusal, not only fixture_path.
repo ni; decl ni
check key-no-inputs failing ni 'decl.sh declares no inputs'
explain_refused() { if (cd "$W/ni" && input_key_explain decl.sh) >/dev/null 2>&1; then return 1; fi; return 0; }
check key-no-inputs-explain explain_refused
decl ni ''
check key-no-inputs-empty-line failing ni 'declares no inputs'

# spec: tests/input-key-test.sh "pass-*" -- each case gets its own cache root, and the repo name is fixed so the layout is known.
pass_env() { SHIPYARD_CACHE_ROOT="$W/$1"; SHIPYARD_REPO_NAME=passrepo; export SHIPYARD_CACHE_ROOT SHIPYARD_REPO_NAME; }
# spec: tests/input-key-test.sh "pass-subset" -- refused CMD...: CMD must return exactly 1; a missing function returns 127 and must not pass as a refusal.
refused() { _rc=0; "$@" || _rc=$?; [ "$_rc" -eq 1 ]; }
pass_roundtrip() (
  pass_env rt
  record_pass tests/t.sh keyA || return 1
  pass_recorded tests/t.sh keyA || return 1
  [ -f "$W/rt/passes/passrepo/keyA/t.sh" ] || return 1
  # spec: tests/input-key-test.sh "pass-roundtrip" -- the mktemp file is renamed away, so the key directory holds only the record
  [ "$(ls -A "$W/rt/passes/passrepo/keyA")" = t.sh ]
)
pass_other_key() (
  pass_env ok
  record_pass tests/t.sh keyA || return 1
  refused pass_recorded tests/t.sh keyB || return 1
  [ ! -e "$W/ok/passes/passrepo/keyB" ]
)
pass_subset() (
  pass_env sub
  SHIPYARD_TEST_DEPTH=subset
  refused record_pass tests/t.sh keyA || return 1
  # spec: tests/input-key-test.sh "pass-subset" -- the refusal comes before any directory is made, so the passes tree must not exist
  [ ! -e "$W/sub/passes" ]
)
pass_depth_full() (
  pass_env full
  SHIPYARD_TEST_DEPTH=full
  record_pass tests/t.sh keyA || return 1
  [ -f "$W/full/passes/passrepo/keyA/t.sh" ]
)
pass_ci() (
  pass_env ci
  record_pass tests/t.sh keyA || return 1
  CI=true
  refused pass_recorded tests/t.sh keyA || return 1
  refused record_pass tests/t.sh keyB || return 1
  [ ! -e "$W/ci/passes/passrepo/keyB" ]
)
pass_ci_empty() (
  pass_env cie
  CI=
  record_pass tests/t.sh keyA || return 1
  pass_recorded tests/t.sh keyA
)
pass_no_cache() (
  pass_env nc
  record_pass tests/t.sh keyA || return 1
  SHIPYARD_NO_CACHE=1
  refused pass_recorded tests/t.sh keyA || return 1
  refused record_pass tests/t.sh keyB || return 1
  [ ! -e "$W/nc/passes/passrepo/keyB" ]
)
pass_no_cache_yes() (
  pass_env ncy
  record_pass tests/t.sh keyA || return 1
  SHIPYARD_NO_CACHE=yes
  refused pass_recorded tests/t.sh keyA || return 1
  refused record_pass tests/t.sh keyB || return 1
  [ ! -e "$W/ncy/passes/passrepo/keyB" ]
)
# spec: tests/input-key-test.sh "pass-bad-key" -- an empty, slash-bearing, dot or dotdot KEY is refused by both
#       functions before any directory is made, so the cache root itself must not exist.
pass_bad_key() (
  pass_env bk
  for k in '' '../x' '..' '.' 'a/b'; do
    refused record_pass tests/t.sh "$k" || return 1
    refused pass_recorded tests/t.sh "$k" || return 1
  done
  [ ! -e "$W/bk" ]
)
# spec: tests/input-key-test.sh "pass-bad-test" -- a TEST whose basename is empty, . or .. is refused by both
#       functions before any directory is made, so the cache root itself must not exist.
pass_bad_test() (
  pass_env bt
  for t in '' 'tests/' 'tests/..' '..'; do
    refused record_pass "$t" keyA || return 1
    refused pass_recorded "$t" keyA || return 1
  done
  [ ! -e "$W/bt" ]
)
check pass-roundtrip pass_roundtrip
check pass-other-key pass_other_key
check pass-subset pass_subset
check pass-depth-full pass_depth_full
check pass-ci pass_ci
check pass-ci-empty pass_ci_empty
check pass-no-cache pass_no_cache
check pass-no-cache-yes pass_no_cache_yes
check pass-bad-key pass_bad_key
check pass-bad-test pass_bad_test

if [ "$fails" -ne 0 ]; then echo "FAIL: input-key: $fails case(s)"; exit 1; fi
echo "PASS: input-key"
