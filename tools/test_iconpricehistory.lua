-- A click on an item's icon opens its Price History, on the auction house
-- drawer's Sell, Buy and Lists rows (the owner said build it from a mockup,
-- 2026-12-17; from Forever's 9b2e50e and 38c4ddf).
--
-- What must hold (Widgets.PriceHistorySpot):
--   1. The spot shows only while the row shows an item icon and the Prices
--      tab can open it; a row with no item has none.
--   2. Under the mouse the icon gets its gold edge, and the row's hover ends
--      with a blank line and "Click to see its price history".
--   3. A plain click opens the Prices tab on the item, after the row's own
--      onClick (Sell picks the row there).
--   4. Shift-click, Ctrl-click, right-click and a folded window pass the
--      click to the row's own OnClick.

local ns = {}
ns.Theme = {
    Fill = function() return { SetColorTexture = function() end, SetAlpha = function() end } end,
    Unpack = function() return 1, 1, 1, 1 end,
    Border = function() end,
    CreateLabel = function() return {} end,
}
ns.Util = { HasFunction = function() return true end }

local function Frame(parent)
    local frame = { scripts = {}, shown = true, parent = parent }
    frame.SetScript = function(self, name, fn) self.scripts[name] = fn end
    frame.GetScript = function(self, name) return self.scripts[name] end
    frame.HookScript = function(self, name, fn) self.scripts[name] = fn end
    frame.Show = function(self) self.shown = true end
    frame.Hide = function(self) self.shown = false end
    frame.SetShown = function(self, on) self.shown = on and true or false end
    frame.IsShown = function(self) return self.shown end
    frame.GetParent = function(self) return self.parent end
    frame.CreateTexture = function() return Frame() end
    return setmetatable(frame, { __index = function() return function() end end })
end
CreateFrame = function(_, _, parent) return Frame(parent) end

local keys = {}
IsShiftKeyDown = function() return keys.shift == true end
IsControlKeyDown = function() return keys.ctrl == true end
IsModifiedClick = nil

local lines, owner = {}, nil
GameTooltip = {
    SetOwner = function(_, o) owner = o; lines = {} end,
    IsOwned = function(_, o) return owner == o end,
    AddLine = function(_, text) lines[#lines + 1] = text end,
    Show = function() end,
    Hide = function() owner = nil; lines = {} end,
}

do
    local chunk = assert(loadfile(lfs_cwd .. "/UI/Widgets.lua"))
    chunk("Blackthornes_TS", ns)
end
local Widgets = ns.Widgets

local passed, failed = 0, 0
local function check(label, got, want)
    local ok = got == want
    if ok then passed = passed + 1 else failed = failed + 1 end
    print(string.format("  %-56s %-10s %s", label, tostring(got), ok and "ok" or
        ("WRONG, wanted " .. tostring(want))))
end

local opened = {}
ns.PricesUI = { ShowItem = function(_, itemID) opened[#opened + 1] = itemID end }

local window = Frame()
local row = Frame(window)
row.icon = Frame(row)
local rowClicks, picked = {}, {}
row:SetScript("OnClick", function(_, button) rowClicks[#rowClicks + 1] = button end)
row:SetScript("OnEnter", function(self)
    GameTooltip:SetOwner(self)
    GameTooltip:AddLine("Thing")
    Widgets.AddPriceHistoryHint(self)
end)
row:SetScript("OnLeave", function() GameTooltip:Hide() end)

local spot = Widgets.PriceHistorySpot(row, {
    right = 25,
    item = function(line) return line.itemID end,
    onClick = function(line, itemID) picked[#picked + 1] = itemID end,
})

print("")
print("which rows get it")
row.data = { itemID = 2589 }
spot:Follow()
check("an item row shows the spot", spot:IsShown(), true)
row.data = { kind = "group" }
spot:Follow()
check("a row with no item has none", spot:IsShown(), false)
row.data = { itemID = 2589 }
row.icon:Hide()
spot:Follow()
check("no icon, no spot", spot:IsShown(), false)
row.icon:Show()
ns.PricesUI = nil
spot:Follow()
check("no Prices tab, no spot", spot:IsShown(), false)
ns.PricesUI = { ShowItem = function(_, itemID) opened[#opened + 1] = itemID end }
spot:Follow()

print("")
print("the hover")
spot.scripts.OnEnter(spot)
local edgeOn = true
for _, edge in ipairs(spot.edges) do if not edge.shown then edgeOn = false end end
check("the icon gets its gold edge", edgeOn, true)
check("the row's hover ends with the price history line", lines[#lines], "Click to see its price history")
check("a blank line sets it apart", lines[#lines - 1], " ")
spot.scripts.OnLeave(spot)
check("leaving drops the edge", spot.edges[1].shown, false)
check("off the icon, no hint", Widgets.OnPriceHistorySpot(row), false)

print("")
print("clicks")
spot.scripts.OnClick(spot, "LeftButton")
check("a plain click opens the Prices tab", opened[1], 2589)
check("and runs the row's own pick", picked[1], 2589)
check("the row's OnClick is not called", #rowClicks, 0)

keys.shift = true
spot.scripts.OnClick(spot, "LeftButton")
check("Shift-click goes to the row", rowClicks[1], "LeftButton")
keys.shift = nil
keys.ctrl = true
spot.scripts.OnClick(spot, "LeftButton")
check("Ctrl-click goes to the row", #rowClicks, 2)
keys.ctrl = nil
spot.scripts.OnClick(spot, "RightButton")
check("right-click goes to the row", rowClicks[3], "RightButton")
window.blackthornesFold = { folded = true }
spot.scripts.OnClick(spot, "LeftButton")
check("in a folded window it goes to the row", #rowClicks, 4)
check("nothing more opened", #opened, 1)

print("")
if failed > 0 then
    error(("%d icon price history check(s) failed"):format(failed))
end
print(("  icon price history: all %d checks passed"):format(passed))
