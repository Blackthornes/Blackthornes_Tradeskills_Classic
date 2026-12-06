-- Steady routes (Logic/Travel.lua, the same file in all five addons, and so
-- is this test). Two ways that take about the same time made the arrow
-- flip between them every few steps. A plan on the clock now keeps the way
-- you are on unless the new one saves a tenth of the trip or 30 seconds;
-- a zone change, a landing or a new place still plans fresh.
--
-- The file is loaded by itself with a small world of its own, so the test
-- runs the same in every addon.
--
-- What must hold:
--   1. The quickest dock wins at first.
--   2. A few steps that make the other dock a little quicker keep the
--      dock you are heading to.
--   3. Once the other dock is clearly quicker, the plan takes it.
--   4. A fresh plan (a zone change or landing) takes the quickest at once.
--   5. ClearlyFaster: a tenth of the trip or 30 seconds, whichever is less.

-- Tests share one Lua state: every global set here is put back at the end.
local GLOBALS = { "GetTime", "UnitFactionGroup", "UnitOnTaxi", "InCombatLockdown", "UnitGUID", "C_Map",
    "GetBindLocation", "C_Timer" }
local saved = {}
for _, key in ipairs(GLOBALS) do saved[key] = _G[key] end
local savedShared = _G.BlackthornesTravel

local failures = 0
local function check(label, ok, detail)
    if ok then return end
    failures = failures + 1
    print(("  FAIL %s%s"):format(label, detail and ("  -> " .. tostring(detail)) or ""))
end

local clock = 100
GetTime = function() return clock end
UnitFactionGroup = function() return "Alliance" end
UnitOnTaxi = function() return false end
InCombatLockdown = function() return false end
UnitGUID = function() return "Player-1-00000001" end
C_Map, GetBindLocation, C_Timer = nil, nil, nil
_G.BlackthornesTravel = nil

-- Two docks 2000 yards apart on one shore, each with a boat to the same
-- dock across the sea.
local ns = {
    db = {},
    TRAVEL_DATA = {
        flights = {}, paths = {},
        docks = {
            west = { "West Dock", 0, 0, 1000, "Westfall" },
            east = { "East Dock", 0, 0, -1000, "Westfall" },
            far = { "Far Dock", 1, 0, 0, "Durotar" },
        },
        rides = { { "west", "far", "boat", "A" }, { "east", "far", "boat", "A" } },
    },
}
ns.NewModule = function(name) local m = {} ns[name] = m return m end
ns.RegisterEvent = function() end

local chunk = assert(loadfile(lfs_cwd .. "/Logic/Travel.lua"))
chunk("Blackthornes_Test", ns)
local Travel = ns.Travel

local goal = { continent = 1, north = 100, west = 0, zone = "Durotar", name = "Camp" }
local target = { name = "Camp", zone = "Durotar" }
Travel.WorldOf = function() return goal end

local function Here(west) return { continent = 0, north = 0, west = west, zone = "Westfall" } end
local function Dock(plan) return plan and plan.steps[1] and plan.steps[1].from and plan.steps[1].from.name end
local function Later() clock = clock + Travel.REPLAN + 1 end

-- 1. Nearer the west dock by 20 yards.
local plan = Travel:Plan(target, Here(10), clock)
check("the nearer dock wins at first", Dock(plan) == "West Dock", Dock(plan))

-- 2. Twenty yards on, the east dock is about 3 seconds nearer.
Later()
plan = Travel:Plan(target, Here(-10), clock)
check("a few seconds quicker keeps the dock you are heading to", Dock(plan) == "West Dock", Dock(plan))
check("and the step count holds", plan and plan.done == 0 and #plan.steps == 2, plan and #plan.steps)
check("its time counts from where you stand", plan and Travel.FromHere and math.abs(plan.cost - select(2, Travel.FromHere(plan.legs,
    Here(-10)))) < 0.01, plan and plan.cost)

-- 3. Far past the middle, the east dock saves about two minutes.
Later()
plan = Travel:Plan(target, Here(-400), clock)
check("clearly quicker takes the other dock", Dock(plan) == "East Dock", Dock(plan))

-- Back near the middle on the clock: the east dock stays.
Later()
plan = Travel:Plan(target, Here(10), clock)
check("the new way holds the same", Dock(plan) == "East Dock", Dock(plan))

-- 4. A zone change or landing plans fresh.
clock = clock + 1
Travel.due = true
plan = Travel:Plan(target, Here(10), clock)
check("a fresh plan takes the quickest", Dock(plan) == "West Dock", Dock(plan))

-- A new place plans fresh too.
Later()
local other = { name = "Other camp", zone = "Durotar" }
plan = Travel:Plan(other, Here(-10), clock)
check("a new place takes the quickest", Dock(plan) == "East Dock", Dock(plan))

-- 5. The rule itself.
if not Travel.ClearlyFaster then Travel.ClearlyFaster = function() return true end check("ClearlyFaster is there", false) end
check("30 seconds is clearly quicker", Travel.ClearlyFaster(1000, 1030))
check("20 seconds of a long trip is not", not Travel.ClearlyFaster(1000, 1020))
check("a tenth of a short trip is", Travel.ClearlyFaster(100, 115))
check("slower never is", not Travel.ClearlyFaster(120, 100))
check("a way that can't be picked up gives way", Travel.FromHere and Travel.FromHere(nil, Here(0)) == nil)

for _, key in ipairs(GLOBALS) do _G[key] = saved[key] end
_G.BlackthornesTravel = savedShared

if failures > 0 then error(string.format("%d steady route check(s) failed", failures)) end
print("  travelsteady: all checks passed")
