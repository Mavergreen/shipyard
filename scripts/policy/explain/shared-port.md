# shared-port

State: implemented for scaffolded source ports and opted-in line consumers. Generate a `shared-port` with a `<product>-port` slug, `semver` and a deliberate release model. The source archiver requires the tracked `PORT.md` rationale in the archive commit. The generated publisher produces a checksummed source release without packaging an updater. On a lined scaffold, `shared-port-version` initializes the bare release pin, Renovate manager, repackage caller and checksum-verifying resolver. Maintainers still decide when to split existing repositories and which changes belong in the port.

Existing or intended home: `scripts/shipyard-scaffold.sh`. Tier: operation.

## Source context

These are source contexts for this named contract. Composite units also map to
other contracts; their other clauses are outside this contract. The source ledger
records those bindings. Implementation state above remains authoritative.

### multiple-upstream-lines:6 (942–952)

Binding: Finding:  shared-port: multiline shared changes in self-upstream semver port repo, source tarball/SHA256SUMS, no pkg/updater/short name; line pins verified immutable release with Renovate/repackage, keeps line-specific material; tracked PORT.md explains what/why/invariant/revisit; extract port on second line.

> **Ports.** A product with several lines that carries changes or infrastructure every line needs
> splits into `<product>-port` and `<product>-<line>` repos. The port is a self-upstream ingredient
> product: semver, a source tarball + `SHA256SUMS` via `publish-release.yml`, no `.pkg`, no updater, no
> short name. Lines pin it (`components/<product>-port/version`, verified against the port release's
> `SHA256SUMS`, Renovate `github-releases`, `repackage-on-ingredient-bump`) — never a moving tag, since
> it is baked into shipped artifacts. Line repos keep only what is genuinely per-line:
> `UPSTREAM_VERSION`, patches that hook upstream files, workflows, Renovate, notes. Every carried
> change is explained in the port's tracked `PORT.md` (what, why, the invariant, when to reconsider) —
> a carried change whose reason lives only in gitignored docs gets quietly undone at the next port. A
> single-line product keeps its port in its own repo; when it gains a second line, extract
> `<product>-port` and rename the repo to `<product>-<line>`.

Run `shipyard-check --list` for migration state. A source binding is not executable proof.
