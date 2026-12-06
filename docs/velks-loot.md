# Velketor's Labyrinth named loot: Always Need

`LF_AN_VelksLabToV_erollisi.ini` is an EverQuest Advanced Loot merge source for the
Torment of Velious version of Velketor's Labyrinth. It contains all 31 unique
items listed across the zone's 11 named mobs, including armor containers,
augmentations, instruments, and spell runes. Faded Icebound Hands Armor drops
from two named mobs and appears once in the file.

The `LF_AN_` filename prefix selects Always Need. Each entry contains the
item ID, icon ID, and exact item name from EQResource's individual item
pages, using the current client's three-field format. Auto Roll is a separate
filter and is not enabled by this file.

## Import

1. Copy `LF_AN_VelksLabToV_erollisi.ini` into your EverQuest installation's
   `userdata/` directory. The `erollisi` suffix matches the installed server;
   change that suffix when using another server. Keep the `LF_AN_` prefix.
2. In game, open Advanced Loot (`/advloot`), then its loot filter management
   window. Click **Merge / Replace Filters**.
3. Select the `VelksLabToV` source and click **Merge**. Close and reopen the
   Copy Loot Filters window if it was already open when the file was copied.
4. Check that imported items have **AN** (Always Need) selected.

Merge adds only items missing from your character's filters. If you already
have an item marked Greed or Never, change that item's filter to Always Need
manually. Do not use Replace: it replaces your complete character filter list.
Repeat the merge for each character that should Need these drops.

This is a reusable import file; creating it does not change any character's
active loot settings.

## Sources

- [Named overview](https://tov.eqresource.com/namevelketorslabyrinth.php)
- [All named loot lists](https://tov.eqresource.com/allnamevelketorslabyrinth.php)
- Individual item records are linked from the all-named page; their
  **Advanced Loot** field supplies `ITEM_ID^ICON_ID^ITEM_NAME`.

Collected December 6, 2026. Coverage follows EQResource's published named
loot tables; it does not add unlisted shared drops or trash loot.
