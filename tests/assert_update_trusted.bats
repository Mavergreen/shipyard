# platform: host-agnostic -- the fixture pkgs are built with build_component_pkg.sh and set_install_floor.sh, and read with stevedore
bats_require_minimum_version 1.5.0
load lib/sparkle_pkg

# spec: scripts/assert_update_trusted.sh -- verify the shipped key through local feed and enclosure fixtures.
setup() {
  ROOT="$(cd "$BATS_TEST_DIRNAME/.." && pwd)"
  T="$BATS_TEST_TMPDIR"
  KOLD='b2xkLWtleS1vbGQta2V5LW9sZC1rZXktb2xkLWtleS0='
  KNEW='bmV3LWtleS1uZXcta2V5LW5ldy1rZXktbmV3LWtleS0='
  KOTHER='b3RoZXIta2V5LW90aGVyLWtleS1vdGhlci1rZXktb3Q='
  FEED="file://$T/appcast.xml"
  mkverifier "$T/verify"
}

trusted() {  # PKG SIGNATURE [extra args]
  local pkg="$1" sig="$2"; shift 2
  sh "$ROOT/scripts/assert_update_trusted.sh" --pkg "$pkg" --signature "$sig" --verifier "$T/verify" "$@"
}
# spec: scripts/assert_update_trusted.sh -- the selected feed enclosure supplies the installed key.
live_release() {  # KEY
  mkpkg "$T/prev.pkg" "$1" "$FEED" TestUpdater
  mkfeed "$T/appcast.xml" "file://$T/prev.pkg"
}

@test "first release (no live feed yet): signed by the key the new updater ships -> trusted" {
  mkpkg "$T/new.pkg" "$KNEW" "$FEED" TestUpdater
  run --separate-stderr trusted "$T/new.pkg" "signed-by:$KNEW"
  [ "$status" -eq 0 ]
  [[ "$stderr" == *"first release"* ]] || false
  [ -z "$output" ]
}

@test "first release: signed by any other key -> refused, the secret does not match the updater" {
  mkpkg "$T/new.pkg" "$KNEW" "$FEED" TestUpdater
  run --separate-stderr trusted "$T/new.pkg" "signed-by:$KOTHER"
  [ "$status" -eq 1 ]
  [[ "$stderr" == *"$KNEW"* ]] || false
}

@test "steady state: signed by the key installed updaters trust -> trusted" {
  live_release "$KOLD"
  mkpkg "$T/new.pkg" "$KOLD" "$FEED" TestUpdater
  run --separate-stderr trusted "$T/new.pkg" "signed-by:$KOLD"
  [ "$status" -eq 0 ]
}

@test "a key change with no bridge release -> refused, installed clients still trust the old key" {
  live_release "$KOLD"
  mkpkg "$T/new.pkg" "$KNEW" "$FEED" TestUpdater
  run --separate-stderr trusted "$T/new.pkg" "signed-by:$KNEW"
  [ "$status" -eq 1 ]
  [[ "$stderr" == *"$KOLD"* ]] || false
}

@test "a bridge release (signed by the old key, shipping a new one) -> trusted, and says what's next" {
  live_release "$KOLD"
  mkpkg "$T/new.pkg" "$KNEW" "$FEED" TestUpdater
  run --separate-stderr trusted "$T/new.pkg" "signed-by:$KOLD"
  [ "$status" -eq 0 ]
  [[ "$stderr" == *"$KNEW"* ]] || false
  [[ "$stderr" == *"next release"* ]] || false
}

@test "--allow-key-change lets a hard key change through, signed by the new key and nothing else" {
  live_release "$KOLD"
  mkpkg "$T/new.pkg" "$KNEW" "$FEED" TestUpdater
  run --separate-stderr trusted "$T/new.pkg" "signed-by:$KNEW" --allow-key-change --key-change-reason 'Fixture retires clients on the old feed'
  [ "$status" -eq 0 ]
  [[ "$stderr" == *"will not accept"* ]] || false
  [[ "$stderr" == *"Fixture retires clients on the old feed"* ]] || false
  run --separate-stderr trusted "$T/new.pkg" "signed-by:$KOTHER" --allow-key-change --key-change-reason 'Fixture retires clients on the old feed'
  [ "$status" -eq 1 ]
}

