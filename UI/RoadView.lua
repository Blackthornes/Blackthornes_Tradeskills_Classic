-- Blackthornes Tradeskills -- UI/RoadView.lua
-- Road to 300 on the Level Up tab (the owner said build it, 2026-10-20,
-- from a mockup): one profession's way up as steps, from Logic/RoadPlan.lua.
--
-- A dark glass row a step, the one to do now in gold with a gold edge,
-- the ones passed ticked and dim, at the foot of the list. Above: the profession, its skill, which
-- step and a meter of the steps. Below: what the rest costs, what the
-- bags and bank take off, and Queue All. The plan is asked for only while
-- this view shows, and worked out again only when its key moves.

local _, ns = ...
local L = ns.L or setmetatable({ Format = string.format }, { __index = function(_, key) return key end })

local RoadView = ns.NewModule("RoadView")

local Theme = ns.Theme
local Widgets = ns.Widgets
local Util = ns.Util

local ROW_HEIGHT = 46
-- Room on the right of a row for its buttons: Skip, Show the Way, Queue Step.
local RIGHT_WIDTH = 290
local METER_HEIGHT = 6

local state = { line = nil }

-- The game's own tick, since the font has no check mark.
local CHECK = "|TInterface\\RaidFrame\\ReadyCheck-Ready:12:12|t"
local widgets = {}

-- Fishing's rows: the pole for a fish row, the lure line in the warn yellow.
local FISHING_POLE = 6256
local function WarnCode()
    local c = Theme.colors and Theme.colors.warn or { 0.910, 0.757, 0.353 }
    return ("|cff%02x%02x%02x"):format(math.floor(c[1] * 255 + 0.5), math.floor(c[2] * 255 + 0.5),
        math.floor(c[3] * 255 + 0.5))
end

local function TierColorCode(tier)
    local skillUp = ns.SkillUp
    if skillUp and skillUp.GetTierColorCode then
        local ok, code = pcall(skillUp.GetTierColorCode, skillUp, tier)
        if ok and type(code) == "string" then return code end
    end
    return "|cffffffff"
end

local function Picked()
    local list = ns.RoadPlan:Professions()
    for _, profession in ipairs(list) do
        if profession.line == state.line then return profession, list end
    end
    return list[1], list
end

--- Fit a button to its words, as the other tabs do. The house button keeps
--- its words in `button.label` (it has no GetFontString), measured drawn in
--- full and at the font size, so "Show the Way" never ends in "...".
function RoadView.Fit(button)
    local label = button.label or (button.GetFontString and button:GetFontString())
    local width = label and Theme.TextWidth and Theme.TextWidth(label)
    local text = label and label.GetText and label:GetText()
    if Theme.MeasureText and type(text) == "string" then
        local ok, measured = pcall(Theme.MeasureText, "small", text)
        if ok and type(measured) == "number" then width = math.max(width or 0, measured) end
    end
    if type(width) == "number" and width > 0 then
        button:SetWidth(math.max(button:GetWidth() or 0, math.ceil(width + 20)))
    end
end
local Fit = RoadView.Fit

--- Wide enough for the longest choice, so German never ends in "...".
function RoadView.PickByWidth()
    local width = 120
    if Theme.MeasureText then
        for _, text in ipairs({ L["Lowest Cost"], L["Lowest After Selling"], L["Fewest Materials"],
            L["No Auction House"] }) do
            local ok, measured = pcall(Theme.MeasureText, "small", text)
            if ok and type(measured) == "number" then width = math.max(width, math.ceil(measured + 30)) end
        end
    end
    return width
end

--------------------------------------------------------------------------------
-- Rows
--------------------------------------------------------------------------------

