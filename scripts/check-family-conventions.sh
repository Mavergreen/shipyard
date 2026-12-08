#!/bin/sh
# platform: host-agnostic
#   usage: check-family-conventions.sh
# spec: claude-plugins/mavergreen/skills/mavergreen-conventions/SKILL.md, "Family
#       conventions (checked, not just written down)" -- the why and history for every check below
#       lives there; each check's fail() message carries the actionable summary.
set -eu
SELF="$(cd "$(dirname "$0")" && pwd)"   # siblings live here (.shipyard/scripts in a consumer)
. "$SELF/registry-lookup.sh"
REL=".github/workflows/release.yml"
[ -f "$REL" ] || { echo "check-family-conventions: no $REL — not a product repo, nothing to check"; exit 0; }

CI_FILES="$(ls .github/workflows/*.yml 2>/dev/null || true)"
# spec: claude-plugins/mavergreen/skills/mavergreen-conventions/SKILL.md, "Family
#       conventions" -- "mentions" means on a non-comment line, and why; same test, same spelling, as
#       scripts/release-notes.sh's is_caller().
ci_mentions() {  # $1 = pattern. -e so a pattern starting with '-' (--notes-file) is not read as a flag.
  [ -n "$CI_FILES" ] || return 1
  # shellcheck disable=SC2086  # CI_FILES is a deliberate word-split list of paths
  grep -hv '^[[:space:]]*#' $CI_FILES 2>/dev/null | grep -q -e "$1"
}

status=0
fail() { echo "check-family-conventions: $1" >&2; echo "    fix: $2" >&2; status=1; }
# spec: tests/check-family-conventions-fleet-test.sh -- the pinned mavergreen-fleet check judges
#       the repo first; a fleet that cannot be had fails the gate, never skips it.
if FLEET="$(sh "$SELF/fetch_fleet.sh" "$SELF/../components/fleet")"; then
  "$FLEET" check --grandfathered "$SELF/conventions-grandfathered" . || fail "mavergreen-fleet check found the problems above" \
                           "fix each line; mavergreen-fleet check --rule NAME . reruns one rule"
else
  fail "could not get the pinned mavergreen-fleet (components/fleet/version) to run its check" \
       "see fetch_fleet's message above; MAVERGREEN_FLEET names a mavergreen-fleet at the pin"
fi
# spec: SKILL.md "Vendored upstream trees" -- every content scan below lists tracked files through
#       lib/vendored.sh, which drops a declared vendored tree; on a refusal it drops nothing.
if [ -f "$SELF/lib/vendored.sh" ]; then
  tracked() { git ls-files -- "$@" 2>/dev/null | sh "$SELF/lib/vendored.sh" . 2>/dev/null; }
else
  fail "cannot find lib/vendored.sh next to this gate -- the shipyard checkout is incomplete" \
       "check out the whole repo (family-conventions.yml does), not just this one script"
  tracked() { git ls-files -- "$@" 2>/dev/null; }
fi

# spec: SKILL.md "Family conventions" check 1 -- release.yml must declare concurrency:; two publishes
#       racing the same tag is a corrupt release, not a flaky build.
grep -q '^concurrency:' "$REL" \
  || fail "$REL declares no concurrency: — two publishes can race the same tag" \
          "add a concurrency: block -- group keyed on github.run_id, cancel-in-progress naming pull_request"

# spec: SKILL.md "Family conventions" check 1b -- a run that CAN PUBLISH must be alone in its
#       concurrency group and cancellable by nothing. cancel-in-progress: false protects only the
#       EXECUTING run, not a QUEUED one; the old shared-group shape discarded a mavericks-golang
#       release silently, 13 seconds after the run that evicted it (2026-09-09).
CONC="$(awk '/^concurrency:/{f=1;next} /^[^[:space:]#]/{f=0} f' "$REL")"
GROUP="$(printf '%s\n' "$CONC" | awk '/^[[:space:]]*group:/{f=1;print;next} /^[[:space:]]*cancel-in-progress:/{f=0} f')"
CANCEL="$(printf '%s\n' "$CONC" | awk '/^[[:space:]]*cancel-in-progress:/{f=1;print;next} /^[[:space:]]*group:/{f=0} f')"

printf '%s\n' "$GROUP" | grep -q 'github\.run_id' \
  || fail "$REL concurrency group is shared between runs that can publish — a queued one is evicted by the next arrival and its release silently never happens" \
          "key the group per run: group: release-\${{ github.event_name == 'pull_request' && github.ref || github.run_id }}"

printf '%s\n' "$CANCEL" | grep -q 'pull_request' \
  || fail "$REL can cancel a run that publishes — cancel-in-progress must name pull_request, the only event that may supersede" \
          "cancel-in-progress: \${{ github.event_name == 'pull_request' }}"

# spec: SKILL.md "Family conventions" check 2 -- test files that exist must be run by something; hand
#       enumeration is how a suite quietly stops running.
if [ -d tests ] && [ -n "$(ls tests/*.sh tests/*.bats 2>/dev/null || true)" ]; then
  ci_mentions 'run-repo-tests' || ci_mentions 'ctest' \
    || fail "tests/ has test files but no workflow runs them" \
            "add: sh \"\$SHIPYARD_SCRIPTS/run-repo-tests.sh\"   (or ctest, where that is the driver)"
fi

# spec: SKILL.md "Family conventions" check 3 -- INGREDIENTS.md must exist.
[ -f INGREDIENTS.md ] \
  || fail "no INGREDIENTS.md — the repo's build inputs are undocumented" \
          "list each input, where it is pinned, its Renovate status, and what a bump does"

# spec: SKILL.md "Family conventions" check 4 -- no Renovate key may restate a value the shared
#       preset already sets; the SAME key with a DIFFERENT value stays a legal override.
if [ -f .github/renovate.json ]; then
  for pair in 'ignoreTests:false'; do
    k="${pair%%:*}"; presetval="${pair#*:}"
    grep -q "\"$k\"[[:space:]]*:[[:space:]]*$presetval" .github/renovate.json \
      && fail "renovate.json sets \"$k\": $presetval, which is exactly what the shared preset sets" \
              "delete the key (the preset owns it); keep it only to override with a different value"
  done
fi

# spec: SKILL.md "Family conventions" check 4b -- an automerge exception must carry a description
#       saying why a green build isn't enough (BUILD FINE AND BE WRONG); unexplained, it reads as
#       drift, not a decision.
if [ -f .github/renovate.json ]; then
  python3 - .github/renovate.json <<'PY' || status=1
import json, sys
bad = []
for r in json.load(open(sys.argv[1])).get('packageRules', []):
    if 'automerge' in r and not (r.get('description') or '').strip():
        bad.append(r.get('matchDepNames') or r.get('matchPackageNames') or '(unnamed rule)')
if bad:
    print("check-family-conventions: automerge exception with no description: %s" % bad, file=sys.stderr)
    print("    fix: say why a green build is not enough here (what would build fine and be wrong),", file=sys.stderr)
    print("         or drop the rule and take the family default (ship-if-green)", file=sys.stderr)
    sys.exit(1)
PY
fi

# spec: SKILL.md "Family conventions" check 5 (weak form) -- some notes must reach the release;
#       superseded for WIRING by check 14 below. --notes-file also matches a Sparkle appcast call, so
#       this is weaker than it reads for a repo that hasn't adopted the shared publisher.
ci_mentions 'publish-release.yml' || ci_mentions '--notes-file' || ci_mentions 'body_path' \
  || ci_mentions '--generate-notes' \
  || fail "the release publishes no notes body" \
          "publish via publish-release.yml@v1, or pass --notes-file / body_path when creating the release"

# spec: SKILL.md "Family conventions" check 7 -- VERSION is a build product, never committed (an
#       untracked one in the tree is fine); something must also be able to SUPPLY the upstream
#       version (a committed UPSTREAM_VERSION, or a derive script).
if git rev-parse --git-dir >/dev/null 2>&1; then
  if git ls-files --error-unmatch VERSION >/dev/null 2>&1; then
    fail "VERSION is committed — it is a build product, and the committed copy goes stale while tags move on" \
         "git rm --cached VERSION; add /VERSION to .gitignore; commit UPSTREAM_VERSION instead"
  fi
else
  echo "check-family-conventions: not a git checkout — cannot check whether VERSION is committed" >&2
  status=1
fi

if [ ! -f UPSTREAM_VERSION ] \
   && [ -z "$(ls build/derive-upstream-version.sh scripts/derive-upstream-version.sh 2>/dev/null || true)" ]; then
  fail "no UPSTREAM_VERSION and nothing to derive one — the version cannot be computed" \
       "commit UPSTREAM_VERSION (bare x.y.z or a date), or add build/derive-upstream-version.sh"
fi

# spec: SKILL.md "Family conventions" check 7b -- lines/ is the RETIRED per-line directory shape
#       (golang, nodejs and clang all migrated to one repo per line, 2026-09-22); a reappearing
#       TRACKED lines/ means the retired shape crept back into a repo. TRACKED, the same rule
#       checks 7/17 apply above: on this family's NFS checkouts, an ignored AppleDouble `._*` file
#       (lines/._126, lines/126/._patches) survives a migrating repo's `git pull` past the point
#       git deletes the tracked files, leaving an untracked `lines/` directory on disk that must
#       not fail a migrated checkout. Outside a git checkout this looks at nothing — check 7 above
#       already fails the whole run ("not a git checkout") when that happens.
if git rev-parse --git-dir >/dev/null 2>&1; then
  # platform: the trailing slash on the pathspec matters -- `-- lines` (no slash) also matches a
  #           tracked plain FILE literally named "lines", which is not the retired directory shape
  #           this check exists to catch; `-- lines/` matches only paths INSIDE a lines/ directory.
  if [ -n "$(git ls-files -- lines/ | head -1)" ]; then
    fail "lines/ exists — that per-line directory shape is retired; each upstream line is its own repo now" \
         "move this line's UPSTREAM_VERSION and patches/ to the repo root (see SKILL.md \"Multiple upstream lines\"); a NEW line belongs in a NEW repo, never a new lines/<id>/ here"
  fi
fi

# spec: SKILL.md "Family conventions" check 7c -- build/version.sh (and its wrapper siblings) must
#       not be git-ignored; a too-broad pattern drops them silently and only CI's fresh checkout fails.
if git rev-parse --git-dir >/dev/null 2>&1; then
  if ci_mentions 'build/version.sh' || [ -e build/version.sh ]; then
    if git check-ignore -q build/version.sh 2>/dev/null; then
      fail "build/version.sh is git-ignored — a too-broad .gitignore pattern (e.g. build*/) drops the committed version wrappers; local passes, CI's fresh checkout fails 'no build/version.sh'" \
           "ignore only build OUTPUT dirs (/_build/, build-*/, build/work/) — never build/ itself"
    fi
  fi
fi

