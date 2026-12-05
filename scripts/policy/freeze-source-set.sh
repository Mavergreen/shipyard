# platform: host-agnostic
# spec: tests/policy-build-output-ignore-test.sh and tests/policy-launcher-only-test.sh -- bulk-bind the selected source bytes before lexical inspection.
policy_decode_path() {
 case "$1" in *%*)printf '%s' "$1" | sh "$SELF/format.sh" decode;;*)printf '%s\n' "$1";;esac
}
policy_freeze_source_set() (
 root=$1;selected=$2;staged=$3;inventory=$4
 tab=$(printf '\t')
 [ -s "$selected" ] || return 0
 mkdir "$staged" || return 2
 last_parent=
 while IFS="$tab" read -r source_kind encoded digest;do
  path=$(policy_decode_path "$encoded") || return 2
  case "$path" in ''|/*|.|..|../*|*/../*|*/..|*/./*|./*|*//*)return 2;;esac
  parent=${path%/*};[ "$parent" != "$path" ] || parent=.
  if [ "$parent" != "$last_parent" ];then
   physical=$(CDPATH='' cd "$root/$parent" && pwd -P) || return 2
   case "$physical/" in "$root/"*);;*)return 2;;esac
   mkdir -p "$staged/$parent" || return 2
   last_parent=$parent
  fi
  [ -f "$root/$path" ] && [ ! -L "$root/$path" ] && cp "$root/$path" "$staged/$path" || return 2
 done < "$selected"
 sh "$SELF/snapshot.sh" --root "$staged" --tree --out "$inventory" || return 2
 awk -F '\t' '
  FILENAME==ARGV[1] {expected[$2]=$3;next}
  $1=="subject" {
   if($3!="file" || !($2 in expected) || expected[$2]!=$5)bad=1
   delete expected[$2]
  }
  END {for(path in expected)bad=1;exit bad?2:0}
 ' "$selected" "$inventory"
)
