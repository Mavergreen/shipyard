# notes-sentence

State: implemented in the shared release notes operation.

The registered renderer uses the shared release-sentence validator for changes, rebuild advice and notices. It validates minimum versions for registered dependencies. Historical regeneration preserves earlier prose and the release version gate checks sentences for new publishing runs.

Existing or intended home: `scripts/check-release-version.sh`. Tier: operation.

## Source context

These are source contexts for this named contract. Composite units also map to
other contracts; their other clauses are outside this contract. The source ledger
records those bindings. Implementation state above remains authoritative.

### release-notes:16 (1688–1696)

Binding: Finding: notes-layout/notes-sentence: changes slug grammar and one sentence/line, optional rebuild/registered requires, standing notice; fenced layout is actionable schema, not generic duplicate.

>   ```
>   release-notes/<TAG>/
>     changes/<slug>      one per user-visible change; <slug> is [a-z0-9-]+ and orders them by ls
>                         line 1: one sentence; no other lines
>     rebuild             OPTIONAL: present means users must rebuild something; line 1 says what
>     requires/<short>    OPTIONAL: a dependency newly required or raised; <short> is a registered
>                         product short name; line 1 is its minimum version
>   release-notes/notice  OPTIONAL, standing: line 1 opens every release's footer
>   ```

### release-notes:21 (1737–1741)

Binding: Finding: notes-sentence/notes-early: validate changes/rebuild/notice sentences and registered requires version, never trim failures, check before committing and on publishing Linux gate.

>   **Every sentence is checked by `check-release-sentence.sh`** (`changes/*`, `rebuild`, `notice`; its
>   header lists every rule, one per line, and its test holds the cases, so they are not restated here),
>   and `requires/<short>` is checked as a registered short name plus a version. A file that fails is
>   refused, never trimmed. A publishing run's `check-release-version.sh` refuses the same sentences, so
>   `version-check` fails before any macOS job starts. Check each file before committing it:

### release-notes:22

For a new file under `changes/`, include `--change` to apply the
prospective rules the renderer uses. Substitute the actual tag and slug.

```sh
sh "$SHIPYARD_SCRIPTS/check-release-sentence.sh" --change "release-notes/$TAG/changes/$slug"
```

The original example runs the base sentence checks.

>   ```sh
>   sh "$SHIPYARD_SCRIPTS/check-release-sentence.sh" release-notes/<TAG>/changes/<slug>
>   ```

### release-notes:23 (1747–1750)

Binding: Finding: notes-sentence: shipyard exception --allow shipyard; render body with full tags and same release options from root to preview.

>   (shipyard's own notes add `--allow shipyard`). To see the whole body, render it from the repo root
>   with tags fetched, as the release would: `sh "$SHIPYARD_SCRIPTS/release-notes.sh" --tag <TAG>
>   --version <VERSION> --product <noun> --out "$TMPDIR/notes.md"` (plus the `--line`, `--min-os` and
>   `--short` the repo's `release.yml` passes).

### new-project-checklist:7 (3832–3837)

Binding: Finding:  upstream-notes-hook/notes-files/notes-sentence/updater/org-secret-only: port hook, per-tag one-sentence changes files, no new legacy prose README, updater target, no repo secret setup.

> 6. `build/upstream-release-notes-url.sh` (a port: where upstream's notes for a version live — see
>    Release notes); no `release-notes/README.md`, since each release adds its own
>    `release-notes/<TAG>/`, whose notes are `release-notes/<TAG>/changes/<slug>` files of one sentence
>    each, checked by `check-release-sentence.sh` (see Release notes), never a prose
>    `release-notes/<TAG>.md`; Sparkle updater target. (`SPARKLE_PRIVATE_KEY` is an org secret the
>    new repo already sees, being public -- set nothing; see Sparkle updater.)

Run `shipyard-check --list` for migration state. A source binding is not executable proof.
