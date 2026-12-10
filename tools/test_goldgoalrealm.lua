-- Goblin Gold stuck on "No goal yet" with Count Gold On: All Characters
-- (a player's report, 2026-12-10).
--
-- Forever's GetRealmName hands back "" (1.60.1). A character on a server
-- none of the account's others are on has no realm Tradeskills can tell,
-- so Config:GetRealmKey() says "UnknownRealm-<side>". The realm's goal
-- record refused that key, so Gold Goal: in Settings saved nothing and the
-- bar kept saying "No goal yet", while This Character worked.
--
-- What must hold:
--   1. With the realm read, This Character and All Characters each keep
--      their own goal, and the bar shows the one picked.
--   2. With no realm to be had, a goal set on All Characters still saves
--      and shows (it counts only the one playing then, so it is kept as
--      that character's own).
--   3. With the realm remembered but the client blank, the goal goes under
--      the remembered realm, the same record as before the hotfix.
--   4. With the side unread for a moment, the goal is not filed under
--      "Neutral": it goes under the side the character's record names.

local GLOBALS = { "GetMoney", "GetRealmName", "UnitFactionGroup", "InCombatLockdown",
    "GetUIPanel", "C_Timer", "time", "date", "CreateFrame", "UIParent", "GameTooltip",
    "UISpecialFrames", "tinsert" }
local saved = {}
for _, key in ipairs(GLOBALS) do saved[key] = _G[key] end

local GOLD = 10000
local now = 1800000000

local function Region()
    local region = { shown = false, scripts = {}, hooks = {}, alpha = 1, width = 200, height = 0 }
    region.Show = function(self) self.shown = true end
    region.Hide = function(self) self.shown = false end
    region.IsShown = function(self) return self.shown end
    region.SetShown = function(self, on) self.shown = on and true or false end
    region.SetText = function(self, text) self.text = text end
    region.GetText = function(self) return self.text end
    region.SetAlpha = function(self, a) self.alpha = a end
    region.SetSize = function(self, w, h) self.width, self.height = w, h end
    region.SetHeight = function(self, h) self.height = h end
    region.GetHeight = function(self) return self.height end
    region.GetWidth = function(self) return self.width end
    region.SetWidth = function(self, w) self.width = w end
    region.SetScript = function(self, name, fn) self.scripts[name] = fn end
    region.GetScript = function(self, name) return self.scripts[name] end
    region.HookScript = function(self, name, fn)
        self.hooks[name] = self.hooks[name] or {}
        table.insert(self.hooks[name], fn)
    end
    region.CreateTexture = function() return Region() end
    region.CreateFontString = function() return Region() end
    return setmetatable(region, { __index = function() return function() end end })
end

CreateFrame = function() return Region() end
UIParent = Region()
UISpecialFrames = {}
tinsert = table.insert
GameTooltip = Region()
C_Timer = nil
GetMoney = function() return 700 * GOLD end
GetUIPanel = function() return nil end
InCombatLockdown = function() return false end
time = function(t) if t then return os.time(t) end return now end
date = os.date

-- What the client and the saved realm say; each case sets them.
local realmName, faction, realmKey, rememberedRealm
GetRealmName = function() return realmName end
UnitFactionGroup = function() return faction end

local settings = { goldTracker = true, goldTrackerCount = "all" }
local ns = {}
ns.L = setmetatable({ Format = string.format }, { __index = function(_, key) return key end })
ns.COLORS = setmetatable({}, { __index = function() return "ffffffff" end })
ns.NewModule = function(name) local m = ns[name] or {}; ns[name] = m; return m end
ns.RegisterCommand = function() end
ns.RegisterEvent = function() return true end
ns.Print, ns.PrintRaw, ns.Debug, ns.Warn = function() end, function() end, function() end, function() end
ns.Config = {
    Get = function(_, key) return settings[key] end,
    Set = function(_, key, value) settings[key] = value end,
    GetCharacterKey = function() return "Player-6935-AAA" end,
    GetRealmKey = function() return realmKey end,
    RealmName = function() return rememberedRealm end,
}

local function Load(path) assert(loadfile(lfs_cwd .. path))("Blackthornes_TS", ns) end
Load("/Core/Util.lua")
Load("/UI/Theme.lua")
Load("/UI/Widgets.lua")
Load("/UI/Titanforged.lua")
Load("/UI/RowMenu.lua")
Load("/Logic/GoldGoal.lua")
Load("/UI/GoldGoal.lua")

local GoldGoal, UI = ns.GoldGoal, ns.GoldGoalUI
local bar = UI:Build()
bar.shown = true

local failures = 0
local function check(label, got, expected)
    local ok = got == expected
    if not ok then failures = failures + 1 end
    print(("  %-60s %-12s %s"):format(label, tostring(got), ok and "ok" or
        ("FAILED, expected " .. tostring(expected))))
end

local function Fresh(record)
    ns.db = { characters = { ["Player-6935-AAA"] = record } }
end

-- What the Settings page's Gold Goal: field does on a typed number.
local function TypeGoal(gold)
    local goal = GoldGoal:Goal()
    if gold and goal and math.floor(goal / GOLD) == gold then return end
    GoldGoal:SetGoalGold(gold)
end

local function Shows(gold)
    UI:Refresh(true)
    check("  the bar shows the goal", UI.goalValue.shown, true)
    check("  and no \"No goal yet\"", UI.noGoal.shown, false)
    check("  Goal() is the new one", GoldGoal:Goal(), gold * GOLD)
end

print("\ngold goal: the realm read")
realmName, faction, realmKey, rememberedRealm = "Forever", "Horde", "Forever-Horde", "Forever"
Fresh({ name = "Brakka", realm = "Forever", faction = "Horde", gold = 1 })
GoldGoal:SetCount("character")
TypeGoal(3000)
GoldGoal:SetCount("all")
TypeGoal(5000)
Shows(5000)
check("  saved for the realm and side", ns.db.goldGoals["Forever-Horde"].goal, 5000 * GOLD)
GoldGoal:SetCount("character")
check("  This Character keeps its own", GoldGoal:Goal(), 3000 * GOLD)
GoldGoal:SetCount("all")

print("\ngold goal: no realm to be had")
realmName, faction, realmKey, rememberedRealm = "", "Horde", "UnknownRealm-Horde", nil
Fresh({ name = "Brakka", realm = "?", faction = "Horde", gold = 1 })
UI:Refresh(true)
check("  no goal yet at first", UI.noGoal.shown, true)
TypeGoal(5000)
Shows(5000)
check("  nothing filed under UnknownRealm", ns.db.goldGoals and ns.db.goldGoals["UnknownRealm-Horde"], nil)
TypeGoal(nil)
UI:Refresh(true)
check("  clearing it brings back \"No goal yet\"", UI.noGoal.shown, true)

print("\ngold goal: the realm remembered, the client blank")
realmName, faction, realmKey, rememberedRealm = "", "Horde", "Forever-Horde", "Forever"
Fresh({ name = "Brakka", realm = "Forever", faction = "Horde", gold = 1 })
ns.db.goldGoals = { ["Forever-Horde"] = { goal = 4000 * GOLD, setAt = now - 60, best = 1 } }
check("  the goal set before the hotfix still shows", GoldGoal:Goal(), 4000 * GOLD)
TypeGoal(6000)
Shows(6000)
check("  the same record", ns.db.goldGoals["Forever-Horde"].goal, 6000 * GOLD)

print("\ngold goal: the side unread for a moment")
realmName, faction, realmKey, rememberedRealm = "Forever", nil, "Forever-Neutral", "Forever"
Fresh({ name = "Brakka", realm = "Forever", faction = "Horde", gold = 1 })
TypeGoal(5000)
Shows(5000)
check("  filed under the side the record names", ns.db.goldGoals["Forever-Horde"] and ns.db.goldGoals["Forever-Horde"].goal, 5000 * GOLD)
check("  not under Neutral", ns.db.goldGoals["Forever-Neutral"], nil)
-- The side reads again: the same goal.
faction, realmKey = "Horde", "Forever-Horde"
check("  the same goal once the side reads", GoldGoal:Goal(), 5000 * GOLD)

for _, key in ipairs(GLOBALS) do _G[key] = saved[key] end
if failures > 0 then error(failures .. " check(s) failed") end
