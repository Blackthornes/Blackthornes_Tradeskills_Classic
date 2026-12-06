-- A craft learned after weeks of scans still graphs those weeks (a
-- player's report, 2026-11-29: "I learned some new recipes in the last 24
-- hours and the price history for those crafts only goes back 24 hrs,
-- despite running multiple full scans each day").
--
-- Every scan keeps one market value a day, for two weeks, for every item
-- it sees. Only once a character can craft an item does it also keep an
-- hourly price. The graph drew the hourly line alone as soon as it had two
-- points, so the two weeks of daily values went unused.
--
-- What must hold:
--   1. After learning, the 7 Day and 14 Day views reach back over the days
--      scanned before, from the daily values, then the hourly line.
--   2. The points run oldest first, and the daily values stop before the
--      day the hourly line starts.
--   3. The daily points say they are market values; the hourly ones don't.
--   4. The 24 Hours view draws the hourly line alone, as before.
--   5. An item crafted all along draws only its hourly line.

time = time or os.time
date = date or os.date

local DAY, HOUR = 86400, 3600
local now = 1790000000 - (1790000000 % DAY) + 20 * HOUR
local clock = now
time = function() return clock end

local passed, failed = 0, 0
local function check(label, got, want)
    if got == want then
        passed = passed + 1
        print(("  ok    %-62s %s"):format(label, tostring(got)))
    else
        failed = failed + 1
        print(("  FAIL  %-62s got %s, want %s"):format(label, tostring(got), tostring(want)))
    end
end

local realm = "Forever-Alliance"
local ns = {}
ns.L = setmetatable({ Format = string.format }, { __index = function(_, key) return key end })
ns.COLORS = setmetatable({}, { __index = function() return "ffffffff" end })
ns.Util = {
    Clamp = function(v, l, h) return math.max(l, math.min(h, v)) end,
    Count = function(t) local n = 0 for _ in pairs(t) do n = n + 1 end return n end,
    FormatMoney = function(c) return tostring(c) end,
    FormatAge = function() return "" end,
    HasFunction = function() return false end,
    GetItemLabel = function(i) return "item" .. tostring(i) end,
    Comma = function(n) return tostring(n) end,
}
ns.NewModule = function(name) local m = {}; ns[name] = m; return m end
ns.commands = {}
ns.RegisterCommand = function(name, _, fn) ns.commands[name] = fn end
ns.RegisterEvent = function() end
ns.Print, ns.PrintRaw, ns.Debug, ns.Warn = function() end, function() end, function() end, function() end
ns.db = { prices = {}, favouritePrices = {}, characters = {} }
ns.Config = {
    Get = function() return nil end,
    GetRealmKey = function() return realm end,
    GetPriceTable = function()
        ns.db.prices[realm] = ns.db.prices[realm] or {}
        return ns.db.prices[realm]
    end,
}

assert(loadfile(lfs_cwd .. "/Data/Prices.lua"))("Blackthornes_TS", ns)
assert(loadfile(lfs_cwd .. "/Data/PriceHistory.lua"))("Blackthornes_TS", ns)
ns.Theme, ns.Widgets = {}, {}
assert(loadfile(lfs_cwd .. "/UI/PriceGraph.lua"))("Blackthornes_TS", ns)

local P, G = ns.Prices, ns.PriceGraph
local LINEN = 2589

-- Twenty days of scans, six a day, four hours apart.
local P, G, H = ns.Prices, ns.PriceGraph, ns.PriceHistory
local ELIXIR, OLD = 3928, 2459

local function Scan(itemID, price, at)
    clock = at
    H:Retrack()
    P:Record(itemID, price, price - 100, 50, at)
end

-- Thirteen days of scans, six a day, before anyone can craft it.
for day = 13, 1, -1 do
    for scan = 5, 0, -1 do Scan(ELIXIR, 2000 + day, now - day * DAY - scan * 4 * HOUR) end
end
check("nothing hourly before it was learned", #H:GetPoints(ELIXIR, nil, now), 0)

-- Learned today; one more day of scans. The other item was crafted all along.
ns.db.characters.me = { recipes = {
    { outputItemID = ELIXIR, reagents = {} },
    { outputItemID = OLD, reagents = {} },
} }
for scan = 5, 0, -1 do
    Scan(ELIXIR, 2000, now - scan * 4 * HOUR)
    Scan(OLD, 500, now - scan * 4 * HOUR)
end
clock = now

local function Oldest(points)
    local oldest = math.huge
    for _, point in ipairs(points) do oldest = math.min(oldest, point.t) end
    return oldest
end
local function InOrder(points)
    for i = 2, #points do
        if points[i].t <= points[i - 1].t then return false end
    end
    return true
end
local function Count(points, market)
    local n = 0
    for _, point in ipairs(points) do
        if (point.market == true) == market then n = n + 1 end
    end
    return n
end

print("7 Day reaches back a week after learning")
local week, kind = G.Series(ELIXIR, "week", now)
check("drawn as hourly", kind, "hourly")
check("the oldest point is six days back or more", now - Oldest(week) >= 6 * DAY, true)
check("oldest first", InOrder(week), true)
check("all six hourly prices are there", Count(week, false), 6)
check("ends with the latest scan", week[#week] and week[#week].t, now - now % HOUR)

print("14 Day reaches back two weeks after learning")
local fortnight = G.Series(ELIXIR, "fortnight", now)
check("the oldest point is twelve days back or more", now - Oldest(fortnight) >= 12 * DAY, true)
check("oldest first", InOrder(fortnight), true)
local today = math.floor(now / DAY)
local lastDaily = 0
for _, point in ipairs(fortnight) do
    if point.market then lastDaily = math.max(lastDaily, math.floor(point.t / DAY)) end
end
check("no daily value on the day the hourly line starts", lastDaily < today, true)

print("24 Hours draws the hourly line alone")
local day = G.Series(ELIXIR, "day", now)
check("six points", #day, 6)
check("none of them daily", Count(day, true), 0)

print("an item crafted all along")
local old = G.Series(OLD, "fortnight", now)
check("only its hourly line", #old, 6)

print(("%d passed, %d failed"):format(passed, failed))
if failed > 0 then error("test_pricegraphlearned failed") end
