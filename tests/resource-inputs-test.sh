#!/bin/sh
# platform: host-agnostic
# usage: sh tests/resource-inputs-test.sh
#        mavericks_extract_resource_members against zip archives made here: a selected subset with spaces
#        comes out byte-exact and mode 0644 with nothing else; a wrong archive or member hash, size or
#        version, a missing, duplicated, directory, symlink or Mach-O member, an unsafe or glob-shaped
#        name, a truncated or encrypted archive, and a hostile archive (entries that traverse with '..',
#        are absolute, or are links that a later entry would be written through) are each refused or
#        ignored, publishing nothing and leaving everything outside the stage untouched. Reuse and
#        tampering of a staged output. With SHIPYARD_ON_TARGET=1 it also extracts the 31 members of the
#        pinned iTerm2 3.0.15 release (a download). Needs zip and perl to make the archives.
set -eu
# platform: sort orders by the locale's collation, which ignores case in modern macOS's en_US.UTF-8 and
#           compares bytes on 10.9, so the expected listings are compared in the C locale
LC_ALL=C
export LC_ALL
here="$(cd "$(dirname "$0")" && pwd)"
root="$(cd "$here/.." && pwd)"
fx="$here/fixtures/resource-inputs"
SC="${CMAKE:-$(command -v shipyard-cmake || echo /usr/local/mavergreen/bin/shipyard-cmake)}"
unmet() {
  if [ "${SHIPYARD_ON_TARGET:-}" = 1 ]; then echo "FAIL: $*"; exit 1; fi
  echo "SKIP: $*"; exit 77
}
[ -x "$SC" ] || unmet "no shipyard-cmake"
command -v zip >/dev/null 2>&1 || unmet "no zip to make the fixture archives"
command -v perl >/dev/null 2>&1 || unmet "no perl to make the hostile fixture archives"

_tmp="${TMPDIR:-/tmp}"
w="$(mktemp -d "${_tmp%/}/resource inputs.XXXXXX")"
trap 'chmod -R u+w "$w" 2>/dev/null; rm -rf "$w"' EXIT
fail=0
bad() { echo "FAIL: $*"; fail=1; }
sha() { "$SC" -E sha256sum "$1" | awk '{print $1}'; }
size() { wc -c < "$1" | tr -d ' '; }
mode() { ls -ld -- "$1" | cut -c1-10; }

R="$w/tree/My App.app/Contents/Resources"
mkdir -p "$R/en.lproj" "$w/tree/My App.app/Contents/MacOS"
printf 'main nib bytes\n' > "$R/Main Menu.nib"
printf 'about\n' > "$R/en.lproj/About.nib"
printf 'not selected\n' > "$R/Other.txt"
printf '#!/bin/sh\necho ran > "%s/ran"\n' "$w" > "$w/tree/My App.app/Contents/MacOS/My App"
chmod 755 "$w/tree/My App.app/Contents/MacOS/My App"
cat > "$w/tree/My App.app/Contents/Info.plist" <<'PL'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
<key>CFBundleShortVersionString</key><string>3.0.15</string>
<key>CFBundleVersion</key><string>3.0.15</string>
</dict></plist>
PL
ln -s "Main Menu.nib" "$R/Link.nib"
(cd "$w/tree" && zip -qry "$w/app.zip" "My App.app") || exit 1
ZSHA="$(sha "$w/app.zip")"
PREFIX="My App.app/Contents/Resources/"
VER="My App.app/Contents/Info.plist"
manifest() {
  mf="$1"; shift
  printf 'member\tdestination\tkind\tbytes\tsha256\n' > "$mf"
  for m in "$@"; do
    printf '%s\t%s\tfile\t%s\t%s\n' "$m" "$m" "$(size "$R/$m")" "$(sha "$R/$m")" >> "$mf"
  done
}
manifest "$w/good.tsv" "Main Menu.nib" "en.lproj/About.nib"
mkdir -p "$w/outside"
: > "$w/sentinel"
reset_inputs() { ARCHIVE="$w/app.zip"; ASHA="$ZSHA"; MAN="$w/good.tsv"; EXPECT=3.0.15; WHY=; }
ex() { # $1 OUTPUT_DIR
  rm -f "$w/result"
  "$SC" -DMODULE_DIR="$root" -DARCHIVE="$ARCHIVE" -DSHA="$ASHA" -DMANIFEST="$MAN" "-DPREFIX=$PREFIX" \
    "-DVERSION_MEMBER=$VER" -DEXPECT="$EXPECT" -DOUT="$1" -DRESULT="$w/result" -P "$fx/extract.cmake" > "$w/ex.log" 2>&1
}
outside_untouched() { # $1 case name
  [ -f "$w/sentinel" ] && [ ! -s "$w/sentinel" ] || bad "$1: the outside sentinel changed"
  [ -z "$(ls -A "$w/outside")" ] || bad "$1: something was written outside the stage: $(ls -A "$w/outside")"
  [ ! -e "$w/ran" ] || bad "$1: the archive's executable ran"
  [ -z "$(find "$w" -maxdepth 1 -name 'escape*')" ] || bad "$1: an entry escaped to $w"
}
reset_inputs

