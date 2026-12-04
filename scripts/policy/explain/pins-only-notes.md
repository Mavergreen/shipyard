# pins-only-notes

State: implemented in the native release-version gate. Own-code changes require committed notes. A pins-only publish must show real pin moves, and staged notes must report the observed action moves or due upstream with matching evidence, or carry ingredient changes and their baseline.

Existing or intended home: `scripts/check-release-version.sh`. Tier: operation.

## Source context

These are source contexts for this named contract. Composite units also map to
other contracts; their other clauses are outside this contract. The source ledger
records those bindings. Implementation state above remains authoritative.

### release-notes:17 (1698–1715)

Binding: Finding: notes-required/pins-only-notes: every publishing tag needs changes except actual pins-only (no own code, at least one tracked pin moved and generated notes explain it); precise path classes, port upstream distinction, action uses ref-only lines, non-ref workflow changes require notes, explicit pin deviations and revisit triggers.

>   **Every published version has `release-notes/<TAG>/changes/<slug>`**, at least one, checked by
>   `check-release-version.sh` in `version-check` and again in `publish-release.yml`. Only a run that
>   publishes needs them; a feedback push does not. The one exception is a **pins-only release**: since
>   the last release tag no own code changed (`own-code-pathspecs.sh`'s list, with the declared upstream
>   file excluded), at least one pin did (for `port`, `UPSTREAM_VERSION` and the declared upstream file;
>   `components/*/version`, `ingredients/**`, a declared-state file, an ingredient pin, a
>   `- pin:<glob>: <reason>` file, an action's ref), and the generated notes say what moved
>   (`### Build ingredients`, `### Pinned actions` or `- New upstream: `). `release-notes.sh` writes
>   `### Build ingredients` for every such pin but an upstream, with or without a repackage caller, so
>   `version-check` and the publish gate agree. A repo declares pins outside that list under
>   `## Conformance deviations` as `- pin:<glob>: <reason>` (shipyard: `scripts/*.pin`). Outside `port`,
>   `UPSTREAM_VERSION` is no pin: a `counter`'s line moves by a committed edit with notes. An action's
>   ref is a step's or job's `uses: OWNER/REPO[/PATH]@REF` line under `.github/` whose `@REF` changed,
>   with at most its trailing `# VERSION` comment beside it; any other change under `.github/` needs
>   committed notes. A Renovate upstream bump, an ingredient's `.N+1` and an action's ref bump are this
>   case, covered by the generated notes. Committed notes are required whenever own code or packaging
>   changed. Revisit if generated notes mislead about what changed, or a ref bump that changes behaviour
>   users notice ships with no committed note.

Run `shipyard-check --list` for migration state. A source binding is not executable proof.
