# same-tree-reuse

State: implemented for a source-bound shared action caller. Tier: workflow.

`workflow/same-tree-caller.sh` checks a complete local closure with reviewed
operation roles. It binds the shared action to checkout, installation, the
version step’s raw publish output, and the version job’s reuse output. Every
reviewed build needs the version job and checks for empty reuse as a required
part of its condition. The caller supplies the exact earlier-run job names,
including names from explicit matrix templates and local reusable calls.

`same-tree-green.sh` stamps the original checkout tree, the regular running
workflow blob and the installed Shipyard version. Authenticated queries
accept an earlier successful matching push or pull request only when all
listed jobs succeeded by exact name. Missing, incomplete or ambiguous
proof keeps building, as do publishing, scheduled and forced dispatch runs.
The `publish-rebuilds` and `required-skip-policy` graph scopes check fresh
publishing and skip behavior separately.

## Source context

These are source contexts for this named contract. Composite units also map to
other contracts; their other clauses are outside this contract. The source ledger
records those bindings. Implementation state above remains authoritative.

### skip-a-build-of-a-tree-that-is-already-green:2 (1330–1334)

Binding: Finding: same-tree-reuse/publish-rebuilds: only nonpublish may reuse matching tree, workflow blob, shipyard version and all required green jobs; successful push/PR stamp artifact; any uncertainty/API error builds.

> **A run that will not publish skips its build jobs when an earlier run of the same tree is already
> green; a publishing run always builds.** The `same-tree` action, called in the `version` job after
> `install@v1`, stamps the run `same-tree.<tree>.<workflow blob>.<shipyard version>`. A push or PR run
> that concluded success, carries that stamp and has every required job green is reused; a run that
> builds leaves the stamp as an artifact. Any doubt, an API error included, builds.

### skip-a-build-of-a-tree-that-is-already-green:3 (1336–1355)

Binding: Finding: EXAMPLE YAML canonical skip-a-build-of-a-tree-that-is-already-green:2; checkout/install/publish decision precede action, read permissions and exact jobs, build guarded by reuse.

> ```yaml
>   version:
>     permissions: { contents: read, actions: read }
>     outputs:
>       reuse: ${{ steps.same-tree.outputs.reuse }}
>     steps:
>       - uses: actions/checkout@v7
>       - uses: Mavergreen/shipyard/.github/actions/install@v1
>       # ... the step with id: ver that sets outputs.publish (true/false or yes/no) ...
>       - id: same-tree
>         uses: Mavergreen/shipyard/.github/actions/same-tree@v1
>         with:
>           publish: ${{ steps.ver.outputs.publish }}
>           require-jobs: |
>             build-cross
>             build (x86_64)
>   build:
>     needs: version
>     if: ${{ needs.version.outputs.reuse == '' }}
> ```

### skip-a-build-of-a-tree-that-is-already-green:4 (1357–1362)

Binding: Finding: same-tree-reuse: checkout then publish decision, only exact false/no allows reuse, all other values build; AND existing job conditions, preserve other job permissions alongside actions read.

> The `same-tree` step runs after `actions/checkout` (the tree must be checked out, full history is not
> needed; without a checkout the stamp is empty and nothing ever skips) and after the step that sets the publish
> decision. It takes that step's raw `publish` output and looks for a green run only when it is exactly
> `false` or `no`; `true`, `yes`, empty or anything else builds. The build jobs' new `if:` is ANDed with any
> condition they already have. A job-level `permissions:` block replaces the workflow-level one, so keep
> whatever else the `version` job needs beside `actions: read`.

### skip-a-build-of-a-tree-that-is-already-green:6 (1369–1378)

Binding: Finding: required-skip-policy/same-tree-reuse: exact API job names, include matrix/reusable names; required gate accepts skipped with !cancelled, collect/publish never; empty required-jobs or >100 listings fail safe by building; preserve external-input limitation and revisit hidden failure/build-twice proof.

> `require-jobs` is one exact job name per line; a matrix job is spelled as the jobs API shows it, such as
> `build (x86_64)`, and a reusable-workflow job is named `caller / callee` there. List your build jobs. A gate
> job that `needs:` a skipped build (the family `required` gate) uses `!cancelled()` and treats `skipped` as
> success; a collect or publish job never treats a skipped build as success. **What is lost:** main's caches
> refresh only on building runs. **Limits:** the run and job lists are not paginated past 100, so a huge
> matrix fails safe by building; an empty `require-jobs` never skips; the match cannot see what lives outside
> the tree (a newer runner image, toolchain releases fetched at build time), which is accepted because the run
> does not publish. **Revisit when** a skipped run hides a failure that a full main build would have caught, or
> when codex's #20 (the build-twice proof) lands: then reconsider reusing a branch run's artifacts for the
> publish itself.

Run `shipyard-check --list` for migration state. A source binding is not executable proof.
