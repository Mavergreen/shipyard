# compat-floor

State: implemented through final distribution conformance. The check
records the deployment floor independently from the SDK version on
shipped Mach-O slices. A product archive declares the installer floor
in its Distribution. A bare component's PackageInfo provides no installer
floor. Conformance requires a valid host minimum in an appcast naming that
exact component enclosure. A Distribution with a missing or invalid floor
fails independently of its appcast. Slices without usable deployment
metadata and recorded exceptions are disclosed in the result.

Implementation: `scripts/artifact-facts.sh`,
`scripts/check-artifact-conformance.sh`, and the early build guard
`scripts/assert_binary_compatible.sh`. Tier: artifact.

When matched native and cross Go or Clang product archives ship together with
measured Distribution minimums, each final appcast must advertise its own
enclosure's minimum. Shared notes separately describe the flagship package.
A floor deviation scoped to a package does not also excuse its appcast.

## Source context

These are source contexts for this named contract. Composite units also map to
other contracts; their other clauses are outside this contract. The source ledger
records those bindings. Implementation state above remains authoritative.

### shipyard-consume-its-facilities-never-hand-roll-them:29 (234–234)

Binding: Use the shared compatibility guard for floor, recorded SDK and symbols, with Objective-C sends when OBJC_STRICT is requested.

> | `mavericks_assert_binary_compatible` · `MavericksCompatGuard` · `assert_binary_compatible.sh` | proves a built binary is 10.9-safe (floor + recorded SDK + symbol set; with `OBJC_STRICT`, every Objective-C send) | a bespoke compat check |

### build-equivalence-a-10-9-build-a-build-elsewhere-core-invariant:4 (491–493)

Binding: Finding:  compat-floor/compat-symbols: gate every shipped binary for 10.9 floor and unavailable imports using shared guard or equivalent.

> - **Gate on the compat guard** (`mavericks_assert_binary_compatible`): fail the build if any shipped binary
>   declares a floor above 10.9 or links a symbol 10.9 lacks. This is the in-CI equivalence proof — every
>   project needs it (or an equivalent gate), since no 10.9 runner validates the output.

### sdk-pinning-checked-on-what-ships:15 (2420–2422)

Binding: Finding: sdk-pin/compat-floor: post-build guard checks each arch against sdk rule and exact MAVERICKS_ALLOW_ARCHS.

> - **Right after each build (early feedback).** The compat guard checks each slice against its arch's
>   rule. `MAVERICKS_ALLOW_ARCHS` gives the exact arch set (`mavericks_assert_binary_compatible` passes
>   `CMAKE_OSX_ARCHITECTURES`).

### artifact-conformance-checked-at-package-time:13 (2612–2615)

Binding: Conformance reads a product archive’s installer floor from Distribution. A bare component has no installer floor, so conformance requires a valid host minimum in an appcast naming that exact enclosure. The historical cross Go component advertised 11.0 even though the toolchain targets 10.9.

Go 1.26.5-mavericks.5 shipped the cross toolchain as a bare component. Its
appcast advertised macOS 11.0 for that enclosure, while the toolchain
targeted 10.9. In Go 1.26.10-mavericks.2 the cross Distribution and its
appcast both declared 11.0, and the flagship Distribution and its separate
appcast declared 10.9.5. These are the declared package and update floors.
Mach-O deployment metadata is measured independently.


### artifact-conformance-checked-at-package-time:30

The reported installer and update minima still need to match the
requirements of the shipped host programs. The arm64 `bin/go` executable
in both Go cross examples above records a macOS 12.0 Mach-O deployment
floor. Their 11.0 appcast minima and the later 11.0 Distribution floor
understate that recorded minimum. This observation is from packaged
bytes. Runtime acceptance remains a separate requirement.

Run `shipyard-check --list` for migration state. A source binding is not executable proof.
