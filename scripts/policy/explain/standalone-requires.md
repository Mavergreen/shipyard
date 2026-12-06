# standalone-requires

State: implemented. Standalone checks read dependency names from the
paired package manifest and use them when checking script and text
references. Mach-O references to Mavergreen prefixes also get a measured
verdict. The notes generator reads the same package requirements, and
artifact conformance verifies that the delivered notes list them.

The legacy publisher checks the selected body independently when the uploads
contain one family Distribution and its conventionally paired standalone
archive. The package manifest must identify a component in that Distribution. A nonempty requirements list must match the notes for
one selected standalone archive, even if a feed is absent. An empty list
preserves the legacy body format. Releases using the final-byte receipt
continue through the full artifact replay. Distinct paired products and
alternate asset names still need the full producer evidence for this proof.

Implementation: `scripts/check-standalone-archive.sh` and
`scripts/check-artifact-conformance.sh`. Tier: artifact.

## Source context

These are source contexts for this named contract. Composite units also map to
other contracts; their other clauses are outside this contract. The source ledger
records those bindings. Implementation state above remains authoritative.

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

Run `shipyard-check --list` for migration state. A source binding is not executable proof.
