#!/bin/sh
# platform: macOS-only -- offline PlistBuddy fixtures for the real helper
set -eu
here="$(cd "$(dirname "$0")" && pwd)"
PB=/usr/libexec/PlistBuddy
[ -x "$PB" ] || exit 77
w="$(mktemp -d "${TMPDIR:-/tmp}/replace-sha.XXXXXX")"
trap 'rm -rf "$w"' EXIT
fail() { echo "FAIL: $scenario: $*" >&2; cat "$w/err" >&2; exit 1; }
digest() { shasum -a 256 < "$1" | cut -d ' ' -f 1; }
row() {
  printf '%s\t%s\t%s\t%s\n' "/usr/bin/$1" "bin/$1" \
    "$(digest "$V/usr/bin/$1")" "$(digest "$P/bin/$1")"
}
snapshot() {
  (cd "$V" && find . -exec stat -f '%N %i %p %l %z %m %c %Y' {} + &&
    find . -type f -exec shasum -a 256 {} +) | sort
}
# Interpose only in the late-change cases. Whichever link comes first,
# change the other file after the real ln succeeds.
mkdir "$w/tools"
cat > "$w/tools/ln" <<'EOF'
#!/bin/sh
/bin/ln "$@" || exit 1
case "$3" in */a) next=b ;; */b) next=a ;; *) exit 1 ;; esac
echo changed > "$CHANGE/$next"
EOF
cat > "$w/tools/mv" <<'EOF'
#!/bin/sh
/bin/mv "$@" || exit 1
case "$1" in
  */usr/bin/a|*/usr/bin/b) [ -n "$AFTER_MOVE" ] || exit 0; echo changed > "$AFTER_MOVE/${1##*/}" ;;
esac
EOF
chmod +x "$w/tools/ln" "$w/tools/mv"