@test "a hard key change requires a nonblank documented reason" {
  live_release "$KOLD"
  mkpkg "$T/new.pkg" "$KNEW" "$FEED" TestUpdater
  run --separate-stderr trusted "$T/new.pkg" "signed-by:$KNEW" --allow-key-change
  [ "$status" -eq 2 ]
  [[ "$stderr" == *"--key-change-reason"* ]] || false
  run --separate-stderr trusted "$T/new.pkg" "signed-by:$KNEW" --allow-key-change --key-change-reason '   '
  [ "$status" -eq 2 ]
  [[ "$stderr" == *"--key-change-reason"* ]] || false
  run --separate-stderr trusted "$T/new.pkg" "signed-by:$KNEW" --allow-key-change --key-change-reason $'Fixture reason\nsecond line'
  [ "$status" -eq 2 ]
  [[ "$stderr" == *"--key-change-reason"* ]] || false
}

@test "a pkg with no updater is refused, unless --pubkey names the key clients trust" {
  mkpkg "$T/new.pkg"
  run --separate-stderr trusted "$T/new.pkg" "signed-by:$KOLD"
  [ "$status" -eq 1 ]
  [[ "$stderr" == *"--pubkey"* ]] || false
  run --separate-stderr trusted "$T/new.pkg" "signed-by:$KOLD" --pubkey "$KOLD"
  [ "$status" -eq 0 ]
  run --separate-stderr trusted "$T/new.pkg" "signed-by:$KOTHER" --pubkey "$KOLD"
  [ "$status" -eq 1 ]
}

@test "an explicit public key cannot bypass the packaged updater's live trust" {
  live_release "$KOLD"
  mkpkg "$T/new.pkg" "$KNEW" "$FEED" TestUpdater
  run --separate-stderr trusted "$T/new.pkg" "signed-by:$KNEW" --pubkey "$KNEW"
  [ "$status" -eq 1 ]
  [[ "$stderr" == *"--pubkey is only for a package without a Sparkle updater"* ]] || false
}

@test "an unreadable package cannot use the no-updater key route" {
  printf 'not an installer package\n' > "$T/new.pkg"
  run --separate-stderr trusted "$T/new.pkg" "signed-by:$KOLD" --pubkey "$KOLD"
  [ "$status" -eq 1 ]
  [[ "$stderr" == *"cannot determine the packaged updater"* ]] || false
}

# spec: scripts/assert_update_trusted.sh -- an unreadable live feed cannot establish first release.
@test "a feed that cannot be read (as opposed to one that does not exist) fails closed" {
  mkpkg "$T/new.pkg" "$KNEW" "http://127.0.0.1:9/appcast.xml" TestUpdater
  SHIPYARD_FETCH_BACKOFF=0 run --separate-stderr trusted "$T/new.pkg" "signed-by:$KNEW"
  [ "$status" -eq 1 ]
  [[ "$stderr" == *"cannot read"* ]] || false
}

@test "a feed URL that answers 404 is a first release" {
  mkdir -p "$T/stub"
  printf '#!/bin/sh\nprintf 404\nexit 22\n' > "$T/stub/curl"
  chmod +x "$T/stub/curl"
  mkpkg "$T/new.pkg" "$KNEW" "https://example.invalid/appcast.xml" TestUpdater
  PATH="$T/stub:$PATH" run --separate-stderr trusted "$T/new.pkg" "signed-by:$KNEW"
  [ "$status" -eq 0 ]
  [[ "$stderr" == *"first release"* ]] || false
}

@test "a feed that answers 503 once is retried, and the retry line still reaches stderr" {
  live_release "$KOLD"
  mkpkg "$T/new.pkg" "$KOLD" "$FEED" TestUpdater
  mkdir -p "$T/stub"
  printf '#!/bin/sh\nif [ ! -e "%s/stub/once" ]; then : > "%s/stub/once"; printf 503; exit 22; fi\nexec "%s" "$@"\n' \
    "$T" "$T" "$(command -v curl)" > "$T/stub/curl"
  chmod +x "$T/stub/curl"
  PATH="$T/stub:$PATH" SHIPYARD_FETCH_BACKOFF=0 run --separate-stderr trusted "$T/new.pkg" "signed-by:$KOLD"
  [ "$status" -eq 0 ]
  [[ "$stderr" == *"shipyard_curl: $FEED: HTTP 503; retry 1 of 5 in 2s"* ]] || false
  [[ "$stderr" == *"the key installed updaters trust"* ]] || false
}

@test "a feed that answers 503 every time fails closed after the retries" {
  mkdir -p "$T/stub"
  printf '#!/bin/sh\nprintf 503\nexit 22\n' > "$T/stub/curl"
  chmod +x "$T/stub/curl"
  mkpkg "$T/new.pkg" "$KNEW" "https://example.invalid/appcast.xml" TestUpdater
  PATH="$T/stub:$PATH" SHIPYARD_FETCH_BACKOFF=0 run --separate-stderr trusted "$T/new.pkg" "signed-by:$KNEW"
  [ "$status" -eq 1 ]
  [[ "$stderr" == *"HTTP 503"*"giving up after 5 tries"* ]] || false
}