# spec: SKILL.md "Family conventions" check 7d -- every build output dir the repo writes must be
#       git-ignored; mirrors check 7c. tailscale's untracked, unignored build/updater is the incident
#       that motivated it. tests/check-family-conventions-*-test.sh covers the detection edge cases.
if git rev-parse --git-dir >/dev/null 2>&1; then
  # platform: BSD sed aborts on binary content ("RE error: illegal byte sequence"), which a find(1)
  #           sweep would hit via NFS AppleDouble ._*.sh files -- git ls-files reads only tracked
  #           content, so this reads git ls-files instead.
  bdirs="$(
    {
      [ -n "$CI_FILES" ] && cat $CI_FILES 2>/dev/null
      tracked '*.sh' | tr '\n' '\000' | xargs -0 cat 2>/dev/null
      :
    } | sed -e 's/^[[:space:]]*#.*$//' \
      | grep -oE 'cmake[^;|&]*-B[[:space:]]*[^[:space:];|&)]+' \
      | sed -e 's/.*-B[[:space:]]*//' -e 's/^["'"'"']//' -e 's/["'"'"']$//' || true
    if [ -f CMakePresets.json ]; then
      sed -n 's/.*"binaryDir"[[:space:]]*:[[:space:]]*"\([^"]*\)".*/\1/p' CMakePresets.json
    fi
    :
  )"
  for d in $bdirs; do
    d="${d#\$\{sourceDir\}/}"          # presets say ${sourceDir}/build-native; we ask about build-native
    d="${d%/}"
    case "$d" in
      ''|/*|~*|*'$'*|*..*) continue ;; # out of tree, or a path we cannot resolve: not ours to demand
    esac
    case "$d" in
      *[!A-Za-z0-9._/+-]*) continue ;;
    esac
    # platform: ask about "$d/", not "$d". A .gitignore pattern written `build/updater/` matches a
    #           DIRECTORY, and git can only tell a nonexistent path is one if the query says so.
    #           Build output is exactly the thing that does not exist in a fresh checkout, so
    #           querying without the slash would have failed every correctly-ignored repo the
    #           moment this ran in CI.
    git check-ignore -q "$d/" 2>/dev/null && continue
    fail "$d is a build output directory this repo writes, but .gitignore does not cover it — one \`git add -A\` commits the build tree, and a stale CMakeCache keeps resolving a package that has been renamed away" \
         "add $d/ to .gitignore (any pattern that covers it; the family does not share one spelling)"
  done
fi

# spec: SKILL.md "Family conventions" check 8 -- every workflow must PARSE with duplicate keys
#       rejected; GitHub silently refuses to run a workflow with one, so nothing else in CI can catch
#       it. Cannot-verify (no python3, no PyYAML) still FAILS -- SKILL.md "Cannot-verify is a FAILURE,
#       never a pass."
if [ -n "$CI_FILES" ] && ! command -v python3 >/dev/null 2>&1; then
  fail "no python3 — cannot verify that the workflows parse, so a duplicate key would ship unseen" \
       "install python3 with PyYAML (10.9 ships only Python 2)"
elif [ -n "$CI_FILES" ]; then
  # platform: GitHub's macOS runner python3 ships without PyYAML.
  if ! python3 -c 'import yaml' >/dev/null 2>&1; then
    fail "$(command -v python3) has no PyYAML — cannot verify that the workflows parse, so a duplicate key would ship unseen" \
         "put a python3 that has PyYAML first on PATH (python-315's python3 has none until phase 2), or install it there (python3 -m pip install pyyaml); in CI, Mavergreen/shipyard/.github/actions/install@v1 provisions it"
  else
  # shellcheck disable=SC2086  # deliberate word-split list of paths
  python3 - $CI_FILES <<'PYEOF' || status=1
import sys, yaml

class Strict(yaml.SafeLoader):
    pass

def no_duplicate_keys(loader, node, deep=False):
    seen = set()
    for key_node, _ in node.value:
        key = loader.construct_object(key_node, deep=deep)
        if key in seen:
            raise ValueError("duplicate key %r on line %d" % (key, key_node.start_mark.line + 1))
        seen.add(key)
    return yaml.SafeLoader.construct_mapping(loader, node, deep)

Strict.add_constructor(yaml.resolver.BaseResolver.DEFAULT_MAPPING_TAG, no_duplicate_keys)

rc = 0
for path in sys.argv[1:]:
    try:
        with open(path) as fh:
            yaml.load(fh, Strict)
    except Exception as exc:
        sys.stderr.write("check-family-conventions: %s does not parse: %s\n" % (path, exc))
        sys.stderr.write("    fix: GitHub rejects the whole workflow -- it never runs, so no other gate sees this\n")
        rc = 1
sys.exit(rc)
PYEOF
  fi
fi

# spec: SKILL.md "Family conventions" check 9 -- every ❌ ingredient row must say "untrackable" or
#       wire a Renovate manager; a bare ❌ reads as an oversight, not a decision.
if [ -f INGREDIENTS.md ]; then
  while IFS= read -r line; do
    case "$line" in
      *❌*)
        case "$line" in
          *[Uu]ntrackable*) : ;;   # declared, with a reason nearby
          *) fail "INGREDIENTS.md marks an ingredient as not auto-updating: $(printf '%s' "$line" | cut -c1-60)..." \
                  "wire a Renovate customManager for it (a pinned hash that blocks the bot can verify against upstream's published SHA256SUMS instead), or mark it **untrackable** and say why" ;;
        esac
        ;;
    esac
  done < INGREDIENTS.md
fi

# spec: SKILL.md "Family conventions" check 10 -- no shell construct the 10.9 base system lacks;
#       invisible to CI by construction, since the runner that would catch it is never used.
#       Delegates to check-shell-portability.sh so the family's rule and shipyard's own test suite
#       cannot drift apart.
if [ -f "$SELF/check-shell-portability.sh" ]; then
  sh "$SELF/check-shell-portability.sh" >/dev/null || status=1
else
  fail "cannot find check-shell-portability.sh next to this gate — the shipyard checkout is incomplete" \
       "check out the whole repo (family-conventions.yml does), not just this one script"
fi

# spec: SKILL.md "Family conventions" check 11 -- a release shipping a new upstream must link
#       upstream's own notes: a committed build/ or scripts/upstream-release-notes-url.sh, or
#       INGREDIENTS.md saying why there is nothing to link.
hook_tracked=no; hook_present=no
for d in build scripts; do
  if git ls-files --error-unmatch "$d/upstream-release-notes-url.sh" >/dev/null 2>&1; then hook_tracked=yes; fi
  if [ -f "$d/upstream-release-notes-url.sh" ]; then hook_present=yes; fi
done
if [ "$hook_tracked" = no ] && ! grep -q 'No upstream release notes: *[^ ]' INGREDIENTS.md 2>/dev/null; then
  if [ "$hook_present" = yes ]; then
    fail "upstream-release-notes-url.sh exists but is not committed — a .gitignore'd build/ drops it silently, and CI's fresh checkout never sees it" \
         "git add -f it (and ignore only build OUTPUT dirs, never build/ itself)"
  else
    fail "a release shipping a new upstream cannot link upstream's notes: no committed build/upstream-release-notes-url.sh, and INGREDIENTS.md does not say why" \
         "add the hook (usually one printf -- see the conventions skill, 'A new upstream links upstream's own notes'), or a line 'No upstream release notes: <reason>' in INGREDIENTS.md"
  fi
fi

# spec: SKILL.md "Family conventions" check 12 -- a workflow that signs must also call
#       scan-for-key.yml; publish-release.yml refuses a signed release with no scan record.
if ci_mentions 'sign_and_appcast'; then
  ci_mentions 'scan-for-key.yml' \
    || fail "a workflow signs (sign_and_appcast.sh) but none calls scan-for-key.yml — publish-release.yml refuses a signed release with no scan record" \
            "add a scan job between the signing job and publish, under always() (the snippet is at the top of shipyard's scan-for-key.yml), and make publish need it"
fi

# spec: SKILL.md "Family conventions" check 12 -- sign_and_appcast.sh writes <feed-dir>/<product>.xml
#       itself, so every call passes both and redirects nothing; a line ending in \ continues the call.
_bad12="$(for f in $CI_FILES; do
  awk '
    /^[[:space:]]*#/ { next }
    { sub(/(^|[[:space:]])#.*$/, "") }
    /\\$/ { sub(/\\$/, ""); held = held $0 " "; next }
    { print held $0; held = "" }
    END { if (held != "") print held }
  ' "$f" \
    | grep -E '(^|[;&|`]|[$]\(|[[:space:]]then|[[:space:]]do|[[:space:]]exec|^[[:space:]]*-?[[:space:]]*run:)[[:space:]]*((if|elif|while|until|!)[[:space:]]+)*((/bin/)?sh([[:space:]]+-[A-Za-z]+)*[[:space:]]+[^[:space:]=]*sign_and_appcast\.sh|[^[:space:]=]*/sign_and_appcast\.sh)"*([[:space:]]|$)' \
    | while IFS= read -r call; do
        args="$(printf '%s\n' "$call" | sed -e 's/.*sign_and_appcast\.sh"*//' -e 's/[;|].*//' -e 's/&&.*//')"
        printf '%s\n' "$args" | grep -Eq '(^|[[:space:]])--product[[:space:]]' \
          && printf '%s\n' "$args" | grep -Eq '(^|[[:space:]])--feed-dir[[:space:]]' \
          && ! printf '%s\n' "$args" | grep -Eq '(^|[^2])>' \
          || echo "$f: $call"
      done
done)"
if [ -n "$_bad12" ]; then
  fail "a call to sign_and_appcast.sh must pass --product and --feed-dir and redirect nothing -- it writes <feed-dir>/<product>.xml itself:
$_bad12" \
       "sh \"\$SHIPYARD_SCRIPTS/sign_and_appcast.sh\" --product <short> --feed-dir dist ... as one command (continue it with a trailing \\), with no > after it"
fi

# spec: SKILL.md "Family conventions" check 13 -- a Renovate manager whose captured pin ends in
#       -mavericks.N needs regex versioning that compares N; default versioning coerces it away and
#       every repackage compares equal (swift-runtime missed three releases this way).
if [ -f .github/renovate.json ] && git rev-parse --git-dir >/dev/null 2>&1; then
  python3 - .github/renovate.json <<'PY' || status=1
import fnmatch, json, re, subprocess, sys
def js(rx):  # Renovate regexes are JS: (?<name>...) is Python's (?P<name>...); lookbehinds stay as they are
    return re.sub(r'\(\?<(?![=!])', '(?P<', rx)
def matcher(pat):
    m = re.fullmatch(r'/(.*)/([a-z]*)', pat)
    if m:
        rx = re.compile(js(m.group(1)), re.I if 'i' in m.group(2) else 0)
        return lambda f: rx.search(f) is not None
    return lambda f: fnmatch.fnmatch(f, pat)
# What Renovate sees is what is committed (the heredoc is this script's stdin, so git is asked here)
files = [f for f in subprocess.run(['git', 'ls-files', '-z'], capture_output=True, text=True,
                                   check=True).stdout.split('\0') if f]
