-- Learned paths (guided travel step 6: Logic/Travel.lua, the same file in
-- all five addons, and so is this test). Before, a walk into the next zone
-- aimed straight at the place, into the hills. Now the way you walked over
-- a zone line is kept (account wide, in `travelPaths`), the best paths ship
-- in Data/TravelPaths.lua, and a walk near one follows it: "Through the
-- tunnel at NAME" or "Along the road to NAME".
--
-- The file is loaded by itself with a small world of its own, so the test
-- runs the same in every addon.
--
-- The world, all on continent 0: zone "Hills" is everything west of 200,
-- "Lake" from 200 to 1000, "Far" past 1000. The goal is in Lake at north
-- 400, west 600. The walk that gets kept goes north from (0, 0) to (400, 0),
-- through a tunnel ("Dun Test") near its end, then west over the line.
--
-- What must hold:
--   1. Before any walk: the arrow aims straight at the goal, no path line.
--   2. A walk over the line is kept once it is PATH_AFTER spots past it:
--      thinned to its turns, the tunnel named, the line's spot marked.
--   3. A walk near the path follows it: the arrow aims along it and the
--      step says "Through the tunnel at Dun Test".
--   4. Far from the path, or when it is well out of the way: straight.
--   5. Walked the other way, the path is followed back.
--   6. A walk that wandered is not kept; the same walk again counts a walk;
--      a straighter one takes the place of the one kept.
--   7. Not kept: a jump (a Hearthstone), a flight, a ghost's run, a dungeon.
--   8. A path with no tunnel: "Along the road to Lake", with no second
--      "toward Lake"; a shipped path is read and followed.
--   9. Only one copy keeps paths; the arrow check counts them.

local GLOBALS = { "GetTime", "GetServerTime", "UnitFactionGroup", "UnitOnTaxi", "InCombatLockdown", "UnitGUID",
    "C_Map", "GetBindLocation", "C_Timer", "UnitLevel", "UnitIsGhost", "C_DeathInfo", "GetCorpseMapPosition",
    "IsIndoors", "GetSubZoneText" }
local saved = {}
for _, key in ipairs(GLOBALS) do saved[key] = _G[key] end
local savedShared = _G.BlackthornesTravel

local failures = 0
local function check(label, ok, detail)
    if ok then return end
    failures = failures + 1
    print(("  FAIL %s%s"):format(label, detail and ("  -> " .. tostring(detail)) or ""))
end

local clock, server, taxi, ghost, indoors = 100, 1000000, false, false, false
GetTime = function() return clock end
GetServerTime = function() return server end
UnitFactionGroup = function() return "Alliance" end
UnitOnTaxi = function() return taxi end
InCombatLockdown = function() return false end
UnitGUID = function() return "Player-1-00000001" end
UnitLevel = function() return 20 end
UnitIsGhost = function() return ghost end
IsIndoors = function() return indoors end
GetSubZoneText = function() return indoors and "Dun Test" or "Open Road" end
GetBindLocation, C_Timer, C_DeathInfo, GetCorpseMapPosition = nil, nil, nil, nil
C_Map = { GetMapInfo = function() return nil end }
_G.BlackthornesTravel = nil

local ns = {
    db = {},
    TRAVEL_DATA = { flights = {}, paths = {}, teleports = {}, docks = {}, rides = {} },
    TRAVEL_ZONES = {
        maps = {}, inside = {}, aliases = {}, levels = {}, sides = {},
        borders = { Hills = { "Lake" }, Lake = { "Hills", "Far" }, Far = { "Lake" } },
    },
    -- A shipped path from Lake into Far, out in the open.
    TRAVEL_PATHS = {
        ["Lake|Far"] = { c = 0, x = 3, r = 1.05, p = { 0, 700, 100, 900, 120, 1100, 140, 1200 } },
    },
}
ns.NewModule = function(name) local m = {} ns[name] = m return m end
ns.RegisterEvent = function() end

local chunk = assert(loadfile(lfs_cwd .. "/Logic/Travel.lua"))
chunk("Blackthornes_Test", ns)
local Travel = ns.Travel

if not (Travel.WalkTick and Travel.NotePath and Travel.FollowPath and Travel.Path) then
    check("Travel keeps and follows walked paths (WalkTick, NotePath, FollowPath, Path)", false)
    print(("  travelpaths: %d failed"):format(failures))
    for _, key in ipairs(GLOBALS) do _G[key] = saved[key] end
    _G.BlackthornesTravel = savedShared
    error("travelpaths failed")
end

local function ZoneAt(west) return west < 200 and "Hills" or (west < 1000 and "Lake" or "Far") end
local function At(north, west) return { continent = 0, north = north, west = west, zone = ZoneAt(west) } end
local goal = { continent = 0, north = 400, west = 600, zone = "Lake", name = "Camp" }
local target = { name = "Camp", zone = "Lake" }
Travel.WorldOf = function() return goal end
Travel.Host.InInstance = function() return false end
local spot = At(0, 0)
Travel.Host.Here = function() return spot end

local function Trip(here)
    Travel.plan, Travel.due = nil, true
    Travel.pathTries = nil
    clock = clock + 100
    return Travel:Use(target, here, clock)
