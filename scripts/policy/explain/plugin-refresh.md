# plugin-refresh

State: implemented for source-controlled plugin refresh inputs. Tier: checkout.

The shared checkout check binds the family marketplace to its tracked plugin
manifest and refuses a version pin in either file. The ordinary and strict
checkout gates invoke the same native JSON reader locally and in CI. Marketplace auto-update and session reload
depend on contributor settings and the running client.

## Source context

These are source contexts for this named contract. Composite units also map to
other contracts; their other clauses are outside this contract. The source ledger
records those bindings. Implementation state above remains authoritative.

### new-project-checklist:15 (3867–3873)

Binding: Finding:  plugin-install-user/plugin-refresh: enable third-party auto-update, never project-scope install, plugin manifest intentionally has no version so pushes update; project uninstall mutates settings.

>    and turns on auto-update for the marketplace (`/plugin` → Marketplaces → mavergreen → Enable
>    auto-update; it is off by default for third-party marketplaces). Do NOT install at project scope:
>    it covers only that one path, it pins whatever version was current, and `plugin uninstall --scope
>    project` later rewrites this tracked settings file (it drops the `enabledPlugins` entry).
>    `plugin.json` deliberately has no `version`, so every push to shipyard's `main` is an update —
>    with one pinned, contributors got an update only when someone remembered to bump it (three bumps
>    against ten-plus skill edits left installs 200 lines behind).

### new-project-checklist:18 (3879–3884)

Binding: Finding:  plugin-refresh: third-party auto-update is user-managed; catalog refresh via background, explicit marketplace update or install; repo cannot set nonmanaged autoUpdate.

>    **When a human has to act, in general.** A marketplace's catalog refreshes only three ways: the
>    background auto-update task (shortly after session start), an explicit `claude plugin marketplace
>    update <name>` / `/plugin`, or installing `plugin@marketplace`, which forces one. Auto-update is ON
>    for Anthropic's own marketplace and OFF for every third-party and local one — ours is third-party,
>    which is why the toggle is a step at all. It cannot be set from a repo: the per-marketplace
>    `autoUpdate` field is honoured only in MANAGED (enterprise) settings. So someone must act when:

### new-project-checklist:19 (3885–3885)

Binding: Finding:  plugin-install-user/plugin-refresh: new contributor installs and enables auto-update once.

>    - a contributor is new to the marketplace (install once, enable auto-update once);

### new-project-checklist:20 (3886–3886)

Binding: Finding:  plugin-refresh: declared plugin version requires bump; family deliberately omits version.

>    - the plugin declares a `version` (nothing ships until it is bumped — hence ours has none);

### new-project-checklist:21 (3887–3888)

Binding: Finding:  plugin-refresh: current session requires refresh then reload/restart; headless reload requires stated version threshold.

>    - a change is needed in the CURRENT session (refresh, then `/reload-plugins` or restart; `-p`
>      sessions can reload only on 2.1.260+);

### new-project-checklist:22 (3889–3891)

Binding: Finding:  plugin-refresh: disabled updater/network, seeded directory, managed blocks or offline suppress refresh and require intervention.

>    - refresh is suppressed — `DISABLE_AUTOUPDATER`, `CLAUDE_CODE_DISABLE_NONESSENTIAL_TRAFFIC`, a
>      seeded plugin dir, managed settings blocking the marketplace, or being offline.
>    Docs: code.claude.com/docs/en/discover-plugins, /plugins-reference, /plugin-marketplaces.

Run `shipyard-check --list` for migration state. A source binding is not executable proof.