echo "== valid_subset_with_spaces"
if ex "$w/res-good"; then
  d="$(cat "$w/result")"
  cmp -s "$d/Main Menu.nib" "$R/Main Menu.nib" || bad "valid: Main Menu.nib differs"
  cmp -s "$d/en.lproj/About.nib" "$R/en.lproj/About.nib" || bad "valid: en.lproj/About.nib differs"
  got="$(cd "$d" && find . ! -type d | sort | tr '\n' '|')"
  [ "$got" = "./Main Menu.nib|./en.lproj/About.nib|" ] || bad "valid: the output holds $got"
  for f in "Main Menu.nib" en.lproj/About.nib; do
    [ "$(mode "$d/$f")" = "-rw-r--r--" ] || bad "valid: $f is $(mode "$d/$f"), want -rw-r--r--"
  done
  [ "$(ls -A "$(dirname "$d")")" = "resources
stamp.json" ] || bad "valid: the entry holds more than resources and its stamp: $(ls -A "$(dirname "$d")")"
  outside_untouched valid
else
  bad "valid subset refused: $(cat "$w/ex.log")"
fi

refused() {
  name="$1"; shift; out="$w/res-$(printf '%s' "$name" | tr -c 'A-Za-z0-9_' _)"; reset_inputs
  for kv in "$@"; do
    case "$kv" in
      ARCHIVE=*|ASHA=*|MAN=*|EXPECT=*|WHY=*) eval "${kv%%=*}=\${kv#*=}" ;;
      *) bad "$name: unknown setting $kv" ;;
    esac
  done
  if ex "$out"; then bad "$name: accepted"; fi
  tr -s ' \n' '  ' < "$w/ex.log" | grep -qF -- "${WHY:-mavericks_extract_resource_members:}" \
    || bad "$name: refused for another reason than '$WHY': $(cat "$w/ex.log")"
  [ -z "$(find "$out" -mindepth 1 -maxdepth 1 ! -name '.lock-*' 2>/dev/null)" ] \
    || bad "$name: left $(find "$out" -mindepth 1 -maxdepth 1 ! -name '.lock-*' | tr '\n' ' ')"
  outside_untouched "$name"
  reset_inputs
}
echo "== wrong_archive_hash"
refused wrong_archive_hash ASHA=0000000000000000000000000000000000000000000000000000000000000000 "WHY=no member was read"
echo "== wrong_member_hash_or_size"
awk -F'\t' 'BEGIN{OFS="\t"} NR==2{$4=99} {print}' "$w/good.tsv" > "$w/size.tsv"
refused wrong_member_size "MAN=$w/size.tsv" "WHY=the manifest says 99"
awk -F'\t' 'BEGIN{OFS="\t"} NR==2{$5="1111111111111111111111111111111111111111111111111111111111111111"} {print}' "$w/good.tsv" > "$w/hash.tsv"
refused wrong_member_hash "MAN=$w/hash.tsv" "WHY=has SHA-256"
echo "== wrong_version"
refused wrong_version EXPECT=3.0.14 "WHY=not 3.0.14"
echo "== missing_member"
cp "$w/good.tsv" "$w/missing.tsv"; printf 'Missing.nib\tMissing.nib\tfile\t1\t%s\n' "$ZSHA" >> "$w/missing.tsv"
refused missing_member "MAN=$w/missing.tsv" "WHY=the archive has no My App.app/Contents/Resources/Missing.nib"
echo "== manifest_shape"
awk -F'\t' 'BEGIN{OFS="\t"} NR==3{$2="Main Menu.nib"} {print}' "$w/good.tsv" > "$w/dupdest.tsv"
refused duplicate_output_destination "MAN=$w/dupdest.tsv" "WHY=collides with"
awk -F'\t' 'BEGIN{OFS="\t"} NR==3{$2="Main Menu.nib/x"} {print}' "$w/good.tsv" > "$w/nestdest.tsv"
refused nested_output_destination "MAN=$w/nestdest.tsv" "WHY=collides with"
{ cat "$w/good.tsv"; sed -n 2p "$w/good.tsv"; } > "$w/twice.tsv"
refused member_twice "MAN=$w/twice.tsv" "WHY=selects My App.app/Contents/Resources/Main Menu.nib twice"
{ head -1 "$w/good.tsv"; printf 'Main Menu.nib\tMain Menu.nib\tlink\t15\t%s\n' "$(sha "$R/Main Menu.nib")"; } > "$w/kind.tsv"
refused unknown_kind "MAN=$w/kind.tsv" "WHY=is not file"
printf 'member\tdestination\n' > "$w/header.tsv"
refused bad_header "MAN=$w/header.tsv" "WHY=the manifest's first line"
echo "== unsafe_or_glob_shaped_names"
for bad_path in "/etc/passwd" "../Main Menu.nib" "en.lproj/../Main Menu.nib" "./Main Menu.nib" "en.lproj//About.nib" \
                "Main*.nib" "Main Menu.ni?" "en.lproj/[A]bout.nib" "a\\b.nib" "-x.nib" "a;b.nib" "$(printf 'Pr\303\251f.nib')"; do
  { head -1 "$w/good.tsv"; printf 'Main Menu.nib\t%s\tfile\t15\t%s\n' "$bad_path" "$(sha "$R/Main Menu.nib")"; } > "$w/path.tsv"
  refused "unsafe_destination $bad_path" "MAN=$w/path.tsv" "WHY=is not a plain relative path"
  { head -1 "$w/good.tsv"; printf '%s\tx.nib\tfile\t15\t%s\n' "$bad_path" "$(sha "$R/Main Menu.nib")"; } > "$w/path.tsv"
  refused "unsafe_member $bad_path" "MAN=$w/path.tsv" "WHY=is not a plain relative path"
