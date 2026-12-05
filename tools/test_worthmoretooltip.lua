-- "Worth More As:" on item tooltips (a Discord ask, 2026-12-04).
--
-- The Sell list's "Worth more as" line (SisterKeeps:BetterCraft), on any
-- item's tooltip. Walks what a player sees: hover a herb with the line
-- left Off (nothing, as before), turn it on (the craft and its worth),
-- put it on Shift (held, then shown at the bottom while Shift is down),
-- hover an item no known craft beats (nothing), an item with no price
-- (nothing), and that the Sell list's own line still reads the same and
-- still needs Craft First. Hovering asks Butler's kept answer only.

local ns = {}
ns.NewModule = function(name) local m = { moduleName = name }; ns[name] = m; return m end
ns.COLORS = { accent = "ffc8a44d", muted = "ff7a8089", text = "ffe6e8ec" }
ns.Print, ns.PrintRaw, ns.Debug, ns.Warn = function() end, function() end, function() end, function() end
ns.RegisterCommand = function() end
ns.RegisterEvent = function() end

local check_count = 0
local function check(label, got, want)
    check_count = check_count + 1
    if got ~= want then
        error(("%s: expected %s, got %s"):format(label, tostring(want), tostring(got)), 2)
    end
end

local PLAGUEBLOOM, MONGOOSE, PEACEBLOOM, NO_PRICE = 8153, 13452, 2447, 4444

ns.Util = {
    FormatMoney = function(copper) return ("<%d>"):format(copper) end,
    GetItemName = function(itemID, fallback)
        if itemID == MONGOOSE then return "Elixir of the Mongoose" end
        return fallback
    end,
}

ns.settings = {}
ns.Config = { Get = function(_, key) return ns.settings[key] end }

