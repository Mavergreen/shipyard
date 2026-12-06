#!/bin/sh
# platform: host-agnostic
set -eu
here="$(cd "$(dirname "$0")" && pwd)"
S="$here/../scripts/check-comments.sh"
_tmp="${TMPDIR:-/tmp}"
w="$(mktemp -d "${_tmp%/}/check-comments-test.XXXXXX")"; trap 'rm -rf "$w"' EXIT

ok() {   # $1 = name, stdin = file content; must PASS
  f="$w/$1.sh"; cat > "$f"
  sh "$S" "$f" > "$w/$1.out" 2>&1 || { echo "FAIL $1: expected clean, got: $(cat "$w/$1.out")"; exit 1; }
}
bad() {  # $1 = name, $2 = a string the message must contain, stdin = content; must FAIL
  f="$w/$1.sh"; cat > "$f"
  if sh "$S" "$f" > "$w/$1.out" 2>&1; then echo "FAIL $1: expected a violation, got none"; exit 1; fi
  grep -q "$2" "$w/$1.out" || { echo "FAIL $1: message lacks '$2': $(cat "$w/$1.out")"; exit 1; }
}

ok shebang <<'EOF'
#!/bin/sh
set -eu
EOF

ok directive <<'EOF'
#!/bin/sh
# shellcheck disable=SC2086
echo hi
EOF

ok usage_block <<'EOF'
#!/bin/sh
#   usage: thing.sh --flag VALUE
#          --flag   what it does
set -eu
EOF

ok usage_block_after_blank_lines <<'EOF'
#!/bin/sh

#   usage: thing.sh --flag VALUE
#          --flag   what it does
set -eu
EOF

bad usage_block_mid_file 'before the first line of code' <<'EOF'
#!/bin/sh
set -eu
run_it

#   usage: this is not a contract, it is four hundred words of rationale parked behind a
#          four-letter word, and until now the gate exempted every line of it
#          because "# usage:" appeared somewhere in the file
exit 0
EOF

ok tagged_platform <<'EOF'
#!/bin/sh
# platform: 10.9's BSD mktemp rejects a bare -d
d="$(mktemp -d "${TMPDIR:-/tmp}/x.XXXXXX")"
EOF

ok tagged_spec <<'EOF'
#!/bin/sh
# spec: 2026-09-12 decision 3 -- an automatic publish also requires main
[ "$REF" = refs/heads/main ] || exit 0
EOF

ok tagged_continuation <<'EOF'
#!/bin/sh
# platform: 10.9's BSD sort has no -V, so any version compare must use lib.sh's
#           ver_cmp instead
. ./lib.sh
EOF

ok unbounded_tagged_block <<'EOF'
#!/bin/sh
# platform: the first line carries the tag
#           and the second, third, fourth and fifth lines are argument carrying no platform
#           fact whatsoever, which the gate accepts, because a tag binds the indented lines
#           beneath it and nothing counts them. This is the accepted limit, pinned here so the
#           spec's "honest limit" paragraph describes the code instead of an intention.
echo hi
EOF

# spec: scripts/check-comments.sh -- "spec:" is a pointer to the authority, not a restatement of
#       it, and the TAG LINE ITSELF (never a continuation) must carry something locatable: a
#       path, a known-extension filename, a YYYY-MM-DD name, or a numbered decision/check.
ok spec_citation_path <<'EOF'
#!/bin/sh
# spec: claude-plugins/mavergreen/skills/mavergreen-conventions/SKILL.md decision 2
echo hi
EOF

private_work='.superpowers'
legacy_work='docs/superpowers'
bad spec_private_plan 'spec: cites ignored working material' <<EOF
#!/bin/sh
# spec: $private_work/plans/rebuild.md -- the staged input must be checked
true
EOF

bad spec_private_nested_ledger 'spec: cites ignored working material' <<EOF
#!/bin/sh
# spec: \`../$private_work/sdd/rebuild/progress.md#review\` -- delayed output is normal
true
EOF

bad spec_old_private_spec_root 'spec: cites ignored working material' <<EOF
#!/bin/sh
# spec: $legacy_work/specs/rebuild.markdown:12 -- preserve the authoring route
true
EOF

