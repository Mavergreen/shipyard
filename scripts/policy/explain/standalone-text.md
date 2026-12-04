# standalone-text

State: implemented. The artifact tier inspects scripts and text in each
standalone archive for Mavergreen prefix references. Scoped reasons can exempt
matching text findings. Each declared scope must excuse a finding in one or
more shipped archives. The archive shape and Mach-O checks have independent
findings.

Existing or intended home: `scripts/check-standalone-archive.sh`. Tier: artifact.

## Source context

These are source contexts for this named contract. Composite units also map to
other contracts; their other clauses are outside this contract. The source ledger
records those bindings. Implementation state above remains authoritative.

### standalone-archive:15 (2793–2802)

Binding: Finding:  standalone-text: scoped archive text/script exception warns for named self/dependency references only, never Mach-O loads/rpaths/names, symlink or excluded artifacts; reject bare/all-wildcard and unused across release.

> - **Text that names a prefix on purpose is declared, path by path.** `- standalone-text:<archive-path
>   glob>: <reason>` under `## Conformance deviations` turns a script's or text file's findings (a
>   self-reference, an undeclared dependency, any `/usr/local/mavergreen` naming) into warnings for the
>   archive paths it matches, relative to `<short>-<version>/` (Go's
>   `src/crypto/x509/root_keychainunion_darwin*.go` names the CA bundles that programs built by the
>   toolchain read at run time). It never excuses a Mach-O load, rpath or install name, a symlink, or an
>   updater, manifest, launchd or AppleDouble finding; an entry that excuses nothing in any standalone
>   archive of the release fails as unused, and a bare form or an all-wildcard glob is refused. The
>   checker reads `--repo DIR` (default `.`), which `artifact-facts.sh` sets to the repo root, passing
>   `--defer-unused` so that unused entries are judged across the release.

Run `shipyard-check --list` for migration state. A source binding is not executable proof.
