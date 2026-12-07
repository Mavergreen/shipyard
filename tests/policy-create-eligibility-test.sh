#!/bin/sh
# platform: host-agnostic
# spec: scripts/policy/explain/repo-create-approved.md -- validate explicit supplied intent against the exact proposal and named maintainer.
set -eu
here=$(CDPATH='' cd "$(dirname "$0")/.." && pwd)
policy=$here/scripts/policy
# spec: scripts/policy/registry.tsv -- the public list identifies what the supplied-decision check proves.
sh "$here/scripts/policy-check.sh" --list | awk -F '\t' '
 $1=="repo-create-approved" && $2=="implemented" &&
 $3=="matched-setup-source-proposal-and-supplied-maintainer-identity" {found++}
 END{exit found!=1}
'
w=$(mktemp -d "${TMPDIR:-/tmp}/policy-create-eligibility.XXXXXX");trap 'rm -rf "$w"' EXIT
root=$w/source
mkdir -p "$root/scripts/policy/rules" "$w/bin"
for entry in scripts/setup-family-repo.sh scripts/repo-topics.sh scripts/policy/format.sh scripts/policy/rules/topics-create-plan.sh;do
 cp "$here/$entry" "$root/$entry"
done
git -C "$root" init -q
git -C "$root" add --all
git -C "$root" -c core.hooksPath=/dev/null -c commit.gpgsign=false -c user.name=Fixture -c user.email=fixture@example.invalid commit -qm 'approved setup source'
revision=$(git -C "$root" rev-parse HEAD)
cat > "$w/bin/gh" <<'SH'
#!/bin/sh
printf '%s\n' 'unexpected provider operation' > "$CREATE_PROVIDER_MARKER"
exit 99
SH
chmod +x "$w/bin/gh"
CREATE_PROVIDER_MARKER=$w/provider
PATH=$w/bin:$PATH
export CREATE_PROVIDER_MARKER PATH
sh "$here/scripts/setup-family-repo.sh" create-review widget 'Widget for 100% of Mavericks' cli widget > "$w/proposal"
proposal=$(awk -F '\t' '$1=="identity" && $2=="proposal-sha256" {print $3}' "$w/proposal")
approval() {
 printf 'schema\tshipyard-create-approval/v1\n'
 printf 'identity\trepository\tMavergreen/widget\n'
 printf 'identity\tsource-revision\t%s\n' "$1"
 printf 'identity\tproposal-sha256\t%s\n' "$proposal"
 printf 'identity\tmaintainer-login\tmaintainer\n'
 printf 'identity\tmaintainer-id\t9007199254740993\n'
 printf 'identity\tdecision\tapprove-repository-creation\n'
 printf 'end\t6\n'
}
approval "$revision" > "$w/approval"
verify() {
 sh "$policy/remote.sh" create-eligibility --source-root "$root" --source-revision "$revision" \
  --maintainer maintainer --maintainer-id 9007199254740993 -- widget "$1" cli widget
}
blocked() {
 rc=0
 verify "$1" < "$w/candidate" > "$w/report" || rc=$?
 [ "$rc" = 2 ] || { echo 'FAIL: the mismatched approval was accepted';exit 1; }
 sh "$policy/format.sh" validate "$w/report"
 awk -F '\t' '$1=="result" && $2=="repo-create-approved" && $3=="blocked" {found++} END{exit found!=1}' "$w/report"
}
verify 'Widget for 100% of Mavericks' < "$w/approval" > "$w/report"
sh "$policy/format.sh" validate "$w/report"
awk -F '\t' -v digest="$proposal" '
 $1=="identity" && $2=="execution-authority" && $3=="none" {authority++}
 $1=="identity" && $2=="approval-provenance" && $3=="supplied" {source++}
 $1=="identity" && $2=="proposal-sha256" && $3==digest {proposal++}
 $1=="result" && $2=="repo-create-approved" && $3=="pass" && $4=="Mavergreen/widget" {result++}
 END{exit !(authority==1 && source==1 && proposal==1 && result==1)}
