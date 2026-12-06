-- List At (the owner said build it, 2026-11-29, from a mockup): the Sell
-- list lists at the cheapest listing (the start) or the average price from
-- scans.
--
-- What must hold:
--   1. The start is Cheapest Listing: nothing changes for anyone.
--   2. Average Price above the cheapest lists at the average.
--   3. The cheapest above the average lists at the cheapest, never under it.
--   4. With no average yet, it is priced the usual way.
--   5. Item auctions round the same way as before.
--   6. Your own price and your least price still win.
--   7. Overcutting is off under Average Price.
--   8. Post at Minimum Profit still has its say.

local ns = {}
ns.COLORS = setmetatable({}, {__index = function() return "ffffffff" end})
ns.NewModule = function(name) local m = {}; ns[name] = m; return m end
ns.RegisterCommand = function() end
ns.RegisterEvent = function() end
ns.Print, ns.PrintRaw, ns.Debug, ns.Warn = function() end, function() end, function() end, function() end

local savedTime, savedGetTime, savedCreateFrame, savedItem = time, GetTime, CreateFrame, C_Item

CreateFrame = function()
    local frame = {}
    for _, name in ipairs({ "SetScript", "Show", "Hide", "SetPoint", "SetSize" }) do
        frame[name] = function() end
    end
    return frame
end

local clock = 2000000
time = function() return clock end
GetTime = function() return clock end

local SILK, BAG = 4305, 4245

local settings
local commodityStatus = {}

ns.Config = {
    Get = function(_, key) return settings[key] end,
    GetCharacterKey = function() return "Tester-Realm" end,
}
ns.Recipes = {
    GetAll = function() return {} end,
    GetAny = function() return nil end,
    Get = function() return nil end,
}
ns.Inventory = {
    GetBagCount = function() return 0 end,
    GetCharacterBagCount = function() return 0 end,
    GetBankCount = function() return 0 end,
    GetOwnedCount = function() return 0 end,
    GetAltTotal = function() return 0 end,
}
ns.Vendor = { GetUnitPrice = function() return nil end }
ns.Scanner = {
    GetCommodityStatus = function(_, itemID) return commodityStatus[itemID] end,
    IsCommodity = function(_, itemID) return commodityStatus[itemID] == true end,
}
ns.Posting = { GetCachedUnitDeposit = function() return nil end }
ns.Auctions = {
    GetRoom = function() return nil, 0, 0, 0, nil, 0 end,
    GetPostedCount = function() return 0 end,
}
C_Item = { GetItemInfo = function() return "item", "link", 1, 1, 1, "", "", 1, "", "", 0 end }

local priceTable = {}
ns.Config.GetPriceTable = function() return priceTable end

assert(loadfile(lfs_cwd .. "/Core/Util.lua"))("Blackthornes_TS", ns)
assert(loadfile(lfs_cwd .. "/Data/Prices.lua"))("Blackthornes_TS", ns)
assert(loadfile(lfs_cwd .. "/Logic/Cost.lua"))("Blackthornes_TS", ns)
assert(loadfile(lfs_cwd .. "/Logic/Profit.lua"))("Blackthornes_TS", ns)
assert(loadfile(lfs_cwd .. "/Logic/MyAuctions.lua"))("Blackthornes_TS", ns)

local Prices, Profit, MyAuctions = ns.Prices, ns.Profit, ns.MyAuctions

local perDay
Prices.GetUnitsSoldPerDay = function() return perDay end

local demand
ns.Demand = { Get = function() return demand end }


local Util = ns.Util
local mine = {}
Prices.GetMyLimits = function() return nil end
Prices.GetMine = function(_, itemID)
    local entry = mine[itemID]
    if entry then return entry[1], entry[2] end
end

-- One rival listing at `cheapest`, the scans' average at `market`.
local function Scan(itemID, cheapest, market, ladder)
    Prices:Record(itemID, market, cheapest, 50, clock, cheapest, nil, nil, ladder)
end

local function Reset()
    settings = {
        undercutCopper = 0,
        auctionCut = 0.05,
        minProfit = 0,
        staleAfterSeconds = 48 * 3600,
        overcutting = false,
    }
    commodityStatus = { [SILK] = true, [BAG] = false }
    for key in pairs(priceTable) do priceTable[key] = nil end
    for key in pairs(mine) do mine[key] = nil end
    perDay, demand = 40, nil
    clock = 2000000
    Util.wholeSilverOnly = nil
end

