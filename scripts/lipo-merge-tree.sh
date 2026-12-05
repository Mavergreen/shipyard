#!/bin/sh
# platform: host-agnostic
#   usage: lipo-merge-tree.sh --a DIR --b DIR (--out NEW_DIR | --verify DIR) [--allow-differ RELPATH]... [--require-archs "ARCH ..."]
#          Merges two single-arch builds of the same thing into one universal tree -- shipyard's CMake
#          (x86_64/10.9 + arm64/11.0) and its updater app. Identical files are copied; files Mach-O in
#          both that differ are lipo -create'd; a non-Mach-O difference is refused unless declared
#          with --allow-differ, in which case A's copy wins; a file in only one tree is refused.
#          Anything else differing means these are not two slices of one build. --require-archs takes
#          a space-separated architecture list every regular Mach-O file in the output must carry; a
#          file lacking one is refused. A failed creation removes its incomplete OUT.
#          Every created Mach-O is read back to check that it preserved its original slices exactly.
#          --verify checks the existing tree's paths, links, copied data and Mach-O slices in place.
# platform: a slice's minimum OS is per-arch -- arm64 has no 10.9 -- so the two slices are two
#           builds, and this is where they become one.
set -eu
. "$(cd "$(dirname "$0")" && pwd)/lib/mach-nm.sh"
LIPO="$(shipyard_mach_tool lipo)"
A=""; B=""; OUT=""; CANDIDATE=""; ALLOW=""; ARCHS=""
while [ $# -gt 0 ]; do
  case "$1" in
    --a) A="${2%/}"; shift 2;;
    --b) B="${2%/}"; shift 2;;
    --out) OUT="${2%/}"; shift 2;;
    --verify) CANDIDATE="${2%/}"; shift 2;;
    --allow-differ) ALLOW="$ALLOW
$2"; shift 2;;
    --require-archs) ARCHS="$2"; shift 2;;
    *) echo "lipo-merge-tree: unknown option $1" >&2; exit 2;;
  esac
done
[ -d "$A" ] && [ -d "$B" ] || { echo "lipo-merge-tree: need --a DIR and --b DIR" >&2; exit 2; }
tmpdir=${TMPDIR:-/tmp}
if [ -n "$CANDIDATE" ];then
  [ -z "$OUT" ] || { echo 'lipo-merge-tree: choose either --out or --verify' >&2;exit 2; }
  tmpdir=$(CDPATH='' cd "$tmpdir" && pwd -P) || exit 2
  for input in "$A" "$B" "$CANDIDATE";do
    [ -d "$input" ] && [ ! -L "$input" ] || { echo "lipo-merge-tree: expected a physical tree at $input" >&2;exit 2; }
    root=$(CDPATH='' cd "$input" && pwd -P) || exit 2
    case "$tmpdir/" in "${root%/}/"*)echo 'lipo-merge-tree: temp directory overlaps a verified tree' >&2;exit 2;;esac
  done
  OUT=$CANDIDATE
else
  [ -n "$OUT" ] || { echo 'lipo-merge-tree: need --out NEW_DIR or --verify DIR' >&2;exit 2; }
  [ ! -e "$OUT" ] && [ ! -L "$OUT" ] || { echo "lipo-merge-tree: $OUT already exists" >&2; exit 2; }
fi
work="$(mktemp -d "$tmpdir/lipo-merge-tree.XXXXXX")"
if [ -n "$CANDIDATE" ];then trap 'rm -rf "$work"' EXIT;else trap 'rm -rf "$work" "$OUT"' EXIT;fi

is_macho() { "$LIPO" -info "$1" >/dev/null 2>&1; }
allowed() { printf '%s\n' "$ALLOW" | grep -Fqx -- "$1"; }
# platform: lipo -info includes the PATH ("Non-fat file: path/to/bin/tool is architecture: x86_64",
#           "Architectures in the fat file: path/to/bin/tool are: i386 x86_64"), so match exact
#           space-delimited tokens from the arch list after the last ": " and never the file path.
has_arch() {
  archs="$("$LIPO" -info "$1" 2>/dev/null | sed 's/.*: //')"
  case " $archs " in *" $2 "*) return 0;; esac; return 1
}

