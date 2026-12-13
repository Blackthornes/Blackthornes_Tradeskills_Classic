-- A recipe that takes the item it makes (a player's report, 2026-12-12).
--
-- Engineering has two recipes that make a Goblin Mortar: Goblin Mortar
-- itself, and "The Mortar: Reloaded", which takes a Goblin Mortar. The item
-- tooltip's Costs Now took whichever recipe the index named last. Named
-- Reloaded, it priced a bought mortar plus the rest, and Profit Now showed
-- a loss while the Profit tab's Goblin Mortar row showed a profit.
--
--   1. No index names a recipe that takes its own item.
--   2. With both known, the tooltip's Profit Now is the Profit tab's.
--   3. With only Reloaded known, the tooltip shows no Profit Now.

local GLOBALS = { "CreateFrame", "GetTime", "time", "C_Item", "UIParent" }
local saved = {}
for _, key in ipairs(GLOBALS) do saved[key] = _G[key] end

local function noop() end

CreateFrame = function()
    return setmetatable({}, { __index = function(_, k)
        if type(k) == "string" and k:match("^%u") then return noop end
    end })
end
GetTime = function() return 1000 end
time = function() return 100000 end

local MORTAR, BAR, POWDER, TUBE = 10577, 3860, 10505, 10559
local MAKE, RELOAD = 12716, 13240

C_Item = { GetItemInfo = function(itemID)
    return "item " .. itemID, "link", 1, 1, 1, "", "", 1, "", "", itemID == MORTAR and 10 or 1
end }

local make = { recipeID = MAKE, name = "Goblin Mortar", outputItemID = MORTAR,
    quantityMin = 1, quantityMax = 1,
    reagents = { { itemID = TUBE, quantity = 2 }, { itemID = BAR, quantity = 4 },
        { itemID = POWDER, quantity = 5 } } }
local reload = { recipeID = RELOAD, name = "The Mortar: Reloaded", outputItemID = MORTAR,
    quantityMin = 1, quantityMax = 1,
    reagents = { { itemID = MORTAR, quantity = 1 }, { itemID = BAR, quantity = 1 },
        { itemID = POWDER, quantity = 3 } } }

local known = { [MAKE] = make, [RELOAD] = reload }

local settings = { undercutCopper = 1, auctionCut = 0.05, expectedRelists = 1, minProfit = 0,
    staleAfterSeconds = 48 * 3600, valueOwnedMaterials = true, unscannedMarkupPercent = 50,
    priceUnscannedCrafts = true }

local ns = {}
ns.COLORS = setmetatable({}, { __index = function() return "ffffffff" end })
ns.NewModule = function(name) local m = {}; ns[name] = m; return m end
ns.RegisterEvent = noop
ns.RegisterCommand = noop
ns.Print, ns.PrintRaw, ns.Debug, ns.Warn = noop, noop, noop, noop

local priceTable = {}
ns.Config = {
    Get = function(_, key) return settings[key] end,
    GetCharacterKey = function() return "Me" end,
    GetPriceTable = function() return priceTable end,
}
ns.Recipes = {
    GetAll = function() return known end,
    Get = function(_, id) return known[id] end,
    GetAny = function(_, id) return known[id], "Me" end,
    GetAccountWide = function() return known end,
    GetCharacterName = function() return "Me" end,
    IsDropped = function() return false end,
}
ns.Inventory = {
    GetBagCount = function() return 0 end, GetCharacterBagCount = function() return 0 end,
    GetBankCount = function() return 0 end, GetOwnedCount = function() return 0 end,
    GetAltTotal = function() return 0 end,
}
ns.Vendor = { GetUnitPrice = function() return nil end }
ns.Scanner = { GetCommodityStatus = function() return true end }
ns.Auctions = { GetRoom = function() return nil, 0, 0, 0, 0, 0 end }

assert(loadfile(lfs_cwd .. "/Core/Util.lua"))("Blackthornes_TS", ns)
assert(loadfile(lfs_cwd .. "/Data/Prices.lua"))("Blackthornes_TS", ns)
assert(loadfile(lfs_cwd .. "/Logic/Cost.lua"))("Blackthornes_TS", ns)
assert(loadfile(lfs_cwd .. "/Logic/Profit.lua"))("Blackthornes_TS", ns)
ns.Posting = { MIN_DEPOSIT = 1, GetCachedUnitDeposit = function() return 0 end }
ns.Util.GetItemLabel = function(itemID) return "item " .. itemID end
assert(loadfile(lfs_cwd .. "/Logic/CraftedCost.lua"))("Blackthornes_TS", ns)

local passed, failed = 0, 0
local function check(label, got, want)
    local ok = got == want
    if ok then passed = passed + 1 else failed = failed + 1 end
    print(string.format("  %-58s %-10s %s", label, tostring(got), ok and "ok" or
        ("WRONG, wanted " .. tostring(want))))
end

-- Tubes 20s, bars 5s, powder 2s: 70s a mortar made. A rival lists one
-- at 2g 88s 13c.
ns.Prices:Record(TUBE, 2000, 2000, 50, time(), 2000, nil)
ns.Prices:Record(BAR, 500, 500, 50, time(), 500, nil)
ns.Prices:Record(POWDER, 200, 200, 50, time(), 200, nil)
ns.Prices:Record(MORTAR, 28813, 28813, 3, time(), 28813, nil)

local Cost, Profit, CC = ns.Cost, ns.Profit, ns.CraftedCost

print("")
print("no index names a recipe that takes its own item")

-- Each order the index could meet them in.
for _, order in ipairs({ { RELOAD, MAKE }, { MAKE, RELOAD } }) do
    local list = {}
    for _, id in ipairs(order) do list[id] = known[id] end
    local was = ns.Recipes.GetAll
    ns.Recipes.GetAll = function() return list end
    Cost:InvalidateIndex()
    Cost:RebuildOutputIndex()
    check("this character's index names Goblin Mortar", Cost:FindRecipeForItem(MORTAR), MAKE)
    check("and so does the account's", Cost:FindAnyRecipeForItem(MORTAR), MAKE)
    if Cost.FindRecipeToMake then
        check("and the one for writs and favors", Cost:FindRecipeToMake(MORTAR), MAKE)
    end
    ns.Recipes.GetAll = was
end
local Takes = Cost.TakesItsOwnItem or function() return nil end
check("Reloaded takes its own item", Takes(reload), true)
check("Goblin Mortar does not", Takes(make), false)

if CC and CC.CostNow then
print("")
print("the tooltip's Profit Now is the Profit tab's")

Cost:InvalidateIndex()
local tab = Profit:Analyse(MAKE)
check("the tab costs Goblin Mortar at 70s", tab.costPerUnit, 7000)
check("the tooltip's Costs Now is the same", CC:CostNow(MORTAR), tab.costPerUnit)
local profitNow = CC:ProfitNowAt(MORTAR, tab.revenue)
check("Profit Now at the tab's price is the tab's profit",
    profitNow and math.floor(profitNow + 0.5), math.floor(tab.profit + 0.5))
check("a profit, not a loss", (profitNow or 0) > 0, true)

print("")
print("only Reloaded known: no Profit Now")

end

known = { [RELOAD] = reload }
Cost:InvalidateIndex()
check("nothing names a recipe for the mortar", Cost:FindAnyRecipeForItem(MORTAR), nil)
if CC and CC.CostNow then
check("so no cost now", CC:CostNow(MORTAR), nil)
local lines = CC:Lines(MORTAR)
local hasProfit = false
for _, line in ipairs(lines) do if line[1] == "Profit now" then hasProfit = true end end
check("and no Profit Now line", hasProfit, false)
end

for _, key in ipairs(GLOBALS) do _G[key] = saved[key] end

print("")
print(string.format("%d passed, %d failed", passed, failed))
if failed > 0 then error(failed .. " checks failed") end
