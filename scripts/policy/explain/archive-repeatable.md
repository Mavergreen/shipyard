# archive-repeatable

State: implemented through standalone archive staging. It sorts the
entries and applies the release epoch, root:wheel where supported, and
a gzip header without the original filename or timestamp. It resolves
product links on the selected staged root and writes them as relocatable
links. The staging log reports old tar implementations that cannot
normalize ownership.

Implementation: `scripts/stage_standalone.sh`. Tier: standalone archive operation.

## Source context

These are source contexts for this named contract. Composite units also map to
other contracts; their other clauses are outside this contract. The source ledger
records those bindings. Implementation state above remains authoritative.

### standalone-archive:10 (2765–2770)

Binding: Finding:  archive-repeatable: sorted entries, source-date-epoch, gzip no name/time, root:wheel when supported; Linux archive reproducible, 10.9 tar limitation reported; resolve bin links within root and rewrite app links relative, dangling fails.

> - **The bytes repeat.** `stage_standalone.sh` runs on Linux, 10.9 or modern macOS. Entries are sorted,
>   stamped at `source-date-epoch.sh`'s time, root:wheel where the tar can say so (10.9's bsdtar 2.8
>   cannot, and it says so), and gzipped without a name or time. The reproducible archive is the
>   Linux-built one: 10.9's bsdtar 2.8 can neither record root:wheel nor leave out pax ctime. A `bin/`
>   link is resolved within the staged root, absolute or relative; one landing in
>   `Applications/<Name>.app` becomes `../<Name>.app/...`, and one that resolves nowhere fails.

Run `shipyard-check --list` for migration state. A source binding is not executable proof.
