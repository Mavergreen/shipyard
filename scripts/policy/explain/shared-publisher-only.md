# shared-publisher-only

State: implemented for authored workflow source.

Runner: `scripts/policy/workflow/script-location.sh --contract shared-publisher-only
--root PRODUCT --out NEW_REPORT`. Tier: workflow.

The native workflow model checks typed reusable jobs and action steps in frozen
tracked workflows and composite action descriptors. The shared v1 publisher is
the accepted public release route. Named publish jobs in release and promotion
workflows must reach it, either directly or through tracked reusable jobs.
The canonical Shipyard implementation uses its existing version, asset, and
caller-token checks to establish the authority for its release action.

The shell reader rejects direct `gh release create` and `gh release upload`,
writes to the GitHub Releases API through `gh api`, and follows tracked literal
shell invocations bound to the same checkout. It reports a blocked result for an
unavailable local reusable workflow or an opaque shell command string.
The report covers these supported authored call sites and GitHub actions. GitHub
run results and the internals of unrelated remote actions require their own evidence.

## Source context

These are source contexts for this named contract. Composite units also map to
other contracts; their other clauses are outside this contract. The source ledger
records those bindings. Implementation state above remains authoritative.

### versioning:19 (859–865)

Binding: Finding:  self-upstream-kind/version-derived/version-untracked/shared-publisher-only: own upstream file is own version with no datasource, release-version with full history, semver from notes kind, ignore VERSION, publish shared; port-only mechanics below do not apply. VERSION ignore policy is separate from the implemented tracked-membership verdict.

> Mechanics for a self-upstream repo: `UPSTREAM_VERSION` (if used) is the repo's OWN version, with no
> Renovate datasource — nothing external to track. There is **no `resolve-version.sh`** (it hardcodes
> `-mavericks.`), so `release.yml` takes its version from `release-version.sh` (`fetch-depth: 0`); a semver
> release's step is the `kind` its notes declare (see "Release notes"). `VERSION` stays a gitignored build product; the family-conventions
> gate still applies unchanged (committed `UPSTREAM_VERSION` + uncommitted `VERSION` passes it), and you
> still publish via `publish-release.yml@v1`. **Everything below — the two bump axes, `resolve-version.sh`,
> `build/version.sh`, the `-mavericks.N` suffix — is for the PORT case.**

### release-workflow:15 (1051–1053)

Historical source excerpt.

Binding: Finding:  SUPERSEDED shared-publisher-only: older hand-written gh release create mechanism is superseded by current shared publisher/action-gh-release; retain GITHUB_TOKEN tag mint and no PAT. Adjudication: The historical hand-written gh command is superseded by the shared publisher, while GITHUB_TOKEN/no-PAT tag creation remains required.

> - **`gh release create "$TAG" dist/* …` mints the tag itself** — no `git tag`/push, **no PAT**. A
>   `GITHUB_TOKEN`-created tag can't retrigger the workflow, so no second-hop/loop. (Don't reach for
>   `softprops/action-gh-release` + a PAT; `gh release create` is the family way.)

### publishing-a-release:2 (1508–1508)

Binding: Finding: shared-publisher-only: publish through shared workflow, not hand-run publishing.

> - **Publish with the shared workflow, never by hand.** A publish job is:

### publishing-a-release:10 (1563–1564)

Historical source excerpt.

Binding: Finding: RULING shared-publisher-only: current shared publish-release workflow uses action-gh-release and supersedes older hand-written gh release create; preserve GITHUB_TOKEN and no PAT. Adjudication: The current shared action-gh-release implementation owns the release operation; its token creates the tag, without a separate PAT tag push.

> - It publishes with `action-gh-release` (`tag_name` + `target_commitish`), which mints the tag inline.
>   The dispatch-cut repos need that: a `GITHUB_TOKEN`-pushed tag triggers nothing.

### family-conventions-checked-not-just-written-down:44 (3429–3429)

Binding: Finding:  version-linux-gate/shared-publisher-only: check40c Ubuntu version-check --publishing, consistent --mode for version checks, all Mac/Xcode and publish depend transitively, publishing restricted to publish job or its called local reusable; no exemption.

> | **40c.** `release.yml` has a job named `version-check` on an `ubuntu-*` runner (every matrix entry) with a step running `check-release-version.sh` with `--publishing`; when that job's `release-version.sh` call takes `--mode`, every `check-release-version.sh --version` call there takes it too (else it checks against `auto` and refuses every local-mode release; a `--shipping` call need not, until a repo's `--shipping` answer differs between modes); every job on a `macos-*` or `xcode-*` runner (or calling a local reusable workflow holding one) and the publish job reach it through `needs:`; and no job but the publish job (nor a local reusable workflow it calls) publishes a release itself, through an `action-gh-release` step or `gh release create` or `upload`. No deviation or grandfathered line excuses it | The version and notes check needs no Mac, and a macOS job that starts before it spends the family's scarcest minute on a release `publish-release.yml` will refuse. A release published any other way skips the publish gate's second check. See "Linux gate first" and "Release notes" |

### new-project-checklist:6 (3827–3831)

Binding: Finding:  release-model-declared/version-derived/version-linux-gate/release-concurrency: shared version, nonmain publish guard, Linux gate and run_id/PR concurrency. RULING old gh release create superseded by shared publish-release action, preserve token/no PAT.

> 5. `release.yml`: pick a release model; three triggers; a `ver` step that takes the version from
>    `release-version.sh` with the non-main guard; a `version-check` job on `ubuntu-latest`, in the
>    `needs:` of every macOS job and the publish job (checks 40b, 40c); `gh release create`; the `concurrency:` block from "Release workflow" above — group keyed on `github.run_id`,
>    `cancel-in-progress` naming `pull_request`. (Not `cancel-in-progress: false`: it protects the
>    RUNNING run, not the QUEUED one, and the gate rejects it.)

Run `shipyard-check --list` for the current registry state.
