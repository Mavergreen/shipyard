# plugin-install-user

State: implemented for contributor install verification. Tier: operation.

Pass an inventory from `claude plugin list --json` to
`scripts/policy/plugin-install.sh`. The operation requires one enabled
`mavergreen@mavergreen` installation at user scope and rejects additional
install scopes for that plugin. It reads the supplied inventory without
starting the client or modifying settings. The inventory describes
installation state at collection time. [Claude Code plugin list reference](https://code.claude.com/docs/en/plugins/cli-reference#plugin-list)

## Source context

These are source contexts for this named contract. Composite units also map to
other contracts; their other clauses are outside this contract. The source ledger
records those bindings. Implementation state above remains authoritative.

### new-project-checklist:11 (3854–3855)

Binding: Finding:  skill-discovery/plugin-install-user: commit project settings for marketplace and enabled plugin, never copy SKILL.md.

> 10. Check in `.claude/settings.json` pointing at the `mavergreen` marketplace (hosted in
>    `mavericks-shipyard`) so contributors' agents load these conventions — do NOT copy the SKILL.md:

### new-project-checklist:13 (3860–3863)

Binding: Finding:  plugin-install-user: project settings register/enable but do not install external plugin; each contributor installs once at user scope.

>    **That file alone loads nothing.** It registers the marketplace and enables the plugin, but since
>    Claude Code 2.1.195 a project setting does not *install* a plugin from an external source — so a
>    fresh clone, a new repo and a new contributor all get no conventions, silently. Each contributor
>    installs once, at **user** scope, which then covers every family repo:

### new-project-checklist:15 (3867–3873)

Binding: Finding:  plugin-install-user/plugin-refresh: enable third-party auto-update, never project-scope install, plugin manifest intentionally has no version so pushes update; project uninstall mutates settings.

>    and turns on auto-update for the marketplace (`/plugin` → Marketplaces → mavergreen → Enable
>    auto-update; it is off by default for third-party marketplaces). Do NOT install at project scope:
>    it covers only that one path, it pins whatever version was current, and `plugin uninstall --scope
>    project` later rewrites this tracked settings file (it drops the `enabledPlugins` entry).
>    `plugin.json` deliberately has no `version`, so every push to shipyard's `main` is an update —
>    with one pinned, contributors got an update only when someone remembered to bump it (three bumps
>    against ten-plus skill edits left installs 200 lines behind).

### new-project-checklist:19 (3885–3885)

Binding: Finding:  plugin-install-user/plugin-refresh: new contributor installs and enables auto-update once.

>    - a contributor is new to the marketplace (install once, enable auto-update once);

Run `shipyard-check --list` for migration state. A source binding is not executable proof.
