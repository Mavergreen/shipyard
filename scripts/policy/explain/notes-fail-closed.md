# notes-fail-closed

State: implemented in the shared release notes operation.

The registered renderer validates the generated body before writing it. Missing required upstream notes, unreadable pins, an ambiguous caller, and malformed body contents refuse generation. The shared publisher checks that same body shape before upload.

Existing or intended home: `scripts/release-notes.sh`. Tier: operation.

## Source context

These are source contexts for this named contract. Composite units also map to
other contracts; their other clauses are outside this contract. The source ledger
records those bindings. Implementation state above remains authoritative.

### release-notes:43 (1856–1862)

Binding: Finding: ingredient-links/notes-fail-closed: unlinked moved bullet fails generator self-check and publisher; removed or still-used-computed exempt; CI python reader and packaged default.json required.

>   A bullet with none of these is bare, and **`check-release-notes.sh` refuses it**, naming the pin
>   and the fixes — so the generator's self-check stops the release (saying the fix is in the repo,
>   not the generator), and `publish-release.yml` stops a hand-rolled body. A `removed` or `still used, now computed` bullet moved nothing upstream
>   and needs no link. Reading Renovate's JSON takes python3 (`renovate-link.py`); release notes are
>   generated in CI only, and the shipyard pkg installs `default.json` beside its `scripts/` for it.
>   container-tools 20260727-mavericks.37's whole ingredient section was
>   `- **docker-cli / REF**: v29.9.0 -> v29.9.1`, with docker/cli's notes left for the reader to find.

### release-notes:47 (1901–1910)

Binding: Finding: notes-fail-closed: no tags when history implied, missing required/broken new-upstream hook, unreadable repackage pins, ambiguous caller, or empty output stop release and name cause; absence reason may excuse missing hook. Conflicts with warning-only older rule; explicit ruling needed.

> - **Every gap is FATAL, and names its cause.** Notes used to be prose that must never fail a release,
>   so every generated fragment was appended with `|| true` and `2>/dev/null` — which meant a broken
>   hook, an unreadable pin, or a shallow checkout produced a *shorter* body and a green run. openssh
>   never listed a moved ingredient in any release (its comparison key skipped every `9.9p2` tag —
>   see `comparison_key()` below), and signal-desktop shipped a new upstream with no link. Fatal now: no
>   visible tags when the version implies an earlier release exists (a shallow or tagless checkout
>   cannot decide new-upstream vs. repackage), a new upstream whose hook is missing (unless
>   `INGREDIENTS.md` declares `No upstream release notes: <reason>`) or broken, a repackage caller whose
>   ingredient pins cannot be read, an ambiguous caller (the conventional-path workflow isn't the one
>   calling `repackage-on-ingredient-bump.yml`, and more than one other workflow does), an empty result.

### release-notes:49 (1924–1932)

Binding: Finding: notes-fail-closed/notes-layout: title exact version after safe leading-v stripping, What changed, nonempty sections/body; generator and publisher run checker with no swallowed status or set +e.

> - **`check-release-notes.sh <file> <version>`** is the publisher's shape check: a title naming this
>   exact version, a `### What changed`, no empty section, a non-empty body. **A leading `v` is not part
>   of the version** — shipyard tags `v1.0.209` but its generated title reads `## Shipyard 1.0.209` — so
>   the check strips a leading `v` before comparing (guarded against the degenerate case where the
>   version literally IS `v`, where stripping would leave an empty string that glob-matches anything).
>   The generator self-checks what it just wrote with it, and `publish-release.yml` calls it again at
>   release time — checked structurally (the call carries no `||`/`&&`/`;`/pipe fallback and no `set +e`
>   precedes it), not by grepping for a token list, so `|| true`, `|| exit 0`, or wrapping the call in
>   `set +e` are all caught the same as an outright missing call.

### a-new-upstream-links-upstream-s-own-notes:3 (1947–1954)

Binding: Finding: upstream-notes-due/notes-fail-closed: hook via --url-only returns 3 repackage benign, 4 missing excusable only with reason, 5 broken fatal; determine due before looking for hook; older standalone mode still available.

