-- Logic/RecipeBook.lua outside WoW: recipes nobody has learned, valued.
--
--   1. A recipe item teaches the recipe the shipped book says; one the book
--      does not list is matched by name among recipes a window has shown.
--   2. What a profession window shows is laid over the book: the game's
--      materials win, a Classic recipe under a new ID keeps its recipe
--      items, and a recipe Forever added is listed from the window alone.
--   3. A recipe is costed from its materials, though no character knows it
--      (Cost:GetCraftCost with opts.recipe), and a missing price is never
--      free.
--   4. Profit is the best return less the cost; the recipe's price is the
--      cheapest of trainer, vendor and auction; payback rounds up.
--   5. The list leaves out what the character playing knows unless asked,
--      and puts the most profit first.
--   6. The tooltip says what it teaches, who knows it, cost, sells,
--      disenchant, profit and payback; nothing for any other item; nothing
--      when switched off.
--   7. Where to learn it: trainer, vendors of the player's side, drops.

local ns = {}
ns.COLORS = setmetatable({}, { __index = function() return "ffffffff" end })
ns.NewModule = function(name) local m = {} ns[name] = m return m end

local now = 1000000
time = function() return now end
GetTime = function() return now end
UnitFactionGroup = function() return "Alliance" end

local settings = { auctionCut = 0.05, valueOwnedMaterials = true }
ns.Config = {
  Get = function(_, key) return settings[key] end,
  GetCharacterKey = function() return "me" end,
}

ns.Util = {
  FormatMoney = function(c) return tostring(c) .. "c" end,
  HasFunction = function() return false end,
}

-- Items: 2318 leather, 2320 thread, 4234 heavy leather.
local LEATHER, THREAD, HEAVY = 2318, 2320, 4234
local BOOTS, CLOAK, NEWBAG, MYSHIRT = 2307, 2308, 300001, 2587
local PATTERN_BOOTS, PATTERN_CLOAK, PATTERN_NEW = 2406, 2407, 400001

ns.RECIPE_BOOK = {
  PROFESSIONS = { [165] = "Leatherworking", [197] = "Tailoring" },
  RECIPES = {
    [2158] = { 165, 90, BOOTS, 1, 1, { LEATHER, 7, THREAD, 2 }, "Fine Leather Boots" },
    [2159] = { 165, 85, CLOAK, 1, 1, { LEATHER, 10, HEAVY, 1 }, "Fine Leather Cloak", t = 550 },
    [2160] = { 165, 50, 2300, 1, 1, { LEATHER, 8 }, "Embossed Leather Vest", t = 100 },
    [2406] = { 197, 100, MYSHIRT, 1, 1, { THREAD, 1 }, "Gray Woolen Shirt", t = 180 },
  },
  ITEMS = {
    [PATTERN_BOOTS] = { 2158, 100, d = 569 },
    [PATTERN_CLOAK] = { 2159, 400, v = { "Hordey", "Orgrimmar", "H", "Alli", "Ironforge", "A" } },
  },
}

local prices = { [LEATHER] = 10, [THREAD] = 5, [PATTERN_BOOTS] = 900, [PATTERN_CLOAK] = 300 }
ns.Prices = { GetValue = function(_, id) return prices[id] end }
ns.Vendor = {
  GetUnitPrice = function(_, id) if id == THREAD then return 5 end end,
  IsLimited = function() return false end,
  GetTable = function() return {} end,
}
ns.Inventory = {
  GetBagCount = function() return 0 end,
  GetBankCount = function() return 0 end,
}