ok spec_public_authority_mentions_private_path <<EOF
#!/bin/sh
# spec: tests/policy-check-test.sh -- excludes $private_work/plans/rebuild.md
true
EOF

ok spec_citation_check <<'EOF'
#!/bin/sh
# spec: check 14
echo hi
EOF

ok spec_citation_dated_decision <<'EOF'
#!/bin/sh
# spec: 2026-09-12 decision 3
echo hi
EOF

bad spec_citation_prose_only 'needs a locatable citation' <<'EOF'
#!/bin/sh
# spec: this is why the fixture is shaped this way
echo hi
EOF

# spec: scripts/check-comments.sh -- "platform:" is unaffected by the citation rule: it states a
#       fact rather than pointing at one, so free-form prose stays correct there.
ok platform_pure_prose <<'EOF'
#!/bin/sh
# platform: this is a pure prose platform fact with no citation of any kind in it
echo hi
EOF

ok spec_citation_with_continuation <<'EOF'
#!/bin/sh
# spec: check 14 -- the citation is here, on this line
#       and this continuation is free-form prose with no citation in it at all
echo hi
EOF

# spec: scripts/package-pkg.sh writes its generated script inside a <<'PRE' heredoc with 15
#       comment lines in it -- those are payload, not commentary, and flagging or deleting them
#       would ship a broken pkg.
ok heredoc_quoted <<'EOF'
#!/bin/sh
cat > out <<'PRE'
# this is the generated script's own comment
# and this one too
PRE
EOF

ok heredoc_unquoted <<'EOF'
#!/bin/sh
cat > out <<PRE
# still payload even unquoted
PRE
EOF

ok heredoc_dash <<'EOF'
#!/bin/sh
cat > out <<-'PRE'
	# indented terminator form
	PRE
EOF

# spec: publish-release.yml's `{ echo 'files<<EOF'; }` is the real incident -- a quoted
#       "<<WORD" inside a string is not a heredoc, but the scanner once treated "EOF" as a real
#       terminator with no matching close, silently swallowing ~120 lines of genuine comments:
#       exit 0, no output, indistinguishable from "this file is clean".
bad quoted_marker_single 'platform:' <<'EOF'
#!/bin/sh
{ echo 'files<<EOF'; }
# an untagged comment
# and another
EOF

bad quoted_marker_double 'platform:' <<'EOF'
#!/bin/sh
echo "files<<EOF"
# an untagged comment after a double-quoted fake heredoc marker
EOF

# spec: scripts/check-comments.sh takes the LAST real "<<" candidate on a line, so a quoted
#       fake earlier on the same line must neither suppress a real heredoc opener nor be
#       mistaken for it.
ok heredoc_after_quoted_fake <<'EOF'
#!/bin/sh
printf 'x<<EOF' > f <<'REAL'
# this line is payload, not commentary, and must not be flagged
REAL
EOF

# spec: scripts/check-comments.sh -- a shell cannot open a heredoc from a comment, so the scanner
#       must not either. tests/check-comments-test.sh line 80's own "spec:" line, documenting
#       the ORIGINAL bug shape in prose, carries the quoted example plus an incidental possessive
#       elsewhere on the same line, and that extra apostrophe shifted the quote-parity count to
#       EVEN, fooling the counting-only fix into treating the quoted example as a real heredoc.
bad comment_quoted_marker 'platform:' <<'EOF'
#!/bin/sh
# documenting publish-release.yml's bug shape: echo 'files<<EOF' is the trigger
echo hi
# an untagged comment after a comment-embedded QUOTED marker
EOF

bad comment_unquoted_marker 'platform:' <<'EOF'
#!/bin/sh
# see <<EOF below for the unquoted shape, still inside a comment
echo hi
# an untagged comment after a comment-embedded UNQUOTED marker
EOF

# spec: scripts/check-comments.sh -- a canary, not just an instance: assert that a violation
#       AFTER any line containing "<<WORD" (comment or code, quoted or not) is still reported,
#       unless that line legitimately opens a real heredoc. Add a new "<<"-containing shape here
#       whenever a fresh blind spot turns up, rather than only patching the one just found.
bad canary_comment_quoted 'canary comment quoted' <<'EOF'
#!/bin/sh
# echo 'x<<EOF' is quoted, inside a comment
# canary comment quoted
EOF

