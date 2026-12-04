# portable-shell

State: implemented in the family shell portability gate.

The shared lint checks tracked shell sources and Mavericks guest workflow steps
for the declared unavailable constructs. An invocation in a subdirectory still
checks the whole checkout, while explicit paths are inspected individually.
Incomplete source enumeration or a file name the inventory cannot represent
blocks the measurement. The fixture exercises the native syntax table,
scope-specific exceptions, a malformed check inventory and files with spaces.

## Source context

These are source contexts for this named contract. Composite units also map to
other contracts; their other clauses are outside this contract. The source ledger
records those bindings. Implementation state above remains authoritative.

### the-build-must-also-run-natively-on-10-9:4 (374–374)

Binding: Finding:  portable-shell: native-executed scripts POSIX /bin/sh, no bashisms.

> - **POSIX `/bin/sh` only.** No bashisms; 10.9's `/bin/sh` is old.

### the-build-must-also-run-natively-on-10-9:5 (375–378)

Binding: Finding:  portable-shell: use 10.9/BSD-compatible tools; patch 2.5.8/BSD 2.0 no --merge, -V none prevents .orig, no sort -V assumption.

> - **Assume 10.9-vintage tools.** 10.9's `patch` is GNU patch 2.5.8 (a modern Mac's is BSD patch 2.0):
>   both have `-F` fuzz and neither has `--merge`, and both leave a `.orig` beside a file a hunk reached
>   at an offset unless given `-V none`. Do not assume GNU behaviour from coreutils flags — `sort -V` in
>   particular is not something to rely on there.

### the-build-must-also-run-natively-on-10-9:9 (390–392)

Binding: Finding:  host-guard-explicit: mark CI-only modern-tool scripts; portable-shell/no-python-native apply to scripts shared with native 10.9. CI-only scope permits modern tools.

> Scripts that only ever run **in CI** (the conventions gate, release-notes generation, the publish path)
> may use `python3`, `sort -V`, and modern tools freely — but say so, so the next person knows which side
> of the line a script is on. When a script must work in both places, the 10.9 constraint wins.

### a-new-upstream-links-upstream-s-own-notes:10 (1981–1986)

Binding: Finding: hook-fixture-tested/portable-shell: dynamic hook 10.9-safe sh, test real-page fixture not network; when exact entry absent or network down provide less specific working URL and stderr reason; reconcile with broken-hook fatal rule.

> - **A script, not a URL template, because some upstreams cannot be addressed by version.** Tailscale's
>   changelog is anchored by *date* (`#2026-08-19-client`), so its hook fetches the page, finds the
>   client entry titled exactly `Tailscale v<version>`, and links that anchor. A hook like that: stays
>   10.9-safe sh (BWK awk — it runs wherever notes are generated); is tested against a **fixture** of the
>   real page, not the network; and when it cannot find the specific entry (no entry for that release,
>   page unreachable) prints a less specific but working URL and says why on stderr.

### the-helper-mavergreen:2 (2964–2966)

Binding: Finding:  helper-root-safe/portable-shell: POSIX 10.9-safe commands take --root default /, installer passes target; nonboot root never launchctl, forget only target receipts.

> POSIX `sh`, 10.9-safe. Every command takes `--root <volume>` (default `/`), and the install scripts
> pass Installer's target volume rather than assuming `/`; with any other root it never runs
> `launchctl`, and it forgets receipts on that volume only.

### family-conventions-checked-not-just-written-down:24 (3409–3409)

Binding: Finding:  portable-shell/subshell-status-read: check10 rejects unsupported 10.9 shell constructs and unread subshell statuses in tracked scripts and guest run/prepare.

> | **10.** No shell construct the 10.9 base system lacks, and no `( … )` subshell whose status nothing reads, in tracked scripts and in the guest steps' `run:`/`prepare:` text (`check-shell-portability.sh`; see "A subshell's failure must be read") | These are invisible to CI by construction: they work on the runner and fail on the platform every repo here targets, so the machine that would catch them is the one machine CI never uses. shipyard shipped two (`sort -V`, a bare `mktemp -d`) and reached all seven repos through `@v1` before anyone noticed — one of them turning release notes silently empty rather than erroring |
