-- Bounded wall-time telemetry. Cast-containing passes are reported separately
-- from quiet decisions; these measurements do not claim script CPU usage.
local mq = require('mq')
local M = {}
local function metric()
    return { count = 0, total = 0, max = 0 }
end
local function add(m, value)
    m.count, m.total, m.max = m.count + 1, m.total + value, math.max(m.max, value)
end
function M.begin(r)
    local now = mq.gettime()
    if not r.performance then
        r.performance = {
            since = now,
            quiet = metric(),
            action = metric(),
            gap = metric(),
            monitor = metric(),
            heal = metric(),
            hits = 0,
            misses = 0,
        }
    end
    local p = r.performance
    if p.lastPass then
        add(p.gap, now - p.lastPass)
    end
    p.lastPass = now
    return now, r.counts.castRequests
end
function M.monitor(r, now)
    local p = r.performance
    if p then
        if p.lastMonitor then
            add(p.monitor, now - p.lastMonitor)
        end
        p.lastMonitor = now
    end
end
function M.endMonitor(r)
    if r.performance then
        r.performance.lastMonitor = nil
    end
end
-- Time from a priority tank HP sample to its selected heal command.
function M.healRequest(r)
    local d, cast = r.priorityDecision, r.activeCast
    if r.performance and d and cast and cast.spell == d.spell and cast.targetId == d.id then
        add(r.performance.heal, mq.gettime() - d.at)
        r.priorityDecision = nil
    end
end
local function describe(name, m)
    return string.format(
        '%s_count=%d %s_avg_ms=%.2f %s_max_ms=%d',
        name,
        m.count,
        name,
        m.count > 0 and m.total / m.count or 0,
        name,
        m.max
    )
end
function M.finish(r, started, casts)
    local p, now = r.performance, mq.gettime()
    add(r.counts.castRequests == casts and p.quiet or p.action, now - started)
    if now - p.since >= 30000 then
        r:log(
            'CLR performance '
                .. describe('quiet', p.quiet)
                .. ' '
                .. describe('action', p.action)
                .. ' '
                .. describe('pass_gap', p.gap)
                .. ' '
                .. describe('monitor_gap', p.monitor)
                .. ' '
                .. describe('heal_request', p.heal)
                .. ' scan_hits='
                .. p.hits
                .. ' scan_misses='
                .. p.misses
        )
        r.performance = nil
    end
end
return M
