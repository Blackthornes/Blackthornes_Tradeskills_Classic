-- UI/RecipeBookView.lua outside WoW: the Profit tab's Recipes to learn view.
--
--   1. It opens on a profession the character playing has, before the rest.
--   2. Every row draws: money in the columns, "no item" for an enchant,
--      "--" where nothing is priced, "Known" for a learned one.
--   3. Picking a row fills the pane: one craft's worth, materials, where to
--      learn it; picking it again goes back to the overview.
--   4. A profession can be picked by part of its name (/bts recipes leath).
--   5. SKILL is green within the character's skill, amber above it.
--   6. The Level Up tab's copy keeps its own filters and asks for skill
--      order; the switch shows one view at a time and redraws only that one.
--   7. With showSkill it shows the picked profession's skill, or all of
--      yours under All professions; the Profit tab's copy shows it too.

local ns = {}
ns.COLORS = setmetatable({}, { __index = function() return "ffffffff" end })

local function Stub(fields)
  local frame = fields or {}
  return setmetatable(frame, { __index = function(self, key)
    local noop = function() end
    rawset(self, key, noop)
    return noop
  end })
end

local function Label()
  return Stub({ text = "", SetText = function(self, v) self.text = tostring(v) end,
    GetWidth = function() return 66 end })
end

local function Frame()
  local f = Stub()
  f.CreateFontString = function() return Label() end
  f.CreateTexture = function() return Stub() end
  return f
end

CreateFrame = function() return Frame() end
GameTooltip = Stub()
C_Timer = { After = function() end }
C_Item = { GetItemInfo = function() return "item" end }

ns.Theme = {
  SetRowName = function(label, text) label:SetText(text) end,
  SetItemNameColor = function() return false end,
  CreateLabel = function() return Label() end,
  CreateItemIcon = function() return Stub() end,
  SetItemIcon = function() end,
  CreatePanel = function() return Frame() end,
  AccentStripe = function() end,
  CreateHeading = function() return Label() end,
  CreateDivider = function() return Stub() end,
  SetMoneyText = function(label, copper, opts)
    label.moneyShort = opts and opts.short or false
    label:SetText(tostring(copper) .. "c")
  end,
  ProfitColor = function() return 1, 1, 1 end,
  Unpack = function() return 1, 1, 1, 1 end,
}

local list, dropdown, strip
ns.Widgets = {
  CreateSearchBox = function() return Stub() end,
  CreateCheckbox = function() return Stub() end,
  CreateDropdown = function()
    dropdown = Stub({ SetOptions = function(self, o) self.options = o end,
      SetValue = function(self, v) self.value = v end })
    return dropdown
  end,
  CreateScrollList = function(_, opts)
    list = Stub({ opts = opts, SetData = function(self, d) self.data = d end })
    return list
  end,
  ShowItemOnly = function() end,
  CreateTabStrip = function(_, tabs, onSelect)
    strip = Stub({ tabs = {}, defs = tabs, onSelect = onSelect,
      Select = function(self, key) self.selected = key end })
    return strip
  end,
}

