-- The corpse run and the minimap trail (guided travel step 4: Logic/Travel.lua
-- and UI/TravelTrail.lua, the same files in all five addons, and so is this
-- test). As a ghost the arrow kept pointing at the place, or nowhere, and
-- the player had to find their own body. Now Lead Me to My Body: points the
-- arrow at the body ("Your body"), and the trip comes back once you are
-- alive. Trail on Minimap: lays gold dots on the minimap for about 200
-- yards of the walk ahead, fading as you pass them.
--
-- The file is loaded by itself with a small world of its own, so the test
-- runs the same in every addon.
--
-- The world: one continent (map 100) holding Home (map 1) and Goal (map 3),
-- north and west in yards. A second continent is map 200.
--
-- What must hold:
--   1. A ghost whose body the client places: the trip is "Your body",
--      aimed at the body, with no steps, even with Guide Me: off.
--   2. Alive, switched off, the client silent, or the body on the other
--      continent: no corpse run, the arrow carries on.
--   3. The older GetCorpseMapPosition is read when C_DeathInfo is missing.
--   4. Alive again, the trip is worked out fresh and comes back.
--   5. Show the Way gets nothing for a corpse run; the arrow check says
--      whether the client can give the body's spot.
--   6. The trail's aim: a trip's stop, else how far and which way the
--      arrow points; nothing on a flight or when it can't point.
--   7. The dots: every 25 yards for 200 ahead, fading behind you, none
--      under your own arrow, none past the end.
--   8. The line is laid again when the aim moves or you stray off it.
--   9. On the minimap: north up, east right, turned with a turning minimap,
--      none past its edge.
--  10. Drawn by one copy only, and nothing with Trail on Minimap: off.

-- Tests share one Lua state: every global set here is put back at the end.
local GLOBALS = { "GetTime", "UnitFactionGroup", "UnitOnTaxi", "InCombatLockdown", "UnitGUID", "C_Map",
    "GetBindLocation", "C_Timer", "UnitLevel", "UnitIsGhost", "C_DeathInfo", "GetCorpseMapPosition",
    "CreateVector2D", "Minimap", "CreateFrame", "GetCVar", "GetPlayerFacing", "GetMinimapShape", "IsIndoors" }
local saved = {}
for _, key in ipairs(GLOBALS) do saved[key] = _G[key] end
local savedShared = _G.BlackthornesTravel

local failures = 0
local function check(label, ok, detail)
    if ok then return end
    failures = failures + 1
    print(("  FAIL %s%s"):format(label, detail and ("  -> " .. tostring(detail)) or ""))
end

local clock, ghost, faction = 100, false, "Alliance"
GetTime = function() return clock end
UnitFactionGroup = function() return faction end
UnitOnTaxi = function() return false end
InCombatLockdown = function() return false end
UnitGUID = function() return "Player-1-00000001" end
UnitLevel = function() return 20 end
UnitIsGhost = function(unit) return unit == "player" and ghost end
GetBindLocation, C_Timer, GetCorpseMapPosition = nil, nil, nil
CreateVector2D = function(x, y) return { GetXY = function() return x, y end } end
_G.BlackthornesTravel = nil

-- Maps: 100 and 200 are continents, 1 and 3 zones on 100.
local INFO = {
    [100] = { mapType = 2, parentMapID = 0 },
    [200] = { mapType = 2, parentMapID = 0 },
    [1] = { mapType = 3, parentMapID = 100 },
    [3] = { mapType = 3, parentMapID = 100 },
}
C_Map = { GetMapInfo = function(mapID) return INFO[mapID] end }

-- The body, as the client gives it: { map, x, y } or nil.
local body
C_DeathInfo = {
    GetCorpseMapPosition = function(mapID)
        if body and body.map == mapID then return CreateVector2D(body.x, body.y) end
        return nil
    end,
}

