# linux-build

State: planned migration; this entry does not claim portable enforcement.

Existing or intended home: `scripts/policy/workflow/model.sh`. Tier: workflow.

Source obligations (frozen skill at 49620af0):

- `release-workflow:16` (lines 1048–1051): - **`concurrency` — a run that can publish is alone in its group and is cancelled by nothing.** Only a `pull_request` supersedes, keyed per ref so a force-push replaces its own predecessor. Everything else — a branch push, a `*-mavericks.*`
- `release-workflow:17` (lines 1052–1057): ```yaml concurrency: group: >- release-${{ github.event_name == 'pull_request' && github.ref || github.run_id }} cancel-in-progress: ${{ github.event_name == 'pull_request' }} ```
- `release-workflow:18` (lines 1058–1064): **`cancel-in-progress: false` was never the protection it looked like.** It protects the run that is EXECUTING and not one that is QUEUED: GitHub keeps only the newest pending run per group and cancels the rest. So the old shape — one share
- `release-workflow:19` (lines 1065–1069): - **Nothing replaced that lock, and nothing needed to.** Two dispatches can now compute the same `-mavericks.(N+1)`; both build, and shipyard's `publish-release.yml` refuses the loser at publish time with a message naming the tag. A wasted 
- `release-workflow:20` (lines 1070–1078): - **Why branch pushes do not supersede, even though superseding would be cheaper.** In every repo in the table's left column (and tailscale, via its bump dispatchers) a push to `main` can publish. Concurrency is resolved when a run is queue
- `release-workflow:21` (lines 1079–1080): - Sign/appcast and publish steps gate on `steps.ver.outputs.release == 'yes'`. Fork PRs never touch `SPARKLE_PRIVATE_KEY` (they resolve `release=no`).
- `release-workflow:22` (lines 1081–1082): - Build jobs run on Linux (`ubuntu-latest`); a macOS job (below) uses `macos-26` (fallback `macos-15`); `actions/*@v7` on new repos.
- `a-release-builds-on-linux-macos-keeps-only-the-late-modern-smoke:1` (lines 1084–1084): ### A release builds on Linux; macOS keeps only the late modern-smoke
- `a-release-builds-on-linux-macos-keeps-only-the-late-modern-smoke:2` (lines 1086–1089): **Preparing any release includes moving its build to Linux-hosted runners.** The pkg, its payload and every slice are built on Linux through shipyard (clang22, stevedore, `pkg_read.sh`), whatever the release is for. Only a late `modern-smok
- `a-release-builds-on-linux-macos-keeps-only-the-late-modern-smoke:3` (lines 1091–1094): **A macOS job in a release needs a named blocker:** a grandfathered `macos-runner` line in `scripts/conventions-grandfathered` with its QUEUE item, or an INGREDIENTS.md `- macos-runner:<workflow file>:<job>: <reason, exit>` deviation whose 
- `a-release-builds-on-linux-macos-keeps-only-the-late-modern-smoke:4` (lines 1096–1114): **Pure-Go arm64 slices are proven on Linux; modern-smoke stays for everything else.** An arm64 slice whose install path `- arm64-pure-go:<install-path glob>: <who runs it on Apple Silicon, and why>` covers needs no `modern-smoke` job (check
- `a-release-builds-on-linux-macos-keeps-only-the-late-modern-smoke:5` (lines 1116–1118): **A test that needs a Darwin kernel or userland, but not modern macOS, runs in a mavericks-vm 10.9 guest on Linux** (see "Acceptance on real 10.9"), not on a macOS runner: `flock`, process groups, `sun_path`, bash 3.2 and BSD tools are all 
- `a-release-builds-on-linux-macos-keeps-only-the-late-modern-smoke:6` (lines 1120–1124): **Why:** macOS runners are the family's scarcest resource and its release bottleneck, and Linux, a modern Mac and 10.9 are equally first-class build hosts, so a build that needs macOS is a defect in the build, not a property of the product.

Run `shipyard-check --list` for implementation state. Structural accounting does not prove semantic completeness; complex passages must be split/reviewed before adopting their runner.
