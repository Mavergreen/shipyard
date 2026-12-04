# bundle-id

State: implemented in the public artifact tier.

Top-level bundles in the installed package volume use the `dev.mavergreen.` identifier namespace. A nested bundle belongs to its enclosing bundle. Declare a reasoned exception against the bundle identifier.

`shipyard-check --dist` reports this verdict from fresh package conformance.

## Source context

These are source contexts for this named contract. Composite units also map to
other contracts; their other clauses are outside this contract. The source ledger
records those bindings. Implementation state above remains authoritative.

### artifact-conformance-checked-at-package-time:10 (2595–2595)

Binding: Finding:  version-scheme/identifier/bundle-id/launchd-label/install-path/manifest/base/sdk-pin/cxxabi-single: enforce declared version shape, family identifiers/layout/base order, archive floor10.9.5, pinned per-slice SDK and single C++ runtime; split into atomic contracts.

> | Siblings | the version has the shape of the scheme `## Versioning` declares (`<upstream>-mavericks.N` with none; see "Versioning"); pkg identifier, top-level bundle identifiers and launchd Labels under `dev.mavergreen.*`; installed files only where the family installs, with a manifest and the base component first (see "Install layout and identity", below); a product archive declares the 10.9.5 floor; every shipped Mach-O slice records its arch's pinned SDK (see "SDK pinning"); no shipped Mach-O carries or loads a second C++ runtime (below) |

### where-a-product-may-install:6 (3168–3168)

Binding: Finding: bundle-id: top-level bundles only use dev.mavergreen identifier; nested bundle exempt, deviation keyed identifier.

> | `bundle-id` | every TOP-LEVEL bundle (`.app`, `.prefPane`, `.kext`, `.bundle`, `.framework`, `.jdk`, …; not one nested inside another, so Sparkle.framework inside an updater is not asked) has a `CFBundleIdentifier` under `dev.mavergreen.*` | the identifier |

### where-a-product-may-install:19 (3195–3200)

Binding: Finding: EXAMPLE scoped install-path and bundle-id deviations canonical where-a-product-may-install:18 and :2; not literal universal exceptions.

> ```markdown
> ## Conformance deviations
>
> - install-path:Library/Extensions/*: 10.9 loads third-party kexts only from here
> - bundle-id:as.acidanthera.*: upstream's kext, shipped unmodified under upstream's identity
> ```

Run `shipyard-check --list` for migration state. A source binding is not executable proof.