-- Each map as a box: north from n1 to n2, west from w1 to w2, on a continent.
local BOXES = {
    [100] = { 0, -1000, 1000, -1000, 3000 },
    [200] = { 1, -1000, 1000, -1000, 3000 },
    [1] = { 0, -500, 500, -500, 500 },
    [3] = { 0, -500, 500, 1500, 2500 },
}

local ns = {
    db = {},
    TRAVEL_DATA = { flights = {}, paths = {}, docks = {}, rides = {}, teleports = {} },
    TRAVEL_ZONES = {
        maps = { Home = 1, Goal = 3 },
        borders = { Home = { "Middle" }, Middle = { "Home", "Goal" }, Goal = { "Middle" } },
        inside = {}, aliases = {}, levels = {}, sides = {},
    },
}
ns.NewModule = function(name) local m = {} ns[name] = m return m end
ns.RegisterEvent = function() end

local chunk = assert(loadfile(lfs_cwd .. "/Logic/Travel.lua"))
chunk("Blackthornes_Test", ns)
local Travel = ns.Travel

Travel.WorldPos = function(mapID, x, y)
    local box = BOXES[mapID]
    if not box then return nil end
    return box[1], box[2] + (box[3] - box[2]) * y, box[4] + (box[5] - box[4]) * x
end

local goal = { continent = 0, north = 0, west = 2000, zone = "Goal", name = "Camp" }
local target = { name = "Camp", zone = "Goal" }
Travel.WorldOf = function() return goal end
local here = { continent = 0, north = 0, west = 0, zone = "Home", map = 1 }

local function Near(a, b) return type(a) == "number" and math.abs(a - b) < 0.5 end
local function Trip()
    Travel.plan, Travel.due = nil, true
    clock = clock + 100
    return Travel:Use(target, here, clock)
end

-- 1. A ghost, the body 150 yards north on the continent map.
if not Travel.CorpseRun then
    check("Travel:CorpseRun is there", false)
    Travel.CorpseRun = function() return nil end
end
ghost = true
body = { map = 100, x = 0.25, y = 0.575 }    -- north 150, west 0
local trip = Trip()
check("as a ghost the arrow leads to the body", trip and trip.corpse == true, trip and trip.line)
check("and says Your body", trip and trip.line == "Your body", trip and trip.line)
check("aimed at the body", trip and Near(trip.north, 150) and Near(trip.west, 0),
    trip and (tostring(trip.north) .. "," .. tostring(trip.west)))
check("with no steps", trip and trip.plan == nil)
ns.db.arrowRoute = false
trip = Trip()
check("even with Guide Me: off", trip and trip.corpse == true)
ns.db.arrowRoute = nil

-- The body on the zone's map only.
body = { map = 1, x = 0.5, y = 0.8 }    -- north 300, west 0
trip = Trip()
check("read from the zone's map too", trip and trip.corpse and Near(trip.north, 300), trip and trip.north)

-- 2. No corpse run.
body = { map = 100, x = 0.25, y = 0.575 }
ghost = false
trip = Trip()
check("alive, the trip is the place's", trip and not trip.corpse and trip.plan ~= nil, trip and trip.line)
ghost = true
ns.db.arrowCorpse = false
trip = Trip()
check("switched off, no corpse run", trip and not trip.corpse, trip and trip.line)
ns.db.arrowCorpse = nil
local api = C_DeathInfo
C_DeathInfo = nil
trip = Trip()
check("the client silent, the arrow carries on", trip and not trip.corpse, trip and trip.line)
C_DeathInfo = api
body = { map = 200, x = 0.5, y = 0.5 }
trip = Trip()
check("the body on the other continent, no corpse run", trip and not trip.corpse, trip and trip.line)
body = { map = 100, x = 0, y = 0 }
check("a body at 0, 0 is the client not knowing", Travel.Corpse(here) == nil)

-- 3. The older call.
C_DeathInfo = nil
GetCorpseMapPosition = function() return 0.25, 0.575 end
trip = Trip()
check("the older call is read", trip and trip.corpse and Near(trip.north, 150), trip and trip.north)
GetCorpseMapPosition = nil
C_DeathInfo = api

