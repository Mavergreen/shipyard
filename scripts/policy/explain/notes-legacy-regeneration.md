# notes-legacy-regeneration

State: planned migration; this entry does not claim portable enforcement.

Existing or intended home: `scripts/check-release-version.sh`. Tier: operation.

Source obligations (frozen skill at 49620af0):

- `release-notes:15` (lines 1669–1671): - **Release notes are files, not prose.** What a release says beyond the generated sections is a few small files, each one checkable fact or one checkable sentence; an agent may write them, a check that passes is the approval, and nothing i
- `release-notes:16` (lines 1673–1681): ``` release-notes/<TAG>/ changes/<slug> one per user-visible change; <slug> is [a-z0-9-]+ and orders them by ls line 1: one sentence; no other lines rebuild OPTIONAL: present means users must rebuild something; line 1 says what requires/<sh
- `release-notes:17` (lines 1683–1700): **Every published version has `release-notes/<TAG>/changes/<slug>`**, at least one, checked by `check-release-version.sh` in `version-check` and again in `publish-release.yml`. Only a run that publishes needs them; a feedback push does not.
- `release-notes:18` (lines 1702–1705): **semver adds `release-notes/<TAG>/kind`**: one word, `major`, `minor` or `patch`, and the version is exactly that step from the newest semver tag. The agent writing the notes classifies from the diff since that tag: removed or changed publ
- `release-notes:19` (lines 1707–1709): **The `next/` workflow** (the directory is named for a version that does not exist yet): write `release-notes/next/kind` (semver only), run `release-version.sh --product <short>`, rename `release-notes/next` to the tag it prints, then write
- `release-notes:20` (lines 1711–1720): A repo that tags products separately (swift) nests the same under `release-notes/<short>/`, `notice` included, and passes `--short <short>` to `release-notes.sh`; given it, and when that directory exists, only the nested tree is read. An un
- `release-notes:21` (lines 1722–1726): **Every sentence is checked by `check-release-sentence.sh`** (`changes/*`, `rebuild`, `notice`; its header lists every rule, one per line, and its test holds the cases, so they are not restated here), and `requires/<short>` is checked as a 
- `release-notes:22` (lines 1728–1730): ```sh sh "$SHIPYARD_SCRIPTS/check-release-sentence.sh" release-notes/<TAG>/changes/<slug> ```
- `release-notes:23` (lines 1732–1735): (shipyard's own notes add `--allow shipyard`). To see the whole body, render it from the repo root with tags fetched, as the release would: `sh "$SHIPYARD_SCRIPTS/release-notes.sh" --tag <TAG> --version <VERSION> --product <noun> --out "$TM
- `release-notes:24` (lines 1737–1739): **Naming `<TAG>` before the release exists:** run `sh "$SHIPYARD_SCRIPTS/release-version.sh" --product <short>` at the commit that will be released; for `counter`, rename the directory if another release lands first. `release-notes/` is not
- `release-notes:25` (lines 1741–1747): **Legacy `.md` prose.** A tag is *minted* when it exists locally on a commit other than `HEAD` (checkouts are fetch-depth 0; publish-release.yml mints the tag after the notes are built). A `release-notes/<TAG>.md` for a tag not minted is re

Run `shipyard-check --list` for implementation state. Structural accounting does not prove semantic completeness; complex passages must be split/reviewed before adopting their runner.
