# Maintaining AutoLua

## Source layout

- `automacros/`: live runtime, class modules, shared helpers and mocked Lua tests.
- `automacros/tests/test.lua`: regression suite entry point.
- `tests/`: standalone tool and installation tests.
- Root Python/Lua tools and configuration files: standalone utilities.
- `docs/operations.md`: detailed operating reference, including update commands.

Edit tracked sources directly. Never regenerate the runtime from historical
patches or the legacy converter; prior implementations belong in Git history.
Keep shared behavior in focused helpers and class policy in class modules.
Preserve configuration compatibility and activation, recovery and movement guards.

## Validation

Install LuaJIT, Python 3 and Make, then run from the repository root:

```bash
make check
```

The standalone monk profile check also requires the MQ2Melee source checkout
resolved by `PLUGIN` in `test_monk_melee.py` (currently outside this repository).
A missing checkout fails that check; it is not a runtime failure.

Tests mock MacroQuest and do not issue game commands. Add regression coverage
for behavior changes. Validate live pathing and client ability activation when
relevant; offline tests cannot prove those work in a particular zone.

Use the TLO wrapper and fresh values each pulse. The full game-data rules are
in [the operations guide](docs/operations.md#game-data-access-and-performance).
After a runtime change, gracefully reload affected characters only when idle.

Keep changes small, run the checks before committing, and stage only intended
files. Update the operations guide when behavior or user commands change.