@test "a live feed that offers no enclosure fails closed" {
  printf '<rss><channel><item></item></channel></rss>\n' > "$T/appcast.xml"
  mkpkg "$T/new.pkg" "$KNEW" "$FEED" TestUpdater
  run --separate-stderr trusted "$T/new.pkg" "signed-by:$KNEW"
  [ "$status" -eq 1 ]
  [[ "$stderr" == *"enclosure"* ]] || false
}

@test "a live feed with multiple enclosure candidates fails closed" {
  live_release "$KOLD"
  mkpkg "$T/new.pkg" "$KOLD" "$FEED" TestUpdater
  printf '<rss><channel><item><enclosure url="file://%s/prev.pkg"/><enclosure url="file://%s/other.pkg"/></item></channel></rss>\n' "$T" "$T" > "$T/appcast.xml"
  run --separate-stderr trusted "$T/new.pkg" "signed-by:$KOLD"
  [ "$status" -eq 1 ]
  [[ "$stderr" == *"no unique readable enclosure"* ]] || false
}

@test "a duplicate URL attribute cannot supply a live package" {
  live_release "$KOLD"
  mkpkg "$T/new.pkg" "$KOLD" "$FEED" TestUpdater
  printf '<rss><channel><item><enclosure url="file://%s/prev.pkg" url="file://%s/other.pkg"/></item></channel></rss>\n' "$T" "$T" > "$T/appcast.xml"
  run --separate-stderr trusted "$T/new.pkg" "signed-by:$KOLD"
  [ "$status" -eq 1 ]
  [[ "$stderr" == *"no unique readable enclosure"* ]] || false
}

@test "an enclosure outside a channel item cannot supply a live package" {
  live_release "$KOLD"
  mkpkg "$T/new.pkg" "$KOLD" "$FEED" TestUpdater
  printf '<rss><channel><enclosure url="file://%s/prev.pkg"/><item/></channel></rss>\n' "$T" > "$T/appcast.xml"
  run --separate-stderr trusted "$T/new.pkg" "signed-by:$KOLD"
  [ "$status" -eq 1 ]
  [[ "$stderr" == *"no unique readable enclosure"* ]] || false
}

@test "XML resolves a readable URL and ignores enclosure lookalikes in notes" {
  live_release "$KOLD"
  mkpkg "$T/new.pkg" "$KOLD" "$FEED" TestUpdater
  mv "$T/prev.pkg" "$T/prev&a.pkg"
  printf '<rss><channel><item><!-- <enclosure url="invalid"/> --><description><![CDATA[<enclosure url="invalid"/>]]></description><enclosure\n url="file://%s/prev&amp;a.pkg"/></item></channel></rss>\n' "$T" > "$T/appcast.xml"
  run --separate-stderr trusted "$T/new.pkg" "signed-by:$KOLD"
  [ "$status" -eq 0 ]
}

@test "unreadable live pkg fails closed" {
  printf 'not a pkg\n' > "$T/prev.pkg"
  mkfeed "$T/appcast.xml" "file://$T/prev.pkg"
  mkpkg "$T/new.pkg" "$KNEW" "$FEED" TestUpdater
  run --separate-stderr trusted "$T/new.pkg" "signed-by:$KNEW"
  [ "$status" -eq 1 ]
  [[ "$stderr" == *"no readable Sparkle updater"* ]] || false
  [[ "$stderr" != *"first release"* ]] || false
}

@test "a live pkg whose updater trusts no key fails closed" {
  mkpkg "$T/prev.pkg"
  mkfeed "$T/appcast.xml" "file://$T/prev.pkg"
  mkpkg "$T/new.pkg" "$KNEW" "$FEED" TestUpdater
  run --separate-stderr trusted "$T/new.pkg" "signed-by:$KNEW"
  [ "$status" -eq 1 ]
  [[ "$stderr" == *"no readable Sparkle updater"* ]] || false
}

@test "a live pkg that cannot be downloaded fails closed" {
  mkfeed "$T/appcast.xml" "file://$T/missing.pkg"
  mkpkg "$T/new.pkg" "$KNEW" "$FEED" TestUpdater
  SHIPYARD_FETCH_BACKOFF=0 run --separate-stderr trusted "$T/new.pkg" "signed-by:$KNEW"
  [ "$status" -eq 1 ]
  [[ "$stderr" == *"cannot download"* ]] || false
}

@test "requires --pkg, --signature and --verifier" {
  mkpkg "$T/new.pkg" "$KNEW" "$FEED" TestUpdater
  run --separate-stderr sh "$ROOT/scripts/assert_update_trusted.sh" --pkg "$T/new.pkg" --signature x
  [ "$status" -eq 2 ]
}
