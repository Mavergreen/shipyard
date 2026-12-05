# source-verified

State: implemented for checksum-pinned GitHub commit tarballs and named
release archives.

Run `sh scripts/verify-fetched-source.sh --root PRODUCT --pin PATH --method
github-tarball --archive ARCHIVE --tree SOURCE` before applying local patches.
Select `release-archive` for a tracked URL, release version, archive digest,
and expected archive root. The operation replays extraction from the retained
archive offline and compares the actual consumed tree to that extraction.

The report records a pinned commit or a named release as distinct identities.
Upstream tag authenticity and signer identity require their own evidence.
Maintainers choose and explain the strongest available verification method.

## Source context

These are source contexts for this named contract. Composite units also map to
other contracts; their other clauses are outside this contract. The source ledger
records those bindings. Implementation state above remains authoritative.

### verifying-the-fetched-upstream-deviation-axis:2 (2081–2082)

Binding: Finding: source-not-vendored/source-verified: fetch upstream at build from pinned tag, not vendored; choose strongest verification available and document choice.

> Upstream source is **fetched by tag at build time, not vendored**. How you verify it depends on what
> upstream publishes — pick the strongest available and note the choice:

### verifying-the-fetched-upstream-deviation-axis:6 (2087–2087)

Binding: Finding: signer-pinned/source-verified: verify signature and signer identity when upstream signs artifacts.

> | signed artifacts | signature/identity (verifies a version that doesn't exist yet) | swift-toolchain → Apple installer signer |

### new-project-checklist:8 (3838–3838)

Binding: Finding:  source-verified/deviation-reason: choose strongest upstream verification and document deviations from sibling.

> 7. Choose the upstream-verification method; note it if it deviates from a sibling.

See `tests/policy-fetched-source-test.sh` for archive, consumed-tree and
declaration fixtures.
