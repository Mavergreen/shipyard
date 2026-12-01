# slim-target-preserved

State: planned migration; this entry does not claim portable enforcement.

Existing or intended home: `scripts/mavergreen.sh`. Tier: runtime.

Source obligations (frozen skill at 49620af0):

- `the-toolchain-one-product-default-target-10-9-x86-64:9` (lines 335–340): **Slimming thins only a product's host payload.** `mavergreen slim apply <product>`, run by every postinstall on the boot volume and never fatally, strips the other host arch's slice from the programs that run on this Mac and the libraries 
- `the-toolchain-one-product-default-target-10-9-x86-64:10` (lines 342–345): - **A product declares its host payload** with `stage_product.sh --slim-host GLOB` (repeatable; manifest array `slim-host`), and slim touches only files matching those globs. A product with none is never slimmed. A glob matches one path com
- `the-toolchain-one-product-default-target-10-9-x86-64:11` (lines 346–347): - **Target libraries are never slimmed**, including a library both host programs load and output links against (openssl's `lib/*.dylib`): such a product declares only its programs.
- `the-toolchain-one-product-default-target-10-9-x86-64:12` (lines 348–351): - **Slim never touches** a file inside a signed bundle, a hard-linked file, an archive, or a non-Mach-O file. It writes its marker, `var/mavergreen/slimmed/<product>`, before it changes anything. The postinstall never slims a volume other t
- `the-toolchain-one-product-default-target-10-9-x86-64:13` (lines 352–353): - **Conformance check `slim-host`** fails a product with fat Mach-O under `bin/` or `libexec/` that declares no `slim-host`; a deviation can excuse it.
- `the-toolchain-one-product-default-target-10-9-x86-64:14` (lines 355–357): **Revisit when** a product's host and target files share paths so that no glob separates them (the slimming rule); GitHub changes macOS runner availability or pricing; a toolchain's slices cannot share a target set; or storage limits bite o

Run `shipyard-check --list` for implementation state. Structural accounting does not prove semantic completeness; complex passages must be split/reviewed before adopting their runner.
