# target-gap-scoped

State: implemented. Checkout policy validates declared on-target gaps. It
uses the exact bare reason as the recorded exemption and requires an exit
condition for an explicitly temporary exemption. A scoped gap leaves the
publisher’s direct dependency on a release-local Mavericks VM job required.
A job can use the VM action directly or through a local reusable workflow.

Implementation: `scripts/policy/rules/target-gap.sh`. Tier: checkout.

## Source context

These are source contexts for this named contract. Composite units also map to
other contracts; their other clauses are outside this contract. The source ledger
records those bindings. Implementation state above remains authoritative.

### acceptance-on-real-10-9:14 (2555–2561)

Binding: Finding:  target-gap-scoped: bare on-target reason alone excuses job, legitimate hardware/library/tooling reasons or temporary gap with exit; scoped forms do not excuse.

> - `- on-target: <reason>` (bare) stands in for the job, and is the only thing that exempts a repo from
>   check 29. Legitimate where the guest cannot be the target: real hardware (magic-trackpad2's kext
>   drives a physical trackpad), a library proven through its consumers (recaulk), or tooling whose
>   10.9 break its consumers' own 10.9 jobs find quickly (shipyard, whose on-target tests the maintainer
>   runs by hand from `tests/maintainer-tests`). Otherwise it is
>   a to-do and says so, with its exit: `- on-target: no 10.9 acceptance job yet; exit: a vm-test job
>   that installs and runs the pkg`.

### acceptance-on-real-10-9:15 (2562–2565)

Binding: Finding:  target-gap-scoped: on-target:<part> records exact one-word uncovered part, no space/colon/globs, never excuses required job.

> - `- on-target:<part>: <reason>` declares one gap in the job's coverage. `<part>` is one word, with no
>   space, colon or glob character, naming what stays untested in the guest; `deviations.sh` refuses a
>   glob (`- on-target:*: …`) loudly rather than read it as the bare form (container-tools: `docker-vm`, since Fusion cannot nest inside QEMU;
>   `menubar-gui`, its menu-bar app's GUI). It does not exempt the repo: the job still has to exist.

### family-conventions-checked-not-just-written-down:36 (3421–3421)

Binding: Finding:  target-required/target-gap-scoped: check29 release-local VM job and publish needs it, bare on-target exception only; scoped part records gap and no globs.

> | **29.** A repo that builds a `.pkg` (the same test as 21) has a job in `release.yml` whose steps use `Mavergreen/mavericks-vm@`, or that calls a local reusable workflow (`./.github/workflows/<file>.yml`) whose steps do (comments do not count; an uncalled job in another workflow file and a remote reusable workflow do not count), and the job calling `publish-release.yml` (else the job named `publish`) lists one such job in `needs:`, as a list or a scalar; or `INGREDIENTS.md` declares a bare `- on-target: <reason>`. A scoped `- on-target:<part>: <reason>` declares a coverage gap and exempts nothing; a glob for `<part>` is refused | A pkg nobody installed on 10.9 is the one failure every modern-host gate misses by construction: the runner that would catch a missing symbol, a postinstall that assumes a newer tool or a stale install is never 10.9. Two failures: no such job, and a publish that does not need it, since a job publish does not wait for is a report, not a gate. See "Acceptance on real 10.9", above |

Run `shipyard-check --list` for migration state. A source binding is not executable proof.
