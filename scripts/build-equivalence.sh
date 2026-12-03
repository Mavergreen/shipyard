#!/bin/sh
# platform: host-agnostic
#   usage: build-equivalence.sh [--repo DIR] A B
#          build-equivalence.sh [--repo DIR] --pairs FRAME
#          FRAME: shipyard-equivalence-inputs/v1, pair ID CODEC_A CODEC_B rows and end count.
#          Batch usage is aggregated before unused deviations fail; output paths carry ID/.
#          --observations NEW_FILE additionally records every completed pair; requires --pairs.
#          Compares two builds of one product. A and B are each a flat .pkg (expanded with the pinned
#          stevedore, every component's payload unpacked at its install location, relative to /, and its
#          scripts, when it has any, under .pkg/<component identifier>/scripts/) or a directory holding a
#          staged payload tree. PackageInfo and Distribution are not compared. Files and symlinks are
#          paired by path relative to the install root, after one normalisation: in a file name,
#          "-<16 lowercase hex>." compares as "-H.". Two names in one build that normalise alike are
#          exit 2, never a guess.
#          Levels: bytes (contents or the file mode differ), interface (a Mach-O or archive whose
#          interface differs), meta (a symlink target or the executable bit differs), only-a, only-b.
#          Identical files are not printed. stdout: one line per difference, "<level>TAB<path>TAB<excusing
#          glob or ->", sorted by path, a difference of mode followed by "  mode: A <octal>, B <octal>"
#          and an interface difference by indented detail lines; then
#          "unused TAB - TAB <glob>" for each entry that excused nothing. stderr: "build-equivalence:
#          N differences, M excused, K unused".
#          Entries come from DIR's (default .) INGREDIENTS.md through deviations.sh:
#          build-equivalence:<glob> excuses bytes, build-equivalence-interface:<glob> excuses interface
#          and bytes. meta, only-a and only-b are never excusable. A glob is a shell case pattern over
#          the normalised path. A DIR without INGREDIENTS.md declares no entries.
#          Readers: NM, OTOOL and LIPO name the pinned llvm-nm, llvm-otool and llvm-lipo; unset, an
#          installed clang22's or clang22-cross's under SHIPYARD_MG_PREFIX (default /usr/local/mavergreen);
#          with neither, the first Mach-O compared fetches the pin beside this script with
#          fetch_clang22.sh ../components/clang22. With no reader at all, exit 2.
#          Exit 0 every difference excused and no entry unused; 1 an unexcused difference or an unused
#          entry; 2 misuse or an input it cannot read.
set -eu
SELF="$(cd "$(dirname "$0")" && pwd)"
LC_ALL=C; export LC_ALL
TAB="$(printf '\t')"
NL='
'
die() { echo "build-equivalence: $*" >&2; exit 2; }
. "$SELF/lib/mach-nm.sh"
. "$SELF/lib/mach-interface.sh"
. "$SELF/lib/tree-entries.sh"

be_classify_macho() {
  _ia=0; shipyard_mach_interface "$1" > "$work/ia" || _ia=$?
  _ib=0; shipyard_mach_interface "$2" > "$work/ib" || _ib=$?
  [ "$_ia" -le 1 ] && [ "$_ib" -le 1 ] || return 2
  if [ "$_ia" -eq 1 ] && [ "$_ib" -eq 1 ] || cmp -s "$work/ia" "$work/ib"; then echo bytes; return 0; fi
  echo interface
  comm -23 "$work/ia" "$work/ib" | sed 's/^/  only in A: /'
  comm -13 "$work/ia" "$work/ib" | sed 's/^/  only in B: /'
}

be_readers=
be_readers() {
  [ -z "$be_readers" ] || return 0
  be_readers=1
  [ -z "${NM:-}" ] && [ -z "${OTOOL:-}" ] && [ -z "${LIPO:-}" ] || return 0
  for _br_d in clang22 clang22-cross; do
    [ -x "${SHIPYARD_MG_PREFIX:-/usr/local/mavergreen}/$_br_d/bin/llvm-otool" ] && return 0
  done
  [ -d "$SELF/../components/clang22" ] || return 0
  _br_r="$(sh "$SELF/fetch_clang22.sh" "$SELF/../components/clang22" 2> "$work/fetch.err")" || { sed 's/^/  /' "$work/fetch.err" >&2; die "no installed clang22, and fetch_clang22.sh could not fetch the pinned one"; }
  OTOOL="$_br_r/bin/llvm-otool"; export OTOOL
}

