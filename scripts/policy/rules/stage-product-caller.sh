# platform: host-agnostic
# spec: tests/check-family-conventions-4-test.sh -- inspect authored package callers and their scoped declarations.
check_stage_product_caller() (
  status=0
  # spec: SKILL.md "Family conventions" check 23 -- a pkg-building repo gets its install scripts and
  #       manifest from stage_product.sh, or the layout conformance enforces has no one generating it.
  # spec: scripts/check-family-conventions.sh check 18 -- the retained YAML and CMake scan looks for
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
    _pin_dir="components/$_sb"
    _pin="$_pin_dir/version"
    if [ ! -L components ] && [ ! -L "$_pin_dir" ] && [ ! -L "$_pin" ] &&
       [ -f "$_pin" ] && [ -r "$_pin" ] &&
       _pin_index=$(sh "$SELF/policy/git-read.sh" . ls-files --stage -- "$_pin") &&
       printf '%s\n' "$_pin_index" | awk -F '\t' -v path="$_pin" '
         NR==1 && $1~/^100(644|755) [0-9a-f]+ 0$/ && $2==path {regular=1}
         END {exit !(NR==1 && regular)}
       ' && grep -q '[^[:space:]]' "$_pin"; then
      staged_by="$_sb"
    else
      fail "staged-by:$_sb is declared, but $_pin is not a tracked, readable, non-empty regular file -- the library is not a pinned ingredient, so nothing says its build stages this pkg" \
           "pin the library's release in $_pin, or remove the staged-by:$_sb deviation from INGREDIENTS.md"
    fi
  done
  if [ -n "$builds_pkg" ] && [ -z "$staged_by" ] && ! deviated product-layout "$REL"; then
    staged=""
    stage_sources=$(tracked '*.sh' '*.yml' '*.yaml' '*.cmake' 'CMakeLists.txt') ||
      fail "could not list tracked inputs for the staging check" "restore readable tracked source"
    while IFS= read -r f; do
      case "$f" in
        ''|tests/*) continue ;;
        *.sh)
          if ! stage_arguments=$(LC_ALL=C awk -v check=workflow-argv -f "$SELF/host-tools.awk" "./$f") ||
             ! stage_calls=$(printf '%s' "$stage_arguments" |
               LC_ALL=C awk -v stage_product_only=1 -f "$SELF/policy/workflow/legacy-presence-argv.awk"); then
            fail "could not inspect stage_product.sh calls in $f" "restore the shared shell reader and readable tracked source"
          elif [ -n "$stage_calls" ]; then
            staged="$f"
            break
          fi
          continue ;;
      esac
      grep -v -- '^[[:space:]]*#' "$f" 2>/dev/null \
        | grep -Eq '(^|[;&|`]|[$]\(|[[:space:]]then|[[:space:]]do|[[:space:]]exec|^then|^do|^exec|^[[:space:]]*-?[[:space:]]*run:|[[:space:](]COMMAND)[[:space:]]*((if|elif|while|until|!)[[:space:]]+)*((/bin/)?sh([[:space:]]+-[A-Za-z]+)*[[:space:]]+[^[:space:]=]*stage_product\.sh|[^[:space:]=]*/stage_product\.sh)"*([[:space:]]|$)' \
        && { staged="$f"; break; }
    done <<STAGE_SOURCES
$stage_sources
STAGE_SOURCES
    [ -n "$staged" ] || fail "this repo builds a .pkg ($builds_pkg) but never calls stage_product.sh -- its install scripts and manifest are hand-rolled" \
                            "stage the product under usr/local/mavergreen/<name>/ and call \$SHIPYARD_SCRIPTS/stage_product.sh (see the conventions skill, 'Install layout'), declare '- staged-by:<library>: <reason>' if a pinned library's build calls it (components/<library>/version), or declare '- product-layout: <reason>' under INGREDIENTS.md's ## Conformance deviations"
  fi
  exit "$status"
)
