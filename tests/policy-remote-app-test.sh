#!/bin/sh
# platform: host-agnostic
# spec: scripts/policy/remote.sh -- complete current App selection metadata proves configuration only; unavailable or partial facts cannot prove access.
set -eu
here=$(CDPATH='' cd "$(dirname "$0")/.." && pwd -P)
scripts=${SHIPYARD_TEST_SCRIPTS:-$here/scripts}
S=$scripts/policy/remote.sh
w=$(mktemp -d "${TMPDIR:-/tmp}/remote-app.XXXXXX");trap 'rm -rf "$w"' EXIT
version=$(sh "$S" version)
revision=bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb
source=aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa
facts='{"schema":"github-app-access-metadata/v1","repository_id":123,"organization_id":9,"installation_id":23,"app_id":42,"app_slug":"mavergreen-pins-bot","repository_selection":"selected","selected_repository":true,"suspended":false,"permissions":{"contents":"write","metadata":"read"}}'
run() {
 want=$1;status=$2;value=$3;rc=0
 location=${4:-app-installation-metadata:Mavergreen/demo/23}
 { printf 'schema\tshipyard-remote/v1\nidentity\tkind\tobservations\nidentity\tpolicy-version\t%s\nidentity\trepository\tMavergreen/demo\nidentity\tsource-revision\t%s\nidentity\tsource-sha256\t%s\n' "$version" "$revision" "$source"
 printf 'desired\tgithub-app-access\tMavergreen/demo\tgithub-app-access\tmavergreen-pins-bot\trepository\t%s\n' "$revision"
 printf 'observation\tgithub-app-access\tMavergreen/demo\tgithub.com/operator\t%s\t%s\t%s\t2026-12-04T00:00:00Z\nend\t7\n' "$status" "$value" "$location"; } > "$w/input"
 sh "$S" evaluate < "$w/input" > "$w/out" 2> "$w/error" || rc=$?
 [ "$rc" = "$want" ] || { echo "FAIL: App metadata returned $rc expected $want";cat "$w/error" "$w/out";exit 1; }
}
run 0 observed "$facts"
awk -F '\t' '$1=="result" && $2=="github-app-access" && $3=="pass" {ok=1} END{exit !ok}' "$w/out"
if grep '^intent' "$w/out" >/dev/null;then echo 'FAIL: current recovered App access requested a change';exit 1;fi
changed=$(printf '%s\n' "$facts" | sed 's/selected_repository":true/selected_repository":false/')
run 1 observed "$changed"
awk -F '\t' '$1=="intent" && $2=="github-app-access" && $4=="api" && $5=="grant-app-repository" && $6=="mavergreen-pins-bot" {ok=1} END{exit !ok}' "$w/out" || { echo 'FAIL: missing repository access has no scoped App grant intent';exit 1; }
for change in 's/suspended":false/suspended":true/'  's/contents":"write/contents":"read/';do
 changed=$(printf '%s\n' "$facts" | sed "$change")
 run 1 observed "$changed"
 if grep '^intent' "$w/out" >/dev/null;then echo 'FAIL: access drift manufactured repair authority';exit 1;fi
 changed=$(printf '%s\n' "$changed" | sed 's/selected_repository":true/selected_repository":false/')
 run 1 observed "$changed"
 if grep '^intent' "$w/out" >/dev/null;then echo 'FAIL: unselected but unusable App requested a repository grant';exit 1;fi
done
for change in 's/github-app-access-metadata\/v1/unknown\/v1/' 's/"repository_id":123/"repository_id":0/' 's/mavergreen-pins-bot/another-app/' 's/"suspended":false,//' 's/"permissions":{/"unexpected":true,"permissions":{/' 's/"metadata":"read"/"metadata":true/' 's/"selected_repository":true/"selected_repository":null/';do
 changed=$(printf '%s\n' "$facts" | sed "$change")
 run 2 observed "$changed"
done
run 2 observed "$facts" app-installation-metadata:Mavergreen/other/23
run 2 observed "$facts" app-installation-metadata:Mavergreen/demo/24
run 2 observed '{}'
run 2 unsupported-token -
run 2 denied -
run 2 transient -
run 1 missing -
if grep '^intent' "$w/out" >/dev/null;then echo 'FAIL: missing installation manufactured an API grant';exit 1;fi
printf 'PASS: policy-remote-app\n'
