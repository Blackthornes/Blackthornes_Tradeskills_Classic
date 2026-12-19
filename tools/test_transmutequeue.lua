-- A craft with a cooldown is not queued as a sub-craft.
--
-- On Discord (2026-12-14): an Engineering craft needed 16 Truesilver Bars,
-- and with the queue shared across characters it asked for 16 Mithril Bars
-- to transmute into them, one transmute a day. The cost engine already
-- left cooldown crafts out (Cost:RebuildOutputIndex); the queue's own list
-- of who makes what (MakersByOutput) and the alt craft offer
-- (AltRecipesByOutput) did not. Set to Make on the Level Up tab, it is
-- queued as before.
--
-- Drives the real Cost.lua and Queue.lua.

local ns = {}
ns.NewModule = function(name) local m = {}; ns[name] = m; return m end
ns.RegisterCommand = function() end
ns.RegisterEvent = function() end
ns.PrintRaw, ns.Debug, ns.Warn, ns.Print = function() end, function() end, function() end, function() end

time = function() return 1000000 end

local GADGET, TRUESILVER, MITHRIL = 9000, 6037, 3860
local ME, ALT = "Player-ME", "Player-ALT"

ns.Util = { IsBoundOnPickup = function() return false end }

local settings = { valueOwnedMaterials = true }
ns.Config = {
    Get = function(_, key) return settings[key] end,
    GetCharacterKey = function() return ME end,
}

local recipes = {
    [10] = { recipeID = 10, name = "Truesilver Gadget", outputItemID = GADGET, quantityMin = 1,
        reagents = { { itemID = TRUESILVER, quantity = 16 } } },
    [11480] = { recipeID = 11480, name = "Transmute: Mithril to Truesilver", outputItemID = TRUESILVER,
        quantityMin = 1, reagents = { { itemID = MITHRIL, quantity = 1 } } },
}

local mine = recipes
ns.Recipes = {
    GetAll = function() return mine end,
    Get = function(_, id) return recipes[id] end,
    GetAny = function(_, id) return recipes[id], ME end,
    GetCharacterName = function(_, key) return key == ALT and "Alt" or "Me" end,
}

local bags = {}
ns.Inventory = {
    GetBagCount = function(_, id) return bags[id] or 0 end,
    GetBankCount = function() return 0 end,
    GetMailCount = function() return 0 end,
    GetOwnedCount = function(_, id) return bags[id] or 0 end,
    GetAltTotal = function() return 0 end,
}

-- Mithril is cheaper than Truesilver: transmuting beats buying on price.
local auction = { [MITHRIL] = 300, [TRUESILVER] = 1000 }
ns.Prices = { GetValue = function(_, id) return auction[id] end }
ns.Vendor = { GetUnitPrice = function() return nil end, IsLimited = function() return false end }

assert(loadfile(lfs_cwd .. "/Logic/Cost.lua"))("Blackthornes_TS", ns)
assert(loadfile(lfs_cwd .. "/Logic/Queue.lua"))("Blackthornes_TS", ns)

ns.Profit = { Analyse = function() return { priceable = false } end }

local Queue, Cost = ns.Queue, ns.Cost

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

local function row(itemID)
    for _, line in ipairs(Queue:GetShoppingList()) do
        if line.itemID == itemID then return line end
    end
end

local function start(characters)
    ns.db = { queue = {}, characters = characters
        or { [ME] = { name = "Me", realm = "Forever", recipes = recipes } } }
    Cost:InvalidateIndex()
    Queue:Add(10, 1)
end

check("the transmute is a cooldown craft", Cost:IsCooldownCraft(11480, recipes[11480]))

for _, mode in ipairs({ "one character", "shared with alts" }) do
    settings.queueAltCrafting = mode == "shared with alts"
    for _, held in ipairs({ 0, 16 }) do
        print(("\n%s, %d Mithril Bars held"):format(mode, held))
        bags = { [MITHRIL] = held }
        start()
        check("no transmute is queued", entryFor(11480) == nil)
        check("the Truesilver is bought", row(TRUESILVER) and row(TRUESILVER).shortfall == 16)
        check("no Mithril is bought for it", row(MITHRIL) == nil)

        Cost:SetSubCraftChoice(11480, "make", "Transmute: Mithril to Truesilver")
        Queue:RebuildDependencies()
        check("set to Make, the transmute is queued",
            entryFor(11480) and entryFor(11480).quantity == 16)
        Cost:SetSubCraftChoice(11480, nil)
        Queue:RebuildDependencies()
        check("back to the usual, it leaves the queue", entryFor(11480) == nil)
    end
end

print("\nanother character knows the transmute")

bags = {}
mine = { [10] = recipes[10] }
start({
    [ME] = { name = "Me", realm = "Forever", recipes = mine },
    [ALT] = { name = "Alt", realm = "Forever", recipes = { [11480] = recipes[11480] } },
})
settings.queueAltCrafting = false
check("the alt is not suggested for it", Queue:GetAltCraftOffer(TRUESILVER, 16, 1000) == nil)
settings.queueAltCrafting = true
Queue:RebuildDependencies()
check("nor handed to the alt when alts make sub-crafts", entryFor(11480) == nil)
check("the Truesilver is bought", row(TRUESILVER) and row(TRUESILVER).shortfall == 16)

Cost:SetSubCraftChoice(11480, "make", "Transmute: Mithril to Truesilver")
Queue:RebuildDependencies()
check("set to Make, the alt transmutes it", entryFor(11480) and entryFor(11480).crafter == ALT)
settings.queueAltCrafting = false
check("and the alt is suggested for it", Queue:GetAltCraftOffer(TRUESILVER, 16, 1000) ~= nil)
Cost:SetSubCraftChoice(11480, nil)

print(("\n%d checks passed"):format(checks))
