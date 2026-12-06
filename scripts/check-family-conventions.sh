#!/bin/sh
# platform: host-agnostic
#   usage: check-family-conventions.sh [--require-native-renovate-counter]
# spec: claude-plugins/mavergreen/skills/mavergreen-conventions/SKILL.md, "Family
#       conventions (checked, not just written down)" -- the why and history for every check below
#       lives there; each check's fail() message carries the actionable summary.
set -eu
case "$#:${1:-}" in
  0:|1:--require-native-renovate-counter) ;;
  *) printf '%s\n' 'usage: check-family-conventions.sh [--require-native-renovate-counter]' >&2; exit 2 ;;
esac
renovate_counter_blocked=0
SELF="$(cd "$(dirname "$0")" && pwd)"   # siblings live here (.shipyard/scripts in a consumer)
. "$SELF/registry-lookup.sh"
REL=".github/workflows/release.yml"
status=0
fail() { echo "check-family-conventions: $1" >&2; echo "    fix: $2" >&2; status=1; }
renovate_has_regex=no
# spec: tests/check-family-conventions-1-test.sh -- both routes reject exact copies of direct shared preset values.
check_renovate_config() {
  config=.github/renovate.json
  renovate_index=$(git ls-files --stage -- "$config" 2>/dev/null) || renovate_index=
  regular_index=yes
  if [ -z "$renovate_index" ]; then
    [ "$1" = product ] && [ -f "$config" ] || return 0
  elif ! printf '%s\n' "$renovate_index" | awk '
     $1 ~ /^100(644|755)$/ && $3 == "0" && $4 == ".github/renovate.json" { regular++ }
     END { exit NR != 1 || regular != 1 }
   '; then
    regular_index=no
  fi
  if [ "$regular_index" != yes ] || [ -L .github ] || [ -L "$config" ] || [ ! -f "$config" ] || [ ! -r "$config" ]; then
    fail 'cannot read the tracked Renovate config as a regular file' 'restore the regular .github/renovate.json in this checkout'
    return
  fi
  preset_work="$(mktemp -d "${TMPDIR:-/tmp}/family-renovate.XXXXXX")"
  if sh "$SELF/policy/structured/read.sh" read-json "$config" --out "$preset_work/model" &&
     sh "$SELF/policy/structured/bind-source.sh" "$preset_work/model" "$config" json; then
    # spec: tests/check-family-conventions-1-test.sh -- both gates classify the same direct preset metadata.
    if ! LC_ALL=C awk -f "$SELF/policy/renovate-shared-metadata.awk" "$preset_work/model"; then
      fail 'renovate.json needs the canonical schema and shared preset' \
           'set the top-level Renovate schema and extend github>Mavergreen/shipyard'
    fi
    preset_status=0
    repeated=$(sh "$SELF/policy/renovate-preset-repeat.sh" "$preset_work/model") || preset_status=$?
    case "$preset_status:$repeated" in
      0:) ;;
      1:ignoreTests) fail 'renovate.json sets "ignoreTests": false, which repeats the shared preset' \
              'delete the key (the preset owns it); keep it only to override with a different value' ;;
      1:*) fail "renovate.json repeats shared preset values for $repeated" \
              'inherit those values or supply a different value for a deliberate override' ;;
      *) fail 'cannot check the shared Renovate preset' 'restore the native preset predicate and shared default.json' ;;
    esac
    # spec: tests/policy-renovate-manager-test.sh -- both checkout gates
    #       validate the same declared selectors and tag or commit extraction.
    manager_status=0
    manager_message=$(awk -f "$SELF/policy/renovate-managers.awk" "$preset_work/model") || manager_status=$?
    case "$manager_status" in
      0|3) ;;
      1) fail "renovate.json $manager_message" 'use current managerFilePatterns and a named extraction appropriate to the configured datasource' ;;
      *) fail 'cannot check declared Renovate managers' 'restore the native manager predicate' ;;
    esac
    if [ "$1" = product ]; then
      # spec: tests/check-family-conventions-1-test.sh -- existing automerge exception reasons are read from the same native model.
      awk -v description_only=1 -f "$SELF/policy/renovate-exception.awk" "$preset_work/model" ||
        fail 'automerge exception with no description' 'say why a green build is not enough, or inherit the family default'
      if awk -F '\t' '$1=="scalar" && $2~/^[$]\/customManagers\/[0-9]+\/customType$/ && $3=="string" && $4=="regex" {found=1} END{exit !found}' "$preset_work/model"; then
        renovate_has_regex=yes
      fi
    fi
  else
    fail 'cannot read the Renovate config as strict JSON' 'restore the native reader and fix any malformed JSON'
  fi
  rm -rf "$preset_work"
}

deviated() {  # $1 = check name, $2 = path: 0 if a declared deviation covers it
  printf '%s\n' "$DEVS" | { while read -r c g _; do
    [ "$c" = "$1" ] || continue
    # shellcheck disable=SC2254  # $g is a glob on purpose
    case "$2" in $g) exit 0;; esac
  done; exit 1; }
}
# spec: tests/policy-renovate-path-test.sh -- both checkout routes check the same locations and scoped declarations.
check_renovate_location() {
  if ! alternate_configs=$(sh "$SELF/policy/git-read.sh" . ls-files --cached -- \
    renovate.json renovate.json5 .renovaterc .renovaterc.json .renovaterc.json5 \
    .github/renovate.json5 .gitlab/renovate.json .gitlab/renovate.json5); then
    fail "cannot enumerate tracked Renovate config paths" "restore the native Git reader and readable checkout"
    return
  fi
  [ -n "$alternate_configs" ] || return 0
  if [ "${1:-}" = checkout ] && ! DEVS="$(sh "$SELF/deviations.sh" .)"; then
    fail "INGREDIENTS.md declares a conformance deviation that deviations.sh refuses (it says why, above)" \
         "give every '- <check>[:<glob>]:' entry its reason on the same line, and fix any scope deviations.sh names"
    return
  fi
  while IFS= read -r f; do
    case "$f" in
      renovate.json|renovate.json5|.renovaterc|.renovaterc.json|.renovaterc.json5|.github/renovate.json5|.gitlab/renovate.json|.gitlab/renovate.json5) ;;
      *) continue ;;
    esac
    deviated renovate-path "$f" && continue
    fail "$f is a tracked Renovate config, and the family's is .github/renovate.json only -- checks 4, 4b and 13 never read $f" \
         "git mv $f .github/renovate.json (merge into the existing .github/renovate.json instead if there is one), or declare '- renovate-path:$f: <reason>' under INGREDIENTS.md's ## Conformance deviations"
  done <<EOF
$alternate_configs
EOF
}

# spec: tests/check-family-conventions-3-test.sh -- a fresh checkout inherits only the tracked root ignore declaration.
check_user_presets() {
  git ls-files --error-unmatch -- CMakePresets.json >/dev/null 2>&1 || return 0
  if [ -L CMakePresets.json ] || [ ! -f CMakePresets.json ] || [ ! -r CMakePresets.json ]; then
    fail "cannot read the tracked CMakePresets.json as a regular file" "restore the shared preset source in this checkout"
    return
  fi
  if git ls-files --error-unmatch -- CMakeUserPresets.json >/dev/null 2>&1; then
    fail "CMakeUserPresets.json is tracked, and it is the per-developer build-location override" \
         "remove CMakeUserPresets.json from the index and ignore it in the root .gitignore"
    return
  fi
  preset_ignore_status=0
  (
    policy=$SELF/policy
    source_root=$(pwd -P) || exit 2
    ignore_work=$(mktemp -d "${TMPDIR:-/tmp}/conventions-user-presets.XXXXXX") || exit 2
    trap 'rm -rf "$ignore_work"' EXIT
    . "$policy/build-output-ignore.sh" || exit 2
    policy_worktree_ignore_rules "$source_root" "$ignore_work" -- .gitignore || exit 2
    policy_build_ignore_git "$ignore_work" check-ignore -q --no-index -- CMakeUserPresets.json
  ) || preset_ignore_status=$?
  case "$preset_ignore_status" in
    0) ;;
    1) fail "CMakeUserPresets.json is not gitignored by the tracked root .gitignore" \
            "add CMakeUserPresets.json to the tracked root .gitignore" ;;
    *) fail "cannot verify tracked ignore rules for CMakeUserPresets.json" \
            "restore the readable root .gitignore and native Git reader" ;;
  esac
}
check_user_presets

