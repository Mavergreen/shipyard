#!/bin/sh
# platform: host-agnostic -- GNU tar on Linux, bsdtar on macOS; 10.9's bsdtar 2.8 cannot record 0:0
#   usage: stage_host_archive.sh TREE SHORT VERSION OS ARCH OUT.tar.gz
#          The host archive of a product's tree for OS-ARCH. OUT is named SHORT-VERSION-OS-ARCH.tar.gz
#          (scripts/lib/host-archive.sh's shipyard_host_archive_name: VERSION without a leading v, OS linux,
#          freebsd, netbsd or openbsd, ARCH x86_64, arm64 or riscv64) and holds TREE, the product prefix's
#          contents with its mavergreen.plist, as opt/mavergreen/SHORT/, where install-products.sh and
#          fetch_product_tar.sh look. Every program (an ELF executable or shared object under bin/ or
#          libexec/, or any .so) must be built for OS-ARCH, and there must be one; a Mach-O is target payload
#          and is left to conformance. Entries are sorted, owned by 0:0, stamped at source-date-epoch.sh's
#          time, and gzipped without a name or time, so one tree gives the same bytes every run. Exit 1 when
#          TREE is missing, holds an AppleDouble file (._*), or its programs do not fit; 2 on a usage or
#          naming error.
# spec: claude-plugins/mavergreen/skills/mavergreen-conventions/SKILL.md "Host archives"
set -eu
SELF="$(cd "$(dirname "$0")" && pwd)"
. "$SELF/lib/host-archive.sh"
usage='usage: stage_host_archive.sh TREE SHORT VERSION OS ARCH OUT.tar.gz'
[ $# -eq 6 ] || { echo "$usage" >&2; exit 2; }
TREE="${1%/}" P="$2" V="$3" OS="$4" ARCH="$5" OUT="$6"
if ! want="$(shipyard_host_archive_name "$P" "$V" "$OS" "$ARCH" 2>&1)"; then
  printf '%s\n' "$want" | sed 's/^host-archive: /stage_host_archive: /' >&2; exit 2
fi
[ "${OUT##*/}" = "$want" ] || { echo "stage_host_archive: $OUT must be named $want" >&2; exit 2; }
[ -d "$TREE" ] || { echo "stage_host_archive: no tree at $TREE to archive" >&2; exit 1; }
ad="$(cd "$TREE" && find . -name '._*' | LC_ALL=C sort | head -1)"
[ -z "$ad" ] || { echo "stage_host_archive: an AppleDouble file, $TREE/${ad#./}: a host tree holds none" >&2; exit 1; }
EPOCH="$(sh "$SELF/source-date-epoch.sh")"
stamp="$(date -u -d "@$EPOCH" +%Y%m%d%H%M.%S 2>/dev/null || date -u -r "$EPOCH" +%Y%m%d%H%M.%S)"

work="$(mktemp -d "${TMPDIR:-/tmp}/stage-host-archive.XXXXXX")"   # template: 10.9 BSD mktemp requires one
trap 'rm -rf "$work"' EXIT
(cd "$TREE" && find . -type f | sed 's|^\./||' | LC_ALL=C sort) > "$work/files" || exit 1
n=0; : > "$work/bad"
while IFS= read -r f; do
  rc=0; h="$(shipyard_host_archive_elf "$TREE/$f")" || rc=$?
  case "$rc" in 0) ;; 1) continue ;; *) echo "stage_host_archive: cannot read the ELF header of $TREE/$f" >&2; exit 1 ;; esac
  set -- $h
  shipyard_host_archive_program "$f" "$3" || continue
  n=$((n + 1))
  shipyard_host_archive_program_finding "$OS" "$ARCH" "$f" "$1" "$2" "$4" >> "$work/bad"
done < "$work/files"
[ ! -s "$work/bad" ] || { sed 's/^/stage_host_archive: /' "$work/bad" >&2; exit 1; }
[ "$n" -gt 0 ] || { echo "stage_host_archive: $TREE holds no $OS-$ARCH program: no ELF executable or shared object under bin/ or libexec/, nor a .so" >&2; exit 1; }

mkdir -p "$work/root/opt/mavergreen"
cp -pRP "$TREE" "$work/root/opt/mavergreen/$P"
find "$work/root/opt/mavergreen/$P" -name .DS_Store -exec rm -rf {} + 2>/dev/null || :
(cd "$work/root" && find opt -exec env TZ=UTC0 touch -h -t "$stamp" {} +) || exit 1
(cd "$work/root" && find opt | LC_ALL=C sort) > "$work/list" || exit 1
mkdir -p "$(dirname "$OUT")"
if tar --version 2>/dev/null | head -1 | grep -q 'GNU tar'; then
  set -- --format=gnu --owner=0 --group=0 --numeric-owner --mtime="@$EPOCH"
else
  set -- --uid 0 --gid 0 --uname root --gname root --no-mac-metadata
  if ! (cd "$work/root" && COPYFILE_DISABLE=1 tar -c -f /dev/null --no-recursion "$@" opt) 2>/dev/null; then
    echo "stage_host_archive: this tar ($(tar --version 2>&1 | head -1)) cannot record 0:0 or omit Mac metadata; the archive keeps this machine's owner" >&2
    set --
  fi
fi
(cd "$work/root" && COPYFILE_DISABLE=1 tar -c -f "$work/out.tar" --no-recursion "$@" -T "$work/list") || exit 1
gzip -n -9 "$work/out.tar"
mv "$work/out.tar.gz" "$OUT"
echo "stage_host_archive: built $OUT"
