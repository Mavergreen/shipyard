# notes-layout

State: implemented in the shared release notes operation.

The registered renderer validates the selected notes tree and its version folders, then checks the generated body for the exact version title, substantive change section and nonempty subsections. Registered product nests select their own notes.

Existing or intended home: `scripts/check-release-version.sh`. Tier: operation.

## Source context

These are source contexts for this named contract. Composite units also map to
other contracts; their other clauses are outside this contract. The source ledger
records those bindings. Implementation state above remains authoritative.

### release-notes:16 (1688–1696)

Binding: Finding: notes-layout/notes-sentence: changes slug grammar and one sentence/line, optional rebuild/registered requires, standing notice; fenced layout is actionable schema, not generic duplicate.

>   ```
>   release-notes/<TAG>/
>     changes/<slug>      one per user-visible change; <slug> is [a-z0-9-]+ and orders them by ls
>                         line 1: one sentence; no other lines
>     rebuild             OPTIONAL: present means users must rebuild something; line 1 says what
>     requires/<short>    OPTIONAL: a dependency newly required or raised; <short> is a registered
>                         product short name; line 1 is its minimum version
>   release-notes/notice  OPTIONAL, standing: line 1 opens every release's footer
>   ```

### release-notes:20 (1726–1735)

Binding: Finding: notes-layout/notes-only-declared: separately versioned product nests and --short, ignore outer tree when nest exists; refuse unknown entries and unmatched future tag dirs except existing tags/registered nests; retain planned .mavergreen migration and derived requires/notice destinations.

>   A repo that tags products separately (swift) nests the same under `release-notes/<short>/`, `notice`
>   included, and passes `--short <short>` to `release-notes.sh`; given it, and when that directory
>   exists, only the nested tree is read. An unknown entry in `release-notes/<TAG>/` fails the release,
>   naming it; nothing else from the directory reaches the body. A directory beside it named for any
>   other tag fails a new release too, naming the tag it expected: only `<TAG>`, an existing tag's
>   directory, or a registered product's nest may sit there (a minted tag's regeneration leaves notes
>   staged for a later release alone). At the flag day the tree moves under
>   `.mavergreen/`: `changes/` and `rebuild` to `.mavergreen/release-notes/<TAG>/`, `requires/` is derived
>   from `products/<short>/requires/<dep>/min` changing since the previous tag, and `notice` becomes
>   `products/<short>/notice`.

### release-notes:48 (1911–1923)

Binding: Finding: notes-generator-only/notes-layout/artifact-coherent: three independent layers check generator wiring, publisher body shape, and shipped appcast/body equality; none substitutes for another.

> - **Three enforcement layers, because each catches what the others structurally cannot.** The **gate**
>   (`check-family-conventions.sh` check 14, on every PR) asks whether a repo's `release.yml` actually
>   calls `release-notes.sh` — wiring, checked before anything ships, where a human can still fix it
>   cheaply. The **publisher** (`check-release-notes.sh`, run from `publish-release.yml` at release time)
>   asks whether the body about to be published has the family shape, which the gate cannot see: a
>   workflow can be correctly wired and still hand the generator arguments that yield a malformed body.
>   The **conformance** check (`check-artifact-conformance.sh`'s `notes` check, at package time, see
>   "Artifact conformance" below) asks whether the Sparkle appcast's `<description>` and the GitHub
>   Release body actually agree, which neither the gate nor the publisher can see, since both run before
>   the appcast exists. Passing any two of these leaves a real gap: it is exactly how six products used
>   to publish "Automated release for Mac OS X 10.9 (Mavericks)." as their entire notes, tailscale shipped
>   an empty body, and a 10.9 user's update dialog could quietly show different words than the Release
>   page. Each layer sits at the one point in the pipeline where its failure is visible.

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

### consolidation-backlog:12 (3960–3964)

Binding: Finding:  notes-generator-only/notes-layout/artifact-coherent: completed three independent release-note layers, retain wiring/body/appcast agreement.

> - [x] **The three enforcement layers** — gate (`check-family-conventions.sh` check 14: does a repo's
>       PR actually wire `release-notes.sh`), publisher (`check-release-notes.sh` inside
>       `publish-release.yml`: does the body about to publish have the family shape), conformance
>       (`check-artifact-conformance.sh`'s `notes` check: does the appcast agree with the body) — done
>       2026-09-12. See Release notes, "Three enforcement layers", above

Run `shipyard-check --list` for migration state. A source binding is not executable proof.
