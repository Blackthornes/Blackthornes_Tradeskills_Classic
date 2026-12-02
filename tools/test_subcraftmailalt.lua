-- A sub-craft's materials offered from an alt (a player on Discord,
-- 2026-12-02). A Greater Stoneshield Potion queued on the alchemist gets a
-- Stonescale Oil sub-craft, but the herb alt never offered to mail the
-- Stonescale Eels. A potion with no sub-craft worked.
--
-- With "Let alts make sub-crafts" off (the default) the queue was worked
-- out again on whoever was logged in, from that character's own recipes.
-- The herb alt knows no alchemy, so the oil fell off the shared queue
-- there, and nothing asked for the eels. A sub-craft of another
-- character's craft now stays with that character.
--
-- Drives the real Cost.lua, Queue.lua and QueueMail.lua.

local ns = {}
ns.NewModule = function(name) local m = {}; ns[name] = m; return m end
ns.RegisterCommand = function() end
ns.RegisterEvent = function() end
ns.Print, ns.PrintRaw, ns.Debug, ns.Warn = function() end, function() end, function() end, function() end

local clock = 1000000
time = function() return clock end

local POTION, OIL, EEL, VIAL, HERB = 13455, 13423, 13422, 3372, 3818
local MAIN, ALT = "Player-MAIN", "Player-ALT"

ns.Util = { IsBoundOnPickup = function() return false end }

-- "Let alts make sub-crafts" is off, as it is out of the box.
local settings = { valueOwnedMaterials = true }
local currentKey = MAIN
ns.Config = {
    Get = function(_, key) return settings[key] end,
    GetCharacterKey = function() return currentKey end,
}

local POTION_RECIPE = { recipeID = 30, name = "Greater Stoneshield Potion", outputItemID = POTION,
    quantityMin = 1, quantityMax = 1,
    reagents = { { itemID = OIL, quantity = 1 }, { itemID = HERB, quantity = 1 },
                 { itemID = VIAL, quantity = 1 } } }
local OIL_RECIPE = { recipeID = 40, name = "Stonescale Oil", outputItemID = OIL,
    quantityMin = 1, quantityMax = 1,
    reagents = { { itemID = EEL, quantity = 1 }, { itemID = VIAL, quantity = 1 } } }

ns.db = { queue = {}, characters = {
    [MAIN] = { name = "Main", realm = "Forever", faction = "Horde",
               recipes = { [30] = POTION_RECIPE, [40] = OIL_RECIPE } },
    [ALT] = { name = "Alt", realm = "Forever", faction = "Horde", recipes = {} },
} }

ns.Recipes = {
    GetAll = function()
        local record = ns.db.characters[currentKey]
        return record and record.recipes or {}
    end,
    Get = function(self, id) return self:GetAll()[id] end,
    GetAny = function(self, id)
        local mine = self:GetAll()[id]
        if mine then return mine, currentKey end
        for key, record in pairs(ns.db.characters) do
            if record.recipes[id] then return record.recipes[id], key end
        end
    end,
    GetCharacterName = function(_, key) return ns.db.characters[key].name end,
    GetCharacters = function(self)
        local list = {}
        for key in pairs(ns.db.characters) do
            list[#list + 1] = { key = key, name = self:GetCharacterName(key) }
        end
        return list
    end,
}

local bags = {}
ns.Inventory = {
    GetBagCount = function(_, id) return bags[id] or 0 end,
    GetBankCount = function() return 0 end,
    GetMailCount = function() return 0 end,
    GetOwnedCount = function(_, id) return bags[id] or 0 end,
    GetAltTotal = function() return 0 end,
}

-- Making the oil beats buying it.
local auction = { [OIL] = 5000, [EEL] = 800, [HERB] = 300 }
ns.Prices = { GetValue = function(_, id) return auction[id] end }
ns.Vendor = {
    GetUnitPrice = function(_, id) return id == VIAL and 20 or nil end,
    IsLimited = function() return false end,
}

assert(loadfile(lfs_cwd .. "/Logic/Cost.lua"))("Blackthornes_TS", ns)
assert(loadfile(lfs_cwd .. "/Logic/Queue.lua"))("Blackthornes_TS", ns)
assert(loadfile(lfs_cwd .. "/Core/Characters.lua"))("Blackthornes_TS", ns)
assert(loadfile(lfs_cwd .. "/Logic/QueueMail.lua"))("Blackthornes_TS", ns)

ns.Profit = { Analyse = function() return { priceable = false } end }

local Queue, Cost, QueueMail = ns.Queue, ns.Cost, ns.QueueMail

local checks = 0
local function check(label, condition)
    checks = checks + 1
    if not condition then error(("FAILED: %s"):format(label), 2) end
    print(("  ok  %s"):format(label))
end

local function entryFor(recipeID)
    for _, entry in ipairs(Queue:GetAll()) do
        if entry.recipeID == recipeID then return entry end
    end
end

local function loginAs(key, carried)
    currentKey = key
    bags = carried or {}
    Cost:InvalidateIndex()
end

local function sends(to, itemID)
    for _, d in ipairs(QueueMail:GetDeliveries()) do
        if d.to == to then
            for _, item in ipairs(d.items or {}) do
                if item.itemID == itemID then return item.count end
            end
        end
    end
    return 0
end

print("\nthe alchemist queues five potions")

loginAs(MAIN, {})
Queue:Add(30, 5)
local oil = entryFor(40)
check("the oil is queued as a sub-craft", oil ~= nil and oil.isDependency == true)
check("five of it", oil and oil.quantity == 5)
check("made by the alchemist", oil and Queue:GetCrafter(oil) == MAIN)

print("\nthe herb alt logs in with eels and herbs")

ns.db.characters[ALT].inventory = { [EEL] = 5, [HERB] = 5 }
loginAs(ALT, { [EEL] = 5, [HERB] = 5 })
-- What a mail sent, a price change or a scan does on this character.
Queue:RebuildDependencies()
oil = entryFor(40)
check("the oil stays on the queue", oil ~= nil and oil.isDependency == true)
check("still five", oil and oil.quantity == 5)
check("still the alchemist's", oil and Queue:GetCrafter(oil) == MAIN)
check("the alt offers the eels", sends(MAIN, EEL) == 5)
check("and the herbs", sends(MAIN, HERB) == 5)

print("\nthe eels arrive; the alchemist's oil follows what it holds")

ns.db.characters[ALT].inventory = {}
ns.db.characters[MAIN].inventory = { [EEL] = 5, [HERB] = 5, [OIL] = 2 }
loginAs(ALT, {})
Queue:RebuildDependencies()
oil = entryFor(40)
check("only three oils left to make", oil and oil.quantity == 3)

print("\na potion with no sub-craft still works as before")

Queue:Remove(30)
check("the oil goes with its potion", entryFor(40) == nil)

print(("\n%d passed, 0 failed"):format(checks))
