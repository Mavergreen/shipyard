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
chmod +x "$w/custom-nm";cp "$w/custom-nm" "$w/stevedore";cp "$w/custom-nm" "$w/custom-objdump"
objdump=$w/custom-objdump
run() {
 name=$1;nm=$2;expected=$3;rc=0
 set -- --root "$w/product" --stevedore "$w/stevedore" --out "$w/$name"
 [ -z "${artifact_root-}" ] || set -- "$@" --artifact-root "$artifact_root"
 [ -z "${drydock-}" ] || set -- "$@" --drydock "$drydock"
 NM="$nm" OBJDUMP="$objdump" sh "$here/scripts/policy/artifact-readers.sh" "$@" > "$w/out" 2> "$w/error" || rc=$?
 [ "$rc" = "$expected" ] || { echo "FAIL: $name readers returned $rc expected $expected";cat "$w/error";exit 1; }
}
run original "$w/custom-nm" 0
awk -F '\t' '$1=="reader" && $2=="NM" && $3=="present" && length($4)==64 {ok=1} END{exit !ok}' "$w/original/profile.tsv" || { echo 'FAIL: selected reader bytes were not captured';exit 1; }
[ ! -e "$w/custom-nm.ran" ] && [ ! -e "$w/stevedore.ran" ] || { echo 'FAIL: metadata collection executed a reader';exit 1; }
awk -F '\t' '$1=="reader" && $2=="OBJDUMP" && $3=="present" && length($4)==64 {n++} END{exit n!=1}' \
 "$w/original/profile.tsv" && [ ! -e "$w/custom-objdump.ran" ] ||
 { echo 'FAIL: selected disassembler bytes were not safely captured';exit 1; }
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
drydock=$w/custom-nm
run analyzer-metadata "$w/custom-nm" 0
awk -F '\t' '$1=="reader" && $2=="DRYDOCK" && $3=="present" && length($4)==64 {present++} $1=="end" && $2==14 {complete=1} END{exit present!=1 || !complete}' "$w/analyzer-metadata/profile.tsv" || { echo 'FAIL: actual analyzer role metadata absent';exit 1; }
[ ! -e "$w/custom-nm.ran" ] || { echo 'FAIL: collecting analyzer metadata executed it';exit 1; }
drydock=$w/artifacts/host-reader-alias
run analyzer-owned-invocation "$w/custom-nm" 2
drydock=$w/artifact-alias
run analyzer-owned-target "$w/custom-nm" 2
awk -F '\t' '$1=="schema" && $2=="shipyard-artifact-readers/v2" {schema=1} $1=="reader" && $2~/^(GZIP|CPIO|TAR)$/ {n++} END{exit !schema || n!=3}' "$w/original/profile.tsv" || { echo 'FAIL: complete native archive reader profile';exit 1; }
printf 'PASS: policy-artifact-readers\n'
