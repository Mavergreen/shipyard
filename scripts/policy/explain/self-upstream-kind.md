# self-upstream-kind

State: implemented for version selection from an explicit product declaration. The native validator requires the one derived result to match that scheme. External date-versioned ports retain the port suffix, while own-upstream schemes produce their own version shapes. Product maintainers declare which scheme applies.

Existing or intended home: `scripts/self-upstream-version.sh`. Tier: operation.

## Source context

These are source contexts for this named contract. Composite units also map to
other contracts; their other clauses are outside this contract. The source ledger
records those bindings. Implementation state above remains authoritative.

### where-family-authored-10-9-back-fills-live-headers-polyfill-symbols:5 (550–554)

Binding: Finding:  shared-fix-ownership: Recaulk is default family home for own backfills, not mavericks-compat; backfills in librecaulk.a, overrides only libRecaulkSystem.dylib; self-upstream versioning. Follow :6/:7 distinct tests.

> 2. **Recaulk** (`Mavergreen/recaulk`, `src/backfills/` or `src/overrides/`) -- the family's home for its
>    **own** 10.9 back-fills, replacing `mavericks-compat`; a **self-upstream** product (`YYYYMMDD.N`, no
>    `-mavericks`). The **default** home for anything ours that isn't yet, or won't be, upstream.
>    Back-fills go into `librecaulk.a`, which every family product links plainly; overrides go only into
>    `libRecaulkSystem.dylib`. Two rules, each enforced by a Recaulk test:

### versioning:16 (832–839)

Binding: Finding:  self-upstream-kind: decide external port versus own upstream; date-versioned external port still mavericks suffix, own product drops suffix even if bundling ingredients.

> **First decide: does this repo PORT an external upstream, or is it its OWN upstream?** The `-mavericks.N`
> suffix means "our Nth repackage of *someone else's* thing." Most repos port an upstream and use the
> `<upstream>-mavericks.N` machinery below (including date-versioned ports — `mavericks-ed25519`
> `20221003-mavericks.N`, where `UPSTREAM_VERSION` is upstream's commit date but it is still repackaging
> an upstream). A repo that is **its own upstream** — original
> Mavergreen code, not a port (porthole, longboat, recaulk; container-tools, which bundles others'
> components but whose product is its own code) — has no "repackage-of-someone-else" axis, so
> it **drops the `-mavericks` suffix** and versions itself directly:

### versioning:19 (859–865)

Binding: Finding:  self-upstream-kind/version-derived/version-untracked/shared-publisher-only: own upstream file is own version with no datasource, release-version with full history, semver from notes kind, ignore VERSION, publish shared; port-only mechanics below do not apply. VERSION ignore policy is separate from the implemented tracked-membership verdict.

> Mechanics for a self-upstream repo: `UPSTREAM_VERSION` (if used) is the repo's OWN version, with no
> Renovate datasource — nothing external to track. There is **no `resolve-version.sh`** (it hardcodes
> `-mavericks.`), so `release.yml` takes its version from `release-version.sh` (`fetch-depth: 0`); a semver
> release's step is the `kind` its notes declare (see "Release notes"). `VERSION` stays a gitignored build product; the family-conventions
> gate still applies unchanged (committed `UPSTREAM_VERSION` + uncommitted `VERSION` passes it), and you
> still publish via `publish-release.yml@v1`. **Everything below — the two bump axes, `resolve-version.sh`,
> `build/version.sh`, the `-mavericks.N` suffix — is for the PORT case.**

Run `shipyard-check --list` for migration state. A source binding is not executable proof.
