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
# spec: tests/policy-build-output-ignore-test.sh -- only one literal foreground cd and direct CMake command establish the new cwd.
policy_literal_build_cwd() {
 awk -v check=workflow-argv -f "$policy/../host-tools.awk" "$output_work/cwd-hint" > "$output_work/cwd-argv" || return 2
 awk -F '\t' '
  $1=="start" {
   count++
   if(count==1 && $4=="cd")cd_frame=$2
   if(count==2 && $4~/^(cmake|shipyard-cmake)$/)configure=1
  }
  $1=="arg" && $2==cd_frame {directory=$3;operands++}
  END {
   if(count==2 && cd_frame && configure && operands==1 && directory~/^[A-Za-z0-9_.][A-Za-z0-9_.\/ -]*$/)print directory
  }
 ' "$output_work/cwd-argv"
}
policy_shell_outputs() (
 cwd=$1;outside_mode=${outside_checkout:-0}
 : > "$output_work/cwd-hint" || return 2
 awk -v check=cmake-build-output -v outside_checkout="$outside_mode" -v cmake_cwd_hint="$output_work/cwd-hint" \
   -f "$policy/../host-tools.awk" "$2" > "$output_work/arguments" || return 2
 if [ -s "$output_work/cwd-hint" ] && sh -n < "$output_work/cwd-hint" 2>/dev/null;then
  directory=$(policy_literal_build_cwd) || return 2
  if [ -n "$directory" ];then
   case "$cwd" in root)cwd=$directory;;*)cwd=$cwd/$directory;;esac
   if [ "$outside_mode" = 1 ];then
    awk -v check=cmake-build-output -f "$policy/../host-tools.awk" "$output_work/cwd-hint" > "$output_work/arguments" || return 2
   fi
  fi
 fi
 awk -v cwd="$cwd" '{print cwd "\t" $0}' "$output_work/arguments" >> "$output_work/paths"
)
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