local function CreateRow(row)
    row.icon = Theme.CreateItemIcon(row, 16)
    row.icon:SetPoint("TOPLEFT", 8, -5)

    row.name = Theme.CreateLabel(row, "small", "text")
    row.name:SetPoint("TOPLEFT", 30, -6)

    row.chip = Theme.CreateLabel(row, "tiny", "accent")
    row.chip:SetPoint("LEFT", row.name, "RIGHT", 8, 0)
    row.chipBack = row:CreateTexture(nil, "ARTWORK")
    row.chipBack:SetPoint("TOPLEFT", row.chip, "TOPLEFT", -4, 2)
    row.chipBack:SetPoint("BOTTOMRIGHT", row.chip, "BOTTOMRIGHT", 4, -2)
    row.chipBack:SetColorTexture(Theme.Unpack("glassActive"))

    row.range = Theme.CreateLabel(row, "tiny", "muted", "RIGHT")
    row.range:SetPoint("TOPRIGHT", row, "TOPRIGHT", -130, -7)

    row.cost = Theme.CreateLabel(row, "small", "text", "RIGHT")
    row.cost:SetPoint("TOPRIGHT", row, "TOPRIGHT", -12, -6)
    row.cost:SetWidth(90)

    row.cells = {}
    row.cells.lines = Theme.CreateLabel(row, "tiny", "muted")
    row.cells.lines:SetPoint("TOPLEFT", 30, -22)
    row.cells.lines:SetPoint("RIGHT", row, "RIGHT", -RIGHT_WIDTH, 0)
    row.cells.lines:SetWordWrap(true)
    row.cells.lines:SetJustifyV("TOP")

    row.queue = Widgets.CreateButton(row, L["Queue Step"], function()
        if row.data then RoadView:QueueStep(row.data) end
    end, { width = 80, height = 18 })
    Fit(row.queue)
    row.queue:SetPoint("TOPRIGHT", row, "TOPRIGHT", -12, -22)

    row.way = Widgets.CreateButton(row, L["Take Me There"], function()
        local profession = Picked()
        if row.data and profession then
            ns.RoadPlan:ShowTheWay(row.data, profession.line, profession.name)
        end
    end, { width = 80, height = 18 })
    Fit(row.way)

    -- Skip (2026-11-26): off this character's road; the road picks the next.
    row.skip = Widgets.CreateButton(row, L["Skip"], function()
        if row.data then RoadView:SkipStep(row.data) end
    end, { width = 44, height = 18 })
    Fit(row.skip)
end

