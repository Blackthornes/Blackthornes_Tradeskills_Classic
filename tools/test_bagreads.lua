-- One read of the bags a loot, and none for coins (2026-12-01).
--
-- Every loot read all the bags twice: once for whoever asked what is held
-- (Inventory:GetBagCounts), and again half a second later for the saved
-- snapshot. Picking up coins alone (PLAYER_MONEY) read them all as well,
-- with nothing in them changed. Each read makes a table a slot. Reports of
-- heavy CPU use led here.
--
-- What must hold:
--   1. A loot that something already counted is not read again for the
--      snapshot, and the snapshot holds the same counts.
--   2. The saved snapshot is its own table, never the one handed to
--      callers.
--   3. A bag change after the count is read afresh.
--   4. Coins alone read no slot, save the gold, and still tell the windows.
--   5. Coins and a bag change together are read once.

local GLOBALS = { "GetTime", "time", "C_Timer", "C_Container", "GetMoney" }
local saved = {}
for _, key in ipairs(GLOBALS) do saved[key] = _G[key] end

local function noop() end

local clock = 1000
GetTime = function() return clock end
time = function() return 100000 + clock end
local money = 500
GetMoney = function() return money end

local timers = {}
C_Timer = {
    After = noop,
    NewTimer = function(seconds, fn)
        local timer = { seconds = seconds, fn = fn, Cancel = noop }
        timers[#timers + 1] = timer
        return timer
    end,
}

local bag = { { itemID = 2589, stackCount = 20 }, { itemID = 2592, stackCount = 5 } }
local slotReads = 0
C_Container = {
    GetContainerNumSlots = function(index) return index == 0 and 16 or 0 end,
    GetContainerItemInfo = function(index, slot)
        slotReads = slotReads + 1
        local entry = index == 0 and bag[slot]
        return entry and { itemID = entry.itemID, stackCount = entry.stackCount } or nil
    end,
}

local ns = {}
ns.COLORS = setmetatable({}, { __index = function() return "ffffffff" end })
ns.NewModule = function(name) local m = {}; ns[name] = m; return m end
ns.RegisterCommand, ns.RegisterEvent = noop, noop
ns.Print, ns.PrintRaw, ns.Debug, ns.Warn = noop, noop, noop, noop

local record = { inventory = { [2589] = 20, [2592] = 5 }, gold = 500 }
ns.Recipes = { GetCharacterRecord = function() return record end }
ns.Config = { Get = function() return nil end }

local redraws, moved = 0, nil
ns.UI = { OnInventoryUpdated = function() redraws = redraws + 1 end }
ns.Queue = { HoldingsChanged = function(_, changed) moved = changed end }

assert(loadfile(lfs_cwd .. "/Core/Util.lua"))("Blackthornes_TS", ns)
assert(loadfile(lfs_cwd .. "/Data/Inventory.lua"))("Blackthornes_TS", ns)
local Inventory = ns.Inventory

local passed, failed = 0, 0
local function check(label, got, want)
    local ok = got == want
    if ok then passed = passed + 1 else failed = failed + 1 end
    print(string.format("  %-62s %-6s %s", label, tostring(got), ok and "ok" or
        ("WRONG, wanted " .. tostring(want))))
end

local function RunTimer()
    local timer = table.remove(timers, 1)
    clock = clock + timer.seconds
    timer.fn()
end

--- The game's events for one loot landing in the bags.
local function BagEvents()
    Inventory:OnBagChanged("BAG_UPDATE", 0)
    Inventory:OnBagUpdate("BAG_UPDATE_DELAYED")
end

print("1. a loot is read once")

bag[3] = { itemID = 4306, stackCount = 2 }
BagEvents()
-- Someone asks what is held, as the writ and Favor trackers do on the event.
slotReads = 0
local held = Inventory:GetBagCounts()
check("the count reads every slot once", slotReads, 16)
check("and finds the loot", held[4306], 2)

slotReads = 0
RunTimer()
check("the snapshot half a second later reads no slot", slotReads, 0)
check("and holds the loot", record.inventory[4306], 2)
check("and the rest", record.inventory[2589], 20)
check("the queue is told what moved", moved and moved[4306], true)
check("the windows are told", redraws, 1)

print("2. the saved snapshot is its own table")

check("not the table callers were handed", record.inventory ~= held, true)
held[4306] = 99
check("so a caller's table never reaches the save", record.inventory[4306], 2)
held[4306] = 2

print("3. a change after the count is read afresh")

clock = clock + 10
Inventory:GetBagCounts()
bag[3].stackCount = 7
BagEvents()
slotReads = 0
RunTimer()
check("nobody counted since the change: the snapshot reads the bags", slotReads, 16)
check("and holds the new count", record.inventory[4306], 7)

-- A count from long before, with no event since, is not trusted.
clock = clock + 10
Inventory:GetBagCounts()
clock = clock + 60
Inventory:OnBagUpdate("BAG_UPDATE_DELAYED")
Inventory:GetBagCounts()
clock = clock + 30
slotReads = 0
timers[1].seconds = 0
RunTimer()
check("an old count is read again", slotReads, 16)

print("4. coins alone")

clock = clock + 10
money, redraws, moved = 750, 0, nil
local inventoryBefore = record.inventory
Inventory:OnBagUpdate("PLAYER_MONEY")
slotReads = 0
RunTimer()
check("no slot is read", slotReads, 0)
check("the gold is saved", record.gold, 750)
check("the counts stand", record.inventory, inventoryBefore)
check("the queue is told nothing", moved, nil)
check("the windows are told", redraws, 1)

-- And a count kept from before the coins is still good after them.
clock = clock + 10
Inventory:GetBagCounts()
Inventory:OnBagUpdate("PLAYER_MONEY")
slotReads = 0
Inventory:GetBagCounts()
check("coins do not throw the count away", slotReads, 0)
RunTimer()

print("5. coins and a loot together")

clock = clock + 10
money, redraws = 900, 0
bag[4] = { itemID = 2318, stackCount = 1 }
Inventory:OnBagUpdate("PLAYER_MONEY")
BagEvents()
check("one look is waiting", #timers, 1)
slotReads = 0
RunTimer()
check("the bags are read once", slotReads, 16)
check("the loot is saved", record.inventory[2318], 1)
check("with the gold", record.gold, 900)
check("the windows are told once", redraws, 1)

for _, key in ipairs(GLOBALS) do _G[key] = saved[key] end

print(("\n%d passed, %d failed"):format(passed, failed))
if failed > 0 then error(("%d bag read check(s) failed"):format(failed)) end
