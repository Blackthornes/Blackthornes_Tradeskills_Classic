-- The gold trip line on the world map (UI/TravelMap.lua, the same file in
-- all five addons).
--
-- What matters: a trip point turns into both numbers of its spot, so a leg
-- has a start and an end and its line can be drawn. Written as
-- `point and Spot(...)` it kept only x, and no line ever showed.

local GLOBALS = { "CreateVector2D", "C_Map" }
local saved = {}
for _, key in ipairs(GLOBALS) do saved[key] = _G[key] end

local failures = 0
local function check(name, good)
  if not good then failures = failures + 1 end
  print(("  %s  %s"):format(good and "ok  " or "FAIL", name))
end

local ns = {}
ns.NewModule = function(name) local m = {} ns[name] = m return m end
ns.Travel = { Number = function(value) return tonumber(value) end }
assert(loadfile(lfs_cwd .. "/UI/TravelMap.lua"))("Blackthornes_TS", ns)
local TravelMap = ns.TravelMap

_G.CreateVector2D = function(x, y)
  return { x = x, y = y, GetXY = function(self) return self.x, self.y end }
end
_G.C_Map = {
  GetMapPosFromWorldPos = function(continent, vector, mapID)
    return continent, CreateVector2D(vector.x / 1000, vector.y / 1000)
  end,
}

print("")
print("travel map")
local x, y = TravelMap.PointSpot(1414, { continent = 1, north = 400, west = 600 })
check("a point gives its x", x == 0.4)
check("a point gives its y too", y == 0.6)
check("no point gives nothing", TravelMap.PointSpot(1414, nil) == nil)
local fx, fy = TravelMap.PointSpot(1414, { continent = 1, north = 5000, west = 600 })
check("a point well off the map gives nothing", fx == nil and fy == nil)

for _, key in ipairs(GLOBALS) do _G[key] = saved[key] end
print("")
if failures > 0 then error(string.format("%d travel map check(s) failed", failures)) end
print("  all travel map checks passed")
print("")
