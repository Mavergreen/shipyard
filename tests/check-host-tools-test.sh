#!/bin/sh
# platform: host-agnostic
#   usage: check-host-tools-test.sh
#          Every case asserts check-host-tools.sh's EXIT STATUS on a one-purpose fixture repo.
# spec: claude-plugins/mavergreen/skills/mavergreen-conventions/SKILL.md check 22
set -eu
here="$(cd "$(dirname "$0")" && pwd)"
S="$here/../scripts/check-host-tools.sh"
_tmp="${TMPDIR:-/tmp}"
work="$(mktemp -d "${_tmp%/}/check-host-tools-test.XXXXXX")"; trap 'rm -rf "$work"' EXIT
AGN='# platform: host-agnostic'
MAC='# platform: macOS-only -- a fixture'
T="$(printf '\t')"

# spec: scripts/check-host-tools.sh -- it asks git what is tracked, so each fixture is a real
#       checkout. $1 = dir; the rest are "path<TAB>content" pairs, content printf-expanded. One
#       host-agnostic baseline script adopts the split, so a case fails only for what it adds.
mk() {
  d="$work/$1"; shift; mkdir -p "$d/scripts"
  printf '#!/bin/sh\n%s\necho ok\n' "$AGN" > "$d/scripts/base.sh"
  for pc in "$@"; do
    p="${pc%%"$T"*}"; c="${pc#*"$T"}"
    mkdir -p "$d/$(dirname "$p")"; printf "$c" > "$d/$p"
  done
  (cd "$d" && git init -q && git add -A) >/dev/null 2>&1
}
passes() {  # $1 = fixture, $2 = why
  (cd "$work/$1" && sh "$S" >/dev/null 2>&1) || { echo "FAIL: $2 -- should pass:"; (cd "$work/$1" && sh "$S" 2>&1 | sed 's/^/    | /') || return 1; exit 1; }
}
fails() {  # $1 = fixture, $2 = why
  if (cd "$work/$1" && sh "$S" >/dev/null 2>&1); then echo "FAIL: $2 -- should fail"; exit 1; fi
}

mk ok; passes ok "an adopted repo whose one script is clean"

mkdir -p "$work/none/scripts"; printf '#!/bin/sh\necho hi\n' > "$work/none/scripts/x.sh"
(cd "$work/none" && git init -q && git add -A) >/dev/null 2>&1 || exit 1
passes none "a repo where no script declares a host has not adopted the split"
if (cd "$work/none" && sh "$S" --required >/dev/null 2>&1); then echo "FAIL: --required must fail a repo that has not adopted the split"; exit 1; fi

mk undeclared "scripts/new.sh${T}#!/bin/sh\necho hi\n"
fails undeclared "D1: an undeclared script in an adopted repo is an error, never assumed host-agnostic"
mkdir "$work/undeclared/subdir"
if (cd "$work/undeclared/subdir" && sh "$S" >/dev/null 2>&1); then
  echo "FAIL: checking from a subdirectory must still cover the whole tracked checkout"
  exit 1
fi
mk unicode
git -C "$work/unicode" config core.precomposeunicode false
printf '#!/bin/sh\necho hi\n' > "$work/unicode/scripts/café.sh"
git -C "$work/unicode" add -A
fails unicode "a UTF-8 script in an adopted repo is checked"

mk quoted
tab_path="$work/quoted/scripts/tab${T}name.sh"
printf '#!/bin/sh\necho hi\n' > "$tab_path"
git -C "$work/quoted" add -- "$tab_path"
rc=0
out="$(cd "$work/quoted" && sh "$S" 2>&1)" || rc=$?
[ "$rc" -eq 2 ] && printf '%s\n' "$out" | grep -q 'cannot inspect a quoted tracked path' \
  || { echo "FAIL: unmeasurable tracked names block instead of passing"; exit 1; }

