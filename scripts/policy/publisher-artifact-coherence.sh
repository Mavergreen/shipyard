#!/bin/sh
# platform: host-agnostic
#   usage: publisher-artifact-coherence.sh CALLER TAG REPOSITORY NOTES < SELECTED_ASSETS
# spec: tests/policy-publisher-artifact-coherence-test.sh -- compare the actual publication inputs using the shared package, XML, notes and enclosure authorities.
set -eu
[ "$#" -eq 4 ] || exit 2
caller=$1;tag=$2;repository=$3;notes=$4
version=${tag#v}
SELF=$(CDPATH='' cd "$(dirname "$0")/.." && pwd -P)
. "$SELF/lib/release-enclosure.sh"
. "$SELF/lib/requires.sh"
. "$SELF/lib/standalone-tree.sh"
. "$SELF/deviation-reason.sh"
w=$(mktemp -d "${TMPDIR:-/tmp}/publisher-artifact-coherence.XXXXXX")
trap 'rm -rf "$w"' EXIT
fail() { printf 'publisher artifact coherence: %s\n' "$*" >&2;exit 1; }
# spec: tests/policy-publisher-artifact-coherence-test.sh -- mirror deviations come from the selected commit and only excuse their own matching upload.
read_deviations() (
 GIT_NO_REPLACE_OBJECTS=1;export GIT_NO_REPLACE_OBJECTS
 git_root=$(sh "$SELF/policy/repository-root.sh" "$caller") || return 1
 git_read() { sh "$SELF/policy/git-read.sh" "$git_root" "$@"; }
 revision=$(git_read rev-parse --verify 'HEAD^{commit}') || return 1
 git_read ls-tree "$revision" -- INGREDIENTS.md > "$w/tree" || return 1
 LC_ALL=C awk -F '\t' 'NF==2 && $1~/^100(644|755) blob / && $2=="INGREDIENTS.md" {n++} END{exit !(NR==1 && n==1)}' "$w/tree" || return 1
 git_read show "$revision:INGREDIENTS.md" > "$w/INGREDIENTS.md" || return 1
 [ "$(git_read rev-parse --verify 'HEAD^{commit}')" = "$revision" ] || return 1
 sh "$SELF/deviations.sh" "$w" > "$w/native-deviations" || return 1
 shipyard_deviation_facts < "$w/native-deviations"
)
finding() {
 if [ ! -f "$w/deviations" ];then
  if ! read_deviations > "$w/deviations";then : > "$w/deviations";fi
 fi
 subject=$2
 reason=$(shipyard_deviation_reason "$w/deviations" "$1" "$subject")
 if [ -z "$reason" ] && [ -n "${4:-}" ];then
  subject=$4
  reason=$(shipyard_deviation_reason "$w/deviations" "$1" "$subject")
 fi
 [ -n "$reason" ] || fail "$3"
 printf 'publisher artifact coherence: declared deviation (%s, %s) -- %s\n' "$1" "$subject" "$reason" >&2
}
cat > "$w/assets"
notes_digest=

# spec: tests/policy-artifact-finalization-test.sh -- the existing final observer owns native replay when its full producer inputs are supplied.
plan=${PUBLISHER_RELEASE_PLAN:-}
before=${PUBLISHER_BEFORE_EVIDENCE:-}
final=${PUBLISHER_FINAL_EVIDENCE:-}
if [ -n "$plan$before$final" ];then
 [ -n "$plan" ] && [ -n "$before" ] && [ -n "$final" ] || fail 'final producer context is incomplete'
 replay=${PUBLISHER_FINAL_BYTE_REPLAY:-}
 replay_checkout() {
  target=${PUBLISHER_FINAL_REPLAY_TARGET:-}
  case "$target" in ''|*[!a-f0-9]*)fail 'final-byte replay needs the exact release target commit';;esac
  [ "${#target}" = 40 ] || fail 'final-byte replay needs the exact release target commit'
  caller_root=$(sh "$SELF/policy/repository-root.sh" "$caller") || fail 'final-byte replay needs the complete caller checkout'
  caller_head=$(sh "$SELF/policy/git-read.sh" "$caller_root" rev-parse --verify 'HEAD^{commit}') || fail 'cannot resolve the checked-out publish target'
  [ "$caller_head" = "$target" ] || fail 'final-byte replay checkout is not the exact publish target'
  caller_status=$(sh "$SELF/policy/git-read.sh" "$caller_root" status --porcelain --untracked-files=normal) || fail 'cannot check the publish target source'
  [ -z "$caller_status" ] || fail 'final-byte replay requires a clean caller checkout'
  caller_repo=$(sh "$SELF/policy/git-read.sh" "$caller_root" github-repository) || fail 'cannot bind the checkout repository'
  LC_ALL=C awk -v origin="$caller_repo" -v expected="$repository" 'BEGIN{exit tolower(origin)!=tolower(expected)}' ||
   fail 'final-byte replay checkout is not the requested repository'
 }
 if [ -n "$replay" ];then
  replay_checkout
  product=${PUBLISHER_FINAL_REPLAY_PRODUCT:-};mode=${PUBLISHER_FINAL_REPLAY_MODE:-}
  sh "$SELF/policy/release-plan-format.sh" "$plan" || fail 'invalid final-byte replay plan'
  LC_ALL=C awk -F '\t' -v tag="$tag" -v repo="$repository" -v product="$product" -v mode="$mode" '
   $1=="identity" {identity[$2]=$3}
   END {exit !(tolower(identity["repository"])==tolower(repo) &&
     ("x" identity["version"])==("x" tag) && identity["product"]==product && identity["mode"]==mode)}
  ' "$plan" || fail 'final-byte replay plan differs from the checked repository, product, mode or tag'
 fi
 sh "$SELF/policy/release-final-observation.sh" verify --root "$caller" --plan "$plan" --dist "$(dirname "$notes")" \
  --before-evidence "$before" --evidence "$final" --out "$w/final-verification.tsv" || fail 'final producer evidence did not verify'
 LC_ALL=C awk -F '\t' -v tag="$tag" -v repository="$repository" '
   $1=="identity" && $2=="version" && ("x" $3)==("x" tag) {v++}
   $1=="identity" && $2=="repository" && tolower($3)==tolower(repository) {r++}
   END{exit !(v==1 && r==1)}
 ' "$final/plan.tsv" || fail 'final producer evidence names another release tag or repository'
 LC_ALL=C awk -F '\t' -v notes="${notes##*/}" '
   $1=="artifact" && $3=="notes" {n++; if($4!=notes)bad=1}
   END{exit !(n==1 && !bad)}
 ' "$final/inventory.tsv" || fail 'final producer evidence names another release body'
 while read -r kind name url;do
  [ "$kind" = enclosure-url ] || continue
  printf '%s\n' "$url" | shipyard_release_enclosure_url "$repository" "$version" "$tag" ||
   finding enclosure-url "$name" "$name enclosure URL does not point to the exact repository release $repository $tag: $url"
 done < "$final/final/facts.txt"
 if [ -n "$replay" ];then
  LC_ALL=C awk -F '\t' -v dist="$(dirname "$notes")" '
   $1=="artifact" && $3!="notes" {if($4=="SHA256SUMS")bad=1;print dist "/" $4;n++}
   END{exit (bad || !n)}
  ' "$final/inventory.tsv" > "$w/measured-assets" || fail 'final-byte replay inventory contains an unpublishable upload path'
  LC_ALL=C sort "$w/measured-assets" > "$w/measured-sorted"
  LC_ALL=C sort "$w/assets" > "$w/selected-sorted"
  cmp -s "$w/measured-sorted" "$w/selected-sorted" || fail 'final-byte replay did not cover exactly the selected uploads'
  replay_checkout
  printf 'publisher artifact coherence: verified final-byte replay for %s %s\n' "$repository" "$tag"
 else
  printf 'publisher artifact coherence: verified final producer evidence for %s %s\n' "$repository" "$tag"
 fi
 exit 0
