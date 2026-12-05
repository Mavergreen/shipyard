# platform: host-agnostic -- a shared renderer writes the Mavericks target volume commands as text.
# spec: tests/kext-facts-test.sh -- recognize the generated installer block using the staging renderer.
shipyard_kext_version_awk='f == 0 && (i = index($0, "<key>CFBundleVersion</key>")) { $0 = substr($0, i + 26); f = 1 } f && match($0, /<string>[^<]*<\/string>/) { print substr($0, RSTART + 8, RLENGTH - 17); exit }'

shipyard_kext_postinstall() (
  product=$1
  printf '_kx="$ROOT/usr/local/mavergreen/%s/libexec/mavergreen/kext-sig-exception"\n' "$product"
  printf '_kl="$ROOT/System/Library/Extensions/AppleKextExcludeList.kext/Contents/Info.plist"\n'
  printf '_kx_added=0\n'
  printf 'if [ -f "$_kl" ]; then\n'
  while read -r identifier path; do
    printf "  _kv=\"\$(awk '%s' \"\$ROOT/%s/Contents/Info.plist\" 2>/dev/null || :)\"\n" "$shipyard_kext_version_awk" "$path"
    printf '  if [ -n "$_kv" ] && sh "$_kx" add "$_kl" %s "$_kv"; then _kx_added=1; else echo "%s: could not list %s in $_kl; 10.9 loads it only with kext-dev-mode=1" >&2; fi\n' "$identifier" "$product" "$identifier"
  done
  printf 'fi\n'
  printf 'if [ "$_kx_added" = 1 ] && [ -z "$ROOT" ]; then /bin/launchctl stop com.apple.kextd 2>/dev/null || echo "%s: could not restart kextd; its kexts load from the next boot" >&2; fi\n' "$product"
  printf 'unset _kx _kl _kv _kx_added\n'
)
