# payload-modes

State: planned migration; this entry does not claim portable enforcement.

Existing or intended home: `scripts/stage-package-inputs.sh`. Tier: operation.

## Source context

These are source contexts for this named contract. Composite units also map to
other contracts; their other clauses are outside this contract. The source ledger
records those bindings. Implementation state above remains authoritative.

### standalone-archive:12 (2774–2777)

Binding: Finding:  payload-modes: component builder clears group/world write except symlinks preserving setuid/setgid, root0755; mode changes count as bytes in comparison.

> - **Nothing in a payload is group- or world-writable.** `build_component_pkg.sh` clears group and world
>   write on every entry but a symlink, keeping setuid and setgid (macfuse ships setuid helpers), and
>   makes the payload root 0755, so a umask-002 stage (Ubuntu's default) cannot make the installer chmod
>   `/` group-writable; `build-equivalence.sh` counts a mode difference as `bytes`.

Run `shipyard-check --list` for migration state. A source binding is not executable proof.
