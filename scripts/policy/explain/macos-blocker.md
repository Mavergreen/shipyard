# macos-blocker

State: planned migration; this entry does not claim portable enforcement.

Existing or intended home: `scripts/policy/workflow/model.sh`. Tier: workflow.

Source obligations (frozen skill at 49620af0):

- `a-release-builds-on-linux-macos-keeps-only-the-late-modern-smoke:1` (lines 1084–1084): ### A release builds on Linux; macOS keeps only the late modern-smoke
- `a-release-builds-on-linux-macos-keeps-only-the-late-modern-smoke:2` (lines 1086–1089): **Preparing any release includes moving its build to Linux-hosted runners.** The pkg, its payload and every slice are built on Linux through shipyard (clang22, stevedore, `pkg_read.sh`), whatever the release is for. Only a late `modern-smok
- `a-release-builds-on-linux-macos-keeps-only-the-late-modern-smoke:3` (lines 1091–1094): **A macOS job in a release needs a named blocker:** a grandfathered `macos-runner` line in `scripts/conventions-grandfathered` with its QUEUE item, or an INGREDIENTS.md `- macos-runner:<workflow file>:<job>: <reason, exit>` deviation whose 
- `a-release-builds-on-linux-macos-keeps-only-the-late-modern-smoke:4` (lines 1096–1114): **Pure-Go arm64 slices are proven on Linux; modern-smoke stays for everything else.** An arm64 slice whose install path `- arm64-pure-go:<install-path glob>: <who runs it on Apple Silicon, and why>` covers needs no `modern-smoke` job (check
- `a-release-builds-on-linux-macos-keeps-only-the-late-modern-smoke:5` (lines 1116–1118): **A test that needs a Darwin kernel or userland, but not modern macOS, runs in a mavericks-vm 10.9 guest on Linux** (see "Acceptance on real 10.9"), not on a macOS runner: `flock`, process groups, `sun_path`, bash 3.2 and BSD tools are all 
- `a-release-builds-on-linux-macos-keeps-only-the-late-modern-smoke:6` (lines 1120–1124): **Why:** macOS runners are the family's scarcest resource and its release bottleneck, and Linux, a modern Mac and 10.9 are equally first-class build hosts, so a build that needs macOS is a defect in the build, not a property of the product.
- `family-conventions-checked-not-just-written-down:38` (lines 3391–3391): | **36.** Every job in `.github/workflows/*.yml` whose `runs-on` names a `macos-*` runner (as a string, a list, or `${{ matrix.X }}` read through the job's matrix) is grandfathered or declares `- macos-runner:<workflow file>:<job>: <reason,

Run `shipyard-check --list` for implementation state. Structural accounting does not prove semantic completeness; complex passages must be split/reviewed before adopting their runner.