# spec: scripts/check-host-tools.sh -- root paths stay file operands for both host-tool entry points.
for script in --probe.py probe=helper.py; do
  mk operands
  printf '%s\n' "$AGN" 'pass' > "$work/operands/$script"
  git -C "$work/operands" add -- "$script"
  passes operands "a host-declared root script with a tool-shaped name ($script)"
  printf '%s\n' "$AGN" 'otool - L' > "$work/operands/$script"
  rc=0
  out="$(cd "$work/operands" && sh "$here/../scripts/policy/host-tools-declarations.sh" --required </dev/null 2>&1)" || rc=$?
  [ "$rc" -eq 1 ] && printf '%s\n' "$out" | grep -F -- "check-host-tools: $script:2:" >/dev/null \
    || { echo "FAIL: the host policy must inspect and name $script: $out"; exit 1; }
  git -C "$work/operands" rm -f -- "$script" >/dev/null
done

mk late "scripts/late.sh${T}#!/bin/sh\necho hi\n$AGN\n"
fails late "a declaration below the first line of code is not a header declaration"
mk twice "scripts/twice.sh${T}#!/bin/sh\n$AGN\n$MAC\necho hi\n"
fails twice "a script declaring both hosts"
(cd "$work/twice" && sh "$S" 2>&1 || true) | grep -q 'more than once' || { echo "FAIL: two declarations must be named as two, not as none"; exit 1; }
mk noreason "scripts/nr.sh${T}#!/bin/sh\n# platform: macOS-only\notool -L x\n"
fails noreason "macOS-only with no reason is not a declaration"

mk agnotool "scripts/a.sh${T}#!/bin/sh\n$AGN\notool -L x\n"
fails agnotool "a host-agnostic script running otool"
mk macotool "scripts/m.sh${T}#!/bin/sh\n$MAC\notool -L x\n"
passes macotool "a macOS-only script may run otool"

# spec: SKILL.md check 22 -- the three shapes check 18 provably cannot see, each on its own.
#       Each fixture is found by exactly one listing rule: no "#!" on the .bats (most of
#       shipyard's have none) or the executable, and no execute bit on the "#!" file.
mk bats "tests/t.bats${T}$AGN\n@test \"t\" {\n  run otool -L x\n}\n"
fails bats "a .bats file"
mk testsh "tests/t-test.sh${T}$AGN\notool -L x\n"
fails testsh "a tests/*.sh file"
mk extless "bin/tool${T}$AGN\notool -L x\n"
chmod +x "$work/extless/bin/tool"; (cd "$work/extless" && git add -A) >/dev/null 2>&1 || exit 1
fails extless "an extensionless executable"
mk compiled "tests/fixture.macho${T}\317\372\355\376\007\000\000\001\nnot a script\n"
chmod +x "$work/compiled/tests/fixture.macho"; (cd "$work/compiled" && git add -A) >/dev/null 2>&1 || exit 1
passes compiled "a tracked-executable binary (a NUL byte, no #!) is compiled, not a script, and declares nothing"
(cd "$work/compiled" && sh "$S" 2>&1) | grep -q '1 tracked scripts' \
  || { echo "FAIL: a compiled executable must not be counted as a script: $(cd "$work/compiled" && sh "$S" 2>&1)"; exit 1; }
mk latin1exe "bin/tool${T}$AGN\necho caf\351\notool -L x\n"
chmod +x "$work/latin1exe/bin/tool"; (cd "$work/latin1exe" && git add -A) >/dev/null 2>&1 || exit 1
out="$(cd "$work/latin1exe" && LC_ALL=en_US.UTF-8 sh "$S" 2>&1 || true)"
printf '%s\n' "$out" | grep -q 'bin/tool:3' \
  || { echo "FAIL: an executable script holding a non-UTF-8 byte is text, not compiled, under a UTF-8 locale too: $out"; exit 1; }
mk shebang "libexec/helper${T}#!/bin/sh\n$AGN\notool -L x\n"
fails shebang "an extensionless, non-executable #! script"
mk extundecl "bin/tool${T}#!/bin/sh\necho hi\n"
fails extundecl "an undeclared extensionless #! script, anywhere in the tree"
mk tmpl "scripts/templates/msc.sh${T}#!/bin/sh\notool -L x\n"
passes tmpl "scripts/templates/ holds other repos' canonical copies (check 17's), not this repo's scripts"

