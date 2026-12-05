# platform: host-agnostic
# spec: tests/fetch-host-libcxx-test.sh -- bind the host libraries to the exact LLVM source and compiler version.

host_libcxx_source_pin() {
  LC_ALL=C awk '
    NR==1 && NF==2 && $1~/^[0-9]+[.][0-9]+[.][0-9]+$/ &&
        length($2)==64 && $2~/^[[:xdigit:]]+$/ {print $1, tolower($2); valid=1}
    END{exit !(valid && NR==1)}
  ' "$1"
}

host_libcxx_compiler_version() (
  banner=$("$1" --no-default-config --version) || exit 1
  printf '%s\n' "$banner" | LC_ALL=C awk '
    NR==1 {
      for(i=1;i<NF;i++) {
        if($i=="version" && $(i+1)~/^[0-9]+[.][0-9]+[.][0-9]+$/) {print $(i+1); valid=1; break}
      }
    }
    END{exit !valid}
  '
)

host_libcxx_complete() {
  [ -s "$1/lib/libc++.a" ] &&
    [ -s "$1/lib/libc++abi.a" ] &&
    [ -s "$1/include/c++/v1/__config_site" ]
}

host_libcxx_cache_matches() {
  [ -d "$1" ] && [ ! -L "$1" ] &&
    host_libcxx_complete "$1" &&
    [ -f "$1/.shipyard-llvm-project" ] && [ ! -L "$1/.shipyard-llvm-project" ] &&
    [ "$(cat "$1/.shipyard-llvm-project")" = "$2" ]
}
