#!/bin/sh
# platform: host-agnostic -- inventory is portable; the two version observations require native Mavericks.
# spec: tests/policy-target-bin-evidence-test.sh -- bind the complete supported package bin inventory before observing either command.
set -eu
LC_ALL=C;export LC_ALL
here=$(CDPATH='' cd "$(dirname "$0")" && pwd -P)
blocked() { printf 'target-bin-evidence: %s\n' "$1" >&2;exit 2; }
usage() { blocked 'usage: target-bin-evidence.sh plan|observe PACKAGE EXPECTED_SHA256 OUTPUT, or verify PACKAGE EXPECTED_SHA256 RECEIPT OUTPUT'; }
mode=${1:-};receipt=
case "$mode:$#" in
  plan:4|observe:4)out=$4;;
  verify:5)receipt=$4;out=$5;;
  *)usage;;
esac
package=$2;expected=$3
[ -f "$package" ] && [ ! -L "$package" ] && [ -n "$out" ] && [ ! -e "$out" ] && [ ! -L "$out" ] ||
  blocked 'select a regular package and a new report path'
case "$expected" in ''|*[!0-9a-f]*)blocked 'invalid package SHA-256';;esac
[ "${#expected}" -eq 64 ] || blocked 'invalid package SHA-256'
parent=$(CDPATH='' cd "$(dirname "$out")" && pwd -P) || blocked 'cannot locate the report directory'
out=$parent/$(basename "$out")
w=$(mktemp -d "${TMPDIR:-/tmp}/target-bin-evidence.XXXXXX")
pending=
trap 'rm -rf "$w"; [ -z "$pending" ] || rm -f "$pending"' EXIT
digest() { hash=$(shasum -a 256 < "$1") || return 2;printf '%s\n' "${hash%% *}"; }
version_line() {
  case "$1" in
    recaulk-config) printf '%s\n' "$version";;
    recaulk-materialize) printf 'recaulk-materialize %s\n' "$version";;
  esac
}
cat < "$package" > "$w/package.pkg" || blocked 'cannot freeze the selected package'
sha=$(digest "$w/package.pkg") || blocked 'cannot measure package SHA-256'
[ "$sha" = "$expected" ] || blocked 'package SHA-256 differs from the selected value'
scope=usr/local/mavergreen/recaulk
sh "$here/../pkg_read.sh" manifest "$w/package.pkg" "$w/manifest" &&
  sh "$here/../pkg_read.sh" volume "$w/package.pkg" "$w/volume" >/dev/null ||
  blocked 'cannot read the package manifest and payload'
tree=$w/volume/$scope
. "$here/../lib/standalone-tree.sh"
shipyard_standalone_real_parents "$w/volume" "$scope/bin/entry" &&
  [ -f "$tree/mavergreen.plist" ] && [ ! -L "$tree/mavergreen.plist" ] &&
  cmp -s "$tree/mavergreen.plist" "$w/manifest" &&
  [ -d "$tree/bin" ] || blocked 'the package must install its manifest and bin tree at the registered Recaulk path'
stevedore=$(sh "$here/../fetch_stevedore.sh") || blocked 'cannot locate the package manifest reader'
product=$("$stevedore" plist get "$w/manifest" product) &&
  identifier=$("$stevedore" plist get "$w/manifest" identifier) &&
  version=$("$stevedore" plist get "$w/manifest" version) ||
  blocked 'cannot read the product identity and version'
[ "$product:$identifier" = recaulk:dev.mavergreen.recaulk ] || blocked 'only the registered Recaulk package has observed version arguments'
case "$version" in ''|*[!0-9A-Za-z.+-]*)blocked 'invalid package manifest version';;esac
for entry in "$tree/bin"/* "$tree/bin"/.[!.]* "$tree/bin"/..?*;do
  [ -e "$entry" ] || [ -L "$entry" ] || continue
  case "${entry##*/}" in
    recaulk-config|recaulk-materialize) ;;
    *) if [ -x "$entry" ] || [ -L "$entry" ];then blocked "unsupported executable in the Recaulk package: ${entry##*/}";fi;;
  esac
done
printf 'schema\tshipyard-policy/v1\nidentity\tpackage-sha256\t%s\nidentity\tproduct\t%s\nidentity\tproduct-version\t%s\n' \
  "$sha" "$product" "$version" > "$w/report"
printf '%s\n' --version > "$w/arguments"
arguments_sha=$(digest "$w/arguments") || blocked 'cannot digest the selected arguments'
for name in recaulk-config recaulk-materialize;do
  command_path=$tree/bin/$name
  [ -f "$command_path" ] && [ ! -L "$command_path" ] && [ -x "$command_path" ] ||
    blocked "select a physical executable for bin/$name"
  command_sha=$(digest "$command_path") || blocked "cannot measure bin/$name"
  printf '%s\n' "$command_sha" > "$w/$name.sha"
  version_line "$name" > "$w/$name.expected"
  printf 'identity\ttarget-bin-%s-sha256\t%s\nidentity\ttarget-bin-%s-arguments-sha256\t%s\n' \
    "$name" "$command_sha" "$name" "$arguments_sha" >> "$w/report"