# spec: tests/policy-lipo-slice-verification-test.sh -- require the exact input arch union and compare its preserved slice bytes.
slice_info() {
  info=$("$LIPO" -info "$1") || return 1
  case "$info" in
    'Non-fat file: '*': '*)printf 'thin\n';;
    'Architectures in the fat file: '*': '*)printf 'fat\n';;
    *)return 1;;
  esac
  printf '%s\n' "${info##*: }" | LC_ALL=C awk '
    NF==0 {bad=1}
    {for(i=1;i<=NF;i++) {
      if($i!~/^[A-Za-z0-9_]+$/ || seen[$i]++)bad=1
      print $i
    }}
    END {exit bad ? 1 : 0}
  '
}
verify_created_slices() (
  slice_a=$1;slice_b=$2;slice_out=$3;subject=$4
  if [ ! -f "$slice_out" ] || [ -L "$slice_out" ] ||
     ! slice_info "$slice_a" > "$work/arches-a" ||
     ! slice_info "$slice_b" > "$work/arches-b" ||
     ! slice_info "$slice_out" > "$work/arches-out";then
    printf 'lipo-merge-tree: cannot read the architectures for %s\n' "$subject" >&2
    exit 1
  fi
  awk 'FNR>1' "$work/arches-a" "$work/arches-b" > "$work/input-arches"
  awk 'FNR>1' "$work/arches-out" > "$work/output-arches"
  LC_ALL=C sort "$work/input-arches" > "$work/expected-arches"
  LC_ALL=C sort "$work/output-arches" > "$work/actual-arches"
  if ! cmp -s "$work/expected-arches" "$work/actual-arches";then
    printf 'lipo-merge-tree: %s output architectures differ from its inputs\n' "$subject" >&2
    exit 1
  fi
  for side in a b;do
    case "$side" in a)input=$slice_a;;b)input=$slice_b;;esac
    {
      IFS= read -r shape || exit 1
      while IFS= read -r arch;do
        expected=$input
        rm -f "$work/input-slice" "$work/merged-slice"
        if [ "$shape" = fat ];then
          "$LIPO" -thin "$arch" "$input" -output "$work/input-slice" || exit 1
          expected=$work/input-slice
        fi
        "$LIPO" -thin "$arch" "$slice_out" -output "$work/merged-slice" || exit 1
        if ! cmp -s "$expected" "$work/merged-slice";then
          printf 'lipo-merge-tree: %s %s slice differs from its input\n' "$subject" "$arch" >&2
          exit 1
        fi
      done
    } < "$work/arches-$side"
  done
)

enumerate() {
  (cd "$1" && find . \( -type f -o -type l \)) > "$work/paths" && LC_ALL=C sort "$work/paths" > "$2"
}
if ! enumerate "$A" "$work/lmt-a" || ! enumerate "$B" "$work/lmt-b";then
  echo 'lipo-merge-tree: cannot enumerate the input trees' >&2
  exit 2
fi
if ! cmp -s "$work/lmt-a" "$work/lmt-b"; then
  echo "lipo-merge-tree: the trees do not hold the same files:" >&2
  diff "$work/lmt-a" "$work/lmt-b" >&2 || true
  exit 1
fi