# spec: claude-plugins/mavergreen/skills/mavergreen-conventions/SKILL.md check 22 -- F1: check 17
#       requires a consumer's build/msc.sh to stay byte-identical to $SELF/templates/msc.sh --
#       $SELF is check-host-tools.sh's OWN directory, i.e. shipyard's real scripts/templates/,
#       regardless which fixture repo is under test -- so that copy can carry no declaration of
#       its own; check 22 must skip it by CONTENT, not name.
mk tmplcopy
mkdir -p "$work/tmplcopy/build"
cp "$here/../scripts/templates/msc.sh" "$work/tmplcopy/build/msc.sh"
(cd "$work/tmplcopy" && git add -A) >/dev/null 2>&1 || exit 1
passes tmplcopy "a consumer's build/msc.sh, byte-identical to shipyard's own template, is skipped too"

mk tmplcopydiff
mkdir -p "$work/tmplcopydiff/build"
cat "$here/../scripts/templates/msc.sh" > "$work/tmplcopydiff/build/msc.sh"
printf '# a local edit\n' >> "$work/tmplcopydiff/build/msc.sh"
(cd "$work/tmplcopydiff" && git add -A) >/dev/null 2>&1 || exit 1
fails tmplcopydiff "a build/msc.sh that DIFFERS from the template and declares nothing is not exempt -- the skip is identity, not name"

# spec: scripts/host-tools.awk -- command position, as a shell sees it.
# spec: scripts/policy/explain/host-tools-declared.md -- every supported macOS command must keep a named guard or a macOS-only declaration.
required_mac_tools='otool lipo sw_vers installer pkgutil pkgbuild productbuild codesign xcrun plutil hdiutil sips defaults launchctl softwareupdate system_profiler diskutil PlistBuddy'
mk required-mac-tools
tool_fixture=$work/required-mac-tools/scripts/native-tools.sh
printf '#!/bin/sh\n%s\n' "$AGN" > "$tool_fixture"
for mac_tool in $required_mac_tools;do
  printf '%s --fixture\n' "$mac_tool" >> "$tool_fixture"
done
git -C "$work/required-mac-tools" add -- scripts/native-tools.sh
if out="$(cd "$work/required-mac-tools" && sh "$S" --required 2>&1)";then
  echo 'FAIL: missing host guards passed the ordinary audit'
  exit 1
fi
for mac_tool in $required_mac_tools;do
  printf '%s\n' "$out" | grep -Fq "declares itself host-agnostic but runs $mac_tool," ||
    { printf 'FAIL: missing host guard for %s was not reported\n%s\n' "$mac_tool" "$out";exit 1; }
done

n=0
for call in '(otool -L x)' '/usr/bin/otool -L x' 'sudo -u "$u" launchctl list' 'env A=1 otool -L x' \
            'A=1 otool -L x' 'echo "$(otool -L x)"' 'x=`otool -L x`' 'if otool -L x; then :; fi' \
            '! otool -L x' 'true && otool -L x' 'ls | xargs otool -L' '{ otool -L x; }' \
            '/usr/libexec/PlistBuddy -c Print x' 'exec lipo -info x' 'time otool -L x' 'command /usr/bin/otool -L x' 'x="$(true)"; lipo -info x' \
            'case "$1" in a) otool -L x ;; esac' 'n=$((n + 1)) otool -L x'; do
  n=$((n + 1)); mk "call$n"
  printf '#!/bin/sh\n%s\n%s\n' "$AGN" "$call" > "$work/call$n/scripts/c.sh"; (cd "$work/call$n" && git add -A) >/dev/null 2>&1 || exit 1
  fails "call$n" "a call: $call"
done
n=0
for notcall in 'command -v otool >/dev/null' 'echo "use otool to look"' 'otools --help' 'echo $((1 + 2)) lipo' \
               'case "$1" in pkgbuild|productbuild) echo packaging ;; esac' \
               'case "$1" in outer) case "$2" in inner) : ;; esac;; pkgbuild|productbuild) :;; esac' \
               'lipo() { echo stub; }' '# otool -L x' 'echo x  # not run; otool -L x would be' "printf '%%s\\\\n' 'a