count=0
for scenario in clean_pair clean_no_trailing_nl changed_2nd_original changed_2nd_payload \
    missing_row extra_row duplicate_row mismatched_payload_rel symlink_original_same_bytes \
    symlinked_tsv no_flag_compat symlink_payload malformed_hash extra_field empty_field \
    blank_row nul_byte noncanonical missing_original stale_backup duplicate_payload omitted_manifest_entry \
    alias_payload alias_original late_original late_payload late_after_move; do
  V="$w/$scenario/volume"
  P="$V/usr/local/mavergreen/demo"
  B="$V/usr/local/mavergreen/var/system-replace/demo"
  pins="$w/$scenario/expected hashes"
  sys="$V/System/Library/CoreServices"
  mkdir -p "$P/bin" "$V/usr/bin" "$sys"
  "$PB" -c 'Add :ProductVersion string 10.9.5' "$sys/SystemVersion.plist" >/dev/null
  "$PB" -c 'Add :product string demo' -c 'Add :replaces dict' \
    -c 'Add :replaces:/usr/bin/a string bin/a' -c 'Add :replaces:/usr/bin/b string bin/b' \
    "$P/mavergreen.plist" >/dev/null
  for f in a b; do
    echo "stock-$f" > "$V/usr/bin/$f"
    echo "new-$f" > "$P/bin/$f"
  done
  a="$(row a)"; b="$(row b)"
  printf '%s\n%s\n' "$b" "$a" > "$pins"
  set -- --expect-sha256 "$pins" demo
  change=''; after_move=''
  case "$scenario" in
    clean_no_trailing_nl) printf '%s\n%s' "$a" "$b" > "$pins" ;;
    changed_2nd_original) echo changed > "$V/usr/bin/b" ;;
    changed_2nd_payload) echo changed > "$P/bin/b" ;;
    missing_row) echo "$a" > "$pins" ;;
    extra_row) echo "$a" | sed 's|bin/a|bin/c|g' >> "$pins" ;;
    duplicate_row) echo "$b" >> "$pins" ;;
    mismatched_payload_rel) echo "$b" | sed 's|	bin/b	|	bin/c	|' > "$pins"; echo "$a" >> "$pins" ;;
    symlink_original_same_bytes) mv "$V/usr/bin/b" "$V/other"; ln -s "$V/other" "$V/usr/bin/b" ;;
    symlink_payload) mv "$P/bin/b" "$P/other"; ln -s "$P/other" "$P/bin/b" ;;
    symlinked_tsv) mv "$pins" "$pins.real"; ln -s "$pins.real" "$pins" ;;
    no_flag_compat) echo changed > "$V/usr/bin/b"; set -- demo ;;
    malformed_hash) printf '%s\n%s\n' "$a" "${b%?}x" > "$pins" ;;
    extra_field) printf '%s\n%s\textra\n' "$a" "$b" > "$pins" ;;
    empty_field) printf '%s\n%s\t\n' "$a" "$b" > "$pins" ;;
    blank_row) echo >> "$pins" ;;
    nul_byte) printf '%s\n%s\000x\n' "$a" "$b" > "$pins" ;;
    stale_backup) mkdir -p "$B"; echo stale > "$B/.replaced" ;;
    duplicate_payload)
      "$PB" -c 'Set :replaces:/usr/bin/b bin/a' "$P/mavergreen.plist"
      printf '%s\n/usr/bin/b\tbin/a\t%s\t%s\n' "$a" "$(digest "$V/usr/bin/b")" "$(digest "$P/bin/a")" > "$pins" ;;
    omitted_manifest_entry)
      "$PB" -c 'Add :replaces:invalid string bin/c' "$P/mavergreen.plist" ;;
    noncanonical) echo "$b" | sed 's|/usr/|/usr//|' > "$pins"; echo "$a" >> "$pins" ;;
    missing_original) rm "$V/usr/bin/b" ;;
    alias_payload|alias_original)
      if [ "$scenario" = alias_payload ]; then
        ln -s local/mavergreen/demo/bin "$V/usr/alias"
      else
        ln -s bin "$V/usr/alias"
      fi
      "$PB" -c 'Delete :replaces:/usr/bin/b' -c 'Add :replaces:/usr/alias/a string bin/b' "$P/mavergreen.plist"
      printf '%s\n/usr/alias/a\tbin/b\t%s\t%s\n' "$a" "$(digest "$V/usr/alias/a")" "$(digest "$P/bin/b")" > "$pins" ;;
    late_after_move) change="$P/bin"; after_move="$P/bin" ;;
    late_original) change="$V/usr/bin" ;;
    late_payload) change="$P/bin" ;;
  esac
  snapshot > "$w/before"
  rc=0
  PATH="${change:+$w/tools:}$PATH" CHANGE="$change" AFTER_MOVE="$after_move" \
    sh "$here/../scripts/mavergreen.sh" --root "$V" system-replace "$@" 2>"$w/err" || rc=$?
  case "$scenario" in
    clean_*|no_flag_compat)
      [ "$rc" = 0 ] || fail "expected success"
      for f in a b; do
        [ "$(readlink "$V/usr/bin/$f")" = "/usr/local/mavergreen/demo/bin/$f" ] || fail "wrong link"
        want="stock-$f"
        if [ "$scenario/$f" = no_flag_compat/b ]; then want=changed; fi
        [ "$(cat "$B/usr/bin/$f")" = "$want" ] || fail "wrong backup"
      done
      printf '/usr/bin/a\n/usr/bin/b\n' | cmp - "$B/.replaced" || fail "wrong marker" ;;
    late_*)
      [ "$rc" != 0 ] && grep -q 'partial' "$w/err" || fail "missing partial-state warning"
      [ -f "$B/.replaced" ] || fail "missing marker"
      first=a; second=b
      if [ -L "$V/usr/bin/b" ]; then first=b; second=a; fi
      if [ "$scenario" = late_after_move ]; then
        if [ -f "$B/usr/bin/b" ]; then first=b; second=a; fi
        [ ! -e "$V/usr/bin/$first" ] && [ ! -L "$V/usr/bin/$first" ] || fail "unexpected link"
      else
        [ -L "$V/usr/bin/$first" ] || fail "missing first link"
      fi
      [ -f "$B/usr/bin/$first" ] && [ -f "$V/usr/bin/$second" ] &&
        [ ! -L "$V/usr/bin/$second" ] && [ ! -e "$B/usr/bin/$second" ] || fail "wrong partial state" ;;
    *)
      [ "$rc" = 1 ] || fail "expected preflight refusal"
      snapshot > "$w/after"
      diff -u "$w/before" "$w/after" || fail "volume changed" ;;
  esac
  count=$((count + 1))
done
echo "PASS: system-replace-sha256 ($count cases)"
