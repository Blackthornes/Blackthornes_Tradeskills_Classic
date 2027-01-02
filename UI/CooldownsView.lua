-- Blackthornes Tradeskills -- UI/CooldownsView.lua
-- The Characters tab's Cooldowns view: every character's craft cooldowns in
-- one list. Ready ones come first (the character playing leads), then the
-- shortest wait.
--
-- What it shows is what Logic/Cooldowns.lua keeps; nothing is saved here.
-- While it is on screen one timer waits until the next time shown reads
-- differently, and then only the time cells are written again. The list is
-- drawn again only when a cooldown comes ready or what is kept changes.

local _, ns = ...
local L = ns.L or setmetatable({ Format = string.format }, { __index = function(_, key) return key end })

-- Headings and tab words in Title Case under the glass look (Core/Util.lua).
local Titled = ns.Util.Titled or function(text) return text end

local Theme = ns.Theme
local Widgets = ns.Widgets

local View = {}
ns.CooldownsView = View

local ROW_HEIGHT = 26
local ICON_SIZE = 18
-- Where the columns start. The time column grows to fit its longest words
-- (Larger text, German), and the two after it move along.
local TIME_X = 14
local ICON_X = 140
local NAME_GAP = 26
local WHO_GAP = 270

local state = { search = "", nameX = ICON_X + NAME_GAP, whoX = ICON_X + WHO_GAP, iconX = ICON_X }
local widgets = {}

--------------------------------------------------------------------------------
-- What to show
--------------------------------------------------------------------------------

--- The spell whose icon a row wears. Crafts that share one cooldown are one
--- row, so it is the lowest of theirs: the same icon every time.
local function IconSpell(group)
    local lowest
    for _, id in ipairs(group.ids or {}) do
        local spellID = tonumber(tostring(id):match("^spell:(%d+)$"))
        if spellID and (not lowest or spellID < lowest) then lowest = spellID end
    end
    return lowest or group.recipeID
end

--- Every cooldown of this account's characters, one row each.
local function Collect()
    local rows = {}
    local characters = ns.db and ns.db.characters or {}
    for _, character in ipairs(ns.Cooldowns:All()) do
        local record = characters[character.key] or {}
        for _, group in ipairs(character.groups) do
            local spellID = not group.itemID and IconSpell(group) or nil
            local recipe = spellID and record.recipes and record.recipes[spellID]
            rows[#rows + 1] = {
                character = character.key, who = character.name, isCurrent = character.isCurrent,
                classFile = record.classFile, name = group.group,
                readyAt = group.readyAt, ready = group.ready,
                spell = spellID, item = group.itemID,
                makes = type(recipe) == "table" and recipe.outputItemID or nil,
            }
        end
    end

    table.sort(rows, function(a, b)
        if a.ready ~= b.ready then return a.ready end
        if a.ready then
            if a.isCurrent ~= b.isCurrent then return a.isCurrent end
        elseif a.readyAt ~= b.readyAt then
            return a.readyAt < b.readyAt
        end
        if a.who ~= b.who then return a.who < b.who end
        if a.name ~= b.name then return a.name < b.name end
        return tostring(a.character) < tostring(b.character)
    end)
    return rows
end

--------------------------------------------------------------------------------
-- Rows
--------------------------------------------------------------------------------

local function CreateRow(row)
    row.time = Theme.CreateLabel(row, "small", "text")
    row.time:SetPoint("LEFT", TIME_X, 0)

    row.icon = Theme.CreateItemIcon(row, ICON_SIZE)
    row.icon:SetPoint("LEFT", state.iconX, 0)

    row.name = Theme.CreateLabel(row, "small", "text")
    row.name:SetPoint("LEFT", state.nameX, 0)
    row.name:SetWidth(state.whoX - state.nameX - 14)

    -- Laid out by both ends: a long name wraps and its row grows.
    row.who = Theme.CreateLabel(row, "small", "text")
    row.who:SetPoint("LEFT", state.whoX, 0)
    row.who:SetPoint("RIGHT", row, "RIGHT", -8, 0)
    row.cells = { who = row.who }
