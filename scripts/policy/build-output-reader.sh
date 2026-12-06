# platform: host-agnostic
# spec: tests/policy-build-output-ignore-test.sh -- share command and preset readers with the legacy gate.
# spec: tests/check-family-conventions-1-test.sh -- select the tracked regular workflow and preset inputs in the ordinary gate.
policy_worktree_build_sources() (
 root=$1
 sh "$policy/git-read.sh" "$root" ls-files --stage -- CMakePresets.json .github/workflows > "$output_work/build-source-index" || return 2
 SHIPYARD_VENDORED_SCOPES="${vendored_scopes-}" awk -f "$policy/../lib/vendored-filter.awk" "$output_work/build-source-index" > "$output_work/build-source-authored" || return 2
 awk -F '\t' '
  $2~/^"[.]github\/workflows\/[^\/]+[.]ya?ml"$/ {bad=1}
  $2=="CMakePresets.json" || $2~/^[.]github\/workflows\/[^\/]+[.]ya?ml$/ {
   if(NF!=2 || $1!~/^100(644|755) [a-f0-9]+ 0$/ || seen[$2]++)bad=1
   else print $2
  }
  END{exit bad?2:0}
 ' "$output_work/build-source-authored"
)
policy_shell_outputs() {
 awk -v check=cmake-build-output -v outside_checkout="${outside_checkout:-0}" -f "$policy/../host-tools.awk" "$2" > "$output_work/arguments" || return 2
 awk -v cwd="$1" '{print cwd "\t" $0}' "$output_work/arguments" >> "$output_work/paths"
}
policy_workflow_outputs() {
 rm -f "$output_work/model" || return 2
 sh "$policy/workflow/model.sh" read "$1" --out "$output_work/model" &&
 sh "$policy/structured/bind-source.sh" "$output_work/model" "$1" yaml || return 2
 awk -v build_outputs=1 -f "$policy/workflow/wrapper-invocations.awk" "$output_work/model" > "$output_work/steps" || return 2
 while IFS="$tab" read -r cwd command;do
  printf '%s' "$command" | sh "$policy/format.sh" decode > "$output_work/command" || return 2
  policy_shell_outputs "$cwd" "$output_work/command" || return 2
 done < "$output_work/steps"
}
policy_preset_outputs() {
 rm -f "$output_work/model" || return 2
 sh "$policy/structured/read.sh" read-json "$1" --out "$output_work/model" &&
 sh "$policy/structured/bind-source.sh" "$output_work/model" "$1" json || return 2
 awk -F '\t' '
  $2~/^[$]\/configurePresets\/[0-9]+\/binaryDir$/ {
   if($1=="scalar" && $3=="string") print "root\t" $4
   else bad=1
  }
  END{exit bad?2:0}
 ' "$output_work/model" >> "$output_work/paths"
}
