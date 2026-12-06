-- The Bought and Broken view (UI/DisenchantLedgerView.lua), drawn without a
-- game client, from a real ledger (Logic/DisenchantLedger.lua).
--
-- What must hold:
--   * the four totals, the rows and the still-to-break line show what the
--     ledger holds, profit in green or red;
--   * clicking a row fills the side pane with each buy, newest first, a
--     buy that left without a disenchant greyed as "Sold, not broken";
--   * Bought With: Snipe and Show: pick the buys;
--   * an empty ledger says how to start.

local GLOBALS = { "time", "CreateFrame", "C_Timer", "GameTooltip" }
local saved = {}
for _, key in ipairs(GLOBALS) do saved[key] = _G[key] end

local clock = 2000000
time = function() return clock end

local ns = {}
ns.NewModule = function(name) local m = {}; ns[name] = m; return m end
ns.RegisterCommand, ns.Debug, ns.Warn, ns.Print = function() end, function() end, function() end, function() end
ns.RegisterEvent = function() return true end

local function Stub(fields)
    local frame = fields or {}
    frame.GetParent = frame.GetParent or function() return Stub() end
    frame.IsVisible = frame.IsVisible or function(self) return self.shown ~= false end
    frame.GetWidth = frame.GetWidth or function() return 600 end
    return setmetatable(frame, { __index = function(self, key)
        local noop = function() end
        rawset(self, key, noop)
        return noop
    end })
end

local function Shown(fields)
    fields = fields or {}
    fields.shown = true
    fields.SetShown = function(self, value) self.shown = value and true or false end
    fields.Show = function(self) self.shown = true end
    fields.Hide = function(self) self.shown = false end
    return Stub(fields)
end

