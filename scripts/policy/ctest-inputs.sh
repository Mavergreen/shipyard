#!/bin/sh
# platform: host-agnostic
# spec: tests/test-plan-ctest-command-test.sh -- inspect configured commands as data and bind their executable bytes without invoking them.
set -eu
[ $# = 2 ] && [ -f "$1" ] && [ ! -e "$2" ] && [ ! -L "$2" ] || exit 2
input=$1;out=$2
SELF=$(CDPATH='' cd "$(dirname "$0")" && pwd -P)
mkdir "$out"
sh "$SELF/structured/read.sh" read-json "$input" --out "$out/model" || exit 2
LC_ALL=C awk -f "$SELF/structured/ctest.awk" "$out/model" > "$out/declarations" || exit 2
: > "$out/availability"
printf 'schema\tshipyard-ctest-executables/v1\n' > "$out/executables"
tab=$(printf '\t');n=0
while IFS="$tab" read -r suite availability encoded_command encoded_directory;do
 resolved=;digest=-
 if [ "$availability" = ready ];then
  command_path=$(printf '%s' "$encoded_command" | sh "$SELF/format.sh" decode) || exit 2
  case "$command_path" in
   /*)resolved=$command_path;;
   */*)directory=$(printf '%s' "$encoded_directory" | sh "$SELF/format.sh" decode) || exit 2
       case "$directory" in /*)resolved=$directory/$command_path;;esac;;
   *)saved_ifs=$IFS;IFS=:
     for directory in $PATH;do
      case "$directory" in /*);;*)continue;;esac
      if [ -f "$directory/$command_path" ] && [ -x "$directory/$command_path" ];then resolved=$directory/$command_path;break;fi
     done
     IFS=$saved_ifs;;
  esac
  if [ -n "$resolved" ] && [ -f "$resolved" ] && [ -x "$resolved" ];then
   shasum -a 256 < "$resolved" > "$out/hash" || exit 2
   read -r digest rest < "$out/hash" || exit 2
   [ "${#digest}" = 64 ] || exit 2
   case "$digest" in *[!a-f0-9]*)exit 2;;esac
  else availability=unavailable;resolved=-;fi
 fi
 [ -n "$resolved" ] || resolved=-
 printf '%s\t%s\n' "$suite" "$availability" >> "$out/availability"
 printf 'command\t%s\t%s\t' "$suite" "$availability" >> "$out/executables"
 printf '%s' "$resolved" | sh "$SELF/format.sh" encode >> "$out/executables" || exit 2
 printf '\t%s\n' "$digest" >> "$out/executables"
 n=$((n+1))
done < "$out/declarations"
printf 'end\t%s\n' "$n" >> "$out/executables"