be_magic() {
  case "$(shipyard_mach_kind "$1")" in other) echo other ;; *) echo macho ;; esac
}

repo=.;pairs=;observations=;pending=
while [ $# -gt 0 ]; do
  case "$1" in
    --observations) [ $# -ge 2 ] && [ -z "$observations" ] || die "--observations needs one new file";observations=$2;shift 2;;
    --pairs) [ $# -ge 2 ] && [ -z "$pairs" ] || die "--pairs needs one input frame";pairs=$2;shift 2;;
    --repo) [ $# -ge 2 ] || die "--repo needs a directory"; repo="$2"; shift 2 ;;
    --) shift; break ;;
    -*) die "unknown option: $1" ;;
    *) break ;;
  esac
done
[ -z "$observations" ] || [ -n "$pairs" ] || die "--observations requires --pairs"
if [ -n "$pairs" ];then
  [ $# = 0 ] && [ -f "$pairs" ] && [ ! -L "$pairs" ] || die '--pairs is exclusive with positional inputs and needs a regular frame'
else
  [ $# = 2 ] || die 'usage: build-equivalence.sh [--repo DIR] A B | --pairs FRAME'
  for input in "$1" "$2";do
    [ -d "$input" ] || [ -f "$input" ] || die "$input is neither a directory nor a .pkg"
  done
fi
[ -d "$repo" ] || die "--repo $repo is not a directory"
work="$(mktemp -d "${TMPDIR:-/tmp}/build-equivalence.XXXXXX")"
base_work=$work
trap 'rc=$?;rm -rf "$base_work";[ -z "$pending" ] || rm -f "$pending";exit "$rc"' EXIT
: > "$base_work/observed"
if [ -n "$observations" ];then
  case "$observations" in /*);;*)observations=$PWD/$observations;;esac
  observation_parent=$(CDPATH='' cd "$(dirname "$observations")" && pwd -P) || die 'observations parent is unavailable'
  observations=$observation_parent/$(basename "$observations")
  [ ! -e "$observations" ] && [ ! -L "$observations" ] || die 'observations output already exists'
fi
if [ -n "$pairs" ];then
  LC_ALL=C tr -d '\000' < "$pairs" > "$base_work/pairs-input" || die 'cannot read pair frame'
  cmp -s "$pairs" "$base_work/pairs-input" || die 'pair frame contains NUL or changed'
  LC_ALL=C awk -F '\t' '
    function field(s,t){t=s;gsub(/%25/,"",t);return s!="" && t!~/%|[\r\001-\037]/}
    NR==1 {if(NF!=2 || $1!="schema" || $2!="shipyard-equivalence-inputs/v1")bad=1;next}
    {if(done)bad=1;if($1=="end"){if(NF!=2 || $2!~/^[0-9]+$/ || $2+0!=n)bad=1;done=1;next}
     n++;if(NF!=4 || $1!="pair" || $2!~/^[a-z][a-z0-9-]*$/ || seen[$2]++ || !field($3) || !field($4))bad=1;print $2 "\t" $3 "\t" $4}
    END{exit (bad || !done || !n) ? 2 : 0}
  ' "$base_work/pairs-input" > "$base_work/encoded-pairs" || die 'malformed, empty or incomplete pair frame'
  : > "$base_work/pairs"
  while IFS="$TAB" read -r pair_id encoded_a encoded_b;do
    pair_a=$(printf '%s' "$encoded_a" | sh "$SELF/policy/format.sh" decode) || die 'invalid pair path'
    pair_b=$(printf '%s' "$encoded_b" | sh "$SELF/policy/format.sh" decode) || die 'invalid pair path'
    case "$pair_a" in /*);;*)pair_a=$PWD/$pair_a;;esac
    case "$pair_b" in /*);;*)pair_b=$PWD/$pair_b;;esac
    for input in "$pair_a" "$pair_b";do
      [ -d "$input" ] || [ -f "$input" ] || die "$input is neither a directory nor a .pkg"
      if [ -n "$observations" ] && [ -d "$input" ];then
        input_physical=$(CDPATH='' cd "$input" && pwd -P) || die 'input directory is unavailable'
        case "$observations/" in "$input_physical/"*)die 'observations must be outside comparison inputs';;esac
      fi
    done
    printf '%s\t%s\t%s\n' "$pair_id" "$pair_a" "$pair_b" >> "$base_work/pairs"
  done < "$base_work/encoded-pairs"
fi

unpack() {
  _sd="$(sh "$SELF/fetch_stevedore.sh" 2>/dev/null)" || die "no stevedore to expand $1 with"
  "$_sd" expand "$1" "$work/expanded.$$" >/dev/null 2>&1 || die "$1 is not a pkg stevedore can expand"
  mkdir -p "$2"
  _found=0
  for _comp in "$work/expanded.$$" "$work"/expanded.$$/*; do
    [ -f "$_comp/Payload" ] || continue
    _found=1
    _loc="$(sed -n 's/.*install-location="\([^"]*\)".*/\1/p' "$_comp/PackageInfo" 2>/dev/null | head -1)"
    mkdir -p "$2/$_loc"
    gzip -dc "$_comp/Payload" | cpio -it 2>/dev/null | sed 's|^\./||' > "$work/members" || die "could not read $_comp/Payload of $1"
    while IFS= read -r _m; do
      [ -n "$_m" ] && [ "$_m" != . ] || continue
      _p="$2/$_loc/$_m"
      if [ ! -d "$_p" ] && { [ -e "$_p" ] || [ -L "$_p" ]; }; then die "two components of $1 install ${_loc#/}/$_m"; fi
    done < "$work/members"
    ( cd "$2/$_loc" && gzip -dc "$_comp/Payload" | cpio -id >/dev/null 2>&1 ) || die "could not unpack $_comp/Payload of $1"
    [ -e "$_comp/Scripts" ] || continue
    _id="$(sed -n 's/.*<pkg-info[^>]* identifier="\([^"]*\)".*/\1/p' "$_comp/PackageInfo" 2>/dev/null | head -1)"
    case "$_id" in ''|.*|*/*) die "a component of $1 with scripts has no usable identifier: '$_id'" ;; esac
    _sc="$work/scripts.$$/$_id"
    [ ! -e "$_sc" ] || die "two components of $1 are both $_id"
    mkdir -p "$_sc"
    if [ -d "$_comp/Scripts" ]; then
      cp -PpR "$_comp/Scripts/." "$_sc/" || die "could not copy $_comp/Scripts of $1"
    else
      ( cd "$_sc" && gzip -dc "$_comp/Scripts" | cpio -id >/dev/null 2>&1 ) || die "could not unpack $_comp/Scripts of $1"
    fi
  done
  if [ -d "$work/scripts.$$" ]; then
    [ ! -e "$2/.pkg" ] && [ ! -L "$2/.pkg" ] || die "$1 installs a .pkg at its root, where its scripts are compared"
    mkdir -p "$2/.pkg"
    for _sc in "$work/scripts.$$"/*; do mkdir -p "$2/.pkg/${_sc##*/}"; mv "$_sc" "$2/.pkg/${_sc##*/}/scripts"; done
    rm -rf "$work/scripts.$$"
  fi
  rm -rf "$work/expanded.$$"
  [ "$_found" -eq 1 ] || die "$1 holds no payload"
}

list() {
  _root="$1"; _side="$2"
  _bad="$(cd "$_root" && find . \( -path '*
*' -o -path "*$TAB*" \) -print | head -1)"
  [ -z "$_bad" ] || die "$_root holds a path with a newline or tab: $_bad"
  ( cd "$_root" && for _bit in 4000 2000 1000 400 200 100 40 20 10 4 2 1; do
      find . -type f -perm -"$_bit" | sed 's|^\./||; s|$|'"$TAB$_bit"'|'
    done ) > "$work/$_side.modes"
  [ $? -eq 0 ] || return 1
  ( cd "$_root" && {
      find . -type l | sed 's|^\./||; s|$|'"$TAB"'l|'
      find . -type f -perm -100 | sed 's|^\./||; s|$|'"$TAB"'x|'
      find . -type f ! -perm -100 | sed 's|^\./||; s|$|'"$TAB"'f|'
    } ) | awk -F "$TAB" -v modes="$work/$_side.modes" '
      BEGIN {
        re = "-"; for (i = 0; i < 16; i++) re = re "[0-9a-f]"; re = re "[.]"
        while ((getline l < modes) > 0) { j = index(l, "\t"); m[substr(l, 1, j - 1)] += substr(l, j + 1) + 0 }
      }
      {
        mo = ($2 == "l") ? "-" : m[$1] + 0
        dir = ""; base = $1; n = 0
        for (i = length($1); i > 0; i--) if (substr($1, i, 1) == "/") { n = i; break }
        if (n > 0) { dir = substr($1, 1, n); base = substr($1, n + 1) }
        gsub(re, "-H.", base)
        print dir base "\t" $1 "\t" $2 "\t" mo
      }' | sort -t "$TAB" -k1,1 > "$work/$_side.list"
  _dup="$(cut -f1 "$work/$_side.list" | uniq -d | head -1)"
  [ -z "$_dup" ] || die "two paths in $_root normalise to $_dup"
}

entries_ready=0
prepare_entries() {
  [ "$entries_ready" = 0 ] || return 0
_entries="$(sh "$SELF/deviations.sh" "$repo")" || die "$repo/INGREDIENTS.md declares an entry deviations.sh refuses"
printf '%s\n' "$_entries" | awk '$1 == "build-equivalence" || $1 == "build-equivalence-interface" { print ++n "\t" $1 "\t" $2 }' > "$base_work/entries"
: > "$base_work/used"
: > "$base_work/out"

  entries_ready=1
}

compare_pair() {
set +f
pair_label=$3
pair_start_diff=$ndiff;pair_start_excused=$nex
work=$base_work
if [ -n "$pair_label" ];then work=$base_work/pair-$pair_label;mkdir "$work";fi
A="$1"; B="$2"
if [ -f "$A" ]; then unpack "$A" "$work/a"; A="$work/a"; fi
if [ -f "$B" ]; then unpack "$B" "$work/b"; B="$work/b"; fi
shipyard_assert_known_tree_entries "$A" "$work/a.unsupported" || die "cannot completely inspect first tree"
shipyard_assert_known_tree_entries "$B" "$work/b.unsupported" || die "cannot completely inspect second tree"
list "$A" a
list "$B" b

prepare_entries

awk -F "$TAB" '
  FNR == NR { ra[$1] = $2; ka[$1] = $3; ma[$1] = $4; next }
  { rb[$1] = $2; kb[$1] = $3; mb[$1] = $4 }
  END {
    for (k in ra) print k "\t" ra[k] "\t" ka[k] "\t" ((k in rb) ? rb[k] : ".") "\t" ((k in rb) ? kb[k] : ".") "\t" ma[k] "\t" ((k in rb) ? mb[k] : ".")
    for (k in rb) if (!(k in ra)) print k "\t.\t.\t" rb[k] "\t" kb[k] "\t.\t" mb[k]
  }' "$work/a.list" "$work/b.list" | sort -t "$TAB" -k1,1 > "$work/union"

set -f
excuser=-
excuse() {
  excuser=-
  case "$1" in bytes|interface) ;; *) return 0 ;; esac
  while IFS="$TAB" read -r _en _ek _eg; do
    case "$2" in $_eg) ;; *) continue ;; esac
    [ "$_ek" = build-equivalence-interface ] || [ "$1" = bytes ] || continue
    echo "$_en" >> "$base_work/used"
    [ "$excuser" != - ] || excuser="$_eg"
  done < "$base_work/entries"
}

