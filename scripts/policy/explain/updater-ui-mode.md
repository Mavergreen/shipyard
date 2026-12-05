# updater-ui-mode

State: implemented. The generated updater uses the typed launch decision before deciding whether to show UI or honor the automatic-check preference. The fixture also verifies the generated accessory-app setting and foreground code paths.

Existing or intended home: `MavericksSparkle.cmake`. Tier: operation.

## Source context

These are source contexts for this named contract. Composite units also map to
other contracts; their other clauses are outside this contract. The source ledger
records those bindings. Implementation state above remains authoritative.

### sparkle-updater:16 (2221–2224)

Binding: Finding: updater-ui-mode: LSUIElement silent/background no Dock/focus; --user and postinstall become foreground before UI; revisit 10.9 authorization/hang/behind-window issues.

> - **The updater is `LSUIElement`, so the silent probe is invisible from launch: no Dock icon and no
>   focus change;** only `--user` and the post-install alerts become a normal app (`mav_foreground()`)
>   and come forward, before they show any UI. Revisit: a 10.9 Sparkle install from an `LSUIElement`
>   host that hangs, fails authorization, or opens its dialogs behind other windows.

Run `shipyard-check --list` for migration state. A source binding is not executable proof.
