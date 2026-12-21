-- Blackthornes Tradeskills -- UI/HiddenItemsWindow.lua
-- The items the player hid from the Sell tab with its x, each with Restore.
--
-- A player could not find their elixirs on the Sell tab (2026-11-06): the
-- only things kept off it now are the ones the player hid, and the Hidden
-- button on the Sell tab opens this list to bring one back (the owner
-- approved the mockup). The list is Posting:GetIgnored(); Restore is
-- Posting:SetIgnored(itemID, false), which redraws the Sell tab itself.
--
-- With 120 hidden only ten showed and nothing said there were more (the
-- owner's screenshot, 2026-12-21): the list has the house scroll bar down
-- its right edge, and a search box over it keeps only the items whose name
-- holds what is typed. The search shows when the window opens on more than
-- a list's worth. While a search is typed, Restore All steps aside: it
-- would bring back far more than the list shows. Nothing moves while the
-- player types: the list keeps its height and the bar keeps its strip.

local _, ns = ...
local L = ns.L or setmetatable({ Format = string.format }, { __index = function(_, key) return key end })

local HiddenItems = ns.NewModule("HiddenItemsWindow")

local Theme = ns.Theme
local Widgets = ns.Widgets
local Util = ns.Util

local WIDTH = 340
local INSET = 18
local ROW_HEIGHT = 26
local ROWS = 10
local BUTTON_WIDTH = 86
local RESTORE_ALL_WIDTH = 110
local BAR_WIDTH = 8
-- Rows the wheel moves a notch, as on every other list here.
local WHEEL_ROWS = 3

HiddenItems.ROWS = ROWS

--- The item's name in its rarity colour, else the name kept when it was hidden.
function HiddenItems.Name(entry)
    local name = Util and Util.GetItemLabel and Util.GetItemLabel(entry.itemID)
    -- Not loaded by the game yet it reads "item 12345": the name kept when
    -- it was hidden reads better, and is the one the search finds.
    if type(name) ~= "string" or name == ""
        or (name == L.Format("item %d", entry.itemID) and entry.name ~= "item " .. tostring(entry.itemID)) then
        name = entry.name
    end
    local r, g, b
    if Util and Util.GetItemQualityColor then r, g, b = Util.GetItemQualityColor(entry.itemID) end
    if r and not name:find("|c") then
        name = ("|cff%02x%02x%02x%s|r"):format(math.floor(r * 255 + 0.5),
            math.floor(g * 255 + 0.5), math.floor(b * 255 + 0.5), name)
    end
    return name
end

--- How many items are hidden now.
function HiddenItems.Count()
    if not (ns.Posting and ns.Posting.GetIgnored) then return 0 end
    return #ns.Posting:GetIgnored()
end

--- True when the hidden item's name holds `query` (already lower case),
--- by the name kept when it was hidden or the game's name for it now.
function HiddenItems.Matches(entry, query)
    if type(query) ~= "string" or query == "" then return true end
    local function Holds(name)
        if type(name) ~= "string" or name == "" then return false end
        local ok, found = pcall(function() return name:lower():find(query, 1, true) ~= nil end)
        return ok and found
    end
    if Holds(entry.name) then return true end
    local now = Util and Util.GetItemName and Util.GetItemName(entry.itemID, entry.name)
    return now ~= entry.name and Holds(now)
end

--- The hidden items the search lets through, and how many are hidden in all.
function HiddenItems:Listed()
    local all = ns.Posting and ns.Posting.GetIgnored and ns.Posting:GetIgnored() or {}
    local query = self.query or ""
    if query == "" then return all, #all end
    local kept = {}
    for _, entry in ipairs(all) do
        if HiddenItems.Matches(entry, query) then kept[#kept + 1] = entry end
    end
    return kept, #all
end

--- A button's width: `least`, or more when its word needs it.
local function FitWidth(button, least)
    local width = Theme.TextWidth and button and button.label and Theme.TextWidth(button.label)
    if type(width) ~= "number" then return least end
    return math.max(least, math.ceil(width) + 16)
end

--- What is typed in the search, trimmed and in lower case.
local function Query(text)
    if type(text) ~= "string" then return "" end
    return (text:gsub("^%s+", ""):gsub("%s+$", ""):lower())
end

local function MakeRow(parent, index)
    local row = CreateFrame("Frame", nil, parent)
    row:SetHeight(ROW_HEIGHT)
    row.band = row:CreateTexture(nil, "BACKGROUND")
    row.band:SetAllPoints(row)
    row.line = row:CreateTexture(nil, "BORDER")
    row.line:SetPoint("BOTTOMLEFT")
    row.line:SetPoint("BOTTOMRIGHT")
    row.line:SetHeight(1)
    row.line:SetColorTexture(Theme.Unpack("border", 0.6))

    row.restore = Widgets.CreateButton(row, L["Restore"], function()
        if row.itemID and ns.Posting then ns.Posting:SetIgnored(row.itemID, false) end
        HiddenItems:Refresh()
    end, { width = BUTTON_WIDTH, height = 20 })
    row.restore:SetPoint("RIGHT", row, "RIGHT", -4, 0)

    row.name = Theme.CreateLabel(row, "small", "text")
    row.name:SetPoint("LEFT", row, "LEFT", 8, 0)
    row.name:SetPoint("RIGHT", row.restore, "LEFT", -8, 0)
    row.name:SetJustifyH("LEFT")
    row.name:SetWordWrap(true)
    row.index = index
    return row
end

function HiddenItems:Build()
    if self.frame then return self.frame end

    local frame = CreateFrame("Frame", "BlackthornesTSHiddenItems", UIParent)
    frame:SetSize(WIDTH, 200)
    frame:SetFrameStrata("DIALOG")
    frame:SetClampedToScreen(true)
    frame:EnableMouse(true)
    frame:EnableMouseWheel(true)
    frame:SetMovable(true)
    frame:RegisterForDrag("LeftButton")
    frame:SetScript("OnDragStart", frame.StartMoving)
    frame:SetScript("OnDragStop", frame.StopMovingOrSizing)
    frame:SetScript("OnMouseWheel", function(_, delta) HiddenItems:Scroll(-delta * WHEEL_ROWS) end)
    frame:Hide()

    Theme.Fill(frame, "window")
    if ns.Titanforged then
        ns.Titanforged:Dress(frame, { close = function() HiddenItems:Hide() end })
    else
        Theme.AddGameOutline(frame, { style = "dialog", color = "natural" })
    end
    if Theme.Halo then Theme.Halo(frame, 10, 0.10) end
    if type(UISpecialFrames) == "table" then tinsert(UISpecialFrames, "BlackthornesTSHiddenItems") end

    local title = Theme.CreateLabel(frame, "normal", "text")
    title:SetPoint("TOPLEFT", INSET, -22)
    title:SetPoint("RIGHT", frame, "RIGHT", -INSET - 16, 0)
    title:SetJustifyH("LEFT")
    title:SetText(L["Hidden Items"])
    self.title = title

    local search = Widgets.CreateSearchBox(frame, L["Search"], function(text)
        local query = Query(text)
        if query == (HiddenItems.query or "") then return end
        HiddenItems.query = query
        HiddenItems.offset = 0
        HiddenItems:Refresh()
    end)
    search:SetPoint("TOPLEFT", title, "BOTTOMLEFT", 0, -8)
    search:SetPoint("RIGHT", frame, "RIGHT", -INSET, 0)
    search:Hide()
    self.search = search

    local list = CreateFrame("Frame", nil, frame)
    Theme.Fill(list, "glassAlt")
    self.list = list

    -- The house bar, drawn by hand: the game's Slider runs backward here.
    local bar = Widgets.CreateScrollbar(list, BAR_WIDTH)
    bar:SetPoint("TOPRIGHT", list, "TOPRIGHT", 0, 0)
    bar:SetPoint("BOTTOMRIGHT", list, "BOTTOMRIGHT", 0, 0)
    bar:Hide()
    bar.onValueChanged = function(value)
        -- The list setting the bar is not the player moving it.
        if HiddenItems.placingBar then return end
        if value ~= HiddenItems.offset then
            HiddenItems.offset = value
            HiddenItems:Refresh()
        end
    end
    self.bar = bar

    self.rows = {}
    for index = 1, ROWS do
        local row = MakeRow(list, index)
        row:SetPoint("TOPLEFT", list, "TOPLEFT", 0, -(index - 1) * ROW_HEIGHT)
        row:SetPoint("RIGHT", list, "RIGHT", 0, 0)
        row.band:SetColorTexture(Theme.Unpack(index % 2 == 1 and "glass" or "glassAlt"))
        self.rows[index] = row
    end

    local footer = Theme.CreateLabel(frame, "small", "muted")
    footer:SetJustifyH("LEFT")
    self.footer = footer

    self.restoreAll = Widgets.CreateButton(frame, L["Restore All"], function() HiddenItems:RestoreAll() end,
        { width = RESTORE_ALL_WIDTH, height = 22, primary = true })

    self.offset = 0
    self.query = ""
    self.searchOn = false
    self.frame = frame
    if ns.SharedWindow and ns.SharedWindow.KeepSpot then ns.SharedWindow.KeepSpot(frame, "ts.hidden") end
    return frame
end

function HiddenItems:Show(anchor)
    local frame = self:Build()
    self.offset = 0
    self.query = ""
    self.searchOn = false
    if self.search then self.search:SetText("") end
    frame:ClearAllPoints()
    if anchor and anchor.GetRight then
        frame:SetPoint("TOPLEFT", anchor, "TOPRIGHT", 8, 0)
    else
        frame:SetPoint("CENTER")
    end
    frame:Show()
    if ns.Titanforged and ns.Titanforged.Opened then pcall(ns.Titanforged.Opened, ns.Titanforged, frame) end
    self:Refresh()
end

function HiddenItems:Hide()
    if self.frame then self.frame:Hide() end
end

function HiddenItems:IsShown()
    return self.frame ~= nil and self.frame:IsShown()
end

function HiddenItems:Toggle(anchor)
    if self:IsShown() then self:Hide() else self:Show(anchor) end
end

function HiddenItems:Scroll(step)
    local total = #(self:Listed())
    local most = math.max(0, total - ROWS)
    self.offset = math.max(0, math.min(most, (self.offset or 0) + (step or 0)))
    self:Refresh()
end

--- Restore All: every hidden item goes back on the Sell tab.
function HiddenItems:RestoreAll()
    if not (ns.Posting and ns.Posting.GetIgnored) then return end
    for _, entry in ipairs(ns.Posting:GetIgnored()) do
        ns.Posting:SetIgnored(entry.itemID, false)
    end
    self:Refresh()
end

function HiddenItems:Refresh()
    if not (self.frame and self.frame:IsShown()) then return end
    local items, hidden = self:Listed()
    local most = math.max(0, #items - ROWS)
    if (self.offset or 0) > most then self.offset = most end
    local searching = (self.query or "") ~= ""

    -- The search comes with a list longer than the window, decided as it
    -- opens: it never leaves while the window is up, so restoring item by
    -- item never moves the rows under the mouse.
    self.searchOn = self.searchOn or hidden > ROWS or searching
    local search = self.search
    search:SetShown(self.searchOn)
    self.list:ClearAllPoints()
    self.list:SetPoint("TOPLEFT", self.searchOn and search or self.title, "BOTTOMLEFT", 0, -8)
    self.list:SetPoint("RIGHT", self.frame, "RIGHT", -INSET, 0)

    -- As tall as the whole list needs, not the search's matches, so typing
    -- never resizes the window. The bar's strip comes and stays with the
    -- search, so the buttons never slide sideways.
    local shown = math.max(1, math.min(ROWS, hidden))
    local strip = self.searchOn and BAR_WIDTH + 2 or 0
    -- Restore as wide as its word in the text size in use, so the longer
    -- languages are never cut short.
    local restoreWidth = FitWidth(self.rows[1].restore, BUTTON_WIDTH)
    for index, row in ipairs(self.rows) do
        local entry = items[(self.offset or 0) + index]
        row:SetPoint("RIGHT", self.list, "RIGHT", -strip, 0)
        row.restore:SetWidth(restoreWidth)
        if entry then
            row.itemID = entry.itemID
            row.name:SetText(HiddenItems.Name(entry))
            row.name:SetTextColor(Theme.Unpack("text"))
            row.restore:Show()
            row:Show()
        elseif index == 1 and #items == 0 then
            row.itemID = nil
            row.name:SetText(hidden == 0 and L["Nothing is hidden."] or L["Nothing matches that search."])
            row.name:SetTextColor(Theme.Unpack("muted"))
            row.restore:Hide()
            row:Show()
        else
            row.itemID = nil
            row:Hide()
        end
    end
    self.list:SetHeight(shown * ROW_HEIGHT)

    -- The names keep the room they had before the bar and a longer word
    -- on Restore took some of it.
    self.frame:SetWidth(WIDTH + strip + (restoreWidth - BUTTON_WIDTH))

    -- The bar follows the list. Its new ends move its old place, and that
    -- must not pull the list along: a new search, or the window opened
    -- again, starts at the top.
    local bar = self.bar
    self.placingBar = true
    bar:SetMinMaxValues(0, most)
    bar:SetValue(self.offset or 0)
    self.placingBar = false
    bar:SetShown(most > 0)
    if most > 0 then
        bar:SetThumbHeight(math.max(20, math.floor(shown * ROW_HEIGHT * ROWS / #items)))
    end

    self.footer:ClearAllPoints()
    self.footer:SetPoint("TOPLEFT", self.list, "BOTTOMLEFT", 0, -12)
    self.footer:SetText(L.Format("%d hidden", hidden))
    self.restoreAll:ClearAllPoints()
    self.restoreAll:SetPoint("RIGHT", self.list, "RIGHT", 0, 0)
    self.restoreAll:SetPoint("TOP", self.list, "BOTTOM", 0, -8)
    self.restoreAll:SetWidth(FitWidth(self.restoreAll, RESTORE_ALL_WIDTH))
    self.restoreAll:SetShown(hidden > 1 and not searching)

    local ok, titleHeight = pcall(self.title.GetStringHeight, self.title)
    titleHeight = ok and type(titleHeight) == "number" and titleHeight > 0 and titleHeight or 16
    local searchHeight = 0
    if self.searchOn then
        searchHeight = search:GetHeight()
        searchHeight = (type(searchHeight) == "number" and searchHeight or 22) + 8
    end
    self.frame:SetHeight(math.ceil(22 + titleHeight + searchHeight + 8 + shown * ROW_HEIGHT + 8 + 22 + 16))
end
