# portable-shell

State: planned migration; this entry does not claim portable enforcement.

Existing or intended home: `scripts/check-shell-portability.sh`. Tier: operation.

Source obligations (frozen skill at 49620af0):

- `the-build-must-also-run-natively-on-10-9:1` (lines 359–359): ## The build must also run natively ON 10.9
- `the-build-must-also-run-natively-on-10-9:2` (lines 361–364): CI and day-to-day development happen on modern macOS, but a Mavergreen product's build must generally still work **natively on a real Mavericks box**, with occasional deliberate exceptions. That is not sentiment: a 10.9 build is the check t
- `the-build-must-also-run-natively-on-10-9:3` (lines 366–367): Practically, for anything a **native 10.9 build executes** — `versions.sh`, `version.sh`, the `build/*.sh` chain, packaging:
- `the-build-must-also-run-natively-on-10-9:4` (lines 369–369): - **POSIX `/bin/sh` only.** No bashisms; 10.9's `/bin/sh` is old.
- `the-build-must-also-run-natively-on-10-9:5` (lines 370–373): - **Assume 10.9-vintage tools.** 10.9's `patch` is GNU patch 2.5.8 (a modern Mac's is BSD patch 2.0): both have `-F` fuzz and neither has `--merge`, and both leave a `.orig` beside a file a hunk reached at an offset unless given `-V none`. 
- `the-build-must-also-run-natively-on-10-9:6` (lines 374–374): - **No `python3`.** 10.9 ships Python 2 only.
- `the-build-must-also-run-natively-on-10-9:7` (lines 375–382): - **No git, and none of Xcode's tools, unless the Command Line Tools are installed.** 10.9's own `/usr/bin/git`, `otool`, `lipo`, `nm`, `strings`, `ar`, `libtool`, `ranlib`, `install_name_tool`, `make` and `clang` are stubs that need them (
- `the-build-must-also-run-natively-on-10-9:8` (lines 383–383): - Otherwise prefer plain shell over anything that arrived with Homebrew.
- `the-build-must-also-run-natively-on-10-9:9` (lines 385–387): Scripts that only ever run **in CI** (the conventions gate, release-notes generation, the publish path) may use `python3`, `sort -V`, and modern tools freely — but say so, so the next person knows which side of the line a script is on. When
- `family-conventions-checked-not-just-written-down:24` (lines 3377–3377): | **10.** No shell construct the 10.9 base system lacks, and no `( … )` subshell whose status nothing reads, in tracked scripts and in the guest steps' `run:`/`prepare:` text (`check-shell-portability.sh`; see "A subshell's failure must be 

Run `shipyard-check --list` for implementation state. Structural accounting does not prove semantic completeness; complex passages must be split/reviewed before adopting their runner.
