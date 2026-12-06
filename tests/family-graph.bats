#!/usr/bin/env bats
# platform: host-agnostic

bats_require_minimum_version 1.5.0

setup() {
  GRAPH="$BATS_TEST_DIRNAME/../scripts/family-graph.sh"
  W="$(cd -P "$(mktemp -d "${TMPDIR:-/tmp}/family-graph-test.XXXXXX")" && pwd)"
  export MAVERGREEN_PRODUCT_NAMES="$W/product-names"
  : > "$MAVERGREEN_PRODUCT_NAMES"
  mkdir -p "$W/fam"
}
teardown() { rm -rf "$W"; }

reg() { for n in "$@"; do printf '%s dev.mavergreen.%s %s\n' "$n" "$n" "$n" >> "$MAVERGREEN_PRODUCT_NAMES"; done; }

declare_in() {
  r="$1"; shift
  mkdir -p "$W/fam/$r"
  { printf '# %s\n\n## Declared state\n- upstream: UPSTREAM_VERSION\n' "$r"
    for n in "$@"; do printf -- '- %s: pins/%s\n' "$n" "$n"; done
  } > "$W/fam/$r/INGREDIENTS.md"
}

@test "edges are consumer -> ingredient, sorted, one per pair" {
  reg app lib bottom
  declare_in app lib bottom
  declare_in lib bottom
  declare_in bottom
  run --separate-stderr sh "$GRAPH" --from-dir "$W/fam"
  [ "$status" -eq 0 ]
  [ "$output" = "app -> bottom
app -> lib
lib -> bottom
DIAMOND app: bottom via lib" ]
}

@test "a diamond names the shared ingredient and the one it comes through" {
  reg top left right bottom
  declare_in top left right
  declare_in left bottom
  declare_in right bottom
  declare_in bottom
  run --separate-stderr sh "$GRAPH" --from-dir "$W/fam"
  [ "$status" -eq 0 ]
  [[ "$output" != *DIAMOND* ]] || false
  declare_in top left bottom
  run --separate-stderr sh "$GRAPH" --from-dir "$W/fam"
  [[ "$output" == *"DIAMOND top: bottom via left"* ]] || false
}

@test "a cycle is printed once, rotated to start at its smallest name, and the tool ends" {
  reg a b c
  declare_in c a
  declare_in a b
  declare_in b c
  run --separate-stderr perl -e 'alarm 20; exec @ARGV' sh "$GRAPH" --from-dir "$W/fam"
  [ "$status" -eq 0 ]
  [ "$(printf '%s\n' "$output" | grep -c '^CYCLE')" -eq 1 ]
  [[ "$output" == *"CYCLE a -> b -> c -> a"* ]] || false
}

@test "a fixture family with a diamond and a cycle prints both" {
  reg app lib bottom x y
  declare_in app lib bottom
  declare_in lib bottom
  declare_in bottom
  declare_in x y
  declare_in y x
  run --separate-stderr perl -e 'alarm 20; exec @ARGV' sh "$GRAPH" --from-dir "$W/fam"
  [ "$status" -eq 0 ]
  [[ "$output" == *"DIAMOND app: bottom via lib"* ]] || false
  [[ "$output" == *"CYCLE x -> y -> x"* ]] || false
}

@test "a self-edge is a one-node cycle, and unregistered names are not edges" {
  reg solo
  declare_in solo solo cmake
  run --separate-stderr sh "$GRAPH" --from-dir "$W/fam"
  [ "$status" -eq 3 ]
  [[ "$output" == *"CYCLE solo -> solo"* ]] || false
  [[ "$output" != *cmake* ]] || false
  [ "$stderr" = "UNMAPPED solo: cmake" ]
}

@test "two products of one repo are one node" {
  printf 'p1 dev.mavergreen.p1 repo\np2 dev.mavergreen.p2 repo\nq dev.mavergreen.q other\n' > "$MAVERGREEN_PRODUCT_NAMES"
  mkdir -p "$W/fam/other" "$W/fam/repo"
  printf '## Declared state\n- upstream: V\n' > "$W/fam/repo/INGREDIENTS.md"
  printf '## Declared state\n- upstream: V\n- p1: a\n- p2: b\n' > "$W/fam/other/INGREDIENTS.md"
  run --separate-stderr sh "$GRAPH" --from-dir "$W/fam"
  [ "$output" = "other -> repo" ]
}

@test "a repo with no clone is skipped on stderr, the graph still prints, and the exit is 3" {
  reg a b
  declare_in a b
  run --separate-stderr sh "$GRAPH" --from-dir "$W/fam"
  [ "$status" -eq 3 ]
  [ "$output" = "a -> b" ]
  [[ "$stderr" == *"SKIP b: no clone"* ]] || false
}

@test "a clone with no INGREDIENTS.md is skipped on stderr" {
  reg a b
  declare_in a b
  mkdir -p "$W/fam/b"
  run --separate-stderr sh "$GRAPH" --from-dir "$W/fam"
  [ "$status" -eq 3 ]
  [ "$output" = "a -> b" ]
  [[ "$stderr" == *"SKIP b: no INGREDIENTS.md"* ]] || false
}

@test "a declared name the registry does not know is UNMAPPED on stderr and the exit is 3" {
  reg a b
  declare_in a b clang
  declare_in b
  run --separate-stderr sh "$GRAPH" --from-dir "$W/fam"
  [ "$status" -eq 3 ]
  [ "$output" = "a -> b" ]
  [ "$stderr" = "UNMAPPED a: clang" ]
}

@test "the default graph reads registered repositories and reports unavailable declarations" {
  reg app lib missing
  declare_in app lib unknown
  declare_in lib
  mkdir "$W/bin"
  export GRAPH_FIXTURES="$W/fam"
  cat > "$W/bin/gh" <<'SH'
#!/bin/sh
# platform: host-agnostic
[ "$#" -eq 4 ] && [ "$1" = api ] && [ "$2" = -H ] &&
  [ "$3" = 'Accept: application/vnd.github.raw' ] || exit 70
case "$4" in
  repos/Mavergreen/app/contents/INGREDIENTS.md) cat "$GRAPH_FIXTURES/app/INGREDIENTS.md" ;;
  repos/Mavergreen/lib/contents/INGREDIENTS.md) cat "$GRAPH_FIXTURES/lib/INGREDIENTS.md" ;;
  repos/Mavergreen/missing/contents/INGREDIENTS.md)
    printf '%s\n' 'gh: Not Found (HTTP 404)' >&2
    exit 1 ;;
  *) exit 70 ;;