while IFS="$TAB" read -r n ra ka rb kb ma mb; do
  level=same; detail=
  if [ "$ra" = . ]; then level=only-b
  elif [ "$rb" = . ]; then level=only-a
  elif [ "$ka" = l ] || [ "$kb" = l ]; then
    if [ "$ka" = l ] && [ "$kb" = l ] && [ "$(readlink "$A/$ra")" = "$(readlink "$B/$rb")" ]; then :; else level=meta; fi
  elif [ "$ka" != "$kb" ]; then level=meta
  else
    compare_status=0
    cmp -s "$A/$ra" "$B/$rb" || compare_status=$?
    case "$compare_status" in 0|1);;*)die "cannot read comparison input: $n";;esac
    if [ "$compare_status" = 1 ];then
      if [ "$(be_magic "$A/$ra")" = macho ] || [ "$(be_magic "$B/$rb")" = macho ]; then
        be_readers
        _res="$(be_classify_macho "$A/$ra" "$B/$rb")" || die "cannot compare $n"
        level="$(printf '%s\n' "$_res" | sed -n 1p)"
        detail="$(printf '%s\n' "$_res" | sed 1d)"
        case "$level" in bytes|interface) ;; *) die "be_classify_macho said '$level' for $n" ;; esac
      else level=bytes;fi
    elif [ "$ma" != "$mb" ]; then level=bytes;fi
  fi
  case "$level" in bytes|interface) [ "$ma" = "$mb" ] || detail="  mode: A $ma, B $mb${detail:+$NL$detail}" ;; esac
  [ "$level" != same ] || continue
  excuse "$level" "$n"
  ndiff=$((ndiff + 1))
  [ "$excuser" = - ] || nex=$((nex + 1))
  display=$n;[ -z "$pair_label" ] || display=$pair_label/$n
  printf '%s\t%s\t%s\n' "$level" "$display" "$excuser" >> "$base_work/out"
  [ -z "$detail" ] || printf '%s\n' "$detail" >> "$base_work/out"
