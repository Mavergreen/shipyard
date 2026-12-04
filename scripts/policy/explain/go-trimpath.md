# go-trimpath

State: implemented. The artifact tier requires completed Go build-info scans
for each measured Mach-O file. Each observed Go slice must record
`-trimpath=true`. A decode failure is a finding. A specific installed-path glob
can exempt the finding when it records a reason and an exit condition.

Existing or intended home: `scripts/check-artifact-conformance.sh`. Tier: artifact.

## Source context

These are source contexts for this named contract. Composite units also map to
other contracts; their other clauses are outside this contract. The source ledger
records those bindings. Implementation state above remains authoritative.

### artifact-conformance-checked-at-package-time:12 (2602–2610)

Binding: Finding:  go-trimpath: every shipped Go Mach-O pkg/archive any arch records -trimpath=true, unparseable info fails; scoped nontrivial install glob reason+exit may excuse, no bare/all-wildcard; retain revisit triggers.

> **Every Go binary is built with `-trimpath`.** Conformance reads the Go build info of every Mach-O in
> a pkg or archive, any arch, and fails one that does not record `-trimpath=true`: without it Go stamps
> `CGO_*` flags and host paths into the binary, so the same source builds different bytes on the 10.9
> box and on Linux (tailscale's did, 2026-11-24), and build equivalence cannot hold. The fix is
> `go build -trimpath` or `GOFLAGS=-trimpath`; `- go-trimpath:<install-path glob>: <reason>; exit: <how
> it goes away>` excuses a binary that cannot be rebuilt so yet, and a bare form or an all-wildcard glob
> is refused. A build info the reader cannot parse fails too. **Revisit when** Go stops stamping host
> paths without `-trimpath`, or a family Go binary needs its host paths for a reason that outweighs
> equivalence.

Run `shipyard-check --list` for migration state. A source binding is not executable proof.
