# ingredient-bullet-folding

State: planned migration; this entry does not claim portable enforcement.

Existing or intended home: `scripts/ingredient-notes.sh`. Tier: operation.

Source obligations (frozen skill at 49620af0):

- `release-notes:37` (lines 1797–1799): - **REQUIRED: every moved ingredient links to where its change is described.** `ingredient-notes.sh` ends each `### Build ingredients` bullet with a link, resolved per pin (the file plus its KEY), the first source that answers winning:
- `release-notes:38` (lines 1800–1803): 1. a `REF`, `TAG` or `VERSION` key in a `KEY=VALUE` pin that also carries `REPO=https://github.com/<owner>/<repo>[.git]` links `<repo>/compare/<old>...<new>`. Only that key: `BASE=` beside it in container-tools' `components/boot2docker/vers
- `release-notes:39` (lines 1804–1816): 2. the Renovate `customManager` that owns the pin — the repo's `.github/renovate.json` first, then the shipyard preset it extends — where "owns" means its `managerFilePatterns` match the path and its `matchStrings` put `currentValue` (or, w
- `release-notes:40` (lines 1817–1824): 3. this repo's own compare view, `https://github.com/<owner>/<repo>/compare/<prev tag>...<tag>`, for a pin that is a whole file of this repo (our patch, script or template, a vendored blob like `vendor/cacert.pem`, a TSV, a one-line version
- `release-notes:41` (lines 1825–1830): 4. otherwise a declared reason under `INGREDIENTS.md`'s `## Conformance deviations`: `- unlinked:<pin path>[:KEY]: <reason>`, and the bullet ends `(no change notes: <reason>)`. The scope is a shell glob matched against `<path>` or `<path>:<
- `release-notes:42` (lines 1832–1839): **One bump, one bullet:** in one pin file, when a key with a link moved or was added, every other key of that file that moved or was added and has no owning manager of its own is part of that bump — a `DIGEST` with its `REF`, python-315 sql
- `release-notes:43` (lines 1841–1847): A bullet with none of these is bare, and **`check-release-notes.sh` refuses it**, naming the pin and the fixes — so the generator's self-check stops the release (saying the fix is in the repo, not the generator), and `publish-release.yml` s

Run `shipyard-check --list` for implementation state. Structural accounting does not prove semantic completeness; complex passages must be split/reviewed before adopting their runner.
