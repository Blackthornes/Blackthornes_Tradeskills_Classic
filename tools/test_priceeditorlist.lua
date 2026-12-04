-- List in the price editor sends the listing before anything else in the
-- click (a player's report, 2026-12-04). After an auction house scan they
-- clicked the "x @ y" price on a Sell row, set their own price and clicked
-- List: the game refused it every time with ADDON_ACTION_BLOCKED, from
-- C_AuctionHouse.PostItem. The Sell row's own List button lists the same
-- item through the same Posting:Request, straight away. The editor's List
-- first let go of the typed box (which saved and drew everything again),
-- saved Keep as My Price and closed the window, and only then listed.
--
-- The fake game below refuses a listing once the click has done any of
-- that, so the order is held to.
--
-- What must hold:
--   1. List sends the listing first, before a box gives up the keyboard,
--      the window closes or anything is drawn again.
--   2. A price still being typed (no Enter yet) is the one listed.
--   3. The same for a total still being typed, split over how many.
--   4. A count still being typed is the count listed.
--   5. Keep as My Price still saves, and the window still closes after.
--   6. List It in the List It window lists before it closes, and a newer
--      question the listing asked stays up.

local failures = 0
local function check(label, got, expected)
    local ok = got == expected
    if not ok then failures = failures + 1 end
    print(("  %-60s %-12s %s"):format(label, tostring(got), ok and "ok" or
        ("FAILED, expected " .. tostring(expected))))
end

--------------------------------------------------------------------------------
-- A click, and what spends it
--------------------------------------------------------------------------------

-- Set when the click has closed a window, taken the keyboard from a box or
-- drawn the lists again. A listing after that is refused.
local spent

local function Region()
    local region = { shown = false, scripts = {}, width = 200, height = 20 }
    region.Show = function(self) self.shown = true end
    region.Hide = function(self)
        local was = self.shown
        self.shown = false
        if was then
            spent = "closed a window"
            if self.scripts.OnHide then self.scripts.OnHide(self) end
        end
    end
    region.IsShown = function(self) return self.shown end
    region.SetShown = function(self, on) if on then self:Show() else self:Hide() end end
    region.SetText = function(self, text) self.text = text end
    region.GetText = function(self) return self.text end
    region.SetScript = function(self, name, fn) self.scripts[name] = fn end
    region.GetScript = function(self, name) return self.scripts[name] end
    region.HookScript = function(self, name, fn)
        local before = self.scripts[name]
        self.scripts[name] = function(...) if before then before(...) end return fn(...) end
    end
    region.SetFocus = function(self) self.focus = true end
    region.HasFocus = function(self) return self.focus == true end
    region.ClearFocus = function(self)
        if not self.focus then return end
        self.focus = false
        spent = "took the keyboard from a box"
        if self.scripts.OnEditFocusLost then self.scripts.OnEditFocusLost(self) end
    end
    region.SetChecked = function(self, on) self.checked = on and true or false end
    region.GetChecked = function(self) return self.checked end
    region.GetWidth = function(self) return self.width end
    region.SetWidth = function(self, w) self.width = w end
    region.GetHeight = function(self) return self.height end
    region.SetHeight = function(self, h) self.height = h end
    region.SetSize = function(self, w, h) self.width, self.height = w, h end
    region.GetStringHeight = function() return 24 end
    region.GetStringWidth = function(self) return #(tostring(self.text or "")) * 6 end
    region.GetTop = function() return 500 end
    region.CreateTexture = function() return Region() end
    region.CreateFontString = function() return Region() end
    region.GetFont = function() return "font", 12, "" end
    -- Any other method does nothing; plain fields are left unset.
    return setmetatable(region, { __index = function(_, key)
        if type(key) == "string" and key:match("^%u") then return function() end end
    end })
end

local GLOBALS = { "CreateFrame", "UIParent", "GameTooltip", "UISpecialFrames", "tinsert",
    "BlackthornesTSConfirmPost", "C_Item" }
local saved = {}
for _, key in ipairs(GLOBALS) do saved[key] = _G[key] end

CreateFrame = function() return Region() end
UIParent = Region()
UISpecialFrames = {}
tinsert = table.insert
GameTooltip = Region()
C_Item = nil

local ns = {}
ns.COLORS = setmetatable({}, { __index = function() return "ffffffff" end })
ns.NewModule = function(name) local m = {}; ns[name] = m; return m end
ns.RegisterCommand = function() end
ns.RegisterEvent = function() return true end
ns.Print, ns.PrintRaw, ns.Debug, ns.Warn = function() end, function() end, function() end, function() end
ns.Config = { Get = function() return nil end }

local function Load(path) assert(loadfile(lfs_cwd .. path))("Blackthornes_TS", ns) end
Load("/Core/Util.lua")
Load("/UI/Theme.lua")
Load("/UI/Widgets.lua")
Load("/UI/Titanforged.lua")
Load("/UI/PostConfirm.lua")
Load("/UI/PriceEditor.lua")
ns.Util.GetItemLabel = function() return "Linen Cloth" end
ns.Util.GetItemIcon = function() return 132889 end

-- Drawing the Sell list or the tab again spends the click too.
ns.PostPanel = { Refresh = function() spent = "drew the lists again" end }
ns.UI = { RefreshActiveTab = function() spent = "drew the lists again" end }

local kept = {}
ns.Prices = { SetMine = function(_, itemID, price) kept[#kept + 1] = { itemID = itemID, price = price } end }
ns.Scanner = { IsCommodity = function() return false end }

-- Posting: the parts the editor uses, and a Request the game refuses once
-- the click is spent.
local listed, refused = {}, {}
local Posting = setmetatable({ chosenPrice = {} }, { __index = function() return function() end end })
ns.Posting = Posting
function Posting:ApplyPrice(line, price)
    self.chosenPrice[line.itemID] = price
    if price then
        line.unitPrice, line.priceBasis = price, "chosen"
    else
        line.unitPrice, line.priceBasis = line.suggestedPrice, "suggested"
    end
end
function Posting:ApplyQuantity(line, quantity) line.postQuantity = quantity end
function Posting:PriceFromTotal(total, quantity) return math.floor(total / quantity) end
function Posting:GetChosenPrice(itemID) return self.chosenPrice[itemID] end
function Posting:Request(itemID, quantity, price)
    if spent then
        refused[#refused + 1] = spent
        return false
    end
    listed[#listed + 1] = { itemID = itemID, quantity = quantity, price = price }
    return true
end

local PriceEditor = ns.PriceEditor

local function Line()
    return { itemID = 2589, postQuantity = 2, maxQuantity = 5, count = 5,
        unitPrice = 3000, suggestedPrice = 3000, priceBasis = "suggested", label = "Linen Cloth" }
end

-- A real click: the game hands it to the button's OnClick, fresh.
local function Click(button)
    spent = nil
    button.disabled = false
    button:GetScript("OnClick")(button, "LeftButton")
end

-- Type into a number box without pressing Enter.
local function Type(box, value)
    box.editBox:SetFocus()
    box.editBox:SetText(tostring(value))
end

local function Reset()
    for i = #listed, 1, -1 do listed[i] = nil end
    for i = #refused, 1, -1 do refused[i] = nil end
    for i = #kept, 1, -1 do kept[i] = nil end
    Posting.chosenPrice = {}
end

--------------------------------------------------------------------------------
print("\nList in the price editor")

Reset()
PriceEditor:Open(Line())
PriceEditor:SetPrice(3598)
Click(PriceEditor.list)
check("a price set with Enter lists", #listed, 1)
check("the game did not refuse it", refused[1], nil)
check("at that price", listed[1] and listed[1].price, 3598)
check("the window closes after", PriceEditor:IsShown(), false)

Reset()
PriceEditor:Open(Line())
Type(PriceEditor.each.silver, 41)
Click(PriceEditor.list)
check("a price still being typed lists", #listed, 1)
check("the game did not refuse it", refused[1], nil)
check("at the typed price (0g 41s 0c)", listed[1] and listed[1].price, 4100)
check("the box lets go of the keyboard after", PriceEditor.each.silver.editBox:HasFocus(), false)

Reset()
PriceEditor:Open(Line())
Type(PriceEditor.each.copper, 250)
Click(PriceEditor.list)
check("a typed coin over its box's top is held to it (30s 99c)", listed[1] and listed[1].price, 3099)

Reset()
PriceEditor:Open(Line())
Type(PriceEditor.total.gold, 1)
Click(PriceEditor.list)
check("a total still being typed lists", #listed, 1)
check("split over how many (1g 60s over 2)", listed[1] and listed[1].price, 8000)

Reset()
PriceEditor:Open(Line())
PriceEditor:SetPrice(3598)
Type(PriceEditor.quantity, 4)
Click(PriceEditor.list)
check("a count still being typed lists", #listed, 1)
check("that many", listed[1] and listed[1].quantity, 4)

Reset()
PriceEditor:Open(Line())
PriceEditor:SetPrice(3598)
PriceEditor.keep:SetChecked(true)
Click(PriceEditor.list)
check("with Keep as My Price ticked it lists", #listed, 1)
check("and still saves the price", kept[1] and kept[1].price, 3598)
check("and closes", PriceEditor:IsShown(), false)

--------------------------------------------------------------------------------
print("\nList It in the List It window")

Reset()
local PostConfirm = ns.PostConfirm
local window = PostConfirm:Show({
    text = "List it?", itemID = 2589, data = {},
    accept = function() Posting:Request(2589, 1, 3598) end,
})
Click(window.listIt)
check("List It lists", #listed, 1)
check("the game did not refuse it", refused[1], nil)
check("and closes after", PostConfirm:IsShown(), false)

Reset()
local asked = 0
PostConfirm:Show({
    text = "List it?", itemID = 2589, data = {},
    accept = function()
        Posting:Request(2589, 1, 3598)
        PostConfirm:Show({ text = "And this one?", itemID = 2589, data = {},
            skip = function() asked = asked + 1 end })
    end,
})
Click(window.listIt)
check("a newer question the listing asked stays up", PostConfirm:IsShown(), true)
check("and is not skipped", asked, 0)
PostConfirm:Close()

for _, key in ipairs(GLOBALS) do _G[key] = saved[key] end

print("")
if failures > 0 then
    error(("%d check(s) failed"):format(failures))
end
print("all checks passed")