# spec: tests/policy-transition-exit-test.sh tests/policy-automerge-policy-test.sh
#       tests/policy-scaffold-drift-test.sh -- both entry points use the frozen rule.
check_frozen_checkout_rule() (
  rule_file=$1
  rule_id=$2
  shift 2
  location=0
  work=$(mktemp -d "${TMPDIR:-/tmp}/conventions-frozen.XXXXXX") || exit 2
  trap 'rm -rf "$work"' EXIT
  policy=$SELF/policy
  if [ "${1-}" = --ordinary ]; then
    location=1
  else
    sh "$policy/snapshot.sh" --root . --out "$work/source" "$@" || exit 2
    set -- --snapshot "$work/source"
  fi
  sh "$policy/rules/$rule_file" "$rule_id" --root . "$@" > "$work/report" || exit 2
  sh "$policy/format.sh" validate "$work/report" || exit 2
  LC_ALL=C awk -F '\t' -v rule_id="$rule_id" -v location="$location" '
    $1=="result" && $2==rule_id {
      seen++
      if($3=="fail" || $3=="blocked") {
        prefix=(location && $4!="." ? $4 ": " : "")
        print "check-family-conventions: " prefix $5 > "/dev/stderr"
        print "    fix: " $6 > "/dev/stderr"
        failed=1
      }
    }
    END {exit !seen ? 2 : failed ? 1 : 0}
  ' "$work/report"
)

# spec: tests/policy-automerge-policy-test.sh -- only repositories that export
#       the shared preset own its defaults, even if there is no release workflow.
if preset_export_pin=$(sh "$SELF/policy/git-read.sh" . ls-files --cached -- scripts/renovate.pin 2>/dev/null) &&
   [ "$preset_export_pin" = scripts/renovate.pin ]; then
  preset_export_status=0
  check_frozen_checkout_rule renovate.sh automerge-policy --tracked-only || preset_export_status=$?
  case "$preset_export_status" in
    0) ;;
    1) status=1 ;;
    *) fail 'could not check the shared Renovate exporter' 'restore the tracked validation pin, default.json and readable Git checkout' ;;
  esac
fi

# spec: tests/policy-plugin-refresh-test.sh -- the ordinary marketplace
#       provider uses the same tracked JSON predicates as strict checkout.
plugin_index=$(sh "$SELF/policy/git-read.sh" . ls-files --cached -- \
  .claude-plugin/marketplace.json claude-plugins/mavergreen/.claude-plugin/plugin.json 2>/dev/null) || plugin_index=
if [ -n "$plugin_index" ]; then
  plugin_status=0
  check_frozen_checkout_rule plugin-refresh.sh plugin-refresh --tracked-only || plugin_status=$?
  case "$plugin_status" in
    0) ;;
    1) status=1 ;;
    *) fail 'could not check the conventions plugin publication metadata' 'restore the tracked plugin and marketplace JSON' ;;
  esac
fi

# spec: tests/policy-transition-exit-test.sh -- explicit transition records use the same typed check before either repository route.
transition_index=$(sh "$SELF/policy/git-read.sh" . ls-files --cached -- \
  compatibility-decisions.tsv transition-decisions.tsv transition-exits.tsv 2>/dev/null) || transition_index=
if [ -n "$transition_index" ] || [ -e compatibility-decisions.tsv ] || [ -L compatibility-decisions.tsv ] ||
   [ -e transition-decisions.tsv ] || [ -L transition-decisions.tsv ] ||
   [ -e transition-exits.tsv ] || [ -L transition-exits.tsv ]; then
  transition_status=0
  check_frozen_checkout_rule transitions.sh transition-plan-current --tracked-only || transition_status=$?
  case "$transition_status" in
    0) ;;
    1) status=1 ;;
    *) fail 'could not check the temporary source exit plan' 'restore the tracked decisions, plan records and readable Git checkout' ;;
  esac
fi

# spec: tests/policy-scaffold-drift-test.sh -- check explicitly scaffolded
#       projects even before a release workflow has been authored.
if [ -e .shipyard-scaffold.tsv ] || [ -L .shipyard-scaffold.tsv ] ||
   git ls-files --error-unmatch -- .shipyard-scaffold.tsv >/dev/null 2>&1; then
  scaffold_status=0
  check_frozen_checkout_rule scaffold.sh scaffold-drift || scaffold_status=$?
  case "$scaffold_status" in
    0) ;;
    1) status=1 ;;
    *) fail 'could not verify the declared scaffold' 'restore a valid tracked scaffold manifest and readable checkout' ;;
  esac
fi

# spec: tests/policy-test-version-not-literal-test.sh -- share the tracked
#       product version assertion verdict with the strict checkout gate.
if git ls-files --error-unmatch -- UPSTREAM_VERSION >/dev/null 2>&1; then
  test_version_status=0
  check_frozen_checkout_rule test-version-not-literal.sh test-version-not-literal \
    --ordinary || test_version_status=$?
  case "$test_version_status" in
    0) ;;
    1) status=1 ;;
    *) fail 'could not check the tracked product version assertions' 'restore a readable Git checkout and the complete Shipyard policy' ;;
  esac
fi

if [ ! -f "$REL" ]; then
  if git rev-parse --git-dir >/dev/null 2>&1; then
    check_renovate_location checkout
  fi
  check_renovate_config checkout
  [ "$status" -eq 0 ] || exit "$status"
  echo "check-family-conventions: no $REL — not a product repo, nothing to check"
  exit 0
fi

CI_FILES="$(ls .github/workflows/*.yml .github/workflows/*.yaml 2>/dev/null || true)"
# spec: tests/check-family-conventions-2-test.sh -- the typed wrapper query is needed when Git
#       has no checked-out regular canonical wrapper to satisfy a direct workflow call.
wrapper_evidence=no
if git rev-parse --git-dir >/dev/null 2>&1; then
  if ! wrapper_index=$(git ls-files --stage -- build/version.sh) ||
     ! printf '%s\n' "$wrapper_index" | awk '
       $1~/^100(644|755)$/ && $3=="0" && $4=="build/version.sh" {regular++}
       END {exit NR!=1 || regular!=1}
     ' || [ -L build ] || [ -L build/version.sh ] || [ ! -f build/version.sh ] || [ ! -r build/version.sh ]; then
    wrapper_evidence=yes
  fi
fi
# spec: tests/policy-workflow-presence-test.sh -- workflow checks consume actual operation and operand facts.
if ! workflow_presence=$(
  set -- --legacy-launchers
  if [ "$wrapper_evidence" = yes ]; then set -- "$@" --wrapper-evidence; fi
  for workflow in .github/workflows/*.yml .github/workflows/*.yaml;do
    [ -f "$workflow" ] || continue
    if [ "$workflow" = "$REL" ];then
      sh "$SELF/policy/workflow/legacy-presence.sh" "$@" --notes-wrapper-evidence --shallow-history-evidence --release-scan-evidence "$workflow" || exit 2
    else
      sh "$SELF/policy/workflow/legacy-presence.sh" "$@" "$workflow" || exit 2
    fi
  done
);then
  fail "could not establish workflow operation presence" "restore supported workflow YAML and direct shell operations"
fi
ci_present() {
  printf '%s\n' "$workflow_presence" | awk -F '\t' -v role="$1" '$1=="fact" && $2==role {found=1;exit} END{exit !found}'
}
# spec: tests/check-family-conventions-2-test.sh -- the direct version step must read a complete source checkout.
shallow_history=$(printf '%s\n' "$workflow_presence" | awk -F '\t' '
  $1=="fact" && $2=="version-history-shallow" {printf "%s%s",sep,$3;sep=", "}
')
if [ -n "$shallow_history" ];then
 fail "$REL:$shallow_history version command reads an earlier shallow checkout" \
      "set fetch-depth: 0 on the source checkout that the version command reads"
fi
# spec: SKILL.md "Vendored upstream trees" -- prove shared ownership once before the tracked scans.
#       The shared filter excludes exactly the verified scopes and keeps all input on a refusal.
if [ -f "$SELF/lib/vendored.sh" ] && [ -f "$SELF/lib/vendored-filter.awk" ]; then
  if ! vendored_scopes=$(sh "$SELF/lib/vendored.sh" --verified-list .);then
    vendored_scopes=
    if vendored_diagnostic=$(sh "$SELF/lib/vendored.sh" --check-declarations . 2>&1);then
      vendored_diagnostic='vendored tree ownership is unverified'
    fi
    fail "$vendored_diagnostic" "track the declarations, component pins and unchanged supported trees"
  fi
  tracked() { git ls-files -- "$@" 2>/dev/null | SHIPYARD_VENDORED_SCOPES=$vendored_scopes awk -f "$SELF/lib/vendored-filter.awk"; }
else
  fail "cannot find lib/vendored.sh next to this gate -- the shipyard checkout is incomplete" \
       "check out the whole repo (family-conventions.yml does), not just this one script"
  tracked() { git ls-files -- "$@" 2>/dev/null; }
fi

# spec: tests/check-family-conventions-1-test.sh -- checks 1 and 1b need complete queue identity
#       and cancellation evidence. A shared group can evict a queued release even with cancellation off.
queue_status=0
queue_report=$(
  if [ -L .github ] || [ -L .github/workflows ]; then
    echo 'release workflow parent is a link'
    exit 2
  fi
  sh "$SELF/policy/workflow/concurrency-proof.sh" --source "$REL" 2>&1
) || queue_status=$?
queue_fix='key publishing runs on github.run_id to protect queued releases, and cancel only pull_request runs keyed by their ref'
case "$queue_status" in
  0) ;;
  1)
    queue_findings=$(printf '%s\n' "$queue_report" | awk -F '\t' '$1=="result" && $3=="fail" {printf "%s%s: %s",sep,$4,$5;sep=", "}')
    fail "$REL release concurrency does not preserve queue isolation ($queue_findings)" "$queue_fix" ;;
  *)
    fail "$REL release concurrency could not be proven${queue_report:+ ($queue_report)}" "$queue_fix" ;;
esac

# spec: SKILL.md "Family conventions" check 2 -- test files that exist must be run by something; hand
#       enumeration is how a suite quietly stops running.
if [ -d tests ] && [ -n "$(ls tests/*.sh tests/*.bats 2>/dev/null || true)" ]; then
  ci_present run-repo-tests || ci_present ctest \
    || fail "tests/ has test files but no workflow runs them" \
            "add: sh \"\$SHIPYARD_SCRIPTS/run-repo-tests.sh\"   (or ctest, where that is the driver)"
fi

# spec: SKILL.md "Family conventions" check 3 -- INGREDIENTS.md must exist.
[ -f INGREDIENTS.md ] \
  || fail "no INGREDIENTS.md — the repo's build inputs are undocumented" \
          "list each input, where it is pinned, its Renovate status, and what a bump does"

check_renovate_config product

# spec: tests/policy-line-bootstrap-cap-test.sh -- apply the tracked Go line rules to canonical Go release repositories.
go_line_repository=$(sh "$SELF/policy/git-read.sh" . github-repository 2>/dev/null) || go_line_repository=
if printf '%s\n' "$go_line_repository" | grep -Eiq '^mavergreen/golang-[0-9]+$'; then
  for go_line_rule in line-bootstrap-cap line-discovery-by-consumer; do
    go_line_status=0
    check_frozen_checkout_rule line-bootstrap-cap.sh "$go_line_rule" --tracked-only || go_line_status=$?
    case "$go_line_status" in
      0) ;;
      1) status=1 ;;
      *) fail "could not check $go_line_rule" 'restore the tracked Go line inputs and readable Git checkout' ;;
    esac
  done
fi

# spec: SKILL.md "Family conventions" check 5 (weak form) -- some notes must reach the release;
#       superseded for WIRING by check 14 below. --notes-file also matches a Sparkle appcast call, so
#       this is weaker than it reads for a repo that hasn't adopted the shared publisher.
ci_present publish || ci_present notes-file || ci_present body-path \
  || ci_present generated-notes \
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
  if ci_present version-wrapper || [ -e build/version.sh ]; then
    if git check-ignore -q build/version.sh 2>/dev/null; then
      fail "build/version.sh is git-ignored — a too-broad .gitignore pattern (e.g. build*/) drops the committed version wrappers; local passes, CI's fresh checkout fails 'no build/version.sh'" \
           "ignore only build OUTPUT dirs (/_build/, build-*/, build/work/) — never build/ itself"
    fi
  fi
