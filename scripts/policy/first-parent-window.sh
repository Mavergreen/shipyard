# platform: host-agnostic
# spec: tests/policy-registry-retirement-test.sh and tests/policy-grandfather-burndown-test.sh -- parent links must reach the fixed baseline before the reader can select changed revisions.
shipyard_first_parent_window() (
 root=$1;anchor=$2;head=$3;changes=$4;work=$5
 export GIT_NO_REPLACE_OBJECTS=1 GIT_GRAFT_FILE=/dev/null
 sh "$SELF/git-read.sh" "$root" registry-first-parent "$head" > "$work/ancestry" &&
 awk -v head="$head" -v anchor="$anchor" '
  NR==1 {expected=head}
  $1!=expected || seen[$1]++ {exit 2}
  {expected=$2;print $1}
  $1==anchor {found=1;exit}
  END{if(!found)exit 2}
 ' "$work/ancestry" > "$work/chain" &&
 sh "$SELF/git-read.sh" "$root" "$changes" "$anchor" "$head" > "$work/changed" &&
 awk -v changed="$work/changed" -v anchor="$anchor" '
  FILENAME==changed {if(pending[$1]++ || NF!=1 || $1==anchor)bad=1;next}
  $1==anchor || ($1 in pending) {picked[++n]=$1;delete pending[$1]}
  END {for(commit in pending)bad=1;if(bad)exit 2;for(i=n;i>0;i--)print picked[i]}
 ' "$work/changed" "$work/chain"
)
