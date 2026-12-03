-- Logic/Butler.lua's TripFor outside WoW.
--
-- Equipment's Find Upgrades sheet shows the trip a crafted upgrade takes
-- from the alt who makes it to the character playing (2026-12-03). What
-- must hold:
--   1. Before the click: who makes it, and who would mail what to them.
--   2. Queued: materials still to mail (with who and how many), materials
--      on their way, and whether the crafter has everything.
--   3. Made and owed: stage "made"; mailed back: stage "mailed".
--   4. The player makes it: `mine`. No recipe read anywhere: `unread`.
--   5. Never an alt on the other side or another realm, one left out in
--      Butler, or gear that binds on pickup. Never raises.

GetTime = function() return 100 end
time = function() return 1000 end

local ns = {}
ns.NewModule = function(name) local m = {} ns[name] = m return m end

local ANA, WYN, BRAN, CY = "Player-1", "Player-2", "Player-3", "Player-4"
ns.db = {
  characters = {
    [ANA] = { name = "Ana", surname = "Blackthorne", realm = "R", faction = "Alliance" },
    [WYN] = { name = "Wyneth", surname = "Ashdown", realm = "R", faction = "Alliance",
      recipes = { [100] = true }, professions = { { name = "Tailoring", skillLineID = 197, skillLevel = 165 } } },
    [BRAN] = { name = "Brannoc", surname = "Hale", realm = "R", faction = "Alliance",
      inventory = { [4305] = 5 } },
    [CY] = { name = "Cy", surname = "Horde", realm = "R", faction = "Horde",
      inventory = { [4305] = 50 }, recipes = { [100] = true } },
  },
}
local selfKey = ANA
ns.Config = { GetCharacterKey = function() return selfKey end, Get = function() return nil end }

local GLOVES, BOLT, DYE = 7064, 4305, 6260
local recipes = {
  [100] = { name = "Azure Silk Gloves", outputItemID = GLOVES, skillLineID = 197,
    reagents = { { itemID = BOLT, quantity = 3 }, { itemID = DYE, quantity = 2 } } },
}
ns.Recipes = {
  GetAny = function(_, recipeID) return recipes[recipeID] end,
  SKILL_LINE_PROFESSIONS = { [197] = "Tailoring" },
  EnglishProfessionName = function(p) return p.skillLineID == 197 and "Tailoring" or nil end,
  GetCharacterName = function(_, key)
    local r = ns.db.characters[key]
    return r.name .. " " .. r.surname
  end,
}

local queue = {}
local held = { [WYN] = { [DYE] = 2 } }
local inFlight = {}   -- [to][itemID] = { [from] = count }
local function CanMail(_, from, to)
  if from == to then return true end
  local a, b = ns.db.characters[from], ns.db.characters[to]
  if not (a and b) then return false end
  if a.realm ~= b.realm then return false end
  if a.faction and b.faction and a.faction ~= b.faction then return false end
  return true
