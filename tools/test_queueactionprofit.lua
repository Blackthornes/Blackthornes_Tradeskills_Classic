-- A queue row's profit follows the way picked on its AH / DE / Vendor
-- button.
--
-- On Discord (2026-11-30): Clam Chowder x100, the row's button flipped
-- from AH to Vendor, and the profit stayed 52s 55c both ways. The button
-- only changed how made items get marked; the row, the footer and Gold per
-- Hour always counted the Profit: choice from My Crafts.
--
-- What must hold:
--   1. A row nobody picked counts as before (Profit:Counted).
--   2. Picked by hand, the row, the footer and Gold per Hour count the way
--      picked.
--   3. A right-click back to the best counts as before again.
--   4. A sub-craft still earns nothing of its own.
--
-- Drives the real Cost.lua, Queue.lua and QueueActions.lua.

local ns = {}
ns.NewModule = function(name) local m = {}; ns[name] = m; return m end
ns.RegisterCommand = function() end
ns.RegisterEvent = function() end
ns.Print, ns.PrintRaw, ns.Debug, ns.Warn = function() end, function() end, function() end, function() end
ns.Util = { GetVendorSellPrice = function() return 25 end }

time = time or os.time

local CHOWDER, CLAM, WATER = 5527, 5504, 159

ns.Config = { Get = function() return nil end, GetCharacterKey = function() return "me" end }

local recipes = {
    [10] = { recipeID = 10, outputItemID = CHOWDER, quantityMin = 1, quantityMax = 1,
             reagents = { { itemID = CLAM, quantity = 1 }, { itemID = WATER, quantity = 1 } } },
}
ns.Recipes = {
    Get = function(_, id) return recipes[id] end,
    GetAny = function(_, id) return recipes[id] end,
    GetAll = function() return recipes end,
}

ns.Inventory = {
    GetBagCount = function() return 0 end,
    GetBankCount = function() return 0 end,
    GetMailCount = function() return 0 end,
    GetOwnedCount = function() return 0 end,
    GetAltTotal = function() return 0 end,
}

local auction = { [CLAM] = 10 }
ns.Prices = { GetValue = function(_, id) return auction[id] end }
ns.Vendor = {
    GetUnitPrice = function(_, id) return id == WATER and 5 or nil end,
    IsLimited = function() return false end,
}

assert(loadfile(lfs_cwd .. "/Logic/Cost.lua"))("Blackthornes_TS", ns)
assert(loadfile(lfs_cwd .. "/Logic/Queue.lua"))("Blackthornes_TS", ns)
assert(loadfile(lfs_cwd .. "/Logic/QueueActions.lua"))("Blackthornes_TS", ns)

-- One chowder costs 15c. The auction house pays 80c after its cut, a vendor
-- 25c. Profit: is Best, so the row counts the auction house.
local SALE = { auction = 80, vendor = 25 }
local method = nil   -- what Profit:Counted passes: nil for Best here
local function Analyse(_, recipeID, _, how)
    local cost = ns.Cost:GetCraftCost(recipeID)
    if not cost or not cost.priceable then return { priceable = false } end
    local ways = {}
    for way, sale in pairs(SALE) do ways[way] = { profit = sale - cost.total } end
    local via = (how == nil or how == "best") and "auction" or how
    if not ways[via] then return { priceable = false, ways = ways } end
    return { priceable = true, recipeID = recipeID, totalCost = cost.total,
             profit = ways[via].profit, via = via, ways = ways }
end
ns.Profit = {
    Analyse = Analyse,
    Counted = function(self, recipeID) return Analyse(self, recipeID, nil, method) end,
}
ns.CraftTime = { GetCast = function() return 3 end }

local Queue, Actions = ns.Queue, ns.QueueActions

local checks = 0
local function check(label, got, want)
    checks = checks + 1
    if got ~= want then
        error(("FAILED: %s (got %s, wanted %s)"):format(label, tostring(got), tostring(want)), 2)
    end
    print(("  ok  %s"):format(label))
end

ns.db = { queue = {} }
ns.Cost:InvalidateIndex()
Queue:Add(10, 100)
local _, row = Queue:Find(10)

print("\nleft on whichever pays most")
check("the button says AH", (Actions:Get(row)), "auction")
check("the row counts the auction house", Queue:GetEntryCosts()[row].profit, 100 * 65)
check("so does the footer", Queue:GetTotals().profit, 100 * 65)

print("\npicked Vendor by hand")
Actions:Cycle(row)
check("the button says Vendor", (Actions:Get(row)), "vendor")
check("the row counts the vendor", Queue:GetEntryCosts()[row].profit, 100 * 10)
check("so does the footer", Queue:GetTotals().profit, 100 * 10)
local earned, perHour = Queue:EntryEarns(row)
check("Gold per Hour counts the vendor", earned, 100 * 10)
check("an hour of it", perHour, math.floor(1000 / 300 * 3600 + 0.5))
check("the hover's one craft", Queue:EntryProfit(row).profit, 10)

print("\nright-click back to the best")
Actions:Set(row, nil)
check("the row counts the auction house again", Queue:GetEntryCosts()[row].profit, 100 * 65)

-- Era has no Profit: choice (Profit:Counted), so the picked-by-hand
-- case under a Vendor default is not tested here.

print(("\n%d check(s) passed\n"):format(checks))
