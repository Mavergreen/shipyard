# retired-lines-dir

State: implemented in ordinary family conventions and strict checkout.

Executable home: `scripts/policy/rules/layout.sh`. Tier: checkout.

The Go, Node.js and Clang migrations away from root `lines/` were recorded
on 2026-09-22.

The complete unchanged source frame and a root-path type witness enforce the
directory-only contract. Empty, ignored and untracked root directories fail;
a root symlink blocks without following its target. A regular file named
`lines` and nested directories of that name are allowed. Explicit non-product
context is not applicable. No lineage, naming, registry or rename approval is
inferred from this leaf check.

Ordinary family conventions Check 7b rejects tracked entries under the root
`lines/` directory. It permits empty directories and untracked leftovers such
as ignored AppleDouble files after a migration. The broader physical-directory
rule applies in the strict checkout check.

## Source context

These are source contexts for this named contract. Composite units also map to
other contracts; their other clauses are outside this contract. The source ledger
records those bindings. Implementation state above remains authoritative.

### versioning:31 (906–908)

Binding: Finding:  line-repo/retired-lines-dir: separately supported lines users pin independently each get their own repo, no folded track or lines directory.

> - **When upstream ships several concurrently-supported lines** users want independently (Go minors,
>   Node majors), each line is its own REPO — never a track folded into one `UPSTREAM_VERSION`, and
>   never a `lines/` directory either. See the next section.

### multiple-upstream-lines:3 (917–919)

Binding: Finding:  retired-lines-dir: no root lines/<id>/; prior shape retired and check 7b fails it.

> **`lines/<id>/` is the RETIRED shape.** golang, nodejs and clang have all migrated to one repo per
> line (2026-09-22); no family repo carries `lines/` any more. `check-family-conventions.sh`'s check 7b
> fails the build if one reappears.

### family-conventions-checked-not-just-written-down:17 (3402–3402)

Binding: Finding:  retired-lines-dir: check7b forbids root lines directory.

> | **7b.** No `lines/` directory exists at the repo root | `lines/<id>/` is the RETIRED per-line shape (see "Multiple upstream lines" above) — one repo per upstream line now. A reappearing `lines/` means the retired shape crept back |

Run `shipyard-check --list` for migration state. A source binding is not executable proof.
