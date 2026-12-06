-- Blackthornes Tradeskills -- UI/RecipeBookView.lua
-- The Recipes to learn view, on the Profit and Level Up tabs: every recipe of
-- a profession that the character playing has not learned, with what one craft costs, sells
-- and disenchants for, and what the recipe costs to get.
--
-- Asked 2026-10-05 by a player who wanted to judge "if it's worth it to get
-- a recipe or not at a glance", and "even a list of all recipes possible for
-- a profession". The numbers come from Logic/RecipeBook.lua; the pane on the
-- right says where a picked recipe is learned and what goes into it.

local _, ns = ...
local L = ns.L or setmetatable({ Format = string.format }, { __index = function(_, key) return key end })

local Theme = ns.Theme
local Widgets = ns.Widgets
local Util = ns.Util
-- Costliest material first; a list as it came when Util is not loaded.
local function CostliestFirst(list)
    if Util.CostliestFirst then return Util.CostliestFirst(list) end
    return list
end

local RecipeBookView = {}
ns.RecipeBookView = RecipeBookView

local ROW_HEIGHT = 22
local DETAIL_WIDTH = 300
-- The Profit: drop-down and the search box beside it (2026-11-21), the
-- drop-down as wide as on My Crafts.
local METHOD_WIDTH = 170
local METHOD_SEARCH_WIDTH = 120
local ALL = "all"

--- The book's (English) name for one of the character's professions. The
--- client names them in its own language, and the book in English.
--- The character's professions, Cooking and First Aid with them (the
--- game's own list leaves those two out on Forever, 2026-12-03).
local function Learned()
    local recipes = ns.Recipes
    if not recipes then return {} end
    if recipes.GetLearnedWithSecondary then return recipes:GetLearnedWithSecondary() end
    if recipes.GetLearnedProfessions then return recipes:GetLearnedProfessions() end
    return {}
end

local function BookName(profession)
    local recipes = ns.Recipes
    if recipes and type(recipes.EnglishProfessionName) == "function" then
        local ok, english = pcall(recipes.EnglishProfessionName, profession)
        if ok and english then return english end
    end
    return profession.name
end

-- Right to left, measured from the list's right edge. Money sits to the
-- right, so its coins line up; the rest is centred under its heading.
-- `width` is the least each gets: Widgets.FitColumns widens it to fit the
-- heading and a full amount. Every amount shows its gold, silver and copper
-- (a big profit read as one coin, "1g", was easy to miss), so money is
-- measured with two gold digits, and PROFIT with its "(Vendor)" tag too.
local MONEY_SAMPLE = "99g 99s 99c"
local COLUMNS = {
    { key = "learn",      label = L["LEARN FROM"], width = 92, justify = "CENTER" },
    { key = "price",      label = L["RECIPE"],     width = 66, money = true, sample = MONEY_SAMPLE },
    { key = "profit",     label = L["PROFIT"],     width = 104, money = true },
    -- How well the item it makes sells (Logic/Demand.lua), as on My crafts,
    -- so a player can tell before buying the recipe.
    { key = "demand",     label = L["DEMAND"],     width = 50, justify = "CENTER" },
    { key = "disenchant", label = L["DISENCHANT"], width = 66, money = true, sample = MONEY_SAMPLE },
    { key = "sells",      label = L["SELLS"],      width = 66, money = true, sample = MONEY_SAMPLE },
    { key = "cost",       label = L["COST"],       width = 66, money = true, sample = MONEY_SAMPLE },
    { key = "skill",      label = L["SKILL"],      width = 36, justify = "CENTER" },
}

-- On a list too narrow for every column, these step aside in this order,
-- least needed first, so the recipe's name keeps NAME_MIN and reads on one
-- line (the Level Up tab's Learn Next showed "Encha..." in tall rows,
-- 2026-11-17). Each still shows in the pane on the right. Nothing saved.
local NAME_MIN = 200
local SQUEEZE_ORDER = { "demand", "disenchant", "price", "sells", "cost" }
RecipeBookView.NAME_MIN = NAME_MIN

-- Any column but the recipe's name can be hidden (UI/Columns.lua). The
-- Profit and Level Up tabs' copies share the choice.
ns.Columns:Register("recipes", L["Recipes to learn"], COLUMNS)

