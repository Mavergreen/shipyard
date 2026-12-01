# arm64-proof

State: planned migration; this entry does not claim portable enforcement.

Existing or intended home: `scripts/check-artifact-conformance.sh`. Tier: artifact.

Source obligations (frozen skill at 49620af0):

- `mavergreen-project-conventions:6` (lines 38–52): **x86_64 by default; arm64 only with a reason.** A product exists for Mavericks, so it ships x86_64 only. An arm64 slice is a deviation, declared in `INGREDIENTS.md` as `- arm64:<glob>: <reason>`, and it is warranted only when the thing is 
- `arm64-is-built-on-linux:1` (lines 1245–1245): ### arm64 is built on Linux
- `arm64-is-built-on-linux:2` (lines 1247–1259): **An arm64 slice is built on Linux, never on a macOS runner without a named blocker.** Three entries produce it; on Linux all use clang22 and `ld64.lld` against the pinned 11.3 SDK at deployment target 11.0 (on a modern Mac the `macos-arm64
- `arm64-is-built-on-linux:3` (lines 1261–1266): **arm64 must not link `/usr/lib/libc++.1.dylib` with mismatched headers.** Linux arm64 C and Objective-C compile with clang22 and `--no-default-config`; C++ and Objective-C++ also get `-nostdinc++ -isystem <SDK>/usr/include/c++/v1`, the 11.
- `arm64-is-built-on-linux:4` (lines 1268–1271): **Where it is smoked.** Pure-Go arm64 is proven statically, with no macOS ("Pure-Go arm64 slices are proven on Linux"). Every other arm64 slice keeps one late `modern-smoke` on a macOS arm64 runner, which check 39 gates to publishing runs o
- `arm64-is-built-on-linux:5` (lines 1273–1280): **Why:** the family's own toolchain targets arm64 from Linux, so the macOS runner bought only the launch, and that is the smoke's job. A scarce runner is spent once per release instead of once per build. **What it costs:** a Linux build is 
- `smoke-only-in-a-publishing-run:1` (lines 1282–1282): ### Smoke only in a publishing run
- `smoke-only-in-a-publishing-run:2` (lines 1284–1288): **`modern-smoke` runs only when the run will publish** (check 39): a release dispatch, a repackage-on-ingredient-bump dispatch, a reconcile run, or a push to `main` that `version.sh` says releases. Pushes that do not release, PRs and branch
- `smoke-only-in-a-publishing-run:3` (lines 1290–1299): ```yaml modern-smoke: needs: [ver, build] if: needs.ver.outputs.publish == 'yes' runs-on: macos-26 publish: needs: [ver, build, modern-smoke, <10.9 acceptance>, scan] if: needs.ver.outputs.publish == 'yes' uses: Mavergreen/shipyard/.github/
- `smoke-only-in-a-publishing-run:4` (lines 1301–1311): (`needs.build.outputs.publish == 'yes'` where `build` still decides; every extra term of publish's `if:`, such as recaulk's `&& github.ref == 'refs/heads/main'`, goes on modern-smoke's too.) A skipped modern-smoke passes the `required` gate
- `family-conventions-checked-not-just-written-down:39` (lines 3392–3392): | **37.** `release.yml` has a job named `modern-smoke`, whose `runs-on` names a `macos-*` runner and which the publish job (the one calling `publish-release.yml`, else `publish`) lists in `needs:`, exactly when INGREDIENTS.md declares an `-

Run `shipyard-check --list` for implementation state. Structural accounting does not prove semantic completeness; complex passages must be split/reviewed before adopting their runner.
