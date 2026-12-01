# self-upstream-kind

State: planned migration; this entry does not claim portable enforcement.

Existing or intended home: `scripts/self-upstream-version.sh`. Tier: operation.

Source obligations (frozen skill at 49620af0):

- `versioning:16` (lines 826–833): **First decide: does this repo PORT an external upstream, or is it its OWN upstream?** The `-mavericks.N` suffix means "our Nth repackage of *someone else's* thing." Most repos port an upstream and use the `<upstream>-mavericks.N` machinery
- `versioning:17` (lines 835–850): - **date-based `YYYYMMDD.N`** (porthole, longboat) — the family's date form but *without* `-mavericks`, precisely because it is not a port. The date is the UTC day the repo's own code last changed, never earlier than the last release tag's:
- `versioning:18` (lines 851–851): - **semver `vX.Y.Z`** and dimmit's `v0.0.YYYYMMDD.N` (`date-semver`): see the table above.
- `versioning:19` (lines 853–859): Mechanics for a self-upstream repo: `UPSTREAM_VERSION` (if used) is the repo's OWN version, with no Renovate datasource — nothing external to track. There is **no `resolve-version.sh`** (it hardcodes `-mavericks.`), so `release.yml` takes i

Run `shipyard-check --list` for implementation state. Structural accounting does not prove semantic completeness; complex passages must be split/reviewed before adopting their runner.
