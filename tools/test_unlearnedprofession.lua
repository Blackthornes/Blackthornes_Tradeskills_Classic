-- A profession dropped while the client still reports its old levels.
--
-- A player dropped Leatherworking and kept Skinning, but Tradeskills still
-- said the character had it (2026-12-08): Forever went on answering the
-- old levels, so each read saved it again. The game's "You have unlearned
-- %s." line (and the Unlearn button's AbandonSkill call) now marks it
-- dropped, and the mark holds until a read shows other levels.

local checks = 0
local function check(label, condition)
    checks = checks + 1
    if not condition then error(("FAILED: %s"):format(label), 2) end
    print(("  ok  %s"):format(label))
end

UnitName = function() return "Bob" end
UnitGUID = function() return "Player-1-A" end
UnitClass = function() return "Rogue", "ROGUE" end
UnitLevel = function() return 20 end
UnitFactionGroup = function() return "Horde" end
GetRealmName = function() return "Forever PvE" end
time = time or os.time
GetProfessions, GetProfessionInfo = nil, nil
ERR_SPELL_UNLEARNED_S = "You have unlearned %s."

-- Leatherworking and Skinning under both of Forever's IDs. The client
-- keeps Leatherworking's levels after it is dropped.
local levels = { [165] = 93, [2945] = 93, [393] = 113, [2947] = 113 }
local maxes = { [165] = 150, [2945] = 150, [393] = 150, [2947] = 150 }
local names = { [165] = "Leatherworking", [2945] = "Leatherworking", [393] = "Skinning", [2947] = "Skinning" }
C_TradeSkillUI = {
    GetAllProfessionTradeSkillLines = function() return { 2945, 165, 2947, 393 } end,
    GetProfessionInfoBySkillLineID = function(id)
        return { professionName = names[id], skillLevel = levels[id], maxSkillLevel = maxes[id] }
    end,
}

local ns = {}
ns.NewModule = function(name) local m = {}; ns[name] = m; return m end
ns.RegisterCommand = function() end
ns.Warn, ns.Print, ns.PrintRaw, ns.Debug = function() end, function() end, function() end, function() end
ns.COLORS = {}
ns.Util = {
    Count = function(t) local n = 0 for _ in pairs(t or {}) do n = n + 1 end return n end,
    CopyDeep = function(t) local c = {} for k, v in pairs(t) do c[k] = v end return c end,
}
ns.Compat = { Get = function() return { tradeskill = { hasAllProfessionLines = true } } end }
local handlers = {}
ns.RegisterEvent = function(_, event, fn) handlers[event] = fn; return true end
local abandon
hooksecurefunc = function(name, fn) if name == "AbandonSkill" then abandon = fn end end
AbandonSkill = function() end
C_Timer = { NewTicker = function() return { Cancel = function() end } end, After = function() end }

assert(loadfile(lfs_cwd .. "/Core/Config.lua"))("Blackthornes_TS", ns)
assert(loadfile(lfs_cwd .. "/Data/Recipes.lua"))("Blackthornes_TS", ns)
assert(loadfile(lfs_cwd .. "/Logic/Cost.lua"))("Blackthornes_TS", ns)

local SELF = "Player-1-A"
local belt = { recipeID = 10, name = "Belt", outputItemID = 100, skillLineID = 165 }
ns.db = { characters = { [SELF] = { name = "Bob", recipes = { [10] = belt } } } }
ns.Config.characterKey = SELF

local Recipes = ns.Recipes
local function has(name)
    for _, p in ipairs(ns.db.characters[SELF].professions or {}) do
        if p.name == name and p.learned then return true end
    end
    return false
end

Recipes:OnEnable()
Recipes.loginSettled = true
Recipes:RefreshProfessions()
check("both professions are read", has("Leatherworking") and has("Skinning"))
check("the belt is offered", not Recipes:IsDropped(belt) and ns.Cost:FindRecipeForItem(100) == 10)

print("\nLeatherworking dropped, the client still says 93 of 150")
check("the system line is listened for", handlers.CHAT_MSG_SYSTEM ~= nil)
handlers.CHAT_MSG_SYSTEM(Recipes, "CHAT_MSG_SYSTEM", "You have unlearned Leatherworking.")
check("Leatherworking is gone", not has("Leatherworking"))
check("Skinning stays", has("Skinning"))
check("the belt is hidden", Recipes:IsDropped(belt))
check("and not offered as a sub-craft", ns.Cost:FindRecipeForItem(100) == nil)
check("nothing was deleted", ns.db.characters[SELF].recipes[10] == belt)

Recipes:RefreshProfessions()
handlers.SKILL_LINES_CHANGED()
check("a later read of the old levels does not bring it back", not has("Leatherworking"))
check("the belt stays hidden", Recipes:IsDropped(belt))

print("\nother system lines")
handlers.CHAT_MSG_SYSTEM(Recipes, "CHAT_MSG_SYSTEM", "You have unlearned Skinning Knife.")
handlers.CHAT_MSG_SYSTEM(Recipes, "CHAT_MSG_SYSTEM", "Skinning")
handlers.CHAT_MSG_SYSTEM(Recipes, "CHAT_MSG_SYSTEM", nil)
check("change nothing", has("Skinning"))

print("\nLeatherworking learned again")
levels[165], levels[2945], maxes[165], maxes[2945] = 1, 1, 75, 75
Recipes:RefreshProfessions()
check("it comes back", has("Leatherworking"))
check("the belt is offered again", not Recipes:IsDropped(belt))
check("the mark is gone", ns.db.characters[SELF].droppedProfessions == nil)

print("\nthe Unlearn button")
check("is heard", type(abandon) == "function")
abandon(393)
check("drops Skinning", not has("Skinning"))
check("and keeps Leatherworking", has("Leatherworking"))

print("\nanother language")
ERR_SPELL_UNLEARNED_S = "Ihr habt %s verlernt."
check("the German line is matched", ("Ihr habt Lederverarbeitung verlernt."):match(Recipes.UnlearnedPattern()) == "Lederverarbeitung")
ERR_SPELL_UNLEARNED_S = "Vous avez désappris %1$s."
check("a numbered slot is matched", ("Vous avez désappris Couture."):match(Recipes.UnlearnedPattern()) == "Couture")

print(("\n%d check(s) passed\n"):format(checks))
