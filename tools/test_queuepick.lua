-- Click a queued craft to see only its materials (a player asked,
-- 2026-12-04). Drives the real Cost.lua and Queue.lua, then the pick in
-- UI/Tab_Queue.lua.
--
-- What must hold:
--   1. A picked craft's list holds only its own materials, need for its
--      own count, and have is everything owned, as if it were the only craft.
--   2. A sub-craft on the queue that makes its material comes with it, cut
--      to its share, so the bag lists the wool and not the bolts.
--   3. A craft not on the queue gives no list.
--   4. The whole queue's list is unchanged.
--   5. A click picks a row, a second click on it puts all back, and a pick
--      whose craft left the queue is dropped.

local ns = {}
ns.NewModule = function(name) local m = ns[name] or {}; ns[name] = m; return m end
ns.RegisterCommand = function() end
ns.RegisterEvent = function() end
ns.Print, ns.PrintRaw, ns.Debug, ns.Warn = function() end, function() end, function() end, function() end
time = time or os.time

local BAG, CAPE, BOLT, WOOL, DYE, THREAD = 5000, 5001, 2997, 2592, 3825, 2321
local ELIXIR, HERB, VIAL = 6000, 6001, 6002

ns.Util = { IsBoundOnPickup = function() return false end }
local settings = { valueOwnedMaterials = true, suggestOtherCharacters = false }
ns.Config = {
    Get = function(_, key) return settings[key] end,
    GetCharacterKey = function() return "Player-ME" end,
}

local RECIPES = {
    [10] = { recipeID = 10, name = "Woolen Reagent Bag", outputItemID = BAG, quantityMin = 1, quantityMax = 1,
        reagents = { { itemID = BOLT, quantity = 3 }, { itemID = DYE, quantity = 1 }, { itemID = THREAD, quantity = 1 } } },
    [11] = { recipeID = 11, name = "Woolen Cape", outputItemID = CAPE, quantityMin = 1, quantityMax = 1,
        reagents = { { itemID = BOLT, quantity = 2 }, { itemID = THREAD, quantity = 1 } } },
    [20] = { recipeID = 20, name = "Bolt of Woolen Cloth", outputItemID = BOLT, quantityMin = 1, quantityMax = 1,
        reagents = { { itemID = WOOL, quantity = 3 } } },
    [30] = { recipeID = 30, name = "Elixir of the Mongoose", outputItemID = ELIXIR, quantityMin = 1, quantityMax = 1,
        reagents = { { itemID = HERB, quantity = 2 }, { itemID = VIAL, quantity = 1 } } },
}
ns.Recipes = {
    GetAll = function() return RECIPES end,
    GetAny = function(_, id) return RECIPES[id], "Player-ME" end,
    GetCharacterName = function() return "Blackthornes Wither" end,
    GetCharacters = function() return { { key = "Player-ME", name = "Blackthornes Wither" } } end,
}

local bags = { [VIAL] = 12, [HERB] = 6, [THREAD] = 1 }
ns.Inventory = {
    GetBagCount = function(_, id) return bags[id] or 0 end,
    GetBankCount = function() return 0 end,
    GetMailCount = function() return 0 end,
    GetOwnedCount = function(_, id) return bags[id] or 0 end,
    GetAltTotal = function() return 0 end,
}
local auction = { [BOLT] = 1030, [WOOL] = 295, [DYE] = 4885, [HERB] = 4500, [VIAL] = 20 }
ns.Prices = { GetValue = function(_, id) return auction[id] end }
ns.Vendor = {
    GetUnitPrice = function(_, id) return id == THREAD and 90 or nil end,
    IsLimited = function() return false end,
}

assert(loadfile(lfs_cwd .. "/Logic/Cost.lua"))("Blackthornes_TS", ns)
assert(loadfile(lfs_cwd .. "/Logic/Queue.lua"))("Blackthornes_TS", ns)
ns.Profit = { Analyse = function() return { priceable = false } end }

local Queue, Cost = ns.Queue, ns.Cost

local failures = 0
local function check(label, got, want)
    if got == want then
        print("  ok   " .. label)
    else
        failures = failures + 1
        print(string.format("  FAIL %s: got %s, want %s", label, tostring(got), tostring(want)))
    end
end

local function line(list, itemID)
    for _, l in ipairs(list or {}) do
        if l.itemID == itemID then return l end
    end
end

local function entryFor(recipeID, sub)
    for _, entry in ipairs(Queue:GetAll()) do
        if entry.recipeID == recipeID and (entry.isDependency or false) == (sub or false) then return entry end
    end
end

