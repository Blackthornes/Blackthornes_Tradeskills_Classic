-- Forget Character tells Butler (2026-12-15): Butler keeps a few things by
-- character too, and lets them go by GUID when the player forgets one here.
-- Without Butler, or with an older one, nothing happens and nothing raises.

local checks = 0
local function check(label, condition)
    checks = checks + 1
    if not condition then error(("FAILED: %s"):format(label), 2) end
    print(("  ok  %s"):format(label))
end

UnitName = function() return "Bob" end
UnitGUID = function() return "Player-1-A" end
UnitClass = function() return "Mage", "MAGE" end
UnitLevel = function() return 40 end
UnitFactionGroup = function() return "Horde" end
GetRealmName = function() return "Forever PvE" end
time = time or os.time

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
ns.Cost = { InvalidateIndex = function() end }

assert(loadfile(lfs_cwd .. "/Core/Config.lua"))("Blackthornes_TS", ns)
assert(loadfile(lfs_cwd .. "/Data/Recipes.lua"))("Blackthornes_TS", ns)

local SELF, ALT = "Player-1-A", "Player-1-B"
ns.db = { characters = { [SELF] = { name = "Bob" }, [ALT] = { name = "Mirel" } } }
ns.Config.characterKey = SELF
local Recipes = ns.Recipes

print("\nwithout Butler")
_G.BlackthornesButler = nil
check("nothing, and no error", Recipes:TellButlerForgot(ALT) == false)
_G.BlackthornesButler = { Jobs = {} }
check("an older Butler: nothing", Recipes:TellButlerForgot(ALT) == false)

print("\nwith Butler")
local told = {}
_G.BlackthornesButler = { Jobs = { ForgetCharacter = function(_, key) told[#told + 1] = key return true end } }
check("Butler is told the key", Recipes:TellButlerForgot(ALT) == true and told[1] == ALT)
_G.BlackthornesButler.Jobs.ForgetCharacter = function() error("boom") end
check("an error in Butler stays there", Recipes:TellButlerForgot(ALT) == false)
check("nonsense is not passed on", Recipes:TellButlerForgot(nil) == false)

print("\nthe button tells Butler only once ours is forgotten")
local tab = io.open(lfs_cwd .. "/UI/Tab_Characters.lua"):read("*a")
check("Forget Character tells Butler after a forget that worked",
    tab:find("if ns.Recipes:ForgetCharacter(key) then ns.Recipes:TellButlerForgot(key) end", 1, true) ~= nil)
_G.BlackthornesButler = nil

print(("\n  %d checks passed\n"):format(checks))
