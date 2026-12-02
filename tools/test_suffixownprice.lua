-- A random green with nothing listed is priced from its own suffix alone,
-- as if each suffix were its own item (the owner, 2026-12-02).
--
-- A player's report: random greens looked worth a lot on the Sell list but
-- sold for about what a vendor pays. With nothing listed, the list used the
-- item's market price, which mixes every suffix together. In the owner's
-- own save one green showed 18g 66s while its only suffix was listed at
-- 5g 89s, and the dearest suffix of an item ran about 10 times the cheapest.
--
-- What must hold, with nothing listed:
--   1. A copy whose suffix has a price of its own lists at that price.
--   2. A copy whose suffix has no price of its own has no price, never the
--      item's mix (the row then asks for a scan, as any unpriced item does).
--   3. A price the player set on that suffix still wins.
--   4. A plain copy, with no suffix, keeps the item's price.

local passed, failed = 0, 0
local function check(label, condition)
    if condition then passed = passed + 1 else failed = failed + 1 end
    print(("  %s  %s"):format(condition and "ok" or "WRONG", label))
end

local savedTime, savedGetTime, savedItem, savedGetItemInfo, savedLocale =
    time, GetTime, C_Item, GetItemInfo, GetLocale
local now = 1000000
time = function() return now end
GetTime = function() return now end
GetLocale = function() return "enUS" end

local VEST, MONKEY_KEY, EAGLE_KEY = 8211, 14327, 14304
local MONKEY_BONUS, EAGLE_BONUS, BEAR_BONUS = 12731, 12722, 12760
local BONUS_NAME = { [MONKEY_BONUS] = " of the Monkey", [EAGLE_BONUS] = " of the Eagle", [BEAR_BONUS] = " of the Bear" }

-- Era's link shape: the suffix ID sits in the link's own suffix field.
local SUFFIX_OF = { [MONKEY_BONUS] = MONKEY_KEY, [EAGLE_BONUS] = EAGLE_KEY, [BEAR_BONUS] = 14400 }
local NAME_OF = {}
for bonus, key in pairs(SUFFIX_OF) do NAME_OF[key] = BONUS_NAME[bonus] end
local function Link(bonus)
    return ("|cff1eff00|Hitem:%d::::::%s:0:40|h[Wild Leather Vest%s]|h|r"):format(
        VEST, bonus and tostring(SUFFIX_OF[bonus]) or "", bonus and BONUS_NAME[bonus] or "")
end

C_Item = {
    GetItemInfo = function(item)
        if type(item) == "number" then return "Wild Leather Vest" end
        local key = tonumber(item:match("item:%d+::::::(%d+)"))
        return "Wild Leather Vest" .. (key and NAME_OF[key] or "")
    end,
}
GetItemInfo = C_Item.GetItemInfo

local ns = {}
ns.COLORS = setmetatable({}, { __index = function() return "ffffffff" end })
ns.NewModule = function(name) local m = {}; ns[name] = m; return m end
ns.RegisterCommand = function() end
ns.RegisterEvent = function() return true end
ns.Print, ns.PrintRaw, ns.Debug, ns.Warn = function() end, function() end, function() end, function() end

assert(loadfile(lfs_cwd .. "/Core/Util.lua"))("Blackthornes_TS", ns)

local settings = { undercutCopper = 1, auctionCut = 0.05, expectedRelists = 1, minProfit = 0 }
local priceTable = {}
ns.Config = {
    Get = function(_, key) return settings[key] end,
    GetPriceTable = function() return priceTable end,
    GetRealmKey = function() return "TestRealm" end,
}
ns.db = {}
assert(loadfile(lfs_cwd .. "/Data/Prices.lua"))("Blackthornes_TS", ns)
local Prices = ns.Prices

-- The player's own prices, by suffix (nil key for the item).
local mine = {}
Prices.GetMine = function(_, _, suffix)
    local entry = mine[suffix or 0]
    if not entry then return nil end
    return entry[1], entry[2], suffix ~= nil or nil
end

ns.Scanner = {
    IsCommodity = function() return false end,
    GetCommodityStatus = function() return false end,
}
ns.Cost = {
    FindRecipeForItem = function() return nil end,
    FindAnyRecipeForItem = function() return nil end,
    GetCraftCost = function() return nil end,
}
ns.Recipes = { GetAny = function() return nil end }
ns.Posting = { MIN_DEPOSIT = 1, GetCachedUnitDeposit = function() return nil end }
assert(loadfile(lfs_cwd .. "/Logic/Profit.lua"))("Blackthornes_TS", ns)
local Profit = ns.Profit

-- The vest's last scan: 30g for the item, its Monkey and Eagle listings
-- seen, and nothing up now (no rival anywhere).
Prices:Record(VEST, 300000, 250000, 6, now, 250000, nil)
Prices:RecordSuffix(VEST, MONKEY_KEY, 90000, 85000, 85000, 2, now)
Prices:RecordSuffix(VEST, EAGLE_KEY, 12000, 11000, 11000, 4, now)
Prices:RecordEmpty(VEST, now)
priceTable[VEST].suffixes[MONKEY_KEY].rival = nil
priceTable[VEST].suffixes[EAGLE_KEY].rival = nil

local MONKEY, EAGLE, BEAR, PLAIN = Link(MONKEY_BONUS), Link(EAGLE_BONUS), Link(BEAR_BONUS), Link(nil)

print("\nnothing listed")

check("no rival for Eagle", Prices:GetLinkValue(EAGLE, "rival") == nil)

local price = Profit:ChoosePostPrice(VEST, nil, EAGLE, true)
check("Eagle lists at its own 1g 20s, not the item's 30g", price == 12000)

price = Profit:ChoosePostPrice(VEST, nil, MONKEY, true)
check("Monkey lists at its own 9g", price == 90000)

price = Profit:ChoosePostPrice(VEST, nil, BEAR, true)
check("a suffix with no price of its own has no price", price == nil)

price = Profit:ChoosePostPrice(VEST, nil, PLAIN, true)
check("a plain copy keeps the item's 30g", price == 300000)

print("\nthe player's own price")

mine[MONKEY_KEY] = { 50000, "use" }
check("a price set on the suffix wins", Profit:ChoosePostPrice(VEST, nil, MONKEY, true) == 50000)
mine[MONKEY_KEY] = nil

print("\nthe lookup alone")

check("own suffix price", Prices:GetSuffixOwnValue(EAGLE, "market") == 12000)
check("never the item's", Prices:GetSuffixOwnValue(BEAR, "market") == nil)
check("a plain copy is not a suffix", Prices:GetSuffixOwnValue(PLAIN, "market") == nil)

time, GetTime, C_Item, GetItemInfo, GetLocale = savedTime, savedGetTime, savedItem, savedGetItemInfo, savedLocale

print(("\n%d passed, %d failed"):format(passed, failed))
if failed > 0 then error(("%d check(s) failed"):format(failed)) end
