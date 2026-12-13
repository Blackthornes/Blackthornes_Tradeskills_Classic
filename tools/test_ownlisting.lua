-- A new listing never goes above your own cheapest one up now (a player's
-- report, 2026-11-30). A writ they listed at 5g, then dropped to 75s, was
-- still offered at 5g: their own auctions are left out of the price to
-- undercut, so with only theirs up it fell back on the usual price, which
-- the old 5g listings had set. With others at 1g 50s it matched them, a
-- copper over their own 1g 49s 99c.
--
-- (The world below is the same as tools/test_derivedprice.lua's.)
--
-- The house rule: no auction price for a craft means its price is a markup over
-- what its materials are worth -- 50% by default, adjustable in Settings.
--
-- The whole point of the rule is that it produces a number where there was
-- none, so the things worth guarding are the edges around it: that a real
-- scanned price always beats it, that it never becomes one, that an item
-- auction still gets a price the server will take, and that the materials are
-- valued at what they are worth rather than at what is left to pay for them.

local ns = {}
ns.COLORS = setmetatable({}, {__index = function() return "ffffffff" end})
ns.NewModule = function(name) local m = {}; ns[name] = m; return m end
ns.RegisterCommand = function() end
ns.RegisterEvent = function() end
ns.Print, ns.PrintRaw, ns.Debug, ns.Warn = function() end, function() end, function() end, function() end

-- Core/Util.lua builds a worker frame at load time; it only has to exist.
CreateFrame = function()
    local frame = {}
    for _, name in ipairs({ "SetScript", "Show", "Hide", "SetPoint", "SetSize" }) do
        frame[name] = function() end
    end
    return frame
end

GetTime = function() return os.clock() end
time = time or os.time

--------------------------------------------------------------------------------
-- The world this test describes
--------------------------------------------------------------------------------

local POTION = 3928         -- a commodity: sells by the unit, takes copper
local BELT   = 7357         -- an item auction: whole silver only
local HERB   = 2453         -- a reagent
local VIAL   = 3371         -- a second reagent

local POTION_RECIPE, BELT_RECIPE = 101, 102

local settings, bags, vendorSells

local recipes = {
    [POTION_RECIPE] = {
        recipeID = POTION_RECIPE, name = "Potion", outputItemID = POTION,
        quantityMin = 1, quantityMax = 1,
        reagents = { { itemID = HERB, quantity = 2 }, { itemID = VIAL, quantity = 1 } },
    },
    [BELT_RECIPE] = {
        recipeID = BELT_RECIPE, name = "Belt", outputItemID = BELT,
        quantityMin = 1, quantityMax = 1,
        reagents = { { itemID = HERB, quantity = 3 } },
    },
}

ns.Config = {
    Get = function(_, key) return settings[key] end,
    GetCharacterKey = function() return "Tester-Realm" end,
}

ns.Recipes = {
    GetAll = function() return recipes end,
    GetAny = function(_, recipeID) return recipes[recipeID], "Tester-Realm" end,
    Get = function(_, recipeID) return recipes[recipeID] end,
    GetCharacterName = function() return "Tester" end,
}

ns.Inventory = {
    GetBagCount = function(_, itemID) return bags[itemID] or 0 end,
    GetCharacterBagCount = function(_, _, itemID) return bags[itemID] or 0 end,
    GetBankCount = function() return 0 end,
    GetOwnedCount = function(_, itemID) return bags[itemID] or 0 end,
    GetAltTotal = function() return 0 end,
}

-- What a merchant CHARGES for a reagent. Nothing is sold by one here, so the
-- reagent prices below are the auction house's alone.
ns.Vendor = { GetUnitPrice = function() return nil end }

-- Commodity status: true, false, or nil for never held and never searched.
local commodityStatus = {}
ns.Scanner = {
    GetCommodityStatus = function(_, itemID) return commodityStatus[itemID] end,
    IsCommodity = function(_, itemID) return commodityStatus[itemID] == true end,
}

ns.Posting = { GetCachedUnitDeposit = function() return nil end }

-- Your auctions as the game last showed them to this character: nil until
-- read, then { [itemID] = listings up }.
local ownReading

ns.Auctions = {
    GetRoom = function() return nil, 0, 0, 0, nil, 0 end,
    GetPostedCount = function() return 0 end,
    HasOwnReading = function() return ownReading ~= nil end,
    GetOwnPostedCount = function(_, itemID) return ownReading and ownReading[itemID] or 0 end,
}

-- What a vendor PAYS, read by Util.GetVendorSellPrice through the client's
-- own item cache. sellPrice is the eleventh return.
C_Item = {
    GetItemInfo = function(itemID)
        return "item", "link", 1, 1, 1, "", "", 1, "", "", vendorSells[itemID]
    end,
}

local priceTable = {}
ns.Config.GetPriceTable = function() return priceTable end

assert(loadfile(lfs_cwd .. "/Core/Util.lua"))("Blackthornes_TS", ns)
assert(loadfile(lfs_cwd .. "/Data/Prices.lua"))("Blackthornes_TS", ns)
assert(loadfile(lfs_cwd .. "/Logic/Cost.lua"))("Blackthornes_TS", ns)
assert(loadfile(lfs_cwd .. "/Logic/Profit.lua"))("Blackthornes_TS", ns)

local Util, Prices, Cost, Profit = ns.Util, ns.Prices, ns.Cost, ns.Profit

local function Reset()
    settings = {
        undercutCopper = 1,
        auctionCut = 0.05,
        expectedRelists = 1,
        minProfit = 0,
        staleAfterSeconds = 48 * 3600,
        valueOwnedMaterials = true,
        unscannedMarkupPercent = 50,
        priceUnscannedCrafts = true,
    }

    bags = {}
    vendorSells = {}
    Util._ForgetItemMemo()
    commodityStatus = { [POTION] = true, [BELT] = false }

    for key in pairs(priceTable) do priceTable[key] = nil end

    Cost:InvalidateIndex()
end

--------------------------------------------------------------------------------

local failures = 0

local function check(label, got, expected)
    local ok = got == expected
    if not ok then failures = failures + 1 end
    print(("  %-58s %-10s %s"):format(label, tostring(got), ok and "ok" or
        ("FAILED, expected " .. tostring(expected))))
end


local WRIT, BRACERS = 7357, 3928    -- an item auction and a commodity
local SILVER, GOLD = 100, 10000

-- One look at the book. `browse` is a row from a search for many items at
-- once, which gives only the cheapest price and no steps.
local function Scan(itemID, market, rival, own, at, browse)
    local low = math.min(rival or own, own or rival)
    Prices:Record(itemID, market, low, 3, at or time(), rival, own, nil, not browse and { low, 3 } or nil)
end

local function ForSale(itemID, link)
    return Profit:ChoosePostPrice(itemID, nil, link, true)
end

--------------------------------------------------------------------------------
print("")
print("only your own listings are up, the usual price above them")

Reset()
settings.undercutCopper = 0
-- Their 5g listings, three scans, then dropped to 75s. A drop that big
-- waits for three scans to agree, so the usual price is still 5g.
for i = 3, 1, -1 do Scan(WRIT, 5 * GOLD, nil, 5 * GOLD, time() - i * 600) end
Scan(WRIT, 75 * SILVER, nil, 75 * SILVER)
check("the usual price is still 5g", Prices:GetValue(WRIT, "market"), 5 * GOLD)
do
    local price, basis, why = ForSale(WRIT)
    check("lists at your own 75s, not 5g", price, 75 * SILVER)
    check("and says it matches yours", basis, "yours")
    check("with the reason", why, Profit.YOURS_WHY)
end
check("the Profit tab keeps the usual price", (Profit:ChoosePostPrice(WRIT)), 5 * GOLD)

-- The same, checked in a search for the whole Sell list at once.
Reset()
settings.undercutCopper = 0
for i = 3, 1, -1 do Scan(WRIT, 5 * GOLD, nil, 5 * GOLD, time() - i * 600) end
Scan(WRIT, 75 * SILVER, nil, 75 * SILVER, nil, true)
check("checked with the whole list: still your 75s", (ForSale(WRIT)), 75 * SILVER)

--------------------------------------------------------------------------------
print("")
print("others sell for a copper more than your own")

Reset()
settings.undercutCopper = 0
Scan(BRACERS, 150 * SILVER, 150 * SILVER, 149 * SILVER + 99)
check("lists at your 1g 49s 99c", (ForSale(BRACERS)), 149 * SILVER + 99)

settings.undercutCopper = 1
Scan(WRIT, 150 * SILVER, 150 * SILVER, 120 * SILVER)
check("an item auction, undercut on: still yours", (ForSale(WRIT)), 120 * SILVER)

--------------------------------------------------------------------------------
print("")
print("left as it was")

Reset()
settings.undercutCopper = 1
Scan(BRACERS, 150 * SILVER, 150 * SILVER, 200 * SILVER)
check("your own above the others: undercuts them", (ForSale(BRACERS)), 150 * SILVER - 1)

Scan(BRACERS, 150 * SILVER, 150 * SILVER, nil)
check("none of yours up: undercuts them", (ForSale(BRACERS)), 150 * SILVER - 1)

Reset()
settings.listAt = "average"
Scan(WRIT, 3 * GOLD, 150 * SILVER, 120 * SILVER)
local avgPrice, avgBasis = ForSale(WRIT)
check("List At: Average Price lists higher on purpose", avgBasis, "average")
check("at the average", avgPrice, 3 * GOLD)

Reset()
settings.undercutCopper = 0
Scan(WRIT, 5 * GOLD, nil, 75 * SILVER)
do
    -- A Lowest Price of 2g set on the Prices tab.
    local real, limits = Prices.GetMine, Prices.GetMyLimits
    Prices.GetMine = function(_, itemID) if itemID == WRIT then return 2 * GOLD, "floor" end end
    Prices.GetMyLimits = function() return nil, nil end
    check("your Prices tab floor still wins", (ForSale(WRIT)), 2 * GOLD)
    Prices.GetMine, Prices.GetMyLimits = real, limits
end

Reset()
settings.undercutCopper = 0
Scan(WRIT, 5 * GOLD, nil, 75 * SILVER)
Prices:RecordSuffix(WRIT, "of the Monkey", 5 * GOLD, 5 * GOLD, nil, 1, time())
local monkey = "|cff1eff00|Hitem:7357::::::614:::::|h[Writ of the Monkey]|h|r"
if Prices.SuffixOf(monkey) then
    check("a random suffix is left alone", (ForSale(WRIT, monkey)) ~= 75 * SILVER, true)
end

--------------------------------------------------------------------------------
print("")
print("your listing is gone since the scan (the audit, 2026-12-07)")

-- A scan saw yours at 1g 20s and others at 1g 50s. Since then yours sold,
-- ran out or was cancelled, and the price stayed on record until the next
-- scan of that item. It held new listings at 1g 20s with "You have one
-- listed for less", though none was up.
Reset()
settings.undercutCopper = 1
Scan(BRACERS, 150 * SILVER, 150 * SILVER, 120 * SILVER, time() - 3 * 86400)
ownReading = {}
do
    local price, basis = ForSale(BRACERS)
    check("none of yours up now: undercuts the others", price, 150 * SILVER - 1)
    check("and does not say it matches yours", basis ~= "yours", true)
end

ownReading = { [BRACERS] = 1 }
check("still up: matches yours", (ForSale(BRACERS)), 120 * SILVER)

-- Your auctions not read yet for this character: the scan's word stands.
ownReading = nil
check("not read yet: matches yours as before", (ForSale(BRACERS)), 120 * SILVER)

print("")
if failures > 0 then
    error(("%d own-listing check(s) failed"):format(failures), 0)
end
print("PASS -- a new listing never goes above your own cheapest one")
