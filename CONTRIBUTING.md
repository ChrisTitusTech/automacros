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

## Runtime map

- `init.lua` selects the class and owns final error reporting.
- `runtime.lua` owns settings, dispatch, event pumping and command execution.
- `lifecycle.lua` owns the shared bard/cleric/warrior startup and pulse order;
  `mnk.lua` owns the separate pulling lifecycle.
- `brd.lua`, `clr.lua` and `war.lua` connect class routines to the runtime.
  `bard.lua`, `tank.lua` and `warrior.lua` hold their combat decisions.
- `coordination.lua`, `transport.lua` and `observer.lua` coordinate group targets
  and exchange validated Actors snapshots.
- `camp.lua`, `travel.lua`, `quests.lua` and `gui.lua` own their respective controls.
- `tlo.lua`, `cast.lua`, `buffs.lua` and `ability_catalog.lua` provide shared data,
  activation, stacking and learned-ability helpers.

## Validation

Install LuaJIT, Python 3, Make and StyLua 2.3.1. Install the pinned formatter
with Cargo:

```bash
cargo install stylua --locked --version 2.3.1 --features luajit
```

Run from the repository root:

```bash
make check
```

The standalone monk profile check also validates options against MQ2Melee's
C++ source. Point it at your MacroQuest checkout when running the full gate:

```bash
MQ2MELEE_SOURCE=/path/to/MacroQuest/plugins/MQ2Melee/MQ2Melee.cpp make check
```

Without that variable, it uses `../../plugins/MQ2Melee/MQ2Melee.cpp` relative
to this repository. A missing source file fails the check.

Tests mock MacroQuest and do not issue game commands. Add regression coverage
for behavior changes. Validate live pathing and client ability activation when
relevant; offline tests cannot prove those work in a particular zone.

Use the TLO wrapper and fresh values each pulse. The full game-data rules are
in [the operations guide](docs/operations.md#game-data-access-and-performance).
After a runtime change, gracefully reload affected characters only when idle.

Keep changes small, run the checks before committing, and stage only intended
files. Update the operations guide when behavior or user commands change.

## Lua style

Run `make format` after editing Lua. It expands compressed control flow and
verifies that formatting preserves the syntax tree. `make check` includes the
formatter check. Use descriptive local names and focused helpers; explain
safety guards and ownership rules rather than narrating individual statements.
Keep TLO chains local to a pass and store only scalar snapshots across waits.

Generated client-data snapshots are excluded in `.styluaignore`; update them
through their generator. The legacy macro converter is retained only in Git
history: it does not reproduce the maintained runtime.
