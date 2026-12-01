# slim-host

State: planned migration; this entry does not claim portable enforcement.

Existing or intended home: `scripts/mavergreen.sh`. Tier: runtime.

Source obligations (frozen skill at 49620af0):

- `the-toolchain-one-product-default-target-10-9-x86-64:9` (lines 335–340): **Slimming thins only a product's host payload.** `mavergreen slim apply <product>`, run by every postinstall on the boot volume and never fatally, strips the other host arch's slice from the programs that run on this Mac and the libraries 
- `the-toolchain-one-product-default-target-10-9-x86-64:10` (lines 342–345): - **A product declares its host payload** with `stage_product.sh --slim-host GLOB` (repeatable; manifest array `slim-host`), and slim touches only files matching those globs. A product with none is never slimmed. A glob matches one path com
- `the-toolchain-one-product-default-target-10-9-x86-64:11` (lines 346–347): - **Target libraries are never slimmed**, including a library both host programs load and output links against (openssl's `lib/*.dylib`): such a product declares only its programs.
- `the-toolchain-one-product-default-target-10-9-x86-64:12` (lines 348–351): - **Slim never touches** a file inside a signed bundle, a hard-linked file, an archive, or a non-Mach-O file. It writes its marker, `var/mavergreen/slimmed/<product>`, before it changes anything. The postinstall never slims a volume other t
- `the-toolchain-one-product-default-target-10-9-x86-64:13` (lines 352–353): - **Conformance check `slim-host`** fails a product with fat Mach-O under `bin/` or `libexec/` that declares no `slim-host`; a deviation can excuse it.
- `the-toolchain-one-product-default-target-10-9-x86-64:14` (lines 355–357): **Revisit when** a product's host and target files share paths so that no glob separates them (the slimming rule); GitHub changes macOS runner availability or pricing; a toolchain's slices cannot share a target set; or storage limits bite o
- `where-a-product-may-install:1` (lines 3127–3127): ### Where a product may install
- `where-a-product-may-install:2` (lines 3129–3131): **Everything a pkg installs says it is ours, and lands where the family puts things.** Read from the payload itself (`artifact-facts.sh` expands each pkg; a filename or a recipe is a claim, the payload is the fact), twelve checks, each excu
- `where-a-product-may-install:3` (lines 3133–3133): | Check | Default rule | Deviation scoped to |
- `where-a-product-may-install:4` (lines 3134–3134): |---|---|---|
- `where-a-product-may-install:5` (lines 3135–3135): | `identifier` | the pkg's identifier is `dev.mavergreen.*` | the pkg filename |
- `where-a-product-may-install:6` (lines 3136–3136): | `bundle-id` | every TOP-LEVEL bundle (`.app`, `.prefPane`, `.kext`, `.bundle`, `.framework`, `.jdk`, …; not one nested inside another, so Sparkle.framework inside an updater is not asked) has a `CFBundleIdentifier` under `dev.mavergreen.*
- `where-a-product-may-install:7` (lines 3137–3137): | `launchd-label` | every `Library/Launch{Agents,Daemons}/*.plist` has a `Label` under `dev.mavergreen.*`, and is named `<Label>.plist` | the Label |
- `where-a-product-may-install:8` (lines 3138–3138): | `install-path` | every installed file or link is under `usr/local/mavergreen/<the product its manifest names>/`, `Applications/` or `Library/Application Support/Mavergreen/`, or is a `dev.mavergreen.*` launchd plist — or is under `usr/loc
- `where-a-product-may-install:9` (lines 3139–3139): | `manifest` | a pkg that installs anything besides the base's staged helper carries exactly one manifest; its `product` is its directory; its `identifier` is the one the registry gives that product, and one of the pkg's components; its `ou
- `where-a-product-may-install:10` (lines 3140–3140): | `base` | a pkg carrying a manifest lists `dev.mavergreen.base` as its first component | the pkg filename |
- `where-a-product-may-install:11` (lines 3141–3141): | `updater` | a Sparkle updater (a top-level bundle with `SUFeedURL`) is `Library/Application Support/Mavergreen/<short>-updater.app` with bundle id `<pkg identifier>.updater`; a pkg with an updater installs the LaunchAgent `<pkg identifier
- `where-a-product-may-install:12` (lines 3142–3142): | `feed` | an updater's `SUFeedURL` is `https://github.com/Mavergreen/<repo>/releases/latest/download/<short>.xml`; the dist carries `<short>.xml` for every updater its pkgs install (a build that does not sign runs `stand-in-feeds.sh`, whic
- `where-a-product-may-install:13` (lines 3143–3143): | `line` | a product of a line repo (one whose registered repo ends in `-<number>`) declares a line; a lined product's line, minus a `-cross` suffix (which goes when `scripts/retiring-cross-names` is empty, at the last pair family's merge),
- `where-a-product-may-install:14` (lines 3144–3144): | `repository` | with `$GITHUB_REPOSITORY` set, every product a release ships is registered to that repo (by name; the owner is not compared) | the pkg filename |
- `where-a-product-may-install:15` (lines 3145–3145): | `requires-on-host` | every manifest `requires-on-host` entry names `x86_64` or `arm64`, and a product the registry names that is not the manifest's own (see "The toolchain: one product, default target 10.9 x86_64") | the pkg filename |
- `where-a-product-may-install:16` (lines 3146–3146): | `slim-host` | a product with fat Mach-O under `bin/` or `libexec/` declares `slim-host` globs (see "The toolchain: one product, default target 10.9 x86_64") | the pkg filename |
- `where-a-product-may-install:17` (lines 3148–3149): Paths are relative to `/`, after each component's `install-location`; a manifest is read only from a component installed at `/`, since a product tree always is.
- `where-a-product-may-install:18` (lines 3151–3161): **Why a default, and why deviations stay legal.** An identifier or path that isn't ours collides with someone else's: tailscale once installed its daemon as `com.tailscale.tailscaled`, the Label upstream's own `tailscaled install-system-dae
- `where-a-product-may-install:19` (lines 3163–3168): ```markdown ## Conformance deviations - install-path:Library/Extensions/*: 10.9 loads third-party kexts only from here - bundle-id:as.acidanthera.*: upstream's kext, shipped unmodified under upstream's identity ```
- `where-a-product-may-install:20` (lines 3170–3178): **No upgrade migrations while the family has no users.** The 2026-09-22 flag day moved every identifier from `dev.modernmavericks.*` to `dev.mavergreen.*` without shipping code to retire the old names from existing installs, because there w

Run `shipyard-check --list` for implementation state. Structural accounting does not prove semantic completeness; complex passages must be split/reviewed before adopting their runner.
