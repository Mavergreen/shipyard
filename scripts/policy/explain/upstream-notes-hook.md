# upstream-notes-hook

State: implemented for a due link on the strict release notes path. The hook receives the bare upstream version and must be a committed regular file with matching contents. A missing hook requires one explicit reason in INGREDIENTS.md.

Existing or intended home: `scripts/upstream-notes.sh`. Tier: operation.

Ordinary family conventions Check 11 accepts a readable regular hook tracked
at `build/upstream-release-notes-url.sh` or `scripts/upstream-release-notes-url.sh`.
A single nonblank `No upstream release notes: <reason>` line in `INGREDIENTS.md`
also satisfies the check. Release-note generation determines when a link is
due, verifies the committed hook bytes and validates the URL it produces.

## Source context

These are source contexts for this named contract. Composite units also map to
other contracts; their other clauses are outside this contract. The source ledger
records those bindings. Implementation state above remains authoritative.

### a-new-upstream-links-upstream-s-own-notes:2 (1941–1945)

Binding: Finding: upstream-notes-hook: each port has tracked build/ or scripts hook for bare upstream version returning exactly one version-specific URL.

> A `-mavericks.1` exists to deliver someone else's changes, so its notes must say where to read them —
> naming the new version is not enough. **Every port repo carries `build/upstream-release-notes-url.sh
> <upstream-version>`** (in `scripts/` instead, where the repo keeps its scripts there — the swift repos),
> which prints ONE URL: upstream's notes for exactly that version (the bare upstream version, `1.102.3`,
> not the `-mavericks.N` tag).

### a-new-upstream-links-upstream-s-own-notes:9 (1974–1980)

Binding: Finding: upstream-notes-hook: missing hook requires INGREDIENTS No upstream release notes reason, own-upstream/no-single-upstream examples; existing hook must be tracked.

> - **No hook? Say why, in `INGREDIENTS.md`:** a line `No upstream release notes: <reason>`. That is
>   every repo that is its **own** upstream (porthole, macho-tools, shipyard) and a port with no single
>   upstream to point at (container-tools bundles six components, each an ingredient). A missing hook
>   with no stated reason reads as a repo that never adopted this, and `check-family-conventions.sh`
>   fails it — as it fails a hook that exists but is **not committed** (macports-legacy-support's
>   `.gitignore` ignores `build/`, so `git add -A` skipped its hook silently; it is force-added, like the
>   repo's other `build/*.sh`).

### family-conventions-checked-not-just-written-down:15 (3400–3400)

Binding: Finding:  upstream-notes-hook: check11 tracked hook in build/scripts or explicit no upstream notes reason.

> | **11.** A **committed** `build/` or `scripts/upstream-release-notes-url.sh`, or an `INGREDIENTS.md` line `No upstream release notes: <reason>` | A `-mavericks.1` exists to ship someone else's changes; notes that name the version without linking what changed leave the reader to go find it |

### new-project-checklist:7 (3832–3837)

Binding: Finding:  upstream-notes-hook/notes-files/notes-sentence/updater/org-secret-only: port hook, per-tag one-sentence changes files, no new legacy prose README, updater target, no repo secret setup.

> 6. `build/upstream-release-notes-url.sh` (a port: where upstream's notes for a version live — see
>    Release notes); no `release-notes/README.md`, since each release adds its own
>    `release-notes/<TAG>/`, whose notes are `release-notes/<TAG>/changes/<slug>` files of one sentence
>    each, checked by `check-release-sentence.sh` (see Release notes), never a prose
>    `release-notes/<TAG>.md`; Sparkle updater target. (`SPARKLE_PRIVATE_KEY` is an org secret the
>    new repo already sees, being public -- set nothing; see Sparkle updater.)

Run `shipyard-check --list` for migration state. A source binding is not executable proof.