fi

# spec: tests/policy-publisher-artifact-coherence-test.sh -- pair one family Distribution with its selected same-stem standalone archive.
: > "$w/standalone-packages"
record_standalone_package() (
 case "$name" in *-"$version".pkg);;*)exit 0;;esac
 LC_ALL=C awk '$1=="distribution" && $2=="pkg-ref" && $3=="dev.mavergreen.base" {n++} END {exit n!=1}' "$w/package" || exit 0
 for arch in x86_64 arm64 universal;do
  if grep -qxF -- "${asset%.pkg}-macos-$arch.tar.gz" "$w/assets";then
   cp "$w/package" "$w/standalone-package-facts" || exit 1
   printf '%s\n' "$asset"
   break
  fi
 done
)
# spec: tests/policy-publisher-artifact-coherence-test.sh -- tie a product's canonical feed to its declaring package.
mkdir "$w/feed-owners" "$w/feed-enclosures"
record_declared_feeds() (
 pkg=$1
 repo=$(printf '%s' "$repository" | LC_ALL=C tr 'A-Z' 'a-z') || fail "cannot identify publisher repository"
 case "$repo" in
  mavergreen/*) repo=${repo#*/};;
  *) exit 0;;
 esac
 LC_ALL=C awk '$1=="distribution" && $2=="pkg-ref" && $3=="dev.mavergreen.base" {found=1} END{exit !found}' "$w/package" || exit 0

 lookup_status=0
 shorts=$(sh "$SELF/product-name.sh" shorts "$repo") || lookup_status=$?
 case "$lookup_status" in
  0);;
  1) exit 0;;
  *) fail "cannot read product registry for $name";;
 esac
 for short in $shorts;do
  feed_asset=$short.xml
  id=$(sh "$SELF/product-name.sh" identifier "$short") || fail "cannot identify $short for $name"
  LC_ALL=C awk -v id="$id" '
   $1=="distribution" && $2=="pkg-ref" && $3==id {refs++}
   $1=="component" && $2==id && $3=="install-location" && $4=="/" {roots++}
   END{exit !(refs==1 && roots==1)}
  ' "$w/package" || continue
  sh "$SELF/pkg_read.sh" list "$pkg" "$id" > "$w/feed-payload-list" || fail "cannot measure $short's installed manifest in $name"
  manifest_member=$(LC_ALL=C awk -F '\t' -v member="usr/local/mavergreen/$short/mavergreen.plist" '
   {path=$1;if(substr(path,1,2)=="./")path=substr(path,3);if(path==member){found=$1;count++}}
   END{if(count>1)exit 2;if(count==1)print found}
  ' "$w/feed-payload-list") || fail "ambiguous installed manifest for $short in $name"
  [ -n "$manifest_member" ] || continue

  manifest_dir=$(mktemp -d "$w/feed-manifest.XXXXXX") || fail "cannot stage $short's installed manifest in $name"
  manifest=$manifest_dir/$manifest_member
  sh "$SELF/pkg_read.sh" payload "$pkg" "$id" "$manifest_dir" "$manifest_member" ||
   fail "cannot read $short's installed manifest in $name"
  [ -f "$manifest" ] && [ ! -L "$manifest" ] || fail "cannot read $short's regular installed manifest in $name"
  reader=$(sh "$SELF/fetch_stevedore.sh") || fail "cannot read $short's installed manifest in $name"
  "$reader" plist xml1 "$manifest" > /dev/null || fail "cannot read $short's installed manifest in $name"
  declared=$("$reader" plist get "$manifest" appcast 2>/dev/null) || continue
  expected=$(sh "$SELF/product-name.sh" feed "$short") || fail "cannot identify the registered feed for $short"
  [ "$declared" = "$expected" ] || continue
  [ "$("$reader" plist get "$manifest" product)" = "$short" ] &&
   [ "$("$reader" plist get "$manifest" identifier)" = "$id" ] ||
    fail "installed feed declaration does not identify $short in $name"
  grep -qxF -- "${pkg%/*}/$feed_asset" "$w/assets" ||
   finding feed "$name" "$name declares $feed_asset but the selected uploads omit it" "$feed_asset"
  printf '%s\n' "$name" >> "$w/feed-owners/$feed_asset"
 done
)

