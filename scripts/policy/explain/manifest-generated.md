# manifest-generated

State: implemented through product staging.

The stage operation generates the manifest from the registered product,
its staging options, and the completed payload. It replaces a caller's
existing manifest with the generated one and records declared generated
paths without requiring those paths to be in the payload.

Pass `--line LINE` to record the product's line in the generated manifest.
Omit the option for an unlined product. Staging then writes an empty line
scalar, which the package facts report as `none`.

Pass `--generated REL` once per install-created path outside the product's
tree. A preset can use it for a viewer app it materializes on the target.
Paths are relative to the target volume root. Empty segments, dot segments,
trailing slashes, newlines, and paths under `usr/local/mavergreen` are refused.
The manifest preserves entry order. During uninstall the installed helper
validates and removes the listed paths. Staging accepts entries before the
paths exist.

Implementation: `scripts/render-manifest.sh`. Tier: stage-product operation.

## Source context

These are source contexts for this named contract. Composite units also map to
other contracts; their other clauses are outside this contract. The source ledger
records those bindings. Implementation state above remains authoritative.

### the-manifest-product-mavergreen-plist:2 (2914–2916)

Binding: Finding:  manifest-generated: stage_product renders manifest, never manual; installed discovery globs product manifests and absent tree disappears.

> Written by `stage_product.sh`, never by hand. Anything that wants to know what is installed — the
> helper, conformance — globs `/usr/local/mavergreen/*/mavergreen.plist`, so a product that is gone
> has nothing left to prune.

### the-manifest-product-mavergreen-plist:5 (2920–2920)

Binding: Finding:  manifest-generated/registry-line-identity: identifier comes from registry and receipt, not user flag.

> | `identifier` | the registry | the pkg receipt; not a flag, so it cannot disagree with the registry |

### the-manifest-product-mavergreen-plist:6 (2921–2921)

Binding: Finding:  manifest-generated: name from --name display.

> | `name` | `--name` | display |

### the-manifest-product-mavergreen-plist:7 (2922–2922)

Binding: Finding:  manifest-generated/product-single-prefix: product short from --product equals containing tree directory.

> | `product` | `--product` | the short name; must equal the tree's directory name |

### the-manifest-product-mavergreen-plist:8 (2923–2923)

Binding: Finding:  manifest-generated/line-group: group from --group defaults product.

> | `group` | `--group` | defaults to `product` |

### the-manifest-product-mavergreen-plist:9 (2924–2924)

Binding: Finding:  manifest-generated/line-group: line from --line, empty for single-line product.

> | `line` | `--line` | empty for a product with one line |

### the-manifest-product-mavergreen-plist:10 (2925–2925)

Binding: Finding:  manifest-generated/version-derived: version value from --version.

> | `version` | `--version` | |

### the-manifest-product-mavergreen-plist:11 (2926–2926)

Binding: Finding:  manifest-generated/feed: appcast from registry when updater staged, otherwise empty; reject --appcast.

> | `appcast` | the registry | the product's feed (`product-name.sh feed <product>`) when it stages an updater, else empty; `--appcast` is refused |

### the-manifest-product-mavergreen-plist:12 (2927–2927)

Binding: Finding:  manifest-generated/export-exclusions: repeatable --exclude tree-relative paths omitted from farm.

> | `exports-exclude` | `--exclude`, repeatable | tree-relative paths kept out of the farm |

### the-manifest-product-mavergreen-plist:13 (2928–2928)

Binding: Finding:  manifest-generated/system-replace-target: repeatable --replaces absolute system path to tree path.

> | `replaces` | `--replaces /abs/path=tree/path`, repeatable | system-replace, below |

### the-manifest-product-mavergreen-plist:15 (2930–2930)

Binding: Finding:  manifest-generated: --generated names install-created outside files without payload, same outside shape and not required to exist.

> | `generated` | `--generated REL`, repeatable | files the product creates at install time outside its tree, which no payload carries (a preset's materialized viewer app); same shape rules as `outside`, never required to exist |

### stage-product-sh-the-one-way-to-get-install-scripts:2 (3049–3053)

Binding: Finding: stage-product-only/manifest-generated: stage product tree and OS-mandated extras, reject empty stage; outside-only product retains tree+manifest, generate both scripts.

> Stage the product's files under `<stage>/usr/local/mavergreen/<product>/` (and anything the OS
> dictates elsewhere), then call `sh "$SHIPYARD_SCRIPTS/stage_product.sh"`. It refuses a stage with
> nothing in it; a product whose every file lives where the OS dictates still gets a tree, holding just
> its manifest. It writes the manifest and both
> scripts:

Run `shipyard-check --list` for migration state. A source binding is not executable proof.
