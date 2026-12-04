#!/bin/sh
# platform: host-agnostic
# spec: scripts/policy/registry.tsv scripts/policy/remote.sh -- the canonical remote leaf is advertised only with its source-bound export and real native verdict.
set -eu
here=$(CDPATH='' cd "$(dirname "$0")/.." && pwd -P)
scripts=${SHIPYARD_TEST_SCRIPTS:-$here/scripts}
. "$here/tests/lib/policy_fixture.sh"
w=$(mktemp -d "${TMPDIR:-/tmp}/remote-contract.XXXXXX")
trap 'rm -rf "$w"' EXIT
bad=0
fail() { echo "FAIL: $1";bad=1; }
if ! awk -F '\t' '$1=="automerge-enabled" && $2=="remote" && $4=="remote.sh" && $8=="implemented" {ok=1} END{exit !ok}' "$scripts/policy/registry.tsv";then
 fail 'automerge-enabled is not registered as an implemented remote predicate'
fi
policy_fixture "$w/product";r=$w/product
mkdir -p "$r/.github/workflows"
printf 'on:\n  push:\n    branches: [main]\njobs:\n  test:\n    runs-on: ubuntu-latest\n    steps:\n      - run: echo test\n' > "$r/.github/workflows/ci.yml"
git -C "$r" add .
git -C "$r" -c core.hooksPath=/dev/null -c commit.gpgsign=false -c user.name=Fixture -c user.email=fixture@example.invalid commit -qm fixture
sh "$scripts/policy/remote.sh" export --root "$r" --repo Mavergreen/demo --revision HEAD > "$w/desired"
if ! awk -F '\t' '$1=="desired" && $2=="automerge-enabled" && $3=="Mavergreen/demo" && $4=="github-automerge" && $5=="true" {n++} $1=="desired" && $2=="github-automerge" {bad=1} END{exit !(n==1 && !bad)}' "$w/desired";then
 fail 'native export does not bind the canonical registry rule to its existing capability'
fi
revision=$(awk -F '\t' '$1=="identity" && $2=="source-revision" {print $3}' "$w/desired")
for scenario in true false unreadable;do
 status=observed;value=$scenario;want=0;verdict=pass
 case "$scenario" in false)want=1;verdict=fail;;unreadable)status=cannot-read;value=-;want=2;verdict=blocked;;esac
 {
 awk -F '\t' 'BEGIN{OFS="\t"} $1=="schema" {print} $1=="identity" {if($2=="kind")$3="observations";print}' "$w/desired"
 printf 'desired\tautomerge-enabled\tMavergreen/demo\tgithub-automerge\ttrue\trepository\t%s\n' "$revision"
 printf 'observation\tautomerge-enabled\tMavergreen/demo\toperator\t%s\t%s\t/repos/Mavergreen/demo\t2026-12-04T00:00:00Z\nend\t7\n' "$status" "$value"
 } > "$w/input"
 rc=0
 sh "$scripts/policy/remote.sh" evaluate < "$w/input" > "$w/out" 2> "$w/error" || rc=$?
 [ "$rc" = "$want" ] || { cat "$w/error" "$w/out";fail "$scenario canonical predicate returned $rc expected $want"; }
 if ! awk -F '\t' -v verdict="$verdict" '$1=="result" && $2=="automerge-enabled" && $3==verdict {n++} END{exit n!=1}' "$w/out";then fail 'canonical verdict identity lost';fi
done
# Verify visibility drift never authorizes publishing a private repository.
if ! awk -F '\t' '$1=="desired" && $2=="repo-public" && $3=="Mavergreen/demo" && $4=="github-repository-visibility" && $5=="public" {n++} END{exit n!=1}' "$w/desired";then
 fail 'native export omitted public repository visibility'
fi
for scenario in public private internal unknown missing denied;do
 status=observed;value=$scenario;want=2;verdict=blocked
 case "$scenario" in
  public)want=0;verdict=pass;;
  private|internal)want=1;verdict=fail;;
  missing|denied)status=$scenario;value=;;
 esac
 {
 awk -F '\t' 'BEGIN{OFS="\t"} $1=="schema" {print} $1=="identity" {if($2=="kind")$3="observations";print}' "$w/desired"
 printf 'desired\trepo-public\tMavergreen/demo\tgithub-repository-visibility\tpublic\trepository\t%s\n' "$revision"
 printf 'observation\trepo-public\tMavergreen/demo\toperator\t%s\t%s\t/repos/Mavergreen/demo\t2026-12-04T00:00:00Z\nend\t7\n' "$status" "$value"
 } > "$w/input"
 rc=0
 sh "$scripts/policy/remote.sh" evaluate < "$w/input" > "$w/out" 2> "$w/error" || rc=$?
 [ "$rc" = "$want" ] || { cat "$w/error" "$w/out";fail "$scenario visibility returned $rc expected $want"; }
 if ! awk -F '\t' -v verdict="$verdict" '$1=="result" && $2=="repo-public" && $3==verdict {n++} $1=="intent" {bad=1} END{exit (n!=1 || bad)}' "$w/out";then
  fail "$scenario visibility did not return a canonical read-only verdict"
 fi
done
sh "$scripts/policy-check.sh" --list > "$w/list"
if ! awk -F '\t' '$1=="automerge-enabled" && $2=="implemented" {ok=1} END{exit !ok}' "$w/list";then fail 'public coverage still hides the remote implementation';fi
if ! awk -F '\t' '$1=="repo-public" && $2=="implemented" {ok=1} END{exit !ok}' "$w/list";then fail 'public coverage does not list repository visibility';fi
[ "$bad" = 0 ] || exit 1
printf 'PASS: policy-remote-contract\n'
