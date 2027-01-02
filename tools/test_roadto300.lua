-- Logic/RoadPlan.lua outside WoW.
--
-- Road to 300 (the owner said build it, 2026-10-20). What must hold:
--   1. The chance a craft gives a point: 1 below yellow, (grey - skill) /
--      (grey - yellow) from yellow to grey, 0 at grey.
--   2. Each stretch takes the recipe cheapest a point, known or taught by a
--      trainer or vendor of the player's side; its price counted once.
--   3. A step is one recipe in one colour: orange is "every craft",
--      yellow "most crafts", green "some crafts", and its crafts are
--      1 / chance a point. Green is taken only when nothing orange or
--      yellow is there.
--   4. Trainer steps at Classic's ranks, Journeyman at 50 to 150 and so on,
--      a level chip and "You're level N." when the level is short.
--   5. Steps below the skill now are done; what the bags and bank hold
--      comes off once, in order, and the footer says how much it saved.
--   6. Queue Step queues a known recipe's crafts, or a recipe still to
--      learn's materials on the list to buy; Queue All every step left.
--   7. The plan is kept by key and worked out again when it moves.
--   8. The list shows the steps left first, the done ones after.

local GLOBALS = { "time", "GetTime", "UnitFactionGroup", "GetRealZoneText", "GetLocale",
  "UnitLevel", "C_Timer", "C_Map", "C_QuestLog", "GetProfessions", "GetProfessionInfo", "IsPlayerSpell" }
local saved = {}
for _, key in ipairs(GLOBALS) do saved[key] = _G[key] end

