# release-concurrency

State: implemented checkout rule, also run by the ordinary family conventions gate.

Runner: `scripts/policy/rules/workflow.sh` over the single native workflow model and expression engine. Tier: checkout (workflow source).

Canonical release YAML is checked across its complete declared event set plus the family push/PR/dispatch contract. PR grouping preserves the full ref and is the sole cancellation case. Non-PR grouping preserves the full numeric run ID with a proven fixed pattern or common start/end boundary; branch refs and PR run IDs are unavailable where they would make the key depend on the wrong queue identity. Literal and formatted forms are supported. Unknown queue inputs, computed property access, unsupported identity transformations, unproven numeric arrangements and open reusable callers block inspection. This proof does not validate publication eligibility, job outcomes or actual execution. The expected event catalog, source/model bindings, result coverage and process status are independently checked; a missing case cannot pass after a completion recount. Missing release source is not applicable to this property; workflow presence and orchestration retain their separate contracts.

The source proof also separates PR ref groups from numeric run groups under
GitHub’s case-insensitive queue comparison. Every directly declared job in
that release workflow must use a separate queue namespace. A literal job group
or a group with a provably separate fixed ASCII prefix satisfies this check.
An overlapping or opaque job group blocks the proof. Queues authored in other
workflows or inside called workflows require separate source evidence.

The cancellation rule applies before the version step decides whether a run
will publish. A shared default queue can replace a pending run even when
in-progress cancellation is false. A publishing run uses its own group so
later runs in this workflow cannot replace it. A PR uses its full ref group
so a newer run for the same ref can supersede it. GitHub's default queue
mode and explicit `single` both support that PR behavior. The provider's
`max` queue mode conflicts with cancellation and fails the check. This
check measures queue identity in the declared workflow. Runner scheduling
and cancellation by another authority can still affect execution.

A supported workflow declaration is

```yaml
concurrency:
  group: >-
    release-${{ github.event_name == 'pull_request' && github.ref || github.run_id }}
  cancel-in-progress: ${{ github.event_name == 'pull_request' }}
```

[GitHub Actions concurrency queue behavior](https://docs.github.com/en/actions/how-tos/write-workflows/choose-when-workflows-run/control-workflow-concurrency)

## Source context

These are source contexts for this named contract. Composite units also map to
other contracts; their other clauses are outside this contract. The source ledger
records those bindings. Implementation state above remains authoritative.

### release-workflow:16 (1054–1057)

Historical source excerpt, retired where the ordinary gate exercises the contract.

Binding: Finding:  release-concurrency: only PR runs cancel per ref; all publish-capable/non-PR events isolated by github.run_id, never cancel or evict.

> - **`concurrency` — a run that can publish is alone in its group and is cancelled by nothing.** Only a
>   `pull_request` supersedes, keyed per ref so a force-push replaces its own predecessor. Everything else —
>   a branch push, a `*-mavericks.*` tag, a `workflow_dispatch` — is keyed on `github.run_id`, which puts it
>   in a group of one: never queued, never evicted, never cancelled.

### release-workflow:20 (1076–1084)

Historical source excerpt, retired where the ordinary gate exercises the contract.

Binding: Finding:  release-concurrency: no branch push superseding; check both run_id group and PR cancel-in-progress; rationale is publish can occur after queuing.

> - **Why branch pushes do not supersede, even though superseding would be cheaper.** In every repo in the table's left
>   column (and tailscale, via its bump dispatchers) a push to `main` can publish. Concurrency is resolved when a run is queued,
>   long before the `ver` step decides whether this one releases, so "cancel the build but not the publish"
>   is not expressible — cancelling the run cancels the publish job with it. Worst case that leaves a
>   half-uploaded release whose tag is already taken, which the publish guard then refuses to re-cut. Paying
>   for every main build is the cheaper mistake. `check-family-conventions.sh` check 1b enforces both
>   halves: the group must be keyed on `github.run_id`, and `cancel-in-progress` must name
>   `pull_request`. Either one alone lets the old shape back in — it mentions `github.event_name`, so a
>   gate that only asks "does the group distinguish events?" waves it straight through.

### family-conventions-checked-not-just-written-down:7 (3392–3392)

Binding: Finding:  release-concurrency: check1/1b requires run_id group and PR-only cancellation; both required.

> | **1, 1b.** `release.yml` declares `concurrency:`, its group IS keyed on `github.run_id`, and `cancel-in-progress` names `pull_request` | A run that can publish must be alone in its group. `cancel-in-progress: false` protects the RUNNING job and not the QUEUED one, so a shared group silently discards releases — golang lost one 13 seconds after the run that evicted it. Both halves are checked, because either alone lets the old shape back in |

### new-project-checklist:6 (3827–3831)

Binding: Finding:  release-model-declared/version-derived/version-linux-gate/release-concurrency: shared version, nonmain publish guard, Linux gate and run_id/PR concurrency. RULING old gh release create superseded by shared publish-release action, preserve token/no PAT.

> 5. `release.yml`: pick a release model; three triggers; a `ver` step that takes the version from
>    `release-version.sh` with the non-main guard; a `version-check` job on `ubuntu-latest`, in the
>    `needs:` of every macOS job and the publish job (checks 40b, 40c); `gh release create`; the `concurrency:` block from "Release workflow" above — group keyed on `github.run_id`,
>    `cancel-in-progress` naming `pull_request`. (Not `cancel-in-progress: false`: it protects the
>    RUNNING run, not the QUEUED one, and the gate rejects it.)

### common-mistakes:5 (3987–3987)

Binding: A main auto-cut must not cancel in-progress publishing runs.

> - Auto-cutting on main with `cancel-in-progress: true` → a rapid second push cancels the release mid-flight.

### common-mistakes:6 (3988–3990)

Binding: Use github.run_id isolation so a pending publishing run cannot be evicted by a later arrival.

> - Copying an older repo's **shared-group** `concurrency:` block → a queued publishing run is evicted by
>   the next arrival and its release silently never happens: no tag, nothing red. Key the group on
>   `github.run_id` so a run that can publish is alone in it.

Run `shipyard-check --list` for migration state. A source binding is not executable proof.