end
ns.Queue = {
  GetAll = function() return queue end,
  Knows = function(_, key, recipeID)
    local r = ns.db.characters[key]
    return r ~= nil and r.recipes ~= nil and r.recipes[recipeID] == true
  end,
  CanMail = CanMail,
  GetRecipients = function() return {} end,
  HeldBy = function(_, key, itemID)
    local n = (held[key] or {})[itemID] or 0
    for _, c in pairs((inFlight[key] or {})[itemID] or {}) do n = n + c end
    return n
  end,
}
-- As Logic/Queue.lua's: the owner when they know it, else an alt who can mail them.
ns.Queue.GetCrafter = function(self, entry)
  if entry.owner and self:Knows(entry.owner, entry.recipeID) then return entry.owner end
  local keys = {}
  for key in pairs(ns.db.characters) do keys[#keys + 1] = key end
  table.sort(keys)
  for _, key in ipairs(keys) do
    if self:Knows(key, entry.recipeID) and CanMail(nil, key, entry.owner) then return key end
  end
  return entry.owner
end
local owed = {}
ns.QueueMail = {
  IsPlaying = function(_, key) return key == selfKey end,
  GetDeliveries = function() return {} end,
  GetOwedBy = function(_, from) return owed[from] or {} end,
  InFlightFrom = function(_, to, itemID)
    local out = {}
    for from, c in pairs((inFlight[to] or {})[itemID] or {}) do out[from] = c end
    return out
  end,
  InFlightItems = function() return {} end,
}
local mailbox = {}
ns.Inventory = {
  GetMailCount = function(_, itemID) return mailbox[itemID] or 0 end,
  GetBagCount = function() return 0 end,
}
local bop = {}
ns.Util = { IsBoundOnPickup = function(itemID) return bop[itemID] == true end }
local leftOut = {}
ns.SisterKeeps = { Ask = function(_, module, method)
  if module == "Verdicts" and method == "AltsLeftOut" then return leftOut end
end }

assert(loadfile(lfs_cwd .. "/Core/Characters.lua"))("Blackthornes_TS", ns)
assert(loadfile(lfs_cwd .. "/Logic/Butler.lua"))("Blackthornes_TS", ns)
local Butler = ns.Butler

local failures = 0
local function check(label, got, want)
  if got ~= want then
    failures = failures + 1
    print(string.format("  FAIL  %-52s got %s, wanted %s", label, tostring(got), tostring(want)))
  else
    print(string.format("  ok    %-52s %s", label, tostring(got)))
  end
end

print("\nbefore the click")
local trip = Butler:TripFor(GLOVES, 100)
check("a trip", trip ~= nil, true)
check("not queued yet", trip and trip.stage, "before")
check("Wyneth makes it, named in full", trip and trip.crafterName, "Wyneth Ashdown")
check("her Tailoring skill", trip and trip.skill, 165)
check("never the Horde alt who knows it too", trip and trip.crafter, WYN)
check("Brannoc would mail the cloth", trip and trip.mats[1] and trip.mats[1].from, "Brannoc Hale")
check("three bolts", trip and trip.mats[1] and trip.mats[1].count, 3)
check("nothing short", trip and #trip.short, 0)
check("the Horde alt's cloth is never named", trip and #trip.mats, 1)

print("\nqueued")
queue[1] = { recipeID = 100, quantity = 1, owner = ANA }
trip = Butler:TripFor(GLOVES, 100)
check("queued", trip and trip.stage, "queued")
check("still waits on the cloth", trip and trip.ready, false)
check("Brannoc mails it", trip and trip.mats[1] and trip.mats[1].from, "Brannoc Hale")
check("as many as his letter carries", trip and trip.mats[1] and trip.mats[1].count, 3)
check("found by the item too", (Butler:TripFor(GLOVES) or {}).stage, "queued")

inFlight[WYN] = { [BOLT] = { [BRAN] = 3 } }
ns.db.characters[BRAN].inventory[BOLT] = 2
trip = Butler:TripFor(GLOVES, 100)
check("sent: the cloth is on its way", trip and trip.sent[1] and trip.sent[1].from, "Brannoc Hale")
check("three of it", trip and trip.sent[1] and trip.sent[1].count, 3)
check("nothing left to mail", trip and #trip.mats, 0)
check("the crafter has everything", trip and trip.ready, true)

print("\nmade, then mailed back")
queue[1] = nil
inFlight[WYN] = nil
owed[WYN] = { [ANA] = { [GLOVES] = 1 } }
trip = Butler:TripFor(GLOVES, 100)
check("made", trip and trip.stage, "made")
check("by Wyneth", trip and trip.crafterName, "Wyneth Ashdown")
owed[WYN] = nil
inFlight[ANA] = { [GLOVES] = { [WYN] = 1 } }
trip = Butler:TripFor(GLOVES, 100)
check("on its way", trip and trip.stage, "mailed")
check("from Wyneth", trip and trip.crafterName, "Wyneth Ashdown")
inFlight[ANA] = nil
mailbox[GLOVES] = 1
trip = Butler:TripFor(GLOVES, 100)
check("in your mailbox", trip and trip.inMail, true)
mailbox[GLOVES] = nil

print("\nwho makes it")
ns.db.characters[ANA].recipes = { [100] = true }
trip = Butler:TripFor(GLOVES, 100)
check("the one playing makes it: mine", trip and trip.mine, true)
ns.db.characters[ANA].recipes = nil
recipes[100] = nil
trip = Butler:TripFor(GLOVES, 100)
check("no recipe read: unread", trip and trip.unread, true)
recipes[100] = { name = "Azure Silk Gloves", outputItemID = GLOVES,
  reagents = { { itemID = BOLT, quantity = 3 }, { itemID = DYE, quantity = 2 } } }

print("\nnever shown")
leftOut[WYN] = true
check("the crafter left out in Butler", Butler:TripFor(GLOVES, 100), nil)
leftOut[WYN] = nil
ns.db.characters[WYN].faction = "Horde"
check("the crafter on the other side", Butler:TripFor(GLOVES, 100), nil)
ns.db.characters[WYN].faction = "Alliance"
bop[GLOVES] = true
check("bind on pickup gear", Butler:TripFor(GLOVES, 100), nil)
bop[GLOVES] = nil
ns.Queue.GetAll = function() error("boom") end
check("never raises", Butler:TripFor(GLOVES, 100), nil)

print("")
if failures > 0 then
  error(string.format("%d trip check(s) failed", failures))
end
print("  all trip checks passed")
print("")
