# target-revalidation

State: implemented for review of the immutable published Recaulk `20261201.1`
package and its retained physical-machine report. Future candidate admission
and broader package coverage still need their own evidence.

Implementation: `scripts/policy/verify-recaulk-physical-release.sh`. Tier: artifact.

Run `sh scripts/policy/verify-recaulk-physical-release.sh SOURCE_COMMIT PACKAGE PHYSICAL_RECEIPT NEW_REPORT`.
The reviewer supplies the released source commit and exact package selected
for review. The installed policy retains the reviewed receipt at
`scripts/policy/fixtures/recaulk-20261201.1-physical.tsv`. The verifier binds
the published revision, package and physical receipt to the reviewed digests.
It checks the recorded Mavericks host and all four probe outcomes, and
reconstructs the two embedded child receipts to verify their digests. Its
result carries `execution-authority none` for the selected published artifact.

On a physically identified Intel Mavericks machine, run
`sh scripts/policy/recaulk-physical-revalidation.sh PACKAGE SHA256 --confirmed-physical-model MODEL NEW_REPORT`.
Choose trusted release package bytes before running the observer. The report
records the operator's confirmation separately from the locally measured
model, OS, kernel and architectures. The software observations identify the
runtime context. Physical custody remains an operator assertion.

The observer invokes the existing package-backed probes for `recaulk-config`
and `recaulk-materialize`, and for static and shared library behavior. It
binds the same package SHA-256 and includes both child receipts and their
digests. It stages files in scratch, runs the two packaged executables with
`--version` and runs the linked probe programs. The package installer and
its scripts are never invoked.

The combined observer passed the published Recaulk `20261201.1` package
(`e15af0d3766a9165e69ffe91e4069f70df9bc0b0d75fb6ab3e12b50e39702886`)
on the independently identified MacPro6,1 running 10.9.5 and Darwin 13.4.0.
Both executable version outputs and both linked-library probes passed. The
report SHA-256 is `7f782858c90de99f584b3ad2749667bf58e07383e38c7deb1da3d97e0ca2f1a2`.
[Released source](https://github.com/Mavergreen/recaulk/tree/1ade7d41ea3705507fa7756f6df9d80d1fe1e4bb),
[published package](https://github.com/Mavergreen/recaulk/releases/tag/20261201.1).

On a MacPro6,1 running 10.9.5, the released Clang `22.1.8-mavericks.37` native
package compiled and ran C and C++ programs with the default configuration,
with the default configuration disabled, and with an explicit x86_64 target.
The published Recaulk `20261201.1` static archive and system wrapper passed
the tagged `strtonum`, `aligned_alloc`, `preadv` and `pwritev` behavior probes
on the same host. These checks cover the named versions and paths. The
independent five-library comparison for that Recaulk release still found the
stand-in AppKit debug-map difference described in `build-equivalence.md`.

## Source context

These are source contexts for this named contract. Composite units also map to
other contracts; their other clauses are outside this contract. The source ledger
records those bindings. Implementation state above remains authoritative.

### build-equivalence-a-10-9-build-a-build-elsewhere-core-invariant:8 (532–532)

Binding: Finding:  target-revalidation: out-of-band real 10.9 hardware revalidation before trusting release.

> - Back it with **out-of-band re-validation on real 10.9 hardware** before trusting a release.

Run `shipyard-check --list` for migration state. A source binding is not executable proof.
