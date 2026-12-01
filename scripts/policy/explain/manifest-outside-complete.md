# manifest-outside-complete

State: planned migration; this entry does not claim portable enforcement.

Existing or intended home: `scripts/render-manifest.sh`. Tier: artifact.

Source obligations (frozen skill at 49620af0):

- `the-manifest-product-mavergreen-plist:1` (lines 2887–2887): ### The manifest (`<product>/mavergreen.plist`)
- `the-manifest-product-mavergreen-plist:2` (lines 2889–2891): Written by `stage_product.sh`, never by hand. Anything that wants to know what is installed — the helper, conformance — globs `/usr/local/mavergreen/*/mavergreen.plist`, so a product that is gone has nothing left to prune.
- `the-manifest-product-mavergreen-plist:3` (lines 2893–2893): | Key | From | Notes |
- `the-manifest-product-mavergreen-plist:4` (lines 2894–2894): |---|---|---|
- `the-manifest-product-mavergreen-plist:5` (lines 2895–2895): | `identifier` | the registry | the pkg receipt; not a flag, so it cannot disagree with the registry |
- `the-manifest-product-mavergreen-plist:6` (lines 2896–2896): | `name` | `--name` | display |
- `the-manifest-product-mavergreen-plist:7` (lines 2897–2897): | `product` | `--product` | the short name; must equal the tree's directory name |
- `the-manifest-product-mavergreen-plist:8` (lines 2898–2898): | `group` | `--group` | defaults to `product` |
- `the-manifest-product-mavergreen-plist:9` (lines 2899–2899): | `line` | `--line` | empty for a product with one line |
- `the-manifest-product-mavergreen-plist:10` (lines 2900–2900): | `version` | `--version` | |
- `the-manifest-product-mavergreen-plist:11` (lines 2901–2901): | `appcast` | the registry | the product's feed (`product-name.sh feed <product>`) when it stages an updater, else empty; `--appcast` is refused |
- `the-manifest-product-mavergreen-plist:12` (lines 2902–2902): | `exports-exclude` | `--exclude`, repeatable | tree-relative paths kept out of the farm |
- `the-manifest-product-mavergreen-plist:13` (lines 2903–2903): | `replaces` | `--replaces /abs/path=tree/path`, repeatable | system-replace, below |
- `the-manifest-product-mavergreen-plist:14` (lines 2904–2904): | `outside` | **the stage itself** | every file or link staged outside the tree, collapsed to its enclosing `.app`, `.kext`, `.prefPane`, `.plugin`, `.bundle`, `.framework` or `.jdk` |
- `the-manifest-product-mavergreen-plist:15` (lines 2905–2905): | `generated` | `--generated REL`, repeatable | files the product creates at install time outside its tree, which no payload carries (a preset's materialized viewer app); same shape rules as `outside`, never required to exist |
- `the-manifest-product-mavergreen-plist:16` (lines 2907–2909): `outside` is read from whatever is staged when the manifest is rendered, which is why `stage_product.sh` renders it last, after the updater is staged. Every scalar value must read back exactly as written, or rendering fails: a manifest quie

Run `shipyard-check --list` for implementation state. Structural accounting does not prove semantic completeness; complex passages must be split/reviewed before adopting their runner.
