#!/usr/bin/env bats
# platform: host-agnostic
# spec: scripts/assert_appcast_upgradeable.sh -- exercise the updater's numeric comparison domain against local release tags.

setup() {
  GATE="$BATS_TEST_DIRNAME/../scripts/assert_appcast_upgradeable.sh"
  WORK="$(mktemp -d "${TMPDIR:-/tmp}/appcast_upgradeable_test.XXXXXX")"
  REPO="$WORK/repo"; mkdir -p "$REPO"
  git -C "$REPO" init -q
  git -C "$REPO" config user.email t@t; git -C "$REPO" config user.name t
  git -C "$REPO" commit -q --allow-empty -m init
  git -C "$REPO" tag 1.102.0-mavericks.6
  git -C "$REPO" tag 1.102.0-mavericks.7
}
teardown() { [ -n "${WORK:-}" ] && rm -rf "$WORK"; }

# spec: scripts/gen_appcast.sh -- the appcast carries the key in the sparkle:version element.
appcast() {
  f="$WORK/appcast.xml"
  printf '<rss><channel><item><sparkle:version>%s</sparkle:version></item></channel></rss>\n' "$1" > "$f"
  echo "$f"
}

@test "numeric and greater than the highest prior tag: passes" {
  run sh -c "cd '$REPO' && sh '$GATE' --appcast '$(appcast 1.102.0.8)' --version 1.102.0-mavericks.8"
  [ "$status" -eq 0 ]
  echo "$output" | grep -q '> previous 1.102.0.7'
}

@test "a newer numeric key must match the shared release version" {
  run sh -c "cd '$REPO' && sh '$GATE' --appcast '$(appcast 1.102.0.9)' --version 1.102.0-mavericks.8"
  [ "$status" -eq 1 ]
  echo "$output" | grep -q 'does not match release 1.102.0-mavericks.8 comparison key 1.102.0.8'
}

@test "first release must use an orderable release version" {
  empty="$WORK/prerelease"; mkdir -p "$empty"; git -C "$empty" init -q
  run sh -c "cd '$empty' && sh '$GATE' --appcast '$(appcast 1.2.3.1)' --version 1.2.3rc1"
  [ "$status" -eq 1 ]
  echo "$output" | grep -q 'not purely dotted-numeric'
}

@test "the shipped bug shape (sparkle:version still carries -mavericks.N): rejected" {
  run sh -c "cd '$REPO' && sh '$GATE' --appcast '$(appcast 1.102.0-mavericks.8)' --version 1.102.0-mavericks.8"
  [ "$status" -ne 0 ]
  echo "$output" | grep -q 'not purely dotted-numeric'
}

@test "numeric but not greater (re-cut an existing N): rejected" {
  run sh -c "cd '$REPO' && sh '$GATE' --appcast '$(appcast 1.102.0.7)' --version 1.102.0-mavericks.7x"
  [ "$status" -ne 0 ]
  echo "$output" | grep -q 'does NOT order after previous'
}

@test "lower than the highest prior tag: rejected" {
  run sh -c "cd '$REPO' && sh '$GATE' --appcast '$(appcast 1.102.0.6)' --version 1.102.0-mavericks.6x"
  [ "$status" -ne 0 ]
}

@test "N=10 beats N=9 (numeric, not lexical): passes" {
  git -C "$REPO" tag 1.102.0-mavericks.9
  run sh -c "cd '$REPO' && sh '$GATE' --appcast '$(appcast 1.102.0.10)' --version 1.102.0-mavericks.10"
  [ "$status" -eq 0 ]
  echo "$output" | grep -q '> previous 1.102.0.9'
}

@test "first release (no prior tags): skips ordering, but says so" {
  empty="$WORK/empty"; mkdir -p "$empty"; git -C "$empty" init -q
  run sh -c "cd '$empty' && sh '$GATE' --appcast '$(appcast 1.0.0.1)' --version 1.0.0-mavericks.1"
  [ "$status" -eq 0 ]
  echo "$output" | grep -q 'first release'
}

@test "not a git checkout: fails rather than skipping silently" {
  run sh -c "cd '$WORK' && sh '$GATE' --appcast '$(appcast 1.0.0.1)' --version 1.0.0-mavericks.1"
  [ "$status" -ne 0 ]
  echo "$output" | grep -q 'refusing to skip silently'
}

# spec: .github/workflows/release.yml -- shipyard's v*.*.* tag scope includes versioned releases and excludes its moving major tag.

@test "default scope ignores v-tags (--tag-glob is opt-in; default behaviour unchanged)" {
  empty="$WORK/vonly"; mkdir -p "$empty"; git -C "$empty" init -q
  git -C "$empty" config user.email t@t; git -C "$empty" config user.name t
  git -C "$empty" commit -q --allow-empty -m init
  git -C "$empty" tag v1.0.135
  run sh -c "cd '$empty' && sh '$GATE' --appcast '$(appcast 1.0.0.1)' --version 1.0.0-mavericks.1"
  [ "$status" -eq 0 ]
  echo "$output" | grep -q 'first release'
}

