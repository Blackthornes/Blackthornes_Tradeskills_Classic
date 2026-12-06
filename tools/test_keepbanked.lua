-- Keep on This Character never stops the character's own crafts.
--
-- A player kept 3 Gold Power Cores in the bank (2026-11-28) and the keep was
-- made to hold them from crafts too. Then a player kept 12 Elemental Fire
-- in the bags and the list said to buy 4 (2026-11-29), and the owner said
-- the same day: kept items in the bank must count for your crafts too. The
-- keep only stops an item leaving the character. What must hold:
--   1. KeepHere:Spare (mail to another character) takes the keep out of the
--      bank first, then the bags, then the mail, and the bigger of
--      Tradeskills' and Butler's numbers wins.
--   2. The shopping list counts kept cores in the bank as had, and sends
--      you to the bank for them; no sub-craft is queued for them.
--   3. KeepHere:ForCrafts holds nothing back, in the bags, bank or mail.
--   4. With "Keep Kept Items Out of Crafts:" on (the owner, 2026-11-30),
--      the queue counts only what is past the keep, and Butler's switch,
--      set last, wins over this one's.


local function noop() end

local CORE, BAR, SCOPE = 10558, 3577, 10546
local CORE_RECIPE, SCOPE_RECIPE = 12584, 12597
local FIRE, CLOAK, CLOAK_RECIPE = 7068, 14134, 18422

local ns = {}
ns.NewModule = function(name) local m = {}; ns[name] = m; return m end
ns.RegisterCommand, ns.RegisterEvent = noop, noop
ns.Print, ns.PrintRaw, ns.Debug, ns.Warn = noop, noop, noop, noop
ns.COLORS = setmetatable({}, { __index = function() return "ffffffff" end })
ns.Util = { HasFunction = function(name) return type(_G[name]) == "function" end }

local settings = { valueOwnedMaterials = true, autoQueueSubCrafts = true,
    suggestOtherCharacters = false, countMailAsStock = true }
local ME = "Player-1-0000001"
ns.Config = {
    Get = function(_, key) return settings[key] end,
    GetCharacterKey = function() return ME end,
}

local RECIPES = {
    [CORE_RECIPE] = { recipeID = CORE_RECIPE, name = "Gold Power Core", outputItemID = CORE,
        quantityMin = 1, quantityMax = 1, reagents = { { itemID = BAR, quantity = 1 } } },
    [SCOPE_RECIPE] = { recipeID = SCOPE_RECIPE, name = "Scope", outputItemID = SCOPE,
        quantityMin = 1, quantityMax = 1, reagents = { { itemID = CORE, quantity = 1 } } },
    [CLOAK_RECIPE] = { recipeID = CLOAK_RECIPE, name = "Cloak of Fire", outputItemID = CLOAK,
        quantityMin = 1, quantityMax = 1, reagents = { { itemID = FIRE, quantity = 4 } } },
}
local record = {}
ns.Recipes = {
    GetAny = function(_, id) return RECIPES[id], ME end,
    GetAll = function() return RECIPES end,
    GetCharacterRecord = function() return record end,
}

local bags, bank, mail = {}, {}, {}
ns.Inventory = {
    GetBagCount = function(_, id) return bags[id] or 0 end,
    GetBankCount = function(_, id) return bank[id] or 0 end,
    GetMailCount = function(_, id) return mail[id] or 0 end,
    GetOwnedCount = function(_, id) return (bags[id] or 0) + (bank[id] or 0) + (mail[id] or 0) end,
    GetAltTotal = function() return 0 end,
}

-- A core costs far more to buy than its bar, so the queue makes one.
local PRICES = { [CORE] = 5000, [BAR] = 100, [SCOPE] = 20000, [FIRE] = 5300, [CLOAK] = 90000 }
ns.Prices = { GetValue = function(_, id) return PRICES[id] end }
ns.Vendor = { GetUnitPrice = function() return nil end, IsLimited = function() return false end }
ns.Profit = { Analyse = function() return nil end }
ns.db = { queue = {} }

assert(loadfile(lfs_cwd .. "/Logic/Cost.lua"))("Blackthornes_TS", ns)
assert(loadfile(lfs_cwd .. "/Logic/Queue.lua"))("Blackthornes_TS", ns)
assert(loadfile(lfs_cwd .. "/Logic/KeepHere.lua"))("Blackthornes_TS", ns)
local Queue, KeepHere = ns.Queue, ns.KeepHere

local passed, failed = 0, 0
local function check(label, got, want)
    local ok = got == want
    if ok then passed = passed + 1 else failed = failed + 1 end
    print(string.format("  %-60s %-8s %s", label, tostring(got), ok and "ok" or
        ("WRONG, wanted " .. tostring(want))))
end

local function Line(itemID)
    for _, line in ipairs(Queue:GetShoppingList()) do
        if line.itemID == itemID then return line end
    end
end

local function Queued(recipeID)
    for _, entry in ipairs(Queue:GetAll()) do
        if entry.recipeID == recipeID then return entry.quantity end
    end
    return 0
end

local function Reset()
    bags, bank, mail = {}, {}, {}
    ns.db.queue = {}
    ns.db.keepOnCharacter = nil
    ns.db.keepOutOfCrafts, ns.db.keepOutOfCraftsAt = nil, nil
    _G.BlackthornesButler = nil
end