done
echo "== directory_or_symlink_selected"
{ head -1 "$w/good.tsv"; printf 'Link.nib\tLink.nib\tfile\t15\t%s\n' "$(sha "$R/Main Menu.nib")"; } > "$w/link.tsv"
refused symlink_selected "MAN=$w/link.tsv" "WHY=is selected but is not a regular file"
{ head -1 "$w/good.tsv"; printf 'en.lproj\ten.lproj\tfile\t0\t%s\n' "$ZSHA"; } > "$w/dir.tsv"
refused directory_selected "MAN=$w/dir.tsv"
echo "== macho_member"
mkdir -p "$w/exetree/My App.app/Contents/Resources"
cp "$w/tree/My App.app/Contents/Info.plist" "$w/exetree/My App.app/Contents/"
printf '\317\372\355\376 not really code\n' > "$w/exetree/My App.app/Contents/Resources/helper"
(cd "$w/exetree" && zip -qr "$w/exe.zip" "My App.app") || exit 1
H="$w/exetree/My App.app/Contents/Resources/helper"
{ head -1 "$w/good.tsv"; printf 'helper\thelper\tfile\t%s\t%s\n' "$(size "$H")" "$(sha "$H")"; } > "$w/exe.tsv"
refused macho_member "ARCHIVE=$w/exe.zip" "ASHA=$(sha "$w/exe.zip")" "MAN=$w/exe.tsv" "WHY=is a Mach-O executable or library"
echo "== duplicate_archive_name"
mkdir -p "$w/duptree/My App.app/Contents/Resources"
cp "$w/tree/My App.app/Contents/Info.plist" "$w/duptree/My App.app/Contents/"
printf 'main nib bytes\n' > "$w/duptree/My App.app/Contents/Resources/Main Menu.nib"
printf 'evil nib bytes\n' > "$w/duptree/My App.app/Contents/Resources/Main Menx.nib"
(cd "$w/duptree" && zip -qr "$w/dup.zip" "My App.app") || exit 1
perl -pi -e 's/Main Menx\.nib/Main Menu.nib/g' "$w/dup.zip"
refused duplicate_archive_name "ARCHIVE=$w/dup.zip" "ASHA=$(sha "$w/dup.zip")" "WHY=twice"
echo "== truncated_or_encrypted_archive"
head -c 200 "$w/app.zip" > "$w/trunc.zip"
refused truncated_archive "ARCHIVE=$w/trunc.zip" "ASHA=$(sha "$w/trunc.zip")"
(cd "$w/tree" && zip -qry -P secret "$w/enc.zip" "My App.app") || exit 1
refused encrypted_archive "ARCHIVE=$w/enc.zip" "ASHA=$(sha "$w/enc.zip")"