fi

if ci_present version-wrapper-root; then
  fail 'a root workflow invocation requires tracked build/version.sh as a readable regular file' 'restore and commit the canonical version wrapper'
fi

# spec: SKILL.md "Family conventions" check 7d -- every build output dir the repo writes must be
#       git-ignored; mirrors check 7c. tailscale's untracked, unignored build/updater is the incident
#       that motivated it. tests/check-family-conventions-*-test.sh covers the detection edge cases.
if git rev-parse --git-dir >/dev/null 2>&1; then
  scan_build_outputs() (
    policy=$SELF/policy
    tab=$(printf '\t')
    output_work=$(mktemp -d "${TMPDIR:-/tmp}/conventions-build-outputs.XXXXXX") || exit 2
    trap 'rm -rf "$output_work"' EXIT
    . "$policy/build-output-reader.sh" || exit 2
    . "$policy/build-output-ignore.sh" || exit 2
    : > "$output_work/paths"
    source_root=$(pwd -P) || exit 2
    policy_worktree_build_sources "$source_root" > "$output_work/build-sources" || exit 2
    while IFS= read -r source; do
      file=$source_root/$source
      [ -f "$file" ] && [ ! -L "$file" ] && [ -r "$file" ] || exit 2
      case "$source" in
        CMakePresets.json) policy_preset_outputs "$file" || exit 2 ;;
        .github/workflows/*)
          [ ! -L "$source_root/.github" ] && [ ! -L "$source_root/.github/workflows" ] || exit 2
          policy_workflow_outputs "$file" || exit 2 ;;
      esac
    done < "$output_work/build-sources"
    git -c core.quotePath=false ls-files -- '*.sh' > "$output_work/shell-index" || exit 2
    SHIPYARD_VENDORED_SCOPES=${vendored_scopes:-} awk -f "$SELF/lib/vendored-filter.awk" \
      "$output_work/shell-index" > "$output_work/shell-authored" || exit 2
    while IFS= read -r source; do
      case "$source" in \"*) exit 2 ;; esac
      [ -f "$source" ] || continue
      policy_shell_outputs root "$source_root/$source" || exit 2
    done < "$output_work/shell-authored"
    awk -f "$policy/build-output-paths.awk" "$output_work/paths" > "$output_work/directories" || exit 2
    [ -s "$output_work/directories" ] || exit 0
    policy_worktree_ignore_rules "$source_root" "$output_work" || exit 2
    : > "$output_work/exposed"
    while IFS= read -r directory; do
      [ -n "$directory" ] || continue
      ignore_status=0
      policy_build_output_ignored "$output_work" "$directory" || ignore_status=$?
      case "$ignore_status" in
        0) ;;
        1) printf '%s\n' "$directory" >> "$output_work/exposed" ;;
        *) exit 2 ;;
      esac
    done < "$output_work/directories"
    cat "$output_work/exposed"
  )
  bdirs=$(scan_build_outputs) ||
    fail 'could not inspect literal CMake build directories or tracked Git ignore rules' 'restore readable tracked build sources, ignore files, and the native readers'
  while IFS= read -r d; do
    [ -n "$d" ] || continue
    fail "$d is a build output directory this repo writes, but tracked .gitignore rules do not cover it" \
         "add $d/ to a tracked .gitignore (any pattern that covers it)"
  done <<DIRECTORIES
$bdirs
DIRECTORIES
fi

# spec: tests/check-family-conventions-1-test.sh -- use the shared complete native
#       workflow model for malformed YAML and duplicate keys; missing code cannot pass.
# spec: SKILL.md "Family conventions" check 40d -- the legacy gate rejects explicit push tag filters.
if [ -n "$CI_FILES" ];then
  if [ ! -f "$SELF/policy/workflow/model.sh" ];then
    fail "native workflow reader is missing" "install the complete Shipyard scripts/policy tree"
  else
    _yaml_work=$(mktemp -d "${TMPDIR:-/tmp}/conventions-yaml.XXXXXX") || exit 2
    for _yaml_file in .github/workflows/*.yml .github/workflows/*.yaml;do
      [ -f "$_yaml_file" ] || continue
      if ! sh "$SELF/policy/workflow/model.sh" read "$_yaml_file" --out "$_yaml_work/model";then
        fail "$_yaml_file does not parse with the native workflow reader" "fix the reported syntax or add a tested reader adapter for unsupported syntax"
      else
        _tag_filter_status=0
        awk -v explicit_tags_only=1 -f "$SELF/policy/workflow/no-tag-trigger.awk" "$_yaml_work/model" >/dev/null || _tag_filter_status=$?
        case "$_tag_filter_status" in
          0) ;;
          1) fail "$_yaml_file triggers on a pushed tag — a pushed tag is a hand-chosen version" \
                  "remove the tags: trigger; a release is a push to main or a workflow_dispatch (see the conventions skill, check 40d)" ;;
          *) fail "check 40d could not inspect push filters in $_yaml_file" "install the complete Shipyard scripts/policy tree" ;;
        esac
      fi
      rm -f "$_yaml_work/model"
    done
    rm -rf "$_yaml_work"
  fi
fi

# spec: SKILL.md "Family conventions" check 9 -- every ❌ ingredient row must say "untrackable" or
#       wire a Renovate manager; a bare ❌ reads as an oversight, not a decision.
if [ -f INGREDIENTS.md ]; then
  while IFS= read -r line || [ -n "$line" ]; do
    case "$line" in *❌*) ;; *) continue;; esac
    if ! printf '%s\n' "$line" | grep -Eq '(^|[^[:alnum:]_])[Uu]ntrackable([^[:alnum:]_]|$)'; then
      fail "INGREDIENTS.md marks an ingredient as not auto-updating: $(printf '%s' "$line" | cut -c1-60)..." \
           "wire a Renovate customManager for it (a pinned hash that blocks the bot can verify against upstream's published SHA256SUMS instead), or mark it **untrackable** and say why"
    fi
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

# spec: tests/check-family-conventions-2-test.sh -- require the exact indexed hook file or one explicit reason.
hook_tracked=no; hook_present=no; hook_invalid=
for d in build scripts; do
  hook=$d/upstream-release-notes-url.sh
  hook_index=$(git ls-files --stage -- "$hook" 2>/dev/null) || hook_index=
  if [ -z "$hook_index" ]; then
    if [ -f "$hook" ]; then hook_present=yes; fi
    continue
  fi
  if [ ! -L "$d" ] && [ ! -L "$hook" ] && [ -f "$hook" ] && [ -r "$hook" ] &&
     printf '%s\n' "$hook_index" | LC_ALL=C awk -v hook="$hook" '
       $1~/^100(644|755)$/ && $3=="0" && $4==hook { regular++ }
       END { exit NR!=1 || regular!=1 }
     '; then
    hook_tracked=yes
    break
  fi
  hook_invalid=$hook
done
if [ "$hook_tracked" = no ] &&
   ! LC_ALL=C awk -f "$SELF/policy/upstream-notes-reason.awk" INGREDIENTS.md 2>/dev/null; then
  if [ -n "$hook_invalid" ]; then
    fail "$hook_invalid must be a committed, readable regular file" \
         "restore the hook as a regular file or give one 'No upstream release notes: <reason>' line in INGREDIENTS.md"
  elif [ "$hook_present" = yes ]; then
    fail "upstream-release-notes-url.sh exists but is not committed — a .gitignore'd build/ drops it silently, and CI's fresh checkout never sees it" \
         "git add -f it (and ignore only build OUTPUT dirs, never build/ itself)"
  else
    fail "a release shipping a new upstream cannot link upstream's notes: no committed build/upstream-release-notes-url.sh, and INGREDIENTS.md does not say why" \
         "add the hook (usually one printf -- see the conventions skill, 'A new upstream links upstream's own notes'), or a line 'No upstream release notes: <reason>' in INGREDIENTS.md"
  fi
fi

# spec: SKILL.md "Family conventions" check 12 -- a workflow that signs must also call
#       scan-for-key.yml; publish-release.yml refuses a signed release with no scan record.
if ci_present sign-appcast; then
  if ! ci_present scan-key;then
    fail "a workflow signs (sign_and_appcast.sh) but none calls scan-for-key.yml — publish-release.yml refuses a signed release with no scan record" \
         "add a scan job between the signing job and publish, under always() (the snippet is at the top of shipyard's scan-for-key.yml), and make publish need it"
  elif ci_present release-scan-evidence-missing;then
    fail "$REL signs and calls the shared publisher, so the same release workflow must call scan-for-key.yml — a separate run cannot supply its scan record" \
         "move the scan call between the signer and publisher in $REL, under always(), and make publish need it"
  fi
fi

# spec: tests/check-family-conventions-2-test.sh -- literal signer options must be separate argv words with values.
if ci_present sign-arguments-missing; then
  fail "a call to sign_and_appcast.sh must pass --product and --feed-dir with nonempty values as actual options" \
       'pass each option and value as separate arguments to the signer'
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
counter_status=0
if [ "$renovate_has_regex" = yes ]; then
  if git ls-files --error-unmatch -- .github/renovate.json >/dev/null 2>&1; then
    counter_result=$(sh "$SELF/policy/renovate-counter.sh" . 2>&1) || counter_status=$?
  else
    counter_status=2
    counter_result='the canonical Renovate configuration is not tracked'
  fi
  case "$counter_status" in
    0) printf '%s\n' "$counter_result" ;;
    1) fail "$counter_result" 'give the regex manager a numeric versioning group covering the exact -mavericks.N counter' ;;
    *)
      renovate_counter_blocked=1
      fail "native Renovate suffix comparison is blocked: $counter_result" \
           'use a working local Go compiler and tracked pin files with a supported regex manager' ;;
  esac
fi

# spec: SKILL.md "Family conventions" check 14 -- the release body must come from the shared
#       generator (release-notes.sh), never hand-written, never GitHub's --generate-notes; the appcast
#       and the Release page must read the same file. Check 5 above is the weak form this supersedes
#       for wiring. tests/check-family-conventions-*-test.sh covers the detection edge cases (quoting,
#       line continuations, variable-routed paths).
if [ -n "$CI_FILES" ]; then
  notes_wiring=
  if ! notes_wiring=$(sh "$SELF/policy/rules/notes-wiring.sh" "$REL"); then
    fail "could not inspect release-notes generator wiring in $REL" "use a supported release workflow with direct shell steps"
  fi
  printf '%s\n' "$notes_wiring" | awk -F '\t' '$1=="call" {found=1} END{exit !found}' \
    || fail "no workflow builds the release body with the shared generator (release-notes.sh)" \
            "call \$SHIPYARD_SCRIPTS/release-notes.sh --tag/--version/--product --out dist/RELEASE_NOTES.md"

  if ci_present notes-wrapper;then
    fail "$REL calls legacy release-notes-file.sh" "call release-notes.sh directly in the release workflow"
  fi

  if ci_present notes-write;then
    fail "a workflow hand-writes the release body into RELEASE_NOTES.md" \
         "delete it -- release-notes.sh --out <path> is the only thing that writes that file"
  fi

  if ci_present generated-notes; then
    fail "a workflow publishes GitHub's autogenerated notes (--generate-notes)" \
         "build the body with release-notes.sh; --generate-notes cannot say which ingredient moved"
  fi

  outs=$(printf '%s\n' "$notes_wiring" | awk -F '\t' '$1=="out" {print $2}') || outs=
  ins=$(printf '%s\n' "$workflow_presence" | awk -F '\t' '$1=="fact" && $2=="notes-file" {print $3}' | sort -u)
  while IFS= read -r encoded;do
    [ -n "$encoded" ] || continue
    n=$(printf '%s' "$encoded" | sh "$SELF/policy/format.sh" decode) || continue
    case "$n" in
      *'$'*|*'{'*|*'\'*) continue ;;
    esac
    printf '%s\n' "$outs" | grep -qxF "$n" \
      || fail "a workflow reads a notes file the generator does not write: --notes-file $n" \
              "pass the same path release-notes.sh was given as --out"
  done <<EOF
$ins
EOF
fi

# spec: scripts/deviations.sh -- one parser for conformance deviations, including the repository-wide comment opt-out.
comments_deviation=
if DEVS="$(sh "$SELF/deviations.sh" .)"; then
  comments_deviation="$(printf '%s\n' "$DEVS" | sed -n 's/^comments [*] //p')"
else
  fail "INGREDIENTS.md declares a conformance deviation that deviations.sh refuses (it says why, above)" "give every '- <check>[:<glob>]:' entry its reason on the same line, and fix any scope deviations.sh names"
fi

# spec: tests/check-family-conventions-3-test.sh -- check 15 opts in through comment-reasons and accepts one repository-wide deviation.
if [ -f "$SELF/check-comments.sh" ]; then
  if [ -n "$comments_deviation" ]; then
    echo "check-family-conventions: comments: DECLARED DEVIATION -- $comments_deviation"
  else
    sh "$SELF/check-comments.sh" \
      || fail "a comment cites no reason (see the lines named above)" \
              "cite one: # platform: <a fact about the platform or a tool>, or # spec: <a locatable pointer>"
  fi
else
  fail "cannot find check-comments.sh next to this gate -- the shipyard checkout is incomplete" \
       "check out the whole repo (family-conventions.yml does), not just this one script"
fi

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

# spec: tests/check-family-conventions-3-test.sh -- keep the same tracked paths and scoped deviations
#       while sharing ordinary and strict discovery of retired registry reads.
registry_sources=
if [ -r "$SELF/policy/cmake-user-registry.sh" ];then
  . "$SELF/policy/cmake-user-registry.sh"
  registry_sources=$(tracked '*.sh' '*.bash' '*.yml' '*.yaml' '*.cmake' 'CMakeLists.txt' '*.bats') ||
    fail "could not list tracked inputs for the CMake user package registry check" "restore readable tracked source"
else
  fail "cannot inspect CMake user package registry reads" "restore the native registry source reader"
fi
while IFS= read -r f; do
  case "$f" in ''|tests/*) continue;; esac
  [ -f "./$f" ] && [ -r "./$f" ] || continue
  registry_status=0
  shipyard_cmake_registry_read "$SELF/host-tools.awk" "./$f" || registry_status=$?
  case "$registry_status" in
    0)
      deviated registry-read "$f" && continue
      fail "$f reads the CMake user package registry (the ~/.cmake export(PACKAGE) tree), which nothing writes any more" \
           "source msc.sh (it asks the shipyard-cmake launcher and exports SHIPYARD_SCRIPTS), or use \$SHIPYARD_SCRIPTS in CI" ;;
    1) ;;
    *) fail "cannot inspect CMake user package registry reads in $f" "restore the native reader and readable tracked source" ;;
  esac
done <<REGISTRY_SOURCES
$registry_sources
REGISTRY_SOURCES

check_renovate_location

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

# spec: tests/check-family-conventions-3-test.sh -- use shared command parsing for authored
#       shell and known shell workflow blocks. Unknown interpreters retain the line matcher.
cmdlist="$(mktemp "${TMPDIR:-/tmp}/conventions-cmds.XXXXXX")"
cmdhits="$(mktemp "${TMPDIR:-/tmp}/conventions-hits.XXXXXX")"
TAB="$(printf '\t')"
append_launcher_hits() {
  [ -n "$2" ] || return 0
  while IFS="$TAB" read -r _source_line _tool line; do
    printf '%s\t%s\n' "$1" "$line"
  done >> "$cmdhits" <<HITS
$2
HITS
}
{
  # spec: tests/check-family-conventions-3-test.sh -- decode complete launcher blocks before applying the established line scan.
  while IFS="$TAB" read -r kind path block;do
    case "$kind" in launcher-shell|launcher-unknown) ;; *) continue;; esac
    if ! f=$(printf '%s' "$path" | sh "$SELF/policy/format.sh" decode) ||
       ! lines=$(printf '%s' "$block" | sh "$SELF/policy/format.sh" decode);then
      fail "check 18 could not decode a workflow run block" "restore the complete native workflow reader"
      continue
    fi
    if [ "$kind" = launcher-shell ]; then
      if shell_hits=$(LC_ALL=C awk -v check=launcher-only -f "$SELF/host-tools.awk" <<BODY
$lines
BODY
      ); then
        append_launcher_hits "$f" "$shell_hits"
      else
        fail "check 18 could not scan a workflow run block" "restore a working awk"
      fi
    else
      printf '%s\n' "$lines" | SOURCE_PATH="$f" awk '{ print ENVIRON["SOURCE_PATH"] "\t" $0 }' ||
        fail "check 18 could not scan a workflow run block" "restore a working awk"
    fi
  done <<WORKFLOWS
$workflow_presence
WORKFLOWS
  shell_sources=$(git -c core.quotePath=false ls-files -- '*.sh') ||
    fail "check 18 could not list tracked shell paths" "restore readable tracked source"
  if [ -f "$SELF/lib/vendored-filter.awk" ]; then
    shell_sources=$(printf '%s\n' "$shell_sources" | SHIPYARD_VENDORED_SCOPES=${vendored_scopes:-} awk -f "$SELF/lib/vendored-filter.awk") ||
      fail "check 18 could not filter tracked shell paths" "restore the verified vendored source inventory"
  fi
  while IFS= read -r f; do
    case "$f" in
      ''|tests/*|\"tests/*) continue ;;
      \"*) fail "check 18 cannot inspect a quoted tracked shell path" "use a source pathname the tracking inventory can represent"; continue ;;
    esac
    if [ ! -f "$f" ] || ! shell_hits=$(LC_ALL=C awk -v check=launcher-only -f "$SELF/host-tools.awk" "./$f"); then
      fail "check 18 could not scan tracked shell file $f" "restore the tracked shell source and a working awk"
      continue
    fi
    append_launcher_hits "$f" "$shell_hits"
  done <<SOURCES
$shell_sources
SOURCES
} > "$cmdlist"
# platform: one process per line made this check 71% of the gate's run time on shipyard (about
#           20,000 process starts); one awk pass filters every line instead. `[[:space:]]` and
#           `sub(/^[^\t]*\t/,...)` are verified on BSD awk 20070501. The hits go to a file, not a
#           pipe, so the loop stays in this shell and `fail` still counts.
# spec: SKILL.md "Check 18" -- command position is line start, a separator (; & | or a backtick),
#       "$(", or then/do/exec. A bare "(" is deliberately NOT command position: a whole-org survey
#       found three compliant repos whose only hit was `... || { echo "not built (cmake --build
#       <dir>)"; }`. A `(cd x && cmake ...)` still matches, on the "&".
# platform: a failed awk must fail the gate, not pass it as "no hits" -- `set -e` alone would end the
#           run with no word about which check died.
awk -F"$TAB" '{
  l = $0; sub(/^[^\t]*\t/, "", l)
  t = l; sub(/^[[:space:]]+/, "", t)
  if (t == "" || substr(t, 1, 1) == "#") next
  if (l ~ /(^|[;&|`]|[$]\(|[[:space:]]then|[[:space:]]do|[[:space:]]exec|^then|^do|^exec)[[:space:]]*(cmake|ctest|cpack)([[:space:]]|$)/) print
}' "$cmdlist" >> "$cmdhits" \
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
#       because they build from shell scripts. The native presence reader observes both
#       invocations, including their actual record operand and trailing inline comments.
if [ -n "$CI_FILES" ]; then
  ci_present tree-record \
    || fail "no workflow records the source tree before the build -- assert-tree-clean.sh --record is never called" \
            "call \$SHIPYARD_SCRIPTS/assert-tree-clean.sh --record before the build; the bare call has nothing to compare against without it"
  ci_present tree-check \
    || fail "no workflow asserts that the build wrote nothing into the source tree" \
            "call \$SHIPYARD_SCRIPTS/assert-tree-clean.sh after the build to compare the finished tree with the baseline captured by --record"
  if ci_present tree-order-invalid;then
    tree_order_findings=$(printf '%s\n' "$workflow_presence" | awk -F '\t' '$1=="fact" && $2=="tree-order-invalid" {printf "%s%s",sep,$3;sep=", "}')
    fail "tree record and assertion are out of order around a direct build ($tree_order_findings)" \
         "call assert-tree-clean.sh --record before shipyard-cmake --build, then call the bare assertion"
  fi
fi

# spec: SKILL.md "Family conventions" check 21 -- a repo that builds a .pkg must run artifact
#       conformance, or nothing checks what its pkg installs: the identity and install-path rules
#       ("Install layout and identity") live in check-artifact-conformance.sh, and a product that
#       never calls it is exempt from all of them by omission. tests/ and test/ are excluded:
#       fixtures build throwaway pkgs on purpose.
_stv_call='(^|[^A-Za-z0-9_.-])stevedore[[:space:]]+(component|product)([[:space:]]|$)'
_stv_call="$_stv_call"'|(^|[;&|`]|[$]\(|[[:space:]]then|[[:space:]]do|^[[:space:]]*-?[[:space:]]*run:)[[:space:]]*((/bin/)?sh([[:space:]]+-[A-Za-z]+)*[[:space:]]+)?"?[^[:space:]=]*(build_component_pkg|set_install_floor)\.sh'
package_sources=$(tracked '*.sh' '*.yml' '*.yaml' '*.cmake' 'CMakeLists.txt') ||
  fail "could not list tracked inputs for package detection" "restore readable tracked source"
package_sources=$(printf '%s\n' "$package_sources" | awk 'NF && !/^tests?\//')
builds_pkg=""; stv_pkg=""
while IFS= read -r f; do
  [ -n "$f" ] || continue
  body="$(grep -v -- '^[[:space:]]*#' "$f" 2>/dev/null || true)"
  printf '%s\n' "$body" | grep -qE '(^|[^A-Za-z0-9_-])(pkgbuild|productbuild)([[:space:]]|$)' && { builds_pkg="$f"; break; }
  [ -z "$stv_pkg" ] || continue
  printf '%s\n' "$body" | grep -qE "$_stv_call" \
    && ! grandfathered artifact-conformance "$f" && stv_pkg="$f"
done <<PACKAGE_SOURCES
$package_sources
PACKAGE_SOURCES
[ -n "$builds_pkg" ] || [ -z "$stv_pkg" ] || builds_pkg="$stv_pkg via stevedore"
[ -n "$builds_pkg" ] || ! ci_present sign-appcast || builds_pkg="a signing workflow"
# spec: SKILL.md "Family conventions" checks 21, 24 and 29 -- they judge the repo that PUBLISHES a pkg.
#       What a release uploads is a directory filled by scripts, so it cannot be read statically; a
#       repo that only holds pkg-building code for other repos declares "- pkg-builder-library:
#       <reason>", refused once any workflow names a .pkg, signs an appcast, or runs a file that
#       builds a pkg or, through any chain of scripts naming each other, calls one.
publishes_pkg="$builds_pkg"
if [ -n "$builds_pkg" ] && deviated pkg-builder-library "$REL"; then
  _lib_why=""
  ci_present package-artifact && _lib_why="a workflow names a .pkg"
  ci_present sign-appcast && _lib_why="a workflow signs an appcast"
  _lib_set="$(mktemp "${TMPDIR:-/tmp}/conventions-lib.XXXXXX")"
  _lib_names="$(mktemp "${TMPDIR:-/tmp}/conventions-lib.XXXXXX")"
  while IFS= read -r f; do
    [ -n "$f" ] || continue
    grep -v -- '^[[:space:]]*#' "$f" 2>/dev/null \
      | grep -qE "(^|[^A-Za-z0-9_-])(pkgbuild|productbuild)([[:space:]]|\$)|$_stv_call" && printf '%s\n' "$f"
  done > "$_lib_set" <<PACKAGE_SOURCES
$package_sources
PACKAGE_SOURCES
  _lib_n=-1
  while [ "$(($(wc -l < "$_lib_set")))" -ne "$_lib_n" ]; do
    _lib_n="$(($(wc -l < "$_lib_set")))"
    sed 's|.*/||' "$_lib_set" > "$_lib_names"
    while IFS= read -r f; do
      [ -n "$f" ] || continue
      grep -qxF -- "$f" "$_lib_set" && continue
      grep -v -- '^[[:space:]]*#' "$f" 2>/dev/null | grep -qF -f "$_lib_names" && printf '%s\n' "$f" >> "$_lib_set"
    done <<PACKAGE_SOURCES
