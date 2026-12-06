return function(_, mock, eq)
    local Performance = require('automacros.performance')
    local saved = mock.time
    local lines = {}
    local r = { counts = { castRequests = 0 } }
    function r:log(line)
        lines[#lines + 1] = line
    end
    local at, casts = Performance.begin(r)
    mock.time = mock.time + 7
    Performance.finish(r, at, casts)
    eq(r.performance.quiet.total, 7, 'quiet decisions accumulate wall time')
    at, casts = Performance.begin(r)
    r.counts.castRequests = 1
    mock.time = mock.time + 1000
    Performance.finish(r, at, casts)
    eq(r.performance.quiet.count, 1, 'cast time is excluded from quiet decisions')
    eq(r.performance.action.total, 1000, 'cast-containing passes reported separately')
    Performance.monitor(r, mock.time)
    Performance.monitor(r, mock.time + 200)
    eq(r.performance.monitor.max, 200, 'actual monitor cadence measured')
    Performance.endMonitor(r)
    Performance.monitor(r, mock.time + 5000)
    eq(r.performance.monitor.count, 1, 'time between casts is not a monitor gap')
    mock.time = saved + 30001
    at, casts = Performance.begin(r)
    Performance.finish(r, at, casts)
    eq(#lines, 1, 'one bounded summary per window')
    assert(lines[1]:find('quiet_avg_ms=', 1, true), 'timing summary contains quiet wall time')
    eq(r.performance, nil, 'summary releases aggregated state')
    mock.time = saved
    print('PASS bounded cleric timing, cast separation and monitor cadence telemetry')
end