echo "== hostile_archive: traversal, absolute and link entries land nowhere outside the stage"
# platform: zip stores no such names, so the entries are made under same-length placeholder names, then renamed in the archive's bytes.
wrel="${w#/}"
H="$w/hostile"
mkdir -p "$H/a/My App.app/Contents/Resources/qqqq" "$H/a/zz/$wrel" "$H/b/My App.app/Contents/Resources" \
  "$H/c/My App.app/Contents/Resources/en.lproj"
cp "$w/tree/My App.app/Contents/Info.plist" "$H/a/My App.app/Contents/"
cp "$R/Main Menu.nib" "$H/a/My App.app/Contents/Resources/"
printf 'evil\n' > "$H/a/My App.app/Contents/Resources/qqqq/Main Menu.nib"
# platform: the stage is OUTPUT_DIR/.staging-*/raw, so three '..' reach $w
printf 'escape\n' > "$H/a/My App.app/Contents/Resources/escape-dotdot-0123456789012345678901"
printf 'escape\n' > "$H/a/zz/$wrel/escape-abs"
(cd "$H/a" && zip -qr "$w/hostile.zip" "My App.app" "zz") || exit 1
ln -s "$w/outside" "$H/b/My App.app/Contents/Resources/en.lproj"
(cd "$H/b" && zip -qy "$w/hostile.zip" "My App.app/Contents/Resources/en.lproj") || exit 1
cp "$R/en.lproj/About.nib" "$H/c/My App.app/Contents/Resources/en.lproj/"
(cd "$H/c" && zip -q "$w/hostile.zip" "My App.app/Contents/Resources/en.lproj/About.nib") || exit 1
WR="$wrel" perl -pi -e '
  s|qqqq/Main Menu\.nib|q/../Main Menu.nib|g;
  s|My App\.app/Contents/Resources/escape-dotdot-0123456789012345678901|../../../escape-dotdot-0123456789012345678901234567890123456789012|g;
  s|zz/\Q$ENV{WR}\E/escape-abs|/$ENV{WR}/escape-absXY|g' "$w/hostile.zip"
