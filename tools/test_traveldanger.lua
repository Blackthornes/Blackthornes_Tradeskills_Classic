-- Walk Around Danger (Logic/Travel.lua, the same file in all five addons,
-- and so is this test). Walks went in a straight line through zones far
-- above your level and through the other side's towns. Now such a zone
-- counts as slower, so a walk goes round it by the zones beside it, and a
-- flight wins when there is no way round; the other side's towns count as
-- slower too, and the arrow aims past their edge. The zone you start in and
-- the zone you walk to never count.
--
-- The file is loaded by itself with a small world of its own, so the test
-- runs the same in every addon.
--
-- The world, one continent, north and west in yards:
--
--            Safe (10-15)
--   Home (1-10)   Deep (30-40)   Goal (10-20)
--
-- Home borders Deep and Safe, Goal borders Deep and Safe. Straight through
-- Deep is 2000 yards middle to middle, round by Safe about 2560.
--
-- What must hold:
--   1. How much slower a zone counts: 1 under 5 levels above, 2 at 5,
--      6 at 10 and past it.
--   2. At level 10 the walk goes round Deep by Safe, says so, and counts a
--      little longer than the straight way.
--   3. At level 35, or with Walk Around Danger: off, it goes through Deep.
--   4. The zone you start in or walk to never counts.
--   5. With no way round, the walk counts much slower and a flight wins.
--   6. The other side's town on the way costs more and the arrow aims past
--      its edge, with the grey line; not your own side's, not one you walk
--      into, not with the switch off.
--   7. The other side's capital counts as one town as big as its map.

-- Tests share one Lua state: every global set here is put back at the end.
local GLOBALS = { "GetTime", "UnitFactionGroup", "UnitOnTaxi", "InCombatLockdown", "UnitGUID", "C_Map",
    "GetBindLocation", "C_Timer", "UnitLevel" }
local saved = {}
for _, key in ipairs(GLOBALS) do saved[key] = _G[key] end
local savedShared = _G.BlackthornesTravel

local failures = 0
local function check(label, ok, detail)
    if ok then return end
    failures = failures + 1
    print(("  FAIL %s%s"):format(label, detail and ("  -> " .. tostring(detail)) or ""))
end

local clock, level, faction = 100, 10, "Alliance"
GetTime = function() return clock end
UnitFactionGroup = function() return faction end
UnitOnTaxi = function() return false end
InCombatLockdown = function() return false end
UnitGUID = function() return "Player-1-00000001" end
UnitLevel = function() return level end
C_Map, GetBindLocation, C_Timer = nil, nil, nil
_G.BlackthornesTravel = nil

-- Each map as a box: north from n1 to n2, west from w1 to w2.
local BOXES = {
    [1] = { -500, 500, -500, 500 },     -- Home
    [2] = { -500, 500, 500, 1500 },     -- Deep
    [3] = { -500, 500, 1500, 2500 },    -- Goal
    [4] = { 300, 1300, 500, 1500 },     -- Safe
    [5] = { -200, 200, 3000, 3400 },    -- Orgrimmar
}

local ns = {
    db = {},
    TRAVEL_DATA = { flights = {}, paths = {}, docks = {}, rides = {}, teleports = {} },
    TRAVEL_ZONES = {
        maps = { Home = 1, Deep = 2, Goal = 3, Safe = 4, Orgrimmar = 5 },
        borders = {
            Home = { "Deep", "Safe" },
            Deep = { "Home", "Goal", "Safe" },
            Goal = { "Deep", "Safe" },
            Safe = { "Home", "Deep", "Goal" },
        },
        inside = {},
        aliases = {},
        levels = { Home = { 1, 10 }, Deep = { 30, 40 }, Goal = { 10, 20 }, Safe = { 10, 15 } },
        sides = { Orgrimmar = "H" },
    },
}
ns.NewModule = function(name) local m = {} ns[name] = m return m end
ns.RegisterEvent = function() end

local chunk = assert(loadfile(lfs_cwd .. "/Logic/Travel.lua"))
chunk("Blackthornes_Test", ns)
local Travel = ns.Travel
local ZONES = ns.TRAVEL_ZONES

Travel.WorldPos = function(mapID, x, y)
    local box = BOXES[mapID]
    if not box then return nil end
    return 0, box[1] + (box[2] - box[1]) * y, box[3] + (box[4] - box[3]) * x
end