-- 4. Alive again: the trip comes back, worked out fresh.
body = { map = 100, x = 0.25, y = 0.575 }
Travel.plan = nil
clock = clock + 100
trip = Travel:Use(target, here, clock)
check("still a ghost", trip and trip.corpse)
ghost = false
clock = clock + 1
trip = Travel:Use(target, here, clock)
check("alive, the trip comes back at once", trip and not trip.corpse and trip.plan ~= nil and trip.index == 1,
    trip and trip.line)

-- 5. Show the Way and the arrow check.
ghost = true
Travel.Host.Here = function() return here end
local guide = Travel:Guide(target)
check("Show the Way gets nothing for a corpse run", guide == nil)
Travel.Host.Here = nil
local line = Travel.CorpseCheck and Travel.CorpseCheck(here) or ""
check("the check names the call", line:find("yes %(C_DeathInfo.GetCorpseMapPosition%)") ~= nil, line)
check("and where the body is", line:find("body at 150, 0") ~= nil, line)
C_DeathInfo = nil
line = Travel.CorpseCheck and Travel.CorpseCheck(here) or ""
check("no call, the check says no", line == "  body's spot: no", line)
C_DeathInfo = api
ghost = false

--------------------------------------------------------------------------------
-- The trail
--------------------------------------------------------------------------------

local trailChunk = loadfile(lfs_cwd .. "/UI/TravelTrail.lua")
check("UI/TravelTrail.lua is there", trailChunk ~= nil)
local Trail = trailChunk and (trailChunk("Blackthornes_Test", ns) or ns.TravelTrail)
if not Trail then
    for _, key in ipairs(GLOBALS) do _G[key] = saved[key] end
    _G.BlackthornesTravel = savedShared
    error(string.format("%d corpse run and trail check(s) failed", failures))
end

-- 6. The aim.
local at = { continent = 0, north = 0, west = 0 }
local aim = Trail.Aim({ mode = "point", trip = { continent = 0, north = 100, west = 50 } }, at)
check("a trip aims at its stop", aim and Near(aim.north, 100) and Near(aim.west, 50))
aim = Trail.Aim({ mode = "point", yards = 100, bearing = math.pi / 2 }, at)
check("else how far and which way it points", aim and Near(aim.north, 0) and Near(aim.west, 100),
    aim and (aim.north .. "," .. aim.west))
check("nothing on a flight", Trail.Aim({ mode = "point", trip = { onTaxi = true, continent = 0, north = 1, west = 1 } },
    at) == nil)
check("nothing when it can't point", Trail.Aim({ mode = "trip", trip = {} }, at) == nil)
check("nothing for the other continent", Trail.Aim({ mode = "point", trip = { continent = 1, north = 1, west = 1 } },
    at) == nil)

-- 7. The dots: a line 300 yards north.
local function Alpha(dots, north)
    for _, dot in ipairs(dots) do if Near(dot.north, north) then return dot.alpha end end
    return nil
