# platform: host-agnostic
# spec: tests/policy-comment-mutation-test.sh and tests/policy-comment-golden-test.sh -- comment evidence uses committed bytes in disposable archives and publishes completed proof outside the source checkout.
. "$SELF/test-evidence-library.sh"

comment_prepare() {
 case "$failure" in 'FAIL: '?*);;*)die 2 'supply the exact reviewed FAIL: diagnostic';;esac
 [ "$(printf '%s\n' "$failure" | awk 'END{print NR}')" = 1 ] || die 2 'supply one line of failure text'
 [ -n "$out" ] || die 2 'select a fresh evidence directory'
 case "$out" in /*);;*)out=$PWD/$out;;esac
 [ ! -e "$out" ] && [ ! -L "$out" ] || die 2 'the evidence directory already exists'
 evidence_root=$(sh "$SELF/repository-root.sh" "$root") || exit 2
 parent=$(CDPATH='' cd "$(dirname "$out")" && pwd -P) || die 2 'the evidence directory needs an existing parent'
 case "$parent/" in "${evidence_root%/}/"*)die 2 'select an evidence directory outside the source checkout';;esac
 out=$parent/$(basename "$out")
 evidence_prepare_path || die 2 'the portable fixture tools are unavailable'
 policy_version=$(sh "$SELF/code-digest.sh") || exit 2
 scratch=$(CDPATH='' cd "${TMPDIR:-/tmp}" && pwd -P) || exit 2
 case "$scratch/" in "${evidence_root%/}/"*)scratch=$parent;;esac
 evidence_work=$(mktemp -d "$scratch/comment-fixture.XXXXXX");reserved=
 trap 'rc=$?;rm -rf "$evidence_work";if [ -n "$reserved" ];then rm -rf "$reserved";fi;exit "$rc"' EXIT
 commit=$(sh "$SELF/git-read.sh" "$evidence_root" rev-parse --verify 'HEAD^{commit}') ||
  die 2 'the fixture and source need a committed revision'
 sh "$SELF/git-read.sh" "$evidence_root" archive-commit "$commit" > "$evidence_work/source.tar" ||
  die 2 'could not read the complete committed fixture tree'
 archive_hash=$(evidence_hash "$evidence_work/source.tar") || exit 2
}

comment_extract() {
 mkdir "$evidence_work/$1" "$evidence_work/$1-home" "$evidence_work/$1-temp" || exit 2
 tar -xf "$evidence_work/source.tar" -C "$evidence_work/$1" || die 2 'could not extract the disposable fixture tree'
}

comment_require_blob() {
 case "$2" in ''|/*|.|..|../*|./*|*/../*|*/..|*/./*|*/.|*//*|*/)die 2 'choose a repository-relative source path';;esac
 blob_parent=$2
 while [ "${blob_parent%/*}" != "$blob_parent" ];do
  blob_parent=${blob_parent%/*}
  [ -d "$1/$blob_parent" ] && [ ! -L "$1/$blob_parent" ] ||
   die 2 'source and fixtures need regular archive paths'
 done
 [ -f "$1/$2" ] && [ ! -L "$1/$2" ] || die 2 "no regular committed archive subject at $2"
 sh "$SELF/git-read.sh" "$evidence_root" show "$commit:$2" > "$evidence_work/committed" ||
  die 2 "could not resolve committed bytes for $2"
 cmp -s "$evidence_work/committed" "$1/$2" || die 2 "archive attributes changed the bytes of $2"
}

comment_in_archive() {
 archive_state=$1;shift
 (cd "$evidence_work/$archive_state" &&
  env -i PATH="$PATH" HOME="$evidence_work/$archive_state-home" TMPDIR="$evidence_work/$archive_state-temp/" LC_ALL=C /bin/sh "$@"
 )
}

encode() { printf '%s' "$1" | sh "$SELF/format.sh" encode; }
comment_identity() {
 printf 'schema\tshipyard-policy/v1\n'
 printf 'identity\trevision\t%s\n' "$commit"
 printf 'identity\tpolicy-code-sha256\t%s\n' "$policy_version"
 printf 'identity\tsource-archive-sha256\t%s\n' "$archive_hash"
 printf 'identity\thost\t%s\n' "$(uname -s)/$(uname -m)"
}

comment_conversion_diagnostic() {
 printf 'result\tcomment-why-retained\tpass\t%s\t%s\t-\n' "$(encode "$1")" "$(encode "$failure")"
}

comment_publish() {
 [ "$policy_version" = "$(sh "$SELF/code-digest.sh")" ] || die 2 'policy code changed while the fixtures were running'
 sh "$SELF/format.sh" validate "$evidence_work/report" || exit 2
 mkdir -m 700 "$out" || die 2 'could not reserve the evidence directory'
 reserved=$out
 cp "$@" "$out/" || exit 2
 cp "$evidence_work/report" "$out/report.pending" || exit 2
 mv "$out/report.pending" "$out/report.tsv" || exit 2
 reserved=
}
