# linux-build

State: implemented for the authored shared-publisher artifact chain.

The native preflight follows a publisher's named same-run upload to the job
that produces it and through named artifact downloads that feed that job.
Those producer jobs must run on Ubuntu, including their resolved runner
matrices. A downstream smoke job can consume the finished artifact without
becoming a producer. A macOS producer needs the exact declared blocker and
its exit condition. Opaque transfer sources and unresolved runners block.

Existing or intended home: `scripts/policy/workflow/model.sh`. Tier: workflow.

## Source context

These are source contexts for this named contract. Composite units also map to
other contracts; their other clauses are outside this contract. The source ledger
records those bindings. Implementation state above remains authoritative.

### mavergreen-project-conventions:2 (8–12)

Binding: One upstream becomes a 10.9-compatible package with Sparkle through the shared helper/release shape. Linux or modern-Mac CI builds exclude a 10.9 build runner; local developer builds remain first-class.

> Mavergreen repos (`github.com/Mavergreen/*`, checked out as `mavergreen-*`) each build one upstream thing into a **Mac OS X 10.9
> (Mavericks)**-compatible `.pkg` with a **Sparkle** auto-updater, on a Linux or modern-Mac runner,
> with **no 10.9 build runner anywhere**. They share a CMake/Renovate helper (`Mavergreen/shipyard`)
> and a common release/versioning shape. This skill is the family's conventions plus the judgment calls
> that copying one repo can't teach.

### shipyard-consume-its-facilities-never-hand-roll-them:3 (79–79)

Binding: Linux uses the same build steps as macOS; no product-specific Linux variant.

>   **Linux build: the same steps as on macOS, nothing product-specific.**

### shipyard-consume-its-facilities-never-hand-roll-them:4 (81–85)

Binding: Example independently prescribes install@v1 and the shared configure/build/test launchers on Linux; it is not a duplicate of secret configuration.

>   ```yaml
>   - uses: Mavergreen/shipyard/.github/actions/install@v1
>   - run: shipyard-cmake --preset x86_64 && shipyard-cmake --build --preset x86_64
>   - run: shipyard-ctest --preset x86_64
>   ```

### release-workflow:22 (1087–1088)

Binding: Finding:  linux-build/macos-blocker: build on ubuntu, macOS late job uses specified runner/fallback; NEW action-version-current: new repos actions/*@v7 as source snapshot policy.

> - Build jobs run on Linux (`ubuntu-latest`); a macOS job (below) uses `macos-26` (fallback
>   `macos-15`); `actions/*@v7` on new repos.

### a-release-builds-on-linux-macos-keeps-only-the-late-modern-smoke:2 (1092–1095)

Binding: Finding:  linux-build/arm64-proof: all pkg/payload/slices built on Linux through shared clang22/stevedore/readers; only late modern-smoke on macOS absent named blocker.

> **Preparing any release includes moving its build to Linux-hosted runners.** The pkg, its payload
> and every slice are built on Linux through shipyard (clang22, stevedore, `pkg_read.sh`), whatever the
> release is for. Only a late `modern-smoke` job, the arm64 and Apple Silicon proof (check 37), stays
> on macOS.

### a-release-builds-on-linux-macos-keeps-only-the-late-modern-smoke:6 (1126–1130)

Binding: Finding:  macos-blocker/linux-build: named reason+exit for builds impossible on Linux in principle; treat blocker as explicit exception and revisit.

> **Why:** macOS runners are the family's scarcest resource and its release bottleneck, and Linux, a
> modern Mac and 10.9 are equally first-class build hosts, so a build that needs macOS is a defect in
> the build, not a property of the product. **Revisit when** a product's build cannot run on Linux even
> in principle: it declares that as its `macos-runner` deviation, with the reason, and this rule names
> the exception.

Run the installed or checked-out `check-linux-preflight.sh` from the product
checkout, or set `linux-preflight: true` in its reusable family-conventions caller.
