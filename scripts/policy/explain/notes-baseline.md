# notes-baseline

State: implemented in the shared release notes operation.

The registered renderer chooses the previous tag for the declared release line and compares it using the shared version library. Missing tag evidence blocks generation when the release implies a baseline.

Existing or intended home: `scripts/release-notes.sh`. Tier: operation.

## Source context

These are source contexts for this named contract. Composite units also map to
other contracts; their other clauses are outside this contract. The source ledger
records those bindings. Implementation state above remains authoritative.

### release-notes:10 (1644–1657)

Binding: Finding: notes-bounded/notes-baseline: --line is actual tag prefix, not short ID; unmatched glob fatal for repackage with actionable fix, new upstream mavericks.1 exempt; verify tag shape.

> - **`--line` takes the prefix the TAGS carry, not the repo's own product id or any other per-repo
>   identifier.** golang's product id is `126` (tree `/usr/local/mavergreen/go126`), but its release
>   tags are `1.26.7-mavericks.N`, so `--line` must be `1.26` (derived in `release.yml` as
>   `printf '%s' "$VER" | cut -d. -f1,2`) — the identifier used elsewhere (`126`) matches nothing against
>   `previous-release-tag.sh`'s glob (it compares to real tags like `1.26.*-mavericks.*`). **An unmatched
>   glob is now fatal for a repackage**, not a silent drop: `release-notes.sh` refuses to ship a
>   repackage with no compare link and no ingredient section, naming the fix in the failure ("pass the
>   prefix the tags actually carry (1.26, not 126)") rather than publishing a body that only looks
>   complete because the title and `### What changed` are still there. (A brand-new upstream,
>   `-mavericks.1`, has no baseline to be missing and is unaffected.) clang's `--line 22`
>   (`${CLANG_LINE:-22}`) is correct only because its own tags happen to start `22.1.1-…` — the directory
>   name and the version prefix coincide there by chance, not by rule. This bit the migration plan itself
>   before it was corrected against the real tags; verify a line's actual tag shape, never assume it
>   matches its directory name.

### release-notes:44 (1863–1877)

Binding: Finding: notes-release-reason/notes-baseline: self-upstream first/same-date ingredient/packaging/new release wording conditioned on changes and moved pins, compare URL only known repo, fail false first release when version/API implies history; port no-change wording with changes and no pin/patch.

> - **REQUIRED: a self-upstream release says why it was cut**, mirroring a port's repackage wording:
>   `- First release of <product> <version>.` with no earlier release; for a `YYYYMMDD.N` version on
>   the same date as the previous one, `- Rebuilt because build ingredients moved (below); no change to
>   <product> itself.` when a pin moved, else `- Repackage of <product> <date>; packaging changes only.`;
>   with `changes/` present, a pin that moved gives `- Rebuilt because build ingredients moved (below).`
>   (the changes say what changed in the product), and none gives the `New release` line below;
>   otherwise `- New release of <product> <version> (was <prev>).` and a
>   `[Changes since <prev>](https://github.com/<owner>/<repo>/compare/<prev tag>...<tag>)` line, the
>   repo from `GITHUB_REPOSITORY`, else the registry entry for the lowercased product noun; with
>   neither, the link line is left out rather than guessed. It used to say "Release of <product>
>   <version>." for every one, so an ingredient-only repackage read like new code. "First release" is
>   a claim, so a checkout with no tags at all stops instead of making it when the repo evidently has
>   earlier releases: a `YYYYMMDD.N` with N > 1, or, in CI, any release `gh release list` finds.
>   A port with `changes/` and no moved pin or patch says
>   `- Built on upstream <product> <upstream> (no upstream change).` instead.

### release-notes:45 (1878–1891)

Binding: Finding: notes-baseline/comparison-shared: generator derives self-upstream tag glob, no repo --tag-glob for notes; strip leading v only under tag-glob so default port tags do not collide.

> - **A self-upstream repo gets a real baseline too, via `--tag-glob`.**
>   `previous-release-tag.sh`'s default glob is `*-mavericks.*`, which never matches a self-upstream
>   repo's own tags — shipyard (`vX.Y.Z`), porthole (`YYYYMMDD.N`), magic-trackpad2 (`vX.Y.Z`) — so those
>   three used to get neither a compare link nor a `### Build ingredients` section, even where a real one
>   existed: porthole has four Renovate-tracked ingredient pins (skalibs, s6, the Debian base image,
>   xpra — see its `INGREDIENTS.md`) its own generated notes could never have named. `--tag-glob PATTERN`
>   takes a tag shape verbatim instead of the `<upstream>-mavericks.*` shape every ported repo carries.
>   **No repo passes it for notes**: `release-notes.sh` derives the glob from the tag being published
>   (`v*.*.*` for `vX.Y.Z`, `[0-9]*` for porthole's `YYYYMMDD.N`) and calls `previous-release-tag.sh`
>   itself, so all three got a baseline with no per-repo change. The `--tag-glob 'v*.*.*'` you will find
>   in shipyard's own `release.yml` is a different caller — `assert_appcast_upgradeable.sh`. A leading `v` is
>   stripped ONLY under `--tag-glob`, never unconditionally — legacysupport carries a stray
>   `v1.5.2-mavericks.1` tag beside the real `1.5.2-mavericks.1`, and stripping `v` on the default path
>   would let the two collide.

### consolidation-backlog:13 (3965–3967)

Binding: Finding:  notes-baseline: completed self-upstream previous-tag glob for compare and ingredients, exact per-tag behavior elsewhere.

> - [x] `previous-release-tag.sh --tag-glob` closed the self-upstream baseline gap — done 2026-09-12.
>       shipyard, porthole and magic-trackpad2 now get a real compare link and `### Build ingredients`
>       section from their own tag shape. See Release notes, above

Run `shipyard-check --list` for migration state. A source binding is not executable proof.
