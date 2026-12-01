# selection-preserved

State: planned migration; this entry does not claim portable enforcement.

Existing or intended home: `scripts/mavergreen.sh`. Tier: runtime.

Source obligations (frozen skill at 49620af0):

- `groups-lines-and-selection:1` (lines 2911–2911): ### Groups, lines and selection
- `groups-lines-and-selection:2` (lines 2913–2917): Every product belongs to a **group** (by default, just itself) and may declare a **line**. A line member always exports `<cmd>-<line>` (`go-126`; a manpage gets the line before its section, `go-126.1.gz`). A group's bare names (`go`, `gofmt
- `groups-lines-and-selection:3` (lines 2919–2920): - **Installing never takes a selection.** The first member linked into a group with no selection (or whose selected member is gone) is selected; installing a second leaves the first selected.
- `groups-lines-and-selection:4` (lines 2921–2923): - **`unlink` never changes a selection.** Every upgrade's preinstall runs it, and re-selecting there would flip `go` to another line on every upgrade of the selected one; the postinstall's `link` puts the bare names back.
- `groups-lines-and-selection:5` (lines 2924–2927): - **`select` moves it.** Besides `select`, and a `link` into a group with no selection or whose selected member is gone, **only `uninstall` changes a selection**: uninstalling the selected member selects the one member left, if exactly one 
- `groups-lines-and-selection:6` (lines 2928–2929): - **A name owned by another group is an error, never an overwrite.** `link` and `select` refuse, naming the owner — and refuse a farm path that is not the helper's link at all.
- `groups-lines-and-selection:7` (lines 2931–2935): Ownership is derived from each link's target, not recorded, so there is no database to drift: the selection files are the only state the link farm depends on (system-replace keeps its own, under `var/system-replace/<product>/`). A product w

Run `shipyard-check --list` for implementation state. Structural accounting does not prove semantic completeness; complex passages must be split/reviewed before adopting their runner.
