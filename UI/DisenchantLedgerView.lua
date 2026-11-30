-- Blackthornes Tradeskills -- UI/DisenchantLedgerView.lua
-- The Disenchanting tab's Bought and Broken view: what you spent buying
-- items to disenchant, and what they gave (the owner said build it from a
-- mockup, 2026-11-30). The numbers come from Logic/DisenchantLedger.lua.
--
-- Show: and Bought With: picks, four totals (Spent, Got, After the Cut,
-- Profit), one row an item (ITEM, BOUGHT, BROKEN, SPENT, GOT, PROFIT, all
-- sortable), and a side pane with each buy of the item picked (WHEN, PAID,
-- GAVE, PROFIT). Got is priced at today's prices, as the rest of the tab;
-- a buy's hover says what it was worth the day it was broken. Nothing here
-- writes to the save, and nothing runs while the view is hidden.

local _, ns = ...
local L = ns.L or setmetatable({ Format = string.format }, { __index = function(_, key) return key end })

local Theme = ns.Theme
local Widgets = ns.Widgets
local Util = ns.Util

local LedgerView = ns.NewModule("DisenchantLedgerView")

local ROW_HEIGHT = 26
local BUY_ROW_HEIGHT = 30
local DETAIL_WIDTH = 300
local TILE_HEIGHT, TILE_GAP = 46, 8
local GAP = 6
local DAY = 86400

--- Right to left, as the cells are laid out.
LedgerView.COLUMNS = {
    { key = "profit", label = L["PROFIT"], width = 66, money = true },
    { key = "got",    label = L["GOT"],    width = 66, money = true },
    { key = "spent",  label = L["SPENT"],  width = 66, money = true },
    { key = "broken", label = L["BROKEN"], width = 50 },
    { key = "bought", label = L["BOUGHT"], width = 50 },
}

LedgerView.BUY_COLUMNS = {
    { key = "profit", label = L["PROFIT"], width = 56, money = true },
    { key = "gave",   label = L["GAVE"],   width = 72, money = true },
    { key = "paid",   label = L["PAID"],   width = 56, money = true },
}

local state = { period = "all", from = "all", rows = {}, totals = nil, selected = nil, seen = nil }
LedgerView.state = state

local w = {}
local awaitingItemData = false

--------------------------------------------------------------------------------
-- Words
--------------------------------------------------------------------------------

local function Money(copper)
    return Util.FormatMoney(copper or 0, { short = true })
end

--- A profit or loss, in green or red, with its coins.
local function SetProfit(label, copper)
    label:SetText(Money(copper))
    label:SetTextColor(Theme.Unpack(Theme.ProfitColor(copper or 0)))
end

local function NameOf(id)
    local label = Util.GetItemLabel(id) or tostring(id)
    if Util.Uncolored then label = Util.Uncolored(label) or label end
    if type(label) ~= "string" then return tostring(id) end
    return label:match("%[(.-)%]") or label
end
LedgerView.NameOf = NameOf

local function ColorName(label, id)
    local r, g, b = Util.GetItemQualityColor(id)
    if r then
        label:SetTextColor(r, g, b)
    else
        label:SetTextColor(Theme.Unpack("text"))
        awaitingItemData = true
    end
end

--- "Snipe", "Buy One", "Search", or nothing for a mark set by hand.
function LedgerView.FromText(from)
    if from == "snipe" then return L["Snipe"] end
    if from == "quick" then return L["Buy One"] end
    if from == "search" then return L["Search"] end
    return ""
end

--- "1h ago", "yesterday", "2d ago".
function LedgerView.WhenText(at, now)
    now = now or time()
    local age = math.max(0, now - (at or now))
    if age >= DAY and age < 2 * DAY then return L["yesterday"] end
    return Util.FormatAgeAgo(age)
end

