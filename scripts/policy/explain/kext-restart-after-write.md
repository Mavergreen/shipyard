# kext-restart-after-write

State: planned migration; this entry does not claim portable enforcement.

Existing or intended home: `scripts/kext_sig_exception.sh`. Tier: runtime.

Source obligations (frozen skill at 49620af0):

- `kexts-that-load-at-boot:1` (lines 3088–3088): ### Kexts that load at boot
- `kexts-that-load-at-boot:2` (lines 3090–3094): **A family kext is unsigned, so stock 10.9 loads it only by exception.** Without `kext-dev-mode=1`, kextd refuses an unsigned kext in `/Library/Extensions` ("invalid signature for <id>, will not load") unless its bundle id is a key of `OSKe
- `kexts-that-load-at-boot:3` (lines 3096–3098): The doctrine: **add exactly the declared bundle ids and nothing else, each at the installed kext's own `CFBundleVersion`; remove them at uninstall; never touch any other key of Apple's file.** The facility does all three; no product edits t
- `kexts-that-load-at-boot:4` (lines 3100–3102): `stage_product.sh --boot-kext <bundle id>` (repeatable) names a kext staged anywhere under the stage; staging refuses an id no staged kext carries, an id two kexts carry, and a kext whose `Info.plist` is not XML or whose first `CFBundleVers
- `kexts-that-load-at-boot:5` (lines 3104–3109): - the product's tree gets `libexec/mavergreen/kext-sig-exception` (shipyard's `scripts/kext_sig_exception.sh`, `add PLIST ID VERSION` / `remove PLIST ID`, which changes only that `<key>`/`<string>` pair and refuses a binary plist or one wit
- `kexts-that-load-at-boot:6` (lines 3110–3115): - the generated postinstall, right after `mavergreen link` and before the updater's agent and the `--postinstall-hook`, lists each id at the installed kext's `CFBundleVersion` in the target volume's list and, on the boot volume only, runs `
- `kexts-that-load-at-boot:7` (lines 3117–3121): Conformance enforces it from the pkg: a kext directly in `Library/Extensions` that loads other than as a dependency (a library kext declares `OSBundleCompatibleVersion` and no `IOKitPersonalities`) is listed through `--boot-kext` or declare
- `kexts-that-load-at-boot:8` (lines 3123–3125): Revisit if an Apple update on 10.9 replaces or reshapes the exclude list (the tool then refuses and installs fall back to `kext-dev-mode=1`), or a product needs a broader change to that file than its own ids.

Run `shipyard-check --list` for implementation state. Structural accounting does not prove semantic completeness; complex passages must be split/reviewed before adopting their runner.