$package_sources
PACKAGE_SOURCES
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
if [ -n "$publishes_pkg" ] && ! ci_present artifact-conformance && ! deviated artifact-conformance "$REL"; then
  fail "this repo builds a .pkg ($builds_pkg) but no workflow runs check-artifact-conformance.sh -- nothing checks what it installs or under which identity" \
       "pipe artifact-facts.sh into check-artifact-conformance.sh at package time (see the conventions skill, 'Artifact conformance'), or declare '- artifact-conformance: <reason>' under INGREDIENTS.md's ## Conformance deviations"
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

# spec: tests/check-family-conventions-4-test.sh -- local and CI use the same package caller check.
. "$SELF/policy/rules/stage-product-caller.sh"
check_stage_product_caller || status=1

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
rosetta_operand_candidate() {
  # spec: tests/check-family-conventions-4-test.sh -- a shell option can contain adjacent quoted pieces.
  case "$1" in
    *.sh|*.bats) return 0 ;;
    *) grep -Eq -- 'x86_64|install-rosetta' "./$1" ;;
  esac
}
rosetta_sources=$(git -c core.quotePath=false ls-files -- '*.sh' '*.yml' '*.yaml' '*.cmake' 'CMakeLists.txt' '*.bats') ||
  fail "could not list tracked inputs for the Rosetta check" "restore readable tracked source"
