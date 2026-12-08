# AutoLua

AutoMacros for MacroQuest: cleric, monk, warrior and bard automation with
an in-game configuration window and offline regression tests.

## Install and run

Link this checkout into your MacroQuest Lua directory:

```bash
./link-autolua.sh /path/to/MacroQuest/lua
make check
```

The helper refuses to overwrite an existing standalone installation. Reconcile
and move that installation first. The linked `automacros/` directory is the
live source; no copying, overlay patches or game rebuild is required.

```text
/lua run automacros
/autolua gui
```

Use Settings to configure the character, Set Group Camp Here to establish camp,
or Travel Mode On to follow a driver. Settings persist in
`config/automacros/Auto_Player_<character>.ini`.

After updating, use **Reload AutoLua** when safely idle, or gracefully restart:

```text
/autolua stop
/lua run automacros
```

Do not reload during an encounter. Graceful shutdown releases owned movement
and restores suspended plugins.

## Documentation

- [Operations guide](docs/operations.md): class behavior, commands, group camp,
  travel, quests, recovery, manual healing aliases and profile update procedures.
- [Contributing](CONTRIBUTING.md): source layout, checks and maintenance rules.
- [Cleric self-heal reference](CLERIC-SELFHEAL.md).
- [Spell audit](docs/spell-audit-2026-12-08.md): regular and Firecrawl findings,
  complete inventory comparison and catalog additions.

Historical patches are available in Git history; they must not be replayed.

## Game data access and performance

Read game data through `automacros/tlo.lua` and its typed helpers, never
`mq.parse` or `${...}` text. Never retain a TLO member chain across a wait or
pulse; reacquire it each pass. See the operations guide for the full rules.
