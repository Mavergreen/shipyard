#!/bin/sh
# platform: host-agnostic
# spec: scripts/policy/workflow/model.sh -- reviewed roles across local calls must successfully precede publication, with cleanup after failed signing.
set -eu
here=$(CDPATH='' cd "$(dirname "$0")/.." && pwd)
. "$here/tests/lib/policy_fixture.sh"
w=$(mktemp -d "${TMPDIR:-/tmp}/graph-contracts.XXXXXX");trap 'rm -rf "$w"' EXIT
policy_fixture "$w/repo";r=$w/repo
mkdir -p "$r/.github/workflows"
cat > "$r/.github/workflows/ci.yml" <<'YAML'
on: [push, pull_request]
concurrency:
  group: release-${{ github.event_name == 'pull_request' && github.ref || github.run_id }}
  cancel-in-progress: ${{ github.event_name == 'pull_request' }}
jobs:
  call:
    uses: ./.github/workflows/lib.yml
  publish:
    needs: call
    if: github.event_name == 'push'
    runs-on: ubuntu-latest
    steps: [{run: publish}]
YAML
cat > "$r/.github/workflows/lib.yml" <<'YAML'
on: workflow_call
jobs:
  work:
    runs-on: ubuntu-latest
    steps:
      - run: build
      - run: portable-test
      - if: github.event_name == 'push'
        run: sign
      - if: always() && github.event_name == 'push'
        run: scan
YAML
printf 'Roles classify opaque fixture operations; execution is separate.\n' > "$r/review.txt"
review() {
 : > "$r/compatibility-decisions.tsv"
 for file in ci lib;do
  sha=$(shasum -a 256 < "$r/.github/workflows/$file.yml" | cut -c1-64)
  { printf 'schema\tshipyard-workflow-contracts/v1\nidentity\tsource-path\t.github/workflows/%s.yml\nidentity\tsource-sha256\t%s\n' "$file" "$sha"
   if [ "$file" = ci ];then printf 'operation\tpublish\t0\tpublish\treviewed-product\nend\t3\n'
   else i=0;for role in build portable-proof sign key-scan;do printf 'operation\twork\t%s\t%s\treviewed-product\n' "$i" "$role";i=$((i+1));done;printf 'end\t6\n';fi
  } > "$r/$file.contracts.tsv"
  sha=$(shasum -a 256 < "$r/$file.contracts.tsv" | cut -c1-64)
  printf '%s.contracts.tsv\t%s\tproduct-specific\tclassifies fixture roles\treview.txt\twhen workflow changes\t-\t-\n' "$file" "$sha" >> "$r/compatibility-decisions.tsv"
 done
 printf '{".github/workflows/ci.yml":"ci.contracts.tsv",".github/workflows/lib.yml":"lib.contracts.tsv"}\n' > "$r/graph-contracts.json"
 case "${index_mode:-complete}" in
  missing)printf '{".github/workflows/ci.yml":"ci.contracts.tsv"}\n' > "$r/graph-contracts.json";;
  extra)printf '{".github/workflows/ci.yml":"ci.contracts.tsv",".github/workflows/lib.yml":"lib.contracts.tsv",".github/workflows/absent.yml":"lib.contracts.tsv"}\n' > "$r/graph-contracts.json";;
  stale)printf '\nchanged after review\n' >> "$r/lib.contracts.tsv";;
 esac
 git -C "$r" add .
}
cat > "$w/contexts" <<'JSON'
{"cases":[
 {"name":"main","context":{"github":{"event_name":"push","ref":"refs/heads/main","run_id":"7"}},"policy":{"publish":true,"reuse":false,"required_roles":["build","portable-proof"]},"cancelled":false,"outcomes":{"root/call":"success","root/call/work":"success","root/publish":"success"},"step_outcomes":{"root/call/work":["success","success","success","success"],"root/publish":["success"]},"step_outputs":{}},
 {"name":"pr","context":{"github":{"event_name":"pull_request","ref":"refs/pull/1/merge","run_id":"7"}},"policy":{"publish":false,"reuse":false,"required_roles":["build","portable-proof"]},"cancelled":false,"outcomes":{"root/call":"success","root/call/work":"success","root/publish":"success"},"step_outcomes":{"root/call/work":["success","success","success","success"],"root/publish":["success"]},"step_outputs":{}}
]}
JSON
run() {
 want=$1;name=$2;review
 sh "$here/scripts/policy/snapshot.sh" --root "$r" --out "$w/$name.snapshot"
 sh "$here/scripts/policy/workflow/model.sh" closure --root "$r" --snapshot "$w/$name.snapshot" --entry .github/workflows/ci.yml --out "$w/$name.closure"
 rc=0;sh "$here/scripts/policy/workflow/model.sh" graph --root "$r" --snapshot "$w/$name.snapshot" --entry .github/workflows/ci.yml --closure "$w/$name.closure" --contexts "$w/contexts" --scope workflow-contracts --contracts graph-contracts.json --out "$w/$name.report" > "$w/out" 2> "$w/err" || rc=$?
 [ "$rc" = "$want" ] || { echo "FAIL: $name returned $rc expected $want";cat "$w/err";exit 1; }
 if [ "$want" = 2 ];then [ ! -e "$w/$name.report" ];else grep '^end' "$w/$name.report" >/dev/null;fi
}
run 0 cross-call-proofs
cp "$r/.github/workflows/ci.yml" "$w/caller";cp "$r/.github/workflows/lib.yml" "$w/library";cp "$w/contexts" "$w/original-contexts"
# spec: scripts/policy/workflow/proof-library.awk -- nested feedback proofs must be selected even when publication is ineligible.
for operation in build portable-test;do
 awk -v operation="$operation" '$0=="      - run: " operation {print "      - if: github.event_name == \047push\047";print "        run: " operation;next} {print}' "$w/library" > "$r/.github/workflows/lib.yml"
 run 1 "nested-feedback-missing-$operation"
 awk -F '\t' '$1=="verdict" && $2=="feedback-required-proof" && $3=="pr" && $5=="fail" {found=1} END{exit !found}' "$w/nested-feedback-missing-$operation.report" || { echo 'FAIL: nested feedback proof lacked its specific verdict';exit 1; }
