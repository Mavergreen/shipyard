# notes-line-prefix

State: planned migration; this entry does not claim portable enforcement.

Existing or intended home: `scripts/release-notes.sh`. Tier: operation.

The renderer checks the selected upstream-line glob against the target port
tag before searching for its predecessor. The plain prefix and its dotted
glob form share the same baseline. A valid first release may have no
predecessor. A populated sibling line supplies no baseline for this release.

## Source context

These are source contexts for this named contract. Composite units also map to
other contracts; their other clauses are outside this contract. The source ledger
records those bindings. Implementation state above remains authoritative.

### multiple-upstream-lines:16 (974–974)

Binding: Finding:  notes-bounded: release-notes --line uses actual tag prefix, e.g. 1.27.

> 8. Pass `--line <tag prefix>` to `release-notes.sh` (`--line 1.27`, the prefix the tags carry).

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

Run `shipyard-check --list` for migration state. A source binding is not executable proof.
