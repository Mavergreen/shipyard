#!/bin/sh
# platform: host-agnostic
# spec: scripts/policy/explain/host-guard-explicit.md -- checkout evidence uses the shared guard marker and lexical command position.
set -eu
here=$(CDPATH='' cd "$(dirname "$0")/.." && pwd -P)
. "$here/tests/lib/policy_fixture.sh"
w=$(mktemp -d "${TMPDIR:-/tmp}/policy-host-guard.XXXXXX");trap 'rm -rf "$w"' EXIT
r=$w/product
policy_fixture "$r"
mkdir -p "$r/test helpers"
script=$r/test\ helpers/host-check.sh
cat > "$w/marked" <<'SCRIPT'
#!/bin/sh
# platform: host-agnostic
if [ "$(uname -s)" = Darwin ];then
  # platform: guarded macOS-only call -- the uname condition selects Darwin
  pkgutil --pkgs
fi
printf '%s\n' 'pkgutil here is illustrative prose'
SCRIPT
check() {
 label=$1;want=$2;verdict=$3;subject=$4;status=0
 git -C "$r" add -A
 if [ "$label" = guarded ];then
  sh "$here/scripts/policy-check.sh" --root "$r" --kind product --format records > "$w/$label.report" 2> "$w/$label.log" || status=$?
 else
  sh "$here/scripts/policy/snapshot.sh" --root "$r" --out "$w/$label.snapshot"
  sh "$here/scripts/policy/rules/host-guard.sh" host-guard-explicit --root "$r" --snapshot "$w/$label.snapshot" > "$w/$label.report"
  sh "$here/scripts/policy/format.sh" validate "$w/$label.report"
  status=$(awk -F '\t' '$1=="result" && $3=="blocked" {blocked=1} $1=="result" && $3=="fail" {failed=1} END{print blocked?2:failed?1:0}' "$w/$label.report")
 fi
 if [ "$status" != "$want" ] ||
    ! awk -F '\t' -v status="$verdict" -v subject="$subject" '$1=="result" && $2=="host-guard-explicit" && $3==status && $4==subject {found++} END{exit found!=1}' "$w/$label.report";then
  echo "FAIL: $label returned $status, expected $want and $verdict"
  awk -F '\t' '$2=="host-guard-explicit" || $3~/^(fail|blocked)$/' "$w/$label.report"
  exit 1
 fi
}
cp "$w/marked" "$script"
check guarded 0 pass .
sed '/# platform: guarded macOS-only call/d' "$w/marked" > "$script"
check no-marker 1 fail 'test helpers/host-check.sh:4'
awk '{print} /guarded macOS-only call/ {print ""}' "$w/marked" > "$script"
check blank-line 1 fail 'test helpers/host-check.sh:6'
awk '{print} /pkgutil --pkgs/ {print "  codesign -v artifact"}' "$w/marked" > "$script"
check next-line 1 fail 'test helpers/host-check.sh:6'
sed 's/ -- the uname condition selects Darwin//' "$w/marked" > "$script"
check unnamed-guard 1 fail 'test helpers/host-check.sh:5'
sed 's/^# platform: host-agnostic/# platform: macOS-only -- needs the installed OS registry/' "$w/marked" > "$script"
check mac-only 0 not-applicable .
printf '#!/bin/sh\n# platform: host-agnostic\ncommand /usr/sbin/pkgutil --pkgs\n' > "$r/with-shebang"
chmod +x "$r/with-shebang"
check executable-shebang 1 fail 'with-shebang:3'
printf 'PASS: policy-host-guard\n'
