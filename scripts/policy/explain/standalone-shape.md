# standalone-shape

State: implemented in the public artifact tier.

`shipyard-check --dist` includes a verdict for the complete set of standalone
archives declared in the release inventory. The shared archive reader validates
the named top directory, files, relative links and package-only exclusions.
The shape result comes from the reader’s structural pass. The reader reports
text and Mach-O findings independently.

## Source context

These are source contexts for this named contract. Composite units also map to
other contracts; their other clauses are outside this contract. The source ledger
records those bindings. Implementation state above remains authoritative.

### standalone-archive:2 (2720–2725)

Binding: Finding:  standalone-required/standalone-shape: product pkg accompanied by short-version-macos-arch archive, single top directory with tree and apps, relative bin links, no manifest/updater/launchagent/install scripts; intended unpack-anywhere independence, later scoped requires qualify.

> **A release that publishes a product `.pkg` also publishes `<short>-<version>-macos-<arch>.tar.gz`**
> (`<arch>` is `universal`, `x86_64` or `arm64`, as the product ships): one top directory
> `<short>-<version>/` holding the product's tree, beside each app the product has (as
> `<short>-<version>/<Name>.app`, a `bin/` link into it relative), without a manifest, an updater, a
> LaunchAgent or install scripts. Unpacked anywhere, it needs nothing else from Mavergreen. Drydock
> shipped it first (0.6.3), and a user outside the family confirmed it works for them.

### standalone-archive:13 (2778–2784)

Binding: Finding:  standalone-shape/standalone-relocatable: validate single root and excluded install artifacts/AppleDouble, no forbidden symlink/text paths or non-system/non-relative Mach-O loads; --run only native Mac tests relocated bin, facts and conformance require archive beside product pkg; checksum all assets.

> - **Judged by `check-standalone-archive.sh`**: the one top directory; no manifest, updater, launchd job,
>   pkg scripts or AppleDouble entry; no symlink, `#!` script or text file naming `/usr/local/mavergreen`; every
>   Mach-O's loads, rpaths and install name under `/usr/lib`, `/System`, `@rpath`, `@loader_path` or
>   `@executable_path`. `--run`, on a Mac that runs the arch natively, starts each `bin/` entry with
>   `--version` from a relocated copy. `artifact-facts.sh` runs it on every `*-macos-<arch>.tar.gz` in
>   the dist (a `standalone` fact); conformance fails a refused archive, and a product pkg with no
>   archive beside it (check `no-standalone`). The publish step's `SHA256SUMS` lists every asset.

### standalone-archive:17 (2811–2812)

Binding: Finding:  standalone-shape: single static binary may be unit where feasible, otherwise whole directory.

> - **A single static binary where the product allows it**, which a user can drop into `/usr/local/bin`
>   or anywhere; otherwise the directory is the unit.

Run `shipyard-check --list` for migration state. A source binding is not executable proof.
