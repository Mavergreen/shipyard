# registry-unique

State: planned migration; this entry does not claim portable enforcement.

Existing or intended home: `scripts/shipyard-scaffold.sh`. Tier: operation.

Source obligations (frozen skill at 49620af0):

- `multiple-upstream-lines:1` (lines 904–904): ## Multiple upstream lines
- `multiple-upstream-lines:2` (lines 906–909): Most ports carry ONE upstream and its users always want the latest — a single `UPSTREAM_VERSION` is right, and this whole section does not apply. But some upstreams support **several lines at once** that users legitimately pin to independen
- `multiple-upstream-lines:3` (lines 911–913): **`lines/<id>/` is the RETIRED shape.** golang, nodejs and clang have all migrated to one repo per line (2026-09-22); no family repo carries `lines/` any more. `check-family-conventions.sh`'s check 7b fails the build if one reappears.
- `multiple-upstream-lines:4` (lines 915–927): **The shape.** A product whose line carries a version part is **lined**, and each line is a repo named `<product>-<line version>`: `Mavergreen/golang-126`, `Mavergreen/clang-22`, `Mavergreen/nodejs-24`. A product with no line version (`rust
- `multiple-upstream-lines:5` (lines 929–934): **The lines of one upstream share a group.** Each line repo stages with the same `--group` (`go`) and its own `--line` (`126`, `127`). Every member always exports `<cmd>-<line>` (`go-126`, `gofmt-127`); the bare names (`go`, `gofmt`) belong
- `multiple-upstream-lines:6` (lines 936–946): **Ports.** A product with several lines that carries changes or infrastructure every line needs splits into `<product>-port` and `<product>-<line>` repos. The port is a self-upstream ingredient product: semver, a source tarball + `SHA256SUM
- `multiple-upstream-lines:7` (lines 948–952): **How a new line gets noticed:** not by a watch file or a notification-only PR — golang tried one and dropped it (2026-09-22). A capped repo structurally can't see past its own cap, so the signal is a *consumer's* routine Renovate PR failin
- `multiple-upstream-lines:8` (lines 954–954): **Starting a new line.**
- `multiple-upstream-lines:9` (lines 955–955): 1. Fork the previous line's repo as `<product>-<line>` (`golang-127`).
- `multiple-upstream-lines:10` (lines 956–958): 2. Register its short names in shipyard's `scripts/product-names` with the new repo (`go127 dev.mavergreen.golang.go127 golang-127`), and push shipyard first: nothing packages, and no updater builds, for an unregistered name.
- `multiple-upstream-lines:11` (lines 959–959): 3. Set the Renovate cap to the next line.
- `multiple-upstream-lines:12` (lines 960–960): 4. Set the bootstrap cap, where the product has one.
- `multiple-upstream-lines:13` (lines 961–964): 5. `sh scripts/setup-family-repo.sh settle <product>-<line>` once `main` has its workflows: auto-merge, branch protection requiring each PR workflow's `required (<stem>)` gate, plus the conventions job where a caller exists (read from `main
- `multiple-upstream-lines:14` (lines 965–966): 6. Nothing to set for `SPARKLE_PRIVATE_KEY`: it is an org secret every public repo already sees (see Sparkle updater).
- `multiple-upstream-lines:15` (lines 967–967): 7. Get a README a human has read (`publish-release.yml` refuses a first release without one).
- `multiple-upstream-lines:16` (lines 968–968): 8. Pass `--line <tag prefix>` to `release-notes.sh` (`--line 1.27`, the prefix the tags carry).
- `multiple-upstream-lines:17` (lines 969–969): 9. Consumers move by hand, repo and short name, when one of their own bumps needs the line.
- `short-names-the-registry:1` (lines 2855–2855): ### Short names: the registry
- `short-names-the-registry:2` (lines 2857–2885): **Every product has a short name, registered once, family-wide, in shipyard's `scripts/product-names`** — one line, `<short name> <pkg identifier> <repo>`. It names the product's directory and is what people type (`mavergreen select go go12

Run `shipyard-check --list` for implementation state. Structural accounting does not prove semantic completeness; complex passages must be split/reviewed before adopting their runner.
