-- Road to 300 and Learn Next outside WoW (a player's report, 2026-11-28,
-- from Forever). The arrow led to a spot above ground, just outside
-- Undercity. What must hold: the Apothecarium's trainers are placed in
-- Undercity, on its own map, not on Silverpine's map above ground. (Era's
-- trainers still teach Troll's Blood Elixir, so Forever's drop-only list
-- is left out.)

local GLOBALS = { "time", "GetTime", "UnitFactionGroup", "GetRealZoneText", "GetLocale", "UnitLevel",
  "C_Timer", "C_Map", "C_TooltipInfo", "IsTradeskillTrainer", "GetNumTrainerServices",
  "GetTrainerServiceInfo", "GetTrainerServiceCost", "GetTrainerServiceSkillReq",
  "GetTrainerServiceTypeFilter", "SetTrainerServiceTypeFilter", "GetTrainerServiceNumAbilityReq",
  "GetTrainerServiceAbilityReq", "IsPlayerSpell" }
local saved = {}
for _, key in ipairs(GLOBALS) do saved[key] = _G[key] end

local failures = 0
local function check(label, got, want)
  if got ~= want then
    failures = failures + 1
    print(string.format("  FAIL  %-58s got %s, wanted %s", label, tostring(got), tostring(want)))
  else
    print(string.format("  ok    %-58s %s", label, tostring(got)))
  end
end

local function Fresh()
  local ns = {}
  ns.COLORS = setmetatable({}, { __index = function() return "ffffffff" end })
  ns.NewModule = function(name) local m = {} ns[name] = m return m end
  ns.Print = function() end
  ns.Debug = function() end
  ns.Config = { Get = function(_, k) return ({ auctionCut = 0.05, valueOwnedMaterials = true })[k] end,
    GetCharacterKey = function() return "me" end }
  ns.Util = { FormatMoney = tostring, HasFunction = function() return false end,
    GetItemLabel = function(id) return "item " .. id end, Uncolored = function(t) return t end,
    GetVendorSellPrice = function() return nil end }
  for _, f in ipairs({ "Data/RecipeBook.lua", "Data/LearnSpots.lua" }) do
    assert(loadfile(lfs_cwd .. "/" .. f))("Blackthornes_TS", ns)
  end
  ns.Prices = { GetValue = function() return 5 end, scanCount = 1 }
  ns.Vendor = { GetUnitPrice = function() return nil end, IsLimited = function() return false end,
    GetTable = function() return {} end }
  ns.Inventory = { changes = 1, GetBagCount = function() return 0 end, GetBankCount = function() return 0 end,
    GetCharacterBagCount = function() return 0 end }
  ns.Recipes = { GetAny = function() return nil end, GetAll = function() return {} end,
    GetAccountWide = function() return { [3275] = { knownBy = { "me" } } } end,
    GetShortCharacterName = function(_, k) return k end, GetLearnedProfessions = function() return {} end }
  ns.db = { characters = { me = { recipesCachedAt = 5 } } }
  ns.charDb = {}
  for _, f in ipairs({ "Logic/Cost.lua", "Logic/RecipeBook.lua",
      "Logic/Waypoints.lua", "Logic/LearnNext.lua", "Logic/RoadPlan.lua" }) do
    assert(loadfile(lfs_cwd .. "/" .. f))("Blackthornes_TS", ns)
  end
  ns.LevelUp = { GetReturns = function() return nil end }
  return ns
end

time = function() return 1000 end
GetTime = time
UnitFactionGroup = function() return "Horde" end
GetRealZoneText = function() return "Tirisfal Glades" end
GetLocale = function() return "enUS" end
UnitLevel = function() return 30 end
C_Timer = nil
C_Map = nil

local LESSER_TROLLS_BLOOD = 3176
local function OnRoad(ns, id)
  for _, c in ipairs(ns.RoadPlan:Candidates(171)) do
    if c.record.recipeID == id then return c end
  end
end

local ns = Fresh()
local lesser = OnRoad(ns, LESSER_TROLLS_BLOOD)
check("Lesser Troll's Blood Elixir is a trainer step", lesser and lesser.place and lesser.place.kind, "trainer")

print("\nthe Apothecarium is in Undercity")
local place = ns.LearnNext:TrainerFor(171, 225)
check("the Expert trainer", place and place.name, "Doctor Herbert Halsey")
check("in Undercity", place and place.zone, "Undercity")
check("across Undercity's map", place and math.floor(place.x + 0.5), 48)
check("down Undercity's map", place and math.floor(place.y + 0.5), 73)
check("named Undercity", ns.LearnNext.ZoneName(place), "Undercity")

for _, key in ipairs(GLOBALS) do _G[key] = saved[key] end
if failures > 0 then error(("%d check(s) failed"):format(failures)) end
print("\n  Drop recipes and the Apothecarium: all checks passed")
