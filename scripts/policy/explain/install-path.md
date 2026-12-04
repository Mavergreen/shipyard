# install-path

State: implemented. The artifact tier checks every installed file and link
relative to the package target volume. It uses the installed manifest to
identify the product, checks for the base component before accepting base
paths, and limits root launchd files to top-level family plists. A path glob
with a recorded reason can exempt the matching paths.

Existing or intended home: `scripts/check-artifact-conformance.sh`. Tier: artifact.

## Source context

These are source contexts for this named contract. Composite units also map to
other contracts; their other clauses are outside this contract. The source ledger
records those bindings. Implementation state above remains authoritative.

### artifact-conformance-checked-at-package-time:10 (2595–2595)

Binding: Finding:  version-scheme/identifier/bundle-id/launchd-label/install-path/manifest/base/sdk-pin/cxxabi-single: enforce declared version shape, family identifiers/layout/base order, archive floor10.9.5, pinned per-slice SDK and single C++ runtime; split into atomic contracts.

> | Siblings | the version has the shape of the scheme `## Versioning` declares (`<upstream>-mavericks.N` with none; see "Versioning"); pkg identifier, top-level bundle identifiers and launchd Labels under `dev.mavergreen.*`; installed files only where the family installs, with a manifest and the base component first (see "Install layout and identity", below); a product archive declares the 10.9.5 floor; every shipped Mach-O slice records its arch's pinned SDK (see "SDK pinning"); no shipped Mach-O carries or loads a second C++ runtime (below) |

### where-a-product-may-install:2 (3161–3163)

Binding: Finding: install-path/exception-scoped: inspect actual expanded pkg payload and twelve identity/layout checks; deviations scoped and reasoned.

> **Everything a pkg installs says it is ours, and lands where the family puts things.** Read from the
> payload itself (`artifact-facts.sh` expands each pkg; a filename or a recipe is a claim, the payload
> is the fact), twelve checks, each excusable only by a scoped, reasoned deviation:

### where-a-product-may-install:8 (3170–3170)

Binding: Finding: install-path: payload file/link under registered product tree, Applications, family Application Support, matching launchd plist or .base when component present; exception glob installed path.

> | `install-path` | every installed file or link is under `usr/local/mavergreen/<the product its manifest names>/`, `Applications/` or `Library/Application Support/Mavergreen/`, or is a `dev.mavergreen.*` launchd plist — or is under `usr/local/mavergreen/.base/` in an archive that carries `dev.mavergreen.base` | the installed path (glob; `*` spans `/` and spaces) |

### where-a-product-may-install:17 (3180–3181)

Binding: Finding: install-path/manifest: paths resolved relative / after component install-location, manifest only from component installed at /.

> Paths are relative to `/`, after each component's `install-location`; a manifest is read only from a
> component installed at `/`, since a product tree always is.

### where-a-product-may-install:18 (3183–3193)

Binding: Finding: install-path/manifest-outside-complete: OS-mandated locations allowed with scoped reason, outside still lists them and even outside-only product retains manifest tree; updater support path remains until retirement.

> **Why a default, and why deviations stay legal.** An identifier or path that isn't ours collides with
> someone else's: tailscale once installed its daemon as `com.tailscale.tailscaled`, the Label upstream's
> own `tailscaled install-system-daemon` writes, so the two installs could silently overwrite each other.
> But some products genuinely must go elsewhere, only where the OS dictates, and those say so: a kext
> loads only from `/Library/Extensions`, a prefpane only from `/Library/PreferencePanes`, a
> BezelServices plugin only from where BezelServices looks. (swift-runtime once kept `/usr/lib/swift` on
> this ground; since 6.4.0-mavericks.2 programs find it through an rpath into its tree,
> `/usr/local/mavergreen/swift-runtime/lib/swift`, so it needs no exception.) Each such file is still in `outside`,
> because rendering lists it, so uninstall removes it; and even a product whose every file lives where
> the OS dictates still stages a tree, since its manifest is how uninstall finds them. Sparkle updaters
> stay in `Library/Application Support/Mavergreen/` until Mavericks Lineup retires them.

### where-a-product-may-install:19 (3195–3200)

Binding: Finding: EXAMPLE scoped install-path and bundle-id deviations canonical where-a-product-may-install:18 and :2; not literal universal exceptions.

> ```markdown
> ## Conformance deviations
>
> - install-path:Library/Extensions/*: 10.9 loads third-party kexts only from here
> - bundle-id:as.acidanthera.*: upstream's kext, shipped unmodified under upstream's identity
> ```

Run `shipyard-check --list` for migration state. A source binding is not executable proof.
