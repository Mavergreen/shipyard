# arm64-proof

State: implemented for the supported same-run package route. Other workflow routes require separate evidence.

`scripts/policy/workflow/modern-smoke-source.sh` implements the workflow check.

The native workflow reader verifies the direct modern-smoke package route.
Run `sh scripts/policy/workflow/modern-smoke-source.sh WORKFLOW PRODUCT
tests/SMOKE.sh` to check that the required job downloads a single artifact from
its own run, guards for an arm64 runner, installs the versioned package, and
passes that version to the smoke suite. It also checks that the shared
publisher depends on the job. The CMake release workflow uses this route.
Hosted runner results and other smoke routes require separate proof.

The published Recaulk `20261201.1` dispatch at `1ade7d41` passed its
`modern-smoke` job before publication. The job downloads the same-run package,
expands it, checks `hw.optional.arm64`, and runs the packaged
`recaulk-materialize` with `arch -arm64`. It checks the version and materializes
and verifies `swift-foundation` against the pinned SDK. This is execution
evidence for that release and binary.
[Public `modern-smoke` job](https://github.com/Mavergreen/recaulk/actions/runs/46573190322/job/142394871364)

The CMake 4.5.1-mavericks.3 release at `85818b20` used this route. The public
modern-smoke job succeeded, and the same run published the release. [CMake arm64 smoke job](https://github.com/Mavergreen/cmake/actions/runs/46509768845/job/142184650530)

## Source context

These are source contexts for this named contract. Composite units also map to
other contracts; their other clauses are outside this contract. The source ledger
records those bindings. Implementation state above remains authoritative.

### mavergreen-project-conventions:6 (38–52)

Binding: Default x86_64; require meaningful install-path scope and eligible consumer reason for arm64, reject wildcard-only declarations, preserve the updater exception, and require modern-smoke/publish dependency or the declared pure-Go Linux proof.

> **x86_64 by default; arm64 only with a reason.** A product exists for Mavericks, so it ships x86_64
> only. An arm64 slice is a deviation, declared in `INGREDIENTS.md` as `- arm64:<glob>: <reason>`, and
> it is warranted only when the thing is used in CI or by developers to produce, test or investigate
> Mavericks artifacts: a toolchain, cmake, shipyard's own updater, the static half of a
> reverse-engineering tool. The reason names that use. A library gets an arm64 slice only for a real
> arm64 consumer, never speculatively. Parity is about *developers'* tools, not about shipping Mavericks
> products for Apple Silicon. A product spec that plans a universal build without such a reason is
> following a retired direction (universal-by-default never landed); correct the spec.
> The glob is matched against the install path in the pkg (`usr/local/mavergreen/cmake/bin/*`), never a
> build script's path; a bare `- arm64: <reason>`, or a glob of nothing but wildcards, is refused.
> Conformance fails a pkg whose Mach-O carries an arm64 slice that no declaration covers; the Sparkle
> updater's slices are exempt (only the registry's updater bundle, where the registry derives one). A repo that declares one has a `modern-smoke` job in
> `release.yml`, on a `macos-*` runner, that runs the arm64 slice and that publish needs (check 37).
> A pure-Go arm64 slice is declared `- arm64-pure-go:<glob>: <reason>` instead, and conformance proves it
> on Linux in place of the job (see "Pure-Go arm64 slices are proven on Linux", below).

### a-release-builds-on-linux-macos-keeps-only-the-late-modern-smoke:2 (1092–1095)

Binding: Finding:  linux-build/arm64-proof: all pkg/payload/slices built on Linux through shared clang22/stevedore/readers; only late modern-smoke on macOS absent named blocker.

> **Preparing any release includes moving its build to Linux-hosted runners.** The pkg, its payload
> and every slice are built on Linux through shipyard (clang22, stevedore, `pkg_read.sh`), whatever the
> release is for. Only a late `modern-smoke` job, the arm64 and Apple Silicon proof (check 37), stays
> on macOS.

### arm64-is-built-on-linux:4 (1283–1286)

Binding: Finding: arm64-pure-go-proof/arm64-proof/smoke-only-publishing: pure Go static Linux proof, others late macOS arm64 smoke only on publishing; macos-blocker for Mac builds.

> **Where it is smoked.** Pure-Go arm64 is proven statically, with no macOS ("Pure-Go arm64 slices are
> proven on Linux"). Every other arm64 slice keeps one late `modern-smoke` on a macOS arm64 runner, which
> check 39 gates to publishing runs only. Check 36 keeps pushing build jobs to Linux: an arm64 build on
> macOS needs a named blocker.

### smoke-only-in-a-publishing-run:3 (1305–1314)

Binding: Finding: EXAMPLE YAML canonical smoke-only-in-a-publishing-run:2; shared publish term and publish needs smoke, acceptance and scan; names/runner are illustrative.

> ```yaml
>   modern-smoke:
>     needs: [ver, build]
>     if: needs.ver.outputs.publish == 'yes'
>     runs-on: macos-26
>   publish:
>     needs: [ver, build, modern-smoke, <10.9 acceptance>, scan]
>     if: needs.ver.outputs.publish == 'yes'
>     uses: Mavergreen/shipyard/.github/workflows/publish-release.yml@v1
> ```

### family-conventions-checked-not-just-written-down:39 (3424–3424)

Binding: Finding:  arm64-proof/arm64-pure-go-proof: check37 ordinary scoped arm64 needs macOS modern-smoke in publish needs, pure-Go-only forbids it; per-slice declarations, updater exception, nontrivial glob and grandfathered warning behavior.

> | **37.** `release.yml` has a job named `modern-smoke`, whose `runs-on` names a `macos-*` runner and which the publish job (the one calling `publish-release.yml`, else `publish`) lists in `needs:`, exactly when INGREDIENTS.md declares an `- arm64:<glob>: <reason>` deviation; a declaration with no such job and a job with no declaration fail with different messages. An `- arm64-pure-go:<glob>: <reason>` declaration needs no job, and a job beside only such declarations fails with a third; conformance proves each slice one covers instead ("Pure-Go arm64 slices are proven on Linux"). At package time, `check-artifact-conformance.sh` fails every pkg Mach-O with an `arm64` or `arm64e` slice whose install path no `arm64:<glob>` or `arm64-pure-go:<glob>` matches, except inside a Sparkle updater bundle (the registry's derived updater app, where the product has one). A bare `- arm64: <reason>` or `- arm64-pure-go: <reason>`, or a glob of only `*`, `?` and `/`, is refused by `deviations.sh`. A repo grandfathered as `modern-smoke` skips the job check, and conformance reports its undeclared slices as `::warning::` instead | An arm64 slice is a deviation ("x86_64 by default; arm64 only with a reason", above), and one shipped untested runs first on a developer's Apple Silicon Mac. The job is that slice's on-target acceptance, as check 29's is the x86_64 slice's on 10.9. The modern-smoke job also needs its own `macos-runner` declaration (check 36), a Linux job in its `needs:` (check 38) and the publish job's `if:` (check 39) |

Run `shipyard-check --list` for migration state. A source binding is not executable proof.