-- Butler's Craft group check: Plaguebloom makes a Mongoose worth 2254c a
-- herb; Peacebloom's best craft is worth less than selling it.
local asked = {}
ns.Butler = {
    CraftFor = function(_, itemID, carried)
        asked[#asked + 1] = { itemID = itemID, carried = carried }
        if itemID == PLAGUEBLOOM then
            return { recipeID = 17571, name = "Elixir of the Mongoose", itemID = MONGOOSE, perItem = 2254 }
        elseif itemID == PEACEBLOOM then
            return { recipeID = 2330, name = "Minor Healing Potion", itemID = 118, perItem = 10 }
        end
        return nil
    end,
}
ns.Profit = { NetFromListing = function(_, _, price) return math.floor(price * 0.95) end }

ns.TooltipShift = {}
loadfile("Logic/SisterKeeps.lua")("Blackthornes_TS", ns)
loadfile("UI/ItemTooltip.lua")("Blackthornes_TS", ns)
local SisterKeeps, ItemTooltip = ns.SisterKeeps, ns.ItemTooltip

local shiftDown, onShift = false, false
local TooltipShift = ns.TooltipShift
TooltipShift.Read = function(key) return key == "worthmore" and onShift end
TooltipShift.Shows = function(_, key) return not (key == "worthmore" and onShift) or shiftDown end
TooltipShift.ShiftDown = function() return shiftDown end

-- Auction value a herb: Plaguebloom 1877c (the player's own), Peacebloom 50c.
local VALUE = { [PLAGUEBLOOM] = 1877, [PEACEBLOOM] = 50 }
local function Lines(itemID)
    local lines = {}
    ItemTooltip:AddWorthMoreLine(lines, itemID, VALUE[itemID])
    return lines
end
local function Find(lines)
    for _, line in ipairs(lines) do if line[1] == "Worth more as" then return line end end
end

--------------------------------------------------------------------------------
-- Off until the player turns it on
--------------------------------------------------------------------------------

check("off by default: nothing", #Lines(PLAGUEBLOOM), 0)
check("and nothing held back", Lines(PLAGUEBLOOM).held, nil)
check("off asks Butler nothing", #asked, 0)

--------------------------------------------------------------------------------
-- Always
--------------------------------------------------------------------------------

ns.settings.tooltipWorthMore = true
local lines = Lines(PLAGUEBLOOM)
local line = Find(lines)
check("on: one line", #lines, 1)
check("names the craft and its worth", line and line[2], "Elixir of the Mongoose, <2254> each")
check("not a Shift line", line.shift, nil)
check("not a price line Value on Tooltips hides", line.value, nil)
check("weighed for any stack, so one answer serves all",
    asked[#asked].carried, ItemTooltip.WORTH_MORE_CARRIED)

check("no craft worth more: nothing", #Lines(PEACEBLOOM), 0)
check("no craft at all: nothing", #Lines(MONGOOSE), 0)
check("no price: nothing", #Lines(NO_PRICE), 0)

--------------------------------------------------------------------------------
-- Shift
--------------------------------------------------------------------------------

onShift = true
lines = Lines(PLAGUEBLOOM)
check("on Shift, Shift up: waits", #lines, 0)
check("and says to hold Shift", lines.held, true)
check("no craft worth more holds nothing back", Lines(PEACEBLOOM).held, nil)

shiftDown = true
line = Find(Lines(PLAGUEBLOOM))
check("Shift held: shown", line and line[2], "Elixir of the Mongoose, <2254> each")
shiftDown, onShift = false, false

--------------------------------------------------------------------------------
-- The setting and the Shift choice are kept as their own settings
--------------------------------------------------------------------------------

check("its Shift choice is a setting", ItemTooltip.SHIFT_SETTINGS.worthmore, "tooltipWorthMoreShift")
local listed = false
for _, key in ipairs(TooltipShift.KEYS or {}) do if key == "worthmore" then listed = true end end
check("a TooltipShift line, so All Lines and Shift's redraw know it", listed, true)
local config = io.open("Core/Config.lua"):read("*a")
check("off by default in the save", config:find("tooltipWorthMore = false,", 1, true) ~= nil, true)
check("Always by default once on", config:find("tooltipWorthMoreShift = false,", 1, true) ~= nil, true)

--------------------------------------------------------------------------------
-- The Sell list reads the same, and still needs Craft First
--------------------------------------------------------------------------------

local craftFirstOn = SisterKeeps.CraftFirst
SisterKeeps.CraftFirst = function() return false end
check("Sell list: nothing without Craft First", SisterKeeps:CraftReason(PLAGUEBLOOM, 9, 1877), nil)
SisterKeeps.CraftFirst = function() return true end
check("Sell list: the same words as before", SisterKeeps:CraftReason(PLAGUEBLOOM, 9, 1877),
    "Worth more as Elixir of the Mongoose: <2254> each")
check("Sell list: weighed for what it lists", asked[#asked].carried, 9)
check("Sell list: nothing when selling pays more", SisterKeeps:CraftReason(PEACEBLOOM, 9, 50), nil)
SisterKeeps.CraftFirst = craftFirstOn

--------------------------------------------------------------------------------
-- Weighed against what the herb would list for, not its market average
--------------------------------------------------------------------------------

-- A player's report (Discord, 2026-12-05): Stranglekelp said "Worth more as
-- Viridian Dye, 46s 44c each" while it would list for about 60s. The
-- tooltip weighed the dye against the herb's market average (46s), not the
-- price the Sell list and the Profit tab list it at.
local STRANGLEKELP, VIRIDIAN = 3820, 249431
VALUE[STRANGLEKELP] = 4600
local butlerCraftFor = function(_, itemID, carried)
    asked[#asked + 1] = { itemID = itemID, carried = carried }
    if itemID == STRANGLEKELP then
        return { recipeID = 1249632, name = "Viridian Dye", itemID = VIRIDIAN, perItem = 4644 }
    end
    if itemID == PLAGUEBLOOM then
        return { recipeID = 17571, name = "Elixir of the Mongoose", itemID = MONGOOSE, perItem = 2254 }
    end
end
ns.Butler.CraftFor = butlerCraftFor
local postPrices = { [STRANGLEKELP] = 6000 }
ns.Posting = { GetPostPrice = function(_, itemID) return postPrices[itemID] end }
check("lists for more than the dye pays: nothing", #Lines(STRANGLEKELP), 0)
postPrices[STRANGLEKELP] = 4800
line = Find(Lines(STRANGLEKELP))
check("lists for less: shown", line and line[2], "Viridian Dye, <4644> each")
postPrices[STRANGLEKELP] = nil
line = Find(Lines(STRANGLEKELP))
check("no listing price: the market value stands in", line and line[2], "Viridian Dye, <4644> each")
ns.Posting.GetPostPrice = function() error("boom") end
check("a raising Sell list: the market value stands in", Find(Lines(PLAGUEBLOOM)) ~= nil, true)
ns.Posting = nil

-- A Butler that raises changes nothing.
ns.Butler.CraftFor = function() error("boom") end
check("a raising Butler: nothing", #Lines(PLAGUEBLOOM), 0)

print(("test_worthmoretooltip: ok (%d checks)"):format(check_count))
