# platform: host-agnostic
#   usage: . tests/lib/fat-fixtures.sh
#          Mach-O fixtures written byte by byte with printf, so a test needs no compiler for the arch:
#          thin32 CPU SUB OUT and thin64 CPU SUB OUT write a little-endian MH_OBJECT header with no load
#          commands, then "slice CPU:SUB" so each cut slice can be told apart; mkfat 32|64 OUT FILE...
#          writes a big-endian fat file (cafebabe or cafebabf) holding FILE... at 4096-byte offsets.
_ff_byte() { printf "\\$(printf %03o "$1")"; }
be32() { _ff_byte $(( ($1 >> 24) & 255 )); _ff_byte $(( ($1 >> 16) & 255 )); _ff_byte $(( ($1 >> 8) & 255 )); _ff_byte $(( $1 & 255 )); }
le32() { _ff_byte $(( $1 & 255 )); _ff_byte $(( ($1 >> 8) & 255 )); _ff_byte $(( ($1 >> 16) & 255 )); _ff_byte $(( ($1 >> 24) & 255 )); }
thin32() { { le32 4277009102; le32 "$1"; le32 "$2"; le32 1; le32 0; le32 0; le32 0; printf 'slice %s:%s\n' "$1" "$2"; } > "$3"; }
thin64() { { le32 4277009103; le32 "$1"; le32 "$2"; le32 1; le32 0; le32 0; le32 0; le32 0; printf 'slice %s:%s\n' "$1" "$2"; } > "$3"; }
_ff_cpu() { od -An -tu1 -j4 -N8 "$1" | awk 'NF { printf "%d %d\n", $1 + $2 * 256 + $3 * 65536 + $4 * 16777216, $5 + $6 * 256 + $7 * 65536 + $8 * 16777216 }'; }
mkfat() {  # $1 = 32 or 64, $2 = output, then the thin files
  _ff_k="$1"; _ff_o="$2"; shift 2
  {
    if [ "$_ff_k" = 64 ]; then be32 3405691583; else be32 3405691582; fi
    be32 $#
    _ff_off=4096
    for _ff_f in "$@"; do
      _ff_cs="$(_ff_cpu "$_ff_f")"; _ff_c="${_ff_cs% *}"; _ff_s="${_ff_cs#* }"
      _ff_n="$(wc -c < "$_ff_f" | tr -d ' ')"
      be32 "$_ff_c"; be32 "$_ff_s"
      if [ "$_ff_k" = 64 ]; then be32 0; be32 "$_ff_off"; be32 0; be32 "$_ff_n"; be32 12; be32 0
      else be32 "$_ff_off"; be32 "$_ff_n"; be32 12; fi
      _ff_off=$(( (_ff_off + _ff_n + 4095) / 4096 * 4096 ))
    done
  } > "$_ff_o"
  for _ff_f in "$@"; do
    _ff_have="$(wc -c < "$_ff_o" | tr -d ' ')"
    head -c $(( (_ff_have + 4095) / 4096 * 4096 - _ff_have )) /dev/zero >> "$_ff_o"
    cat "$_ff_f" >> "$_ff_o"
  done
}