if printf '%s\n' "$rosetta_sources" | LC_ALL=C grep -q '^"'; then
  fail "cannot inspect a quoted tracked Rosetta path" "use a source pathname the tracking inventory can represent"
  rosetta_sources=
elif [ -f "$SELF/lib/vendored-filter.awk" ]; then
  rosetta_sources=$(printf '%s\n' "$rosetta_sources" | SHIPYARD_VENDORED_SCOPES=${vendored_scopes:-} awk -f "$SELF/lib/vendored-filter.awk") ||
    fail "could not filter tracked inputs for the Rosetta check" "restore the verified vendored source inventory"
fi
while IFS= read -r f; do
  [ -f "$f" ] || continue
  # spec: SKILL.md "Family conventions" check 25 -- a trailing " #..." remark is stripped (a "#"
  #       preceded by whitespace) before matching, so it cannot force a bogus declaration.
  hit="$(grep -v -- '^[[:space:]]*#' "./$f" 2>/dev/null \
    | sed 's/[[:space:]]#.*$//' \
    | grep -E '(^|[^A-Za-z0-9_./-])((/usr/bin/)?arch[[:space:]]+(-x86_64|-arch[[:space:]]+x86_64)|softwareupdate[[:space:]]+--install-rosetta)([[:space:]]|$)' \
    | head -1 | sed 's/^[[:space:]]*//' | cut -c1-70)"
  if [ -z "$hit" ] && rosetta_operand_candidate "$f";then
    if ! locations=$(sh "$SELF/policy/rosetta-source.sh" "$f");then
      fail "$f could not be inspected for Rosetta translation" "restore the tracked source or use supported literal operations"
      continue
    fi
    [ -z "$locations" ] || hit="literal translator option near line $(printf '%s\n' "$locations" | sed -n '1p')"
  fi
  [ -n "$hit" ] || continue
  deviated rosetta "$f" && continue
  fail "$f depends on Rosetta translation, with no declared rosetta:<path> deviation covering it: $hit" \
       "declare what runs translated, why it can't be native yet, and when to reconsider under INGREDIENTS.md's ## Conformance deviations as '- rosetta:$f: <reason>' (see the conventions skill, 'Rosetta')"
