# stage-product-only

State: implemented in the native family conventions command used locally and
in CI. It checks the package caller and the documented layout or pinned-library
exception. The staging helper rejects an empty stage and constructs the
manifest and both Installer scripts, including when all product files live
outside the product prefix.

Existing or intended home: `scripts/stage_product.sh`. Tier: operation.

## Source context

These are source contexts for this named contract. Composite units also map to
other contracts; their other clauses are outside this contract. The source ledger
records those bindings. Implementation state above remains authoritative.

### stage-product-sh-the-one-way-to-get-install-scripts:2 (3049–3053)

Binding: Finding: stage-product-only/manifest-generated: stage product tree and OS-mandated extras, reject empty stage; outside-only product retains tree+manifest, generate both scripts.

> Stage the product's files under `<stage>/usr/local/mavergreen/<product>/` (and anything the OS
> dictates elsewhere), then call `sh "$SHIPYARD_SCRIPTS/stage_product.sh"`. It refuses a stage with
> nothing in it; a product whose every file lives where the OS dictates still gets a tree, holding just
> its manifest. It writes the manifest and both
> scripts:

### stage-product-sh-the-one-way-to-get-install-scripts:7 (3101–3118)

Binding: Finding: install-root-safe/install-hook-status/stage-product-only: scripts require Installer target, product hooks only and running-system operations boot-only; validate sh syntax, subshell last status, pre failure stops before removal/relinks outgoing helper with remedy, post failure leaves installed state, explicitly aggregate essential errors; avoid exit/set -e and final guard &&.

> Both anchor on Installer's target volume and never on `/`: with none, the preinstall removes nothing
> and the postinstall fails. **A product's own steps go in the hooks**, appended to the generated
> scripts, never in a hand-written script: that is what keeps unlink-remove-link the same in every
> product, and check 23 enforces the call. Hooks see the volume as `$ROOT` (empty for the boot
> volume), and **a hook touches the running system (`launchctl`, `kextload`, `open`, …) only inside
> `if [ -z "$ROOT" ]; then … fi`**: an install to another volume must not load that volume's jobs or
> kexts into the system doing the installing. The updater's agent load follows the same rule. **Each
> hook runs in a subshell, and its last command's status is its verdict.** `stage_product.sh` refuses
> to stage a hook that `sh -n` rejects. A failing preinstall hook stops the install before the tree is
> removed, which is how a preset refuses a missing dependency. When a helper is installed, the
> outgoing version is relinked; if that relink fails, the preinstall says so and names
> `mavergreen link <product>` as the remedy. A failing postinstall hook fails the install, but
> Installer does not roll back: the product stays installed and linked, and whatever the hook did
> before it failed stays done. So a best-effort step ends `|| true`, and an essential one records its
> failure: the hook starts `_rc=0`, the step ends `|| _rc=1`, and the hook ends `[ "$_rc" -eq 0 ]`. A
> guard is written as `if [ -z "$ROOT" ]; then …; fi`, never as `[ -z "$ROOT" ] && …` on the last line
> (that line is false on another volume). A hook contains no `exit` and no `set -e`: the subshell sits
> left of `||`, so `set -e` inside it is silently ignored, not enforced.

### family-conventions-checked-not-just-written-down:30 (3415–3415)

Binding: Ordinary Check 23 reads actual command words in tracked shell and keeps the historical text reader for YAML and CMake. A staged-by pin has one exact regular index entry and readable nonempty worktree contents through unlinked directories. The package scope, layout exception, and unresolved library follow-up remain active.

> | **23.** A repo that builds a `.pkg` (the same test as 21) calls `stage_product.sh`, on a non-comment line of a tracked, non-test `*.sh`, `*.yml`, `*.yaml`, `*.cmake` or `CMakeLists.txt`, at command position — line start, after `;` `&` `\|` or a backtick, after `$(`, `then`, `do` or `exec`, after a YAML `run:` or a CMake `COMMAND`, any of these optionally followed by `if`, `elif`, `while`, `until` or `!` — spelled `sh` or `/bin/sh` (with any option flags, `sh -e`) and a word ending `stage_product.sh`, or a word ending `/stage_product.sh` (`"$SHIPYARD_SCRIPTS"/stage_product.sh`, `./stage_product.sh`); or declares `- product-layout: <reason>`. A line whose pkg is built by a pinned build-chain library's own script (golang-127 runs golang-port's `build/package.sh`) declares `- staged-by:<library>: <reason>` instead, which the gate honours only while `components/<library>/version` is tracked and non-empty, and which excuses check 23 alone, never 24; revisit when a second library-staged line appears whose library is not a family repo with a release tarball — then teach check 23 to read the pinned library's tarball instead | Conformance enforces the install layout, and `stage_product.sh` is what produces it: the manifest, and the unlink–remove–link install scripts that make an upgrade replace the tree while keeping the selection. A hand-rolled pkg fails `manifest` only at package time; this finds it on the PR. A mention is not a call — `echo "sh stage_product.sh"` does not count, and neither does an assignment (`SP="$S/stage_product.sh"`: a word holding `=`). **Known false negatives:** a bare `stage_product.sh` found on `PATH`; `bash` or `.` instead of `sh`; a call behind a prefix command (`sudo`, `env`, `time`, `command`) or opening a `{ … }` group or a `( … )` subshell; a path with a space or `=` in it (`"$(dirname "$0")"/stage_product.sh`); and a call followed directly by `;` or `)` (`then sh "$S/stage_product.sh"; fi`, `$(sh …/stage_product.sh)`) — give the call its own line, or at least a space before the separator |

### new-project-checklist:24 (3914–3918)

Binding: Finding:  registry-member/product-single-prefix/stage-product-only/base-first: register product first, stage own tree and hooks via shared helper, product archive includes base via set_install_floor.

> 14. If it ships a `.pkg`: register its short name, pkg identifier and repo in shipyard's
>     `scripts/product-names` first; stage
>     everything under `usr/local/mavergreen/<short name>/`; get the install scripts and manifest from
>     `stage_product.sh` (product-specific steps as hooks); wrap with `set_install_floor.sh`, which
>     adds `dev.mavergreen.base`. See "Install layout and identity".

Run `shipyard-check --list` for migration state. A source binding is not executable proof.
