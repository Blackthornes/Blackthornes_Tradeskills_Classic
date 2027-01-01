-- The goblin auction house's cut (from Forever's 579ea39, 2026-12-26).
--
-- The goblin houses keep 15% of a sale, and every profit sum took off 5%.
-- What must hold:
--   1. With a goblin house open, the cut is 15%, and the net of a listing
--      takes off 15%.
--   2. At your own side's house, or with none open, it is 5%.
--   3. A cut the player typed in Settings counts at both, and the setting
--      itself is never written.
--   4. Lists kept from before are worked out again when a goblin house opens
--      and when it closes.
--   5. No file reads the setting past Util.AuctionCut.

local passed, failed = 0, 0
local function check(label, got, want)
    if got == want then
        passed = passed + 1
        print(("  ok    %-50s %s"):format(label, tostring(got)))
    else
        failed = failed + 1
        print(("  FAIL  %-50s got %s, want %s"):format(label, tostring(got), tostring(want)))
    end
end

local function Source(path)
    local handle = assert(io.open(lfs_cwd .. "/" .. path, "r"))
    local text = handle:read("*a")
    handle:close()
    return text
end

local saved = { CreateFrame = CreateFrame, C_Timer = C_Timer, UnitExists = UnitExists,
    UnitFactionGroup = UnitFactionGroup, time = time }

CreateFrame = function()
    return setmetatable({}, { __index = function() return function() end end })
end
C_Timer = { After = function() end }
time = time or os.time

local ns = {}
local handlers = {}
ns.NewModule = function(name) local m = {}; ns[name] = m; return m end
ns.RegisterCommand = function() end
ns.RegisterEvent = function(_, event, fn) handlers[event] = fn return true end
ns.Print, ns.PrintRaw, ns.Debug, ns.Warn = function() end, function() end, function() end, function() end

local settings = { auctionCut = 0.05, ignoreDeposit = true }
local writes = 0
ns.Config = {
    Get = function(_, k) return settings[k] end,
    Set = function(_, k, v) writes = writes + 1 settings[k] = v end,
    GetRealmKey = function() return "Realm-Horde" end,
    GetPriceTable = function() return {} end,
}
ns.Prices = { changes = 0, Touch = function(self) self.changes = self.changes + 1 end }
ns.Scanner = { isAuctionHouseOpen = false }

assert(loadfile(lfs_cwd .. "/Core/Util.lua"))("Blackthornes_TS", ns)
local Util = ns.Util
assert(loadfile(lfs_cwd .. "/Data/Auctions.lua"))("Blackthornes_TS", ns)
ns.Auctions:OnEnable()
ns.Posting = { GetCachedUnitDeposit = function() return 0 end }
assert(loadfile(lfs_cwd .. "/Logic/Profit.lua"))("Blackthornes_TS", ns)
local Profit = ns.Profit

local npcSide
UnitExists = function(unit) return unit == "npc" and npcSide ~= nil end
UnitFactionGroup = function(unit) if unit == "npc" then return npcSide end return "Horde" end

local function Open(side)
    npcSide = side
    ns.Scanner.isAuctionHouseOpen = true
    handlers.AUCTION_HOUSE_SHOW(ns.Auctions, "AUCTION_HOUSE_SHOW")
end
local function Close()
    npcSide = nil
    ns.Scanner.isAuctionHouseOpen = false
    handlers.AUCTION_HOUSE_CLOSED(ns.Auctions, "AUCTION_HOUSE_CLOSED")
end
local function Percent() return math.floor(Util.AuctionCut() * 100 + 0.5) end
local function Net() return math.floor(Profit:NetFromListing(1, 1000) + 0.5) end

print("")
print("goblin cut: none open, and your own side's")
check("5% with none open", Percent(), 5)
Open("Horde")
check("5% at your own side's", Percent(), 5)
check("a 10s listing brings in 9s 50c", Net(), 950)
local before = ns.Prices.changes
Close()
check("and closing it moves nothing", ns.Prices.changes, before)

print("")
print("goblin cut: at a goblin auction house")
Open("Neutral")
check("the lists are worked out again", ns.Prices.changes > before, true)
check("15% comes off the sale", Percent(), 15)
check("a 10s listing brings in 8s 50c", Net(), 850)
check("asked for home, it is still 5%", math.floor(Util.AuctionCut("home") * 100 + 0.5), 5)
check("the setting is not written", settings.auctionCut, 0.05)
before = ns.Prices.changes
Close()
check("closing it works the lists out again", ns.Prices.changes > before, true)
check("and 5% comes off once more", Percent(), 5)

UnitFactionGroup = function() return nil end
Open("Neutral")
check("no side at all is a goblin too", Percent(), 15)
Close()
UnitFactionGroup = function(unit) if unit == "npc" then return npcSide end return "Horde" end

print("")
print("goblin cut: a cut the player typed")
settings.auctionCut = 0.1
check("counts with no house open", Percent(), 10)
Open("Neutral")
check("and at the goblins'", Percent(), 10)
check("and stays as typed", settings.auctionCut, 0.1)
settings.auctionCut = 0
check("none at all is a cut typed too", Percent(), 0)
settings.auctionCut = 0.05
Close()
check("nothing wrote a setting", writes, 0)

print("")
print("goblin cut: every sum asks the one function")
for _, path in ipairs({ "Logic/CraftedCost.lua", "Logic/Disenchant.lua", "Logic/DisenchantLedger.lua",
    "Logic/LevelUp.lua", "Logic/Profit.lua", "UI/PostPanel.lua", "UI/Tab_Deals.lua",
    "UI/RecipeBookView.lua", "UI/Tab_Disenchanting.lua" }) do
    local src = Source(path)
    check(path .. " asks Util.AuctionCut", src:find("Util.AuctionCut(", 1, true) ~= nil, true)
    local direct = src:gsub('if type%(cut%) ~= "number" then cut = ns%.Config[^\n]*', "")
    check(path .. " reads no cut itself", direct:find('Get("auctionCut")', 1, true) == nil, true)
end

for k, v in pairs(saved) do _G[k] = v end

print(("\n%d passed, %d failed"):format(passed, failed))
if failed > 0 then error("goblin cut: " .. failed .. " failed") end
