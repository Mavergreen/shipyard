#!/bin/sh
# platform: host-agnostic
# spec: tests/policy-fleet-configure-ready-test.sh -- observe the installed command interface before any provider or credential work.
set -eu
[ "$#" -eq 2 ] || [ "$#" -eq 3 ] || exit 2
case "$2" in text|records);;*)exit 2;;esac
SELF=$(CDPATH='' cd "$(dirname "$0")" && pwd -P)
root=$(CDPATH='' cd "$1" && pwd -P) || exit 2
format=$2
command=${3-configure}
case "$command" in configure)label=Configure;;preflight)label=Preflight;;*)exit 2;;esac
fleet=-;version=-;fingerprint=-
publish() {
 if [ "$format" = text ];then
  printf 'Fleet release: %s (%s)\n%s interface: %s (%s)\n' "$version" "$fleet" "$label" "$1" "$2"
 else
  encoded_fleet=$(printf '%s' "$fleet" | sh "$SELF/format.sh" encode) || exit 2
  printf 'schema\tshipyard-policy/v1\nidentity\tscope\tfleet-%s-adoption\nidentity\texecution-authority\tnone\n' "$command"
  printf 'identity\tfleet-executable\t%s\nidentity\tfleet-version\t%s\nidentity\tfleet-sha256\t%s\n' "$encoded_fleet" "$version" "$fingerprint"
  printf 'result\tfleet-%s-interface\t%s\t.\t%s\t-\nend\t6\n' "$command" "$1" "$2"
 fi
}
blocked() { publish blocked "$1"; exit 2; }
evidence_root=$root
. "$SELF/test-evidence-library.sh"
evidence_prepare_path || blocked 'host executable search path is unavailable'
if selected=$(sh "$SELF/host-fleet.sh" "$root" 2>&1);then fleet=$selected;else blocked "$selected";fi
workspace_parent=$(CDPATH='' cd "${TMPDIR:-/tmp}" && pwd -P) || blocked 'host temporary directory is unavailable'
case "$workspace_parent/" in "${root%/}/"*)blocked 'temporary workspace is candidate-owned; select a host TMPDIR';;esac
w=$(mktemp -d "${workspace_parent%/}/fleet-$command-help.XXXXXX") || blocked 'cannot create an isolated Fleet workspace'
w=$(CDPATH='' cd "$w" && pwd -P)
trap 'rm -rf "$w"' EXIT
evidence_work=$w
if selected=$(evidence_hash "$fleet");then fingerprint=$selected;else blocked 'cannot bind the Fleet executable';fi
probe() (
 cd "$w" && /usr/bin/env -i HOME="$w" PATH=/usr/bin:/bin LC_ALL=C "$fleet" "$@"
)
probe --version > "$w/version" 2>&1 || blocked 'unavailable Fleet release identity'
if selected=$(LC_ALL=C awk '
  NR==1 && /^mavergreen-fleet [A-Za-z0-9][A-Za-z0-9.+_-]*$/ {version=$2}
  END {if(NR!=1 || version=="")exit 2;print version}
 ' "$w/version");then version=$selected;else blocked 'unrecognized Fleet release identity';fi
help_status=0
probe "$command" --help > "$w/help" 2>&1 || help_status=$?
[ "$(sh "$SELF/host-fleet.sh" "$root" 2>/dev/null)" = "$fleet" ] &&
 [ "$(evidence_hash "$fleet")" = "$fingerprint" ] || blocked 'Fleet executable changed during the probe'
if [ "$help_status" = 2 ] && LC_ALL=C awk -v command="$command" '
 NR==1 && $0=="mavergreen-fleet: unknown command \"" command "\"" {missing=1}
 command=="configure" && /configure --repo / {contradictory=1}
 command=="preflight" && index($0,"mavergreen-fleet [--json] preflight ") {contradictory=1}
 END {exit !(missing && !contradictory)}
' "$w/help";then
 blocked "selected Fleet release has no $command command"
fi
[ "$help_status" = 0 ] || blocked "unrecognized $command interface"
if [ "$command" = preflight ];then
 usage='usage: mavergreen-fleet [--json] preflight [--root DIR] --operation setup|push|release|review --repo OWNER/NAME'
 usage="$usage [--create-prerequisite] [--ref refs/heads/main] [--bootstrap-revision SHA [--bootstrap-workflow PATH]]"
 usage="$usage [--pull-request N --expected-head SHA --check-context NAME [--require-configured-check]]"
 usage="$usage [--collaborator LOGIN [--authored-thread issue:N|pull:N]]"
 LC_ALL=C awk -v usage="$usage" '
  NR==1 && $0==usage {recognized=1;next}
  /^usage: / || /^[[:space:]]+mavergreen-fleet \[--json\] preflight[[:space:]]/ {bad=1}
  END{exit !(recognized && !bad)}
 ' "$w/help" || blocked 'unrecognized preflight interface'
 publish pass 'local preflight help exposes the lifecycle, bootstrap, pull-check and contributor option groups'
 exit 0
fi
LC_ALL=C awk '
 /^usage: / {
  if(NR!=1 || $0!~/^usage: mavergreen-fleet \[--json\] configure --repo OWNER\/REPO \[--root DIR\] \[--revision SHA\] \[--dry-run\|--apply(\|--preview-package-access EXECUTOR)?\]$/)bad=1
  usage++
 }
 /^[[:space:]]+mavergreen-fleet \[--json\] configure --repo[[:space:]]/ {bad=1}
 END {if(bad || usage!=1)exit 2}
' "$w/help" || blocked 'unrecognized configure interface'
publish pass 'local configure help exposes --repo OWNER/REPO, --root DIR, --revision SHA and the dry-run/apply group'
