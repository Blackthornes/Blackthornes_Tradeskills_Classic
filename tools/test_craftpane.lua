-- What the craft pane beside the profession window puts in front of you, and
-- in what order, measured without a game client.
--
-- Two things here are easy to get wrong and invisible until you are standing
-- at an anvil. The list must be restricted to the profession actually open,
-- or a blacksmith is offered tailoring; and its order must be total, because
-- recipes come out of `pairs` in an arbitrary order and a comparator that
-- calls two rows equal produces a list that reshuffles itself on every
-- refresh while you are trying to click a row in it.

local ns = {}
ns.NewModule = function(name) local m = {}; ns[name] = m; return m end
ns.Theme, ns.Widgets, ns.Util = {}, {}, {}

local CraftPanel
do
  local realNew = ns.NewModule
  ns.NewModule = function(name) local m = realNew(name); CraftPanel = m; return m end
  local chunk = assert(loadfile(lfs_cwd .. "/UI/CraftPanel.lua"))
  chunk("Blackthornes_TS", ns)
  ns.NewModule = realNew
end

--------------------------------------------------------------------------------
-- The world the pane reads from
--------------------------------------------------------------------------------

-- Two blacksmithing recipes and one tailoring recipe, so "only what this
-- window is showing" has something to actually exclude.
local RECIPES = {
  [101] = { recipeID = 101, name = "Copper Chain Belt",   outputItemID = 2853 },
  [102] = { recipeID = 102, name = "Rough Sharpening Stone", outputItemID = 2862 },
  [103] = { recipeID = 103, name = "Brown Linen Shirt",   outputItemID = 2575 },
}

local ANALYSIS = {
  [101] = { priceable = true,  profit = 5000 },
  [102] = { priceable = true,  profit = 12000 },
  [103] = { priceable = false, reason = "output has no price data" },
}

local CRAFTABLE = { [101] = 3, [102] = 0, [103] = 7 }
local QUEUED = {}

ns.Recipes = { GetAll = function() return RECIPES end }

-- The real one, copied rather than stubbed: how stock drags a craft down the
-- order is the thing under test here, and a stub would only test the stub.
local function RankValue(analysis, field)
  local value = analysis[field]
  if value == nil then return -math.huge end
  if value > 0 then return value / (analysis.stockDivisor or 1) end
  return value
end

-- Crafts the player ignored, here or on the Profit tab: one list.
local IGNORED = {}

ns.Profit = {
  Analyse = function(_, recipeID) return ANALYSIS[recipeID] end,
  IsIgnored = function(_, recipeID) return IGNORED[recipeID] ~= nil end,
  GetCraftableCount = function(_, recipeID) return CRAFTABLE[recipeID] or 0 end,
  _RankValue = RankValue,
}

local SETTINGS = { hideAtPostLimit = true }

ns.Config = { Get = function(_, key) return SETTINGS[key] end }

-- The queue in the order it would actually be worked through.
local QUEUE_ORDER = {}

ns.Queue = {
  Find = function(_, recipeID)
    local entry = QUEUED[recipeID]
    if not entry then return nil end
    return 1, entry
  end,
  GetAll = function() return QUEUE_ORDER end,
}

-- Ready means "this character has the materials", which is all the crafting
-- engine knows. Whether the open window can make it is the pane's problem.
local READY = {}

ns.Crafting = {
  GetReadiness = function(_, recipeID) return READY[recipeID] == true end,
}

--------------------------------------------------------------------------------
-- Harness
--------------------------------------------------------------------------------

local passed, failed = 0, 0

local function check(label, got, want)
  local ok = got == want
  if ok then passed = passed + 1 else failed = failed + 1 end
  print(string.format("  %-56s %-10s %s", label, tostring(got), ok and "ok" or
    ("WRONG, wanted " .. tostring(want))))
end

local function names(rows)
  local out = {}
  for index, row in ipairs(rows) do out[index] = row.name end
  return table.concat(out, ", ")
end

print("")

--------------------------------------------------------------------------------
-- Which recipes appear
--------------------------------------------------------------------------------