esac
SH
  chmod +x "$W/bin/gh"
  export PATH="$W/bin:$PATH"

  run --separate-stderr sh "$GRAPH"
  [ "$status" -eq 3 ]
  [ "$output" = "app -> lib" ]
  [ "$stderr" = "UNMAPPED app: unknown
SKIP missing: no INGREDIENTS.md (HTTP 404)" ]
}

@test "everything read means exit 0 and a silent stderr" {
  reg a b
  declare_in a b
  declare_in b
  run --separate-stderr sh "$GRAPH" --from-dir "$W/fam"
  [ "$status" -eq 0 ]
  [ -z "$stderr" ]
}

@test "a malformed Declared state fails naming the repo" {
  reg a
  mkdir -p "$W/fam/a"
  printf '## Declared state\n- Bad Name: x\n' > "$W/fam/a/INGREDIENTS.md"
  run --separate-stderr sh "$GRAPH" --from-dir "$W/fam"
  [ "$status" -eq 1 ]
  [[ "$stderr" == "family-graph: a: "* ]] || false
}

@test "usage errors exit 2" {
  run --separate-stderr sh "$GRAPH" --bogus
  [ "$status" -eq 2 ]
  run --separate-stderr sh "$GRAPH" --from-dir "$W/nope"
  [ "$status" -eq 2 ]
}

@test "malformed registry prevents a complete graph" {
  reg app lib
  declare_in app lib
  declare_in lib
  printf 'lib dev.mavergreen.duplicate other\n' >> "$MAVERGREEN_PRODUCT_NAMES"
  run --separate-stderr sh "$GRAPH" --from-dir "$W/fam"
  [ "$status" -eq 1 ]
  [ -z "$output" ]
  [[ "$stderr" == *"duplicate short name: lib"* ]] || false
}

@test "graph-shared is registered at the graph operation" {
  sh "$BATS_TEST_DIRNAME/../scripts/policy-check.sh" --list |
    awk -F '\t' '$1=="graph-shared" && $2=="implemented" {n++} END{exit n!=1}'
}
