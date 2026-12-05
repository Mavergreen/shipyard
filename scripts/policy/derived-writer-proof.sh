# platform: host-agnostic
# spec: tests/policy-derived-upstream-test.sh and tests/policy-version-wrapper-test.sh -- share the rooted source writer proof without executing the hook.
shipyard_derived_writer_proof() (
 hook_source=$1;locator_source=$2;scratch=$3
 mkdir "$scratch" || exit 2
 sh -n "$hook_source" >/dev/null 2>&1 &&
  awk -v check=workflow-argv -f "$SELF/../host-tools.awk" "$hook_source" > "$scratch/argv" &&
  awk -v mode=hook -f "$SELF/workflow/derived-upstream-argv.awk" "$scratch/argv" > "$scratch/sites" || exit 2
 if [ ! -s "$scratch/sites" ];then printf 'missing\n';exit 1;fi
 if ! awk -F '\t' '$1=="writer" && (NF==3 || NF==4) {found++;next} {unknown=1} END{exit unknown || found!=1}' "$scratch/sites" ||
    ! IFS="$(printf '\t')" read -r role writer root_var writer_function < "$scratch/sites" ||
    ! awk -v writer="$writer" -v root_var="$root_var" -v writer_function="$writer_function" -f "$SELF/derived-root-writer.awk" "$hook_source" > "$scratch/evidence";then
  printf 'unbound\n';exit 1
 fi
 if [ -s "$scratch/evidence" ] &&
    { [ ! -f "$locator_source" ] || ! shipyard_root_preserving_locator "$locator_source"; };then
  printf 'locator\n';exit 1
 fi
)
