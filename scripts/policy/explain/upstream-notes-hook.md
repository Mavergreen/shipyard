# upstream-notes-hook

State: planned migration; this entry does not claim portable enforcement.

Existing or intended home: `scripts/upstream-notes.sh`. Tier: operation.

Source obligations (frozen skill at 49620af0):

- `a-new-upstream-links-upstream-s-own-notes:1` (lines 1924–1924): ### A new upstream links upstream's own notes
- `a-new-upstream-links-upstream-s-own-notes:2` (lines 1926–1930): A `-mavericks.1` exists to deliver someone else's changes, so its notes must say where to read them — naming the new version is not enough. **Every port repo carries `build/upstream-release-notes-url.sh <upstream-version>`** (in `scripts/` 
- `a-new-upstream-links-upstream-s-own-notes:3` (lines 1932–1939): - **Shipyard turns it into a `### What changed` bullet; the repo only answers "where".** `release-notes.sh` calls this hook through `upstream-notes.sh --url-only`, whose exit code says whether a missing link is due (3 = a repackage), absent
- `a-new-upstream-links-upstream-s-own-notes:4` (lines 1940–1944): - **Only for a NEW upstream.** `upstream-notes.sh` links when no *other* `<upstream>-mavericks.*` tag exists, so a repackage gets nothing. It decides from the tags rather than the previous release, because with parallel lines the previous r
- `a-new-upstream-links-upstream-s-own-notes:5` (lines 1945–1945): - **Usually one `printf`.** When upstream addresses its notes by version, that is the whole hook:
- `a-new-upstream-links-upstream-s-own-notes:6` (lines 1946–1951): ```sh #!/bin/sh # Upstream Go's release notes for one version; shipyard's upstream-notes.sh links them. set -eu printf 'https://go.dev/doc/devel/release#go%s\n' "${1:?usage: upstream-release-notes-url.sh <upstream-version>}" ```
- `a-new-upstream-links-upstream-s-own-notes:7` (lines 1952–1953): Put the tag shape in the format string (`releases/tag/llvmorg-%s`, `releases/tag/v%s`). Check that the URL — and its `#anchor`, if it has one — really exists for the current pin before committing it.
- `a-new-upstream-links-upstream-s-own-notes:8` (lines 1954–1958): - **Link what a reader can actually read.** A GitHub release page with an empty body is a link to nothing: Swift publishes no notes for patch releases, so the swift repos link `CHANGELOG.md` at the release tag instead. An upstream with no r
- `a-new-upstream-links-upstream-s-own-notes:9` (lines 1959–1965): - **No hook? Say why, in `INGREDIENTS.md`:** a line `No upstream release notes: <reason>`. That is every repo that is its **own** upstream (porthole, macho-tools, shipyard) and a port with no single upstream to point at (container-tools bun
- `a-new-upstream-links-upstream-s-own-notes:10` (lines 1966–1971): - **A script, not a URL template, because some upstreams cannot be addressed by version.** Tailscale's changelog is anchored by *date* (`#2026-08-19-client`), so its hook fetches the page, finds the client entry titled exactly `Tailscale v<
- `a-new-upstream-links-upstream-s-own-notes:11` (lines 1972–1973): - **Never fails a release.** No hook, a failing hook, or output that is not exactly one `http(s)` URL → no section, a warning on stderr. Notes are prose.
- `a-new-upstream-links-upstream-s-own-notes:12` (lines 1974–1975): - `gen_appcast.sh` renders `[text](scheme:url)` and `### ` headings for the Sparkle `<description>`; write notes links in that form, not as bare URLs.
- `family-conventions-checked-not-just-written-down:15` (lines 3368–3368): | **11.** A **committed** `build/` or `scripts/upstream-release-notes-url.sh`, or an `INGREDIENTS.md` line `No upstream release notes: <reason>` | A `-mavericks.1` exists to ship someone else's changes; notes that name the version without l

Run `shipyard-check --list` for implementation state. Structural accounting does not prove semantic completeness; complex passages must be split/reviewed before adopting their runner.