--- One copy of the view, with its own filters and its own frames. The
--- Profit tab and the Level Up tab each carry one (asked 2026-10-05: "recipes
--- to learn should be under level up as well").
--
-- @param opts.order  "skill" lists recipes by the skill they need, for
--   levelling; otherwise the most profit comes first
-- @param opts.showSkill  the picked profession's skill at the top right, as
--   Road to 300 shows it (every profession you have under All professions)
-- @param opts.filters  Have Skill and Learn From on a line under the top
--   bar, shared with the Level Up tab's LEARN NEXT line
--- What one craft would bring in, sold at `price` each: the auction house
--- after its cut, or a vendor when that pays more.
function RecipeBookView.BackAt(itemID, price, yield, vendor)
    local net
    if ns.Profit and ns.Profit.NetFromListing then
        local ok, value = pcall(ns.Profit.NetFromListing, ns.Profit, itemID, price)
        if ok and type(value) == "number" then net = value end
    end
    if not net then net = price * (1 - ((ns.Config and ns.Config:Get("auctionCut")) or 0.05)) end
    local back = math.max(0, net) * (yield or 1)
    if type(vendor) == "number" and vendor > back then back = vendor end
    return back
end

--- How many crafts pay for the recipe at the average price, or nil when a
--- craft makes nothing then.
function RecipeBookView.PaybackAt(info, average)
    if type(info) ~= "table" or type(average) ~= "number" or average <= 0 then return nil end
    if type(info.price) ~= "number" or info.price <= 0 or type(info.cost) ~= "number" then return nil end
    local profit = RecipeBookView.BackAt(info.outputItemID, average, info.yield, info.vendor) - info.cost
    if profit <= 0 then return nil end
    return math.max(1, math.ceil(info.price / profit))
end

--- The lines under the graph, once it has drawn: the average shown, when
--- the recipe pays for itself at that price (for the craft's own graph),
--- and a hint to star an item that has only its daily prices.
function RecipeBookView.GraphLines(detail, graph)
    local info = rawget(detail, "graphInfo")
    if not info then return end
    local text = ns.PriceGraph.AverageText(graph)
    detail.average.value:SetText(text or "--")
    detail.average.value:SetTextColor(Theme.Unpack(text and "text" or "dim"))

    local crafts = rawget(graph, "selected") == info.outputItemID
        and RecipeBookView.PaybackAt(info, rawget(graph, "average")) or nil
    if crafts then
        detail.payback:SetText(L.Format("At the average price, it pays for itself after %d crafts.", crafts))
        detail.payback:Show()
    else
        detail.payback:SetText("")
        detail.payback:Hide()
    end
    detail.average:ClearAllPoints()
    detail.average:SetPoint("BOTTOMLEFT", crafts and detail.payback or detail.note, "TOPLEFT", 0, crafts and 4 or 6)
    detail.average:SetPoint("RIGHT", detail, "RIGHT", -12, 0)

    detail.note:SetText(rawget(graph, "kind") == "market"
        and L["Star this item to save its cheapest price every hour."] or "")
end

-- Every show of the view (the window opening on it, its tab or view
-- picked) valued all of about 2,350 recipes again, though nothing they
-- read had moved: 30 ms or more a time once the vendor lookups were fixed
-- (a player's clip, 2026-12-02). The valued list is kept while what it is
-- made from stands: the prices, the bags, the settings, the queue, the
-- recipes known, a profession window, the vendors seen, the skill levels
-- and the view's own choices. It is made again at least once a minute
-- (KEEP_SECONDS) all the same. Each show gets its own copy of the list, as
-- the sorter and filters reorder and trim it.
RecipeBookView.KEEP_SECONDS = 60

local function ListKey(state, opts, levels)
    local skills = {}
    for _, level in ipairs(levels or {}) do
        skills[#skills + 1] = tostring(level.book) .. "=" .. tostring(level.profession.skillLevel)
    end
    local pins = ns.VendorPins
    return table.concat({
        tostring(state.profession), tostring(state.includeKnown), tostring(state.search), tostring(opts.order),
        tostring(ns.Profit and ns.Profit.GetMethod and ns.Profit:GetMethod()),
        tostring(ns.Prices and ns.Prices.changes), tostring(ns.Inventory and ns.Inventory.changes),
        tostring(ns.Config and ns.Config.changes), tostring(ns.Queue and ns.Queue.version),
        tostring(ns.Recipes and ns.Recipes.windowGeneration),
        tostring(ns.Recipes and ns.Recipes.Count and ns.Recipes:Count()),
        tostring(ns.RecipeBook.merged), tostring(pins and pins.version), tostring(ns.db),
        table.concat(skills, ","),
        tostring(math.floor((time() or 0) / RecipeBookView.KEEP_SECONDS)),
    }, "|")
end

-- Recipes valued per frame slice while a view first shows (as the other
-- tabs' lists, 4 ms).
RecipeBookView.SLICE_MS = 4

local function ListOpts(state, opts)
    return {
        profession = state.profession ~= ALL and state.profession or nil,
        includeKnown = state.includeKnown,
        search = state.search,
        order = opts.order,
    }
end

--- The kept list, or nil while it is valued over frames (`spread`, when
--- the view or its tab was just picked): `onReady` runs once it is done.
--- Valuing every recipe in one frame stalled the first show of Learn Next
--- after a /reload (a Discord report, 2026-12-04).
local function ListKept(state, opts, levels, spread, onReady)
    local key = ListKey(state, opts, levels)
    local take = state.takeKept
    state.takeKept = nil
    if state.building then
        if state.building.key == key then return nil end
        state.building.worker:Cancel()
        state.building = nil
    end
    if not ((take or state.keptKey == key) and state.keptRows) then
        local RecipeBook = ns.RecipeBook
        if spread and Util and type(Util.NewWorker) == "function" and RecipeBook.BeginList then
            local job = RecipeBook:BeginList(ListOpts(state, opts))
            local building = { key = key }
            building.worker = Util.NewWorker({
                budgetMs = RecipeBookView.SLICE_MS,
                onItem = function(recipeID)
                    if state.building ~= building then return end
                    -- Hidden (another view, tab or the window shut): the next
                    -- show builds afresh.
                    if state.stillShowing and not state.stillShowing() then
                        state.building = nil
                        building.worker:Cancel()
                        return
                    end
                    RecipeBook:ListOne(job, recipeID)
                end,
                onDone = function()
                    if state.building ~= building then return end
                    state.building = nil
                    -- Kept as of when the walk began; the draw takes it.
                    state.keptRows, state.keptKey = RecipeBook:FinishList(job), key
                    state.takeKept = true
                    onReady()
                end,
            })
            state.building = building
            building.worker:Start(job.items)
            return nil
        end
        state.keptRows = RecipeBook:List(ListOpts(state, opts))
        state.keptKey = key
    end
    local rows = {}
    for index, entry in ipairs(state.keptRows) do rows[index] = entry end
    return rows
end

local function NewView(opts)
    opts = opts or {}
    local instance = {}

    local state = {
        search = "",
        profession = nil,
        includeKnown = false,
        selected = nil,
        waiting = false,
        -- "Wishlist First" in the top bar (UI/Wishlist.lua, 2026-11-17).
        wishlistFirst = ns.Config == nil or ns.Config:Get("recipeBookWishlistFirst") ~= false,
    }

    local widgets = {}

    -- Columns set aside for the list's width, and a count that moves when
    -- they change, so each row lays itself out again on its next draw.
    local squeezed, squeezedKey, layoutVersion = {}, "", 0
    local PlaceHeadings, ReadFilters   -- below, by Build; Refresh calls them

    local function ColumnVisible(column)
        return not squeezed[column.key]
    end

    --------------------------------------------------------------------------------
    -- Rows
    --------------------------------------------------------------------------------

    --- The shown columns from the right edge; the name has the rest.
    local function PlaceRow(row)
        local offset = ns.Columns:Place("recipes", COLUMNS, row.cells, { gap = 8, visible = ColumnVisible })
        row.name:SetPoint("RIGHT", row, "RIGHT", offset - 8, 0)
        row.columnsVersion = ns.Columns.version
        row.layoutVersion = layoutVersion
    end

    local function CreateRow(row)
        row.icon = Theme.CreateItemIcon(row, 16)
        row.icon:SetPoint("LEFT", 8, 0)

        row.name = Theme.CreateLabel(row, "small", "text")
        row.name:SetPoint("LEFT", 30, 0)
        row.name:SetWordWrap(false)

        -- The recipe wishlist's star (2026-11-17), in a column of its own
        -- at the left: Profit's small star badge means something else.
        if ns.WishlistUI then
            row.star = ns.WishlistUI.CreateStar(row, function() return row.data and row.data.recipeID end)
            row.star:SetPoint("LEFT", 4, 0)
            row.star:Hide()
        end

        row.cells = {}
        for _, column in ipairs(COLUMNS) do
            local cell = Theme.CreateLabel(row, "small", "muted", column.justify or "RIGHT")
            cell:SetWordWrap(false)
            row.cells[column.key] = cell
        end

        PlaceRow(row)
    end

    local function SetMoney(cell, copper, colorKey)
        if copper == nil then
            cell:SetText("--")
            cell:SetTextColor(Theme.Unpack("dim"))
            return
        end
        Theme.SetMoneyText(cell, copper)
        cell:SetTextColor(Theme.Unpack(colorKey or "text"))
    end

    local function UpdateRow(row, entry)
        if row.columnsVersion ~= ns.Columns.version or row.layoutVersion ~= layoutVersion then
            PlaceRow(row)
        end

        local ui = ns.WishlistUI
        local starred = ui ~= nil and rawget(row, "star") ~= nil and ui.Shown()
        if ui and rawget(row, "star") then
            row.star:SetShown(starred)
            if starred then row.star:Paint(false) end
            local room = starred and ui.STAR_ROOM or 0
            if row.starRoom ~= room then
                row.starRoom = room
                row.icon:SetPoint("LEFT", 8 + room, 0)
                row.name:SetPoint("LEFT", 30 + room, 0)
            end
        end

        -- No item made (an enchant): the recipe item's icon stands in.
        local iconItem = entry.outputItemID or (entry.record.recipeItems and entry.record.recipeItems[1])
        Theme.SetItemIcon(row.icon, iconItem)
        if iconItem then
            local ok, name = pcall(function() return C_Item.GetItemInfo(iconItem) end)
            if not ok or not name then state.waiting = true end
        end

        Theme.SetRowName(row.name, entry.name)
        -- The name in the rarity of what it makes, as on My crafts, faded for
        -- a recipe already known. Plain until the client has the item; the
        -- redraw on GET_ITEM_INFO_RECEIVED colours it then.
        local okColor, r, g, b = pcall(Util.GetItemQualityColor, entry.outputItemID)
        if okColor and r then
            row.name:SetTextColor(r, g, b, entry.known and 0.55 or 1)
        else
            row.name:SetTextColor(Theme.Unpack(entry.known and "dim" or "text"))
            if entry.outputItemID then state.waiting = true end
        end

        local cells = row.cells
        -- Green when your skill is already enough to learn it, amber when
        -- not yet; grey for a profession this character does not have.
        cells.skill:SetText(entry.skill and entry.skill > 0 and tostring(entry.skill) or "")
        local mine = state.skills and entry.profession and state.skills[entry.profession]
        cells.skill:SetTextColor(Theme.Unpack(not mine and "muted"
            or (entry.skill or 0) <= mine and "profit" or "warn"))

        SetMoney(cells.cost, entry.cost, "muted")

        if not entry.outputItemID then
            cells.sells:SetText(L["no item"])
            cells.sells:SetTextColor(Theme.Unpack("dim"))
        else
            SetMoney(cells.sells, entry.auction)
        end

        local reading = entry.outputItemID and ns.Demand and ns.Demand:Get(entry.outputItemID)
        if reading then
            cells.demand:SetText(ns.Demand:Label(reading))
            cells.demand:SetTextColor(Theme.Unpack(ns.Demand:Color(reading)))
        else
            cells.demand:SetText("--")
            cells.demand:SetTextColor(Theme.Unpack("dim"))
        end

        if entry.disenchant then
            SetMoney(cells.disenchant, entry.disenchant)
        else
            cells.disenchant:SetText("")
        end

        if entry.profit then
            Theme.SetMoneyText(cells.profit, entry.profit, {
                suffix = ns.Profit and ns.Profit.WayTag(entry.backWay) or nil })
            cells.profit:SetTextColor(Theme.ProfitColor(entry.profit))
        else
            cells.profit:SetText("--")
            cells.profit:SetTextColor(Theme.Unpack("dim"))
        end

        SetMoney(cells.price, entry.price, "muted")

        cells.learn:SetText(entry.known and L["Known"] or entry.learn)
        cells.learn:SetTextColor(Theme.Unpack(entry.known and "profit" or "muted"))
    end

    local function ShowRowTooltip(row, entry)
        if entry.outputItemID then
            Widgets.ShowItemOnly(row, entry.outputItemID, entry.name)
        else
            GameTooltip:SetOwner(row, "ANCHOR_RIGHT")
            GameTooltip:SetText(entry.name, 1, 1, 1)
        end

        local _, where = ns.RecipeBook:LearnFrom(entry.record)
        if #where > 0 then
            GameTooltip:AddLine(" ")
            GameTooltip:AddLine(L["Learned from"], Theme.Unpack("accent"))
            for _, line in ipairs(where) do
                GameTooltip:AddLine(line, 1, 1, 1, true)
            end
        end

        if entry.payback then
            GameTooltip:AddLine(" ")
            GameTooltip:AddLine(entry.payback == 1 and L["Pays for itself after 1 craft"]
                or L.Format("Pays for itself after %d crafts", entry.payback), Theme.Unpack("profit"))
        end

        GameTooltip:Show()
    end

    --------------------------------------------------------------------------------
    -- Detail pane
    --------------------------------------------------------------------------------

    local VALUE_LINES = 7
    -- Room for every material a recipe takes (7 at most in the book),
    -- costliest first, so none is hidden (a player asked, 2026-11-25).
    local MATERIAL_LINES = 7
    local LEARN_LINES = 4

    local function DoubleLine(parent, anchor, gap)
        local line = CreateFrame("Frame", nil, parent)
        line:SetHeight(16)
        line:SetPoint("TOPLEFT", anchor, "BOTTOMLEFT", 0, -(gap or 1))
        line:SetPoint("RIGHT", parent, "RIGHT", -12, 0)

        line.label = Theme.CreateLabel(line, "small", "muted")
        line.label:SetPoint("LEFT", 0, 0)
        line.label:SetPoint("RIGHT", line, "RIGHT", -120, 0)
        line.label:SetWordWrap(false)

        line.value = Theme.CreateLabel(line, "small", "text", "RIGHT")
        line.value:SetPoint("RIGHT", 0, 0)
        line.value:SetWidth(116)
        line.value:SetWordWrap(false)

        return line
    end

    local function BuildDetail(parent)
        local detail = Theme.CreatePanel(parent, "window")
        Theme.AccentStripe(detail, 2, 0.6)
        detail:SetWidth(DETAIL_WIDTH)

        detail.title = Theme.CreateLabel(detail, "normal", "accent")
        detail.title:SetPoint("TOPLEFT", 12, -12)
        detail.title:SetPoint("TOPRIGHT", -12, -12)
        detail.title:SetWordWrap(true)

        detail.subtitle = Theme.CreateLabel(detail, "tiny", "muted")
        detail.subtitle:SetPoint("TOPLEFT", detail.title, "BOTTOMLEFT", 0, -4)
        detail.subtitle:SetPoint("TOPRIGHT", detail.title, "BOTTOMRIGHT", 0, -4)
        detail.subtitle:SetWordWrap(true)

        detail.worthHeading = Theme.CreateHeading(detail, L["ONE CRAFT"])
        detail.worthHeading:SetPoint("TOPLEFT", detail.subtitle, "BOTTOMLEFT", 0, -10)

        detail.values = {}
        local anchor = detail.worthHeading
        for index = 1, VALUE_LINES do
            local line = DoubleLine(detail, anchor, index == 1 and 5 or 1)
            detail.values[index] = line
            anchor = line
        end

        detail.materialsHeading = Theme.CreateHeading(detail, L["MATERIALS"])
        detail.materialsHeading:SetPoint("TOPLEFT", anchor, "BOTTOMLEFT", 0, -8)

        detail.materials = {}
        anchor = detail.materialsHeading
        for index = 1, MATERIAL_LINES do
            local line = DoubleLine(detail, anchor, index == 1 and 5 or 1)
            if Widgets.HoverItemLine then Widgets.HoverItemLine(line) end
            detail.materials[index] = line
            anchor = line
        end

        detail.learnHeading = Theme.CreateHeading(detail, L["WHERE TO LEARN IT"])
        detail.learnHeading:SetPoint("TOPLEFT", anchor, "BOTTOMLEFT", 0, -8)

        detail.learn = Theme.CreateLabel(detail, "small", "text")
        detail.learn:SetPoint("TOPLEFT", detail.learnHeading, "BOTTOMLEFT", 0, -6)
        detail.learn:SetPoint("RIGHT", detail, "RIGHT", -12, 0)
        detail.learn:SetWordWrap(true)

        detail.note = Theme.CreateLabel(detail, "tiny", "dim")
        detail.note:SetPoint("BOTTOMLEFT", 12, 12)
        detail.note:SetPoint("BOTTOMRIGHT", -12, 12)
        detail.note:SetWordWrap(true)

        -- The price graph in place of the materials (asked 2026-11-08), as
        -- the My Crafts pane has it, with the average and when the recipe
        -- pays for itself at that price under it.
        if ns.PriceGraph then
            detail.graphButton = ns.PriceGraph.AddButton(detail, detail.materialsHeading, function()
                ns.Config:Set("recipeShowsGraph", not ns.Config:Get("recipeShowsGraph"))
                instance.Refresh()
            end)

            detail.payback = Theme.CreateLabel(detail, "small", "text")
            detail.payback:SetPoint("BOTTOMLEFT", detail.note, "TOPLEFT", 0, 6)
            detail.payback:SetPoint("RIGHT", detail, "RIGHT", -12, 0)
            detail.payback:SetWordWrap(true)
            detail.payback:Hide()

            detail.average = CreateFrame("Frame", nil, detail)
            detail.average:SetHeight(16)
            detail.average:SetPoint("BOTTOMLEFT", detail.note, "TOPLEFT", 0, 6)
            detail.average:SetPoint("RIGHT", detail, "RIGHT", -12, 0)
            detail.average.label = Theme.CreateLabel(detail.average, "small", "muted")
            detail.average.label:SetPoint("LEFT", 0, 0)
            detail.average.label:SetText(L["Average for these days:"])
            detail.average.value = Theme.CreateLabel(detail.average, "small", "text", "RIGHT")
            detail.average.value:SetPoint("RIGHT", 0, 0)
            detail.average.value:SetPoint("LEFT", detail.average.label, "RIGHT", 6, 0)
            detail.average.value:SetWordWrap(false)
            detail.average:Hide()

            detail.graph = ns.PriceGraph.Create(detail, { picker = true, ticks = true,
                onRefresh = function(graph) RecipeBookView.GraphLines(detail, graph) end })
            detail.graph:SetPoint("TOPLEFT", detail.materialsHeading, "BOTTOMLEFT", 0, -8)
            detail.graph:SetPoint("BOTTOMRIGHT", detail.average, "TOPRIGHT", 0, 8)
            detail.graph:Hide()
        end

        return detail
    end

    local function SetLine(line, label, value, colorKey)
        if not label then
            line:Hide()
            return
        end
        line.label:SetText(label)
        line.value:SetText(value or "")
        line.value:SetTextColor(Theme.Unpack(colorKey or "text"))
        line:Show()
    end

    local function Money(copper)
        return Util.FormatMoney(copper, { short = true })
    end

    local PRICE_HOW = { trainer = L["Recipe, at a trainer"], vendor = L["Recipe, from a vendor"],
        auction = L["Recipe, on the auction house"] }
    local BACK_WAY = { vendor = L["Profit, by vendor"], disenchant = L["Profit, by disenchant"] }

    local function ShowNothing(detail)
        detail.title:SetText(L["Recipes to learn"])
        detail.title:SetTextColor(Theme.Unpack("accent"))
        detail.subtitle:SetText(L["Pick a recipe to see what goes into it and where to learn it."])
        for _, line in ipairs(detail.values) do line:Hide() end
        for _, line in ipairs(detail.materials) do line:Hide() end
        detail.worthHeading:Hide()
        detail.materialsHeading:Hide()
        detail.learnHeading:Hide()
        detail.learn:SetText("")
        detail.graphInfo = nil
        if type(rawget(detail, "graph")) == "table" then
            detail.graphButton:Hide()
            detail.graph:Hide()
            detail.average:Hide()
            detail.payback:Hide()
        end
        detail.note:SetText(L["Values use the prices you have scanned. Recipes come from Classic's data, corrected by what your profession windows and recipe tooltips show."])
    end

    local function ShowEntry(detail, entry)
        local record = entry.record
        local value = ns.RecipeBook:Value(record)
        local returns = value.returns or {}

        detail.title:SetText(entry.name)
        -- In the rarity of what it makes, as its row is; gold for an enchant.
        if not Theme.SetItemNameColor(detail.title, entry.outputItemID, "accent") and entry.outputItemID then
            state.waiting = true
        end

        local parts = {}
        if record.profession then
            parts[#parts + 1] = record.skill and record.skill > 0
                and ("%s %d"):format(record.profession, record.skill) or record.profession
        end
        local knownBy = ns.RecipeBook:KnownByText(record)
        parts[#parts + 1] = knownBy and L.Format("known by %s", knownBy) or L["nobody on this account knows it"]
        detail.subtitle:SetText(table.concat(parts, "  ·  "))

        detail.worthHeading:Show()
        local rows = {}
        rows[#rows + 1] = { L["Cost to make"], value.cost and Money(value.cost)
            or (value.costDetail and value.costDetail.onlyBound and ns.RecipeBook:CostText(value)) or L["not scanned"],
            value.cost and "text" or "dim", main = true }
        if record.outputItemID then
            rows[#rows + 1] = { L["Sells for, after the cut"],
                returns.auction and Money(returns.auction) or L["not scanned"], returns.auction and "text" or "dim",
                main = true }
            if returns.disenchant then rows[#rows + 1] = { L["Disenchants for"], Money(returns.disenchant) } end
            if returns.vendor then rows[#rows + 1] = { L["Vendors for"], Money(returns.vendor) } end
            if value.profit then
                rows[#rows + 1] = { value.backWay and value.backWay ~= "auction"
                        and (BACK_WAY[value.backWay] or L["Profit"]) or L["Profit"],
                    Money(value.profit), value.profit >= 0 and "profit" or "loss", main = true }
            end
        else
            rows[#rows + 1] = { L["Makes"], L["no item to sell"], "dim" }
        end
        if value.price then
            rows[#rows + 1] = { PRICE_HOW[value.priceHow] or L["Recipe"], Money(value.price), main = true }
        end
        if value.payback then
            rows[#rows + 1] = { L["Pays for itself after"], value.payback == 1 and L["1 craft"]
                or L.Format("%d crafts", value.payback), "profit" }
        elseif value.profit and value.profit <= 0 then
            rows[#rows + 1] = { L["Pays for itself"], L["not at today's prices"], "warn" }
        end
        local hasGraph = type(rawget(detail, "graph")) == "table" and entry.outputItemID ~= nil
        local showGraph = hasGraph and ns.Config:Get("recipeShowsGraph") == true
        if showGraph then
            -- Only the main rows, so the graph has room to be read.
            local main = {}
            for _, row in ipairs(rows) do
                if row.main then main[#main + 1] = row end
            end
            rows = main
        end
        for index, line in ipairs(detail.values) do
            local row = rows[index]
            SetLine(line, row and row[1], row and row[2], row and row[3])
        end

        detail.materialsHeading:Show()
        detail.materialsHeading:SetText(showGraph and L["PRICE HISTORY"] or L["MATERIALS"])
        if type(rawget(detail, "graph")) == "table" then
            detail.graphButton:SetShown(hasGraph)
            ns.PriceGraph.SetButton(detail.graphButton, showGraph)
            detail.graph:SetShown(showGraph)
            detail.average:SetShown(showGraph)
            if not showGraph then detail.payback:Hide() end
        end
        if showGraph then
            for _, line in ipairs(detail.materials) do line:Hide() end
            detail.learnHeading:Hide()
            detail.learn:SetText("")
            detail.note:SetText("")
            local returns = value.returns or {}
            detail.graphInfo = { outputItemID = entry.outputItemID, cost = value.cost, price = value.price,
                yield = (value.costDetail and value.costDetail.yield) or 1, vendor = returns.vendor }
            local items = { entry.outputItemID }
            for _, reagent in ipairs((value.costDetail and value.costDetail.reagents) or {}) do
                if reagent.itemID then items[#items + 1] = reagent.itemID end
            end
            detail.graph:SetItems(items, entry.outputItemID)
            return
        end
        detail.graphInfo = nil

        local reagents = CostliestFirst((value.costDetail and value.costDetail.reagents) or {})
        for index, line in ipairs(detail.materials) do
            local reagent = reagents[index]
            line.itemID, line.itemName = nil, nil
            if reagent then
                local name = Util.GetItemLabel(reagent.itemID)
                if index == MATERIAL_LINES and #reagents > MATERIAL_LINES then
                    SetLine(line, L.Format("and %d more", #reagents - MATERIAL_LINES + 1), "", "dim")
                    line.label:SetTextColor(Theme.Unpack("muted"))
                else
                    SetLine(line, ("%dx %s"):format(reagent.quantity, Util.Uncolored(name)),
                        reagent.lineCost and Money(reagent.lineCost) or L["not scanned"],
                        reagent.lineCost and "text" or "dim")
                    -- White, since a hover shows the item itself.
                    line.label:SetTextColor(Theme.Unpack("text"))
                    line.itemID, line.itemName = reagent.itemID, Util.Uncolored(name)
                end
            else
                line:Hide()
            end
        end

        detail.learnHeading:Show()
        local _, where = ns.RecipeBook:LearnFrom(record)
        local shown = {}
        for index = 1, math.min(#where, LEARN_LINES) do shown[index] = where[index] end
        if #where > LEARN_LINES then
            shown[LEARN_LINES] = L.Format("and %d more places", #where - LEARN_LINES + 1)
        end
        -- A specialty not picked yet: say which one it needs, first.
        local needs = entry.needs and ns.LearnNext and ns.LearnNext.SpecialtyName(entry.needs)
        if needs then
            table.insert(shown, 1, L.Format("Needs %s.", needs))
            if #shown > LEARN_LINES + 1 then table.remove(shown) end
        end
        detail.learn:SetText(#shown > 0 and table.concat(shown, "\n") or L["Not known yet."])
        detail.note:SetText("")
    end

    --------------------------------------------------------------------------------
    -- Refresh
    --------------------------------------------------------------------------------

    --- The professions to offer: those of the character playing first, so the
    --- view opens on one of them, then the rest.
    local function ProfessionOptions()
        local options = { { value = ALL, text = L["All professions"] } }
        local mine, first = {}, nil

        for _, profession in ipairs(Learned()) do
            mine[BookName(profession)] = true
        end

        for _, name in ipairs(ns.RecipeBook:GetProfessions()) do
            if mine[name] then
                options[#options + 1] = { value = name, text = name }
                first = first or name
            end
        end
        -- The rest under a line of their own, so yours first then the
        -- others reads as two groups rather than a list out of order.
        local others = {}
        for _, name in ipairs(ns.RecipeBook:GetProfessions()) do
            if not mine[name] then others[#others + 1] = { value = name, text = name } end
        end
        if first and #others > 0 then
            options[#options + 1] = { text = L["Other professions"], header = true }
        end
        for _, option in ipairs(others) do options[#options + 1] = option end

        return options, first
    end

    --- Share a pick with My Crafts and All Recipes (the Profit tab's copy
    --- only, 2026-11-27).
    local function SharePick(value)
        local Profit = ns.Profit
        if not (opts.shareProfession and Profit and Profit.PickProfession) then return end
        Profit.PickProfession(value ~= ALL and value or nil)
        state.pickSeen = (Profit.PickedProfession())
    end

    --- Take the profession picked on My Crafts or All Recipes, once per
    --- pick. One this list does not offer leaves it where it was.
    local function AdoptPickedProfession(options)
        local Profit = ns.Profit
        if not (opts.shareProfession and Profit and Profit.PickedProfession) then return end
        local version, english = Profit.PickedProfession()
        if version == (state.pickSeen or 0) then return end
        state.pickSeen = version

        local value = english == false and ALL or nil
        if english then
            for _, option in ipairs(options) do
                if option.value == english and not option.header then value = english end
            end
        end
        if value and value ~= state.profession then
            state.profession = value
            state.selected = nil
        end
    end

    function instance.Refresh(spread)
        if not widgets.list or not ns.RecipeBook then return end

        local options, first = ProfessionOptions()
        widgets.profession:SetOptions(options)
        AdoptPickedProfession(options)
        if state.profession == nil then state.profession = first or ALL end
        widgets.profession:SetValue(state.profession)
        if widgets.method then
            widgets.method:SetValue(ns.Profit.GetMethod and ns.Profit:GetMethod() or "best")
        end

        state.waiting = false

        -- The character's skill in each profession, for the SKILL column.
        state.skills = {}
        local levels = {}
        for _, profession in ipairs(Learned()) do
            state.skills[BookName(profession)] = profession.skillLevel
            levels[#levels + 1] = { book = BookName(profession), profession = profession }
        end

        if widgets.skill then
            local parts = {}
            for _, level in ipairs(levels) do
                local profession = level.profession
                if (profession.maxSkillLevel or 0) > 0
                    and (state.profession == ALL or state.profession == level.book) then
                    parts[#parts + 1] = ("%s  %d / %d"):format(tostring(profession.name):upper(),
                        profession.skillLevel or 0, profession.maxSkillLevel)
                end
            end
            widgets.skill:SetText(table.concat(parts, "   ·   "))
        end

        local rows = ListKept(state, opts, levels, spread, instance.Refresh)
        if not rows then
            -- Being valued over a few frames. A list drawn before stays up
            -- until then; the first one says it is on its way.
            if not state.drawnOnce then
                widgets.list:SetData({})
                widgets.empty:SetText(L["Working it out..."])
                widgets.empty:SetShown(true)
                widgets.summary:SetText("")
                ShowNothing(widgets.detail)
            end
            return
        end
        state.drawnOnce = true
        -- Have Skill and Learn From (the Level Up tab's copy only): the same
        -- test as its LEARN NEXT line, with each way's count in the menu.
        local filteredOut = false
        if state.filters then
            ReadFilters()
            for _, entry in ipairs(rows) do
                entry.place = { ways = ns.RecipeBook.AllWays and ns.RecipeBook:AllWays(entry.record) or {} }
                local mine = state.skills[entry.profession]
                entry.locked = not mine or (entry.skill or 0) > mine
            end
            local before = #rows
            local counts
            rows, counts = ns.LearnNext.Filter(rows, { haveSkill = state.haveSkill,
                hideBound = state.hideBound, learnFrom = state.learnFrom })
            filteredOut = before > 0 and #rows == 0
            widgets.haveSkill:SetChecked(state.haveSkill)
            widgets.hideBound:SetChecked(state.hideBound)
            widgets.learnFrom:SetOptions(widgets.learnFromOptions(counts))
            widgets.learnFrom:SetValue(state.learnFrom)
        end

        if widgets.sorter then rows = widgets.sorter:Sort(rows) end

        -- The recipe wishlist (2026-11-17): the box shows only while it is on,
        -- and starred recipes go first, each part in the order it had.
        local wishing = ns.WishlistUI ~= nil and ns.WishlistUI.Shown()
        if ns.Wishlist and wishing then ns.Wishlist:Prune() end
        if widgets.firstBox then
            widgets.firstBox:SetShown(wishing)
            widgets.firstBox:SetChecked(state.wishlistFirst)
            if widgets.skill then
                widgets.skill:SetPoint("LEFT", wishing and widgets.firstBox or widgets.known, "RIGHT", 12, 0)
            end
        end
        if widgets.nameHeading then
            widgets.nameHeading:SetPoint("LEFT", wishing and 30 + ns.WishlistUI.STAR_ROOM or 30, 0)
        end
        if wishing and state.wishlistFirst then rows = ns.WishlistUI.StarredFirst(rows) end
        PlaceHeadings()

        widgets.list:SetData(rows)

        widgets.empty:SetShown(#rows == 0)
        if #rows == 0 then
            if filteredOut then
                widgets.empty:SetText(L["No recipes to learn here with these filters."])
            elseif state.search ~= "" then
                widgets.empty:SetText(L.Format("Nothing matching \"%s\".", state.search))
            else
                widgets.empty:SetText(L["You know every recipe of this profession."])
            end
        end

        local paying = 0
        for _, entry in ipairs(rows) do
            if entry.profit and entry.profit > 0 then paying = paying + 1 end
        end
        widgets.summary:SetText(#rows == 1
            and L.Format("%d recipe  ·  %d make a profit at today's prices", #rows, paying)
            or L.Format("%d recipes  ·  %d make a profit at today's prices", #rows, paying))

        local selected
        if state.selected then
            for _, entry in ipairs(rows) do
                if entry.recipeID == state.selected then selected = entry break end
            end
            if not selected then state.selected = nil end
        end

        if selected then
            ShowEntry(widgets.detail, selected)
        else
            ShowNothing(widgets.detail)
        end
    end

    --- Open on a profession, by name (any case) or part of one.
    function instance.SetProfession(name)
        if not name then return end
        local needle = name:lower()
        for _, profession in ipairs(ns.RecipeBook:GetProfessions()) do
            if profession:lower():find(needle, 1, true) then
                state.profession = profession
                state.selected = nil
                SharePick(profession)
                return
            end
        end
    end

    --------------------------------------------------------------------------------
    -- Build
    --------------------------------------------------------------------------------

    --- Work out which columns fit the headings' width (the list's), then
    --- lay the headings out; a width not known yet sets nothing aside.
    PlaceHeadings = function()
        local headings = widgets.headings
        if not headings then return end
        local ok, room = pcall(headings.GetWidth, headings)
        local wishing = ns.WishlistUI ~= nil and ns.WishlistUI.Shown()
        local found = ns.Columns:Squeeze("recipes", COLUMNS, ok and room or nil, {
            order = SQUEEZE_ORDER, nameMin = NAME_MIN, gap = 8,
            left = 30 + (wishing and ns.WishlistUI.STAR_ROOM or 0) })
        local keys = {}
        for _, key in ipairs(SQUEEZE_ORDER) do
            if found[key] then keys[#keys + 1] = key end
        end
        squeezed = found
        ns.Columns:Place("recipes", COLUMNS, headings.cells, { gap = 8, visible = ColumnVisible })
        -- Every time, not only when the set aside changes: a heading set
        -- aside keeps its old spot, and its click must go with it. The game
        -- can lay the headings out while the sort arrows are still being
        -- made (asking a heading's width does it), before there is a sorter
        -- to tell; a player's SKILL click then sorted by DISENCHANT.
        if widgets.sorter then widgets.sorter:Sync() end
        local key = table.concat(keys, ",")
        if key ~= squeezedKey then
            squeezedKey = key
            layoutVersion = layoutVersion + 1
            if widgets.list then widgets.list:Refresh() end
        end
    end
    instance.PlaceHeadings = PlaceHeadings

    --- Have Skill and Learn From, the Level Up tab's filters for its
    --- recipes to learn (UI/Tab_LevelUp.lua's LEARN NEXT line has the same
    --- two and shares the choice), on a line of their own under the top bar.
    local function BuildFilters(view)
        local LearnNext = ns.LearnNext
        local words = {
            trainerVendor = L["Trainer or Vendor"], trainer = L["Trainer"], vendor = L["Vendor"],
            drop = L["Drop"], quest = L["Quest or Other"], any = L["Any Way"],
        }
        local function Options(counts)
            local options = {}
            for _, choice in ipairs(LearnNext.LEARN_FROM) do
                options[#options + 1] = { text = words[choice], value = choice, note = counts and counts[choice] or nil }
            end
            return options
        end
        widgets.learnFromOptions = Options

        local haveSkill = Widgets.CreateCheckbox(view, L["Have Skill"], function(checked)
            state.haveSkill = checked and true or false
            if ns.Config then ns.Config:Set("levelUpHaveSkill", state.haveSkill) end
            instance.Refresh()
        end, state.haveSkill)
        haveSkill:SetPoint("TOPLEFT", 8, -36)
        haveSkill:HookScript("OnEnter", function(box)
            GameTooltip:SetOwner(box, "ANCHOR_BOTTOM")
            GameTooltip:SetText(L["Only shows recipes your skill is high enough to learn now."], 1, 1, 1, 1, true)
            GameTooltip:Show()
        end)
        haveSkill:HookScript("OnLeave", function() GameTooltip:Hide() end)
        widgets.haveSkill = haveSkill

        -- Hide Bind on Pickup (2026-12-05), the same saved choice as the
        -- LEARN NEXT line's.
        local hideBound = Widgets.CreateCheckbox(view, L["Hide Bind on Pickup"], function(checked)
            state.hideBound = checked and true or false
            if ns.Config then ns.Config:Set("levelUpHideBound", state.hideBound) end
            instance.Refresh()
        end, state.hideBound)
        hideBound:SetPoint("LEFT", haveSkill, "RIGHT", 16, 0)
        widgets.hideBound = hideBound

        local label = Theme.CreateLabel(view, "small", "text", "LEFT")
        label:SetPoint("LEFT", hideBound, "RIGHT", 16, 0)
        label:SetText(L["Learn From:"])
        widgets.learnFromLabel = label

        local learnFrom = Widgets.CreateDropdown(view, Options(nil), function(value)
            state.learnFrom = value
            if ns.Config then ns.Config:Set("levelUpLearnFrom", value) end
            instance.Refresh()
        end, { width = 150 })
        learnFrom:SetHeight(18)
        learnFrom:SetPoint("LEFT", label, "RIGHT", 6, 0)
        learnFrom:SetValue(state.learnFrom)
        learnFrom:HookScript("OnEnter", function(box)
            GameTooltip:SetOwner(box, "ANCHOR_BOTTOM")
            GameTooltip:SetText(L["Pick where the recipes are learned. Trainers and vendors can show you the way."], 1, 1, 1, 1, true)
            GameTooltip:Show()
        end)
        learnFrom:HookScript("OnLeave", function() GameTooltip:Hide() end)
        widgets.learnFrom = learnFrom
    end

    --- Read the shared filter choice again (the LEARN NEXT line may have
    --- changed it).
    ReadFilters = function()
        local LearnNext = ns.LearnNext
        state.haveSkill = ns.Config ~= nil and ns.Config:Get("levelUpHaveSkill") == true
        state.hideBound = ns.Config ~= nil and ns.Config:Get("levelUpHideBound") == true
        local from = ns.Config and ns.Config:Get("levelUpLearnFrom")
        local known = from == "any"
        for _, choice in ipairs(LearnNext.LEARN_FROM) do
            if choice == from then known = true end
        end
        state.learnFrom = known and from or LearnNext.LEARN_FROM_DEFAULT
    end

    --- Fill `view`, a frame covering a tab below its view switch.
    function instance.Build(view)
        state.stillShowing = function()
            return type(view.IsVisible) ~= "function" or view:IsVisible() == true
        end
        -- Before any row or heading is laid out: they read these widths.
        -- PROFIT carries its longest way tag, in this client's words.
        local tag, widest = "", -1
        local labels = ns.Profit and ns.Profit.WAY_LABELS or {}
        for _, label in pairs(labels) do
            local text = L.Format("(%s)", label)
            local width = type(Theme.MeasureText) == "function" and Theme.MeasureText("small", text) or #text
            if type(width) ~= "number" then width = #text end
            if width > widest then tag, widest = text, width end
        end
        for _, column in ipairs(COLUMNS) do
            if column.key == "profit" then
                column.sample = "-" .. MONEY_SAMPLE .. (tag ~= "" and " " .. tag or "")
            end
        end
        if Widgets.FitColumns then Widgets.FitColumns(COLUMNS) end

        local right = -DETAIL_WIDTH - 16

        -- Dropdown, search, tick box: the order every tab uses.
        local profession = Widgets.CreateDropdown(view, { { value = ALL, text = L["All professions"] } },
            function(value)
                state.profession = value
                state.selected = nil
                SharePick(value)
                instance.Refresh()
            end, { width = 150 })
        profession:SetPoint("TOPLEFT", 8, -8)
        widgets.profession = profession

        -- The Profit: choice from My Crafts (2026-11-21). The PROFIT column
        -- already counts by it; without it here a player on "Vendor" saw
        -- "(Vendor)" on every row and could not tell why. One setting.
        local before = profession
        if opts.methodChoice and ns.Profit and ns.Profit.MethodOptions then
            local method = Widgets.CreateDropdown(view, ns.Profit.MethodOptions(), function(value)
                ns.Profit:SetMethod(value)
                instance.Refresh()
            end, { width = METHOD_WIDTH })
            method:SetPoint("LEFT", profession, "RIGHT", 8, 0)
            widgets.method = method
            before = method
        end

        local search = Widgets.CreateSearchBox(view, L["Search recipes"], function(text)
            state.search = text or ""
            instance.Refresh()
        end)
        search:SetPoint("LEFT", before, "RIGHT", 8, 0)
        -- Narrower beside the Profit: choice, so the skill at the top right
        -- keeps its room.
        search:SetWidth(widgets.method and METHOD_SEARCH_WIDTH or Widgets.SEARCH_WIDTH)

        local known = Widgets.CreateCheckbox(view, L["Show learned too"], function(checked)
            state.includeKnown = checked and true or false
            instance.Refresh()
        end, false)
        known:SetPoint("LEFT", search, "RIGHT", 12, 0)
        widgets.known = known

        if ns.WishlistUI then
            local firstBox = Widgets.CreateCheckbox(view, L["Wishlist First"], function(checked)
                state.wishlistFirst = checked and true or false
                if ns.Config then ns.Config:Set("recipeBookWishlistFirst", state.wishlistFirst) end
                instance.Refresh()
            end, state.wishlistFirst)
            firstBox:SetPoint("LEFT", known, "RIGHT", 12, 0)
            firstBox:HookScript("OnEnter", function(box) ns.WishlistUI.FirstTip(box) end)
            firstBox:HookScript("OnLeave", function() GameTooltip:Hide() end)
            firstBox:Hide()
            widgets.firstBox = firstBox
        end

        if opts.showSkill then
            local skill = Theme.CreateLabel(view, "normal", "accent", "RIGHT")
            skill:SetPoint("RIGHT", view, "TOPRIGHT", right, -19)
            skill:SetPoint("LEFT", known, "RIGHT", 12, 0)
            skill:SetWordWrap(false)
            widgets.skill = skill
        end

        local filters = opts.filters and ns.LearnNext ~= nil
        state.filters = filters
        local top = -40
        if filters then
            ReadFilters()
            BuildFilters(view)
            top = -64
        end

        local headings = CreateFrame("Frame", nil, view)
        headings:SetHeight(16)
        headings:SetPoint("TOPLEFT", 8, top)
        headings:SetPoint("TOPRIGHT", view, "TOPRIGHT", right, top)
        widgets.headings = headings

        local nameHeading = Theme.CreateLabel(headings, "tiny", "muted")
        nameHeading:SetPoint("LEFT", 30, 0)
        nameHeading:SetText(L["RECIPE"])
        widgets.nameHeading = nameHeading

        headings.cells = {}
        for _, column in ipairs(COLUMNS) do
            local cell = Theme.CreateLabel(headings, "tiny", "muted", column.justify or "RIGHT")
            cell:SetText(column.label)
            headings.cells[column.key] = cell
        end
        ns.Columns:Place("recipes", COLUMNS, headings.cells, { gap = 8, visible = ColumnVisible })
        -- The name's room follows the list's width.
        headings:SetScript("OnSizeChanged", function() PlaceHeadings() end)

        local sortLabels = { name = nameHeading }
        for key, cell in pairs(headings.cells) do sortLabels[key] = cell end
        widgets.sorter = Widgets.SortableHeadings and Widgets.SortableHeadings(sortLabels, {
            name = function(entry) return entry.name end,
            skill = function(entry) return entry.skill end,
            cost = function(entry) return entry.cost end,
            sells = function(entry) return entry.auction end,
            disenchant = function(entry) return entry.disenchant end,
            profit = function(entry) return entry.profit end,
            demand = function(entry)
                return ns.Demand and entry.outputItemID
                    and ns.Demand:Rank(ns.Demand:Get(entry.outputItemID)) or 0
            end,
            price = function(entry) return entry.price end,
            learn = function(entry) return entry.known and L["Known"] or entry.learn end,
        }, function() instance.Refresh() end)
        if widgets.sorter then
            widgets.sorter:SetText({ "name", "learn" })
            -- Only headings that show take clicks, from the start.
            widgets.sorter:Sync()
        end

        -- Right-click the headings to choose the columns.
        ns.Columns:Attach(headings, "recipes", widgets.sorter)
        ns.Columns:OnChange("recipes", function()
            PlaceHeadings()
            if widgets.sorter then widgets.sorter:Sync() end
            if widgets.list then widgets.list:Refresh() end
        end)

        local divider = Theme.CreateDivider(view, "borderLit")
        divider:SetPoint("TOPLEFT", headings, "BOTTOMLEFT", 0, -2)
        divider:SetPoint("TOPRIGHT", headings, "BOTTOMRIGHT", 0, -2)

        local list = Widgets.CreateScrollList(view, {
            rowHeight = ROW_HEIGHT,
            createRow = CreateRow,
            updateRow = UpdateRow,

            isSelected = function(entry)
                return state.selected ~= nil and entry.recipeID == state.selected
            end,

            onClick = function(entry)
                state.selected = state.selected ~= entry.recipeID and entry.recipeID or nil
                instance.Refresh()
            end,

            onEnter = ShowRowTooltip,
            onLeave = function() GameTooltip:Hide() end,
            -- The recipe wishlist's line (2026-11-17), while it is on.
            menu = function(entry)
                local wish = ns.WishlistUI and ns.WishlistUI.MenuLine(entry.recipeID)
                return wish and { wish } or nil
            end,

            onScrollbarShown = function(shown)
                headings:SetPoint("TOPRIGHT", view, "TOPRIGHT", right - (shown and 10 or 0), top)
            end,
        })
        list:SetPoint("TOPLEFT", divider, "BOTTOMLEFT", 0, -4)
        list:SetPoint("BOTTOMRIGHT", view, "BOTTOMRIGHT", right, 24)
        widgets.list = list

        local empty = Theme.CreateLabel(view, "small", "dim", "CENTER")
        empty:SetPoint("CENTER", list, "CENTER")
        empty:SetWidth(320)
        empty:SetWordWrap(true)
        widgets.empty = empty

        local summary = Theme.CreateLabel(view, "tiny", "dim")
        summary:SetPoint("BOTTOMLEFT", 8, 8)
        widgets.summary = summary

        local detail = BuildDetail(view)
        detail:SetPoint("TOPRIGHT", view, "TOPRIGHT", -8, -8)
        detail:SetPoint("BOTTOMRIGHT", view, "BOTTOMRIGHT", -8, 8)
        widgets.detail = detail
        ShowNothing(detail)

        -- Items the client has not loaded draw without an icon or a sell price;
        -- drawn again once they arrive, a burst of them as one redraw.
        local redrawQueued = false
        ns.RegisterEvent(instance, "GET_ITEM_INFO_RECEIVED", function(_, _, _, success)
            if success == false then return end
            if redrawQueued or not state.waiting then return end
            if not list:IsVisible() then return end

            redrawQueued = true
            C_Timer.After(0.3, function()
                redrawQueued = false
                instance.Refresh()
            end)
        end)
    end

    --- For the tests.
    instance._state = state
    instance._widgets = widgets
    instance._squeezed = function() return squeezed end

    return instance
end

RecipeBookView.New = NewView

-- The Profit tab's copy, which /bts recipes and the Settings button open.
-- It shows your skill above the list too, so a recipe's SKILL reads
-- against it on either tab.
local main = NewView({ showSkill = true, methodChoice = true, shareProfession = true })
RecipeBookView.Build = main.Build
RecipeBookView.Refresh = main.Refresh
RecipeBookView.SetProfession = main.SetProfession
RecipeBookView._state = main._state
RecipeBookView._widgets = main._widgets

--------------------------------------------------------------------------------
-- The switch at the top of a tab
--------------------------------------------------------------------------------

-- The switch's height; both views start below it.
-- The tab strip over the views: its top, and how far down the views start.
local SWITCH_TOP = 2
local SWITCH_HEIGHT = 32
-- How wide the strip may grow, and what a tick box at its right end takes.
local SWITCH_ROOM = 1060
local CORNER_ROOM = 240

--- A tab's own view and Recipes to learn behind small tabs at its top
--- (`Widgets.CreateViewTabs`, the house's view tabs, 2026-10-29): the view
--- showing opens into the list, the others wait as dark gold metal.
--
-- @param spec.mainKey, spec.mainText, spec.mainTip  the tab's own view
-- @param spec.buildMain(view), spec.refreshMain()  how the tab fills and
--   redraws its own view
-- @param spec.learn  the copy of Recipes to learn to show (a NewView), or
--   the Profit tab's when nil
-- @param spec.learnText  the learn view's name, when not Recipes to Learn
-- @param spec.extras  optional views shown between the two, each
--   { key, text, tip (optional), last (optional), build(view), refresh() };
--   one marked last comes after the learn view instead (Shuffles, 2026-10-25)
-- @return { Build(container), Refresh(), ShowView(key) }
function RecipeBookView.WithSwitch(spec)
    local learn = spec.learn or main
    local extras = spec.extras or {}
    local tab = { view = spec.mainKey }
    local views, strip

    local function Extra(key)
        for _, extra in ipairs(extras) do
            if extra.key == key then return extra end
        end
    end

    --- `spread`: the view or its tab was just picked, so Learn Next may
    --- value its recipes over a few frames.
    local function RefreshView(spread)
        if tab.view == "learn" then
            learn.Refresh(spread == true)
        elseif Extra(tab.view) then
            Extra(tab.view).refresh()
        else
            spec.refreshMain()
        end
    end

    function tab.ShowView(key)
        if not views then
            tab.view = key
            return
        end

        tab.view = views[key] and key or spec.mainKey

        for viewKey, view in pairs(views) do
            view:SetShown(viewKey == tab.view)
        end

        if strip and strip.Select then strip:Select(tab.view) end

        RefreshView(true)
    end

    -- The views are tabs along the top, as on Sales and Disenchanting (the
    -- owner said build it, 2026-10-29): small underlined words hid which
    -- one was showing.
    local function BuildSwitch(container)
        local definitions = {
            { key = spec.mainKey, text = spec.mainText, tip = spec.mainTip },
        }
        for _, extra in ipairs(extras) do
            if not extra.last then
                definitions[#definitions + 1] = { key = extra.key, text = extra.text, tip = extra.tip }
            end
        end
        definitions[#definitions + 1] = { key = "learn", text = spec.learnText or L["Recipes to Learn"],
            tip = L["Recipes you have not learned, and what each is worth"] }
        for _, extra in ipairs(extras) do
            if extra.last then
                definitions[#definitions + 1] = { key = extra.key, text = extra.text, tip = extra.tip }
            end
        end

        local tabs = {}
        for index, definition in ipairs(definitions) do
            tabs[index] = { key = definition.key, text = definition.text }
        end

        -- Room for the tick box at the right end, when there is one.
        local corner = spec.corner and spec.corner(container)
        local room = SWITCH_ROOM - ((corner and corner:IsShown()) and CORNER_ROOM or 0)

        local strip = Widgets.CreateTabStrip(container, tabs, function(key) tab.ShowView(key) end,
            { width = room })
        strip:SetPoint("TOPLEFT", 8, -SWITCH_TOP)
        local level = container:GetFrameLevel()
        strip:SetFrameLevel((type(level) == "number" and level or 1) + 5)

        -- Each tab keeps its hover; a view with no tip shows none (Road to
        -- 300, 2026-10-20).
        for index, button in ipairs(strip.tabs or {}) do
            local tip = definitions[index].tip
            if tip and button.HookScript then
                button:HookScript("OnEnter", function(self)
                    GameTooltip:SetOwner(self, "ANCHOR_BOTTOM")
                    GameTooltip:SetText(tip, 1, 1, 1)
                    GameTooltip:Show()
                end)
                button:HookScript("OnLeave", function() GameTooltip:Hide() end)
            end
        end

        -- A tick box at the right end of the strip, for every view (Show
        -- Equipment Upgrades, 2026-10-17).
        if corner then
            corner:SetPoint("RIGHT", container, "TOPRIGHT", -8, -(SWITCH_TOP + 14))
            corner:SetFrameLevel((type(level) == "number" and level or 1) + 6)
        end

        return strip
    end

    function tab.Build(container)
        local made = {}

        local keys = { spec.mainKey }
        for _, extra in ipairs(extras) do keys[#keys + 1] = extra.key end
        keys[#keys + 1] = "learn"

        for _, key in ipairs(keys) do
            local view = CreateFrame("Frame", nil, container)
            view:SetPoint("TOPLEFT", container, "TOPLEFT", 0, -SWITCH_HEIGHT)
            view:SetPoint("BOTTOMRIGHT", container, "BOTTOMRIGHT", 0, 0)
            view:Hide()
            made[key] = view
        end

        spec.buildMain(made[spec.mainKey])
        for _, extra in ipairs(extras) do extra.build(made[extra.key]) end
        learn.Build(made.learn)

        views = made
        strip = BuildSwitch(container)

        tab.ShowView(tab.view)
    end

    tab.Refresh = RefreshView

    return tab
end
