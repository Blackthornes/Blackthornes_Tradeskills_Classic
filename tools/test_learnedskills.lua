-- The character's profession levels, for Recipes to learn's SKILL colours.
--
-- A player saw the SKILL numbers lose their green and amber, then get them
-- back on their own (2026-10-09). Right after login or a loading screen the
-- client reads every profession as level 0, and Forever lists each one
-- twice, only one of the two carrying the levels. Now the listing that
-- carries them wins, and the last good read saved for the character fills
-- in while the client has none.

local checks = 0
local function check(label, condition)
    checks = checks + 1
    if not condition then error(("FAILED: %s"):format(label), 2) end
    print(("  ok  %s"):format(label))
end

UnitName = function() return "Ana" end
UnitGUID = function() return "Player-1-A" end
UnitClass = function() return "Mage", "MAGE" end
UnitLevel = function() return 30 end
UnitFactionGroup = function() return "Horde" end
GetRealmName = function() return "Forever PvE" end
time = time or os.time

-- Leatherworking under its classic ID (165) and its modern one (2958).
local lines = { 2958, 165 }
local levels = { [165] = { 175, 225 }, [2958] = { 0, 0 } }
C_TradeSkillUI = {
    GetAllProfessionTradeSkillLines = function() return lines end,
    GetProfessionInfoBySkillLineID = function(id)
        return { professionName = "Leatherworking", skillLevel = levels[id][1], maxSkillLevel = levels[id][2] }
    end,
}

local ns = {}
ns.NewModule = function(name) local m = {}; ns[name] = m; return m end
ns.RegisterCommand = function() end
ns.RegisterEvent = function() end
ns.Warn, ns.Print, ns.PrintRaw, ns.Debug = function() end, function() end, function() end, function() end
ns.COLORS = {}
ns.Util = {
    Count = function(t) local n = 0 for _ in pairs(t or {}) do n = n + 1 end return n end,
    CopyDeep = function(t) local c = {} for k, v in pairs(t) do c[k] = v end return c end,
}
ns.Compat = { Get = function() return { tradeskill = { hasAllProfessionLines = true } } end }

assert(loadfile(lfs_cwd .. "/Core/Config.lua"))("Blackthornes_TS", ns)
assert(loadfile(lfs_cwd .. "/Data/Recipes.lua"))("Blackthornes_TS", ns)

local SELF = "Player-1-A"
ns.db = { characters = { [SELF] = { name = "Ana", recipes = {}, inventory = {} } } }
ns.Config.characterKey = SELF
local Recipes = ns.Recipes

local function Level(name)
    for _, p in ipairs(Recipes:GetLearnedProfessions()) do
        if p.name == name then return p.skillLevel end
    end
end