"$SC" -E tar tf "$w/hostile.zip" > "$w/hostile.list"
for want in "My App.app/Contents/Resources/q/../Main Menu.nib" "../../../escape-dotdot-0123456789012345678901234567890123456789012" \
            "/$wrel/escape-absXY" "My App.app/Contents/Resources/en.lproj"; do
  grep -qxF "$want" "$w/hostile.list" || bad "hostile: the fixture lacks the entry $want: $(cat "$w/hostile.list")"
done
HSHA="$(sha "$w/hostile.zip")"
manifest "$w/hmain.tsv" "Main Menu.nib"
ARCHIVE="$w/hostile.zip"; ASHA="$HSHA"; MAN="$w/hmain.tsv"
if ex "$w/res-hostile-main"; then
  cmp -s "$(cat "$w/result")/Main Menu.nib" "$R/Main Menu.nib" || bad "hostile: a '..' entry replaced Main Menu.nib"
else
  bad "hostile: selecting only Main Menu.nib was refused: $(cat "$w/ex.log")"
fi
outside_untouched hostile_unselected
reset_inputs
manifest "$w/habout.tsv" "en.lproj/About.nib"
ARCHIVE="$w/hostile.zip"; ASHA="$HSHA"; MAN="$w/habout.tsv"
if ex "$w/res-hostile-about"; then
  d="$(cat "$w/result")"
  cmp -s "$d/en.lproj/About.nib" "$R/en.lproj/About.nib" || bad "hostile: About.nib differs"
  [ -d "$d/en.lproj" ] && [ ! -h "$d/en.lproj" ] || bad "hostile: the staged en.lproj is a link"
else
  bad "hostile: selecting About.nib under an unselected link entry was refused: $(cat "$w/ex.log")"
fi
outside_untouched hostile_link_parent
reset_inputs
{ head -1 "$w/good.tsv"; printf 'en.lproj\tx.nib\tfile\t6\t%s\n' "$(sha "$R/en.lproj/About.nib")"; } > "$w/hlink.tsv"
refused hostile_link_selected "ARCHIVE=$w/hostile.zip" "ASHA=$HSHA" "MAN=$w/hlink.tsv" "WHY=it holds"
mkdir -p "$H/d/My App.app/Contents/Resources" "$H/d/zzMy App.app/Contents/Resources"
cp "$w/tree/My App.app/Contents/Info.plist" "$H/d/My App.app/Contents/"
cp "$R/Main Menu.nib" "$H/d/My App.app/Contents/Resources/"
printf 'evil nib bytes\n' > "$H/d/zzMy App.app/Contents/Resources/Main Menu.nib"
(cd "$H/d" && zip -qr "$w/dotslash.zip" "My App.app" "zzMy App.app") || exit 1
perl -pi -e 's|zzMy App\.app/|./My App.app/|g' "$w/dotslash.zip"
"$SC" -E tar tf "$w/dotslash.zip" | grep -qxF "./My App.app/Contents/Resources/Main Menu.nib" \
  || bad "hostile: the fixture lacks a ./ entry: $("$SC" -E tar tf "$w/dotslash.zip")"
refused hostile_dotslash_twin "ARCHIVE=$w/dotslash.zip" "ASHA=$(sha "$w/dotslash.zip")" "MAN=$w/hmain.tsv" "WHY=twice"
{ head -1 "$w/good.tsv"; printf '../../../escape-dotdot-0123456789012345678901234567890123456789012\tx.nib\tfile\t7\t%s\n' "$ZSHA"; } > "$w/hdot.tsv"
refused hostile_dotdot_selected "ARCHIVE=$w/hostile.zip" "ASHA=$HSHA" "MAN=$w/hdot.tsv" "WHY=is not a plain relative path"

