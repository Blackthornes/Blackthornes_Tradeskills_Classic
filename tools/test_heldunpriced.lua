-- A sub-craft made from a material no one lists (a player on Discord,
-- 2026-12-03). The herb alt held fished Stonescale Eels, but no eels were
-- on the auction house, so making the oil had no price and the alchemist
-- was told to buy the oil. Now an unlisted material your characters hold
-- enough of lets the sub-craft be made, priced at what the rest costs.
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
    GetAltTotal = function(_, id)
        local total = 0
        for key, record in pairs(ns.db.characters) do
            if key ~= currentKey and record.inventory then
                total = total + (record.inventory[id] or 0)
            end
        end
        return total
    end,
}

-- No one lists the eels, so making the oil has no price of its own.
local auction = { [OIL] = 5000, [HERB] = 300 }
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

print("\nno one holds eels: the oil is bought, as before")

loginAs(MAIN, {})
Queue:Add(30, 5)
check("no oil sub-craft", entryFor(40) == nil)
Queue:Remove(30)

print("\nthe herb alt holds five eels; the alchemist queues five potions")

ns.db.characters[ALT].inventory = { [EEL] = 5, [HERB] = 5 }
loginAs(MAIN, {})
local cost = Cost:GetCraftCost(30)
local line
for _, r in ipairs(cost.reagents) do if r.itemID == OIL then line = r end end
check("the oil is made, not bought", line and line.crafted == true)
check("priced at the vial alone", line and line.unitCost == 20)
check("the potion has a price", cost.priceable == true)

Queue:Add(30, 5)
local oil = entryFor(40)
check("the oil is queued as a sub-craft", oil ~= nil and oil.isDependency == true)
check("five of it", oil and oil.quantity == 5)

print("\nthe herb alt logs in")

loginAs(ALT, { [EEL] = 5, [HERB] = 5 })
Queue:RebuildDependencies()
check("the alt offers the eels", sends(MAIN, EEL) == 5)
check("and the herbs", sends(MAIN, HERB) == 5)
Queue:Remove(30)

print("\ntoo few eels held: the oil is bought")

ns.db.characters[ALT].inventory = { [EEL] = 0 }
loginAs(MAIN, {})
cost = Cost:GetCraftCost(30)
line = nil
for _, r in ipairs(cost.reagents) do if r.itemID == OIL then line = r end end
check("bought at its listed price", line and line.crafted == false and line.unitCost == 5000)

print(("\n%d passed, 0 failed"):format(checks))
