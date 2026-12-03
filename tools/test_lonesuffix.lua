-- A random green whose own suffix nobody else is listing (a player's
-- report, 2026-12-03): the auction house held other suffixes of the same
-- girdle but none "of the Bandit", yet Butler Says Wait read "Auction
-- usually 70s 86c, now 50s 33c". The "now" was the cheapest OTHER suffix
-- (52s 98c after the cut), so the Sell list held back an item its owner was
-- the only seller of.
--
-- What must hold:
--   1. A suffix copy's rival (Prices:GetSuffixRival) is its own suffix's,
--      never the item's, whether or not the suffix is placed yet.
--   2. A suffix copy with nobody else listing it has no "price today", so
--      Butler has nothing to compare and never says Wait on a price drop.
--   3. A plain copy, and a suffix that is listed, keep their rival.

local GLOBALS = { "time", "GetTime", "C_Item", "GetItemInfo", "GetLocale", "C_AuctionHouse" }
local saved = {}
for _, key in ipairs(GLOBALS) do saved[key] = _G[key] end

local passed, failed = 0, 0
local function check(label, condition)
    if condition then passed = passed + 1 else failed = failed + 1 end
    print(("  %s  %s"):format(condition and "ok" or "WRONG", label))
end

local now = 1000000
time = function() return now end
GetTime = function() return now end
GetLocale = function() return "enUS" end

-- Era links carry the suffix in the link itself, so nothing is learned.
local GIRDLE, PLAIN_ITEM = 9776, 9999
local HEAL_KEY, BANDIT_KEY = 14400, 14401
local HEAL_BONUS, BANDIT_BONUS = 12800, 12801
local BONUS_NAME = { [HEAL_BONUS] = " of Healing", [BANDIT_BONUS] = " of the Bandit" }
local BASE = { [GIRDLE] = "Brigade Girdle", [PLAIN_ITEM] = "Plain Belt" }

local function Link(itemID, bonus)
    local tail = bonus and BONUS_NAME[bonus] or ""
    local key = bonus == HEAL_BONUS and HEAL_KEY or bonus == BANDIT_BONUS and BANDIT_KEY or nil
    return ("|cff1eff00|Hitem:%d::::::%s:0:38|h[%s%s]|h|r"):format(
        itemID, key or "", BASE[itemID], tail)
end

local namesLoaded = true
C_Item = {
    GetItemInfo = function(item)
        if not namesLoaded then return nil end
        if type(item) == "number" then return BASE[item] end
        local itemID = tonumber(item:match("item:(%d+)"))
        local key = tonumber(item:match("item:%d+::::::(%d+)"))
        local bonus = key == HEAL_KEY and HEAL_BONUS or key == BANDIT_KEY and BANDIT_BONUS or nil
        return BASE[itemID] and (BASE[itemID] .. (bonus and BONUS_NAME[bonus] or "")) or nil
    end,
}
GetItemInfo = C_Item.GetItemInfo
C_AuctionHouse = { GetItemKeyInfo = function() return nil end }

local ns = {}
ns.COLORS = setmetatable({}, { __index = function() return "ffffffff" end })
ns.NewModule = function(name) local m = {}; ns[name] = m; return m end
ns.RegisterCommand = function() end
ns.RegisterEvent = function() return true end
ns.Print, ns.PrintRaw, ns.Debug, ns.Warn = function() end, function() end, function() end, function() end

assert(loadfile(lfs_cwd .. "/Core/Util.lua"))("Blackthornes_TS", ns)

local priceTable = {}
ns.Config = {
    Get = function() return nil end,
    GetPriceTable = function() return priceTable end,
    GetRealmKey = function() return "TestRealm" end,
}
ns.db = {}
assert(loadfile(lfs_cwd .. "/Data/Prices.lua"))("Blackthornes_TS", ns)
local Prices = ns.Prices
Prices.GetMine = function() return nil end

