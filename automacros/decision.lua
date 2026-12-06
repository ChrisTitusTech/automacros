-- Reuse only scalar scan results within one uninterrupted decision slice.
-- The runtime clears this scope at every pass, command, setting change and wait.
-- A changed clock also invalidates it after MQ's automatic frame yields.
local mq = require('mq')
local M = {}
function M.begin(r)
    r.decisionCache = { at = mq.gettime(), values = {} }
end
function M.clear(r)
    if r.decisionCache then
        M.begin(r)
    end
end
function M.read(r, key, scan)
    if not r or not r.decisionCache then
        return scan(r)
    end
    local cache, now = r.decisionCache, mq.gettime()
    if cache.at ~= now then
        M.begin(r)
        cache = r.decisionCache
    end
    local value = cache.values[key]
    local p = r.performance
    if value then
        if p then
            p.hits = p.hits + 1
        end
        return value[1], value[2]
    end
    if p then
        p.misses = p.misses + 1
    end
    local first, second = scan(r)
    -- A scan may itself cross a frame budget. Do not cache that snapshot.
    if mq.gettime() == now and r.decisionCache == cache then
        cache.values[key] = { first, second }
    end
    return first, second
end
return M