local failures = 0
local function check(label, got, expected)
    local ok = got == expected
    if not ok then failures = failures + 1 end
    print(("  %-58s %-10s %s"):format(label, tostring(got), ok and "ok" or
        ("FAILED, expected " .. tostring(expected))))
end


print("")
print("the start")
Reset()
check("Config starts on cheapest", (function()
    local text = io.open(lfs_cwd .. "/Core/Config.lua"):read("*a")
    return text:match('listAt = "(%a+)"')
end)(), "cheapest")
Scan(SILK, 10400, 12000)
do
    local price, basis = Profit:ChoosePostPrice(SILK)
    check("no listAt saved: matches the cheapest", price, 10400)
    check("as a match", basis, "match")
end
settings.listAt = "cheapest"
check("Cheapest Listing: matches the cheapest", (Profit:ChoosePostPrice(SILK)), 10400)
settings.undercutCopper = 5
check("Cheapest Listing still undercuts", (Profit:ChoosePostPrice(SILK)), 10395)

print("")
print("average price")
Reset()
settings.listAt = "average"
Scan(SILK, 10400, 12000)
do
    local price, basis, why = Profit:ChoosePostPrice(SILK)
    check("lists at the average", price, 12000)
    check("as average", basis, "average")
    check("says why", why, "Average price from your scans")
    check("the Sell list's price too", (ns.Profit:ChoosePostPrice(SILK, nil, nil, true)), 12000)
end
settings.undercutCopper = 5
check("Undercut By does not lower it", (Profit:ChoosePostPrice(SILK)), 12000)

Reset()
settings.listAt = "average"
Scan(SILK, 3850, 3100)
do
    local price, basis = Profit:ChoosePostPrice(SILK)
    check("the cheapest is higher: lists at the cheapest", price, 3850)
    check("as a match", basis, "match")
end
settings.undercutCopper = 5
check("never under the cheapest, even with Undercut By", (Profit:ChoosePostPrice(SILK)), 3850)

Reset()
settings.listAt = "average"
Scan(SILK, 10400, 12000)
do
    local realGet = Prices.GetValue
    Prices.GetValue = function(self, itemID, which)
        if which == "market" then return nil end
        return realGet(self, itemID, which)
    end
    check("no average yet: the usual match", (Profit:ChoosePostPrice(SILK)), 10400)
    check("and its basis", select(2, Profit:ChoosePostPrice(SILK)), "match")
    Prices.GetValue = realGet
end

print("")
print("item auctions")
Reset()
settings.listAt = "average"
Scan(BAG, 82000, 95037)
check("lists at the average to the copper", (Profit:ChoosePostPrice(BAG)), 95037)
Util.wholeSilverOnly = true
-- Era's auction house takes copper: no whole silver rounding.
check("Era keeps the copper", (Profit:ChoosePostPrice(BAG)), 95037)
Reset()
settings.listAt = "average"
Util.wholeSilverOnly = true
Scan(BAG, 82037, 82010)
check("cheapest higher: never under it", (Profit:ChoosePostPrice(BAG)), 82037)

print("")
print("your own prices win")
Reset()
settings.listAt = "average"
Scan(SILK, 10400, 12000)
mine[SILK] = { 9000, "use" }
check("your own price on the Prices tab", (Profit:ChoosePostPrice(SILK)), 9000)
mine[SILK] = { 15000, "floor" }
check("your least price lifts it", (Profit:ChoosePostPrice(SILK)), 15000)
mine[SILK] = { 11000, "floor" }
check("a least price under the average leaves it", (Profit:ChoosePostPrice(SILK)), 12000)

print("")
print("overcutting")
Reset()
settings.overcutting = true
settings.undercutCopper = 1
local BOOK = { 8200, 2, 8450, 3, 8600, 4, 9490, 60, 9500, 40, 9800, 20 }
Scan(SILK, 8200, 9200, BOOK)
check("Cheapest Listing: overcuts as before", select(2, Profit:ChoosePostPrice(SILK)), "overcut")
settings.listAt = "average"
check("Average Price: Overcutting is off", Profit:Overcutting(), false)
check("lists at the average", (Profit:ChoosePostPrice(SILK)), 9200)
check("as average", select(2, Profit:ChoosePostPrice(SILK)), "average")
check("Post at Minimum Profit can raise it", Profit.RIVAL_BASES.average, true)

time, GetTime, CreateFrame, C_Item = savedTime, savedGetTime, savedCreateFrame, savedItem

print("")
assert(failures == 0, failures .. " list at check(s) failed")
print("all list at checks passed")
