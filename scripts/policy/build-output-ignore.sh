# platform: host-agnostic
# spec: tests/policy-build-output-ignore-test.sh and tests/check-family-conventions-1-test.sh -- both gates query an isolated native Git view of tracked ignore rules.
policy_build_ignore_git() (
 work=$1; shift
 env -i PATH="$PATH" HOME="$work" LC_ALL=C GIT_CONFIG_NOSYSTEM=1 GIT_CONFIG_GLOBAL=/dev/null GIT_TEMPLATE_DIR="$work/template" \
  git -c core.excludesFile=/dev/null -c core.ignorecase=false -C "$work/git" "$@"
)
policy_build_ignore_view() {
 mkdir "$1/git" "$1/template" || return 2
 policy_build_ignore_git "$1" init -q
}
policy_build_output_ignored() {
 [ "$2" != . ] || return 1
 policy_build_ignore_git "$1" check-ignore -q --no-index -- "$2/"
}
# spec: tests/check-family-conventions-4-test.sh -- require an explicit directory rule that survives later overrides.
policy_explicit_directory_ignored() {
 [ -f "$1/git/.gitignore" ] || return 3
 awk -v dir="$2" '
   $0==dir || $0==dir "/" || $0=="/" dir || $0=="/" dir "/" {found=1}
   END {exit !found}
 ' "$1/git/.gitignore" || return 3
 policy_build_output_ignored "$1" "$2"
}
policy_worktree_ignore_rules() (
 root=$1; work=$2; shift 2
 policy_build_ignore_view "$work" || return 2
 sh "$policy/git-read.sh" "$root" ls-files --stage "$@" > "$work/ignore-index" || return 2
 awk -F '\t' '
  $2~/^".*\/\.gitignore"$/ {bad=1}
  $2~/(^|\/)\.gitignore$/ {
   if(NF!=2 || $1!~/^100(644|755) [a-f0-9]+ 0$/ || seen[$2]++)bad=1
   else print $2
  }
  END {exit bad?2:0}
 ' "$work/ignore-index" > "$work/ignore-paths" || return 2
 while IFS= read -r path; do
  case "$path" in .gitignore)parent=;;*/.gitignore)parent=/${path%/*};;*)return 2;;esac
  physical=$(CDPATH='' cd "$root$parent" && pwd -P) || return 2
  [ "$physical" = "$root$parent" ] && [ -f "$root/$path" ] && [ ! -L "$root/$path" ] && [ -r "$root/$path" ] || return 2
  mkdir -p "$work/git$parent" && cp "$root/$path" "$work/git/$path" || return 2
 done < "$work/ignore-paths"
)
