# platform: host-agnostic
bats_require_minimum_version 1.5.0

# platform: a shell trace prints expanded arguments, and Actions masks only the full secret.
# spec: scripts/sign_and_appcast.sh -- record the stub signer's inputs with a throwaway key.
setup() {
  ROOT="$(cd "$BATS_TEST_DIRNAME/.." && pwd)"
  T="$BATS_TEST_TMPDIR"
  KEY="$(head -c 96 /dev/urandom | base64 | tr -d '\n')"
  cat > "$T/sign" <<EOF
#!/bin/sh
printf '%s\n' "\$*" > "$T/signer-argv"
if printenv SPARKLE_PRIVATE_KEY >/dev/null;then : > "$T/signer-key-env";fi
cat > "$T/signer-stdin"
echo c3R1YnNpZ25hdHVyZWZvcnRlc3Rpbmdvbmx5QUFBQUFBQUFBQUFBQUFBQUFBQUFBQT09
EOF
  chmod +x "$T/sign"
  cat > "$T/ed25519-verify" <<EOF
#!/bin/sh
if printenv SPARKLE_PRIVATE_KEY >/dev/null;then : > "$T/verifier-key-env";fi
exit 0
EOF
  chmod +x "$T/ed25519-verify"
  printf 'dummy pkg bytes\n' > "$T/x.pkg"
  printf '## Notes\n\n- thing\n' > "$T/notes.md"
}

sign_and_appcast() {  # [sh flags...] -- the rest of the args are sign_and_appcast.sh's
  sh "$@" "$ROOT/scripts/sign_and_appcast.sh" --signer "$T/sign" --product openssh --feed-dir "$T/feeds" \
    --channel-title "Test Channel" \
    --version 1.2.3 --pkg-url "https://example.invalid/x.pkg" --notes-file "$T/notes.md" \
    --pkg "$T/x.pkg" --pubkey stub < /dev/null
}

# spec: scripts/sign_and_appcast.sh -- check each 16-character window of the throwaway key.
refute_key_in() {  # TEXT
  local i
  for ((i = 0; i + 16 <= ${#KEY}; i++)); do
    [[ "$1" != *"${KEY:i:16}"* ]] || { echo "key material at offset $i" >&2; return 1; }
  done
}

@test "the signer gets the key on stdin, and never on its command line" {
  SPARKLE_PRIVATE_KEY="$KEY" run sign_and_appcast
  [ "$status" -eq 0 ]
  [ "$(cat "$T/signer-stdin")" = "$KEY" ]
  refute_key_in "$(cat "$T/signer-argv")"
  [[ "$(cat "$T/signer-argv")" == "-f - "* ]] || false
}

@test "the signer and verifier never inherit the signing key in their environments" {
  SPARKLE_PRIVATE_KEY="$KEY" run sign_and_appcast
  [ "$status" -eq 0 ]
  [ ! -e "$T/signer-key-env" ]
  [ ! -e "$T/verifier-key-env" ]
}

@test "under sh -x, nothing sign_and_appcast.sh prints or traces carries a piece of the key" {
  SPARKLE_PRIVATE_KEY="$KEY" run sign_and_appcast -x
  [ "$status" -eq 0 ]
  [[ "$output" == *"sparkle:edSignature"* ]] || false   # it really ran, traced, to the end
  refute_key_in "$output"
  refute_key_in "$(cat "$T/feeds/openssh.xml")"
}

@test "an unset key is refused, before anything is signed" {
  run env -i PATH="$PATH" sh "$ROOT/scripts/sign_and_appcast.sh" --signer "$T/sign" \
    --product openssh --feed-dir "$T/feeds" \
    --channel-title C --version 1.2.3 --pkg-url https://example.invalid/x.pkg \
    --notes-file "$T/notes.md" --pkg "$T/x.pkg"
  [ "$status" -ne 0 ]
  [[ "$output" == *"SPARKLE_PRIVATE_KEY"* ]] || false
  [ ! -e "$T/signer-argv" ]
  [ ! -e "$T/feeds/openssh.xml" ]
}

@test "an empty key is refused, before anything is signed" {
  SPARKLE_PRIVATE_KEY= run sign_and_appcast
  [ "$status" -ne 0 ]
  [[ "$output" == *"SPARKLE_PRIVATE_KEY"* ]] || false
  [ ! -e "$T/signer-argv" ]
}
