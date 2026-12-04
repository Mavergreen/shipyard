# notes-files

State: implemented in the publishing version gate. It validates the committed note files and requires the files the renderer can read to match their committed bytes.

Existing or intended home: `scripts/check-release-version.sh`. Tier: operation.

## Source context

These are source contexts for this named contract. Composite units also map to
other contracts; their other clauses are outside this contract. The source ledger
records those bindings. Implementation state above remains authoritative.

### release-notes:15 (1684–1686)

Binding: Finding: notes-files: release notes are checkable files/facts, agent may write, passing check approves, no human release hold.

> - **Release notes are files, not prose.** What a release says beyond the generated sections is a few
>   small files, each one checkable fact or one checkable sentence; an agent may write them, a check that
>   passes is the approval, and nothing in a release waits on a human. Today's layout:

### new-project-checklist:7 (3832–3837)

Binding: Finding:  upstream-notes-hook/notes-files/notes-sentence/updater/org-secret-only: port hook, per-tag one-sentence changes files, no new legacy prose README, updater target, no repo secret setup.

> 6. `build/upstream-release-notes-url.sh` (a port: where upstream's notes for a version live — see
>    Release notes); no `release-notes/README.md`, since each release adds its own
>    `release-notes/<TAG>/`, whose notes are `release-notes/<TAG>/changes/<slug>` files of one sentence
>    each, checked by `check-release-sentence.sh` (see Release notes), never a prose
>    `release-notes/<TAG>.md`; Sparkle updater target. (`SPARKLE_PRIVATE_KEY` is an org secret the
>    new repo already sees, being public -- set nothing; see Sparkle updater.)

Run `shipyard-check --list` for migration state. A source binding is not executable proof.