local function UpdateRow(row, step)
    local profession = Picked()
    local texts = ns.RoadPlan.Texts(step, profession and profession.name or "", ns.RoadPlan.Level(),
        profession and profession.line)
    local plan = RoadView.plan
    local current = plan and plan.steps[plan.current] == step

    if step.kind == "craft" and step.outputItemID then
        Theme.SetItemIcon(row.icon, step.outputItemID)
        row.icon:Show()
    elseif step.kind == "fish" then
        Theme.SetItemIcon(row.icon, FISHING_POLE)
        row.icon:Show()
    elseif step.how and step.how.kind == "book" and step.how.item then
        Theme.SetItemIcon(row.icon, step.how.item)
        row.icon:Show()
    else
        row.icon:Hide()
    end

    local title = texts.title
    if step.done then
        title = CHECK .. " " .. title
        row.name:SetTextColor(Theme.Unpack("dim"))
    elseif step.kind == "craft" then
        title = TierColorCode(step.tier or (step.orange and "optimal") or "medium") .. title .. "|r"
        row.name:SetTextColor(Theme.Unpack("text"))
    else
        row.name:SetTextColor(Theme.Unpack(current and "accentHi" or "accent"))
    end
    row.name:SetText(title)

    row.chip:SetText(texts.chip or "")
    row.chip:SetShown(texts.chip ~= nil)
    row.chipBack:SetShown(texts.chip ~= nil)
    if step.locked then row.chip:SetTextColor(Theme.Unpack("loss")) else row.chip:SetTextColor(Theme.Unpack("accent")) end

    row.range:SetText(texts.range or "")

    if step.done then
        row.cost:SetText(L["Done"])
        row.cost:SetTextColor(Theme.Unpack("dim"))
    else
        row.cost:SetTextColor(Theme.Unpack("text"))
        if step.kind == "fish" then
            -- Fishing costs time, not gold: the lures go in the footer.
            row.cost:SetText("")
        elseif step.how and step.cost == nil then
            -- A rank taught at the end of a quest: its price isn't known.
            row.cost:SetText("")
        else
            Theme.SetMoneyText(row.cost, step.cost or 0, { short = true })
        end
    end

    local shown = {}
    for i, line in ipairs(texts.lines) do shown[i] = line end
    if texts.tip then shown[#shown + 1] = WarnCode() .. texts.tip .. "|r" end
    local text = table.concat(shown, "\n")
    local lines = row.cells.lines
    lines:SetText(text)
    local ok, height = pcall(lines.GetStringHeight, lines)
    lines.rowNeed = 22 + (ok and type(height) == "number" and height or 12) + 4
    lines.rowNeedText = text

    local place = not step.done and ns.RoadPlan:PlaceFor(step, profession and profession.line)
    row.queue:SetShown(not step.done and step.kind == "craft")
    row.way:ClearAllPoints()
    if row.queue:IsShown() then
        row.way:SetPoint("TOPRIGHT", row.queue, "TOPLEFT", -6, 0)
    else
        row.way:SetPoint("TOPRIGHT", row, "TOPRIGHT", -12, -22)
    end
    row.way:SetShown(place ~= nil and place ~= false)
    RoadView.PlaceSkip(row, not step.done and step.kind == "craft" and step.recipeID ~= nil)
end

--- Skip sits left of the row's other buttons, on a craft step still to do.
function RoadView.PlaceSkip(row, show)
    local skip = row.skip
    if not skip then return end
    skip:ClearAllPoints()
    skip:SetShown(show)
    if not show then return end
    local left = (row.way:IsShown() and row.way) or (row.queue:IsShown() and row.queue) or nil
    if left then
        skip:SetPoint("TOPRIGHT", left, "TOPLEFT", -6, 0)
    else
        skip:SetPoint("TOPRIGHT", row, "TOPRIGHT", -12, -22)
    end
end

--- A step's right-click menu (the house row menu), the usual action
--- first: Queue Step, Show the Way, then Skip This Recipe (a player asked,
--- the owner said build it, 2026-11-12). Only a craft step still to do.
function RoadView.StepMenu(step)
    if type(step) ~= "table" or step.done or step.kind ~= "craft" or not step.recipeID then return nil end
    local profession = Picked()
    local lines = {}
    lines[#lines + 1] = { text = L["Queue Step"], run = function() RoadView:QueueStep(step) end }
    local place = ns.RoadPlan:PlaceFor(step, profession and profession.line)
    if place then
        lines[#lines + 1] = { text = L["Take Me There"], run = function()
            ns.RoadPlan:ShowTheWay(step, profession.line, profession.name)
        end }
    end
    lines[#lines + 1] = { text = L["Skip This Recipe"], run = function()
        RoadView:SkipStep(step)
    end }
    return lines
end

--- Skip This Recipe: the road leaves it out and picks the next one.
function RoadView:SkipStep(step)
    if not (step and step.recipeID) then return end
    if ns.RoadPlan:Skip(step.recipeID, step.name) and self.built then self:Refresh() end
end

--- Bring Back: every skipped recipe of the profession shown comes back.
function RoadView:ShowAll()
    local profession = Picked()
    if not profession then return end
    ns.RoadPlan:ShowAllOn(profession.line)
    if self.built then self:Refresh() end
end

--- "Skipped: Copper Chain Belt, Rough Boomstick.", or nil with none.
-- @param names  the skipped recipes' names
function RoadView.SkippedText(names)
    if type(names) ~= "table" or #names == 0 then return nil end
    return L.Format("Skipped: %s.", table.concat(names, ", "))
end

--- The names of the recipes skipped on a profession, by its Classic line.
function RoadView.SkippedNames(line)
    local names = {}
    for _, recipeID in ipairs(ns.RoadPlan:SkippedOn(line)) do
        local name = ns.RoadPlan.SkippedName and ns.RoadPlan:SkippedName(recipeID)
        local record = ns.RecipeBook and ns.RecipeBook.Get and ns.RecipeBook:Get(recipeID)
        names[#names + 1] = (record and record.name) or name or tostring(recipeID)
    end
    return names
end

--------------------------------------------------------------------------------
-- Build
--------------------------------------------------------------------------------

-- A stop's plain and gold button, both in the one place.
local function PlacePair(pair, right, gap)
    for _, button in pairs({ pair.off, pair.on }) do
        button:ClearAllPoints()
        button:SetPoint("RIGHT", right, "LEFT", gap, 0)
    end
end

function RoadView:Build(view)
    local toolbar = CreateFrame("Frame", nil, view)
    toolbar:SetPoint("TOPLEFT", 8, -8)
    toolbar:SetPoint("TOPRIGHT", -8, -8)
    toolbar:SetHeight(24)

    widgets.dropdown = Widgets.CreateDropdown(toolbar, {}, function(value)
        state.line = value
        if widgets.list then widgets.list:ScrollToTop() end
        RoadView:Refresh()
    end, { width = 150 })
    widgets.dropdown:SetPoint("LEFT", 0, 0)

    widgets.heading = Theme.CreateLabel(toolbar, "normal", "accent")
    widgets.heading:SetPoint("LEFT", widgets.dropdown, "RIGHT", 14, 0)

    widgets.stepOf = Theme.CreateLabel(toolbar, "small", "muted", "RIGHT")
    widgets.stepOf:SetPoint("RIGHT", 0, 0)

    -- Pick By (the owner, 2026-10-27): lowest cost or real cost.
    widgets.pickBy = Widgets.CreateDropdown(toolbar, {
        { text = L["Lowest Cost"], value = "lowest" },
        { text = L["Lowest After Selling"], value = "real" },
        { text = L["Fewest Materials"], value = "fewest" },
        { text = L["No Auction House"], value = "noah" },
    }, function(value)
        RoadView:SetPickBy(value)
    end, { width = RoadView.PickByWidth() })
    widgets.pickBy:SetPoint("RIGHT", widgets.stepOf, "LEFT", -14, 0)
    widgets.pickByLabel = Theme.CreateLabel(toolbar, "small", "text", "RIGHT")
    widgets.pickByLabel:SetPoint("RIGHT", widgets.pickBy, "LEFT", -6, 0)
    widgets.pickByLabel:SetText(L["Pick By:"])

    -- Stop At (2026-11-26): where the road ends. The stop picked is the
    -- gold button; each stop has a plain and a gold one, one shown.
    widgets.stops = {}
    local right = widgets.pickByLabel
    local stops = ns.RoadPlan and ns.RoadPlan.STOPS or { 150, 225, 300 }
    local function StopPair(text, onClick)
        local pair = {}
        for _, primary in ipairs({ false, true }) do
            local button = Widgets.CreateButton(toolbar, text, onClick,
                { width = 38, height = 20, primary = primary })
            pair[primary and "on" or "off"] = button
        end
        pair.on:Hide()
        return pair
    end
    for index = #stops, 1, -1 do
        local stop = stops[index]
        local pair = StopPair(tostring(stop), function() RoadView:SetStopAt(stop) end)
        PlacePair(pair, right, index == #stops and -16 or -4)
        widgets.stops[stop] = pair
        right = pair.off
    end
    -- The skill a cooldown craft needs (2026-12-26), between 225 and 300 on
    -- the professions that have one; ShowStops names and places it.
    widgets.cooldownStop = StopPair("", function() RoadView:SetStopAt(widgets.cooldownStop.stop) end)
    PlacePair(widgets.cooldownStop, widgets.stops[300].off, -4)
    widgets.stopLabel = Theme.CreateLabel(toolbar, "small", "text", "RIGHT")
    widgets.stopLabel:SetPoint("RIGHT", right, "LEFT", -6, 0)
    widgets.stopLabel:SetText(L["Stop At:"])

    -- The specialty line (2026-11-25): shown only while the character has
    -- no specialty yet and the road left a specialty's recipes off.
    widgets.toolbar = toolbar
    widgets.note = Theme.CreateLabel(view, "small", "muted")
    widgets.note:SetPoint("TOPLEFT", toolbar, "BOTTOMLEFT", 0, -6)
    widgets.note:SetPoint("TOPRIGHT", toolbar, "BOTTOMRIGHT", 0, -6)
    widgets.note:SetWordWrap(true)
    widgets.note:Hide()

    -- The meter: one piece a step, gold up to the step to do now.
    local meter = CreateFrame("Frame", nil, view)
    meter:SetPoint("TOPLEFT", toolbar, "BOTTOMLEFT", 0, -6)
    meter:SetPoint("TOPRIGHT", toolbar, "BOTTOMRIGHT", 0, -6)
    meter:SetHeight(METER_HEIGHT)
    widgets.meter = meter
    widgets.pieces = {}

    local footer = CreateFrame("Frame", nil, view)
    footer:SetPoint("BOTTOMLEFT", 8, 8)
    footer:SetPoint("BOTTOMRIGHT", -8, 8)
    footer:SetHeight(40)

    widgets.queueAll = Widgets.CreateButton(footer, L.Format("Queue To %d", 300), function()
        local count = ns.RoadPlan:QueueAll(RoadView.plan)
        ns.Print(L.Format("%d queued", count))
    end, { width = 100, height = 24, primary = true })
    Fit(widgets.queueAll)
    widgets.queueAll:SetPoint("RIGHT", 0, 0)

    widgets.totalLabel = Theme.CreateLabel(footer, "normal", "text")
    widgets.totalLabel:SetPoint("TOPLEFT", 0, -2)
    widgets.totalLabel:SetText(L["To 300:"])
    widgets.total = Theme.CreateLabel(footer, "normal", "text")
    widgets.total:SetPoint("LEFT", widgets.totalLabel, "RIGHT", 8, 0)

    -- Bring Back brings back the recipes skipped on this road.
    widgets.showAll = Widgets.CreateButton(footer, L["Bring Back"], function()
        RoadView:ShowAll()
    end, { width = 80, height = 24 })
    Fit(widgets.showAll)
    widgets.showAll:SetPoint("RIGHT", widgets.queueAll, "LEFT", -8, 0)
    widgets.showAll:Hide()

    widgets.saved = Theme.CreateLabel(footer, "small", "muted")
    widgets.saved:SetPoint("TOPLEFT", widgets.totalLabel, "BOTTOMLEFT", 0, -4)
    widgets.saved:SetPoint("RIGHT", widgets.queueAll, "LEFT", -12, 0)
    widgets.saved:SetWordWrap(true)

    local well = CreateFrame("Frame", nil, view)
    well:SetPoint("TOPLEFT", meter, "BOTTOMLEFT", 0, -8)
    well:SetPoint("BOTTOMRIGHT", footer, "TOPRIGHT", 0, 8)
    if Theme.Recess then Theme.Recess(well) end

    widgets.list = Widgets.CreateScrollList(well, {
        rowHeight = ROW_HEIGHT,
        createRow = CreateRow,
        updateRow = UpdateRow,
        menu = RoadView.StepMenu,
        isSelected = function(step)
            local plan = RoadView.plan
            return plan ~= nil and plan.current ~= nil and plan.steps[plan.current] == step
        end,
    })
    widgets.list:SetAllPoints(well)

    widgets.empty = Theme.CreateLabel(well, "small", "muted", "CENTER")
    widgets.empty:SetPoint("CENTER")
    widgets.empty:SetWidth(360)
    widgets.empty:SetWordWrap(true)

    self.built = true
end

local function DrawMeter(plan)
    local meter, pieces = widgets.meter, widgets.pieces
    local steps = plan and plan.steps or {}
    local width = meter:GetWidth()
    if type(width) ~= "number" or width <= 0 then width = 600 end
    local count = #steps
    local gap = 2
    local each = count > 0 and (width - gap * (count - 1)) / count or 0
    for index = 1, math.max(count, #pieces) do
        local piece = pieces[index]
        if index <= count then
            if not piece then
                piece = meter:CreateTexture(nil, "ARTWORK")
                pieces[index] = piece
            end
            piece:ClearAllPoints()
            piece:SetPoint("TOPLEFT", (index - 1) * (each + gap), 0)
            piece:SetSize(math.max(1, each), METER_HEIGHT)
            local key = steps[index].done and "metal"
                or (index == plan.current and "accentHi")
                or "border"
            piece:SetColorTexture(Theme.Unpack(key))
            piece:Show()
        elseif piece then
            piece:Hide()
        end
    end
end

function RoadView:Refresh()
    if not self.built then return end
    local profession, list = Picked()

    local options = {}
    for _, entry in ipairs(list) do options[#options + 1] = { text = entry.name, value = entry.line } end
    widgets.dropdown:SetOptions(options)
    state.line = profession and profession.line or nil
    widgets.dropdown:SetValue(state.line)

    if not profession then
        self.plan = nil
        RoadView:PlaceNote(nil)
        widgets.heading:SetText("")
        widgets.stepOf:SetText("")
        widgets.list:SetData({})
        widgets.empty:SetText(L["Learn a profession to see its road."])
        widgets.empty:Show()
        widgets.total:SetText("")
        widgets.saved:SetText("")
        RoadView:ShowStops(nil)
        RoadView:PlaceShowAll(0)
        DrawMeter(nil)
        return
    end

    widgets.heading:SetText(("%s  %d / %d"):format(profession.name:upper(), profession.skill, profession.max))
    widgets.pickBy:SetValue(ns.RoadPlan.PickBy())
    local fishing = profession.line == ns.RoadPlan.FISHING
    widgets.pickBy:SetShown(not fishing)
    widgets.pickByLabel:SetShown(not fishing)
    widgets.queueAll:SetShown(not fishing)
    RoadView:ShowStops(not fishing and ns.RoadPlan.StopFor(profession.skill,
        ns.RoadPlan.StopAt(profession.line)) or nil, profession.skill, profession.line)

    local plan = ns.RoadPlan:Get(profession, function()
        if widgets.list and widgets.list:IsVisible() then RoadView:Refresh() end
    end)
    self.plan = plan
    if not plan then
        widgets.list:SetData({})
        widgets.empty:Hide()
        return
    end

    RoadView:PlaceNote(ns.RoadPlan.SpecialtyNote and ns.RoadPlan.SpecialtyNote(profession.line))
    widgets.list:SetData(ns.RoadPlan.Listed(plan))
    if plan.current then
        widgets.stepOf:SetText(L.Format("Step %d of %d", plan.current, #plan.steps))
    else
        widgets.stepOf:SetText("")
    end
    DrawMeter(plan)

    if plan.stuck then
        widgets.empty:SetText(#plan.steps == 0 and RoadView.StuckLine(plan) or "")
        widgets.empty:SetShown(#plan.steps == 0)
    else
        widgets.empty:Hide()
    end

    if plan.fishing then
        widgets.totalLabel:SetText(L["To 300:"])
        widgets.total:SetText(RoadView.FishFoot(plan))
    else
        widgets.totalLabel:SetText(RoadView.TotalText(plan))
        widgets.total:SetText("")
        widgets.queueAll:SetText(L.Format("Queue To %d", plan.stop or 300))
        Fit(widgets.queueAll)
    end
    local names = RoadView.SkippedNames(profession.line)
    widgets.saved:SetText(RoadView.FootText(plan, names))
    self:PlaceShowAll(#names)
end

--- The specialty line under the header, or none; the meter moves down
--- under it while it shows.
function RoadView:PlaceNote(text)
    local note, meter, toolbar = widgets.note, widgets.meter, widgets.toolbar
    if not (note and meter and toolbar) then return end
    note:SetText(text or "")
    note:SetShown(text ~= nil)
    meter:ClearAllPoints()
    local above = text and note or toolbar
    meter:SetPoint("TOPLEFT", above, "BOTTOMLEFT", 0, -6)
    meter:SetPoint("TOPRIGHT", above, "BOTTOMRIGHT", 0, -6)
end

--- Show All shows only while this road has a skipped recipe; the footer's
--- words make room for it.
function RoadView:PlaceShowAll(skipped)
    local show = (skipped or 0) > 0
    widgets.showAll:SetShown(show)
    widgets.saved:ClearAllPoints()
    widgets.saved:SetPoint("TOPLEFT", widgets.totalLabel, "BOTTOMLEFT", 0, -4)
    local anchor = show and widgets.showAll
        or (widgets.queueAll:IsShown() and widgets.queueAll) or nil
    if anchor then
        widgets.saved:SetPoint("RIGHT", anchor, "LEFT", -12, 0)
    else
        widgets.saved:SetPoint("RIGHT", widgets.saved:GetParent(), "RIGHT", 0, 0)
    end
end

--- The footer: "To 225: 14 crafts, about 4g 21s".
function RoadView.TotalText(plan)
    local money = Util.FormatMoney(plan.total or 0, { short = true })
    if plan.crafts == 1 then return L.Format("To %d: 1 craft, about %s", plan.stop or 300, money) end
    return L.Format("To %d: %d crafts, about %s", plan.stop or 300, plan.crafts or 0, money)
end

--- Stop At's buttons: the stop the road walks to in gold, a stop the skill
--- has passed greyed out. nil hides them (fishing, no profession).
-- @param line  the Classic skill line, for its cooldown stop
function RoadView:ShowStops(stop, skill, line)
    if not widgets.stops then return end
    widgets.stopLabel:SetShown(stop ~= nil)
    local function Show(pair, value)
        local picked = stop ~= nil and value == stop
        pair.on:SetShown(picked)
        pair.off:SetShown(stop ~= nil and value ~= nil and not picked)
        if value and pair.off.SetEnabledState then pair.off:SetEnabledState((skill or 0) < value) end
    end
    for value, pair in pairs(widgets.stops) do Show(pair, value) end

    local extra = widgets.cooldownStop
    local value, row
    if stop then value, row = ns.RoadPlan.CooldownStop(line) end
    extra.stop = value
    if value then
        for _, button in pairs({ extra.off, extra.on }) do
            button:SetText(tostring(value))
            button.tooltipText = row.tip
        end
    end
    Show(extra, value)
    PlacePair(widgets.stops[225], (value and extra or widgets.stops[300]).off, -4)
end

--- Stop At: save the choice and work the road out again.
function RoadView:SetStopAt(value)
    value = tonumber(value)
    if not value then return end
    local profession = Picked()
    ns.RoadPlan.SetStop(profession and profession.line, value)
    if self.built then self:Refresh() end
end

--- Fishing's footer: "about 4 hours of fishing, 1g 25s".
function RoadView.FishFoot(plan)
    local hours = ns.RoadPlan.FishHours(plan)
    local money = Util.FormatMoney(plan.total or 0, { short = true })
    if hours == 1 then return L.Format("about 1 hour of fishing, %s", money) end
    return L.Format("about %d hours of fishing, %s", hours, money)
end

--- Where the road stops and the way past it.
function RoadView.StuckLine(plan)
    local text = ns.RoadPlan and ns.RoadPlan.StuckText and ns.RoadPlan.StuckText(plan)
    return text or L.Format("Nothing found to level past %d yet.", plan.stuck)
end

--- The footer's second line: what you own takes off, or where it stops,
--- and with Lowest After Selling what selling the crafts brings back.
function RoadView.FootText(plan, skipped)
    local lines = {}
    if (plan.saved or 0) > 0 then
        lines[#lines + 1] = L.Format("What you own already takes off %s.",
            Util.FormatMoney(plan.saved, { short = true }))
    end
    -- Where the road stops, and the way past it, shows even when what you
    -- own took something off (it used to hide behind that line).
    if plan.stuck then lines[#lines + 1] = RoadView.StuckLine(plan) end
    if plan.pickBy == "real" and (plan.back or 0) > 0 then
        lines[#lines + 1] = L.Format("Selling what you make brings back about %s.",
            Util.FormatMoney(plan.back, { short = true }))
    end
    local skippedText = RoadView.SkippedText(skipped)
    if skippedText then lines[#lines + 1] = skippedText end
    return table.concat(lines, "\n")
end

--- Pick By: save the choice and work the road out again.
function RoadView:SetPickBy(value)
    local known = ns.RoadPlan and ns.RoadPlan.PICK_BY or { lowest = true, real = true }
    value = known[value] and value or "lowest"
    if ns.Config then ns.Config:Set("roadPickBy", value) end
    if self.built then self:Refresh() end
end

--- Queue Step, with a line in chat.
function RoadView:QueueStep(step)
    if not ns.RoadPlan:QueueStep(step, self.plan) then return end
    if ns.RoadPlan.StillToLearn(step) then
        ns.Print(L.Format("You don't know %s yet, so its materials went on your list to buy. It goes in your queue once you learn it.", step.name))
    else
        ns.Print(L.Format("queued %dx %s", step.crafts, step.name))
    end
end

--- Open on a profession, by its Classic skill line.
function RoadView:Pick(line)
    state.line = line
    if self.built then self:Refresh() end
end
