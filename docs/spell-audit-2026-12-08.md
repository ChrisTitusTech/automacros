# Spell audit: regular retrieval versus Firecrawl

Audited 2026-12-08, levels 1-130, WAR/BRD/CLR/MNK. The regular agent
finished and froze its findings before the Firecrawl pass began. Neither pass
was limited to the characters' currently learned spells.

## Results

| Check | Regular agent, no Firecrawl | Firecrawl second pass |
| --- | --- | --- |
| Complete class lists | Raidloot, 4,729 rows | EQResource, 4,726 castable-filter rows |
| Name/ID/level agreement with inventory | 4,729 matches | 4,726 matches |
| Extra online rows missing from inventory | 0 | 0 |
| EQResource direct access | Failed: HTTP 403 / inaccessible | Successful: HTTP 200 |
| Missing inventory rows in online results | 0 | Three Bard item-benefit effects not listed |

Firecrawl improved source access. It did not discover an additional spell
absent from the complete inventory. Both passes confirmed gaps in the curated
role families. Its second-pass evidence also corrected first-pass suggestions:

- The missing level-117 Elixir is **Hallowed Elixir**, not Pious Elixir.
  Pious Elixir is level 67 and was already present.
- **Hand of Ardent Infusion** was a tentative first-pass suggestion, but is
  absent from both complete online lists and the installed client. Rejected.
- The newer Assonant Binding spells target a single enemy, so they received
  a separate reference family instead of being inserted into AE slow.
- Mastery: Purge Corruption targets a group, so it received a separate
  reference family instead of joining the single-target corruption cures.

The three EQResource omissions are Bard level-1 records 2691, 2693 and 2694:
Item Benefit: Niv's Melody of Preservation, Item Benefit: Wind of Marr and
Item Benefit: Doben's Spry Sonata Rk. II. They remain in our inventory.
A control scrape without `classuse=true` also omitted these three records.
This is an EQResource listing difference, not a missing playable song.

## Changes

Added 79 previously uncataloged spell names: WAR 8, BRD 17, CLR 30, MNK 24.
Across repeated and newly separated families there are 91 added entries and
two removed mixed-family entries, a net increase of 89 curated entries.

Active selection changes include Warrior End of the Line, Diametric Shield,
Enigmatic Expanse and Shield Topple IX; Bard Diametric Psalm; Cleric Diametric
Blessing; and Monk Contraforce Discipline and the older Tiger's/Eagle's Balance
fallbacks. Corrected the runtime spelling to Clawstriker's Flurry. Existing
level, ownership, memorization, cooldown and combat-policy gates still apply.

Reference coverage now includes missing Insult/Disdain, alliance, Elixir, Vie,
AC, cure, Retort, infusion, Wind, precision and other progression entries.
Reference additions do not automatically enable a new combat action. Push
insults stay separate from non-push insults. Monk Phantom pulling lulls are
separate from damage pets; runtime damage-pet selection already made that
distinction. The stronger level-128 Rallied Ward of Vie remains preferred to
the weaker level-130 Rallied Bulwark of Vie.

The selector now recognizes literal Bard Rk.II/Rk.III spell names from SoD,
including cases where a newer rank II should supersede an older rank III.
Inventory validation strips both compact and spaced rank suffixes.

See [every inventory row](spell-audit-2026-12-08.tsv) for the two-pass identity
comparison and [every added family entry](spell-audit-additions-2026-12-08.tsv)
for spell IDs, levels and direct source links.

## Sources and reproduction

First pass used ordinary requests and standard web search, without Firecrawl:
[Warrior](https://www.raidloot.com/spells/warrior),
[Bard](https://www.raidloot.com/spells/bard),
[Cleric](https://www.raidloot.com/spells/cleric),
[Monk](https://www.raidloot.com/spells/monk).
The [official March 2024 notes](https://www.everquest.com/update-notes/eq-update-notes-3-13-24)
also corroborate Clawstriker's Flurry spelling.

Second pass used Firecrawl live scrapes (`maxAge: 0`) of the EQResource form
and full class tables. The form's actual class values are lowercase short
names; full English names only return the search form. Reproduce with:

- [Warrior](https://spells.eqresource.com/spellsearch.php?class=war&level=1&range=130&classuse=true&source=live)
- [Bard](https://spells.eqresource.com/spellsearch.php?class=brd&level=1&range=130&classuse=true&source=live)
- [Cleric](https://spells.eqresource.com/spellsearch.php?class=clr&level=1&range=130&classuse=true&source=live)
- [Monk](https://spells.eqresource.com/spellsearch.php?class=mnk&level=1&range=130&classuse=true&source=live)

Parsed the primary spell link from each table row and its enclosing level
heading, then compared class/ID/name/level with spell_inventory.tsv. Recourse
and triggered-effect links inside effect cells were not counted as spell rows.
All added entries were also checked against the installed live client's
spells_us.txt using generate_inventory.py --check.

## Validation and limits

Passed the full `make check` gate with MQ2MELEE_SOURCE pointing to the local
MQ2Melee.cpp, including the Lua suite, formatter and Python checks. Regression
coverage exercises compact Bard rank names, level-gated Warrior upgrades,
Monk lower-level discovery, and exclusion of pulling lulls from damage pets.
Client validation confirms 1,471 curated entries and 2,503 AA name candidates.

The inventory identity comparison is exhaustive. This is not a live casting
test of every spell or a claim that every utility spell belongs in a combat
rotation. Underlying cleric single buffs versus combined buffs, entirely new
utility rotations, triggered effects and mercenary-only actions were not
enabled indiscriminately.

The live Lua path resolves to this checkout. Reload was deferred because the
available player-state snapshot was stale, so safe idle could not be proven.
Use Reload AutoLua when safely idle; existing instances retain their loaded
code until then. No push or pull request was requested or performed.
