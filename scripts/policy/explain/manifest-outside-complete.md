# manifest-outside-complete

State: implemented in shared staging and the public artifact tier.

The stage writer derives the outside list after placing the updater.
`shipyard-check --dist` independently enumerates the installed paths and
compares the manifest against the complete list, with nested files collapsed
to the outermost supported bundle. A package-scoped manifest deviation can
excuse a recorded difference.

Existing or intended home: `scripts/render-manifest.sh`. Tier: artifact.

## Source context

These are source contexts for this named contract. Composite units also map to
other contracts; their other clauses are outside this contract. The source ledger
records those bindings. Implementation state above remains authoritative.

### the-manifest-product-mavergreen-plist:14 (2929–2929)

Binding: Finding:  manifest-outside-complete: outside derived from all staged files/links outside tree, collapsed to enclosing app/kext/prefPane/plugin/bundle/framework/jdk.

> | `outside` | **the stage itself** | every file or link staged outside the tree, collapsed to its enclosing `.app`, `.kext`, `.prefPane`, `.plugin`, `.bundle`, `.framework` or `.jdk` |

### the-manifest-product-mavergreen-plist:16 (2932–2934)

Binding: Finding:  manifest-outside-complete/manifest-roundtrip: render manifest last after updater staging and require each scalar roundtrips exactly.

> `outside` is read from whatever is staged when the manifest is rendered, which is why
> `stage_product.sh` renders it last, after the updater is staged. Every scalar value must read back
> exactly as written, or rendering fails: a manifest quietly missing its `name` is worse than a failed build.

### where-a-product-may-install:9 (3171–3171)

Binding: Finding: manifest/manifest-outside-complete: exactly one manifest for nonbase payload, product matches tree, registry identifier in pkg, outside complete/used/safe and generated safe but need not exist; exception pkg filename.

> | `manifest` | a pkg that installs anything besides the base's staged helper carries exactly one manifest; its `product` is its directory; its `identifier` is the one the registry gives that product, and one of the pkg's components; its `outside` names everything installed outside the tree, exactly as uninstall would remove it (the entry itself, or a bundle directory and what is inside it), with no entry left unused and none in a shape the helper refuses; every `generated` entry has a shape the helper accepts, and need not be in the payload | the pkg filename |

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

Run `shipyard-check --list` for migration state. A source binding is not executable proof.