bad canary_comment_unquoted 'canary comment unquoted' <<'EOF'
#!/bin/sh
# see <<EOF for the unquoted shape, inside a comment
# canary comment unquoted
EOF

bad canary_code_quoted_single 'canary code quoted single' <<'EOF'
#!/bin/sh
echo 'x<<EOF'
# canary code quoted single
EOF

bad canary_code_quoted_double 'canary code quoted double' <<'EOF'
#!/bin/sh
echo "x<<EOF"
# canary code quoted double
EOF

# spec: scripts/check-comments.sh -- an inline shell comment cannot open a heredoc or replace its real delimiter.
bad inline_comment_marker 'canary after inline comment' <<'EOF'
#!/bin/sh
printf '%s\n' '# literal' # <<NOT_A_HEREDOC
# canary after inline comment
EOF

bad inline_comment_after_real_heredoc 'canary after actual payload' <<'EOF'
#!/bin/sh
cat <<'PAYLOAD' # <<NOT_A_HEREDOC
# this is payload, not commentary
PAYLOAD
# canary after actual payload
EOF

ok quoted_hash_before_heredoc <<'EOF'
#!/bin/sh
printf '%s\n' 'a # b' > out <<'PAYLOAD'
# quoted hash is not a comment boundary
PAYLOAD
EOF

bad untagged 'platform:' <<'EOF'
#!/bin/sh
# this explains what the next line does
echo hi
EOF

bad unknown_tag 'propose a new reason' <<'EOF'
#!/bin/sh
# because: I felt like it
echo hi
EOF

bad paragraph_not_continuation 'platform:' <<'EOF'
#!/bin/sh
# platform: 10.9's BSD mktemp rejects a bare -d
# and here is a second unindented line pretending to belong to it
d=1
EOF

bad yaml_untagged 'platform:' <<'EOF'
name: CI
# an untagged comment in a workflow
on: push
EOF

f="$w/loc.sh"; printf '#!/bin/sh\nx=1\n# untagged\n' > "$f"
sh "$S" "$f" > "$w/loc.out" 2>&1 || true
grep -q "loc.sh:3:" "$w/loc.out" \
  || { echo "FAIL location: the message must name the file and line number, or a sweep cannot be driven by it: got $(cat "$w/loc.out")"; exit 1; }

missing="$w/does-not-exist.sh"
rc=0
sh "$S" "$missing" > "$w/missing.out" 2>&1 || rc=$?
[ "$rc" -eq 2 ] \
  || { echo "FAIL missing-path: a path NAMED on the command line that does not exist is a usage error, not a silent skip -- expected exit 2, got $rc: $(cat "$w/missing.out")"; exit 1; }
[ -s "$w/missing.out" ] \
  || { echo "FAIL missing-path: a typo'd or non-matching glob must not produce exit 0 with no output, indistinguishable from a clean directory -- expected non-empty output naming the path, got nothing"; exit 1; }
grep -q "does-not-exist.sh" "$w/missing.out" \
  || { echo "FAIL missing-path: the usage-error output must name the path, or a typo cannot be diagnosed: $(cat "$w/missing.out")"; exit 1; }

spaced="$w/has space"
mkdir -p "$spaced"
printf '#!/bin/sh\nx=1\n# untagged in a path that contains a space\n' > "$spaced/named.sh"
rc=0
sh "$S" "$spaced/named.sh" > "$w/spacedarg.out" 2>&1 || rc=$?
[ "$rc" -eq 1 ] \
  || { echo "FAIL spaced-arg: a named path containing a space must still be scanned -- a word-split file list resolves none of it and reports clean, the silent-no-op every consumer with a spaced checkout would get: expected exit 1, got $rc: $(cat "$w/spacedarg.out")"; exit 1; }
grep -q "named.sh:3:" "$w/spacedarg.out" \
  || { echo "FAIL spaced-arg: expected the untagged comment at line 3 to be named: $(cat "$w/spacedarg.out")"; exit 1; }