done
status=0
if [ "$mode" = observe ];then
  actual_os=$(uname -s) && kernel=$(uname -r) && process=$(uname -m) || blocked 'cannot identify the execution host'
  case "$actual_os" in Darwin);;*)blocked 'version observations require a native Mavericks runner';;esac
  # platform: guarded macOS-only call -- attest the actual Darwin version and hardware.
  system_version=$(/usr/bin/sw_vers -productVersion) || blocked 'cannot measure the Darwin version'
  hardware=$(unset MAVERGREEN_HOST_ARCH MAVERGREEN_SYSCTL; . "$here/../lib/host-arch.sh"; mavergreen_host_arch) ||
    blocked 'cannot measure the native hardware architecture'
  sh "$here/mavericks-runtime-host.sh" "$actual_os" "$system_version" "$kernel" "$process" "$hardware" ||
    blocked 'version observations require a native Mavericks runner'
  printf 'identity\truntime-os\t%s\nidentity\truntime-os-version\t%s\nidentity\truntime-kernel\t%s\nidentity\truntime-process-arch\t%s\nidentity\truntime-hardware-arch\t%s\n' \
    "$actual_os" "$system_version" "$kernel" "$process" "$hardware" >> "$w/report"
  mkdir "$w/tmp"
  for name in recaulk-config recaulk-materialize;do
    command_path=$tree/bin/$name
    [ "$(digest "$command_path")" = "$(cat "$w/$name.sha")" ] || blocked "bin/$name changed before execution"
    rc=0
    env -i PATH=/usr/bin:/bin LC_ALL=C TMPDIR="$w/tmp/" "$command_path" --version </dev/null > "$w/log" 2>&1 || rc=$?
    [ "$(digest "$command_path")" = "$(cat "$w/$name.sha")" ] || blocked "bin/$name changed during execution"
    output_sha=$(digest "$w/log") || blocked "cannot digest bin/$name output"
    printf 'identity\ttarget-bin-%s-exit\t%s\nidentity\ttarget-bin-%s-output-sha256\t%s\n'       "$name" "$rc" "$name" "$output_sha" >> "$w/report"
    if [ "$rc" -eq 0 ] && cmp -s "$w/$name.expected" "$w/log";then
      printf 'result\ttarget-executables\tpass\tbin/%s\tmatched the packaged version\t-\n' "$name" >> "$w/report"
    else
      printf 'result\ttarget-executables\tfail\tbin/%s\tincorrect version output or nonzero process exit\tfix the shipped executable\n' "$name" >> "$w/report"
      status=1
    fi
  done
elif [ "$mode" = verify ];then
  [ -f "$receipt" ] && [ ! -L "$receipt" ] || blocked 'select an independent caller-trusted observation receipt'
  cat < "$receipt" > "$w/receipt" && sh "$here/format.sh" validate "$w/receipt" ||
    blocked 'the supplied observation receipt is incomplete'
  config_log=$(digest "$w/recaulk-config.expected") && materialize_log=$(digest "$w/recaulk-materialize.expected") ||
    blocked 'cannot digest the expected command output'
  LC_ALL=C awk -F '\t' -v config_log="$config_log" -v materialize_log="$materialize_log" \
    -f "$here/target-bin-receipt.awk" "$w/report" "$w/receipt" > "$w/host" || status=$?
  [ "$status" -lt 2 ] || blocked 'the observation receipt does not match the selected package and command plan'
  IFS="$(printf '\t')" read -r actual_os system_version kernel process hardware < "$w/host" || exit 2
  sh "$here/mavericks-runtime-host.sh" "$actual_os" "$system_version" "$kernel" "$process" "$hardware" ||
    blocked 'the receipt does not declare native Mavericks execution'
  cmp -s "$receipt" "$w/receipt" || blocked 'the supplied receipt changed during verification'
  sed '/^end[[:blank:]]/d' "$w/receipt" > "$w/report"
  printf 'identity\truntime-evidence-trust\tcaller-trusted-shared-runner\n' >> "$w/report"
fi
cmp -s "$package" "$w/package.pkg" || blocked 'the package changed during inspection'
records=$(awk 'END {print NR-1}' "$w/report")
printf 'end\t%s\n' "$records" >> "$w/report"
sh "$here/format.sh" validate "$w/report"
pending=$(mktemp "$out.pending.XXXXXX")
cp "$w/report" "$pending"
ln "$pending" "$out"
exit "$status"
