# platform: host-agnostic
#   usage: . tests/lib/elf-fixture.sh
#          shipyard_test_elf64 FILE OSABI TYPE MACHINE INTERP NOTES
#                                 writes FILE, a little-endian ELFCLASS64 file of EI_OSABI OSABI, e_type TYPE and
#                                 e_machine MACHINE, with a PT_INTERP naming INTERP (none for -) and a PT_NOTE
#                                 holding NOTES (OWNER/TYPE, comma-separated; none for -), each note's descriptor
#                                 four zero bytes. Only the headers a reader of programs needs; it runs nowhere.
# spec: https://refspecs.linuxfoundation.org/elf/gabi4+/ch4.eheader.html "ELF Header" and
#       https://refspecs.linuxfoundation.org/elf/gabi4+/ch5.pheader.html "Program Header" -- the layout written.

_shipyard_test_le() {  # N VALUE: VALUE as N little-endian bytes
  _tl_v="$2"; _tl_i=0
  while [ "$_tl_i" -lt "$1" ]; do
    printf "\\$(printf '%03o' $((_tl_v % 256)))"; _tl_v=$((_tl_v / 256)); _tl_i=$((_tl_i + 1))
  done
}
_shipyard_test_zeros() { _tz_i=0; while [ "$_tz_i" -lt "$1" ]; do printf '\000'; _tz_i=$((_tz_i + 1)); done; }

shipyard_test_elf64() {
  _te_f="$1" _te_abi="$2" _te_t="$3" _te_m="$4" _te_i="$5" _te_n="$6"
  mkdir -p "$(dirname "$_te_f")"
  _te_ph=0; [ "$_te_i" = - ] || _te_ph=$((_te_ph + 1)); [ "$_te_n" = - ] || _te_ph=$((_te_ph + 1))
  _te_data=$((64 + 56 * _te_ph))
  _te_il=0; [ "$_te_i" = - ] || _te_il=$((${#_te_i} + 1))
  _te_nl=0
  if [ "$_te_n" != - ]; then
    for _te_x in $(printf '%s' "$_te_n" | tr ',' ' '); do
      _te_o="${_te_x%/*}"; _te_nl=$((_te_nl + 12 + (${#_te_o} + 1 + 3) / 4 * 4 + 4))
    done
  fi
  {
    printf '\177ELF\002\001\001'; _shipyard_test_le 1 "$_te_abi"; _shipyard_test_zeros 8
    _shipyard_test_le 2 "$_te_t"; _shipyard_test_le 2 "$_te_m"; _shipyard_test_le 4 1; _shipyard_test_le 8 0
    _shipyard_test_le 8 64; _shipyard_test_le 8 0; _shipyard_test_le 4 0
    _shipyard_test_le 2 64; _shipyard_test_le 2 56; _shipyard_test_le 2 "$_te_ph"; _shipyard_test_zeros 6
    _te_off="$_te_data"
    if [ "$_te_i" != - ]; then
      _shipyard_test_le 4 3; _shipyard_test_le 4 4; _shipyard_test_le 8 "$_te_off"; _shipyard_test_zeros 16
      _shipyard_test_le 8 "$_te_il"; _shipyard_test_le 8 "$_te_il"; _shipyard_test_le 8 1
      _te_off=$((_te_off + _te_il))
    fi
    if [ "$_te_n" != - ]; then
      _shipyard_test_le 4 4; _shipyard_test_le 4 4; _shipyard_test_le 8 "$_te_off"; _shipyard_test_zeros 16
      _shipyard_test_le 8 "$_te_nl"; _shipyard_test_le 8 "$_te_nl"; _shipyard_test_le 8 4
    fi
    [ "$_te_i" = - ] || { printf '%s' "$_te_i"; printf '\000'; }
    if [ "$_te_n" != - ]; then
      for _te_x in $(printf '%s' "$_te_n" | tr ',' ' '); do
        _te_o="${_te_x%/*}"; _te_y="${_te_x##*/}"; _te_z=$(((${#_te_o} + 1 + 3) / 4 * 4))
        _shipyard_test_le 4 $((${#_te_o} + 1)); _shipyard_test_le 4 4; _shipyard_test_le 4 "$_te_y"
        printf '%s' "$_te_o"; _shipyard_test_zeros $((_te_z - ${#_te_o})); _shipyard_test_zeros 4
      done
    fi
  } > "$_te_f"
}
