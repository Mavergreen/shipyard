# renovate-manager-current

State: planned migration; this entry does not claim portable enforcement.

Existing or intended home: `scripts/check-family-conventions.sh`. Tier: checkout.

## Source context

These are source contexts for this named contract. Composite units also map to
other contracts; their other clauses are outside this contract. The source ledger
records those bindings. Implementation state above remains authoritative.

### renovate-automerge:29 (679–692)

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

### renovate-automerge:30 (694–694)

Binding: Finding:  renovate-manager-current: managerFilePatterns regex instead of deprecated fileMatch.

> - Use **`managerFilePatterns`** (regex-delimited `"/^UPSTREAM_VERSION$/"`), not the deprecated `fileMatch`.

### renovate-automerge:31 (695–696)

Binding: Finding:  renovate-manager-current: choose appropriate datasource and extraction for actual upstream tags, versions or raw commits.

> - Pick the datasource for how upstream ships: `github-tags` (+`extractVersionTemplate` to strip `v`),
>   `golang-version`, `git-refs`/`currentDigest` for a raw commit, etc.

### renovate-automerge:34 (707–713)

Binding: Finding:  ingredient-tracked/renovate-manager-current: custom manager tracks upstream through green-gated bump/release; adapt datasource; native github-actions manager tracks uses pins without custom manager.

> **This customManager is the release trigger** — it's how the package auto-updates when upstream does:
> Renovate bumps the pin → the green-gated build merges → the workflow cuts the release. Author it to fit how
> upstream publishes; if no standard datasource fits (a versioned download URL, a components file), write a
> custom regex manager + the closest datasource (`git-refs`, a `custom.regex` match) — container-tools tracks
> a `components/*/version` file this way. **GitHub Actions pins** (`uses: …@vN`, including `shipyard/…@v1`)
> need no custom config: Renovate's built-in github-actions manager updates them through the same green-gate +
> patch-automerge — that's the intended auto-update for the workflow's actions.

### git-sources-digest-pin-don-t-tofu-and-don-t-hand-roll-the-clone:5 (2095–2100)

Binding: Finding: EXAMPLE manager JSON canonical same section :3; managerFilePatterns and currentValue/currentDigest capture same pin, not unrelated section.

> ```json
> { "customType": "regex",
>   "managerFilePatterns": ["/^components/[^/]+/version$/"],
>   "matchStrings": ["REPO=(?<packageName>\\S+?)\\.git\\s+REF=(?<currentValue>\\S+)\\s+DIGEST=(?<currentDigest>[0-9a-f]{40})"],
>   "datasourceTemplate": "git-refs" }
> ```

Run `shipyard-check --list` for migration state. A source binding is not executable proof.
