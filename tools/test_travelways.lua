-- The tram and class teleports on a trip (Logic/Travel.lua, the same file in
-- all five addons, and so is this test). Before, a trip knew only walks,
-- flights, boats, zeppelins and the Hearthstone: a Mage with Teleport:
-- Orgrimmar was sent the long way, and a walk from Stormwind to Ironforge
-- went over the mountains.
--
-- The file is loaded by itself with a small world of its own, so the test
-- runs the same in every addon.
--
-- What must hold:
--   1. The tram is left out while one of its doors is still to be seen.
--   2. Coming out of the tram keeps that door, and never counts as a zone
--      crossing on foot.
--   3. With both doors placed, a long walk between the two towns takes the
--      tram, in the step's own words.
--   4. A teleport this character knows and can cast starts the trip, in
--      its own words, with no arrow (the game won't let an addon cast).
--   5. Not offered: the other side's teleport, one not known, one with no
--      rune, or any when Use Teleports: is off.
--   6. Where a teleport really lands is learned and used from then on.
--   7. A kept plan that starts with a teleport you can no longer cast
--      gives way at once, even on the clock.

-- Tests share one Lua state: every global set here is put back at the end.
local GLOBALS = { "GetTime", "UnitFactionGroup", "UnitOnTaxi", "InCombatLockdown", "UnitGUID", "C_Map",
    "GetBindLocation", "C_Timer", "IsPlayerSpell", "IsSpellKnown", "IsUsableSpell", "C_Spell", "GetSpellInfo",
    "GetSpellCooldown", "GetInstanceInfo" }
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
local side = "Horde"
local known = { [3567] = true, [3561] = true }
local rune = true
GetTime = function() return clock end
UnitFactionGroup = function() return side end
UnitOnTaxi = function() return false end
InCombatLockdown = function() return false end
UnitGUID = function() return "Player-1-00000001" end
IsPlayerSpell = function(spell) return known[spell] == true end
IsUsableSpell = function() return rune end
C_Map, GetBindLocation, C_Timer, IsSpellKnown, C_Spell, GetSpellInfo, GetSpellCooldown, GetInstanceInfo =
    nil, nil, nil, nil, nil, nil, nil, nil
_G.BlackthornesTravel = nil

-- Two towns 4000 yards apart on one continent, a tram between them whose
-- north door is not yet seen; a boat across the sea; and two teleports.
local where
local ns = {
    db = {},
    TravelHost = {
        Here = function() return where end,
        InInstance = function() return false end,
    },
    TRAVEL_DATA = {
        flights = {}, paths = {},
        docks = {
            home = { "Home Dock", 0, 0, 500, "Southzone" },
            far = { "Far Dock", 1, 0, 3000, "Durotar" },
        },
        rides = { { "home", "far", "boat", "AH" } },
        tram = {
            map = 369,
            ends = {
                { "south", "Southtown", "Southzone", 0, 0, 0 },
                { "north", "Northtown", "Northzone" },
            },
        },
        teleports = {
            [3561] = { "Stormwind", "A", 0, 0, 0, "Southzone" },
            [3567] = { "Orgrimmar", "H", 1, 0, 0, "Durotar" },
        },
    },
}
ns.NewModule = function(name) local m = {} ns[name] = m return m end
ns.RegisterEvent = function() end

local chunk = assert(loadfile(lfs_cwd .. "/Logic/Travel.lua"))
chunk("Blackthornes_Test", ns)
local Travel = ns.Travel

local function Kinds(steps)
    local kinds = {}
    for _, step in ipairs(steps or {}) do kinds[#kinds + 1] = step.kind end
    return table.concat(kinds, ",")
end

local southTown = { continent = 0, north = 20, west = 0, zone = "Southzone" }
local northGoal = { continent = 0, north = 4000, west = 0, zone = "Northzone", name = "Forge" }

-- 1. One door still to be seen: no tram, the trip walks.
check("the tram waits for both doors", Travel.TramEnds and Travel:TramEnds() == nil)
local legs = Travel:Search(southTown, northGoal, "H", {}, nil,
    { tram = Travel.TramEnds and Travel:TramEnds() or nil })
check("so the long way walks", Kinds(Travel.Steps(legs)) == "walk", Kinds(Travel.Steps(legs)))

-- 2. Getting on the tram, then coming out in Northtown.
where = { continent = 369, north = 5, west = 5 }
Travel:OnZoneChanged()
where = { continent = 0, north = 3990, west = 10, zone = "Northzone" }
Travel.lastZone = "Southzone"
Travel:OnZoneChanged()
local door = ns.db.travelTram and ns.db.travelTram.north
check("coming out keeps the north door", door and door[1] == 0 and door[2] == 3990 and door[3] == 10,
    door and table.concat(door, ","))
check("and is no crossing on foot", next(ns.db.travelCrossings or {}) == nil)
check("on the tram counts as on it", Travel.OnTram and Travel.OnTram({ continent = 369 }) == true)

-- 3. Both doors placed: the long way takes the tram.
local ends = Travel.TramEnds and Travel:TramEnds()
check("both doors are placed now", ends and #ends == 2)
legs = Travel:Search(southTown, northGoal, "H", {}, nil, { tram = ends })
local steps = Travel.Steps(legs)
check("the trip takes the tram", Kinds(steps) == "tram,walk", Kinds(steps))
if steps[1] and steps[1].kind == "tram" then
    local line, small = Travel.StepWords(steps[1])
    check("the tram's words", line == "Take the tram to Northtown", line)
    check("and where to get on", small == "Get on at the Southtown station", small)
end

-- 4. A Horde mage across the sea from Orgrimmar.
local camp = { continent = 1, north = 0, west = 200, zone = "Durotar", name = "Camp" }
local target = { name = "Camp", zone = "Durotar" }
Travel.WorldOf = function() return camp end
local home = { continent = 0, north = 0, west = 400, zone = "Southzone" }

local plan = Travel:Plan(target, home, clock)
check("the trip starts with the teleport", plan and Kinds(plan.steps) == "teleport,walk", plan and Kinds(plan.steps))
if plan and plan.steps[1].kind == "teleport" then
    local line, small = Travel.StepWords(plan.steps[1])
    check("the teleport's words", line == "Cast Teleport: Orgrimmar", line)
    check("and where it goes", small == "It takes you to Orgrimmar", small)
    local trip = Travel:Use(target, home, clock)
    check("the arrow has nowhere to point for a cast", trip and trip.continent == nil, trip and trip.continent)
end

-- 5. What is never offered.
local function First()
    Travel.plan, Travel.due = nil, true
    local fresh = Travel:Plan(target, home, clock)
    return fresh and fresh.steps[1] and fresh.steps[1].kind
end
known[3567] = nil
check("a teleport not known is left out", First() == "boat", First())
known[3567] = true
side = "Alliance"
local ports = Travel.Teleports and Travel:Teleports("A") or {}
check("the other side's teleport is left out", #ports == 1 and ports[1].spell == 3561, #ports)
side = "Horde"
rune = false
check("no rune, no teleport", First() == "boat", First())
rune = true
ns.db.arrowTeleports = false
check("Use Teleports: off leaves them out", First() == "boat", First())
ns.db.arrowTeleports = nil
check("and on again uses them", First() == "teleport", First())

-- 6. Casting it and landing: the real spot is kept and used.
Travel:OnSpellCast(3567)
where = { continent = 1, north = 40, west = 180, zone = "Durotar" }
Travel:OnZoneChanged()
local landed = ns.db.travelTeleports and ns.db.travelTeleports[3567]
check("the landing is kept", landed and landed[1] == 1 and landed[2] == 40 and landed[3] == 180,
    landed and table.concat(landed, ","))
ports = Travel.Teleports and Travel:Teleports("H") or {}
check("and used from then on", ports[1] and ports[1].north == 40 and ports[1].west == 180,
    ports[1] and ports[1].north)

-- 7. On the clock, a kept teleport that can't be cast now gives way.
Travel.plan, Travel.due = nil, true
plan = Travel:Plan(target, home, clock)
check("the teleport leads again", plan and plan.steps[1].kind == "teleport")
rune = false
clock = clock + Travel.REPLAN + 1
plan = Travel:Plan(target, { continent = 0, north = 0, west = 410, zone = "Southzone" }, clock)
check("out of runes, the kept plan gives way", plan and plan.steps[1].kind == "boat", plan and plan.steps[1].kind)

for _, key in ipairs(GLOBALS) do _G[key] = saved[key] end
_G.BlackthornesTravel = savedShared

if failures > 0 then error(string.format("%d tram and teleport check(s) failed", failures)) end
print("  travelways: all checks passed")
