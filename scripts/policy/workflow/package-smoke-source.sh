#!/bin/sh
# platform: host-agnostic
# spec: tests/policy-modern-smoke-source-test.sh and tests/policy-guest-package-source-test.sh -- measure the authored same-run smoke input without invoking any build or installation.
set -eu
LC_ALL=C;export LC_ALL
SELF=$(CDPATH='' cd "$(dirname "$0")" && pwd -P)
guest=0;job=modern-smoke
if [ "${1-}" = --guest ];then
 [ "$#" -ge 2 ] || exit 2
 guest=1;job=$2;shift 2
 case "$job" in ''|*[!A-Za-z0-9_-]*)exit 2;;esac
fi
[ "$#" = 3 ] && [ -f "$1" ] && [ ! -L "$1" ] || exit 2
case "$2" in ''|*[!a-z0-9-]*)exit 2;;esac
case "$3" in tests/*.sh);;*)exit 2;;esac
case "$3" in *[!A-Za-z0-9_./-]*|*/../*|*/./*|*//*)exit 2;;esac
w=$(mktemp -d "${TMPDIR:-/tmp}/package-smoke-source.XXXXXX")
trap 'rm -rf "$w"' EXIT
cp "$1" "$w/workflow.yml" &&
 sh "$SELF/model.sh" read "$w/workflow.yml" --out "$w/model" &&
 sh "$SELF/../structured/bind-source.sh" "$w/model" "$w/workflow.yml" yaml || exit 2
status=0
awk -v job_name="$job" -v guest="$guest" -f "$SELF/package-smoke-source.awk" "$w/model" > "$w/route" || status=$?
fail() { printf '%s\n' 'package-smoke-source: no required current-run package smoke route was established' >&2;exit 1; }
case "$status" in 0);;1)fail;;*)exit 2;;esac
IFS="$(printf '\t')" read -r name directory version body < "$w/route" || exit 2
printf '%s' "$body" | sh "$SELF/../format.sh" decode > "$w/shell" || exit 2
if ! awk -v guest="$guest" -v directory="$directory" -v product="$2" -v suite="$3" -v version="$version" '
 BEGIN {
  install="sudo installer -pkg \"" directory "/" product "-$" version ".pkg\" -target /"
  test="sh " suite " \"$" version "\""
 }
 {
  sub(/^[[:space:]]+/,""); sub(/[[:space:]]+$/,"")
  if($0=="" || /^#/)next
  if(guest && i==2 && ($0=="sw_vers" ||
      $0=="if [ -e /Library/Developer/CommandLineTools ]; then echo \"this guest has the Command Line Tools\"; else echo \"this guest has no Command Line Tools\"; fi" ||
      $0~/^sudo -n true \|\| \{ echo "[A-Za-z0-9_.,: \047-]+"; exit 1; \}$/))next
  i++
  if(i==1 && $0=="set -eu") {if(guest)i++;next}
  if(!guest && i==2 && $0~/^\[ "\$\(uname -m\)" = arm64 \] && \[ "\$\(arch\)" = arm64 \] \|\| \{ echo ([A-Za-z0-9_: .-]+|"[A-Za-z0-9_: .-]+"); exit 1; \}$/)next
  if(i==3 && $0==install)next
  if(i==4 && $0=="/usr/local/bin/mavergreen check") {i--;next}
  if(i==4 && $0==test)next
  if(i==5 && $0=="sh build/launch-updater.sh")next
  bad=1
 }
 END {exit (bad || i<4)}
' "$w/shell";then fail;fi
printf 'package-smoke-source: same-run artifact %s supplies the versioned %s package to %s\n' "$name" "$2" "$3"