while IFS= read -r asset;do
 [ -n "$asset" ] || continue
 name=${asset##*/}
 [ -f "$asset" ] && [ ! -L "$asset" ] || fail "$name is unavailable as a regular upload"
 case "$name" in
  *.pkg)
   sh "$SELF/pkg_read.sh" facts "$asset" > "$w/package" || fail "cannot measure package version in $name"
   LC_ALL=C awk -v expected="$version" '
     $1=="component" && $2!="dev.mavergreen.base" && $3=="version" {
       components++;seen=$4; sub(/^v/,"",seen);if(NF!=4 || ("x" seen)!=("x" expected))bad=1
     }
     $1=="distribution" && $2=="pkg-ref" && $3!="dev.mavergreen.base" {
       seen=$4;sub(/^v/,"",seen);if(NF!=4 || ("x" seen)!=("x" expected))bad=1
     }
     END{exit (!components || bad) ? 1 : 0}
   ' "$w/package" || finding version "$name" "$name package version differs from release tag $tag"
   record_declared_feeds "$asset"
   record_standalone_package >> "$w/standalone-packages"
   ;;
  *.xml)
   feed_mode=--artifact
   # spec: tests/policy-publisher-artifact-coherence-test.sh -- registered feed names need appcasts; a separate well-formed XML attachment can be ordinary data.
   if ! LC_ALL=C awk -v product="${name%.xml}" '$1==product {known=1} END{exit !known}' "$SELF/product-names";then
    feed_mode=--other-xml-allowed
   fi
   feed_status=0
   sh "$SELF/policy/sparkle-appcast-read.sh" "$feed_mode" "$asset" > "$w/feed" || feed_status=$?
   case "$feed_status" in
    0);;
    4) continue;;
    *) fail "cannot measure the appcast $name";;
   esac
   IFS=' ' read -r url length appcast_version minimum description < "$w/feed" || fail "appcast $name is incomplete"
   [ "${appcast_version#v}" = "$version" ] || finding version "$name" "$name appcast version $appcast_version differs from release tag $tag"
   [ -n "$repository" ] && printf '%s\n' "$url" | shipyard_release_enclosure_url "$repository" "$version" "$tag" ||
    finding enclosure-url "$name" "$name enclosure URL does not point to the exact repository release $repository $tag: $url"
   enclosure=${url##*/}
   if selected=$(LC_ALL=C awk -v name="$enclosure" '{file=$0;sub(/^.*\//,"",file);if(file==name){n++;print}} END{exit n!=1}' "$w/assets");then
    actual_length=$(wc -c < "$selected" | tr -d ' ') || fail "cannot read enclosure length for $enclosure"
    [ "$length" = "$actual_length" ] || finding length "$name" "$name enclosure length is $length; $enclosure is $actual_length bytes"
    printf '%s\n' "$enclosure" > "$w/feed-enclosures/$name"
   else
    finding enclosure "$name" "$name enclosure $enclosure is not a selected upload"
   fi
   if [ -z "$notes_digest" ];then
    rendered=$(sh "$SELF/gen_appcast.sh" --render-notes "$notes") || fail 'cannot render the selected release body'
    [ -n "$rendered" ] || fail 'the selected release body rendered empty'
    checksum=$(printf '%s\n' "$rendered" | shasum -a 256) || fail 'cannot hash the rendered release body'
    notes_digest=${checksum%% *}
   fi
   [ "$description" = "$notes_digest" ] || finding notes "$name" "$name description differs from the release body"
   ;;
 esac
done < "$w/assets"

# spec: tests/policy-publisher-artifact-coherence-test.sh -- check the complete declaring package set regardless of upload order.
for owners in "$w/feed-owners/"*.xml;do
 feed_asset=${owners##*/}
 [ -f "$w/feed-enclosures/$feed_asset" ] || continue
 IFS= read -r enclosure < "$w/feed-enclosures/$feed_asset" || fail "cannot read $feed_asset enclosure"
 grep -qxF -- "$enclosure" "$owners" ||
  finding enclosure "$feed_asset" "$feed_asset does not enclose a package that declares it: $enclosure"
done

if [ "$(wc -l < "$w/standalone-packages" | tr -d ' ')" = 1 ];then
 IFS= read -r package < "$w/standalone-packages"
 package_name=${package##*/}
 short=${package_name%-"$version".pkg}
 sh "$SELF/pkg_read.sh" manifest "$package" "$w/standalone.plist" ||
  fail "cannot read the paired manifest from $package_name"
 reader=$(sh "$SELF/fetch_stevedore.sh") || fail "cannot read standalone requirements from $package_name"
 identifier=$("$reader" plist get "$w/standalone.plist" identifier) || fail "cannot identify the paired manifest in $package_name"
 case "$identifier" in dev.mavergreen.base|dev.mavergreen.)fail "invalid standalone product identifier in $package_name";;
  dev.mavergreen.*);;*)fail "invalid standalone product identifier in $package_name";;
 esac
 LC_ALL=C awk -v id="$identifier" '$1=="distribution" && $2=="pkg-ref" && $3==id {n++} END {exit n!=1}' "$w/standalone-package-facts" ||
  fail "paired manifest identifier does not match a component in $package_name"
 requires=$(mavergreen_archive_requirements "$reader" "$w/standalone.plist" "$w/requires-error" "$short" "$version") ||
  fail "cannot measure standalone requirements from $package_name: $(cat "$w/requires-error")"
 if [ -n "$requires" ];then
  section=$(shipyard_standalone_notes_section "$notes") || fail 'cannot read the standalone notes section'
  archive=$(printf '%s\n' "$section" | shipyard_standalone_notes_archive) || fail 'cannot read the standalone archive in the notes'
  case "$archive" in
   "${package_name%.pkg}"-macos-x86_64.tar.gz|"${package_name%.pkg}"-macos-arm64.tar.gz|"${package_name%.pkg}"-macos-universal.tar.gz);;
   *)fail "${notes##*/} must name a selected standalone archive paired with $package_name";;
  esac
  archive_path="$(dirname "$package")/$archive"
  grep -qxF -- "$archive_path" "$w/assets" ||
   fail "${notes##*/} must name a selected standalone archive paired with $package_name"
  rendered=$(shipyard_standalone_notes "$archive_path" "$version" "$short" "$requires") ||
   fail "cannot measure the standalone archive $archive"
  expected_requirements=$(printf '%s\n' "$rendered" | shipyard_standalone_notes_requirement) ||
   fail "cannot render the packaged requirements for $archive"
  observed_requirements=$(printf '%s\n' "$section" | shipyard_standalone_notes_requirement) ||
   fail "cannot read the notes requirements for $archive"
  [ -n "$expected_requirements" ] && [ "$expected_requirements" = "$observed_requirements" ] ||
   fail "${notes##*/} must name the packaged requirements for $archive"
 fi
fi
