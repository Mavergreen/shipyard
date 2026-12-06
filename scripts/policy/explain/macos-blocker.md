# macos-blocker

State: implemented by the family conventions gate.

The family gate parses workflow YAML with the installed native workflow model.
The archived source context records the earlier PyYAML dependency.

The workflow model reads direct runner declarations and expands literal
matrix runner expressions with the same evaluator on every host. It
honors matrix inclusions and exclusions. A measured Mac or Xcode job
must have an exact grandfathered record or a declaration naming the
workflow and job, the blocker, and what retires it. An unresolved
supported matrix expression requires an explicit scoped decision.

The same workflow facts identify whether the release's smoke job targets
macOS and every selected publisher directly depends on it.

## Source context

These are source contexts for this named contract. Composite units also map to
other contracts; their other clauses are outside this contract. The source ledger
records those bindings. Implementation state above remains authoritative.

### release-workflow:22 (1087–1088)

Binding: Finding:  linux-build/macos-blocker: build on ubuntu, macOS late job uses specified runner/fallback; NEW action-version-current: new repos actions/*@v7 as source snapshot policy.

> - Build jobs run on Linux (`ubuntu-latest`); a macOS job (below) uses `macos-26` (fallback
>   `macos-15`); `actions/*@v7` on new repos.

### a-release-builds-on-linux-macos-keeps-only-the-late-modern-smoke:3 (1097–1100)

Binding: Finding:  macos-blocker: grandfathered entry or INGREDIENTS workflow:job deviation with reason and exit; no blocker fails.

> **A macOS job in a release needs a named blocker:** a grandfathered `macos-runner` line in
> `scripts/conventions-grandfathered` with its QUEUE item, or an INGREDIENTS.md
> `- macos-runner:<workflow file>:<job>: <reason, exit>` deviation whose exit says what lets it leave
> (check 36). A job with neither fails the gate; a blocker with no exit is a permanent one.

### a-release-builds-on-linux-macos-keeps-only-the-late-modern-smoke:6 (1126–1130)

Binding: Finding:  macos-blocker/linux-build: named reason+exit for builds impossible on Linux in principle; treat blocker as explicit exception and revisit.

> **Why:** macOS runners are the family's scarcest resource and its release bottleneck, and Linux, a
> modern Mac and 10.9 are equally first-class build hosts, so a build that needs macOS is a defect in
> the build, not a property of the product. **Revisit when** a product's build cannot run on Linux even
> in principle: it declares that as its `macos-runner` deviation, with the reason, and this rule names
> the exception.

### arm64-is-built-on-linux:2 (1262–1274)

Binding: Finding: arm64-linux: Linux clang22/ld64.lld SDK11.3 floor11.0, named blocker for Mac runner; preset/build_universal/cargo entries; merge requires both arch, equal non-Mach-O and new out; Rust target-scoped variables no global SDKROOT, fail missing aarch64 stdlib (currently unproven); build-root-default for unset root and launcher.

> **An arm64 slice is built on Linux, never on a macOS runner without a named blocker.** Three entries
> produce it; on Linux all use clang22 and `ld64.lld` against the pinned 11.3 SDK at deployment target 11.0 (on a modern Mac the `macos-arm64` preset uses Apple clang):
> the hidden `macos-arm64` preset (a product's preset inherits it as `arm64`, binary directory
> `$env{MAVERICKS_BUILD_ROOT}/${sourceDirName}-arm64`), `scripts/build_universal.sh --source DIR --out DIR
> [--x86_64-preset NAME] [--arm64-preset NAME]` (each arch built with its preset, merged by
> `lipo-merge-tree.sh --require-archs "x86_64 arm64"`; it refuses a non-Mach-O file that differs between
> the arches and an existing `--out`), and `cargo-env.sh --arch arm64` (target-scoped `aarch64_apple_darwin`
> variables, the 11.3 SDK, `MACOSX_DEPLOYMENT_TARGET=11.0`, `CARGO_BUILD_TARGET`, never a global
> `SDKROOT`; it refuses a rust with no `lib/rustlib/aarch64-apple-darwin`). Rust arm64 waits on rust
> shipping the aarch64 standard library: the released pin has none, so that path is unproven end to end.
> A bare `cmake --preset` with `MAVERICKS_BUILD_ROOT` unset fails: as non-root, CMake cannot create
> `/<checkout>-<arch>`; as root, the toolchain refuses after CMake creates it. `shipyard-cmake` is the entry
> point that works everywhere (see "Build OUT of the source tree").

### arm64-is-built-on-linux:4 (1283–1286)

Binding: Finding: arm64-pure-go-proof/arm64-proof/smoke-only-publishing: pure Go static Linux proof, others late macOS arm64 smoke only on publishing; macos-blocker for Mac builds.

> **Where it is smoked.** Pure-Go arm64 is proven statically, with no macOS ("Pure-Go arm64 slices are
> proven on Linux"). Every other arm64 slice keeps one late `modern-smoke` on a macOS arm64 runner, which
> check 39 gates to publishing runs only. Check 36 keeps pushing build jobs to Linux: an arm64 build on
> macOS needs a named blocker.

### family-conventions-checked-not-just-written-down:38 (3423–3423)

Binding: Finding:  macos-blocker: check36 every macos job including matrix resolves grandfathered or workflow:job reason+exit.

> | **36.** Every job in `.github/workflows/*.yml` whose `runs-on` names a `macos-*` runner (as a string, a list, or `${{ matrix.X }}` read through the job's matrix) is grandfathered or declares `- macos-runner:<workflow file>:<job>: <reason, exit>` (`ci.yml:build`; shipyard has none, since it runs no macOS job) | macOS runners are scarce, and a job lands on one by default, toolchain builds included. The deviation names the reason it needs macOS and what would let it leave; the key is `<workflow file>:<job>`, so a new `build` job in another workflow is caught. Needs PyYAML, which check 8 already requires |

See `tests/policy-macos-job-facts-test.sh` and `tests/check-family-conventions-7-test.sh` for native check fixtures.
