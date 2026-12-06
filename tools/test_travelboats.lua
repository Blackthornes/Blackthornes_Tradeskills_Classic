-- Boat and zeppelin waits (guided travel step 5: Logic/Travel.lua, the
-- same file in all five addons, and so is this test). Before, every boat
-- cost a flat five minutes and the step never said when it left. Now each
-- ride's timetable is learned from your own rides (account wide, in
-- `travelBoats`), the step says "Leaves in about N minutes", and a trip
-- counts the real wait, so it picks the boat that comes soonest.
--
-- The file is loaded by itself with a small world of its own, so the test
-- runs the same in every addon.
--
-- The world: continent 0 holds dock "west" (north 0, west 0); continent 1
-- holds docks "east" (north 0, west 0) and "south" (north -3000, west 0)
-- and the goal by "south". Boat west>east and boat west>south; walking
-- east to south is 3000 yards (about 470 seconds).
--
-- What must hold:
--   1. Before any ride: flat costs, and the step says "Wait times show
--      after your first ride".
--   2. Seen at one dock, then at the other end 150 seconds later: the ride
--      is kept (left, came in, loop guessed), and only once.
--   3. Not a ride: too quick, too slow, a flight, or a Hearthstone between.
--   4. A known ride: the step says when the one you can catch leaves,
--      counting your walk to the dock; at the dock too.
--   5. Leaving the far end counts as half a loop on.
--   6. A second ride fits the loop.
--   7. The search counts the real wait: the boat that comes soonest wins.
--   8. Another copy's newer timetable is read; the arrow check counts them.

local GLOBALS = { "GetTime", "GetServerTime", "UnitFactionGroup", "UnitOnTaxi", "InCombatLockdown", "UnitGUID",
    "C_Map", "GetBindLocation", "C_Timer", "UnitLevel", "UnitIsGhost", "C_DeathInfo", "GetCorpseMapPosition" }
local saved = {}
for _, key in ipairs(GLOBALS) do saved[key] = _G[key] end
local savedShared = _G.BlackthornesTravel

local failures = 0
local function check(label, ok, detail)
    if ok then return end
    failures = failures + 1
    print(("  FAIL %s%s"):format(label, detail and ("  -> " .. tostring(detail)) or ""))
end

local clock, server, taxi = 100, 1000000, false
GetTime = function() return clock end
GetServerTime = function() return server end
UnitFactionGroup = function() return "Alliance" end
UnitOnTaxi = function() return taxi end
InCombatLockdown = function() return false end
UnitGUID = function() return "Player-1-00000001" end
UnitLevel = function() return 20 end
UnitIsGhost = function() return false end
GetBindLocation, C_Timer, C_DeathInfo, GetCorpseMapPosition = nil, nil, nil, nil
C_Map = { GetMapInfo = function() return nil end }
_G.BlackthornesTravel = nil

local ns = {
    db = {},
    TRAVEL_DATA = {
        flights = {}, paths = {}, teleports = {},
        docks = {
            west = { "West Dock", 0, 0, 0, "West" },
            east = { "East Dock", 1, 0, 0, "East" },
            south = { "South Dock", 1, -3000, 0, "South" },
        },
        rides = {
            { "west", "east", "boat", "AH" },
            { "west", "south", "boat", "AH" },
        },
    },
    TRAVEL_ZONES = { maps = {}, borders = {}, inside = {}, aliases = {}, levels = {}, sides = {} },
}
ns.NewModule = function(name) local m = {} ns[name] = m return m end
ns.RegisterEvent = function() end

local chunk = assert(loadfile(lfs_cwd .. "/Logic/Travel.lua"))
chunk("Blackthornes_Test", ns)
local Travel = ns.Travel

if not (Travel.WatchDocks and Travel.RideWait and Travel.NoteRide) then
    check("Travel learns boat rides (WatchDocks, RideWait, NoteRide)", false)
    print(("  travelboats: %d failed"):format(failures))
    for _, key in ipairs(GLOBALS) do _G[key] = saved[key] end
    _G.BlackthornesTravel = savedShared
    return
end

local goal = { continent = 1, north = -3000, west = 50, zone = "South", name = "Camp" }
local target = { name = "Camp", zone = "South" }
Travel.WorldOf = function() return goal end
Travel.Host.InInstance = function() return false end

local function At(continent, north, west) return { continent = continent, north = north, west = west, zone = "West" } end
local function Trip(here)
    Travel.plan, Travel.due = nil, true
    clock = clock + 100
    return Travel:Use(target, here, clock)
end

-- 1. Before any ride.
local farHere = At(0, 0, 400)      -- 400 yards from the west dock: 62.5 s walk
local trip = Trip(farHere)
check("a trip by boat", trip and trip.step and trip.step.kind == "boat", trip and trip.line)
check("the boat to South Dock", trip and trip.line == "Take the boat to South Dock", trip and trip.line)
check("before a ride, the step says times come later",
    trip and trip.small == "Wait times show after your first ride", trip and trip.small)