> - **Shipyard turns it into a `### What changed` bullet; the repo only answers "where".**
>   `release-notes.sh` calls this hook through `upstream-notes.sh --url-only`, whose exit code says
>   whether a missing link is due (3 = a repackage), absent (4 = no hook) or broken (5 = tags unknowable
>   or the hook itself failed) — it decides whether a link is DUE before it even looks for the hook, so
>   a repackage never needs one to exist. Only 3 is benign; the generator turns 4 with no declared
>   reason, and 5, into a stopped release. A repo not yet calling the generator can still get the older
>   standalone `### Upstream` section by calling `sh "$SHIPYARD_SCRIPTS/upstream-notes.sh" "$VER"`
>   (no `--url-only`) and appending what it prints (tailscale's `release.yml`).

### a-new-upstream-links-upstream-s-own-notes:4 (1955–1959)

Binding: Finding: upstream-notes-due/history-complete: new upstream only based on other same-upstream tags; repackage none. RULING standalone upstream-notes mode warns on unavailable tags, whereas current generator --url-only treats inability to decide as fatal; preserve mode scope. Adjudication: Tag-list uncertainty warns only in legacy standalone section mode and blocks the current generator mode; no false new-upstream claim in either mode.

> - **Only for a NEW upstream.** `upstream-notes.sh` links when no *other* `<upstream>-mavericks.*` tag
>   exists, so a repackage gets nothing. It decides from the tags rather than the previous release,
>   because with parallel lines the previous release can be another line's. A shallow clone or a repo
>   whose tags it cannot list gets no section and a warning — never a false "new" — so the notes job
>   needs `fetch-depth: 0`.

### consuming-a-mavergreen-toolchain-auto-propagation:7 (2023–2033)

Binding: Finding: repackage-caller/notes-fail-closed: conventional caller path, content must name reusable workflow on noncomment continuation-capable line; placeholder falls through, ambiguous alternate callers fatal.

> - **Name that caller `.github/workflows/repackage-on-ingredient-bump.yml`.** The notes generator reads
>   the caller to learn this repo's ingredient pins, and the conventional path wins outright — a repo
>   that names it something else falls through to *discovery*, and discovery that finds more than one
>   candidate stops the release rather than guessing (an earlier-sorting decoy once reported its own
>   paths as the ingredients that moved: confidently wrong notes, the worse of the two failure shapes).
>   A candidate is recognised by **naming the reusable workflow on a line that is not a comment** — not
>   by a line matching `uses:.*<filename>`, because `uses: >-` with the URI on the continuation line is
>   a genuine call that puts the two on different lines, and anchoring on `uses:` read a wired-up repo
>   as having no caller and shipped "packaging changes only" over a real libressl bump, at exit 0.
>   Existence at the conventional path is only a name: a scaffolded placeholder that calls nothing falls
>   through the same content test rather than claiming this repo is wired up when it is not.

### consuming-a-mavergreen-toolchain-auto-propagation:9 (2040–2058)

Binding: Finding: ingredient-changes-reported/comparison-shared/ingredient-tracked: notes show each changed pin and component/key, literal/removal/patch/blob distinctions, previous tags via portable ver_cmp and trigger-derived pin list minus own-upstream; same body appcast/release, globs must match. RULING blanket ingredient-notes || true is superseded by current generator/publisher fail-closed path; preserve identities, per-key/patch/blob and portable baseline clauses. Adjudication: Ingredient identities, per-key/patch/blob changes, portable comparison and caller-derived pin ownership are retained. The older blanket || true clause is superseded by current generator/publisher fail-closed validation.

> - **Say which ingredient moved.** A repackage exists to ship a new input, so its notes must name that
>   input — "rebuilt with the current ingredients (see components/)" tells a reader nothing.
>   `ingredient-notes.sh <prev-tag> <pin>...` renders `- **name**: old -> new` for whole-file pins,
>   per-key bullets for `KEY=VALUE` pins (literals only — a rewritten `$(...)` is a code change, not an
>   ingredient change — and it reports keys that were *removed*), subject + `+N/-M lines` for `*.patch`
>   pins (a patch is baked into the product, and a byte count says nothing about one), and a size delta
>   for other opaque blobs. A pin under `components/<name>/` is **always** prefixed with its component
>   name (`- **golang / REF**: …`), never only when this run happens to be ambiguous: those files share
>   one set of key names (`REPO`/`REF`/`DIGEST`/`BASE`), so a bare `REF` bullet that reads fine today is
>   silently misattributed the day a second component moves in the same release.
>   `previous-release-tag.sh` supplies the baseline (ordering by `lib.sh`'s `ver_cmp`, so 1.102.0 >
>   1.98.8 and N=10 > N=9 — **not `sort -V`**, which 10.9's BSD sort does not have: with `-V` the script
>   worked in CI and died on the platform the family targets) and
>   `ingredient-pins.sh` the pin list — **derived from the caller's own `paths:` minus
>   `own-upstream-paths`**, so the repackage trigger and the notes cannot drift. Append the section to the
>   notes file and publish that ONE file as both the appcast `--notes-file` and the Release `body_path`
>   (an empty Release body is easy to ship without noticing — tailscale did, for every release).
>   `check-ingredient-pins.sh` in CI fails a declaration whose globs match nothing. Notes are prose:
>   every call site uses `|| true`, but warn on stderr rather than dropping the section in silence.

### consolidation-backlog:10 (3952–3953)

Binding: Finding:  notes-generator-only/notes-fail-closed: completed shared generator, gaps fatal rather than silently shortened body.

> - [x] One release-notes generator for the family (`release-notes.sh`), one shape, gaps fatal rather
>       than silent — done 2026-09-11

Run `shipyard-check --list` for migration state. A source binding is not executable proof.