local BANDIT, HEALING, PLAIN = Link(GIRDLE, BANDIT_BONUS), Link(GIRDLE, HEAL_BONUS), Link(PLAIN_ITEM)

-- Today's scan: the girdle is listed (other suffixes, cheapest 52s 98c by
-- someone else), and so is the plain belt.
Prices:Record(GIRDLE, 74000, 5298, 12, now, 5298, nil)
Prices:Record(PLAIN_ITEM, 3000, 2500, 4, now, 2500, nil)

print("\nno suffix prices kept for the item yet")

local rival, isSuffix = Prices:GetSuffixRival(BANDIT)
check("the Bandit copy has no rival of its own", rival == nil and isSuffix == true)
check("a plain copy is no suffix copy", select(2, Prices:GetSuffixRival(PLAIN)) == false)

print("\nother suffixes kept, Bandit's not")

Prices:RecordSuffix(GIRDLE, HEAL_KEY, 13000, 12958, 12958, 2, now)
check("a listed suffix keeps its own rival", Prices:GetSuffixRival(HEALING) == 12958)
check("the Bandit copy, not placed, has none", Prices:GetSuffixRival(BANDIT) == nil)

-- Bandit placed (seen on an earlier day), but not listed today: its old
-- reading is two weeks gone.
Prices:RecordSuffix(GIRDLE, BANDIT_KEY, 7400, 7400, 7400, 1, now - 15 * 24 * 3600)
check("the Bandit copy, placed but long gone, has none", Prices:GetSuffixRival(BANDIT) == nil)

print("\nan item name the game has not loaded yet")

ns.db.suffixWords = nil
namesLoaded = false
rival, isSuffix = Prices:GetSuffixRival(Link(GIRDLE, BANDIT_BONUS))
check("a copy with a bonus on an item that keeps suffix prices is a suffix copy", rival == nil and isSuffix == true)
check("a plain copy is still none", select(2, Prices:GetSuffixRival(PLAIN)) == false)
namesLoaded = true

print("\nwhat Butler is told")

-- Butler:Advise for the Bandit copy, through the real Prices.
ns.Profit = { NetFromListing = function(_, _, unit) return unit * 0.95 end }
ns.Prices.IsStale = function() return false end
ns.Util.IsBoundOnPickup = function() return false end
ns.Disenchant = {
    GetItemFacts = function() return { quality = 2 } end,
    IsDisenchantable = function() return nil end,
}
ns.Config.GetCharacterKey = function() return "Player-1" end
ns.db.characters = { ["Player-1"] = { name = "Mia", realm = "R", faction = "Alliance" } }
ns.Queue = { version = 0, GetAll = function() return {} end, CanMail = function() return false end }
ns.Inventory = { changes = 0, GetBankCount = function() return 0 end }
ns.QueueMail = {
    GetPlan = function() return {}, {} end,
    GetDeliveries = function() return {} end,
    GetDisenchanter = function() return nil end,
    GetDisenchantQuality = function() return 2 end,
    FindCharacter = function() return nil end,
}
ns.Recipes = { GetShortCharacterName = function() return "Mia" end }
assert(loadfile(lfs_cwd .. "/Core/Characters.lua"))("Blackthornes_TS", ns)
assert(loadfile(lfs_cwd .. "/Logic/Butler.lua"))("Blackthornes_TS", ns)

ns.db.suffixWords = nil
priceTable[GIRDLE].suffixes = nil
local answer = ns.Butler:Advise(BANDIT)
check("Butler gets an answer", type(answer) == "table")
check("but no price today, so nothing to wait for", answer and answer.auctionNow == nil)
local healing = ns.Butler:Advise(PLAIN)
check("a plain copy still has a price today", healing and healing.auctionNow ~= nil)

for _, key in ipairs(GLOBALS) do _G[key] = saved[key] end

print(("\n%d passed, %d failed"):format(passed, failed))
if failed > 0 then error(("%d check(s) failed"):format(failed)) end
