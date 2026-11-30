-- Blackthornes Tradeskills -- Logic/KeepHere.lua
-- Keep a number of an item on one character, so the Sell list offers only
-- what is past it (a player asked, the owner said build it, 2026-10-18).
-- The Sell list's x hides an item on every character; this is for one.
--
-- Butler has the same choice ("Keep on This Character", its
-- Logic/KeepHere.lua). Where both have a number, the bigger one wins, in
-- both addons: SisterKeeps reads Butler's, and Butler reads this one,
-- inside a pcall, read only:
--
--   _G.BlackthornesTS.KeepHere:Count(itemID)   -- how many to keep here, or nil
--   _G.BlackthornesTS.KeepHere.IsAll(count)    -- true for Keep All
--
--   _G.BlackthornesTS.KeepHere:OutOfCraftsSaved() -- on, when it was set
--
-- Keep both stable; if one changes, change Butler's Logic/KeepHere.lua too.
--
-- "Keep Kept Items Out of Crafts:" (the owner, 2026-11-30, off by
-- default): while on, this character's own crafts leave its keep alone,
-- as mail to another character does (ForCrafts asks Spare). Off, the keep
-- only stops an item leaving (2026-11-29). One switch for both addons:
-- each saves its own `keepOutOfCrafts` and `keepOutOfCraftsAt` (account
-- wide, never renamed) and reads the other's, the newest winning, so a
-- switch flipped while the other addon was off still counts.
--
-- Saved account wide, by character GUID, never renamed:
--   keepOnCharacter = { [GUID] = { [itemID] = count } }
-- A character whose GUID the client won't give (a dungeon, before the key
-- is known) reads nothing and writes nothing.

local _, ns = ...
local L = ns.L or setmetatable({ Format = string.format }, { __index = function(_, key) return key end })

local KeepHere = ns.NewModule("KeepHere")

-- The most a box takes. Keep All saves this, so every one stays.
KeepHere.MOST = 9999

-- Moves whenever a number is set, so lists that show them know to redraw.
KeepHere.version = 0

--- True when the number means every one (Keep All).
function KeepHere.IsAll(count)
    return type(count) == "number" and count >= KeepHere.MOST
end

--- The number as a player reads it: "All" for Keep All.
function KeepHere.Shown(count)
    if KeepHere.IsAll(count) then return L["All"] end
    return tostring(count or 0)
end

local function Clean(count)
    count = math.floor(tonumber(count) or 0)
    return math.max(0, math.min(KeepHere.MOST, count))
end

--- The character playing's GUID, or nil when it isn't known.
function KeepHere.PlayerKey()
    local key = ns.Config and ns.Config.GetCharacterKey and ns.Config:GetCharacterKey()
    if type(key) == "string" and key:find("^Player%-") then return key end
    return nil
end

local function List(make)
    local key = KeepHere.PlayerKey()
    if not key or not ns.db then return nil end
    local all = ns.db.keepOnCharacter
    if type(all) ~= "table" then
        if not make then return nil end
        all = {}
        ns.db.keepOnCharacter = all
    end
    local mine = all[key]
    if type(mine) ~= "table" then
        if not make then return nil end
        mine = {}
        all[key] = mine
    end
    return mine
end

--- How many of an item the character playing keeps, or nil for none.
function KeepHere:Count(itemID)
    itemID = tonumber(itemID)
    local mine = itemID and List()
    local count = mine and Clean(mine[itemID]) or 0
    if count > 0 then return count end
    return nil
end

--- How many of an item the character playing keeps, its own number or
--- Butler's, the bigger one (the owner, 2026-10-18): 0 for none. Read
--- inside a pcall; Butler's is read only.
function KeepHere:Kept(itemID)
    local keep = self:Count(itemID) or 0
    local butler = _G.BlackthornesButler
    local theirs = type(butler) == "table" and type(butler.KeepHere) == "table" and butler.KeepHere
    if theirs and type(theirs.Count) == "function" then
        local ok, count = pcall(theirs.Count, theirs, itemID)
        count = ok and tonumber(count) or 0
        if count > keep then keep = math.min(KeepHere.MOST, math.floor(count)) end
    end
    return keep
end

--- What of an item the character playing can give away: its bags, bank
--- and mail less what it keeps, for mail to another character. The keep
--- comes out of the bank first, then the bags, then the mail. Its own
--- crafts ask ForCrafts, which holds nothing back. Returns the three
--- counts left.
function KeepHere:Spare(itemID, bags, bank, mail)
    bags, bank, mail = math.max(0, tonumber(bags) or 0), math.max(0, tonumber(bank) or 0), math.max(0, tonumber(mail) or 0)
    local keep = self:Kept(itemID)
    if keep <= 0 then return bags, bank, mail end
    local fromBank = math.min(bank, keep)
    keep = keep - fromBank
    local fromBags = math.min(bags, keep)
    keep = keep - fromBags
    return bags - fromBags, bank - fromBank, math.max(0, mail - keep)
