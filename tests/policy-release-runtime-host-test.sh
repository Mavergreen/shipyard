#!/bin/sh
# platform: host-agnostic
# spec: scripts/test-plan.sh -- preserve portable observations on other hosts and defer an Intel release executable to Mavericks.
set -eu
here=$(CDPATH='' cd "$(dirname "$0")/.." && pwd -P)
. "$here/tests/lib/policy_fixture.sh"
w=$(mktemp -d "${TMPDIR:-/tmp}/release-runtime-host.XXXXXX")
trap 'rm -rf "$w"' EXIT
r=$w/product
policy_fixture "$r"
mkdir "$r/tests" "$w/bin" "$w/dist"
printf '#!/bin/sh\n# platform: host-agnostic\nexit 0\n' > "$r/tests/static.sh"
printf '#!/bin/sh\n# platform: host-agnostic\nexit 99\n' > "$r/tests/target.sh"
printf 'program\tprogram\twidget-{version}\tx86_64\n' > "$r/release-artifacts.tsv"
printf 'target\tDarwin/x86_64\t10.9\n' > "$r/test-target.tsv"
printf 'static\tportable static proof\tportable-files\tfixture:INGREDIENTS.md\ttests/static.sh\t-\n' > "$r/test-plan.tsv"
printf 'target\tshipped program runs\tartifact,native-target\tartifact:program\ttests/target.sh\t-\n' >> "$r/test-plan.tsv"
git -C "$r" add --all
sh "$here/scripts/policy/snapshot.sh" --root "$r" --out "$w/source"
cat > "$w/bin/uname" <<'UNAME'
#!/bin/sh
case "$1" in -s)echo Darwin;;-m)echo x86_64;;-r)echo 23.6.0;;*)exit 2;;esac
UNAME
printf '#!/bin/sh\necho 14.6.0\n' > "$w/bin/sw_vers"
chmod 755 "$w/bin/uname" "$w/bin/sw_vers"
host_contract=$here/scripts/policy/mavericks-runtime-host.sh
sh "$host_contract" Darwin 10.9.5 13.4.0 x86_64 x86_64
for rejected in 'Darwin 14.6.0 23.6.0 x86_64 x86_64' 'Darwin 10.9.5 23.6.0 x86_64 x86_64' \
 'Darwin 10.9.5 13.4.0 x86_64 arm64' 'Linux 10.9.5 13.4.0 x86_64 x86_64';do
 if sh "$host_contract" $rejected;then echo "FAIL: wrong release host passed: $rejected";exit 1;fi
done
rc=0
PATH="$w/bin:$PATH" sh "$here/scripts/test-plan.sh" --root "$r" --snapshot "$w/source" --tier runtime --host Darwin/x86_64 --out "$w/modern" || rc=$?
[ "$rc" = 0 ] || { echo "FAIL: modern host should retain the static plan (exit $rc)";cat "$w/modern";exit 1; }
awk -F '\t' '
 $1=="observation" && $2=="static" && $3=="selected" {static++}
 $1=="observation" && $2=="target" && $3=="deferred" && $13~/Mavericks/ {deferred++}
 END {exit (static!=1 || deferred!=1)}
' "$w/modern"
printf 'PASS: policy-release-runtime-host\n'
