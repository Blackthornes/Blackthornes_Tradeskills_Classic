-- The price graph covers the days asked for, not just the last few scans
-- (a player's report, 2026-11-29: "most of my price history is under 24
-- hours, though I scan the auction house several times a day for weeks").
--
-- An item nobody on the account crafts or uses, and not starred, keeps no
-- hourly line. Its graph fell back to the price table's last twelve
-- readings, which several scans a day fill in a day or two, and the daily
-- values kept for two weeks went unused whenever those twelve were there.
--
-- What must hold:
--   1. The 7 Day and 14 Day views of such an item reach back over the days
--      scanned, from the daily values, with the recent scans after them.
--   2. The points run oldest first, and no day is drawn twice.
--   3. The 24 Hours view still draws the recent scans.
--   4. An item seen only today still draws its scans as before.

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
for day = 19, 0, -1 do
    for scan = 5, 0, -1 do
        local at = now - day * DAY - scan * 4 * HOUR
        if at <= now then P:Record(LINEN, 1000 + day, 900, 50, at) end
    end
end
check("nothing hourly is kept for it", #ns.PriceHistory:GetPoints(LINEN, nil, now), 0)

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

print("7 Day reaches back a week")
local week, kind = G.Series(LINEN, "week", now)
check("drawn from its prices", kind, "market")
check("the oldest point is six days back or more", now - Oldest(week) >= 6 * DAY, true)
check("oldest first", InOrder(week), true)
check("ends with the latest scan", week[#week] and week[#week].t, now)

print("14 Day reaches back two weeks")
local fortnight = G.Series(LINEN, "fortnight", now)
check("the oldest point is twelve days back or more", now - Oldest(fortnight) >= 12 * DAY, true)
check("oldest first", InOrder(fortnight), true)

print("24 Hours still draws the scans")
local day = G.Series(LINEN, "day", now)
check("several points today", #day >= 5, true)
check("none older than a day", now - Oldest(day) <= DAY, true)

print("an item seen only today")
local NEW = 4306
P:Record(NEW, 300, 280, 5, now - 2 * HOUR)
P:Record(NEW, 310, 290, 5, now - HOUR)
local fresh, freshKind = G.Series(NEW, "week", now)
check("draws its two scans", #fresh, 2)
check("as market", freshKind, "market")

print(("%d passed, %d failed"):format(passed, failed))
if failed > 0 then error("test_pricegraphspan failed") end
