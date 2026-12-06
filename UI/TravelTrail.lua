-- Blackthornes -- UI/TravelTrail.lua
-- Trail on Minimap: (the owner said build it, 2026-12-01, guided travel
-- step 4, from the mockup): gold dots on the minimap show the walk ahead,
-- about 200 yards of it, while the arrow points somewhere you walk (a
-- place, a trip's next stop, your body). They fade as you pass them.
--
-- The dots lie still in the world: a line is laid from where you stand to
-- where the arrow aims, with a dot every GAP yards along it. They are laid
-- again only when the aim moves, you stray off the line or walk past its
-- end. Dots behind you fade out over BEHIND yards. Nothing shows on a
-- flight, in a dungeon, or when the arrow can't point.
--
-- Smooth play: a small driver looks ten times a second, and the dots are
-- placed again only when where you stand, which way the minimap faces or
-- its zoom changed. At most MAX small textures, made once.
--
-- Only one copy draws at a time: each addon has this file, and a copy draws
-- only while no other drew in the last moment (`_G.BlackthornesTravel.trail`).
-- `arrowTrail` (on unless switched off) is kept by Logic/Travel.lua.
--
-- The same file in every addon whose arrow takes trips (a fix to it belongs
-- in all of them); the addon's own parts come through Travel.Host.

local addonName, ns = ...

local TravelTrail = ns.NewModule("TravelTrail")

-- Yards of walk shown ahead, yards between dots, and how far behind you a
-- dot has faded away.
TravelTrail.AHEAD = 200
TravelTrail.GAP = 25
TravelTrail.BEHIND = 30
-- A dot nearer than this to you is under your own arrow: left out.
TravelTrail.UNDER = 6
-- The line is laid again when the aim moves this far, or you stray this
-- far off it.
TravelTrail.AIM_MOVED = 20
TravelTrail.OFF_LINE = 40
-- Seconds between looks, and how long another copy's drawing holds.
TravelTrail.STEP = 0.1
TravelTrail.HOLD = 0.5
-- Pixels: the dot and its dark ring.
TravelTrail.SIZE = 6
TravelTrail.RING = 8
TravelTrail.MAX = math.floor((TravelTrail.AHEAD + TravelTrail.BEHIND) / TravelTrail.GAP) + 2
-- Pale gold, as on the mockup.
TravelTrail.COLOR = { 0.95, 0.83, 0.53 }

local MEDIA = ([[Interface\AddOns\%s\Media\Arrow\]]):format(tostring(addonName))

-- How many yards from the centre to the edge of the minimap, by zoom level,
-- for a client without Minimap:GetViewRadius. The game's own figures.
local OUTDOOR_RADIUS = { [0] = 233.33, 200, 166.67, 133.33, 100, 66.67 }
local INDOOR_RADIUS = { [0] = 150, 120, 90, 60, 40, 25 }

local function Travel() return ns.Travel end
local function Host() return ns.Travel.Host end

local function Read(fn, ...)
    if type(fn) ~= "function" then return nil end
    local result = { pcall(fn, ...) }
    if not result[1] then return nil end
    return unpack(result, 2)
end

local function Number(value) return Travel().Number(value) end

local function Clock()
    return type(GetTime) == "function" and (Number(Read(GetTime)) or 0) or 0
end

local function Showing(frame)
    if type(frame) ~= "table" or not frame.IsShown then return false end
    local ok, shown = pcall(frame.IsShown, frame)
    return ok and shown == true
end

--------------------------------------------------------------------------------
-- The walk, worked out
--------------------------------------------------------------------------------

--- Where the arrow aims, { north, west }, or nil when it can't point on
--- this continent (a flight, a ride, a place far away).
function TravelTrail.Aim(state, here)
    if type(state) ~= "table" or type(here) ~= "table" or not (here.continent and here.north and here.west) then
        return nil
    end
    if state.mode ~= "point" then return nil end
    local trip = type(state.trip) == "table" and state.trip or nil
    if trip then
        if trip.onTaxi then return nil end
        if trip.continent == here.continent and type(trip.north) == "number" and type(trip.west) == "number" then
            return { north = trip.north, west = trip.west }
        end
        return nil
    end
    local yards, bearing = tonumber(state.yards), tonumber(state.bearing)
    if not (yards and bearing) then return nil end
    return { north = here.north + yards * math.cos(bearing), west = here.west + yards * math.sin(bearing) }
end

local function Gap(a, b)
    local north, west = a.north - b.north, a.west - b.west
    return math.sqrt(north * north + west * west)
end

--- The line the dots lie on: from `here` to `aim`. Nil when you are there.
function TravelTrail.Lay(here, aim)
    local length = Gap(aim, here)
    if length < TravelTrail.UNDER then return nil end
    return { north = here.north, west = here.west, aim = { north = aim.north, west = aim.west }, length = length,
        continent = here.continent }
end

--- How far along the line you are, and how far off it, in yards.
function TravelTrail.Along(line, here)
    local dn, dw = (line.aim.north - line.north) / line.length, (line.aim.west - line.west) / line.length
    local hn, hw = here.north - line.north, here.west - line.west
    return hn * dn + hw * dw, math.abs(hn * dw - hw * dn)
end

--- Is the line still good for where you stand and where the arrow aims?
function TravelTrail.Keeps(line, here, aim)
    if not line or line.continent ~= here.continent then return false end
    if Gap(line.aim, aim) > TravelTrail.AIM_MOVED then return false end
    local along, off = TravelTrail.Along(line, here)
    if off > TravelTrail.OFF_LINE then return false end
    return along <= line.length
end

--- The dots to show: { north, west, alpha }, nearest first. Dots ahead of
--- you to AHEAD yards and the end of the line; dots behind fade out.
function TravelTrail.Dots(line, here)
    local dots = {}
    if not line then return dots end
    local along = TravelTrail.Along(line, here)
    local dn, dw = (line.aim.north - line.north) / line.length, (line.aim.west - line.west) / line.length
    local gap = TravelTrail.GAP
    local first = math.max(1, math.ceil((along - TravelTrail.BEHIND) / gap))
    local last = math.floor(math.min(line.length, along + TravelTrail.AHEAD) / gap)
    for step = first, last do
        local at = step * gap
        local behind = along - at
        local alpha = behind > 0 and (1 - behind / TravelTrail.BEHIND) or 1
        local dot = { north = line.north + dn * at, west = line.west + dw * at, alpha = alpha }
        if alpha > 0 and Gap(dot, here) >= TravelTrail.UNDER then dots[#dots + 1] = dot end
    end
    return dots
end

--- Where a dot sits on the minimap, in pixels from its centre, or nil off
--- its edge. `facing` is set when the minimap turns with you.
function TravelTrail.Offset(dot, here, radius, facing, square, half)
    local east = here.west - dot.west
    local north = dot.north - here.north
    if facing then
        local c, s = math.cos(facing), math.sin(facing)
        east, north = east * c + north * s, north * c - east * s
    end
    local reach = radius * 0.94
    if square then
        if math.abs(east) > reach or math.abs(north) > reach then return nil end
    elseif east * east + north * north > reach * reach then
        return nil
    end
    return east / radius * half, north / radius * half
end

--------------------------------------------------------------------------------
-- Reading the minimap
--------------------------------------------------------------------------------

function TravelTrail.Radius()
    if not Minimap then return nil end
    if type(Minimap.GetViewRadius) == "function" then
        local radius = Number(Read(Minimap.GetViewRadius, Minimap))
        if radius and radius > 0 then return radius end
    end
    local zoom = type(Minimap.GetZoom) == "function" and Number(Read(Minimap.GetZoom, Minimap)) or 0
    local indoors = type(IsIndoors) == "function" and Read(IsIndoors) == true
    local radii = indoors and INDOOR_RADIUS or OUTDOOR_RADIUS
    return radii[zoom or 0] or radii[0]
end

local function Facing()
    if type(GetCVar) ~= "function" or Read(GetCVar, "rotateMinimap") ~= "1" then return nil end
    return type(GetPlayerFacing) == "function" and Number(Read(GetPlayerFacing)) or nil
end

local function Square()
    return type(GetMinimapShape) == "function" and Read(GetMinimapShape) == "SQUARE"
end

--------------------------------------------------------------------------------
-- Drawing
--------------------------------------------------------------------------------

function TravelTrail:Build()
    if self.holder or not Minimap or type(CreateFrame) ~= "function" then return self.holder end
    local holder = CreateFrame("Frame", nil, Minimap)
    holder:SetAllPoints(Minimap)
    local level = Number(Read(Minimap.GetFrameLevel, Minimap)) or 1
    holder:SetFrameLevel(level + 2)
    self.holder, self.pins = holder, {}
    local color = TravelTrail.COLOR
    for index = 1, TravelTrail.MAX do
        local ring = holder:CreateTexture(nil, "ARTWORK")
        ring:SetTexture(MEDIA .. "Dot")
        ring:SetSize(TravelTrail.RING, TravelTrail.RING)
        ring:SetVertexColor(0, 0, 0)
        local dot = holder:CreateTexture(nil, "OVERLAY")
        dot:SetTexture(MEDIA .. "Dot")
        dot:SetSize(TravelTrail.SIZE, TravelTrail.SIZE)
        dot:SetVertexColor(color[1], color[2], color[3])
        dot:SetPoint("CENTER", ring, "CENTER")
        ring:Hide()
        dot:Hide()
        self.pins[index] = { ring = ring, dot = dot }
    end
    return holder
end

function TravelTrail:Clear()
    self.line, self.drawnKey = nil, nil
    if not self.pins then return end
    for _, pin in ipairs(self.pins) do
        if pin.shown then
            pin.ring:Hide()
            pin.dot:Hide()
            pin.shown = false
        end
    end
end

--- Is another copy of this file drawing the trail now?
function TravelTrail.OtherDraws(clock)
    local shared = _G.BlackthornesTravel
    local trail = type(shared) == "table" and shared.trail or nil
    if type(trail) ~= "table" or trail.by == addonName then return false end
    local at = tonumber(trail.at) or 0
    return clock - at < TravelTrail.HOLD and clock >= at
end

local function Claim(clock)
    local shared = _G.BlackthornesTravel
    if type(shared) == "table" then shared.trail = { by = addonName, at = clock } end
end

--- What the arrow points at now, when this copy should draw: the state and
--- where you stand, else nil.
function TravelTrail:Wanted()
    local travel = Travel()
    if not travel or not travel.ShowsTrail() then return nil end
    local host = Host()
    local ui = host.Dial and host.Dial()
    local panel = host.Hang and host.Hang()
    if not (type(ui) == "table" and Showing(ui.frame)) and not Showing(panel) then return nil end
    if host.InInstance() then return nil end
    local state = host.State()
    if type(state) ~= "table" or state.mode ~= "point" then return nil end
    local here = host.Here()
    if type(here) ~= "table" or not here.continent then return nil end
    return state, here
end

--- One look: lay the line when needed and place the dots.
function TravelTrail:Step()
    local clock = Clock()
    local state, here = self:Wanted()
    local aim = state and TravelTrail.Aim(state, here)
    if not aim or TravelTrail.OtherDraws(clock) then
        if self.line or self.drawnKey then self:Clear() end
        return
    end
    Claim(clock)
    if not TravelTrail.Keeps(self.line, here, aim) then
        self.line = TravelTrail.Lay(here, aim)
        self.drawnKey = nil
    end
    if not self.line then
        self:Clear()
        return
    end

    local radius = TravelTrail.Radius()
    local size = Minimap and Number(Read(Minimap.GetWidth, Minimap))
    if not (radius and size) then return end
    local facing, square = Facing(), Square()
    local key = ("%.1f:%.1f:%.2f:%.1f:%s:%s"):format(here.north, here.west, facing or -1, radius,
        tostring(square), tostring(self.line))
    if key == self.drawnKey then return end
    self.drawnKey = key

    if not self:Build() then return end
    local used = 0
    for _, dot in ipairs(TravelTrail.Dots(self.line, here)) do
        local x, y = TravelTrail.Offset(dot, here, radius, facing, square, size / 2)
        if x and used < TravelTrail.MAX then
            used = used + 1
            local pin = self.pins[used]
            pin.ring:ClearAllPoints()
            pin.ring:SetPoint("CENTER", Minimap, "CENTER", x, y)
            pin.ring:SetAlpha(dot.alpha * 0.8)
            pin.dot:SetAlpha(dot.alpha)
            if not pin.shown then
                pin.ring:Show()
                pin.dot:Show()
                pin.shown = true
            end
        end
    end
    for index = used + 1, #self.pins do
        local pin = self.pins[index]
        if pin.shown then
            pin.ring:Hide()
            pin.dot:Hide()
            pin.shown = false
        end
    end
end

function TravelTrail:OnEnable()
    if type(CreateFrame) ~= "function" then return end
    local driver = CreateFrame("Frame")
    local since = 0
    driver:SetScript("OnUpdate", function(_, elapsed)
        since = since + (elapsed or 0)
        if since < TravelTrail.STEP then return end
        since = 0
        local ok, err = pcall(TravelTrail.Step, TravelTrail)
        if not ok and ns.Debug then ns.Debug("minimap trail:", tostring(err)) end
    end)
    self.driver = driver
end
