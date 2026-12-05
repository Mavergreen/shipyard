#!/bin/sh
# platform: host-agnostic
# spec: scripts/policy/target-bin-evidence.sh -- bind both named Recaulk entries to the captured package before running any command.
set -eu
here=$(CDPATH='' cd "$(dirname "$0")/.." && pwd -P)
w=$(mktemp -d "${TMPDIR:-/tmp}/policy-target-bin.XXXXXX")
trap 'rm -rf "$w"' EXIT
tree=$w/volume/usr/local/mavergreen/recaulk
mkdir -p "$tree/bin"
cat > "$tree/bin/recaulk-config" <<'SH'
#!/bin/sh
# platform: host-agnostic
# spec: policy-target-bin-evidence-test.sh -- stand-in for the command's read-only version response.
[ "$#" -eq 1 ] && [ "$1" = --version ] || exit 2
printf '%s\n' 20261201.1
SH
cat > "$tree/bin/recaulk-materialize" <<'SH'
#!/bin/sh
# platform: host-agnostic
# spec: policy-target-bin-evidence-test.sh -- stand-in for the command's banner and version response.
[ "$#" -eq 1 ] && [ "$1" = --version ] || exit 2
printf '%s\n' 'recaulk-materialize 20261201.1'
SH
chmod 755 "$tree/bin/recaulk-config" "$tree/bin/recaulk-materialize"
sh "$here/scripts/stage_product.sh" --stage "$w/volume" --product recaulk --name 'Recaulk fixture' \
  --version 20261201.1 --scripts-out "$w/scripts" > "$w/stage.log" 2>&1
checker=$here/scripts/policy/target-bin-evidence.sh
package() {
  dest=$1
  sh "$here/scripts/build_component_pkg.sh" --root "$w/volume" --identifier dev.mavergreen.recaulk \
    --version 20261201.1 --install-location / --scripts "$w/scripts" --out "$dest" > "$w/build.log" 2>&1
  hash=$(shasum -a 256 < "$dest")
  digest=${hash%% *}
}
package "$w/recaulk.pkg"
sh "$checker" plan "$w/recaulk.pkg" "$digest" "$w/plan"
sh "$here/scripts/policy/format.sh" validate "$w/plan"
awk -F '\t' '$1=="identity" && $2~/^target-bin-recaulk-(config|materialize)-sha256$/ && length($3)==64 {n++} END {exit n!=2}' "$w/plan"
if [ "$(uname -s)" = Linux ];then
  rc=0;sh "$checker" observe "$w/recaulk.pkg" "$digest" "$w/non-native" > "$w/out" 2> "$w/error" || rc=$?
  [ "$rc" -eq 2 ] && [ ! -e "$w/non-native" ] && grep -Fq 'require a native Mavericks runner' "$w/error"
fi
sed '/^end[[:blank:]]/d' "$w/plan" > "$w/receipt"
printf 'identity\truntime-os\tDarwin\nidentity\truntime-os-version\t10.9.5\nidentity\truntime-kernel\t13.4.0\nidentity\truntime-process-arch\tx86_64\nidentity\truntime-hardware-arch\tx86_64\n' >> "$w/receipt"
for name in recaulk-config recaulk-materialize;do
  case "$name" in recaulk-config) line=20261201.1;;*)line='recaulk-materialize 20261201.1';;esac
  log=$(printf '%s\n' "$line" | shasum -a 256)
  printf 'identity\ttarget-bin-%s-exit\t0\nidentity\ttarget-bin-%s-output-sha256\t%s\n' "$name" "$name" "${log%% *}" >> "$w/receipt"
  printf 'result\ttarget-executables\tpass\tbin/%s\tmatched the packaged version\t-\n' "$name" >> "$w/receipt"
done
records=$(awk 'END {print NR-1}' "$w/receipt")
printf 'end\t%s\n' "$records" >> "$w/receipt"
sh "$checker" verify "$w/recaulk.pkg" "$digest" "$w/receipt" "$w/verified"
awk -F '\t' '$1=="result" && $2=="target-executables" && $3=="pass" {n++} END {exit n!=2}' "$w/verified"
awk -F '\t' 'BEGIN{OFS="\t"} $2=="target-bin-recaulk-config-output-sha256" {$3="0123456789abcdef0123456789abcdef0123456789abcdef0123456789abcdef"} {print}' \
  "$w/receipt" > "$w/changed-receipt"
rc=0
sh "$checker" verify "$w/recaulk.pkg" "$digest" "$w/changed-receipt" "$w/not-verified" > "$w/out" 2> "$w/error" || rc=$?
[ "$rc" -eq 2 ] && [ ! -e "$w/not-verified" ] && grep -Fq 'does not match the selected package and command plan' "$w/error"
awk -F '\t' 'BEGIN{OFS="\t"} $2=="target-bin-recaulk-config-exit" {$3=77} $1=="result" && $4=="bin/recaulk-config" {$3="fail"} {print}' \
  "$w/receipt" > "$w/failed-receipt"
rc=0
sh "$checker" verify "$w/recaulk.pkg" "$digest" "$w/failed-receipt" "$w/verified-failure" || rc=$?
[ "$rc" -eq 1 ]
awk -F '\t' '$1=="result" && $2=="target-executables" && $3=="fail" && $4=="bin/recaulk-config" {n++} END {exit n!=1}' "$w/verified-failure"
rc=0
sh "$checker" plan "$w/recaulk.pkg" 0123456789abcdef0123456789abcdef0123456789abcdef0123456789abcdef "$w/not-matching" \
  > "$w/out" 2> "$w/error" || rc=$?
[ "$rc" -eq 2 ] && [ ! -e "$w/not-matching" ] && grep -Fq 'package SHA-256 differs' "$w/error"

cp "$tree/bin/recaulk-config" "$tree/bin/unobserved"
package "$w/extra.pkg"
rc=0
sh "$checker" plan "$w/extra.pkg" "$digest" "$w/not-complete" > "$w/out" 2> "$w/error" || rc=$?
[ "$rc" -eq 2 ] && [ ! -e "$w/not-complete" ] && grep -Fq 'unsupported executable' "$w/error"

rm "$tree/bin/unobserved"
rm "$tree/bin/recaulk-materialize"
ln -s recaulk-config "$tree/bin/recaulk-materialize"
package "$w/linked.pkg"
rc=0
sh "$checker" plan "$w/linked.pkg" "$digest" "$w/not-physical" > "$w/out" 2> "$w/error" || rc=$?
[ "$rc" -eq 2 ] && [ ! -e "$w/not-physical" ] && grep -Fq 'physical executable' "$w/error"
printf 'PASS: policy-target-bin-evidence\n'
