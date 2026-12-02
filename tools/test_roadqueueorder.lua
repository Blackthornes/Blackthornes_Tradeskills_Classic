-- Craft Next follows the Road to 300's order, outside WoW (a player on
-- Discord, 2026-12-02). Level Up showed 214 to 219 Big Voodoo Robe, then
-- 219 to 225 Nightscape Pants. After Queue To 225, Craft Next picked the
-- pants first, since they free more bag space, though they may give no
-- points before 219.
--
-- What must hold:
--   1. Road steps queued with Queue To are made in the road's order, even
--      when a later step frees more bag space.
--   2. Crafts queued by hand still go by bag space, as before.
--   3. Once the first step is not ready, the next road step is picked.

local GLOBALS = { "GetTime", "time", "C_Timer", "C_TradeSkillUI", "GetZoneText",
    "GetSubZoneText", "UnitGUID" }
local saved = {}
for _, key in ipairs(GLOBALS) do saved[key] = _G[key] end

local function noop() end
GetTime = function() return 100 end
time = function() return 100000 end
C_Timer = { After = noop, NewTicker = function() return { Cancel = noop } end }
GetZoneText = function() return "Stranglethorn Vale" end
GetSubZoneText = function() return "" end
C_TradeSkillUI = {}

local ns = {}
ns.NewModule = function(name) local m = {}; ns[name] = m; return m end
ns.RegisterCommand = noop
ns.RegisterEvent = noop
ns.Print, ns.PrintRaw, ns.Debug, ns.Warn = noop, noop, noop, noop
ns.Util = { HasFunction = function() return false end }
local config = {}
ns.Config = {
    Get = function(_, key) return config[key] end,
    Set = function(_, key, value) config[key] = value end,
    GetCharacterKey = function() return "me" end,
}
ns.BagsFull = { MaxStack = function() return 20 end }

-- The robe uses part of the leather; the pants use all of the thread too,
-- so they free more bag slots.
local LEATHER, MOJO, HEAVY, SILK = 1, 2, 3, 4
local RECIPES = {
    [10] = { name = "Robe", outputItemID = 11, reagents = {
        { itemID = LEATHER, quantity = 10 }, { itemID = MOJO, quantity = 4 }, { itemID = HEAVY, quantity = 1 } } },
    [20] = { name = "Pants", outputItemID = 12, reagents = {
        { itemID = LEATHER, quantity = 14 }, { itemID = SILK, quantity = 4 } } },
    [30] = { name = "Boots", outputItemID = 13, reagents = { { itemID = LEATHER, quantity = 1 } } },
}
local BAGS = { [LEATHER] = 240, [MOJO] = 40, [HEAVY] = 16, [SILK] = 24 }
ns.Recipes = { GetAny = function(_, id) return RECIPES[id], "me" end }
ns.Inventory = { changes = 0, GetBagCount = function(_, id) return BAGS[id] or 0 end,
    GetOwnedCount = function(_, id) return BAGS[id] or 0 end }
ns.Profit = { GetCraftableCount = function() return 8 end, Analyse = function() return nil end }
ns.Cost = { GetCraftCost = function() return nil end, FindRecipeForItem = function() return nil end }
ns.CraftTime = { GetCast = function() return 1 end }
ns.PlaySoundFile = function() return true end
ns.db = { queue = {} }

assert(loadfile(lfs_cwd .. "/Logic/Queue.lua"))("Blackthornes_TS", ns)
assert(loadfile(lfs_cwd .. "/Logic/Crafting.lua"))("Blackthornes_TS", ns)
local Queue, Crafting = ns.Queue, ns.Crafting
Crafting.isTradeSkillOpen = true

local passed, failed = 0, 0
local function check(label, got, want)
    local ok = got == want
    if ok then passed = passed + 1 else failed = failed + 1 end
    print(string.format("  %-60s %-12s %s", label, tostring(got), ok and "ok" or
        ("WRONG, wanted " .. tostring(want))))
end
local function Name(entry) return entry and RECIPES[entry.recipeID].name end
local function Next() return Name((Crafting:GetNextReady())) end

-- The setup the player had: bag space on (the default), robe then pants.
check("the pants free more bag space than the robe",
    Crafting:SlotsFreed({ recipeID = 20, quantity = 6 }) > Crafting:SlotsFreed({ recipeID = 10, quantity = 8 }), true)

-- 2. Queued by hand, bag space decides, as before.
ns.db.queue = {
    { recipeID = 10, quantity = 8, owner = "me" },
    { recipeID = 20, quantity = 6, owner = "me" },
}
Queue:RebuildDependencies()
check("crafts queued by hand still go by bag space", Next(), "Pants")

-- 1. Queued from the road (what Queue To and Queue Step do).
ns.db.queue = {}
assert(loadfile(lfs_cwd .. "/Logic/RoadPlan.lua"))("Blackthornes_TS", ns)
local Road = ns.RoadPlan
local plan = { line = 165, steps = {
    { kind = "craft", recipeID = 10, name = "Robe", crafts = 8 },
    { kind = "craft", recipeID = 20, name = "Pants", crafts = 6 },
} }
Road:QueueAll(plan)
check("both road steps went on the queue", #Queue:GetAll(), 2)
check("the robe is marked a road step", Queue:GetAll()[1].forRoadStep ~= nil, true)
check("Craft Next makes the road's first step first", Next(), "Robe")

-- A craft queued by hand beside the road keeps the bag space rule.
Queue:Add(30, 1)
check("a hand-queued craft does not push a later road step ahead",
    Next() ~= "Pants", true)

-- 3. The robe can't be made now: the next road step is picked.
local can = Crafting.CanCraftNext
Crafting.CanCraftNext = function(self, entry)
    if entry.recipeID == 10 or entry.recipeID == 30 then return false end
    return can(self, entry)
end
check("with the robe not ready, the pants are next", Next(), "Pants")
Crafting.CanCraftNext = can

for _, key in ipairs(GLOBALS) do _G[key] = saved[key] end
print(string.format("\n%d passed, %d failed", passed, failed))
if failed > 0 then error(failed .. " road queue order checks failed") end