Cost:InvalidateIndex()
ns.db = { queue = {}, characters = { ["Player-ME"] = { recipes = RECIPES } } }
Queue:Add(30, 5)   -- 10 herbs, 5 vials
Queue:Add(10, 2)   -- 6 bolts
Queue:Add(11, 1)   -- 2 bolts
-- A second craft that shares the vials: the whole queue needs 15 of them.
RECIPES[31] = { recipeID = 31, name = "Elixir of Agility", outputItemID = 6003, quantityMin = 1, quantityMax = 1,
    reagents = { { itemID = VIAL, quantity = 1 } } }
Queue:Add(31, 10)

local all = Queue:GetShoppingList()
check("4. the whole queue needs 15 vials", line(all, VIAL) and line(all, VIAL).needed, 15)
check("4. and is short 3", line(all, VIAL) and line(all, VIAL).shortfall, 3)
local subBolt = entryFor(20, true)
check("the bolts are a sub-craft for both", subBolt and subBolt.quantity, 8)

print("\npicked: the elixir")
local elixir = Queue:ShoppingListFor(entryFor(30))
check("1. a list comes back", type(elixir), "table")
check("1. two materials only", elixir and #elixir, 2)
check("1. 10 herbs needed", line(elixir, HERB) and line(elixir, HERB).needed, 10)
check("1. 6 herbs owned", line(elixir, HERB) and line(elixir, HERB).have, 6)
check("1. 4 herbs short", line(elixir, HERB) and line(elixir, HERB).shortfall, 4)
check("1. 5 vials for it", line(elixir, VIAL) and line(elixir, VIAL).needed, 5)
check("1. every vial owned counts", line(elixir, VIAL) and line(elixir, VIAL).have, 12)
check("1. no vials to buy for it", line(elixir, VIAL) and line(elixir, VIAL).shortfall, 0)
check("1. nothing of the bag's", line(elixir, DYE), nil)

print("\npicked: the bag")
local bag = Queue:ShoppingListFor(entryFor(10))
check("2. no bolts to buy, they are made", line(bag, BOLT), nil)
check("2. its share of the bolts' wool: 6 bolts, 18 wool", line(bag, WOOL) and line(bag, WOOL).needed, 18)
check("2. its dye", line(bag, DYE) and line(bag, DYE).needed, 2)
check("2. its thread", line(bag, THREAD) and line(bag, THREAD).needed, 2)
local cape = Queue:ShoppingListFor(entryFor(11))
check("2. the cape gets the rest of the wool", line(cape, WOOL) and line(cape, WOOL).needed, 6)
local bolts = Queue:ShoppingListFor(subBolt)
check("2. the sub-craft picked alone: all its wool", line(bolts, WOOL) and line(bolts, WOOL).needed, 24)

print("\nnot on the queue")
check("3. no list", Queue:ShoppingListFor({ recipeID = 10, quantity = 2 }), nil)
check("3. nothing picked, no list", Queue:ShoppingListFor(nil), nil)
check("4. the whole list is still whole", #Queue:GetShoppingList(), #all)

-- The pick, from UI/Tab_Queue.lua.
print("\nthe click")
local function Stub()
    return setmetatable({}, { __index = function() return function() return Stub() end end })
end
local savedCF, savedUI, savedGT = CreateFrame, UIParent, GameTooltip
CreateFrame, UIParent, GameTooltip = function() return Stub() end, Stub(), Stub()
ns.Columns = { Register = function() end }
ns.L = false
local chunk = assert(loadfile(lfs_cwd .. "/UI/Tab_Queue.lua"))
pcall(chunk, "Blackthornes_TS", setmetatable(ns, { __index = function() return Stub() end }))
setmetatable(ns, nil)
CreateFrame, UIParent, GameTooltip = savedCF, savedUI, savedGT

local Pick = ns.QueuePick
check("5. the pick loaded", type(Pick), "table")
if type(Pick) == "table" then
    local rows = Queue:GetAll()
    local first = entryFor(30)
    check("5. nothing picked at first", Pick.Find(rows), nil)
    Pick.Toggle(first)
    check("5. a click picks it", Pick.Find(rows), first)
    check("5. a sub-craft of the same recipe is another row",
        Pick.Key({ recipeID = 30, isDependency = true }) ~= Pick.Key(first), true)
    -- The queue's rows built anew (a redraw): the pick follows its craft.
    local copy = { recipeID = first.recipeID, quantity = first.quantity, crafter = first.crafter }
    check("5. found again after a redraw", Pick.Find({ copy }), copy)
    Pick.Toggle(first)
    check("5. a second click puts all back", Pick.Find(rows), nil)
    Pick.Toggle(first)
    check("5. gone from the queue, the pick is dropped", Pick.Find({ entryFor(10) }), nil)
    check("5. and stays dropped", Pick.Find(rows), nil)
    Pick.Toggle(first)
    Pick.Clear()
    check("5. Show All puts all back", Pick.Find(rows), nil)
end

if failures > 0 then error(failures .. " check(s) failed") end