compared = {'major', 'minor', 'patch', 'build', 'revision'}  # 'prerelease' marks a version unstable
bad = []
for mgr in json.load(open(sys.argv[1])).get('customManagers', []):
    if mgr.get('customType') != 'regex':
        continue
    pats = [matcher(p) for p in mgr.get('managerFilePatterns', [])]
    vt = mgr.get('versioningTemplate') or ''
    for f in (f for f in files if any(p(f) for p in pats)):
        try:
            text = open(f, encoding='utf-8', errors='replace').read()
        except OSError:
            continue
        for ms in mgr.get('matchStrings', []):
            for m in re.finditer(js(ms), text, re.M):
                cv = (m.groupdict().get('currentValue') or '').strip()
                n = re.search(r'-mavericks\.(\d+)$', cv)
                if not n:
                    continue
                vm = re.match(js(vt[len('regex:'):]), cv) if vt.startswith('regex:') else None
                if vm and any(k in compared and v == n.group(1) for k, v in vm.groupdict().items()):
                    continue
                dep = mgr.get('depNameTemplate') or (m.groupdict().get('depName')) or mgr.get('packageNameTemplate') or '(unnamed)'
                bad.append('%s = %s (%s)' % (dep, cv, f))
if bad:
    for b in bad:
        print("check-family-conventions: Renovate cannot see new -mavericks.N releases of %s -- its versioning does not compare N, so every -mavericks.N of one upstream compares equal" % b, file=sys.stderr)
    print('    fix: give that manager "versioningTemplate": "regex:^(?<major>\\\\d+)\\\\.(?<minor>\\\\d+)\\\\.(?<patch>\\\\d+)-mavericks\\\\.(?<build>\\\\d+)$"', file=sys.stderr)
    sys.exit(1)
PY
fi

# spec: SKILL.md "Family conventions" check 14 -- the release body must come from the shared
#       generator (release-notes.sh), never hand-written, never GitHub's --generate-notes; the appcast
#       and the Release page must read the same file. Check 5 above is the weak form this supersedes
#       for wiring. tests/check-family-conventions-*-test.sh covers the detection edge cases (quoting,
#       line continuations, variable-routed paths).
if [ -n "$CI_FILES" ]; then
  ci_mentions '[/ ]release-notes\.sh' \
    || fail "no workflow builds the release body with the shared generator (release-notes.sh)" \
            "call \$SHIPYARD_SCRIPTS/release-notes.sh --tag/--version/--product --out dist/RELEASE_NOTES.md"

  if ci_mentions '>[[:space:]]*[^ ]*RELEASE_NOTES\.md' \
     || ci_mentions '[[:space:]]cp[[:space:]][^;&|]*[[:space:]][^ ;&|]*RELEASE_NOTES\.md'; then
    fail "a workflow hand-writes the release body into RELEASE_NOTES.md" \
         "delete it -- release-notes.sh --out <path> is the only thing that writes that file"
  fi

  if ci_mentions '--generate-notes'; then
    fail "a workflow publishes GitHub's autogenerated notes (--generate-notes)" \
         "build the body with release-notes.sh; --generate-notes cannot say which ingredient moved"
  fi

  # platform: a flag and its value are separated by a space OR an "=", and grep and sed see only
  #           the characters, so the separator below is a character class rather than a literal
  #           space. Demanding one of the two is also what keeps --out-dir and --output from
  #           matching as --out.
  strip_arg() {  # $1 = the flag itself, e.g. '--out'; prints each value it is given, unquoted, once
    # shellcheck disable=SC2086  # CI_FILES is a deliberate word-split list of paths
    grep -hv '^[[:space:]]*#' $CI_FILES 2>/dev/null \
      | awk '
          { if (buf != "") sub(/^[[:space:]]+/, "") }     # the indent of a continuation line is not data
          /\\[[:space:]]*$/ {
            sub(/\\[[:space:]]*$/, ""); sub(/[[:space:]]+$/, "")
            buf = buf $0 " "                              # exactly one space: two would capture ""
            next
          }
          { print buf $0; buf = "" }
          END { if (buf != "") print buf }' \
      | grep -o -e "$1[ =][\"']\{0,1\}[^ \"']*" \
      | sed "s/^$1[ =][\"']\{0,1\}//" | sort -u
  }
  outs="$(strip_arg '--out' | grep '\.md$' || true)"
  ins="$(strip_arg '--notes-file' || true)"
  for n in $ins; do
    case "$n" in
      *'$'*|*'{'*|*'\'*) continue ;;
    esac
    printf '%s\n' "$outs" | grep -qxF "$n" \
      || fail "a workflow reads a notes file the generator does not write: --notes-file $n" \
              "pass the same path release-notes.sh was given as --out"
  done
fi

# spec: SKILL.md "Family conventions" check 15 -- every comment cites a reason (# platform: or
#       # spec:); delegates to check-comments.sh so the family's rule and shipyard's own scanner
#       cannot drift apart. Opt-in falls out of check-comments.sh itself: it exits 0 with no
#       comment-reasons file, so a consumer inherits this check through @v1 but not its failure,
#       until it sweeps its own tree and adds one. A swept repo that still wants ONE declared
#       exception states it under INGREDIENTS.md "## Conformance deviations" as
#       "- comments: <reason>", and that switches the check off REPO-WIDE. The "<check>:<glob>"
#       scoping that check-artifact-conformance.sh honours is NOT honoured here and is rejected
#       rather than swallowed as part of the reason.
if [ -f "$SELF/check-comments.sh" ]; then
  deviation=""; devscope=""
  if [ -f INGREDIENTS.md ]; then
    devscope="$(sed -n '/^## Conformance deviations/,/^## /p' INGREDIENTS.md \
      | sed -n 's/^- *comments *:\([^ :][^ :]*\).*$/\1/p' | head -1)"
    deviation="$(sed -n '/^## Conformance deviations/,/^## /p' INGREDIENTS.md \
      | sed -n 's/^- *comments *: *\(..*\)$/\1/p' | head -1)"
  fi
  if [ -n "$devscope" ]; then
    fail "INGREDIENTS.md scopes the comments deviation to \"$devscope\", but check 15's deviation is repo-wide and a glob is not honoured here" \
         "write \"- comments: <reason>\" (a space after the colon) and accept that it switches comment checking off for the whole repo, or drop the deviation and tag the comments"
  elif [ -n "$deviation" ]; then
    echo "check-family-conventions: comments: DECLARED DEVIATION -- $deviation"
  else
    sh "$SELF/check-comments.sh" \
      || fail "a comment cites no reason (see the lines named above)" \
              "cite one: # platform: <a fact about the platform or a tool>, or # spec: <a locatable pointer>"
  fi
else
  fail "cannot find check-comments.sh next to this gate -- the shipyard checkout is incomplete" \
       "check out the whole repo (family-conventions.yml does), not just this one script"
fi

# spec: scripts/deviations.sh -- ONE parser for the "## Conformance deviations" grammar, shared with
#       check-artifact-conformance.sh, so a declared exception cannot mean two things.
if ! DEVS="$(sh "$SELF/deviations.sh" .)"; then
  fail "INGREDIENTS.md declares a conformance deviation that deviations.sh refuses (it says why, above)" "give every '- <check>[:<glob>]:' entry its reason on the same line, and fix any scope deviations.sh names"
fi
# spec: SKILL.md "Vendored upstream trees" -- a vendored:<path> is a tracked directory whose component's
#       version file names its TREE_SHA256, so a skipped tree is always a pinned one.
for _vt in $(printf '%s\n' "$DEVS" | awk '$1 == "vendored" { c = $3; sub(/:$/, "", c); print $2 "=" c }'); do
  _vp="${_vt%%=*}"; _vc="${_vt#*=}"; _vpin="components/$_vc/version"
  if [ ! -d "$_vp" ] || [ -z "$(git ls-files -- "$_vp/" 2>/dev/null | head -1)" ]; then
    fail "vendored:$_vp is declared, but $_vp is not a tracked directory" \
         "commit the vendored tree at $_vp, or correct or remove the declaration in INGREDIENTS.md"
  elif ! git ls-files --error-unmatch -- "$_vpin" >/dev/null 2>&1; then
    fail "vendored:$_vp names component $_vc, but $_vpin is not tracked" \
         "pin the tree in $_vpin (REF, DIGEST and TREE_SHA256), or name the component that pins it"
  elif ! grep -Eq '^TREE_SHA256=[0-9a-f]{64}$' "$_vpin"; then
    fail "vendored:$_vp is not pinned: $_vpin names no TREE_SHA256" \
         "add TREE_SHA256=<the tree's sha256> to $_vpin, written by the script that refreshes the tree"
  fi
done
deviated() {  # $1 = check name, $2 = path: 0 if a declared deviation covers it
  printf '%s\n' "$DEVS" | { while read -r c g _; do
    [ "$c" = "$1" ] || continue
    # shellcheck disable=SC2254  # $g is a glob on purpose
    case "$2" in $g) exit 0;; esac
  done; exit 1; }
}
# spec: scripts/conventions-grandfathered -- "<check> <repo> <job|path>" lines naming what predates a
#       check, so moving @v1 reddens no repo. The repo is $GITHUB_REPOSITORY's name (as in check 24),
#       else the last path component of origin's URL, https or ssh, so a local run through
#       $SHIPYARD_SCRIPTS agrees with CI.
REPO_NAME=""
if [ -n "${GITHUB_REPOSITORY:-}" ]; then
  REPO_NAME="${GITHUB_REPOSITORY#*/}"
elif _url="$(git config --get remote.origin.url 2>/dev/null)"; then
  _url="${_url%/}"; _url="${_url%.git}"; REPO_NAME="${_url##*[/:]}"
fi
grandfathered() {  # $1 = check name, $2 = job or path
  [ -n "$REPO_NAME" ] && [ -f "$SELF/conventions-grandfathered" ] \
    && grep -qxF "$1 $REPO_NAME $2" "$SELF/conventions-grandfathered"
}
excused() {  # $1 = check name, $2 = job or path: a declared deviation or a grandfathered line covers it
  deviated "$1" "$2" || grandfathered "$1" "$2"
}

# spec: SKILL.md "Family conventions" check 16 -- nothing tracked may read the CMake user package
#       registry. tests/ is excluded for the same reason check 18 excludes it: a test that asserts the
#       registry is GONE has to name it, and a sweep that cannot tell an assertion from a usage would
#       report that proof as the violation. What a repo SHIPS is what is checked, so a COMMENT naming
#       the registry is prose, not a read. This check's own fail message may not spell the full path
#       either, or the gate matches itself -- a first draft reported shipyard as the family's worst
#       offender that way.
for f in $(tracked '*.sh' '*.yml' '*.yaml' '*.cmake' 'CMakeLists.txt' '*.bats' | grep -v '^tests/'); do
  # platform: the pattern must not be a literal occurrence of itself, or this gate is its own first
  #           offender. "package[s]" is the `ps | grep [f]oo` idiom; the bracket changes nothing about
  #           what it matches.
  grep -v '^[[:space:]]*#' "$f" 2>/dev/null | grep -q '\.cmake/package[s]' || continue
  deviated registry-read "$f" && continue
  fail "$f reads the CMake user package registry (the ~/.cmake export(PACKAGE) tree), which nothing writes any more" \
       "source msc.sh (it asks the shipyard-cmake launcher and exports SHIPYARD_SCRIPTS), or use \$SHIPYARD_SCRIPTS in CI"
done

