# arm64-pure-go-proof

State: implemented by artifact conformance and the family workflow gate.

A declared package slice requires exactly one complete matching measurement.
Conformance verifies Go build settings, linker provenance, the allowed
system libraries, the applicable macOS floor, the x86_64 companion slice,
and every ad-hoc signature page. An unreadable, missing or contradictory
measurement fails the exemption. Other package slices follow their
applicable arm64 declarations.

The native workflow reader enforces the smoke job boundary for pure-Go
and ordinary arm64 declarations. The static proof has no launch evidence.

## Source context

These are source contexts for this named contract. Composite units also map to
other contracts; their other clauses are outside this contract. The source ledger
records those bindings. Implementation state above remains authoritative.

### mavergreen-project-conventions:6 (38–52)

Binding: Default x86_64; require meaningful install-path scope and eligible consumer reason for arm64, reject wildcard-only declarations, preserve the updater exception, and require modern-smoke/publish dependency or the declared pure-Go Linux proof.

> **x86_64 by default; arm64 only with a reason.** A product exists for Mavericks, so it ships x86_64
> only. An arm64 slice is a deviation, declared in `INGREDIENTS.md` as `- arm64:<glob>: <reason>`, and
> it is warranted only when the thing is used in CI or by developers to produce, test or investigate
> Mavericks artifacts: a toolchain, cmake, shipyard's own updater, the static half of a
> reverse-engineering tool. The reason names that use. A library gets an arm64 slice only for a real
> arm64 consumer, never speculatively. Parity is about *developers'* tools, not about shipping Mavericks
> products for Apple Silicon. A product spec that plans a universal build without such a reason is
> following a retired direction (universal-by-default never landed); correct the spec.
> The glob is matched against the install path in the pkg (`usr/local/mavergreen/cmake/bin/*`), never a
> build script's path; a bare `- arm64: <reason>`, or a glob of nothing but wildcards, is refused.
> Conformance fails a pkg whose Mach-O carries an arm64 slice that no declaration covers; the Sparkle
> updater's slices are exempt (only the registry's updater bundle, where the registry derives one). A repo that declares one has a `modern-smoke` job in
> `release.yml`, on a `macos-*` runner, that runs the arm64 slice and that publish needs (check 37).
> A pure-Go arm64 slice is declared `- arm64-pure-go:<glob>: <reason>` instead, and conformance proves it
> on Linux in place of the job (see "Pure-Go arm64 slices are proven on Linux", below).

### a-release-builds-on-linux-macos-keeps-only-the-late-modern-smoke:4 (1102–1120)

Binding: Finding:  arm64-pure-go-proof: scoped install glob, recorded CGO_ENABLED=0, internal Go linker/no LC tool, allowed dylibs only, macOS arm64 LC floor and scoped SDK exception, fat x86 companion, validate ad-hoc SHA256 page hashes through codeLimit; failure blocks, drop exemption and smoke; no smoke if only pure Go; other languages require smoke; no periodic real launch, revisit launch failure.

> **Pure-Go arm64 slices are proven on Linux; modern-smoke stays for everything else.** An arm64 slice
> whose install path `- arm64-pure-go:<install-path glob>: <who runs it on Apple Silicon, and why>`
> covers needs no `modern-smoke` job (check 37): `check-artifact-conformance.sh` proves it statically
> from the pkg instead, reading each covered slice with `scripts/macho-pure-go.py` (python3, never
> `codesign`). The slice must be a Go binary whose build info records `CGO_ENABLED=0`, linked by Go's own
> linker (no `-linkmode=external`, no tool in `LC_BUILD_VERSION`); load only what Go's runtime loads
> without cgo (`/usr/lib/libSystem.B.dylib`, `/usr/lib/libresolv.9.dylib`, and the CoreFoundation and
> Security frameworks `crypto/x509` loads); carry an `LC_BUILD_VERSION` for macOS at the arm64 floor
> (above it only where an `sdk-pin` deviation already excuses the path, never below it); sit beside an
> x86_64 slice in the same fat file; and carry an ad-hoc SHA-256 CodeDirectory whose every page hash,
> recomputed up to its `codeLimit`, matches. Any finding fails the release, naming what failed; the fix
> is to drop the declaration and run `modern-smoke`. A repo whose only arm64 declarations are
> `arm64-pure-go` and that still has a `modern-smoke` job fails check 37, since the job proves nothing
> conformance has not. Anything with cgo, C, Swift or other non-Go code keeps `- arm64:<glob>` and the
> job. **What is lost:** nothing shows that macOS actually launches the binary: a Go runtime bug on new
> macOS, a loader or Gatekeeper change, or a signature macOS rejects for a reason this reader does not
> model ships unseen. The maintainer chose static only, with no periodic real launch (2026-11-24).
> **Revisit when** any family release is found not launching on Apple Silicon: that product goes back to
> `- arm64:` and `modern-smoke`, and this rule needs a real launch beside the static proof.

### arm64-is-built-on-linux:4 (1283–1286)

Binding: Finding: arm64-pure-go-proof/arm64-proof/smoke-only-publishing: pure Go static Linux proof, others late macOS arm64 smoke only on publishing; macos-blocker for Mac builds.

> **Where it is smoked.** Pure-Go arm64 is proven statically, with no macOS ("Pure-Go arm64 slices are
> proven on Linux"). Every other arm64 slice keeps one late `modern-smoke` on a macOS arm64 runner, which
> check 39 gates to publishing runs only. Check 36 keeps pushing build jobs to Linux: an arm64 build on
> macOS needs a named blocker.

### family-conventions-checked-not-just-written-down:39 (3424–3424)

Binding: Finding:  arm64-proof/arm64-pure-go-proof: check37 ordinary scoped arm64 needs macOS modern-smoke in publish needs, pure-Go-only forbids it; per-slice declarations, updater exception, nontrivial glob and grandfathered warning behavior.

> | **37.** `release.yml` has a job named `modern-smoke`, whose `runs-on` names a `macos-*` runner and which the publish job (the one calling `publish-release.yml`, else `publish`) lists in `needs:`, exactly when INGREDIENTS.md declares an `- arm64:<glob>: <reason>` deviation; a declaration with no such job and a job with no declaration fail with different messages. An `- arm64-pure-go:<glob>: <reason>` declaration needs no job, and a job beside only such declarations fails with a third; conformance proves each slice one covers instead ("Pure-Go arm64 slices are proven on Linux"). At package time, `check-artifact-conformance.sh` fails every pkg Mach-O with an `arm64` or `arm64e` slice whose install path no `arm64:<glob>` or `arm64-pure-go:<glob>` matches, except inside a Sparkle updater bundle (the registry's derived updater app, where the product has one). A bare `- arm64: <reason>` or `- arm64-pure-go: <reason>`, or a glob of only `*`, `?` and `/`, is refused by `deviations.sh`. A repo grandfathered as `modern-smoke` skips the job check, and conformance reports its undeclared slices as `::warning::` instead | An arm64 slice is a deviation ("x86_64 by default; arm64 only with a reason", above), and one shipped untested runs first on a developer's Apple Silicon Mac. The job is that slice's on-target acceptance, as check 29's is the x86_64 slice's on 10.9. The modern-smoke job also needs its own `macos-runner` declaration (check 36), a Linux job in its `needs:` (check 38) and the publish job's `if:` (check 39) |

See `tests/policy-arm64-pure-go-proof-test.sh` and `tests/macho-pure-go-test.sh`.