check("and nothing is kept", ns.db.travelBoats == nil)
trip = Trip(At(0, 10, 10))
check("at the dock before a ride: get on when it stops", trip and trip.small == "Get on when it stops",
    trip and trip.small)

-- 2. A ride west to east: last seen at the west dock at 1000000, first seen
-- at the east dock 150 seconds later.
Travel.seenDocks = nil
Travel:WatchDocks(At(0, 20, 0), server)
server = server + 2
Travel:WatchDocks(At(0, 200, 0), server)          -- the boat has left the dock
local left = server - 2
server = left + 150
local delay = Travel:WatchDocks(At(1, 30, 0), server)
local kept = ns.db.travelBoats and ns.db.travelBoats["west>east"]
check("the ride is kept", kept ~= nil)
check("left when last seen at the dock", kept and kept.leave == left, kept and kept.leave)
check("on board 150 seconds", kept and kept.ride == 150, kept and kept.ride)
check("the loop guessed as both rides and two stops", kept and kept.loop == 2 * (150 + Travel.DOCK_STOP),
    kept and kept.loop)
check("one ride seen", kept and kept.seen == 1, kept and kept.seen)
check("looks often near a dock", delay == Travel.DOCK_LOOK, delay)
server = server + 2
Travel:WatchDocks(At(1, 40, 0), server)
check("standing at the dock is not a second ride", ns.db.travelBoats["west>east"].seen == 1)
check("far from docks, looks less often", Travel:WatchDocks(At(1, 1500, 0), server) == Travel.DOCK_FAR_LOOK)

-- 3. Not a ride.
local function Ride(seconds, between)
    ns.db.travelBoats = nil
    Travel.seenDocks = nil
    Travel:WatchDocks(At(0, 0, 0), server)
    if between then between() end
    server = server + seconds
    if not taxi then Travel:WatchDocks(At(1, 0, 0), server) end
    taxi = false
    return ns.db.travelBoats and ns.db.travelBoats["west>east"]
end
check("too quick is not a ride", Ride(10) == nil)
check("too slow is not a ride", Ride(Travel.RIDE_LONGEST + 60) == nil)
check("a flight between is not a ride", Ride(150, function()
    taxi = true
    Travel:LookAtDocks()
end) == nil)
check("a Hearthstone between is not a ride", Ride(150, function() Travel:OnSpellCast(Travel.HEARTH_SPELL) end) == nil)
check("a plain ride still counts", Ride(150) ~= nil)

-- 4. A known ride, on the trip's own boat (west>south).
ns.db.travelBoats = { ["west>south"] = { leave = 2000000, ride = 120, loop = 600, seen = 1, at = 2000000 } }
server = 2000000 + 600 * 10 + 100          -- 100 seconds after it left: next in 500
trip = Trip(At(0, 10, 10))
check("at the dock: leaves in about 8 minutes", trip and trip.small == "Leaves in about 8 minutes",
    trip and trip.small)
trip = Trip(farHere)
-- 62.5 s walk: you reach the dock at +162.5, the next leaves at +600.
check("away: counts the walk, the one you can catch", trip and trip.small == "Leaves in about 8 minutes",
    trip and trip.small)
server = 2000000 + 600 * 10 + 500          -- reach the dock at +562.5: still that one, in 100 s
trip = Trip(farHere)
check("about 2 minutes", trip and trip.small == "Leaves in about 2 minutes", trip and trip.small)
server = 2000000 + 600 * 10 + 570          -- you'd miss it: the next one, 630 s off
trip = Trip(farHere)
check("missing it, the next one", trip and trip.small == "Leaves in about 11 minutes", trip and trip.small)
server = 2000000 + 600 * 10 + 580
trip = Trip(At(0, 0, 0))
check("one minute reads as one minute", trip and trip.small == "Leaves in about 1 minute", trip and trip.small)

-- 5. The far end: it leaves south half a loop after leaving west.
local wait = Travel:RideWait("south", "west", 2000000 + 600 * 10)
check("leaving the far end is half a loop on", wait == 300, wait)
wait = Travel:RideWait("west", "south", 2000000 + 600 * 10)
check("leaving at the very moment counts", wait == 0, wait)
check("an unknown ride has no wait", Travel:RideWait("west", "east", server) == nil)

