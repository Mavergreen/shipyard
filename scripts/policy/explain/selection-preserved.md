# selection-preserved

State: implemented in the installed helper. The first link selects a group
member. Linking another product keeps that selection. Unlinking during an
upgrade preserves the selection, and relinking restores its bare links.
Line-suffixed export links remain available to both members.

Implementation: `scripts/mavergreen.sh`. Tier: installed helper operation.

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

### groups-lines-and-selection:2 (2938–2942)

Binding: Finding:  line-group/selection-preserved: every product in group, optional line; line commands/man suffixed, only selected owns bare names; unselected unlined exports nothing, so multi-member lines needed.

> Every product belongs to a **group** (by default, just itself) and may declare a **line**. A line
> member always exports `<cmd>-<line>` (`go-126`; a manpage gets the line before its section,
> `go-126.1.gz`). A group's bare names (`go`, `gofmt`) belong to the member the group has
> **selected**, and to nobody else — a member with no line that is not selected exports nothing, so
> the members of a multi-member group each declare a line.

### groups-lines-and-selection:3 (2944–2945)

Binding: Finding:  selection-preserved: first link selects when none or selected missing; installing another does not take selection.

> - **Installing never takes a selection.** The first member linked into a group with no selection (or
>   whose selected member is gone) is selected; installing a second leaves the first selected.

### groups-lines-and-selection:4 (2946–2948)

Binding: Finding:  selection-preserved: unlink never changes selection, upgrade preinstall unlink followed by postinstall relink.

> - **`unlink` never changes a selection.** Every upgrade's preinstall runs it, and re-selecting there
>   would flip `go` to another line on every upgrade of the selected one; the postinstall's `link`
>   puts the bare names back.

### groups-lines-and-selection:7 (2956–2960)

Binding: Finding:  link-ownership/selection-preserved: derive link owner from target with only selection files as farm state; system-replace own state separate; revisit independent bare-name selections.

> Ownership is derived from each link's target, not recorded, so there is no database to drift: the
> selection files are the only state the link farm depends on (system-replace keeps its own, under
> `var/system-replace/<product>/`). A product with one line is a group of one, so adding a
> second line later is a new product joining the group, not a rename. Reconsider when a group's
> members need different bare names selected independently (one line's `go` with another's `gofmt`).

### the-helper-mavergreen:5 (2970–2970)

Binding: Finding:  link-farm/selection-preserved: link creates line-suffixed and selected bare links idempotently.

> | `link <product>` | creates its `<cmd>-<line>` links, and the bare names if it is (or becomes) selected; idempotent |

### the-helper-mavergreen:6 (2971–2971)

Binding: Finding:  selection-preserved: unlink removes links into product but never selection.

> | `unlink <product>` | removes every farm link into it; never changes a selection |

Run `shipyard-check --list` for migration state. A source binding is not executable proof.
