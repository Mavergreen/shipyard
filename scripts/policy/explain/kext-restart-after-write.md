# kext-restart-after-write

State: implemented in the generated product postinstall. It updates
the selected target list after linking, and requests the boot-volume
restart before loading the updater agent or running the product hook.
A failed restart emits the next-boot message and installation proceeds.
The fixture runs the generated script with disposable files and a
controlled launchctl command.

Implementation: `scripts/stage_product.sh`. Tier: stage-product operation.

## Source context

These are source contexts for this named contract. Composite units also map to
other contracts; their other clauses are outside this contract. The source ledger
records those bindings. Implementation state above remains authoritative.

### kexts-that-load-at-boot:2 (3122–3126)

Binding: Finding: kext-exception-exact/kext-restart-after-write: unsigned 10.9 kext requires declared exception in Apple list absent kext-dev-mode; restart kextd after list changes.

> **A family kext is unsigned, so stock 10.9 loads it only by exception.** Without
> `kext-dev-mode=1`, kextd refuses an unsigned kext in `/Library/Extensions` ("invalid signature for
> <id>, will not load") unless its bundle id is a key of `OSKextSigExceptionList` in
> `/System/Library/Extensions/AppleKextExcludeList.kext/Contents/Info.plist` (Wowfunhappy's mechanism,
> proven in Recaulk). kextd reads that list once, so it is restarted after the list changes.

### kexts-that-load-at-boot:6 (3142–3147)

Binding: Finding: kext-restart-after-write/install-order: after link before agent/hook update target volume list at installed version; restart kextd boot-only; report failure with fallback but install succeeds, absent list quietly skips.

> - the generated postinstall, right after `mavergreen link` and before the updater's agent and the
>   `--postinstall-hook`, lists each id at the installed kext's `CFBundleVersion` in the target
>   volume's list and, on the boot volume only, runs `launchctl stop com.apple.kextd` (launchd starts
>   it again). So a hook that loads the kext's LaunchDaemon runs after kextd has reread the list. A
>   failure is reported, naming `kext-dev-mode=1` as the fallback, and never fails the install; a
>   volume with no exclude list (not 10.9) is skipped quietly.

Run `shipyard-check --list` for migration state. A source binding is not executable proof.
