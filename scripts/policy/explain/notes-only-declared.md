# notes-only-declared

State: implemented in the workflow tier for the shared reusable publisher.

A caller can request notes-only publication by passing `assets: none` and
committing one bare `release-assets: none` deviation with a reason in
`INGREDIENTS.md`. The shared publisher checks the original contents of the
release target commit. The asset gate still validates the release notes,
rejects additional files, and supplies an empty asset list. The default
continues to require assets. The workflow proof checks a successful notes-only
request and refuses publication when the declaration gate or either required
checkout fails. `tests/policy-publisher-assets-test.sh` exercises the source
proof and the production asset step with disposable caller commits and notes.

```sh
sh scripts/policy/workflow/publisher-retry.sh --contract notes-only-declared --workflow .github/workflows/publish-release.yml --out /tmp/notes-only-declared.tsv
```

## Source context

These are source contexts for this named contract. Composite units also map to
other contracts; their other clauses are outside this contract. The source ledger
records those bindings. Implementation state above remains authoritative.

### release-notes:2 (1597–1600)

Binding: Finding: notes-generator-only/notes-only-declared: directly invoke release-notes.sh in release.yml; one generated file feeds appcast description and GitHub body.

> - **One generator, called directly: `$SHIPYARD_SCRIPTS/release-notes.sh`.** This is now the family
>   shape, not one option among several — every product repo and shipyard itself call it
>   straight from `release.yml`. It writes the ONE file that becomes both the Sparkle appcast
>   `<description>` and the GitHub Release body, so the two cannot disagree:

### release-notes:20 (1726–1735)

Binding: Finding: notes-layout/notes-only-declared: separately versioned product nests and --short, ignore outer tree when nest exists; refuse unknown entries and unmatched future tag dirs except existing tags/registered nests; retain planned .mavergreen migration and derived requires/notice destinations.

>   A repo that tags products separately (swift) nests the same under `release-notes/<short>/`, `notice`
>   included, and passes `--short <short>` to `release-notes.sh`; given it, and when that directory
>   exists, only the nested tree is read. An unknown entry in `release-notes/<TAG>/` fails the release,
>   naming it; nothing else from the directory reaches the body. A directory beside it named for any
>   other tag fails a new release too, naming the tag it expected: only `<TAG>`, an existing tag's
>   directory, or a registered product's nest may sit there (a minted tag's regeneration leaves notes
>   staged for a later release alone). At the flag day the tree moves under
>   `.mavergreen/`: `changes/` and `rebuild` to `.mavergreen/release-notes/<TAG>/`, `requires/` is derived
>   from `products/<short>/requires/<dep>/min` changing since the previous tag, and `notice` becomes
>   `products/<short>/notice`.

Run `shipyard-check --list` for migration state. A source binding is not executable proof.