end

local function PaintTime(row, entry)
    row.time:SetText(entry.ready and L["Ready"] or ns.Cooldowns.LeftText(entry.readyAt - time()))
    row.time:SetTextColor(Theme.Unpack(entry.ready and "profit" or "text"))
end

local function UpdateRow(row, entry)
    PaintTime(row, entry)

    if entry.item then
        Theme.SetItemIcon(row.icon, entry.item)
    else
        Theme.SetSpellIcon(row.icon, entry.spell)
        -- The game gave no icon for the craft: what it makes stands in.
        if entry.makes and not row.icon:IsShown() then Theme.SetItemIcon(row.icon, entry.makes) end
    end

    Theme.SetRowName(row.name, entry.name)
    Theme.SetItemNameColor(row.name, entry.item, "text")

    Theme.SetRowName(row.who, entry.isCurrent and L.Format("%s (you)", entry.who) or entry.who)
    local ClassColor = ns.CharactersTab and ns.CharactersTab.ClassColor
    local color = ClassColor and ClassColor(entry.classFile)
    if color then
        row.who:SetTextColor(color[1], color[2], color[3])
    else
        row.who:SetTextColor(Theme.Unpack("text"))
    end
end

--------------------------------------------------------------------------------
-- Keeping the times right
--------------------------------------------------------------------------------

--- Seconds until a wait reads differently: its minutes, or its hours once it
--- is shown in days (Cooldowns.LeftText).
local function UntilChange(left)
    return left % (left >= 86400 and 3600 or 60) + 1
end

local function Schedule()
    state.clock = (state.clock or 0) + 1
    local now, soonest = time(), nil
    for _, entry in ipairs(state.all or {}) do
        if not entry.ready then
            local wait = UntilChange(math.max(0, entry.readyAt - now))
            if not soonest or wait < soonest then soonest = wait end
        end
    end
    if not soonest then return end

    local clock = state.clock
    C_Timer.After(soonest, function()
        if state.clock == clock then View.Tick() end
    end)
end

--- Write the times again. Stops while nobody can see the list; showing it
--- starts it again.
function View.Tick()
    if not widgets.list or not widgets.list:IsVisible() then return end

    if state.version ~= ns.Cooldowns.version then return View.Refresh() end
    local now = time()
    for _, entry in ipairs(state.all or {}) do
        -- One came ready, so it moves to the top.
        if not entry.ready and entry.readyAt <= now then return View.Refresh() end
    end

    for _, row in ipairs(widgets.list.rows) do
        if row.data then PaintTime(row, row.data) end
    end
    Schedule()
end

--- What is kept changed (Logic/Cooldowns.lua): drawn once for a burst.
function View.Changed()
    if state.queued or not widgets.list or not widgets.list:IsVisible() then return end
    state.queued = true
    C_Timer.After(0.2, function()
        state.queued = false
        if widgets.list:IsVisible() then View.Refresh() end
    end)
end

--------------------------------------------------------------------------------
-- The view
--------------------------------------------------------------------------------

