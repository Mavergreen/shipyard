# release-token-scoped-tag

State: implemented for the shared reusable publisher.

Runner: `scripts/policy/workflow/publisher-retry.sh --contract release-token-scoped-tag`.

Evidence: `tests/policy-publisher-token-test.sh` checks the actual publisher
and mutations of its GitHub token, job permission and checkout inputs.

Contract: Release tag creation uses GITHUB_TOKEN through the shared publisher rather than a personal access token; historical hand-written gh release commands are superseded.

Implementation: `.github/workflows/publish-release.yml`.

The shared publisher supplies the checked release version as the tag and
the selected source as the target commit to each release action. The ordinary
source checks and the publisher's own token checks provide separate evidence.

## Source context

These are source contexts for this named contract. Composite units also map to
other contracts; their other clauses are outside this contract. The source ledger
records those bindings. Implementation state above remains authoritative.

### release-workflow:15 (1051–1053)

Historical source excerpt.

Binding: Finding:  SUPERSEDED shared-publisher-only: older hand-written gh release create mechanism is superseded by current shared publisher/action-gh-release; retain GITHUB_TOKEN tag mint and no PAT. Adjudication: The historical hand-written gh command is superseded by the shared publisher, while GITHUB_TOKEN/no-PAT tag creation remains required.

> - **`gh release create "$TAG" dist/* …` mints the tag itself** — no `git tag`/push, **no PAT**. A
>   `GITHUB_TOKEN`-created tag can't retrigger the workflow, so no second-hop/loop. (Don't reach for
>   `softprops/action-gh-release` + a PAT; `gh release create` is the family way.)

### publishing-a-release:10 (1563–1564)

Historical source excerpt.

Binding: Finding: RULING shared-publisher-only: current shared publish-release workflow uses action-gh-release and supersedes older hand-written gh release create; preserve GITHUB_TOKEN and no PAT. Adjudication: The current shared action-gh-release implementation owns the release operation; its token creates the tag, without a separate PAT tag push.

> - It publishes with `action-gh-release` (`tag_name` + `target_commitish`), which mints the tag inline.
>   The dispatch-cut repos need that: a `GITHUB_TOKEN`-pushed tag triggers nothing.

### new-project-checklist:6 (3827–3831)

Binding: Finding:  release-model-declared/version-derived/version-linux-gate/release-concurrency: shared version, nonmain publish guard, Linux gate and run_id/PR concurrency. RULING old gh release create superseded by shared publish-release action, preserve token/no PAT.

> 5. `release.yml`: pick a release model; three triggers; a `ver` step that takes the version from
>    `release-version.sh` with the non-main guard; a `version-check` job on `ubuntu-latest`, in the
>    `needs:` of every macOS job and the publish job (checks 40b, 40c); `gh release create`; the `concurrency:` block from "Release workflow" above — group keyed on `github.run_id`,
>    `cancel-in-progress` naming `pull_request`. (Not `cancel-in-progress: false`: it protects the
>    RUNNING run, not the QUEUED one, and the gate rejects it.)

### common-mistakes:9 (3993–3993)

Historical source excerpt.

Binding: Create release tags through the shared publisher using GITHUB_TOKEN rather than a PAT.

> - Reaching for a PAT to create the release tag → `gh release create` mints it under `GITHUB_TOKEN`.

Run `shipyard-check --list` to discover this workflow contract.