# spec: SKILL.md "Family conventions" check 26 -- a family repo's Renovate config is
#       .github/renovate.json and no other path: checks 4, 4b and 13 read only that file, and
#       shipyard's configure step scaffolds it when absent, so a config tracked anywhere else is dead
#       beside the scaffold and exempts its repo from those checks. These are every other place
#       Renovate itself looks for a config file (package.json's "renovate" key is not a file and is
#       not scanned). Tracked paths only, like checks 7 and 16; a repo holding BOTH fails too, since
#       Renovate takes one by precedence and the other is dead config.
for f in renovate.json renovate.json5 .renovaterc .renovaterc.json .renovaterc.json5 \
         .github/renovate.json5 .gitlab/renovate.json .gitlab/renovate.json5; do
  git ls-files --error-unmatch -- "$f" >/dev/null 2>&1 || continue
  deviated renovate-path "$f" && continue
  fail "$f is a tracked Renovate config, and the family's is .github/renovate.json only -- checks 4, 4b and 13 never read $f" \
       "git mv $f .github/renovate.json (merge into the existing .github/renovate.json instead if there is one), or declare '- renovate-path:$f: <reason>' under INGREDIENTS.md's ## Conformance deviations"
done

# spec: SKILL.md "Family conventions" check 17 -- a product's msc.sh must equal shipyard's canonical
#       template byte for byte. TRACKED copies only, the same rule checks 7c/7d apply: an untracked
#       build/msc.sh in a developer's worktree is not what the repo ships, and failing on it would
#       make the gate unrunnable for exactly the person mid-way through fixing it.
_tmpl="$SELF/templates/msc.sh"
if [ ! -f "$_tmpl" ]; then
  # platform: `cmp -s` with a missing operand is "different", so comparing against a template that
  #           MOVED would tell all fifteen repos at once that their msc.sh is not canonical, with the
  #           one true cause nowhere in the message. Name the template instead.
  fail "cannot find shipyard's canonical msc.sh at $_tmpl — the shipyard checkout is incomplete, or the template moved" \
       "check out the whole repo (family-conventions.yml does); if the template moved, this check must move with it"
else
  for f in build/msc.sh msc.sh; do
    git ls-files --error-unmatch "$f" >/dev/null 2>&1 || continue
    deviated msc-template "$f" && continue
    cmp -s "$f" "$_tmpl" && continue
    # platform: a literal newline in a BSD sed replacement is an error, so the newline lives in the
    #           printf format string and sed only adds the indent.
    _diff="$(diff "$_tmpl" "$f" 2>/dev/null | head -6 | sed 's/^/    /')"
    fail "$(printf '%s is not shipyard'\''s canonical msc.sh\n%s' "$f" "$_diff")" \
         "copy it from shipyard: cp \"\$SHIPYARD_SCRIPTS/templates/msc.sh\" $f   (never edit your copy -- change the template)"
  done
fi

# spec: SKILL.md "Family conventions" check 18 -- configure, test and package with shipyard-cmake /
#       shipyard-ctest / shipyard-cpack. It reads lines, not shell syntax; SKILL.md's "Check 18" notes
#       state the deliberate blind spot (a bare "(" before the command), the shapes that still count
#       as a call inside quotes and heredocs, and the known false negatives. Every one of them is
#       pinned by tests/check-family-conventions-*-test.sh, so the list cannot quietly go stale.
cmdlist="$(mktemp "${TMPDIR:-/tmp}/conventions-cmds.XXXXXX")"
TAB="$(printf '\t')"
{
  if [ -n "$CI_FILES" ] && python3 -c 'import yaml' >/dev/null 2>&1; then
    # shellcheck disable=SC2086  # deliberate word-split list of paths
    python3 - $CI_FILES <<'PYEOF'
import sys, yaml
for p in sys.argv[1:]:
    try:
        wf = yaml.safe_load(open(p)) or {}
    except Exception:
        continue          # check 8 owns "this workflow does not parse"; do not report it twice
    if not isinstance(wf, dict):
        continue
    for job in (wf.get("jobs") or {}).values():
        if not isinstance(job, dict):
            continue
        # A job that demonstrably runs off macOS is skipped: there shipyard-cmake runs the host's own
        # cmake, so plain cmake is the same tool -- the same reasoning
        # MavericksShipyardConfig.cmake gives for skipping its refusal unless CMAKE_HOST_APPLE.
        # Requiring it anyway broke container-tools' ubuntu jobs twice, most recently 2026-09-16.
        # Skip ONLY when runs-on is plainly non-macOS; anything unresolvable (an expression, a
        # matrix) is still checked, because a gate that stays silent when it cannot tell is the
        # failure this family keeps paying for.
        ro = job.get("runs-on")
        labels = ro if isinstance(ro, list) else [ro]
        if labels and all(isinstance(l, str) and "${{" not in l for l in labels) \
           and not any("macos" in l.lower() for l in labels):
            continue
        for st in (job.get("steps") or []):
            if not isinstance(st, dict):
                continue
            # `run:` is not necessarily a string. YAML reads an unquoted `run: true` as a BOOL, and
            # `or ""` keeps a True -- which then has no .splitlines() and takes the whole gate down
            # with a traceback pointing at stdin. Ask what it IS.
            run = st.get("run")
            if not isinstance(run, str):
                continue
            for line in run.splitlines():
                print("%s\t%s" % (p, line))
PYEOF
  fi
  for f in $(tracked '*.sh' | grep -v '^tests/'); do
    sed "s|^|$f$TAB|" "$f"
  done
} > "$cmdlist"
# platform: one process per line made this check 71% of the gate's run time on shipyard (about
#           20,000 process starts); one awk pass filters every line instead. `[[:space:]]` and
#           `sub(/^[^\t]*\t/,...)` are verified on BSD awk 20070501. The hits go to a file, not a
#           pipe, so the loop stays in this shell and `fail` still counts.
# spec: SKILL.md "Check 18" -- command position is line start, a separator (; & | or a backtick),
#       "$(", or then/do/exec. A bare "(" is deliberately NOT command position: a whole-org survey
#       found three compliant repos whose only hit was `... || { echo "not built (cmake --build
#       <dir>)"; }`. A `(cd x && cmake ...)` still matches, on the "&".
cmdhits="$(mktemp "${TMPDIR:-/tmp}/conventions-hits.XXXXXX")"
# platform: a failed awk must fail the gate, not pass it as "no hits" -- `set -e` alone would end the
#           run with no word about which check died.
awk -F"$TAB" '{
  l = $0; sub(/^[^\t]*\t/, "", l)
  t = l; sub(/^[[:space:]]+/, "", t)
  if (t == "" || substr(t, 1, 1) == "#") next
  if (l ~ /(^|[;&|`]|[$]\(|[[:space:]]then|[[:space:]]do|[[:space:]]exec|^then|^do|^exec)[[:space:]]*(cmake|ctest|cpack)([[:space:]]|$)/) print
}' "$cmdlist" > "$cmdhits" \
  || fail "check 18 could not scan shell lines (awk failed)" \
          "run \`command -v awk\` ($(command -v awk || echo none)) and make sure it is a working awk"
while IFS="$TAB" read -r f line; do
  deviated shipyard-cmake-only "$f" && continue
  fail "$f runs plain cmake/ctest/cpack: $(printf '%s' "$line" | sed 's/^[[:space:]]*//' | cut -c1-70)" \
       "use shipyard-cmake / shipyard-ctest / shipyard-cpack -- the launchers use the pinned cmake product; macOS refuses foreign or too-old cmakes"
done < "$cmdhits"
rm -f "$cmdlist" "$cmdhits"

# spec: SKILL.md "Family conventions" check 19 -- a repo whose CI builds must CALL the
#       out-of-tree assertion. The assertion asks what the source tree looks like after a
#       build and never how the build ran, so it holds for a build system nobody has invented
#       yet; requiring the call is what makes it impossible to skip by doing nothing. The
#       design this replaces inspected CMakePresets.json's binaryDir instead, which would have
#       exempted clang and golang -- the two repos with the MOST in-tree build references --
#       because they build from shell scripts. ci_mentions strips comment lines, so a
#       commented-out call is not a call.
# spec: SKILL.md "Check 19" -- BOTH halves are required, because --record returns 0
#       unconditionally: a repo that calls only --record has adopted the half that can never
#       fail. Matching the call SHAPE rather than the bare script name is also what tells a call
#       from a mention -- a step name or a trailing comment carries no leading "/" and no
#       argument. The "*" allows the closing quote in `sh "$SHIPYARD_SCRIPTS/...sh" --record`;
#       both that spelling and shipyard's own unquoted `sh scripts/...sh` are in use family-wide.
if [ -n "$CI_FILES" ]; then
  ci_mentions '/assert-tree-clean\.sh"*[[:space:]]*--record' \
    || fail "no workflow records the source tree before the build -- assert-tree-clean.sh --record is never called" \
            "call \$SHIPYARD_SCRIPTS/assert-tree-clean.sh --record before the build; the bare call has nothing to compare against without it"
  ci_mentions '/assert-tree-clean\.sh"*[[:space:]]*$' \
    || fail "no workflow asserts that the build wrote nothing into the source tree" \
            "call \$SHIPYARD_SCRIPTS/assert-tree-clean.sh after the build; --record on its own returns 0 unconditionally and can never fail"
fi

# spec: SKILL.md "Family conventions" check 21 -- a repo that builds a .pkg must run artifact
#       conformance, or nothing checks what its pkg installs: the identity and install-path rules
#       ("Install layout and identity") live in check-artifact-conformance.sh, and a product that
#       never calls it is exempt from all of them by omission. tests/ and test/ are excluded:
#       fixtures build throwaway pkgs on purpose.
_stv_call='(^|[^A-Za-z0-9_.-])stevedore[[:space:]]+(component|product)([[:space:]]|$)'
_stv_call="$_stv_call"'|(^|[;&|`]|[$]\(|[[:space:]]then|[[:space:]]do|^[[:space:]]*-?[[:space:]]*run:)[[:space:]]*((/bin/)?sh([[:space:]]+-[A-Za-z]+)*[[:space:]]+)?"?[^[:space:]=]*(build_component_pkg|set_install_floor)\.sh'
builds_pkg=""; stv_pkg=""
for f in $(tracked '*.sh' '*.yml' '*.yaml' '*.cmake' 'CMakeLists.txt' | grep -Ev '^tests?/'); do
  body="$(grep -v '^[[:space:]]*#' "$f" 2>/dev/null || true)"
  printf '%s\n' "$body" | grep -qE '(^|[^A-Za-z0-9_-])(pkgbuild|productbuild)([[:space:]]|$)' && { builds_pkg="$f"; break; }
  [ -z "$stv_pkg" ] || continue
  printf '%s\n' "$body" | grep -qE "$_stv_call" \
    && ! grandfathered artifact-conformance "$f" && stv_pkg="$f"
done
[ -n "$builds_pkg" ] || [ -z "$stv_pkg" ] || builds_pkg="$stv_pkg via stevedore"
[ -n "$builds_pkg" ] || ! ci_mentions 'sign_and_appcast' || builds_pkg="a signing workflow"
# spec: SKILL.md "Family conventions" checks 21, 24 and 29 -- they judge the repo that PUBLISHES a pkg.
#       What a release uploads is a directory filled by scripts, so it cannot be read statically; a
#       repo that only holds pkg-building code for other repos declares "- pkg-builder-library:
#       <reason>", refused once any workflow names a .pkg, signs an appcast, or runs a file that
#       builds a pkg or, through any chain of scripts naming each other, calls one.
publishes_pkg="$builds_pkg"
if [ -n "$builds_pkg" ] && deviated pkg-builder-library "$REL"; then
  _lib_why=""
  ci_mentions '\.pkg' && _lib_why="a workflow names a .pkg"
  ci_mentions 'sign_and_appcast' && _lib_why="a workflow signs an appcast"
  _lib_set="$(mktemp "${TMPDIR:-/tmp}/conventions-lib.XXXXXX")"
  _lib_names="$(mktemp "${TMPDIR:-/tmp}/conventions-lib.XXXXXX")"
  _lib_files="$(tracked '*.sh' '*.yml' '*.yaml' '*.cmake' 'CMakeLists.txt' | grep -Ev '^tests?/' || true)"
  for f in $_lib_files; do
    grep -v '^[[:space:]]*#' "$f" 2>/dev/null \
      | grep -qE "(^|[^A-Za-z0-9_-])(pkgbuild|productbuild)([[:space:]]|\$)|$_stv_call" && echo "$f"
  done > "$_lib_set"
  _lib_n=-1
  while [ "$(($(wc -l < "$_lib_set")))" -ne "$_lib_n" ]; do
    _lib_n="$(($(wc -l < "$_lib_set")))"
    sed 's|.*/||' "$_lib_set" > "$_lib_names"
    for f in $_lib_files; do
      grep -qxF "$f" "$_lib_set" && continue
      grep -v '^[[:space:]]*#' "$f" 2>/dev/null | grep -qF -f "$_lib_names" && echo "$f" >> "$_lib_set"
    done
  done
  _lib_wf="$(grep '^\.github/workflows/' "$_lib_set" | head -1 || true)"
  [ -z "$_lib_wf" ] || _lib_why="$_lib_wf builds a pkg or runs a script that does"
  rm -f "$_lib_set" "$_lib_names"
  if [ -n "$_lib_why" ]; then
    fail "pkg-builder-library is declared, but $_lib_why -- this repo publishes a pkg, and is judged as one" \
         "remove the pkg-builder-library deviation from INGREDIENTS.md, or move the pkg build and its publishing to the repo that releases the pkg"
  else
    publishes_pkg=""
  fi
fi
if [ -n "$publishes_pkg" ] && ! ci_mentions 'check-artifact-conformance\.sh' && ! deviated artifact-conformance "$REL"; then
  fail "this repo builds a .pkg ($builds_pkg) but no workflow runs check-artifact-conformance.sh -- nothing checks what it installs or under which identity" \
       "pipe artifact-facts.sh into check-artifact-conformance.sh at package time (see the conventions skill, 'Artifact conformance'), or declare '- artifact-conformance: <reason>' under INGREDIENTS.md's ## Conformance deviations"
fi

# spec: SKILL.md "Family conventions" check 20 -- CMakeUserPresets.json is the per-developer
#       preset override. It must be gitignored, or it pollutes git status and gets committed by
#       accident. Keyed on a COMMITTED CMakePresets.json: a repo with no presets has no override
#       channel to protect.
if [ -f CMakePresets.json ] && git ls-files --error-unmatch CMakePresets.json >/dev/null 2>&1; then
  git check-ignore -q CMakeUserPresets.json 2>/dev/null \
    || fail "CMakeUserPresets.json is not gitignored, and it is the per-developer build-location override" \
            "add CMakeUserPresets.json to .gitignore"
fi

# spec: SKILL.md "Family conventions" check 22 -- every tracked script declares its host, and a
#       host-agnostic one runs no macOS-only tool. Delegated to check-host-tools.sh, like 10 and 15,
#       so the family's rule and shipyard's own Linux job cannot drift apart. Opt-in falls out of
#       check-host-tools.sh itself: a repo where no script declares a host passes, saying so.
if [ -f "$SELF/check-host-tools.sh" ]; then
  sh "$SELF/check-host-tools.sh" || status=1
else
  fail "cannot find check-host-tools.sh next to this gate -- the shipyard checkout is incomplete" \
       "check out the whole repo (family-conventions.yml does), not just this one script"
fi

# spec: SKILL.md "Family conventions" check 23 -- a pkg-building repo gets its install scripts and
#       manifest from stage_product.sh, or the layout conformance enforces has no one generating it.
# spec: scripts/check-family-conventions.sh check 18 -- a mention is not a call unless it sits in
#       COMMAND POSITION: line start, a separator (; & | or a backtick), "$(", then/do/exec (check
#       18's own anchor set), a YAML "run:" key or a CMake "COMMAND" keyword, optionally followed by
#       if/elif/while/until/!, which run the command after them. The call is sh or /bin/sh (with
#       option flags) and a word ending stage_product.sh, or a word ending /stage_product.sh; a word
#       holding "=" is an assignment, not a call. SKILL.md's check 23 row lists what this misses.
# spec: SKILL.md "Family conventions" check 23 -- a line that runs a pinned build-chain library's
#       pkg build declares "- staged-by:<library>: <reason>"; it excuses check 23 alone, and only
#       while components/<library>/version is tracked and non-empty.
staged_by=""
for _sb in $(printf '%s\n' "$DEVS" | awk '$1 == "staged-by" { print $2 }'); do
  _pin="components/$_sb/version"
  if git ls-files --error-unmatch -- "$_pin" >/dev/null 2>&1 && grep -q '[^[:space:]]' "$_pin"; then
    staged_by="$_sb"
  else
    fail "staged-by:$_sb is declared, but $_pin is not a tracked, non-empty file -- the library is not a pinned ingredient, so nothing says its build stages this pkg" \
         "pin the library's release in $_pin, or remove the staged-by:$_sb deviation from INGREDIENTS.md"
  fi
done
if [ -n "$builds_pkg" ] && [ -z "$staged_by" ] && ! deviated product-layout "$REL"; then
  staged=""
  for f in $(tracked '*.sh' '*.yml' '*.yaml' '*.cmake' 'CMakeLists.txt' | grep -v '^tests/'); do
    grep -v '^[[:space:]]*#' "$f" 2>/dev/null \
      | grep -Eq '(^|[;&|`]|[$]\(|[[:space:]]then|[[:space:]]do|[[:space:]]exec|^then|^do|^exec|^[[:space:]]*-?[[:space:]]*run:|[[:space:](]COMMAND)[[:space:]]*((if|elif|while|until|!)[[:space:]]+)*((/bin/)?sh([[:space:]]+-[A-Za-z]+)*[[:space:]]+[^[:space:]=]*stage_product\.sh|[^[:space:]=]*/stage_product\.sh)"*([[:space:]]|$)' \
      && { staged="$f"; break; }
  done
  [ -n "$staged" ] || fail "this repo builds a .pkg ($builds_pkg) but never calls stage_product.sh -- its install scripts and manifest are hand-rolled" \
                          "stage the product under usr/local/mavergreen/<name>/ and call \$SHIPYARD_SCRIPTS/stage_product.sh (see the conventions skill, 'Install layout'), declare '- staged-by:<library>: <reason>' if a pinned library's build calls it (components/<library>/version), or declare '- product-layout: <reason>' under INGREDIENTS.md's ## Conformance deviations"
fi

# spec: SKILL.md "Family conventions" check 24 -- every feed URL and updater identity is derived from
#       the registry's repo, so a pkg-building repo the registry does not name publishes feeds nothing polls.
if [ -n "$publishes_pkg" ] && [ -n "${GITHUB_REPOSITORY:-}" ] && ! deviated product-layout "$REL"; then
  _c24=0; registry_lookup shorts "${GITHUB_REPOSITORY#*/}" || _c24=$?
  case "$_c24" in
    0) ;;
    1) fail "this repo builds a .pkg ($builds_pkg), but shipyard's scripts/product-names assigns no product to ${GITHUB_REPOSITORY#*/}" \
            "register its short names with this repo in scripts/product-names, or rename the repo to the one registered; a repo whose release publishes no pkg, holding pkg-building code for others to run, declares '- pkg-builder-library: <reason>' under INGREDIENTS.md's ## Conformance deviations" ;;
    *) fail "cannot look up ${GITHUB_REPOSITORY#*/} in shipyard's registry