echo "== reuse_and_tampering"
reset_inputs
if ex "$w/res"; then
  d="$(cat "$w/result")"
  case "$d" in "$w/res"/*) ;; *) bad "reuse: '$d' is not under OUTPUT_DIR" ;; esac
  before="$(ls -l "$d/Main Menu.nib")"
  ex "$w/res" || bad "reuse: reconfigure failed: $(cat "$w/ex.log")"
  [ "$(cat "$w/result")" = "$d" ] || bad "reuse: another directory for the same inputs"
  [ "$(ls -l "$d/Main Menu.nib")" = "$before" ] || bad "reuse: the output was rewritten"
  chmod 600 "$d/Main Menu.nib"
  if ex "$w/res"; then bad "tampering: a changed mode was accepted"; fi
  chmod 644 "$d/Main Menu.nib"
  printf 'tampered\n' >> "$d/en.lproj/About.nib"
  if ex "$w/res"; then bad "tampering: a changed member was accepted"; fi
  tr -s ' \n' '  ' < "$w/ex.log" | grep -q 'does not hold exactly the manifest' || bad "tampering: refused for another reason: $(cat "$w/ex.log")"
  tail -1 "$d/en.lproj/About.nib" | grep -q tampered || bad "tampering: the tampered output was overwritten"
else
  bad "reuse: the first extraction failed: $(cat "$w/ex.log")"
fi
if "$SC" -DMODULE_DIR="$root" -DARCHIVE="$w/app.zip" -DSHA="$ZSHA" -DMANIFEST="$w/good.tsv" "-DPREFIX=" \
     "-DVERSION_MEMBER=$VER" -DEXPECT=3.0.15 -DOUT="$w/res-noprefix" -DRESULT="$w/result" -P "$fx/extract.cmake" > "$w/ex.log" 2>&1; then
  bad "an empty MEMBER_PREFIX was accepted"
fi
grep -q 'MEMBER_PREFIX must name' "$w/ex.log" || bad "an empty MEMBER_PREFIX was refused for another reason: $(cat "$w/ex.log")"

if [ "${SHIPYARD_ON_TARGET:-}" = 1 ]; then
  echo "== pinned iTerm2 3.0.15 release (31 members)"
  . "$root/scripts/mavericks_fetch.sh"
  rc=0
  shipyard_fetch_verified https://iterm2.com/downloads/stable/iTerm2-3_0_15.zip \
    90e6f2bd3eb2d245f4ab2c9f856c627c8a1536bac024fb3989db417bc3147565 "$w/dl" iTerm2-3_0_15.zip > "$w/fetch.log" 2>&1 || rc=$?
  [ "$rc" = 0 ] && [ -f "$w/dl/iTerm2-3_0_15.zip" ] || unmet "the pinned iTerm2 release could not be fetched: $(tail -2 "$w/fetch.log")"
  tail -n +2 "$fx/iterm2-3.0.15.tsv" | cut -f2 | sort > "$w/it-want"
  ARCHIVE="$w/dl/iTerm2-3_0_15.zip"; ASHA=90e6f2bd3eb2d245f4ab2c9f856c627c8a1536bac024fb3989db417bc3147565
  MAN="$fx/iterm2-3.0.15.tsv"; PREFIX="iTerm.app/Contents/Resources/"; VER="iTerm.app/Contents/Info.plist"
  if ex "$w/it"; then
    d="$(cat "$w/result")"
    (cd "$d" && find . -type f | sed 's|^\./||' | sort) > "$w/it-got" || exit 1
    cmp -s "$w/it-want" "$w/it-got" || bad "iTerm2: the output is not exactly the 31 selected members"
    [ "$(wc -l < "$w/it-got" | tr -d ' ')" = 31 ] || bad "iTerm2: $(wc -l < "$w/it-got") members, want 31"
    [ -z "$(find "$d" -type f -perm -100)" ] || bad "iTerm2: an executable file was staged"
  else
    bad "iTerm2: extraction refused: $(cat "$w/ex.log")"
  fi
fi

[ "$fail" -eq 0 ] && echo "resource-inputs-test: OK"
exit "$fail"
