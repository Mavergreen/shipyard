#!/bin/sh
# platform: host-agnostic
# spec: scripts/policy/explain/bypass-scope.md -- validate one ruleset and keep configured mode distinct from repository reach.
set -eu
here=$(CDPATH='' cd "$(dirname "$0")/.." && pwd -P)
w=$(mktemp -d "${TMPDIR:-/tmp}/policy-bypass-report.XXXXXX");trap 'rm -rf "$w"' EXIT
main=aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa
cat > "$w/rules" <<JSON
{
  "schema":"fleet/v1","command":"preflight","ruleset_evidence_kind":"main-ruleset/v1",
  "execution_authority":"none","repository":"o/port","repository_id":42,
  "collaborator":"alice","collaborator_id":9,"repo_role":"maintain","legacy_role":"write",
  "main_revision":"$main","branch_rules":"observed","direct_push":"unproven",
  "rule_sources":[
    {"ruleset_id":75,"source_type":"Organization","source":"o","bypass_status":"observed",
     "repository_reach_status":"observed","repository_reach_kind":"organization-repository-ids","repository_ids":[42,9007199254740993],
     "bypass_candidates":[{"actor_id":9,"actor_type":"User","bypass_mode":"pull_request"}]},
    {"ruleset_id":81,"source_type":"Repository","source":"o/port","bypass_status":"observed",
     "repository_reach_status":"observed","repository_reach_kind":"repository","repository_ids":[42],
     "bypass_candidates":[{"actor_id":23,"actor_type":"RepositoryRole","bypass_mode":"always"}]}
  ]
}
JSON
run() {
 fixture=$1;want=$2;mode_result=$3;scope_result=$4;ruleset=$5;actor=$6;mode=$7;ids=$8;status=0
 hash=$(shasum -a 256 < "$w/$fixture" | cut -d ' ' -f 1)
 sh "$here/scripts/policy/remote.sh" bypass-report --repo o/port --collaborator alice:9 \
  --expected-main "$main" --ruleset "$ruleset" --bypass-actor "$actor" --expected-role maintain \
  --expected-mode "$mode" --expected-repository-ids "$ids" --readback-sha256 "$hash" \
  < "$w/$fixture" > "$w/report" || status=$?
 [ "$status" = "$want" ] && sh "$here/scripts/policy/format.sh" validate "$w/report" &&
 awk -F '\t' -v mode="$mode_result" -v scope="$scope_result" '
 $1=="identity" && $2=="execution-authority" && $3=="none" {authority++}
 $1=="result" && $2=="bypass-mode" && $3==mode {m++}
 $1=="result" && $2=="bypass-scope" && $3==scope {s++}
 END {exit authority!=1 || m!=1 || s!=1}' "$w/report" || {
  printf 'FAIL: %s expected %s %s/%s, got %s\n' "$fixture" "$want" "$mode_result" "$scope_result" "$status";cat "$w/report";exit 1;
 }
}
run rules 0 pass pass Repository:81 RepositoryRole:23 always 42
run rules 0 pass pass Organization:75 User:9 pull_request 9007199254740993,42
run rules 1 fail pass Organization:75 User:9 always 42,9007199254740993
run rules 1 pass fail Organization:75 User:9 pull_request 42,9007199254740992
run rules 2 blocked blocked Repository:75 User:9 pull_request 42
sed 's/"repo_role":"maintain"/"repo_role":"write"/' "$w/rules" > "$w/role"
run role 1 fail fail Repository:81 RepositoryRole:23 always 42
sed 's/"bypass_status":"observed"/"bypass_status":"denied"/' "$w/rules" > "$w/denied"
run denied 2 blocked pass Repository:81 RepositoryRole:23 always 42
sed 's/"repository_reach_status":"observed"/"repository_reach_status":"cannot-read"/' "$w/rules" > "$w/unresolved-scope"
run unresolved-scope 2 pass blocked Organization:75 User:9 pull_request 42
sed 's/"repository_ids":\[42,9007199254740993\]/"repository_ids":[42,42]/' "$w/rules" > "$w/repeated-selector"
run repeated-selector 2 pass blocked Organization:75 User:9 pull_request 42
original=$main;main=":${main#?}"
sed "s/$original/$main/g" "$w/rules" > "$w/invalid-main"
hash=$(shasum -a 256 < "$w/invalid-main" | cut -d ' ' -f 1)
rc=0
sh "$here/scripts/policy/remote.sh" bypass-report --repo o/port --collaborator alice:9 \
 --expected-main "$main" --ruleset Repository:81 --bypass-actor RepositoryRole:23 --expected-role maintain \
 --expected-mode always --expected-repository-ids 42 --readback-sha256 "$hash" \
 < "$w/invalid-main" > "$w/report" || rc=$?
[ "$rc" = 2 ] && [ ! -s "$w/report" ] || { echo "FAIL: did not reject malformed expected main revision";exit 1; }
printf 'PASS: policy-bypass-report\n'