end

-- Walks from (n1, w1) to (n2, w2) a tick (two seconds, 16 yards) at a
-- time; `inside(north, west)` says where it is indoors.
local function Walk(n1, w1, n2, w2, inside)
    local dn, dw = n2 - n1, w2 - w1
    local length = math.sqrt(dn * dn + dw * dw)
    local ticks = math.max(1, math.floor(length / 16 + 0.5))
    for tick = 1, ticks do
        local north, west = n1 + dn * tick / ticks, w1 + dw * tick / ticks
        spot = At(north, west)
        indoors = inside and inside(north, west) or false
        clock = clock + 2
        Travel:WalkTick(clock)
    end
    indoors = false
end
local function Tunnel(north) return north >= 330 end

-- 1. Before any walk.
-- The camp is in the next zone: no trip, the arrow points at it as always.
local trip = Trip(At(20, 10))
check("before a walk, no trip into the next zone", trip == nil, trip and trip.line)
check("nothing kept yet", ns.db.travelPaths == nil)

-- 2. Walk it: north through the tunnel, then west over the line at 200.
Travel.walk, Travel.overLine = nil, nil
spot = At(0, 0)
Travel:WalkTick(clock)
Walk(0, 0, 400, 0, Tunnel)
Walk(400, 0, 400, 190, Tunnel)
check("nothing kept before the line", ns.db.travelPaths == nil)
Walk(400, 190, 400, 300, Tunnel)
check("not kept until enough spots past the line", ns.db.travelPaths == nil or ns.db.travelPaths["Hills|Lake"] == nil)
Walk(400, 300, 400, 460, Tunnel)
local kept = ns.db.travelPaths and ns.db.travelPaths["Hills|Lake"]
check("the walk over the line is kept", kept ~= nil)
check("on its continent", kept and kept.c == 0, kept and kept.c)
check("the tunnel is named", kept and kept.t == "Dun Test", kept and kept.t)
check("one walk counted", kept and kept.w == 1, kept and kept.w)
local count = kept and #kept.p / 2 or 0
check("thinned to its turns", count >= 3 and count <= 6, count)
local crossWest = kept and kept.p[kept.x * 2]
check("the line's spot is the first past it", crossWest and crossWest >= 200 and kept.p[(kept.x - 1) * 2] < 200,
    crossWest)
check("about the length of a straight walk", kept and kept.r > 1 and kept.r < 1.6, kept and kept.r)

-- 3. Near the path: follow it.
trip = Trip(At(20, 10))
check("near the path, the arrow aims along it", trip and trip.west < 20 and trip.north > 300,
    trip and (tostring(trip.north) .. "," .. tostring(trip.west)))
check("the step names the tunnel", trip and trip.small == "Through the tunnel at Dun Test", trip and trip.small)
check("a walk to the camp", trip and trip.step.kind == "walk" and trip.line == "Walk to Camp", trip and trip.line)
trip = Trip(At(380, 20))
check("in the tunnel, the arrow aims past the corner", trip and trip.west > 20, trip and trip.west)
local farGoal = { continent = 0, north = 150, west = 1400, zone = "Far", name = "Beyond" }
Travel.WorldOf = function() return farGoal end
trip = Trip(At(400, 230))
check("just past the line, the end of the path is followed", trip and trip.west > 230 and trip.north == 400,
    trip and (tostring(trip.north) .. "," .. tostring(trip.west)))
Travel.WorldOf = function() return goal end

-- 4. Far from it, or well out of the way: straight.
trip = Trip(At(-800, -300))
check("far from the path, no trip: straight at the camp", trip == nil, trip and trip.small)
local nearGoal = { continent = 0, north = -200, west = 260, zone = "Lake", name = "Close" }
Travel.WorldOf = function() return nearGoal end
trip = Trip(At(-200, 100))
check("a path well out of the way is not taken", trip == nil, trip and trip.small)
Travel.WorldOf = function() return goal end

-- 5. The other way: from the lake side back into the hills.
local hillsGoal = { continent = 0, north = 0, west = 20, zone = "Hills", name = "Home" }
Travel.WorldOf = function() return hillsGoal end
trip = Trip(At(400, 440))
check("walked back, the path is followed", trip and trip.small == "Through the tunnel at Dun Test", trip and trip.small)
check("walked back, the arrow aims along it", trip and trip.north == 400 and trip.west < 440,
    trip and (tostring(trip.north) .. "," .. tostring(trip.west)))
Travel.WorldOf = function() return goal end

-- 6. A wandering walk, the same walk again, a straighter one.
local before = ns.db.travelPaths["Hills|Lake"]
Travel.walk, Travel.overLine = nil, nil
spot = At(-200, 0)
Travel:WalkTick(clock)
Walk(-200, 0, 300, 150)
Walk(300, 150, -200, 150)
Walk(-200, 150, 300, 190)
Walk(300, 190, 300, 380)
check("a walk that wandered is not kept", ns.db.travelPaths["Hills|Lake"] == before
    and before.w == 1 and before.t == "Dun Test", ns.db.travelPaths["Hills|Lake"].w)
