# shared-helper-only

State: implemented for Shipyard's cataloged helper definitions and executable
entry points in authored product source.

`shipyard-check --root . --kind product` reads tracked CMake, shell and
workflow source to identify protected definitions and duplicated helper
scripts. The owner catalog names each authoritative Shipyard definition.
The documented Mavericks VM pre-install bootstrap copy has an exception
bound to its exact repository, path, and verified historical Shipyard bytes.
Changes to that pin require a renewed review of the bootstrap source.

Independent rewrites under unrelated names require review. Runtime behavior
of the shared facilities is proven by their individual operation contracts.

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

### shipyard-consume-its-facilities-never-hand-roll-them:1 (70–70)

Binding: Consume shared facilities rather than hand-rolling them; following paragraphs specify individual facilities.

> ## shipyard: consume its facilities, never hand-roll them

### shipyard-consume-its-facilities-never-hand-roll-them:2 (72–77)

Binding: Install via install@v1 with pinned cmake before package and exported PATH/scripts; use find_package, without ordinary consumer prefix overrides, vendoring or manual install.

> - Install via its **action**: `uses: Mavergreen/shipyard/.github/actions/install@v1`. On a macOS
>   runner it verifies and installs the pinned cmake product first, then shipyard's released `.pkg`.
>   It adds `/usr/local/mavergreen/bin` to `$GITHUB_PATH` (a
>   job's steps are not login shells, so `paths.d` never reaches them) and exports `SHIPYARD_SCRIPTS`
>   (`/usr/local/mavergreen/shipyard/share/cmake/MavericksShipyard/scripts`). Consume the CMake
>   side with `find_package` — **no `CMAKE_PREFIX_PATH`, no vendored copy, no hand-run `--install`.**

### shipyard-consume-its-facilities-never-hand-roll-them:18 (202–202)

Binding: Reuse a sibling checkout locally rather than duplicating its logic.

> - Reuse a sibling checkout of shipyard locally; don't duplicate its logic.

### shipyard-consume-its-facilities-never-hand-roll-them:23 (226–227)

Binding: Consume shared SDK/floor/mode/updater/signing/compatibility facilities rather than duplicating them.

> **Use its facilities for 10.9-correctness — do NOT reinvent SDK fetching, floors, build-mode handling,
> updaters, signing, or compat checks:**

### shipyard-consume-its-facilities-never-hand-roll-them:26 (231–231)

Binding: Use shared host mode detection with mavericks only on 10.9.x and modern elsewhere.

> | `mavericks_build_mode` · `MavericksMode` · `mavericks_mode.sh` | reports the build host: `mavericks` on a 10.9.x host, `modern` anywhere else | arch/host detection |

### shipyard-consume-its-facilities-never-hand-roll-them:29 (234–234)

Binding: Use the shared compatibility guard for floor, recorded SDK and symbols, with Objective-C sends when OBJC_STRICT is requested.

> | `mavericks_assert_binary_compatible` · `MavericksCompatGuard` · `assert_binary_compatible.sh` | proves a built binary is 10.9-safe (floor + recorded SDK + symbol set; with `OBJC_STRICT`, every Objective-C send) | a bespoke compat check |

### shipyard-consume-its-facilities-never-hand-roll-them:30 (235–235)

Binding: Use the shared Sparkle builder/stager with framework self-fetch, not bespoke Sparkle wiring.

> | `mavericks_add_updater_app` · `MavericksSparkle` · `stage_updater.sh` | builds/stages the Sparkle updater (self-fetches the framework) | wiring Sparkle by hand |

### shipyard-consume-its-facilities-never-hand-roll-them:31 (236–236)

Binding: Apply sorted patches without fuzz once per recorded SHA set; same-set no-op and changed-set refusal belong to the shared operation.

> | `apply_patches.sh SRC PATCHDIR` | applies `PATCHDIR/*.patch` to an unpacked source once, in name order with no fuzz; records their SHA-256s in `SRC/.mavergreen-patches`, no-ops on the same set, refuses a tree patched with another | a hand-rolled `patch` loop |

### shipyard-consume-its-facilities-never-hand-roll-them:33 (238–238)

Binding: Use shared EdDSA signing/appcast generation with the fetched signer.

> | `sign_and_appcast.sh` · `gen_appcast.sh` | EdDSA-signs + renders the appcast (fetches `ed25519-sign` via `gh`) | rolling your own signing |

### shipyard-consume-its-facilities-never-hand-roll-them:35 (240–240)

Binding: Shared curl retries reset/stall/429/5xx from scratch up to configured/default5; 404 fails immediately, file/stdout publish only on success, and 10.9 curl compatibility is retained.

> | `shipyard_curl URL OUT\|-` · `mavericks_fetch.sh` | one download, retried from scratch on a reset, a stall, HTTP 429 or 5xx (up to `SHIPYARD_FETCH_TRIES`, default 5); a 404 fails at once; `OUT` appears only complete, and `-` prints the body only after the attempt that succeeded; runs on 10.9's curl 7.30 | a bare `curl`, or `curl --retry` (it does not retry a connection reset) |

### shipyard-consume-its-facilities-never-hand-roll-them:38 (243–243)

Binding: Shared updater builder configures each arch with clang22 and merges on all three hosts; no per-repo duplicate.

> | `build_updater.sh` | a product's Sparkle updater `.app` from its inputs, per arch with clang22 and merged, on Linux, a modern Mac or 10.9 | a per-repo copy of the per-arch configure and `lipo-merge-tree.sh` merge |

### version-scaffolding-shared-wrapped:5 (1498–1501)

Binding: Finding: root-derived/shared-helper-only: wrapper sets MAVERICKS_ROOT from own location, lib only defaults it; repo helpers follow shared sourcing, never copy shared functions.

> - **`$MAVERICKS_ROOT` is the family-wide root variable** the shared logic reads. The wrapper sets it
>   from its own location (a wrapper knows its repo definitively); `lib.sh` only defaults it, since it
>   may be sourced where the root is already established. Repo-specific helpers go in the repo's
>   `lib.sh` *after* sourcing the shared one — never as a copy of a shared function.

### git-sources-digest-pin-don-t-tofu-and-don-t-hand-roll-the-clone:2 (2096–2100)

Binding: Finding: source-digest-pinned/shared-helper-only: use shipyard clone_pinned REPO REF DIGEST DEST, cache and fail closed unless exact commit; never vendor copy or trust tag alone.

> When you build from a **git clone** (not a checksummed tarball or a signed artifact), pin the **commit
> digest**, not just the tag — a git tag is mutable, so a tag-only pin trusts it not to move. Use the
> shared **`scripts/clone_pinned.sh REPO REF DIGEST DEST`** (bats-tested): it fetches the pinned source
> into a shared cache and fails closed unless the checkout is exactly `DIGEST` (moved/forced tag, MITM,
> wrong ref all bail). **Do not vendor your own `clone_pinned.sh`** — consume shipyard's.

See `tests/policy-shared-helper-only-test.sh` for source and ownership fixtures.
