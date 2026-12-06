# build-outside-source

State: implemented as a checkout check in `scripts/policy/rules/build-outputs.sh`
and as a configure-time guard in the installed `MavericksToolchain.cmake`.

The checkout check rejects literal source-local CMake destinations in authored
presets, shell commands, and workflows, and the known `build-x86_64` and
`build-arm64` symlink names. The toolchain checks actual configure paths before
SDK setup, including a caller-provided build root or explicit `-B`. It checks
both the original path and its physical directory, so a symlink in either
direction cannot put the build inside the source checkout. A separate sibling
directory works normally. The typed checkout result is limited to destinations
the source reader can resolve. The configure guard covers actual CMake
destinations that reached the shared toolchain.

A source-relative destination in a sole literal `cd ... && cmake ...` chain
is resolved from the directory selected by that chain. In a workflow, the
step's declared working directory supplies the starting location.

## Source context

The historical symlink quotation below predates the shared toolchain guard. The current guard refuses the authored checkout path even when its symlink target is external. Git's trailing-slash ignore pattern still matches directories only.

These are source contexts for this named contract. Composite units also map to
other contracts; their other clauses are outside this contract. The source ledger
records those bindings. Implementation state above remains authoritative.

### build-out-of-the-source-tree-onto-fast-local-storage:2 (396–399)

Binding: Finding:  build-outside-source: never place build directory under sourceDir; NFS rationale.

> **A family checkout may live on NFS, so never put a build directory under
> `${sourceDir}`.** `~/Documents/code` is an NFS automount on the maintainer's
> 10.9 box; every `.o`, every link, and every test fixture written under the
> source tree goes over the network.

### build-out-of-the-source-tree-onto-fast-local-storage:13 (426–434)

Binding: Finding:  preset-root-derived and build-outside-source: checkout-specific binary dirs; no hardcoded developer paths or sourceDir/build-*; protect distinct checkout caches.

>   `${sourceDirName}` is the name of the checkout directory, so it differs per
>   checkout — this matters because shipyard itself has three checkouts in this tree
>   at once, and a repo can be checked out under more than one path spelling. A
>   `binaryDir` that did not vary by checkout would make two checkouts of the same
>   repo share one `CMakeCache.txt`, and CMake would refuse to reconfigure either one
>   ("does not match the source ... used to generate cache"). Leaving `binaryDir` out
>   of the consumer's own preset also removes a per-repo chance to typo the path. Do
>   NOT hardcode a developer's local path here, and do NOT use `${sourceDir}/build-*`
>   — both put the build back inside the (possibly NFS) source tree.

### build-out-of-the-source-tree-onto-fast-local-storage:26 (470–474)

Binding: Finding:  build-outside-source: no sourceDir/build-x86_64 symlink; slash ignore does not ignore link.

> - **Do not "fix" this with a symlink** at `${sourceDir}/build-x86_64`. It works
>   — CMake writes through it and the objects land locally — but a `.gitignore`
>   entry written as `build-x86_64/` (with the trailing slash) matches a
>   DIRECTORY and NOT a symlink, so the link shows up as untracked and pollutes
>   `git status` for everyone. Verified, not assumed.

The later checked instruction preserves the source boundary and Git's directory rule.

> - **Keep `${sourceDir}/build-x86_64` out of the build path, including symlinks.** The shared
>   toolchain refuses a build path authored inside the checkout even when it resolves to
>   external storage. A `.gitignore` pattern of `build-x86_64/` matches directories, so that
>   pattern alone leaves a symlink of the same name visible to Git.

### a-rust-product-builds-on-linux:3 (1194–1211)

Binding: Finding: EXAMPLE Rust CI YAML illustrates :2 plus history-complete, shipyard-install, build-outside-source and package gates; specific runner timeout is example unless separately required.

> ```yaml
>   build:
>     runs-on: ubuntu-latest
>     timeout-minutes: 60
>     steps:
>       - uses: actions/checkout@v7
>         with: { fetch-depth: 0, persist-credentials: false }
>       - uses: Mavergreen/shipyard/.github/actions/install@v1
>       - name: Build out of tree
>         run: echo "MAVERICKS_BUILD_ROOT=$RUNNER_TEMP/mm-build" >> "$GITHUB_ENV"
>       - name: The 10.9 cargo environment (pinned rust, clang22, SDK)
>         run: sh "$SHIPYARD_SCRIPTS/cargo-env.sh" components/rust >> "$GITHUB_ENV"
>       - name: Build and gate
>         run: sh build/build.sh
>       - name: Package
>         run: sh build/package.sh
>       # ... tests, notes, feed, artifact conformance and upload, unchanged ...
> ```

Run `shipyard-check --list` for migration state. A source binding is not executable proof.
