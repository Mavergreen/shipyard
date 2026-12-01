# standalone-notes

State: planned migration; this entry does not claim portable enforcement.

Existing or intended home: `scripts/check-standalone-archive.sh`. Tier: artifact.

## Source context

These are source contexts for this named contract. Composite units also map to
other contracts; their other clauses are outside this contract. The source ledger
records those bindings. Implementation state above remains authoritative.

### standalone-archive:18 (2813–2817)

Binding: Finding:  standalone-notes: generator --standalone reads actual archive and lists filename, relocatable/no root/no updater, up to five commands and apps; no flag means no section, notes generated not handwritten.

> - **The release notes describe the archive, from the archive.** `release-notes.sh --standalone
>   dist/<archive>` writes a `### Standalone archive` section: the file name, that it unpacks anywhere with
>   no installer and no root, its `bin/` commands (up to five, then a count) and apps, and that it has no
>   updater. Pass it where the archive exists; without it the notes say nothing about one.
>   `RELEASE_NOTES.md` is generated, and the gate refuses one written by hand.

Run `shipyard-check --list` for migration state. A source binding is not executable proof.
