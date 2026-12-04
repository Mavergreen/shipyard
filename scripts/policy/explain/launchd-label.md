# launchd-label

State: implemented in the public artifact tier.

Package plists in Library/LaunchAgents and Library/LaunchDaemons use a `dev.mavergreen.` Label and the filename `<Label>.plist`. Declare a reasoned exception against the label.

`shipyard-check --dist` reports this verdict from fresh package conformance.

## Source context

These are source contexts for this named contract. Composite units also map to
other contracts; their other clauses are outside this contract. The source ledger
records those bindings. Implementation state above remains authoritative.

### artifact-conformance-checked-at-package-time:10 (2595–2595)

Binding: Finding:  version-scheme/identifier/bundle-id/launchd-label/install-path/manifest/base/sdk-pin/cxxabi-single: enforce declared version shape, family identifiers/layout/base order, archive floor10.9.5, pinned per-slice SDK and single C++ runtime; split into atomic contracts.

> | Siblings | the version has the shape of the scheme `## Versioning` declares (`<upstream>-mavericks.N` with none; see "Versioning"); pkg identifier, top-level bundle identifiers and launchd Labels under `dev.mavergreen.*`; installed files only where the family installs, with a manifest and the base component first (see "Install layout and identity", below); a product archive declares the 10.9.5 floor; every shipped Mach-O slice records its arch's pinned SDK (see "SDK pinning"); no shipped Mach-O carries or loads a second C++ runtime (below) |

### where-a-product-may-install:7 (3169–3169)

Binding: Finding: launchd-label: Library LaunchAgents/Daemons label dev.mavergreen and filename label.plist; exception keyed label.

> | `launchd-label` | every `Library/Launch{Agents,Daemons}/*.plist` has a `Label` under `dev.mavergreen.*`, and is named `<Label>.plist` | the Label |

Run `shipyard-check --list` for migration state. A source binding is not executable proof.