local ns = {}
ns.COLORS = setmetatable({}, { __index = function() return "ffffffff" end })
ns.NewModule = function(name) local m = {} ns[name] = m return m end
local printed = {}
ns.Print = function(text) printed[#printed + 1] = text end
ns.Debug = function() end

time = function() return 1000 end
GetTime = function() return 1000 end
UnitFactionGroup = function() return "Alliance" end
GetRealZoneText = function() return "Ironforge" end
GetLocale = function() return "enUS" end
UnitLevel = function() return 15 end
C_Timer = nil
C_Map = nil

local settings = { auctionCut = 0.05, valueOwnedMaterials = true }
ns.Config = {
  Get = function(_, key) return settings[key] end,
  GetCharacterKey = function() return "me" end,
}
ns.Util = {
  FormatMoney = function(c) return tostring(c) .. "c" end,
  HasFunction = function() return false end,
  GetItemLabel = function(id)
    local names = { [2840] = "Copper Bar", [2835] = "Rough Stone", [3470] = "Rough Grinding Stone",
      [2851] = "Copper Chain Belt", [2862] = "Rough Sharpening Stone", [3478] = "Coarse Grinding Stone",
      [2836] = "Coarse Stone" }
    return names[id] or ("item " .. id)
  end,
  Uncolored = function(text) return text end,
  GetVendorSellPrice = function(id) return ({ [5467] = 9, [6889] = 2 })[id] end,
}

local BAR, ROUGH, COARSE = 2840, 2835, 2836
ns.RECIPE_BOOK = {
  PROFESSIONS = { [164] = "Blacksmithing", [185] = "Cooking" },
  RECIPES = {
    -- Rough Sharpening Stone, a starter: orange to 15, grey at 45.
    [1] = { 164, 1, 2862, 1, 1, { ROUGH, 1 }, "Rough Sharpening Stone", s = 1 },
    -- Rough Grinding Stone, known: orange to 45, grey at 65.
    [2] = { 164, 25, 3470, 1, 1, { ROUGH, 2 }, "Rough Grinding Stone", t = 10 },
    -- Copper Chain Belt, taught by a trainer: orange to 120, grey 150.
    [3] = { 164, 35, 2851, 1, 1, { BAR, 6 }, "Copper Chain Belt", t = 50 },
    -- Coarse Grinding Stone, from a trainer at 75, cheap.
    [4] = { 164, 75, 3478, 1, 1, { COARSE, 2 }, "Coarse Grinding Stone", t = 200 },
    -- Taught by nobody: never on the road.
    [5] = { 164, 30, 9999, 1, 1, { BAR, 1 }, "Dropped Thing" },
    -- Imperial Plate Belt: plans no trainer or vendor has, from a quest.
    [16647] = { 164, 265, 12424, 1, 1, { BAR, 22 }, "Imperial Plate Belt" },
    -- Cooking: Classic's Basic Campfire, Forever's remade one (grey at 5)
    -- and Roasted Kodo Meat, known, from meat nobody lists.
    [818] = { 185, 1, 0, 1, 1, { 4470, 1 }, "Basic Campfire", s = 1 },
    [1229737] = { 185, 1, 279981, 1, 1, { 4470, 1 }, "Basic Campfire", f = 1, y = 1, g = 5, s = 1 },
    [6414] = { 185, 35, 5474, 2, 2, { 5467, 1, 2678, 1 }, "Roasted Kodo Meat" },
    [8604] = { 185, 1, 6888, 1, 1, { 6889, 1, 2678, 1 }, "Herb Baked Egg", s = 1 },
  },
  ITEMS = { [12688] = { 16647, 12000 } },
}
ns.LEARN_SPOTS = {
  SKILLS = {
    [1] = { 1, 15, 45 },
    [2] = { 25, 45, 65 },
    [3] = { 35, 120, 150 },
    [4] = { 75, 300, 310 },
    [5] = { 30, 300, 310 },
    [16647] = { 265, 285, 305 },
    [818] = { 1, 25, 75 },
    [6414] = { 35, 75, 115 },
    [8604] = { 1, 45, 85 },
  },
  TRAINERS = {
    [164] = {
      { "Horde Hank", "Orgrimmar", 50, 50, "H", 300 },
      { "Apprentice Al", "Ironforge", 10, 20, "A", 75 },
      { "Journey Jo", "Ironforge", 52, 41, "A", 150 },
      { "Master Mo", "Ironforge", 50, 40, "A", 300 },
    },
  },
  MATERIALS = {},
  MADE = {},
  VENDORS = {},
}

local prices = { [BAR] = 20, [ROUGH] = 5, [COARSE] = 3, [4470] = 1, [2678] = 1, [12359] = 100 }
ns.Prices = { GetValue = function(_, id) return prices[id] end, scanCount = 1 }
ns.Vendor = {
  GetUnitPrice = function() return nil end,
  IsLimited = function() return false end,
  GetTable = function() return {} end,
}
local bags = { [BAR] = 51 }
local bank = { [BAR] = 10 }
ns.Inventory = {
  changes = 1,
  GetBagCount = function(_, id) return bags[id] or 0 end,
  GetBankCount = function(_, id) return bank[id] or 0 end,
  GetCharacterBagCount = function(_, _, id) return bags[id] or 0 end,
}
ns.Recipes = {
  GetAny = function() return nil end,
  GetAll = function() return {} end,
  GetAccountWide = function()
    return { [1] = { knownBy = { "me" } }, [2] = { knownBy = { "me" } }, [6414] = { knownBy = { "me" } } }
  end,
  GetShortCharacterName = function(_, key) return key end,
  GetLearnedProfessions = function()
    return { { name = "Blacksmithing", skillLineID = 2938, skillLevel = 62, maxSkillLevel = 75, learned = true } }
  end,
}
ns.db = { characters = { me = { recipesCachedAt = 5 } } }
ns.charDb = {}

assert(loadfile(lfs_cwd .. "/Logic/Cost.lua"))("Blackthornes_TS", ns)
assert(loadfile(lfs_cwd .. "/Logic/RecipeBook.lua"))("Blackthornes_TS", ns)
assert(loadfile(lfs_cwd .. "/Logic/Waypoints.lua"))("Blackthornes_TS", ns)
assert(loadfile(lfs_cwd .. "/Logic/LearnNext.lua"))("Blackthornes_TS", ns)
assert(loadfile(lfs_cwd .. "/Logic/RoadPlan.lua"))("Blackthornes_TS", ns)
assert(loadfile(lfs_cwd .. "/Logic/Welcome.lua"))("Blackthornes_TS", ns)
ns.LevelUp = {
  GetReturns = function(_, record)
    if record.outputItemID == 2851 then return { best = 1800, bestWay = "auction" } end
    return nil
  end,
}

local Road = ns.RoadPlan
local failures = 0
local function check(label, got, want)
  if got ~= want then
    failures = failures + 1
    print(string.format("  FAIL  %-56s got %s, wanted %s", label, tostring(got), tostring(want)))
  else
    print(string.format("  ok    %-56s %s", label, tostring(got)))
  end
end

print("\nthe chance of a point")
local belt = ns.RecipeBook:Get(3)
check("below yellow, every craft", Road.Chance(belt, 60), 1)
check("halfway from yellow to grey", Road.Chance(belt, 135), 0.5)
check("grey gives nothing", Road.Chance(belt, 150), 0)

print("\nthe colours, as the game paints them")
-- Light Armor Kit: yellow at 30, green at 45, grey at 60.
local kit = { yellow = 30, grey = 60, skill = 1 }
check("orange below yellow", Road.Tier(kit, 29), "optimal")
check("yellow from 30", Road.Tier(kit, 30), "medium")
check("still yellow at 44", Road.Tier(kit, 44), "medium")
check("green from 45", Road.GreenFrom(kit), 45)
check("green at 51", Road.Tier(kit, 51), "easy")
check("grey at 60", Road.Tier(kit, 60), "trivial")
local kitPlan = Road:Plan({
  line = 164, skill = 25, max = 150, level = 15,
  candidates = { { record = { recipeID = 88, name = "Light Armor Kit", skill = 1, yellow = 30, grey = 60,
    reagents = { { itemID = BAR, quantity = 1 } } }, known = true,
    price = { cost = 10, reagents = { { itemID = BAR, quantity = 1, unit = 10 } } } } },
  owned = {},
})
local bands = {}
for _, step in ipairs(kitPlan.steps) do
  if not step.done and step.kind == "craft" then bands[#bands + 1] = step end
end
check("three steps: orange, yellow, green", #bands, 3)
check("orange to 30", bands[1] and bands[1].to, 30)
check("yellow from 30 to 45", bands[2] and (bands[2].from .. "-" .. bands[2].to), "30-45")
check("yellow: most crafts", bands[2] and Road.Texts(bands[2], "Blacksmithing", 15, 164).chip, "most crafts")
check("green from 45 to 60", bands[3] and (bands[3].from .. "-" .. bands[3].to), "45-60")
check("green: some crafts", bands[3] and Road.Texts(bands[3], "Blacksmithing", 15, 164).chip, "some crafts")
check("below what it needs, nothing", Road.Chance(belt, 20), 0)

print("\nthe professions")
local professions = Road:Professions()
check("one crafting profession", #professions, 1)
check("by its Classic line", professions[1].line, 164)
check("with its skill", professions[1].skill, 62)

print("\nthe road at Blacksmithing 62 / 75, level 15")
local plan = Road:Get(professions[1])
check("a plan", plan ~= nil, true)
local steps = plan.steps
local function Find(test)
  for index, step in ipairs(steps) do if test(step) then return step, index end end
end

local current = steps[plan.current]
check("the step to do now is not done", current and not current.done, true)
check("steps before it are done", steps[1].done, true)
local firstDone = steps[1]
check("the road walked starts at 1", firstDone.from, 1)

local journeyman, jIndex = Find(function(s) return s.kind == "trainer" and s.cap == 150 end)
check("Journeyman is a step", journeyman ~= nil, true)
check("not done: the cap is 75", journeyman and not journeyman.done, true)
check("learned at 50", journeyman and journeyman.at, 50)
check("Journeyman's price", journeyman and journeyman.cost, 450)
check("the level is enough", journeyman and journeyman.locked, nil)
check("the trainer is the step to do now", jIndex, plan.current)
local texts = Road.Texts(journeyman, "Blacksmithing", 15, 164)
check("its title", texts.title, "Train Journeyman Blacksmithing")
check("its range", texts.range, "at 50, raises your cap to 150")
check("the nearest trainer of your side", texts.lines[1], "Blacksmithing trainer in Ironforge")
check("who teaches that far", Road:PlaceFor(journeyman, 164).name, "Journey Jo")

-- A trainer inside a dungeon is named by the dungeon (2026-11-16: Artisan
-- Enchanting's step named no trainer; Annora stands in Uldaman).
do
  local saved = ns.LearnNext.TrainerFor
  ns.LearnNext.TrainerFor = function() return { kind = "trainer", name = "Annora", zone = "Badlands", x = 44.4, y = 12.2, inside = "Uldaman" } end
  local artisan = { kind = "trainer", rank = { 200, 35, 50000, 300 }, at = 200, cap = 300, level = 35 }
  check("a dungeon trainer is named by the dungeon",
    Road.Texts(artisan, "Enchanting", 36, 333).lines[1], "Enchanting trainer in Uldaman")
  check("and Show the Way still has a spot", Road:PlaceFor(artisan, 333).zone, "Badlands")
  ns.LearnNext.TrainerFor = saved
end

-- A city trainer the data keeps on the zone map around it is named by the
-- city (2026-11-23: Undercity's Apothecarium trainers read "in Silverpine
-- Forest"; Thunder Bluff's and Darnassus' read Mulgore and Teldrassil).
do
  local saved = ns.LearnNext.TrainerFor
  local doctor = { kind = "trainer", name = "Doctor Marsh", zone = "Silverpine Forest", x = 73.0, y = 9.5 }
  ns.LearnNext.TrainerFor = function() return doctor end
  local journey = { kind = "trainer", rank = { 50, 10, 450, 150 }, at = 50, cap = 150, level = 10 }
  check("an Undercity trainer is named by the city",
    Road.Texts(journey, "Alchemy", 15, 171).lines[1], "Alchemy trainer in Undercity")
  check("and Show the Way still has the zone map", Road:PlaceFor(journey, 171).zone, "Silverpine Forest")
  local craft = { kind = "craft", crafts = 1, from = 80, to = 90, name = "Oil", needs = {}, learn = doctor }
  check("a recipe step names the city too", Road.Texts(craft, "Alchemy", 15, 171).lines[1],
    "Learn it from the Alchemy trainer in Undercity.")
  local brill = { kind = "trainer", name = "Carolai Anise", zone = "Tirisfal Glades", x = 59.4, y = 52.2 }
  ns.LearnNext.TrainerFor = function() return brill end
  check("a trainer out in a zone keeps the zone",
    Road.Texts(journey, "Alchemy", 15, 171).lines[1], "Alchemy trainer in Tirisfal Glades")
  check("Thunder Bluff from Mulgore's map", ns.LearnNext.ZoneName(
    { name = "x", zone = "Mulgore", x = 38.0, y = 30.0 }), "Thunder Bluff")
  check("Darnassus from Teldrassil's map", ns.LearnNext.ZoneName(
    { name = "x", zone = "Teldrassil", x = 30.0, y = 50.0 }), "Darnassus")
  ns.LearnNext.TrainerFor = saved
end

-- The grinding stone is known and cheaper a point, but green at 62 (green
-- from 55): the belt, orange, wins (a player's report, 2026-11-18).
local grinding = Find(function(s) return s.kind == "craft" and s.recipeID == 2 and not s.done end)
check("a known green recipe waits while an orange one is there", grinding, nil)
check("yellow: most crafts", Road.Texts(
  { kind = "craft", tier = "medium", crafts = 1, from = 45, to = 55, name = "x", needs = {} },
  "Blacksmithing", 15, 164).chip, "most crafts")

local beltStep = Find(function(s) return s.kind == "craft" and s.recipeID == 3 and not s.done end)
check("the belt from the skill now", beltStep and beltStep.from, 62)
check("to the cap the next recipe beats it", beltStep and beltStep.to, 75)
check("every craft a point", beltStep and beltStep.crafts, 13)
check("still to learn, at its trainer", beltStep and beltStep.learn and beltStep.learn.kind, "trainer")
texts = Road.Texts(beltStep, "Blacksmithing", 15, 164)
check("Make N item", texts.title, "Make 13 Copper Chain Belt")
check("chip", texts.chip, "every craft")
check("range", texts.range, "62 to 75")
check("materials from bags then bank", texts.lines[1],
  "Needs 78 Copper Bar. You have 51, buy 17. Your banker has 10.")
check("where it is learned, with the trainer's zone", texts.lines[2],
  "Learn it from the Blacksmithing trainer in " .. tostring(beltStep.learn.zone) .. ".")
check("the trainer has a zone", beltStep.learn.zone ~= nil, true)
local vendorStep = { kind = "craft", crafts = 44, from = 1, to = 45, orange = true, name = "Slitherskin Mackerel",
  needs = {}, learn = { kind = "vendor", zone = "Tirisfal Glades" } }
check("a vendor recipe says it isn't known yet, and where to buy it",
  Road.Texts(vendorStep, "Cooking", 9, 185).lines[1],
  "You don't know this recipe yet. Buy it from a vendor in Tirisfal Glades.")
vendorStep.learn.zone = nil
check("and without a zone", Road.Texts(vendorStep, "Cooking", 9, 185).lines[1],
  "You don't know this recipe yet. Buy it from a vendor.")
check("sells some back", texts.lines[#texts.lines], "Sells for about 1800c each, so it pays some back.")
check("cost: what to buy and the recipe", beltStep.cost, 17 * 20 + 50)

local coarse = Find(function(s) return s.kind == "craft" and s.recipeID == 4 end)
check("a cheaper recipe takes over when reached", coarse ~= nil, true)
check("never the recipe no one teaches", Find(function(s) return s.recipeID == 5 end), nil)

local artisan = Find(function(s) return s.kind == "trainer" and s.cap == 300 end)
check("Artisan is locked at level 15", artisan and artisan.locked, true)
texts = Road.Texts(artisan, "Blacksmithing", 15, 164)
check("Artisan's title", texts.title, "Train Artisan Blacksmithing")
check("level chip", texts.chip, "level 35")
check("at its skill", texts.range, "at 200")
check("says your level", texts.lines[1], "You're level 15.")

check("the road reaches 300", steps[#steps].to == 300 or steps[#steps].kind == "trainer", true)
check("nothing stuck", plan.stuck, nil)
check("saved: what you own, priced", plan.saved, 61 * 20)
local sum = 0
for _, step in ipairs(steps) do if not step.done then sum = sum + (step.cost or 0) end end
check("the total is the steps left", plan.total, sum)

local walkedDone = Find(function(s) return s.done and s.kind == "craft" end)
check("a done step's text", Road.Texts(walkedDone, "Blacksmithing", 15, 164).chip, nil)

print("\nwhat you own comes off once")
local plain = { recipeID = 77, name = "Plain", skill = 1, yellow = 40, grey = 80,
  reagents = { { itemID = BAR, quantity = 1 } } }
local small = Road:Plan({
  line = 164, skill = 10, max = 75, level = 15,
  candidates = { { record = plain, known = true,
    price = { cost = 20, reagents = { { itemID = BAR, quantity = 1, unit = 20 } } } } },
  owned = { [BAR] = { 40, 5 } },
})
local orange, after
for _, step in ipairs(small.steps) do
  if not step.done and step.kind == "craft" then
    if step.orange then orange = step elseif not after then after = step end
  end
end
check("orange from 10 to 40: 30 crafts", orange and orange.crafts, 30)
check("all from the bags", orange and orange.needs[1].bags, 30)
check("the next step gets what is left", after and after.needs[1].bags, 10)
check("then the bank", after and after.needs[1].bank, 2)
check("saved is what was used", small.saved, 45 * 20)
check("a road past its last recipe says where it stops", small.stuck, 80)

print("\nwhat your other characters hold")
local covered = Road:Plan({
  line = 164, skill = 10, max = 75, level = 15,
  candidates = { { record = plain, known = true,
    price = { cost = 20, reagents = { { itemID = BAR, quantity = 1, unit = 20 } } } } },
  owned = { [BAR] = { 10, 5, 100 } },
})
local first, second
for _, step in ipairs(covered.steps) do
  if not step.done and step.kind == "craft" then
    if not first then first = step elseif not second then second = step end
  end
end
check("bags, bank, then the other characters", first and first.needs[1].alts, 15)
check("nothing to buy on the first step", first and first.needs[1].buy, 0)
texts = Road.Texts(first, "Blacksmithing", 15, 164)
check("names what the others hold", texts.lines[1],
  "Needs 30 Copper Bar. You have 10. Your banker has 5. Your other characters have 15.")
check("says the step is covered", texts.lines[2], "You have enough for this step.")
check("a step still short is not covered", Road.Covered(beltStep), false)

local savedDb, savedChars, savedQueue = ns.db, ns.Characters, ns.Queue
ns.db = { characters = {
  me = { inventory = { [BAR] = 99 } },
  alt = { inventory = { [BAR] = 3 }, bank = { [BAR] = 4 }, mail = { [BAR] = 5 } },
  old = { inventory = { [BAR] = 50 } },
  other = { inventory = { [BAR] = 70 }, linkedFrom = "x" },
  horde = { inventory = { [BAR] = 80 } },
} }
ns.Characters = {
  IsPlaying = function(_, key) return key == "me" end,
  Same = function(_, a, b) return (a == "old" and b == "alt") or (a == "alt" and b == "old") end,
}
ns.Queue = { CanMail = function(_, _, to) return to ~= "horde" end }
local alts = Road.AltsHold(BAR)
check("alts: bags, bank and mail, each character once, never the other side or account",
  alts == 12 or alts == 50, true)
settings.countMailAsStock = false
check("mail left out when it does not count", Road.AltsHold(BAR) == 7 or Road.AltsHold(BAR) == 50, true)
settings.countMailAsStock = nil
ns.db, ns.Characters, ns.Queue = savedDb, savedChars, savedQueue

print("\nkept by key")
check("the same plan again", Road:Get(professions[1]), plan)
ns.Inventory.changes = 2
check("a new one once the bags move", Road:Get(professions[1]) ~= plan, true)

print("\nqueue")
local ensured, bought = {}, {}
ns.Queue = {
  Ensure = function(_, id, count) ensured[id] = count return true end,
  EnsureBuy = function(_, id, count, _, forRecipe) bought[id] = { count, forRecipe } return true end,
}
check("a recipe to learn puts its materials to buy", Road:QueueStep(beltStep), true)
check("all of them", bought[BAR] and bought[BAR][1], 78)
check("tied to the recipe", bought[BAR] and bought[BAR][2].recipeID, 3)
local known = { kind = "craft", recipeID = 2, crafts = 7, needs = {} }
check("a known recipe is queued", Road:QueueStep(known), true)
check("its crafts", ensured[2], 7)
check("a trainer step queues nothing", Road:QueueStep(journeyman), false)
ensured, bought = {}, {}
local count = Road:QueueAll(plan)
check("Queue All: every craft step left", count > 1, true)
check("never a done step", ensured[1], nil)

print("\ndone steps go to the foot of the list")
local a, b, c, d = { done = true }, { done = true }, {}, {}
local shown = Road.Shown({ a, b, c, d })
check("the step to do now is first", shown[1], c)
check("then the next one left", shown[2], d)
check("done steps after, in order", shown[3] == a and shown[4] == b, true)
check("nothing lost", #shown, 4)
check("the plan keeps its own order", plan.steps[1].done, true)

print("\nPick By: lowest or real cost")
local cheap = { recipeID = 81, name = "Cheap", skill = 1, yellow = 40, grey = 80,
  reagents = { { itemID = BAR, quantity = 1 } } }
local sells = { recipeID = 82, name = "Sells", skill = 1, yellow = 40, grey = 80,
  reagents = { { itemID = BAR, quantity = 2 } } }
local function PickPlan(pickBy)
  return Road:Plan({
    line = 164, skill = 10, max = 75, level = 15, pickBy = pickBy, owned = {},
    candidates = {
      { record = cheap, known = true, price = { cost = 20, back = 0,
        reagents = { { itemID = BAR, quantity = 1, unit = 20 } } } },
      { record = sells, known = true, price = { cost = 30, back = 25,
        reagents = { { itemID = BAR, quantity = 2, unit = 15 } } } },
    },
  })
end
local function FirstCraft(p)
  for _, step in ipairs(p.steps) do
    if not step.done and step.kind == "craft" then return step end
  end
end
local lowest = PickPlan(nil)
check("the usual pick is lowest cost", lowest.pickBy, "lowest")
check("lowest cost takes the cheaper craft", FirstCraft(lowest).recipeID, 81)
check("nothing comes back from it", lowest.back, 0)
local real = PickPlan("real")
check("real cost is kept on the plan", real.pickBy, "real")
check("real cost takes the craft that sells back", FirstCraft(real).recipeID, 82)
check("what selling brings back", real.back > 0, true)
check("To 300 still counts what you spend", real.total > lowest.total, true)
check("the setting is lowest unless picked", Road.PickBy(), "lowest")
local before = Road:Get(professions[1])
settings.roadPickBy = "real"
check("the setting reads real once picked", Road.PickBy(), "real")
local switched = Road:Get(professions[1])
check("a new pick makes a new plan", switched ~= before, true)
check("planned by real cost", switched and switched.pickBy, "real")
settings.roadPickBy = "junk"
check("anything else reads as lowest", Road.PickBy(), "lowest")
settings.roadPickBy = nil

print("\nFewest Materials and No Auction House")
-- The owner said build it (2026-11-26, from a mockup).
local many = { recipeID = 83, name = "Many", skill = 1, yellow = 40, grey = 80,
  reagents = { { itemID = ROUGH, quantity = 5 } } }
local function MorePlan(pickBy, offAuction)
  return Road:Plan({
    line = 164, skill = 10, max = 75, level = 15, pickBy = pickBy, owned = {},
    candidates = {
      { record = cheap, known = true, price = { cost = 20, back = 0, materials = 1, offAuction = false,
        reagents = { { itemID = BAR, quantity = 1, unit = 20 } } } },
      { record = many, known = true, price = { cost = 5, back = 0, materials = 5, offAuction = offAuction,
        reagents = { { itemID = ROUGH, quantity = 5, unit = 1 } } } },
    },
  })
end
check("lowest cost takes the five cheap stones", FirstCraft(MorePlan("lowest", true)).recipeID, 83)
local fewest = MorePlan("fewest", true)
check("fewest materials is kept on the plan", fewest.pickBy, "fewest")
check("fewest materials takes the one bar", FirstCraft(fewest).recipeID, 81)
local noah = MorePlan("noah", false)
check("no auction house is kept on the plan", noah.pickBy, "noah")
check("nothing without the auction house: stuck", FirstCraft(noah), nil)
check("says where it stops", noah.stuck, 10)
local noahToo = MorePlan("noah", true)
check("no auction house takes the vendor stones", FirstCraft(noahToo).recipeID, 83)
settings.roadPickBy = "fewest"
check("the setting reads fewest", Road.PickBy(), "fewest")
settings.roadPickBy = "noah"
check("the setting reads noah", Road.PickBy(), "noah")
settings.roadPickBy = nil
-- What comes without the auction house: a vendor's, one you make, a
-- disenchant's.
local savedVendor, savedCost, savedDisenchant = ns.Vendor, ns.Cost, ns.Disenchant
ns.Vendor = { GetUnitPrice = function(_, id) if id == 1 then return 10 end end }
ns.Cost = { FindRecipeForItem = function(_, id) if id == 2 then return 99 end end }
ns.Disenchant = { MATERIALS = { { itemID = 3 } } }
check("a vendor sells it", Road.WithoutAuction(1), true)
check("you make it", Road.WithoutAuction(2), true)
check("a disenchant gives it", Road.WithoutAuction(3), true)
check("only the auction house has it", Road.WithoutAuction(4), false)
check("all of a recipe's materials", Road.OffAuction({ { itemID = 1 }, { itemID = 3 } }), true)
check("one from the auction house", Road.OffAuction({ { itemID = 1 }, { itemID = 4 } }), false)
ns.Vendor = { GetUnitPrice = function() error("broken") end }
check("a broken read is the auction house", Road.WithoutAuction(1), false)
ns.Vendor, ns.Cost, ns.Disenchant = savedVendor, savedCost, savedDisenchant

print("\nStop At")
check("300 unless picked", Road.StopAt(), 300)
settings.roadStopAt = 225
check("225 once picked", Road.StopAt(), 225)
settings.roadStopAt = 17
check("anything else reads as 300", Road.StopAt(), 300)
settings.roadStopAt = nil
-- The skill a cooldown craft needs, a pick of its own for each profession
-- (2026-12-26).
do
  local TAILOR, ALCHEMY, LEATHER, SMITH = 197, 171, 165, 164
  local savedBook, savedSet = ns.RecipeBook, ns.Config.Set
  local needs = { [18560] = 230, [17187] = 275 }
  ns.RecipeBook = { GetSkill = function(_, id) return needs[id] end }
  ns.Config.Set = function(_, key, value) settings[key] = value end
  check("Mooncloth's stop", (Road.CooldownStop(TAILOR)), 230)
  check("Arcanite's stop", (Road.CooldownStop(ALCHEMY)), 275)
  check("the Salt Shaker's stop", (Road.CooldownStop(LEATHER)), 250)
  check("no stop on another profession", Road.CooldownStop(SMITH), nil)
  check("nor with no profession", Road.CooldownStop(nil), nil)
  check("off to start", Road.StopAt(TAILOR), 300)
  settings.roadStopAt = 225
  check("the account's pick holds until then", Road.StopAt(TAILOR), 225)
  Road.SetStop(TAILOR, 230)
  check("picked on Tailoring", Road.StopAt(TAILOR), 230)
  check("Alchemy keeps its stop", Road.StopAt(ALCHEMY), 225)
  check("Leatherworking keeps its stop", Road.StopAt(LEATHER), 225)
  check("Blacksmithing keeps its stop", Road.StopAt(SMITH), 225)
  check("the account's pick is left alone", settings.roadStopAt, 225)
  Road.SetStop(ALCHEMY, 275)
  Road.SetStop(ALCHEMY, 150)
  check("150 takes Alchemy's own pick off", Road.StopAt(ALCHEMY), 150)
  check("and leaves Tailoring's on", Road.StopAt(TAILOR), 230)
  Road.SetStop(SMITH, 300)
  check("a pick on Blacksmithing leaves Tailoring's on", Road.StopAt(TAILOR), 230)
  check("the road walks to it", Road.StopFor(210, Road.StopAt(TAILOR)), 230)
  check("once reached it goes on to 300", Road.StopFor(230, Road.StopAt(TAILOR)), 300)
  needs[18560] = 225
  check("a skill off the 225 to 300 stretch has no stop", Road.CooldownStop(TAILOR), nil)
  check("and the account's pick holds", Road.StopAt(TAILOR), 300)
  needs[18560] = nil
  check("nor has a skill nobody knows", Road.CooldownStop(TAILOR), nil)
  ns.RecipeBook = { GetSkill = function() error("broken") end }
  check("a broken read is no stop", Road.CooldownStop(TAILOR), nil)
  ns.RecipeBook, ns.Config.Set = savedBook, savedSet
  settings.roadStopAt, settings.roadStopTailoring, settings.roadStopAlchemy = nil, nil, nil
end
check("a stop ahead is kept", Road.StopFor(100, 150), 150)
check("a stop passed goes on to the next", Road.StopFor(212, 150), 225)
check("at 300 it stays 300", Road.StopFor(300, 225), 300)
-- One recipe all the way, either side of Expert at 125.
local long = { recipeID = 84, name = "Long", skill = 1, yellow = 260, grey = 280,
  reagents = { { itemID = BAR, quantity = 1 } } }
local function StopPlan(stop, skill, max)
  return Road:Plan({
    line = 164, skill = skill, max = max, level = 30, owned = {}, stop = stop,
    candidates = { { record = long, known = true, price = { cost = 10, back = 0, materials = 1,
      reagents = { { itemID = BAR, quantity = 1, unit = 10 } } } } },
  })
end
local to150 = StopPlan(150, 100, 150)
local last, expert = 0, false
for _, step in ipairs(to150.steps) do
  if not step.done then last = math.max(last, step.to or 0) end
  if not step.done and step.kind == "trainer" and step.cap == 225 then expert = true end
end
check("the road ends at the stop", last, 150)
check("kept on the plan", to150.stop, 150)
check("no Expert on the way to 150", expert, false)
check("one step, not split at 125", #to150.steps - (function() local n = 0
  for _, step in ipairs(to150.steps) do if step.done then n = n + 1 end end return n end)(), 1)
check("crafts to the stop", to150.crafts, 50)
local to225 = StopPlan(225, 100, 150)
local trained = false
for _, step in ipairs(to225.steps) do
  if not step.done and step.kind == "trainer" and step.cap == 225 then trained = true end
end
check("Expert on the way to 225", trained, true)
check("the default walks to 300", StopPlan(nil, 100, 150).stop, 300)
local to230 = StopPlan(230, 210, 300)
last = 0
for _, step in ipairs(to230.steps) do if not step.done then last = math.max(last, step.to or 0) end end
check("a cooldown stop ends the road", last, 230)
check("and is kept on the plan", to230.stop, 230)

print("\nQueue To adds the same recipe's steps together")
-- A player's report (2026-11-23): two steps of one recipe, 3 and 14,
-- must come out as 17 in the queue.
local queued = {}
local savedQueue2 = ns.Queue
ns.Queue = {
  Ensure = function(_, id, count) queued[id] = math.max(queued[id] or 0, count) return true end,
  EnsureBuy = function() return true end,
}
local split = StopPlan(225, 100, 150)
local parts = {}
for _, step in ipairs(split.steps) do
  if not step.done and step.kind == "craft" then parts[#parts + 1] = step.crafts end
end
check("two steps of the one recipe", #parts, 2)
Road:QueueAll(split)
check("the queue holds both", queued[84], parts[1] + parts[2])
ns.Queue = savedQueue2

print("\nReal cost: a craft that sells for more than it costs")
-- Alchemy at 87: both early crafts pay. The road used to stay on the elixir
-- to grey, 144 crafts for 100 to 120.
local function Potion(id, name, skill, yellow, grey, cost, back)
  return { record = { recipeID = id, name = name, skill = skill, yellow = yellow, grey = grey,
    reagents = { { itemID = BAR, quantity = 1 } } }, known = true,
    price = { cost = cost, back = back, reagents = { { itemID = BAR, quantity = 1, unit = cost } } } }
end
local paying = Road:Plan({
  line = 171, skill = 87, max = 150, level = 30, pickBy = "real", owned = {},
  candidates = {
    Potion(91, "Pays A", 50, 80, 120, 287, 318),
    Potion(92, "Pays B", 80, 80, 100, 70, 118),
    Potion(93, "Orange", 90, 120, 150, 300, 150),
    Potion(94, "Later", 110, 135, 175, 350, 200),
  },
})
local most, lowChance, reach = 0, 1, 0
for _, step in ipairs(paying.steps) do
  if not step.done and step.kind == "craft" then
    most = math.max(most, step.to <= 125 and step.crafts or 0)
    if step.recipeID == 91 or step.recipeID == 92 then
      lowChance = math.min(lowChance, Road.Chance(step.record, step.to - 1))
    end
    reach = math.max(reach, step.to)
  end
end
check("no long yellow step before 125", most < 40, true)
check("a paying craft is left before its chance gets small", lowChance >= 0.1, true)
check("the road still goes on", reach >= 150, true)
check("a paying craft still wins while its chance is good", FirstCraft(paying).recipeID, 92)

print("\none recipe on both sides of a trainer adds up")
-- Alchemy 120 to 125, the trainer, then more of the same craft: queueing
-- both steps set the queue to the second step's count (a player's report).
local again = Road:Plan({
  line = 171, skill = 120, max = 125, level = 40, owned = {},
  candidates = { Potion(95, "Same", 100, 140, 160, 50, 0) },
})
local sames = {}
for _, step in ipairs(again.steps) do
  if not step.done and step.kind == "craft" then sames[#sames + 1] = step end
end
check("the road has the craft before and after the trainer", #sames >= 2 and sames[2].recipeID == 95, true)
ensured, bought = {}, {}
Road:QueueStep(sames[1])
check("the first step queues its own crafts", ensured[95], sames[1].crafts)
Road:QueueStep(sames[2])
check("the second step adds to it", ensured[95], sames[1].crafts + sames[2].crafts)
Road:QueueStep(sames[2])
check("queueing it again adds nothing more", ensured[95], sames[1].crafts + sames[2].crafts)
local learnAgain = Road:Plan({
  line = 171, skill = 120, max = 125, level = 40, owned = {},
  candidates = { (function() local c = Potion(96, "Learn", 100, 140, 160, 50, 0)
    c.known = false c.place = { price = 0 } return c end)() },
})
local learns = {}
for _, step in ipairs(learnAgain.steps) do
  if not step.done and step.kind == "craft" then learns[#learns + 1] = step end
end
ensured, bought = {}, {}
for _, step in ipairs(learns) do step.learn = step.learn or { price = 0 } Road:QueueStep(step) end
local allNeeds, allCrafts = 0, 0
for _, step in ipairs(learns) do allNeeds = allNeeds + step.needs[1].count allCrafts = allCrafts + step.crafts end
check("materials for a recipe to learn add up too", bought[BAR] and bought[BAR][1], allNeeds)
check("and the crafts tied to them", bought[BAR] and bought[BAR][2].crafts, allCrafts)

-- A player's report (2026-12-03, Alchemy 239): Draught of Detect Undead,
-- still to learn, made 5 then 6 on the next step. Queue Step on both put
-- materials for 5 on the list, not 11: only the first step says where to
-- learn it, so the second asked the queue for a recipe not known yet and
-- nothing went on. Every step of a recipe still to learn buys materials.
check("the road has two steps of the recipe to learn", #learns >= 2, true)
learnAgain = Road:Plan({
  line = 171, skill = 120, max = 125, level = 40, owned = {},
  candidates = { (function() local c = Potion(96, "Learn", 100, 140, 160, 50, 0)
    c.known = false c.place = { price = 0 } return c end)() },
})
learns = {}
for _, step in ipairs(learnAgain.steps) do
  if not step.done and step.kind == "craft" then learns[#learns + 1] = step end
end
check("only the first says where to learn it", learns[1].learn ~= nil and learns[2] and learns[2].learn == nil, true)
ensured, bought = {}, {}
for _, step in ipairs(learns) do Road:QueueStep(step) end
check("as the road gives them: materials for every step add up", bought[BAR] and bought[BAR][1], allNeeds)
check("as the road gives them: the crafts for every step", bought[BAR] and bought[BAR][2].crafts, allCrafts)
check("nothing asks the queue for a recipe not known yet", ensured[96], nil)
check("a later step knows its recipe is still to learn", learns[2] and Road.StillToLearn(learns[2]), true)
check("a known recipe's step is not", Road.StillToLearn({ kind = "craft", recipeID = 2 }), false)

print("\nCooking and First Aid: Expert from a book, Artisan from quests")
local cookPlan = Road:Plan({ line = 185, skill = 125, max = 150, level = 31, candidates = {} })
local expertBook
for _, step in ipairs(cookPlan.steps) do
  if step.kind == "trainer" and step.cap == 225 then expertBook = step end
end
check("Cooking's Expert is a step", expertBook ~= nil, true)
check("it is learned from a book", expertBook and expertBook.how and expertBook.how.kind, "book")
check("the book costs 1g", expertBook and expertBook.cost, 10000)
local bookTexts = Road.Texts(expertBook, "Cooking", 31, 185)
check("its title", bookTexts.title, "Learn Expert Cooking")
check("its range", bookTexts.range, "at 125, raises your cap to 225")
check("the Alliance seller", bookTexts.lines[1], "Buy Expert Cookbook from Shandrina in Ashenvale.")
check("Show the Way goes to the seller", Road:PlaceFor(expertBook, 185).name, "Shandrina")

local doneQuests = {}
C_QuestLog = { IsQuestFlaggedCompleted = function(id) return doneQuests[id] == true end }
local artisan = { kind = "trainer", rank = Road.RANKS[185][3], how = Road.RANKS[185][3].how,
  at = 225, cap = 300, level = 35, locked = true }
local artTexts = Road.Texts(artisan, "Cooking", 31, 185)
check("Artisan's title", artTexts.title, "Learn Artisan Cooking")
check("a level chip while too low", artTexts.chip, "level 35")
check("starts with the first quest", artTexts.lines[1],
  "Start with the quest I Know A Guy... from Daryl Riknussun in Ironforge.")
check("says who teaches it", artTexts.lines[2], "It leads to Dirge Quikcleave in Tanaris, who teaches you.")
check("and the level", artTexts.lines[3], "You're level 31.")
check("no price is shown", artisan.cost, nil)
doneQuests[6612] = true
artisan.locked = nil
artTexts = Road.Texts(artisan, "Cooking", 40, 185)
check("the last quest once the first is done", artTexts.lines[1],
  "Do the quest Clamlette Surprise for Dirge Quikcleave in Tanaris. Then they teach you.")
check("Show the Way moves along", Road:PlaceFor(artisan, 185).name, "Dirge Quikcleave")
UnitFactionGroup = function() return "Horde" end
doneQuests = {}
local aid = { kind = "trainer", rank = Road.RANKS[129][3], how = Road.RANKS[129][3].how, at = 225, cap = 300, level = 40 }
check("Horde First Aid starts with Arnok", Road.Texts(aid, "First Aid", 40, 129).lines[1],
  "Start with the quest Horde Trauma from Arnok in Orgrimmar.")
local aidBook = { kind = "trainer", rank = Road.RANKS[129][2], how = Road.RANKS[129][2].how, at = 125, cap = 225, level = 1 }
check("Horde First Aid book seller", Road.Texts(aidBook, "First Aid", 40, 129).lines[1],
  "Buy Expert First Aid - Under Wraps from Balai Lok'Wein in Dustwallow Marsh.")
UnitFactionGroup = function() return "Alliance" end
C_QuestLog = nil

print("\nthe Welcome card's picks order the roads")
ns.Recipes.GetLearnedProfessions = function()
  return {
    { name = "Blacksmithing", skillLineID = 2938, skillLevel = 62, maxSkillLevel = 75, learned = true },
    { name = "Tailoring", skillLineID = 197, skillLevel = 10, maxSkillLevel = 75, learned = true },
    { name = "Mining", skillLineID = 186, skillLevel = 50, maxSkillLevel = 75, learned = true },
  }
end
check("gathering left out, by name", #Road:Professions(), 2)
ns.Welcome:SetPicks({ 197 })
check("a pick comes first", Road:Professions()[1].name, "Tailoring")

print("\nCooking and First Aid in the list")
ns.Welcome:SetPicks({})
ns.Recipes.SKILL_LINE_PROFESSIONS = { [2938] = "Blacksmithing", [164] = "Blacksmithing",
  [185] = "Cooking", [129] = "First Aid" }
ns.Recipes.EnglishProfessionName = function(p)
  return ns.Recipes.SKILL_LINE_PROFESSIONS[p.skillLineID] or p.name
end
ns.Recipes.GetLearnedProfessions = function()
  return {
    { name = "Blacksmithing", skillLineID = 2938, skillLevel = 62, maxSkillLevel = 75, learned = true },
    { name = "Cooking", skillLineID = 2950, skillLevel = 40, maxSkillLevel = 75, learned = true },
  }
end
local function HasLine(list, line)
  for _, p in ipairs(list) do if p.line == line then return p end end
end
local cooking = HasLine(Road:Professions(), 185)
check("Cooking under a second ID, by name", cooking and cooking.skill, 40)
GetProfessions = function() return nil, nil, nil, nil, 5, 6 end
GetProfessionInfo = function(index)
  if index == 5 then return "Cooking", nil, 40, 75, nil, nil, 185 end
  if index == 6 then return "First Aid", nil, 120, 150, nil, nil, 129 end
end
local list = Road:Professions()
check("First Aid from the Professions book", HasLine(list, 129) and HasLine(list, 129).skill, 120)
check("Cooking listed once", #list, 3)
GetProfessionInfo = function(index)
  if index == 6 then return "First Aid", nil, 0, 0, nil, nil, 129 end
end
check("an unlearned one is left out", HasLine(Road:Professions(), 129), nil)

print("\nthe Cooking road uses real recipes")
Road:Forget()
local cookPlan = Road:Get({ line = 185, skill = 74, max = 150, name = "Cooking" })
local usesOld, kodo, campfires = false, false, 0
for _, step in ipairs(cookPlan.steps) do
  if step.recipeID == 818 then usesOld = true end
  if step.kind == "craft" and step.name == "Basic Campfire" and not step.done then campfires = campfires + 1 end
  if step.name == "Roasted Kodo Meat" and not step.done then kodo = true end
end
check("Classic's Basic Campfire left out", usesOld, false)
check("no campfire steps from 74", campfires, 0)
check("Roasted Kodo Meat from meat nobody lists", kodo, true)
check("goes past 75", (cookPlan.stuck or 300) > 75, true)
local kodoPrice = Road.Price(ns.RecipeBook:Get(6414))
check("unlisted meat priced at what a vendor pays", kodoPrice and kodoPrice.cost, 10)

print("\nthe Cooking road after the cooking window was open")
-- The window gives Cooking's second skill line, which ClassicLine does not
-- know: the recipes it showed still belong on the Cooking road.
ns.db.seenRecipes = {
  [1229737] = { name = "Basic Campfire", skillLineID = 2950, reagents = { { itemID = 4470, quantity = 1 } } },
  [6414] = { name = "Roasted Kodo Meat", outputItemID = 5474, skillLineID = 2950,
    reagents = { { itemID = 5467, quantity = 1 }, { itemID = 2678, quantity = 1 } } },
  [8604] = { name = "Herb Baked Egg", outputItemID = 6888, skillLineID = 2950,
    reagents = { { itemID = 6889, quantity = 1 }, { itemID = 2678, quantity = 1 } } },
}
ns.RecipeBook:Invalidate()
Road:Forget()
cookPlan = Road:Get({ line = 185, skill = 74, max = 150, name = "Cooking" })
usesOld, kodo, campfires = false, false, 0
for _, step in ipairs(cookPlan.steps) do
  if step.recipeID == 818 then usesOld = true end
  if step.kind == "craft" and step.name == "Basic Campfire" and not step.done then campfires = campfires + 1 end
  if step.name == "Roasted Kodo Meat" and not step.done then kodo = true end
end
check("seen: Classic's Basic Campfire left out", usesOld, false)
check("seen: no campfire steps from 74", campfires, 0)
check("seen: Roasted Kodo Meat on the road", kodo, true)
check("seen: goes past 75", (cookPlan.stuck or 300) > 75, true)
ns.db.seenRecipes = nil
ns.RecipeBook:Invalidate()


print("\nfishing: the road")
check("1 to 75 is a catch a point", Road.FishCatches(1, 75), 74)
check("75 to 100 takes more", Road.FishCatches(75, 100), 37)
local fishPlan = Road.FishPlan({ skill = 95, max = 150, level = 15, side = "A", race = "Human",
  farmer = false, owned = {} })
check("nine steps: four ranks, five zones", #fishPlan.steps, 9)
check("a fishing plan", fishPlan.fishing, true)
check("Apprentice done", fishPlan.steps[1].done, true)
check("Elwynn done", fishPlan.steps[2].done, true)
check("Journeyman done", fishPlan.steps[3].done, true)
local westfall = fishPlan.steps[4]
check("now: Westfall", westfall.zone, "Westfall")
check("from your skill", westfall.from, 95)
check("marked current", westfall.current, true)
check("the plan's current step", fishPlan.current, 4)
check("catches 95 to 125", westfall.catches, Road.FishCatches(95, 125))
check("no pace without Farmer", westfall.paced, nil)
check("Westfall's fish never get away at 95", westfall.lure and westfall.lure.cover, nil)
local stv = fishPlan.steps[6]
check("then Stranglethorn Vale", stv.zone, "Stranglethorn Vale")
check("a lure for the vale", stv.lure ~= nil and not stv.lure.cover, true)
check("the best one you can buy", stv.lure and stv.lure.item, 6532)
check("book step is a book", fishPlan.steps[5].how.kind, "book")
check("quest step locked at 15", fishPlan.steps[8].locked, true)
check("no queue for fishing", fishPlan.pickBy, "lowest")
check("hours at least 1", Road.FishHours(fishPlan) >= 1, true)

print("\nfishing: the words")
local words = Road.Texts(westfall, "Fishing", 15, 356)
check("title", words.title, "Fish in Westfall")
check("range", words.range, "95 to 125")
check("chip on the current one", words.chip, "Now")
check("count line", words.lines[1], ("About %d more catches."):format(westfall.catches))
local valeWords = Road.Texts(stv, "Fishing", 15, 356)
check("not current: no chip", valeWords.chip, nil)
check("lure tip", valeWords.tip, "Fish get away here until you reach 130. Put on a item 6532 (+75) first.")
check("trainer title", Road.Texts(fishPlan.steps[1], "Fishing", 15, 356).title, "Train Apprentice Fishing")
local quest = Road.Texts(fishPlan.steps[8], "Fishing", 15, 356)
check("quest chip", quest.chip, "Level 35")
check("quest says your level", quest.lines[#quest.lines], "You're level 15.")

print("\nfishing: with Farmer")
local paced = Road.FishPlan({ skill = 95, max = 150, level = 15, side = "A", race = "Human", owned = { [6530] = { 4 } },
  farmer = { seconds = 12, best = { name = "Jangolode Mine", place = { kind = "spot", name = "Jangolode Mine",
    zone = "Westfall", x = 40, y = 20 } } } })
local pacedStep = paced.steps[4]
check("your pace", pacedStep.each, 12)
check("paced", pacedStep.paced, true)
local pacedWords = Road.Texts(pacedStep, "Fishing", 15, 356)
check("best spot line", pacedWords.lines[2], "Best spot you've fished here: Jangolode Mine.")
check("show the way to it", Road:PlaceFor(pacedStep, 356).name, "Jangolode Mine")
check("a lure in the bags first", paced.steps[6].lure.item, 6530)
check("says how many you have", Road.Texts(paced.steps[6], "Fishing", 15, 356).tip,
  "Fish get away here until you reach 130. Put on a item 6530 (+50) first. You have 4.")
check("never a spot it doesn't know", Road:PlaceFor(westfall, 356), nil)

do
print("\nfishing: the far zones")
-- Dustwallow Marsh by Nat Pagle from 150 to 225, then Tanaris to 300,
-- where every guide fishes (the owner said build it, 2026-12-01).
local farPlan = Road.FishPlan({ skill = 140, max = 300, level = 60, side = "A", race = "Human",
  farmer = false, owned = {} })
local farZones = {}
for _, step in ipairs(farPlan.steps) do
  if step.kind == "fish" then farZones[#farZones + 1] = step.zone .. " " .. step.from .. "-" .. step.to end
end
check("the vale to 150", farZones[3], "Stranglethorn Vale 140-150")
check("Dustwallow Marsh 150 to 225", farZones[4], "Dustwallow Marsh 150-225")
check("Tanaris 225 to 300", farZones[5], "Tanaris 225-300")
check("Dustwallow comes before the Artisan quest", farPlan.steps[7].zone, "Dustwallow Marsh")
check("its fish need 130", farPlan.steps[7].reach, 130)
check("Tanaris's need 205", farPlan.steps[9].reach, 205)
-- Feralas instead, when your own casts say you fish there and not in Tanaris.
local hadFarmerFishing = Road.FarmerFishing
Road.FarmerFishing = function(zone) if zone == "Feralas" then return { seconds = 15 } end end
local feralasPlan = Road.FishPlan({ skill = 140, max = 300, level = 60, side = "A", race = "Human", owned = {} })
check("Feralas when you fish there", feralasPlan.steps[9].zone, "Feralas")
Road.FarmerFishing = hadFarmerFishing

print("\nrecipes a quest teaches")
-- The owner said build it (2026-12-01): Blacksmithing stopped at 260 for
-- a player with no specialty; Imperial Plate comes from Derotain
-- Mudsipper's quests.
local function QuestCandidate()
  for _, c in ipairs(Road:Candidates(164)) do if c.record.recipeID == 16647 then return c end end
end
local questBelt = QuestCandidate()
check("Imperial Plate Belt is offered", questBelt ~= nil, true)
local questPlace = questBelt and questBelt.place or {}
check("learned from a quest", questPlace.kind, "quest")
check("start with A Blue Light Bargain", questPlace.title, "A Blue Light Bargain")
check("from Derotain Mudsipper", questPlace.name, "Derotain Mudsipper")
check("in Tanaris", questPlace.zone, "Tanaris")
check("not the last quest yet", questPlace.last, false)
check("the bars are its price", questPlace.price, 20 * 100)
check("level 50", questPlace.level, 50)
local questRoad = Road:Plan({ line = 164, skill = 265, max = 300, level = 45, owned = {},
  candidates = { { record = questBelt.record, known = false, place = questPlace,
    price = { cost = 440, reagents = { { itemID = BAR, quantity = 22, unit = 20 } } } } } })
local questStep
for _, step in ipairs(questRoad.steps) do
  if step.kind == "craft" and not step.done then questStep = questStep or step end
end
check("the road takes it", questStep and questStep.recipeID, 16647)
check("past 260", questStep and questStep.to > 265, true)
check("locked below level 50", questStep and questStep.locked, true)
local questWords = questStep and Road.Texts(questStep, "Blacksmithing", 45, 164) or { lines = {} }
local function HasLine(words, want)
  for _, line in ipairs(words.lines) do if line == want then return true end end
  return false
end
check("chip says the level", questWords.chip, "level 50")
check("start line", HasLine(questWords, "Start with the quest A Blue Light Bargain from Derotain Mudsipper in Tanaris."), true)
check("quest line", HasLine(questWords,
  "You don't know this recipe yet. Do the quest Imperial Plate Belt for Derotain Mudsipper in Tanaris to get it."), true)
check("what they ask for", HasLine(questWords, "They ask for 20 item 12359."), true)
check("your level", HasLine(questWords, "You're level 45."), true)
check("show the way goes to the quest giver", Road:PlaceFor(questStep, 164) and Road:PlaceFor(questStep, 164).name,
  "Derotain Mudsipper")
-- With A Blue Light Bargain done, the belt's own quest is next.
local questsDone = { [7652] = true }
C_QuestLog = { IsQuestFlaggedCompleted = function(id) return questsDone[id] == true end }
local nextPlace = Road.QuestPlace(questBelt.record)
check("then the belt's own quest", nextPlace and nextPlace.title, "Imperial Plate Belt")
check("the last one", nextPlace and nextPlace.last, true)
C_QuestLog = nil
local atLevel = Road:Plan({ line = 164, skill = 265, max = 300, level = 60, owned = {},
  candidates = { { record = questBelt.record, known = false, place = questPlace,
    price = { cost = 440, reagents = { { itemID = BAR, quantity = 22, unit = 20 } } } } } })
local atLevelStep
for _, step in ipairs(atLevel.steps) do
  if step.kind == "craft" and not step.done then atLevelStep = atLevelStep or step end
end
check("not locked at 60", atLevelStep and atLevelStep.locked, nil)
-- With no side the quest can't be placed: off the road.
local hadFaction = UnitFactionGroup
UnitFactionGroup = function() return nil end
check("no side, no quest", Road.QuestPlace(questBelt.record), nil)
UnitFactionGroup = hadFaction

print("\nwhere the road stops")
check("a road past its last recipe names the way past", Road.StuckText(small),
  "The road stops at 80. Past here, recipes drop from mobs or come from quests. Find one to go on.")
check("a road that goes all the way says nothing", Road.StuckText({ stop = 300 }), nil)
local hadOff, hadAny = Road.specialtyOff[164], ns.LearnNext.HasAnySpecialty
Road.specialtyOff[164] = 3
ns.LearnNext.HasAnySpecialty = function() return false end
check("with specialty recipes left off, a specialty", Road.StuckText({ stuck = 260, stop = 300, line = 164 }),
  "The road stops at 260. Learn a specialty to get more recipes.")
ns.LearnNext.HasAnySpecialty = function() return true end
check("a specialist gets the plain words", Road.StuckText({ stuck = 260, stop = 300, line = 164 }),
  "The road stops at 260. Past here, recipes drop from mobs or come from quests. Find one to go on.")
Road.specialtyOff[164], ns.LearnNext.HasAnySpecialty = hadOff, hadAny

end

print("\nskip a recipe")
local function HasCandidate(id)
  for _, c in ipairs(Road:Candidates(164)) do if c.record.recipeID == id then return true end end
  return false
end
check("the belt is offered", HasCandidate(3), true)
check("nothing skipped yet", #Road:SkippedOn(164), 0)
local beforePlan = Road:Get(professions[1])
check("skip needs a recipe ID", Road:Skip(nil), false)
-- One key per character: a GUID the client won't read writes nothing.
check("no GUID, nothing written", Road:Skip(3), false)
check("still offered", HasCandidate(3), true)
local playing = "Player-1-AAAA"
ns.Config.GetCharacterKey = function() return playing end
check("skip the belt", Road:Skip(3), true)
check("kept by name for this character", ns.db.roadSkippedBy[playing][3], ns.RecipeBook:Get(3).name)
check("not account wide", ns.db.roadSkipped and ns.db.roadSkipped[3], nil)
check("it is skipped", Road:IsSkipped(3), true)
check("another is not", Road:IsSkipped(4), false)
check("the road leaves it out", HasCandidate(3), false)
local skippedPlan = Road:Get(professions[1])
check("the plan is worked out again", skippedPlan ~= beforePlan, true)
local beltLeft = false
for _, step in ipairs(skippedPlan.steps) do
  if step.kind == "craft" and step.recipeID == 3 then beltLeft = true end
end
check("no step for it", beltLeft, false)
check("listed for its profession", Road:SkippedOn(164)[1], 3)
check("not for another", #Road:SkippedOn(185), 0)
-- Another character still has it on the road.
playing = "Player-1-BBBB"
check("an alt still has it", Road:IsSkipped(3), false)
check("offered to the alt", HasCandidate(3), true)
check("the alt's plan has it again", Road:Get(professions[1]) ~= skippedPlan, true)
playing = "Player-1-AAAA"
check("Bring Back brings it back", Road:ShowAllOn(164), 1)
check("offered again", HasCandidate(3), true)
check("nothing skipped after", Road:IsSkipped(3), false)
check("Bring Back with nothing skipped", Road:ShowAllOn(164), 0)
-- An account wide skip from before still counts, and comes back.
ns.db.roadSkipped = { [3] = "Copper Chain Belt" }
check("an old skip still counts", Road:IsSkipped(3), true)
check("listed once", #Road:SkippedOn(164), 1)
check("its name", Road:SkippedName(3), "Copper Chain Belt")
check("one Bring Back", Road:BringBack(3), true)
check("gone after", Road:IsSkipped(3), false)
check("nothing to bring back", Road:BringBack(3), false)
ns.Config.GetCharacterKey = function() return "me" end

print("\ncooldown crafts stay off the road")
-- A player's report (2026-11-25): Tailoring's road asked for about 40
-- Mooncloth, one every 4 days. A craft with a cooldown is never a step;
-- the road picks the next best recipe.
local savedCooldowns = ns.Cooldowns
local onCooldown = {}
ns.Cooldowns = { seenVersion = 0, HasCooldown = function(_, id) return onCooldown[id] == true end }
check("the belt is offered", HasCandidate(3), true)
local freePlan = Road:Get(professions[1])
onCooldown[3] = true
ns.Cooldowns.seenVersion = 1
check("a cooldown craft is left out", HasCandidate(3), false)
check("Road.OnCooldown says so", Road.OnCooldown(3), true)
check("another craft is not", Road.OnCooldown(4), false)
local coolPlan = Road:Get(professions[1])
check("the plan is worked out again", coolPlan ~= freePlan, true)
local coolLeft = false
for _, step in ipairs(coolPlan.steps) do
  if step.kind == "craft" and step.recipeID == 3 then coolLeft = true end
end
check("no step for it", coolLeft, false)
check("not counted as skipped", #Road:SkippedOn(164), 0)
ns.Cooldowns = { HasCooldown = function() error("broken") end }
check("a broken check leaves it on", Road.OnCooldown(3), false)
ns.Cooldowns = nil
check("no cooldown module leaves it on", HasCandidate(3), true)
ns.Cooldowns = savedCooldowns

print("\nno shopping row before the steps")
-- A player's report (2026-11-17): Alchemy's road listed each step's herbs
-- and vials on its own step. They gathered and bought for step one, then
-- had to go back out for every step after. The road adds it all up first,
-- and the vendor's vials for the whole road go on the list at the start.
local HERB, VIAL = 2447, 3371
local savedVendor = ns.Vendor
ns.Vendor = {
  GetUnitPrice = function(_, id) return id == VIAL and 4 or nil end,
  IsLimited = function() return false end,
  GetTable = function() return {} end,
  KeepsInStock = function(_, id) return id == VIAL end,
}
local function Brew(id, name, skill, yellow, grey)
  return { record = { recipeID = id, name = name, skill = skill, yellow = yellow, grey = grey,
    reagents = { { itemID = HERB, quantity = 1 }, { itemID = VIAL, quantity = 1 } } }, known = true,
    price = { cost = 14, back = 0, reagents = {
      { itemID = HERB, quantity = 1, unit = 10 }, { itemID = VIAL, quantity = 1, unit = 4 } } } }
end
local brew = Road:Plan({
  line = 171, skill = 1, max = 75, level = 10, owned = { [HERB] = { 5, 0, 0 }, [VIAL] = { 2, 0, 0 } },
  candidates = { Brew(201, "First Brew", 1, 30, 45), Brew(202, "Second Brew", 25, 60, 75) },
})
local brewSteps, herbs, vials = {}, 0, 0
for _, step in ipairs(brew.steps) do
  if not step.done and step.kind == "craft" then
    brewSteps[#brewSteps + 1] = step
    for _, need in ipairs(step.needs) do
      if need.itemID == HERB then herbs = herbs + need.count end
      if need.itemID == VIAL then vials = vials + need.count end
    end
  end
end
check("the road has more than one brewing step", #brewSteps >= 2, true)
-- The owner (2026-11-19): no "Get everything before you start" row. Each
-- step lists what it needs and has Queue Step.
local listed = Road.Listed(brew)
check("the step to do now is the first row", listed[1], brewSteps[1])
local anyShop = false
for _, row in ipairs(listed) do if row.kind == "shop" then anyShop = true end end
check("no row to get everything first", anyShop, false)
check("the plan keeps no road-wide shopping list", brew.shopping, nil)

local roadBuys, ensuredBrew = nil, {}
ns.Queue = {
  Ensure = function(_, id, count) ensuredBrew[id] = count return true end,
  EnsureBuy = function() return true end,
  SetRoadBuys = function(_, line, counts, name) roadBuys = { line = line, counts = counts, name = name } end,
}
Road:QueueStep(brewSteps[1], brew)
check("Queue Step still queues its own crafts", ensuredBrew[201], brewSteps[1].crafts)
-- The owner (2026-11-18): one click on a step queued the whole road. Queue
-- Step queues only the step clicked: no later step's crafts, and none of
-- the rest of the road's vials on the list to buy.
local others = 0
for id in pairs(ensuredBrew) do if id ~= 201 then others = others + 1 end end
check("no other step is queued", others, 0)
check("none of the rest of the road's vials go on the list", roadBuys and next(roadBuys.counts), nil)
check("old lines for this road come off", roadBuys and roadBuys.line, 171)
roadBuys = nil
Road:QueueAll(brew)
check("Queue All queues every step, so the road's own line goes", roadBuys and next(roadBuys.counts), nil)
ns.Vendor, ns.Queue = savedVendor, nil

-- A player's report (2026-11-18): the road called Rough Dynamite (yellow
-- at 30, grey at 60 on Forever) a yellow step while the game's window
-- showed it green. Green starts halfway, at 45.
print("\ngreen steps")
local dynamite = { recipeID = 3919, name = "Rough Dynamite", skill = 1, yellow = 30, grey = 60,
  reagents = { { itemID = BAR, quantity = 1 } } }
check("yellow before halfway", Road.Band(dynamite, 44), "medium")
check("green from halfway", Road.Band(dynamite, 45), "easy")
check("grey at grey", Road.Band(dynamite, 60), "trivial")
local function OnlyPlan(list, skill)
  return Road:Plan({ line = 164, skill = skill, max = 75, level = 15, candidates = list, owned = {} })
end
local function Priced(record, cost, known)
  return { record = record, known = known ~= false,
    price = { cost = cost, reagents = { { itemID = BAR, quantity = 1, unit = cost } } } }
end
local alone = OnlyPlan({ Priced(dynamite, 10) }, 40)
local tiers = {}
for _, step in ipairs(alone.steps) do
  if not step.done and step.kind == "craft" then tiers[#tiers + 1] = step.tier .. " " .. step.from .. "-" .. step.to end
end
check("a yellow step ends where green starts", tiers[1], "medium 40-45")
check("then a green step (to the trainer at 50)", tiers[2], "easy 45-50")
check("and green on to grey", tiers[3], "easy 50-60")
local greenStep
for _, step in ipairs(alone.steps) do if step.tier == "easy" and not step.done then greenStep = step end end
check("a green step says some crafts", Road.Texts(greenStep, "Engineering", 15, 202).chip, "some crafts")

-- A green craft is left for when nothing orange or yellow is there, even
-- when it is a bit cheaper a point (green 1 / 0.47 = 2.1 a point at 46,
-- yellow 3).
local dearer = { recipeID = 3920, name = "Dearer", skill = 1, yellow = 50, grey = 90,
  reagents = { { itemID = BAR, quantity = 1 } } }
local both = OnlyPlan({ Priced(dynamite, 1), Priced(dearer, 3) }, 46)
local first
for _, step in ipairs(both.steps) do
  if not step.done and step.kind == "craft" then first = first or step end
end
check("yellow wins over a cheaper green", first and first.recipeID, 3920)
local greenEarly = false
for _, step in ipairs(both.steps) do
  if not step.done and step.tier == "easy" and step.from < 70 then greenEarly = true end
end
check("no green step while a yellow one is there", greenEarly, false)

do
-- But a green craft far cheaper a point wins, its chance counted (the
-- owner said build it, 2026-12-01: Leatherworking at 295 took 8 Heavy
-- Scorpid Helms, about 228g, over about 13 Runic Leather Headbands, 45g).
local farBoth = OnlyPlan({ Priced(dynamite, 100), Priced(dearer, 50000) }, 46)
local farFirst
for _, step in ipairs(farBoth.steps) do
  if not step.done and step.kind == "craft" then farFirst = farFirst or step end
end
check("a green craft far cheaper a point wins", farFirst and farFirst.recipeID, 3919)
check("and says some crafts", farFirst and Road.Texts(farFirst, "Engineering", 15, 202).chip, "some crafts")
-- Far cheaper, but a point saves only copper: not worth the extra crafts.
local pennies = OnlyPlan({ Priced(dynamite, 1), Priced(dearer, 50) }, 46)
local penniesFirst
for _, step in ipairs(pennies.steps) do
  if not step.done and step.kind == "craft" then penniesFirst = penniesFirst or step end
end
check("not for a few copper a point", penniesFirst and penniesFirst.recipeID, 3920)
-- Fewest Materials keeps green for last.
local fewestBoth = Road:Plan({ line = 164, skill = 46, max = 75, level = 15, owned = {}, pickBy = "fewest",
  candidates = { Priced(dynamite, 100), Priced(dearer, 50000) } })
local fewestFirst
for _, step in ipairs(fewestBoth.steps) do
  if not step.done and step.kind == "craft" then fewestFirst = fewestFirst or step end
end
check("Fewest Materials keeps green for last", fewestFirst and fewestFirst.recipeID, 3920)
-- Their colours as Data/LearnSpots.lua has them: at 295 the helm is
-- yellow (green from 300), the headband green (from 295).
local helm = { recipeID = 19088, name = "Heavy Scorpid Helm", skill = 295, yellow = 290, grey = 310,
  reagents = { { itemID = BAR, quantity = 1 } } }
local band = { recipeID = 19082, name = "Runic Leather Headband", skill = 290, yellow = 285, grey = 305,
  reagents = { { itemID = BAR, quantity = 1 } } }
local lw = Road:Plan({ line = 165, skill = 295, max = 300, level = 60, owned = {},
  candidates = { Priced(helm, 285000), Priced(band, 34000) } })
local lwFirst
for _, step in ipairs(lw.steps) do
  if not step.done and step.kind == "craft" then lwFirst = lwFirst or step end
end
check("295 to 300: the cheap green headband", lwFirst and lwFirst.recipeID, 19082)
check("the headband is green there", lwFirst and lwFirst.tier, "easy")
end

-- What the game's window showed wins over the book.
check("the book agrees: the same record", Road.Agree(dynamite, { tier = "medium", skill = 40 }), dynamite)
local moved = Road.Agree(dynamite, { tier = "easy", skill = 40 })
check("green at 40 moves green to 40", moved.green, 40)
check("and grey with it", moved.grey, 55)
check("and yellow with it", moved.yellow, 25)
check("it still reads through to the recipe", moved.recipeID, 3919)
check("grey seen at 50 moves grey to 50", Road.Agree(dynamite, { tier = "trivial", skill = 50 }).grey, 50)
check("orange seen at 30 moves yellow to 31", Road.Agree(dynamite, { tier = "optimal", skill = 30 }).yellow, 31)
check("no reading: the book", Road.Agree(dynamite, nil), dynamite)

print("\nCharge for Own Materials off: what you own is free when picking")
-- Leatherworking at 85 (a player's report, 2026-11-19): with the box off,
-- the road still charged for the Medium Hide in the bags and never cured
-- it, though Cured Medium Hide was orange and cost only its salt.
local HIDE, SALT, LEATHER = 4232, 4289, 2318
local function Leather(id, name, skill, yellow, grey, reagents)
  local cost, lines, recs = 0, {}, {}
  for _, r in ipairs(reagents) do
    cost = cost + r[2] * r[3]
    lines[#lines + 1] = { itemID = r[1], quantity = r[2], unit = r[3] }
    recs[#recs + 1] = { itemID = r[1], quantity = r[2] }
  end
  return { record = { recipeID = id, name = name, skill = skill, yellow = yellow, grey = grey,
    reagents = recs }, known = true, price = { cost = cost, reagents = lines } }
end
local function LeatherPlan(valueOwned)
  return Road:Plan({
    line = 165, skill = 85, max = 150, level = 20, owned = { [HIDE] = { 12, 0, 0 } },
    valueOwned = valueOwned,
    candidates = {
      Leather(3817, "Cured Medium Hide", 75, 90, 105, { { HIDE, 1, 200 }, { SALT, 1, 5 } }),
      Leather(3767, "Fine Leather Belt", 80, 100, 120, { { LEATHER, 6, 20 } }),
    },
  })
end
check("charged: the belt is cheaper", FirstCraft(LeatherPlan(true)).recipeID, 3767)
local freePlan = LeatherPlan(false)
local cure = FirstCraft(freePlan)
check("free: cure the hides you have first", cure.recipeID, 3817)
check("only as many as the hides you have", cure.crafts <= 12, true)
local cured, nextOne = 0, nil
for _, step in ipairs(freePlan.steps) do
  if not step.done and step.kind == "craft" then
    if step.recipeID == 3817 and not nextOne then cured = cured + step.crafts
    else nextOne = nextOne or step end
  end
end
check("cures about the hides you have", cured >= 10 and cured <= 13, true)
check("then the belt once the hides run out", nextOne and nextOne.recipeID, 3767)
check("the cure step costs only salt", cure.cost, cure.crafts * 5)
settings.valueOwnedMaterials = false
check("the setting is read when not given", FirstCraft(Road:Plan({
  line = 165, skill = 85, max = 150, level = 20, owned = { [HIDE] = { 12, 0, 0 } },
  candidates = {
    Leather(3817, "Cured Medium Hide", 75, 90, 105, { { HIDE, 1, 200 }, { SALT, 1, 5 } }),
    Leather(3767, "Fine Leather Belt", 80, 100, 120, { { LEATHER, 6, 20 } }),
  },
})).recipeID, 3817)
settings.valueOwnedMaterials = true

print("\nno recipes that need reputation")
-- A player's report (2026-11-19): the road sent them to a Redridge vendor
-- for a pattern they couldn't buy, their standing too low, after they had
-- bought its materials. A vendor's recipe that needs a standing the
-- character doesn't have is left off; one they have the standing for stays.
local PLAIN, FRIENDLY, CAMP = 7001, 7002, 7003
ns.RECIPE_BOOK.RECIPES[61] = { 164, 40, 8001, 1, 1, { BAR, 2 }, "Plain Vendor Pattern" }
ns.RECIPE_BOOK.RECIPES[62] = { 164, 40, 8002, 1, 1, { BAR, 2 }, "Friendly Pattern" }
ns.RECIPE_BOOK.RECIPES[63] = { 164, 40, 8003, 1, 1, { BAR, 2 }, "Camp Pattern" }
ns.LEARN_SPOTS.SKILLS[61] = { 40, 60, 80 }
ns.LEARN_SPOTS.SKILLS[62] = { 40, 60, 80 }
ns.LEARN_SPOTS.SKILLS[63] = { 40, 60, 80 }
ns.RECIPE_BOOK.ITEMS[PLAIN] = { 61, 500, v = { "Amy Vendor", "Redridge Mountains", "A" } }
ns.RECIPE_BOOK.ITEMS[FRIENDLY] = { 62, 500, v = { "Amy Vendor", "Redridge Mountains", "A" } }
ns.RECIPE_BOOK.ITEMS[CAMP] = { 63, 500 }
ns.RecipeBook.merged = nil
Road:Forget()

local tipLines = {
  [FRIENDLY] = { { leftText = "Pattern: Friendly Pattern" },
    { leftText = "Requires Lakeshire Guard - Friendly", leftColor = { r = 1, g = 0.13, b = 0.13 } } },
  [PLAIN] = { { leftText = "Pattern: Plain Vendor Pattern" }, { leftText = "Requires Blacksmithing (40)" } },
}
local cached = { [PLAIN] = true, [FRIENDLY] = true, [CAMP] = true }
local asked = {}
C_TooltipInfo = { GetItemByID = function(id) return { lines = tipLines[id] or {} } end }
C_Item = {
  IsItemDataCachedByID = function(id) return cached[id] == true end,
  RequestLoadItemDataByID = function(id) asked[#asked + 1] = id end,
}
local standing = nil
C_Reputation = {
  GetNumFactions = function() return standing and 1 or 0 end,
  GetFactionDataByIndex = function() return { name = "Lakeshire Guard", reaction = standing } end,
}
local campSeller = nil
ns.VendorPins = { RecipeSellers = function(_, id)
  if id == CAMP and campSeller then return { campSeller } end
  return {}
end }

check("a plain vendor recipe stays", HasCandidate(61), true)
check("not a recipe that needs a standing you don't have", HasCandidate(62), false)
check("the need, off the tooltip", Road.ItemNeeds(FRIENDLY).standing, "Friendly")
check("no need on a plain one", Road.ItemNeeds(PLAIN), false)
check("standings by the game's words", Road.StandingRank("Honored"), 6)
standing = 5
Road.OnFaction()
check("there once you're Friendly", HasCandidate(62), true)
standing = 4
Road.OnFaction()
check("off again at Neutral", HasCandidate(62), false)
standing = nil
Road.OnFaction()
check("the red line says so when the standing can't be read", Road.NeedsStanding(FRIENDLY), true)

-- A vendor the game showed selling it, with the standing it asked for.
campSeller = { name = "Camp Quartermaster", mapID = 1433, x = 30, y = 40, gold = 100,
  faction = "Lakeshire Guard", standing = "Honored" }
check("a vendor that asked for a standing", HasCandidate(63), false)
standing = 6
check("there once you're Honored", Road.NeedsStanding(CAMP), false)
standing = nil
campSeller = { name = "Camp Quartermaster", mapID = 1433, x = 30, y = 40, gold = 100 }
-- Classic has no seen recipe vendors as places (VendorPins:RecipeSellers),
-- so a recipe only such a vendor sells is never a candidate here.

-- An item the client hasn't loaded waits for it, then the road moves.
local version = Road.standingVersion
local waitItem = 7004
ns.RECIPE_BOOK.RECIPES[64] = { 164, 40, 8004, 1, 1, { BAR, 2 }, "Waiting Pattern" }
ns.LEARN_SPOTS.SKILLS[64] = { 40, 60, 80 }
ns.RECIPE_BOOK.ITEMS[waitItem] = { 64, 500, v = { "Amy Vendor", "Redridge Mountains", "A" } }
ns.RecipeBook.merged = nil
check("left off while the client fetches it", HasCandidate(64), false)
check("the client is asked for it", asked[#asked], waitItem)
cached[waitItem] = true
Road.OnItemInfo(waitItem, true)
check("the road is worked out again", Road.standingVersion > version, true)
check("on the road once it arrives", HasCandidate(64), true)

print("\nno recipes for a specialty you don't have")
-- Players' reports (2026-11-25): the Blacksmithing road mixed Armorsmith and
-- Weaponsmith recipes, and Learn Next listed recipes the specialty can't
-- learn. A recipe that needs a specialty the character doesn't have is left
-- off; with none yet, a line says why.
local Learn = ns.LearnNext
local spells = {}
IsPlayerSpell = function(id) return spells[id] == true end
local function Learned(...)
  spells = {}
  for _, id in ipairs({ ... }) do spells[id] = true end
  Learn.OnSpellsChanged()
end
ns.RECIPE_BOOK.RECIPES[71] = { 164, 40, 8011, 1, 1, { BAR, 2 }, "The Shatterer", t = 100 }
ns.RECIPE_BOOK.RECIPES[72] = { 164, 40, 8012, 1, 1, { BAR, 2 }, "Truesilver Gauntlets", t = 100 }
ns.RECIPE_BOOK.RECIPES[73] = { 164, 40, 8013, 1, 1, { BAR, 2 }, "Trainer Says Armorsmith", t = 100 }
ns.RECIPE_BOOK.RECIPES[74] = { 164, 40, 8014, 1, 1, { BAR, 2 }, "Plans Say Weaponsmith" }
ns.RECIPE_BOOK.RECIPES[75] = { 164, 40, 8015, 1, 1, { BAR, 2 }, "Plain Trainer Plate", t = 100 }
for id = 71, 75 do ns.LEARN_SPOTS.SKILLS[id] = { 40, 60, 80 } end
local WEAPON_PLANS = 7011
ns.RECIPE_BOOK.ITEMS[WEAPON_PLANS] = { 74, 500, v = { "Amy Vendor", "Redridge Mountains", "A" } }
cached[WEAPON_PLANS] = true
tipLines[WEAPON_PLANS] = { { leftText = "Plans: Plans Say Weaponsmith" },
  { leftText = "Requires Weaponsmith", leftColor = { r = 1, g = 0.13, b = 0.13 } } }
local hadTrainer = ns.TrainerRecipes
ns.TrainerRecipes = { version = 0, Get = function(_, id)
  if id == 73 then return { cost = 100, skill = 40, at = 1, needs = "armor" } end
end }
ns.RecipeBook.merged = nil
Road:Forget()

check("the tooltip names the specialty", Road.ItemSpecialty(WEAPON_PLANS), "weapon")
check("no specialty on a plain pattern", Road.ItemSpecialty(PLAIN), nil)
check("a tooltip line, by the game's words", Learn.SpecialtyIn("Requires Dragonscale Leatherworking"), "dragonscale")
check("a skill line is not a specialty", Learn.SpecialtyIn("Requires Blacksmithing (40)"), nil)

Learned(9787) -- Weaponsmith
check("a Weaponsmith's own recipe stays", HasCandidate(71), true)
check("weapon plans stay for a Weaponsmith", HasCandidate(74), true)
check("not an Armorsmith recipe for a Weaponsmith", HasCandidate(72), false)
check("not one the trainer said needs Armorsmith", HasCandidate(73), false)
check("a plain recipe stays", HasCandidate(75), true)
check("no line for a Weaponsmith", Road.SpecialtyNote(164), nil)

Learned(9788) -- Armorsmith
check("an Armorsmith's own recipe stays", HasCandidate(72), true)
check("the trainer's word counts", HasCandidate(73), true)
check("not a Weaponsmith recipe for an Armorsmith", HasCandidate(71), false)
check("not weapon plans for an Armorsmith", HasCandidate(74), false)

Learned(17039) -- Master Swordsmith, a Weaponsmith too
check("a master smith keeps Weaponsmith recipes", HasCandidate(71), true)
check("but not Armorsmith ones", HasCandidate(72), false)

Learned() -- none yet
check("no specialty: none of theirs", HasCandidate(71) or HasCandidate(72) or HasCandidate(73) or HasCandidate(74), false)
check("no specialty: a plain one stays", HasCandidate(75), true)
check("the line says why", Road.SpecialtyNote(164), "Recipes for a specialty stay off until you learn one.")
check("no line for a profession with no specialties", Road.SpecialtyNote(171), nil)

-- A recipe already known always stays.
local accountWide = ns.Recipes.GetAccountWide
ns.Recipes.GetAccountWide = function()
  local all = accountWide()
  all[72] = { knownBy = { "me" } }
  return all
end
ns.RecipeBook.known = nil
check("a known recipe stays whatever the specialty", HasCandidate(72), true)
ns.Recipes.GetAccountWide = accountWide
ns.RecipeBook.known = nil

-- The road is worked out again only when a specialty changed.
local before = Learn.specialtyVersion
Learn.OnSpellsChanged()
check("other spell changes keep the road", Learn.specialtyVersion, before)
Learned(9787)
check("a new specialty moves the road", Learn.specialtyVersion > before, true)

-- Learn Next leaves them off too.
local rows = Learn:GetRows({ skills = { [164] = 45 } })
local listed = {}
for _, row in ipairs(rows) do listed[row.recipeID or row.id or (row.record and row.record.recipeID) or -1] = true end
local names = {}
for _, row in ipairs(rows) do names[row.name or ""] = true end
check("Learn Next lists a Weaponsmith's own recipe", names["The Shatterer"] == true, true)
check("Learn Next leaves an Armorsmith recipe off", names["Truesilver Gauntlets"] == nil, true)
check("Learn Next leaves the trainer's Armorsmith recipe off", names["Trainer Says Armorsmith"] == nil, true)

spells = {}
Learn.OnSpellsChanged()
ns.TrainerRecipes = hadTrainer

C_TooltipInfo, C_Item, C_Reputation = nil, nil, nil
ns.VendorPins = nil

for _, key in ipairs(GLOBALS) do _G[key] = saved[key] end

print("")
if failures > 0 then error(string.format("%d road to 300 check(s) failed", failures)) end
print("  all road to 300 checks passed")
print("")
