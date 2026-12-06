# working-files-private

State: implemented in the portable checkout slice. Existing gates remain active.

Existing or intended home: `scripts/check-family-conventions.sh`. Tier: checkout.

Contract: Require explicit .superpowers/.idea ignore entries; refuse tracked private work, tracked queues and inaccessible queue-number citations, including wrapped citations. Authored ownership must be established; only observed tracked vendored trees matching their pinned supported tree identity are excluded. Missing or changed ownership evidence blocks the affected check.

Both the ordinary family gate and the strict checkout rule check the
tracked root `.gitignore`. They use the same isolated native Git view to
confirm that the explicit directory rules still ignore `.superpowers/`
and `.idea/` after any later patterns. The isolated view uses only the
repository's root declarations. Local excludes and global Git settings
cannot supply the proof.

## Source context

These are source contexts for this named contract. Composite units also map to
other contracts; their other clauses are outside this contract. The source ledger
records those bindings. Implementation state above remains authoritative.

### artifact-conformance-checked-at-package-time:20 (2655–2662)

Binding: Only declared tracked component-pinned immutable upstream trees qualify for shared scan exclusion. Validate directory/pin declarations, never edit upstream tree, use build-time patch/upstream fix and revisit local-edit need. Foundation ownership-dependent checks block until verified ownership context exists; no guessed exclusion or upstream private-work violation. This is the narrow declared immutable-tree exception to the default source-not-vendored rule.

> **Vendored upstream trees.** `- vendored:<path>: <component>: <reason>` declares `<path>` an
> unmodified upstream tree committed as plain files: pinned by `components/<component>/version`, which
> names its `TREE_SHA256`, and refreshed only by the script that writes that pin. Every gate that scans
> tracked files skips it, through the one helper `scripts/lib/vendored.sh` (comments, host declarations,
> shell portability and each content scan of the family-conventions gate), and that gate fails a
> declaration whose path is not a tracked directory or whose component names no `TREE_SHA256`. A
> vendored file is never edited: a change to upstream goes in a patch applied at build time, or upstream.
> Revisit: a vendored tree needs a local edit.

### where-superpowers-working-files-go:2 (3328–3331)

Binding: Finding:  working-files-private: ignored .superpowers specs/plans/sdd/QUEUE, not docs/superpowers or committed; preference overrides generic skill defaults.

> Specs go in `.superpowers/specs/`, plans in `.superpowers/plans/`, subagent-driven-development ledgers
> in `.superpowers/sdd/` (its default), and a repo's backlog in `.superpowers/QUEUE.md`. All of
> `.superpowers/` is gitignored and never committed. This overrides the superpowers skills' defaults of
> `docs/superpowers/specs/` and `docs/superpowers/plans/`, which those skills honour as a user preference.

### where-superpowers-working-files-go:4 (3341–3345)

Binding: Finding:  no-queue-citations/working-files-private: no tracked reference to ephemeral working artifacts/task/review; explain underlying reason, ignore and untrack .idea and .superpowers, no tracked backlog or queue-number references.

> They are ephemeral: a plan describes a transition, not a system, and is wrong about the system it
> produced once the transition lands. So no tracked file cites one of them, or a plan task, review
> finding or round: write the reason in, where a reader without the file can use it. `.idea/` (an IDE's
> per-user state) is likewise ignored and never tracked. Check 27 below enforces both, and fails a tracked
> backlog by any of its usual names, and a tracked line citing a queue entry by number.

### family-conventions-checked-not-just-written-down:34 (3419–3419)

Binding: Finding:  working-files-private/no-queue-citations: check27 explicit .superpowers/.idea ignore, no tracked private directories/backlog or numbered queue references including wrapped lines.

> | **27.** `.gitignore` has a line ignoring `.superpowers/` and one ignoring `.idea/` (`.superpowers/`, `/.superpowers/`, `.superpowers` or `/.superpowers`, likewise for `.idea`), no file is tracked under `.superpowers/`, `docs/superpowers/` or `.idea/`, and no backlog is tracked anywhere (a file named `BACKLOG`, `QUEUE` or `TODO`, any case, bare or `.md`, `.markdown` or `.txt`), and no tracked line cites a queue entry by number (`QUEUE #n`, `BACKLOG #n`, also when a line break splits the name from the number) | Superpowers specs, plans, ledgers and backlogs are ephemeral: a plan describes a transition, not a system, and once the transition lands the plan is wrong about the system it produced. Committed, it reads as documentation and misleads the next reader (and `docs/superpowers/` is not a place the family uses at all). An IDE's per-user state is the user's, not the project's: committed, it churns on every checkout and fights each contributor's own settings. Both belong in the working tree and out of history, and an ignore line alone is not enough, since it does nothing for a file already tracked, so the check asks git as well. A backlog is the same kind of file under another name: two repos kept theirs as a tracked `BACKLOG.md`, and a code comment cited an entry by number. A citation resolves only in the checkout that has the queue, so a reader elsewhere gets a number and no reason |

### new-project-checklist:4 (3821–3823)

Binding: Finding:  version-scheme/upstream-pin/version-untracked/working-files-private: declare version scheme, bare upstream pin, ignore /VERSION and private superpowers/idea.

> 3. `INGREDIENTS.md` `## Versioning` declaring the product's scheme (check 40; see "Versioning");
>    `UPSTREAM_VERSION` (bare); `/VERSION` in `.gitignore`, and `.superpowers/` and `.idea/` there too (check 27;
>    see "Where superpowers working files go").

Run `shipyard-check --list` for migration state. A source binding is not executable proof.
