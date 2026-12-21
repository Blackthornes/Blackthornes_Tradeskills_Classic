-- The Hidden Items window: a scroll bar and a search (2026-12-21).
--
-- With 120 items hidden from the Sell tab the window showed ten and nothing
-- said there were more (the owner's screenshot). What must hold:
--   1. More items than fit: the house scroll bar shows, sized to the list,
--      and dragging it or turning the wheel (3 rows a notch) moves the rows.
--   2. A search box over the list keeps only the items whose name holds what
--      is typed, by any case, by the name kept when it was hidden or the
--      game's name now. Odd letters (%, [, () are plain letters.
--   3. Typing moves nothing: the window and list keep their height, the
--      Restore buttons keep their place, and the bar hides when the matches
--      fit. A search that finds nothing says so.
--   4. While a search is typed Restore All is gone (it brings back every
--      hidden item, not only the matches). Restore on a row found by the
--      search brings back that one and keeps the search.
--   5. Ten or fewer when the window opens: no search box, no bar, no strip.
--   6. Restore grows to its word, and the window with it, so a longer
--      language is never cut short and the names keep their room.
--   7. An item the game has not loaded shows the name it was hidden under,
--      not "item 12345", so what the search finds matches what shows.
--   8. It opens the same from the Sell drawer and from Blackthornes UI's
--      auction house, which calls HiddenItemsWindow.Toggle with its frame.
--
-- Walked in the whole addon (tools/fullgame.lua).

local Full = dofile(lfs_cwd .. "/tools/fullgame.lua")

local passed, failed = 0, 0
local function check(label, ok, got)
    if ok then passed = passed + 1 else failed = failed + 1 end
    print(string.format("  %-66s %s", label, ok and "ok" or ("WRONG" .. (got ~= nil and (", got " .. tostring(got)) or ""))))
end

--- Text as it shows on screen, without colour or link codes.
local function Plain(text)
    return (tostring(text or ""):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", ""):gsub("|H.-|h(.-)|h", "%1"))
end

local FOODS = { "Roasted Boar Meat", "Roasted Quail", "Refreshing Spring Water", "Red Dye",
    "Morning Glory Dew", "Mulgore Spice Bread", "Native Sash", "Nightcrawlers" }

--- A save with `count` hidden items: the foods above, then "Junk N", plus
--- item 1005, hidden under an old name the game now calls "Thing 5".
local function Hidden(db, count)
    local list = {}
    for index = 1, count do
        list[7000 + index] = FOODS[index] or ("Junk " .. index)
    end
    if count > 10 then list[1005] = "Old Name" end
    db.ignoredSellItems = list
end

local db, items, slots = Full.Save({ recipes = 5, items = 20 })
Hidden(db, 119)
local game = Full.New({ db = db, items = items, slots = slots })
local env, ns = game.env, game.ns
assert(#game.loadFailed == 0, game.loadFailed[1])
game:Login(2)

local H = ns.HiddenItemsWindow
check("the window module loaded", type(H) == "table" and type(H.Show) == "function")

-- Opened from the Sell drawer, as its Hidden button does.
local drawer = env.CreateFrame("Frame", nil, env.UIParent)
H:Toggle(drawer)
check("it opens", H:IsShown())

local rows, bar, search = H.rows, H.bar, H.search

-- Where each row's right edge sits (the bar's strip), as the game anchors it.
for _, row in ipairs(rows) do
    local base = row.SetPoint
    rawset(row, "SetPoint", function(self, point, rel, relPoint, x, y)
        if point == "RIGHT" then self.rightX = x end
        return base(self, point, rel, relPoint, x, y)
    end)
end
H:Refresh()

local function Names()
    local out = {}
    for _, row in ipairs(rows) do
        if row:IsShown() and row.itemID then out[#out + 1] = Plain(row.name:GetText()) end
    end
    return out
end

local function Type(text)
    search.editBox:SetText(text)
    local changed = search.editBox:GetScript("OnTextChanged")
    if changed then changed(search.editBox) end
end

print("\nmore than fit")
local low, high = bar:GetMinMaxValues()
check("120 hidden: the scroll bar shows", bar:IsShown())
check("it reaches the last ten", low == 0 and high == 110, high)
check("its thumb is the share on screen", bar.thumbHeight == math.max(20, math.floor(260 * 10 / 120)), bar.thumbHeight)
check("the search box shows", search:IsShown())
check("the footer counts them all", Plain(H.footer:GetText()) == "120 hidden", H.footer:GetText())
check("Restore All shows", H.restoreAll:IsShown())
check("the rows give the bar its strip", rows[1].rightX == -10, rows[1].rightX)

local first = Names()[1]
local unloaded = 0
for _, name in ipairs(Names()) do if name:match("^item %d+$") then unloaded = unloaded + 1 end end
check("an item the game has not loaded shows the name it was hidden under", unloaded == 0, first)
H.frame:GetScript("OnMouseWheel")(H.frame, -1)
check("one notch of the wheel moves three rows", H.offset == 3 and bar:GetValue() == 3, H.offset)
bar:SetValue(110)
check("dragging the bar to its end shows the last row", H.offset == 110, H.offset)
check("the last row is the last item", rows[10].itemID ~= nil and rows[10]:IsShown())
bar:SetValue(0)
check("back at the top, the first item again", Names()[1] == first, Names()[1])

print("\nsearching")
local height, listHeight, width = H.frame:GetHeight(), H.list:GetHeight(), H.frame:GetWidth()
H.frame:GetScript("OnMouseWheel")(H.frame, -1)
Type("ROAST")
local found = Names()
check("a search keeps only the matches, by any case",
    #found == 2 and found[1] == "Roasted Boar Meat" and found[2] == "Roasted Quail", table.concat(found, ", "))
check("a new search starts at the top", H.offset == 0, H.offset)
check("the window keeps its height", H.frame:GetHeight() == height, H.frame:GetHeight())
check("the list keeps its height", H.list:GetHeight() == listHeight, H.list:GetHeight())
check("the window keeps its width", H.frame:GetWidth() == width, H.frame:GetWidth())
check("the Restore buttons keep their place", rows[1].rightX == -10, rows[1].rightX)
check("the bar hides when the matches fit", not bar:IsShown())
check("Restore All steps aside", not H.restoreAll:IsShown())
check("the footer still counts every hidden item", Plain(H.footer:GetText()) == "120 hidden", H.footer:GetText())

-- From the bottom of the list, a search with more matches than fit still
-- starts at its first match (the bar kept its old place once and pulled
-- the list back down with it).
Type("")
bar:SetValue(110)
Type("junk 1")
found = Names()
check("a search from the bottom starts at its first match", H.offset == 0 and found[1] == "Junk 10",
    H.offset .. " " .. tostring(found[1]))
check("its bar sits at the top", bar:IsShown() and bar:GetValue() == 0, bar:GetValue())
bar:SetValue(20)
Type("junk 11")
check("a narrower search from further down starts at the top", H.offset == 0 and Names()[1] == "Junk 11",
    H.offset .. " " .. tostring(Names()[1]))

Type("  thing 5 ")
found = Names()
check("the game's name now is searched too", #found == 1 and rows[1].itemID == 1005, table.concat(found, ", "))

for _, odd in ipairs({ "%", "[", "(", "%d" }) do
    local ok = pcall(Type, odd)
    check(("typing %q is a plain letter"):format(odd), ok)
end

Type("zzz")
check("a search that finds nothing says so",
    rows[1]:IsShown() and not rows[1].itemID and Plain(rows[1].name:GetText()) == "Nothing matches that search.",
    rows[1].name:GetText())
check("with no Restore beside it", not rows[1].restore:IsShown())

print("\nrestoring while searching")
Type("roast")
local quail = rows[2].itemID
rows[2].restore:GetScript("OnClick")(rows[2].restore, "LeftButton")
check("Restore brings back that item", db.ignoredSellItems[quail] == nil)
check("the others stay hidden", db.ignoredSellItems[7001] ~= nil and db.ignoredSellItems[7003] ~= nil)
check("the search stays", search:GetText() == "roast" and #Names() == 1, search:GetText())
check("the footer counts one fewer", Plain(H.footer:GetText()) == "119 hidden", H.footer:GetText())

Type("")
check("clearing the search shows them all again", #Names() == 10 and bar:IsShown())
check("Restore All is back", H.restoreAll:IsShown())

print("\na longer word on Restore")
rows[1].restore.label:SetText("Wiederherstellen")
H:Refresh()
local wide = rows[1].restore:GetWidth()
check("Restore grows to its word", wide >= #("Wiederherstellen") * 6 + 8, wide)
check("every Restore the same width", rows[5].restore:GetWidth() == wide, rows[5].restore:GetWidth())
check("the window grows the same, so names keep their room",
    H.frame:GetWidth() == width + (wide - 86), H.frame:GetWidth())
rows[1].restore.label:SetText("Restore")
H:Refresh()

print("\nRestore All")
H.restoreAll:GetScript("OnClick")(H.restoreAll, "LeftButton")
check("every hidden item comes back", next(db.ignoredSellItems) == nil)
check("the list says nothing is hidden", Plain(rows[1].name:GetText()) == "Nothing is hidden.")
check("the search stays while the window is open", search:IsShown())
H:Hide()

print("\nten or fewer")
Hidden(db, 10)
H:Toggle(drawer)
check("no search box", not search:IsShown())
check("no bar", not bar:IsShown())
check("the rows reach the list's edge", rows[1].rightX == 0, rows[1].rightX)
check("the window is its old width", H.frame:GetWidth() == 340, H.frame:GetWidth())
check("Restore All shows", H.restoreAll:IsShown())
H:Hide()

print("\nfrom Blackthornes UI's auction house")
Hidden(db, 119)
local buiAH = env.CreateFrame("Frame", "BlackthornesUIAuctionHouse", env.UIParent)
H:Toggle(buiAH)
check("its Hidden button opens the same window", H:IsShown())
check("with the search and the bar", search:IsShown() and bar:IsShown())
Type("roast")
H:Toggle(buiAH)
check("a second click closes it", not H:IsShown())
H:Toggle(buiAH)
check("an old search is cleared on opening", search:GetText() == "" and #Names() == 10, search:GetText())
bar:SetValue(110)
H:Toggle(buiAH)
Hidden(db, 40)
H:Toggle(buiAH)
check("opened again on a shorter list, it starts at the top", H.offset == 0 and bar:GetValue() == 0, H.offset)

check("no errors in the game", #game.errors == 0, game.errors[1])

print(("\n%d passed, %d failed"):format(passed, failed))
if failed > 0 then error(("%d check(s) failed"):format(failed)) end
