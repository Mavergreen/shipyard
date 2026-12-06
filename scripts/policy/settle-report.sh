#!/bin/sh
# platform: host-agnostic
# spec: tests/policy-settlement-readback-test.sh -- compose an exact read-only review and trusted supplied observations with the native source authority.
set -eu
LC_ALL=C;GIT_NO_REPLACE_OBJECTS=1;export LC_ALL GIT_NO_REPLACE_OBJECTS
SELF=$(CDPATH='' cd "$(dirname "$0")" && pwd -P)
[ "$#" = 11 ] && [ "$2:$4:$6:$8:${10}" = --root:--repo:--expected-main:--review:--review-sha256 ] || exit 2
policy_sha=$1;root=$3;revision=$7;review=$9;review_sha=${11}
repository=$(printf '%s\n' "$5" | awk -v github_repository_query=name -f "$SELF/github-repository.awk") || exit 2
case "$revision:$review_sha" in *[!a-f0-9:]*)exit 2;;esac
[ "${#revision}" = 40 ] && [ "${#review_sha}" = 64 ] && [ -f "$review" ] || exit 2
w=$(mktemp -d "${TMPDIR:-/tmp}/settle-report.XXXXXX");trap 'rm -rf "$w"' EXIT
case "$review" in /*);;*)review=$PWD/$review;;esac
cp "$review" "$w/review"
cat > "$w/readback"
shasum -a 256 < "$w/readback" > "$w/hash"
read -r readback_sha rest < "$w/hash"
source_sha=-
reported_sample=-
report() {
 {
  printf 'schema\tshipyard-policy/v1\n'
  printf 'identity\tscope\tsupplied-settlement-readback\nidentity\texecution-authority\tnone\n'
  printf 'identity\trepository\t%s\nidentity\tmain-revision\t%s\n' "$repository" "$revision"
  printf 'identity\tsource-sha256\t%s\nidentity\treview-sha256\t%s\n' "$source_sha" "$review_sha"
  printf 'identity\treadback-sha256\t%s\nidentity\treported-sampled-at\t%s\n' "$readback_sha" "$reported_sample"
  printf 'identity\tpolicy-sha256\t%s\n' "$policy_sha"
  printf 'result\trepo-settle-complete\t%s\t%s\t%s\t%s\nend\t10\n' "$1" "$repository" "$2" "$3"
 } > "$w/report"
 sh "$SELF/format.sh" validate "$w/report"
 cat "$w/report"
 [ "$1" = pass ] || exit 2
}
origin_matches() {
 actual=$(sh "$SELF/git-read.sh" "$root" github-repository) || return 2
 [ "$(printf '%s' "$actual" | tr '[:upper:]' '[:lower:]')" = "$(printf '%s' "$repository" | tr '[:upper:]' '[:lower:]')" ]
}
current_checkout() {
 observed=$(sh "$SELF/git-read.sh" "$root" rev-parse --verify HEAD) || return 2
 [ "$observed" = "$revision" ] || return 2
 changes=$(sh "$SELF/git-read.sh" "$root" status --porcelain --untracked-files=no) || return 2
 [ -z "$changes" ] && origin_matches
}
read_model() {
 sh "$SELF/structured/read.sh" read-json "$1" --out "$2" &&
 awk -f "$SELF/structured/validate.awk" "$2" &&
 sh "$SELF/structured/bind-source.sh" "$2" "$1" json
}
review_value() {
 awk -F '\t' -v name="$1" '$1=="identity" && $2==name {count++;v=$3} END{if(count!=1)exit 2;print v}' "$w/review"
}
shasum -a 256 < "$w/review" > "$w/hash"
read -r actual_review rest < "$w/hash"
if [ "$actual_review" != "$review_sha" ] || ! sh "$SELF/format.sh" validate "$w/review";then
 report blocked 'the supplied settlement review is unavailable or has changed' 'use the exact reviewed setup report'
fi
if [ "$(review_value scope)" != repository-settlement-review ] ||
   [ "$(review_value execution-authority)" != none ] || [ "$(review_value repository)" != "$repository" ] ||
   [ "$(review_value main-revision)" != "$revision" ];then
 report blocked 'the supplied review does not cover this repository and main revision' 'prepare a new settlement review'
fi
if ! current_checkout;then
 report blocked 'local source does not match the clean expected main checkout' 'select the exact same-repository revision'
fi
if ! sh "$SELF/remote-export.sh" "$policy_sha" --root "$root" --repo "$repository" --revision "$revision" > "$w/desired";then
 report blocked 'the current source declarations cannot be verified' 'restore the exact workflow and local rules'
fi
source_sha=$(awk -F '\t' '$1=="identity" && $2=="source-sha256" {print $3}' "$w/desired")
for key in repository-settings actions-settings;do
 if ! value=$(review_value "$key") ||
    ! printf '%s' "$value" | sh "$SELF/format.sh" decode > "$w/$key.json" ||
    ! read_model "$w/$key.json" "$w/$key.tsv";then
  report blocked 'the expected settings are missing from the reviewed proposal' 'prepare a new complete settlement review'
 fi
done
if ! read_model "$w/readback" "$w/readback.tsv";then
 report blocked 'the supplied readback is unavailable or malformed' 'collect a complete read-only provider observation'
fi
valid_sample=$(awk -F '\t' -f "$SELF/utc-timestamp.awk" -f - "$w/readback.tsv" <<'AWK'
 $1=="scalar" && $2=="$/sampled_at" && $3=="string" && valid_utc_timestamp($4) {print $4}
AWK
)
[ -n "$valid_sample" ] || report blocked 'the readback observation time is unavailable' 'collect a dated read-only observation'
reported_sample=$valid_sample
if ! awk -v repo="$repository" -v main="$revision" -v source="$source_sha" -v review="$w/review" -v desired="$w/desired" \
 -v settings="$w/repository-settings.tsv" -v actions="$w/actions-settings.tsv" \
 -f "$SELF/remote-package.awk" -f "$SELF/settle-report.awk" "$w/review" "$w/desired" "$w/repository-settings.tsv" "$w/actions-settings.tsv" "$w/readback.tsv" > "$w/result";then
 report blocked "$(cat "$w/result")" 'collect the complete matching readback before considering settlement'
fi
observed_settlement='supplied repository settings branch retention pull retargeting guarded contexts and package disposition match the reviewed main'
if [ -s "$w/result" ];then
 read -r app_locator < "$w/result" || exit 2
 app_result=$(awk -v metadata_prefix='$/app_access/metadata' -v slug=mavergreen-pins-bot \
   -v repository="$repository" -v locator="$app_locator" -f "$SELF/remote-app.awk" "$w/readback.tsv") || exit 2
 [ "$app_result" = "$(printf 'pass\t-\t-')" ] ||
  report blocked 'the observed Pins Bot installation does not satisfy this repository' 'collect matching readable Pins Bot installation metadata'
 observed_settlement='supplied repository settings branch retention pull retargeting guarded contexts and declared grants match the reviewed main'
fi
# spec: tests/policy-settlement-readback-test.sh -- verify the exported snapshot against original commit bytes before publishing a pass.
if ! sh "$SELF/snapshot.sh" --root "$root" --out "$w/committed" ||
   ! shasum -a 256 < "$w/committed" > "$w/hash" ||
   ! read -r committed_sha rest < "$w/hash" ||
   [ "$committed_sha" != "$source_sha" ] ||
   ! sh "$SELF/committed-source.sh" --root "$root" --snapshot "$w/committed" --revision "$revision";then
 printf '%s\n' 'settle-report: declared settlement source differs from the committed main tree or could not be verified' >&2
 exit 2
fi
current_checkout ||
 report blocked 'the checkout origin or source changed while validating the settlement readback' 'read the exact same repository and source revision again'
report pass "$observed_settlement" '-'
