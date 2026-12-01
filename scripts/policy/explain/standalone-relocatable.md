# standalone-relocatable

State: planned migration; this entry does not claim portable enforcement.

Existing or intended home: `scripts/stage_pkg_from_archive.sh`. Tier: artifact.

## Source context

These are source contexts for this named contract. Composite units also map to
other contracts; their other clauses are outside this contract. The source ledger
records those bindings. Implementation state above remains authoritative.

### standalone-archive:9 (2760–2764)

Binding: Finding:  standalone-relocatable: archive scripts must not name product install prefix even comments/fallback; locate own/bundled files relative to archive. Later requires exception and standalone-text exception qualify.

> - **A script in the archive never names `/usr/local/mavergreen`**, not in a comment, not in a
>   fallback. It finds its own files from its own location, and a bundled sibling product relative to
>   the tree, so the one script runs from wherever the archive is unpacked and from the pkg's install
>   location alike. codex-cli's finding: `check-standalone-archive.sh` reads a comment or a fallback as it
>   reads any other line, and a fallback to the product's own install location is a self-reference.

### standalone-archive:13 (2778–2784)

Binding: Finding:  standalone-shape/standalone-relocatable: validate single root and excluded install artifacts/AppleDouble, no forbidden symlink/text paths or non-system/non-relative Mach-O loads; --run only native Mac tests relocated bin, facts and conformance require archive beside product pkg; checksum all assets.

> - **Judged by `check-standalone-archive.sh`**: the one top directory; no manifest, updater, launchd job,
>   pkg scripts or AppleDouble entry; no symlink, `#!` script or text file naming `/usr/local/mavergreen`; every
>   Mach-O's loads, rpaths and install name under `/usr/lib`, `/System`, `@rpath`, `@loader_path` or
>   `@executable_path`. `--run`, on a Mac that runs the arch natively, starts each `bin/` entry with
>   `--version` from a relocated copy. `artifact-facts.sh` runs it on every `*-macos-<arch>.tar.gz` in
>   the dist (a `standalone` fact); conformance fails a refused archive, and a product pkg with no
>   archive beside it (check `no-standalone`). The publish step's `SHA256SUMS` lists every asset.

### standalone-archive:14 (2785–2792)

Binding: Finding:  standalone-requires/standalone-relocatable: scripts/text can reference declared requires prefix but never own prefix; no Mach-O prefix loads, docs and Mach-O strings warn, read configuration fails; notes name requirements.

> - **Standalone means no install of the product itself; its requires stay dependencies.** Given the
>   pkg's `mavergreen.plist` (`--plist`, which `artifact-facts.sh` passes, and `stage_pkg_from_archive.sh`
>   writes from its `--requires`), scripts and text files may
>   name `/usr/local/mavergreen/<require>`; naming the product's own prefix never passes (a relocation
>   bug), nor does a Mach-O load, rpath or install name into any Mavergreen prefix. Documentation
>   (`share/man`, `share/doc`, `share/info`, `README*`, `LICENSE*`, `NOTICE*`, `CHANGELOG*`) and Mach-O
>   strings naming a prefix only warn; configuration a program reads keeps failing. The release notes
>   name the products the archive requires.

### standalone-archive:21 (2826–2827)

Binding: Finding:  standalone-relocatable: revisit relocation requiring upstream patches or CLI fetching design.

> - **Revisit** when a product cannot be relocated without patching upstream, or when the Mavergreen
>   CLI's design reaches how it fetches products.

Run `shipyard-check --list` for migration state. A source binding is not executable proof.