spacedrepo="$w/repo with space"
mkdir -p "$spacedrepo/scripts"
printf 'platform\nspec\n' > "$spacedrepo/comment-reasons"
printf '#!/bin/sh\nx=1\n# untagged in a checkout whose path contains a space\n' > "$spacedrepo/scripts/named.sh"
( cd "$spacedrepo" && git init -q . && git add -A ) >/dev/null 2>&1 || exit 1
rc=0
( cd "$spacedrepo" && sh "$S" ) > "$w/spacedrepo.out" 2>&1 || rc=$?
[ "$rc" -eq 1 ] \
  || { echo "FAIL spaced-repo: the default git-ls-files listing must survive a checkout path containing a space -- macOS paths have them constantly, and a gate that scanned nothing reports clean: expected exit 1, got $rc: $(cat "$w/spacedrepo.out")"; exit 1; }
grep -q "named.sh:3:" "$w/spacedrepo.out" \
  || { echo "FAIL spaced-repo: expected the untagged comment at line 3 to be named: $(cat "$w/spacedrepo.out")"; exit 1; }

# spec: scripts/check-comments.sh -- the default inventory reads tracked Unicode paths and refuses Git escapes.
utf_repo="$w/utf8-repo"
mkdir -p "$utf_repo/scripts"
printf 'platform\nspec\n' > "$utf_repo/comment-reasons"
utf_file=$(printf 'scripts/caf\303\251.sh')
printf '#!/bin/sh\n# untagged Unicode-path comment\nexit 0\n' > "$utf_repo/$utf_file"
git -C "$utf_repo" init -q
git -C "$utf_repo" config core.quotePath true
git -C "$utf_repo" config core.precomposeunicode false
git -C "$utf_repo" add -A
rc=0
(cd "$utf_repo" && sh "$S") > "$w/utf8repo.out" 2>&1 || rc=$?
test "$rc" = 1 || { echo "FAIL: the tracked Unicode path should expose its untagged comment (exit $rc)";exit 1; }
grep -qF '# untagged Unicode-path comment' "$w/utf8repo.out"
rc=0
sh "$here/../scripts/policy/rules/comment-contract.sh" comment-reason --root "$utf_repo" > "$w/utf8contract.out" 2>&1 || rc=$?
test "$rc" = 1 || { echo "FAIL: the native comment-reason contract should find the same Unicode-path comment (exit $rc)";exit 1; }
grep -qF '# untagged Unicode-path comment' "$w/utf8contract.out"
printf '#!/bin/sh\n# platform: POSIX shell syntax\nexit 0\n' > "$utf_repo/$utf_file"
(cd "$utf_repo" && sh "$S") > "$w/utf8clean.out" 2>&1 || { cat "$w/utf8clean.out";exit 1; }
printf '#!/bin/sh\nexit 0\n' > "$utf_repo/scripts/has\"quote.sh"
git -C "$utf_repo" add -A
rc=0
(cd "$utf_repo" && sh "$S") > "$w/quotedrepo.out" 2>&1 || rc=$?
test "$rc" = 2 || { echo "FAIL: an unrepresentable tracked path should block (exit $rc)";exit 1; }
grep -qF 'cannot inspect a quoted tracked comment path' "$w/quotedrepo.out"

# spec: scripts/check-comments.sh -- named file operands and diagnostic paths are separate inputs.
named_repo="$w/named-operands"
mkdir -p "$named_repo"
printf 'platform\nspec\n' > "$named_repo/comment-reasons"
for named_file in probe=literal.sh -literal.sh 'has\tescape.sh'; do
  printf '# an untagged named-path comment\nexit 0\n' > "$named_repo/$named_file"
  rc=0
  (cd "$named_repo" && sh "$S" "$named_file" </dev/null) > "$w/named-operand.out" 2>&1 || rc=$?
  [ "$rc" -eq 1 ] \
    || { echo "FAIL: named path $named_file must report its violation (exit $rc)";exit 1; }
  grep -F -- "$named_file:1: # an untagged named-path comment" "$w/named-operand.out" >/dev/null
  grep -qF '1 comments cite no reason' "$w/named-operand.out"
  rc=0
  sh "$here/../scripts/policy/rules/comment-contract.sh" comment-reason --root "$named_repo" "$named_file" \
    </dev/null > "$w/named-operand.out" 2>&1 || rc=$?
  [ "$rc" -eq 1 ] || { cat "$w/named-operand.out"; exit 1; }
  grep -F -- "$named_file:1: # an untagged named-path comment" "$w/named-operand.out" >/dev/null
  printf '# spec: tests/check-comments-test.sh\nexit 0\n' > "$named_repo/$named_file"
  (cd "$named_repo" && sh "$S" --contract comment-reason "$named_file" </dev/null) > "$w/named-operand.out" 2>&1 \
    || { cat "$w/named-operand.out"; exit 1; }
  test ! -s "$w/named-operand.out"
