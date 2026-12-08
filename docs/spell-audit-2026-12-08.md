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
Initial client validation confirmed 1,471 curated entries and 2,503 AA name candidates.
The family-placement follow-up below increases the curated count to 1,492.

The inventory identity comparison is exhaustive. This is not a live casting
test of every spell or a claim that every utility spell belongs in a combat
rotation. Underlying cleric single buffs versus combined buffs, entirely new
utility rotations, triggered effects and mercenary-only actions were not
enabled indiscriminately.

The user confirmed characters are not loaded. This is an offline verification;
no character access, casting or reload is required. No push or pull request was
requested or performed.

## Complete family-placement follow-up

Rechecked every curated entry against the installed client and the complete
online class tables, including class membership, exact name and required level.
Reviewed family targets/effects and runtime consumers. The inventory contains
all 4,729 source rows across the four supported classes.

| Class | Inventory rows | Curated families | Curated family entries |
| --- | ---: | ---: | ---: |
| Warrior | 561 | 31 | 171 |
| Bard | 1,372 | 49 | 433 |
| Cleric | 2,258 | 58 | 697 |
| Monk | 538 | 38 | 191 |
| Total | 4,729 | 176 | 1,492 |

The [complete family roster](spell-family-audit-2026-12-08.tsv) records each
entry's class, priority, level, target and source ID. The inventory comparison
now includes each row's family memberships. A `reference_inventory_only` row
is retained in the correct class inventory but is not assigned to a curated
combat role. There are 1,435 such rows, including utility, mercenary and
triggered-effect records; complete inventory coverage does not mean every row
should be cast automatically.

Additional corrections from this review:

- Moved Hammer of Eminence out of Cleric hammer pets. It summons a weapon
  item, not a creature. Its complete item-hammer progression now has a separate
  reference family; the actual pet progression retains Unrelenting Hammer of
  Zeal and its predecessors.
- Split the existing mixed corruption-cure list by recipient. Group cures
  now join Mastery: Purge Corruption; the single-target family contains only
  single-target cures. The first report's implication that the old list was
  entirely single-target was incorrect.
- Added underlying single-target HP and Symbol buffs as learned fallbacks.
  A same-era combined spell remains preferred when learned.
- Removed magic/chromatic fallback chants from the four elemental Bard DoT
  families. Magic chants and Ancient: Chaos Chant now have their own families.
  EQResource confirms [Magic for Fufil's chant](https://spells.eqresource.com/spells.php?id=707)
  and [Lowest resist for Ancient: Chaos Chant](https://spells.eqresource.com/spells.php?id=4971).
- Completed the two secondary Cleric Renewal reference progressions.
- Consolidated all 30 Monk runtime discipline lists onto the verified catalog.
  The pre-change runtime lists were checked for exact equality with their
  catalog counterparts before removing the duplicate definitions. Future
  upgrades now have one source of truth.

Full offline checks pass again. Client validation confirms all 1,492 entries
have a valid class/name/level combination. Duplicate names within a family
now fail validation. Regression checks cover item versus pet selection,
single versus group cures, combined-buff fallback preference and elemental
versus magic DoT classification.

## Supporting conclusion: when Firecrawl is worth using

**Use Firecrawl for this audit because it gave us reliable access to the
requested primary spell database when the ordinary retrieval route failed.**
That enabled independent source agreement instead of relying on Raidloot alone.

The follow-up repeated both methods against the exact same Cleric search URL:
`https://spells.eqresource.com/spellsearch.php?class=clr&level=1&range=130&classuse=true&source=live`.
Ordinary Python urllib retrieval returned HTTP 403, a 17-byte response and no
spell rows. Firecrawl with `maxAge: 0` returned HTTP 200 and all 2,258 Cleric
rows; its metadata reported the basic proxy and one credit consumed.
This is a direct source-access comparison, not a comparison of different URLs.

Firecrawl also returned readable level sections and spell tables, from which
we could extract primary spell IDs while excluding triggered-effect links.
Reading the actual form exposed the required short class names. Together,
these capabilities reduced the retrieval and parsing work needed for a second
source check. The second-source review exposed mistaken suggestions and
confirmed recipient/effect distinctions that spell names alone cannot establish.

**The demonstrated benefit is access and corroboration, not inherently better
spell knowledge.** Ordinary retrieval already recovered all 4,729 inventory
rows from Raidloot. Firecrawl found zero additional inventory spells, and the
three item-benefit omissions show that successful retrieval still requires
coverage checks. A second careful review could also correct reasoning errors
without Firecrawl if it could access the same evidence. We did not measure a
speed or overall-cost advantage, and sequential passes are not a controlled
test of agent accuracy.

For future audits, ordinary retrieval is sufficient for accessible, complete
tables. Firecrawl is justified when source access fails, when we need to verify
against EQResource directly, or when structured page extraction saves enough
maintenance effort to justify its credits. In this run, the 403-to-200 result
and agreement across thousands of spell rows provide concrete support for
using it as the verification path.
