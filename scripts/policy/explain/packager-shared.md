# packager-shared

State: implemented for literal direct native packager calls in product shell,
typed GitHub workflows and composite actions, and supported CMake command
operands. Test-only source trees are excluded. Exact tracked deviations and
reviewed grandfathered repository/path pairs remain effective. Packaging
through dynamically selected executables requires the runtime package evidence.

Ordinary Check 35 uses the same command readers for tracked shell and CMake
files. A shell case label or a CMake message does not establish a packager
invocation. In recognized workflow and composite action files that contain
a literal packager name, ordinary Check 35 also looks for typed shell calls.
Single-field metadata lines can clear a legacy text hit when the native model
binds their path. The other non-comment text hits still count, including
opaque shell bodies and YAML outside those recognized shapes.

## Source context

These are source contexts for this named contract. Composite units also map to
other contracts; their other clauses are outside this contract. The source ledger
records those bindings. Implementation state above remains authoritative.

### shipyard-consume-its-facilities-never-hand-roll-them:32 (237–237)

Binding: Use shared component/floor operations, not native packagers or manual Distribution edits; product install floor is 10.9.5.

> | `build_component_pkg.sh` · `set_install_floor.sh` | builds a component `.pkg`; stamps the 10.9.5 install floor on a product `.pkg` (see "Seam hosts", below) | `pkgbuild`, `productbuild`, editing the pkg Distribution |

### shipyard-consume-its-facilities-never-hand-roll-them:40 (246–259)

Binding: Portable stevedore seams use staged tree/args/shared epoch; builds export that epoch, no-Git/outside-repo callers set epoch/root. Root cache home, override isolation, pinned binary/network behavior and off-macOS Mach-O tool overrides stay explicit.

> **Seam hosts.** `build_component_pkg.sh`, `set_install_floor.sh`, `build-base-component.sh`,
> `package-system-replace.sh` and the pkg readers (`artifact-facts.sh`, `fetch_product_pkg.sh`)
> run on any host, through stevedore, the C packager that `fetch_stevedore.sh` fetches at the version
> `scripts/stevedore.pin` names. None of them needs `pkgbuild`, `productbuild`, `pkgutil` or `PlistBuddy`, or a
> macOS host. A pkg's bytes depend only on the staged tree, the arguments and the mtime. The mtime is
> `SOURCE_DATE_EPOCH`, else the commit time of `$MAVERICKS_ROOT` when that is a git work tree, else the current
> directory's repo (saying on stderr which one), else the seam fails (`source-date-epoch.sh`). A product's own build exports that same value as `SOURCE_DATE_EPOCH` too: vendored builds stamp the clock otherwise (OpenSSL's `mkbuildinf.pl`, through `openssl-src` or its own Configure, writes "built on: <date>" and so a new LC_UUID), and build-equivalence reports the difference as bytes. A 10.9 box
> without the Command Line Tools has no git, so a caller there sets `SOURCE_DATE_EPOCH`; one that runs a seam
> from outside the product repo sets `SOURCE_DATE_EPOCH` or `MAVERICKS_ROOT`. `MAVERICKS_ROOT` must be exported to reach the seams; a bare shell variable does not. As root (euid 0, so `sudo` too)
> `fetch_stevedore.sh` caches in root's own home (from the passwd entry, not the caller's `$HOME`) unless `STEVEDORE_CACHE` is given. Reading a Mach-O
> off macOS takes `LIPO`, `OTOOL` and `NM` overrides (`macho-slices.sh`, `macho-cxxabi.sh`). The seams fetch stevedore over the
> network on first use, cached, unless `STEVEDORE` names a binary of the pinned version;
> `STEVEDORE_RELEASES` and `STEVEDORE_CACHE` replace its source and cache, and the product's
> `MAVERGREEN_RELEASES` and `MAVERGREEN_PKG_CACHE` never reach it.

### a-rust-product-builds-on-linux:10 (1226–1226)

Binding: Finding: packager-shared: use stage_product, build_component_pkg and set_install_floor as Linux alternatives to native packaging tools.

> | `ditto`, `pkgbuild`, `productbuild` | `stage_product.sh`, `build_component_pkg.sh`, `set_install_floor.sh` |

### family-conventions-checked-not-just-written-down:37 (3422–3422)

Binding: Finding:  packager-shared: check35 no native pkgbuild/productbuild in tracked nontest scripts/workflows unless grandfathered or scoped reason+exit.

> | **35.** No tracked `*.sh`, `*.yml`, `*.yaml`, `*.cmake` or `CMakeLists.txt` outside `tests/` and `test/` calls the system `pkgbuild` or `productbuild` on a non-comment line, unless the path is grandfathered or INGREDIENTS.md declares `- packager:<path>: <reason, exit>` | The pkg is built by stevedore, which runs on any host; a direct call keeps the build on a scarce macOS runner. This steers repos off the system packager one path at a time, and `@v1` moving reddens none of them while their lines stand |

Run `shipyard-check --list` for migration state. A source binding is not executable proof.
