-- A craft whose item has never been scanned shows no profit in the queue.
--
-- On Discord (2026-12-04): Tooled Leather Epaulets, never scanned, showed
-- 8g 75s 97c each in the craft pane and the queue, while its tooltip said
-- Profit Now -19g at the vendor price. With no scan, Profit:Analyse prices
-- the item at its materials plus the markup ("derived"), so its profit is
-- only ever the markup less the cut: a guess, not money anyone pays.
--
-- What must hold:
--   1. The queue row, the footer and Gold per Hour leave a guessed price
--      out, as they do a craft with no price, and the footer says some
--      crafts are left out.
--   2. Its materials still count toward the queue's cost.
--   3. Once scanned, its profit counts again.
--
-- Drives the real Cost.lua and Queue.lua.

local ns = {}
ns.NewModule = function(name) local m = {}; ns[name] = m; return m end
ns.RegisterCommand = function() end
ns.RegisterEvent = function() end
ns.Print, ns.PrintRaw, ns.Debug, ns.Warn = function() end, function() end, function() end, function() end
ns.Util = { GetVendorSellPrice = function() return 150 end }

time = time or os.time

local EPAULETS, LEATHER = 5964, 4234

ns.Config = { Get = function() return nil end, GetCharacterKey = function() return "me" end }

local recipes = {
    [20] = { recipeID = 20, outputItemID = EPAULETS, quantityMin = 1, quantityMax = 1,
             reagents = { { itemID = LEATHER, quantity = 10 } } },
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

local auction = { [LEATHER] = 100 }
ns.Prices = { GetValue = function(_, id) return auction[id] end }
ns.Vendor = { GetUnitPrice = function() return nil end, IsLimited = function() return false end }

assert(loadfile(lfs_cwd .. "/Logic/Cost.lua"))("Blackthornes_TS", ns)
assert(loadfile(lfs_cwd .. "/Logic/Queue.lua"))("Blackthornes_TS", ns)

-- Ten leather at 1s: 10s to make. Never scanned, Profit:Analyse lists it at
-- 15s (50% markup) and counts 15s less the 5% cut less 10s as profit.
local scanned = false
local function Analyse(_, recipeID)
    local cost = ns.Cost:GetCraftCost(recipeID)
    local sale = scanned and 2000 or 1500
    return { priceable = true, recipeID = recipeID, totalCost = cost.total,
             profit = sale * 0.95 - cost.total, via = "auction",
             priceDerived = (not scanned) or nil }
end
ns.Profit = { Analyse = Analyse, Counted = function(self, id) return Analyse(self, id) end }
ns.CraftTime = { GetCast = function() return 3 end }

local Queue = ns.Queue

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
Queue:Add(20, 2)
local _, row = Queue:Find(20)

print("\nnever scanned")
check("the row shows no profit", Queue:GetEntryCosts()[row].profit, nil)
check("its materials still count", Queue:GetEntryCosts()[row].cost, 2000)
local totals = Queue:GetTotals()
check("the footer leaves it out", totals.profit, 0)
check("and says a craft is left out", totals.priceable, false)
check("Gold per Hour leaves it out", (Queue:EntryEarns(row)), nil)
check("the Queue tab is told not to count it", Queue.ProfitCounts(Queue:EntryProfit(row)), false)

print("\nonce scanned")
scanned = true
check("the row counts it again", Queue:GetEntryCosts()[row].profit, 2 * (1900 - 1000))
check("so does the footer", Queue:GetTotals().profit, 2 * 900)
check("the Queue tab counts it", Queue.ProfitCounts(Queue:EntryProfit(row)), true)

print(("\n%d check(s) passed\n"):format(checks))
