# platform: host-agnostic
bats_require_minimum_version 1.5.0

# spec: scripts/require_key_scan.sh -- the publisher requires a completed scan for its exact signed distribution and run attempt.
setup() {
  ROOT="$(cd "$BATS_TEST_DIRNAME/.." && pwd)"
  T="$BATS_TEST_TMPDIR"
  mkdir -p "$T/dist" "$T/record" "$T/logs"
  echo notes > "$T/dist/RELEASE_NOTES.md"
  echo 'finished build' > "$T/logs/build.log"
  GITHUB_RUN_ID=123; GITHUB_RUN_ATTEMPT=2
  export GITHUB_RUN_ID GITHUB_RUN_ATTEMPT
  KEY=$(head -c 96 /dev/urandom | base64 | tr -d '\n')
}
gate() { sh "$ROOT/scripts/require_key_scan.sh" "$T/dist" "$T/record"; }
signed() { printf '<enclosure url="u" sparkle:edSignature="c2ln" length="1" />\n' > "$T/dist/appcast.xml"; }
scan() { SPARKLE_PRIVATE_KEY="$KEY" sh "$ROOT/scripts/policy/key-scan-record.sh" scan "$T/logs" "$T/dist" "$T/record/sparkle-key-scan.txt"; }

@test "an unsigned release needs no scan and says nothing" {
  run gate
  [ "$status" -eq 0 ]
  [ -z "$output" ]
}

@test "a signed release with the scan's record passes, and shows it" {
  signed
  run scan
  [ "$status" -eq 0 ]
  run gate
  [ "$status" -eq 0 ]
  [[ "$output" == *"scanned 1 finished job log(s) and 2 release file(s) of run 123 attempt 2"* ]] || false
}

@test "arbitrary nonempty text is not a scan record" {
  signed
  echo 'claimed scan' > "$T/record/sparkle-key-scan.txt"
  run gate
  [ "$status" -ne 0 ]
}

@test "a missing distribution cannot masquerade as unsigned" {
  mv "$T/dist" "$T/missing"
  run gate
  [ "$status" -eq 2 ]
}

@test "same-size content changes and another attempt invalidate the scan" {
  signed
  scan
  GITHUB_RUN_ATTEMPT=3 run gate
  [ "$status" -ne 0 ]
  GITHUB_RUN_ID=124 run gate
  [ "$status" -ne 0 ]
  echo other > "$T/dist/RELEASE_NOTES.md"
  run gate
  [ "$status" -ne 0 ]
}

@test "a key fragment blocks evidence creation" {
  signed
  printf '%s\n' "$KEY" > "$T/logs/build.log"
  run scan
  [ "$status" -eq 1 ]
  [ ! -e "$T/record/sparkle-key-scan.txt" ]
}

@test "logs-only failure scan still produces a record" {
  rm "$T/dist/RELEASE_NOTES.md"
  run scan
  [ "$status" -eq 0 ]
  [ -s "$T/record/sparkle-key-scan.txt" ]
}

@test "release files changed during a clean scan leave no evidence" {
  signed
  mkdir "$T/bin"
  real_python=$(command -v python3)
  cat > "$T/bin/python3" <<EOF
#!/bin/sh
"$real_python" "\$@" || exit "\$?"
printf 'other\n' > "$T/dist/RELEASE_NOTES.md"
EOF
  chmod +x "$T/bin/python3"
  PATH="$T/bin:$PATH" run scan
  [ "$status" -eq 2 ]
  [ ! -e "$T/record/sparkle-key-scan.txt" ]
}

@test "a signed release with no scan record is refused, naming what to add" {
  signed
  run gate
  [ "$status" -eq 1 ]
  [[ "$output" == *"::error::"* ]] || false
  [[ "$output" == *"scan-for-key.yml"* ]] || false
}
