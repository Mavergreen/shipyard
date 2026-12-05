# notes-bounded

State: implemented for new authored fragment sentence boundaries and the actual release tag line.

The release-notes operation checks that its target tag belongs to the declared
upstream line before it selects a previous release. A valid line may have no
previous tag when it releases for the first time. Prospective change fragments
with sentence-ending punctuation followed by another sentence are rejected.
Version numbers and the common abbreviations e.g., i.e., and vs. can appear
within the sentence. This check measures sentence boundaries. The judgement
that a complex sentence expresses one user-visible effect remains editorial.
Minted releases and standing notes retain their existing behavior.

## Source context

These are source contexts for this named contract. Composite units also map to
other contracts; their other clauses are outside this contract. The source ledger
records those bindings. Implementation state above remains authoritative.

### multiple-upstream-lines:16 (974–974)

Binding: Finding:  notes-bounded: release-notes --line uses actual tag prefix, e.g. 1.27.

> 8. Pass `--line <tag prefix>` to `release-notes.sh` (`--line 1.27`, the prefix the tags carry).

### release-notes:4 (1605–1612)

Binding: Finding: notes-product-noun/notes-floor-agrees/notes-bounded: bare noun, min-os only relevant 10.9 pkg, --line accepts tag-prefix form; NEW notes-output-root: relative --out resolves from repo root, use absolute/rooted path from elsewhere.

>   `--product` is the BARE product noun; the script composes the family's prose register
>   (`## OpenSSH 9.9p2 for Mavericks (9.9p2-mavericks.6)`, and `## Porthole 20260802.6` for a
>   self-upstream product that is its own upstream). `--min-os` emits the install-floor line — omit it
>   for a product that is not a 10.9 `.pkg`. `--line` scopes the baseline for a repo shipping parallel
>   lines (golang's `1.26`); it is normalized internally, so both `1.26` and `1.26.*` work.
>   The generator `cd`s to the repo root before it runs, so **`--out` resolves against the repo root**,
>   not the caller's cwd — a relative path from a subdirectory (a `build/` step, say) will not land where
>   you typed it; pass an absolute path or one rooted at `$MAVERICKS_ROOT` from anywhere but the root.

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

### release-notes:28 (1768–1768)

Binding: Finding: notes-bounded: one bounded change per sentence, separate file for second.

>   - One bounded thing per sentence; a second change is a second file.

Run `shipyard-check --list` for migration state. A source binding is not executable proof.
