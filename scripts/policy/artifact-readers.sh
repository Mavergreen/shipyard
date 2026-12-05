#!/bin/sh
# platform: host-agnostic
# spec: tests/policy-artifact-readers-test.sh -- selected reader programs are host inputs whose bytes are bound as metadata; presence is not a claim of runtime capability.
set -eu
case "$0" in */*)self_dir=${0%/*};;*)self_dir=.;;esac
SELF=$(CDPATH='' cd "$self_dir" && pwd -P)
root=;stevedore=;out=;artifact_root=;drydock=
while [ $# -gt 0 ];do
 [ $# -ge 2 ] || exit 2
 case "$1" in --root)root=$2;;--artifact-root)artifact_root=$2;;--stevedore)stevedore=$2;;--drydock)drydock=$2;;--out)out=$2;;*)exit 2;;esac
 shift 2
done
[ -d "$root" ] && [ -f "$stevedore" ] && [ -x "$stevedore" ] && [ -n "$out" ] && [ ! -e "$out" ] && [ ! -L "$out" ] || exit 2
root=$(CDPATH='' cd "$root" && pwd -P)
if [ -n "$artifact_root" ];then
 [ -d "$artifact_root" ] || exit 2
 artifact_root=$(CDPATH='' cd "$artifact_root" && pwd -P) || exit 2
fi
evidence_root=$root
. "$SELF/test-evidence-library.sh"
evidence_prepare_path "$artifact_root" || exit 2
. "$SELF/../lib/mach-nm.sh"
case "$out" in /*);;*)out=$PWD/$out;;esac
parent=$(CDPATH='' cd "$(dirname "$out")" && pwd -P);out=$parent/$(basename "$out")
case "$out/" in "$root/"*)exit 2;;esac
w=$(mktemp -d "${TMPDIR:-/tmp}/artifact-readers.XXXXXX")
trap 'rc=$?;rm -rf "$w";exit "$rc"' EXIT
printf 'schema\tshipyard-artifact-readers/v2\nidentity\texecution-authority\tnone\n' > "$w/profile"
: > "$w/environment"
reader_count=0
reader_roles="STEVEDORE NM LIPO OTOOL AR OBJDUMP STRINGS PYTHON3 GZIP CPIO TAR"
if [ -n "$drydock" ];then
 [ -f "$drydock" ] && [ -x "$drydock" ] || exit 2
 reader_roles="$reader_roles DRYDOCK"
fi
for reader_role in $reader_roles;do
 case "$reader_role" in
  STEVEDORE)reader_name=$stevedore;;DRYDOCK)reader_name=$drydock;;
  NM)reader_name=$(shipyard_mach_tool nm);;
  LIPO)reader_name=$(shipyard_mach_tool lipo);;
  OTOOL)reader_name=$(shipyard_mach_tool otool);;
  AR)reader_name=$(shipyard_mach_tool ar);;
  OBJDUMP)reader_name=$(shipyard_mach_tool objdump);;
  STRINGS)reader_name=$(shipyard_mach_tool strings);;
  PYTHON3)reader_name=python3;;
  GZIP)reader_name=gzip;;CPIO)reader_name=cpio;;TAR)reader_name=tar;;
 esac
 reader_invocation=$(command -v "$reader_name" 2>/dev/null) || reader_invocation=
 reader_status=absent;reader_digest=-;reader_invocation=${reader_invocation:--}
 if [ "$reader_invocation" != - ] && [ -f "$reader_invocation" ] && [ -x "$reader_invocation" ];then
  case "$reader_invocation" in /*);;*)exit 2;;esac
  reader_invocation_parent=$(CDPATH='' cd "${reader_invocation%/*}" && pwd -P) || exit 2
  reader_invocation_owned=$reader_invocation_parent/${reader_invocation##*/}
  for reader_boundary in "$root" "$artifact_root";do
   [ -n "$reader_boundary" ] || continue
   case "$reader_invocation_owned" in "$reader_boundary"/*)printf 'artifact-readers: candidate-owned invocation is not a host provider\n' >&2;exit 2;;esac
  done
  reader_cursor=$reader_invocation;reader_links=0
  while [ -L "$reader_cursor" ];do
   reader_links=$((reader_links+1));[ "$reader_links" -le 40 ] || exit 2
   reader_target=$(readlink "$reader_cursor") || exit 2
   case "$reader_target" in /*)reader_cursor=$reader_target;;*)reader_cursor=${reader_cursor%/*}/$reader_target;;esac
  done
  reader_parent=$(CDPATH='' cd "${reader_cursor%/*}" && pwd -P) || exit 2
  reader_physical=$reader_parent/${reader_cursor##*/}
  for reader_boundary in "$root" "$artifact_root";do
   [ -n "$reader_boundary" ] || continue
   case "$reader_physical" in "$reader_boundary"/*)printf 'artifact-readers: candidate-owned reader is not a host provider\n' >&2;exit 2;;esac
  done
  [ -f "$reader_physical" ] && [ -x "$reader_physical" ] || exit 2
  shasum -a 256 < "$reader_physical" > "$w/hash" || exit 2
  read -r reader_digest rest < "$w/hash" || exit 2
  [ "${#reader_digest}" = 64 ] || exit 2
  case "$reader_digest" in *[!a-f0-9]*)exit 2;;esac
  reader_status=present
 else reader_invocation=-;fi
 printf 'reader\t%s\t%s\t%s\n' "$reader_role" "$reader_status" "$reader_digest" >> "$w/profile"
 printf '%s\t' "$reader_role" >> "$w/environment"
 printf '%s' "$reader_invocation" | sh "$SELF/format.sh" encode >> "$w/environment" || exit 2
 printf '\n' >> "$w/environment"
 reader_count=$((reader_count+1))
done
# spec: tests/policy-artifact-program-test.sh -- invocation aliases can change behavior despite identical target bytes.
shasum -a 256 < "$w/environment" > "$w/environment.hash" || exit 2
read -r environment_digest rest < "$w/environment.hash" || exit 2
[ "${#environment_digest}" = 64 ] || exit 2
case "$environment_digest" in *[!a-f0-9]*)exit 2;;esac
printf 'identity\tinvocations-sha256\t%s\n' "$environment_digest" >> "$w/profile"
printf 'end\t%s\n' "$((reader_count+2))" >> "$w/profile"
mkdir -m 700 "$out"
cp "$w/profile" "$out/profile.tsv"
cp "$w/environment" "$out/environment.tsv"
