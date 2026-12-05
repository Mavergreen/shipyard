#!/bin/sh
# platform: host-agnostic -- reads trusted observations and physical files without altering an installed product.
# spec: tests/policy-slim-revisit-test.sh -- evaluate target declarations and the canonical paths reported by dyld.
set -eu
LC_ALL=C;export LC_ALL
here=$(CDPATH='' cd "$(dirname "$0")" && pwd -P)
if [ "${1:-}" = --provider ]; then
  shift
  exec sh "$here/slim-provider-revisit.sh" "$@"
fi
. "$here/../lib/llvm-targets.sh"
blocked() { printf 'slim-revisit: %s\n' "$1" >&2;exit 2; }
digest() { hash=$(shasum -a 256 < "$1") || return 2;printf '%s\n' "${hash%% *}"; }
[ "$#" = 6 ] || blocked 'usage: slim-revisit.sh X86_64_STAGE ARM64_STAGE INSTALL_ROOT LIBRARY_NAME HOST_DYLD_LOG TARGET_DYLD_LOG'
x86=$(CDPATH='' cd "$1" && pwd -P) || blocked 'cannot resolve the x86_64 stage'
arm=$(CDPATH='' cd "$2" && pwd -P) || blocked 'cannot resolve the arm64 stage'
[ "$x86" != "$arm" ] || blocked 'select two distinct LLVM build stages'
root=$(CDPATH='' cd "$3" && pwd -P) || blocked 'cannot resolve the managed installation root'
[ "$root" != / ] || blocked 'select the managed install directory'
library=$4;host_log=$5;target_log=$6
case "$library" in ''|.*|*[!A-Za-z0-9._+-]*)blocked 'select one library basename';;esac
[ -f "$host_log" ] && [ ! -L "$host_log" ] && [ -f "$target_log" ] && [ ! -L "$target_log" ] ||
  blocked 'select two regular caller-trusted dyld observations'
w=$(mktemp -d "${TMPDIR:-/tmp}/slim-revisit.XXXXXX")
trap 'rm -rf "$w"' EXIT
target_file=include/llvm/Config/Targets.def
shipyard_llvm_targets "$x86/$target_file" > "$w/x86.targets" || blocked 'cannot read the x86_64 build target declaration'
shipyard_llvm_targets "$arm/$target_file" > "$w/arm.targets" || blocked 'cannot read the arm64 build target declaration'
divergence=not-observed
cmp -s "$w/x86.targets" "$w/arm.targets" || divergence=triggered

cp "$host_log" "$w/host.log" && cp "$target_log" "$w/target.log" || blocked 'cannot read the supplied dyld observations'
loaded_path() (
  awk -v basename="$library" '
    BEGIN{prefix="dyld: loaded: ";suffix="/" basename}
    index($0,prefix)==1 && substr($0,length($0)-length(suffix)+1)==suffix {print substr($0,length(prefix)+1)}
  ' "$1" > "$w/loaded"
  found=
  while IFS= read -r path;do
    case "$path" in "$root/"*) ;; *)exit 2;; esac
    directory=$(CDPATH='' cd "${path%/*}" && pwd -P) || exit 2
    case "$directory/" in "$root/"*) ;; *)exit 2;; esac
    physical=$directory/$library
    [ -f "$physical" ] && [ ! -L "$physical" ] || exit 2
    [ -z "$found" ] || [ "$found" = "$physical" ] || exit 2
    found=$physical
  done < "$w/loaded"
  [ -n "$found" ] && printf '%s\n' "$found"
)
host=$(loaded_path "$w/host.log") || blocked 'cannot identify one managed host library path'
target=$(loaded_path "$w/target.log") || blocked 'cannot identify one managed target library path'
overlap=not-observed
[ "$host" != "$target" ] || overlap=triggered
{
  printf 'schema\tshipyard-policy/v1\nidentity\texecution-authority\tnone\n'
  printf 'identity\tdivergent-target-sets\t%s\nidentity\tshared-host-target-path\t%s\n' "$divergence" "$overlap"
  for arch in x86 arm;do
    targets=$(paste -s -d , "$w/$arch.targets") || blocked 'cannot assemble the target names'
    printf 'identity\t%s-llvm-targets\t%s\n' "$arch" "$targets"
  done
  for role in host target;do
    case "$role" in host)path=$host;;target)path=$target;;esac
    encoded=$(printf '%s' "${path#"$root/"}" | sh "$here/format.sh" encode) || blocked 'cannot encode the loaded library path'
    sha=$(digest "$path") || blocked 'cannot hash the loaded library'
    log_sha=$(digest "$w/$role.log") || blocked 'cannot hash the supplied dyld report'
    printf 'identity\t%s-library-path\t%s\nidentity\t%s-library-sha256\t%s\nidentity\t%s-dyld-sha256\t%s\n' \
      "$role" "$encoded" "$role" "$sha" "$role" "$log_sha"
  done
  printf 'deferred\tmacos-runner-economics\tcompare current provider terms with the accepted build baseline\n'
  printf 'deferred\trelease-package-storage\tmeasure the complete merged release package against the provider limit\n'
} > "$w/report"
printf 'end\t%s\n' "$(awk 'END{print NR-1}' "$w/report")" >> "$w/report"
sh "$here/format.sh" validate "$w/report" || blocked 'cannot validate the trigger report'
cat "$w/report"
