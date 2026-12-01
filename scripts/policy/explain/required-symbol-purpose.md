# required-symbol-purpose

State: planned migration; this entry does not claim portable enforcement.

Existing or intended home: `scripts/assert_binary_compatible.sh`. Tier: artifact.

Source obligations (frozen skill at 49620af0):

- `build-equivalence-a-10-9-build-a-build-elsewhere-core-invariant:1` (lines 476–476): ## Build equivalence: a 10.9 build ≡ a build elsewhere (core invariant)
- `build-equivalence-a-10-9-build-a-build-elsewhere-core-invariant:2` (lines 478–480): The product must run on **10.9**, but **there is no 10.9 build runner in CI** — every project builds on Linux or a modern Mac. So each project MUST establish that that build equals one made on 10.9, via shipyard's facilities rather than tru
- `build-equivalence-a-10-9-build-a-build-elsewhere-core-invariant:3` (lines 482–485): - Build through the same preset (`mavericks-x86_64`) on every host, so a 10.9 build and a build elsewhere are one recipe against the same pinned 10.9 SDK and floor — not two divergent paths. `mavericks_build_mode` tells a script which host 
- `build-equivalence-a-10-9-build-a-build-elsewhere-core-invariant:4` (lines 486–488): - **Gate on the compat guard** (`mavericks_assert_binary_compatible`): fail the build if any shipped binary declares a floor above 10.9 or links a symbol 10.9 lacks. This is the in-CI equivalence proof — every project needs it (or an equiva
- `build-equivalence-a-10-9-build-a-build-elsewhere-core-invariant:5` (lines 489–512): - **Objective-C sends are measured, not listed (opt-in until every product is measured).** By default the guard's Objective-C check is a short selector list (`labelColor` and friends): it catches only what it names, and Codex 0.165.0 aborte
- `build-equivalence-a-10-9-build-a-build-elsewhere-core-invariant:6` (lines 513–522): - **`MAVERICKS_REQUIRE_DEFINED_SYMBOLS` is product-specific — do NOT copy golang's blindly.** The guard already denies the common post-10.9 symbols (`_clock_gettime`, `_os_unfair_lock_*`, `_os_log*`, …) as *undefined imports* by default. `R
- `build-equivalence-a-10-9-build-a-build-elsewhere-core-invariant:7` (lines 523–525): - Where a stronger proof fits, keep a **characterization reference**: commit a trusted 10.9-built artifact and compare the CI build against it (magic-trackpad2's kext characterization), and/or an emulated smoke on real 10.9 in the acceptanc
- `build-equivalence-a-10-9-build-a-build-elsewhere-core-invariant:8` (lines 526–526): - Back it with **out-of-band re-validation on real 10.9 hardware** before trusting a release.

Run `shipyard-check --list` for implementation state. Structural accounting does not prove semantic completeness; complex passages must be split/reviewed before adopting their runner.