print("what is spare past the keep")
do
    Reset()
    KeepHere:Set(CORE, 3)
    local b, k, m = KeepHere:Spare(CORE, 0, 3, 0)
    check("three in the bank, keep 3: none spare in the bank", k, 0)
    check("and none in the bags", b, 0)
    b, k, m = KeepHere:Spare(CORE, 2, 2, 1)
    check("the bank goes first", k, 0)
    check("then the bags", b, 1)
    check("the mail is left alone", m, 1)
    KeepHere:Set(CORE, 0)
    _G.BlackthornesButler = { KeepHere = { Count = function(_, id) return id == CORE and 4 or nil end } }
    check("Butler's number counts", KeepHere:Kept(CORE), 4)
    KeepHere:Set(CORE, 2)
    check("the bigger one wins", KeepHere:Kept(CORE), 4)
    _G.BlackthornesButler = { KeepHere = { Count = function() error("boom") end } }
    check("Butler raising is skipped", KeepHere:Kept(CORE), 2)
end

print("")
print("the queue with three cores kept in the bank")
do
    Reset()
    settings.autoQueueSubCrafts = false
    bank[CORE] = 3
    Queue:Add(SCOPE_RECIPE, 1)
    local line = Line(CORE)
    check("no keep: the bank's cores cover it", line and line.shortfall, 0)
    check("and the row sends you to the bank", line and line.needsBankTrip, true)

    KeepHere:Set(CORE, 3)
    line = Line(CORE)
    check("kept: still nothing to get", line and line.shortfall, 0)
    check("the kept cores count as had", line and line.have, 3)
    check("and show as in the bank", line and line.inBank, 3)
    check("so the row sends you to the bank", line and line.needsBankTrip, true)
    check("held for the craft", Queue:HeldBy(nil, CORE), 3)

    KeepHere:Set(CORE, KeepHere.MOST)
    check("Keep All: still nothing to get", Line(CORE).shortfall, 0)
    settings.autoQueueSubCrafts = true
end

print("")
print("no sub-craft for kept cores in the bank")
do
    Reset()
    bank[CORE] = 3
    KeepHere:Set(CORE, 3)
    Queue:Add(SCOPE_RECIPE, 1)
    Queue:RebuildDependencies()
    check("kept: no core queued to make", Queued(CORE_RECIPE), 0)
end

print("")
print("kept in the bags: still there for your own crafts")
do
    Reset()
    bags[FIRE] = 12
    _G.BlackthornesButler = { KeepHere = { Count = function(_, id) return id == FIRE and KeepHere.MOST or nil end } }
    Queue:Add(CLOAK_RECIPE, 1)
    local line = Line(FIRE)
    check("Butler keeps all 12: the row shows 12 had", line and line.have, 12)
    check("and nothing to buy", line and line.shortfall, 0)
    check("held for the craft", Queue:HeldBy(nil, FIRE), 12)
    Reset()
    KeepHere:Set(FIRE, KeepHere.MOST)
    local b, k, m = KeepHere:ForCrafts(FIRE, 12, 3, 2)
    check("Keep All: the bags still craft", b, 12)
    check("the bank still crafts", k, 3)
    check("the mail still crafts", m, 2)
    b, k = KeepHere:Spare(FIRE, 12, 3, 0)
    check("mailing away still keeps the bags", b, 0)
    check("and the bank", k, 0)
end

print("")
print("Keep Kept Items Out of Crafts")
do
    Reset()
    bags[FIRE] = 12
    KeepHere:Set(FIRE, 10)
    check("off by default", KeepHere:OutOfCrafts(), false)
    Queue:Add(CLOAK_RECIPE, 1)
    check("off: all 12 count", Line(FIRE).have, 12)
    KeepHere:SetOutOfCrafts(true)
    check("on: saved on", ns.db.keepOutOfCrafts, true)
    local line = Line(FIRE)
    check("on: only the 2 past the keep count", line.have, 2)
    check("on: 2 more to get", line.shortfall, 2)
    local b, k, m = KeepHere:ForCrafts(FIRE, 12, 3, 2)
    check("on: the bank's keep goes first", k, 0)
    check("then the bags", b, 5)
    check("the mail is left alone", m, 2)

    -- Butler's switch set later wins; this one set later wins back.
    local at = ns.db.keepOutOfCraftsAt
    _G.BlackthornesButler = { KeepHere = { OutOfCraftsSaved = function() return false, at + 5 end } }
    check("Butler turned it off later: off", KeepHere:OutOfCrafts(), false)
    KeepHere:SetOutOfCrafts(true)
    check("turned on here after that: on", KeepHere:OutOfCrafts(), true)
    _G.BlackthornesButler = { KeepHere = { OutOfCraftsSaved = function() error("boom") end } }
    check("Butler raising is skipped", KeepHere:OutOfCrafts(), true)
    check("this addon's switch is read by Butler", (KeepHere:OutOfCraftsSaved()), true)
end

print("")
print("the switch on: a kept part you can make is queued to make")
do
    -- Found in a bug pass (2026-12-01): with the switch on, the materials
    -- list left the kept cores out and said to buy one, while the queue
    -- still counted them and queued no core to make.
    Reset()
    bank[CORE] = 3
    bags[BAR] = 5
    KeepHere:Set(CORE, 3)
    KeepHere:SetOutOfCrafts(true)
    Queue:Add(SCOPE_RECIPE, 1)
    check("the kept cores are not held for the craft", Queue:HeldBy(nil, CORE), 0)
    check("a core is queued to make", Queued(CORE_RECIPE), 1)
    local line = Line(CORE)
    check("and no core is on the list to buy", line and line.shortfall or 0, 0)

    KeepHere:SetOutOfCrafts(false)
    Queue:RebuildDependencies()
    check("the switch off: the kept cores cover it again", Queued(CORE_RECIPE), 0)
end

_G.BlackthornesButler = nil
ns.db.keepOnCharacter = nil

if failed > 0 then
    error(string.format("FAIL -- %d of %d keep for crafts checks wrong", failed, passed + failed))
end
print(string.format("PASS -- kept items still count for your own crafts (%d checks)", passed))
