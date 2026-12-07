# legacy-grandfather-burndown

State: implemented for the authored grandfathering table in Shipyard's checkout.

The checkout checker verifies sorted unique records and binds standalone
exceptions to the registered owner. It compares first-parent versions of
the actual table from the frozen conventions inventory at `d8f9943b` through
the current checkout. A new row or an attempt to restore a retired row fails
even when the count stays unchanged. Incomplete history blocks the proof.
The existing regeneration command still gathers observations from callers and
shipped artifacts when maintainers review which rows should be removed.

Existing or intended home: `scripts/check-family-conventions.sh`. Tier: checkout.

## Source context

These are source contexts for this named contract. Composite units also map to
other contracts; their other clauses are outside this contract. The source ledger
records those bindings. Implementation state above remains authoritative.

### artifact-conformance-checked-at-package-time:25 (2688–2691)

Binding: Finding:  legacy-grandfather-burndown/cxxabi-single: registered repo/path including %20 spaces warns; remove line after linking libcxx22 or declaring copy.

> - **Grandfathered paths warn.** A `cxxabi <repo> <path>` line in `scripts/conventions-grandfathered`
>   (the path as the facts spell it, spaces as `%20`) turns that path's failure into a `::warning::` for
>   that repo, known from `$GITHUB_REPOSITORY` (see "Grandfathered findings", below). Linking libcxx22, or
>   declaring the copy, retires the line.

### standalone-archive:8 (2751–2759)

Binding: Finding:  archive-primary/legacy-grandfather-burndown: new adoption archive-first, existing pkg-first migrates next release; report old flow not yet fail; reopen if unchanged pkg cannot derive.

> - **New adopters go archive-first; a product already shipping pkg-first converts at its next
>   release.** Until then pkg-first keeps working: `stage_standalone.sh STAGED_PKG_ROOT ...` reads the
>   root `stage_product.sh` filled for the pkg, leaving out the manifest, the updater, its LaunchAgent
>   and anything else staged outside the tree, and naming what it left out. `artifact-facts.sh` emits a
>   `standalone-flow <archive> archive-first|pkg-first` fact, archive-first when the repo declares
>   `packaging/<short>.standalone-bundled`; conformance names a pkg-first archive and does not fail it
>   yet. **Revisit** when a product's pkg cannot be reproduced unchanged by the derivation (static
>   dependencies linked into its binaries, say): that product declares it, and the rule is reopened
>   rather than bent.

### standalone-archive:19 (2818–2822)

Binding: Finding:  legacy-grandfather-burndown/standalone-required: standalone repo/short grandfather line warns, ceiling tracked, remove on archive adoption by next release or Linux conversion whichever first.

> - **Adoption is grandfathered.** A `standalone <repo> <short>` line in `scripts/conventions-grandfathered`
>   turns the missing archive into a `::warning::`. Seeded 2026-11-22 with every registered product but
>   Drydock's; `MAX_STANDALONE` in `tests/check-family-conventions-7-test.sh` is the ceiling. A repo
>   deletes its line in the change that adopts the archive: at the product's next release or its
>   Linux-runner conversion, whichever comes first.

### family-conventions-checked-not-just-written-down:47 (3433–3456)

Binding: Finding:  legacy-grandfather-burndown: sorted unique well-formed per-check/repo/path or job records, ceiling may only decrease; distinguish unchecked-subshell path, cxxabi installed path %20, standalone product registry repo, modern-smoke repo and local-conformance behavior; regeneration owns clone directory, lists all callers, checks shipped artifacts and fails unreadable release; remove records on conversion.

> **Grandfathered findings.** `scripts/conventions-grandfathered` holds one `<check> <repo> <job|path>` line per
> finding that predates checks 21 (widened), 35, 36, 37, 38, 39 and 41, conformance's `cxxabi` and `no-standalone`, and check 10's unchecked subshell, under the check names `artifact-conformance`,
> `packager`, `macos-runner`, `modern-smoke`, `linux-gate`, `smoke-gate`, `toolchain-names`, `cxxabi`, `standalone` and `unchecked-subshell`; a line, like a declared deviation, excuses its finding. An
> `unchecked-subshell` line is keyed per tracked path (`unchecked-subshell <repo> <path>`): that path's findings warn, and a new path fails, but a path already listed may gain one unnoticed. A
> `cxxabi` line is keyed per installed path (`cxxabi <repo> <path>`, spaces as `%20`), so a new path with a
> second runtime in a grandfathered repo still fails. A `standalone` line is keyed per product
> (`standalone <repo> <short>`, the short registered to that repo; see "Standalone archive"), and
> conformance reads its repo from the registry, so it warns in a local run too. A
> `modern-smoke` line is keyed per repo (`modern-smoke <repo> release.yml:modern-smoke`): it skips check 37's
> job check, and conformance warns about that repo's undeclared arm64 slices instead of failing them.
> Conformance knows the repo only from `$GITHUB_REPOSITORY`, so a local conformance run without it fails a
> grandfathered repo's slices and paths rather than warning. A repo is its
> `$GITHUB_REPOSITORY`, else the name in `origin`'s URL (https or ssh), so a local run agrees with CI. It exists so moving `@v1` turns no repo red without a push per repo; converting a
> runner or a packager call deletes that repo's line. `tests/check-family-conventions-7-test.sh` asserts it
> is sorted, free of duplicates and well-formed (the repo set is every org repo whose workflows call `family-conventions.yml`, registered or not), and pins each check's line count as a
> ceiling that may only go down. Regenerate with `sh scripts/gen-conventions-grandfathered.sh <clones-dir> > scripts/conventions-grandfathered`
> (an empty or new `<clones-dir>`, which it marks and owns; it lists the org's repos with `gh`, clones or refreshes each, keeps those calling `family-conventions.yml`, runs the gate
> without the file in each). For `modern-smoke`, `cxxabi` and `standalone` it also downloads each repo's latest release's pkgs and standalone archives into
> `<clones-dir>/.releases/` and runs `artifact-facts.sh` and conformance on them, since a repo that ships an
> undeclared arm64 slice and has no `modern-smoke` job passes the gate, and `cxxabi` is found only in what
> shipped (each undeclared path with a `cxxabi-*` fact), as is `standalone` (each product conformance
> finds with no archive); that needs `lipo`, `otool` and `nm`
> (or `LIPO`, `OTOOL` and `NM`), and a release it cannot read fails the run. A new check that needs the
> treatment adds its name to that script, the test and this paragraph.

Run `shipyard-check --root .` from a Shipyard checkout with the complete first-parent history.
