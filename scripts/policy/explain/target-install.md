# target-install

State: implemented for the supported same-run package route. Other workflow routes require separate evidence.

`scripts/policy/workflow/package-smoke-source.sh` implements the workflow check.

Run `sh scripts/policy/workflow/package-smoke-source.sh --guest JOB WORKFLOW
PRODUCT tests/SMOKE.sh` to check a direct Mavericks VM recipe. It binds a
required download to the same-run package, verifies that the version is
forwarded to the guest, and requires a normal installer invocation before the
versioned smoke suite. CMake uses this form. A completed guest run requires a provider result.

The SDL3 route uses separate current-run `sdl3` and `sdl3-smoke` artifacts.
The same job uploads the package and builds two regular executable probes
immediately before their exact file upload. The guest job downloads both
artifacts through the standard action and sends those probes to its Aqua
session. The source check binds both downloads, the versioned install, and
the exact probe command. The package and probe run still need an observed
guest result.

The Prospero route carries a snapshot beside its separately downloaded
cross-suite tree. The runner verifies the complete download and publishes a
separate copy with the five declared executable modes. The source check
binds that tree to the guest suite and requires the pinned SDL3 companion
check before installation. The guest still measures the actual package
installation, cross-suite, GUI and updater behavior.

The published Recaulk `20261201.1` dispatch at `1ade7d41` passed its
`on-mavericks` job before publication. The job downloads the run's package,
checks that any previous Recaulk installation is gone, and invokes the normal
guest installer. It checks the installed manifest version against the build
output, exercises the runtime suite, and launches the updater. This is
installation evidence for that release.
[Public `on-mavericks` job](https://github.com/Mavergreen/recaulk/actions/runs/46573190322/job/142392189501)

The CMake 4.5.1-mavericks.3 release at `85818b20` used this route. Its public
VM job completed the versioned package installation and on-target suite
before the publisher ran. [CMake Mavericks VM job](https://github.com/Mavergreen/cmake/actions/runs/46509768845/job/142184650220)

## Source context

These are source contexts for this named contract. Composite units also map to
other contracts; their other clauses are outside this contract. The source ledger
records those bindings. Implementation state above remains authoritative.

### acceptance-on-real-10-9:5 (2526–2526)

Binding: Finding:  target-install: install run own pkg on guest with sudo installer including postinstall.

> - the run's own pkg installs with `sudo installer -pkg … -target /`, its postinstall included;

### acceptance-on-real-10-9:10 (2535–2536)

Binding: Finding:  target-required/target-no-skip: openssh example downloads own artifact, installs, runs guest smoke failing 77, publish needs guest. Canonical acceptance-on-real-10-9:3–:8, example only.

> openssh's `on-mavericks` is the model: download the dist artifact, install the pkg, run
> `tests/smoke-mavericks.sh` in the guest, fail on 77, and publish needs it.

### stage-product-sh-the-one-way-to-get-install-scripts:6 (3089–3099)

Binding: Require shared sdk10-9 without a version floor; every Longboat supporting that short writes SDKSettings.json. Retire the old20261024.3 floor/reinstall remedy; preserve relative links, sdk109/sdk113 transition, pinned CI-only Longboat guest setup and dependent uninstall refusal.

> Require what you use, at the version that has it. The 10.9 SDK is installed once, by
> `sudo longboat sdk install 10.9`, as the product `sdk10-9`, and each toolchain's `SDKs` links to
> `../sdk10-9/SDKs` instead of shipping a copy. So clang-22's toolchains require `sdk10-9`, with no floor: every
> Longboat that installs `sdk10-9` (20261129.1 on) writes its `SDKSettings.json`. The old
> `sdk109` and `sdk113` stay installable and uninstallable, and an installed toolchain's `../sdk109/SDKs`
> still resolves, until every released toolchain requires `sdk10-9`. A `--requires`
> binds every repo whose CI installs that pkg, too: a 10.9 test that installs a toolchain first
> installs Longboat's pinned release and runs that command, as clang-22's and swift's
> `on-mavericks` jobs do. Pin it as clang-22 does: a `components/longboat/version` labelled CI only
> in `INGREDIENTS.md`, released by nothing. Longboat refuses to uninstall `sdk10-9` while a toolchain
> links into it.

Run `shipyard-check --list` for migration state. A source binding is not executable proof.
