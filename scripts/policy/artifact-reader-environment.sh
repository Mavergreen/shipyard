# platform: host-agnostic
# spec: tests/policy-artifact-program-test.sh and tests/policy-equivalence-artifact-test.sh -- only a freshly collected host-reader environment is loaded; saved evidence paths are never execution inputs.
artifact_reader_environment() {
 _are_directory=$1
 awk -F '\t' '{if(NF!=2 || $1!~/^(STEVEDORE|NM|LIPO|OTOOL|AR|OBJDUMP|STRINGS|PYTHON3|GZIP|CPIO|TAR)$/ || seen[$1]++)bad=1} END{exit bad || NR!=11 ? 2 : 0}' "$_are_directory/environment.tsv" || return 2
 _are_tab=$(printf '\t')
 while IFS="$_are_tab" read -r _are_role _are_encoded;do
  _are_path=$(printf '%s' "$_are_encoded" | sh "$SELF/format.sh" decode) || return 2
  [ "$_are_path" != - ] || _are_path=
  case "$_are_role" in
   STEVEDORE)[ -n "$_are_path" ] || return 2;stevedore=$_are_path;;
   NM)NM=$_are_path;;LIPO)LIPO=$_are_path;;OTOOL)OTOOL=$_are_path;;AR)AR=$_are_path;;OBJDUMP)OBJDUMP=$_are_path;;STRINGS)STRINGS=$_are_path;;PYTHON3|GZIP|CPIO|TAR):;;*)return 2;;
  esac
 done < "$_are_directory/environment.tsv"
 export NM LIPO OTOOL AR OBJDUMP STRINGS
}