function View.Refresh()
    if not widgets.list or not ns.db then return end

    local all, rows = Collect(), {}
    state.all, state.version = all, ns.Cooldowns.version

    local search = state.search:lower()
    for _, entry in ipairs(all) do
        if search == "" or entry.name:lower():find(search, 1, true) or entry.who:lower():find(search, 1, true) then
            rows[#rows + 1] = entry
        end
    end
    if widgets.sorter then rows = widgets.sorter:Sort(rows) end
    widgets.list:SetData(rows)

    -- With nothing saved there is nothing to search or sort.
    widgets.search:SetShown(#all > 0)
    widgets.headings:SetShown(#all > 0)

    if #all == 0 then
        widgets.empty:SetText(L["No cooldowns saved yet. Open each character's professions once."])
    elseif #rows == 0 then
        widgets.empty:SetText(L["Nothing matches that search."])
    end
    widgets.empty:SetShown(#rows == 0)
    if Widgets.EmptyAction then
        Widgets.EmptyAction(widgets.empty, #all > 0 and #rows == 0 and L["Clear Search"] or nil,
            function() widgets.search:SetText("") end)
    end

    Schedule()
end

--- Set the columns out so the longest time and its heading fit.
local function PlaceColumns(view)
    local probe = Theme.CreateLabel(view, "small", "text")
    probe:Hide()
    local widest = 0
    local function Fit(text, room)
        probe:SetText(text)
        local width = Theme.TextWidth and Theme.TextWidth(probe)
        if type(width) == "number" then widest = math.max(widest, math.ceil(width) + (room or 0)) end
    end
    local LeftText = ns.Cooldowns.LeftText
    Fit(L["Ready"])
    for _, seconds in ipairs({ 30, 59 * 60, 23 * 3600 + 59 * 60, 29 * 86400 + 23 * 3600 }) do Fit(LeftText(seconds)) end
    Fit(Titled(L["TIME LEFT"]), Widgets.SORT_ARROW_ROOM or 12)

    state.iconX = math.max(ICON_X, TIME_X + widest + 12)
    state.nameX = state.iconX + NAME_GAP
    state.whoX = state.iconX + WHO_GAP
end

--- Fill `view`, a frame covering the whole Characters tab. The top 28 pixels
--- on the left are the tab's view switch.
function View.Build(view)
    PlaceColumns(view)

    local search = Widgets.CreateSearchBox(view, L["Search"], function(text)
        state.search = text or ""
        View.Refresh()
    end)
    search:SetPoint("TOPLEFT", 8, -32)
    search:SetWidth(Widgets.SEARCH_WIDTH or 180)
    widgets.search = search

    local headings = CreateFrame("Frame", nil, view)
    headings:SetHeight(14)
    headings:SetPoint("TOPLEFT", 8, -62)
    headings:SetPoint("TOPRIGHT", view, "TOPRIGHT", -8, -62)
    widgets.headings = headings

    local function Heading(text, x)
        local label = Theme.CreateLabel(headings, "tiny", "dim")
        label:SetPoint("LEFT", x, 0)
        label:SetText(Titled(text))
        return label
    end

    -- Click a heading to sort by it.
    widgets.sorter = Widgets.SortableHeadings and Widgets.SortableHeadings({
        time = Heading(L["TIME LEFT"], TIME_X),
        name = Heading(L["COOLDOWN"], state.nameX),
        who = Heading(L["CHARACTER"], state.whoX),
    }, {
        -- Ready is ready, however long ago: those keep the list's own order.
        time = function(entry) return entry.ready and 0 or entry.readyAt end,
        name = function(entry) return entry.name end,
        who = function(entry) return entry.who end,
    }, function() View.Refresh() end)
    -- Era's headings sort words as words already; Forever's are told which.
    if widgets.sorter and widgets.sorter.SetText then widgets.sorter:SetText({ "name", "who" }) end

    local list = Widgets.CreateScrollList(view, {
        rowHeight = ROW_HEIGHT,
        createRow = CreateRow,
        updateRow = UpdateRow,
    })
    list:SetPoint("TOPLEFT", 8, -78)
    list:SetPoint("BOTTOMRIGHT", view, "BOTTOMRIGHT", -8, 8)
    widgets.list = list

    local empty = Theme.CreateLabel(view, "small", "dim", "CENTER")
    empty:SetPoint("CENTER", list, "CENTER")
    empty:SetWidth(360)
    empty:SetWordWrap(true)
    widgets.empty = empty
    if Widgets.DressEmpty then Widgets.DressEmpty(empty) end

    view:SetScript("OnShow", View.Tick)
end

--- For the tests: the view's state and what it drew.
View._state = state
View._widgets = widgets
