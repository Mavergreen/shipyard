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
 # spec: tests/test-plan-ctest-command-test.sh -- shell script arguments are executable inputs, not just stable path strings.
 case "${resolved##*/}" in sh|bash|dash)
  ordinal=${suite#ctest:};ordinal=${ordinal%%:*}
  encoded_script=$(awk -F '\t' -v p="$/tests/$ordinal/command/1" '$1=="scalar" && $2==p {print $4}' "$out/model")
  script_path=$(printf '%s' "$encoded_script" | sh "$SELF/format.sh" decode) || exit 2
  case "$script_path" in ''|-*) ;; *)
   case "$script_path" in /*) ;; *)
    directory=$(printf '%s' "$encoded_directory" | sh "$SELF/format.sh" decode) || exit 2
    case "$directory" in /*)script_path=$directory/$script_path;;*)script_path=;;esac;;
   esac
   script_digest=-
   if [ -n "$script_path" ] && [ -f "$script_path" ] && [ -r "$script_path" ];then
    shasum -a 256 < "$script_path" > "$out/hash" || exit 2
    read -r script_digest rest < "$out/hash" || exit 2
    [ "${#script_digest}" = 64 ] || exit 2
    case "$script_digest" in *[!a-f0-9]*)exit 2;;esac
   else availability=unavailable;script_path=-;fi
   printf 'script\t%s\t%s\t' "$suite" "$availability" >> "$out/executables"
   printf '%s' "$script_path" | sh "$SELF/format.sh" encode >> "$out/executables" || exit 2
   printf '\t%s\n' "$script_digest" >> "$out/executables"
   n=$((n+1));;
  esac;;
 esac
 printf '%s\t%s\n' "$suite" "$availability" >> "$out/availability"
 printf 'command\t%s\t%s\t' "$suite" "$availability" >> "$out/executables"
 printf '%s' "$resolved" | sh "$SELF/format.sh" encode >> "$out/executables" || exit 2
 printf '\t%s\n' "$digest" >> "$out/executables"
 n=$((n+1))
done < "$out/declarations"
printf 'end\t%s\n' "$n" >> "$out/executables"
