#!/bin/sh
# platform: host-agnostic
# spec: tests/policy-code-digest-test.sh and tests/policy-remote-test.sh -- bind actual regular implementation/data bytes and shared predicate dependencies.
set -eu
LC_ALL=C;export LC_ALL
[ $# = 0 ] || exit 2
SELF=$(CDPATH='' cd "$(dirname "$0")" && pwd)
w=$(mktemp -d "${TMPDIR:-/tmp}/policy-code.XXXXXX");trap 'rm -rf "$w"' EXIT
# spec: tests/policy-code-digest-test.sh -- content identity of this implementation and its actual shared predicate dependencies.
(cd "$SELF" && find . ! -type d ! -type f -print) > "$w/special" || exit 2
[ ! -s "$w/special" ] || { echo 'policy-code: implementation must contain regular files and directories' >&2;exit 2; }
(cd "$SELF" && find . -type f \( -name '*.sh' -o -name '*.awk' -o -name '*.tsv' -o -name '*.cmake' -o -name '*.h' -o -name '*.go' -o -name '*.py' \) -print) > "$w/found" || exit 2
LC_ALL=C sort "$w/found" > "$w/files" || exit 2
printf '../repo-topics.sh\n../required-checks.sh\n../required-gate.sh\n../lib/vendored.sh\n../lib/vendored-filter.awk\n../lib/mach-interface.sh\n../lib/mach-nm.sh\n../mavericks_fetch.sh\n../deviations.sh\n../product-name.sh\n../lib/product-registry.awk\n../host-tools.awk\n../deviation-reason.sh\n../check-comments.sh\n../check-shell-portability.sh\n../same-tree-green.sh\n../renovate-link.py\n' >> "$w/files"
# spec: tests/policy-code-digest-test.sh -- bind the canonical preset when this runtime includes it.
if [ -e "$SELF/../../default.json" ] || [ -L "$SELF/../../default.json" ];then
 printf '%s\n' '../../default.json' >> "$w/files"
fi
# spec: tests/policy-code-digest-test.sh -- external dependencies obey the same regular-file boundary as the policy tree.
while IFS= read -r file;do
 [ -f "$SELF/$file" ] && [ ! -L "$SELF/$file" ] || { echo 'policy-code: dependency must be a regular file' >&2;exit 2; }
done < "$w/files"
# spec: tests/policy-remote-test.sh -- hash in one process while preserving literal argv and location-independent paths.
(cd "$SELF";set --;while IFS= read -r file;do set -- "$@" "$file";done < "$w/files";shasum -a 256 "$@") > "$w/code" || exit 2
[ "$(awk 'END{print NR}' "$w/files")" = "$(awk 'END{print NR}' "$w/code")" ] || exit 2
shasum -a 256 < "$w/code" > "$w/hash";read -r digest rest < "$w/hash"
[ "${#digest}" = 64 ] || exit 2
printf '%s\n' "$digest"
