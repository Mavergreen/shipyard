# line-group

State: implemented for lined scaffolds. The generated staging caller takes the declared common group and derives the line from the root pin. It checks the registered product repository and passes the binding to the shared staging operation. The installed selection and link behavior is covered by the separate selection contract.

For direct product staging, `--line LINE` supplies the generated manifest
scalar. Products without a line leave it empty by omitting that option.

Existing or intended home: `scripts/shipyard-scaffold.sh`. Tier: operation.

## Source context

These are source contexts for this named contract. Composite units also map to
other contracts; their other clauses are outside this contract. The source ledger
records those bindings. Implementation state above remains authoritative.

### multiple-upstream-lines:5 (935–940)

Binding: Finding:  line-group/selection-preserved: same group and unique line, always export suffixed commands; selected member owns bare names, first install selects, installs/upgrades do not change selection, explicit select moves it.

> **The lines of one upstream share a group.** Each line repo stages with the same `--group` (`go`)
> and its own `--line` (`126`, `127`). Every member always exports `<cmd>-<line>` (`go-126`,
> `gofmt-127`); the bare names (`go`, `gofmt`) belong to the one member the group has **selected**.
> The first member installed is selected; installing another never takes the selection, and neither
> does upgrading one; `mavergreen select go go127` moves it. The mechanism is in "Install layout and
> identity".

### the-manifest-product-mavergreen-plist:8 (2923–2923)

Binding: Finding:  manifest-generated/line-group: group from --group defaults product.

> | `group` | `--group` | defaults to `product` |

### the-manifest-product-mavergreen-plist:9 (2924–2924)

Binding: Finding:  manifest-generated/line-group: line from --line, empty for single-line product.

> | `line` | `--line` | empty for a product with one line |

### groups-lines-and-selection:2 (2938–2942)

Binding: Finding:  line-group/selection-preserved: every product in group, optional line; line commands/man suffixed, only selected owns bare names; unselected unlined exports nothing, so multi-member lines needed.

> Every product belongs to a **group** (by default, just itself) and may declare a **line**. A line
> member always exports `<cmd>-<line>` (`go-126`; a manpage gets the line before its section,
> `go-126.1.gz`). A group's bare names (`go`, `gofmt`) belong to the member the group has
> **selected**, and to nobody else — a member with no line that is not selected exports nothing, so
> the members of a multi-member group each declare a line.

Run `shipyard-check --list` for migration state. A source binding is not executable proof.