$REG_WHY" \
            "fix shipyard's scripts/product-names -- sh product-name.sh check says what is wrong with it" ;;
  esac
fi

# spec: SKILL.md "Family conventions" check 25, and "Rosetta" above -- the family is retiring
#       Rosetta, so an undeclared use is swept before macOS 28 removes Rosetta for good, not found
#       the day it does. Neither the pattern nor a fail() message below may spell what it scans for
#       as one contiguous run of a command word, a space, and its flag -- the same self-match
#       check 16 avoids by writing "package[s]" -- or this check is its own first offender. tests/
#       is scanned too: a best-effort test that SKIPs (77) without Rosetta still runs translated
#       when it doesn't skip, so it still needs a declaration -- see "Rosetta", above.
for f in $(tracked '*.sh' '*.yml' '*.yaml' '*.cmake' 'CMakeLists.txt' '*.bats'); do
  # spec: SKILL.md "Family conventions" check 25 -- a trailing " #..." remark is stripped (a "#"
  #       preceded by whitespace) before matching, so it cannot force a bogus declaration.
  hit="$(grep -v '^[[:space:]]*#' "$f" 2>/dev/null \
    | sed 's/[[:space:]]#.*$//' \
    | grep -E '(^|[^A-Za-z0-9_./-])((/usr/bin/)?arch[[:space:]]+(-x86_64|-arch[[:space:]]+x86_64)|softwareupdate[[:space:]]+--install-rosetta)([[:space:]]|$)' \
    | head -1 | sed 's/^[[:space:]]*//' | cut -c1-70)"
  [ -n "$hit" ] || continue
  deviated rosetta "$f" && continue
  fail "$f depends on Rosetta translation, with no declared rosetta:<path> deviation covering it: $hit" \
       "declare what runs translated, why it can't be native yet, and when to reconsider under INGREDIENTS.md's ## Conformance deviations as '- rosetta:$f: <reason>' (see the conventions skill, 'Rosetta')"
done

# spec: SKILL.md "Family conventions" check 28 -- what a build or test fetches is pinned, in a file
#       Renovate bumps, so a newer release elsewhere changes nothing here without a commit. A fetch of
#       whatever is newest needs a declared unpinned:<path> deviation. A feed URL or an install hint
#       that names a newest-release URL fetches nothing, so only a fetch command's line counts. Like
#       check 25, no pattern below may spell a form it matches contiguously, or the gate is its own
#       first offender.
_unp='(^|[^A-Za-z0-9_.-])gh[[:space:]]+release[[:space:]]+download([[:space:]]+-|[[:space:]]*$)'
_unp="$_unp"'|(^|[^A-Za-z0-9_.-])gh[[:space:]]+release[[:space:]]+view[[:space:]]+(-R|--repo|-[^|;]*[[:space:]](-R|--repo))'
_unp="$_unp"'|(curl|wget|shipyard_curl)[[:space:]][^|;]*/releases/lates[t]'
_unp="$_unp"'|(^|[^A-Za-z0-9_.-])gh[[:space:]]+api[[:space:]]+[^[:space:]]*/releases/lates[t]'
_unp="$_unp"'|((npm|pnpm|yarn|bun)[[:space:]]+(install|i|add|exec|x|dlx)|npx|go[[:space:]]+(install|run|get)|pipx[[:space:]]+(install|run)|cargo[[:space:]]+install|uvx)[[:space:]][^|;]*@lates[t]([^A-Za-z0-9_.-]|$)'
_unp="$_unp"'|(FROM|image:|docker[[:space:]]+(pull|run))[[:space:]]+[^[:space:]]+:lates[t]([^A-Za-z0-9_.-]|$)'
for f in $(tracked '*.sh' '*.yml' '*.yaml' '*.cmake' 'CMakeLists.txt' '*.bats' 'Dockerfile*' '*/Dockerfile*'); do
  hit="$(grep -v '^[[:space:]]*#' "$f" 2>/dev/null \
    | sed 's/[[:space:]]#.*$//' \
    | grep -E "$_unp" \
    | head -1 | sed 's/^[[:space:]]*//' | cut -c1-90)"
  [ -n "$hit" ] || continue
  deviated unpinned "$f" && continue
  fail "$f fetches whatever release is newest instead of a pinned version, with no declared unpinned:<path> deviation: $hit" \
       "pin the version in a file a Renovate manager tracks and fetch that one, or declare under INGREDIENTS.md's ## Conformance deviations '- unpinned:$f: <why it must be the newest, and when to reconsider>' (see the conventions skill, check 28)"
