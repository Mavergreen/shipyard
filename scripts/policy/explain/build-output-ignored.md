# build-output-ignored

State: implemented in the checkout gate for literal checkout-relative CMake
destinations. The runner reads executable Bash-compatible workflow steps,
tracked shell source, and configure presets. It resolves known working
directories and tests the result with Git using tracked ignore files, including
nested ignore files and negations. The ordinary family gate uses the same
tracked-only Git ignore view for its literal checkout-relative destinations.
Clone-local excludes and untracked ignore files cannot supply that evidence.
Dynamic paths and paths outside the checkout are outside this source check.

Ordinary Check 7d selects tracked workflows, shared CMake presets, and shell
sources. It reads the working copies so staged sources and working edits can
be checked before committing. The strict checkout runner additionally binds
these inputs to a source snapshot. Both checks use the directory from a sole
literal `cd ... && cmake ...` chain and resolve it against the source or the
workflow step's declared working directory. This witness covers that direct
chain.

## Source context

These are source contexts for this named contract. Composite units also map to
other contracts; their other clauses are outside this contract. The source ledger
records those bindings. Implementation state above remains authoritative.

### family-conventions-checked-not-just-written-down:22 (3407–3407)

Binding: Finding:  build-output-ignored: check7d discovers each written CMake -B and tracked preset binaryDir and requires ignore.

> | **7d.** Every build output dir the repo writes IS ignored | The mirror of the above. tailscale configured its updater with `cmake -S updater -B build/updater`, a path the shared presets never name, so nothing connected it to `.gitignore`: 7.4MB of CMake output sat untracked AND unignored, one `git add -A` from being committed, its stale `CMakeCache.txt` still resolving a package renamed away months earlier. The family will not agree on one spelling and does not need to — the gate asks the REPO where it writes (every `cmake … -B <dir>` in its workflows and committed shell, plus every `binaryDir` in a committed `CMakePresets.json`) |

Run `shipyard-check --list` for migration state. A source binding is not executable proof.
