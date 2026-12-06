-- The queue shared across characters (2026-10-03): "the queue kept
-- up with the character that initiated the craft queue, and the other
-- characters that can craft the other subcrafts for cheaper then show the
-- other character they're crafting to help and when you go to the mail it
-- should allow you to auto send materials this character has to the one
-- that needs it".
--
-- Bob queues a Woolen Reagent Bag. He cannot make Bolt of Woolen Cloth;
-- his tailor Loom can, for less than buying them. So Loom is given the
-- bolts, Loom is told they are for Bob, Bob's mailbox offers Loom the
-- wool, and Loom's offers Bob the bolts.
--
-- Drives the real Cost.lua, Queue.lua and QueueMail.lua.

local ns = {}
ns.NewModule = function(name) local m = {}; ns[name] = m; return m end
ns.RegisterCommand = function() end
ns.RegisterEvent = function() end
ns.Print, ns.PrintRaw, ns.Debug, ns.Warn = function() end, function() end, function() end, function() end

local printed = {}
ns.Print = function(text) printed[#printed + 1] = text end

local clock = 1000000
time = function() return clock end

local BAG, BOLT, WOOL, DYE, THREAD = 5000, 2997, 2592, 3825, 2321
local BOB, LOOM, FARAWAY = "Player-BOB", "Player-LOOM", "Player-FAR"

local bound = {}
ns.Util = { IsBoundOnPickup = function(itemID) return bound[itemID] == true end }

-- Ticked in Settings ("Let alts make sub-crafts"); off by default.
local settings = { valueOwnedMaterials = true, queueAltCrafting = true }
local currentKey = BOB
ns.Config = {
    Get = function(_, key) return settings[key] end,
    GetCharacterKey = function() return currentKey end,
}

local BAG_RECIPE = { recipeID = 10, name = "Woolen Reagent Bag", outputItemID = BAG,
    quantityMin = 1, quantityMax = 1,
    reagents = { { itemID = BOLT, quantity = 3 },
                 { itemID = DYE, quantity = 1 },
                 { itemID = THREAD, quantity = 1 } } }
local BOLT_RECIPE = { recipeID = 20, name = "Bolt of Woolen Cloth", outputItemID = BOLT,
    quantityMin = 1, quantityMax = 1,
    reagents = { { itemID = WOOL, quantity = 3 } } }

local function freshCharacters()
    return {
        [BOB] = { name = "Bob", realm = "Forever", faction = "Horde", recipes = { [10] = BAG_RECIPE } },
        [LOOM] = { name = "Loom", realm = "Forever", faction = "Horde", recipes = { [20] = BOLT_RECIPE } },
    }
end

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

-- The bags of whoever is logged in; the others are their saved snapshots.
local bags = {}
ns.Inventory = {
    GetBagCount = function(_, id) return bags[id] or 0 end,
    GetBankCount = function() return 0 end,
    GetMailCount = function() return 0 end,
    GetOwnedCount = function(_, id) return bags[id] or 0 end,
    GetAltTotal = function() return 0 end,
}

local auction = { [BOLT] = 1030, [WOOL] = 295, [DYE] = 4885 }
ns.Prices = { GetValue = function(_, id) return auction[id] end }
ns.Vendor = {
    GetUnitPrice = function(_, id) return id == THREAD and 90 or nil end,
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

local function row(itemID)
    for _, line in ipairs(Queue:GetShoppingList()) do
        if line.itemID == itemID then return line end
    end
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

local function queueOneBag(characters)
    loginAs(BOB, {})
    ns.db = { queue = {}, characters = characters or freshCharacters() }
    Queue:Add(10, 1)
end

local function delivery(to)
    for _, d in ipairs(QueueMail:GetDeliveries()) do
        if d.to == to then return d end
    end
end

local function sends(d, itemID)
    for _, item in ipairs((d and d.items) or {}) do
        if item.itemID == itemID then return item.count end
    end
    return 0
end

print("\nthe queue remembers who queued it")

queueOneBag()
local bagEntry = entryFor(10)
check("the bag is Bob's", bagEntry.owner == BOB)
check("and Bob makes it", Queue:GetCrafter(bagEntry) == BOB)

print("\nthe tailor is given the bolts")

local bolts = entryFor(20)
check("the bolts are queued", bolts ~= nil and bolts.isDependency)
check("three of them", bolts.quantity == 3)
check("made by Loom", Queue:GetCrafter(bolts) == LOOM)
check("for Bob", bolts.forCharacters[BOB] == true and bolts.owner == BOB)
check("Bob is not told to buy bolts", row(BOLT) == nil)
check("the wool for them is on the list", row(WOOL) and row(WOOL).shortfall == 9)
check("Bob reads who makes them", Queue:DescribeWho(bolts)[1] == "Loom makes this for you")
check("and nothing about his own bag", #Queue:DescribeWho(bagEntry) == 0)

print("\nwool Loom already holds is not Bob's to buy")

queueOneBag()
ns.db.characters[LOOM].inventory = { [WOOL] = 6 }
check("only the other three are", row(WOOL) and row(WOOL).needed == 3)
check("and it says Loom holds six", row(WOOL).othersHold == 6)

print("\nlogging into the tailor")

queueOneBag()
loginAs(LOOM, {})
Queue:RefreshForCharacter()
bolts = entryFor(20)
check("the bolts are still Loom's", bolts and Queue:GetCrafter(bolts) == LOOM and bolts.quantity == 3)
check("Loom reads who they are for", Queue:DescribeWho(bolts)[1] == "you make this for Bob")
local helping = Queue:GetHelping(LOOM)
check("Loom is helping with one craft", #helping == 1 and helping[1].recipients[1] == BOB)
local said = false
for _, line in ipairs(printed) do
    if line:find("helping Bob: make 3 x Bolt of Woolen Cloth for Woolen Reagent Bag", 1, true) then said = true end
end
check("and is told so at login", said)
check("the bag reads as Bob's", Queue:DescribeWho(entryFor(10))[1] == "Bob's craft")

print("\nbolts bought at the auction house, still in the mail")

-- Bob bought the three bolts; with alts sharing the queue they used to be
-- queued for Loom to make all the same.
queueOneBag()
ns.AHBuys = {
    GetPending = function(_, id) return id == BOLT and 3 or 0 end,
    GetUnread = function() return 0 end,
}
Queue:RebuildDependencies()
check("bought bolts in the mail are not queued again", entryFor(20) == nil)
ns.AHBuys = nil
Queue:RebuildDependencies()
check("without them the bolts are queued", entryFor(20) ~= nil)

print("\nat Bob's mailbox")

queueOneBag()
bags = { [WOOL] = 12 }
local toLoom = delivery(LOOM)
check("Loom is sent the wool", toLoom and sends(toLoom, WOOL) == 9)
check("only what the bolts use", #toLoom.items == 1)
check("named for the mail", toLoom.name == "Loom")
check("wool is a material, not a craft", not toLoom.crafts)

QueueMail:NoteSent(LOOM, { { itemID = WOOL, count = 9 } })
bags = { [WOOL] = 3 }
check("once sent, it is not offered again", delivery(LOOM) == nil)
check("it counts as Loom's on its way", Queue:HeldBy(LOOM, WOOL) == 9)

-- Mail to your own alt lands at once: a mailbox read a minute later
-- holds it, and it is not still on its way as well.
clock = clock + 60
ns.db.characters[LOOM].mailAt = clock
ns.db.characters[LOOM].mail = { [WOOL] = 9 }
check("read from Loom's mailbox a minute on, it is counted once", Queue:HeldBy(LOOM, WOOL) == 9)
-- A character on a linked account gets its mail an hour later.
ns.db.characters[LOOM].linkedFrom = "other"
ns.db.characters[LOOM].mail = nil
check("a linked account's is still on its way inside the hour", Queue:HeldBy(LOOM, WOOL) == 9)
ns.db.characters[LOOM].mailAt = clock + 3600
check("and not after it", Queue:HeldBy(LOOM, WOOL) == 0)
ns.db.characters[LOOM].linkedFrom = nil
ns.db.characters[LOOM].mail = nil

clock = clock + 2 * 3600
ns.db.characters[LOOM].mailAt = clock
ns.db.characters[LOOM].inventory = { [WOOL] = 9 }
check("after Loom's mailbox is read, the bags count instead", Queue:HeldBy(LOOM, WOOL) == 9)

print("\nat Loom's mailbox, bolts made")

loginAs(LOOM, { [BOLT] = 3 })
Queue:RebuildDependencies()
check("the bolts are made, so none are left to make", entryFor(20) == nil)
local toBob = delivery(BOB)
check("Bob is sent the bolts", toBob and sends(toBob, BOLT) == 3)
check("on a row of their own, as finished crafts", toBob.crafts == true)
check("with a subject that says so", toBob.subject == "Crafts for your queue")

print("\nfinished crafts come before materials for the same character")

local characters = freshCharacters()
characters[BOB].recipes[30] = { recipeID = 30, name = "Spare Bolt", outputItemID = 9999,
    quantityMin = 1, quantityMax = 1, reagents = { { itemID = BOLT, quantity = 1 } } }
characters[LOOM].recipes[30] = nil
loginAs(BOB, {})
ns.db = { queue = {}, characters = characters }
Queue:Add(10, 1)
loginAs(LOOM, { [BOLT] = 3, [DYE] = 1 })
Queue:RebuildDependencies()
local rows = {}
for _, d in ipairs(QueueMail:GetDeliveries()) do
    if d.to == BOB then rows[#rows + 1] = d end
end
check("Bob gets two rows", #rows == 2)
check("the bolts first, as crafts", rows[1].crafts == true and sends(rows[1], BOLT) == 3)
check("then the dye, a material", not rows[2].crafts and sends(rows[2], DYE) == 1)

print("\na craft only an alt knows goes back to whoever queued it")

queueOneBag()
QueueMail:NoteMadeFor(BOB, BAG, 1)  -- as Bob: owed to himself, ignored
check("nothing is owed to yourself", next(QueueMail:GetOwed(BOB)) == nil)
loginAs(LOOM, { [BAG] = 1 })
QueueMail:NoteMadeFor(BOB, BAG, 1)
check("Loom owes Bob the bag", QueueMail:GetOwed(BOB)[BAG] == 1)
check("and the mailbox offers it", sends(delivery(BOB), BAG) == 1)
QueueMail:NoteSent(BOB, { { itemID = BAG, count = 1 } })
check("sent, it is no longer owed", QueueMail:GetOwed(BOB)[BAG] == nil)

print("\nwho cannot be given a sub-craft")

characters = freshCharacters()
characters[LOOM].realm = "Elsewhere"
queueOneBag(characters)
check("a tailor on another realm is not", entryFor(20) == nil)
check("so the bolts are bought", row(BOLT) and row(BOLT).shortfall == 3)

characters = freshCharacters()
characters[LOOM].faction = "Alliance"
queueOneBag(characters)
check("nor one of the other faction", entryFor(20) == nil)

bound[BOLT] = true
queueOneBag()
check("nor one making something that binds when picked up", entryFor(20) == nil)
bound[BOLT] = nil

characters = freshCharacters()
characters[BOB].recipes[20] = BOLT_RECIPE
queueOneBag(characters)
check("Bob makes his own bolts when he can", Queue:GetCrafter(entryFor(20)) == BOB)
check("and nothing is mailed", delivery(LOOM) == nil)

print("\npostage counts when an alt makes it")

-- Bolts made from wool at 340c cost 1020c, under the 1030c to buy them,
-- but three stamps of 30c to mail them over make Loom's 1050c each.
auction[WOOL] = 340
queueOneBag()
check("Loom is not given bolts the mail makes dearer", entryFor(20) == nil)
check("so they are bought", row(BOLT) and row(BOLT).shortfall == 3)
check("a stamp a stack, spread over what is made",
    Queue.PostagePerUnit(BOLT, { units = 3, crafters = { [BOB] = true } }, LOOM) == 30)
check("nothing to mail, no postage",
    Queue.PostagePerUnit(BOLT, { units = 3, crafters = { [BOB] = true } }, BOB) == 0)
ns.BagsFull = { MaxStack = function() return 20 end }
check("twenty to a stack, one stamp for all three",
    Queue.PostagePerUnit(BOLT, { units = 3, crafters = { [BOB] = true } }, LOOM) == 10)
ns.BagsFull = nil

characters = freshCharacters()
characters[BOB].recipes[20] = BOLT_RECIPE
queueOneBag(characters)
check("Bob still makes his own, with nothing to mail", Queue:GetCrafter(entryFor(20)) == BOB)
auction[WOOL] = 295

print("\nnot ticked: the default")

settings.queueAltCrafting = nil
queueOneBag()
check("Bob cannot make bolts, so none are queued", entryFor(20) == nil)
check("the bolts stay on his list", row(BOLT) and row(BOLT).shortfall == 3)
check("with Loom recommended", row(BOLT).altCraft and row(BOLT).altCraft.characterKey == LOOM)
check("and the mailbox has nothing", #QueueMail:GetDeliveries() == 0)
settings.queueAltCrafting = false
queueOneBag()
check("unticked, the same", entryFor(20) == nil)

-- The queue is shared either way, so an alt can make a craft Bob queued
-- that only it knows. What it made still goes back to him.
loginAs(LOOM, { [BAG] = 1 })
QueueMail:NoteMadeFor(BOB, BAG, 1)
local backToBob = delivery(BOB)
check("unticked, a craft made for Bob is still offered", backToBob and sends(backToBob, BAG) == 1)
check("as a finished craft", backToBob.crafts == true)
check("and nothing else is", #QueueMail:GetDeliveries() == 1)

-- Bob queues a Spider Bag only Loom knows, and holds its silk. Unticked,
-- Loom still makes it, so Bob's mailbox offers Loom the silk.
local SPIDER_BAG, SILK = 5010, 4306
characters = freshCharacters()
characters[LOOM].recipes[40] = { recipeID = 40, name = "Spider Bag", outputItemID = SPIDER_BAG,
    quantityMin = 1, quantityMax = 1, reagents = { { itemID = SILK, quantity = 4 } } }
loginAs(BOB, { [SILK] = 6 })
ns.db = { queue = {}, characters = characters }
Queue:Add(40, 1)
local silkToLoom = delivery(LOOM)
check("unticked, Bob is offered to send Loom the silk", silkToLoom and sends(silkToLoom, SILK) == 4)
check("as materials", not silkToLoom.crafts)
characters[LOOM].inventory = { [SILK] = 4 }
check("not when Loom already holds it", delivery(LOOM) == nil)
settings.queueAltCrafting = true

print("\nfinding a character by the name typed into a mail")

queueOneBag()
check("Loom by name", QueueMail:FindCharacter("Loom") == LOOM)
check("any case", QueueMail:FindCharacter("loom") == LOOM)
check("with the realm", QueueMail:FindCharacter("Loom-Forever") == LOOM)
check("not someone else's Loom elsewhere", QueueMail:FindCharacter("Loom-Elsewhere") == nil)
check("a stranger is nobody", QueueMail:FindCharacter("Stranger") == nil)

print("\nmailing by first and last name")

-- Forever lets characters share a first name, so a mail goes by both.
ns.db.characters[LOOM].surname = "Weaver"
check("the mail is addressed to Loom Weaver", QueueMail.MailName(ns.db.characters[LOOM]) == "Loom Weaver")
check("by the first name alone when the last is not known",
    QueueMail.MailName(ns.db.characters[BOB]) == "Bob")
check("Loom Weaver is Loom", QueueMail:FindCharacter("Loom Weaver") == LOOM)
check("any case and spacing", QueueMail:FindCharacter("  loom   weaver ") == LOOM)
check("with the realm", QueueMail:FindCharacter("Loom Weaver-Forever") == LOOM)
check("another Loom is not", QueueMail:FindCharacter("Loom Tanner") == nil)
check("the first name alone still finds the only Loom", QueueMail:FindCharacter("Loom") == LOOM)

print("\nnever a mail to the character playing")

-- The old name-realm record stays beside the GUID one when both exist, and
-- it filed every character of that first name as one. A player found a
-- mail filled to the character they were on, 2026-10-11.
local LEGACY = "Bob-Forever"
local playing = freshCharacters()
playing[BOB].surname = "Wither"
playing[LOOM] = nil
playing[LEGACY] = { name = "Bob", realm = "Forever", faction = "Horde", recipes = { [20] = BOLT_RECIPE } }
queueOneBag(playing)
bags = { [WOOL] = 9 }
check("the old record is the character playing", QueueMail:IsPlaying(LEGACY))
check("so are its own key", QueueMail:IsPlaying(BOB))
check("no delivery is made to it", delivery(LEGACY) == nil)
check("and it is never found by name", QueueMail:FindCharacter("Bob Wither") == nil
    and QueueMail:FindCharacter("Bob") == nil)
playing[LEGACY].surname = "Stone"
check("another Bob with a last name of their own is not", not QueueMail:IsPlaying(LEGACY))
check("and gets the bolts' wool", sends(delivery(LEGACY), WOOL) > 0)
playing[LEGACY].surname = nil
playing[LEGACY].guid = BOB
playing[LEGACY].name = "Someone"
check("a record that carries this character's GUID is it", QueueMail:IsPlaying(LEGACY))
playing[LEGACY].guid = nil
playing[LEGACY].realm = "Elsewhere"
check("another name is not", not QueueMail:IsPlaying(LEGACY))
playing[LEGACY].realm, playing[LEGACY].name = "Forever", "Bob"
local store = ns.db.queueMail or {}
ns.db.queueMail = store
store.owed = { [BOB] = { [LEGACY] = { [BAG] = 1 } } }
bags = { [BAG] = 1 }
check("a craft owed to the old record is never mailed to it", delivery(LEGACY) == nil)
store.owed = {}
playing["Player-BOB2"] = { name = "Bob", realm = "Forever", faction = "Horde", recipes = {} }
check("another Bob filed by GUID, last name not read yet, is not",
    not QueueMail:IsPlaying("Player-BOB2"))
playing["Player-BOB2"] = nil
local realUnitName, realRealm = UnitName, GetRealmName
UnitName, GetRealmName = function() return "Bob" end, function() return "Forever" end
check("a name typed as the character playing is it", QueueMail:IsPlayingName("Bob Wither"))
check("another Bob is not", not QueueMail:IsPlayingName("Bob Stone"))
UnitName, GetRealmName = realUnitName, realRealm

print("\nthe bolts mailed to Bob, before and after his mailbox")

-- Loom made the bolts and mailed them; Bob logs in before opening his
-- mailbox (2026-10-11: the leather's sub-craft came back on the crafter).
queueOneBag()
check("the bolts are Loom's to make", entryFor(20) ~= nil)
ns.db.characters[BOB].mailAt = clock
clock = clock + 60
loginAs(LOOM, { [BOLT] = 3 })
QueueMail:NoteSent(BOB, { { itemID = BOLT, count = 3 } })
loginAs(BOB, {})
Queue:RebuildDependencies()
check("on their way to Bob, they are not made again", entryFor(20) == nil)
check("nor is their wool wanted", row(WOOL) == nil)

-- Mailbox read and the bolts taken: only the bags hold them now.
clock = clock + 60
ns.db.characters[BOB].mailAt = clock
table.insert(ns.db.queue, { recipeID = 20, quantity = 3, isDependency = true,
    forRecipes = { [10] = true }, forCharacters = { [BOB] = true }, crafter = LOOM, owner = BOB })
check("a stale sub-craft left over", entryFor(20) ~= nil)
check("an item the queue does not use rebuilds nothing", Queue:HoldingsChanged({ [12345] = true }) == false)
check("a stale sub-craft is still there", entryFor(20) ~= nil)
bags = { [BOLT] = 3 }
check("taking the bolts out of the mail rebuilds", Queue:HoldingsChanged({ [BOLT] = true }) == true)
check("and the sub-craft is gone", entryFor(20) == nil)
check("with its wool", row(WOOL) == nil)
check("nothing moved, nothing to say", Queue:HoldingsChanged({ [BOLT] = true }) == false)

print("\nat a vendor, only your own crafts' materials are bought")

-- the owner, 2026-11-27: the Buy button at a vendor took what an alt's crafts
-- use too, which then had to be mailed. A vendor that sells wool and thread:
-- Bob buys the thread for his bag, and leaves the wool for Loom's bolts.
ns.AHBuys = nil
assert(loadfile(lfs_cwd .. "/Data/Vendor.lua"))("Blackthornes_TS", ns)
local Vendor = ns.Vendor
Vendor.isMerchantOpen = true
Vendor.merchantItems = {
    [WOOL] = { index = 1, price = 10, stack = 1, numAvailable = -1, extendedCost = false },
    [THREAD] = { index = 2, price = 90, stack = 1, numAvailable = -1, extendedCost = false },
}
local function buys(itemID)
    for _, line in ipairs((Vendor:GetNeeded())) do
        if line.itemID == itemID then return line.amount end
    end
end
queueOneBag()
check("Bob's list still shows the wool", row(WOOL) and row(WOOL).shortfall == 9)
check("but Bob buys none of it here", buys(WOOL) == nil)
check("and buys his own thread", buys(THREAD) == 1)
loginAs(LOOM, {})
Queue:RefreshForCharacter()
check("Loom buys the wool for the bolts", buys(WOOL) == 9)
check("and not Bob's thread", buys(THREAD) == nil)

print(("\n%d passed, 0 failed"):format(checks))
