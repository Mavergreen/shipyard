#!/usr/bin/env bats
# platform: host-agnostic
# spec: claude-plugins/mavergreen/skills/mavergreen-conventions/SKILL.md "SDK pinning"

setup() {
  S="$BATS_TEST_DIRNAME/../scripts/macho-slices.sh"
  CL="$(sh "$BATS_TEST_DIRNAME/../scripts/fetch_clang22.sh" "$BATS_TEST_DIRNAME/../components/clang22")"
  LIPO="$CL/bin/llvm-lipo"; OTOOL="$CL/bin/llvm-otool"
  export LIPO OTOOL
  S9="$(sh "$BATS_TEST_DIRNAME/../scripts/fetch_sdk.sh")"
  WORK="$(mktemp -d "${TMPDIR:-/tmp}/macho_slices.XXXXXX")"
  printf 'int main(void){return 0;}\n' > "$WORK/m.c"
  cc22 x86_64-apple-macos10.9 "$S9" 10.9 10.9 "$WORK/m.c" -o "$WORK/x109"
  if "$CL/bin/clang" -print-targets | grep -q aarch64; then
    S11="$(sh "$BATS_TEST_DIRNAME/../scripts/fetch_sdk.sh" --arch arm64)"
    cc22 arm64-apple-macos11.0 "$S11" 11.0 11.3 "$WORK/m.c" -o "$WORK/a113"
    "$LIPO" -create "$WORK/x109" "$WORK/a113" -output "$WORK/fat"
  fi
}
cc22() {  # $1 target  $2 sysroot  $3 minos  $4 sdk  then clang arguments
  _t="$1"; _r="$2"; _m="$3"; _s="$4"; shift 4
  "$CL/bin/clang" --no-default-config -Wno-unused-command-line-argument -fuse-ld=lld --ld-path="$CL/bin/ld64.lld" -target "$_t" -isysroot "$_r" "-Wl,-platform_version,macos,$_m,$_s" "$@"
}
need_fat() { [ -f "$WORK/fat" ] || skip "this clang22 has no arm64 target (the 10.9 native build is x86_64 only)"; }
teardown() { [ -z "${WORK:-}" ] || rm -rf "$WORK"; }

@test "a thin x86_64 binary: one line, its recorded minos and sdk" {
  run sh "$S" "$WORK/x109"
  [ "$status" -eq 0 ]
  [ "$output" = "x86_64 EXECUTE 10.9 10.9" ]
}

@test "a fat binary: one line per slice, LC_BUILD_VERSION's minos not the linker's version" {
  need_fat
  run sh "$S" "$WORK/fat"
  [ "$status" -eq 0 ]
  [[ "$output" == *"x86_64 EXECUTE 10.9 10.9"* ]] || false
  [[ "$output" == *"arm64 EXECUTE 11.0 11.3"* ]] || false
  [ "$(printf '%s\n' "$output" | wc -l | tr -d ' ')" -eq 2 ]
}

@test "a static archive: members report OBJECT" {
  cc22 x86_64-apple-macos10.9 "$S9" 10.9 10.9 -c "$WORK/m.c" -o "$WORK/m.o"
  "$CL/bin/llvm-ar" rcs "$WORK/libm.a" "$WORK/m.o"
  run sh "$S" "$WORK/libm.a"
  [ "$status" -eq 0 ]
  [[ "$output" == "x86_64 OBJECT 10.9 "* ]] || false
}

