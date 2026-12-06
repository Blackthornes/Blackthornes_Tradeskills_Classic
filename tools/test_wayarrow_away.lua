-- Every arrow can be put away (the owner, 2026-11-29 and 11-30): the
-- Tradeskills arrow for Show the way, with TomTom, must go away for good when
-- the player takes our waypoint off TomTom or off TomTom's arrow, when
-- TomTom clears it at the place, and when a newer Blackthornes arrow takes
-- over once it has shown. Its close takes off the map marker laid with it.
-- Before, the pill came back in each case, so the arrow seemed impossible to
-- remove. The same fix as Butler's (its PRs 414, 416 and 417).

local failures = 0
local function check(label, ok)
    if not ok then
        failures = failures + 1
        print("  FAIL arrow away: " .. label)
    end
end

local clock = 100
_G.GetTime = function() return clock end

local ns = {}
ns.L = setmetatable({ Format = string.format }, { __index = function(_, key) return key end })
ns.NewModule = function(name) local m = {} ns[name] = m return m end
ns.Debug = function() end
ns.db, ns.charDb = {}, {}
assert(loadfile(lfs_cwd .. "/Logic/TomTom.lua"))("Blackthornes_TS", ns)
assert(loadfile(lfs_cwd .. "/Logic/WayArrow.lua"))("Blackthornes_TS", ns)
assert(loadfile(lfs_cwd .. "/UI/WayArrow.lua"))("Blackthornes_TS", ns)
local TomTom, Arrow, ArrowUI = ns.TomTom, ns.WayArrow, ns.WayArrowUI

-- The arrow's state, as Logic/WayArrow.lua works it out: set by each step.
local state
Arrow.State = function() return state end
local function Place(yards, trip)
    ns.charDb.wayArrowPlace = { name = "Alli", zone = "Wetlands", map = 1437, x = 0.25, y = 0.40 }
    state = { mode = "point", name = "Alli", yards = yards,
        target = { map = 1437, mx = 0.25, my = 0.40, zone = "Wetlands" }, trip = trip }
end

local shown = false
ArrowUI.frame = {
    Hide = function() shown = false end, Show = function() shown = true end,
    IsShown = function() return shown end,
}
ArrowUI.Build = function() end

-- A TomTom keeping its waypoints, as the real one's calls take them.
local points = {}
local listeners = {}
_G.TomTom = {
    AddWaypoint = function(self, map, x, y, opts)
        local uid = { map, x, y }
        points[uid] = opts
        if opts and opts.crazy and listeners.ArrowTargetChanged then
            listeners.ArrowTargetChanged("ArrowTargetChanged", uid)
        end
        return uid
    end,
    RemoveWaypoint = function(self, uid) points[uid] = nil end,
    IsValidWaypoint = function(self, uid) return points[uid] ~= nil end,
    RegisterCallback = function(owner, event, fn) listeners[event] = fn end,
}
local function Count()
    local count = 0
    for _ in pairs(points) do count = count + 1 end
    return count
end

-- The marker laid with the arrow (UI/SpotMarker.lua).
ns.SpotMarker = { Clear = function(self) self.current = nil end }

-- 1. TomTom shows the way: the pill hides.
Place(300)
ArrowUI:Draw(true)
check("TomTom gets one waypoint", Count() == 1 and not shown and Arrow.IsOn())
check("TomTom tells where its arrow points", TomTom.onArrow == true)

-- 2. The player takes it off TomTom far away: the arrow is put away, with
-- its map marker, and no new waypoint comes.
ns.SpotMarker.current = { arrow = Arrow }
points[TomTom.uid] = nil
ArrowUI:Draw(true)
check("removed from TomTom far away: the arrow is put away", not Arrow.IsOn())
check("and the pill does not come back", not shown)
check("and its map marker is taken off", ns.SpotMarker.current == nil)
state = { mode = "off" }
ArrowUI:Draw(true)
check("and no new waypoint is added", Count() == 0)
ns.SpotMarker.current = { arrow = {} }
Arrow:Clear()
check("a marker laid by something else stays", ns.SpotMarker.current ~= nil)
ns.SpotMarker.current = nil

-- 3. TomTom clears it on arrival: you're there, so the arrow is done, not
-- the pill popping up in its place.
Place(8)
ArrowUI:Draw(true)
points[TomTom.uid] = nil
ArrowUI:Draw(true)
check("removed by TomTom on arrival: the arrow is done", not Arrow.IsOn() and not shown)

-- 4. A stop on a trip cleared on arrival is not forgotten: the next step.
TomTom:Clear()
Place(8, { line = "Take the boat", point = { map = 1437, mx = 0.5, my = 0.5 } })
local taken = TomTom:Take(state)
points[TomTom.uid] = nil
local again, forgot = TomTom:Take(state)
check("a trip stop cleared on arrival is not forgotten", taken and not again and not forgot)
TomTom:Clear()
points = {}

-- 5. Cleared from TomTom's arrow but left on its list ("Clear waypoint from
-- crazy arrow"): put away too, or it came back at the next reload.
Place(300)
ArrowUI:Draw(true)
check("aimed again: TomTom has it", Count() == 1 and Arrow.IsOn())
listeners.ArrowTargetChanged("ArrowTargetChanged", { 1, 0.1, 0.1 })
ArrowUI:Draw(true)
check("another waypoint on TomTom's arrow leaves ours", Arrow.IsOn() and Count() == 1)
listeners.ArrowTargetChanged("ArrowTargetChanged", TomTom.uid)
listeners.ArrowTargetChanged("ArrowTargetChanged", nil)
ArrowUI:Draw(true)
check("cleared from TomTom's arrow: the arrow is put away", not Arrow.IsOn())
state = { mode = "off" }
ArrowUI:Draw(true)
check("and our waypoint leaves TomTom's list", Count() == 0)

-- 6. A newer Blackthornes arrow takes over once this one has shown: put
-- away for good, not brought back when that one goes.
local shared = _G.BlackthornesArrows
Place(300)
ArrowUI:Claim()
ArrowUI:Draw(true)
check("shown on TomTom", ArrowUI.shown == true and Count() == 1)
clock = clock + 5
shared.wants.Farmer, shared.claims.Farmer = true, clock
ArrowUI:Draw(true)
check("a newer arrow puts this one away for good", not Arrow.IsOn() and Count() == 0
    and shared.wants.Tradeskills == nil)
shared.wants.Farmer = nil
-- One that never showed yet (another arrow up at login) waits, then shows.
ArrowUI.shown = nil
shared.wants.Farmer, shared.claims.Farmer = true, clock + 100
Place(300)
ArrowUI:Draw(true)
check("one that never showed waits behind the other", Arrow.IsOn() and Count() == 0)
shared.wants.Farmer = nil
ArrowUI:Draw(true)
check("and shows once the other goes", Arrow.IsOn() and Count() == 1)

_G.TomTom = nil
if failures > 0 then error(string.format("%d arrow away check(s) failed", failures)) end
print("  all arrow away checks passed")
print("")