done

# spec: SKILL.md "Family conventions" check 29, and "Acceptance on real 10.9" -- a pkg-building
#       repo's release.yml has a job whose steps use Mavergreen/mavericks-vm, and its publish job
#       needs that job directly; a job calling a LOCAL reusable workflow that does is that job. Only
#       an unscoped on-target deviation stands in for the job; a scoped one declares a gap in the
#       job's coverage. A workflow that does not parse is check 8's, and no PyYAML has already failed
#       check 8.
if [ -n "$publishes_pkg" ] && ! printf '%s\n' "$DEVS" | grep -q '^on-target \* ' \
   && python3 -c 'import yaml' >/dev/null 2>&1; then
  _c29="$(python3 - "$REL" <<'PY'
import sys, yaml
try:
    wf = yaml.safe_load(open(sys.argv[1])) or {}
except Exception:
    sys.exit(0)
jobs = wf.get("jobs") if isinstance(wf, dict) else None
jobs = {str(k): v for k, v in jobs.items() if isinstance(v, dict)} if isinstance(jobs, dict) else {}
def runs_vm(job):
    return any(isinstance(st, dict) and isinstance(st.get("uses"), str)
               and st["uses"].lower().startswith("mavergreen/mavericks-vm@")
               for st in (job.get("steps") or []))
def on_vm(job):
    if runs_vm(job):
        return True
    u = job.get("uses")
    if not isinstance(u, str) or not u.startswith("./.github/workflows/"):
        return False
    try:
        called = yaml.safe_load(open(u[2:])) or {}
    except Exception:
        return False
    cj = called.get("jobs") if isinstance(called, dict) else None
    return isinstance(cj, dict) and any(isinstance(b, dict) and runs_vm(b) for b in cj.values())
vm = [j for j, b in jobs.items() if on_vm(b)]
pubs = [j for j, b in jobs.items() if isinstance(b.get("uses"), str) and "publish-release.yml" in b["uses"]]
if not pubs and "publish" in jobs:
    pubs = ["publish"]
if not vm:
    print("novm")
elif not pubs:
    print("nopub %s" % ",".join(vm))
else:
    for p in pubs:
        needs = jobs[p].get("needs") or []
        needs = [needs] if isinstance(needs, str) else [str(n) for n in needs]
        if not any(v in needs for v in vm):
            print("unneeded %s %s" % (p, ",".join(vm)))
PY
)" || fail "check 29 could not read $REL's jobs (python3 failed)" "run python3 -c 'import yaml' and make sure it works"
  _decl="or, where no 10.9 acceptance job exists yet, declare '- on-target: <why, and its exit>' under INGREDIENTS.md's ## Conformance deviations (see the conventions skill, 'Acceptance on real 10.9')"
  while read -r _k _a _b; do
    case "$_k" in
      novm) fail "this repo builds a .pkg ($builds_pkg) but no job in $REL installs and runs the pkg on real 10.9 (Mavergreen/mavericks-vm) -- it can publish a pkg nobody has installed on the platform it targets" \
                 "add a job to $REL that installs the run's own pkg in the 10.9 guest with Mavergreen/mavericks-vm@v1 and runs the product and its tests, and add it to publish's needs: -- a job in another workflow file counts only when a release.yml job calls that file as ./.github/workflows/<file>.yml, since publish can only need jobs in its own workflow; $_decl" ;;
      nopub) fail "$REL has no publish job that needs its 10.9 acceptance job ($_a): no job calls publish-release.yml or is named publish" \
                  "publish through Mavergreen/shipyard/.github/workflows/publish-release.yml@v1 in a job whose needs: include $_a" ;;
      unneeded) fail "$REL's publish job ($_a) does not need its 10.9 acceptance job ($_b) -- a release can publish before, or without, the pkg passing on real 10.9" \
                     "add one of ($_b) to $_a's needs:" ;;
    esac
  done <<EOF
$_c29
EOF
fi

# spec: SKILL.md "Family conventions" check 35 -- a pkg is built by stevedore, which runs on any host;
#       a direct call to the system packager ties the build to a macOS runner. tests/ and test/ build
#       throwaway pkgs on purpose, as in check 21.
for f in $(tracked '*.sh' '*.yml' '*.yaml' '*.cmake' 'CMakeLists.txt' | grep -Ev '^tests?/'); do
  grep -v '^[[:space:]]*#' "$f" 2>/dev/null | grep -qE '(^|[^A-Za-z0-9_-])(pkgbuild|productbuild)([[:space:]]|$)' || continue
  excused packager "$f" && continue
  fail "packager $f: builds a pkg with the system packager directly, which only a macOS host has" \
       "build it with stevedore's component and product commands, or declare '- packager:$f: <why it must, and its exit>' under INGREDIENTS.md's ## Conformance deviations (see the conventions skill, check 35)"
done

# spec: SKILL.md "Family conventions" check 41 -- what the unified toolchains removed or renamed is
#       refused by name. tests/ and test/ are excluded, as in check 35: a test asserting a name is gone
#       has to name it. Like check 16, no pattern below spells a name it matches, or this gate is its
#       own first offender.
_tn_mode='(MAVERICKS_MOD[E]|mavericks_mod[e])[^A-Za-z0-9_]'
_tn_fn="mavericks_require_expected_""mode"; _tn_var="MAVERICKS_EXPECTED_""MODE"
_tn_pre="mavericks-""native and mavericks-""cross"
for f in $(tracked '*.sh' '*.yml' '*.yaml' '*.cmake' 'CMakeLists.txt' '*.bats' '*CMakePresets.json' | grep -Ev '^tests?/'); do
  _tn="$(grep -v '^[[:space:]]*#' "$f" 2>/dev/null | sed 's/[[:space:]]#.*$//' || :)"
  [ -n "$_tn" ] || continue
  _why=""
  printf '%s\n' "$_tn" | grep -q 'mavericks_require_expected_mod[e]' \
    && _why="$_why; ${_tn_fn}() is removed: delete the call"
  printf '%s\n' "$_tn" | grep -q 'MAVERICKS_EXPECTED_MOD[E]' \
    && _why="$_why; $_tn_var is gone: delete it and inherit mavericks-x86_64 or macos-arm64"
  printf '%s\n' "$_tn" | grep -qE '(^|[^A-Za-z0-9_-])maverick[s]-(native|cross)([^A-Za-z0-9_-]|$)' \
    && _why="$_why; the $_tn_pre presets are removed: name mavericks-x86_64 (or macos-arm64 for an arm64 build)"
  printf '%s\n' "$_tn" | grep -E "$_tn_mode" \
    | grep -qE "(=|STREQUAL|MATCHES)[[:space:]]*[\"']?(nativ[e]|cros[s])([\"'|)[:space:]]|\$)|[\"'(|^](nativ[e]|cros[s])[|)\$\"']" \
    && _why="$_why; the build mode is compared with native or cross, which it never is now: native is mavericks, cross is modern"
  [ -n "$_why" ] || continue
  excused toolchain-names "$f" && continue
  fail "toolchain-names $f: names what the unified toolchains removed or renamed${_why}" \
       "make each change named above, or declare '- toolchain-names:$f: <reason, exit>' under INGREDIENTS.md's ## Conformance deviations (see the conventions skill, check 41)"
done

# spec: SKILL.md "Family conventions" check 36 -- a job on a macos-* runner needs a declared reason:
#       those runners are scarce. A runs-on of ${{ matrix.X }} is read through the job's matrix. No
#       PyYAML already failed check 8.
if python3 -c 'import yaml' >/dev/null 2>&1; then
  # shellcheck disable=SC2086  # CI_FILES is a deliberate word-split list of paths
  _c36="$(python3 - $CI_FILES <<'PY'
import json, os, re, sys, yaml
seen = set()
for path in sys.argv[1:]:
    try:
        wf = yaml.safe_load(open(path)) or {}
    except Exception:
        continue
    jobs = wf.get("jobs") if isinstance(wf, dict) else None
    if not isinstance(jobs, dict):
        continue
    for name, job in jobs.items():
        key = "%s:%s" % (os.path.basename(path), name)
        if not isinstance(job, dict) or key in seen:
            continue
        runs = json.dumps(job.get("runs-on", ""))
        if "matrix" in runs:
            runs += json.dumps((job.get("strategy") or {}).get("matrix", ""))
        if re.search(r"(macos|xcode)-", runs, re.I):
            seen.add(key)
            print(key)
PY
)" || fail "check 36 could not read the workflows (python3 failed)" "run python3 -c 'import yaml' and make sure it works"
  for _j in $_c36; do
    excused macos-runner "$_j" && continue
    fail "macos-runner $_j: that job runs on a macos-* runner, and those are scarce" \
         "move the job to Linux (stevedore builds pkgs there), or declare '- macos-runner:$_j: <why it needs macOS, and its exit>' under INGREDIENTS.md's ## Conformance deviations (see the conventions skill, check 36)"
  done
fi

# spec: SKILL.md "Family conventions" check 37 -- an arm64 slice is a declared deviation, and what
#       declares one runs it: release.yml has a modern-smoke job on a macos-* runner that publish
#       needs exactly when INGREDIENTS.md declares '- arm64:<glob>: <reason>'. An
#       '- arm64-pure-go:<glob>: <reason>' slice is proven statically at conformance instead, so it
#       alone needs no job. Conformance holds the pkg to the declaration. No PyYAML already failed check 8.
_ms="modern-smoke release.yml:modern-smoke"
if ! grandfathered modern-smoke release.yml:modern-smoke && python3 -c 'import yaml' >/dev/null 2>&1; then
  _c37="$(python3 - "$REL" <<'PY'
import json, re, sys, yaml
try:
    wf = yaml.safe_load(open(sys.argv[1])) or {}
except Exception:
    sys.exit(0)
jobs = wf.get("jobs") if isinstance(wf, dict) else None
jobs = {str(k): v for k, v in jobs.items() if isinstance(v, dict)} if isinstance(jobs, dict) else {}
job = jobs.get("modern-smoke")
if job is None:
    sys.exit(0)