done < "$work/union"
pair_diff=$((ndiff-pair_start_diff));pair_excused=$((nex-pair_start_excused))
pair_verdict=pass;[ "$pair_diff" = "$pair_excused" ] || pair_verdict=fail
printf 'observation\t%s\t%s\t%s\t%s\n' "$pair_label" "$pair_verdict" "$pair_diff" "$pair_excused" >> "$base_work/observed"
}

ndiff=0;nex=0;nunused=0
if [ -n "$pairs" ];then
  while IFS="$TAB" read -r pair_id pair_a pair_b;do
    compare_pair "$pair_a" "$pair_b" "$pair_id"
  done < "$base_work/pairs"
else compare_pair "$1" "$2" "";fi
work=$base_work
if [ -n "$pairs" ];then
  awk -F '\t' 'FILENAME==ARGV[1] {expected[$1]=1;n++;next}
    {if(NF!=5 || $1!="observation" || !($2 in expected) || seen[$2]++ || $4!~/^[0-9]+$/ || $5!~/^[0-9]+$/ || $5+0>$4+0 || $3!=($4==$5 ? "pass" : "fail"))bad=1;observed++}
    END{for(k in expected)if(!seen[k])bad=1;exit (bad || observed!=n) ? 2 : 0}
  ' "$base_work/pairs" "$base_work/observed" || die 'not every input pair completed comparison'