ns.Util = {
  FormatMoney = function(c) return tostring(c) .. "c" end,
  GetItemLabel = function(id) return "item" .. id end,
  Uncolored = function(t) return t end,
  -- Item 2307 is Uncommon; item 5 (a known recipe's) is Rare; others not loaded.
  GetItemQualityColor = function(id)
    if id == 2307 then return 0.12, 1, 0 end
    if id == 5 then return 0, 0.44, 0.87 end
  end,
}
do -- the real sort, so the materials order is the game's
  local real = {}
  assert(loadfile(lfs_cwd .. "/Core/Util.lua"))("Blackthornes_TS", real)
  ns.Util.CostliestFirst = real.Util.CostliestFirst
end
ns.RegisterEvent = function() end

local record = { recipeID = 1, name = "Fine Leather Boots", profession = "Leatherworking", skill = 90,
  outputItemID = 2307, recipeItems = { 2406 } }
local enchant = { recipeID = 2, name = "Enchant Bracer", profession = "Enchanting", skill = 1,
  recipeItems = { 6342 } }

local rows = {
  { recipeID = 1, record = record, name = record.name, skill = 90, outputItemID = 2307,
    cost = 80, auction = 200, disenchant = 120, profit = 120, price = 900, learn = "Drop" },
  { recipeID = 2, record = enchant, name = enchant.name, skill = 1, learn = "Trainer" },
  { recipeID = 3, record = record, name = "Known Thing", skill = 5, outputItemID = 5, known = true,
    learn = "Trainer" },
}
local asked
ns.RecipeBook = {
  GetProfessions = function() return { "Enchanting", "Leatherworking" } end,
  List = function(_, opts) asked = opts return rows end,
  LearnFrom = function() return "Drop", { "World drop (569 kinds of creature)" } end,
  KnownByText = function() return nil end,
  Value = function()
    return { cost = 80, profit = 120, backWay = "auction", price = 900, priceHow = "auction",
      payback = 8, returns = { auction = 200, disenchant = 120 },
      costDetail = { reagents = { { itemID = 2318, quantity = 7, lineCost = 70 } } } }
  end,
}
ns.Recipes = { GetLearnedProfessions = function() return { { name = "Leatherworking" } } end }

assert(loadfile(lfs_cwd .. "/UI/Columns.lua"))("Blackthornes_TS", ns)

assert(loadfile(lfs_cwd .. "/UI/HouseKit.lua"))("Blackthornes_TS", ns)
assert(loadfile(lfs_cwd .. "/UI/RecipeBookView.lua"))("Blackthornes_TS", ns)
local View = ns.RecipeBookView

local failures = 0
local function check(label, got, want)
  if got ~= want then
    failures = failures + 1
    print(string.format("  FAIL  %-52s got %s, wanted %s", label, tostring(got), tostring(want)))
  else
    print(string.format("  ok    %-52s %s", label, tostring(got)))
  end
end

View.Build(Frame())
View.Refresh()

print("\nopening")
check("opens on the character's profession", View._state.profession, "Leatherworking")
check("which the list was asked for", asked.profession, "Leatherworking")
check("learned ones left out", asked.includeKnown, false)
check("its own profession is offered first", dropdown.options[2].text, "Leatherworking")
check("then a line saying the rest are others", dropdown.options[3].text, "Other professions")
check("which cannot be picked", dropdown.options[3].header, true)
check("then the rest", dropdown.options[4].text, "Enchanting")
check("every row listed", #list.data, 3)

print("\nrows")
local lastRow
local function Draw(entry)
  local row = Frame()
  list.opts.createRow(row)
  row.name.SetTextColor = function(self, r, g, b, a) self.color = { r, g, b, a } end
  list.opts.updateRow(row, entry)
  lastRow = row
  return row.cells
end
local boots = Draw(rows[1])
check("cost", boots.cost.text, "80c")
check("sells", boots.sells.text, "200c")
check("disenchant", boots.disenchant.text, "120c")
check("profit", boots.profit.text, "120c")
check("recipe price", boots.price.text, "900c")
check("learn from", boots.learn.text, "Drop")
-- A player missed a big profit shown as one coin ("1g"): every amount in
-- the list shows its gold, silver and copper, as the other lists do.
for _, key in ipairs({ "cost", "sells", "disenchant", "profit", "price" }) do
  check(key .. " shows every coin", boots[key].moneyShort, false)
end
local ench = Draw(rows[2])
check("an enchant makes no item", ench.sells.text, "no item")
check("an unpriced profit is a dash", ench.profit.text, "--")
check("an unpriced cost is a dash", ench.cost.text, "--")
check("no item, no demand", ench.demand.text, "--")
check("no reading yet is a dash", boots.demand.text, "--")
local oldDemand = ns.Demand
ns.Demand = {
  Get = function(_, id) return id == 2307 and { level = "high" } or nil end,
  Label = function() return "High" end,
  Color = function() return "profit" end,
  Rank = function(_, reading) return reading and 3 or 0 end,
}
check("demand for the item it makes", Draw(rows[1]).demand.text, "High")
ns.Demand = oldDemand
check("a known one says so", Draw(rows[3]).learn.text, "Known")
check("a known one keeps its rarity, faded", lastRow.name.color[3] .. "/" .. lastRow.name.color[4], "0.87/0.55")
Draw(rows[1])
check("the name is in its rarity colour", lastRow.name.color[1] .. "/" .. lastRow.name.color[4], "0.12/1")
Draw(rows[2])
check("an enchant with no item stays plain", lastRow.name.color[1], 1)
list.opts.onEnter(Frame(), rows[1])
list.opts.onEnter(Frame(), rows[2])

print("\nthe pane")
list.opts.onClick(rows[1])
check("picking a row selects it", View._state.selected, 1)
check("the pane names it", View._widgets.detail.title.text, "Fine Leather Boots")
check("with who knows it", View._widgets.detail.subtitle.text,
  "Leatherworking 90  ·  nobody on this account knows it")
check("cost first", View._widgets.detail.values[1].label.text, "Cost to make")
check("payback last", View._widgets.detail.values[6].value.text, "8 crafts")
check("materials", View._widgets.detail.materials[1].label.text, "7x item2318")
check("where to learn", View._widgets.detail.learn.text, "World drop (569 kinds of creature)")
list.opts.onClick(rows[1])
check("picking it again goes back", View._state.selected, nil)

-- A recipe for a specialty not picked yet says which one it needs, first
-- (a Discord report, 2026-12-03).
local hadLearn = ns.LearnNext
ns.LearnNext = ns.LearnNext or {}
local hadName = ns.LearnNext.SpecialtyName
ns.LearnNext.SpecialtyName = function(key) return key == "gnomish" and "Gnomish Engineer" or nil end
rows[1].needs = "gnomish"
list.opts.onClick(rows[1])
check("the pane names the specialty it needs", View._widgets.detail.learn.text,
  "Needs Gnomish Engineer.\nWorld drop (569 kinds of creature)")
list.opts.onClick(rows[1])
rows[1].needs = nil
ns.LearnNext.SpecialtyName = hadName
ns.LearnNext = hadLearn

-- A player saw "and 3 more" under a 7 material recipe and could not tell
-- what made up the cost (2026-11-25): every material shows, costliest
-- first, and one with no price goes last.
local oneValue = ns.RecipeBook.Value
ns.RecipeBook.Value = function()
  local value = oneValue()
  value.costDetail = { reagents = {
    { itemID = 1, quantity = 6, lineCost = 1000 },
    { itemID = 2, quantity = 10, lineCost = 3700 },
    { itemID = 3, quantity = 20, lineCost = 9700 },
    { itemID = 4, quantity = 10, lineCost = 260 },
    { itemID = 5, quantity = 2 },
    { itemID = 6, quantity = 1, lineCost = 5000 },
    { itemID = 7, quantity = 4, lineCost = 40 },
  } }
  return value
end
list.opts.onClick(rows[1])
local mats = View._widgets.detail.materials
local seen = {}
for index = 1, 7 do seen[index] = mats[index] and mats[index].label.text or "none" end
check("all seven materials show", table.concat(seen, ", "),
  "20x item3, 1x item6, 10x item2, 6x item1, 10x item4, 4x item7, 2x item5")
check("no line says how many more", mats[8], nil)
ns.RecipeBook.Value = oneValue
list.opts.onClick(rows[1])
check("to the overview", View._widgets.detail.title.text, "Recipes to learn")

print("\npicking a profession by name")
View.SetProfession("ench")
check("part of a name is enough", View._state.profession, "Enchanting")

print("\nthe skill column")
ns.Recipes.GetLearnedProfessions = function() return { { name = "Leatherworking", skillLevel = 95 } } end
local colors = {}
ns.Theme.Unpack = function(key) colors[#colors + 1] = key return 1, 1, 1, 1 end
View.Refresh()
local function SkillColor(entry)
  colors = {}
  local row = Frame()
  list.opts.createRow(row)
  row.cells = row.cells
  local cell
  list.opts.updateRow(row, entry)
  return row.cells.skill, colors
end
local learnable = { recipeID = 9, record = record, name = "x", skill = 90, profession = "Leatherworking",
  outputItemID = 1, learn = "Trainer" }
local _, c1 = SkillColor(learnable)
local found = false
for _, key in ipairs(c1) do if key == "profit" then found = true end end
check("a recipe within your skill is green", found, true)
learnable.skill = 120
local _, c2 = SkillColor(learnable)
found = false
for _, key in ipairs(c2) do if key == "warn" then found = true end end
check("one above your skill is amber", found, true)
ns.Theme.Unpack = function() return 1, 1, 1, 1 end

print("\na second copy for Level Up")
local mainList = list
local second = View.New({ order = "skill" })
second.Build(Frame())
second.Refresh()
check("the Level Up copy asks for skill order", asked.order, "skill")
check("it keeps its own list", list ~= mainList, true)
second.SetProfession("ench")
View.SetProfession("leath")
check("its own profession", second._state.profession, "Enchanting")
check("does not move the other's", View._state.profession, "Leatherworking")

print("\nthe skill at the top right")
check("the Profit copy shows it too", View._widgets.skill ~= nil, true)
ns.Recipes.GetLearnedProfessions = function()
  return { { name = "Enchanting", skillLevel = 206, maxSkillLevel = 225 },
           { name = "Tailoring", skillLevel = 150, maxSkillLevel = 150 } }
end
local third = View.New({ order = "skill", showSkill = true })
local fitted
ns.Widgets.FitColumns = function(columns) fitted = columns end
ns.Profit = ns.Profit or {}
local oldLabels = ns.Profit.WAY_LABELS
ns.Profit.WAY_LABELS = { auction = "AH", vendor = "Vendor", disenchant = "DE" }
third.Build(Frame())
local samples = {}
for _, column in ipairs(fitted or {}) do samples[column.key] = column.sample end
check("PROFIT is measured whole, with its longest tag", samples.profit, "-99g 99s 99c (Vendor)")
check("money columns are measured with two gold digits", samples.sells, "99g 99s 99c")
ns.Widgets.FitColumns, ns.Profit.WAY_LABELS = nil, oldLabels
third.SetProfession("ench")
third.Refresh()
check("the picked profession's skill", third._widgets.skill.text, "ENCHANTING  206 / 225")
third._state.profession = "all"
third.Refresh()
check("every one of yours under All professions", third._widgets.skill.text,
  "ENCHANTING  206 / 225   ·   TAILORING  150 / 150")

print("\nthe switch at the top of a tab")
local built, refreshed = nil, 0
local tab = View.WithSwitch({ mainKey = "recipes", mainText = "MY RECIPES", mainTip = "tip",
  buildMain = function(frame) built = frame end, refreshMain = function() refreshed = refreshed + 1 end,
  learn = second })
tab.Build(Frame())
check("the tab's own view is built", built ~= nil, true)
check("and shown first", tab.view, "recipes")
check("and drawn", refreshed, 1)
check("the views are tabs", strip and #strip.defs, 2)
check("the tab showing is lit", strip.selected, "recipes")
strip.onSelect("learn")
check("a tab click shows its view", tab.view, "learn")
check("and lights that tab", strip.selected, "learn")
tab.ShowView("recipes")
tab.ShowView("learn")
check("the switch moves to Recipes to learn", tab.view, "learn")
tab.Refresh()
check("which redraws the list, not the tab's view", refreshed, 2)
tab.ShowView("nonsense")
check("an unknown view falls back to the tab's own", tab.view, "recipes")

print("\nrecipes to learn: at the average price")
local savedProfit = ns.Profit
ns.Profit = { NetFromListing = function(_, _, price) return price * 0.95 end }
local info = { outputItemID = 9, cost = 50, price = 1000, yield = 1 }
check("back from one sold at 100", View.BackAt(9, 100, 1), 95)
check("two made, twice that", View.BackAt(9, 100, 2), 190)
check("a vendor paying more wins", View.BackAt(9, 100, 1, 120), 120)
check("pays for itself after (1000 / 45, rounded up)", View.PaybackAt(info, 100), 23)
check("no profit at the average, no line", View.PaybackAt(info, 50), nil)
check("no average, no line", View.PaybackAt(info, nil), nil)
check("a recipe with no price, no line", View.PaybackAt({ outputItemID = 9, cost = 50 }, 100), nil)
ns.Profit = savedProfit

print("\nrecipes to learn: the recipe wishlist")
-- Its star column and Wishlist First (2026-11-17), only while it is on.
local starredSet, wishOn = { [2] = true }, true
local savedProfitForWish = ns.Profit
ns.Profit = setmetatable({ WayTag = function() return nil end }, { __index = savedProfitForWish })
local savedWishlist, savedWishlistUI = ns.Wishlist, ns.WishlistUI
ns.Wishlist = { IsOn = function() return wishOn end, Prune = function() return 0 end,
  Has = function(_, id) return starredSet[id] == true end }
local boxes = {}
local savedCheckbox = ns.Widgets.CreateCheckbox
ns.Widgets.CreateCheckbox = function(_, text)
  local box = Stub({ text = text, SetShown = function(self, v) self.shownNow = v end,
    SetChecked = function(self, v) self.checkedNow = v end })
  boxes[text] = box
  return box
end
local savedNewModule = ns.NewModule
ns.NewModule = ns.NewModule or function(name) local m = {} ns[name] = m return m end
assert(loadfile(lfs_cwd .. "/UI/Wishlist.lua"))("Blackthornes_TS", ns)
ns.NewModule = savedNewModule
local wish = View.New()
wish.Build(Frame())
wish.Refresh()
check("Wishlist First shows while it is on", boxes["Wishlist First"].shownNow, true)
check("starred recipes go first", list.data[1].recipeID, 2)
check("the rest keep their order", list.data[2].recipeID .. "," .. list.data[3].recipeID, "1,3")
local starRow = Frame()
list.opts.createRow(starRow)
starRow.star.SetShown = function(self, v) self.shownNow = v end
starRow.data = list.data[1]   -- the list sets it before each draw
list.opts.updateRow(starRow, list.data[1])
check("each row wears a star", starRow.star.shownNow, true)
check("a right-click offers to take it off", list.opts.menu(list.data[1])[1].text, "Take Off Wishlist")
wishOn = false
wish.Refresh()
check("off, the box hides", boxes["Wishlist First"].shownNow, false)
check("off, the order is as before", list.data[1].recipeID, 1)
starRow.data = list.data[1]
list.opts.updateRow(starRow, list.data[1])
check("off, no star", starRow.star.shownNow, false)
check("off, no menu line", list.opts.menu(list.data[1]), nil)
ns.Widgets.CreateCheckbox = savedCheckbox
ns.Wishlist, ns.WishlistUI = savedWishlist, savedWishlistUI
ns.Profit = savedProfitForWish

print("\nrecipes to learn: a narrow list keeps the name readable")
-- The Level Up tab's Learn Next showed "Encha..." in tall rows: every
-- column took its room and the name had about 60 (2026-11-17).
ns.Profit = ns.Profit or {}
ns.Profit.WayTag = ns.Profit.WayTag or function() return nil end
local narrow = View.New({ order = "skill" })
narrow.Build(Frame())
local headings = narrow._widgets.headings
headings.GetWidth = function() return 560 end
narrow.Refresh()
local set = narrow._squeezed()
check("DEMAND steps aside first", set.demand, true)
check("then DISENCHANT", set.disenchant, true)
check("SKILL stays", set.skill, nil)
check("LEARN FROM stays", set.learn, nil)
local row = Frame()
local savedCreateLabel = ns.Theme.CreateLabel
ns.Theme.CreateLabel = function()
  local label = Label()
  label.SetPoint = function(self, a, _, _, x) if a == "RIGHT" then self.right = x end end
  return label
end
list.opts.createRow(row)
ns.Theme.CreateLabel = savedCreateLabel
list.opts.updateRow(row, list.data[1])
check("the name keeps its least room", 560 + row.name.right - 30 >= View.NAME_MIN, true)
headings.GetWidth = function() return 2000 end
narrow.Refresh()
check("a wide list shows every column again", next(narrow._squeezed()), nil)

print("\nrecipes to learn: Have Skill and Learn From")
-- On the Level Up tab's copy only, shared with its LEARN NEXT line.
local config = { levelUpHaveSkill = false, levelUpLearnFrom = "trainerVendor" }
local savedConfig = ns.Config
ns.Config = { Get = function(_, k) return config[k] end, Set = function(_, k, v) config[k] = v end }
local filterAsked
ns.LearnNext = {
  LEARN_FROM = { "trainerVendor", "trainer", "vendor", "drop", "quest", "any" },
  LEARN_FROM_DEFAULT = "trainerVendor",
  Filter = function(input, o)
    filterAsked = o
    local kept, counts = {}, { drop = 0 }
    for _, entry in ipairs(input) do
      local ways = entry.place.ways
      if not (o.haveSkill and entry.locked) and (o.learnFrom == "any"
          or (o.learnFrom == "trainerVendor" and (ways.trainer or ways.vendor))
          or ways[o.learnFrom]) then
        kept[#kept + 1] = entry
      end
      if ways.drop then counts.drop = counts.drop + 1 end
    end
    return kept, counts
  end,
}
ns.RecipeBook.AllWays = function(_, rec)
  if rec == enchant then return { trainer = true } end
  return { drop = true }
end
ns.Recipes.GetLearnedProfessions = function()
  return { { name = "Enchanting", skillLevel = 50, maxSkillLevel = 75 } }
end
rows[2].profession = "Enchanting"
local plain = View.New({ order = "skill" })
plain.Build(Frame())
check("the Profit copy has no filters", plain._widgets.haveSkill, nil)
local made = {}
ns.Widgets.CreateCheckbox = function(_, text, onToggle)
  local box = Stub({ text = text, onToggle = onToggle, SetChecked = function(self, v) self.checkedNow = v end })
  made[text] = box
  return box
end
local filtered = View.New({ order = "skill", showSkill = true, filters = true })
filtered.Build(Frame())
filtered._state.profession = "all"
filtered.Refresh()
check("Have Skill shows", made["Have Skill"] ~= nil, true)
check("Learn From shows", filtered._widgets.learnFrom ~= nil, true)
check("it starts on the shared choice", filterAsked.learnFrom, "trainerVendor")
check("trainer or vendor keeps the trainer's recipe", #list.data, 1)
check("which is the enchant", list.data[1].recipeID, 2)
check("each way counted in the menu", filtered._widgets.learnFrom.options[4].note, 2)
config.levelUpLearnFrom = "any"
filtered.Refresh()
check("a choice made on LEARN NEXT is read here too", #list.data, 3)
config.levelUpHaveSkill = true
filtered.Refresh()
check("Have Skill leaves out what you can't learn yet", #list.data, 1)
check("an Enchanting recipe within 50 stays", list.data[1].recipeID, 2)
-- A player at 225 Cooking ticked Have Skill and every Cooking recipe went
-- (Discord, 2026-12-03): the game's list of professions leaves Cooking out,
-- so the view must ask for the list with Cooking and First Aid in it.
local cookingRecord = { recipeID = 4, name = "Monster Omelet", profession = "Cooking", skill = 225 }
rows[4] = { recipeID = 4, record = cookingRecord, name = cookingRecord.name, skill = 225,
  profession = "Cooking", learn = "Vendor" }
ns.RecipeBook.AllWays = function(_, rec)
  if rec == enchant or rec == cookingRecord then return { trainer = true } end
  return { drop = true }
end
ns.Recipes.GetLearnedWithSecondary = function()
  return { { name = "Cooking", skillLevel = 225, maxSkillLevel = 300 },
    { name = "Enchanting", skillLevel = 50, maxSkillLevel = 75 } }
end
filtered.Refresh()
local cookingKept = false
for _, entry in ipairs(list.data) do if entry.recipeID == 4 then cookingKept = true end end
check("Have Skill keeps a Cooking recipe at your 225", cookingKept, true)
-- Hide Bind on Pickup (2026-12-05): the same saved choice as LEARN NEXT's.
check("Hide Bind on Pickup shows", made["Hide Bind on Pickup"] ~= nil, true)
check("it starts off", filterAsked.hideBound, false)
config.levelUpHideBound = true
filtered.Refresh()
check("a choice made on LEARN NEXT is passed to the filter", filterAsked.hideBound, true)
check("and shows on the switch", made["Hide Bind on Pickup"].checkedNow, true)
made["Hide Bind on Pickup"].onToggle(false)
check("turning it off here is saved for both", config.levelUpHideBound, false)
rows[4] = nil
ns.Recipes.GetLearnedWithSecondary = nil
ns.Config, ns.LearnNext = savedConfig, nil

print("\nthe Profit: choice")
-- A player saw "(Vendor)" on every row: the PROFIT column follows the
-- Profit: choice from My Crafts, which this view did not show (2026-11-21).
local made = {}
ns.Widgets.CreateDropdown = function(_, options, onSelect)
  local box = Stub({ options = options, onSelect = onSelect,
    SetOptions = function(self, o) self.options = o end,
    SetValue = function(self, v) self.value = v end })
  made[#made + 1] = box
  return box
end
local method, listed = "vendor", 0
local savedProfit, savedList = ns.Profit, ns.RecipeBook.List
ns.Profit = {
  WAY_LABELS = { auction = "AH", vendor = "Vendor", disenchant = "DE" },
  MethodOptions = function() return { { value = "best" }, { value = "vendor" } } end,
  GetMethod = function() return method end,
  SetMethod = function(_, value) method = value end,
}
ns.RecipeBook.List = function(_, opts) listed = listed + 1 return rows end
local learn = View.New({ showSkill = true, methodChoice = true })
learn.Build(Frame())
learn.Refresh()
local picker = learn._widgets.method
check("Recipes to Learn shows it", picker ~= nil, true)
check("beside the profession list", picker == made[2], true)
check("showing the choice in use", picker and picker.value, "vendor")
listed = 0
picker.onSelect("best")
check("picking Best keeps it", method, "best")
check("and the list counts again", listed, 1)
method = "auction"
learn.Refresh()
check("a pick made on My Crafts shows here", picker.value, "auction")
local learnNext = View.New({ order = "skill", showSkill = true })
learnNext.Build(Frame())
check("Level Up's Learn Next has none", learnNext._widgets.method, nil)
ns.Profit, ns.RecipeBook.List = savedProfit, savedList

print("\nthe profession picked on another Profit view")
do
  local side = { modules = {}, moduleOrder = {}, Util = {}, Recipes = ns.Recipes,
    RegisterCommand = function() end, Config = { Get = function() end } }
  function side.NewModule(name) local m = {}; side[name] = m; return m end
  assert(loadfile(lfs_cwd .. "/Logic/Profit.lua"))("Blackthornes_TS", side)
  local savedPick = ns.Profit
  ns.Profit = setmetatable({ PickProfession = side.Profit.PickProfession,
    PickedProfession = side.Profit.PickedProfession }, { __index = savedPick })

  side.Profit.PickProfession("Enchanting"); View.Refresh()
  check("carries over to Recipes to Learn", View._state.profession, "Enchanting")
  side.Profit.PickProfession("Leatherworking"); View.Refresh()
  check("each new pick", View._state.profession, "Leatherworking")
  side.Profit.PickProfession("Cooking"); View.Refresh()
  check("one it does not list leaves it", View._state.profession, "Leatherworking")
  side.Profit.PickProfession(false); View.Refresh()
  check("All professions carries over", View._state.profession, "all")
  second.Refresh()
  check("Level Up's copy keeps its own", second._state.profession, "Enchanting")
  View.SetProfession("ench")
  check("a pick here is shared", select(2, side.Profit.PickedProfession()), "Enchanting")
  second.SetProfession("leath")
  check("Level Up's pick is not", select(2, side.Profit.PickedProfession()), "Enchanting")
  ns.Profit = savedPick
end

print("\nthe valued list is kept while nothing it reads moved")
-- A player's clip (2026-12-02): every show of Learn Next (the window opening
-- on it, the Level Up tab or the view picked) valued every recipe again, a
-- stall each time. Showing it again with nothing changed must value nothing.
do
  local savedList, savedTime = ns.RecipeBook.List, time
  local clock = 6000000
  time = function() return clock end
  local valued = 0
  ns.RecipeBook.List = function() valued = valued + 1 return rows end
  ns.Prices = ns.Prices or {}
  local savedChanges = ns.Prices.changes
  ns.Prices.changes = 1
  local kept = View.New({ order = "skill" })
  kept.Build(Frame())
  kept.Refresh()
  check("the first show values the recipes", valued, 1)
  kept.Refresh(); kept.Refresh()
  check("showing it again values nothing", valued, 1)
  check("and still lists every row", #kept._widgets.list.data, #rows)
  ns.Prices.changes = 2
  kept.Refresh()
  check("a price that moved values them again", valued, 2)
  kept._state.search = "boots"
  kept.Refresh()
  check("so does a new search", valued, 3)
  clock = clock + View.KEEP_SECONDS
  kept.Refresh()
  check("and a minute passing, all the same", valued, 4)
  ns.RecipeBook.List, time, ns.Prices.changes = savedList, savedTime, savedChanges
end

if failures > 0 then error(("%d recipes view check(s) failed"):format(failures)) end
print("\n  recipes to learn view: all checks passed")