end

--- What of an item the character playing can use for its own crafts: all
--- of it, bags, bank and mail, unless "Keep Kept Items Out of Crafts:"
--- is on, then what is past the keep. The keep only stops an item leaving the
--- character (mail to another, the Sell list), never its own crafts (a
--- player kept their 12 Elemental Fire and the list said to buy 4,
--- 2026-11-29; the owner, the same day: the bank counts too). Mailing to
--- another character asks Spare, which holds the keep. Returns the three
--- counts.
function KeepHere:ForCrafts(itemID, bags, bank, mail)
    if self:OutOfCrafts() then return self:Spare(itemID, bags, bank, mail) end
    return math.max(0, tonumber(bags) or 0), math.max(0, tonumber(bank) or 0), math.max(0, tonumber(mail) or 0)
end

--- This addon's own "Keep Kept Items Out of Crafts:": on, and when it was
--- set (0 for never). Butler reads it, read only.
function KeepHere:OutOfCraftsSaved()
    local db = ns.db
    if type(db) ~= "table" then return false, 0 end
    return db.keepOutOfCrafts == true, tonumber(db.keepOutOfCraftsAt) or 0
end

-- Butler's switch: on, and when it was set (0 for never or not loaded).
local function ButlerOutOfCrafts()
    local butler = _G.BlackthornesButler
    local theirs = type(butler) == "table" and type(butler.KeepHere) == "table" and butler.KeepHere
    if not (theirs and type(theirs.OutOfCraftsSaved) == "function") then return false, 0 end
    local ok, on, at = pcall(theirs.OutOfCraftsSaved, theirs)
    if not ok then return false, 0 end
    return on == true, tonumber(at) or 0
end

--- True while kept items stay out of this character's crafts: this
--- addon's switch or Butler's, whichever was set last.
function KeepHere:OutOfCrafts()
    local on, at = self:OutOfCraftsSaved()
    local theirOn, theirAt = ButlerOutOfCrafts()
    if theirAt > at then return theirOn end
    return on
end

--- Turn "Keep Kept Items Out of Crafts:" on or off, for both addons.
function KeepHere:SetOutOfCrafts(on)
    if type(ns.db) ~= "table" then return end
    local _, mine = self:OutOfCraftsSaved()
    local _, theirs = ButlerOutOfCrafts()
    ns.db.keepOutOfCrafts = on and true or false
    ns.db.keepOutOfCraftsAt = math.max(type(time) == "function" and time() or 0, mine + 1, theirs + 1)
    KeepHere.version = KeepHere.version + 1
end

--- Keep `count` of an item on the character playing. 0 or nil takes it off
--- the list. True, or false and why.
function KeepHere:Set(itemID, count)
    itemID = tonumber(itemID)
    if not itemID then return false end
    if not self.PlayerKey() then
        return false, L["Tradeskills can't tell which character you're on right now. Try again outside the dungeon."]
    end
    count = Clean(count)
    local mine = List(count > 0)
    if mine then mine[itemID] = count > 0 and count or nil end
    self.version = self.version + 1
    if ns.SisterKeeps then ns.SisterKeeps:Forget() end
    if ns.Posting then ns.Posting.changes = (ns.Posting.changes or 0) + 1 end
    if ns.PostPanel and ns.PostPanel.Refresh then ns.PostPanel:Refresh() end
    if ns.UI and ns.UI.RefreshActiveTab then ns.UI:RefreshActiveTab() end
    return true
end

--- The character playing's list: { itemID, count, name }, A to Z.
function KeepHere:Items()
    local list = {}
    for itemID, count in pairs(List() or {}) do
        count = Clean(count)
        if type(itemID) == "number" and count > 0 then
            local name
            if C_Item and type(C_Item.GetItemInfo) == "function" then
                local ok, itemName = pcall(C_Item.GetItemInfo, itemID)
                if ok and type(itemName) == "string" and itemName ~= "" then name = itemName end
            end
            list[#list + 1] = { itemID = itemID, count = count, name = name or ("item " .. itemID) }
        end
    end
    table.sort(list, function(a, b)
        if a.name ~= b.name then return a.name < b.name end
        return a.itemID < b.itemID
    end)
    return list
end