done
cp "$w/library" "$r/.github/workflows/lib.yml"
sed '/    needs: call/d' "$w/caller" > "$r/.github/workflows/ci.yml"
run 1 missing-cross-call-edge
cp "$w/caller" "$r/.github/workflows/ci.yml"
sed -e 's/"root\/call":"success"/"root\/call":"failure"/g' -e 's/"root\/call\/work":"success"/"root\/call\/work":"failure"/g' -e 's/\["success","success","success","success"\]/["success","success","failure","success"]/g' "$w/original-contexts" > "$w/contexts"
run 0 failed-sign-cleanup
cp "$w/contexts" "$w/failed-sign-contexts"
sed 's/"success","success","failure","success"/"success","success","failure","skipped"/g' "$w/failed-sign-contexts" > "$w/contexts"
run 1 nested-skipped-scan-after-failed-sign
awk -F '\t' '$1=="verdict" && $2=="key-scan-after-attempt" && $3=="main" && $4=="root/call/work/2" && $5=="fail" {found=1} END{exit !found}' "$w/nested-skipped-scan-after-failed-sign.report"
cp "$w/failed-sign-contexts" "$w/contexts"
sed 's/always() \&\& //' "$w/library" > "$r/.github/workflows/lib.yml"
run 1 missing-cleanup-after-attempt
cp "$w/library" "$r/.github/workflows/lib.yml"
sed "s/if: github.event_name == 'push'/if: always() \&\& github.event_name == 'push'/" "$w/caller" > "$r/.github/workflows/ci.yml"
run 1 publish-outlives-callee-proof
for outcome in failure cancelled;do
 sed -e "s/\"root\\/call\":\"success\"/\"root\\/call\":\"$outcome\"/g" -e "s/\"root\\/call\\/work\":\"success\"/\"root\\/call\\/work\":\"$outcome\"/g" "$w/original-contexts" > "$w/contexts"
 run 1 "publication-outlives-$outcome-after-successful-steps"
done
cp "$w/caller" "$r/.github/workflows/ci.yml";cp "$w/original-contexts" "$w/contexts"
sed "s/if: github.event_name == 'push'/if: true/" "$w/caller" > "$r/.github/workflows/ci.yml"
run 1 pr-publication
cp "$w/caller" "$r/.github/workflows/ci.yml"
index_mode=missing;run 2 missing-leaf-contract
index_mode=extra;run 2 unrelated-index-entry
index_mode=stale;run 2 stale-leaf-review
printf 'PASS: policy-workflow-graph-contracts\n'
