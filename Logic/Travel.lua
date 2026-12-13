-- Blackthornes -- Logic/Travel.lua
-- Trips for the arrows (the owner, 2026-10-21: "guide players outside of
-- current zones and across continents"). A place in another zone or on the
-- other continent gets a way there, step by step, and the arrow points at
-- the next stop instead of straight over mountains and sea.
--
-- The travel map:
--
--   * Flight masters and the flights between them, from the Forever client's
--     game tables (Data/Travel.lua, tools/make_travel.py). Only your side's,
--     and only flights this character knows: read at a flight master when
--     its map opens (TAXIMAP_OPENED), kept per character by GUID in
--     `travelFlights[guid] = { [node] = true }`. Never one it has not seen.
--   * Boats and zeppelins between docks (Data/Travel.lua), your side's.
--     The game has no timetables, so each ride's is learned from your own
--     rides, on any character, kept account wide in `travelBoats[ride]`;
--     once known a trip counts the real wait and the step says when it
--     leaves (see "Boat and zeppelin waits").
--   * Your Hearthstone, once the spot it lands on has been seen: kept,
--     account wide, by the inn's name in `travelHearth[bind]`.
--   * The Deeprun Tram between Stormwind and Ironforge, once both its doors
--     are placed: the tables place one, and where you come out of the tram
--     is kept, account wide, in `travelTram[end]`.
--   * Mage and Druid teleports this character knows and can cast now (Use
--     Teleports:, `arrowTeleports`, on unless switched off). Each lands at
--     its town's flight master until the spot it really lands on is seen,
--     kept account wide in `travelTeleports[spell]`. The game won't let an
--     addon cast for you, so the step names the spell.
--   * Walk Around Danger: (`arrowDanger`, on unless switched off): zones
--     far above your level and the other side's towns count as slower, so
--     walks go round them when there is a way (see "Walking around danger").
--   * Lead Me to My Body: (`arrowCorpse`): as a ghost the arrow points to
--     your body, then the trip comes back (see "The corpse run and the minimap
--     trail").
--   * Walking between any two stops on one continent. When the walk passes
--     through other zones (Data/TravelZones.lua), the arrow aims at the spot
--     you crossed that border before (`travelCrossings["From|To"]`, account
--     wide, learned as you walk), else at the nearest edge of the next zone,
--     "toward NAME". Never a made up spot.
--   * Paths you walked over zone lines (`travelPaths["From|To"]`, account
--     wide, and the best of them shipped in Data/TravelPaths.lua): a walk
--     near one follows it, through the tunnel or along the road, instead
--     of straight at the hills (see "Learned paths").
--
-- The quickest way is a shortest-path search over that map, cost in
-- seconds. The plan is worked out again only when it could have changed (a
-- new place, a zone change, a landing, a flight learned) or every REPLAN
-- seconds, never mid flight, never in a fight. The steps already behind you
-- are counted so "Step 2 of 3" holds as you go. A plan on the clock keeps
-- the way you are on unless the new one saves a tenth of the trip or 30
-- seconds (SWITCH_SHARE, SWITCH_SECONDS), so the arrow does not flip
-- between two ways that take about the same time; a zone change, a landing
-- or a new place plans fresh.
--
-- The same file goes in every Blackthornes addon (a fix to it belongs in
-- all of them). What is different in each addon comes through
-- `ns.TravelHost` (see Host below), so this file never names one. Each copy
-- signs up in `_G.BlackthornesTravel`, and what one copy has learned (the
-- flights you know, where you crossed, where your Hearthstone lands) the
-- others read too, so a flight learned with one addon loaded counts in all.
--
-- Saved in each addon's account save, never renamed: `arrowRoute`,
-- `arrowTeleports`, `arrowDanger`, `arrowCorpse` and `arrowTrail` (on unless
-- switched off), `travelFlights`,
-- `travelCrossings`, `travelHearth`, `travelTram`, `travelTeleports`,
-- `travelBoats`, `travelPaths`.
-- Nothing is shared with anyone.

local addonName, ns = ...
local L = ns.L or setmetatable({ Format = string.format }, { __index = function(_, key) return key end })

local Travel = ns.NewModule("Travel")

Travel.FILE_VERSION = 9

-- Rough speeds and waits, yards a second and seconds.
Travel.WALK_SPEED = 8
Travel.WALK_DETOUR = 1.25
Travel.FLIGHT_SPEED = 32
Travel.FLIGHT_DETOUR = 1.3
Travel.FLIGHT_WAIT = 20
Travel.RIDE_COST = { boat = 300, zeppelin = 240 }
-- Boat and zeppelin waits: you are at a dock within DOCK_YARDS of it; a
-- ride takes RIDE_SHORTEST to RIDE_LONGEST seconds; a dock unseen for
-- DOCK_AWAY seconds counts as reached afresh. Before a second ride fits
-- the loop, it is guessed as both rides plus DOCK_STOP at each end.
Travel.DOCK_YARDS = 120
Travel.RIDE_SHORTEST = 30
Travel.RIDE_LONGEST = 900
Travel.DOCK_AWAY = 30
Travel.DOCK_STOP = 60
-- How often docks are looked at: DOCK_LOOK seconds (the ticker's beat)
-- within DOCK_NEAR yards of one, else DOCK_FAR_LOOK. RIDE_KEEP rides are averaged; a later ride
-- fits the loop when only one count of loops, up to LOOP_MOST, comes
-- within LOOP_FIT of the guess (LOOP_FIRM once fitted).
Travel.DOCK_LOOK = 2
Travel.DOCK_FAR_LOOK = 10
Travel.DOCK_NEAR = 500
Travel.RIDE_KEEP = 10
Travel.LOOP_FIT = 0.25
Travel.LOOP_FIRM = 0.05
Travel.LOOP_MOST = 30
Travel.HEARTH_COST = 40
-- The tram: the walk down to the platform, the wait and the ride.
Travel.TRAM_COST = 150
-- A teleport: its cast and the loading screen.
Travel.TELEPORT_COST = 40
-- Coming out of the tram this long after getting on counts as its end.
Travel.TRAM_RIDE = 600

-- How near a stop counts as there, yards.
Travel.AT_STOP = 30

-- Seconds between plans while nothing happened.
Travel.REPLAN = 15

-- A plan on the clock takes a new way only when it saves this share of the
-- trip, or this many seconds.
Travel.SWITCH_SHARE = 0.1
Travel.SWITCH_SECONDS = 30

-- Hearthstone: the item and the spell it casts.
Travel.HEARTHSTONE = 6948
Travel.HEARTH_SPELL = 8690

-- Where a Hearthstone or teleport lands is the next zone change within
-- LAND_WAIT seconds of the cast, or of the end of the loading screen it
-- brought (a screen up to LOAD_LONGEST seconds after the cast). A
-- Hearthstone into the zone it was cast in brings no zone change, so a later
-- one is a walk, never where it landed (bug pass, 2026-12-10).
Travel.LAND_WAIT = 15
Travel.LOAD_LONGEST = 60

-- A crossing keeps the average of at most this many walks.
Travel.CROSSING_KEEP = 20
-- Walk Around Danger: a zone this many levels above you counts twice as
-- slow to walk through, DANGER_MOST times at DANGER_FULL levels above.
Travel.DANGER_LEVELS = 5
Travel.DANGER_FULL = 10
Travel.DANGER_MOST = 6
-- The other side's towns: how far round a flight master's town reaches, how
-- much slower walking inside one counts, and how far past its edge the
-- arrow aims (times its size).
Travel.TOWN_YARDS = 120
Travel.TOWN_COST = 6
Travel.PAST_TOWN = 1.3
-- Yards between two bordering zones when the client won't place them.
Travel.ZONE_HOP = 1000

-- The map type the client gives a continent.
local CONTINENT = 2

local DATA = ns.TRAVEL_DATA or { flights = {}, paths = {}, docks = {}, rides = {}, teleports = {} }
Travel.DATA = DATA
local ZONES = ns.TRAVEL_ZONES or { maps = {}, borders = {}, inside = {}, aliases = {} }
Travel.ZONES = ZONES

--------------------------------------------------------------------------------
-- Reading the client
--------------------------------------------------------------------------------

local function Read(fn, ...)
    if type(fn) ~= "function" then return nil end
    local result = { pcall(fn, ...) }
    if not result[1] then return nil end
    return unpack(result, 2)
end

--- Text the client gave, or nil for nil, numbers and secret values.
function Travel.Readable(value)
    local kind = type(value)
    if kind == "number" or kind == "boolean" or value == nil then return nil end
    local ok, text = pcall(function() local copy = value .. "" return copy ~= "" and copy or nil end)
    return ok and type(text) == "string" and text or nil
end

--- A number the client gave, or nil for anything else and secret values.
function Travel.Number(value)
    local kind = type(value)
    if kind == "string" or kind == "boolean" or value == nil then return nil end
    local ok, number = pcall(function() local copy = value + 0 return copy == copy and copy or nil end)
    return ok and type(number) == "number" and number or nil
end

local Readable, Number = Travel.Readable, Travel.Number

local function Clock()
    return type(GetTime) == "function" and (Read(GetTime) or 0) or 0
end

local function Map() return type(_G.C_Map) == "table" and _G.C_Map or nil end

--- A point on map `mapID` (0 to 1 each way) as the world sees it:
--- continent, north, west in yards, or nil when the client will not say.
function Travel.WorldPos(mapID, x, y)
    local map = Map()
    if not (map and mapID and x and y) then return nil end
    if type(map.GetWorldPosFromMapPos) ~= "function" or type(CreateVector2D) ~= "function" then return nil end
    local ok, continent, position = pcall(map.GetWorldPosFromMapPos, mapID, CreateVector2D(x, y))
    if not ok or type(position) ~= "table" then return nil end
    local read, north, west = pcall(position.GetXY, position)
    if not read then return nil end
    continent, north, west = Number(continent), Number(north), Number(west)
    if not (continent and north and west) then return nil end
    return continent, north, west
end

--- A world point as a spot on the map it lies on: { map, x, y }, or nil.
function Travel.MapPos(continent, north, west)
    local map = Map()
    if not (map and continent and north and west) then return nil end
    if type(map.GetMapPosFromWorldPos) ~= "function" or type(CreateVector2D) ~= "function" then return nil end
    local ok, mapID, position = pcall(map.GetMapPosFromWorldPos, continent, CreateVector2D(north, west))
    if not ok or type(position) ~= "table" then return nil end
    local read, x, y = pcall(position.GetXY, position)
    mapID = Number(mapID)
    if not (read and mapID) then return nil end
    x, y = Number(x), Number(y)
    if not (x and y) then return nil end
    return { map = mapID, x = x, y = y }
end

--- The continent map the map `mapID` sits on, or nil.
function Travel.ContinentOf(mapID)
    local map = Map()
    for _ = 1, 8 do
        local info = map and mapID and Read(map.GetMapInfo, mapID)
        if type(info) ~= "table" then return nil end
        local ok, kind, parent = pcall(function() return info.mapType, info.parentMapID end)
        if not ok then return nil end
        if Number(kind) == CONTINENT then return mapID end
        parent = Number(parent)
        if not parent or parent <= 0 then return nil end
        mapID = parent
    end
    return nil
end

--------------------------------------------------------------------------------
-- What each addon fills in
--------------------------------------------------------------------------------

-- `ns.TravelHost` may give any of these; what it leaves out is done here.
local Defaults = {}

--- The account save this addon keeps its travel keys in.
function Defaults.DB() return ns.db end

--- The character playing, by GUID, or nil while the client will not say.
function Defaults.Owner()
    return type(UnitGUID) == "function" and Readable(Read(UnitGUID, "player")) or nil
end

--- A zone by its English name: "Elwynn" (a flight master's), a capital and
--- the zone it sits in all become the zone itself.
function Defaults.ZoneOf(zone)
    if type(zone) ~= "string" then return nil end
    zone = ZONES.aliases[zone] or zone
    return ZONES.inside[zone] or zone
end

--- The zone's name as the client shows it, for the words on screen.
function Defaults.Show(zone)
    local mapID = type(zone) == "string" and ZONES.maps[zone]
    local map = Map()
    local info = mapID and map and Read(map.GetMapInfo, mapID)
    local name = type(info) == "table" and Readable(Read(function() return info.name end))
    return name or zone
end

--- The zone a map is, or sits in, by the zone list's map IDs.
local MAP_ZONES = {}
for zone, mapID in pairs(ZONES.maps) do MAP_ZONES[mapID] = zone end
Travel.MAP_ZONES = MAP_ZONES

function Travel.ZoneOfMap(mapID)
    local map = Map()
    for _ = 1, 6 do
        if not mapID then return nil end
        if MAP_ZONES[mapID] then return MAP_ZONES[mapID] end
        local info = map and Read(map.GetMapInfo, mapID)
        if type(info) ~= "table" then return nil end
        local parent = Number(Read(function() return info.parentMapID end))
        if not parent or parent <= 0 then return nil end
        mapID = parent
    end
    return nil
end

--- Where you stand: { map, x, y, continent, north, west, zone }, or nil.
function Defaults.Here()
    local map = Map()
    local mapID = map and Number(Read(map.GetBestMapForUnit, "player"))
    if not mapID then return nil end
    local position = Read(map.GetPlayerMapPosition, mapID, "player")
    if type(position) ~= "table" then return nil end
    local ok, x, y = pcall(position.GetXY, position)
    x, y = ok and Number(x), ok and Number(y)
    if not (x and y) or (x == 0 and y == 0) then return nil end
    local here = { map = mapID, x = x, y = y }
    here.continent, here.north, here.west = Travel.WorldPos(mapID, x, y)
    here.zone = Travel.ZoneOfMap(mapID)
    return here
end

--- Inside a dungeon, raid or battleground.
function Defaults.InInstance()
    return type(IsInInstance) == "function" and Read(IsInInstance) and true or false
end

--- What tells two places apart, for keeping a plan.
function Defaults.Key(target)
    return ("%s|%s|%s|%s|%s"):format(tostring(target.name), tostring(target.zone), tostring(target.map),
        tostring(target.x or target.mx), tostring(target.y or target.my))
end

--- The arrow should work out what it shows again.
function Defaults.Changed() end

--- The arrow should draw again soon.
function Defaults.Refresh() end

--- The arrow's state as last drawn, for the card and the map line.
function Defaults.State() return nil end

function Defaults.Print(text) if ns.Print then ns.Print(text) end end

local Host = setmetatable({}, {
    __index = function(_, key)
        local host = ns.TravelHost
        local fn = type(host) == "table" and host[key]
        return type(fn) == "function" and fn or Defaults[key]
    end,
})
Travel.Host = Host
Travel.Defaults = Defaults

--------------------------------------------------------------------------------
-- Every copy, for what the others learned
--------------------------------------------------------------------------------

local shared = _G.BlackthornesTravel
if type(shared) ~= "table" then
    shared = { copies = {} }
    _G.BlackthornesTravel = shared
end
shared.copies = type(shared.copies) == "table" and shared.copies or {}
shared.copies[addonName or "?"] = { version = Travel.FILE_VERSION, module = Travel }

--- Every copy's module, this one first.
function Travel.Copies()
    local list = { Travel }
    for _, copy in pairs(shared.copies) do
        if type(copy) == "table" and type(copy.module) == "table" and copy.module ~= Travel then
            list[#list + 1] = copy.module
        end
    end
    return list
end

--- A table one copy keeps, read safely: its own save's `key`.
function Travel:Saved(key)
    local ok, value = pcall(function()
        local db = self.Host.DB()
        return type(db) == "table" and db[key] or nil
    end)
    return ok and type(value) == "table" and value or nil
end

--------------------------------------------------------------------------------
-- Switches and what you have learned
--------------------------------------------------------------------------------

local function DB() return Host.DB() end

function Travel.IsOn()
    local db = DB()
    return type(db) == "table" and db.arrowRoute ~= false
end

function Travel:SetOn(on)
    local db = DB()
    if type(db) ~= "table" then return end
    db.arrowRoute = on and true or false
    if ns.SharedChoices then ns.SharedChoices:Changed("arrowRoute", db.arrowRoute) end
    self:Forget()
    Host.Changed()
end

--- Use Teleports: trips can start with a Mage or Druid teleport you know.
function Travel.UsesTeleports()
    local db = DB()
    return type(db) == "table" and db.arrowTeleports ~= false
end

function Travel:SetTeleports(on)
    local db = DB()
    if type(db) ~= "table" then return end
    db.arrowTeleports = on and true or false
    if ns.SharedChoices then ns.SharedChoices:Changed("arrowTeleports", db.arrowTeleports) end
    self:Forget()
    Host.Changed()
end

local function Store(key)
    local db = DB()
    if type(db[key]) ~= "table" then db[key] = {} end
    return db[key]
end

--- The flights this character knows, as this addon keeps them:
--- { [node] = true }, or nil while the client will not say who is playing.
function Travel:KnownFlights()
    local guid = Host.Owner()
    if not guid or type(DB()) ~= "table" then return nil end
    local all = Store("travelFlights")
    if type(all[guid]) ~= "table" then all[guid] = {} end
    return all[guid]
end

--- The flights this character knows, as any loaded addon kept them.
function Travel:AllFlights()
    local guid = Host.Owner()
    local known = {}
    if not guid then return known end
    for _, copy in ipairs(Travel.Copies()) do
        local all = copy.Saved and copy:Saved("travelFlights")
        local mine = all and all[guid]
        if type(mine) == "table" then
            for node, yes in pairs(mine) do
                if yes == true then known[node] = true end
            end
        end
    end
    return known
end

--- "A", "H", or nil while the client will not say.
function Travel.Side()
    if type(UnitFactionGroup) ~= "function" then return nil end
    local faction = Readable(Read(UnitFactionGroup, "player"))
    if faction == "Alliance" then return "A" end
    if faction == "Horde" then return "H" end
    return nil
end

local function SideAllows(rowSide, side)
    if rowSide == "AH" then return true end
    return side ~= nil and rowSide == side
end

--- Reads the flight master's map: the flights it shows as known.
function Travel:ReadFlightMap()
    local known = self:KnownFlights()
    if not known then return 0 end
    local added = 0

    local taxi = _G.C_TaxiMap
    local map = Map()
    local mapID = map and Number(Read(map.GetBestMapForUnit, "player"))
    local nodes = taxi and mapID and Read(taxi.GetAllTaxiNodes, mapID)
    if type(nodes) == "table" then
        for _, node in ipairs(nodes) do
            local ok, id, state = pcall(function() return node.nodeID, node.state end)
            id, state = ok and Number(id), ok and Number(state)
            -- Current (0) or reachable (1); unreachable (2) is not known.
            if id and DATA.flights[id] and (state == 0 or state == 1) and not known[id] then
                known[id], added = true, added + 1
            end
        end
    elseif type(NumTaxiNodes) == "function" then
        -- An older client: by name, English only.
        local byName = {}
        for id, row in pairs(DATA.flights) do byName[row[1]] = id end
        for index = 1, Number(Read(NumTaxiNodes)) or 0 do
            local kind = Readable(Read(TaxiNodeGetType, index))
            local id = byName[Readable(Read(TaxiNodeName, index)) or ""]
            if id and (kind == "CURRENT" or kind == "REACHABLE") and not known[id] then
                known[id], added = true, added + 1
            end
        end
    end
    if added > 0 then self:Forget() end
    return added
end

--- Keeps where you crossed from one zone into the next, on foot.
function Travel:NoteCrossing(from, to, here)
    if not (from and to and from ~= to and here and here.continent) then return end
    local near = false
    for _, zone in ipairs(ZONES.borders[from] or {}) do
        if zone == to then near = true end
    end
    if not near then return end

    local crossings = Store("travelCrossings")
    local key = from .. "|" .. to
    local kept = crossings[key]
    if type(kept) ~= "table" or kept[1] ~= here.continent then
        crossings[key] = { here.continent, math.floor(here.north + 0.5), math.floor(here.west + 0.5), 1 }
        return
    end
    local count = math.min((tonumber(kept[4]) or 1), Travel.CROSSING_KEEP)
    kept[2] = math.floor((kept[2] * count + here.north) / (count + 1) + 0.5)
    kept[3] = math.floor((kept[3] * count + here.west) / (count + 1) + 0.5)
    kept[4] = count + 1
end

--- The kept row `key` of the table `name`, this addon's first, else
--- another loaded addon's.
function Travel:Kept(name, key)
    for _, copy in ipairs(Travel.Copies()) do
        local all = copy.Saved and copy:Saved(name)
        if all and type(all[key]) == "table" then return all[key] end
    end
    return nil
end

--- The spot you crossed from `from` into `to` before: continent, north, west.
function Travel:Crossing(from, to)
    local kept = self:Kept("travelCrossings", from .. "|" .. to)
    if not kept then return nil end
    return tonumber(kept[1]), tonumber(kept[2]), tonumber(kept[3])
end

--- Where your Hearthstone takes you, when that spot has been seen and it is
--- ready: { continent, north, west, zone, name }, or nil.
function Travel:Hearth()
    local bind = type(GetBindLocation) == "function" and Readable(Read(GetBindLocation))
    local kept = bind and self:Kept("travelHearth", bind)
    if not kept then return nil end

    local count = Number(Read(_G.GetItemCount or (_G.C_Item and _G.C_Item.GetItemCount), Travel.HEARTHSTONE))
    if not count or count < 1 then return nil end
    local getCooldown = (_G.C_Container and _G.C_Container.GetItemCooldown) or _G.GetItemCooldown
    local start, duration = Read(getCooldown, Travel.HEARTHSTONE)
    start, duration = Number(start) or 0, Number(duration) or 0
    if start > 0 and duration > 2 and start + duration - Clock() > 1 then return nil end

    return { continent = kept[1], north = kept[2], west = kept[3], zone = kept[4], name = bind }
end

--- Whether this character knows `spell`, by the client, read safely.
local function Knows(spell)
    if type(IsPlayerSpell) == "function" and Read(IsPlayerSpell, spell) == true then return true end
    if type(IsSpellKnown) == "function" and Read(IsSpellKnown, spell) == true then return true end
    return false
end

--- Whether `spell` can be cast now: no missing rune, no cooldown running.
local function SpellReady(spell)
    local usable = (_G.C_Spell and _G.C_Spell.IsSpellUsable) or _G.IsUsableSpell
    if type(usable) == "function" and Read(usable, spell) == false then return false end
    local start, duration
    if _G.C_Spell and type(_G.C_Spell.GetSpellCooldown) == "function" then
        local info = Read(_G.C_Spell.GetSpellCooldown, spell)
        if type(info) == "table" then
            start = Number(Read(function() return info.startTime end))
            duration = Number(Read(function() return info.duration end))
        end
    elseif type(_G.GetSpellCooldown) == "function" then
        local a, b = Read(_G.GetSpellCooldown, spell)
        start, duration = Number(a), Number(b)
    end
    start, duration = start or 0, duration or 0
    if start > 0 and duration > 2 and start + duration - Clock() > 1 then return false end
    return true
end

--- A spell's name as the client shows it ("Teleport: Orgrimmar").
function Travel.SpellName(spell, town)
    local name
    if _G.C_Spell and type(_G.C_Spell.GetSpellName) == "function" then
        name = Readable(Read(_G.C_Spell.GetSpellName, spell))
    end
    if not name and type(_G.GetSpellInfo) == "function" then name = Readable(Read(_G.GetSpellInfo, spell)) end
    return name or ("Teleport: " .. tostring(town or "?"))
end

--- The teleports this character can cast now, side's own, each
--- { spell, name, continent, north, west, zone }; nil when there are none or
--- Use Teleports: is off.
function Travel:Teleports(side)
    if not Travel.UsesTeleports() then return nil end
    local list
    for spell, row in pairs(DATA.teleports or {}) do
        if type(row) == "table" and SideAllows(row[2], side) and Knows(spell) and SpellReady(spell) then
            local continent, north, west, zone = row[3], row[4], row[5], row[6]
            local kept = self:Kept("travelTeleports", spell)
            if kept then
                continent, north, west, zone = tonumber(kept[1]), tonumber(kept[2]), tonumber(kept[3]), kept[4] or zone
            end
            if continent and north and west then
                list = list or {}
                list[#list + 1] = { spell = spell, name = row[1], continent = continent, north = north, west = west,
                    zone = Defaults.ZoneOf(zone) }
            end
        end
    end
    if list then table.sort(list, function(a, b) return a.spell < b.spell end) end
    return list
end

--- The tram's ends when both are placed, each { key, name, zone,
--- continent, north, west }; nil while one is still to be seen.
function Travel:TramEnds()
    local tram = DATA.tram
    if type(tram) ~= "table" or type(tram.ends) ~= "table" then return nil end
    local ends = {}
    for _, row in ipairs(tram.ends) do
        local continent, north, west = row[4], row[5], row[6]
        local kept = self:Kept("travelTram", row[1])
        if kept then continent, north, west = tonumber(kept[1]), tonumber(kept[2]), tonumber(kept[3]) end
        if not (continent and north and west) then return nil end
        ends[#ends + 1] = { key = row[1], name = row[2], zone = Defaults.ZoneOf(row[3]),
            continent = continent, north = north, west = west }
    end
    return #ends >= 2 and ends or nil
end

--- Whether you are on the tram: its map, by your spot or the instance.
function Travel.OnTram(here)
    local map = type(DATA.tram) == "table" and DATA.tram.map
    if not map then return false end
    if here and here.continent == map then return true end
    if type(GetInstanceInfo) == "function" then
        local result = { Read(GetInstanceInfo) }
        if Number(result[8]) == map then return true end
    end
    return false
end

--- Keeps where you came out of the tram, as that end's door.
function Travel:NoteTramEnd(here)
    if not (here and here.continent and here.north and here.west) then return end
    if here.continent ~= 0 and here.continent ~= 1 then return end
    local zone = Defaults.ZoneOf(here.zone)
    for _, row in ipairs(type(DATA.tram) == "table" and DATA.tram.ends or {}) do
        if zone and Defaults.ZoneOf(row[3]) == zone then
            Store("travelTram")[row[1]] = { here.continent, math.floor(here.north + 0.5), math.floor(here.west + 0.5) }
            return row[1]
        end
    end
end

--------------------------------------------------------------------------------
-- The plan
--------------------------------------------------------------------------------

local function Distance(a, b)
    local north, west = a.north - b.north, a.west - b.west
    return math.sqrt(north * north + west * west)
end

--------------------------------------------------------------------------------
-- Boat and zeppelin waits
--------------------------------------------------------------------------------

-- The game has no timetables and no "on a boat" call, so a ride is told by
-- where you are: seen at one dock, then at the other end of its ride
-- RIDE_SHORTEST to RIDE_LONGEST seconds later, with no flight, Hearthstone
-- or teleport between. The last moment at the first dock is when the boat
-- left, the first at the other is when it came in. Each ride keeps, account
-- wide in `travelBoats["a>b"]` (a and b as Data/Travel.lua lists them):
-- `leave` (a time it left a, server seconds), `ride` (seconds on board),
-- `loop` (seconds until it leaves a again), `seen` (rides counted), `at`
-- (when last learned) and `fitted` (the loop came from two rides, not a
-- guess). Leaving b counts as leaving a half a loop later.
-- The newest kept by any loaded copy is used.

--- Seconds on the server's clock, the same for every character.
function Travel.Now()
    local now = Number(Read(_G.GetServerTime))
    if now then return now end
    return type(time) == "function" and time() or 0
end

--- The ride between docks `from` and `to`: its key, whether it goes the
--- way the tables list it, and its row; nil when no ride joins them.
function Travel.RideKey(from, to)
    for _, ride in ipairs(DATA.rides or {}) do
        if ride[1] == from and ride[2] == to then return ride[1] .. ">" .. ride[2], true, ride end
        if ride[2] == from and ride[1] == to then return ride[1] .. ">" .. ride[2], false, ride end
    end
    return nil
end

--- The newest timetable any copy keeps for ride `key`, or nil.
function Travel:Timetable(key)
    local best
    for _, copy in ipairs(Travel.Copies()) do
        local all = copy.Saved and copy:Saved("travelBoats")
        local kept = all and all[key]
        if type(kept) == "table" and tonumber(kept.leave) and tonumber(kept.ride) and (tonumber(kept.loop) or 0) > 0
            and (not best or (tonumber(kept.at) or 0) > (tonumber(best.at) or 0)) then
            best = kept
        end
    end
    return best
end

--- When the ride in `kept` next leaves at or after `at`: from a when
--- `forward`, else from b.
function Travel.NextLeave(kept, forward, at)
    local loop = tonumber(kept.loop)
    local base = tonumber(kept.leave) + (forward and 0 or loop / 2)
    return base + math.ceil((at - base) / loop) * loop
end

--- The wait at dock `from` for the ride to `to` for someone there at `at`
--- (server seconds), and the seconds on board; nil before its first ride.
function Travel:RideWait(from, to, at)
    local key, forward = Travel.RideKey(from, to)
    local kept = key and self:Timetable(key)
    if not kept then return nil end
    return Travel.NextLeave(kept, forward, at) - at, tonumber(kept.ride)
end

--- Keeps a ride from dock `from` to `to`: left at `leftAt`, came in at
--- `arrivedAt` (server seconds).
function Travel:NoteRide(from, to, leftAt, arrivedAt)
    local key, forward = Travel.RideKey(from, to)
    local ride = (arrivedAt or 0) - (leftAt or 0)
    if not key or ride < Travel.RIDE_SHORTEST or ride > Travel.RIDE_LONGEST then return nil end
    local db = DB()
    if type(db) ~= "table" then return nil end
    local boats = Store("travelBoats")
    local kept = self:Timetable(key)
    local seen = kept and math.min(tonumber(kept.seen) or 1, Travel.RIDE_KEEP) or 0
    local length = kept and (tonumber(kept.ride) * seen + ride) / (seen + 1) or ride
    local loop = kept and tonumber(kept.loop) or 2 * (length + Travel.DOCK_STOP)
    local leave = forward and leftAt or leftAt - loop / 2
    local fitted = kept and kept.fitted or nil
    if kept then
        -- Loops between the two times it left a: fit the loop to them when
        -- only one count of loops comes near what it was.
        local gap = leave - tonumber(kept.leave)
        local near = loop * (fitted and Travel.LOOP_FIRM or Travel.LOOP_FIT)
        local found, count = nil, 0
        for turns = 1, Travel.LOOP_MOST do
            if math.abs(gap / turns - loop) <= near then found, count = turns, count + 1 end
        end
        if count == 1 then
            loop, fitted = gap / found, true
            leave = forward and leftAt or leftAt - loop / 2
        end
    end
    boats[key] = { leave = math.floor(leave + 0.5), ride = math.floor(length + 0.5), loop = math.floor(loop + 0.5),
        seen = seen + 1, at = arrivedAt, fitted = fitted }
    return boats[key]
end

--- Looks at the docks near `here` at `now` (server seconds) and keeps a
--- ride when you came in at the other end of one. Returns the seconds
--- until docks are looked at again.
function Travel:WatchDocks(here, now)
    local seen = self.seenDocks or {}
    self.seenDocks = seen
    for key, at in pairs(seen) do
        if now - at > Travel.RIDE_LONGEST then seen[key] = nil end
    end
    if not (here and here.continent and here.north and here.west) then return Travel.DOCK_FAR_LOOK end
    local nearest
    for key, row in pairs(DATA.docks or {}) do
        if row[2] == here.continent then
            local yards = Distance(here, { north = row[3], west = row[4] })
            if not nearest or yards < nearest then nearest = yards end
            if yards <= Travel.DOCK_YARDS then
                if not seen[key] or now - seen[key] > Travel.DOCK_AWAY then
                    for _, ride in ipairs(DATA.rides or {}) do
                        local other = (ride[1] == key and ride[2]) or (ride[2] == key and ride[1]) or nil
                        local left = other and seen[other]
                        if left and now - left >= Travel.RIDE_SHORTEST then
                            self:NoteRide(other, key, left, now)
                            seen[other] = nil
                        end
                    end
                end
                seen[key] = now
            end
        end
    end
    return (nearest and nearest <= Travel.DOCK_NEAR) and Travel.DOCK_LOOK or Travel.DOCK_FAR_LOOK
end

--- One look at the docks, from the timer.
function Travel:LookAtDocks()
    local onTaxi = type(UnitOnTaxi) == "function" and Read(UnitOnTaxi, "player") == true
    if onTaxi or Travel.IsGhost() then
        self.seenDocks = nil
        return Travel.DOCK_FAR_LOOK
    end
    if Host.InInstance() then return Travel.DOCK_FAR_LOOK end
    return self:WatchDocks(Host.Here(), Travel.Now())
end

--- One tick of the dock ticker at `clock` (GetTime): looks at the docks
--- when the last look asked for it.
function Travel:DockTick(clock)
    -- Every beat: where you walk, for learned paths.
    pcall(Travel.WalkTick, self, clock)
    if self.nextDockLook and clock < self.nextDockLook then return end
    local ok, delay = pcall(Travel.LookAtDocks, self)
    self.nextDockLook = clock + ((ok and tonumber(delay)) or Travel.DOCK_FAR_LOOK) - 0.5
end

--- The step's small line for a boat or zeppelin leaving in `seconds`.
function Travel.LeavesLine(seconds)
    local minutes = math.max(1, math.floor((seconds or 0) / 60 + 0.5))
    if minutes == 1 then return L["Leaves in about 1 minute"] end
    return L.Format("Leaves in about %d minutes", minutes)
end

--- One line for the arrow check: the rides whose times are known.
function Travel:RideCheck()
    local count = 0
    for _, ride in ipairs(DATA.rides or {}) do
        if self:Timetable(ride[1] .. ">" .. ride[2]) then count = count + 1 end
    end
    return ("  boat and zeppelin times known: %d of %d"):format(count, #(DATA.rides or {}))
end

--------------------------------------------------------------------------------
-- Learned paths
--------------------------------------------------------------------------------

-- The arrow aims in a straight line, and between zones a straight line can
-- run into hills. So the way you walk over a zone line is kept: while you
-- walk (never flying, on the tram, as a ghost or in a dungeon), a spot every
-- PATH_GAP yards, up to PATH_BEFORE spots back; once you cross into a
-- bordering zone, PATH_AFTER spots more. A jump faster than PATH_JUMP yards
-- a second (a Hearthstone, a teleport) starts afresh. The walk is thinned to
-- the spots that turn it (PATH_SMOOTH yards) and kept, account wide, in
-- `travelPaths["From|To"]` when it is at least PATH_SHORTEST yards end to
-- end and no more than PATH_DETOUR times that long (a walk that wandered or
-- chased a mob is not a path). A straighter walk over the same line takes
-- the place of the one kept. Each row: `c` continent, `x` the first spot
-- past the line, `t` the tunnel's name when PATH_INDOORS spots were indoors,
-- `r` how much longer than straight it is, `w` walks counted, `a` when, and
-- `p` the spots as north, west, north, west.
-- At each release the best paths are folded into Data/TravelPaths.lua
-- (tools/make_travel_paths.py), so a path is known before you walk it.
-- A walk toward a zone line that has a path (either way along it) follows
-- it while the path is within PATH_FAR yards and going by it costs no more
-- than PATH_JOIN times the straight way: the arrow aims PATH_LEAD yards
-- ahead along it, and the step says "Through the tunnel at NAME" or "Along
-- the road to NAME". Just past a line, the end of the path that brought you
-- is followed too. Only one copy keeps paths (the newest file, the first
-- addon by name), so a walk is not kept five times; the others read it.

Travel.PATH_GAP = 20
Travel.PATH_BEFORE = 30
Travel.PATH_AFTER = 8
Travel.PATH_JUMP = 40
Travel.PATH_SMOOTH = 6
Travel.PATH_SHORTEST = 150
Travel.PATH_DETOUR = 1.6
Travel.PATH_INDOORS = 2
Travel.PATH_FAR = 300
Travel.PATH_JOIN = 1.5
Travel.PATH_LEAD = 40
Travel.PATH_LOOK = 5

local PATHS = ns.TRAVEL_PATHS or {}
Travel.PATHS = PATHS

--- Whether this copy is the one that keeps paths: the newest file, and of
--- those the first addon by name.
function Travel.KeepsPaths()
    local mine = addonName or "?"
    for name, copy in pairs(shared.copies) do
        if type(copy) == "table" and name ~= mine then
            local version = tonumber(copy.version) or 0
            if version > Travel.FILE_VERSION or (version == Travel.FILE_VERSION and tostring(name) < mine) then
                return false
            end
        end
    end
    return true
end

--- `points` ({ north, west, ... }) with only the spots that turn the walk
--- more than `slack` yards kept, the first and last always.
function Travel.Thin(points, slack)
    if #points <= 2 then return points end
    local keep = { [1] = true, [#points] = true }
    local function Mark(first, last)
        local a, b = points[first], points[last]
        local dn, dw = b.north - a.north, b.west - a.west
        local length = math.sqrt(dn * dn + dw * dw)
        local far, at = 0, nil
        for index = first + 1, last - 1 do
            local p = points[index]
            local off
            if length < 0.01 then
                off = Distance(p, a)
            else
                off = math.abs((p.north - a.north) * dw - (p.west - a.west) * dn) / length
            end
            if off > far then far, at = off, index end
        end
        if at and far > slack then
            keep[at] = true
            Mark(first, at)
            Mark(at, last)
        end
    end
    Mark(1, #points)
    local out = {}
    for index, p in ipairs(points) do
        if keep[index] then out[#out + 1] = p end
    end
    return out
end

local function Length(points, first, last)
    local yards = 0
    for index = (first or 1) + 1, last or #points do yards = yards + Distance(points[index - 1], points[index]) end
    return yards
end

--- Keeps the walk over a zone line in `walk` ({ from, to, continent,
--- points, cross }) when it is a good path. Returns the row kept, or nil.
function Travel:NotePath(walk)
    if not (walk and walk.from and walk.to and walk.continent and walk.points and walk.cross) then return nil end
    local points, cross = walk.points, walk.cross
    if cross < 2 or cross > #points then return nil end
    -- The line's spot stays a spot of its own, so thin each side alone.
    local before, after = {}, {}
    for index = 1, cross - 1 do before[#before + 1] = points[index] end
    for index = cross, #points do after[#after + 1] = points[index] end
    before, after = Travel.Thin(before, Travel.PATH_SMOOTH), Travel.Thin(after, Travel.PATH_SMOOTH)
    local thin = {}
    for _, p in ipairs(before) do thin[#thin + 1] = p end
    local crossAt = #thin + 1
    for _, p in ipairs(after) do thin[#thin + 1] = p end
    if #thin < 3 then return nil end

    local straight = Distance(thin[1], thin[#thin])
    if straight < Travel.PATH_SHORTEST then return nil end
    local ratio = Length(thin) / straight
    if ratio > Travel.PATH_DETOUR then return nil end

    local indoors, tunnel = 0, nil
    for _, p in ipairs(points) do
        if p.indoors then
            indoors = indoors + 1
            tunnel = tunnel or p.sub
        end
    end
    if indoors < Travel.PATH_INDOORS then tunnel = nil end

    local paths = Store("travelPaths")
    local key = walk.from .. "|" .. walk.to
    local kept = paths[key]
    local walks = (type(kept) == "table" and tonumber(kept.w) or 0) + 1
    if type(kept) == "table" and kept.c == walk.continent and (tonumber(kept.r) or 99) <= ratio then
        kept.w = walks
        kept.a = Travel.Now()
        return kept
    end
    local flat = {}
    for _, p in ipairs(thin) do
        flat[#flat + 1] = math.floor(p.north + 0.5)
        flat[#flat + 1] = math.floor(p.west + 0.5)
    end
    self.pathTries = nil
    paths[key] = { c = walk.continent, x = crossAt, t = tunnel, r = math.floor(ratio * 100 + 0.5) / 100, w = walks,
        a = Travel.Now(), p = flat }
    return paths[key]
end

--- One look at where you walk, at `clock` (GetTime), from the dock ticker.
function Travel:WalkTick(clock)
    local onTaxi = type(UnitOnTaxi) == "function" and Read(UnitOnTaxi, "player") == true
    local here = not onTaxi and not Travel.IsGhost() and not Host.InInstance() and Host.Here() or nil
    local zone = here and here.continent and here.north and here.west and Host.ZoneOf(here.zone)
    if not zone or Travel.OnTram(here) or not Travel.KeepsPaths() then
        self:EndWalk()
        return
    end
    local walk = self.walk
    local last = walk and walk.points[#walk.points]
    if last and (walk.continent ~= here.continent
        or Distance(last, here) > Travel.PATH_JUMP * math.max(1, clock - (walk.at or clock))) then
        self:EndWalk()
        walk, last = nil, nil
    end
    if not walk then
        walk = { continent = here.continent, zone = zone, points = {}, at = clock }
        self.walk = walk
    end
    walk.at = clock
    if last and Distance(last, here) < Travel.PATH_GAP and zone == walk.zone then return end

    local spot = { north = here.north, west = here.west }
    if type(IsIndoors) == "function" and Read(IsIndoors) == true then
        spot.indoors = true
        spot.sub = type(GetSubZoneText) == "function" and Readable(Read(GetSubZoneText)) or nil
    end
    local points = walk.points
    points[#points + 1] = spot
    local over = self.overLine
    if over then
        over.points[#over.points + 1] = spot
        if #over.points - over.cross + 1 >= Travel.PATH_AFTER then
            self.overLine = nil
            pcall(Travel.NotePath, self, over)
        end
    end
    if zone ~= walk.zone then
        if over then
            self.overLine = nil
            pcall(Travel.NotePath, self, over)
        end
        local near = false
        for _, other in ipairs(ZONES.borders[walk.zone] or {}) do
            if other == zone then near = true end
        end
        if near and #points >= 2 then
            local copy = {}
            for index, p in ipairs(points) do copy[index] = p end
            self.overLine = { from = walk.zone, to = zone, continent = walk.continent, points = copy, cross = #copy }
        end
        walk.zone = zone
        walk.points = { spot }
        return
    end
    while #points > Travel.PATH_BEFORE do table.remove(points, 1) end
end

--- The walk stops being one (a flight, a jump, a dungeon): what was walked
--- over a line is kept when it is enough.
function Travel:EndWalk()
    local over = self.overLine
    self.overLine, self.walk = nil, nil
    if over and #over.points > over.cross then pcall(Travel.NotePath, self, over) end
end

-- Paths read back, by the row they came from.
local readPaths = setmetatable({}, { __mode = "k" })

local function ReadPath(row, back)
    if type(row) ~= "table" or type(row.p) ~= "table" then return nil end
    local cache = readPaths[row]
    if cache and cache.flat == row.p and cache.count == #row.p then return back and cache.back or cache.ahead end
    local points = {}
    for index = 1, #row.p - 1, 2 do
        local north, west = tonumber(row.p[index]), tonumber(row.p[index + 1])
        if not (north and west) then return nil end
        points[#points + 1] = { north = north, west = west }
    end
    if #points < 2 then return nil end
    local cross = math.max(1, math.min(#points, tonumber(row.x) or 1))
    local ahead = { continent = tonumber(row.c), cross = cross, tunnel = Readable(row.t), points = points,
        ratio = tonumber(row.r) or 99 }
    local reversed = {}
    for index = #points, 1, -1 do reversed[#reversed + 1] = points[index] end
    -- Walked the other way, the first spot past the line is the one before it.
    local behind = { continent = ahead.continent, cross = #points - cross + 2, tunnel = ahead.tunnel,
        points = reversed, ratio = ahead.ratio }
    behind.cross = math.min(#points, behind.cross)
    readPaths[row] = { flat = row.p, count = #row.p, ahead = ahead, back = behind }
    return back and behind or ahead
end

--- The path from zone `from` into zone `to`: walked that way, else the
--- other way round; the straightest of what you have kept (any copy) and
--- what shipped. { continent, cross, tunnel, points, ratio, to }, or nil.
function Travel:Path(from, to)
    if not (from and to) then return nil end
    local best
    for _, pair in ipairs({ { from .. "|" .. to, false }, { to .. "|" .. from, true } }) do
        local rows = { self:Kept("travelPaths", pair[1]), PATHS[pair[1]] }
        for _, row in pairs(rows) do
            local path = ReadPath(row, pair[2])
            if path and (not best or path.ratio < best.ratio) then best = path end
        end
        if best then break end
    end
    if best then best.to = to end
    return best
end

--- The paths worth trying walking from `from` into `nextZone`, looked up
--- again only when the zones change or every PATH_LOOK seconds.
function Travel:PathTries(from, nextZone)
    local key, clock = from .. "|" .. (nextZone or ""), Clock()
    local cache = self.pathTries
    if cache and cache.key == key and clock >= cache.at and clock - cache.at < Travel.PATH_LOOK then
        return cache.tries
    end
    local tries = {}
    if nextZone then tries[#tries + 1] = { path = self:Path(from, nextZone) } end
    -- Just past a line: the end of the path that brought you here.
    for _, zone in ipairs(ZONES.borders[from] or {}) do
        if zone ~= nextZone then tries[#tries + 1] = { path = self:Path(zone, from), past = true } end
    end
    self.pathTries = { key = key, at = clock, tries = tries }
    return tries
end

--- Where to aim to follow a learned path toward `goal` from `here`, walking
--- from zone `from` into `nextZone` (nil just past a line, in the zone you
--- walk to). Returns continent, north, west and { tunnel, to }, or nil when
--- no path is near and on the way.
function Travel:FollowPath(here, goal, from, nextZone)
    if not (here and goal and from) then return nil end
    local tries = self:PathTries(from, nextZone)
    local direct = Distance(here, goal)
    local best
    for _, try in ipairs(tries) do
        local path = try.path
        if path and path.continent == here.continent then
            local points = path.points
            local nearest, yards
            for index, p in ipairs(points) do
                local gap = Distance(here, p)
                if not yards or gap < yards then nearest, yards = index, gap end
            end
            local usable = yards <= Travel.PATH_FAR and nearest < #points and (not try.past or nearest >= path.cross)
            if usable then
                local via = yards + Length(points, nearest, #points) + Distance(points[#points], goal)
                if via <= direct * Travel.PATH_JOIN + 1 and (not best or via < best.via) then
                    best = { path = path, nearest = nearest, via = via }
                end
            end
        end
    end
    if not best then return nil end
    local points = best.path.points
    local aim = points[#points]
    for index = best.nearest, #points do
        if Distance(here, points[index]) >= Travel.PATH_LEAD then
            aim = points[index]
            break
        end
    end
    return here.continent, aim.north, aim.west, { tunnel = best.path.tunnel, to = best.path.to }
end

--- The step's small line for a path: "Through the tunnel at NAME" or
--- "Along the road to NAME".
function Travel.WayLine(way)
    if type(way) ~= "table" then return nil end
    if way.tunnel then return L.Format("Through the tunnel at %s", way.tunnel) end
    if way.to then return L.Format("Along the road to %s", Host.Show(way.to)) end
    return nil
end

--- One line for the arrow check: how many paths are known.
function Travel:PathCheck()
    local mine, shipped = 0, 0
    for _, copy in ipairs(Travel.Copies()) do
        local all = copy.Saved and copy:Saved("travelPaths")
        for _ in pairs(all or {}) do mine = mine + 1 end
    end
    for _ in pairs(PATHS) do shipped = shipped + 1 end
    return ("  walking paths known: %d kept, %d shipped"):format(mine, shipped)
end

--------------------------------------------------------------------------------
-- Walking around danger
--------------------------------------------------------------------------------

-- Walk Around Danger: (`arrowDanger`, on unless switched off). A zone whose
-- low level is DANGER_LEVELS or more above yours counts as slower to walk
-- through, twice at DANGER_LEVELS above and DANGER_MOST times at
-- DANGER_FULL above, so a walk goes round it through the zones beside it
-- when there is a way, and a flight or boat wins when there is not. The
-- zone you start in and the zone you walk to never count. The other side's
-- towns (its flight masters, TOWN_YARDS round, and its capitals, their map
-- round) count TOWN_COST times for the part of a walk inside them, and the
-- arrow aims past their edge. Zone levels come from Data/TravelZones.lua.
-- Worked out once per level and side, a zone at a time, never on a timer.

--- Whether walks go around danger.
function Travel.AvoidsDanger()
    local db = DB()
    return type(db) == "table" and db.arrowDanger ~= false
end

function Travel:SetDanger(on)
    local db = DB()
    if type(db) ~= "table" then return end
    db.arrowDanger = on and true or false
    if ns.SharedChoices then ns.SharedChoices:Changed("arrowDanger", db.arrowDanger) end
    self.dangerNow = nil
    self:Forget()
    Host.Changed()
end

--------------------------------------------------------------------------------
-- The corpse run and the minimap trail
--------------------------------------------------------------------------------

-- Lead Me to My Body: (`arrowCorpse`, on unless switched off). As a ghost,
-- the arrow points to your body ("Your body" and how far) wherever it was
-- aimed, and once you are alive again the trip comes back by itself. The
-- body's spot is read from the client in a pcall
-- (C_DeathInfo.GetCorpseMapPosition, else the older GetCorpseMapPosition),
-- on the continent's map, then the map you stand on; when the client won't
-- say, the arrow carries on as before. Trail on Minimap: (`arrowTrail`, on
-- unless switched off) is drawn by UI/TravelTrail.lua.

function Travel.LeadsToBody()
    local db = DB()
    return type(db) == "table" and db.arrowCorpse ~= false
end

function Travel:SetCorpse(on)
    local db = DB()
    if type(db) ~= "table" then return end
    db.arrowCorpse = on and true or false
    if ns.SharedChoices then ns.SharedChoices:Changed("arrowCorpse", db.arrowCorpse) end
    Host.Changed()
end

function Travel.ShowsTrail()
    local db = DB()
    return type(db) == "table" and db.arrowTrail ~= false
end

function Travel:SetTrail(on)
    local db = DB()
    if type(db) ~= "table" then return end
    db.arrowTrail = on and true or false
    if ns.SharedChoices then ns.SharedChoices:Changed("arrowTrail", db.arrowTrail) end
    Host.Changed()
end

--- A ghost after releasing: true only when the client says so.
function Travel.IsGhost()
    if type(UnitIsGhost) ~= "function" then return false end
    return Read(UnitIsGhost, "player") == true
end

--- The body's spot on map `mapID` as x, y (0 to 1), or nil.
function Travel.CorpseOnMap(mapID)
    if not mapID then return nil end
    local position
    local death = type(_G.C_DeathInfo) == "table" and _G.C_DeathInfo or nil
    if death and type(death.GetCorpseMapPosition) == "function" then
        position = Read(death.GetCorpseMapPosition, mapID)
    end
    local x, y
    if type(position) == "table" and type(position.GetXY) == "function" then
        local ok, px, py = pcall(position.GetXY, position)
        if ok then x, y = Number(px), Number(py) end
    elseif type(GetCorpseMapPosition) == "function" then
        x, y = Read(GetCorpseMapPosition)
        x, y = Number(x), Number(y)
    end
    if not (x and y) or (x == 0 and y == 0) then return nil end
    if x < 0 or x > 1 or y < 0 or y > 1 then return nil end
    return x, y
end

--- Where your body lies in the world, { continent, north, west }, or nil
--- when you are not a ghost or the client won't say.
function Travel.Corpse(here)
    if not (here and here.continent) or not Travel.IsGhost() then return nil end
    local maps = {}
    local continentMap = Travel.ContinentOf(here.map)
    if continentMap then maps[#maps + 1] = continentMap end
    if here.map and here.map ~= continentMap then maps[#maps + 1] = here.map end
    for _, mapID in ipairs(maps) do
        local x, y = Travel.CorpseOnMap(mapID)
        if x then
            local continent, north, west = Travel.WorldPos(mapID, x, y)
            if continent and north and west then
                return { continent = continent, north = north, west = west }
            end
        end
    end
    return nil
end

--- The arrow's trip while you run back to your body, or nil.
function Travel:CorpseRun(here)
    if not Travel.LeadsToBody() then return nil end
    local body = Travel.Corpse(here)
    if not body or body.continent ~= here.continent then return nil end
    -- Alive again, the trip is worked out fresh.
    self.due = true
    return { corpse = true, index = 1, count = 1, line = L["Your body"], small = "",
        continent = body.continent, north = body.north, west = body.west, atStop = true, step = { kind = "walk" } }
end

--- One line for the arrow check: can the client give the body's spot.
function Travel.CorpseCheck(here)
    local death = type(_G.C_DeathInfo) == "table" and type(_G.C_DeathInfo.GetCorpseMapPosition) == "function"
    local old = type(GetCorpseMapPosition) == "function"
    local can = (death and "C_DeathInfo.GetCorpseMapPosition") or (old and "GetCorpseMapPosition") or nil
    local line = "  body's spot: " .. (can and ("yes (" .. can .. ")") or "no")
    if can and Travel.IsGhost() then
        local body = Travel.Corpse(here)
        line = line .. (body and (", body at %.0f, %.0f"):format(body.north, body.west) or ", not given now")
    end
    return line
end

--- The character's level, or nil while the client will not say.
function Travel.PlayerLevel()
    if type(UnitLevel) ~= "function" then return nil end
    local level = Number(Read(UnitLevel, "player"))
    return level and level > 0 and level or nil
end

--- How much slower walking through `zone` counts at `level`: 1 for a zone
--- in reach or one with no level range.
function Travel.ZoneFactor(zone, level)
    local range = ZONES.levels and ZONES.levels[zone]
    local low = type(range) == "table" and tonumber(range[1])
    if not (low and level) then return 1 end
    local above = low - level
    if above < Travel.DANGER_LEVELS then return 1 end
    local share = math.min(1, (above - Travel.DANGER_LEVELS) / (Travel.DANGER_FULL - Travel.DANGER_LEVELS))
    return 2 + share * (Travel.DANGER_MOST - 2)
end

local middles = {}

--- The middle of a zone's map as { continent, north, west }, or nil.
function Travel.ZoneMiddle(zone)
    local known = middles[zone]
    if known then return known end
    local mapID = ZONES.maps[zone]
    local continent, north, west = Travel.WorldPos(mapID, 0.5, 0.5)
    if not continent then return nil end
    known = { continent = continent, north = north, west = west }
    middles[zone] = known
    return known
end

--- The other side's capitals as towns: { name, continent, north, west,
--- yards }, round as far as the nearer edge of their map. Nil for one the
--- client won't place yet.
local function CityTown(city)
    local mapID = ZONES.maps[city]
    local c1, n1, w1 = Travel.WorldPos(mapID, 0, 0)
    local c2, n2, w2 = Travel.WorldPos(mapID, 1, 1)
    if not (c1 and c1 == c2) then return nil end
    return { name = Host.Show(city), continent = c1, north = (n1 + n2) / 2, west = (w1 + w2) / 2,
        yards = math.min(math.abs(n1 - n2), math.abs(w1 - w2)) / 2, city = city }
end

--- What walks go around now: { level, side, towns, ... } with room to keep
--- the routes worked out; nil when Walk Around Danger: is off.
function Travel:Danger()
    if not Travel.AvoidsDanger() then return nil end
    local level, side = Travel.PlayerLevel(), Travel.Side()
    local key = tostring(level) .. "|" .. tostring(side)
    local now = self.dangerNow
    if now and now.key == key and not (now.partial and Clock() - now.at >= Travel.REPLAN) then return now end

    local enemy = (side == "A" and "H") or (side == "H" and "A") or nil
    local towns, partial = {}, false
    if enemy then
        for city, owner in pairs(ZONES.sides or {}) do
            if owner == enemy then
                local town = CityTown(city)
                if town then towns[#towns + 1] = town else partial = true end
            end
        end
        local cities = #towns
        for _, row in pairs(DATA.flights or {}) do
            if row[2] == enemy then
                local town = { name = Travel.ShortName(row[1]), continent = row[3], north = row[4], west = row[5],
                    yards = Travel.TOWN_YARDS }
                local inCity = false
                for index = 1, cities do
                    local city = towns[index]
                    if city.continent == town.continent and Distance(city, town) <= city.yards then inCity = true end
                end
                if not inCity then towns[#towns + 1] = town end
            end
        end
    end
    now = { key = key, level = level, side = side, towns = towns, partial = partial, at = Clock(),
        factors = {}, hops = {}, spread = {}, walks = {}, legs = {} }
    self.dangerNow = now
    return now
end

local function Factor(danger, zone, from)
    if zone == from then return 1 end
    local known = danger.factors[zone]
    if not known then
        known = Travel.ZoneFactor(zone, danger.level)
        danger.factors[zone] = known
    end
    return known
end

-- How far apart two bordering zones are: their middles, or ZONE_HOP when
-- the client won't place them.
local function Hop(danger, a, b)
    local row = danger.hops[a]
    if not row then row = {} danger.hops[a] = row end
    local known = row[b]
    if known then return known end
    local one, two = Travel.ZoneMiddle(a), Travel.ZoneMiddle(b)
    known = (one and two and one.continent == two.continent) and math.max(1, Distance(one, two)) or Travel.ZONE_HOP
    row[b] = known
    return known
end

-- The cheapest ways from zone `from` to every zone, by the borders.
local function Spread(danger, from, safe)
    local borders = ZONES.borders
    local cost, back, done = { [from] = 0 }, {}, {}
    while true do
        local current, best
        for zone, value in pairs(cost) do
            if not done[zone] and (not best or value < best) then current, best = zone, value end
        end
        if not current then break end
        done[current] = true
        for _, near in ipairs(borders[current] or {}) do
            local step = Hop(danger, current, near)
            if safe then step = step * (Factor(danger, current, from) + Factor(danger, near, from)) / 2 end
            local total = best + step
            if not done[near] and (cost[near] == nil or total < cost[near]) then
                cost[near], back[near] = total, current
            end
        end
    end
    return cost, back
end

local function Back(back, last, first)
    local path, zone = {}, last
    while zone do
        table.insert(path, 1, zone)
        if zone == first then break end
        zone = back[zone]
    end
    return path
end

--- A walk from zone `from` to zone `to` with danger in mind: { ratio,
--- path, around }. `ratio` is how much longer it counts than the plain
--- way (1 or more), `path` the zones it goes through, `around` the zone it
--- goes round, if any. Nil for one zone, or zones the borders don't join.
function Travel.ZoneWalk(danger, from, to)
    local borders = ZONES.borders
    if not (danger and from and to) or from == to or not (borders[from] and borders[to]) then return nil end
    local row = danger.walks[from]
    if not row then row = {} danger.walks[from] = row end
    if row[to] ~= nil then return row[to] or nil end

    local spread = danger.spread[from]
    if not spread then
        local plain, plainBack = Spread(danger, from, false)
        local safe, safeBack = Spread(danger, from, true)
        spread = { plain = plain, plainBack = plainBack, safe = safe, safeBack = safeBack }
        danger.spread[from] = spread
    end
    if not spread.plain[to] or spread.plain[to] <= 0 then
        row[to] = false
        return nil
    end
    -- The zone you walk to never counts, so the last step in is costed
    -- here rather than taken from the spread.
    local best, last
    for _, near in ipairs(borders[to]) do
        local before = spread.safe[near]
        if before then
            local total = before + Hop(danger, near, to) * (Factor(danger, near, from) + 1) / 2
            if not best or total < best then best, last = total, near end
        end
    end
    if not best then
        row[to] = false
        return nil
    end
    local path = Back(spread.safeBack, last, from)
    path[#path + 1] = to
    local plainPath = Back(spread.plainBack, to, from)
    local on = {}
    for _, zone in ipairs(path) do on[zone] = true end
    local around
    -- Only a way that is really longer goes round anything: two ways the
    -- same length are just two ways.
    local longer = best > spread.plain[to] * 1.001
    for index = 2, longer and #plainPath - 1 or 0 do
        local zone = plainPath[index]
        if not on[zone] and Factor(danger, zone, from) > 1 then around = zone break end
    end
    local walk = { ratio = math.max(1, best / spread.plain[to]), path = path, around = around }
    row[to] = walk
    return walk
end

--- How far of the straight walk from `a` to `b` lies inside `town`.
local function Inside(a, b, town)
    local dn, dw = b.north - a.north, b.west - a.west
    local length2 = dn * dn + dw * dw
    if length2 <= 0 then return 0 end
    local fn, fw = a.north - town.north, a.west - town.west
    local half = (fn * dn + fw * dw) / length2
    local rest = (fn * fn + fw * fw - town.yards * town.yards) / length2
    local spread = half * half - rest
    if spread <= 0 then return 0 end
    local root = math.sqrt(spread)
    local enter, leave = math.max(0, -half - root), math.min(1, -half + root)
    if leave <= enter then return 0 end
    return (leave - enter) * math.sqrt(length2)
end

--- The other side's towns a straight walk from `a` to `b` passes through,
--- leaving out one you start or end in: the town and the yards inside it,
--- for the first one, and the yards inside them all.
function Travel.TownsOnWalk(danger, a, b)
    if not (danger and a and b) then return nil, 0 end
    local first, firstYards, yards = nil, 0, 0
    local lowN, highN = math.min(a.north, b.north), math.max(a.north, b.north)
    local lowW, highW = math.min(a.west, b.west), math.max(a.west, b.west)
    for _, town in ipairs(danger.towns) do
        local reach = town.yards
        -- Most towns are nowhere near the walk: a quick look at its box first.
        if town.continent == a.continent and town.north + reach > lowN and town.north - reach < highN
            and town.west + reach > lowW and town.west - reach < highW
            and Distance(a, town) > reach and Distance(b, town) > reach then
            local inside = Inside(a, b, town)
            if inside > 0 then
                yards = yards + inside
                if not first then first, firstYards = town, inside end
            end
        end
    end
    return first, yards, firstYards
end

--- Where to aim to pass the first of the other side's towns on the way
--- from `here` to `aim`: a spot past its edge on the side nearer the
--- straight line, and the town; nil when the way is clear.
function Travel.PastTown(danger, here, aim)
    local town = Travel.TownsOnWalk(danger, here, aim)
    if not town then return nil end
    local dn, dw = aim.north - here.north, aim.west - here.west
    local length2 = dn * dn + dw * dw
    local along = ((town.north - here.north) * dn + (town.west - here.west) * dw) / length2
    local nearN, nearW = here.north + dn * along, here.west + dw * along
    local offN, offW = nearN - town.north, nearW - town.west
    local off = math.sqrt(offN * offN + offW * offW)
    if off < 1 then
        -- Straight through the middle: go round on the left.
        local length = math.sqrt(length2)
        offN, offW, off = dw / length, -dn / length, 1
    end
    local reach = town.yards * Travel.PAST_TOWN
    return { continent = town.continent, north = town.north + offN / off * reach,
        west = town.west + offW / off * reach }, town
end

local function WalkCost(a, b, danger)
    local cost = Distance(a, b) * Travel.WALK_DETOUR / Travel.WALK_SPEED
    if not danger then return cost end
    -- Walks between flight masters and docks stay the same while your level
    -- does, so they are kept; ones from where you stand are not.
    local plain = (a.kind == "flight" or a.kind == "dock") and (b.kind == "flight" or b.kind == "dock")
    local row = plain and danger.legs[a.key]
    if row and row[b.key] then return row[b.key] end
    local zoneA, zoneB = a.zone and Host.ZoneOf(a.zone), b.zone and Host.ZoneOf(b.zone)
    local walk = Travel.ZoneWalk(danger, zoneA, zoneB)
    if walk then cost = cost * walk.ratio end
    local _, yards = Travel.TownsOnWalk(danger, a, b)
    if yards > 0 then
        cost = cost + yards * (Travel.TOWN_COST - 1) * Travel.WALK_DETOUR / Travel.WALK_SPEED
    end
    if plain then
        if not row then row = {} danger.legs[a.key] = row end
        row[b.key] = cost
    end
    return cost
end

--- A flight master's name as players say it: "Stormwind", not
--- "Stormwind, Elwynn".
function Travel.ShortName(name)
    return (type(name) == "string" and name:match("^([^,]+)")) or name
end

--- The stops this character can use: flight masters it knows, docks of its
--- side. Each { key, kind, name, continent, north, west, zone, node, dock }.
function Travel:Stops(side, known)
    local stops = {}
    for id, row in pairs(DATA.flights or {}) do
        if known and known[id] and SideAllows(row[2], side) then
            stops["f" .. id] = {
                key = "f" .. id, kind = "flight", node = id, name = Travel.ShortName(row[1]),
                continent = row[3], north = row[4], west = row[5], zone = Defaults.ZoneOf(row[6]),
            }
        end
    end
    for key, row in pairs(DATA.docks or {}) do
        stops["d" .. key] = {
            key = "d" .. key, kind = "dock", dock = key, name = row[1],
            continent = row[2], north = row[3], west = row[4], zone = Defaults.ZoneOf(row[5]),
        }
    end
    return stops
end

--- The rides between stops: { [from] = { { to, kind, cost }, ... } }.
function Travel:Rides(stops, side)
    local rides = {}
    local function Add(from, to, kind, cost)
        if not (stops[from] and stops[to]) then return end
        rides[from] = rides[from] or {}
        table.insert(rides[from], { to = to, kind = kind, cost = cost, dock = stops[from].dock, dockTo = stops[to].dock })
    end

    local paths = DATA.paths or {}
    local lengths = DATA.lengths or {}
    for index = 1, #paths - 1, 2 do
        local from, to = "f" .. paths[index], "f" .. paths[index + 1]
        if stops[from] and stops[to] then
            -- How far the flight really goes, from the tables; a guess from
            -- the straight line only when they have no points for it.
            local yards = lengths[(index + 1) / 2]
            if not yards or yards <= 0 then
                yards = Distance(stops[from], stops[to]) * Travel.FLIGHT_DETOUR
            end
            local cost = yards / Travel.FLIGHT_SPEED
            Add(from, to, "fly", cost)
        end
    end
    for _, ride in ipairs(DATA.rides or {}) do
        if SideAllows(ride[4], side) then
            local cost = Travel.RIDE_COST[ride[3]] or 300
            Add("d" .. ride[1], "d" .. ride[2], ride[3], cost)
            Add("d" .. ride[2], "d" .. ride[1], ride[3], cost)
        end
    end
    return rides
end

--- The quickest way from `from` to `to` (each { continent, north, west,
--- zone }): a list of legs { kind, from, to, cost }, kind "walk", "fly",
--- "boat", "zeppelin", "tram", "hearth" or "teleport" (cost in seconds
--- each), and the whole cost. Nil when there is no way the character can
--- take. `more` may give `tram` (Travel:TramEnds), `teleports`
--- (Travel:Teleports), `danger` (Travel:Danger) and `now` (Travel.Now):
--- with `now` a boat or zeppelin whose times are known costs its real wait
--- from when you would reach the dock, plus the ride.
function Travel:Search(from, to, side, known, hearth, more)
    local danger = type(more) == "table" and more.danger or nil
    local now = type(more) == "table" and tonumber(more.now) or nil
    local stops = self:Stops(side, known)
    stops.start = { key = "start", kind = "start", continent = from.continent, north = from.north, west = from.west, zone = from.zone }
    stops.goal = { key = "goal", kind = "goal", continent = to.continent, north = to.north, west = to.west, zone = to.zone, name = to.name }
    if hearth then
        stops.hearth = { key = "hearth", kind = "hearth", continent = hearth.continent, north = hearth.north,
            west = hearth.west, zone = hearth.zone, name = hearth.name, jump = true }
    end
    more = type(more) == "table" and more or {}
    local tram = type(more.tram) == "table" and #more.tram >= 2 and more.tram
    for _, door in ipairs(tram or {}) do
        stops["r" .. door.key] = { key = "r" .. door.key, kind = "tram", name = door.name, continent = door.continent,
            north = door.north, west = door.west, zone = door.zone }
    end
    for _, port in ipairs(type(more.teleports) == "table" and more.teleports or {}) do
        stops["t" .. port.spell] = { key = "t" .. port.spell, kind = "teleport", spell = port.spell, name = port.name,
            continent = port.continent, north = port.north, west = port.west, zone = port.zone, jump = true }
    end
    local rides = self:Rides(stops, side)
    rides.start = {}
    if hearth then table.insert(rides.start, { to = "hearth", kind = "hearth", cost = Travel.HEARTH_COST }) end
    for _, port in ipairs(type(more.teleports) == "table" and more.teleports or {}) do
        table.insert(rides.start, { to = "t" .. port.spell, kind = "teleport", cost = Travel.TELEPORT_COST })
    end
    if tram then
        local a, b = "r" .. tram[1].key, "r" .. tram[2].key
        rides[a] = rides[a] or {}
        rides[b] = rides[b] or {}
        table.insert(rides[a], { to = b, kind = "tram", cost = Travel.TRAM_COST })
        table.insert(rides[b], { to = a, kind = "tram", cost = Travel.TRAM_COST })
    end

    local cost, back, how, done = { start = 0 }, {}, {}, {}
    while true do
        local current, best
        for key, value in pairs(cost) do
            if not done[key] and (not best or value < best) then current, best = key, value end
        end
        if not current or current == "goal" then break end
        done[current] = true
        local stop = stops[current]

        local function Relax(key, kind, extra)
            local total = best + extra
            if not done[key] and (cost[key] == nil or total < cost[key]) then
                cost[key], back[key], how[key] = total, current, kind
            end
        end

        for key, other in pairs(stops) do
            if key ~= current and key ~= "start" and not other.jump and other.continent == stop.continent then
                Relax(key, "walk", WalkCost(stop, other, danger))
            end
        end
        for _, ride in ipairs(rides[current] or {}) do
            local extra = ride.cost
            if now and ride.dock and ride.dockTo then
                local wait, length = self:RideWait(ride.dock, ride.dockTo, now + best)
                if wait then extra = wait + length end
            end
            Relax(ride.to, ride.kind, extra)
        end
    end

    if cost.goal == nil then return nil end
    local legs, key = {}, "goal"
    while key ~= "start" do
        table.insert(legs, 1, { kind = how[key], from = stops[back[key]], to = stops[key],
            cost = cost[key] - cost[back[key]] })
        key = back[key]
    end
    return legs, cost.goal
end

--- The way in `legs` picked up from `here`: its first walk (or the
--- Hearthstone) starts where you stand, the rest is as it was. Returns the
--- legs and their cost in seconds, or nil when it can't be picked up there.
--- `danger` (Travel:Danger) costs the walk as Search does.
function Travel.FromHere(legs, here, danger)
    local first = legs and legs[1]
    if not (first and here and here.continent) then return nil end
    local start = { key = "start", kind = "start", continent = here.continent, north = here.north,
        west = here.west, zone = here.zone }
    local out
    if first.kind == "walk" then
        if not first.to or first.to.continent ~= here.continent then return nil end
        out = { { kind = "walk", from = start, to = first.to, cost = WalkCost(start, first.to, danger) } }
    elseif first.kind == "hearth" or first.kind == "teleport" then
        out = { { kind = first.kind, from = start, to = first.to, cost = first.cost or Travel.HEARTH_COST } }
    else
        return nil
    end
    local cost = out[1].cost
    for index = 2, #legs do
        local leg = legs[index]
        if type(leg.cost) ~= "number" then return nil end
        out[#out + 1] = leg
        cost = cost + leg.cost
    end
    return out, cost
end

--- Whether the way in `legs` still starts with something you can use now:
--- a Hearthstone or teleport the new search offered too.
function Travel.StillOffered(legs, hearth, teleports)
    local first = legs and legs[1]
    if not first then return false end
    if first.kind == "hearth" then return hearth ~= nil end
    if first.kind == "teleport" then
        for _, port in ipairs(teleports or {}) do
            if first.to and port.spell == first.to.spell then return true end
        end
        return false
    end
    return true
end

--- Whether a way costing `new` seconds is clearly quicker than one costing
--- `old`: it saves a tenth of the trip, or 30 seconds.
function Travel.ClearlyFaster(new, old)
    if type(new) ~= "number" or type(old) ~= "number" then return true end
    local saved = old - new
    return saved > 0 and (saved >= old * Travel.SWITCH_SHARE or saved >= Travel.SWITCH_SECONDS)
end

--- Legs as the steps a player reads. A walk to a stop folds into the ride
--- that leaves from it, flights in a row are one flight, and only the last
--- walk is a step of its own.
function Travel.Steps(legs)
    local steps = {}
    for _, leg in ipairs(legs or {}) do
        local last = steps[#steps]
        if leg.kind == "walk" then
            if leg.to.kind == "goal" then
                table.insert(steps, { kind = "walk", to = leg.to, from = leg.from })
            end
        elseif leg.kind == "fly" and last and last.kind == "fly" and last.to == leg.from then
            last.to = leg.to
        else
            table.insert(steps, { kind = leg.kind, from = leg.from, to = leg.to })
        end
    end
    return steps
end

--- The zones a walk on one continent passes through, in order, by the zone
--- borders (Data/TravelZones.lua); nil when the borders do not join them.
function Travel.ZonePath(from, to)
    local borders = ZONES.borders
    if not (from and to and borders[from] and borders[to]) then return nil end
    if from == to then return { from } end
    local back, queue, head = { [from] = false }, { from }, 1
    while queue[head] do
        local zone = queue[head]
        head = head + 1
        for _, near in ipairs(borders[zone] or {}) do
            if back[near] == nil then
                back[near] = zone
                if near == to then
                    local path = { to }
                    local step = zone
                    while step do
                        table.insert(path, 1, step)
                        step = back[step] or nil
                    end
                    return path
                end
                table.insert(queue, near)
            end
        end
    end
    return nil
end

--- A place as world coordinates: { continent, north, west, zone, name }.
--- A target gives `map` with `x`, `y` (0 to 1) or `mx`, `my` (0 to 1), or a
--- zone with `coords` (0 to 100), or only a zone (its middle).
function Travel:WorldOf(target)
    if type(target) ~= "table" then return nil end
    local zone = Host.ZoneOf(target.zone)
    local continent, north, west
    local x, y = target.mx or target.x, target.my or target.y
    if target.map and x and y and x <= 1 and y <= 1 then
        continent, north, west = Travel.WorldPos(target.map, x, y)
    end
    if not continent and zone then
        local mapID = ZONES.maps[zone]
        local coords = type(target.coords) == "table" and target.coords
        local cx = coords and tonumber(coords[1]) and coords[1] / 100 or 0.5
        local cy = coords and tonumber(coords[2]) and coords[2] / 100 or 0.5
        if mapID then continent, north, west = Travel.WorldPos(mapID, cx, cy) end
    end
    if not continent then return nil end
    return { continent = continent, north = north, west = west, zone = zone, name = target.name }
end

--- Whether a place is worth a trip: on the other continent, a walk that
--- passes through another zone first, or a walk into the next zone along
--- a learned path near you.
function Travel.WorthATrip(here, place)
    if not (here and place and here.continent) then return false end
    if place.continent ~= here.continent then return true end
    local from = Host.ZoneOf(here.zone)
    local path = Travel.ZonePath(from, place.zone)
    if path ~= nil and #path >= 3 then return true end
    if path ~= nil and #path == 2 then
        local ok, continent = pcall(Travel.FollowPath, Travel, here, place, from, path[2])
        return ok and continent ~= nil
    end
    return false
end

function Travel:Forget()
    self.plan = nil
end

--- Stop on the card: no trip for this place; the arrow points straight
--- again until it is aimed somewhere else.
function Travel:StopTrip()
    self.stopped = self.plan and self.plan.key or self.lastKey
    self.plan = nil
    Host.Changed()
end

--- Works out the plan for `target` from `here` when it is due. Keeps the
--- steps already behind you counted.
function Travel:Plan(target, here, clock)
    local place = self:WorldOf(target)
    if not place then self.plan = nil return nil end
    local key = Host.Key(target)

    local plan = self.plan
    if plan and plan.key ~= key then plan = nil end
    if plan and plan.frozen then return plan end
    if plan and not self.due and clock - (plan.at or 0) < Travel.REPLAN and clock >= (plan.at or 0) then
        return plan
    end
    local fresh = self.due or not plan
    self.due = false

    if not Travel.WorthATrip(here, place) then
        self.plan = nil
        return nil
    end

    local side, hearth = Travel.Side(), self:Hearth()
    local teleports = self:Teleports(side)
    local danger = self:Danger()
    local legs, cost = self:Search(here, place, side, self:AllFlights(), hearth,
        { tram = self:TramEnds(), teleports = teleports, danger = danger, now = Travel.Now() })
    -- On the clock, keep the way you are on unless the new one is clearly
    -- quicker, or starts with a Hearthstone or teleport you can't use now.
    if legs and not fresh and plan.legs and Travel.StillOffered(plan.legs, hearth, teleports) then
        local kept, keptCost = Travel.FromHere(plan.legs, here, danger)
        if kept and not Travel.ClearlyFaster(cost, keptCost) then legs, cost = kept, keptCost end
    end
    local steps = Travel.Steps(legs)
    if not legs or #steps == 0 then
        self.plan = nil
        return nil
    end
    local done, behind = 0, {}
    if plan then
        done = math.max(0, (plan.done or 0) + (#plan.steps - #steps))
        for _, step in ipairs(plan.behind or {}) do behind[#behind + 1] = step end
        -- The steps that dropped off the front are behind you now.
        for index = 1, math.min(done - (plan.done or 0), #plan.steps) do
            behind[#behind + 1] = plan.steps[index]
        end
        while #behind > done do table.remove(behind, 1) end
    end
    local previous = plan and plan.steps[1]
    self.plan = { key = key, place = place, steps = steps, legs = legs, cost = cost, done = done, behind = behind,
        at = clock }
    if previous and done > (plan.done or 0) and self.OnNext then self:OnNext(steps[1]) end
    return self.plan
end

--------------------------------------------------------------------------------
-- What the arrow shows for a step
--------------------------------------------------------------------------------

--- Where the arrow aims for walking toward `goal` from `here`: the goal, or
--- the way into the next zone when the walk passes through others first.
--- Returns continent, north, west, the zone it heads toward (or nil) and
--- the zone it goes round (or nil), and the learned path it follows (or
--- nil, see "Learned paths"). With `danger` (Travel:Danger) the walk
--- goes round zones far above your level.
function Travel:Toward(here, goal, danger)
    if here.continent ~= goal.continent then return nil end
    local from, to = Host.ZoneOf(here.zone), Host.ZoneOf(goal.zone)
    local walk = Travel.ZoneWalk(danger, from, to)
    local path = walk and walk.path or Travel.ZonePath(from, to)
    local around = walk and walk.around or nil
    -- A learned path near you and on the way: follow it.
    if from then
        local nextZone = path and path[2] or nil
        local continent, north, west, way = self:FollowPath(here, goal, from, nextZone)
        if continent then
            return continent, north, west, (path and #path >= 3) and nextZone or nil, around, way
        end
    end
    if not path or #path < 3 then return goal.continent, goal.north, goal.west, nil, around end

    local nextZone = path[2]
    local continent, north, west = self:Crossing(path[1], nextZone)
    if continent == here.continent then return continent, north, west, nextZone, around end

    -- The nearest edge of the next zone's map.
    local mapID = ZONES.maps[nextZone]
    if mapID then
        local c1, n1, w1 = Travel.WorldPos(mapID, 0, 0)
        local c2, n2, w2 = Travel.WorldPos(mapID, 1, 1)
        if c1 == here.continent and c2 == here.continent then
            local edgeNorth = math.max(math.min(n1, n2), math.min(math.max(n1, n2), here.north))
            local edgeWest = math.max(math.min(w1, w2), math.min(math.max(w1, w2), here.west))
            return c1, edgeNorth, edgeWest, nextZone, around
        end
    end
    return goal.continent, goal.north, goal.west, nil, around
end

--- The step's words: the line ("Take the boat to Theramore") and the small
--- line under it, without the distance.
function Travel.StepWords(step, atStop, onTaxi)
    local to = step.to and Travel.ShortName(step.to.name) or "?"
    if step.kind == "fly" then
        if onTaxi then return L.Format("Fly to %s", to), "" end
        return L.Format("Fly to %s", to), L["Talk to the flight master"]
    elseif step.kind == "boat" then
        if atStop then return L.Format("Wait here for the boat to %s", to), L["Get on when it stops"] end
        return L.Format("Take the boat to %s", to), ""
    elseif step.kind == "zeppelin" then
        if atStop then return L.Format("Wait here for the zeppelin to %s", to), L["Get on when it stops"] end
        return L.Format("Take the zeppelin to %s", to), ""
    elseif step.kind == "tram" then
        local from = step.from and Travel.ShortName(step.from.name) or "?"
        return L.Format("Take the tram to %s", to), L.Format("Get on at the %s station", from)
    elseif step.kind == "hearth" then
        return L["Use your Hearthstone"], L.Format("It takes you to %s", to)
    elseif step.kind == "teleport" then
        local spell = step.to and step.to.spell
        return L.Format("Cast %s", Travel.SpellName(spell, to)), L.Format("It takes you to %s", to)
    end
    return L.Format("Walk to %s", to), ""
end

--- Everything the arrow needs while a trip is on: { index, count, line,
--- small, around, continent, north, west, toward, step, plan, point }, or
--- nil when
--- the arrow should point as it always has.
function Travel:Use(target, here, clock)
    if not (here and here.continent) then return nil end
    -- As a ghost, the arrow leads to your body first.
    local body = self:CorpseRun(here)
    if body then return body end
    if not Travel.IsOn() then return nil end

    local key = Host.Key(target)
    self.lastKey = key
    if self.stopped then
        if self.stopped == key then return nil end
        self.stopped = nil
    end

    local onTaxi = type(UnitOnTaxi) == "function" and Read(UnitOnTaxi, "player") == true
    if self.plan then self.plan.frozen = (onTaxi or Travel.OnTram(here)) or nil end
    local inFight = type(InCombatLockdown) == "function" and Read(InCombatLockdown) == true
    local plan = (inFight and self.plan and self.plan.key == key) and self.plan
        or self:Plan(target, here, clock or Clock())
    if not plan then return nil end

    local step = plan.steps[1]
    local trip = { index = plan.done + 1, count = plan.done + #plan.steps, step = step, plan = plan, onTaxi = onTaxi }

    local aim = step.kind == "walk" and step.to or step.from
    if step.kind == "hearth" or step.kind == "teleport" then aim = nil end
    local atStop = false
    if aim then
        local danger = Travel.AvoidsDanger() and self.dangerNow or nil
        local continent, north, west, toward, around, way = self:Toward(here, aim, danger)
        trip.continent, trip.north, trip.west, trip.toward, trip.way = continent, north, west, toward, way
        if continent == here.continent and not toward then
            atStop = Distance(here, aim) <= Travel.AT_STOP
        end
        local past, town
        if continent == here.continent then
            past, town = Travel.PastTown(danger, here, { continent = continent, north = north, west = west })
        end
        if past then
            trip.north, trip.west = past.north, past.west
            trip.around = L.Format("Goes around %s (other side's town)", town.name)
        elseif around then
            local range = ZONES.levels and ZONES.levels[around]
            trip.around = L.Format("Goes around %s (level %d to %d)", Host.Show(around), range[1], range[2])
        end
    end
    trip.line, trip.small = Travel.StepWords(step, atStop and step.kind ~= "walk", onTaxi)
    if (step.kind == "boat" or step.kind == "zeppelin") and step.from and step.to then
        -- When the one you can catch leaves, counted from now.
        local walk = 0
        if not atStop and aim and aim.continent == here.continent then
            walk = Distance(here, aim) * Travel.WALK_DETOUR / Travel.WALK_SPEED
        end
        local now = Travel.Now()
        local wait = self:RideWait(step.from.dock, step.to.dock, now + walk)
        if wait then
            trip.small = Travel.LeavesLine(walk + wait)
        elseif not atStop then
            trip.small = L["Wait times show after your first ride"]
        end
    end
    local wayLine = Travel.WayLine(trip.way)
    if wayLine then
        trip.small = trip.small ~= "" and (trip.small .. ", " .. wayLine) or wayLine
    end
    -- "Along the road to NAME" already names the zone it heads toward.
    if trip.toward and not (trip.way and not trip.way.tunnel and trip.way.to == trip.toward) then
        local toward = L.Format("toward %s", Host.Show(trip.toward))
        trip.small = trip.small ~= "" and (trip.small .. ", " .. toward) or toward
    end
    trip.atStop = atStop
    return trip
end

--- The steps of a trip to `target` from where you stand, as lines to print,
--- and the next stop as { map, x, y, name } for a map pin; nil when the
--- place needs no trip. For the addons whose Show the Way pins a place.
function Travel:Guide(target)
    if not Travel.IsOn() then return nil end
    local here = Host.Here()
    if not (here and here.continent) or Host.InInstance() then return nil end
    self.stopped, self.due = nil, true
    local trip = self:Use(target, here, Clock())
    if not trip or not trip.plan then return nil end
    local lines = {}
    for index, step in ipairs(trip.plan.steps) do
        lines[#lines + 1] = ("%d. %s"):format(trip.index + index - 1, (Travel.StepWords(step)))
    end
    local point
    if trip.continent and trip.continent == here.continent then
        point = Travel.MapPos(trip.continent, trip.north, trip.west)
        if point then point.name = trip.line end
    end
    return { lines = lines, point = point, trip = trip }
end

--- Minutes the rest of the trip takes, about.
function Travel.Minutes(plan)
    return math.max(1, math.floor(((plan and plan.cost) or 0) / 60 + 0.5))
end

--- "Next: Take the boat to Theramore." once a step is behind you.
function Travel:OnNext(step)
    if not step then return end
    local line = Travel.StepWords(step, false, false)
    Host.Print(L.Format("Next: %s.", line))
end

--------------------------------------------------------------------------------
-- Watching for what changes a plan
--------------------------------------------------------------------------------

function Travel:Due()
    self.due = true
    Host.Refresh()
end

function Travel:OnZoneChanged()
    local here = Host.Here()
    local zone = here and Host.ZoneOf(here.zone)
    local onTaxi = type(UnitOnTaxi) == "function" and Read(UnitOnTaxi, "player") == true
    local inside = Host.InInstance()
    local onTram = Travel.OnTram(here)
    local offTram = not onTram and self.tramAt and Clock() - self.tramAt < Travel.TRAM_RIDE
    local hearthing = Travel.Landing(self.hearthing) and self.hearthing or nil
    local port = Travel.Landing(self.teleporting) and self.teleporting or nil
    if zone and self.lastZone and zone ~= self.lastZone and not onTaxi and not inside and not hearthing
        and not port and not onTram and not offTram then
        self:NoteCrossing(self.lastZone, zone, here)
    end
    if zone then self.lastZone = zone end

    if onTram then
        self.tramAt = Clock()
    elseif offTram and here and here.continent then
        self:NoteTramEnd(here)
        self.tramAt = nil
    end

    if hearthing and here and here.continent and not inside then
        local saved = Store("travelHearth")
        saved[hearthing.bind] = { here.continent, math.floor(here.north + 0.5), math.floor(here.west + 0.5), zone }
    end
    self.hearthing = nil
    if port and here and (here.continent == 0 or here.continent == 1) then
        Store("travelTeleports")[port.spell] = { here.continent, math.floor(here.north + 0.5),
            math.floor(here.west + 0.5), zone }
    end
    self.teleporting = nil
    self:Due()
end

--- Whether a Hearthstone or teleport cast (`cast`, { at }) can still be
--- landing now.
function Travel.Landing(cast)
    if type(cast) ~= "table" then return false end
    local since = Clock() - (tonumber(cast.at) or 0)
    return since >= 0 and since < Travel.LAND_WAIT
end

--- A loading screen ended: a Hearthstone or teleport cast before it lands
--- now, however long the screen took.
function Travel:LoadingDone()
    local clock = Clock()
    for _, key in ipairs({ "hearthing", "teleporting" }) do
        local cast = self[key]
        if type(cast) == "table" then
            local since = clock - (tonumber(cast.at) or 0)
            if since >= 0 and since < Travel.LOAD_LONGEST then cast.at = clock end
        end
    end
end

--- A spell you cast: the Hearthstone or a teleport, to see where it lands.
function Travel:OnSpellCast(spell)
    if not spell then return end
    if spell == Travel.HEARTH_SPELL or (type(DATA.teleports) == "table" and DATA.teleports[spell]) then
        self.seenDocks = nil    -- not a boat ride
        pcall(Travel.EndWalk, self)    -- nor a walk
    end
    if spell == Travel.HEARTH_SPELL then
        local bind = type(GetBindLocation) == "function" and Readable(Read(GetBindLocation))
        if bind then self.hearthing = { bind = bind, at = Clock() } end
    elseif type(DATA.teleports) == "table" and DATA.teleports[spell] then
        self.teleporting = { spell = spell, at = Clock() }
    end
end

local function Later(seconds, fn)
    if C_Timer and C_Timer.After then C_Timer.After(seconds, fn) else fn() end
end

function Travel:OnEnable()
    ns.RegisterEvent(self, "TAXIMAP_OPENED", function() Travel:ReadFlightMap() end)
    ns.RegisterEvent(self, "ZONE_CHANGED_NEW_AREA", function()
        Later(1, function() Travel:OnZoneChanged() end)
    end)
    ns.RegisterEvent(self, "PLAYER_CONTROL_GAINED", function() Travel:Due() end)
    -- Alive again after a corpse run: the trip is worked out fresh.
    ns.RegisterEvent(self, "PLAYER_UNGHOST", function() Travel:Due() end)
    ns.RegisterEvent(self, "PLAYER_ENTERING_WORLD", function()
        Travel:LoadingDone()
        Later(2, function() Travel:OnZoneChanged() end)
    end)
    -- Docks are looked at on a ticker, to learn rides: each tick near one,
    -- every few ticks far from all of them.
    if not self.dockTicker and C_Timer and type(C_Timer.NewTicker) == "function" then
        local ok, ticker = pcall(C_Timer.NewTicker, Travel.DOCK_LOOK, function() Travel:DockTick(Clock()) end)
        self.dockTicker = ok and ticker or nil
    end
    local register = ns.RegisterPlayerEvent or ns.RegisterEvent
    register(self, "UNIT_SPELLCAST_SUCCEEDED", function(_, _, unit, _, spellID)
        if unit ~= "player" then return end
        Travel:OnSpellCast(Number(spellID))
    end)
end
