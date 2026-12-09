# AutoLua operations guide

The complete AutoLua 1.5 port of AutoMacros, including the in-game ImGui
configuration, class logic, shared runtime and offline tests.

## In-game use

Start AutoLua normally with `/lua run automacros`. The configuration
window opens automatically as a compact bar for cleric, monk, warrior and bard.
Use **Camp here** or the **Travel** toggle for group movement. **Settings**
expands the full controls; **Less** returns to the compact bar. Numeric fields
keep their label, value and Apply button on one line. The window remains resizable. Close or hide it without stopping the script;
`/autolua gui` opens it again. During startup, the window shows the
current startup phase and elapsed time. Settings become visible as soon as
they are loaded and unlock once the runtime can process changes.

- All classes: auto melee, return to camp, camp
  radius, assist HP, follow, fellowship, instant release, verbose
  notifications.
- Bard: slow, mez and bring your own spells.
- Monk: auto pull, pull radius, vertical radius, NPC exclusion list,
  readiness thresholds, combat abilities and burn policy. See the monk section below.
- Cleric: resurrection, Promised heals, Divine buff, druid buffs, heal
  and mana thresholds, mount item, Quiet Miracle recipient and tank
  selection. The cure suppression setting applies only to this session.

Checkboxes apply immediately on the next runtime event pump. Sliders and
the mount item use their individual Apply buttons. The existing
`config/automacros/Auto_Player_<character>.ini` remains the single
persistent configuration per character. The existing aliases still work.
Bring your own spells affects spell setup when the script restarts.
The **Reload AutoLua** button at the bottom of every class's window saves
pending settings, gracefully stops the current script, and starts a fresh
instance one second later on that character. Reload when safe; an active
camp retains its exact coordinates in the same zone, including the monk's
pull camp. Normal monk starts and zone changes still require a fresh camp.

After editing or updating the tracked Lua sources, use **Reload AutoLua** if
available, or restart only AutoLua on the character when safe to do so:

```text
/autolua stop
/lua run automacros
```

No client restart or MacroQuest rebuild is needed.

## Single tracked, live source tree

`automacros/` is the complete source and test package. An installed MacroQuest release's `lua/automacros` is a symbolic link to this
package; the live spellbook audit is linked the same way. Editing either
path edits the same files. There is no separate overlay to copy or patch.
AutoMacros is maintained independently of OpenVanilla. Install links explicitly.
To recreate missing links directly, run from the repository root:

```bash
./link-autolua.sh /path/to/MacroQuest/lua
luajit automacros/tests/test.lua
```

Pass the target Lua directory to `link-autolua.sh` for a custom build.
If an old standalone installation is present, reconcile its changes and
move it out of the Lua directory before linking; the helper never silently
overwrites an unrelated file or directory. The previous overlay application
instructions are available in Git history before the tracked-runtime migration. The historical patch
files describe the evolution of the code and must not be replayed against
the current source tree. Tests use mocked MQ data and do not operate on the
game or real INIs. Running scripts still need a graceful reload to read
changes; no game rebuild or relog is required.

## Game data access and performance

All game data is read through `mq.TLO` by way of `automacros/tlo.lua`;
nothing builds or parses `${...}` macro text at run time. MacroQuest forces
a script to yield to the next frame after `turboNum` Lua instructions
(default 500), so the less Lua a main-loop pass needs, the sooner a
character reacts. `/lua conf turboNum 1000` raises that budget for all
scripts.

Rules for new code:

- Use `tlo.TLO` rather than `mq.TLO`. A top-level object whose plugin is
  not loaded (Stick, MoveTo, AdvPath, Cast, Navigation, ...) is `nil` in
  `mq.TLO`; the wrapper returns an object whose members are unavailable.
- Convert values with the helpers instead of relying on their type:
  `tlo.num` and `tlo.on` (macro conventions: unavailable is 0 or false),
  `tlo.number`, `tlo.yes`, and `tlo.str` (text as MacroQuest prints it).
  A value that is not a plain number, boolean or string, such as `Group()`
  or `Me.Casting()`, arrives as text.
- Only a bare top-level object (`TLO.Me`, `TLO.Target`) is lazy. Indexing or
  taking a member captures the game object at that moment, so use a chain
  in the same pass that created it. Never keep one in script state, a
  module-level variable, or across a wait; store a function that reads it
  again. The test mock raises `Stale TLO object` when this is violated.
- A member that does not exist on the value's actual type is a Lua error,
  not `NULL`. `Window.Child` yields the integer 0 for a missing child:
  wrap it in `tlo.window(...)` before chaining. `Me.Gem`, `Me.Book` and
  `Me.CombatAbility` return a spell for a number and a number for a name.
- Keep `mq.delay` predicates to a one-line state check. MacroQuest runs
  them every frame in a temporary Lua thread; do real work on the script
  between short waits instead (see `R:waitCast`).
- Class passes are skipped unless `MacroQuest.GameState` is `INGAME`.
- Spells are cast with the game's `/cast` through `automacros/cast.lua`;
  the MQ2Cast plugin is not used. The result (`CAST_SUCCESS`, `CAST_FIZZLE`,
  `CAST_INTERRUPTED`, `CAST_TAKEHOLD`, ...) comes from the client's messages.
- Use `r:trace` / `r:traceAction` for per-action detail. It is written only
  when **Detailed log** is on (`LogDetail=1`); `r:log` is always written.
- **Loop delay** (`LoopDelay`, 10-100 ms, default 50) is the wait between
  main-loop passes. Pace repeated commands by time, never by pass count.
- An error inside a class main-loop pass is logged as `ERROR` in the
  character log and printed once every 30 seconds; the script keeps running.

Script variables (INI settings, timers, routine arguments) remain in the
runtime store: `r:read(s,'lowercase name')`, `r:set`, `r:define`.

> Historical `.patch` names below identify changes already integrated into the
> tracked runtime. The files were retired; use Git history to inspect them.
> Do not apply them to an installation.

## Bard Selo refresh