done <<ROSETTA_SOURCES
$rosetta_sources
ROSETTA_SOURCES

# spec: tests/check-family-conventions-4-test.sh -- tracked build and test fetches share native operand checks.
_fetch_work=$(mktemp -d "${TMPDIR:-/tmp}/conventions-fetch-pins.XXXXXX") || exit 2
_fetch_paths=$_fetch_work/paths
if git -c core.quotePath=false ls-files -- \
   '*.sh' '*.bash' '*.yml' '*.yaml' '*.cmake' 'CMakeLists.txt' '*.bats' 'Dockerfile*' '*/Dockerfile*' > "$_fetch_paths";then
  if [ -f "$SELF/lib/vendored-filter.awk" ];then
    if SHIPYARD_VENDORED_SCOPES=${vendored_scopes:-} awk -f "$SELF/lib/vendored-filter.awk" "$_fetch_paths" > "$_fetch_work/authored";then
      _fetch_paths=$_fetch_work/authored
    else
      fail "check 28 could not filter tracked build fetch source" "restore the verified vendored source inventory"
      _fetch_paths=/dev/null
    fi
  fi
  while IFS= read -r f;do
    [ -f "$f" ] || continue
    if ! sh "$SELF/policy/fetch-source.sh" "$f" "./$f" > "$_fetch_work/hits" 2> "$_fetch_work/error";then
      fail "check 28 could not inspect build fetch source $f" "restore supported complete authored source"
      continue
    fi
    [ -s "$_fetch_work/hits" ] || continue
    deviated unpinned "$f" && continue
    hit=$(awk -F '\t' 'NR==1 {print $2}' "$_fetch_work/hits")
    fail "$f fetches whatever release is newest instead of a pinned version, with no declared unpinned:$f deviation: $hit" \
         "pin the fetched version or declare a scoped unpinned:$f reason and review condition under INGREDIENTS.md Conformance deviations"
  done < "$_fetch_paths"
else
  fail "check 28 could not list tracked build fetch source" "restore the complete Git index"
fi
rm -rf "$_fetch_work"

# spec: SKILL.md "Family conventions" check 29, and "Acceptance on real 10.9" -- a pkg-building
#       repo's release.yml has a job whose steps use Mavergreen/mavericks-vm, and its publish job
#       needs that job directly; a job calling a LOCAL reusable workflow that does is that job. Only
#       an unscoped on-target deviation stands in for the job; a scoped one declares a gap in the
#       job's coverage.
if [ -n "$publishes_pkg" ] && ! printf '%s\n' "$DEVS" | grep -q '^on-target \* ';then
  _c29="$(sh "$SELF/policy/workflow/legacy-target-dependencies.sh" "$REL")" ||
    fail "check 29 could not verify $REL's release-local 10.9 acceptance jobs" "restore supported workflow YAML and the complete Shipyard scripts/policy tree"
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
packager_legacy_yaml() {
  grep -v '^[[:space:]]*#' "./$1" 2>/dev/null | grep -qE '(^|[^A-Za-z0-9_-])(pkgbuild|productbuild)([[:space:]]|$)'
}
packager_yaml_calls() {
  case "${1%/*}:${1##*/}" in
    .github/workflows:*) packager_role=workflow ;;
    *:action.yml|*:action.yaml) packager_role=action ;;
    *) packager_legacy_yaml "$1"; return ;;
  esac
  grep -qE 'pkgbuild|productbuild' "./$1" 2>/dev/null || return 1
  if packager_evidence=$(sh "$SELF/policy/workflow/command-calls.sh" packager-shared "./$1" "$packager_role" 2>/dev/null); then
    [ -n "$packager_evidence" ]
  else
    packager_legacy_yaml "$1"
  fi
}
packager_sources=$(tracked '*.sh' '*.yml' '*.yaml' '*.cmake' 'CMakeLists.txt') ||
  fail "could not list tracked inputs for the system packager check" "restore readable tracked source"
while IFS= read -r f; do
  case "$f" in ''|test/*|tests/*) continue;; esac
  case "$f" in
    *.sh) packager_reader="$SELF/host-tools.awk" ;;
    *.cmake|*/CMakeLists.txt|CMakeLists.txt) packager_reader="$SELF/policy/cmake-packager.awk" ;;
    *)
      packager_reader=
      packager_yaml_calls "$f" || continue
      ;;
  esac
  if [ -n "$packager_reader" ]; then
    [ -f "./$f" ] || continue
    if ! packager_calls=$(LC_ALL=C awk -v check=packager-shared -f "$packager_reader" "./$f"); then
      fail "check 35 could not inspect packager calls in $f" "restore the shared command reader and readable tracked source"
      continue
    fi
    [ -n "$packager_calls" ] || continue
  fi
  excused packager "$f" && continue
  fail "packager $f: builds a pkg with the system packager directly, which only a macOS host has" \
       "build it with stevedore's component and product commands, or declare '- packager:$f: <why it must, and its exit>' under INGREDIENTS.md's ## Conformance deviations (see the conventions skill, check 35)"
