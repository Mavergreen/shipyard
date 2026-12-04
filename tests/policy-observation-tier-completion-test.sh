#!/bin/sh
# platform: host-agnostic
# spec: scripts/policy-check.sh -- a later-tier producer must complete a bound evidence stream before its verdict can be consumed.
set -eu
here=$(CDPATH='' cd "$(dirname "$0")/.." && pwd -P)
. "$here/tests/lib/policy_fixture.sh"
w=$(mktemp -d "${TMPDIR:-/tmp}/policy-observation-completion.XXXXXX");trap 'rm -rf "$w"' EXIT
policy_fixture "$w/product"
mkdir "$w/dist"
cp -R "$here/scripts" "$w/scripts"
cat > "$w/scripts/policy/rules/artifact.sh" <<'ADAPTER'
#!/bin/sh
{
 if [ "$SHIPYARD_TEST_ARTIFACT_FRAME" != truncated ];then
  printf 'schema\tshipyard-policy/v1\n'
 fi
 printf 'result\tartifact-coherent\tpass\tdist\tconformance passed\t-\n'
 printf 'result\tcompat-symbols\tpass\tdist\tcompatibility passed\t-\n'
 case "$SHIPYARD_TEST_ARTIFACT_FRAME" in
  missing-identities) printf 'end\t2\n';;
  missing-producer-verdict|missing-package-identity)
   for key in release-plan-sha256 inventory-sha256 dist-sha256 conformance-sha256 compatibility-sha256; do
    printf 'identity\tartifact-%s\t%064d\n' "$key" 0
   done
   printf 'identity\tartifact-subject-count\t1\n'
   n=8
   if [ "$SHIPYARD_TEST_ARTIFACT_FRAME" = missing-package-identity ];then
    printf 'result\tproducer-complete\tpass\tdist\tproducer completed\t-\n'
    n=9
   else
    printf 'result\tidentifier\tpass\tdist\tidentifier observed\t-\n'
    n=9
   fi
   printf 'result\tbundle-id\tnot-applicable\tdist\tno bundles\t-\n'
   printf 'result\tlaunchd-label\tnot-applicable\tdist\tno agents\t-\n'
   printf 'result\tbase\tnot-applicable\tdist\tno packages\t-\n'
   printf 'result\trepository\tnot-applicable\tdist\tno packages\t-\n'
   printf 'result\tmanifest\tnot-applicable\tdist\tno packages\t-\n'
   printf 'result\tmanifest-outside-complete\tnot-applicable\tdist\tno packages\t-\n'
   printf 'result\tstandalone-shape\tnot-applicable\tdist\tno archives\t-\n'
   printf 'result\tfeed\tnot-applicable\tdist\tno product feeds\t-\n'
   printf 'result\tline\tnot-applicable\tdist\tno package lines\t-\n'
   printf 'result\tinstall-path\tnot-applicable\tdist\tno packages\t-\n'
   printf 'result\tgo-trimpath\tnot-applicable\tdist\tno Go binaries\t-\n'
   printf 'result\tstandalone-text\tnot-applicable\tdist\tno archives\t-\n'
   printf 'result\tstandalone-install-name\tnot-applicable\tdist\tno archives\t-\n'
   printf 'result\tstandalone-exception\tnot-applicable\tdist\tno declarations\t-\n'
   printf 'result\tvariant-inputs-agree\tnot-applicable\tdist\tno package variants\t-\n'
   printf 'result\tx86-signature-optional\tnot-applicable\tdist\tno unsigned x86_64 executable slices\t-\n'
   printf 'end\t%s\n' "$((n + 7))";;
 esac
} > "$5/artifact-results"
ADAPTER
for variant in truncated missing-identities missing-producer-verdict missing-package-identity;do
 status=0
 SHIPYARD_TEST_ARTIFACT_FRAME=$variant sh "$w/scripts/policy-check.sh" --root "$w/product" \
  --dist "$w/dist" --format records > "$w/report" 2> "$w/error" || status=$?
 [ "$status" = 2 ] || { echo "FAIL: accepted $variant adapter success (returned $status)";exit 1; }
 sh "$here/scripts/policy/format.sh" validate "$w/report"
 awk -F '\t' '
  $1=="result" && $2=="artifact-coherent" && $3=="blocked" {blocked++}
  $1=="result" && $2~/^(artifact-coherent|compat-symbols)$/ && $3=="pass" {bad=1}
  END {exit !(blocked==1 && !bad)}
 ' "$w/report" || { echo "FAIL: $variant adapter pass leaked into public report";exit 1; }
done
printf 'PASS: policy-observation-tier-completion\n'