' "$w/report"
# spec: scripts/policy/create-eligibility.sh -- keep namespace readback, source and supplied authorization separate.
provider_receipt() {
 cat > "$w/provider-receipt.json" <<JSON
{"schema":"fleet/v1","command":"preflight","generated":"2026-12-05T23:15:00Z",
 "evidence_kind":"create-prerequisite/v1","execution_authority":"none","repository":"Mavergreen/widget",
 "actor":"observer","actor_id":17,"status":"$1","observation_stage":"repository",
 "create_prerequisite":"blocked","reason":"scoped provider observation"$2}
JSON
}
verify_composed() {
 rc=0
 sh "$policy/remote.sh" create-eligibility --source-root "$root" --source-revision "$revision" \
  --maintainer maintainer --maintainer-id 9007199254740993 --provider-observation "$w/provider-receipt.json" \
  -- widget 'Widget for 100% of Mavericks' cli widget < "$1" > "$w/report" || rc=$?
 [ "$rc" = 2 ] && [ -s "$w/report" ] || {
  printf 'FAIL: composed review did not emit a blocked report (exit %s)\n' "$rc" >&2
  cat "$w/report"
  exit 1
 }
 sh "$policy/format.sh" validate "$w/report"
 awk -F '\t' -v source="$2" -v approval="$3" -v namespace_evidence="$4" -v actor="$5" '
  $1=="identity" && $2=="source-evidence" && $3==source {source_n++}
  $1=="identity" && $2=="approval-evidence" && $3==approval {approval_n++}
  $1=="identity" && $2=="namespace-evidence" && $3==namespace_evidence {namespace_n++}
  $1=="identity" && $2=="provider-actor-id" && $3==actor {actor_n++}
  $1=="identity" && $2=="execution-authority" && $3=="none" {no_authority++}
  $1=="result" && $2=="repo-create-approved" && $3=="blocked" {blocked++}
  END {exit !(source_n==1 && approval_n==1 && namespace_n==1 && actor_n==1 && no_authority==1 && blocked==1)}
 ' "$w/report" || { cat "$w/report"; exit 1; }
}
provider_receipt ambiguous-not-found ',"provider_http_status":404'
verify_composed /dev/null matched pending ambiguous-not-found 17
verify_composed "$w/approval" matched supplied-matching ambiguous-not-found 17
available_root=$root
root=$w/no-source
verify_composed /dev/null unavailable unverified ambiguous-not-found 17
root=$available_root
provider_receipt present ',"repository_id":42,"organization_id":28'
verify_composed "$w/approval" matched supplied-matching present 17
sed 's/approve-repository-creation/denied/' "$w/approval" > "$w/decision-mismatch"
verify_composed "$w/decision-mismatch" matched supplied-mismatch present 17
provider_receipt denied ',"provider_http_status":403'
verify_composed /dev/null matched pending denied 17
provider_receipt unavailable ',"provider_http_status":503'
verify_composed /dev/null matched pending unavailable 17
sed 's@Mavergreen/widget@Mavergreen/other@' "$w/provider-receipt.json" > "$w/wrong-provider"
mv "$w/wrong-provider" "$w/provider-receipt.json"
verify_composed "$w/approval" matched supplied-matching invalid -
provider_receipt ambiguous-not-found ',"provider_http_status":403'
verify_composed "$w/approval" matched supplied-matching invalid -
provider_receipt ambiguous-not-found ',"provider_http_status":404,"plan":{}'
verify_composed "$w/approval" matched supplied-matching invalid -

for mutation in wrong-actor neighboring-id wrong-repo wrong-revision wrong-digest denied duplicate-decision;
do
 case "$mutation" in
  wrong-actor) awk 'BEGIN{FS=OFS="\t"} $2=="maintainer-login"{$3="other"} {print}' "$w/approval" > "$w/candidate";;
  neighboring-id) sed 's/9007199254740993/9007199254740992/' "$w/approval" > "$w/candidate";;
  wrong-repo) sed 's@Mavergreen/widget@Mavergreen/other@' "$w/approval" > "$w/candidate";;
  wrong-revision) sed "s/$revision/aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa/" "$w/approval" > "$w/candidate";;
  wrong-digest) sed "s/$proposal/aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa/" "$w/approval" > "$w/candidate";;
  denied) sed 's/approve-repository-creation/denied/' "$w/approval" > "$w/candidate";;
  duplicate-decision) awk 'BEGIN{FS=OFS="\t"} $2=="decision"{print} $1=="end"{$2=7} {print}' "$w/approval" > "$w/candidate";;
 esac
 blocked 'Widget for 100% of Mavericks'
done
cp "$w/approval" "$w/candidate"
blocked 'Unreviewed description'
# spec: scripts/policy/git-read.sh -- the selected commit is authoritative and candidate files are never executed.
printf '#!/bin/sh\nexit 99\n' > "$root/scripts/setup-family-repo.sh"
verify 'Widget for 100% of Mavericks' < "$w/approval" > "$w/report"
git -C "$root" add --all
git -C "$root" -c core.hooksPath=/dev/null -c commit.gpgsign=false -c user.name=Fixture -c user.email=fixture@example.invalid commit -qm 'alter the source recipe'
revision=$(git -C "$root" rev-parse HEAD)
approval "$revision" > "$w/candidate"
blocked 'Widget for 100% of Mavericks'
[ ! -e "$CREATE_PROVIDER_MARKER" ]
printf '%s\n' 'PASS: policy-create-eligibility'