done <<PACKAGER_SOURCES
$packager_sources
PACKAGER_SOURCES

# spec: tests/check-family-conventions-10-test.sh -- apply the same retired-name decisions on each host.
. "$SELF/policy/rules/retired-toolchain-names.sh"
check_retired_toolchain_names || status=1

# spec: tests/check-family-conventions-7-test.sh -- require scoped macOS runner use and measured smoke wiring from the same workflow facts.
macos_job_facts() (
  work=$(mktemp -d "${TMPDIR:-/tmp}/conventions-macos-jobs.XXXXXX") || exit 2
  trap 'rm -rf "$work"' EXIT
  for workflow in .github/workflows/*.yml .github/workflows/*.yaml; do
    [ -f "$workflow" ] || continue
    sh "$SELF/policy/workflow/macos-jobs.sh" "$workflow" > "$work/facts" || exit 2
    awk -F '\t' -v leaf="${workflow##*/}" -v release="$REL" -v source="$workflow" '
      /^mac\t|^unknown\t/ { print $1 "\t" leaf ":" $2; next }
      source==release { print }
    ' "$work/facts" || exit 2
  done
)
_macos_jobs=$(macos_job_facts) ||
  fail "checks 36 and 37 could not read workflow runner and smoke declarations" "restore a complete native workflow reader and supported declarations"
while IFS="$TAB" read -r _runner_kind _j; do
  case "$_runner_kind" in
    mac|unknown)
      excused macos-runner "$_j" && continue
      if [ "$_runner_kind" = unknown ]; then
        fail "macos-runner $_j: its expanded runner labels cannot be verified" \
             "use a verifiable runs-on matrix or declare the exact job's blocker and its exit"
      else
        fail "macos-runner $_j: that job runs on a macos-* runner, and those are scarce" \
             "move the job to Linux (stevedore builds pkgs there), or declare '- macos-runner:$_j: <why it needs macOS, and its exit>' under INGREDIENTS.md's ## Conformance deviations (see the conventions skill, check 36)"
      fi ;;
  esac
done <<MACOS_JOBS
$_macos_jobs
MACOS_JOBS

# spec: SKILL.md "Family conventions" check 37 -- an arm64 declaration requires a Mac smoke job before publication.
#       The artifact conformance gate measures pure-Go proof.
_ms="modern-smoke release.yml:modern-smoke"
if ! grandfathered modern-smoke release.yml:modern-smoke; then
  _c37=$(printf '%s\n' "$_macos_jobs" | awk -F '\t' '
    $1=="smoke" {print "job"}
    $1=="mac" && $2=="release.yml:modern-smoke" {print "onmac"}
    $1=="unneeded" {print $1, $2}
  ')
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
    if ! printf '%s\n' "$_c37" | grep -qx onmac; then
      fail "$_ms: the modern-smoke job does not run on a macos-* runner -- an arm64 slice runs only on Apple Silicon" \
           "give the modern-smoke job in $REL runs-on: macos-<version> (see the conventions skill, check 37)"
    fi
    for _p in $(printf '%s\n' "$_c37" | sed -n 's/^unneeded //p'); do
      fail "$_ms: publish does not need the modern-smoke job ($_p) -- a release can ship an arm64 slice nothing ran" \
           "add modern-smoke to $_p's needs: in $REL (see the conventions skill, check 37)"
    done
  fi
fi

# spec: tests/policy-linux-gate-first-test.sh and tests/check-family-conventions-8-test.sh -- require successful Linux work before a Mac job or its reusable caller.
_linux_gate=$(mktemp -d "${TMPDIR:-/tmp}/family-linux-gates.XXXXXX") || exit 2
_linux_status=0
sh "$SELF/policy/workflow/linux-gates.sh" --topology-only --root . --repo "$REPO_NAME" --out "$_linux_gate/report" || _linux_status=$?
if [ "$_linux_status" != 0 ];then
  if ! sh "$SELF/policy/format.sh" validate "$_linux_gate/report" 2>/dev/null;then
    fail 'check 38 could not verify the native workflow bindings' 'restore complete workflow source and native runner facts'
  else
    awk -F '\t' '$1=="result" && ($3=="fail" || $3=="blocked") {subject=$4;sub(/^.*\//,"",subject);print subject "\t" $5}' "$_linux_gate/report" > "$_linux_gate/findings"
    while IFS="$(printf '\t')" read -r _j _why; do
      fail "linux-gate $_j: $_why" \
           "add needs: on a Linux gate job (runs-on: ubuntu-latest) that runs the host-agnostic checks first: the release notes (release-notes.sh), check-ingredient-pins.sh and the family conventions (see the conventions skill, check 38)"
    done < "$_linux_gate/findings"
  fi
fi
rm -rf "$_linux_gate"

# spec: SKILL.md "Family conventions" check 39 -- modern-smoke runs only in a run that will publish:
#       its if: carries, as top-level && terms, every term of the publish job's if: but the status
#       functions, so the decision is the publish job's own (one shared output, never a second copy).
if ! grandfathered smoke-gate release.yml:modern-smoke;then
  _c39="$(sh "$SELF/policy/workflow/legacy-smoke-gate.sh" "$REL")" ||
    fail "check 39 could not verify $REL's smoke publication conditions" "restore supported workflow YAML and the complete Shipyard scripts/policy tree"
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
  # spec: tests/check-family-conventions-1-test.sh -- the ordinary route checks the same tracked default pin as strict checkout.
  if printf '%s\n' "$_v40" | awk -F '\t' '
      $2~/^(port|counter)$/ && ($3=="" || $3=="UPSTREAM_VERSION") {found=1}
      END{exit !found}
    '; then
    if ! _default_upstream=$(sh "$SELF/policy/rules/upstream-pin.sh" upstream-pin --ordinary --root .);then
      fail "${_default_upstream:-the default UPSTREAM_VERSION input could not be inspected}" \
           'restore a tracked bare upstream pin or the declared port derivation hook'
    fi
  fi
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
#       release-version.sh and with no other deriver.
_fix40b='derive the version once with sh "$SHIPYARD_SCRIPTS/release-version.sh" --product <short> --mode "$(sh "$SHIPYARD_SCRIPTS/release-mode.sh")" and pass it to every job (see the conventions skill, check 40b)'
_uses_packaged_version=no
if _version_programs=$(sh "$SELF/policy/rules/release-version-programs.sh" "$REL"); then
  _version_alternate=$(printf '%s\n' "$_version_programs" | awk -F '\t' '$1~/^(resolve-version|self-upstream-version|shipyard-version|version)[.]sh$/ {print $1;exit}')
  [ -z "$_version_alternate" ] || fail "$REL takes its version from $_version_alternate, not release-version.sh" "$_fix40b"
  if printf '%s\n' "$_version_programs" | awk -F '\t' '$1=="packaged-release-preflight.sh" {n++} END{exit !n}'; then
    _uses_packaged_version=yes
    _fix_packaged='use one installed packaged-release-preflight.sh in the required Ubuntu version-check job and bind the publisher to its outputs'
    if ! printf '%s\n' "$_version_programs" | awk -F '\t' '
      $1=="packaged-release-preflight.sh" {packaged++}
      $1=="release-version.sh" {direct++}
      END{exit !(packaged==1 && !direct)}
    '; then
      fail "$REL mixes version producers or calls packaged-release-preflight.sh more than once" "$_fix_packaged"
    elif _version_work=$(mktemp -d "${TMPDIR:-/tmp}/family-version-proof.XXXXXX"); then
      if ! sh "$SELF/policy/workflow/linux-gates.sh" --root . --contract version-linux-gate --out "$_version_work/report" ||
         ! awk -F '\t' '$1=="identity" && $2=="version-publish-policy" && $3~/^packaged-(manual|reconcile)$/ {n++} END{exit n!=1}' "$_version_work/report"; then
        fail "$REL does not prove the packaged release decision and its publisher binding" "$_fix_packaged"
      fi
      rm -rf "$_version_work"
    else
      fail "$REL could not prepare packaged release version proof" "$_fix_packaged"
    fi
  else
    printf '%s\n' "$_version_programs" | awk -F '\t' '$1=="release-version.sh" {found=1} END{exit !found}' \
      || fail "$REL never calls release-version.sh" "$_fix40b"
  fi
  _version_duplicate=$(printf '%s\n' "$_version_programs" | awk -F '\t' '$1=="release-version.sh" && $2!="-" && seen[$2,$3]++ {print $2;exit}')
  [ -z "$_version_duplicate" ] || fail "$REL derives the release version more than once in one step for $_version_duplicate" "$_fix40b"
else
  fail "could not inspect the release version commands in $REL" "$_fix40b"
fi

# spec: SKILL.md "Family conventions" check 40c -- release.yml has a version-check job on an ubuntu-*
#       runner that names check-release-version.sh --publishing, and every job on a macos-* or xcode-*
#       runner, and the publish job, reaches it through needs:.
if _c40c="$(sh "$SELF/policy/workflow/legacy-version-gate.sh" "$REL")"; then
  _fix40c="add a job version-check to $REL, runs-on: ubuntu-latest, whose step runs V=\"\$(sh \"\$SHIPYARD_SCRIPTS/release-version.sh\" --product <short>)\" and sh \"\$SHIPYARD_SCRIPTS/check-release-version.sh\" --product <short> --version \"\$V\" --sha \"\$GITHUB_SHA\" --publishing <yes|no>, both with the same --mode when release-version.sh takes one"
  while read -r _k _j; do
    case "$_k" in
      missing) fail "version-check: $REL has no job named version-check — nothing proves the release's version, and its notes, on Linux before a macOS runner or the publish spends anything" \
                    "$_fix40c, and add it to the needs: of every macOS job and of the publish job (see the conventions skill, check 40c)" ;;
      offlinux) fail "version-check version-check: that job runs on $_j, not an ubuntu-* runner — the check is host-agnostic and must not wait for a scarce macOS runner" \
                     "give version-check runs-on: ubuntu-latest (see the conventions skill, check 40c)" ;;
      nomode) fail "version-check version-check: release-version.sh there takes --mode but a check-release-version.sh --version call does not — it checks against auto, so every local-mode release is refused" \
                   "pass check-release-version.sh the same --mode \"\$mode\" that release-version.sh gets (see the conventions skill, check 40c)" ;;
      nopublishing) [ "$_uses_packaged_version" = yes ] || fail "version-check version-check: no step runs check-release-version.sh with --publishing — the job checks neither the version nor, in a run that publishes, its notes" \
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
else
  fail "check 40c could not verify $REL's version-check topology" "restore supported workflow YAML and the complete Shipyard scripts/policy tree"
