# ingredient-links

State: implemented in the native ingredient renderer and shared body gate. A moved ingredient needs a usable Markdown link or a nonempty explicit reason. Removed and now-computed facts remain link-exempt.

Existing or intended home: `scripts/ingredient-notes.sh`. Tier: operation.

## Source context

These are source contexts for this named contract. Composite units also map to
other contracts; their other clauses are outside this contract. The source ledger
records those bindings. Implementation state above remains authoritative.

### release-notes:37 (1812–1814)

Binding: Finding: ingredient-links: each moved ingredient bullet links change explanation, lookup by path and key in specified priority order :38–:41.

> - **REQUIRED: every moved ingredient links to where its change is described.** `ingredient-notes.sh`
>   ends each `### Build ingredients` bullet with a link, resolved per pin (the file plus its KEY), the
>   first source that answers winning:

### release-notes:40 (1832–1839)

Binding: Finding: ingredient-links: own repo compare for whole-file pins or unowned keys; owned-but-unlinkable goes to scoped deviation; GITHUB_REPOSITORY then registry noun else no own compare.

>   3. this repo's own compare view, `https://github.com/<owner>/<repo>/compare/<prev tag>...<tag>`,
>      for a pin that is a whole file of this repo (our patch, script or template, a vendored blob like
>      `vendor/cacert.pem`, a TSV, a one-line version file no manager links), and for a KEY of a
>      `KEY=VALUE` pin that no manager owns (golang's `CA_SHA256` moving with `cacert.pem`, a config
>      literal like `MACOS_MIN`): the diff between the two releases is where its change is described.
>      A KEY a manager owns but cannot link (boot2docker's `BASE`, a `^v?` template) is not ours to
>      describe and goes on to 4. `<owner>/<repo>` is `GITHUB_REPOSITORY`, else the registry entry for
>      the lowercased product noun; with neither, this source does not apply;

### release-notes:43 (1856–1862)

Binding: Finding: ingredient-links/notes-fail-closed: unlinked moved bullet fails generator self-check and publisher; removed or still-used-computed exempt; CI python reader and packaged default.json required.

>   A bullet with none of these is bare, and **`check-release-notes.sh` refuses it**, naming the pin
>   and the fixes — so the generator's self-check stops the release (saying the fix is in the repo,
>   not the generator), and `publish-release.yml` stops a hand-rolled body. A `removed` or `still used, now computed` bullet moved nothing upstream
>   and needs no link. Reading Renovate's JSON takes python3 (`renovate-link.py`); release notes are
>   generated in CI only, and the shipyard pkg installs `default.json` beside its `scripts/` for it.
>   container-tools 20260727-mavericks.37's whole ingredient section was
>   `- **docker-cli / REF**: v29.9.0 -> v29.9.1`, with docker/cli's notes left for the reader to find.

Run `shipyard-check --list` for migration state. A source binding is not executable proof.