local goal = { continent = 0, north = 0, west = 2000, zone = "Goal", name = "Camp" }
local target = { name = "Camp", zone = "Goal" }
Travel.WorldOf = function() return goal end
local here = { continent = 0, north = 0, west = 0, zone = "Home" }

local function Fresh()
    Travel.dangerNow, Travel.plan, Travel.due = nil, nil, true
    clock = clock + 100
end
local function Trip()
    Fresh()
    return Travel:Use(target, here, clock)
end
local function Near(a, b) return type(a) == "number" and math.abs(a - b) < 0.5 end
local function Path(walk) return walk and table.concat(walk.path, ",") or "none" end

-- 1. How much slower a zone counts.
if not Travel.ZoneFactor then Travel.ZoneFactor = function() return 1 end check("ZoneFactor is there", false) end
ZONES.levels.Test = { 14, 20 }
check("4 levels above is in reach", Travel.ZoneFactor("Test", 10) == 1, Travel.ZoneFactor("Test", 10))
ZONES.levels.Test = { 15, 20 }
check("5 levels above counts twice", Travel.ZoneFactor("Test", 10) == 2, Travel.ZoneFactor("Test", 10))
ZONES.levels.Test = { 20, 25 }
check("10 levels above counts six times", Travel.ZoneFactor("Test", 10) == 6, Travel.ZoneFactor("Test", 10))
ZONES.levels.Test = { 40, 45 }
check("and no more past it", Travel.ZoneFactor("Test", 10) == 6, Travel.ZoneFactor("Test", 10))
check("no level, no danger", Travel.ZoneFactor("Test", nil) == 1)
check("no range, no danger", Travel.ZoneFactor("Nowhere", 10) == 1)
ZONES.levels.Test = nil

-- 2. Level 10: round Deep by Safe.
local trip = Trip()
local danger = Travel.dangerNow
local walk = danger and Travel.ZoneWalk and Travel.ZoneWalk(danger, "Home", "Goal")
check("the walk goes round Deep", Path(walk) == "Home,Safe,Goal", Path(walk))
check("and knows what it went round", walk and walk.around == "Deep", walk and walk.around)
check("round counts a little longer", walk and walk.ratio > 1.2 and walk.ratio < 1.35, walk and walk.ratio)
check("the arrow heads for Safe", trip and trip.toward == "Safe", trip and trip.toward)
check("aimed at Safe's edge", trip and Near(trip.north, 300) and Near(trip.west, 500),
    trip and (tostring(trip.north) .. "," .. tostring(trip.west)))
check("the grey line says so", trip and trip.around == "Goes around Deep (level 30 to 40)", trip and trip.around)

-- 3. Level 35: through Deep, no line.
level = 35
trip = Trip()
check("in reach, it goes through", trip and trip.toward == "Deep", trip and trip.toward)
check("with no grey line", trip and trip.around == nil, trip and trip.around)

-- With the switch off, through Deep at level 10 too.
level = 10
ns.db.arrowDanger = false
trip = Trip()
check("switched off, it goes through", trip and trip.toward == "Deep", trip and trip.toward)
check("switched off, no grey line", trip and trip.around == nil, trip and trip.around)
check("switched off, nothing to go round", Travel:Danger() == nil)
ns.db.arrowDanger = nil

-- 4. The zone you start in or walk to never counts.
Fresh()
danger = Travel:Danger()
walk = Travel.ZoneWalk(danger, "Deep", "Goal")
check("starting in Deep counts plain", walk and Near(walk.ratio, 1) and Path(walk) == "Deep,Goal", walk and walk.ratio)
walk = Travel.ZoneWalk(danger, "Home", "Deep")
check("walking into Deep counts plain", walk and Near(walk.ratio, 1) and Path(walk) == "Home,Deep", walk and walk.ratio)

-- Two ways the same length: going the safe one goes round nothing.
ZONES.maps.Left, ZONES.maps.Mid, ZONES.maps.Side, ZONES.maps.Right = 11, 12, 13, 14
ZONES.borders.Left, ZONES.borders.Right = { "Mid", "Side" }, { "Mid", "Side" }
ZONES.borders.Mid, ZONES.borders.Side = { "Left", "Right" }, { "Left", "Right" }
ZONES.levels.Mid = { 30, 40 }
Fresh()
danger = Travel:Danger()
walk = Travel.ZoneWalk(danger, "Left", "Right")
check("the same length the safe way", walk and Path(walk) == "Left,Side,Right" and Near(walk.ratio, 1), Path(walk))
check("goes round nothing", walk and walk.around == nil, walk and walk.around)