Travel.walk, Travel.overLine = nil, nil
spot = At(0, 0)
Travel:WalkTick(clock)
Walk(0, 0, 400, 0, Tunnel)
Walk(400, 0, 400, 460, Tunnel)
check("the same walk again counts a walk", ns.db.travelPaths["Hills|Lake"].w == 2, ns.db.travelPaths["Hills|Lake"].w)
check("and keeps the path", ns.db.travelPaths["Hills|Lake"].t == "Dun Test")
Travel.walk, Travel.overLine = nil, nil
spot = At(0, 0)
Travel:WalkTick(clock)
Walk(0, 0, 300, 160)
Walk(300, 160, 330, 480)
kept = ns.db.travelPaths["Hills|Lake"]
check("a straighter walk takes its place", kept.t == nil and kept.w == 3 and kept.r < 1.2,
    tostring(kept.t) .. " " .. tostring(kept.w) .. " " .. tostring(kept.r))

-- 7. Not kept: a jump, a flight, a ghost, a dungeon.
local function Fresh()
    ns.db.travelPaths = nil
    Travel.walk, Travel.overLine, Travel.pathTries = nil, nil, nil
    spot = At(0, 0)
    Travel:WalkTick(clock)
end
Fresh()
Walk(0, 0, 300, 150)
spot = At(300, 700)           -- a Hearthstone lands far off
clock = clock + 2
Travel:WalkTick(clock)
Walk(300, 700, 300, 800)
check("a jump over the line is not a walk", ns.db.travelPaths == nil or next(ns.db.travelPaths) == nil)
for _, case in ipairs({ "taxi", "ghost", "dungeon" }) do
    Fresh()
    if case == "taxi" then taxi = true elseif case == "ghost" then ghost = true
    else Travel.Host.InInstance = function() return true end end
    Walk(0, 0, 300, 150)
    Walk(300, 150, 300, 400)
    check("not kept: " .. case, ns.db.travelPaths == nil or next(ns.db.travelPaths) == nil)
    taxi, ghost = false, false
    Travel.Host.InInstance = function() return false end
end

-- 8. A road, and a shipped path.
Fresh()
Walk(0, 0, 300, 150)
Walk(300, 150, 330, 480)
kept = ns.db.travelPaths and ns.db.travelPaths["Hills|Lake"]
check("a walk in the open is kept with no tunnel", kept and kept.t == nil, kept and kept.t)
trip = Trip(At(20, 20))
check("in the open: along the road", trip and trip.small == "Along the road to Lake", trip and trip.small)
Travel.WorldOf = function() return farGoal end
trip = Trip(At(20, 20))
check("on the way to a zone past it: no second toward", trip and trip.small == "Along the road to Lake",
    trip and trip.small)
trip = Trip(At(10, 690))
check("a shipped path is followed", trip and trip.small == "Along the road to Far", trip and trip.small)
check("a shipped path leads the arrow", trip and trip.west > 690 and trip.north > 10,
    trip and (tostring(trip.north) .. "," .. tostring(trip.west)))
local shipped = Travel:Path("Lake", "Far")
check("a shipped path reads back", shipped and #shipped.points == 4 and shipped.cross == 3)
local back = Travel:Path("Far", "Lake")
check("and walked back, its line spot is the one before", back and back.cross == 3 and back.points[1].west == 1200,
    back and back.cross)
Travel.WorldOf = function() return goal end

-- 9. One copy keeps paths; the arrow check counts them.
check("this copy keeps paths when alone", Travel.KeepsPaths())
_G.BlackthornesTravel.copies["Aaa"] = { version = Travel.FILE_VERSION, module = {} }
check("the first addon by name keeps them", not Travel.KeepsPaths())
Fresh()
Walk(0, 0, 300, 150)
Walk(300, 150, 330, 480)
check("another copy keeping them: nothing kept here", ns.db.travelPaths == nil or next(ns.db.travelPaths) == nil)
_G.BlackthornesTravel.copies["Aaa"] = { version = Travel.FILE_VERSION - 1, module = {} }
check("an older copy never keeps them", Travel.KeepsPaths())
_G.BlackthornesTravel.copies["Aaa"] = nil
ns.db.travelPaths = { ["Hills|Lake"] = { c = 0, x = 2, r = 1.1, w = 1, p = { 0, 0, 0, 300, 0, 400 } } }
local line = Travel:PathCheck()
check("the arrow check counts paths", line == "  walking paths known: 1 kept, 1 shipped", line)

-- Thinning keeps the turns.
local thin = Travel.Thin({ { north = 0, west = 0 }, { north = 10, west = 1 }, { north = 20, west = 0 },
    { north = 20, west = 30 }, { north = 20, west = 60 } }, 6)
check("thinning keeps the ends and the corner", #thin == 3 and thin[2].north == 20 and thin[2].west == 0, #thin)

for _, key in ipairs(GLOBALS) do _G[key] = saved[key] end
_G.BlackthornesTravel = savedShared
if failures == 0 then
    print("  travelpaths: all checks passed")
else
    print(("  travelpaths: %d failed"):format(failures))
    error("travelpaths failed")
end
