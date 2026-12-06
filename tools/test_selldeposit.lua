-- The deposit on the Sell list at the auction house.
--
-- A player asked where the deposit went (2026-12-05): the Ready to Sell
-- redesign had moved it into the row's hover. The owner picked it back on
-- the list from a mockup: "Deposit: 21c" left of each row's amount box, and
-- "Deposit Total:" in the foot beside the listing length.

local ns = {}
ns.NewModule = function(name) local m = {}; ns[name] = m; return m end
ns.RegisterCommand = function() end
ns.Debug, ns.Warn = function() end, function() end
local printed = {}
ns.Print = function(text) printed[#printed + 1] = text end
ns.RegisterEvent = function() return true end

local function Stub(fields)
    local frame = fields or {}
    frame.GetParent = frame.GetParent or function() return Stub() end
    frame.IsVisible = frame.IsVisible or function() return true end
    return setmetatable(frame, { __index = function(self, key)
        local noop = function() end
        rawset(self, key, noop)
        return noop
    end })
end

-- A button that remembers its label, whether it shows and is enabled, and
-- runs its click.
local function Button(text, onClick)
    return Stub({
        text = text, shown = true, enabled = true, onClick = onClick,
        label = Stub(),
        SetText = function(self, value) self.text = value end,
        Show = function(self) self.shown = true end,
        Hide = function(self) self.shown = false end,
        SetShown = function(self, on) self.shown = on and true or false end,
        IsShown = function(self) return self.shown end,
        SetEnabledState = function(self, on) self.enabled = on and true or false end,
        Click = function(self) self.onClick() end,
    })
end

local function Shower()
    return Stub({
        shown = true,
        Show = function(self) self.shown = true end,
        Hide = function(self) self.shown = false end,
        SetShown = function(self, on) self.shown = on and true or false end,
        IsShown = function(self) return self.shown end,
    })
end

local function Label()
    return Stub({
        text = "", shown = true, points = {},
        SetText = function(self, value) self.text = tostring(value) end,
        Show = function(self) self.shown = true end,
        Hide = function(self) self.shown = false end,
        SetShown = function(self, on) self.shown = on and true or false end,
        IsShown = function(self) return self.shown end,
        ClearAllPoints = function(self) self.points = {} end,
        SetPoint = function(self, point, a, b, c, d) self.points[point] = { a, b, c, d } end,
    })
end

CreateFrame = function() return Stub() end
C_Timer = { After = function() end, NewTicker = function() return Stub() end }

ns.Theme = {
    CreateLabel = function() return Label() end,
    Unpack = function(key) return key end,
    CreateItemIcon = function() return Stub() end,
    SetItemIcon = function() end,
    TextWidth = function(label) return #(rawget(label, "text") or "") > 0 and 60 or 0 end,
    Fill = function() end, Border = function() end,
}
ns.Widgets = {
    CreateButton = function(_, text, onClick) return Button(text, onClick) end,
    CreateNumberBox = function() return Shower() end,
    CreateCheckbox = function() return Stub() end,
    CreateDropdown = function() return Stub() end,
}
ns.Util = {
    GetItemQualityColor = function() end,
    FormatMoney = function(c) return tostring(c) .. "c" end,
    GetItemName = function(_, fallback) return fallback end,
}
ns.COLORS = { profit = "ff4fd18b", warn = "ffffaa00", accent = "ffffd100", muted = "ff9b927c", loss = "ffff0000" }
local settings = {}
ns.Config = { Get = function(_, key) return settings[key] end, Set = function(_, k, v) settings[k] = v end }
ns.Posting = { FarUnderUsual = function() return false end, ClickChecksFirst = function() return false end }

local PostPanel
local realNew = ns.NewModule
ns.NewModule = function(name) local m = realNew(name); PostPanel = m; return m end
assert(loadfile(lfs_cwd .. "/UI/PostPanel.lua"))("Blackthornes_TS", ns)

local checks = 0
local function check(label, condition)
    checks = checks + 1
    if not condition then error(("FAILED: %s"):format(label), 2) end
    print(("  ok  %s"):format(label))
end

print("\neach row shows its deposit")
local row = Stub({ icon = Stub(), CreateTexture = function() return Shower() end })
PostPanel._CreateRow(row)
row.quantity.SetLimits = function() end
row.quantity.SetValue = function() end
row.quantity.editBox = Stub()
check("the row has a deposit label", type(rawget(row, "deposit")) == "table")

local line = { itemID = 30, label = "Scorpok Pincer", count = 7, postQuantity = 7, maxQuantity = 7,
    unitPrice = 980, postTotal = 6860, deposit = 21 }
row.data = line
PostPanel._UpdateRow(row, line)
check("it reads Deposit: and the coins", row.deposit.text:find("Deposit:", 1, true) ~= nil
    and row.deposit.text:find("21c", 1, true) ~= nil)
check("it shows", row.deposit.shown == true)
check("left of the amount box", row.deposit.points.RIGHT and row.deposit.points.RIGHT[1] == row.quantity)

check("the name gives way by the deposit's width", (rawget(row, "textInset") or 0) > 0)
local withDeposit = row.textInset

print("\nbefore a price check")
local unpriced = { itemID = 31, label = "Basilisk Brain", count = 2, postQuantity = 2, maxQuantity = 2,
    deposit = 30, held = "A Boar's Vitality needs 8 more" }
row.data = unpriced
PostPanel._UpdateRow(row, unpriced)
check("a row with no price yet still shows its deposit", row.deposit.shown and row.deposit.text:find("30c", 1, true))

print("\nno deposit known")
local unknown = { itemID = 32, label = "Vulture Gizzard", count = 1, postQuantity = 1, maxQuantity = 1,
    unitPrice = 50, postTotal = 50 }
row.data = unknown
PostPanel._UpdateRow(row, unknown)
check("nothing shows", row.deposit.shown == false)
check("and the name gets its room back", row.textInset < withDeposit)

print("\nthe total in the foot")
local lines = {
    { deposit = 21 }, { deposit = 30 }, { deposit = 6 },
    { deposit = 100, held = "Your pet eats this" },
    { deposit = 200, noted = true },
    {},
}
check("adds the rows ready to sell", PostPanel.DepositTotal(lines) == 57)
check("nil when no deposit is known", PostPanel.DepositTotal({ {}, { held = "x", deposit = 5 } }) == nil)
PostPanel.footNote = Label()
PostPanel:ShowDepositTotal(lines)
check("the foot reads Deposit Total: and the coins",
    PostPanel.footNote.text:find("Deposit Total:", 1, true) ~= nil and PostPanel.footNote.text:find("57c", 1, true) ~= nil)
PostPanel:ShowDepositTotal({ {} })
check("and is empty when none is known", PostPanel.footNote.text == "")

local source = assert(io.open(lfs_cwd .. "/UI/PostPanel.lua")):read("*a")
check("the Sell list fills the total each time it draws",
    source:find("self:ShowDepositTotal(lines)", 1, true) ~= nil)

print(("\n%d check(s) passed\n"):format(checks))