@test "fat Cortex-M files and archives: every slice named as Apple's lipo does, from the fat header, not lipo's names" {
  . "$BATS_TEST_DIRNAME/lib/fat-fixtures.sh"
  set --
  for st in 14 15 16 17 20; do
    thin32 12 "$st" "$WORK/s$st.o"; "$CL/bin/llvm-ar" rcs "$WORK/s$st.a" "$WORK/s$st.o"
    set -- "$@" "$WORK/s$st"
  done
  mkfat 32 "$WORK/fatarm.o" "$WORK/s14.o" "$WORK/s15.o" "$WORK/s16.o" "$WORK/s17.o" "$WORK/s20.o"
  "$LIPO" -create "$WORK/s14.a" "$WORK/s15.a" "$WORK/s16.a" "$WORK/s17.a" "$WORK/s20.a" -output "$WORK/fatarm.a"
  for f in fatarm.o fatarm.a; do
    run sh "$S" "$WORK/$f"
    [ "$status" -eq 0 ]
    [ "$(printf '%s\n' "$output" | LC_ALL=C sort | tr '\n' ' ')" = "12:20 OBJECT - - armv6m OBJECT - - armv7em OBJECT - - armv7m OBJECT - - armv8m.main OBJECT - - " ]
  done
  thin64 16777228 2 "$WORK/a.o"; thin64 16777223 3 "$WORK/x.o"; mkfat 64 "$WORK/fat64.o" "$WORK/x.o" "$WORK/a.o"
  run sh "$S" "$WORK/fat64.o"
  [ "$status" -eq 0 ]
  [ "$output" = "x86_64 OBJECT - -
arm64e OBJECT - -" ]
  # spec: scripts/macho-slices.sh -- a fat magic lipo -info refuses is still "not Mach-O", exit 1, as before
  head -c 40 "$WORK/fatarm.o" > "$WORK/trunc.o"
  run sh "$S" "$WORK/trunc.o"
  [ "$status" -eq 1 ]
}

@test "not Mach-O: exit 1" {
  printf 'hello\n' > "$WORK/t"
  run sh "$S" "$WORK/t"
  [ "$status" -eq 1 ]
}

@test "LIPO and OTOOL name the readers it runs, with the same answer" {
  need_fat
  mkdir -p "$WORK/readers"
  for pair in "lipo:$LIPO" "otool:$OTOOL"; do
    t="${pair%%:*}"; real="${pair#*:}"
    printf '#!/bin/sh\necho "%s $1" >> "%s/readers.log"\nexec "%s" "$@"\n' "$t" "$WORK" "$real" > "$WORK/readers/$t"
    chmod +x "$WORK/readers/$t"
  done
  run env LIPO="$WORK/readers/lipo" OTOOL="$WORK/readers/otool" sh "$S" "$WORK/fat"
  [ "$status" -eq 0 ]
  [[ "$output" == *"x86_64 EXECUTE 10.9 10.9"* ]] || false
  [[ "$output" == *"arm64 EXECUTE 11.0 11.3"* ]] || false
  grep -qx 'lipo -info' "$WORK/readers.log"
  [ "$(grep -c -- -thin "$WORK/readers.log")" -eq 0 ]
  grep -qx 'otool -hv' "$WORK/readers.log"
  grep -qx 'otool -l' "$WORK/readers.log"
}

@test "an OTOOL that fails only for -l fails closed (exit 4), not as a slice with no version" {
  printf '#!/bin/sh\ncase "$1" in -l) echo "otool: -l broke" >&2; exit 1 ;; esac\nexec "%s" "$@"\n' "$OTOOL" > "$WORK/otool-nol"
  chmod +x "$WORK/otool-nol"
  run env OTOOL="$WORK/otool-nol" sh "$S" "$WORK/x109"
  [ "$status" -eq 4 ]
  [[ "$output" == *"-l could not read"* ]] || false
  [[ "$output" == *"otool: -l broke"* ]] || false
}

@test "an OTOOL that fails only for -hv, on a file LIPO read, fails closed (exit 4)" {
  printf '#!/bin/sh\ncase "$1" in -hv) echo "otool: -hv broke" >&2; exit 1 ;; esac\nexec "%s" "$@"\n' "$OTOOL" > "$WORK/otool-nohv"
  chmod +x "$WORK/otool-nohv"
  for f in x109 fat; do
    [ -f "$WORK/$f" ] || continue
    run env OTOOL="$WORK/otool-nohv" sh "$S" "$WORK/$f"
    [ "$status" -eq 4 ]
    [[ "$output" == *"-hv could not read"* ]] || false
    [[ "$output" == *"otool: -hv broke"* ]] || false
  done
}

@test "a Java class file (cafebabe) is not Mach-O: exit 1" {
  printf '\312\376\272\276\000\000\000\064junk' > "$WORK/C.class"
  run sh "$S" "$WORK/C.class"
  [ "$status" -eq 1 ]
}

@test "a LIPO or OTOOL that cannot run is exit 4 naming it; a non-Mach-O file stays exit 1" {
  run env LIPO=/nonexistent/lipo sh "$S" "$WORK/x109"
  [ "$status" -eq 4 ]
  [[ "$output" == *"/nonexistent/lipo"* ]] || false
  run env OTOOL=/nonexistent/otool sh "$S" "$WORK/x109"
  [ "$status" -eq 4 ]
  [[ "$output" == *"/nonexistent/otool"* ]] || false
  printf 'hello\n' > "$WORK/t"
  run sh "$S" "$WORK/t"
  [ "$status" -eq 1 ]
}

# spec: scripts/macho-slices.sh "fails closed" -- a LIPO that dies by a signal is a reader that died, not a file that is
#       not Mach-O: apt's llvm-lipo 21.1.8 segfaults on librecaulk.a's LLVM IR members, and exit 1 read that as nothing
@test "a LIPO killed by a signal fails closed (exit 4) naming it, not as not-Mach-O" {
  printf '#!/bin/sh\necho "lipo: Stack dump:" >&2\nkill -SEGV $$\n' > "$WORK/lipo-segv"
  chmod +x "$WORK/lipo-segv"
  run env LIPO="$WORK/lipo-segv" sh "$S" "$WORK/x109"
  [ "$status" -eq 4 ]
  [[ "$output" == *"lipo-segv -info"*"signal"* ]] || false
  [[ "$output" == *"lipo: Stack dump:"* ]] || false
  printf '#!/bin/sh\nexit 1\n' > "$WORK/lipo-no"
  chmod +x "$WORK/lipo-no"
  run env LIPO="$WORK/lipo-no" sh "$S" "$WORK/x109"
  [ "$status" -eq 1 ]
}
