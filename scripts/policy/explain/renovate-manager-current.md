# renovate-manager-current

State: implemented for declared custom managers in the native checkout. The
rule checks the current `managerFilePatterns` option, accepts regex and glob
forms, and inspects declared Git tag extraction and Git ref/digest pairs. A
literal `UPSTREAM_COMMIT` selector requires a Git ref/digest manager. Actual
upstream tag availability, extractor execution, and a subsequent Renovate bump
are separate observations.

Existing or intended home: `scripts/check-family-conventions.sh`. Tier: checkout.

The ordinary family gate requires a nonempty `managerFilePatterns` list
in each authored custom manager object and rejects a direct `fileMatch`
field. A file selector can be a glob or a slash-delimited regex such as
`/^UPSTREAM_VERSION$/`. The gate reads the canonical configuration for
products and regular tracked configurations without the release workflow.
A descriptive mention of the old field is permitted. The strict checkout
rule also checks manager shape, source selection and extraction declarations.

## Source context

These are source contexts for this named contract. Composite units also map to
other contracts; their other clauses are outside this contract. The source ledger
records those bindings. Implementation state above remains authoritative.

### renovate-automerge:29 (685–698)

Binding: Finding: EXAMPLE JSON illustrates custom manager and conditional exception, canonical :30–:33 and automerge-exception; sample patch-only automerge is not family default; inspect manager semantics rather than treating unrelated :20 ingredient tracking as duplicate.

> ```json
> "customManagers": [{
>   "customType": "regex",
>   "managerFilePatterns": ["/^UPSTREAM_VERSION$/"],
>   "matchStrings": ["^(?<currentValue>.+?)\\s*$"],
>   "depNameTemplate": "acme/foo",
>   "datasourceTemplate": "github-tags",
>   "extractVersionTemplate": "^v(?<version>.+)$"
> }],
> "packageRules": [
>   {"matchDepNames": ["acme/foo"], "matchUpdateTypes": ["patch"], "automerge": true},
>   {"matchDepNames": ["acme/foo"], "matchUpdateTypes": ["minor","major"], "automerge": false}
> ]
> ```

### renovate-automerge:30 (700–700)

Binding: Finding:  renovate-manager-current: managerFilePatterns regex instead of deprecated fileMatch.

> - Use **`managerFilePatterns`** (regex-delimited `"/^UPSTREAM_VERSION$/"`), not the deprecated `fileMatch`.

### renovate-automerge:31 (701–702)

Binding: Finding:  renovate-manager-current: choose appropriate datasource and extraction for actual upstream tags, versions or raw commits.

> - Pick the datasource for how upstream ships: `github-tags` (+`extractVersionTemplate` to strip `v`),
>   `golang-version`, `git-refs`/`currentDigest` for a raw commit, etc.

### renovate-automerge:34 (713–719)

Binding: Finding:  ingredient-tracked/renovate-manager-current: custom manager tracks upstream through green-gated bump/release; adapt datasource; native github-actions manager tracks uses pins without custom manager.

> **This customManager is the release trigger** — it's how the package auto-updates when upstream does:
> Renovate bumps the pin → the green-gated build merges → the workflow cuts the release. Author it to fit how
> upstream publishes; if no standard datasource fits (a versioned download URL, a components file), write a
> custom regex manager + the closest datasource (`git-refs`, a `custom.regex` match) — container-tools tracks
> a `components/*/version` file this way. **GitHub Actions pins** (`uses: …@vN`, including `shipyard/…@v1`)
> need no custom config: Renovate's built-in github-actions manager updates them through the same green-gate +
> patch-automerge — that's the intended auto-update for the workflow's actions.

### git-sources-digest-pin-don-t-tofu-and-don-t-hand-roll-the-clone:5 (2110–2115)

Binding: Finding: EXAMPLE manager JSON canonical same section :3; managerFilePatterns and currentValue/currentDigest capture same pin, not unrelated section.

> ```json
> { "customType": "regex",
>   "managerFilePatterns": ["/^components/[^/]+/version$/"],
>   "matchStrings": ["REPO=(?<packageName>\\S+?)\\.git\\s+REF=(?<currentValue>\\S+)\\s+DIGEST=(?<currentDigest>[0-9a-f]{40})"],
>   "datasourceTemplate": "git-refs" }
> ```

Run `shipyard-check --list` for migration state. A source binding is not executable proof.
