return function(_, mock, eq)
    local saved = mock.values
    for _, class in ipairs({ 'brd', 'clr', 'war' }) do
        for _, active in ipairs({ false, true }) do
            mock.values = {
                ['Me.Zoning'] = 'TRUE',
                ['Me.Hovering'] = 'TRUE',
                ['Cursor.ID'] = '1',
                ['Spawn[Leader].ID'] = '10',
                ['MoveTo.Moving'] = active and 'TRUE' or 'FALSE',
                ['Me.XTarget[1].ID'] = active and '20' or '0',
            }
            local calls = {}
            local r = { running = true, funcs = {} }
            if class ~= 'war' then
                r.funcs.classaliassetup = true
            end
            function r:frame()
                return {}
            end
            function r:command(_, line)
                calls[#calls + 1] = line
            end
            function r:call(name)
                calls[#calls + 1] = name
            end
            function r:read(_, name)
                return name == 'changetoini' and 1 or 'Leader'
            end
            function r:pace()
                calls[#calls + 1] = 'pace'
                self.running = false
            end
            require('automacros.' .. class).main(r)
            local expected = {
                '/doevents flush',
                'autoversioncheck',
                'varsetup',
                'classvarsetup',
                'aliassetup',
            }
            if class ~= 'war' then
                expected[#expected + 1] = 'classaliassetup'
            end
            for _, name in ipairs({
                'setupspells',
                '/autoinventory',
                'zoning',
                'inichanges',
                'bagmodrods',
                '/doevents',
                'classmainloop',
                'deathsub',
            }) do
                expected[#expected + 1] = name
            end
            if not active then
                expected[#expected + 1] = 'followtoon'
                expected[#expected + 1] = 'autocampcheck'
            end
            expected[#expected + 1] = 'pace'
            eq(
                table.concat(calls, ','),
                table.concat(expected, ','),
                class .. ' lifecycle order and stop'
            )
        end
    end
    mock.values = saved
    print('PASS shared lifecycle startup, recovery, movement guards and graceful loop exit')
end