-- Who knows what: this character knows the shirt (under the book's ID).
local accountWide = { [2406] = { outputItemID = MYSHIRT, knownBy = { "me" } } }
ns.Recipes = {
  GetAny = function() return nil end,
  GetAll = function() return {} end,
  GetAccountWide = function() return accountWide end,
  GetShortCharacterName = function(_, key) return key == "alt" and "Ana" or key end,
}

-- What one craft gets back, as the Level Up tab would say.
local returns = {
  [BOOTS] = { auction = 200, disenchant = 120, vendor = 30 },
  [CLOAK] = { auction = 90, vendor = 20 },
  [NEWBAG] = { auction = 500 },
}
ns.LevelUp = {
  GetReturns = function(_, recipe)
    local r = returns[recipe.outputItemID]
    if not r then return nil end
    local copy, best, bestWay = {}, nil, nil
    for way, v in pairs(r) do copy[way] = v if not best or v > best then best, bestWay = v, way end end
    copy.best, copy.bestWay = best, bestWay
    return copy
  end,
}

local itemInfo = {
  [PATTERN_NEW] = { "Pattern: Forever Bag", 9 },
  [999] = { "Copper Ore", 7 },
  [BOOTS] = { "Fine Leather Boots", 4 }, [CLOAK] = { "Fine Leather Cloak", 4 },
  [NEWBAG] = { "Forever Bag", 1 },
}
local requested = {}
C_Item = {
  GetItemInfo = function(id)
    local i = itemInfo[id]
    if not i then return nil end
    return i[1], nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, i[2]
  end,
  RequestLoadItemDataByID = function(id) requested[id] = true end,
}

ns.db = {}

assert(loadfile(lfs_cwd .. "/Logic/Cost.lua"))("Blackthornes_TS", ns)
assert(loadfile(lfs_cwd .. "/Logic/RecipeBook.lua"))("Blackthornes_TS", ns)

local Book = ns.RecipeBook
local failures = 0

local function check(label, got, want)
  if got ~= want then
    failures = failures + 1
    print(string.format("  FAIL  %-56s got %s, wanted %s", label, tostring(got), tostring(want)))
  else
    print(string.format("  ok    %-56s %s", label, tostring(got)))
  end
end

local function Line(lines, label)
  for _, line in ipairs(lines) do if line[1] == label then return line end end
end

print("\nrecipe items")
check("a pattern teaches its recipe", Book:ForItem(PATTERN_BOOTS).name, "Fine Leather Boots")
check("with the profession", Book:ForItem(PATTERN_BOOTS).profession, "Leatherworking")
check("an ordinary item teaches nothing", Book:ForItem(999), nil)
check("an unlisted pattern, nothing seen yet", Book:ForItem(PATTERN_NEW), nil)

print("\nwhat the window showed")
Book:NoteSeen(1263000, { name = "Forever Bag", outputItemID = NEWBAG, quantityMin = 1,
  reagents = { { itemID = LEATHER, quantity = 20 } }, skillLineID = 2945 })
Book:NoteSeen(1250001, { name = "Fine Leather Cloak", outputItemID = CLOAK, quantityMin = 1,
  reagents = { { itemID = LEATHER, quantity = 12 } }, skillLineID = 165 })
check("a Forever recipe is in the book", Book:Get(1263000).name, "Forever Bag")
check("its modern skill line names the profession", Book:Get(1263000).profession, "Leatherworking")
check("an unlisted pattern now matches by name", Book:ForItem(PATTERN_NEW).recipeID, 1263000)
check("a Classic recipe moved to the game's ID", Book:Get(1250001).name, "Fine Leather Cloak")
check("the old ID still finds it", Book:Get(2159).recipeID, 1250001)
check("the game's materials win", Book:Get(1250001).reagents[1].quantity, 12)
check("it keeps its pattern", Book:ForItem(PATTERN_CLOAK).recipeID, 1250001)
check("and its trainer", Book:Get(1250001).trainerCost, 550)
check("nothing about who looked is kept", ns.db.seenRecipes[1263000].learned, nil)

print("\nwhat it is worth")
local boots = Book:Value(Book:Get(2158))
check("materials cost 7x10 + 2x5", boots.cost, 80)
check("best return is the auction", boots.back, 200)
check("profit per craft", boots.profit, 120)
check("the recipe costs its auction price", boots.price, 900)
check("bought at auction", boots.priceHow, "auction")
check("pays back after 8 crafts (900/120 rounds up)", boots.payback, 8)
local cloak = Book:Value(Book:Get(1250001))
check("the cloak's price is the cheapest: auction 300 < trainer 550", cloak.price, 300)
check("cloak profit after 12 leather", cloak.profit, -30)
check("no payback when it loses", cloak.payback, nil)
prices[LEATHER] = nil
check("an unpriced material is never free", Book:Value(Book:Get(2158)).cost, nil)
check("and no profit is claimed", Book:Value(Book:Get(2158)).profit, nil)
prices[LEATHER] = 10

print("\nthe list")
local rows = Book:List({ profession = "Leatherworking" })
check("unlearned Leatherworking recipes", #rows, 4)
check("most profit first", rows[1].name, "Forever Bag")
check("then the boots", rows[2].name, "Fine Leather Boots")
check("no tailoring here", Book:List({ profession = "Tailoring" })[1], nil)
check("known ones only when asked", #Book:List({ profession = "Tailoring", includeKnown = true }), 1)
check("searching by name", #Book:List({ search = "boots" }), 1)
local bySkill = Book:List({ profession = "Leatherworking", order = "skill" })
check("skill order starts lowest", bySkill[1].name, "Embossed Leather Vest")
check("then the next skill up", bySkill[2].name, "Fine Leather Cloak")
check("an unknown skill goes last", bySkill[#bySkill].name, "Forever Bag")

-- Learn Next values the list over frames (BeginList, ListOne, FinishList):
-- the same rows in the same order as List in one go.
for _, opts in ipairs({ { profession = "Leatherworking", order = "skill" }, { search = "boots" },
    { profession = "Tailoring", includeKnown = true }, {} }) do
  local job = Book:BeginList(opts)
  for _, id in ipairs(job.items) do Book:ListOne(job, id) end
  local stepped, whole = Book:FinishList(job), Book:List(opts)
  local same = #stepped == #whole
  for i = 1, #whole do same = same and stepped[i].recipeID == whole[i].recipeID end
  check("a step by step list matches the whole (" .. (opts.profession or opts.search or "all") .. ")", same, true)
end

print("\nthe tooltip")
local lines = Book:TooltipLines(PATTERN_BOOTS)
check("teaches", Line(lines, "Teaches")[2], "Fine Leather Boots  (Leatherworking 90)")
check("known by nobody", Line(lines, "Known by")[2], "nobody on this account")
check("cost to make", Line(lines, "Cost to make")[2], "80c")
check("sells for, after the cut", Line(lines, "Sells for")[2], "200c after the cut")
check("disenchants for", Line(lines, "Disenchants for")[2], "120c")
check("profit per craft names the AH too", Line(lines, "Profit per craft")[2], "120c  (by auction)")
check("in green", Line(lines, "Profit per craft").color, "profit")
check("pays for itself", Line(lines, "Pays for itself")[2], "after 8 crafts")
check("no Demand line without a reading", Line(lines, "Demand"), nil)

-- A reagent that binds on pickup has no price anywhere (Demonic Rune in
-- Felcloth Robe, a player's report 2026-11-14): the rest is shown, plus that
-- reagent by name, and still no profit is made up.
do
  local oldLeather, oldBound = prices[LEATHER], ns.Util.IsBoundOnPickup
  prices[LEATHER] = nil
  itemInfo[LEATHER] = { "Demonic Rune", 7 }
  ns.Util.IsBoundOnPickup = function(id) return id == LEATHER end
  local bop = Book:TooltipLines(PATTERN_BOOTS)
  check("a bound reagent: the rest, plus it by name", Line(bop, "Cost to make")[2],
    "10c, plus 7 Demonic Rune you get yourself")
  check("still shown dim", Line(bop, "Cost to make")[3], true)
  check("no profit made up", Line(bop, "Profit per craft"), nil)
  ns.Util.IsBoundOnPickup = function() return false end
  check("an unscanned reagent still says so", Line(Book:TooltipLines(PATTERN_BOOTS), "Cost to make")[2],
    "materials not scanned")
  ns.Util.IsBoundOnPickup = oldBound
  itemInfo[LEATHER] = nil
  prices[LEATHER] = oldLeather
end

-- How well the item it makes sells, as on My crafts.
local oldDemand = ns.Demand
ns.Demand = {
    Get = function(_, id) return id == BOOTS and { level = "high" } or nil end,
    Label = function() return "High" end,
    Color = function() return "profit" end,
}
check("demand for the item it makes", Line(Book:TooltipLines(PATTERN_BOOTS), "Demand")[2], "High")
check("in its colour", Line(Book:TooltipLines(PATTERN_BOOTS), "Demand").color, "profit")
ns.Demand = oldDemand
accountWide[2158] = { outputItemID = BOOTS, knownBy = { "alt" } }
Book.known = nil
check("an alt who knows it is named", Line(Book:TooltipLines(PATTERN_BOOTS), "Known by")[2], "Ana")
check("an ordinary item gets nothing", #Book:TooltipLines(999), 0)
itemInfo[BOOTS] = nil
check("an output not loaded yet says so",
  Line(Book:TooltipLines(PATTERN_BOOTS), "Sells for")[2], "loading, hover again")
check("and is asked for", requested[BOOTS], true)
itemInfo[BOOTS] = { "Fine Leather Boots", 4 }
settings.showRecipeValueOnTooltips = false
check("switched off says nothing", #Book:TooltipLines(PATTERN_BOOTS), 0)
settings.showRecipeValueOnTooltips = nil

print("\nwhere to learn it")
local short, where = Book:LearnFrom(Book:Get(1250001))
check("a trainer comes first", short, "Trainer")
check("trainer line", where[1], "Trainer, 550c")
check("only this side's vendor", where[2], "Vendor: Alli, Ironforge")
check("and no other", where[3], nil)
local dropShort, dropWhere = Book:LearnFrom(Book:Get(2158))
check("a world drop", dropShort, "Drop")
check("says how widely", dropWhere[1], "World drop (569 kinds of creature)")

print("\nthe skill Forever asks for")
-- A Classic recipe a player reported Forever moved (165 -> 140).
ns.RECIPE_BOOK.RECIPES[4097] = { 165, 165, 4456, 1, 1, { HEAVY, 4 }, "Raptor Hide Belt" }
ns.RECIPE_BOOK.ITEMS[13288] = { 4097, 2500 }
Book:Invalidate()
check("a reported Forever skill beats Classic's", Book:GetSkill(4097), 140)
check("Classic's stands where nobody said", Book:GetSkill(2158), 90)
check("an unknown recipe has none", Book:GetSkill(424242), nil)

-- The game's own recipe item tooltip.
local tooltips = {}
C_TooltipInfo = { GetItemByID = function(id) return tooltips[id] end }
ns.Util.HasFunction = function(path)
  return path == "C_TooltipInfo.GetItemByID" or path == "C_Item.IsItemDataCachedByID"
end
C_Item.IsItemDataCachedByID = function(id) return tooltips[id] ~= nil end
itemInfo[PATTERN_BOOTS] = { "Pattern: Fine Leather Boots", 9 }
itemInfo[13288] = { "Pattern: Raptor Hide Belt", 9 }
tooltips[PATTERN_BOOTS] = { lines = {
  { leftText = "Pattern: Fine Leather Boots" },
  { leftText = "Requires Tailoring (50)" },          -- the item it makes
  { leftText = "Use: Teaches you how to craft Fine Leather Boots." },
  { leftText = "|cffff2020Requires Leatherworking (75)|r" },
} }
tooltips[13288] = { lines = { { args = {
  { field = "leftText", stringVal = "Requires Leatherworking (135)" } } } } }

check("hovering reads the tooltip", Book:LearnSkill(PATTERN_BOOTS), true)
check("the recipe's own line wins", Book:GetSkill(2158), 75)
check("and is kept by item", ns.db.recipeSkills[PATTERN_BOOTS].skill, 75)
check("with what it teaches", ns.db.recipeSkills[PATTERN_BOOTS].teaches, "fine leather boots")
check("read once a session", Book:LearnSkill(PATTERN_BOOTS), false)
check("the tooltip shows it",
  Line(Book:TooltipLines(PATTERN_BOOTS), "Teaches")[2], "Fine Leather Boots  (Leatherworking 75)")

Book:SweepSkills()
check("a sweep reads held recipe items", Book:GetSkill(4097), 135)
check("the game beats a player's report", ns.db.recipeSkills[13288].skill, 135)

-- A Forever recipe with no Classic pattern is matched by name.
itemInfo[400002] = { "Pattern: Forever Bag", 9 }
tooltips[400002] = { lines = { { leftText = "Requires Leatherworking (110)" } } }
check("an unlisted pattern is read too", Book:LearnSkill(400002), true)
check("and sets its recipe's skill", Book:GetSkill(1263000), 110)

-- Saved from an earlier session: still applied after a reload.
local saved = ns.db.recipeSkills
Book:Invalidate()
check("kept skills survive a reload", Book:GetSkill(1263000), 110)
check("nothing about who looked is kept with a skill", saved[400002].owner, nil)
-- Crafted: made by any recipe, the book's or one a window showed.
check("the book's boots are crafted", Book:IsCrafted(BOOTS), true)
check("a Forever recipe's item is crafted", Book:IsCrafted(NEWBAG), true)
check("leather is not", Book:IsCrafted(LEATHER), false)
check("not an item is not", Book:IsCrafted(nil), false)

C_TooltipInfo = nil
C_Item.IsItemDataCachedByID = nil

-- 8. A recipe for a specialty the character playing can't have (a Discord
--    report, 2026-12-03: a Goblin Engineer saw Gnomish recipes in Recipes
--    to Learn). With another specialty of that line it is left off; with
--    none picked yet it stays, marked with the specialty it needs.
local has = {}
ns.LearnNext = {
  SPECIALTIES = { tribal = { 165, 10660, "Tribal Leatherworking" }, elemental = { 165, 10658, "Elemental Leatherworking" } },
  NeedsSpecialty = function(record) return record.recipeID == 2158 and "tribal" or nil end,
  HasSpecialty = function(key) return has[key] == true end,
  HasAnySpecialty = function(line)
    if line ~= 165 then return true end
    return has.tribal == true or has.elemental == true
  end,
}
local function Find(list, id)
  for _, row in ipairs(list) do if row.recipeID == id then return row end end
end
has = { elemental = true }
check("another specialty leaves the recipe off", Find(Book:List({ profession = "Leatherworking" }), 2158), nil)
check("other recipes stay", Find(Book:List({ profession = "Leatherworking" }), 2160) ~= nil, true)
has = {}
local open = Find(Book:List({ profession = "Leatherworking" }), 2158)
check("no specialty yet keeps the recipe", open ~= nil, true)
check("and says which specialty it needs", open and open.needs, "tribal")
has = { tribal = true }
local mine = Find(Book:List({ profession = "Leatherworking" }), 2158)
check("the right specialty keeps the recipe", mine ~= nil, true)
check("with no note", mine and mine.needs, nil)

-- 9. A specialty built on another (Master Swordsmith on Weaponsmith) is
--    still open to a Weaponsmith who has picked none of the three: its
--    recipes stay, marked. They were left off as another specialty's
--    (found 2026-12-04). An Armorsmith, or a Master Hammersmith, never
--    learns them, and a smith with no specialty yet still sees them.
ns.LearnNext = {
  SPECIALTIES = {
    armor = { 165, 9788, "Armorsmith" }, weapon = { 165, 9787, "Weaponsmith" },
    sword = { 165, 17039, "Master Swordsmith", "weapon" },
    hammer = { 165, 17040, "Master Hammersmith", "weapon" },
  },
  NeedsSpecialty = function(record) return record.recipeID == 2158 and "sword" or nil end,
  HasSpecialty = function(key) return has[key] == true end,
  HasAnySpecialty = function() return has.armor == true or has.weapon == true end,
}
has = { weapon = true }
local sword = Find(Book:List({ profession = "Leatherworking" }), 2158)
check("a Weaponsmith with no master pick keeps the sword recipe", sword ~= nil, true)
check("and it says which specialty it needs", sword and sword.needs, "sword")
has = { weapon = true, hammer = true }
check("a Master Hammersmith never learns it", Find(Book:List({ profession = "Leatherworking" }), 2158), nil)
has = { armor = true }
check("an Armorsmith never learns it", Find(Book:List({ profession = "Leatherworking" }), 2158), nil)
has = {}
sword = Find(Book:List({ profession = "Leatherworking" }), 2158)
check("no specialty yet keeps it", sword and sword.needs, "sword")
has = { weapon = true, sword = true }
sword = Find(Book:List({ profession = "Leatherworking" }), 2158)
check("a Master Swordsmith keeps it, with no note", sword ~= nil and sword.needs == nil, true)
ns.LearnNext = nil

-- Can Learn: the alt who could learn it (2026-11-27).
local boots = Book:ForItem(PATTERN_BOOTS)
ns.AltLevelUp = { CanLearn = function() return { { name = "Mira Ashvale", profession = "Leatherworking", skill = 162 } } end }
check("Can Learn names the alt and its skill", Book:CanLearnText(boots), "Mira Ashvale (Leatherworking 162)")
ns.AltLevelUp.CanLearn = function()
  return { { name = "Mira Ashvale", profession = "Leatherworking", skill = 98, short = true } }
end
check("Can Learn says the skill it needs when short",
  Book:CanLearnText(boots), ("Mira Ashvale at Leatherworking %d (has 98)"):format(boots.skill or 0))
ns.AltLevelUp.CanLearn = function() return {} end
check("no Can Learn when no alt can", Book:CanLearnText(boots), nil)
ns.AltLevelUp = nil
check("no Can Learn without the module", Book:CanLearnText(boots), nil)

if failures > 0 then error(("%d recipe book check(s) failed"):format(failures)) end
print("\n  recipe book: all checks passed")