print("job")
runs = json.dumps(job.get("runs-on", ""))
if "matrix" in runs:
    runs += json.dumps((job.get("strategy") or {}).get("matrix", ""))
if not re.search(r"(macos|xcode)-", runs, re.I):
    print("offmac")
pubs = [j for j, b in jobs.items() if isinstance(b.get("uses"), str) and "publish-release.yml" in b["uses"]]
if not pubs and "publish" in jobs:
    pubs = ["publish"]
for p in pubs or ["publish"]:
    needs = jobs.get(p, {}).get("needs") or []
    needs = [needs] if isinstance(needs, str) else [str(n) for n in needs]
    if "modern-smoke" not in needs:
        print("unneeded %s" % p)
PY
)" || fail "check 37 could not read $REL's jobs (python3 failed)" "run python3 -c 'import yaml' and make sure it works"
  _decl37="$(printf '%s\n' "$DEVS" | awk '$1 == "arm64" { print $2; exit }')"
  _pure37="$(printf '%s\n' "$DEVS" | awk '$1 == "arm64-pure-go" { print $2; exit }')"
  _job37=no; printf '%s\n' "$_c37" | grep -qx job && _job37=yes
  if [ -z "$_decl37" ] && [ -n "$_pure37" ] && [ "$_job37" = yes ]; then
    fail "$_ms: release.yml has a modern-smoke job, but INGREDIENTS.md declares only arm64-pure-go slices, which conformance proves on Linux -- the job spends a macOS runner on nothing it must prove" \
         "remove the job and its macos-runner declaration, or declare the slice '- arm64:<install-path glob>: <reason>' instead (see the conventions skill, check 37)"
  elif [ -n "$_decl37" ] && [ "$_job37" = no ]; then
    fail "$_ms: INGREDIENTS.md declares an arm64 slice, but release.yml has no modern-smoke job -- nothing runs the arm64 slice before it ships" \
         "add a job named modern-smoke to $REL, on a macos-* runner, that installs the run's own pkg and runs its arm64 slice, and add it to publish's needs: (see the conventions skill, check 37)"
  elif [ -z "$_decl37" ] && [ "$_job37" = yes ]; then
    fail "$_ms: release.yml has a modern-smoke job, but INGREDIENTS.md declares no arm64 slice -- an arm64 slice ships only with a reason" \
         "declare '- arm64:<install-path glob>: <who runs it on Apple Silicon, and why>' under INGREDIENTS.md's ## Conformance deviations, or remove the job and ship x86_64 only (see the conventions skill, check 37)"
  elif [ "$_job37" = yes ]; then
    printf '%s\n' "$_c37" | grep -qx offmac \
      && fail "$_ms: the modern-smoke job does not run on a macos-* runner -- an arm64 slice runs only on Apple Silicon" \
              "give the modern-smoke job in $REL runs-on: macos-<version> (see the conventions skill, check 37)"
    for _p in $(printf '%s\n' "$_c37" | sed -n 's/^unneeded //p'); do
      fail "$_ms: publish does not need the modern-smoke job ($_p) -- a release can ship an arm64 slice nothing ran" \
           "add modern-smoke to $_p's needs: in $REL (see the conventions skill, check 37)"
    done
  fi
fi

# spec: SKILL.md "Family conventions" check 38 -- a job on a macos-* or xcode-* runner needs, through
#       needs:, a job on an ubuntu-* runner, so it never starts to fail on what Linux could have caught.
#       A call to a shipyard reusable workflow (all on ubuntu-*, held by
#       tests/shipyard-workflow-coupling-test.sh), or to a local one whose every job runs on ubuntu-*, is
#       such a job; a workflow_call-only file is gated by its caller, and a call to a local workflow
#       holding a macOS job is held to the rule itself. No PyYAML already failed check 8.
if python3 -c 'import yaml' >/dev/null 2>&1; then
  # shellcheck disable=SC2086  # CI_FILES is a deliberate word-split list of paths
  _c38="$(python3 - $CI_FILES <<'PY'
import json, os, re, sys, yaml
MAC = re.compile(r"(macos|xcode)-", re.I)
def load(path):
    try:
        wf = yaml.safe_load(open(path)) or {}
    except Exception:
        return {}
    return wf if isinstance(wf, dict) else {}
def jobs_of(wf):
    jobs = wf.get("jobs")
    return {str(k): v for k, v in jobs.items() if isinstance(v, dict)} if isinstance(jobs, dict) else {}
def runs(job):
    r = json.dumps(job.get("runs-on", ""))
    if "matrix" in r:
        r += json.dumps((job.get("strategy") or {}).get("matrix", ""))
    return r
def local(job):
    u = job.get("uses")
    if isinstance(u, str) and u.startswith("./.github/workflows/"):
        return jobs_of(load(u[2:]))
    return None
def on_mac(job):
    if MAC.search(runs(job)):
        return True
    called = local(job)
    return bool(called) and any(MAC.search(runs(b)) for b in called.values())
def on_linux(job):
    u = job.get("uses")
    if isinstance(u, str):
        if u.startswith("Mavergreen/shipyard/.github/workflows/"):
            return True
        called = local(job)
        return bool(called) and all(on_linux(b) for b in called.values())
    r = runs(job)
    return "ubuntu-" in r and not re.search(r"(macos|xcode|windows)-|self-hosted", r, re.I)
def needs(job):
    n = job.get("needs") or []
    return [n] if isinstance(n, str) else [str(x) for x in n]
def reusable_only(wf):
    on = wf.get("on", wf.get(True))
    keys = list(on) if isinstance(on, (dict, list)) else [on]
    return keys == ["workflow_call"]
for path in sys.argv[1:]:
    wf = load(path)
    if reusable_only(wf):
        continue
    jobs = jobs_of(wf)
    for name, job in jobs.items():
        if not on_mac(job):
            continue
        seen, todo, ok = set(), list(needs(job)), False
        while todo and not ok:
            n = todo.pop()
            if n in seen or n not in jobs:
                continue
            seen.add(n)
            ok = on_linux(jobs[n])
            todo.extend(needs(jobs[n]))
        if not ok:
            print("%s:%s" % (os.path.basename(path), name))
PY
)" || fail "check 38 could not read the workflows (python3 failed)" "run python3 -c 'import yaml' and make sure it works"
  for _j in $_c38; do
    grandfathered linux-gate "$_j" && continue
    fail "linux-gate $_j: that job runs on a macOS runner, and nothing it needs runs on Linux first -- it can spend a scarce macOS runner failing on what a Linux job would have caught" \
         "add needs: on a Linux gate job (runs-on: ubuntu-latest) that runs the host-agnostic checks first: the release notes (release-notes.sh), check-ingredient-pins.sh and the family conventions (see the conventions skill, check 38)"
  done
fi

# spec: SKILL.md "Family conventions" check 39 -- modern-smoke runs only in a run that will publish:
#       its if: carries, as top-level && terms, every term of the publish job's if: but the status
#       functions, so the decision is the publish job's own (one shared output, never a second copy).
#       No PyYAML already failed check 8.
if ! grandfathered smoke-gate release.yml:modern-smoke && python3 -c 'import yaml' >/dev/null 2>&1; then
  _c39="$(python3 - "$REL" <<'PY'
import re, sys, yaml
try:
    wf = yaml.safe_load(open(sys.argv[1])) or {}
except Exception:
    sys.exit(0)
jobs = wf.get("jobs") if isinstance(wf, dict) else None
jobs = {str(k): v for k, v in jobs.items() if isinstance(v, dict)} if isinstance(jobs, dict) else {}
smoke = jobs.get("modern-smoke")
if smoke is None:
    sys.exit(0)
def split(e, sep):
    out, depth, q, cur, i = [], 0, None, "", 0
    while i < len(e):
        c = e[i]
        if q:
            q = None if c == q else q
        elif c in "'\"":
            q = c
        elif c == "(":
            depth += 1
        elif c == ")":
            depth -= 1
        elif depth == 0 and sep and e.startswith(sep, i):
            out.append(cur); cur = ""; i += len(sep); continue
        if depth < 0:
            return None
        cur += c; i += 1
    out.append(cur)
    return out if depth == 0 else None
def strip(e):
    e = re.sub(r"\s+", " ", str(e)).strip()
    m = re.fullmatch(r"\$\{\{(.*)\}\}", e)
    if m:
        e = m.group(1).strip()
    while e.startswith("(") and e.endswith(")") and split(e[1:-1], None) is not None:
        e = e[1:-1].strip()
    return e
def terms(e):
    parts = split(strip(e), "&&") or [strip(e)]
    out = [strip(t) for t in parts]
    return [t for t in out if t and not re.fullmatch(r"!? ?(always|success|failure|cancelled)\(\)", t)]
pubs = [j for j, b in jobs.items() if isinstance(b.get("uses"), str) and "publish-release.yml" in b["uses"]]
if not pubs and "publish" in jobs:
    pubs = ["publish"]
have = set(terms(smoke.get("if", "")))
for p in pubs:
    want = terms(jobs[p].get("if", ""))
    if not want:
        print("noif %s" % p)
    elif not all(t in have for t in want):
        print("ungated %s %s" % (p, " && ".join(want)))
PY
)" || fail "check 39 could not read $REL's jobs (python3 failed)" "run python3 -c 'import yaml' and make sure it works"
  _sg="smoke-gate release.yml:modern-smoke"
  while read -r _k _p _cond; do
    case "$_k" in
      noif) fail "$_sg: the publish job ($_p) has no if:, so nothing in $REL says which runs publish, and modern-smoke has no condition to share" \
                 "gate $_p on the run's publish decision, an output such as needs.<job>.outputs.publish == 'yes', and give modern-smoke the same if: (see the conventions skill, check 39)" ;;
      ungated) fail "$_sg: modern-smoke can run where the publish job ($_p) does not -- its if: lacks $_p's condition ($_cond), so a push, a PR or a branch run spends a macOS runner on a smoke nothing will ship" \
                    "give modern-smoke if: $_cond, the same condition $_p reads (see the conventions skill, check 39)" ;;
    esac
  done <<EOF
$_c39
EOF
fi

# spec: SKILL.md "Family conventions" check 40 -- INGREDIENTS.md's "## Versioning" declares each
#       product's scheme, in versioning.sh's grammar.
if _v40="$(sh "$SELF/versioning.sh" 2>/dev/null)"; then
  [ -n "$_v40" ] \
    || fail "INGREDIENTS.md declares no versioning scheme — every release is held to one" \
            "add \"## Versioning\" with \"- <scheme>\" (port, self-upstream-date, semver, date-semver or counter), or \"- <short>: <scheme>\" per product (see the conventions skill, check 40)"
else
  _v40="$(sh "$SELF/versioning.sh" 2>&1 >/dev/null || :)"
  while IFS= read -r _m; do
    fail "versioning ${_m#versioning: }" \
         "fix the entry it names (grammar: \"- <scheme>\" or \"- <short>: <scheme>\") (see the conventions skill, check 40)"
  done <<EOF
$_v40
EOF
fi

