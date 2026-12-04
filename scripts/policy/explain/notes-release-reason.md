# notes-release-reason

State: implemented in the shared release notes operation.

The registered renderer derives the release reason from the observed upstream, own-code, patch and pin changes and the selected baseline. It refuses a false first-release claim when the version or known repository history requires an earlier release.

Existing or intended home: `scripts/release-notes.sh`. Tier: operation.

## Source context

These are source contexts for this named contract. Composite units also map to
other contracts; their other clauses are outside this contract. The source ledger
records those bindings. Implementation state above remains authoritative.

### release-notes:44 (1863–1877)

Binding: Finding: notes-release-reason/notes-baseline: self-upstream first/same-date ingredient/packaging/new release wording conditioned on changes and moved pins, compare URL only known repo, fail false first release when version/API implies history; port no-change wording with changes and no pin/patch.

> - **REQUIRED: a self-upstream release says why it was cut**, mirroring a port's repackage wording:
>   `- First release of <product> <version>.` with no earlier release; for a `YYYYMMDD.N` version on
>   the same date as the previous one, `- Rebuilt because build ingredients moved (below); no change to
>   <product> itself.` when a pin moved, else `- Repackage of <product> <date>; packaging changes only.`;
>   with `changes/` present, a pin that moved gives `- Rebuilt because build ingredients moved (below).`
>   (the changes say what changed in the product), and none gives the `New release` line below;
>   otherwise `- New release of <product> <version> (was <prev>).` and a
>   `[Changes since <prev>](https://github.com/<owner>/<repo>/compare/<prev tag>...<tag>)` line, the
>   repo from `GITHUB_REPOSITORY`, else the registry entry for the lowercased product noun; with
>   neither, the link line is left out rather than guessed. It used to say "Release of <product>
>   <version>." for every one, so an ingredient-only repackage read like new code. "First release" is
>   a claim, so a checkout with no tags at all stops instead of making it when the repo evidently has
>   earlier releases: a `YYYYMMDD.N` with N > 1, or, in CI, any release `gh release list` finds.
>   A port with `changes/` and no moved pin or patch says
>   `- Built on upstream <product> <upstream> (no upstream change).` instead.

Run `shipyard-check --list` for migration state. A source binding is not executable proof.
