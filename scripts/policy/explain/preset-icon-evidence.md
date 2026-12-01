# preset-icon-evidence

State: planned migration; this entry does not claim portable enforcement.

Existing or intended home: `scripts/check-preset-icons.sh`. Tier: artifact.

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
