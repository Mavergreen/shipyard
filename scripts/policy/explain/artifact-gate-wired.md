# artifact-gate-wired

State: implemented as a checkout check in `scripts/policy/rules/package-source.sh`.

When an authored package producer has a release workflow, the checkout check
binds the final `artifact-facts.sh | check-artifact-conformance.sh` step to the exact directory
collected by the required upload step. Scoped globs can select files under that
directory. The native reader supports direct streams and a captured fact stream
from the same shared producer, including a distribution directory bound through
a literal runner-temp export. Unresolved steps between measurement and
collection block the proof. The shared publisher must depend on the
producer and consume that named artifact. A local shared publisher also has
to pass the native release asset gate. A workflow can have a scoped
`artifact-conformance` reason or delegate its package building to registered
consumers as a `pkg-builder-library`. Custom collection or publication paths
whose binding is unavailable report blocked. The check reads workflow source.
The final conformance check runs when the workflow builds the actual package.

## Source context

These are source contexts for this named contract. Composite units also map to
other contracts; their other clauses are outside this contract. The source ledger
records those bindings. Implementation state above remains authoritative.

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

### sdk-pinning-checked-on-what-ships:14 (2417–2419)

Binding: Finding: sdk-pin/artifact-gate-wired: package facts enumerate each slice in pkg and shipped archive, conformance checks every one.

> - **At package time, on everything the release contains (the gate).** `artifact-facts.sh` emits a
>   `macho` fact for every Mach-O slice in every pkg payload and shipped tarball, and conformance's
>   `sdk-pin` rule checks each one. Check 21 already makes every pkg-building repo run conformance.

### artifact-conformance-checked-at-package-time:2 (2572–2573)

Binding: Finding:  artifact-gate-wired: repo gate and package-time output conformance distinct; run artifact checker before publish when artifacts exist.

> The conventions gate constrains the REPO. `check-artifact-conformance.sh` constrains what comes OUT,
> and runs at package time — before publish, where the artifacts exist.

### family-conventions-checked-not-just-written-down:23 (3408–3408)

Binding: Finding:  artifact-gate-wired: check21 identifies pkg producers and requires noncomment conformance or reasoned exemption; library-only exemption refused if actual package publication detected, legacy stevedore paths grandfathered.

> | **21.** A repo that builds a `.pkg` (a tracked `pkgbuild`/`productbuild` call outside `tests/` and `test/`, a non-comment `stevedore component` or `stevedore product`, an invocation of `build_component_pkg.sh` or `set_install_floor.sh` (`sh …`, or the path at command position; an echo or comment is not one), or a workflow that runs `sign_and_appcast.sh`; a stevedore-only path can be grandfathered, below) runs `check-artifact-conformance.sh` in some workflow, on a non-comment line — or declares `- artifact-conformance: <reason>`. Checks 21, 24 and 29 judge the repo that publishes the pkg: a build-chain library whose release is a tarball (golang-port) declares `- pkg-builder-library: <reason>`, and the gate refuses that once any workflow names a `.pkg`, runs `sign_and_appcast.sh`, or runs a pkg-building file directly or through scripts that name one, since what a release uploads is filled by scripts and cannot be read statically | The identity and install-path rules ("Install layout and identity") live in the conformance checker, so a product that never calls it is exempt from all of them by omission — four products were, when those rules landed. Exempt-by-default is the opposite of a convention |

Run `shipyard-check --list` for migration state. A source binding is not executable proof.