fi

while IFS="$TAB" read -r _en _ek _eg; do
  grep -qx "$_en" "$base_work/used" && continue
  nunused=$((nunused + 1))
  printf 'unused\t-\t%s\n' "$_eg" >> "$base_work/out"
done < "$base_work/entries"

status=0;verdict=pass
if [ "$ndiff" != "$nex" ] || [ "$nunused" != 0 ];then status=1;verdict=fail;fi
if [ -n "$observations" ];then
  shasum -a 256 < "$base_work/pairs-input" > "$base_work/input-hash" || die 'cannot hash input frame'
  read -r input_hash rest < "$base_work/input-hash" || die 'cannot read input digest'
  [ "${#input_hash}" = 64 ] || die 'invalid input frame digest'
  case "$input_hash" in *[!a-f0-9]*)die 'invalid input frame digest';;esac
  observed_count=$(awk 'END{print NR+0}' "$base_work/observed")
  printf 'schema\tshipyard-equivalence-observations/v1\nidentity\texecution-authority\tnone\nidentity\tinput-frame-sha256\t%s\n' "$input_hash" > "$base_work/report"
  cat "$base_work/observed" >> "$base_work/report"
  printf 'summary\t%s\t%s\t%s\t%s\t%s\nend\t%s\n' "$verdict" "$observed_count" "$ndiff" "$nex" "$nunused" "$((observed_count+3))" >> "$base_work/report"
  pending=$(mktemp "$observations.pending.XXXXXX") || die 'cannot reserve observations output'
  cp "$base_work/report" "$pending" || die 'cannot prepare observations output'
  ln "$pending" "$observations" || die 'cannot publish new observations output'
  rm -f "$pending";pending=
fi
cat "$base_work/out"
echo "build-equivalence: $ndiff differences, $nex excused, $nunused unused" >&2
exit "$status"