# spec: SKILL.md "Family conventions" check 40b -- release.yml derives its version with
#       release-version.sh and with no other deriver; release-decision.sh, the one publish decision
#       (QUEUE 230), calls release-version.sh itself (tests/check-family-conventions-9-test.sh "decision").
_rel40="$(grep -v '^[[:space:]]*#' "$REL" || :)"
_fix40b='decide once with sh "$SHIPYARD_SCRIPTS/release-decision.sh" --product <short> (its version= line), or derive the version with sh "$SHIPYARD_SCRIPTS/release-version.sh" --product <short> --mode "$(sh "$SHIPYARD_SCRIPTS/release-mode.sh")", and pass it to every job (see the conventions skill, check 40b)'
for _n in resolve-version self-upstream-version shipyard-version version; do
  printf '%s\n' "$_rel40" | grep -qE "(^|[^-[:alnum:]_])$_n\\.sh" \
    && fail "$REL takes its version from $_n.sh, not release-version.sh" "$_fix40b"
done
printf '%s\n' "$_rel40" | grep -qE '(^|[^-[:alnum:]_])release-(version|decision)\.sh' \
  || fail "$REL never calls release-version.sh or release-decision.sh" "$_fix40b"

# spec: SKILL.md "Family conventions" check 40c -- release.yml has a version-check job on an ubuntu-*
#       runner that runs check-release-version.sh --publishing, and every job on a macos-* or xcode-*
#       runner, and the publish job, reaches it through needs:. No PyYAML already failed check 8.
if python3 -c 'import yaml' >/dev/null 2>&1; then
  _c40c="$(python3 - "$REL" <<'PY'
import json, re, sys, yaml
MAC = re.compile(r"(macos|xcode)-", re.I)
def load(path):
    try:
        wf = yaml.safe_load(open(path)) or {}
    except Exception:
        return {}
    return wf if isinstance(wf, dict) else {}
def jobs_of(wf):
    jobs = wf.get("jobs")
    return {str(k): v for k, v in jobs.items() if isinstance(v, dict)} if isinstance(jobs, dict) else {}
def runs(job):
    r = json.dumps(job.get("runs-on", ""))
    if "matrix" in r:
        r += json.dumps((job.get("strategy") or {}).get("matrix", ""))
    return r
def local(job):
    u = job.get("uses")
    if isinstance(u, str) and u.startswith("./.github/workflows/"):
        return jobs_of(load(u[2:]))
    return None
def on_mac(job):
    if MAC.search(runs(job)):
        return True
    called = local(job)
    return bool(called) and any(MAC.search(runs(b)) for b in called.values())
def needs(job):
    n = job.get("needs") or []
    return [n] if isinstance(n, str) else [str(x) for x in n]
def live(run):
    return "\n".join(l for l in str(run).splitlines() if not l.lstrip().startswith("#"))
jobs = jobs_of(load(sys.argv[1]))
vc = jobs.get("version-check")
if vc is None:
    print("missing")
else:
    r = runs(vc)
    if "ubuntu-" not in r or re.search(r"(macos|xcode|windows)-|self-hosted", r, re.I):
        print("offlinux %s" % re.sub(r"\s+", "", r))
    steps = vc.get("steps") if isinstance(vc.get("steps"), list) else []
    if not any(isinstance(s, dict) and "check-release-version.sh" in live(s.get("run", ""))
               and "--publishing" in live(s.get("run", "")) for s in steps):
        print("nopublishing")
    RV = re.compile(r"(^|[^-\w])release-version\.sh")
    CRV = re.compile(r"check-release-version\.sh")
    MODE = re.compile(r"(^|\s)--mode(\s|=|$)")
    def calls(pattern):
        text = "\n".join(live(s.get("run", "")) for s in steps if isinstance(s, dict))
        for l in re.sub(r"\\\n", " ", text).splitlines():
            for m in pattern.finditer(l):
                yield re.split(r"&&|\|\||[;|]", l[m.end():])[0]
    if any(MODE.search(c) for c in calls(RV)) and any(not MODE.search(c) and re.search(r"(^|\s)--version(\s|=|$)", c) for c in calls(CRV)):
        print("nomode")
pubs = [j for j, b in jobs.items() if isinstance(b.get("uses"), str) and "publish-release.yml" in b["uses"]]
if not pubs and "publish" in jobs:
    pubs = ["publish"]
GH = re.compile(r"(^|[\s;&|(])gh\s+release\s+(create|upload)\b")
for name, job in jobs.items():
    if name in pubs:
        continue
    for body in [job] + list((local(job) or {}).values()):
        steps = body.get("steps") if isinstance(body.get("steps"), list) else []
        if any(isinstance(s, dict) and ("action-gh-release" in str(s.get("uses", "")) or GH.search(live(s.get("run", ""))))
               for s in steps):
            print("publisher %s" % name)
            break
for name, job in jobs.items():
    if name == "version-check":
        continue
    kind = "publish" if name in pubs else "mac" if on_mac(job) else None
    if kind is None:
        continue
    seen, todo, ok = set(), list(needs(job)), False
    while todo and not ok:
        n = todo.pop()
        if n in seen or n not in jobs:
            continue
        seen.add(n)
        ok = n == "version-check"
        todo.extend(needs(jobs[n]))
    if not ok:
        print("%s %s" % (kind, name))
PY
)" || fail "check 40c could not read $REL's jobs (python3 failed)" "run python3 -c 'import yaml' and make sure it works"
  _fix40c="add a job version-check to $REL, runs-on: ubuntu-latest, whose step runs V=\"\$(sh \"\$SHIPYARD_SCRIPTS/release-version.sh\" --product <short>)\" and sh \"\$SHIPYARD_SCRIPTS/check-release-version.sh\" --product <short> --version \"\$V\" --sha \"\$GITHUB_SHA\" --publishing <yes|no>, both with the same --mode when release-version.sh takes one"
  while read -r _k _j; do
    case "$_k" in
      missing) fail "version-check: $REL has no job named version-check — nothing proves the release's version, and its notes, on Linux before a macOS runner or the publish spends anything" \
                    "$_fix40c, and add it to the needs: of every macOS job and of the publish job (see the conventions skill, check 40c)" ;;
      offlinux) fail "version-check version-check: that job runs on $_j, not an ubuntu-* runner — the check is host-agnostic and must not wait for a scarce macOS runner" \
                     "give version-check runs-on: ubuntu-latest (see the conventions skill, check 40c)" ;;
      nomode) fail "version-check version-check: release-version.sh there takes --mode but a check-release-version.sh --version call does not — it checks against auto, so every local-mode release is refused" \
                   "pass check-release-version.sh the same --mode \"\$mode\" that release-version.sh gets (see the conventions skill, check 40c)" ;;
      nopublishing) fail "version-check version-check: no step runs check-release-version.sh with --publishing — the job checks neither the version nor, in a run that publishes, its notes" \
                         "$_fix40c (see the conventions skill, check 40c)" ;;
      mac) fail "version-check $_j: that job runs on a macOS runner and does not reach version-check through needs: — it can spend a scarce runner on a release whose version or notes are wrong" \
                "add version-check to $_j's needs:, or to the needs: of a job it needs (see the conventions skill, check 40c)" ;;
      publish) fail "version-check $_j: the publish job does not reach version-check through needs: — it can publish a version nothing checked" \
                    "add version-check to $_j's needs: (see the conventions skill, check 40c)" ;;
      publisher) fail "version-check $_j: that job publishes a release itself (action-gh-release, gh release create or upload), not through publish-release.yml — nothing re-checks its version and notes before the upload" \
                      "publish only through Mavergreen/shipyard/.github/workflows/publish-release.yml@v1 (see the conventions skill, check 40c)" ;;
    esac
  done <<EOF
$_c40c
EOF
fi

# spec: SKILL.md "Family conventions" check 40d -- no workflow triggers on a pushed tag: a release's
#       version is derived, never hand-chosen. No PyYAML already failed check 8.
if [ -n "$CI_FILES" ] && python3 -c 'import yaml' >/dev/null 2>&1; then
  # shellcheck disable=SC2086  # CI_FILES is a deliberate word-split list of paths
  _c40d="$(python3 - $CI_FILES <<'PY'
import sys, yaml
for path in sys.argv[1:]:
    try:
        wf = yaml.safe_load(open(path)) or {}
    except Exception:
        continue
    on = wf.get("on", wf.get(True)) if isinstance(wf, dict) else None
    push = on.get("push") if isinstance(on, dict) else None
    if isinstance(push, dict) and ("tags" in push or "tags-ignore" in push):
        print(path)
PY
)" || fail "check 40d could not read the workflows (python3 failed)" "run python3 -c 'import yaml' and make sure it works"
  for _f in $_c40d; do
    fail "$_f triggers on a pushed tag — a pushed tag is a hand-chosen version" \
         "remove the tags: trigger; a release is a push to main or a workflow_dispatch (see the conventions skill, check 40d)"
  done
fi

# spec: SKILL.md "Family conventions" check 27 -- superpowers working files live in the gitignored
#       .superpowers/, and an IDE's per-user state (.idea/) is never tracked. Both dirs must be
#       ignored AND nothing may be tracked under them or under docs/superpowers/, nor a backlog file
#       anywhere (a repo's backlog is QUEUE.md under .superpowers/), nor a line citing one of its
#       entries. Needs git, like check 7.
if git rev-parse --git-dir >/dev/null 2>&1; then
  for _d in .superpowers .idea; do
    grep -qxE "/?\\$_d/?" .gitignore 2>/dev/null \
      || fail ".gitignore has no line ignoring $_d/" \
              "add a line '$_d/' to .gitignore"
  done
  for _d in .superpowers docs/superpowers .idea; do
    if [ -n "$(git ls-files -- "$_d/" | head -1)" ]; then
      fail "files are tracked under $_d/, which is never committed" \
           "git rm -r --cached $_d (the files stay on disk), and make sure .gitignore ignores it"
    fi
  done
  _backlogs="$(tracked | grep -v '^\.superpowers/' | grep -iE '(^|/)(backlog|queue|todo)(\.(md|markdown|txt))?$' || :)"
  [ -z "$_backlogs" ] || while IFS= read -r _f; do
    fail "$_f is a tracked backlog, which is never committed" \
         "move its entries into QUEUE.md under the gitignored .superpowers/, git rm $_f, and write inline the reason any tracked file cited one of its entries for"
  done <<EOF
$_backlogs
EOF
  _cites="$(git grep -nIE '(BACKLOG|QUEUE)([.]md)? ?#[0-9]' | cut -d: -f1-2)"
  _wrapped="$(git grep -lIE '(BACKLOG|QUEUE)([.]md)?[[:space:]]*$' | while IFS= read -r _f; do
    awk -v f="$_f" 'held && /^[[:space:]]*((#|\/\/|[*]|--|;)[[:space:]]*)?#[0-9]/ { print f ":" (NR - 1) }
                    { held = /(BACKLOG|QUEUE)([.]md)?[[:space:]]*$/ }' "$_f"
  done)"
  _cites="$(printf '%s\n%s\n' "$_cites" "$_wrapped" | grep . || :)"
  [ -z "$_cites" ] || while IFS= read -r _c; do
    fail "$_c cites a queue entry by number, which no reader of a tracked file can look up" \
         "write the reason itself on that line, where a reader without the queue can use it"
  done <<EOF
$_cites
EOF
else
  echo "check-family-conventions: not a git checkout — cannot check .superpowers/ and .idea/" >&2; status=1
fi

[ "$status" -eq 0 ] && echo "check-family-conventions: ok"

exit "$status"