done

nongit="$w/not a git checkout"
mkdir -p "$nongit/scripts"
printf 'platform\nspec\n' > "$nongit/comment-reasons"
printf '#!/bin/sh\nx=1\n' > "$nongit/scripts/clean.sh"
rc=0
( cd "$nongit" && sh "$S" ) > "$w/nongit.out" 2>&1 || rc=$?
[ "$rc" -ne 0 ] \
  || { echo "FAIL nongit: a working directory that is not a git repo must not report clean having examined nothing -- git ls-files fails there, and the default listing must not swallow that behind a pipeline: expected nonzero exit, got 0: $(cat "$w/nongit.out")"; exit 1; }

amprepo="$w/repo & co"
mkdir -p "$amprepo/scripts"
printf 'platform\nspec\n' > "$amprepo/comment-reasons"
printf '#!/bin/sh\nx=1\n# untagged in a checkout whose path contains an ampersand\n' > "$amprepo/scripts/named.sh"
( cd "$amprepo" && git init -q . && git add -A ) >/dev/null 2>&1 || exit 1
rc=0
( cd "$amprepo" && sh "$S" ) > "$w/amprepo.out" 2>&1 || rc=$?
[ "$rc" -eq 1 ] \
  || { echo "FAIL amp-repo: a checkout path containing & must still be scanned -- sed reads & as 'the whole match' in a replacement, mangling every path and skipping every file: expected exit 1, got $rc: $(cat "$w/amprepo.out")"; exit 1; }
grep -q "named.sh:3:" "$w/amprepo.out" \
  || { echo "FAIL amp-repo: expected the untagged comment at line 3 to be named: $(cat "$w/amprepo.out")"; exit 1; }

countcheck="$w/countcheck.sh"
printf '#!/bin/sh\n# one\necho 1\n# two\necho 2\n# three\necho 3\n' > "$countcheck"
sh "$S" "$countcheck" > "$w/countcheck.out" 2>&1 || true
got="$(grep -cE ':[0-9]+: ' "$w/countcheck.out")"
[ "$got" -eq 3 ] \
  || { echo "FAIL countcheck: the trailing count is what later sweeps drive their work from, so it must count VIOLATIONS not lines of output: expected 3, saw $got: $(cat "$w/countcheck.out")"; exit 1; }
grep -q '^3 comments cite no reason$' "$w/countcheck.out" \
  || { echo "FAIL countcheck: expected trailing count '3 comments cite no reason', got: $(cat "$w/countcheck.out")"; exit 1; }
grep -q 'comments cite no reason' "$w/shebang.out" \
  && { echo "FAIL shebang: the count line must appear only when something was found, but a clean file printed one: $(cat "$w/shebang.out")"; exit 1; }

# spec: scripts/check-family-conventions.sh check 27 -- a CITATION is a path INTO those directories; a bare directory name (a gate that checks they
#       are ignored and untracked) cites nothing. The sample lines are built at run time so this file
#       holds no citation itself.
dangling_re='^[[:space:]]*#.*(docs/superpower[s]|[.]superpower[s])/[A-Za-z0-9_]'
cite_a="docs/superpowers"; cite_b=".superpowers"
for base in "$cite_a" "$cite_b"; do
  printf '# see %s/specs/x.md\n' "$base" | grep -q -E "$dangling_re" \
    || { echo "FAIL dangling-citation control: a path into $base must be flagged"; exit 1; }
  printf '# nothing may be tracked under %s/ or %s\n' "$base" "$base" | grep -q -E "$dangling_re" \
    && { echo "FAIL dangling-citation control: a bare $base directory name must not be flagged"; exit 1; }
  printf 'mkdir -p "$root/%s/fixtures"\n' "$base" | grep -q -E "$dangling_re" \
    && { echo 'FAIL dangling-citation control: executable paths are not prose citations'; exit 1; }
