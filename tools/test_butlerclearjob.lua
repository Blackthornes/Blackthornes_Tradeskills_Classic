-- Clearing a Butler job at its source (2026-12-03), and the owed mail
-- that never cleared.
--
-- A player right-clicked a job in Butler and found no way to clear it. A
-- "mail what you made" job was the worst: a craft made for another
-- character was noted as owed, and only a mail to them took it off. Sold,
-- used, traded or deleted, it stayed owed for good. Now:
--   1. What the character playing owes is held to what it still owns,
--      each time a bag read moves the item (QueueMail:TrimOwed, called by
--      Data/Inventory.lua).
--   2. Butler's new menu rows reach Tradeskills: Unqueue (Take Off Queue),
--      ForgetOwed and ForgetInFlight (Forget This Mail) and ClearQueueFor
--      (Clear Their Queue). Each answers true and a name, or false and why.
--   3. The steps carry the keys those calls need.
--
-- Drives the real Cost.lua, Queue.lua, QueueMail.lua, Characters.lua and
-- Butler.lua.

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
ns.Cooldowns = nil
assert(loadfile(lfs_cwd .. "/Logic/Butler.lua"))("Blackthornes_TS", ns)

local Queue, Cost, QueueMail, Butler = ns.Queue, ns.Cost, ns.QueueMail, ns.Butler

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

local function jobOf(key)
    for _, job in ipairs(Butler:Jobs() or {}) do
        if job.key == key then return job end
    end
end

local function stepOf(job, kind)
    for _, step in ipairs(job and job.steps or {}) do
        if step.kind == kind then return step end
    end
end

print("\nthe owed mail clears once the potion is gone")

-- The alchemist made three potions for the alt.
loginAs(MAIN, { [POTION] = 3 })
QueueMail:NoteMadeFor(ALT, POTION, 3)
check("three potions owed to the alt", QueueMail:GetOwed(ALT)[POTION] == 3)

-- Seen from the alt, the alchemist's line says to mail them.
loginAs(ALT, {})
local mailStep = stepOf(jobOf(MAIN), "mail")
check("the alchemist's line asks for the mail", mailStep ~= nil and mailStep.crafts == true)
check("the step says who owes it", mailStep and mailStep.fromKey == MAIN)
check("and who it is owed to", mailStep and mailStep.toKey == ALT)

-- Back on the alchemist, one is sold. A bag read moves the potion count.
loginAs(MAIN, { [POTION] = 2 })
QueueMail:TrimOwed({ [OIL] = true })
check("an item that did not move is left alone", QueueMail:GetOwed(ALT)[POTION] == 3)
QueueMail:TrimOwed({ [POTION] = true })
check("two left, two owed", QueueMail:GetOwed(ALT)[POTION] == 2)

-- The rest are used up.
bags = {}
QueueMail:TrimOwed({ [POTION] = true })
check("none left, none owed", QueueMail:GetOwed(ALT)[POTION] == nil)
check("the empty record goes too", ns.db.queueMail.owed[MAIN] == nil)
loginAs(ALT, {})
check("the alchemist's line has no mail now", stepOf(jobOf(MAIN), "mail") == nil)

-- The bag read is what calls it, so it can never be dropped by mistake.
local inventorySource = assert(io.open(lfs_cwd .. "/Data/Inventory.lua")):read("*a")
check("Inventory trims what is owed after a bag read",
    inventorySource:find("QueueMail.TrimOwed", 1, true) ~= nil)

print("\nForget This Mail")

loginAs(MAIN, { [POTION] = 4 })
QueueMail:NoteMadeFor(ALT, POTION, 4)
loginAs(ALT, {})
mailStep = stepOf(jobOf(MAIN), "mail")
local done, name = Butler:ForgetOwed(mailStep.fromKey, mailStep.toKey, mailStep.items)
check("Forget This Mail clears it", done == true)
check("and names who it was for", name == "Alt")
check("nothing owed now", ns.db.queueMail.owed[MAIN] == nil)
check("the mail step is gone", stepOf(jobOf(MAIN), "mail") == nil)
done, name = Butler:ForgetOwed(MAIN, ALT, { { itemID = POTION } })
check("asked again, nothing to forget", done == false and name == "nothing")
check("a bad call never raises", Butler:ForgetOwed(nil, 5, "x") == false)

-- Mail on its way to the alt.
loginAs(MAIN, { [HERB] = 5 })
QueueMail:NoteSent(ALT, { { itemID = HERB, count = 5 } })
check("five herbs on their way", QueueMail:InFlight(ALT, HERB) == 5)
done, name = Butler:ForgetInFlight(ALT, { { itemID = HERB } })
check("Forget This Mail on a mailbox visit", done == true and name == "Alt")
check("no herbs on their way now", QueueMail:InFlight(ALT, HERB) == 0)

print("\nTake Off Queue")

loginAs(MAIN, {})
Queue:Add(30, 2)
check("the potion is queued", entryFor(30) ~= nil)
check("with its oil", entryFor(40) ~= nil)
local craft
for _, step in ipairs(jobOf(MAIN).steps) do
    if step.kind == "craft" and step.recipeID == 30 then craft = step end
end
check("the craft step says who makes it", craft and craft.crafter == MAIN)
done, name = Butler:Unqueue(craft.recipeID, craft.crafter)
check("Take Off Queue takes it off", done == true and entryFor(30) == nil)
check("and names it", name == "Greater Stoneshield Potion")
check("its oil follows", entryFor(40) == nil)

-- A sub-craft would come straight back, so what it is for goes.
Queue:Add(30, 2)
done, name = Butler:Unqueue(40, MAIN)
check("Take Off Queue on the oil", done == true)
check("takes off the potion it is for", entryFor(30) == nil and entryFor(40) == nil)
check("and names the potion", name == "Greater Stoneshield Potion")
done, name = Butler:Unqueue(30, MAIN)
check("nothing left to take off", done == false and name == "nothing")
Queue:Add(30, 1)
done = Butler:Unqueue(30, ALT)
check("another character's row is never touched", done == false and entryFor(30) ~= nil)
Queue:Remove(30)

print("\nClear Their Queue")

loginAs(MAIN, { [POTION] = 2 })
Queue:Add(30, 3)
QueueMail:NoteMadeFor(ALT, POTION, 2)
loginAs(ALT, {})
done, name = Butler:ClearQueueFor(MAIN)
check("Clear Their Queue clears it", done == true and name == "Main")
check("the potion is off the queue", entryFor(30) == nil and entryFor(40) == nil)
check("and the mail they owed is forgotten", ns.db.queueMail.owed[MAIN] == nil)
check("the alchemist has no line now", jobOf(MAIN) == nil)
done, name = Butler:ClearQueueFor("Main")
check("by full name too, and nothing left", done == false and name == "nothing")
check("someone unknown", select(2, Butler:ClearQueueFor("Nobody")) == "unknown")

print(("\n%d passed, 0 failed"):format(checks))