@test "default scope still skips a stray v-prefixed twin of a -mavericks.N tag" {
  # spec: scripts/assert_appcast_upgradeable.sh -- legacy twin tags with a leading v stay outside the default scope.
  git -C "$REPO" tag v1.102.0-mavericks.8
  run sh -c "cd '$REPO' && sh '$GATE' --appcast '$(appcast 1.102.0.8)' --version 1.102.0-mavericks.8"
  [ "$status" -eq 0 ]
  echo "$output" | grep -q '> previous 1.102.0.7'
}

@test "--tag-glob: a higher previous v-tag rejects the release" {
  git -C "$REPO" tag v1.0.134; git -C "$REPO" tag v1.0.135
  run sh -c "cd '$REPO' && sh '$GATE' --appcast '$(appcast 1.0.134)' --version v1.0.134x --tag-glob 'v*.*.*'"
  [ "$status" -ne 0 ]
  echo "$output" | grep -q 'does NOT order after previous 1.0.135 (from tag v1.0.135)'
}

@test "--tag-glob: a lower previous v-tag passes, naming the previous tag" {
  git -C "$REPO" tag v1.0.134; git -C "$REPO" tag v1.0.135
  run sh -c "cd '$REPO' && sh '$GATE' --appcast '$(appcast 1.0.136)' --version v1.0.136 --tag-glob 'v*.*.*'"
  [ "$status" -eq 0 ]
  echo "$output" | grep -q '> previous 1.0.135 (tag v1.0.135)'
}

@test "--tag-glob: numeric, not lexical (v1.0.10 beats v1.0.9)" {
  git -C "$REPO" tag v1.0.9; git -C "$REPO" tag v1.0.10
  run sh -c "cd '$REPO' && sh '$GATE' --appcast '$(appcast 1.0.9)' --version v1.0.9x --tag-glob 'v*.*.*'"
  [ "$status" -ne 0 ]
  echo "$output" | grep -q 'previous 1.0.10 (from tag v1.0.10)'
}

@test "--tag-glob: --version equal to an existing v-tag is excluded (a re-run compares to its predecessor)" {
  git -C "$REPO" tag v1.0.134; git -C "$REPO" tag v1.0.135
  run sh -c "cd '$REPO' && sh '$GATE' --appcast '$(appcast 1.0.135)' --version v1.0.135 --tag-glob 'v*.*.*'"
  [ "$status" -eq 0 ]
  echo "$output" | grep -q '> previous 1.0.134 (tag v1.0.134)'
}

@test "--tag-glob 'v*.*.*': the moving major tag v1 is not a release" {
  git -C "$REPO" tag v1
  run sh -c "cd '$REPO' && sh '$GATE' --appcast '$(appcast 1.0.1)' --version v1.0.1 --tag-glob 'v*.*.*'"
  [ "$status" -eq 0 ]
  echo "$output" | grep -q 'first release'
  ! echo "$output" | grep -q 'tag v1)' || false
}

@test "--tag-glob: the -mavericks.N tags of the default scope are out of scope" {
  git -C "$REPO" tag v1.0.5
  run sh -c "cd '$REPO' && sh '$GATE' --appcast '$(appcast 1.0.6)' --version v1.0.6 --tag-glob 'v*.*.*'"
  [ "$status" -eq 0 ]
  echo "$output" | grep -q '> previous 1.0.5 (tag v1.0.5)'
}

@test "--tag-glob with no matching tags: first release, and says which scope" {
  run sh -c "cd '$REPO' && sh '$GATE' --appcast '$(appcast 1.0.1)' --version v1.0.1 --tag-glob 'v*.*.*'"
  [ "$status" -eq 0 ]
  echo "$output" | grep -q "first release"
  echo "$output" | grep -q "v\*\.\*\.\*"
}

@test "--tag-glob and --upstream-glob together: refused as ambiguous" {
  run sh -c "cd '$REPO' && sh '$GATE' --appcast '$(appcast 1.0.1)' --version v1.0.1 --tag-glob 'v*.*.*' --upstream-glob '1.26.*'"
  [ "$status" -eq 2 ]
  echo "$output" | grep -q 'not both'
}

@test "OpenSSH pN does not make a previously shipped comparison key disappear" {
  git -C "$REPO" tag 9.9p2-mavericks.4
  run sh -c "cd '$REPO' && sh '$GATE' --appcast '$(appcast 9.9.2.4)' --version 9.9p2-mavericks.5 --upstream-glob '9.*'"
  [ "$status" -eq 1 ]
  echo "$output" | grep -q 'does NOT order after previous 9.9.2.4 (from tag 9.9p2-mavericks.4)'
}

@test "OpenSSH comparison orders patch bumps before packaging bumps across releases" {
  git -C "$REPO" tag 9.9p2-mavericks.9
  git -C "$REPO" tag 9.9p3-mavericks.1
  run sh -c "cd '$REPO' && sh '$GATE' --appcast '$(appcast 9.9.4.1)' --version 9.9p4-mavericks.1 --upstream-glob '9.*'"
  [ "$status" -eq 0 ]
  echo "$output" | grep -q '> previous 9.9.3.1 (tag 9.9p3-mavericks.1)'
}
