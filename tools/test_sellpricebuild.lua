-- A vendor price saved under an older game build is read again (2026-12-13).
--
-- From Forever: a game build there lowered two vendor prices, and a save
-- from before it kept the old price and offered a vendor flip that lost
-- gold. The addon keeps each item's price in the save (itemFacts), so a
-- price now keeps the build it was read under, and one from another build
-- is read again.
--
-- What this pins down:
--   * a price saved under another build is read again from the game;
--   * until it is, the Deals tab offers no vendor flip on it;
--   * a price read under this build is not read again.

local ns = {}
ns.COLORS = setmetatable({}, { __index = function() return "ffffffff" end })
ns.NewModule = function(name) local m = {}; ns[name] = m; return m end
ns.RegisterCommand = function() end
ns.RegisterEvent = function() end
ns.Print, ns.PrintRaw, ns.Debug, ns.Warn = function() end, function() end, function() end, function() end

local GLOBALS = { "C_Item", "GetTime", "C_TooltipInfo", "GetBuildInfo", "CreateFrame" }
local saved = {}
for _, key in ipairs(GLOBALS) do saved[key] = _G[key] end

GetTime = function() return 1 end
local function noop() end
CreateFrame = function()
    return setmetatable({}, { __index = function(_, k)
        if type(k) == "string" and k:match("^%u") then return noop end
    end })
end
time = time or os.time

local CHUNK, STONE = 9999, 9998

-- What the client says a vendor pays now.
local sells = { [STONE] = 5000, [CHUNK] = 5000 }
local cached = true

C_Item = {
    GetItemInfo = function(itemID)
        if not cached or not sells[itemID] then return nil end
        return "item" .. itemID, nil, 2, 60, 1, "Type", "Sub", 20, "", 1, sells[itemID], 7, 1, 0
    end,
    GetItemInfoInstant = function(itemID) return itemID end,
    IsItemDataCachedByID = function() return cached end,
    RequestLoadItemDataByID = function() end,
}

local tooltipReads = 0
C_TooltipInfo = {
    GetItemByID = function(itemID)
        if not cached then return nil end
        tooltipReads = tooltipReads + 1
        return { lines = { { type = 0, leftText = "item" .. itemID }, { type = 11, price = sells[itemID] } } }
    end,
}

GetBuildInfo = function() return "1.60.1", "71346", "Dec 9 2026", 16001 end

assert(loadfile(lfs_cwd .. "/Core/Util.lua"))("Blackthornes_TS", ns)

local records = {
    [CHUNK] = { rivalMin = 23000, quantity = 4 },
}

ns.Config = { Get = function() return 0 end, GetCharacterKey = function() return "Tester-Realm" end }
ns.Prices = {
    GetTable = function() return records end,
    GetValue = function() return nil end,
    GetAge = function() return 600 end,
    IsStale = function() return false end,
    Count = function() return 1 end,
}
ns.Cost = { InvalidateIndex = function() end }

-- Saved before build 71346, when the client said 2g 50c. The oldest saves
-- carry no build at all.
ns.db = { characters = {}, itemFacts = {
    [CHUNK] = { n = "item" .. CHUNK, q = 2, l = 60, c = 7, e = "", v = 25000, vt = 2 },
    [STONE] = { n = "item" .. STONE, q = 2, l = 60, c = 7, e = "", v = 25000, vt = 2, b = "71309" },
} }

assert(loadfile(lfs_cwd .. "/Data/VendorPrices.lua"))("Blackthornes_TS", ns)
assert(loadfile(lfs_cwd .. "/Data/Vendor.lua"))("Blackthornes_TS", ns)
assert(loadfile(lfs_cwd .. "/Logic/Disenchant.lua"))("Blackthornes_TS", ns)
assert(loadfile(lfs_cwd .. "/Logic/VendorFlips.lua"))("Blackthornes_TS", ns)

local Disenchant, VendorFlips = ns.Disenchant, ns.VendorFlips

local checks = 0
local function check(label, condition)
    checks = checks + 1
    if not condition then error(("FAILED: %s"):format(label), 2) end
    print(("  ok  %s"):format(label))
end

local function Find(rows, itemID)
    for _, row in ipairs(rows) do
        if row.itemID == itemID then return row end
    end
end

print("\na price saved under an older build is read again")

-- The client can't read it yet: the old price is held back from the Deals tab.
cached = false
check("not read yet, so it is unsure", Disenchant:SellPriceUnsure(CHUNK))
check("no 2s 30c flip to sell for 2g 50c", Find(VendorFlips:GetAuctionRows(), CHUNK) == nil)

-- The client sends it.
cached = true
Disenchant:OnItemInfoReceived(CHUNK, true)
check("read again: 50s", Disenchant:GetSellPrice(CHUNK) == 5000)

-- One the client already holds is read again at once.
check("one from build 71309 is read again too", Disenchant:GetSellPrice(STONE) == 5000
    and ns.db.itemFacts[STONE].b == "71346")
check("saved with this build", ns.db.itemFacts[CHUNK].b == "71346")
check("no longer unsure", not Disenchant:SellPriceUnsure(CHUNK))
check("and no flip at 2s 30c", Find(VendorFlips:GetAuctionRows(), CHUNK) == nil)

print("\na price read under this build stays")

tooltipReads = 0
Disenchant:GetSellPrice(CHUNK)
Disenchant:GetSellPrice(CHUNK)
check("not read again", tooltipReads == 0)

records[CHUNK].rivalMin = 4000
local flip = Find(VendorFlips:GetAuctionRows(), CHUNK)
check("under 50s it is a flip again", flip and flip.gain == 1000)

print("\nan unreadable build changes nothing")

GetBuildInfo = function() error("secret") end
ns.db.itemFacts[CHUNK].b = "71309"
-- The build is read once a session, so this load starts fresh.
assert(loadfile(lfs_cwd .. "/Logic/Disenchant.lua"))("Blackthornes_TS", ns)
check("the saved price stands", ns.Disenchant:GetSellPrice(CHUNK) == 5000)

for _, key in ipairs(GLOBALS) do _G[key] = saved[key] end

print(("\n%d checks passed"):format(checks))
