# shared-port

State: planned migration; this entry does not claim portable enforcement.

Existing or intended home: `scripts/shipyard-scaffold.sh`. Tier: operation.

## Source context

These are source contexts for this named contract. Composite units also map to
other contracts; their other clauses are outside this contract. The source ledger
records those bindings. Implementation state above remains authoritative.

### multiple-upstream-lines:6 (936–946)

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