local labels = {}
local function Label()
    local label
    label = Shown({
        text = "",
        SetText = function(self, value) self.text = tostring(value) end,
        GetText = function(self) return self.text end,
        SetTextColor = function(self, a) self.color = a end,
    })
    labels[#labels + 1] = label
    return label
end

local function Showing(pattern)
    for _, label in ipairs(labels) do
        if label.shown and label.text:find(pattern) then return label end
    end
end

CreateFrame = function() return Shown() end
C_Timer = { After = function() end }
GameTooltip = Stub()

ns.Theme = {
    SetRowName = function(label, text) label:SetText(text) end,
    CreateLabel = function() return Label() end,
    CreatePanel = function() return Shown() end,
    CreateDivider = function() return Shown() end,
    CreateItemIcon = function() return Shown() end,
    SetItemIcon = function() end,
    AccentStripe = function() end,
    Unpack = function(key) return key end,
    ProfitColor = function(value) return (value or 0) >= 0 and "profit" or "loss" end,
}

local lists, picks = {}, {}
ns.Widgets = {
    CreatePickDropdown = function(_, options, onSelect)
        local pick = Shown({ options = options, onSelect = onSelect, SetValue = function(self, v) self.value = v end })
        picks[#picks + 1] = pick
        return pick
    end,
    CreateScrollList = function(_, opts)
        local list = Shown({ opts = opts, SetData = function(self, data) self.data = data end })
        lists[#lists + 1] = list
        return list
    end,
}

ns.Util = {
    FormatMoney = function(copper) return tostring(math.floor(copper or 0)) end,
    FormatAgeAgo = function(age) return math.floor(age / 3600) .. "h ago" end,
    GetItemLabel = function(id) return "[item" .. id .. "]" end,
    GetItemQualityColor = function() return 1, 1, 1 end,
}

local SELF, realm = "Player-1-0001", "Realm-Horde"
ns.Config = {
    GetCharacterKey = function() return SELF end,
    GetRealmKey = function() return realm end,
    Get = function(_, key) if key == "auctionCut" then return 0.05 end end,
}
local DUST = 10940
ns.Disenchant = {
    GetMaterialPrice = function(_, id) return id == DUST and 100 or nil end,
    MaterialName = function() return "Strange Dust" end,
}
ns.db = {}

local cwd = lfs_cwd or "."
assert(loadfile(cwd .. "/Logic/DisenchantLedger.lua"))("Blackthornes_TS", ns)
assert(loadfile(cwd .. "/UI/DisenchantLedgerView.lua"))("Blackthornes_TS", ns)
local Ledger, View = ns.DisenchantLedger, ns.DisenchantLedgerView

local checks = 0
local function check(label, condition)
    checks = checks + 1
    if not condition then error(("FAILED: %s"):format(label), 2) end
end

View:Build(Shown(), Shown())
local list, buyList = lists[1], lists[2]
local periodPick, fromPick = picks[1], picks[2]

-- Empty.
View:Show(true)
View:Refresh()
check("an empty ledger says how to start", Showing("^Nothing bought to disenchant yet") ~= nil)
check("no rows", #list.data == 0)

-- Two gloves sniped at 50 copper each one at a time, one broken for 3
-- dust, the other sold; and one bracer bought with Buy One, not yet broken.
local GLOVES, BRACER = 4253, 6386
local a = Ledger:Bought(GLOVES, 1, 50, "snipe", clock - 7200)
local b = Ledger:Bought(GLOVES, 1, 60, "snipe", clock - 3600)
Ledger:Bought(BRACER, 1, 200, "quick", clock - 600)
Ledger:Broke(GLOVES, { [DUST] = 3 }, true)
Ledger:Left(GLOVES, 0)

View:Refresh()
check("the empty line hides", Showing("^Nothing bought to disenchant yet") == nil)
check("a row an item", #list.data == 2)
check("Spent counts the broken one", Showing("^Spent:$") and Showing("^50$") ~= nil)
-- Got 300, after the cut 285, profit 235.
check("Got at today's prices", Showing("^300$") ~= nil)
check("After the Cut", Showing("^285$") ~= nil)
local profit = Showing("^235$")
check("Profit in green", profit and profit.color == "profit")
check("still to break says the bracer",
    Showing("^Still to break: 1 items, 200 spent%. They count once you disenchant them%.$") ~= nil)

-- The side pane is empty until a row is clicked.
check("the side pane asks for a click", Showing("^Click a row: each buy and what it gave%.$") ~= nil)
local gloves
for _, row in ipairs(list.data) do if row.id == GLOVES then gloves = row end end
check("the gloves row shows the Salvager dot", gloves and gloves.salvager == true)
list.opts.onClick(gloves, 1, "LeftButton")
check("the click hides the ask", Showing("^Click a row") == nil)
check("the title is the item", Showing("^item4253$") ~= nil)
check("Bought N for", Showing("^Bought 2 for$") ~= nil)
check("what they gave in words", Showing("^3 Strange Dust$") ~= nil)
check("each buy, newest first", buyList.data[1] == b and buyList.data[2] == a)

-- A buy row: the sold one greyed, the broken one priced.
local row = Stub({ CreateTexture = function() return Shown() end })
buyList.opts.createRow(row)
buyList.opts.updateRow(row, b)
check("a sold buy says so", row.left.shown and row.left.text == "Sold, not broken")
check("greyed", row.when.color == "dim" and not row.cells.gave.shown)
buyList.opts.updateRow(row, a)
check("a broken buy shows what it gave", not row.left.shown and row.cells.gave.text == "300")
check("from Snipe", row.from.text == "Snipe")
check("its profit", row.cells.profit.text == "235" and row.cells.profit.color == "profit")

-- Bought With: Buy One shows only the bracer.
fromPick.onSelect("quick")
check("Buy One picks its buys", #list.data == 1 and list.data[1].id == BRACER)
local listRow = Stub({ CreateTexture = function() return Shown() end })
list.opts.createRow(listRow)
list.opts.updateRow(listRow, list.data[1])
check("a row with nothing broken shows dashes", listRow.cells.spent.text == "-"
    and listRow.cells.profit.text == "-" and listRow.cells.bought.text == "1")
fromPick.onSelect("all")

-- Show: Today leaves out a buy from two days ago.
a.at, b.at = clock - 2 * 86400, clock - 2 * 86400
periodPick.onSelect("today")
check("Today leaves out older buys", #list.data == 1)
periodPick.onSelect("all")
check("All brings them back", #list.data == 2)

for _, key in ipairs(GLOBALS) do _G[key] = saved[key] end
print(("disenchantledgerview: %d checks passed"):format(checks))
