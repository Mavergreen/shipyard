#!/bin/sh
# platform: host-agnostic
# spec: scripts/policy/fleet-configure-ready.sh -- witness installed configure and preflight help under an empty credential environment.
set -eu
here=$(CDPATH='' cd "$(dirname "$0")/.." && pwd -P)
if [ "$#" -gt 1 ];then exit 2;fi
check() {
  if [ -n "$checker" ];then "$checker" "$@";else sh "$here/scripts/policy-check.sh" "$@";fi
}
checker=${1-}
w=$(mktemp -d "${TMPDIR:-/tmp}/fleet-adoption-test.XXXXXX")
w=$(CDPATH='' cd "$w" && pwd -P)
trap 'rm -rf "$w"' EXIT
mkdir "$w/host" "$w/root" "$w/root/tools"
cat > "$w/host/mavergreen-fleet" <<'EOF'
#!/bin/sh
set -eu
case "${GH_TOKEN-}${GITHUB_TOKEN-}${GH_CONFIG_DIR-}" in ?*)exit 90;;esac
[ "$HOME" = "$PWD" ] && [ ! -e "$HOME/.config" ] || exit 90
here=${0%/*}
printf '%s\n' "$*" >> "$here/calls"
case "$*" in
 --version) cat "$here/version";;
 'configure --help'|'preflight --help')
   cat "$here/help" >&2
   if [ -f "$here/change-executable" ];then printf '\n' >> "$0";fi
   exit "$(cat "$here/help-status")";;
 *) exit 91;;
esac
EOF
chmod 755 "$w/host/mavergreen-fleet"
cat > "$w/help-supported" <<'EOF'
usage: mavergreen-fleet [--json] configure --repo OWNER/REPO [--root DIR] [--revision SHA] [--dry-run|--apply|--preview-package-access EXECUTOR]
       mavergreen-fleet [--json] configure --inventory FILE [--dry-run]
audit source-bound repository configuration
See: man mavergreen-fleet
EOF
printf 'mavergreen-fleet 20261120.1\n' > "$w/host/version"
cp "$w/help-supported" "$w/host/help"
printf '0\n' > "$w/host/help-status"
export PATH="$w/host:/usr/bin:/bin"
caller_home=$HOME
export GH_TOKEN=fixture-must-not-be-forwarded GITHUB_TOKEN=fixture-must-not-be-forwarded GH_CONFIG_DIR="$w/credentials"
check --fleet-configure-ready --root "$w/root" --format records > "$w/out"
sh "$here/scripts/policy/format.sh" validate "$w/out"
awk -F '\t' -v path="$w/host/mavergreen-fleet" '
 $1=="identity" && $2=="fleet-version" && $3=="20261120.1" {version++}
 $1=="identity" && $2=="fleet-executable" && $3==path {file++}
 $1=="identity" && $2=="execution-authority" && $3=="none" {authority++}
 $1=="identity" && $2=="fleet-sha256" && length($3)==64 && $3~/^[a-f0-9]+$/ {fingerprint++}
 $1=="result" && $2=="fleet-configure-interface" && $3=="pass" {passed++}
 END{exit !(version==1 && file==1 && authority==1 && fingerprint==1 && passed==1)}
' "$w/out"
printf '%s\n' --version 'configure --help' > "$w/expected"
cmp "$w/expected" "$w/host/calls"
sed 's/|--preview-package-access EXECUTOR//' "$w/help-supported" > "$w/host/help"
check --fleet-configure-ready --root "$w/root" > "$w/out"
grep -Fq 'Configure interface: pass' "$w/out"
blocked() {
  patterns=$1
  status=0
  check --fleet-configure-ready --root "$w/root" --format records > "$w/out" || status=$?
  if [ "$status" != 2 ];then
    printf 'FAIL: expected blocked for %s, got exit %s\n' "${2:-$patterns}" "$status" >&2
    exit 1
  fi
  sh "$here/scripts/policy/format.sh" validate "$w/out"
  awk -F '\t' '$1=="result" && $2=="fleet-configure-interface" && $3=="blocked"{n++} END{exit n!=1}' "$w/out"
  grep -Fq "$patterns" "$w/out"
}
# spec: scripts/policy/fleet-configure-ready.sh -- a selected workspace must be host-owned before probing the executable.
: > "$w/host/calls"
ln -s "$w/root" "$w/candidate-temp"
( export TMPDIR="$w/candidate-temp"; blocked 'temporary workspace is candidate-owned' ) || exit 1
[ ! -s "$w/host/calls" ] || { echo 'FAIL: candidate-owned workspace entered Fleet';exit 1; }
printf 'mavergreen-fleet: unknown command "configure"\n' > "$w/host/help"
printf '2\n' > "$w/host/help-status"
blocked 'selected Fleet release has no configure command'
cat "$w/help-supported" >> "$w/host/help"
blocked 'unrecognized configure interface' 'conflicting unknown-command and configure usage'
printf '0\n' > "$w/host/help-status"
sed 's/--revision SHA/--branch BRANCH/' "$w/help-supported" > "$w/host/help"
blocked 'unrecognized configure interface'
sed 's/--root DIR/--root SHA/;s/--revision SHA/--revision DIR/' "$w/help-supported" > "$w/host/help"
blocked 'unrecognized configure interface' 'swapped root and revision values'
sed 's/--dry-run|--apply/--apply] [--dry-run/' "$w/help-supported" > "$w/host/help"
blocked 'unrecognized configure interface' 'dry-run and apply advertised as independent flags'
cat "$w/help-supported" "$w/help-supported" > "$w/host/help"
blocked 'unrecognized configure interface'
cat "$w/help-supported" > "$w/host/help"
sed -n '1s/^usage: /       /p' "$w/help-supported" >> "$w/host/help"
blocked 'unrecognized configure interface' 'second indented single-repository usage'
cp "$w/help-supported" "$w/host/help"
: > "$w/host/change-executable"
blocked 'Fleet executable changed during the probe'
rm "$w/host/change-executable"
# spec: scripts/policy/fleet-configure-ready.sh -- lifecycle adoption requires its separate, exact preflight interface.
cat > "$w/preflight-help" <<'EOF'
usage: mavergreen-fleet [--json] preflight [--root DIR] --operation setup|push|release|review --repo OWNER/NAME [--create-prerequisite] [--ref refs/heads/main] [--bootstrap-revision SHA [--bootstrap-workflow PATH]] [--pull-request N --expected-head SHA --check-context NAME [--require-configured-check]] [--collaborator LOGIN [--authored-thread issue:N|pull:N]]
inspect source-bound lifecycle readiness with fresh observations
See: man mavergreen-fleet
EOF
preflight() {
  expected=$1
  status=0
  check --fleet-preflight-ready --root "$w/root" --format records > "$w/out" || status=$?
  if [ "$expected" != "$status" ];then
    printf 'FAIL: preflight readiness returned %s, expected %s\n' "$status" "$expected" >&2
    cat "$w/out" >&2
    exit 1
  fi
  sh "$here/scripts/policy/format.sh" validate "$w/out"
  if [ "$expected" = 0 ];then wanted=pass;else wanted=blocked;fi
  awk -F '\t' -v wanted="$wanted" '
   $1=="identity" && $2=="scope" && $3=="fleet-preflight-adoption" {scope++}
   $1=="identity" && $2=="execution-authority" && $3=="none" {authority++}
   $1=="result" && $2=="fleet-preflight-interface" && $3==wanted {result++}
   END{exit !(scope==1 && authority==1 && result==1)}
  ' "$w/out"
}
: > "$w/host/calls"
cp "$w/preflight-help" "$w/host/help"
preflight 0
printf '%s\n' --version 'preflight --help' > "$w/expected"
cmp "$w/expected" "$w/host/calls"
check --fleet-preflight-ready --root "$w/root" > "$w/out"
grep -Fq 'Preflight interface: pass' "$w/out"
printf 'mavergreen-fleet: unknown command "preflight"\n' > "$w/host/help"
printf '2\n' > "$w/host/help-status"
preflight 2
grep -Fq 'selected Fleet release has no preflight command' "$w/out"
cat "$w/preflight-help" >> "$w/host/help"
preflight 2
grep -Fq 'unrecognized preflight interface' "$w/out"
printf '0\n' > "$w/host/help-status"
sed 's/--expected-head SHA/--expected-head N/' "$w/preflight-help" > "$w/host/help"
preflight 2
grep -Fq 'unrecognized preflight interface' "$w/out"
cp "$w/preflight-help" "$w/host/help"
sed -n '1s/^usage: /       /p' "$w/preflight-help" >> "$w/host/help"
preflight 2
grep -Fq 'unrecognized preflight interface' "$w/out"
cp "$w/preflight-help" "$w/host/help"
: > "$w/host/change-executable"
preflight 2
grep -Fq 'Fleet executable changed during the probe' "$w/out"
rm "$w/host/change-executable"
: > "$w/host/calls"
if check --fleet-preflight-ready --fleet-configure-ready --root "$w/root" > /dev/null 2>&1;then exit 1;fi
if check --fleet-preflight-ready --repo-state --root "$w/root" > /dev/null 2>&1;then exit 1;fi
[ ! -s "$w/host/calls" ] || exit 1

printf 'mavergreen-fleet 20261120.1\nmavergreen-fleet 20261121.1\n' > "$w/host/version"
blocked 'unrecognized Fleet release identity'
ln -s "$w/root/fleet" "$w/host/alias"
mv "$w/host/mavergreen-fleet" "$w/root/fleet"
ln -s alias "$w/host/mavergreen-fleet"
blocked 'candidate-owned Fleet'
if check --fleet-configure-ready --root "$w/root" --repo-state >/dev/null 2>&1;then exit 1;fi
[ "$HOME" = "$caller_home" ] && [ "$GH_TOKEN" = fixture-must-not-be-forwarded ]
printf 'PASS: policy-fleet-configure-ready Fleet adoption reads only trusted host version and help\n'