--- "98 Strange Dust, 31 Lesser Magic Essence", most first.
function LedgerView.GaveText(got)
    local parts = {}
    for materialID, count in pairs(type(got) == "table" and got or {}) do
        parts[#parts + 1] = { id = materialID, count = count }
    end
    table.sort(parts, function(a, b)
        if a.count ~= b.count then return a.count > b.count end
        return a.id < b.id
    end)
    local words = {}
    for _, part in ipairs(parts) do
        local disenchant = ns.Disenchant
        local name = disenchant and disenchant.MaterialName and disenchant:MaterialName(part.id)
        words[#words + 1] = ("%d %s"):format(part.count, name or NameOf(part.id))
    end
    return table.concat(words, ", ")
end

--------------------------------------------------------------------------------
-- The list
--------------------------------------------------------------------------------

local function PlaceCells(cells, columns, right)
    local x = right or -8
    for _, column in ipairs(columns) do
        local cell = cells[column.key]
        cell:ClearAllPoints()
        cell:SetPoint("RIGHT", cell:GetParent(), "RIGHT", x, 0)
        cell:SetWidth(column.width)
        x = x - column.width - GAP
    end
    return x
end

local function CreateRow(row)
    row.icon = Theme.CreateItemIcon(row, 18)
    row.icon:SetPoint("LEFT", 8, 0)

    row.cells = {}
    for _, column in ipairs(LedgerView.COLUMNS) do
        local justify = column.money and "RIGHT" or "CENTER"
        local cell = Theme.CreateLabel(row, "small", "text", justify)
        cell:SetWordWrap(true)
        row.cells[column.key] = cell
    end
    local left = PlaceCells(row.cells, LedgerView.COLUMNS)

    row.name = Theme.CreateLabel(row, "small", "text")
    row.name:SetPoint("LEFT", 32, 0)
    row.name:SetPoint("RIGHT", row, "RIGHT", left - 12, 0)
    row.name:SetJustifyH("LEFT")
    row.name:SetWordWrap(true)

    -- A small purple dot when any of these were broken at a Salvager.
    local dot = row.CreateTexture and row:CreateTexture(nil, "ARTWORK")
    if type(dot) == "table" then
        dot:SetSize(6, 6)
        dot:SetPoint("RIGHT", row.name, "RIGHT", 8, 0)
        dot:SetColorTexture(Theme.Unpack("way_disenchant"))
        dot:Hide()
        row.salvagerDot = dot
    end
end

local function UpdateRow(row, data)
    Theme.SetItemIcon(row.icon, data.id)
    if Theme.SetRowName then
        Theme.SetRowName(row.name, NameOf(data.id), "small")
    else
        row.name:SetText(NameOf(data.id))
    end
    ColorName(row.name, data.id)
    if row.salvagerDot then row.salvagerDot:SetShown(data.salvager and true or false) end

    local cells = row.cells
    cells.bought:SetText(tostring(data.bought))
    cells.bought:SetTextColor(Theme.Unpack("accent"))
    cells.broken:SetText(tostring(data.broken))
    cells.broken:SetTextColor(Theme.Unpack(data.broken > 0 and "text" or "dim"))
    if data.broken > 0 then
        cells.spent:SetText(Money(data.spent))
        cells.spent:SetTextColor(Theme.Unpack("text"))
        cells.got:SetText(Money(data.got))
        cells.got:SetTextColor(Theme.Unpack("text"))
        SetProfit(cells.profit, data.profit)
    else
        for _, key in ipairs({ "spent", "got", "profit" }) do
            cells[key]:SetText("-")
            cells[key]:SetTextColor(Theme.Unpack("dim"))
        end
    end
end

local function SameRow(a, b)
    return a and b and a.id == b.id
end

--------------------------------------------------------------------------------
-- The side pane
--------------------------------------------------------------------------------

local function CreateBuyRow(row)
    row.cells = {}
    for _, column in ipairs(LedgerView.BUY_COLUMNS) do
        local cell = Theme.CreateLabel(row, "small", "text", "RIGHT")
        cell:SetWordWrap(true)
        row.cells[column.key] = cell
    end
    local left = PlaceCells(row.cells, LedgerView.BUY_COLUMNS)

    row.when = Theme.CreateLabel(row, "small", "text")
    row.when:SetPoint("TOPLEFT", 8, -3)
    row.when:SetPoint("RIGHT", row, "RIGHT", left, 0)
    row.when:SetJustifyH("LEFT")
    row.from = Theme.CreateLabel(row, "tiny", "dim")
    row.from:SetPoint("TOPLEFT", row.when, "BOTTOMLEFT", 0, -1)
    row.from:SetPoint("RIGHT", row, "RIGHT", left, 0)
    row.from:SetJustifyH("LEFT")

    -- "Sold, not broken" spans GAVE and PROFIT.
    row.left = Theme.CreateLabel(row, "small", "dim", "RIGHT")
    row.left:SetPoint("RIGHT", row, "RIGHT", -8, 0)
    row.left:SetPoint("LEFT", row.cells.gave, "LEFT", 0, 0)
    row.left:SetWordWrap(true)
    row.left:SetText(L["Sold, not broken"])
end

local function UpdateBuyRow(row, buy)
    local Ledger = ns.DisenchantLedger
    local broke = tonumber(buy.broke) or 0
    local gone = broke == 0 and (tonumber(buy.left) or 0) > 0
    local soft = gone and "dim" or "text"

    row.when:SetText(LedgerView.WhenText(buy.at))
    row.when:SetTextColor(Theme.Unpack(soft))
    row.from:SetText(LedgerView.FromText(buy.from))

    row.cells.paid:SetText(Money(buy.paid))
    row.cells.paid:SetTextColor(Theme.Unpack(soft))
    row.left:SetShown(gone)
    row.cells.gave:SetShown(not gone)
    row.cells.profit:SetShown(not gone)
    if gone then return end

    if broke > 0 then
        row.cells.gave:SetText(Money(Ledger.GotNow(buy)))
        row.cells.gave:SetTextColor(Theme.Unpack("text"))
        SetProfit(row.cells.profit, Ledger.ProfitOf(buy))
    else
        row.cells.gave:SetText("-")
        row.cells.gave:SetTextColor(Theme.Unpack("dim"))
        row.cells.profit:SetText("-")
        row.cells.profit:SetTextColor(Theme.Unpack("dim"))
    end
end

--- A buy's hover: what it gave, and what that was worth the day it broke.
local function ShowBuyTip(row, buy)
    if not GameTooltip then return end
    GameTooltip:SetOwner(row, "ANCHOR_RIGHT")
    local r, g, b = Util.GetItemQualityColor(buy.id)
    GameTooltip:SetText(NameOf(buy.id), r or 1, g or 1, b or 1)
    local dr, dg, db = Theme.Unpack("dim")
    local tr, tg, tb = Theme.Unpack("text")
    GameTooltip:AddDoubleLine(L.Format("Bought %d for", tonumber(buy.n) or 0), Money(buy.paid), dr, dg, db, tr, tg, tb)
    if (tonumber(buy.broke) or 0) > 0 then
        GameTooltip:AddDoubleLine(L["Gave"], LedgerView.GaveText(buy.got), dr, dg, db, tr, tg, tb)
        GameTooltip:AddDoubleLine(L["Got"], Money(tonumber(buy.worth) or 0), dr, dg, db, tr, tg, tb)
    end
    GameTooltip:Show()
end

local function DetailLine(parent, anchor, labelText)
    local line = {}
    line.label = Theme.CreateLabel(parent, "small", "muted")
    line.label:SetPoint("TOPLEFT", anchor, "BOTTOMLEFT", 0, -6)
    line.label:SetText(labelText or "")
    line.value = Theme.CreateLabel(parent, "small", "text", "RIGHT")
    line.value:SetPoint("TOP", line.label, "TOP", 0, 0)
    line.value:SetPoint("RIGHT", parent, "RIGHT", -12, 0)
    return line
end

local function BuildDetail(parent)
    local detail = Theme.CreatePanel(parent, "window")
    detail:SetWidth(DETAIL_WIDTH)
    Theme.AccentStripe(detail, 2, 0.6)

    local icon = Theme.CreateItemIcon(detail, 30)
    icon:SetPoint("TOPLEFT", 12, -12)
    detail.icon = icon

    local title = Theme.CreateLabel(detail, "large", "accent")
    title:SetPoint("TOPLEFT", 50, -12)
    title:SetPoint("TOPRIGHT", -12, -12)
    title:SetWordWrap(true)
    detail.title = title

    local top = CreateFrame("Frame", nil, detail)
    top:SetPoint("TOPLEFT", 12, -48)
    top:SetSize(1, 1)

    detail.bought = DetailLine(detail, top)
    detail.gave = DetailLine(detail, detail.bought.label, L["Gave"])
    -- What it gave, in words, under the line: it can be long.
    detail.gaveText = Theme.CreateLabel(detail, "tiny", "dim")
    detail.gaveText:SetPoint("TOPLEFT", detail.gave.label, "BOTTOMLEFT", 0, -3)
    detail.gaveText:SetPoint("RIGHT", detail, "RIGHT", -12, 0)
    detail.gaveText:SetWordWrap(true)
    detail.gaveText:SetJustifyH("LEFT")
    detail.each = DetailLine(detail, detail.gaveText, L["Each one cost"])
    detail.eachGave = DetailLine(detail, detail.each.label, L["Each one gave"])
    detail.profit = DetailLine(detail, detail.eachGave.label, L["Profit:"])

    local divider = Theme.CreateDivider(detail, "borderLit")
    divider:SetPoint("TOPLEFT", detail.profit.label, "BOTTOMLEFT", 0, -10)
    divider:SetPoint("RIGHT", detail, "RIGHT", -12, 0)

    if Widgets.FitColumns then Widgets.FitColumns(LedgerView.BUY_COLUMNS) end
    local headings = CreateFrame("Frame", nil, detail)
    headings:SetHeight(14)
    headings:SetPoint("TOPLEFT", divider, "BOTTOMLEFT", -4, -6)
    headings:SetPoint("RIGHT", detail, "RIGHT", -8, 0)
    local whenHeading = Theme.CreateLabel(headings, "tiny", "dim")
    whenHeading:SetPoint("LEFT", 8, 0)
    whenHeading:SetText(L["WHEN"])
    headings.cells = {}
    for _, column in ipairs(LedgerView.BUY_COLUMNS) do
        local cell = Theme.CreateLabel(headings, "tiny", "dim", "RIGHT")
        cell:SetText(column.label)
        headings.cells[column.key] = cell
    end
    PlaceCells(headings.cells, LedgerView.BUY_COLUMNS)

    local buys = Widgets.CreateScrollList(detail, {
        rowHeight = BUY_ROW_HEIGHT,
        createRow = CreateBuyRow,
        updateRow = UpdateBuyRow,
        onEnter = ShowBuyTip,
        onLeave = function() if GameTooltip then GameTooltip:Hide() end end,
        onScrollbarShown = function(shown)
            headings:SetPoint("RIGHT", detail, "RIGHT", shown and -18 or -8, 0)
        end,
    })
    buys:SetPoint("TOPLEFT", headings, "BOTTOMLEFT", 0, -4)
    buys:SetPoint("BOTTOMRIGHT", detail, "BOTTOMRIGHT", -8, 8)
    detail.buys = buys

    detail.empty = Theme.CreateLabel(detail, "small", "dim", "CENTER")
    detail.empty:SetPoint("CENTER", 0, 0)
    detail.empty:SetWidth(DETAIL_WIDTH - 40)
    detail.empty:SetWordWrap(true)
    detail.empty:SetText(L["Click a row: each buy and what it gave."])

    detail.parts = { icon, title, detail.gaveText, divider, headings, buys }
    for _, line in ipairs({ detail.bought, detail.gave, detail.each, detail.eachGave, detail.profit }) do
        detail.parts[#detail.parts + 1] = line.label
        detail.parts[#detail.parts + 1] = line.value
    end
    return detail
end

local function UpdateDetail(row)
    local detail = w.detail
    if not detail then return end
    local shown = row ~= nil
    for _, part in ipairs(detail.parts) do part:SetShown(shown) end
    detail.empty:SetShown(not shown)
    if not row then return end

    Theme.SetItemIcon(detail.icon, row.id)
    detail.title:SetText(NameOf(row.id))
    ColorName(detail.title, row.id)

    local paid = 0
    for _, buy in ipairs(row.buys) do paid = paid + (tonumber(buy.paid) or 0) end
    detail.bought.label:SetText(L.Format("Bought %d for", row.bought))
    detail.bought.value:SetText(Money(paid))

    local got = {}
    for _, buy in ipairs(row.buys) do
        for materialID, count in pairs(type(buy.got) == "table" and buy.got or {}) do
            got[materialID] = (got[materialID] or 0) + count
        end
    end
    detail.gave.value:SetText(row.broken > 0 and Money(row.got) or "-")
    detail.gaveText:SetText(LedgerView.GaveText(got))

    if row.broken > 0 then
        detail.each.value:SetText(Money(math.floor(row.spent / row.broken + 0.5)))
        detail.eachGave.value:SetText(Money(math.floor(row.got / row.broken + 0.5)))
        SetProfit(detail.profit.value, row.profit)
    else
        detail.each.value:SetText(row.bought > 0 and Money(math.floor(paid / row.bought + 0.5)) or "-")
        detail.eachGave.value:SetText("-")
        detail.profit.value:SetText("-")
        detail.profit.value:SetTextColor(Theme.Unpack("dim"))
    end

    detail.buys:SetData(row.buys)
end

--------------------------------------------------------------------------------
-- Build
--------------------------------------------------------------------------------

local function ShowGotTip(owner)
    if not GameTooltip then return end
    GameTooltip:SetOwner(owner, "ANCHOR_BOTTOM")
    GameTooltip:SetText(L["Got:"], Theme.Unpack("accent"))
    GameTooltip:AddLine(L["What you got is priced at today's prices, the same as the rest of the tab. Hover a buy to see what it was worth the day you broke it."],
        1, 1, 1, true)
    GameTooltip:Show()
end

local function PickBar(parent, options, value, onSelect)
    local make = Widgets.CreatePickDropdown or Widgets.CreateDropdown
    local bar = make(parent, options, onSelect)
    if bar.SetValue then bar:SetValue(value) end
    return bar
end

--- Lay the view out inside the tab's container, under `above` (the tab's
--- page strip). Hidden until the view is picked.
function LedgerView:Build(container, above)
    local panel = CreateFrame("Frame", nil, container)
    panel:SetPoint("TOPLEFT", above, "BOTTOMLEFT", 0, -6)
    panel:SetPoint("BOTTOMRIGHT", container, "BOTTOMRIGHT", -8, 8)
    w.panel = panel

    local toolbar = CreateFrame("Frame", nil, panel)
    toolbar:SetPoint("TOPLEFT", 0, 0)
    toolbar:SetPoint("RIGHT", panel, "RIGHT", 0, 0)
    toolbar:SetHeight(24)

    local showLabel = Theme.CreateLabel(toolbar, "small", "accent")
    showLabel:SetPoint("LEFT", 0, 0)
    showLabel:SetText(L["Show:"])
    local period = PickBar(toolbar, {
        { text = L["Today"], value = "today" },
        { text = L["7 Days"], value = "week" },
        { text = L["30 Days"], value = "month" },
        { text = L["All"], value = "all" },
    }, state.period, function(value)
        state.period = value or "all"
        LedgerView:Refresh()
    end)
    period:SetPoint("LEFT", showLabel, "RIGHT", 6, 0)
    w.period = period

    local fromLabel = Theme.CreateLabel(toolbar, "small", "accent")
    fromLabel:SetPoint("LEFT", period, "RIGHT", 16, 0)
    fromLabel:SetText(L["Bought With:"])
    local from = PickBar(toolbar, {
        { text = L["All"], value = "all" },
        { text = L["Snipe"], value = "snipe" },
        { text = L["Buy One"], value = "quick" },
    }, state.from, function(value)
        state.from = value or "all"
        LedgerView:Refresh()
    end)
    from:SetPoint("LEFT", fromLabel, "RIGHT", 6, 0)
    w.from = from

    -- The list and its totals on the left, the side pane on the right.
    local left = CreateFrame("Frame", nil, panel)
    left:SetPoint("TOPLEFT", toolbar, "BOTTOMLEFT", 0, -8)
    left:SetPoint("BOTTOMRIGHT", panel, "BOTTOMRIGHT", -DETAIL_WIDTH - 8, 16)

    local tiles = CreateFrame("Frame", nil, left)
    tiles:SetPoint("TOPLEFT", 0, 0)
    tiles:SetPoint("TOPRIGHT", 0, 0)
    tiles:SetHeight(TILE_HEIGHT)
    tiles.items = {}
    local tileLabels = { L["Spent:"], L["Got:"], L["After the Cut:"], L["Profit:"] }
    for index, text in ipairs(tileLabels) do
        local tile = Theme.CreatePanel(tiles, "glassAlt")
        tile:SetHeight(TILE_HEIGHT)
        Theme.AccentStripe(tile, 3)
        tile.label = Theme.CreateLabel(tile, "tiny", "dim")
        tile.label:SetPoint("TOPLEFT", 10, -6)
        tile.label:SetPoint("RIGHT", tile, "RIGHT", -6, 0)
        tile.label:SetText(text)
        tile.value = Theme.CreateLabel(tile, "large", "text")
        tile.value:SetPoint("TOPLEFT", tile.label, "BOTTOMLEFT", 0, -3)
        tile.value:SetPoint("RIGHT", tile, "RIGHT", -6, 0)
        tiles.items[index] = tile
    end
    local gotTile = tiles.items[2]
    if gotTile.EnableMouse then
        gotTile:EnableMouse(true)
        gotTile:SetScript("OnEnter", ShowGotTip)
        gotTile:SetScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)
    end
    local function PlaceTiles()
        local width = tiles:GetWidth() or 0
        if type(width) ~= "number" or width <= 0 then return end
        local each = (width - 3 * TILE_GAP) / 4
        for index, tile in ipairs(tiles.items) do
            tile:ClearAllPoints()
            tile:SetPoint("TOPLEFT", tiles, "TOPLEFT", (index - 1) * (each + TILE_GAP), 0)
            tile:SetWidth(each)
        end
    end
    tiles:SetScript("OnSizeChanged", PlaceTiles)
    PlaceTiles()
    w.tiles = tiles

    if Widgets.FitColumns then Widgets.FitColumns(self.COLUMNS) end
    local headings = CreateFrame("Frame", nil, left)
    headings:SetHeight(14)
    headings:SetPoint("TOPLEFT", tiles, "BOTTOMLEFT", 0, -8)
    headings:SetPoint("TOPRIGHT", tiles, "BOTTOMRIGHT", 0, -8)
    local itemHeading = Theme.CreateLabel(headings, "tiny", "muted")
    itemHeading:SetPoint("LEFT", 32, 0)
    itemHeading:SetText(L["ITEM"])
    headings.cells = {}
    for _, column in ipairs(self.COLUMNS) do
        local cell = Theme.CreateLabel(headings, "tiny", "muted", column.money and "RIGHT" or "CENTER")
        cell:SetText(column.label)
        headings.cells[column.key] = cell
    end
    PlaceCells(headings.cells, self.COLUMNS)

    local labels = { name = itemHeading }
    for key, cell in pairs(headings.cells) do labels[key] = cell end
    w.sorter = Widgets.SortableHeadings and Widgets.SortableHeadings(labels, {
        name = function(row) return NameOf(row.id) end,
        bought = function(row) return row.bought end,
        broken = function(row) return row.broken end,
        spent = function(row) return row.spent end,
        got = function(row) return row.got end,
        profit = function(row) return row.profit end,
    }, function() LedgerView:Draw() end)
    if w.sorter then
        w.sorter:SetText({ "name" })
        w.sorter.key = "name"
        w.sorter.ascending = true
        if w.sorter.Sync then w.sorter:Sync() end
    end

    local divider = Theme.CreateDivider(left, "borderLit")
    divider:SetPoint("TOPLEFT", headings, "BOTTOMLEFT", 0, -2)
    divider:SetPoint("TOPRIGHT", headings, "BOTTOMRIGHT", 0, -2)

    local list = Widgets.CreateScrollList(left, {
        rowHeight = ROW_HEIGHT,
        createRow = CreateRow,
        updateRow = UpdateRow,
        onScrollbarShown = function(shown)
            headings:SetPoint("TOPRIGHT", tiles, "BOTTOMRIGHT", shown and -10 or 0, -8)
        end,
        isSelected = function(row) return SameRow(row, state.selected) end,
        onClick = function(row, _, mouseButton)
            if mouseButton == "RightButton" then return end
            state.selected = row
            UpdateDetail(row)
            if w.list and w.list.Refresh then w.list:Refresh() end
        end,
    })
    list:SetPoint("TOPLEFT", divider, "BOTTOMLEFT", 0, -4)
    list:SetPoint("BOTTOMRIGHT", left, "BOTTOMRIGHT", 0, 0)
    w.list = list

    local empty = Theme.CreateLabel(left, "small", "dim", "CENTER")
    empty:SetPoint("CENTER", list, "CENTER", 0, 10)
    empty:SetWidth(380)
    empty:SetWordWrap(true)
    empty:SetText(L["Nothing bought to disenchant yet. Buy with Snipe or Buy One and it shows here."])
    if Widgets.DressEmpty then Widgets.DressEmpty(empty) end
    w.empty = empty

    local still = Theme.CreateLabel(panel, "tiny", "dim")
    still:SetPoint("BOTTOMLEFT", 0, 0)
    still:SetPoint("RIGHT", panel, "RIGHT", -DETAIL_WIDTH - 8, 0)
    still:SetJustifyH("LEFT")
    still:SetWordWrap(true)
    w.still = still

    local detail = BuildDetail(panel)
    detail:SetPoint("TOPRIGHT", toolbar, "BOTTOMRIGHT", 0, -8)
    detail:SetPoint("BOTTOMRIGHT", panel, "BOTTOMRIGHT", 0, 0)
    w.detail = detail

    -- Item names the client had not cached yet: one redraw for a burst.
    local queued = false
    ns.RegisterEvent(ns.UI or LedgerView, "GET_ITEM_INFO_RECEIVED", function()
        if queued or not awaitingItemData or not panel:IsVisible() then return end
        queued = true
        C_Timer.After(0.3, function()
            queued = false
            if panel:IsVisible() then LedgerView:Draw() end
        end)
    end)

    panel:Hide()
end

function LedgerView:Show(shown)
    if w.panel then w.panel:SetShown(shown and true or false) end
end

function LedgerView:IsShown()
    return w.panel ~= nil and w.panel:IsVisible() and true or false
end

--- Read the ledger again only when it changed or a pick did.
function LedgerView:Refresh()
    if not w.panel then return 0 end
    local Ledger = ns.DisenchantLedger
    if not Ledger then return 0 end
    state.rows, state.totals = Ledger:Rows(state.period, state.from)
    return self:Draw()
end

function LedgerView:Draw()
    if not w.panel then return 0 end
    awaitingItemData = false
    local rows, totals = state.rows or {}, state.totals
    if not totals then return 0 end

    local tiles = w.tiles.items
    tiles[1].value:SetText(Money(totals.spent))
    tiles[2].value:SetText(Money(totals.got))
    tiles[3].value:SetText(Money(totals.afterCut))
    SetProfit(tiles[4].value, totals.profit)

    local data = w.sorter and w.sorter:Sort(rows) or rows
    w.list:SetData(data)
    w.empty:SetShown(#rows == 0)

    if totals.stillCount > 0 then
        w.still:SetText(L.Format("Still to break: %d items, %s spent. They count once you disenchant them.",
            totals.stillCount, Money(totals.stillSpent)))
    else
        w.still:SetText("")
    end

    local fresh
    for _, row in ipairs(rows) do
        if SameRow(row, state.selected) then fresh = row; break end
    end
    state.selected = fresh
    UpdateDetail(fresh)
    return #rows
end