otool -L x'"; do
  n=$((n + 1)); mk "notcall$n"
  printf '#!/bin/sh\n%s\n%s\n' "$AGN" "$notcall" > "$work/notcall$n/scripts/c.sh"; (cd "$work/notcall$n" && git add -A) >/dev/null 2>&1 || exit 1
  passes "notcall$n" "not a call: $notcall"
done
mk heredoc "scripts/h.sh${T}#!/bin/sh\n$AGN\ncat <<'EOF2'\notool -L x\nEOF2\necho after\n"
passes heredoc "a heredoc body is payload, not a call"
mk afterheredoc "scripts/h.sh${T}#!/bin/sh\n$AGN\ncat <<EOF2\nx\nEOF2\notool -L x\n"
fails afterheredoc "the line after a heredoc's terminator is code again"

mk guarded "scripts/g.sh${T}#!/bin/sh\n$AGN\n# platform: guarded macOS-only call -- uname\n[ \"\$(uname -s)\" = Darwin ] && sw_vers\n"
passes guarded "a call guarded, and saying so directly above"
mk guardempty "scripts/g.sh${T}#!/bin/sh\n$AGN\n# platform: guarded macOS-only call --   \nsw_vers\n"
fails guardempty "an empty guarded-call comment does not name the guard"
mk guardgap "scripts/g.sh${T}#!/bin/sh\n$AGN\n# platform: guarded macOS-only call -- uname\n\nsw_vers\n"
fails guardgap "the guard comment covers only the line directly below it"
mk guardonce "scripts/g.sh${T}#!/bin/sh\n$AGN\n# platform: guarded macOS-only call -- uname\n[ \"\$(uname -s)\" = Darwin ] && sw_vers\nsw_vers\n"
fails guardonce "the guard comment covers one line, not the rest of the file"
mk guardcomment "scripts/g.sh${T}#!/bin/sh\n$AGN\n# platform: guarded macOS-only call -- uname\n# note\nsw_vers\n"
fails guardcomment "an unrelated comment line between the guard and the call must not keep the guard alive"

# spec: 2026-10-03, drydock's CI -- macOS 26's awk read a byte its UTF-8 locale could not decode
#       ("towc: multibyte conversion failure"), exited 2, and the file was reported unreadable.
mk latin1 "scripts/l.sh${T}#!/bin/sh\n$AGN\necho caf\351\n"
(cd "$work/latin1" && LC_ALL=en_US.UTF-8 sh "$S" >/dev/null 2>&1) \
  || { echo "FAIL: a host-agnostic script holding a non-UTF-8 byte must pass under a UTF-8 locale:"; (cd "$work/latin1" && LC_ALL=en_US.UTF-8 sh "$S" 2>&1 | sed 's/^/    | /') || exit 1; exit 1; }
mk latin1tool "scripts/l.sh${T}#!/bin/sh\n$AGN\necho caf\351\notool -L x\n"
out="$(cd "$work/latin1tool" && LC_ALL=en_US.UTF-8 sh "$S" 2>&1 || true)"
printf '%s\n' "$out" | grep -q 'scripts/l.sh:4' \
  || { echo "FAIL: past a non-UTF-8 byte, under a UTF-8 locale, the otool call must still be found and named: $out"; exit 1; }

out="$(cd "$work/agnotool" && sh "$S" 2>&1 || true)"
printf '%s\n' "$out" | grep -q 'scripts/a.sh:3' || { echo "FAIL: a violation must name file:line: $out"; exit 1; }
out="$(cd "$work/ok" && sh "$here/../scripts/policy/host-tools-declarations.sh" --required 2>&1)"
printf '%s\n' "$out" | grep -q 'whole tree' || { echo "FAIL: the ok line must say it scanned the whole tree: $out"; exit 1; }

# spec: SKILL.md check 22 -- shipyard itself has adopted the split, and must stay adopted.
(cd "$here/.." && sh "$S" --required >/dev/null 2>&1) \
  || { echo "FAIL: shipyard's own tree must pass check-host-tools --required:"; (cd "$here/.." && sh "$S" --required 2>&1 | sed 's/^/    | /') || exit 1; exit 1; }

echo "PASS: check-host-tools"
