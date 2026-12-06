# semver-kind

State: implemented in the shared release version gate.

For a semver release, the shared version gate requires a regular, committed
`release-notes/<TAG>/kind` file containing `major`, `minor` or `patch`. For
product-specific notes it reads `release-notes/<product>/<TAG>/kind`. It
refuses a missing, changed or uncommitted file. The resolver checks that the
release version takes exactly that step from the newest semver tag.

The notes author classifies the public-behaviour changes. Passing the gate
verifies the recorded kind and version step.

Existing or intended home: `scripts/check-release-version.sh`. Tier: operation.

## Source context

These are source contexts for this named contract. Composite units also map to
other contracts; their other clauses are outside this contract. The source ledger
records those bindings. Implementation state above remains authoritative.

### versioning:8 (809–809)

Binding: Finding:  semver-kind: newest semver tag stepped according to version notes kind.

> | `semver` | `vX.Y.Z` or `X.Y.Z` | the newest semver tag, stepped | the step the version's notes declare in `kind` (see "Release notes") |

### versioning:15 (828–830)

Binding: Finding:  version-scheme/semver-kind: add scheme rather than exception when none fits; revisit human gate for repeated misleading major kind.

> - Revisit when a product's versioning fits no declared scheme (add the scheme, never an exception), or
>   when `kind` misclassifications mislead users about compatibility often enough to warrant a human gate
>   for `major`.

### versioning:19 (859–865)

Binding: Finding:  self-upstream-kind/version-derived/version-untracked/shared-publisher-only: own upstream file is own version with no datasource, release-version with full history, semver from notes kind, ignore VERSION, publish shared; port-only mechanics below do not apply. VERSION ignore policy is separate from the implemented tracked-membership verdict.

> Mechanics for a self-upstream repo: `UPSTREAM_VERSION` (if used) is the repo's OWN version, with no
> Renovate datasource — nothing external to track. There is **no `resolve-version.sh`** (it hardcodes
> `-mavericks.`), so `release.yml` takes its version from `release-version.sh` (`fetch-depth: 0`); a semver
> release's step is the `kind` its notes declare (see "Release notes"). `VERSION` stays a gitignored build product; the family-conventions
> gate still applies unchanged (committed `UPSTREAM_VERSION` + uncommitted `VERSION` passes it), and you
> still publish via `publish-release.yml@v1`. **Everything below — the two bump axes, `resolve-version.sh`,
> `build/version.sh`, the `-mavericks.N` suffix — is for the PORT case.**

### release-notes:18 (1717–1720)

Binding: Finding: semver-kind: kind one of major/minor/patch derived from diff and exact step from latest semver tag, missing kind refuses release.

>   **semver adds `release-notes/<TAG>/kind`**: one word, `major`, `minor` or `patch`, and the version is
>   exactly that step from the newest semver tag. The agent writing the notes classifies from the diff
>   since that tag: removed or changed public behaviour is `major`; new behaviour is `minor`; fixes only is
>   `patch`. It may be wrong; it may not skip. A semver release with no `kind` is refused.

### release-notes:51

The active notes-author decision describes how to classify the diff since the
previous semver tag.

Run `shipyard-check --list` for migration state. A source binding is not executable proof.