-- 6. A second ride fits the loop: the guess was 540, it is really 600.
-- Two loops on, only 2 comes near the guess (3 would make it 400).
ns.db.travelBoats = { ["west>east"] = { leave = 3000000, ride = 150, loop = 540, seen = 1, at = 3000000 } }
kept = Travel:NoteRide("west", "east", 3000000 + 600 * 2, 3000000 + 600 * 2 + 150)
check("a second ride fits the loop", kept and kept.loop == 600, kept and kept.loop)
check("and counts two", kept and kept.seen == 2, kept and kept.seen)
check("five loops on with a guess is too unsure to fit", (function()
    local saved = ns.db.travelBoats
    ns.db.travelBoats = { ["west>east"] = { leave = 3000000, ride = 150, loop = 540, seen = 1, at = 3000000 } }
    local out = Travel:NoteRide("west", "east", 3000000 + 3000, 3000000 + 3150)
    ns.db.travelBoats = saved
    return out and out.loop == 540
end)())
kept = Travel:NoteRide("east", "west", 3000000 + 600 * 7 + 300, 3000000 + 600 * 7 + 300 + 170)
check("a ride back fits too, half a loop on", kept and kept.loop == 600 and kept.leave == 3000000 + 600 * 7,
    kept and (tostring(kept.loop) .. " " .. tostring(kept.leave)))
check("ride times are averaged", kept and kept.ride == 157, kept and kept.ride)
local before = kept.loop
kept = Travel:NoteRide("west", "east", 3000000 + 600 * 9 + 250, 3000000 + 600 * 9 + 400)
check("a ride far off the loop keeps the loop", kept and kept.loop == before, kept and kept.loop)
check("and moves the time it left", kept and kept.leave == 3000000 + 600 * 9 + 250, kept and kept.leave)
check("a pair with no ride is not kept", Travel:NoteRide("east", "south", 1, 151) == nil)

-- 7. The search counts the wait. From the west dock to the goal: boat to
-- south (120 s + wait) or boat to east (150 s + wait) and a 470 s walk.
local here = At(0, 0, 0)
local side = "Alliance"
ns.db.travelBoats = {
    ["west>south"] = { leave = 4000000, ride = 120, loop = 1800, seen = 1, at = 4000000 },
    ["west>east"] = { leave = 4000000, ride = 150, loop = 600, seen = 1, at = 4000000 },
}
local legs = Travel:Search(here, goal, side, {}, nil, { now = 4000000 + 10 })
local function Kinds(list)
    local out = {}
    for _, leg in ipairs(list or {}) do out[#out + 1] = leg.kind .. ":" .. tostring(leg.to.dock or leg.to.key) end
    return table.concat(out, " ")
end
-- South's boat just left (wait 1790); east's leaves in 590: east wins.
check("the boat that comes soonest wins", legs and Kinds(legs):find("boat:east") ~= nil, Kinds(legs))
legs = Travel:Search(here, goal, side, {}, nil, { now = 4000000 + 1790 })
-- Now south's leaves in 10 s: south wins.
check("and the other when it comes sooner", legs and Kinds(legs):find("boat:south") ~= nil, Kinds(legs))
legs = Travel:Search(here, goal, side, {}, nil, {})
check("without a clock the flat cost stays", legs and Kinds(legs):find("boat:south") ~= nil, Kinds(legs))

-- 8. Another copy's newer timetable, and the arrow check.
local other = { Saved = function(_, key)
    if key == "travelBoats" then
        return { ["west>east"] = { leave = 5000000, ride = 140, loop = 700, seen = 3, at = 5000000 } }
    end
end }
_G.BlackthornesTravel.copies.Other = { version = 99, module = other }
local table1 = Travel:Timetable("west>east")
check("another copy's newer timetable is read", table1 and table1.loop == 700, table1 and table1.loop)
local line = Travel.RideCheck and Travel:RideCheck() or ""
check("the arrow check counts known rides", line == "  boat and zeppelin times known: 2 of 2", line)
_G.BlackthornesTravel.copies.Other = nil

-- 9. The dock ticker: one ticker, never a timer that sets itself again
-- (a test that runs every waiting timer would never end), looking each
-- beat near a dock and every few beats far from all of them.
local tickers, afters = 0, 0
C_Timer = { After = function() afters = afters + 1 end,
    NewTicker = function(_, fn) tickers = tickers + 1 return { fn = fn } end }
Travel.dockTicker = nil
Travel:OnEnable()
Travel:OnEnable()
check("one dock ticker", tickers == 1, tickers)
check("no timer that sets itself again", afters == 0, afters)
C_Timer = nil
local looks = 0
local realLook = Travel.LookAtDocks
local spot = At(0, 0, 0)
Travel.Host.Here = function() return spot end
Travel.LookAtDocks = function(self) looks = looks + 1 return realLook(self) end
Travel.nextDockLook = nil
for beat = 0, 9 do Travel:DockTick(5000 + beat * 2) end
check("near a dock, a look each beat", looks == 10, looks)
looks, spot = 0, At(0, 3000, 3000)
Travel.nextDockLook = nil
for beat = 0, 9 do Travel:DockTick(6000 + beat * 2) end
check("far from docks, a look every five beats", looks == 2, looks)
Travel.LookAtDocks = realLook

for _, key in ipairs(GLOBALS) do _G[key] = saved[key] end
_G.BlackthornesTravel = savedShared
if failures == 0 then
    print("  travelboats: all checks passed")
else
    print(("  travelboats: %d failed"):format(failures))
    error("travelboats failed")
end
