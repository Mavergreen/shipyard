#!/bin/sh
# platform: host-agnostic -- CI and maintainer hosts only: python3, curl and clang22's llvm-cxxfilt; never run on 10.9
#   usage: gen-libcxx-own-exports.sh [LLVM_TAG] > scripts/libcxx-own-exports.txt
#          Prints the names macho-libcxx.sh takes as a sign that an image carries its own libc++: what
#          libc++ itself exports and only its own .cpp files define. From libc++'s darwin ABI lists at
#          LLVM_TAG (default llvmorg-22.1.8, the release clang22 is built from), x86_64 and arm64 alike,
#          it keeps each entry with is_defined True and a type other than I (an I is libc++abi's,
#          re-exported), and drops every template instantiation (its llvm-cxxfilt demangling has a '<':
#          a header emits those into any image that uses them). Sorted bytewise, after a '#' header.
#          Exit 0; 1 if a list cannot be fetched or read; 2 on a usage error.
set -eu
SELF="$(cd "$(dirname "$0")" && pwd)"
[ "$#" -le 1 ] || { echo "usage: gen-libcxx-own-exports.sh [LLVM_TAG]" >&2; exit 2; }
tag="${1:-llvmorg-22.1.8}"
case "$tag" in llvmorg-[0-9]*) ;; *) echo "gen-libcxx-own-exports: '$tag' is not an llvmorg-N.N.N tag" >&2; exit 2 ;; esac
CL="$(sh "$SELF/fetch_clang22.sh" "$SELF/../components/clang22")"
t="$(mktemp -d "${TMPDIR:-/tmp}/libcxx-own.XXXXXX")"; trap 'rm -rf "$t"' EXIT
for a in x86_64 arm64; do
  curl -fsSL "https://raw.githubusercontent.com/llvm/llvm-project/$tag/libcxx/lib/abi/$a-apple-darwin.libcxxabi.v1.stable.exceptions.nonew.abilist" -o "$t/$a" \
    || { echo "gen-libcxx-own-exports: cannot fetch $a's ABI list at $tag" >&2; exit 1; }
done
python3 -I - "$t/x86_64" "$t/arm64" > "$t/own" <<'PY' || { echo "gen-libcxx-own-exports: cannot read the ABI lists" >&2; exit 1; }
import ast, sys
names = set()
for f in sys.argv[1:]:
    for line in open(f):
        line = line.strip()
        if not line:
            continue
        d = ast.literal_eval(line)
        if d['is_defined'] and d['type'] != 'I':
            names.add(d['name'])
for n in sorted(names):
    print(n)
PY
sed 's/^_//' "$t/own" | "$CL/bin/llvm-cxxfilt" > "$t/dem"
[ "$(wc -l < "$t/own")" -eq "$(wc -l < "$t/dem")" ] || { echo "gen-libcxx-own-exports: llvm-cxxfilt changed the line count" >&2; exit 1; }
printf '# libc++ own exports, %s: libcxx/lib/abi/{x86_64,arm64}-apple-darwin.libcxxabi.v1.stable.exceptions.nonew.abilist,\n' "$tag"
printf "# is_defined True and type other than I, less every name whose llvm-cxxfilt demangling has a '<'.\n"
printf '# Regenerate with: sh scripts/gen-libcxx-own-exports.sh %s > scripts/libcxx-own-exports.txt\n' "$tag"
paste "$t/own" "$t/dem" | awk -F '\t' 'index($2, "<") == 0 { print $1 }' | LC_ALL=C sort -u
