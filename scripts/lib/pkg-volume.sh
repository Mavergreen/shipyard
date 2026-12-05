# platform: host-agnostic
# spec: tests/policy-pkg-volume-test.sh -- use the native component/parser/list/extract authorities to export a complete unambiguous payload volume, preserving modes and publishing only after validation.
shipyard_pkg_volume() (
 set -eu
 volume_pending=;volume_lock=
 trap 'volume_status=$?;if [ -n "$volume_pending" ];then find "$volume_pending" -type d -exec chmod u+rwx {} \;;rm -rf "$volume_pending";fi;find "$T" -type d -exec chmod u+rwx {} \;;[ -z "$volume_lock" ] || rmdir "$volume_lock";exit "$volume_status"' EXIT
 volume_out=;volume_origins=;volume_owner=
 if [ "$cmd" = namespace ] && [ "${1-}" = --manifest-owner ];then
  volume_origins=$T/volume-manifest-origins
  volume_owner=$2
 fi
 if [ "$cmd" = volume ];then
  volume_out=$1
  [ "${2-}" != --manifest-origins ] || volume_origins=$T/volume-manifest-origins
  case "$volume_out" in /*);;*)volume_out=$PWD/$volume_out;;esac
  volume_parent=$(CDPATH='' cd "$(dirname "$volume_out")" && pwd -P) || usage
  volume_out=$volume_parent/$(basename "$volume_out")
  [ ! -e "$volume_out" ] && [ ! -L "$volume_out" ] || usage
 fi
 [ ! -L "$PKG" ] || die 'volume input must not be a link'
 if [ -d "$PKG" ];then
  volume_original=$(CDPATH='' cd "$PKG" && pwd -P) || die 'cannot resolve expanded input'
  case "${volume_out:+$volume_out/}" in "$volume_original/"*)usage;;esac
  volume_workspace=$(CDPATH='' cd "$T" && pwd -P) || die 'cannot resolve private workspace'
  case "$volume_workspace/" in "$volume_original/"*)die 'temporary workspace is inside expanded input';;esac
  sh "$SELF/policy/regular-output-tree.sh" "$volume_original" || die 'unsupported expanded input tree'
  sh "$SELF/policy/snapshot.sh" --tree --root "$volume_original" --out "$T/volume-before" || die 'cannot snapshot expanded input'
  mkdir "$T/volume-input"
  cp -pR "$volume_original/." "$T/volume-input/" || die 'cannot freeze expanded input'
  volume_input_kind=directory;PKG=$T/volume-input
 else
  [ -f "$PKG" ] && [ -r "$PKG" ] || die 'volume input is not a readable package'
  volume_original=$(CDPATH='' cd "$(dirname "$PKG")" && pwd -P)/$(basename "$PKG")
  volume_input_kind=file
  shasum -a 256 < "$volume_original" > "$T/volume-before" || die 'cannot hash package'
  cp -p "$volume_original" "$T/volume-input.pkg" || die 'cannot freeze package'
  PKG=$T/volume-input.pkg
 fi
 volume_check_input() {
  if [ "$volume_input_kind" = directory ];then
   sh "$SELF/policy/regular-output-tree.sh" "$volume_original" || die 'expanded input type changed'
   sh "$SELF/policy/regular-output-tree.sh" "$PKG" || die 'frozen expanded input type changed'
   rm -f "$T/volume-source-after" "$T/volume-frozen-after"
   sh "$SELF/policy/snapshot.sh" --tree --root "$volume_original" --out "$T/volume-source-after" || die 'cannot recheck expanded input'
   sh "$SELF/policy/snapshot.sh" --tree --root "$PKG" --out "$T/volume-frozen-after" || die 'cannot recheck frozen input'
  else
   [ -f "$volume_original" ] && [ ! -L "$volume_original" ] || die 'package type changed'
   shasum -a 256 < "$volume_original" > "$T/volume-source-after" || die 'cannot recheck package'
   shasum -a 256 < "$PKG" > "$T/volume-frozen-after" || die 'cannot recheck frozen package'
  fi
  cmp -s "$T/volume-before" "$T/volume-source-after" && cmp -s "$T/volume-before" "$T/volume-frozen-after" || die 'package changed during volume export'
 }
 volume_check_input
 expanded
 sh "$SELF/policy/regular-output-tree.sh" "$X" || die 'expanded package contains unsupported entries'
 components > "$T/volume-components" || die 'cannot read components'
 awk -F '\t' '{if(NF!=4 || $1!~/^[A-Za-z0-9][A-Za-z0-9._+-]*$/ || seen[$1]++ || $2=="" || $3!~/^\// || $3~/[\r\001-\037]/ || $4=="")bad=1;n++} END{exit bad || !n ? 1 : 0}' "$T/volume-components" || die 'missing, malformed or duplicate component registration'
 find "$X" -name Payload -print > "$T/volume-payloads" || die 'cannot enumerate payloads'
 awk -F '\t' 'FILENAME==ARGV[1] {payload[$4 "/Payload"]=1;next} {if(!($0 in payload) || seen[$0]++)bad=1} END{exit bad ? 1 : 0}' \
  "$T/volume-components" "$T/volume-payloads" || die 'unowned component payload'
 # spec: tests/policy-pkg-volume-test.sh -- a script-only component contributes no volume entries, while declared missing payloads fail.
 volume_tab=$(printf '\t')
 volume_script_reader=no
 : > "$T/volume-payload-components"
 while IFS="$volume_tab" read -r volume_id volume_version volume_location volume_directory;do
  if [ -f "$volume_directory/Payload" ];then
   printf '%s\t%s\t%s\t%s\n' "$volume_id" "$volume_version" "$volume_location" "$volume_directory" >> "$T/volume-payload-components"
   continue
  fi
  [ ! -e "$volume_directory/Payload" ] || die 'unsupported component payload'
  if [ "$volume_script_reader" = no ];then
   for dependency in lib/expanded-installer-scripts.sh policy/package-script-paths.sh policy/package-script-paths.py;do
    [ -f "$SELF/$dependency" ] && [ -r "$SELF/$dependency" ] && [ ! -L "$SELF/$dependency" ] || die "missing script-only component reader $dependency"
   done
   . "$SELF/lib/expanded-installer-scripts.sh"
   volume_script_reader=yes
  fi
  sh "$SELF/policy/package-script-paths.sh" --script-only "$volume_directory/PackageInfo" > "$T/volume-script-paths" || die 'missing declared component payload'
  volume_scripts=$(shipyard_expanded_scripts_directory "$volume_directory") || die "missing expanded Scripts in script-only component $volume_id"
  while IFS="$volume_tab" read -r volume_phase volume_script;do
   shipyard_expanded_script "$volume_scripts" "$volume_script" > /dev/null || die "missing or linked $volume_phase in script-only component $volume_id"
  done < "$T/volume-script-paths"
 done < "$T/volume-components"
 : > "$T/volume-members";printf '.\n' > "$T/volume-locations"
 [ -z "$volume_origins" ] || : > "$volume_origins"
 volume_component=0
 while IFS="$volume_tab" read -r volume_id volume_version volume_location volume_directory;do
  volume_component=$((volume_component+1))
  component "$volume_id"
  volume_links=$T/volume-links-$volume_component;: > "$volume_links"
  list_component "$volume_id" > "$T/volume-list-$volume_component"
  cpio_from "$volume_id" -it --quiet > "$T/volume-names-$volume_component"
  awk -F '\t' 'NF!=4 {bad=1} {print $1} END{exit bad ? 1 : 0}' "$T/volume-list-$volume_component" > "$T/volume-typed-names" || die 'malformed native payload listing'
  LC_ALL=C sort "$T/volume-names-$volume_component" > "$T/volume-raw-sorted"
  LC_ALL=C sort "$T/volume-typed-names" > "$T/volume-typed-sorted"
  cmp -s "$T/volume-raw-sorted" "$T/volume-typed-sorted" || die 'ambiguous native payload names'
  awk -F '\t' -v location="$volume_location" -v locations="$T/volume-locations" \
   -v manifest_origins="$volume_origins" -v component_id="$volume_id" -f "$SELF/lib/pkg-volume-members.awk" "$volume_links" "$T/volume-list-$volume_component" >> "$T/volume-members" || die 'unsafe or unsupported payload member'
 done < "$T/volume-payload-components"
 awk -F '\t' -f "$SELF/lib/pkg-volume-namespace.awk" "$T/volume-locations" "$T/volume-members" > "$T/volume-expected-unsorted" || die 'ambiguous installed volume namespace'
 # spec: tests/set-install-floor-base-test.sh -- reject conflicting component files without writing an unpacked release-sized volume.
 if [ "$cmd" = namespace ];then
  # spec: tests/set-install-floor-base-test.sh -- bind the manifest to the actual component after applying its install location.
  if [ -n "$volume_owner" ];then
   awk -F '\t' -v owner="$volume_owner" '
    {if(NF!=5 || $1!="origin" || $3!=owner || $5!="file")bad=1;count++}
    END{exit bad || count!=1}
   ' "$volume_origins" || die "exactly one regular installed product manifest must belong to $volume_owner"
  fi
  volume_check_input
  exit 0
 fi
 mkdir "$volume_out.pkg-volume-lock" 2>/dev/null || usage
 volume_lock=$volume_out.pkg-volume-lock
 volume_pending=$(mktemp -d "$volume_parent/.pkg-volume.XXXXXX") || die 'cannot reserve volume staging directory'
 volume_root=$volume_pending/tree
 mkdir -m 755 "$volume_root"
 LC_ALL=C sort "$T/volume-expected-unsorted" > "$T/volume-expected"
 while IFS="$volume_tab" read -r volume_id volume_version volume_location volume_directory;do
  component "$volume_id"
  volume_relative=${volume_location#/};volume_relative=${volume_relative%/}
  volume_destination=$volume_root${volume_relative:+/$volume_relative}
  mkdir -p "$volume_destination" || die 'cannot create component location'
  (umask 000;cd "$volume_destination" && cpio_from "$volume_id" -idm --quiet) || die 'native payload extraction failed'
  find "$volume_root" -type d -exec chmod u+rwx '{}' + || die 'cannot prepare volume directory assembly'
 done < "$T/volume-payload-components"
 awk -F '\t' '$2=="dir" {p=$1;depth=gsub(/\//,"/",p);if($1!=".")depth++;print depth "\t" $1 "\t" $3}' "$T/volume-expected" > "$T/volume-directories"
 LC_ALL=C sort -k1,1nr "$T/volume-directories" > "$T/volume-directories-ordered"
 while IFS="$volume_tab" read -r volume_depth volume_path volume_mode;do
  chmod "$volume_mode" "$volume_root/$volume_path" || die 'cannot restore directory mode'
 done < "$T/volume-directories-ordered"
 . "$SELF/lib/tree-entries.sh"
 shipyard_assert_known_tree_entries "$volume_root" "$T/volume-special" || die 'unsupported extracted entry type'
 (cd "$volume_root" && find . -print) > "$T/volume-actual-names" || die 'cannot enumerate extracted volume'
 : > "$T/volume-actual";: > "$T/volume-modes0"
 while IFS= read -r volume_path;do
  volume_name=${volume_path#./}
  if [ -L "$volume_root/$volume_path" ];then
   volume_target=$(readlink "$volume_root/$volume_path") || die 'cannot read extracted link'
   printf '%s\tsymlink\t-\t%s\n' "$volume_name" "$volume_target" >> "$T/volume-actual"
  elif [ -d "$volume_root/$volume_path" ];then
   printf '%s\tdir\t-\t-\n' "$volume_name" >> "$T/volume-actual"
   printf '%s\000' "$volume_path" >> "$T/volume-modes0"
  elif [ -f "$volume_root/$volume_path" ];then
   printf '%s\tfile\t-\t-\n' "$volume_name" >> "$T/volume-actual"
   printf '%s\000' "$volume_path" >> "$T/volume-modes0"
  else die 'unknown extracted entry';fi
 done < "$T/volume-actual-names"
 if stat -f '%Lp' "$volume_root" > /dev/null 2>&1;then
  volume_format=$(printf '%%N\t%%Lp')
  (cd "$volume_root" && xargs -0 stat -f "$volume_format" < "$T/volume-modes0") > "$T/volume-modes" || die 'cannot read extracted modes'
 else
  volume_format=$(printf '%%n\t%%a')
  (cd "$volume_root" && xargs -0 stat -c "$volume_format" < "$T/volume-modes0") > "$T/volume-modes" || die 'cannot read extracted modes'
 fi
 awk -F '\t' 'BEGIN{OFS="\t"} FILENAME==ARGV[1] {p=$1;sub(/^[.]\//,"",p);if(NF!=2 || $2!~/^[0-7]+$/ || p in mode)bad=1;mode[p]=$2;next} {if($2!="symlink"){if(!($1 in mode))bad=1;$3=mode[$1]} print} END{exit bad ? 1 : 0}' "$T/volume-modes" "$T/volume-actual" > "$T/volume-actual-modes" || die 'incomplete extracted modes'
 LC_ALL=C sort "$T/volume-actual-modes" > "$T/volume-actual-sorted"
 cmp -s "$T/volume-expected" "$T/volume-actual-sorted" || die 'extracted namespace, type, mode or link differs from payload declarations'
 volume_check_input
 [ ! -e "$volume_out" ] && [ ! -L "$volume_out" ] || usage
 mv "$volume_root" "$volume_out" || die 'cannot publish validated volume'
 if [ -n "$volume_origins" ];then
  printf 'schema\tshipyard-pkg-manifest-origins/v1\n'
  cat "$volume_origins"
  printf 'end\t%s\n' "$(awk 'END {print NR}' "$volume_origins")"
 fi
)
