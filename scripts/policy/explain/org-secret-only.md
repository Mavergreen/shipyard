# org-secret-only

State: planned migration; this entry does not claim portable enforcement.

Existing or intended home: `fleet:configure`. Tier: remote.

Source obligations (frozen skill at 49620af0):

- `mavergreen-project-conventions:7` (lines 54–59): **A repo has no secrets to set. Never list one as a setup or release step.** `SPARKLE_PRIVATE_KEY`, `MAVERICKS_VM_KEY` and `PINS_BOT_PRIVATE_KEY` are ORGANIZATION secrets, and every public Mavergreen repo already sees them; `gh api repos/Ma
- `shipyard-consume-its-facilities-never-hand-roll-them:1` (lines 70–70): ## shipyard: consume its facilities, never hand-roll them
- `shipyard-consume-its-facilities-never-hand-roll-them:2` (lines 72–77): - Install via its **action**: `uses: Mavergreen/shipyard/.github/actions/install@v1`. On a macOS runner it verifies and installs the pinned cmake product first, then shipyard's released `.pkg`. It adds `/usr/local/mavergreen/bin` to `$GITHU
- `shipyard-consume-its-facilities-never-hand-roll-them:3` (lines 79–79): **Linux build: the same steps as on macOS, nothing product-specific.**
- `shipyard-consume-its-facilities-never-hand-roll-them:4` (lines 81–85): ```yaml - uses: Mavergreen/shipyard/.github/actions/install@v1 - run: shipyard-cmake --preset x86_64 && shipyard-cmake --build --preset x86_64 - run: shipyard-ctest --preset x86_64 ```
- `shipyard-consume-its-facilities-never-hand-roll-them:5` (lines 87–100): On Linux install@v1 first checks every tool shipyard and a build need (`linux-prerequisites.sh`: cmake, make, curl, git, tar, gzip, cpio, xz, python3 with PyYAML, CA certificates), installing the missing ones with apt as root or under `sudo
- `shipyard-consume-its-facilities-never-hand-roll-them:6` (lines 102–105): The updater is no exception: `build_updater.sh` builds it on Linux, a modern Mac and 10.9 alike ("The updater builds with clang22"). Package tests read the pkg with `pkg_read.sh` (`list`, `facts`, `plist`, `payload`), never `pkgutil`, `lsbo
- `shipyard-consume-its-facilities-never-hand-roll-them:7` (lines 107–121): To install another family product, pass `with: { products: "SHORT@TAG ..." }`: its requires come with it, so never hand-roll a `gh release download` plus `installer`. On Linux each product lands at the same `/usr/local/mavergreen/SHORT` as 
- `shipyard-consume-its-facilities-never-hand-roll-them:8` (lines 123–127): On every runner it also makes **PyYAML** importable for the job's own `python3` (`pip --user`, only when missing; it never swaps in another interpreter). The conventions gate needs it to parse workflows, and a product repo's suite runs that
- `shipyard-consume-its-facilities-never-hand-roll-them:9` (lines 129–139): **Installing shipyard: cmake first, then the pkg.** Install the [cmake product](https://github.com/Mavergreen/cmake/releases) at or above `components/cmake/version`; shipyard's preinstall refuses an absent or older product. Download shipyar
- `sparkle-updater:1` (lines 2133–2133): ## Sparkle updater
- `sparkle-updater:2` (lines 2135–2142): - **An update of a large pkg can sit forever after it has installed** (Sparkle 1.27.3, measured 2026-10-18 updating clang22-cross on Golden Gate). The privileged helper runs `installer -verboseR`, whose output goes to an 8 KB socket nothing
- `sparkle-updater:3` (lines 2143–2144): - Every product ships a Sparkle updater `.app` that **must not link the product it updates** (self-update circularity — assert with `otool -L`). EdDSA-signed; private key is the `SPARKLE_PRIVATE_KEY` secret.
- `sparkle-updater:4` (lines 2145–2150): - **`SPARKLE_PRIVATE_KEY` is an ORGANIZATION secret, visible to every public Mavergreen repo: a new repo sets nothing.** It keeps being listed as a per-repo setup step; it is not one. A private repo gets it empty, on the org's free plan, th
- `sparkle-updater:5` (lines 2151–2168): - **An updater's identity is derived, never chosen.** From the product's registry line (`<short> <pkg identifier> <repo>`), `product-name.sh` derives the bundle id `<pkg identifier>.updater`, the app `Library/Application Support/Mavergreen/
- `sparkle-updater:6` (lines 2169–2173): - **The updater builds with clang22 on every host, Linux and Mac alike, through the same function.** Pin clang22 in `components/clang22/version` (a Renovate `github-releases` manager on `Mavergreen/clang-22`); its Linux archive is verified 
- `sparkle-updater:7` (lines 2174–2174): - Linux: the pinned `linux-x86_64` archive, verified against the release's `SHA256SUMS`.
- `sparkle-updater:8` (lines 2175–2175): - A Mac: the `clang22-cross` pkg, through stevedore, until clang-22 merges.
- `sparkle-updater:9` (lines 2176–2177): - Mac OS X 10.9: the `clang22` pkg, since `clang22-cross` does not run there and 10.9 has no AArch64 backend, so x86_64 only.
- `sparkle-updater:10` (lines 2178–2181): - Either Mac: an installed `clang22-cross` (`clang22` on 10.9) at the pinned release. An updater-only configure sets `MAVERICKS_REQUIRE_APPLECLANG OFF` before `include(Mavericks)`. The AppleClang gate is per configure, not per target, and i
- `sparkle-updater:11` (lines 2182–2185): ```sh -DCMAKE_OBJC_COMPILER="$CL/bin/clang" -DCMAKE_OBJC_COMPILER_TARGET=<arch>-apple-macos<floor> -DCMAKE_OBJC_FLAGS=--no-default-config -DCMAKE_EXE_LINKER_FLAGS=-fuse-ld=lld ```
- `sparkle-updater:12` (lines 2186–2190): x86_64 is at 10.9 and arm64 at 11.0. CMake's own compiler checks need these flags on Linux. Merge the two apps with `lipo-merge-tree.sh` under `LIPO="$CL/bin/llvm-lipo"`, and give the compat guard clang22's `OTOOL`, `LIPO`, `NM` and `STRING
- `sparkle-updater:13` (lines 2191–2196): ```sh app="$(sh "$SHIPYARD_SCRIPTS/build_updater.sh" --product <short> --display-name "<name>" \ --confirm-title "<title>" --confirm-body "<body>" --pubkey updater/ed25519_key.pub \ --version "$VERSION" --clang22-pin components/clang22 --ar
- `sparkle-updater:14` (lines 2197–2198): which configures shipyard's `updater/product` project per arch, merges, and prints the `.app`. The arches are the product's decision; arm64 is built on Linux or a modern Mac, not 10.9.
- `creating-a-family-repo:1` (lines 3717–3717): ## Creating a family repo
- `creating-a-family-repo:2` (lines 3719–3720): An agent may create the GitHub repo, with the maintainer's permission for that repo, and only through `scripts/setup-family-repo.sh`, so every repo starts with the same settings:
- `creating-a-family-repo:3` (lines 3722–3727): 1. `sh scripts/setup-family-repo.sh create NAME "DESCRIPTION"` makes `Mavergreen/NAME`, empty and **public**, and writes the family's settings: issues and projects on, wiki off, every merge method and auto-merge allowed, and Actions' token 
- `creating-a-family-repo:4` (lines 3728–3732): 2. Push the history to a branch first and let CI go green there (see "Propose a branch when only CI can prove it"), then push `main`. A workflow whose triggers all name `main` runs on no other branch, and GitHub lists no workflow until one 
- `creating-a-family-repo:5` (lines 3733–3740): 3. `sh scripts/setup-family-repo.sh settle NAME` again: with `main` there, it moves the open PRs based on the first-push branch to `main`, makes `main` the default branch and protects it, requiring what `scripts/required-checks.sh` prints f
- `creating-a-family-repo:6` (lines 3741–3743): 4. By hand, since GitHub's API cannot set them, as the script reminds you: Write on the org's `mavericks-vm-images` package for a repo whose workflow runs `Mavergreen/mavericks-vm`, and the `mavergreen-pins-bot` installation for one that ru
- `creating-a-family-repo:7` (lines 3744–3745): 5. No secrets: the repo already sees the org's `SPARKLE_PRIVATE_KEY`, `MAVERICKS_VM_KEY` and `PINS_BOT_PRIVATE_KEY`, because it is public. Do not tell the maintainer to set any.
- `creating-a-family-repo:8` (lines 3747–3748): `settle` is idempotent, so it also brings an existing repo back in line; `sh scripts/audit-repo-settings.sh` lists every repo that has drifted.
- `common-mistakes:1` (lines 3919–3919): ## Common mistakes
- `common-mistakes:2` (lines 3921–3922): - Telling the maintainer to add `SPARKLE_PRIVATE_KEY` or `MAVERICKS_VM_KEY` to a repo → they are org secrets every public repo already has; a repo-level copy would shadow the org's.
- `common-mistakes:3` (lines 3923–3923): - Hardcoding the upstream version in a test → self-blocks the next Renovate automerge.
- `common-mistakes:4` (lines 3924–3925): - `ignoreTests: false` (default) but no PR check → automerge **stalls forever**. Add the `pull_request` gate or set `ignoreTests: true`.
- `common-mistakes:5` (lines 3926–3926): - Auto-cutting on main with `cancel-in-progress: true` → a rapid second push cancels the release mid-flight.
- `common-mistakes:6` (lines 3927–3929): - Copying an older repo's **shared-group** `concurrency:` block → a queued publishing run is evicted by the next arrival and its release silently never happens: no tag, nothing red. Key the group on `github.run_id` so a run that can publish
- `common-mistakes:7` (lines 3930–3930): - Adding a PR trigger without the `rel=no unless main` guard → a PR build tries to publish.
- `common-mistakes:8` (lines 3931–3931): - Committing `VERSION`, or building assuming it exists → it's gitignored/workflow-written.
- `common-mistakes:9` (lines 3932–3932): - Reaching for a PAT to create the release tag → `gh release create` mints it under `GITHUB_TOKEN`.
- `common-mistakes:10` (lines 3933–3937): - Pushing a workflow change to a product while one of its release runs is in flight → that run's publish fails `403 Resource not accessible by integration` creating the release. `GITHUB_TOKEN` may not create a tag on a commit whose `.github
- `common-mistakes:11` (lines 3938–3938): - Vendoring shipyard or pinning its action to a SHA → consume `@v1` via the install action.

Run `shipyard-check --list` for implementation state. Structural accounting does not prove semantic completeness; complex passages must be split/reviewed before adopting their runner.