print("\nthe listing with the levels wins")
check("listed second, still read", Level("Leatherworking") == 175)
lines = { 165, 2958 }
check("listed first, the same", Level("Leatherworking") == 175)
check("listed once", #Recipes:GetProfessions() == 1)

print("\nsaved for the character")
Recipes:RefreshProfessions()
check("the good read is kept", ns.db.characters[SELF].professions[1].skillLevel == 175)

print("\nskill levels not loaded yet")
levels[165] = { 0, 0 }
check("the saved level fills in", Level("Leatherworking") == 175)
Recipes:RefreshProfessions()
check("and the empty read does not replace it", Level("Leatherworking") == 175)

print("\nthe client has them again")
levels[165] = { 180, 225 }
check("the live level wins", Level("Leatherworking") == 180)

print("\nnothing saved and nothing loaded")
ns.db.characters[SELF].professions = nil
levels[165] = { 0, 0 }
check("no profession is made up", #Recipes:GetLearnedProfessions() == 0)

print("\none window open, the other professions say nothing")
-- With the Tailoring window open Forever answered only for Tailoring, and
-- the saved list lost Enchanting and Cooking with their levels (2026-10-20).
local names = { [165] = "Leatherworking", [197] = "Tailoring", [333] = "Enchanting", [185] = "Cooking" }
lines = { 165, 197, 333, 185 }
levels = { [165] = { 100, 150 }, [197] = { 120, 150 }, [333] = { 90, 150 }, [185] = { 60, 75 } }
C_TradeSkillUI.GetProfessionInfoBySkillLineID = function(id)
    if not levels[id] then return nil end
    return { professionName = names[id], skillLevel = levels[id][1], maxSkillLevel = levels[id][2] }
end
Recipes:RefreshProfessions()
check("all four saved", #ns.db.characters[SELF].professions == 4)
levels = { [197] = { 121, 150 } }
Recipes:RefreshProfessions()
check("Tailoring takes the new read", Level("Tailoring") == 121)
check("Enchanting is kept", Level("Enchanting") == 90)
check("Cooking is kept", Level("Cooking") == 60)
check("still four", #Recipes:GetLearnedProfessions() == 4)

print("\na profession dropped")
levels = { [165] = { 100, 150 }, [197] = { 121, 150 }, [333] = { 0, 0 }, [185] = { 60, 75 } }
Recipes:RefreshProfessions()
check("read as not learned, it goes", Level("Enchanting") == nil)
check("the rest stay", Level("Cooking") == 60 and Level("Tailoring") == 121)

print("\nCooking and First Aid, left out of the game's list")
-- A player at 225 Cooking ticked Have Skill on Learn Next and every Cooking
-- recipe went (Discord, 2026-12-03). Forever's list of profession lines
-- holds only the nine main ones, so Cooking and First Aid were never read
-- as learned. They are read by their own lines instead.
names = { [165] = "Leatherworking", [185] = "Cooking", [2939] = "Cooking", [129] = "First Aid" }
lines = { 165 }
levels = { [165] = { 100, 150 }, [2939] = { 0, 0 }, [185] = { 225, 300 } }
ns.db.characters[SELF].professions = nil
local function WithSecondary(name)
    for _, p in ipairs(Recipes:GetLearnedWithSecondary()) do
        if p.name == name then return p end
    end
end
check("the main list reads Cooking too", Level("Cooking") == 225)
Recipes:RefreshProfessions()
local saved
for _, p in ipairs(ns.db.characters[SELF].professions or {}) do
    if Recipes.EnglishProfessionName(p) == "Cooking" then saved = p end
end
-- Butler, the alts and the road read the saved list, so Cooking must be in it.
check("and saves it for the other readers", saved ~= nil and saved.skillLevel == 225)
local cooking = WithSecondary("Cooking")
check("Cooking is read by its own line", cooking ~= nil and cooking.skillLevel == 225)
check("under the line the addon knows", cooking ~= nil and Recipes.EnglishProfessionName(cooking) == "Cooking")
check("Leatherworking is there too", WithSecondary("Leatherworking") ~= nil)
check("First Aid not learned stays out", WithSecondary("First Aid") == nil)
levels[129] = { 40, 75 }
check("First Aid once learned", WithSecondary("First Aid") ~= nil and WithSecondary("First Aid").skillLevel == 40)
lines = { 165, 185 }
local count = 0
for _, p in ipairs(Recipes:GetLearnedWithSecondary()) do if p.name == "Cooking" then count = count + 1 end end
check("listed by the game too, Cooking shows once", count == 1)
-- Fishing was left off the Characters tab's card while every other
-- secondary showed (Discord, 2026-12-06): Forever lists it only under its
-- own lines too.
names[2943], names[356] = "Fishing", "Fishing"
levels[2943], levels[356] = { 0, 0 }, { 130, 150 }
check("Fishing is read by its own line", WithSecondary("Fishing") ~= nil and WithSecondary("Fishing").skillLevel == 130)
Recipes:RefreshProfessions()
local fishing
for _, p in ipairs(ns.db.characters[SELF].professions or {}) do
    if Recipes.EnglishProfessionName(p) == "Fishing" then fishing = p end
end
check("and saved for the Characters tab", fishing ~= nil and fishing.skillLevel == 130)
C_TradeSkillUI.GetProfessionInfoBySkillLineID = function() error("secret") end
check("a client that raises gives no made-up level", pcall(Recipes.GetLearnedWithSecondary, Recipes))
check("nor raises in the main list", pcall(Recipes.GetProfessions, Recipes))

print(("\n%d checks passed"):format(checks))
