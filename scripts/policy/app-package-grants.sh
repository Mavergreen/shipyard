#!/bin/sh
# platform: host-agnostic -- evaluate retained provider readback only.
# spec: tests/policy-app-package-grants-test.sh -- the committed workflow declares each required GitHub grant.
set -eu
LC_ALL=C; GIT_NO_REPLACE_OBJECTS=1; export LC_ALL GIT_NO_REPLACE_OBJECTS
here=$(CDPATH='' cd "$(dirname "$0")" && pwd -P)
[ "$#" = 8 ] && [ "$1:$3:$5:$7" = --root:--repo:--revision:--observations ] || exit 2
root=$2; repo=$4; revision=$6; observations=$8
[ -f "$observations" ] && [ ! -L "$observations" ] || exit 2
case "$repo" in Mavergreen/*);;*)exit 2;;esac
printf '%s\n' "$repo" | awk -v github_repository_query=name -f "$here/github-repository.awk" >/dev/null || exit 2
case "$revision" in ''|*[!a-f0-9]*) exit 2;;esac
[ "${#revision}" = 40 ] || exit 2
w=$(mktemp -d "${TMPDIR:-/tmp}/app-package-grants.XXXXXX")
trap 'rm -rf "$w"' EXIT
cat < "$observations" > "$w/observations"
hash=$(shasum -a 256 < "$w/observations") || exit 2
report_sha=${hash%% *}
source=-; sampled=-; app=blocked; package=blocked
report() {
  verdict=$1; reason=$2; fix=$3
  {
    printf 'schema\tshipyard-policy/v1\nidentity\tscope\tdeclared-app-package-grants\nidentity\texecution-authority\tnone\n'
    printf 'identity\trepository\t%s\nidentity\tsource-revision\t%s\nidentity\tsource-sha256\t%s\n' "$repo" "$revision" "$source"
    printf 'identity\tobservations-sha256\t%s\nidentity\treported-sampled-at\t%s\n' "$report_sha" "$sampled"
    printf 'identity\tpins-app-metadata\t%s\nidentity\tvm-package-grant\t%s\n' "$app" "$package"
    printf 'result\tapp-package-grants\t%s\t%s\t%s\t%s\nend\t10\n' "$verdict" "$repo" "$reason" "$fix"
  } > "$w/report"
  sh "$here/format.sh" validate "$w/report" || exit 2
  cat "$w/report"
  case "$verdict" in blocked)exit 2;;fail)exit 1;;*)exit 0;;esac
}
current_source() {
  observed_repo=$(sh "$here/git-read.sh" "$root" github-repository) &&
    observed_revision=$(sh "$here/git-read.sh" "$root" rev-parse --verify HEAD) &&
    changes=$(sh "$here/git-read.sh" "$root" status --porcelain --untracked-files=no) || return 2
  [ "$observed_repo" = "$repo" ] && [ "$observed_revision" = "$revision" ] && [ -z "$changes" ]
}
current_source ||
  report blocked 'the clean checkout does not identify the requested repository and revision' 'select the exact declared source'
policy=$(sh "$here/code-digest.sh") || exit 2
sh "$here/remote-export.sh" "$policy" --root "$root" --repo "$repo" --revision "$revision" > "$w/desired" ||
  report blocked 'the checked-out workflows cannot be verified' 'supply the exact workflow source'
source=$(awk -F '\t' '$1=="identity" && $2=="source-sha256"{print $3}' "$w/desired")
app_needed=$(awk -F '\t' '$1=="desired" && $2=="github-app-access"{n++}END{print n+0}' "$w/desired")
package_needed=$(awk -F '\t' '$1=="desired" && $2=="github-package-access"{n++}END{print n+0}' "$w/desired")
if [ "$app_needed:$package_needed" = 0:0 ];then
  current_source ||
    report blocked 'the source changed during verification' 'select the exact declared source'
  app=not-applicable; package=not-applicable
  report not-applicable 'the committed workflows declare neither grant' '-'
fi
sh "$here/structured/read.sh" read-json "$w/observations" --out "$w/model" &&
  awk -f "$here/structured/validate.awk" "$w/model" &&
  sh "$here/structured/bind-source.sh" "$w/model" "$w/observations" json ||
  report blocked 'the supplied grant observations are unreadable' 'collect complete provider readbacks'
awk -v repo="$repo" -v revision="$revision" -v source="$source" -v need_app="$app_needed" -v need_package="$package_needed" \
  -f "$here/remote-package.awk" -f "$here/utc-timestamp.awk" -f "$here/app-package-grants.awk" "$w/model" > "$w/roles" ||
  report blocked 'the observations do not cover the declared source, repository and organization' 'collect complete matching provider readbacks'
tab=$(printf '\t')
IFS="$tab" read -r package app locator sampled < "$w/roles" || exit 2
if [ "$app_needed" != 0 ] && [ "$locator" != - ];then
  awk -v metadata_prefix='$/app_metadata' -v slug=mavergreen-pins-bot -v repository="$repo" \
    -v locator="$locator" -f "$here/remote-app.awk" "$w/model" > "$w/app-result" || exit 2
  IFS="$tab" read -r app ignored_remedy ignored_operation < "$w/app-result" || exit 2
fi
if ! current_source || ! cmp -s "$observations" "$w/observations"; then
  app=blocked; package=blocked
  report blocked 'the source or provider observations changed during verification' 'collect an unchanged review input'
fi
case "$app:$package" in
  *blocked*) report blocked 'at least one declared grant lacks complete matching provider evidence' 'read the package Actions grant or App installation metadata';;
  *fail*) report fail 'an observed provider grant differs from the declared workflow requirement' 'review the specific package or App grant';;
  *) report pass 'every declared package and App grant has matching read-only provider metadata' '-';;
esac