-- No profession window answering: every cached recipe, rather than nothing.
-- An empty pane would read as broken, and the cache is the best guess there is.
check("client will not say which recipes: show them all",
  #CraftPanel:GetRows({}), 3)

-- The open window answering is the normal case, and the tailoring recipe has
-- no business on a pane docked to the blacksmithing window.
_G.C_TradeSkillUI = { GetAllRecipeIDs = function() return { 101, 102 } end }

check("blacksmithing open: the tailoring recipe is left out",
  names(CraftPanel:GetRows({ sortBy = "name" })),
  "Copper Chain Belt, Rough Sharpening Stone")

-- An empty answer is the profession window still loading, not a profession
-- with no recipes, so it falls back rather than blanking the pane.
_G.C_TradeSkillUI = { GetAllRecipeIDs = function() return {} end }
check("empty answer reads as 'no opinion', not 'nothing'",
  #CraftPanel:GetRows({}), 3)

-- Guarded because this client has API gaps, and an error here would take the
-- whole pane down rather than one row.
_G.C_TradeSkillUI = { GetAllRecipeIDs = function() error("not while closed") end }
check("client raising an error is survivable",
  #CraftPanel:GetRows({}), 3)

_G.C_TradeSkillUI = nil

--------------------------------------------------------------------------------
-- Search
--------------------------------------------------------------------------------

check("search matches on a fragment, whatever the case",
  names(CraftPanel:GetRows({ search = "LINEN" })), "Brown Linen Shirt")

check("padding either side of the search text is ignored",
  names(CraftPanel:GetRows({ search = "  copper  " })), "Copper Chain Belt")

check("no match is an empty list, not everything",
  #CraftPanel:GetRows({ search = "thorium" }), 0)

-- A plain substring, not a Lua pattern: "-" is a valid pattern character and
-- a name containing one would otherwise match nothing at all.
RECIPES[104] = { recipeID = 104, name = "Gold-Plated Buckler", outputItemID = 2866 }
ANALYSIS[104] = { priceable = true, profit = 100 }

check("a hyphen in the search is a hyphen, not a pattern",
  names(CraftPanel:GetRows({ search = "gold-plated" })), "Gold-Plated Buckler")

RECIPES[104], ANALYSIS[104] = nil, nil

--------------------------------------------------------------------------------
-- Ignored crafts
--------------------------------------------------------------------------------

-- A player asked (2026-10-14) to ignore crafts from this pane. It reads the
-- Profit tab's own list, so a craft ignored in either place is gone here,
-- counted for the "N ignored" line, and a search still finds it.
IGNORED[102] = "Rough Sharpening Stone"
check("an ignored craft is not suggested",
  names(CraftPanel:GetRows({ sortBy = "name" })), "Brown Linen Shirt, Copper Chain Belt")
check("and is counted as ignored", CraftPanel.hiddenIgnored, 1)
check("a search still finds it",
  names(CraftPanel:GetRows({ search = "sharpening" })), "Rough Sharpening Stone")
IGNORED[101], IGNORED[103] = "Copper Chain Belt", "Brown Linen Shirt"
check("every craft ignored leaves the pane empty",
  #CraftPanel:GetRows({}), 0)
check("and says how many", CraftPanel.hiddenIgnored, 3)
IGNORED[101], IGNORED[102], IGNORED[103] = nil, nil, nil
check("restored crafts come back", #CraftPanel:GetRows({}), 3)
check("and none are counted", CraftPanel.hiddenIgnored, 0)

--------------------------------------------------------------------------------
-- Order
--------------------------------------------------------------------------------

check("profit order puts the best-paying craft first",
  names(CraftPanel:GetRows({ sortBy = "profit" })),
  "Rough Sharpening Stone, Copper Chain Belt, Brown Linen Shirt")

check("an unpriced craft sorts last rather than as zero profit",
  CraftPanel:GetRows({ sortBy = "profit" })[3].name, "Brown Linen Shirt")

check("name order is alphabetical",
  names(CraftPanel:GetRows({ sortBy = "name" })),
  "Brown Linen Shirt, Copper Chain Belt, Rough Sharpening Stone")

check("an unrecognised order falls back to profit rather than erroring",
  names(CraftPanel:GetRows({ sortBy = "sideways" })),
  "Rough Sharpening Stone, Copper Chain Belt, Brown Linen Shirt")

-- Every tie falls through to the recipe ID, so the same data always sorts the
-- same way however `pairs` happened to hand it over.
do
  local tied = {
    [201] = { recipeID = 201, name = "Same Name", outputItemID = 1 },
    [202] = { recipeID = 202, name = "Same Name", outputItemID = 2 },
    [203] = { recipeID = 203, name = "Same Name", outputItemID = 3 },
  }

  local realRecipes, realAnalyse = ns.Recipes.GetAll, ns.Profit.Analyse

  ns.Recipes.GetAll = function() return tied end
  ns.Profit.Analyse = function() return { priceable = true, profit = 700 } end

  local first = CraftPanel:GetRows({ sortBy = "profit" })
  local second = CraftPanel:GetRows({ sortBy = "profit" })

  local stable = true
  for index = 1, #first do
    if first[index].recipeID ~= second[index].recipeID then stable = false end
  end

  check("identically priced crafts keep one fixed order", stable, true)
  check("and that order is by recipe ID", first[1].recipeID, 201)

  ns.Recipes.GetAll, ns.Profit.Analyse = realRecipes, realAnalyse
end

--------------------------------------------------------------------------------
-- Stock you already hold
--------------------------------------------------------------------------------

-- The bug this pane shipped with: it read `profit` and nothing else, so nine
-- of something already sitting on the auction house changed neither its place
-- in the list nor whether it was offered at all.
do
  -- Copper Chain Belt pays less than the sharpening stone, but the stone is
  -- one you already hold twenty of. Ranked on profit per unit of time rather
  -- than profit, the belt is the better use of the next ten minutes.
  ANALYSIS[102].stockDivisor = 21
  ANALYSIS[102].stock, ANALYSIS[102].posted = 20, 18

  -- The order follows the profit each the row shows, so a row never sits
  -- above one that says it pays more (a player's report, 2026-10-18).
  check("stock you hold does not move a craft above one that shows more profit",
    names(CraftPanel:GetRows({ sortBy = "profit" })),
    "Rough Sharpening Stone, Copper Chain Belt, Brown Linen Shirt")

  -- Between two that pay the same, the one you hold fewer of goes first.
  local belt = ANALYSIS[101].profit
  ANALYSIS[101].profit = ANALYSIS[102].profit
  check("stock still breaks a tie in profit",
    names(CraftPanel:GetRows({ sortBy = "profit" })),
    "Copper Chain Belt, Rough Sharpening Stone, Brown Linen Shirt")
  ANALYSIS[101].profit = belt

  local row
  for _, line in ipairs(CraftPanel:GetRows({})) do
    if line.recipeID == 102 then row = line end
  end

  check("and the row carries it, so nothing is hidden by the order alone",
    row.stock, 20)
  check("with listings counted apart from the rest", row.posted, 18)

  -- Name order is the escape hatch for finding one specific recipe, and it
  -- must stay alphabetical whatever the stock penalty is doing.
  check("name order is untouched by stock",
    names(CraftPanel:GetRows({ sortBy = "name" })),
    "Brown Linen Shirt, Copper Chain Belt, Rough Sharpening Stone")

  ANALYSIS[102].stockDivisor, ANALYSIS[102].stock, ANALYSIS[102].posted = nil, nil, nil
end

-- A loss must not be promoted by already owning a pile of it. Dividing a
-- negative by a larger divisor moves it toward zero, which would float the
-- worst overstocked craft in the list to the top.
do
  ANALYSIS[101].profit = -5000
  ANALYSIS[101].stockDivisor = 21

  check("a loss is not promoted by holding a pile of it",
    names(CraftPanel:GetRows({ sortBy = "profit" })),
    "Rough Sharpening Stone, Copper Chain Belt, Brown Linen Shirt")

  ANALYSIS[101].profit, ANALYSIS[101].stockDivisor = 5000, nil
end

--------------------------------------------------------------------------------
-- The limit set in Settings
--------------------------------------------------------------------------------

do
  ANALYSIS[102].atPostLimit = true
  ANALYSIS[102].stock, ANALYSIS[102].postLimit, ANALYSIS[102].postRoom = 10, 10, 0

  check("a craft at its limit is not suggested",
    names(CraftPanel:GetRows({ sortBy = "profit" })),
    "Copper Chain Belt, Brown Linen Shirt")

  -- Searching for a recipe by name is not asking for a suggestion, and a pane
  -- that swallowed the very thing you just typed would read as broken.
  check("but searching for it by name still finds it",
    names(CraftPanel:GetRows({ search = "sharpening" })), "Rough Sharpening Stone")

  -- Turning the setting off is meant to show them marked, not hide them.
  SETTINGS.hideAtPostLimit = false

  check("with hiding turned off it is shown instead",
    names(CraftPanel:GetRows({ sortBy = "profit" })),
    "Rough Sharpening Stone, Copper Chain Belt, Brown Linen Shirt")

  local row
  for _, line in ipairs(CraftPanel:GetRows({})) do
    if line.recipeID == 102 then row = line end
  end

  check("and marked, so it is obvious why it sits there", row.atPostLimit, true)
  check("with no room left to queue into", row.roomInCrafts, 0)

  SETTINGS.hideAtPostLimit = true

  -- The pane's own "Ignore max on hand" box lists it again without touching
  -- the setting, so the Profit tab keeps hiding it.
  check("ignoring max on hand lists it with hiding still on",
    names(CraftPanel:GetRows({ sortBy = "profit", ignoreLimit = true })),
    "Rough Sharpening Stone, Copper Chain Belt, Brown Linen Shirt")

  -- Room is in items but this pane queues crafts, and one craft can make
  -- several. Twelve items of room on a recipe yielding five is two crafts,
  -- not twelve -- that arithmetic is what turns a limit of 10 into 50.
  ANALYSIS[102].atPostLimit = false
  ANALYSIS[102].postRoom = 12
  RECIPES[102].quantityMin = 5

  local stone
  for _, line in ipairs(CraftPanel:GetRows({})) do
    if line.recipeID == 102 then stone = line end
  end

  check("room is converted from items into crafts", stone.roomInCrafts, 2)

  -- Rounded down, but never to nothing: room left over should not refuse the
  -- smallest thing you can actually make.
  ANALYSIS[102].postRoom = 3

  for _, line in ipairs(CraftPanel:GetRows({})) do
    if line.recipeID == 102 then stone = line end
  end

  check("a part-craft of room still allows one", stone.roomInCrafts, 1)

  -- No limit set at all is the default, and must stay entirely out of the way.
  ANALYSIS[102].postRoom = nil
  RECIPES[102].quantityMin = nil

  for _, line in ipairs(CraftPanel:GetRows({})) do
    if line.recipeID == 102 then stone = line end
  end

  check("no limit set means no clamp at all", stone.roomInCrafts, nil)

  ANALYSIS[102].atPostLimit, ANALYSIS[102].stock = nil, nil
  ANALYSIS[102].postLimit = nil
end

--------------------------------------------------------------------------------
-- What a row carries
--------------------------------------------------------------------------------

QUEUED[101] = { recipeID = 101, quantity = 4 }

do
  local rows = CraftPanel:GetRows({ search = "copper" })
  local row = rows[1]

  check("a queued craft reports how many are already on the queue",
    row.queued, 4)
  check("and how many the materials in the bags still cover",
    row.craftable, 3)
  check("and what one is worth", row.profit, 5000)

  -- Nothing queued must read as zero rather than nil: the row text formats it.
  local stone = CraftPanel:GetRows({ search = "sharpening" })[1]
  check("an unqueued craft reports zero rather than nothing", stone.queued, 0)

  -- The reason is what the row says instead of a price, so it has to survive.
  local shirt = CraftPanel:GetRows({ search = "shirt" })[1]
  check("an unpriced craft carries the reason it has no price",
    shirt.reason, "output has no price data")
  check("and is not claimed to be priceable", shirt.priceable, false)
end

QUEUED[101] = nil

--------------------------------------------------------------------------------
-- Craft next is scoped to the window you are standing at
--------------------------------------------------------------------------------

-- This is the bug the first in-game screenshot caught: Enchanting open, and
-- the button offering "Craft 24x Bolt of Linen Cloth". CraftRecipe on a recipe
-- the open window does not have fails silently on this client, so the button
-- would have done nothing at all and looked identical to a dead one.
do
  -- 101 and 102 are the open profession's; 501 is another profession's.
  QUEUE_ORDER = {
    { recipeID = 501, quantity = 24 },
    { recipeID = 102, quantity = 2 },
  }
  READY = { [501] = true, [102] = true }

  _G.C_TradeSkillUI = { GetAllRecipeIDs = function() return { 101, 102 } end }

  local entry, elsewhere = CraftPanel:GetNextReadyHere()

  check("skips a ready craft belonging to another profession",
    entry and entry.recipeID, 102)
  check("and counts the one it skipped, so the button can say why",
    elsewhere, 1)

  -- Nothing here to make, but the queue is not idle either. Saying "need
  -- materials" would be a lie about a craft whose materials are in the bags.
  QUEUE_ORDER = { { recipeID = 501, quantity = 24 } }

  entry, elsewhere = CraftPanel:GetNextReadyHere()
  check("nothing ready at this window offers nothing", entry, nil)
  check("but reports that the queue is not idle", elsewhere, 1)

  -- A craft that is not ready anywhere is not counted as ready elsewhere.
  READY = {}
  entry, elsewhere = CraftPanel:GetNextReadyHere()
  check("a craft short of materials is not 'ready elsewhere'", elsewhere, 0)

  -- Order is the queue's, not the recipe list's: the first workable entry wins.
  QUEUE_ORDER = {
    { recipeID = 102, quantity = 1 },
    { recipeID = 101, quantity = 1 },
  }
  READY = { [101] = true, [102] = true }

  check("takes the first workable entry in queue order",
    CraftPanel:GetNextReadyHere().recipeID, 102)

  -- No open set means the client would not say. Falling back to the first
  -- ready craft matches what the Queue tab does, rather than refusing to work.
  _G.C_TradeSkillUI = nil
  QUEUE_ORDER = { { recipeID = 501, quantity = 24 } }
  READY = { [501] = true }

  check("client will not say which profession: offers it anyway",
    CraftPanel:GetNextReadyHere().recipeID, 501)

  QUEUE_ORDER, READY = {}, {}
end

--------------------------------------------------------------------------------
-- Clearing the profession tabs on the window's right-hand edge
--------------------------------------------------------------------------------

-- Asked 2026-09-21: "the Craft queue is also overlapping the buttons to the
-- right of the blizzard UI. There are Profession buttons on the right hand
-- side of the blizzard UI". Blizzard anchors those tabs OUTSIDE the frame's
-- own rectangle, so GetRight() reports the window and not the tabs, and
-- docking at TOPRIGHT + a small gap lands straight on them.
local function FrameWithChildren(right, childRights)
  local children = {}

  for index, childRight in ipairs(childRights) do
    children[index] = {
      shown = true,
      IsShown = function(self) return self.shown end,
      GetRight = function() return childRight end,
    }
  end

  return {
    children = children,
    GetRight = function() return right end,
    GetTop = function() return 800 end,
    GetBottom = function() return 300 end,
    GetChildren = function(self) return unpack(self.children) end,
  }, children
end

do
  -- Tabs reaching 32 past the window's edge.
  local frame = FrameWithChildren(900, { 932, 880, 700 })
  check("measures how far the tabs stand out past the window",
    CraftPanel:RightOverhang(frame), 32)

  -- Nothing sticking out: the pane should not be pushed away for nothing.
  check("a window with nothing hanging off it gets no extra gap",
    CraftPanel:RightOverhang(FrameWithChildren(900, { 880, 700 })), 0)

  check("a window with no children at all is fine",
    CraftPanel:RightOverhang(FrameWithChildren(900, {})), 0)

  -- A hidden tab takes no space, so it must not push the pane out.
  local hiddenFrame, children = FrameWithChildren(900, { 932 })
  children[1].shown = false
  check("a hidden tab is not something to clear",
    CraftPanel:RightOverhang(hiddenFrame), 0)

  -- One stray child anchored far away must not fling the pane off screen.
  check("a wildly placed child is capped rather than obeyed",
    CraftPanel:RightOverhang(FrameWithChildren(900, { 5000 })), 120)

  -- A frame not laid out yet has no right edge to measure from.
  check("no coordinates yet means no clearance, not a wrong one",
    CraftPanel:RightOverhang({
      GetRight = function() return nil end,
      GetChildren = function() end,
    }), 0)

  -- Asked 2026-10-04: the tabs held in a container of their own. The
  -- container sits inside the window; the tabs in it hang out past it.
  local function Tab(left, right, top, bottom)
    return {
      IsShown = function() return true end,
      GetLeft = function() return left end,
      GetRight = function() return right end,
      GetTop = function() return top end,
      GetBottom = function() return bottom end,
    }
  end
  local container = {
    IsShown = function() return true end,
    GetRight = function() return 890 end,
    GetChildren = function() return Tab(898, 940, 760, 720), Tab(898, 940, 715, 675) end,
  }
  check("tabs inside a container of their own are cleared",
    CraftPanel:RightOverhang({
      GetRight = function() return 900 end,
      GetTop = function() return 800 end,
      GetBottom = function() return 300 end,
      GetChildren = function() return container end,
    }), 40)

  -- Something deep inside that is merely wide (a scroll area's content)
  -- starts well inside the window: not a tab.
  local scroller = {
    IsShown = function() return true end,
    GetRight = function() return 890 end,
    GetChildren = function() return Tab(400, 1000, 700, 400) end,
  }
  check("a wide frame deep inside the window is not a tab",
    CraftPanel:RightOverhang({
      GetRight = function() return 900 end,
      GetTop = function() return 800 end,
      GetBottom = function() return 300 end,
      GetChildren = function() return scroller end,
    }), 0)

  -- Nor is one at the edge but below the window.
  local below = {
    IsShown = function() return true end,
    GetRight = function() return 890 end,
    GetChildren = function() return Tab(898, 960, 290, 250) end,
  }
  check("a frame below the window is not beside it",
    CraftPanel:RightOverhang({
      GetRight = function() return 900 end,
      GetTop = function() return 800 end,
      GetBottom = function() return 300 end,
      GetChildren = function() return below end,
    }), 0)

  -- The client raising rather than answering must not take the pane down.
  check("a client that refuses GetChildren is survivable",
    CraftPanel:RightOverhang({
      GetRight = function() return 900 end,
      GetChildren = function() error("no") end,
    }), 0)
end

--------------------------------------------------------------------------------
-- Row text stops clear of the controls beside it
--------------------------------------------------------------------------------

-- Same report: "the words on teh Craft queue extend under the buttons".
-- The two lines used to take a width worked out from PANEL_WIDTH, but a row is
-- narrower than the panel -- the list is inset 14 either side and the scroll
-- bar takes 10 more -- so the text was laid out 214 wide in a 194 space, or
-- 184 with the bar. They are anchored to the row's own right edge now, which
-- no arithmetic here can get wrong, so what is left to pin down is the inset
-- itself: it has to stay wide enough for everything standing to its right.
do
  local inset = CraftPanel.TEXT_INSET
  local controls = CraftPanel.QUANTITY_WIDTH + CraftPanel.BUTTON_WIDTH

  check("the text inset clears the quantity box and the - and + buttons",
    inset > controls, true)

  -- Not just clear, but clear with room to breathe on both sides of the box.
  check("and leaves a margin around them rather than touching",
    inset - controls >= 20, true)

  -- The narrowest a row ever gets: panel, minus the list inset either side,
  -- minus the scroll bar. The name still needs somewhere to go, once the
  -- skill-up star's gutter has taken its bite out of the left as well.
  local narrowestRow = 350 - 28 - 10
  local usable = narrowestRow - inset - 8 - (CraftPanel.MARK_GUTTER or 0)

  check("a name still has usable width on the narrowest row",
    usable >= 140, true)
end

--------------------------------------------------------------------------------
-- Docking
--------------------------------------------------------------------------------

-- The pane is as tall as the window it is docked to.
local function Frame(bottom, height)
  return {
    GetTop = function() return bottom + height end,
    GetBottom = function() return bottom end,
  }
end

check("the pane takes the profession window's height",
  CraftPanel:DesiredHeight(Frame(200, 540)), 540)

-- A window shorter than the floor would leave a pane with no usable rows.
check("a short profession window does not squeeze it to nothing",
  CraftPanel:DesiredHeight(Frame(200, 90)), 220)

-- A frame that has never been laid out reports no coordinates. No answer is
-- the right answer there: Attach falls back rather than setting a height of nil.
check("a frame with no coordinates yet gets no answer, not a wrong one",
  CraftPanel:DesiredHeight({
    GetTop = function() return nil end,
    GetBottom = function() return nil end,
  }), nil)

--------------------------------------------------------------------------------
-- Level Up order
--------------------------------------------------------------------------------

do
  _G.C_TradeSkillUI = nil
  ns.LevelUp = { Compare = function(a, b)
    local band = { optimal = 1, medium = 2, easy = 3, trivial = 5 }
    local x, y = band[a.tier or ""] or 4, band[b.tier or ""] or 4
    if x ~= y then return x < y end
    if a.cost ~= b.cost then return (a.cost or math.huge) < (b.cost or math.huge) end
    return a.recipeID < b.recipeID
  end }

  ANALYSIS[101].skillUp = { tier = "easy" }
  ANALYSIS[102].skillUp = { tier = "optimal" }
  ANALYSIS[103].skillUp = { tier = "medium" }

  check("level up order: orange, yellow, green, whatever it pays",
    names(CraftPanel:GetRows({ sortBy = "levelup", ignoreLimit = true })),
    "Rough Sharpening Stone, Brown Linen Shirt, Copper Chain Belt")

  ANALYSIS[101].skillUp, ANALYSIS[102].skillUp, ANALYSIS[103].skillUp = nil, nil, nil
  ns.LevelUp = nil
end

--------------------------------------------------------------------------------
-- The queued crafts list beside the pane
--------------------------------------------------------------------------------

do
  local open = { [101] = true, [102] = true }
  READY[101], READY[103] = true, true

  local text, _, craftable = CraftPanel:QueuedStatus({ recipeID = 101, quantity = 5 }, open)
  check("ready here: says so, with how many the bags make", text, "ready, materials for 3")
  check("and its Craft button can be pressed", craftable, true)

  text, _, craftable = CraftPanel:QueuedStatus({ recipeID = 103, quantity = 1 }, open)
  check("ready but for another profession: says so", text, "ready, in another profession")
  check("and cannot be crafted from this window", craftable, false)

  text, _, craftable = CraftPanel:QueuedStatus({ recipeID = 102, quantity = 1 }, open)
  check("not ready: cannot be crafted", craftable, false)

  ns.Crafting.active = { recipeID = 102 }
  text = CraftPanel:QueuedStatus({ recipeID = 102, quantity = 1 }, open)
  check("the craft under way says so", text, "crafting now")
  ns.Crafting.active = nil

  READY[101], READY[103] = nil, nil
end

--------------------------------------------------------------------------------
-- Rows stay put while the list is held
--------------------------------------------------------------------------------

-- Queueing a craft ranks it lower in the profit order (more of it coming).
-- With the order held, the row stays where it was clicked.
do
  local savedOpen = _G.C_TradeSkillUI
  _G.C_TradeSkillUI = nil
  local held = { [103] = 1, [101] = 2 }

  check("a held order keeps rows where they were",
    names(CraftPanel:GetRows({ sortBy = "name", keepOrder = held })),
    "Brown Linen Shirt, Copper Chain Belt, Rough Sharpening Stone")

  check("with nothing held, the sort decides",
    names(CraftPanel:GetRows({ sortBy = "name" })),
    "Brown Linen Shirt, Copper Chain Belt, Rough Sharpening Stone")

  check("a new row goes after the held ones",
    names(CraftPanel:GetRows({ sortBy = "name", keepOrder = { [102] = 1, [101] = 2 } })),
    "Rough Sharpening Stone, Copper Chain Belt, Brown Linen Shirt")

  check("changing the sort changes what the order is held for",
    CraftPanel:OrderKey({ sortBy = "name" }) ~= CraftPanel:OrderKey({ sortBy = "profit" }), true)

  check("changing the search does too",
    CraftPanel:OrderKey({ sortBy = "name", search = "" }) ~= CraftPanel:OrderKey({ sortBy = "name", search = "belt" }), true)

  -- The order is held only while the cursor is on the pane, so prices read
  -- after it opened sort the rows once the cursor is away.
  local savedFrame = CraftPanel.frame
  local over = true
  CraftPanel.frame = { IsMouseOver = function() return over end }
  check("the order is held while the cursor is on the pane", CraftPanel:MouseOver(), true)
  over = false
  check("and not once it leaves", CraftPanel:MouseOver(), false)
  CraftPanel.frame = { IsMouseOver = function() error("secret") end }
  check("a client that will not say holds nothing", CraftPanel:MouseOver(), false)
  CraftPanel.frame = savedFrame

  _G.C_TradeSkillUI = savedOpen
end

--------------------------------------------------------------------------------
-- The box on each row is how many are queued
--------------------------------------------------------------------------------

-- Typing a number, or pressing - and +, sets the recipe's own entry to it.
do
  local calls = {}
  local savedFind = ns.Queue.Find
  local entries = { [101] = { recipeID = 101, quantity = 3 } }
  ns.Queue.Find = function(_, recipeID) local e = entries[recipeID]; if e then return 1, e end end
  ns.Queue.Add = function(_, recipeID, n) calls[#calls + 1] = ("add %d %d"):format(recipeID, n) end
  ns.Queue.SetQuantity = function(_, recipeID, n) calls[#calls + 1] = ("set %d %d"):format(recipeID, n) end
  ns.Warn, ns.Print = function() end, function() end

  local line = { recipeID = 101, name = "Copper Chain Belt", queued = 3 }

  CraftPanel:SetQueued(line, 5)
  check("typing 5 over 3 queued queues 2 more", calls[#calls], "add 101 2")

  CraftPanel:SetQueued(line, 1)
  check("typing 1 over 3 queued lowers it to 1", calls[#calls], "set 101 1")

  CraftPanel:SetQueued(line, 0)
  check("typing 0 takes it off", calls[#calls], "set 101 0")

  local before = #calls
  CraftPanel:SetQueued(line, 3)
  check("typing the same number changes nothing", #calls, before)

  CraftPanel:SetQueued({ recipeID = 102, name = "Rough Sharpening Stone", queued = 0 }, 4)
  check("typing into a row with nothing queued queues that many", calls[#calls], "add 102 4")

  -- The Keep in stock limit still caps what the box can add.
  CraftPanel:SetQueued({ recipeID = 102, name = "Rough Sharpening Stone", queued = 0,
    roomInCrafts = 2, postLimit = 2 }, 5)
  check("the stock limit still caps it", calls[#calls], "add 102 2")

  ns.Queue.Find = savedFind
end

--------------------------------------------------------------------------------
-- A queue change shows on the spot
--------------------------------------------------------------------------------

-- kronosbest: "a noticeable ~1s delay from the button is pressed to when it
-- shows up". The rows on screen and the queued list update on the change
-- itself; only the full re-pricing waits.
do
  local savedFind, savedCount, savedGetAll = ns.Queue.Find, ns.Queue.Count, ns.Queue.GetAll
  local entries = { [101] = { recipeID = 101, quantity = 4 } }
  ns.Queue.Find = function(_, recipeID) local e = entries[recipeID]; if e then return 1, e end end
  ns.Queue.Count = function() return 1 end
  ns.Queue.GetAll = function() return { entries[101] } end

  local data = { { recipeID = 101, queued = 3 }, { recipeID = 102, queued = 0 } }
  local redrawn, requested, queuedDrawn = 0, 0, 0
  local saved = { frame = CraftPanel.frame, list = CraftPanel.list, IsCollapsed = CraftPanel.IsCollapsed,
    UpdateCraftButton = CraftPanel.UpdateCraftButton, UpdateClearButton = CraftPanel.UpdateClearButton,
    UpdateSummary = CraftPanel.UpdateSummary, RefreshQueued = CraftPanel.RefreshQueued,
    RequestRefresh = CraftPanel.RequestRefresh }

  CraftPanel.frame = { IsShown = function() return true end }
  CraftPanel.list = { GetData = function() return data end, Refresh = function() redrawn = redrawn + 1 end }
  CraftPanel.IsCollapsed = function() return false end
  CraftPanel.UpdateCraftButton, CraftPanel.UpdateClearButton, CraftPanel.UpdateSummary =
    function() end, function() end, function() end
  CraftPanel.RefreshQueued = function() queuedDrawn = queuedDrawn + 1 end
  CraftPanel.RequestRefresh = function() requested = requested + 1 end

  CraftPanel:OnQueueChanged()
  check("the row's queued number is the queue's, straight away", data[1].queued, 4)
  check("a row with nothing queued reads zero", data[2].queued, 0)
  check("the rows on screen are redrawn at once", redrawn, 1)
  check("so is the queued crafts list", queuedDrawn, 1)
  check("and the full refresh still follows", requested, 1)

  for key, value in pairs(saved) do CraftPanel[key] = value end
  ns.Queue.Find, ns.Queue.Count, ns.Queue.GetAll = savedFind, savedCount, savedGetAll
end

-- Quick + clicks cannot run past the stock limit read before the first one.
do
  local added = 0
  local savedAdd = ns.Queue.Add
  ns.Queue.Add = function(_, _, n) added = added + n end
  ns.Warn, ns.Print = function() end, function() end
  local savedFind = ns.Queue.Find
  local entry
  ns.Queue.Find = function() if entry then return 1, entry end end

  local line = { recipeID = 101, name = "Copper Chain Belt", queued = 0, roomInCrafts = 2, postLimit = 2 }
  for _ = 1, 3 do
    CraftPanel:SetQueued(line, added + 1)
    entry = { recipeID = 101, quantity = added }
  end
  check("three quick + clicks with room for two queue two", added, 2)

  ns.Queue.Add, ns.Queue.Find = savedAdd, savedFind
end

--------------------------------------------------------------------------------
-- Clear queue asks first
--------------------------------------------------------------------------------

-- A queue can take a while to build, so one stray click must not empty it.
do
  local now, cleared, count = 100, 0, 3
  local savedGetTime, savedTimer = _G.GetTime, _G.C_Timer
  _G.GetTime = function() return now end
  _G.C_Timer = { After = function() end }
  ns.Print = function() end
  ns.Queue.Count = function() return count end
  ns.Queue.Clear = function() cleared = cleared + 1; count = 0 end

  local button = { SetText = function(self, text) self.text = text end,
    SetEnabledState = function(self, on) self.enabled = on end,
    SetConfirming = function(self, on) self.confirming = on end,
    label = { SetTextColor = function() end } }
  ns.Theme.Unpack = function() return 1, 1, 1 end
  CraftPanel.clearButton = button

  CraftPanel:OnClearClicked()
  check("the first click on Clear queue empties nothing", cleared, 0)
  check("and asks for a second click", button.text, "Click to clear")
  check("with a red border while it waits", button.confirming, true)

  CraftPanel:OnClearClicked()
  check("a second click soon after empties the queue", cleared, 1)
  check("and the button reads Clear queue again", button.text, "Clear queue")
  check("and its border is back to normal", button.confirming, false)

  count = 3
  CraftPanel:UpdateClearButton()
  CraftPanel:OnClearClicked()
  now = now + 10
  CraftPanel:OnClearClicked()
  check("a second click long after only asks again", cleared, 1)

  CraftPanel.clearButton, CraftPanel.clearArmedUntil = nil, nil
  _G.GetTime, _G.C_Timer = savedGetTime, savedTimer
end

--------------------------------------------------------------------------------
-- A refresh an event asks for is spread over frames
--------------------------------------------------------------------------------

-- Every craft in a run changes the bags, and pricing every recipe in one
-- frame each time was a hitch per craft (2026-10-09). Event refreshes now work
-- the rows out a few at a time and show them all at once when done; clicks
-- and typing still refresh on the spot.
do
  _G.C_TradeSkillUI = nil
  local workers = {}
  ns.Util.NewWorker = function(opts)
    local w = { opts = opts, running = false }
    function w:Start(items) self.items, self.index, self.running = items, 0, true; workers[#workers + 1] = self; return self end
    function w:Cancel() self.running = false end
    function w:Step()
      if not self.running then return end
      self.index = self.index + 1
      if self.index <= #self.items then self.opts.onItem(self.items[self.index], self.index, self) end
      if self.index >= #self.items then self.running = false; self.opts.onDone(self) end
    end
    return w
  end

  local applied, asked = {}, 0
  local saved = { CraftPanel.BeginRefresh, CraftPanel.ApplyRows, CraftPanel.IsShown,
    CraftPanel.IsCollapsed, CraftPanel.RequestRefresh }
  CraftPanel.BeginRefresh = function() return { sortBy = "name" } end
  CraftPanel.ApplyRows = function(_, rows) applied[#applied + 1] = names(rows) end
  CraftPanel.IsShown = function() return true end
  CraftPanel.IsCollapsed = function() return false end
  CraftPanel.RequestRefresh = function() asked = asked + 1 end

  CraftPanel:RefreshInSlices()
  local w = workers[1]
  check("an event refresh starts working through the recipes", w and w.running, true)
  w:Step()
  check("nothing is shown halfway", #applied, 0)
  CraftPanel:RefreshInSlices()
  check("a second ask while one runs starts nothing new", #workers, 1)
  w:Step() w:Step()
  check("the rows show once all are worked out", applied[1],
    "Brown Linen Shirt, Copper Chain Belt, Rough Sharpening Stone")
  check("and the second ask runs after it", asked, 1)

  CraftPanel:RefreshInSlices()
  local second = workers[2]
  CraftPanel:Refresh()
  check("a refresh at once drops the one under way", second.running, false)
  check("and shows its own rows", #applied, 2)

  CraftPanel.BeginRefresh, CraftPanel.ApplyRows, CraftPanel.IsShown,
    CraftPanel.IsCollapsed, CraftPanel.RequestRefresh = unpack(saved)
  ns.Util.NewWorker = nil
end

-- The pane counts profit the way the Profit tab's "Profit:" choice says
-- (2026-10-24). Auction is the sale it always counted, so no method then.
do
  local realAnalyse, realGetMethod, realDescribe =
    ns.Profit.Analyse, ns.Profit.GetMethod, ns.Profit.DescribeWays
  local asked = {}
  local pick = "best"
  ns.Profit.GetMethod = function() return pick end
  ns.Profit.Analyse = function(_, recipeID, _, method)
    asked[#asked + 1] = method or "none"
    local base = ANALYSIS[recipeID]
    if not method then return base end
    if recipeID == 101 then
      return { priceable = true, profit = 20000, via = "disenchant", ways = {} }
    end
    return { priceable = base.priceable, profit = base.profit, reason = base.reason,
      via = base.priceable and "auction" or nil, ways = {} }
  end
  ns.Profit.DescribeWays = function(_, analysis)
    return analysis.via and { { way = analysis.via, label = "If disenchanted", profit = analysis.profit, chosen = true } } or {}
  end

  check("Best is asked for by name", CraftPanel.PaneMethod(), "best")
  local rows = CraftPanel:GetRows({ sortBy = "profit" })
  check("the pane asks the profit for the picked way", asked[1], "best")
  check("Sort by Profit follows the new numbers", rows[1].name, "Copper Chain Belt")
  check("the row knows which way won", rows[1].via, "disenchant")
  check("and what each way makes, for the hover", #rows[1].ways, 1)

  pick, asked = "auction", {}
  check("Auction is the sale the pane always counted", CraftPanel.PaneMethod(), nil)
  rows = CraftPanel:GetRows({ sortBy = "profit" })
  check("so no way is asked for", asked[1], "none")
  check("the order is as it was", rows[1].name, "Rough Sharpening Stone")
  check("and no way is named", rows[1].via, nil)

  pick, asked = "vendor", {}
  CraftPanel:GetRows({ sortBy = "profit", method = nil, methodRead = true })
  check("a refresh that read Auction is not asked again", asked[1], "none")

  check("the order is worked out again when the choice moves",
    CraftPanel:OrderKey({ method = "best" }) ~= CraftPanel:OrderKey({}), true)

  ns.Profit.Analyse, ns.Profit.GetMethod, ns.Profit.DescribeWays =
    realAnalyse, realGetMethod, realDescribe
end


do
  -- Alt-click on a row opens the Keep in Stock box and queues nothing;
  -- a craft with nothing to hold opens nothing (2026-11-17).
  local oldAlt, oldBox, oldQueue, oldTip = rawget(_G, "IsAltKeyDown"), ns.StockBox, ns.Queue, rawget(_G, "GameTooltip")
  local opened, added = {}, 0
  _G.IsAltKeyDown = function() return true end
  _G.GameTooltip = { Hide = function() end }
  ns.StockBox = { Open = function(_, itemID, name) opened[#opened + 1] = { itemID = itemID, name = name } end }
  ns.Queue = setmetatable({ Add = function() added = added + 1 end, Remove = function() added = added + 1 end },
    { __index = oldQueue })
  CraftPanel.OnRowClick({ recipeID = 101, outputItemID = 5001, name = "Runecloth Bag" }, nil, "LeftButton")
  check("Alt-click opens the Keep in Stock box", opened[1] and opened[1].itemID, 5001)
  check("for that craft", opened[1] and opened[1].name, "Runecloth Bag")
  CraftPanel.OnRowClick({ recipeID = 101, outputItemID = 5001, name = "Runecloth Bag" }, nil, "RightButton")
  check("Alt-right-click opens it too", #opened, 2)
  check("Alt-click queues and removes nothing", added, 0)
  CraftPanel.OnRowClick({ recipeID = 104, name = "Enchant Bracer" }, nil, "LeftButton")
  check("a craft with nothing to hold opens nothing", #opened, 2)
  check("and queues nothing", added, 0)
  _G.IsAltKeyDown, ns.StockBox, ns.Queue, _G.GameTooltip = oldAlt, oldBox, oldQueue, oldTip
end

--------------------------------------------------------------------------------
-- Upgrades Only (the owner, 2026-11-24)
--------------------------------------------------------------------------------

-- Ticked, the pane lists only crafts that make an upgrade for the character
-- playing, as Equipment answers it. Upgrades at their Keep in stock limit
-- still show (made to wear, not to sell), ignored crafts stay hidden, and a
-- search narrows the upgrades further.
do
  local oldUpgrades, oldSettings = ns.Upgrades, SETTINGS
  local UPGRADE_ITEMS = { [2853] = true }   -- Copper Chain Belt
  local ENCHANTS = { [103] = { slot = "Chest" } }
  local equipment = {}
  ns.Upgrades = {
    Equipment = function() return equipment end,
    IsEnabled = function() return SETTINGS.showUpgradeArrows ~= false end,
    IsUpgrade = function(_, itemID) return UPGRADE_ITEMS[itemID] == true end,
    EnchantFor = function(_, recipeID) return ENCHANTS[recipeID] end,
  }
  SETTINGS = setmetatable({}, { __index = oldSettings })

  check("off, every craft shows", #CraftPanel:GetRows({}), 3)
  check("on, only upgrades and upgrade enchants show",
    names(CraftPanel:GetRows({ sortBy = "name", upgradesOnly = true })),
    "Brown Linen Shirt, Copper Chain Belt")
  check("a search narrows the upgrades",
    names(CraftPanel:GetRows({ search = "copper", upgradesOnly = true })), "Copper Chain Belt")
  check("a search never finds what is not an upgrade",
    #CraftPanel:GetRows({ search = "sharpening", upgradesOnly = true }), 0)

  ANALYSIS[101].atPostLimit = true
  check("off, an upgrade at its limit is hidden",
    names(CraftPanel:GetRows({ sortBy = "name" })), "Brown Linen Shirt, Rough Sharpening Stone")
  check("on, it still shows",
    names(CraftPanel:GetRows({ sortBy = "name", upgradesOnly = true })),
    "Brown Linen Shirt, Copper Chain Belt")
  ANALYSIS[101].atPostLimit = nil

  IGNORED[101] = "Copper Chain Belt"
  check("an ignored upgrade stays hidden",
    names(CraftPanel:GetRows({ upgradesOnly = true })), "Brown Linen Shirt")
  check("and is counted", CraftPanel.hiddenIgnored, 1)
  IGNORED[101] = nil

  check("the order key changes with the box",
    CraftPanel:OrderKey({ upgradesOnly = true }) ~= CraftPanel:OrderKey({}), true)

  -- The setting counts only while the box can show.
  SETTINGS.craftPaneUpgradesOnly = true
  check("ticked with Equipment there, it is on", CraftPanel:UpgradesOnly(), true)
  SETTINGS.showUpgradeArrows = false
  check("with the arrows off, it is off", CraftPanel:UpgradesOnly(), false)
  SETTINGS.showUpgradeArrows = nil
  equipment = nil
  check("without Equipment, it is off", CraftPanel:UpgradesOnly(), false)
  equipment = {}

  -- The box shows only while Equipment can answer, and the search box gives
  -- it room, then takes the room back.
  local function Fake(width)
    local f = { width = width, shown = false }
    function f:GetWidth() return self.width end
    function f:SetSize(w) self.width = w end
    function f:Show() self.shown = true end
    function f:Hide() self.shown = false end
    return f
  end
  local savedBox, savedSearch = CraftPanel.upgradesBox, CraftPanel.search
  CraftPanel.upgradesBox, CraftPanel.search = Fake(110), Fake(500)
  CraftPanel:UpdateUpgradesBox()
  check("with Equipment, the box shows", CraftPanel.upgradesBox.shown, true)
  local narrow = CraftPanel.search.width
  equipment = nil
  CraftPanel:UpdateUpgradesBox()
  check("without it, the box hides", CraftPanel.upgradesBox.shown, false)
  check("and the search box takes the room back", CraftPanel.search.width > narrow, true)
  equipment = {}
  CraftPanel.upgradesBox, CraftPanel.search = savedBox, savedSearch

  ns.Upgrades, SETTINGS = oldUpgrades, oldSettings
end

--------------------------------------------------------------------------------
-- A craft never scanned
--------------------------------------------------------------------------------

-- On Discord (2026-12-04): Tooled Leather Epaulets, never scanned, showed
-- 8g 75s 97c each here while its tooltip said a 19g loss. Its price was the
-- materials plus the markup, so the profit was the markup and nothing more.
do
  RECIPES[105] = { recipeID = 105, name = "Tooled Leather Epaulets", outputItemID = 5964 }
  ANALYSIS[105] = { priceable = true, priceDerived = true, profit = 87597 }
  local rows = CraftPanel:GetRows({ sortBy = "profit" })
  local epaulets
  for _, row in ipairs(rows) do if row.recipeID == 105 then epaulets = row end end
  check("a never-scanned craft shows no profit", epaulets.priceable, false)
  check("it says not scanned yet", epaulets.reason, "not scanned yet")
  check("and is marked for the tooltip", epaulets.priceDerived, true)
  check("it sorts after the crafts that are priced", rows[3].priceable, false)
  check("the best-paying craft stays first", rows[1].name, "Rough Sharpening Stone")
  ANALYSIS[105].priceDerived = nil
  rows = CraftPanel:GetRows({ sortBy = "profit" })
  check("once scanned, its profit shows and leads", rows[1].name, "Tooled Leather Epaulets")
  RECIPES[105], ANALYSIS[105] = nil, nil
end

print("")
if failed > 0 then
  error(string.format("FAIL -- %d of %d craft pane checks wrong", failed, passed + failed))
end
print(string.format("PASS -- the craft pane lists and orders correctly (%d checks)", passed))
print("")
