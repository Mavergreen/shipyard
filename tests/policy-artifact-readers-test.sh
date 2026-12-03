#!/bin/sh
# platform: host-agnostic
# spec: scripts/policy/artifact-readers.sh -- bind selected host-reader executable bytes without executing them or accepting candidate-owned reader aliases.
set -eu
here=$(CDPATH='' cd "$(dirname "$0")/.." && pwd -P)
w=$(mktemp -d "${TMPDIR:-/tmp}/artifact-readers.XXXXXX");trap 'rm -rf "$w"' EXIT
mkdir "$w/product"
cat > "$w/custom-nm" <<'READER'
#!/bin/sh
printf executed > "${0}.ran"
exit 0
READER
chmod +x "$w/custom-nm";cp "$w/custom-nm" "$w/stevedore"
run() {
 name=$1;nm=$2;expected=$3;rc=0
 set -- --root "$w/product" --stevedore "$w/stevedore" --out "$w/$name"
 [ -z "${artifact_root-}" ] || set -- "$@" --artifact-root "$artifact_root"
 NM="$nm" sh "$here/scripts/policy/artifact-readers.sh" "$@" > "$w/out" 2> "$w/error" || rc=$?
 [ "$rc" = "$expected" ] || { echo "FAIL: $name readers returned $rc expected $expected";cat "$w/error";exit 1; }
}
run original "$w/custom-nm" 0
awk -F '\t' '$1=="reader" && $2=="NM" && $3=="present" && length($4)==64 {ok=1} END{exit !ok}' "$w/original/profile.tsv" || { echo 'FAIL: selected reader bytes were not captured';exit 1; }
[ ! -e "$w/custom-nm.ran" ] && [ ! -e "$w/stevedore.ran" ] || { echo 'FAIL: metadata collection executed a reader';exit 1; }
printf '\n# changed reader bytes\n' >> "$w/custom-nm"
run changed "$w/custom-nm" 0
cmp -s "$w/original/profile.tsv" "$w/changed/profile.tsv" && { echo 'FAIL: changed reader retained old context';exit 1; }
cp "$w/custom-nm" "$w/product/candidate-reader"
ln -s "$w/product/candidate-reader" "$w/alias"
run candidate-alias "$w/alias" 2
[ ! -e "$w/candidate-alias" ] && [ ! -e "$w/product/candidate-reader.ran" ] || { echo 'FAIL: candidate-owned alias entered the host-reader context';exit 1; }
run missing "$w/missing-reader" 0
awk -F '\t' '$1=="reader" && $2=="NM" && $3=="absent" && $4=="-" {ok=1} END{exit !ok}' "$w/missing/profile.tsv" || { echo 'FAIL: absent reader was reported present';exit 1; }
ln -s "$w/custom-nm" "$w/product/host-reader-alias"
run candidate-invocation "$w/product/host-reader-alias" 2
[ ! -e "$w/candidate-invocation" ] || { echo 'FAIL: candidate-owned invocation was accepted as a host reader';exit 1; }
mkdir "$w/artifacts"
artifact_root=$w/artifacts
run outside-artifact "$w/custom-nm" 0
cp "$w/custom-nm" "$w/artifacts/owned-reader"
run artifact-reader "$w/artifacts/owned-reader" 2
ln -s "$w/artifacts/owned-reader" "$w/artifact-alias"
run artifact-target-alias "$w/artifact-alias" 2
ln -s "$w/custom-nm" "$w/artifacts/host-reader-alias"
run artifact-invocation "$w/artifacts/host-reader-alias" 2
printf 'PASS: policy-artifact-readers\n'
