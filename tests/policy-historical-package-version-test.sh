#!/bin/sh
# platform: host-agnostic
# spec: scripts/policy/explain/historical-rebuild-pin.md -- historical pin review accepts only the exact published source and package receipts.
set -eu
here=$(CDPATH='' cd "$(dirname "$0")/.." && pwd -P);p=$here/scripts/policy
w=$(mktemp -d "${TMPDIR:-/tmp}/historical-package-version-test.XXXXXX");trap 'rm -rf "$w"' EXIT
# spec: scripts/policy/registry.tsv -- publish the retained Swift runtime packaging scope.
sh "$here/scripts/policy-check.sh" --list > "$w/registry"
awk -F '\t' '$1=="historical-rebuild-pin" && $2=="implemented" {n++} END{exit n!=1}' "$w/registry" || {
 echo 'FAIL: historical-rebuild-pin is absent from implemented policy coverage'
 exit 1
}
revision=6838fe0d934f3e010fe998a56e859fcdf7f24d11
sums=188b5622768543063eb68da19391b83c30ef719f4ec79a81916cff358a38eef1
asset=460820efbd9fecb89084423c33c8871f849093e36e4e206e623ca042336994a0
tag=v1.0.987
name=mavericks-shipyard-1.0.987.pkg
cat > "$w/release.json" <<JSON
{"id":462608894,"tag_name":"$tag","target_commitish":"$revision","draft":false,"published_at":"2026-11-29T19:32:11Z",
 "url":"https://api.github.com/repos/Mavergreen/shipyard/releases/462608894",
 "html_url":"https://github.com/Mavergreen/shipyard/releases/tag/$tag",
 "assets":[
  {"name":"SHA256SUMS","digest":"sha256:$sums","state":"uploaded","browser_download_url":"https://github.com/Mavergreen/shipyard/releases/download/$tag/SHA256SUMS"},
  {"name":"$name","digest":"sha256:$asset","state":"uploaded","browser_download_url":"https://github.com/Mavergreen/shipyard/releases/download/$tag/$name"}
 ]}
JSON
cat > "$w/ref.json" <<JSON
{"ref":"refs/tags/$tag","url":"https://api.github.com/repos/Mavergreen/shipyard/git/refs/tags/$tag",
 "object":{"type":"commit","sha":"$revision","url":"https://api.github.com/repos/Mavergreen/shipyard/git/commits/$revision"}}
JSON
model() { sh "$p/structured/read.sh" read-json "$w/$1.json" --out "$w/$1"; }
model release;model ref
read_receipt() {
 awk -v repository=Mavergreen/shipyard -v tag="$tag" -v expected="$revision" -v asset="$name" \
  -f "$p/historical-package-release.awk" "$w/release" "$w/$1"
}
read_receipt ref > "$w/receipt"
printf '462608894\t%s\t%s\t%s\n' "$revision" "$sums" "$asset" > "$w/expected"
cmp -s "$w/receipt" "$w/expected"
sed 's/"type":"commit"/"type":"tag"/' "$w/ref.json" > "$w/annotated.json"
model annotated
if read_receipt annotated > "$w/unbound";then
 echo 'FAIL: admitted an unresolved replacement ref'
 exit 1
fi

run() {
 label=$1;status=$2;verdict=$3;source=$4;evidence=$5;requested=$6
 rc=0
 sh "$p/historical-package-version.sh" --root "$source" --evidence "$evidence" \
  --tag "$product_tag" --shipyard-ref "$requested" --out "$w/$label.tsv" || rc=$?
 [ "$rc" = "$status" ] && [ -f "$w/$label.tsv" ] || { echo "FAIL: $label returned $rc or missed its report";exit 1; }
 sh "$p/format.sh" validate "$w/$label.tsv"
 awk -F '\t' -v verdict="$verdict" '
  $1=="identity" && $2=="execution-authority" && $3=="none" {authority++}
  $1=="result" && $2=="historical-rebuild-pin" && $3==verdict {n++}
  END{exit !(authority==1 && n==1)}' "$w/$label.tsv"
}
product_tag=6.4.2-mavericks.5
case "$#" in
 2)
 run exact-packaging-ref 0 pass "$1" "$2" v1.0.987
 run rolling-packaging-ref 1 fail "$1" "$2" v1
 run newer-packaging-ref 1 fail "$1" "$2" v1.0.1014
 mkdir "$w/tampered"
 cp "$2"/* "$w/tampered/"
 printf 'changed physical bytes\n' >> "$w/tampered/swift-runtime-6.4.2-mavericks.5.pkg"
 run changed-archive 2 blocked "$1" "$w/tampered" v1.0.987
 shasum -a 256 < "$w/exact-packaging-ref.tsv";;
 3)
 [ "$3" = tailscale ] || exit 2
 product_tag=1.102.5-mavericks.3
 run pre-rename-ref 0 pass "$1" "$2" v1.0.454
 run newer-packaging-ref 1 fail "$1" "$2" v1.0.987
 shasum -a 256 < "$w/pre-rename-ref.tsv";;
 0)
 mkdir "$w/source" "$w/evidence"
 STEVEDORE= run unresolved-original 2 blocked "$w/source" "$w/evidence" v1.0.987;;
 *)exit 2;;
esac
printf '%s\n' 'PASS: policy-historical-package-version'
