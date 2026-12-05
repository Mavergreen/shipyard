# pin-bot-token-separated

State: planned migration; this entry does not claim portable enforcement.

The current Swift App-push workflow can be inspected with
`sh scripts/policy/workflow/model.sh pin-bot-token --workflow .github/workflows/pins-bot.yml`.
The source-bound report verifies the two hosted jobs, the checked-pin handoff,
the read-only checkout, and the separately scoped App write token. The App
push currently triggers the build. The older dispatch flow below and its
provider-side build outcome remain outside the source-only proof.

Existing or intended home: `scripts/fetch_pinned_source.sh`. Tier: operation.

## Source context

These are source contexts for this named contract. Composite units also map to
other contracts; their other clauses are outside this contract. The source ledger
records those bindings. Implementation state above remains authoritative.

### git-sources-a-10-9-build-fetches-the-commit-s-tarball-by-sha-256:3 (2131–2146)

Binding: Finding: pin-bot-token-separated/source-tarball-pinned: bot verifies tarball equals commit tree on Renovate branch in read-only job, separate job writes checked hash using token and dispatches required branch build; gitIgnoredAuthors keeps bot commit; source bytes never run next to write token, build permissions separate; mismatch fails.

> The SHA-256 is the one hash here Renovate cannot move: it moves the commit, and the repo carries a script
> that writes the hash after checking, with git where git is, that the tarball holds exactly the commit's
> tree (swift's `scripts/pin-source-tarballs.sh`). A bot runs it on the bump's own branch, so the bump still
> merges on green: swift's `.github/workflows/pins-bot.yml`, on pushes to `renovate/**`. Its first job, with
> `contents: read` only, fetches the tarballs and computes and checks the pins: upstream's bytes are read
> there, never run, and never beside a token that can write. Its second job, which touches no upstream
> byte, writes the checked values, commits them with `GITHUB_TOKEN` and pushes to the branch. (That rule
> is about the bot's own two jobs. The build it starts, below, runs with `release.yml`'s own permissions,
> as every push to the branch already does: swift's grants `contents: write` workflow-wide and its
> checkouts keep the token. Narrowing that is `release.yml`'s own work, not the bot's.) A
> `GITHUB_TOKEN` push starts no workflow, so that job then **dispatches** `release.yml` on the branch
> (`workflow_dispatch` is `GITHUB_TOKEN`-triggerable, as the repackage path above relies on), and that
> run's `build` is the required check on the new head; `gitIgnoredAuthors` in the repo's Renovate config
> keeps the bot's commit from marking the branch as someone else's. Until the bot has run, the build fails
> at the fetch, naming the pin. GitHub's generated archives have been byte-stable (the same SHA-256 from
> 10.9's curl and a modern Mac's); if they ever change, the fetch fails rather than build other bytes.

Run `shipyard-check --list` for migration state. A source binding is not executable proof.
