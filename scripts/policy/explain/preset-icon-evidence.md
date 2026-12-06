# preset-icon-evidence

State: implemented for exact supplied preset source-check receipts and retained PNG bytes.

Run `scripts/policy/preset-icon-receipt.sh ROOT COMMIT PRESET ARTIFACT_DIR`
to replay the source binding and retained `icon.png` digest without running
the preset or querying any external service. The expected commit is supplied
by the caller. The receiver checks the committed accepted fingerprint and
the declared source and archive types. A recorded mismatch is a measured
failure and an unavailable required provider observation is blocked.
The supplied receipt identifies external observations. Provenance of the
workflow upload and automated release binding remain separate.

The package artifact checker compares recorded fingerprint, source, and
capture declarations with the exact committed preset. A packaged preset
must preserve the declarations the recurring source check uses. The native
fixture covers altered, omitted, extra, and duplicate declarations, plus
valid package-time version metadata.

For `ICON_URL_SOURCE`, the ordinary `--accept` command looks for a
sufficiently similar packaged icon. It records the package, version,
member path and measured difference-hash distance. It emits an explicit
`none` record if no packaged icon it checked was sufficiently similar.
The receipt binds a recorded source or different-design decision to the
exact committed preset. A missing source record remains a separate state.

The recurring check verifies recorded provider and capture contents when
they are declared and keeps its fetched output for review. The shared workflow's
`--report` invocation writes `evidence.tsv` next to the fetched PNG. The report
identifies the exact committed preset and its digest, binds the uploaded PNG
to measured bytes, and records which accepted provider and capture checks were
verified, unavailable or mismatched. The November 30, 2026,
runs for 1Password and Signal completed the icon checks and published
`preset-icon` artifacts. Their selected preset files matched the corresponding
release commits byte for byte. Automated release binding of these workflow
reports remains open. [1Password scheduled run](https://github.com/Mavergreen/1password/actions/runs/46527961817) · [Signal scheduled run](https://github.com/Mavergreen/signal-desktop/actions/runs/46529639954)

## Source context

These are source contexts for this named contract. Composite units also map to
other contracts; their other clauses are outside this contract. The source ledger
records those bindings. Implementation state above remains authoritative.

### app-icons-forced-decision-no-unopted-placeholders:5 (2337–2341)

Binding: Finding: preset-icon-evidence: accepting icon runs --accept CONF (optional history search) and commits resulting evidence lines.

> **A preset records what its accepted icon was, so a change is noticed and a replacement judged.**
> 1Password's `ICON_URL` began redirecting, then 404'd, and the check stayed red for 11 days with no
> record of what the old icon looked like; the Wayback Machine had only its redirects. So when you
> choose an icon, run `check-preset-icons.sh --accept CONF` (`--search-back N` also looks in the last N
> versions the preset shipped, from the apt pool) and commit the lines it prints:

### app-icons-forced-decision-no-unopted-placeholders:6 (2342–2342)

Binding: Finding: preset-icon-evidence: fingerprint records sha256, difference hash, size and color.

> - `ICON_URL_FINGERPRINT`: sha256, difference hash, size and colour.

### app-icons-forced-decision-no-unopted-placeholders:7 (2343–2344)

Binding: Finding: preset-icon-evidence: source records closest packaged icon or explicit none if different design.

> - `ICON_URL_SOURCE`: the closest icon in the vendor's package, or `none ...` when the web icon is
>   another design.

### app-icons-forced-decision-no-unopted-placeholders:8 (2345–2350)

Binding: Finding: preset-icon-evidence: archive capture recorded only if bytes match; no vendor PNG committed, warn on changes and show side-by-side/artifact, fail stale recorded source/archive.

> - `ICON_URL_ARCHIVE`: a Wayback Machine capture, recorded only once its bytes match.
> These are derived data and links, never the vendor's PNG. Each run then warns, naming the accepted
> icon, on a redirect, new bytes, a substantial change, or an icon unlike the package's. The job
> summary shows the accepted and current icons side by side, and the fetched icon is kept as an
> artifact. A recorded source or archive that no longer holds the accepted icon fails: a wrong record
> is worse than none.

Run `shipyard-check --list` for migration state. A source binding is not executable proof.