done
dangling="$( (cd "$here/.." && git ls-files -z '*.sh' '*.yml' | xargs -0 grep -n -E "$dangling_re") || true )"
[ -z "$dangling" ] \
  || { echo "FAIL dangling-citation: a path into the spec and plan directories is cited on those lines, and the directories are gitignored, so the citation resolves for nobody -- not for the fourteen consumers that receive these scripts through @v1, and not for a fresh clone of shipyard. Cite something tracked (SKILL.md, a test, a script): $dangling"; exit 1; }

bad empty_platform 'cite a reason' <<'EOF'
#!/bin/sh
# platform:
echo hi
EOF

bad fake_shellcheck 'cite a reason' <<'EOF'
#!/bin/sh
# shellcheck-escaped prose disguised as a directive
echo hi
EOF

mkdir "$w/closed-reasons"
printf 'platform\nspec\nbecause\n' > "$w/closed-reasons/comment-reasons"
printf '# because: adding a tag locally cannot expand family policy\n' > "$w/closed-reasons/example.sh"
rc=0
(cd "$w/closed-reasons" && sh "$S" example.sh) > "$w/reasons.out" 2>&1 || rc=$?
[ "$rc" -eq 2 ] || { echo "FAIL closed-reasons: unrecognised comment-reasons entry returned $rc, expected 2"; exit 1; }
grep -q 'comment-reasons' "$w/reasons.out" || { echo 'FAIL closed-reasons: malformed declaration has no named remedy'; exit 1; }

printf '%s\n' '# spec: prose without a citation' '# because: a new tag' 'x=1' '# usage: too late' > "$w/mixed.sh"
for contract in comment-reason comment-citation comment-exceptions; do
  rc=0
  sh "$here/../scripts/policy/rules/comment-contract.sh" "$contract" --root "$here/.." "$w/mixed.sh" > "$w/$contract.out" 2>&1 || rc=$?
  [ "$rc" -eq 1 ] || { echo "FAIL $contract: expected a named violation, got $rc"; exit 1; }
  [ "$(grep -cE 'mixed\.sh:[0-9]+: ' "$w/$contract.out")" -eq 1 ] || { echo "FAIL $contract: wrong finding scope"; cat "$w/$contract.out"; exit 1; }
done
grep -q 'locatable citation' "$w/comment-citation.out" || exit 1
grep -q 'unknown reason' "$w/comment-reason.out" || exit 1
grep -q 'before the first line of code' "$w/comment-exceptions.out" || exit 1

printf '%s\n' '# a redundant statement of what code does' 'x=1' '# because: an unknown reason' > "$w/minimal.sh"
rc=0
sh "$here/../scripts/policy/rules/comment-contract.sh" comments-minimal --root "$here/.." "$w/minimal.sh" > "$w/minimal.out" 2>&1 || rc=$?
[ "$rc" = 1 ] && [ "$(grep -cE 'minimal\.sh:[0-9]+: ' "$w/minimal.out")" = 1 ] ||
  { cat "$w/minimal.out"; echo 'FAIL: minimal comments must flag bare prose only'; exit 1; }
grep -Fq 'minimal.sh:1:' "$w/minimal.out" || exit 1
awk 'BEGIN {print "x=1";for(i=1;i<=160;i++)print "# spec: tests/check-comments-test.sh reason " i}' > "$w/retained.sh"
sh "$here/../scripts/policy/rules/comment-contract.sh" comments-minimal --root "$here/.." "$w/retained.sh" ||
  { echo 'FAIL: individually cited comments must pass without a density limit'; exit 1; }

echo "PASS: check-comments"