end
local lineNorth = Trail.Lay(at, { north = 300, west = 0 })
local dots = Trail.Dots(lineNorth, at)
check("eight dots for 200 yards", #dots == 8, #dots)
check("the first 25 yards ahead", dots[1] and Near(dots[1].north, 25), dots[1] and dots[1].north)
check("the last at 200", dots[8] and Near(dots[8].north, 200), dots[8] and dots[8].north)
local walked = { continent = 0, north = 100, west = 0 }
dots = Trail.Dots(lineNorth, walked)
check("a dot just passed is fading", Alpha(dots, 75) and math.abs(Alpha(dots, 75) - (1 - 25 / 30)) < 0.01,
    Alpha(dots, 75))
check("one well behind is gone", Alpha(dots, 50) == nil)
check("none under your arrow", Alpha(dots, 100) == nil)
check("ahead at full", Alpha(dots, 125) == 1)
check("none past the end", Alpha(dots, 300) == 1 and Alpha(dots, 325) == nil)
check("you there, no line", Trail.Lay(at, { north = 2, west = 0 }) == nil)

-- 8. Laid again.
check("the line holds as you walk it", Trail.Keeps(lineNorth, walked, { north = 300, west = 0 }))
check("not when the aim moves", not Trail.Keeps(lineNorth, walked, { north = 300, west = 60 }))
check("not when you stray off it", not Trail.Keeps(lineNorth, { continent = 0, north = 100, west = 60 },
    { north = 300, west = 0 }))
check("not past its end", not Trail.Keeps(lineNorth, { continent = 0, north = 320, west = 0 },
    { north = 300, west = 0 }))

-- 9. On the minimap: 200 yards to the edge, 100 pixels across the half.
local x, y = Trail.Offset({ north = 100, west = 0 }, at, 200, nil, false, 100)
check("north is up", Near(x, 0) and y and y > 0, tostring(x) .. "," .. tostring(y))
x, y = Trail.Offset({ north = 0, west = -100 }, at, 200, nil, false, 100)
check("east is right", x and x > 0 and Near(y, 0), tostring(x) .. "," .. tostring(y))
x, y = Trail.Offset({ north = 0, west = 100 }, at, 200, math.pi / 2, false, 100)
check("facing west on a turning minimap, west is up", Near(x, 0) and y and y > 0, tostring(x) .. "," .. tostring(y))
check("past the edge, nothing", Trail.Offset({ north = 250, west = 0 }, at, 200, nil, false, 100) == nil)

-- 10. Drawing, in a small fake game.
local function Region()
    local r = { shown = false, points = 0 }
    function r:SetTexture() end
    function r:SetSize() end
    function r:SetVertexColor() end
    function r:SetAlpha() end
    function r:SetPoint() self.points = self.points + 1 end
    function r:ClearAllPoints() end
    function r:Show() self.shown = true end
    function r:Hide() self.shown = false end
    function r:IsShown() return self.shown end
    return r
end
local made = {}
CreateFrame = function()
    local f = Region()
    function f:SetAllPoints() end
    function f:SetFrameLevel() end
    function f:SetScript() end
    function f:CreateTexture() local t = Region() made[#made + 1] = t return t end
    return f
end
Minimap = { GetWidth = function() return 140 end, GetFrameLevel = function() return 1 end,
    GetZoom = function() return 0 end }
GetCVar = function() return "0" end
GetMinimapShape, IsIndoors, GetPlayerFacing = nil, nil, nil

local pill = Region()
pill.shown = true
local state = { mode = "point", trip = { continent = 0, north = 300, west = 0 } }
ns.TravelHost = {
    DB = function() return ns.db end,
    Dial = function() return { frame = pill } end,
    State = function() return state end,
    Here = function() return { continent = 0, north = 0, west = 0, map = 1 } end,
    InInstance = function() return false end,
}
local function Shown()
    local count = 0
    for _, t in ipairs(made) do if t.shown then count = count + 1 end end
    return count / 2
end
_G.BlackthornesTravel.trail = nil
Trail:Step()
check("the trail shows on the minimap", Shown() == 8, Shown())
ns.db.arrowTrail = false
Trail:Step()
check("switched off, no dots", Shown() == 0, Shown())
ns.db.arrowTrail = nil
Trail:Step()
pill.shown = false
Trail:Step()
check("no arrow, no dots", Shown() == 0, Shown())
pill.shown = true
_G.BlackthornesTravel.trail = { by = "Another", at = clock }
Trail:Step()
check("another copy drawing, this one holds back", Shown() == 0, Shown())
clock = clock + 1
Trail:Step()
check("and takes over once it stops", Shown() == 8, Shown())
state = { mode = "trip", trip = {} }
Trail:Step()
check("a ride, no dots", Shown() == 0, Shown())

ns.TravelHost = nil
for _, key in ipairs(GLOBALS) do _G[key] = saved[key] end
_G.BlackthornesTravel = savedShared

if failures > 0 then error(string.format("%d corpse run and trail check(s) failed", failures)) end
print("  travelcorpse: all checks passed")
