# platform: host-agnostic
# spec: tests/policy-toolchain-fat-driver-test.sh -- read the configured literal LLVM Targets.def entries.
shipyard_llvm_targets() (
  file=$1
  [ -f "$file" ] && [ ! -L "$file" ] &&
    [ "$(CDPATH='' cd "${file%/*}" && pwd -P)" = "${file%/*}" ] || exit 1
  entries=$(awk '
    /^LLVM_TARGET[[:space:]]*\(/ {
      if($0!~/^LLVM_TARGET\([A-Za-z][A-Za-z_0-9]*\)[[:space:]]*$/){bad=1;next}
      name=$0;sub(/^LLVM_TARGET\(/,"",name);sub(/\)[[:space:]]*$/,"",name)
      if(seen[name]++)bad=1
      print name;n++
    }
    END{exit bad || !n ? 1 : 0}
  ' "$file") || exit 1
  printf '%s\n' "$entries" | LC_ALL=C sort
)