fi

# spec: SKILL.md "Family conventions" check 27 -- superpowers working files live in the gitignored
#       .superpowers/, and an IDE's per-user state (.idea/) is never tracked. Both dirs must be
#       ignored AND nothing may be tracked under them or under docs/superpowers/, nor a backlog file
#       anywhere (a repo's backlog is QUEUE.md under .superpowers/), nor a line citing one of its
#       entries. Needs git, like check 7.
if git rev-parse --git-dir >/dev/null 2>&1; then
  if _private_ignore="$(mktemp -d "${TMPDIR:-/tmp}/conventions-private-ignore.XXXXXX")"; then
    policy=$SELF/policy
    if . "$policy/build-output-ignore.sh" && _private_root="$(pwd -P)" &&
       policy_worktree_ignore_rules "$_private_root" "$_private_ignore" -- .gitignore; then
      for _d in .superpowers .idea; do
        _ignore_result=0
        policy_explicit_directory_ignored "$_private_ignore" "$_d" || _ignore_result=$?
        case "$_ignore_result" in
          0) ;;
          1) fail "$_d/ is re-included by the tracked root .gitignore" \
                  "keep $_d/ ignored after all negated patterns" ;;
          3) fail ".gitignore has no line ignoring $_d/" \
                  "add a line '$_d/' to .gitignore" ;;
          *) fail "cannot check whether the tracked root .gitignore ignores $_d/" \
                  "restore the readable ignore file and native Git reader" ;;
        esac
      done
    else
      fail "cannot verify tracked ignore rules for private working files" "restore the readable root .gitignore and native Git reader"
    fi
    rm -rf "$_private_ignore"
  else
    fail "cannot inspect the tracked root .gitignore" "restore a writable temporary directory"
  fi
  for _d in .superpowers docs/superpowers .idea; do
    if [ -n "$(git ls-files -- "$_d" | head -1)" ]; then
      fail "entries are tracked at or under $_d, which is never committed" \
           "git rm -r --cached $_d (the files stay on disk), and make sure .gitignore ignores it"
    fi
  done
  _backlogs=
  if _private_paths=$(sh "$SELF/policy/git-read.sh" . ls-files --cached) &&
     _private_paths=$(printf '%s\n' "$_private_paths" |
       SHIPYARD_VENDORED_SCOPES=${vendored_scopes:-} awk -f "$SELF/lib/vendored-filter.awk"); then
    _backlogs="$(printf '%s\n' "$_private_paths" | grep -v '^\.superpowers/' |
      grep -iE '(^|/)(backlog|queue|todo)(\.(md|markdown|txt))?"?$' || :)"
  else
    fail "could not enumerate tracked paths for private work queues" "restore the readable tracked source inventory"
  fi
  [ -z "$_backlogs" ] || while IFS= read -r _f; do
    fail "$_f is a tracked backlog, which is never committed" \
         "move its entries into QUEUE.md under the gitignored .superpowers/, git rm $_f, and write inline the reason any tracked file cited one of its entries for"
  done <<EOF
$_backlogs
EOF
  _citation_pattern='(BACKLOG|QUEUE)([.]md)? ?#[0-9]'
  _cites="$(git grep -nIE "$_citation_pattern" | cut -d: -f1-2)"
  # spec: tests/check-family-conventions-4-test.sh -- inspect the target text of authored tracked links without following them.
  _link_cites="$(
    _link_work=$(mktemp -d "${TMPDIR:-/tmp}/conventions-private-links.XXXXXX") || exit 2
    trap 'rm -rf "$_link_work"' EXIT
    _link_root=$(pwd -P) || exit 2
    sh "$SELF/policy/git-read.sh" . ls-files --cached -z > "$_link_work/tracked" || exit 2
    xargs -0 sh -c '
      root=$1; pattern=$2; scopes=$3; shift 3
      for path do
        [ -L "./$path" ] || continue
        while IFS= read -r scope; do
          [ -n "$scope" ] || continue
          scope=${scope% *}
          case "$path" in "$scope"|"$scope"/*) continue 2;; esac
        done <<SCOPES
$scopes
SCOPES
        parent=${path%/*}
        [ "$parent" != "$path" ] || parent=.
        physical=$(CDPATH="" cd "./$parent" && pwd -P) || exit 2
        case "$physical/" in "$root/"*) ;; *) exit 2;; esac
        target=$(readlink -n "./$path" && printf ".") || exit 2
        rc=0
        printf "%s\n" "${target%.}" | LC_ALL=C grep -qE "$pattern" || rc=$?
        case "$rc" in 0) printf "%s\n" "$path";; 1) ;; *) exit 2;; esac
      done
    ' sh "$_link_root" "$_citation_pattern" "${vendored_scopes:-}" < "$_link_work/tracked"
  )" || fail "could not inspect tracked link targets for queue citations" "restore readable links with parents inside the checkout"
  _wrapped=
  _wrapped_status=0
  _wrapped_paths=$(git -c core.quotePath=false grep -lIE '(BACKLOG|QUEUE)([.]md)?[[:space:]]*$') || _wrapped_status=$?
  case "$_wrapped_status" in
    0)
      _wrapped="$(while IFS= read -r _f; do
        [ "${_f#\"}" = "$_f" ] || exit 2
        PRIVATE_QUEUE_SOURCE="$_f" awk '
          held && /^[[:space:]]*((#|\/\/|[*]|--|;)[[:space:]]*)?#[0-9]/ {
            print ENVIRON["PRIVATE_QUEUE_SOURCE"] ":" (NR - 1)
          }
          { held = /(BACKLOG|QUEUE)([.]md)?[[:space:]]*$/ }
        ' "./$_f" || exit 2
      done <<WRAPPED
$_wrapped_paths
WRAPPED
      )" || fail "could not inspect a tracked source for a wrapped queue citation" "restore readable tracked files with representable paths"
      ;;
    1) ;;
    *) fail "could not enumerate tracked sources for wrapped queue citations" "restore the readable tracked source inventory" ;;
  esac
  _cites="$(printf '%s\n%s\n%s\n' "$_cites" "$_wrapped" "$_link_cites" | grep . || :)"
  [ -z "$_cites" ] || while IFS= read -r _c; do
    fail "$_c cites a queue entry by number, which no reader of a tracked file can look up" \
         "write the reason itself on that line, where a reader without the queue can use it"
  done <<EOF
$_cites
EOF
else
  echo "check-family-conventions: not a git checkout — cannot check .superpowers/ and .idea/" >&2; status=1
fi

[ "$renovate_counter_blocked" -eq 0 ] || exit 2
[ "$status" -eq 0 ] && echo "check-family-conventions: ok"

exit "$status"
