-- One craft's items landing in two bag updates.
--
-- A recipe that makes 2 per craft can put them in the bags one at a time,
-- when the stack there is full and the second goes to a new slot. Chat then
-- shows "You create: X" twice for that one craft. Each half was less than a
-- craft, so neither counted, and after 5 crafts of 5 queued one stayed on
-- the queue and the shopping list asked for its materials (a player's
-- report, 2026-12-04, Shadow Oil at 2 a craft).

local ns = {}
ns.NewModule = function(name) local m = {}; ns[name] = m; return m end
ns.RegisterCommand = function() end
ns.RegisterEvent = function() end
local printed = {}
ns.Print = function(text) printed[#printed + 1] = text end
ns.PrintRaw, ns.Debug, ns.Warn = function() end, function() end, function() end
ns.Util = {}

time = time or os.time
local clock = 100
local savedGetTime = GetTime
GetTime = function() return clock end

ns.Config = { Get = function() return nil end }

local recipes = {
    [3449] = { recipeID = 3449, outputItemID = 3824, quantityMin = 2, quantityMax = 2 },
    [500] = { recipeID = 500, outputItemID = 5000, quantityMin = 2, quantityMax = 3 },
}
ns.Recipes = {
    GetAny = function(_, id) return recipes[id] end,
    GetDisplayLink = function(_, id) return "recipe" .. tostring(id) end,
}

local bags = {}
ns.Inventory = {
    GetBagCount = function(_, itemID) return bags[itemID] or 0 end,
    GetOwnedCount = function(_, itemID) return bags[itemID] or 0 end,
}
ns.Cost = { GetCraftCost = function() return nil end, FindRecipeForItem = function() return nil end }

ns.db = { queue = {} }

assert(loadfile(lfs_cwd .. "/Logic/Queue.lua"))("Blackthornes_TS", ns)
assert(loadfile(lfs_cwd .. "/Logic/Crafting.lua"))("Blackthornes_TS", ns)

local Queue, Crafting = ns.Queue, ns.Crafting

local checks = 0
local function check(label, condition)
    checks = checks + 1
    if not condition then error(("FAILED: %s"):format(label), 2) end
    print(("  ok  %s"):format(label))
end

local function quantity(id)
    local _, entry = Queue:Find(id)
    return entry and entry.quantity
end

local function craft(id, output, ...)
    Crafting:OnCastSucceeded("UNIT_SPELLCAST_SUCCEEDED", "player", "cast", id)
    for _, add in ipairs({ ... }) do
        bags[output] = (bags[output] or 0) + add
        Crafting:OnBagUpdate()
        clock = clock + 1
    end
end

print("\na craft of 2 that lands one item at a time")

Crafting.isTradeSkillOpen = true
ns.db.queue = { { recipeID = 3449, quantity = 5 } }
bags[3824] = 0
Crafting:RememberOutputs()

craft(3449, 3824, 2)
craft(3449, 3824, 2)
check("two whole crafts count two", quantity(3449) == 3)
craft(3449, 3824, 1, 1)
check("a craft split over two bag updates counts once", quantity(3449) == 2)
check("chat says how many are left", printed[#printed] == "made 1 of recipe3449, 2 left")
craft(3449, 3824, 2)
craft(3449, 3824, 2)
check("five crafts leave nothing on the queue", quantity(3449) == nil)
check("the last one says all done", printed[#printed] == "made 1 of recipe3449, all done")

print("\nthe held back item does not count without a cast")

ns.db.queue = { { recipeID = 3449, quantity = 3 } }
Crafting:RememberOutputs()
craft(3449, 3824, 1)
check("half a craft does not count", quantity(3449) == 3)
clock = clock + 11
bags[3824] = bags[3824] + 1
Crafting:OnBagUpdate()
check("one bought after the cast went stale is not a craft", quantity(3449) == 3)

print("\na lucky extra is not held back")

ns.db.queue = { { recipeID = 500, quantity = 3 } }
bags[5000] = 0
Crafting:RememberOutputs()
craft(500, 5000, 3)
check("a craft of 3 counts one", quantity(500) == 2)
bags[5000] = bags[5000] + 1
Crafting:OnBagUpdate()
check("the extra with one more item is not a craft", quantity(500) == 2)

GetTime = savedGetTime

print(("\n%d check(s) passed\n"):format(checks))