The additional `selo-refresh.patch` applies to the AutoLua 1.5 Bard
runtime and its offline tests. It resolves the actual rank-I/II triggered
speed buffs (Selo's Accelerando/Accelerato), checks their remaining
duration at least every five seconds when idle between casts, and refreshes
the instant AA during combat as well as downtime. Attempts are paced at
15 seconds if the buff does not appear. Active casts, invisibility, and
feign death remain protected. The log records the observed buff name and
duration after a successful observation.

Before a pull, a monk with less than 30 seconds of Selo remaining requests
**Selo's Sonata** from the group bard through the authenticated AutoLua Actors
mailbox. The bard handles that request ahead of camp return, catalog upkeep
and normal songs, while retaining emergency safety checks. A requested refresh
can stand a resting bard and stop its held song, and bypasses the normal
refresh timer even when the bard still has its own Selo buff. Requested AA
attempts are spaced by at least five seconds. Both sides log request delivery.
The monk retries requests every five seconds and waits for its actual buff,
not merely an acknowledgement. After 15 seconds without the buff, it resumes
pulling while continuing requests before subsequent pulls; an unavailable bard
or failed delivery cannot leave it waiting indefinitely. Receiving a healthy
Selo buff resets this wait for the next buff loss.

The offline suite covers early buff disappearance, rank lookup fallback, combat
refresh, the inter-song casting boundary, Actors request delivery, priority
refresh with a healthy bard buff, duplicate request pacing and bounded monk waits.
Gracefully reload both monk and bard after updating, only when safely idle.

## Bard combat readiness and song priorities

The additional `bard-priority.patch` applies to the installed AutoLua
1.5 Bard scheduler after the Selo refresh. It maintains Aria, War March
and Pulse during safe downtime, without slowing a selected NPC or
using combat bursts. Secondary songs and clickies must fit within the
next core song's actual casting deadline. If a secondary would cause a
core buff to expire, the scheduler refreshes that core song first.
The clicky check uses its actual cast time plus a safety allowance.
`bard-recovery.patch` additionally schedules Crescendo only for real
group health, mana or endurance deficits, after protecting the core
song deadlines. Non-mana classes do not count as mana deficits.
`bard-recovered-stand.patch` makes a fully recovered bard stand and
resume core songs without waiting for a new encounter.
`bard-combat-aa.patch` prioritizes Shield of Notes at 70% bard HP,
and schedules Fierce Eye, Quick Time, Dance of Blades, Funeral Dirge,
Bladed Song, Song of Stone, the epic and Thousand Blades on named or
three-plus nearby hostile NPCs. Only one burn action is attempted per
safe inter-song slot so core song deadlines remain protected.

Core song deadlines remain reserved while a gem recovers or a recent cast is
waiting to be observed. Secondary songs, item clicks and downtime recovery
cannot use that interval as free casting time. A failed slow confirmation logs
the selected target, buff-cache state and retry delay for diagnosis.
The optional Darkened Breath of Harmony click releases the held song and sends
one item request. Its actual cast time reserves the song slot; cooldown or a
refreshed effect confirms activation. Failed requests are logged without the
shared item helper's automatic second click or readiness waits.
Add-mez refresh lead includes the longest configured ordinary song, the mez's
actual cast time and a retargeting margin. This avoids waiting until too little
of the previous mez remains to complete its replacement. Kill targets remain
excluded from mez selection.
Optional-cast budgeting reserves each approaching core refresh in deadline
order, including its inter-song guard. Closely spaced core expirations cannot
be hidden by enough slack before only the first buff expires.
When that combined budget becomes tight, the bard starts a core refresh even
if no secondary song, recovery song or item is currently due. It does not idle
until each core song individually reaches its expiry threshold.

Bard songs, group support, slow and add mez follow the same rules with camp
on or off. With Return to camp enabled, bard melee requires both bard and
target inside the saved camp radius; crossing it releases attack and stick.
Songs, slow and mez remain available for eligible encounter mobs outside camp.
XTarget adds remain eligible for mez within
ability range, line of sight and level limits; the kill target is never mezzed.
Auto melee enables attack and stick on the kill target within the configured
distance and assist HP limits, even without a camp. Disabling Auto melee
releases attack and stick. Nearby melee does not require spell line of sight.

An NPC confirmed to be attacking the bard triggers Fading Memories (AA 212)
when ready and affordable. The bard stops attack, stick and casting first,
waits for invisibility confirmation, and throttles retries. Once no mob is still confirmed attacking the bard,
it removes its own escape invisibility and resumes songs. Manual invisibility remains untouched. Shield of Notes remains the
fallback when fade is unavailable.

Run the offline tests and restart the bard while the group is idle.

## Cleric defensive AA priority

`cleric-priority-aa.patch` makes Divine Guardian and Focused Celestial
Regeneration proactive during named, multi-mob or high-damage encounters.
Burst of Life is prioritized at 55% tank HP in those encounters, Divine
Arbitration is considered only when healthy allies can support a critical
tank. When Divine Arbitration is unavailable, a ready Aegis of Superior
Divinity (or Harmony of the Soul) is considered at the same emergency HP
threshold and with the same group-health checks, before direct heal spells.
The shield is preferred when both epics are carried. Item activation is
checked through its cooldown/readiness, and failed requests are paced.
Beacon of Life is prioritized for multiple injured members.
A cast already in progress is allowed to finish instead of falling through to
optional actions after a distracted priority heal.

Divine Guardian and Focused Celestial Regeneration check the recipient's
populated buff cache and stacking before casting. They wait for cast completion
and record the result; interrupted or unconfirmed requests wait 30 seconds
before retrying. Needed tank and group heals take priority over these buffs.
The legacy heal queue cannot dispatch a second, unpaced protective-AA rotation.
A long protective cast can yield to a ready tank heal when health drops,
without changing the safeguards for direct and group heal casts.

Divine Intermediation checks spell readiness before queueing and uses the Lua
cast result to clear its pending request. Failed attempts wait 10 seconds;
successful casts respect the observed gem cooldown even if a stale buff cache
requests another refresh. Stacking rejections retain the shared 60-second
backoff. Protection casts recheck group health before starting.

At critical tank HP, ordinary encounters also hold optional casts for a fast
heal recovering within 1.8 seconds. The wait is bounded to 1.8 seconds per
episode so an unusable gem cannot stall the rotation; healing, health recovery
or combat ending resets it. Detailed HP samples include the Actors snapshot
age. Encounter classification is reused within a healing decision, with fresh
checks after protective target acquisition. Wrapped negative cast countdowns
are treated as finished, preserving the near-completion interruption guard.

## Shared group camp coordinates

Death stops owned movement while preserving the camp toggle and anchor. After
same-zone resurrection, camp positioning resumes; an anchor from another zone
never permits return movement or camp melee. Warrior and bard melee pursuit
uses the configured camp radius without an extra pursuit margin. Ranged aggro
and support remain available while waiting for incoming mobs. Battle Leap is
reserved for camp-off use because its landing position bypasses stick control.

`group-camp.patch` and `camp.lua` add an exact, zone-scoped Y/X/Z camp
anchor to all four classes. On a safe idle group, restart the scripts and
broadcast one set of coordinates from any game client:

```text
/dgga /autolua stop
/dgga /lua run automacros
/dgga /autolua campcoords <Y> <X> <Z> [zone ID]
/dgga /autolua campstatus
```

Wait for all clients to finish initialization before setting the coordinates.
The **Set Group Camp Here** GUI button sets the current character's camp
and sends the same coordinates and zone ID to other AutoLua group members.
It enables Return to camp on every character, including the sender, even if
it was off. **Camp off** disables all members' camps. An update during combat
is reflected in the GUI
immediately and initializes a missing monk combat anchor; any movement and
existing monk pull-anchor reset wait until safe.
A combat stick no longer disables
the camp, and the warrior, cleric and bard return with XYZ-aware navigation
when outside their camp radii. Camp anchors are session-scoped except for a
same-zone Reload AutoLua restart. Unchecking **Return to camp** pauses
return movement and monk pulling while retaining the exact group camp
coordinates, including across a same-zone reload. Rechecking resumes the
saved destination rather than setting a new camp at the current position.
**Auto melee** remains independent: the monk continues assisting nearby
encounter mobs even when away from the saved camp. With **Return to camp**
checked, both the monk and its melee target must be inside the configured
camp radius. Crossing that boundary stops owned attack and stick movement. The explicit **Camp off**
button still clears the monk pull anchor; **Set Group Camp Here** sets a new one for everyone.

### Group communication

AutoLua uses MacroQuest's built-in Lua Actors mailbox for inter-client
communication. Each running character serves fixed, read-only state requests
for health, assist/kill targets, defensive readiness, travel and quests.
Replies are structured Lua tables, validated by peer character, server,
spawn ID (where applicable) and freshness; stale or unavailable data falls
back to local information or waits rather than assuming success. The same
mailbox delivers typed, group-scoped camp and travel commands and notices.
No incoming message is evaluated as arbitrary MQ command or TLO text.
All participating characters must run the updated AutoLua; the MacroQuest
launcher must remain running for Actors routing. MQ2GroupInfo's native
Mimic Mode still uses its configured DanNet dialogue commands; leave
MQ2DanNet loaded if using that plugin's mimic control.

### Quests

The Quests section reads the actual EverQuest task journal. It uses the
selected journal quest when available, and a picker when several quests
are active. It displays the current required objective and count.

**Quest Mode** compares the host's selected quest ID, current objective
and progress with fresh read-only Actors snapshots from each group PC
running AutoLua. Matching members show green **READY**; missing quests,
different steps/counts or unavailable data show red **MISSING**. Turning
Quest Mode Off hides the whole party tracker, but keeps the current quest
and mimic control visible.

**Mimic Mode** uses the local MQ2GroupInfo `mimicme` toggle; the character
enabling it is the host. GroupInfo mirrors manually initiated targeting,
hails and dialogue. AutoLua does not generate quest dialogue or select
rewards itself. When the host acquires a new quest, mimic automatically
turns off after fresh snapshots confirm every group PC has that quest.
The selected existing quest can also be used to catch up missing peers.
Mimic can always be turned off manually;
AutoLua also releases its owned mimic mode on graceful shutdown.

### Group travel

The Movement controls have two rows: **Set Group Camp Here**
and **Camp off** (group-wide), then **Travel Mode On** and
**Travel Mode Off**. Click Travel Mode On on whichever character you want
to drive. The group disables new pulls immediately, finishes any ongoing
encounter, clears camp and old movement, and follows the driving character
with persistent MQ2AdvPath `/afollow` rather than brief combat chase.
The leader never follows itself. On zoning, followers wait for the leader
to appear in their zone and resume follow using the new spawn ID.

The cleric dismounts before following and stays off the mount during travel.
The bard stops ordinary songs, including lingering memorized casts, and
waits for the cleric to dismount before requesting learned **Selo's Sonata**,
then **Shauri's Sonorous Clouding** when ready for group invisibility.
While traveling, the bard monitors every living same-zone group character's
invisibility and XTargets via fresh Actors observations. If anyone loses
invisibility, it refreshes Clouding once the group has no XTargets and the
AA is ready. Unknown or stale observations delay the refresh.
Normal rotations are paused during travel to avoid breaking invisibility.
Active travel disables auto-attack and combat stick and temporarily suspends
MQ2Melee. An XTarget or combat cancels travel for the group immediately,
allowing the warrior to acquire the encounter and the group to resume assist. Travel Off restores
the plugin's previous enabled state and resumes normal XTarget combat when
Auto melee is enabled. A monk with return movement off can fight nearby
encounter mobs without setting a new camp; enabled return movement retains
the strict inside-camp combat boundary.
Travel Mode Off stops follow and uses `/makemevisible` on every client,
then restores the prior monk auto-pull preference; no new pulls occur until
camp is set. Set Group Camp Here establishes the destination camp (and also
ends an active travel mode). Travel is session-scoped; stopping/reloading
the script releases its follow. The command equivalents are
`/autolua grouptravelon` and `/autolua grouptraveloff`. Both
`/autolua traveloff` and Travel Mode Off stop travel for every group client,
even when the character issuing the stop has already left travel mode.

The **Kill Last** button (or `/autolua killlast`) sends the selected living
NPC to the lowest kill priority on every group member running AutoLua.
Characters attacking it stop while one group member chooses the next
encounter XTarget; ordinary HP priority applies among the other targets.
The assigned tank owns this choice, followed by a tank class, the assigned
assist, or the lowest living group PC ID when those roles are absent.
Peers wait for that owner's acknowledged target rather than choosing from
their own potentially different XTarget lists. Selection uses native
`Me.XTarget(slot).ID()` values and checks slot roles, living NPC status, and
range. Manual pins require evidence that the NPC is attacking the group.
In-flight damage casts are interrupted; healing casts continue. The deferred mob becomes the
kill target once it is the last one left, including after new adds arrive.
Tank threat control and bard crowd control can still target it without making
it the damage focus. Selecting another mob and pressing Kill Last replaces
the previous override. The override clears on death, despawn, zoning, or
script restart. Existing melee, assist, and camp movement limits still apply.

Critical-heal recovery holds require a positive gem timer within the existing
1.8-second budget. A zero timer with false readiness immediately permits
fallback healing; a stuck positive timer cannot restart the hold each pulse.
If a selected heal becomes unready during activation, another ready direct
heal is tried in the same pass, without retrying duplicate spell choices.
An independent healing-only lock keeps optional upkeep, Yaulp, damage and
resurrection suppressed while the tank or group remains critical, even after
that recovery wait expires. Ready direct or group heals remain available.
The lock clears after health recovers above the configured thresholds.
Two distinct engaged named mobs hold the lock throughout the encounter.
The cleric settings display the current reason.

### Cleric Auto Melee

All four classes use MQ2SpawnMaster's curated watch list when the plugin is
loaded, enabled, and has search entries for the current zone. AutoLua reads
native `SpawnMaster.HasSpawn[id]` so it can classify adds without retargeting
during a heal. A plugin that is missing, disabled, unconfigured for the zone,
or returns unavailable query data falls back to MQ's native `Named` heuristic.
There are no zone-specific names in MQ core or Lua. Health, add-count, aggro
and explicit mez-immunity safeguards remain independent of named status.
The settings window shows whether named checks use SpawnMaster or native fallback.

The bundled [MQ2SpawnMaster.ini](../MQ2SpawnMaster.ini) contains 1,673 named entries
across 140 zones in all 18 expansion guide sites linked by
[EQResource](https://eqresource.com/), checked December 5, 2026: The Serpent's
Spine, House of Thule, Veil of Alaris, Rain of Fear, Call of the Forsaken, The
Darkened Sea, The Broken Mirror, Empires of Kunark, Ring of Scale, The Burning
Lands, Torment of Velious, Claws of Veeshan, Terror of Luclin, Night of Shadows,
Laurion's Song, The Outer Brood, Shattering of Ro, and Favors of Fortune. Each
zone includes its source URL. Expansions without an EQResource guide site are
not invented or inferred. These are the public named-overview lists; add
mission, raid or other dangerous NPCs to the editable list as needed.
`#Name` means an exact, case-sensitive displayed-name match. Zone short names
distinguish old Kael, RoF Kael and ToV Kael.

Merge missing names into an existing installation without replacing settings,
sounds, comments or custom names:

```sh
python3 update_spawnmaster.py --target /path/to/MacroQuest/config/MQ2SpawnMaster.ini --dry-run
python3 update_spawnmaster.py --target /path/to/MacroQuest/config/MQ2SpawnMaster.ini
```

The importer saves a timestamped backup before changing an existing file.
Repeated runs add no duplicates and leave unchanged files untouched. A new
file receives the bundled defaults. Later catalog updates use the same import
command; existing user entries are never removed.

After installing the plugin, load it when safely idle:

```text
/plugin MQ2SpawnMaster load
/spawnmaster on
/spawnmaster load
/spawnmaster list
```

Edit `config/MQ2SpawnMaster.ini` and use `/spawnmaster load`, or use
`/spawnmaster add "#Name"` and `/spawnmaster delete "#Name"` in the zone.
SpawnMaster also shows/highlights watched mobs on the map. This does not
redefine `/mapfilter Named`; use SpawnMaster's highlights for the curated list.
The Linux compatibility patch lets `HasSpawn` query the watch list even when
no watched spawns have entered its historical up list. No core replacement is
needed. Reload AutoLua after loading the plugin to apply the new integration.

Clerics have an **Auto Melee: ON/OFF** button in the compact AutoLua window.
The **Auto melee** setting and `/meleeon` / `/meleeoff` use the same saved
`General/UseMelee` option, which defaults to off.

Healing and survival checks run first. A pass that requests a heal, cure,
resurrection, or other spell skips optional DPS casts. Once the cast finishes
and the healing-only lock clears, the cleric promptly reacquires the shared
NPC, including when a priority heal returns early from the class loop.
This handoff does not move or request a second spell. After the client confirms
the target, safe stationary rear-position swings may resume. During optional damage
casts, falling group or tank HP interrupts the cast for healing. Healing
retargets stop owned attack and stick movement immediately. Stationary
self buffs and damage spells keep autoattack enabled when the selected NPC
remains tank-controlled and safely behind; the client handles spell/swing
timing. Small changes within the rear half or confirmed melee range do not
continually reset swings.
On reaching safe rear melee range, attack is enabled before waiting for owned
stick movement to stop. A 500 ms settling window prevents that residual motion
from being mistaken for manual movement on the next pulse. Optional casts
still wait for movement to end; healing retargets clear the window immediately.

This mode engages only routine trash: at most two nearby encounter NPCs,
no named mobs, the selected mob confirmed to be targeting the tank, and
no known add targeting another party member. The tank must have at least
85% HP and a five-point margin above its configured healing threshold;
basic swings require cleric HP of at least 90% and other living group
members at least the greater of 85% or five points above the group-heal
threshold. Optional casts retain the stricter 95% self / 90% group margins.
Both require mana of at least 35% and cleric aggro below 50%. Custom healing thresholds can make these gates stricter. The
cleric follows the shared kill target, including Kill Last, and waits when
the target owner's snapshot is unavailable.

After a heal, the mode may select a nearby encounter NPC to acquire fresh
target-of-target data. It does not move or attack until tank ownership is
confirmed using the selected target's native HoTT/aggro-holder data, falling
back to its spawn victim cache. Weapon checks use native
`Me.Inventory(mainhand).Damage`. Unresolved target data, health gates, positioning, and other
engagement blockers are recorded as `Cleric melee ...` log entries, paced
per reason, and shown in the cleric settings. These entries include distance,
melee range, headings, movement and stick ownership to diagnose positioning.

The target must already be within 35 units and inside the saved camp when
return-to-camp is enabled. MQ2MoveUtils positions behind it; attacks require
confirmed melee range, line of sight, and a rear arc. Without that plugin,
place the cleric behind the mob yourself. The mode stops its attacks and
movement when healing pressure, aggro, positioning, travel, or another
movement controller makes melee unsafe. It does not navigate after distant mobs
or automatically retreat through the zone. MQ2Melee is suspended while the
mode is on and its previous enabled state is restored on disable or stop.

Auto Melee requires a verified temporary summoned cleric hammer in mainhand.
Grey Dawn and all ordinary weapons block engagement with
`summoned-hammer-required`; swapping away stops owned attack and movement.
Penance item IDs are recognized directly. Other hammer lines require a
matching native create-item effect from a learned hammer spell. The equipped
hammer's family and ranks are checked directly before the idle spellbook scan,
so Hammer of Obliteration II can be recognized during combat. The completed
scan also supplies other learned hammer spells; name alone is insufficient. Until that evidence
is available, melee stays off. Gear is not summoned, swapped, or replaced.
The [supplied player discussion](https://www.redguides.com/community/threads/healing-one-handers.86896/)
describes Hammer of Penance at level 117. The
[base summoned hammer](https://www.raidloot.com/items/124361) has delay 18
and a listed +530 proc-rate modifier for Penance Strike. This supports
prioritizing swing uptime, but does not establish a measured DPS gain for
your character. The mode logs the equipped weapon's name and actual
autoattack state, plus explicit attack/stick requests. Weapon procs are supplemental damage,
not a replacement for direct healing.

Yaulp compares the best learned spell with the owned AA's native
`Spell.Trigger(1)` buff. A newer family or higher spell rank is preferred;
the AA wins when it casts the same best buff. The actual lasting Yaulp buff
is checked, rather than the short-lived Yaulping wrapper, to avoid redundant
AA requests. Selection and its source are logged as `Cleric Yaulp ...`.
If the spell is better, normal spell setup memorizes it unless Bring your own
spells is enabled. [Yaulp effect data](https://www.raidloot.com/spells?name=Yaulp)
documents which family each Yaulping AA rank triggers. After positioning movement,
the client must confirm it has stopped before either Yaulp path casts.
Friendly or unengaged manual XTarget pins do not suppress cleric downtime
buffs or meditation; hostile slots and native combat state still do. Memorized single-target
Contravention-family and stun-nuke spells may be used after
healing, at or above the greater of 50% mana and the configured **Nuke mana**
threshold. No damage spell is automatically memorized for this mode.
The Vow line is not used; see the
[cleric spell effects](https://www.raidloot.com/spells/cleric).

Bard slow failures distinguish an explicit resist from an unobserved buff.
A matching resist releases the old cast/verification wait and gets a bounded
retry (one second initially, increasing to eight seconds on repeated failures).
An unobserved effect gets a 2.5-second retry. Explicit immunity still disables
repeated slow attempts for that tracked NPC; resists never imply immunity.
Existing safe area-slow checks continue to prevent pulling bystanders.

### Buff stacking

Persistent buff casts check the intended recipient's stacking state, including
the actual triggered effects of Unified cleric buffs. An unexpected
`CAST_TAKEHOLD` delays another attempt on that recipient for 60 seconds.
The bard's sustained songs use a short refresh window for expiring buffs;
direct heals, cures and damage remain independent of buff-stack checks.

Persistent group AAs also check native cached buffs for living, in-range group
members without retargeting or waiting for peer replies. Explicit conflicts
defer the optional AA; unknown caches do not block healing. A server take-hold
rejection backs off Cleric recovery AAs and Monk abilities for 60 seconds.
Logs preserve the server message and blocking effect when available.

Monk self-buffs, including Form, Balance/Poise and Technique, and defensive
disciplines check stacking before activation. Activated abilities and their
persistent triggered effects are distinguished from unrelated rejected procs,
so a Fists of Fury proc blocked by Speed Focus does not falsely fail another
requested ability. Such passive proc messages can still occur in the EQ log.
Reload the Cleric and Monk when safely idle after this update; reload the Bard
and Warrior as well to pick up the shared AA guard and cast diagnostics.

## Hard-encounter survival and recovery

The warrior starts major mitigation on named or three-plus hostile encounters
before routine threat actions. Smaller encounters also escalate after two HP
samples at or below 35%, 1-10 seconds apart, or immediately at 15% HP or below.
Healing between samples does not hide repeated damage spikes. Escalation stays
active until no encounter hostiles remain. At 25% HP or below in an escalated
or hard fight, ready Fortitude takes priority over starting sustained mitigation
and may replace a failing active defense. Unavailable abilities still fall
through to the next ready defense. Cleric instant heals and safe Divine
Arbitration are eligible earlier on hard fights, including guarded
preemption of long casts. Bard crowd control and critical group-support
AAs receive priority as packs approach camp. The monk rejects crowded
close-range pull approaches unless a controlled Moving Mountains split is
available, and attempts an emergency feign for three or more
accidental adds away from camp, and will not resume camp combat while its
group tank is dead. Endurance recovery sits below the configured threshold
even when no camp is set, and incidental aura maintenance cannot delay rest.

**Wait for named-pull defensive
AAs** uses fresh, identity-checked Actors observations to hold a named
pull until the warrior's sustained defense, at least one cleric emergency
heal, and at least one bard group-support AA are ready for present classes.
`/autolua namedstatus` reports each class's readiness. Ordinary pulls
remain eligible; named NPCs are not excluded. A monk feigned after a tank
death also waits for the resurrected tank to regain health and endurance.
The monk also requests revival of its own dead mercenary during safe
downtime; it waits for the group mercenary to return before pulling.

Long defensive cooldowns (Last Stand, Fortitude, Dichotomic Shield,
Brace for Impact, Warlord's Tenacity and Imperator's Command) are reserved
for named NPCs or at least three distinct living hostile NPCs within
100 units. Nearby neutral spawns and duplicate extended-target slots do
not count. Routine AC defense, absorption, shield reactions and short
emergency Flash of Anger remain available on ordinary encounters.
AC defense activation allows 2.5 seconds for client confirmation before
counting a failure toward rank fallback. Ready Fortitude can preempt that
confirmation wait at 25% HP or below on a hard or health-escalated fight.

The tank can engage a validated
living encounter beyond the legacy 60-unit gate when it is visible and
within the current zone's camp radius (with a separate acquisition cap of
100 units). This preserves the hostile scan cap and avoids standing idle
when a larger camp radius is explicitly configured.

Before starting melee, the warrior
may draw a confirmed living extended target toward camp with a learned
Warlord's Grasp or Grappling Strike AA, or use single-target hate (Blast
of Anger, learned Roar/Shout discipline, Ageless Enmity). It checks actual
ability range, line of sight and readiness.
Forced-movement pickup requires more than 30 units and more than the native
melee range; nearby lost aggro still permits single-target hate abilities.
The native spawn scan covering
45 units around both the tank and target defers distant pickup if three
or more NPCs are present or the local encounter already has three mobs.
Normal melee taunt still works. Area hate abilities are eligible only
when at least two NPCs within 60 units of either center are already on
XTarget and there are no untracked NPCs in those areas.

The warrior's combat stick does not use `moveback`, so close mobs do not
continually push him backward. With return-to-camp enabled in the same zone,
drifting beyond the smaller of 40 units and the configured camp radius
starts combat recovery, using the same 3D distance as the pursuit boundary.
He stops stick,
faces the published kill target, and uses forward/back/strafe movement toward
the camp anchor until within 5 units. Add-taunt detours wait during recovery;
urgent defensive abilities remain available. Recovery releases its movement
key on arrival, lost encounter, camp off, travel, or script stop. Direct combat
recovery requires the same floor; it does not navigate around obstacles.
The allowed height difference is 10 Z units, growing with distance on sloped
ground to at most 30. Five seconds without progress releases movement and delays
the next attempt, so verify the route is clear in game.

The warrior selects the lowest-HP NPC already in the encounter. Equal HP
keeps the current focus, with spawn ID as the final tie-break. Named status
does not override a mob closer to death. A living NPC at 0% remains eligible.
The warrior publishes this kill target through Actors separately from its
actual target. During an add-taunt detour it stops attack and stick, grabs
aggro, and returns to the kill target; the group's focus does not follow the
temporary target change.
The monk and bard follow the validated tank focus instead of splitting
damage. If the published target fails the monk's camp, line-of-sight or
engagement checks, he waits rather than attacking a different mob. Without
a published target, normal Main Assist and lowest-HP encounter fallback apply.
Attack and stick are stopped before off-target threat checks;
area damage disciplines are not used to break mezzed adds. The bard
replaces the area-mez gem with its highest learned single-target lullaby,
keeps the kill target slowed, mezzes eligible unengaged adds, and slows
immune or otherwise unmezzable targets. Control is tracked per NPC and targeted
songs stop before switching back to the main kill target.
When two named encounter NPCs have explicitly reported mez immunity, the
bard shows and logs an emergency warning. Optional clickies, speed upkeep,
secondary songs and burns pause; control, defense and core group songs remain
active. The warning clears when fewer than two such NPCs remain engaged.

## Automatic Fellowship of Honor campfire

Every local or group camp-setting action also queues a campfire check.
If the character has an existing fellowship campfire (even in another
zone), it is retained. Otherwise, creation requires at least three living
party PCs, including the creator, who belong to the same fellowship and
are within 50 units of the creator. The creator must be within 20 units of
the camp anchor. Mercenaries, other-zone and non-party fellowship members
do not count. The exact **Fellowship of Honor** kit is selected by name,
not list position; the create button is clicked once only after the live
selection and eligibility are checked again. The request does not destroy
a campsite. Group clients stagger their attempts, stop when any existing
fire is observed, and leave combat/recovery active while the monk waits
to start another pull. Requests expire and are canceled on camp-off or
zoning.

## Party wipe prevention and recovery

After the 2026-11-26 20:16-20:18 encounter, the following policy changes
address an accidental multi-pull, the monk remaining feigned while the
tank fought four mobs, no recorded add-mez attempts, a tank reaching 2%
HP under Last Stand, and the same tank being rezzed back into combat
with zero endurance:

- Monk checks the crowd around the ranged target as well as its own
  approach, rejoins a pack already held in camp, and keeps doing DPS
  until the tank goes down.
- Bard verifies the exact learned and memorized mez rank; the AA has
  its own range and level capability. Eligible add mez takes priority
  over slowing other mobs and may interrupt a long ordinary song in a
  three-plus encounter. Log why a particular add cannot be mezzed.
- Warrior taunts adds whose actual victim indicates lost hate even if
  the meter is stale, without holding off for the kill target's pickup
  timer. On a hard fight at 25% HP or less, allow Fortitude to supersede
  a failing sustained disc; keep ordinary-fight cooldown preservation.
- Cleric uses emergency AAs sooner and independently on hard fights,
  holds optional casts briefly for soon-ready direct heals, and defers
  automatic resurrection until group combat clears.

The offline suite simulates the observed failure paths, including four
hostiles persisting after an FD. It does not claim that a future live
encounter is guaranteed survivable.

## Warrior Field Protector refresh

Field Protector is recast only
when missing from both normal buffs and songs and the selected discipline
is ready. Both the learned rank and its base name are checked; a visible
buff is protected even if its timer reads zero or cannot be read.
If a cast never produces an observable buff, retry after 30 seconds
rather than spamming the ability. If it was observed and disappears, a
new cast may occur as soon as the discipline is ready (with a two-second
client update guard).

MQ2Melee also has an independent `fieldarm` scheduler for combat. Set the
following in the warrior's character INI (for example,
`config/SERVER_CHARACTER.ini`), using the base name of the learned Field
discipline. The condition only permits casting when the short buff is
absent; MQ2Melee already checks discipline readiness and endurance.

```ini
[MQ2Melee]
fieldarm=20
fieldarmif=${If[!${Me.Song[Field Protector].ID},1,0]}
```

Use `/melee reload` to load the INI. AutoLua reads the loaded condition
and leaves the guarded combat scheduler enabled, while maintaining the
buff during safe downtime. If an enabled scheduler lacks the expected
condition, AutoLua suppresses only that option at runtime and restores
its previous value on normal script shutdown. It does not save changes
to the plugin INI or disable unrelated abilities.

Run the offline suite, reload MQ2Melee, and restart AutoLua on the
warrior while idle after changing these settings.

## Bard spellbook-driven multi-target control

The bard now catalogs exact learned ranks using `Me.Book[spell]` for
single-target mez, single-target slow, point-blank area slow, and
area mez. It reads the actual mez effect's level cap and slow potency
from spell data, verifies the memorized gem, and logs the learned
catalog. At level changes and every 60 seconds during safe downtime,
the catalog is checked again; newly learned upgrades replace the
macro-owned gem, not unrelated spells. Bring Your Own Spells is
respected. Single-target mez prefers the highest learned cap;
single-target slow prefers strength and area slow follows the newest
learned spell line.

The reference level-108 bard spellbook confirmed:

- Slumber of Silisia Rk. II: book slot 335, cap 108, not gemmed
  (the original Lullaby of Silisia in gem 7 caps at 105).
- Dirge of the Sleepwalker XV: AA 3701, independent cap 108.
- Requiem of Time: gem 9, 12-second recast, slow 55%.
- Protan's Melodic Binding: gem 10, point-blank radius 30.
- Wave of Torpor Rk. II: learned, cap 108, not gemmed.

The kill target is never intentionally slept. Mezzing adds uses the
ready fast AA or highest learned reliable single-target song. Mez
refresh starts six seconds before expiration, and an awakened-mob
event clears that mob's cached mez timer. Explicit immunity is
attributed to the last attempted target rather than whichever NPC
is currently selected. Unconfirmed casts retry rather than marking
transient resists permanently immune. The scan includes NPCs with a
confirmed party victim even when absent from the bard's own XTarget,
but excludes player pets, encounter-locked NPCs and unrelated mobs.

When three or more confirmed, awake encounter NPCs are within the
actual area-slow radius, and at least two lack slow, use the learned
area slow if none can be safely mezzed. A neutral NPC, a sleeping
add, or uncertain animation blocks the area cast. Each intended
recipient's slow buff is verified separately. Area mez is cataloged
but not cast indiscriminately because it can sleep the group's kill
target. This preserves focused melee and avoids pulling bystanders.

Reference: [RG Mercs Live bard config](https://github.com/DerpleDude/rgmercs/blob/a4b1ffc3f97a9c13a97510e4693b4d6ca6501b40/class_configs/Live/brd_class_config.lua)
and [mez tracker](https://github.com/DerpleDude/rgmercs/blob/a4b1ffc3f97a9c13a97510e4693b4d6ca6501b40/modules/mez.lua).
The offline tests validate spellbook upgrades, per-target control,
group-victim discovery, safe area coverage and buff confirmation.

## Bard Dichotomic Psalm endurance gate

During ordinary combat, cast the periodic group burst
only when a living, present monk or warrior is below 80% endurance and
the bard is above 50% endurance. A named or three-plus nearby NPC
encounter overrides those percentage gates, but the bard must still
have enough endurance to pay the actual spell cost. Core song deadlines,
spell readiness, the one-minute cooldown and no downtime burst remain
unchanged. The log identifies the triggering melee class or encounter.

Run the offline Lua tests and restart the bard's AutoLua while idle.

## Level 130 learned ability progression

The four class macros use verified spell names and required levels from
the installed client spell database. The reference [spell inventory](../spell_inventory.tsv)
contains 4,677 class spell records through level 130, including ranks and
trigger/mercenary records. Those records are an inventory, not an instruction
to cast every spell. The curated [role families](../automacros/ability_catalog_data.lua)
are cross-checked against the client and the RG Mercs Live class configs.
Unused role families remain catalog-only; situational, pet, charm,
area damage and indiscriminate mez spells are not automatically enabled.

- Warrior: upgraded mitigation, AC/Field buff, hate, shield, aura and
  endurance lines. The exact selected sustained-defense rank is published
  for the monk's named-pull readiness gate.
- Cleric: remedy, clutch, emergency, group, renewal, ward, HP, symbol, Vie,
  Shining, aura and other existing heal/buff lines. Complementary heal
  slots use distinct spells rather than different ranks of the same spell.
  The temporary buff gem and enabled Promised/Divine slots are protected.
- Bard: core songs, aura, crescendo, Psalm, mez and slow progressions.
  The newer Psalm retains the endurance/hard-encounter gate.
- Monk: learned disciplines, including max-era fists, synergy, phantom
  pet, sting, defensive reflexes and Counterforce. New offensive cooldowns
  remain restricted to the existing hard-fight/burn policies.

The caster/bard selections query exact `Me.Book[spell]` entries, and
warrior/monk use learned `Me.CombatAbility` disciplines. At a level change
or every 60 seconds of safe downtime, all four classes reconsider their selected ranks. A spell
upgrade replaces its own memorized gem only after successful memorization.
Bring Your Own Spells is respected, and an unlearned slot never causes a
cast attempt. The asynchronous incremental inventory scan avoids delaying
startup and pauses during combat. It catalogs learned book entries,
disciplines, class skill unlocks and caps, and owned AA ranks/maximum
ranks. The complete learned snapshot is written alongside the character's
AutoLua log as `auto_LUA_<character>_abilities.tsv`.

Reload all four AutoLua scripts when safe; the new warrior and monk
named-readiness query must use the same version. No game-client rebuild is
needed.

To verify the generated inventory and curated entries against the local
client files, run from the repository root:

```bash
python generate_inventory.py /path/to/spells_us.txt /path/to/dbstr_us.txt --check
```

Omit `--check` to regenerate the reference inventory and AA candidate
dictionary. Expansion changes to active role families still require
review of the client spell effects and the class rotation.

### Live spellbook audit

The live Lua directory links the tracked `autolua_spell_audit.lua`.
Run `/lua run autolua_spell_audit.lua`
on each character after scribing spells. This is read-only: it uses the
same role selectors and monk discipline discovery without sending combat
or memorization commands. The report at
`Logs/automacros/spell_audit_<character>.tsv` records the live level,
script status, actual learned book/discipline slots, memorized gems and
the preferred learned role ranks. Compare the report with the running
macro's selection and cast logs. Reload a macro only while safe if its
loaded source predates a catalog correction.

## Failed feign and resurrection recovery

The Nov 27 04:28 death showed a confirmed Feign Death pose without an
actual hate reset. After the monk took approximately 202,000 damage in
four seconds, the old macro misclassified the death animation as feign
recovery. The five-minute bind timer expired while the group was still
fighting.

- The monk now cancels its camp/pull state on death even before Hovering
  is set. A feigned monk losing HP under retained hate tries the alternate
  escape, or uses self-protection and retreats toward the group if neither
  escape is ready. An accidental pack is quarantined for 30 seconds after
  the unsafe pull so it cannot be immediately reacquired.
- The cleric prioritizes a hurt, in-range monk even before the cleric has
  an XTarget. It uses the learned Burst of Life or a ready direct heal.
  The tank and more critically injured living allies retain priority.
- Automatic resurrection remains deferred during dangerous combat.
  In a confirmed ordinary one- or two-mob encounter with a healthy tank
  holding every observed hostile, the learned resurrection AA can rez
  a fallen non-tank. It uses the AA's actual range, verifies line of sight
  and activation, and never combat-rezzes a tank or rezzes into a named or
  three-plus pack. Out of combat, an AA cooldown no longer blocks the
  96% epic/spell fallback.
- All AutoLua classes ensure MQ2Rez acceptance is enabled at startup;
  the character's existing minimum resurrection percentage and
  release-to-bind setting are preserved.

The patch cannot guarantee a rez before the bind timer if the corpse
is out of range or the living party remains critically threatened. The
existing five-minute server respawn timer is not altered.

## Monk AutoLua

**Only pull mobs in line of sight** (`PullLOSOnly`, default off) filters new
pull candidates using the monk's current line of sight. Enabled, hidden or
unknown-LOS mobs are skipped, and losing LOS during an approach cancels that
pull. The checkbox saves per character and does not change camp combat or
assisting. Disabled, the monk retains its bounded approach to blocked targets.


The new native Lua class module is selected automatically on a monk by
`/lua run automacros`. It does not require a legacy `auto_MNK.mac`.

1. Move the monk to the desired camp with the group and click
   **Set Group Camp Here** (or use `/autolua groupcamphere`).
2. On the monk's GUI, optionally add NPC names or name fragments to the
   **Excluded NPC names** list and adjust the pull radius (default 350
   units) and camp radius (default 30 units). Use **Remove** beside a name
   to allow it again. Entries are literal, case-insensitive substring
   matches, saved per character and applied immediately. An empty list
   excludes no NPCs by name.
3. Enable **Auto pull**, or run `/autolua pullon`.

Auto pull is off on the first run and requires a freshly anchored camp
on a normal script start or zone change. Same-zone Reload AutoLua retains
the existing camp. A loaded MQ2Nav zone mesh is required.
The monk enumerates loaded NPCs through the native MQ Lua spawn API.
Horizontal camp radius and vertical radius (default 90) are independent.
Living, targetable non-pet NPCs are filtered for special service classes,
encounter locks, trap NPCs and optional literal name exclusions. The exclusion
applies only to new pulls; hostile mobs at camp remain valid combat targets. Unknown or
partial NPC HP does not disqualify a living pull candidate. Targets
that need an approach must have an MQ2Nav path no longer than the remaining
outbound travel budget, with an additional absolute path cap of 1000 units.
A visible mob that can be tagged immediately does not require a path to its
location.

Pull Radius is limited to **50-1000 units**; oversized saved values are reduced
to 1000 on load. NPC selection remains inside that horizontal radius from camp.
Each new pull trip has a **total outbound movement budget of radius plus 50**:
a radius of 250 allows 300 movement units; 500 allows 550. All observed 3D
movement counts, including zigzags, sideways LOS steps, elevation changes and
backtracking. Switching targets or reacquiring a pull does not reset the budget.
Returning home and fighting at camp do not consume it. The monk stops the
outward route and starts returning in the same pulse when the budget is
exhausted, even if it remains close to camp in a straight line. A secondary
camp-distance boundary also prevents travel past radius plus 50. Sideways
routes must fit both the remaining movement budget and that boundary.
Selection chooses the nearest eligible NPC by distance from the puller.
LOS breaks equal-distance ties; it never overrides a closer mob. If the nearest
mob is visible and within 300 units (or the AA's range if shorter), the monk
stops and tags it. Otherwise he approaches it. Path length only validates
reachability. Each second during approach, he rescans and may switch to a
closer eligible mob. He never switches to a farther visible mob.
The minimum pull distance setting and GUI control have been removed. Existing
saved entries are ignored; close mobs are not excluded by a distance floor.
Crowd, exclusion, cooldown and readiness checks still apply.

The monk uses **Distant Strike** and waits for its cooldown instead of
falling back to short-range Throw Stone. Pull range is capped at 300 units
and never exceeds the client-reported AA range. The monk targets the mob
while approaching and, because Distant Strike is instant, tags on the move
as soon as it is in range with clear LOS.

During approach, tag confirmation, or reacquisition, the first populated
XTarget triggers a return to camp before ability observation, survival
selection, or further tagging. The monk interrupts an in-progress cast,
releases owned attack/stick and outward navigation, and requests navigation
to the saved camp in that same pulse. It does not wait for the pull AA's
cooldown/cast confirmation or for spawn metadata to catch up with XTarget.
An already active feign recovery is retained; normal emergency protections
continue on subsequent return pulses. Navigation still requires a usable
zone mesh and a path to camp.

If **Ball of Fluffy Cotton** is carried, the monk applies **Nimbus of the
Cloudwalker** before leaving camp to pull, provided it has no active levitation
effect and the spell can stack. Existing levitation from any source suppresses
the click. The item is optional: a missing item or conflicting buff does not
block pulling. When the item is present and the buff can stack, the monk waits
for readiness and confirms the actual levitation effect before pulling; an
item cooldown alone does not confirm success. Failed casts are logged and
retried after ten seconds. The click never interrupts combat or movement.
Gracefully reload the monk when safely idle after updating.

Pull selection and approach follow the rgmercs model. Candidates are ordered
by MQ2Nav path length, not straight-line distance, so a mob that is close
through a wall no longer beats one that is a short walk away; a mob that can
be tagged from where the monk stands counts by its straight distance. The
approach uses MQ2Nav's own stop (`distance=<90% of tag range>
lineofsight=on`), so navigation halts at the first point in range with a
clear line to the mob; AutoLua also checks real LOS on each pulse and stops
to tag as soon as it opens. If the mob cannot be tagged where navigation
stopped, one more leg closes to half the tag range, again with
`lineofsight=off`, and no further. During approach, nearby NPCs also act as
route obstacles, including mobs excluded from pull selection. If the route
would close inside a fixed 50-unit safety distance, or the hidden target
reaches that distance, the
monk stops the direct approach and tries a short sideways step with an
outward component to preserve distance. Both sides are checked against NPC
positions and mesh path length; indirect paths are rejected. At most two
sideways legs are allowed per target. The monk tags as soon as LOS opens,
or skips the target when no safe side route remains. Crowd, path-failure
and stalled-movement checks still apply. The closest-approach setting has
been removed; old `PullBlockedStandoff` INI entries are ignored.
It resolves the actual AA ID, confirms its target and ability activation
using Distant Strike's own casting/cooldown state, and retries from the same safe position until
actual extended-target aggro is confirmed (internal safety limit: 5 seconds).
Unrelated self-protection casts cannot confirm the tag. Confirmation may
complete immediately, but warnings and retries wait at least one second
(or three times the client ping, if longer) for the client state update.
Successful confirmations log elapsed milliseconds. Periodic ability scans
report their full learned-ability summary only when its contents change.
The activation-timeout setting and GUI control have been removed; old INI
entries are ignored. During approach, a closer mob previously rejected for
blocked LOS becomes eligible immediately when it is visible and in AA range.
Crowding and other rejection cooldowns remain enforced. Rejections log the
spawn ID and reason before choosing a replacement.
Unconfirmed activation never causes a closer approach. Combat state and
the current hate meter alone do not initiate camp return.
Confirmed activation gets a three-second aggro grace period before a
retry. If the last XTarget disappears during the return,
stop owned navigation immediately and hold position to reacquire the
same NPC. For confirmed Chokidai Fade, wait until the effect clears
before retagging. Resume the camp return only after an extended target
reappears; if the group is already fighting, return to assist instead.
Reacquisition permits at most two follow-up attempts before a safety
abort, and never bypasses health, group readiness, or crowded-pull
checks. When already at camp, an incoming NPC that disappears from
extended targets gets a travel-time allowance of 40–60 seconds;
observed progress toward camp extends that wait. Nearby pull candidates
are briefly deferred after an unresolved arrival to avoid re-aggroing
the same pack. AutoLua
disables MQ2Melee throughout the entire monk session, including in camp,
during combat, when pulling is off, and when zoning. On a graceful
AutoLua stop, it restores the plugin's original enabled state without
saving changes to MQ2Melee's configuration. A manual feign or invisibility
pauses navigation and retains the return state until the monk is standing
and visible again.

**Emergency feign death** is enabled by default. Once camp combat is
underway, the monk remains fighting the shared kill target while the
group tank is alive, including when the monk gains top hate. Silent
Strikes and self-protection remain available. If the group tank goes
down, the monk prefers learned Imitate Death and falls back to the Feign
Death skill. Attack and stick stop before the request; AutoLua confirms
the actual feigned state and waits for the tank and monk to recover
before standing, removing the AA's temporary invisibility if needed.
At camp, learned **Moving Mountains** brings the confirmed incoming
XTarget closer when it is outside melee reach but within the AA's actual
range and line of sight. The monk waits for target confirmation and
ability activation, does not use it on mezzed or crowded targets, and
does not interrupt an existing separate camp fight. Ordinary movement
and arrival waiting remain the fallback when the AA is unavailable.
The monk holds attack only for the initial handoff before the tank
engages. An accidental pack aborted outside camp can be rejoined when
the tank takes it over in camp, using the shared focus or local victim
evidence even if the monk still has extended targets.
A failed pickup is retried once. NPC types the game reports as immune to
pull spells are skipped for the rest of the session.

In melee, when the game rejects swings as too far away (large NPCs such as
mammoths), the monk sticks progressively closer and remembers the working
distance for that NPC type for the session.

On pulls and returns, instant Mend, Purify Body and usable self-only
defensives may protect the monk without stopping navigation. Mend can also
activate while the monk is down from an automated feign; no stand is
required. Once all hate and extended targets have cleared, an emergency
pull feign can return to camp for healing even below 60% HP. It does not
re-feign solely because its health is still low on that safe return.
Critical
health (default 50%, configurable) triggers an emergency feign on an
uncontrolled pull or when solo; a stalled return under attack can
trigger one earlier at 65% HP. Before tagging, check for three or more
NPCs within 45 units of the intended target, even at Distant Strike
range. Ordinary ranged tags still skip a crowded cluster. If both
**Moving Mountains** and **Imitate Death** are learned, ready and instant,
the monk can instead attempt a controlled split from a visible position
already within Moving Mountains range and at least 60 units from the target.
It prefers an isolated ordinary pull whenever one is available. It does not
walk into a distant pack to set up this split, and both **Monk combat and
recovery abilities** and **Emergency feign death** must be enabled.

For a split, the monk stops, confirms the selected target, then requests
Moving Mountains. It waits until that same NPC appears on XTarget and has
actually moved at least 3 units toward the monk's starting position before
requesting Imitate Death. Neither a cooldown change, XTarget alone, nor
movement alone triggers the fade. This intentional split wait is limited to
three seconds; missing confirmation, unrelated aggro, immunity or unsafe
health aborts toward camp. Ordinary pull XTargets still trigger immediate
retreat. The original movement budget remains enforced during this wait.
After requesting Imitate Death, it confirms the actual feign pose and stays
down until XTarget and hate clear.
Before standing, it also requires the same NPC to have moved at least 50 units
from its original position, to remain within 60 units with LOS, and to be the
only NPC within 45 horizontal / 25 vertical units of its new position. It
stands, removes only the invisibility owned by its Imitate Death, and uses
Distant Strike on that separated NPC. Normal immediate XTarget retreat then
applies. The original trip's movement budget and safety checks remain active.

Each target has a 60-second split retry cooldown. Missing separation after
ten seconds, known pull immunity, low health, or disabled pulling cancels the
retag and uses normal safe feign recovery. Damage while feigned invokes the
existing emergency escape logic. An unconfirmed Imitate Death never counts as
a successful split. After an emergency abort, return to the saved camp when
safe. Stalled navigation is replanned when the monk is not rooted or stunned.

At camp, the monk scans all occupied extended-target slots for living
NPCs. It follows the eligible tank/group assist focus; without one, it
prioritizes named NPCs before ordinary adds and holds a damaged target
within that tier. It confirms the target, closes to melee range
with stick when needed, and only then enables attack. When both monk and target
are within the saved camp's combat boundary, melee does not require spell line
of sight; the configured assist HP threshold still applies. Pull tags and ranged
abilities retain their LOS checks. Other mobs already in camp can be fought immediately,
even while the pulled mob is still on its way. After a target dies, AutoLua
releases its attack and stick before engaging the next NPC.

With **Monk combat and recovery abilities** enabled (default), AutoLua
enumerates learned combat abilities at startup and chooses the highest
learned line and rank. It refreshes its ability list during downtime
after a level change or every five minutes. It uses trained melee
skills (Flying Kick, Tiger Claw and applicable alternatives), the
Synergy, Fists, Phantom, Fang, Curse and Shuriken discipline lines,
combat buff AAs and disciplines, Mend, Purify Body when needed,
endurance recovery and the monk aura. Defensive discs are prioritized
when health is low. Major damage discs and burn AAs are used against
named targets or when at least three live encounter NPCs are inside
the configured camp radius plus a 20-unit combat margin. The margin
lets the monk assist the tank when NPCs stop just outside camp but does
not change pull or return-to-camp distances. When a living nearby tank has
intercepted a damaged extended target, a bounded 50-unit margin permits
joining that fight only when the NPC is within 35 units of the tank.
Repeated expensive Fists, Phantom, Fang, Heel and Storm disciplines are
reserved for named targets or at least two live NPCs in camp. Heel of Zagali
(or the highest learned Heel-line discipline) takes priority over Eye of the
Storm when both are usable. Eye is a fallback when Heel is unavailable;
neither overwrites an active discipline. On ordinary
single targets, Synergy and Curse are used at most once per target,
and cheaper damage disciplines maintain a five-percentage-point
reserve above the pull endurance minimum. Free melee skills remain active.
Drunken Monkey Style is refreshed on normal targets only when endurance
is at least fifteen percentage points above the pull minimum. Ordinary
fights, elapsed fight time and extended targets outside camp do not
trigger major burns.
Monk disciplines use the native `/disc Spell Name` path with unquoted learned
spell names instead of the
`/doability` combat-window visibility filter; activated skills still use
`/doability`. Long burns get at least 2.5 seconds for confirmation and a
12-second backoff if activation is not observed. A matching game message
(`You activate ...`) confirms the request even when native active-disc or
readiness data is missing. Its known duration protects the active discipline
slot until expiry or the game's discipline-end message. The confirmation
source, client rejection text, active discipline, readiness, endurance, and
elapsed time are logged; missing confirmation alone does not establish failure.

Long-duration active discs are not overwritten. Offensive abilities require a
valid target and range; readiness, health and endurance reserves are checked. Requests are
confirmed from client activation, active discipline, cooldown, buff or cast
state; unobserved requests back off.
The log records the resolved ability list, unclassified learned
disciplines, requests and activation results; the GUI displays the last
confirmed ability. Automatic FD is limited to uncontrolled pulls, tank
loss and solo emergency survival. No forced target movement, area damage, veteran AA or
equipment clicky rotation is enabled.

Auto-pulls also hold whenever a non-party PC is within 1,000 units of
the monk. The native spawn filter excludes the monk and current party
members. If another player enters range during an outbound pull, the monk
returns to camp without starting another tag. Ongoing camp combat and
recovery continue; pulling resumes when the area is clear.

The next pull waits for combat to finish and for monk/group health
(default 80%), monk endurance (50%), healer mana (50%) and tank endurance
(30%, when available for warrior, paladin or shadow knight). During safe
downtime the monk uses available endurance recovery, respects the
learned recovery discipline's activation cap (Breather Rk. III: 29%),
and sits until its configured health/endurance requirements are met.
It also recovers endurance while safely waiting at camp for an incoming mob.
The GUI status displays recovery progress; the monk stands for incoming
combat or when ready to resume pulling.
If the group starts fighting or falls below readiness during approach,
the monk returns to camp. Failed/unreachable targets are skipped for
30 seconds. This is single-pull automation; it does not implement
automatic feign-death splitting or coordinated raid burn rotations.

Commands:

- `/autolua pullon` and `/autolua pulloff` enable/disable new pulls.
- `/autolua pullradius 200` sets a radius from 50 to 1000 units.
- `/autolua pullstatus` displays the current state.
- `/autolua camphere` re-anchors camp and `/autolua campoff` clears it.
- `/autolua meleeoff` disables basic auto melee without enabling MQ2Melee.
- `/autolua backoff` stops pulling and auto melee; MQ2Melee remains off.
- `/autolua stop` stops the script, releases its owned attack, stick
  and navigation, and restores MQ2Melee's previous enabled state.
  The GUI Stop AutoLua button does the same. Reload AutoLua performs
  the same cleanup before restarting. Use graceful stop rather than
  forcibly terminating the Lua process to ensure cleanup.

The offline suite exercises the pull cycle, 3D camp coordinates, group
readiness, native spawn enumeration, path ranking, AA activation and
retry, rescan, trap rejection, early navigation arrival, aggro dump and emergency feign recovery, plugin suspension/restoration, multi-target
camp combat, learned-rank selection, capped endurance recovery, sit/resume, burn coordination, mob-arrival wait, GUI persistence, timeout, cancellation,
and zone invalidation. Existing character INI settings are preserved
when upgrading. A legacy `PullExcludeName` value is migrated once to the
new `PullExcludeNames` list; the old `PullName` inclusion and `PullMaxPath`
settings are ignored. Live pathing and ability activation still need
verification in the current zone.

The scan/path-ranking and action-confirmation design is informed by the
open-source [RG Mercs pull module](https://github.com/DerpleDude/rgmercs/blob/a4b1ffc3f97a9c13a97510e4693b4d6ca6501b40/modules/pull.lua)
and [casting utilities](https://github.com/DerpleDude/rgmercs/blob/a4b1ffc3f97a9c13a97510e4693b4d6ca6501b40/utils/casting.lua);
AutoLua implements its own camp-specific state machine.

## Optional standalone MQ2Melee generator

AutoLua does not require a character MQ2Melee profile. Monk, bard and warrior
combat policies live in Lua; the monk disables MQ2Melee while AutoLua owns it.
Personal client INIs and generated exports should remain outside this repo.

For play without AutoLua, `configure_monk_melee.py` can generate a standalone
monk profile from that character's learned-ability log.
Native skills and Mend are enabled. Conditional combat and downtime rules
handle the remaining abilities without the duplicate native discipline
schedulers. Heavy damage is reserved for named or multiple nearby hostile
NPCs; long burns require a named or three-plus nearby XTarget haters.
Ordinary combat reserves 55% endurance after an ability's actual cost.
Emergency defensive cooldowns, detrimental-effect cures, aggro reduction,
tank-aware feign, aura maintenance and idle endurance recovery are gated
independently. Obsolete ranks, pulling lulls, area damage and indiscriminate
crowd control remain manual. Automatic standing after feign is disabled.
Custom sticking follows the target at its maximum melee range, capped at
30 units, and starts from within 75 units.

The profile does not change the existing rule that the monk AutoLua
disables MQ2Melee while it owns the character. For standalone MQ2Melee,
stop AutoLua while safe and use `/melee load` on the monk to reload its client INI.
To refresh the profile from a newer learned ability inventory, run from
the repository root:

```bash
python configure_monk_melee.py \
  /path/to/MacroQuest/Logs/automacros/auto_LUA_CHARACTER.log \
  --profile /tmp/monk-mq2melee.ini \
  --install /path/to/MacroQuest/config/SERVER_CHARACTER.ini
python test_monk_melee.py
```

Installation backs up the character's original INI and changes only its
MQ2Melee section. No game commands are issued by the generator.

## Shared manual cleric loadout

At level 101 and above, automatic setup uses fixed combat gems: 1 Ward,
2 primary Remedy, 3 previous Remedy, 4 Undying Life/Blessing progression,
5 complementary emergency heal, 6 Word group heal, 7 Syllable group heal,
8 Renewal, 9 Intervention, and 10 Yaulp when its AA is unavailable and
space permits. Each slot uses the newest learned spell in its family, falling
back to older versions when newer spells are not learned. The second Remedy
uses the next distinct learned Remedy, not another rank of the first. Native
`/cast N` hotkeys stay stable. Lower levels retain
compact setup. Reserved Divine/Promised and temporary buff gems take priority.

For the saved level-109 reference inventory, gems 1-9 are Ward of Assurance,
Merciful Remedy, Spiritual Remedy Rk. II, Undying Life, Sixteenth Serenity,
Word of Greater Reformation Rk. II, Syllable of Mending, Fervid Renewal
Rk. II, and Merciful Intervention. Check the actual gems after setup.

Use `/autolua stop` before manual healing and `/lua run automacros` to
resume automatic healing when idle. Native heal socials need only `/cast N`;
they also work without MQ. Bring your own spells preserves a manually
memorized lineup on restart; leave it off for automatic fixed-gem setup.
Divine/Promised setup and temporary buffing still use their reserved gems.

### Automatic cleric self-preservation

The class loop checks critical self-preservation before routine tank/puller
healing. At 45% HP or below in combat, it tries Sanctuary, then Veturika's
Perseverance. Armor of Experience requires 30% HP or below and a reported
nearby NPC targeting the cleric; Divine Retribution also requires that melee
pressure. Divine Peace is a last fallback with high aggro/pressure and at
least 8% mana. These paths never deliberately interrupt or retarget a cast.

After priority tank/puller heals, sustained support can use Celestial
Regeneration, current Spire of the Vicar (1470), and Exquisite Benediction
when the cleric is at 70% HP or below or at least two group members are at
75% or below. It yields to a tank needing healing or any group member at
45% or below. The established harder-fight AA routine also uses the corrected
Spire and paced group regeneration. Veturika retains its mana-recovery use.

All these activations require a ready, stacking-compatible, zero-cast-time
learned ability. One attempt per 1.5 seconds; unconfirmed/rejected abilities
back off for 15 seconds across self, group, mana and aggro paths. Failed
self-saves release normal healing immediately. There is no automatic
invulnerability, glyph spending, or new cure behavior. No hotkey/config
change is required; gracefully reload only the cleric when safely idle.

### Standalone manual healing aliases

`cleric-heal-aliases.cfg` provides direct MQ aliases with no running AutoLua,
Lua script, macro, or MQ2Cast dependency. Put the file in MQ's config directory
and run `/loadcfg cleric-heal-aliases` on the cleric. MQ saves the aliases.
Use a one-line EQ social for each command:

- `/qheal`: gem 2, then 3, then 8 (Remedies, then Renewal).
- `/eheal`: Burst of Life, then gem 4, then 5 (emergency spells).
- `/arbheal`: Divine Arbitration, then Aegis of Superior Divinity
  (cleric epic 2.0 shield); no spell fallback.
- `/gheal`: Beacon of Life, then gem 7, then 6 (Syllable, then Word).
- `/selfheal`: below 90% HP, one ready instant self-preservation AA without
  changing your target or interrupting a cast. See [self-heal research and
  priority](../CLERIC-SELFHEAL.md) for the eight included AAs and exclusions.

Loading also removes the previous `/gpanic` alias. If it was never installed,
MQ may report that the alias was not found; the healing aliases still load.
Beacon is used whenever ready on a group-heal press, so this spends its
cooldown without an HP threshold. Burst behaves the same way for emergency
healing. Arbitration and the epic shield are isolated in `/arbheal`, with
the shield checked only after Arbitration is unavailable. If both are
unavailable, the alias reports that and performs no action.
The routine quick-heal alias spends none of these AA/item cooldowns.

Each press attempts only the first ready action. Press again for a subsequent
heal. There is no cast queue, automatic retry, cast interruption, or automatic
target selection. Quick/emergency require a selected PC. Readiness does not
check range, mana, line of sight, or cure safety; normal game restrictions
still apply. Renewal and Word include cures. Use individual non-cure heals
when cures must be withheld. `/arbheal` does not assess group HP
before Arbitration or the epic; press it only when their group-health
redistribution is appropriate.
These aliases assume the fixed gem layout above; do not use with other spell
sets or on other classes. Loading does not activate any heals. To remove an
alias, use `/alias /qheal delete` (and likewise for the other names).

Eleventh-Hour line heals (including Eighteenth Rejuvenation and all ranks)
are selected only for living targets at 45% HP or below. The 25% threshold
in the tooltip controls the full-heal amount, not cast eligibility. AutoLua
rechecks HP immediately before casting and selects another ready heal when
the target is above the limit, even if configured patch-heal points are higher.

Cleric aura upkeep checks the actual aura slots, including display names such
as Reverent Aura. While idle, it removes a known older aura only when replacing
it with a learned upgrade from the same family, then confirms the slot is free
on a later pass before casting. Unrelated auras are retained. Failed removals
and unconfirmed aura creation retry no more than once per minute.

## Cleric upkeep scheduling

Group-buff inspection checks one recipient at a time across main-loop passes.
Target acquisition and buff-cache population each have a 500 ms deadline;
waiting for either does not suspend healing decisions. Combat, movement or
invisibility cancels an in-progress downtime scan. Completed scans retain the
one-minute interval.

Mercenary recovery requests do not wait for a spawn and retry at most once
every five seconds. Promised-heal buff queries run asynchronously with a
one-second deadline; unavailable replies retain the existing cache fallback
and retry cooldown. Late replies from an expired request or a previous tank
or zone cannot update a newer request.

After updating, gracefully reload the cleric only when safely idle, using
**Reload AutoLua** or `/autolua stop` followed by `/lua run automacros`.

Cleric combat, encounter and healing-lock scans reuse scalar results only
within an uninterrupted decision slice. Every new pass, clock change, command,
setting change or wait invalidates those results. TLO member chains are never
stored in this cache.

During casts, the tank monitor samples every 200 ms when stable, or every
100 ms after observing tank HP at/below the heal threshold or a hard encounter.
The cast completion poll remains 20 ms. Existing interruption safeguards for
group heals, nearly completed heals and equally injured recipients still apply.

A `CLR performance` log summary is emitted every 30 seconds. `quiet` measures
class passes without a cast request; `action` measures passes requesting a cast.
`pass_gap` is the time between class-pass starts, and `monitor_gap` measures
sampling gaps within casts. `heal_request` measures priority tank HP sample
to the selected heal command, excluding actual spell casting time. All are
wall times, including frame-budget yields; they are not CPU measurements or
the time since damage first occurred. Scan hit/miss counters show reuse.

## Cleric cast recipients, routine timing and cures

Target-dependent casts check their original recipient during casting. A dead,
missing or hovering recipient stops the cast with `CAST_NOTARGET`; moving
beyond 110% of the focused spell range returns `CAST_OUTOFRANGE`. Checks are
paced at 100 ms and reacquire the spawn each time. Unknown spell target types
or range data do not justify cancellation. Self, group and untargeted area
spells ignore incidental target loss. Resurrection permits a corpse but still
cancels if that corpse disappears. Existing tank-emergency preemption remains.

The 30-second `CLR performance` summary now has a companion `CLR routines`
line. It records count, average and maximum wall time for individual healing,
cure, resurrection, buff, movement/DPS and priority-policy routines. These are
inclusive timings: nested routines overlap and must not be summed as CPU cost.

Cure tells and the single/group cure routines enqueue requests instead of
casting immediately. The cleric processes that queue after direct healing.
Duplicate requests for the same recipient coalesce, and a successful group
cure consumes covered requests together. Queues are bounded, expire after
15 seconds and clear on zone changes or when NoCures is enabled.

Automatic curing checks the cleric and the selected group member when target
buff data is populated, covering poison, disease, curse and corruption. It
uses the selected action's negative counter effects to choose a matching cure,
respects self-only abilities and group cure radius, and retains known counter
families an action cannot remove. Explicit cure requests can still name a
nearby PC. Gift of Living Death retains the Renewal spell path. This policy
does not infer unseen group debuffs or add a new peer protocol.

Only a successful cure starts the ten-second CureTimer. Failed attempts keep
the request and retry after three seconds. Retargeting progresses across
passes without waiting, and cures do not interrupt an active cast or bypass
the healing-only lock. Reload only when safely idle after updating.

## Mission emotes

AutoLua handles the Icebound Avatar of War knee prompt on each character using
MQ2Lua events. No MQ2Events or MQ2React installation is required. Only the
character named in the prompt stops attacking, casting, twisting and moving,
then ducks. The hold blocks subsequent AutoLua game actions, including actions
from routines that resume after a wait. Other characters continue their normal
healing, combat and warrior add-threat pickup.

The character remains ducked until the Avatar's acceptance emote or the explicit
phase-change announcement ('changes the rules and chooses a new field of
battle'). The latter cancels the knee requirement and stands the character;
the log records `result=cancelled`, not success. There is no
fixed stand timer. An unresolved prompt warns after 20 seconds and stays held.
A punishment for this character marks the attempt failed and keeps the hold,
even if a later acceptance message applies to others. Death, zoning or shutdown
clears the hold. Use `/autolua emote status` to inspect the hold or
`/autolua emote release` to override it manually. The latter stands the character
and lets ordinary decisions resume; use it only when the mechanic has ended.

Verified prompt/result patterns live in `automacros/emote_rules.lua`; reusable
actions live in `automacros/emote_actions.lua`. The shared lifecycle in
`automacros/emotes.lua` supports custom actions. Future mission mechanics need
explicit handlers and regression coverage; arbitrary chat text never becomes
a command. This handles the knee mechanic, not the entire mission
or spectator crowd control. Validate add threat and bard control separately.

Use **Reload AutoLua** in the GUI on all affected characters while safely
idle after updating. This preserves the current camp anchor.

Acceptance on the next knee prompt: the named character's AutoLua log records
`Mission emote begin`, attacks stop, and the character stays ducked until
`Mission emote end ... result=success`. A `FAILED` or unresolved warning is not
success and requires investigation before another attempt.

### Adding an emote with a custom action

Add a rule to `automacros/emote_rules.lua` with a unique alphanumeric/underscore
`id`, a MacroQuest `prompt` pattern and an `action` table. Optional `success`
and `failure` patterns resolve the active rule. An optional `cancel` pattern
ends an interrupted mechanic (for example a phase transition) with
`finish(..., 'cancelled')`, independently of success or failure. The first prompt capture is the
character name by default. Override `applies(r, line, ...)`,
`successMatches(r, line, ...)`, `failureMatches(r, line, ...)` or
`cancelMatches(r, line, ...)` for other formats
or zone restrictions. Success defaults to a shared acknowledgement; failure
defaults to the named character. Scope encounter-specific rules to their zone
when the same text can occur elsewhere.

Action hooks are `begin(r, state, line)`, `tick(r, state)`,
`failure(r, state, line, ...)` and `finish(r, state, reason)`. Each is optional.
`state.captures` contains prompt captures; other state fields belong to that
invocation. Keep hooks brief and use ticks rather than blocking waits. Store
scalar values between ticks and reacquire TLO chains each pass.
Use `state:command(command)` for trusted action commands through the gameplay
lock. That command capability expires when the action ends. Validate numeric
captures before using them in coordinates; never execute captured command text.

The engine stops ordinary combat, casting and movement before `begin`. During
the hold, the action owns movement and any other required behavior; normal
AutoLua commands remain blocked. `tick` runs every 100ms by default
(`intervalMs` may override, minimum 20ms). `warnAfterMs` controls the initial
warning, not an automatic timeout. `state:complete()` explicitly finishes an
action after a verified local condition, such as arriving at its destination;
otherwise wait for the success event. The duck action deliberately waits for
the server's acknowledgement.

For example, a future mission can provide a movement action with these hooks
(the example is not registered and the coordinates must be replaced):

```lua
action = {
    begin = function(r, state)
        state:command('/nav locyxz 10 20 30')
    end,
    tick = function(r, state)
        -- Read fresh position values through automacros.tlo, and call
        -- state:complete() only after confirming arrival if no success emote
        -- exists. Otherwise keep ownership until the server acknowledges.
    end,
    finish = function(r, state, reason)
        state:command('/nav stop')
    end,
},
```

`finish` also runs for cancellation, manual release, death/zone reset and shutdown; cleanup
must respect the reason (for example, do not stand a dead character). Action
errors hold control and mark failure instead of ending AutoLua. Failed success
cleanup also keeps control until recovery. A manual release overrides the hold
even if cleanup fails; check movement manually in that case. Simultaneous
mechanics are serialized: the active action keeps ownership, duplicate prompts
are ignored, and conflicting rules are logged rather than taking over. Add
regression coverage for each new mechanic and verify its live server response.