-- 5. No way round: Safe gone. Two flight masters, a little out of the way.
ZONES.borders.Home = { "Deep" }
ZONES.borders.Goal = { "Deep" }
ns.TRAVEL_DATA.flights = {
    [1] = { "Home Post, Home", "A", 0, 0, -600, "Home" },
    [2] = { "Goal Post, Goal", "A", 0, 0, 2600, "Goal" },
}
ns.TRAVEL_DATA.paths = { 1, 2 }
local known = { [1] = true, [2] = true }
local function FirstKind(more)
    local legs = Travel:Search(here, goal, "A", known, nil, more)
    return legs and legs[1] and legs[1].kind == "walk" and legs[1].to.kind or "?"
end
Fresh()
check("plain, walking straight wins", FirstKind({}) == "goal", FirstKind({}))
danger = Travel:Danger()
walk = Travel.ZoneWalk(danger, "Home", "Goal")
check("no way round counts much slower", walk and walk.ratio > 3, walk and walk.ratio)
check("and goes round nothing", walk and walk.around == nil, walk and walk.around)
check("so the flight wins", FirstKind({ danger = danger }) == "flight", FirstKind({ danger = danger }))
ZONES.borders.Home = { "Deep", "Safe" }
ZONES.borders.Goal = { "Deep", "Safe" }
ns.TRAVEL_DATA.flights, ns.TRAVEL_DATA.paths = {}, {}

-- 6. The other side's town on the way to Safe's edge, (0,0) to (300,500).
ns.TRAVEL_DATA.flights = { [9] = { "Crossroads, Home", "H", 0, 150, 250, "Home" } }
trip = Trip()
danger = Travel.dangerNow
check("the town and the capital are on the list", danger and #danger.towns == 2, danger and #danger.towns)
check("the line names the town", trip and trip.around == "Goes around Crossroads (other side's town)",
    trip and trip.around)
local past = trip and math.sqrt((trip.north - 150) ^ 2 + (trip.west - 250) ^ 2)
check("the arrow aims past its edge", past and past > Travel.TOWN_YARDS and past < Travel.TOWN_YARDS * 1.5, past)

local a = { continent = 0, north = 0, west = 0 }
local b = { continent = 0, north = 300, west = 500 }
local _, yards = Travel.TownsOnWalk(danger, a, b)
check("through it is its width", Near(yards, Travel.TOWN_YARDS * 2), yards)
local legs = Travel:Search(a, b, "A", {}, nil, {})
local plainCost = legs and legs[1].cost
legs = Travel:Search(a, b, "A", {}, nil, { danger = danger })
local townCost = legs and legs[1].cost
check("and costs more to walk", plainCost and townCost and townCost > plainCost + 100,
    tostring(plainCost) .. " / " .. tostring(townCost))

check("walking into it, no going round", Travel.PastTown(danger, a, { continent = 0, north = 150, west = 250 }) == nil)

faction = "Horde"
trip = Trip()
check("your own side's town is not", trip and trip.around ~= "Goes around Crossroads (other side's town)",
    trip and trip.around)
faction = "Alliance"

ns.db.arrowDanger = false
trip = Trip()
check("switched off, the arrow goes straight", trip and trip.around == nil and Near(trip.north, 0), trip and trip.around)
ns.db.arrowDanger = nil
ns.TRAVEL_DATA.flights = {}

-- 7. The other side's capital, with its flight master inside.
ns.TRAVEL_DATA.flights = { [8] = { "Orgrimmar, Durotar", "H", 0, 0, 3200, "Durotar" } }
Fresh()
danger = Travel:Danger()
check("the capital and its flight master are one town", #danger.towns == 1, #danger.towns)
local town = danger.towns[1]
check("as big as its map", town and Near(town.yards, 200) and Near(town.west, 3200), town and town.yards)
check("by the capital's name", town and town.name == "Orgrimmar", town and town.name)
ns.TRAVEL_DATA.flights = {}

for _, key in ipairs(GLOBALS) do _G[key] = saved[key] end
_G.BlackthornesTravel = savedShared

if failures > 0 then error(string.format("%d walk around danger check(s) failed", failures)) end
print("  traveldanger: all checks passed")