if [ -n "$CANDIDATE" ];then
  # spec: tests/policy-lipo-slice-verification-test.sh -- keep the existing tree read-only on success and failure.
  enumerate "$OUT" "$work/lmt-candidate" || exit 2
  if ! cmp -s "$work/lmt-a" "$work/lmt-candidate";then
    echo 'lipo-merge-tree: candidate has different file or link paths' >&2
    exit 1
  fi
  for side in a b candidate;do
    case "$side" in a) input=$A;; b) input=$B;; candidate) input=$OUT;; esac
    (cd "$input" && find . -type d) > "$work/dirs" || exit 2
    LC_ALL=C sort "$work/dirs" > "$work/dirs-$side"
    (cd "$input" && find . \( ! -type d ! -type f ! -type l -o -name '*
*' \)) > "$work/unsupported" || exit 2
    if [ -s "$work/unsupported" ];then echo 'lipo-merge-tree: unsupported tree entry type or name' >&2;exit 2;fi
  done
  if ! cmp -s "$work/dirs-a" "$work/dirs-b";then
    echo 'lipo-merge-tree: inputs have different directory paths' >&2
    exit 1
  fi
  if ! cmp -s "$work/dirs-a" "$work/dirs-candidate";then
    echo 'lipo-merge-tree: candidate has different directory paths' >&2
    exit 1
  fi
else
  COPYFILE_DISABLE=1 cp -R "$A" "$OUT"
fi
bad=0
while IFS= read -r rel; do
  rel="${rel#./}"; fa="$A/$rel"; fb="$B/$rel"; fo="$OUT/$rel"
  # spec: tests/lipo-merge-tree-test.sh -- equality of link referents cannot substitute for entry type or link target.
  if [ -L "$fa" ] || [ -L "$fb" ];then
    if [ ! -L "$fa" ] || [ ! -L "$fb" ];then
      echo "lipo-merge-tree: entry type differs: $rel" >&2
      bad=1
    elif [ "$(readlink "$fa" && printf '.')" != "$(readlink "$fb" && printf '.')" ];then
      echo "lipo-merge-tree: symlink $rel differs between trees" >&2
      bad=1
    elif [ -n "$CANDIDATE" ] && { [ ! -L "$fo" ] || [ "$(readlink "$fa" && printf '.')" != "$(readlink "$fo" && printf '.')" ]; };then
      echo "lipo-merge-tree: candidate symlink $rel differs from its inputs" >&2
      bad=1
    fi
    continue
  fi
  if [ -n "$CANDIDATE" ] && { [ ! -f "$fo" ] || [ -L "$fo" ]; };then
    echo "lipo-merge-tree: candidate entry type differs: $rel" >&2
    bad=1
    continue
  fi
  if cmp -s "$fa" "$fb";then
    if [ -n "$CANDIDATE" ] && ! cmp -s "$fa" "$fo";then
      echo "lipo-merge-tree: candidate $rel differs from its inputs" >&2
      bad=1
    fi
  elif is_macho "$fa" && is_macho "$fb"; then
    if [ -z "$CANDIDATE" ];then rm -f "$fo"; "$LIPO" -create "$fa" "$fb" -output "$fo";fi
    verify_created_slices "$fa" "$fb" "$fo" "$rel" || exit 1
  elif allowed "$rel"; then
    if [ -z "$CANDIDATE" ];then
      echo "lipo-merge-tree: $rel differs (declared); keeping the --a copy" >&2
    elif ! cmp -s "$fa" "$fo";then
      echo "lipo-merge-tree: candidate $rel differs from its declared --a input" >&2
      bad=1
    fi
  else
    echo "lipo-merge-tree: $rel differs and is not Mach-O; refusing (declare it with --allow-differ if that is expected)" >&2
    bad=1
  fi
done < "$work/lmt-a"
[ "$bad" -eq 0 ] || exit 1

if [ -n "$ARCHS" ]; then
  while IFS= read -r rel; do
    rel="${rel#./}"; fo="$OUT/$rel"
    [ -L "$fo" ] && continue  # skip symlinks
    [ -f "$fo" ] || continue  # skip directories
    is_macho "$fo" || continue  # skip non-Mach-O files
    for arch in $ARCHS; do
      if ! has_arch "$fo" "$arch"; then
        echo "lipo-merge-tree: $rel is missing arch $arch" >&2
        exit 1
      fi
    done
  done < "$work/lmt-a"
fi

trap 'rm -rf "$work"' EXIT
if [ -n "$CANDIDATE" ];then
  echo "lipo-merge-tree: verified $OUT against $A and $B" >&2
else
  echo "lipo-merge-tree: $A + $B -> $OUT" >&2
fi
