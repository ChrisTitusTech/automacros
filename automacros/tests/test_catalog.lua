-- Offline coverage for catalog selection and learned-only upgrades.
return function(setup, mock, eq)
    local Catalog = require('automacros.ability_catalog')
    local saved, savedTime = mock.values, mock.time
    local values = {}
    mock.values = values
    local function learn(kind, name)
        values['Me.' .. kind .. '[' .. name .. ']'] = '1'
    end
    local function lookup(kind)
        return function(name)
            return tonumber(values['Me.' .. kind .. '[' .. name .. ']']) or 0
        end
    end
    values['Me.Level'] = '130'
    values['Me.NumGems'] = '13'
    values['Me.CombatState'] = 'ACTIVE'
    learn('CombatAbility', 'Final Stand Discipline VI Rk. II')
    learn('CombatAbility', 'Final Stand Discipline VI Rk. III')
    learn('CombatAbility', 'Last Stand Discipline Rk. III')
    eq(
        Catalog.choose('war', 'meleemit', 130, lookup('CombatAbility')),
        'Final Stand Discipline VI Rk. III',
        'maximum learned warrior rank'
    )
    eq(
        Catalog.choose('war', 'meleemit', 106, lookup('CombatAbility')),
        'Last Stand Discipline Rk. III',
        'cannot select a spell above character level'
    )
    eq(
        Catalog.choose('war', 'groupac', 130, lookup('CombatAbility')),
        nil,
        'unlearned discipline not selected'
    )
    learn('CombatAbility', 'Field Armorer X Rk. II')
    eq(
        Catalog.choose('war', 'groupac', 130, lookup('CombatAbility')),
        'Field Armorer X Rk. II',
        'level-130 field buff'
    )
    learn('CombatAbility', 'Finish the Fight Rk. III')
    learn('CombatAbility', 'End of the Line')
    eq(
        Catalog.choose('war', 'absorball', 121, lookup('CombatAbility')),
        'Finish the Fight Rk. III',
        'new absorb discipline waits for required level'
    )
    eq(
        Catalog.choose('war', 'absorball', 122, lookup('CombatAbility')),
        'End of the Line',
        'learned new era supersedes old rank III'
    )
    learn('Book', 'Aria of the Poet Rk.II')
    learn('Book', 'Aria of the Poet Rk.III')
    learn('Book', 'Aria of the Artist Rk. III')
    eq(
        Catalog.choose('brd', 'song3', 81, lookup('Book')),
        'Aria of the Poet Rk.III',
        'literal compact SoD rank names retain rank priority'
    )
    values['Me.Book[Aria of the Poet Rk.III]'] = '0'
    eq(
        Catalog.choose('brd', 'song3', 81, lookup('Book')),
        'Aria of the Poet Rk.II',
        'compact rank II beats older expansion rank III'
    )
    learn('CombatAbility', 'Phantom Wind XVIII Rk. III')
    eq(
        Catalog.choose('mnk', 'ref_Phantom', 130, lookup('CombatAbility')),
        nil,
        'pulling lull cannot be selected as a damage pet'
    )
    learn('CombatAbility', 'Wheel of Fists XII Rk. II')
    eq(
        Catalog.choose('mnk', 'ref_Fists', 130, lookup('CombatAbility')),
        'Wheel of Fists XII Rk. II',
        'level-130 monk strike'
    )
    learn('CombatAbility', 'Phantom Afterimage Rk. II')
    eq(
        Catalog.choose('mnk', 'ref_Phantom', 125, lookup('CombatAbility')),
        'Phantom Afterimage Rk. II',
        'learned max-era phantom'
    )
    print(
        'PASS current-client rank selection, lower-level fallbacks and unlearned discipline rejection'
    )

    learn('Book', 'Hammer of Eminence')
    eq(
        Catalog.choose('clr', 'ref_HammerPet', 130, lookup('Book')),
        nil,
        'summoned weapon item is not a summoned pet'
    )
    eq(
        Catalog.choose('clr', 'ref_HammerItem', 130, lookup('Book')),
        'Hammer of Eminence',
        'summoned weapon remains available in its own family'
    )
    learn('Book', 'Purge Corruption')
    eq(
        Catalog.choose('clr', 'ref_CureCorrupt', 130, lookup('Book')),
        nil,
        'group corruption cure is not classified as single target'
    )
    eq(
        Catalog.choose('clr', 'ref_GroupCureCorrupt', 130, lookup('Book')),
        'Purge Corruption',
        'older group cure remains a fallback for the mastery upgrade'
    )
    learn('Book', 'Symbol of Sharosh Rk. II')
    learn('Book', 'Unity of Helmsbane')
    eq(
        Catalog.choose('clr', 'SymbolBuff', 130, lookup('Book')),
        'Symbol of Sharosh Rk. II',
        'newer underlying symbol is available without the combined spell'
    )
    learn('Book', 'Unity of Sharosh')
    eq(
        Catalog.choose('clr', 'SymbolBuff', 130, lookup('Book')),
        'Unity of Sharosh',
        'combined spell retains priority within the same era'
    )
    learn('Book', 'Aegolism XV')
    eq(
        Catalog.choose('clr', 'HPBuff', 130, lookup('Book')),
        'Aegolism XV',
        'underlying HP buff is available without the combined spell'
    )
    learn('Book', "Fufil's Curtailing Chant")
    eq(
        Catalog.choose('brd', 'ref_FireDotSong', 130, lookup('Book')),
        nil,
        'magic chant is not classified as fire'
    )

    local vars = { BringYourOwnSpells = 0, usedruid = 0, DivineBuffOn = 0, usepromheals = 1 }
    local commands = {}
    local r = {
        get = function(_, __, key)
            return vars[key]
        end,
        set = function(_, __, key, value)
            vars[key] = value
        end,
        log = function() end,
        call = function(_, method, name, slot)
            eq(method, 'memspells', 'only memorization is permitted for idle catalog upgrades')
            commands[#commands + 1] = { name, slot }
            local old = values['Me.Gem[' .. slot .. '].Name']
            if old then
                values['Me.Gem[' .. old .. ']'] = '0'
            end
            values['Me.Gem[' .. slot .. '].Name'] = name
            values['Me.Gem[' .. name .. ']'] = tostring(slot)
        end,
    }
    Catalog.select(r, 'war', 'meleemit')
    eq(
        Catalog.warDefenseName(r),
        'Final Stand Discipline VI Rk. III',
        'publish selected learned defense'
    )
    local mq = require('mq')
    local oldAdd, oldRemove = mq.AddTopLevelObject, mq.RemoveTopLevelObject
    local published
    mq.AddTopLevelObject = function(name, callback)
        eq(name, 'AutoLuaWarDefense')
        published = callback
        return true
    end
    mq.RemoveTopLevelObject = function(name)
        eq(name, 'AutoLuaWarDefense')
        published = nil
    end
    Catalog.complete(r, 'war')
    local typ, name = published()
    eq(typ, 'string', 'defense TLO type')
    eq(name, 'Final Stand Discipline VI Rk. III', 'exact published rank')
    vars.meleemit = 'NULL'
    typ, name = published()
    eq(name, 'NULL', 'unavailable selected defense')
    Catalog.stopWarDefense(r)
    eq(published, nil, 'remove defense TLO on stop')
    mq.AddTopLevelObject, mq.RemoveTopLevelObject = oldAdd, oldRemove
    learn('Book', 'Holy Remedy XIV Rk. III')
    learn('Book', 'Holy Remedy XIV Rk. II')
    learn('Book', 'Avowed Remedy Rk. III')
    learn('Book', 'Reciprocal Blessing')
    learn('Book', 'Twentieth Dictum Rk. II')
    learn('Book', 'Unified Hand of Aegolism XV Rk. II')
    learn('Book', 'Unified Hand of Sharosh Rk. II')
    learn('Book', 'Rallied Ward of Vie XVI Rk. II')
    Catalog.select(r, 'clr', 'remedyheal1')
    Catalog.select(r, 'clr', 'remedyheal2')
    eq(vars.remedyheal1, 'Holy Remedy XIV Rk. III', 'newest primary remedy')
    eq(
        vars.remedyheal2,
        'Avowed Remedy Rk. III',
        'a different heal, not a lower rank of the primary'
    )
    Catalog.select(r, 'clr', 'patchheal')
    Catalog.select(r, 'clr', 'patchheal2')
    eq(vars.patchheal, 'Reciprocal Blessing', 'emergency heal progression retains group effect')
    eq(vars.patchheal2, 'Twentieth Dictum Rk. II', 'complementary clutch heal')
    Catalog.select(r, 'clr', 'GroupHPBuff')
    Catalog.select(r, 'clr', 'GroupSymbolBuff')
    eq(vars.GroupBuff, 'Unified Hand of Aegolism XV Rk. II', 'max-level Aegolism buff')
    vars.usedruid = 1
    Catalog.select(r, 'clr', 'GroupSymbolBuff')
    eq(vars.GroupBuff, 'Unified Hand of Sharosh Rk. II', 'druid-compatible symbol line')
    Catalog.select(r, 'clr', 'GroupVieBuff')
    eq(vars.GroupVieBuff, 'Rallied Ward of Vie XVI Rk. II', 'high-absorb group vie upgrade')
    learn('Book', 'Aura of the Persistent')
    learn('Book', 'Bastion of Divinity')
    values['Me.AltAbility[Spirit Mastery].ID'] = '1'
    Catalog.select(r, 'clr', 'aurabuff1')
    Catalog.select(r, 'clr', 'aurabuff2')
    eq(vars.aurabuff1, 'Aura of the Persistent', 'learned absorb aura')
    eq(vars.aurabuff2, 'Bastion of Divinity', 'complementary HP aura')
    learn('Book', 'Promised Renewal XII Rk. II')
    eq(Catalog.mem(r, 'remedyheal1', 13, 'clr'), false, 'cleric temporary buff gem reserved')
    eq(Catalog.mem(r, 'remedyheal1', 12, 'clr'), false, 'promised heal gem reserved')
    eq(#commands, 0, 'no memorization into reserved slots')
    print(
        'PASS cleric max-level direct/patch heals, distinct ranks, configured HP buff family and reserved gems'
    )

    -- The max-level debuff triggers a separate slow. Never classify it
    -- as an AE song or favor it over a stronger learned Requiem.
    local Bard = require('automacros.bard')
    learn('Book', "Tallongast's Assonant Binding")
    learn('Book', 'Requiem of Time')
    values["Spell[Tallongast's Assonant Binding].NumEffects"] = '2'
    values["Spell[Tallongast's Assonant Binding].Trigger[2].SlowPct"] = '35'
    values['Spell[Requiem of Time].SlowPct'] = '55'
    local controls = Bard.scanControlCatalog(r)
    eq(controls.slow[1].name, 'Requiem of Time', 'stronger direct slow prioritized')
    eq(controls.slow[2].score, 35, 'triggered slow potency cataloged')
    eq(#controls.areaSlow, 0, 'targeted debuff not an AE slow')
    -- A higher-level song is known only after leveling, and the next rank
    -- can be scribed at the same level. Upgrade only its own memorized gem.
    vars.song3 = 'Aria of Margidor Rk. II'
    learn('Book', vars.song3)
    values['Me.Gem[3].Name'] = vars.song3
    values['Me.Gem[' .. vars.song3 .. ']'] = '3'
    values['Me.Gem[1].Name'] = 'User spell'
    values['Me.Level'] = '125'
    Catalog.complete(r, 'brd')
    learn('Book', 'Aria of Kenburk Rk. II')
    values['Me.Level'] = '126'
    values['Me.XTarget'] = '1'
    eq(Catalog.refresh(r, 'brd'), false, 'defer upgrade during combat')
    eq(#commands, 0, 'no combat memorization')
    values['Me.XTarget'] = '0'
    eq(Catalog.refresh(r, 'brd'), true, 'upgrade immediately after level change')
    eq(vars.song3, 'Aria of Kenburk Rk. II', 'newly learned song')
    eq(commands[1][2], 3, 'replace original gem only')
    eq(values['Me.Gem[1].Name'], 'User spell', 'do not touch unrelated gem')
    Catalog.refresh(r, 'brd')
    learn('Book', 'Aria of Kenburk Rk. III')
    mock.time = mock.time + 60001
    vars.BringYourOwnSpells = 1
    Catalog.refresh(r, 'brd')
    eq(vars.song3, 'Aria of Kenburk Rk. II', 'BYO preserves memorized rank')
    eq(#commands, 1, 'BYO performs no memorization')
    vars.BringYourOwnSpells = 0
    mock.time = mock.time + 60001
    eq(Catalog.refresh(r, 'brd'), true, 'same-level scribed rank is discovered')
    eq(vars.song3, 'Aria of Kenburk Rk. III', 'same-level rank upgraded')
    eq(commands[2][2], 3, 'same-level upgrade uses owned gem')
    print('PASS combat-safe and same-level spell upgrades, verified gems and Bring Your Own Spells')

    -- Full learned inventory is bounded and remains read-only during combat.
    r.catalogInventoryScan = nil
    local learnedBook = 'Aria of Kenburk Rk. III'
    values['Me.Book[1280].Name'] = learnedBook
    values['Me.CombatAbility[400].Name'] = "Myrmidon's Aura"
    values['Me.Skill[100]'] = '75'
    values['Skill[100].Name'] = 'Test skill'
    values['Skill[100].MinLevel[BRD]'] = '1'
    values['Skill[100].SkillCap'] = '400'
    values['Skill[99].Name'] = 'Future skill'
    values['Skill[99].MinLevel[BRD]'] = '130'
    values['Me.AltAbility[Fierce Eye].ID'] = '3506'
    values['Me.AltAbility[Fierce Eye].Rank'] = '28'
    values['Me.AltAbility[Fierce Eye].MinLevel'] = '125'
    Catalog.inventoryTick(r, 'brd')
    eq(r.catalogInventoryScan.index, 65, 'bounded book batch')
    values['Me.XTarget'] = '1'
    mock.time = mock.time + 1000
    Catalog.inventoryTick(r, 'brd')
    eq(r.catalogInventoryScan.index, 65, 'inventory pauses during combat')
    values['Me.XTarget'] = '0'
    for _ = 1, 160 do
        mock.time = mock.time + 1000
        Catalog.inventoryTick(r, 'brd')
    end
    eq(r.catalogKnown.book[learnedBook], 1280, 'last book slot cataloged')
    eq(r.catalogKnown.disc["Myrmidon's Aura"], 400, 'last discipline slot cataloged')
    eq(r.catalogKnown.skills['Test skill'], 75, 'known skill value cataloged')
    eq(r.catalogKnown.skillProgression['Test skill'].cap, 400, 'actual skill cap cataloged')
    eq(
        r.catalogKnown.skillProgression['Future skill'].minLevel,
        130,
        'future class skill unlock cataloged'
    )
    eq(r.catalogKnown.skills['Future skill'], nil, 'unlearned skill not marked learned')
    eq(r.catalogKnown.aa['Fierce Eye'].rank, 28, 'learned AA rank cataloged')
    eq(#commands, 2, 'inventory never issues game commands')
    print('PASS complete incremental learned book, discipline, skill and AA inventory')
    -- Exercise the actual monk discovery path, not just the reference family.
    values['Me.Level'] = '130'
    values['Me.CombatAbility[1].Name'] = 'Wheel of Fists XII Rk. II'
    values['Me.CombatAbility[2].Name'] = 'Wheel of Fists XII Rk. III'
    values['Me.CombatAbility[3].Name'] = 'Phantom Afterimage Rk. II'
    values['Me.CombatAbility[4].Name'] = 'Phantom Pummeling Rk. III'
    values['Me.CombatAbility[5].Name'] = 'Sting of the Spider Rk. II'
    values['Me.CombatAbility[6].Name'] = 'Counterforce Discipline V Rk. II'
    values['Me.CombatAbility[7].Name'] = 'Phantom Wind XVIII Rk. III'
    local monk = setup('mnk')
    eq(
        monk.monk.abilities.disc.fists.name,
        'Wheel of Fists XII Rk. III',
        'monk actual max-level rank discovery'
    )
    eq(
        monk.monk.abilities.disc.phantom.name,
        'Phantom Afterimage Rk. II',
        'monk damage pet upgrade, not pulling lull'
    )
    eq(
        monk.monk.abilities.disc.sting.name,
        'Sting of the Spider Rk. II',
        'new max-era damage discipline'
    )
    eq(
        monk.monk.abilities.disc.counterforce.name,
        'Counterforce Discipline V Rk. II',
        'new max-era defensive discipline'
    )
    -- Actual level-109 learned inventory, not just the final expansion:
    -- Rapid Reflexes and Counterstrike supersede older defensive ranks.
    values['Me.Level'] = '109'
    values['Me.CombatAbility[1].Name'] = 'Swift Reflexes Rk. II'
    values['Me.CombatAbility[2].Name'] = 'Nimble Reflexes Rk. III'
    values['Me.CombatAbility[3].Name'] = 'Rapid Reflexes'
    values['Me.CombatAbility[4].Name'] = 'Counterforce Discipline'
    values['Me.CombatAbility[5].Name'] = 'Counterstrike Discipline'
    values['Me.CombatAbility[6].Name'] = 'NULL'
    values['Me.CombatAbility[7].Name'] = 'NULL'
    monk:call('setupspells')
    eq(
        monk.monk.abilities.disc.reflexes.name,
        'Rapid Reflexes',
        'newly scribed era reflexes supersede old rank III'
    )
    eq(
        monk.monk.abilities.disc.counterforce.name,
        'Counterstrike Discipline',
        'newly scribed defensive upgrade'
    )
    values['Me.CombatAbility[1].Name'] = "Clawstriker's Flurry Rk. III"
    values['Me.CombatAbility[2].Name'] = "Tiger's Balance Rk. III"
    values['Me.CombatAbility[3].Name'] = "Eagle's Balance"
    values['Me.CombatAbility[4].Name'] = 'Contraforce Discipline Rk. II'
    values['Me.CombatAbility[5].Name'] = 'NULL'
    monk:call('setupspells')
    eq(
        monk.monk.abilities.disc.fists.name,
        "Clawstriker's Flurry Rk. III",
        'client apostrophe spelling discovers learned lower-level strike'
    )
    eq(
        monk.monk.abilities.disc.balance.name,
        "Eagle's Balance",
        'newer balance base spell supersedes older rank III'
    )
    eq(
        monk.monk.abilities.disc.counterforce.name,
        'Contraforce Discipline Rk. II',
        'intermediate counterforce upgrade is discovered'
    )
    print('PASS live-level monk intermediate defensive rank progression')
    print('PASS monk learned max-era combat, damage-pet and defensive discipline discovery')
    -- Missing optional spells must not shift native /cast hotkeys.
    mock.values = values
    values['Me.Level'] = '109'
    values['Me.NumGems'] = '13'
    vars.BringYourOwnSpells = 0
    vars.DivineBuffOn = 1
    vars.usepromheals = 1
    for _, name in ipairs({
        'Ward of Assurance',
        'Merciful Remedy',
        'Spiritual Remedy Rk. II',
        'Undying Life',
        'Sixteenth Serenity',
        'Syllable of Mending',
        'Fervid Renewal Rk. II',
        'Merciful Intervention',
        'Divine Imposition',
        'Promised Remedy',
    }) do
        learn('Book', name)
    end
    Catalog.setupClericCombat(r)
    eq(values['Me.Gem[2].Name'], 'Merciful Remedy', 'manual primary heal gem')
    eq(values['Me.Gem[3].Name'], 'Spiritual Remedy Rk. II', 'manual second heal gem')
    eq(values['Me.Gem[4].Name'], 'Undying Life', 'manual recovery gem')
    eq(values['Me.Gem[5].Name'], 'Sixteenth Serenity', 'manual emergency gem')
    eq(
        values['Me.Gem[7].Name'],
        'Syllable of Mending',
        'missing group Word leaves Syllable in gem seven'
    )
    eq(values['Me.Gem[8].Name'], 'Fervid Renewal Rk. II', 'Renewal stable without Yaulp spell')
    eq(values['Me.Gem[9].Name'], 'Merciful Intervention', 'Intervention stable without Yaulp spell')
    -- Scribing gaps use older learned families without moving hotkeys.
    learn('Book', 'Word of Greater Reformation Rk. II')
    values['Me.Book[Merciful Remedy]'] = '0'
    learn('Book', 'Graceful Remedy Rk. II')
    Catalog.setupClericCombat(r)
    eq(
        values['Me.Gem[2].Name'],
        'Spiritual Remedy Rk. II',
        'missing newest Remedy falls back to learned predecessor'
    )
    eq(
        values['Me.Gem[3].Name'],
        'Graceful Remedy Rk. II',
        'second Remedy falls back to next distinct learned version'
    )
    eq(
        values['Me.Gem[6].Name'],
        'Word of Greater Reformation Rk. II',
        'missing newest Word uses learned older version'
    )
    local count = #commands
    vars.BringYourOwnSpells = 1
    Catalog.setupClericCombat(r)
    eq(#commands, count, 'manual spell ownership prevents loadout memorization')
    print('PASS stable cleric manual healing gems and bring-your-own preservation')
    mock.values, mock.time = saved, savedTime
end
