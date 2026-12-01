# explicit-target-complete

State: planned migration; this entry does not claim portable enforcement.

Existing or intended home: `scripts/lipo-merge-tree.sh`. Tier: artifact.

Source obligations (frozen skill at 49620af0):

- `the-toolchain-one-product-default-target-10-9-x86-64:1` (lines 295–295): ## The toolchain: one product, default target 10.9 x86_64
- `the-toolchain-one-product-default-target-10-9-x86-64:2` (lines 297–301): **With no target named, every host slice and every entry point yields 10.9 x86_64; building for the host needs an explicit target.** Entry points are the cfgs, the built-in default triple, go.env, rust's default target and swift's default, 
- `the-toolchain-one-product-default-target-10-9-x86-64:3` (lines 303–308): **A merged toolchain's explicit target works with no extra flags on every host.** `clang --target=arm64-apple-macos11` (and each family's equivalent) takes its floor and SDK from the arch it names. Until clang-22 merges, shipyard still pass
- `the-toolchain-one-product-default-target-10-9-x86-64:4` (lines 310–314): **One toolchain is one product.** No product, prefix, command, archive or preset is named for the host it runs on. The merged product keeps the plain name's identity (`clang22`: its prefix, identifier, feed, updater and standalone archive n
- `the-toolchain-one-product-default-target-10-9-x86-64:5` (lines 316–319): - **The merge.** Each host slice is built on its own, on Linux, and the slices are merged with `lipo-merge-tree.sh --require-archs "x86_64 arm64"`. Target payload (files that are not host Mach-O, and target libraries already fat) is laid do
- `the-toolchain-one-product-default-target-10-9-x86-64:6` (lines 320–323): - **The proofs a merge needs, before it ships:** a diff of the installed `bin/` between the two pkgs of the family's last release; a report of what the AArch64 backend costs the x86_64 slice in build time and size (a report, not a gate, unl
- `the-toolchain-one-product-default-target-10-9-x86-64:7` (lines 324–325): - **The pairs still registered** are listed in `scripts/retiring-cross-names` (see "Short names: the registry").

Run `shipyard-check --list` for implementation state. Structural accounting does not prove semantic completeness; complex passages must be split/reviewed before adopting their runner.
