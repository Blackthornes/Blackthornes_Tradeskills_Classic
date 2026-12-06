-- Items the game will not disenchant (the owner, 2026-12-02: "Dreambough
-- Wands cannot be Disenchanted"). Forever added the Dreambough Wand as an
-- Enchanting craft; it looks like any green wand, so it was taken for
-- disenchantable. What must hold:
--   1. Gear an Enchanting recipe makes, the Dreambough Wand among them,
--      cannot be disenchanted, while a green wand from a mob still can.
--   2. When the game answers a click with its own "cannot be disenchanted"
--      words, that item is remembered and never offered again.
--   3. Other errors, or one long after the click, teach nothing.
--   4. Once an enchanter opens the Enchanting window, the wand's recipe
--      carries Forever's second skill line (2940, not 333). It still
--      cannot be disenchanted (a player's report, 2026-12-05: 18s profit
--      on the Disenchanting tab).

local GLOBALS = { "C_Item", "C_Container", "GetTime", "CreateFrame", "SpellIsTargeting",
  "SPELL_FAILED_CANT_BE_DISENCHANTED", "ERR_CANT_BE_DISENCHANTED", "time" }
local saved = {}
for _, key in ipairs(GLOBALS) do saved[key] = _G[key] end

local checks = 0
local function check(label, condition)
  checks = checks + 1
  if not condition then error(("FAILED: %s"):format(label), 2) end
  print(("  ok  %s"):format(label))
end

local DREAMBOUGH, MOB_WAND, MOB_WAND_2 = 249234, 5001, 5002

-- itemID -> quality, itemLevel, equipLoc, classID, name
local items = {
  [DREAMBOUGH] = { 2, 45, "INVTYPE_RANGEDRIGHT", 2, "Dreambough Wand" },
  [MOB_WAND] = { 2, 40, "INVTYPE_RANGEDRIGHT", 2, "Dire Wand" },
  [MOB_WAND_2] = { 2, 40, "INVTYPE_RANGEDRIGHT", 2, "Odd Wand" },
}

C_Item = {
  GetItemInfo = function(itemID)
    local item = items[itemID]
    if not item then return nil end
    return item[5], nil, item[1], item[2], 1, "Weapon", "Wands", 1,
      item[3], 1, 10, item[4], 19, 2
  end,
}
CreateFrame = function()
  local frame = {}
  for _, name in ipairs({ "SetScript", "Show", "Hide", "SetPoint", "SetSize" }) do
    frame[name] = function() end
  end
  return frame
end
local clock = 100
GetTime = function() return clock end
time = time or os.time

local bagItem
C_Container = { GetContainerItemID = function() return bagItem end }
SpellIsTargeting = function() return true end
SPELL_FAILED_CANT_BE_DISENCHANTED = "Item cannot be disenchanted"
ERR_CANT_BE_DISENCHANTED = nil

local ns = {}
ns.COLORS = setmetatable({}, { __index = function() return "ffffffff" end })
ns.NewModule = function(name) local m = {}; ns[name] = m; return m end
ns.RegisterCommand = function() end
ns.RegisterEvent = function() end
ns.Print, ns.PrintRaw, ns.Debug, ns.Warn = function() end, function() end, function() end, function() end
ns.Config = { Get = function() return nil end, GetCharacterKey = function() return "me" end }
ns.db = {}

assert(loadfile(lfs_cwd .. "/Core/Util.lua"))("Blackthornes_TS", ns)
for _, f in ipairs({ "Data/RecipeBook.lua", "Data/ForeverRecipes.lua", "Data/LearnSpots.lua" }) do
  assert(loadfile(lfs_cwd .. "/" .. f))("Blackthornes_TS", ns)
end
ns.Recipes = { GetAll = function() return {} end, GetAccountWide = function() return {} end }
for _, f in ipairs({ "Logic/RecipeBook.lua", "Logic/Disenchant.lua", "Logic/DisenchantLog.lua" }) do
  assert(loadfile(lfs_cwd .. "/" .. f))("Blackthornes_TS", ns)
end
local Disenchant, Log = ns.Disenchant, ns.DisenchantLog

-- 1. Made by Enchanting.
check("the book knows Enchanting makes the Dreambough Wand", ns.RecipeBook:IsMadeBy(DREAMBOUGH, 333))
check("the Dreambough Wand cannot be disenchanted", Disenchant:IsDisenchantable(DREAMBOUGH) == false)
check("so it has no disenchant worth", Disenchant:GetOutcomes(DREAMBOUGH) == nil)
check("a green wand from a mob still can", Disenchant:IsDisenchantable(MOB_WAND) == true)

-- 2. The game's own answer.
bagItem = MOB_WAND
Log:OnBagClick(0, 1)
clock = clock + 1
Log:OnUIError("UI_ERROR_MESSAGE", 0, "Item cannot be disenchanted")
check("the game's refusal is remembered", ns.db.refusedDisenchant[MOB_WAND] == true)
check("and the item is no longer offered", Disenchant:IsDisenchantable(MOB_WAND) == false)

-- 3. Nothing else teaches it.
bagItem = MOB_WAND_2
Log:OnBagClick(0, 2)
Log:OnUIError("UI_ERROR_MESSAGE", 0, "You are too far away")
check("another error teaches nothing", not ns.db.refusedDisenchant[MOB_WAND_2])
clock = clock + 60
Log:OnUIError("UI_ERROR_MESSAGE", 0, "Item cannot be disenchanted")
check("a refusal long after the click teaches nothing", not ns.db.refusedDisenchant[MOB_WAND_2])
check("that item still can", Disenchant:IsDisenchantable(MOB_WAND_2) == true)

-- 4. Seen in an enchanter's own window, under the second skill line.
ns.db.seenRecipes = {
  [1248509] = { name = "Dreambough Wand", outputItemID = DREAMBOUGH, skillLineID = 2940,
    profession = "Enchanting", quantityMin = 1, quantityMax = 1,
    reagents = { { itemID = 11174, quantity = 2 } } },
}
ns.RecipeBook:Invalidate()
check("the window's recipe is merged in", ns.RecipeBook:GetAll()[1248509].skillLineID == 2940)
check("Enchanting still makes the wand", ns.RecipeBook:IsMadeBy(DREAMBOUGH, 333))
check("so it still cannot be disenchanted", Disenchant:IsDisenchantable(DREAMBOUGH) == false)
check("and has no disenchant worth", Disenchant:GetValue(DREAMBOUGH) == nil)
check("asking by the second line works too", ns.RecipeBook:IsMadeBy(DREAMBOUGH, 2940))

for _, key in ipairs(GLOBALS) do _G[key] = saved[key] end
print(("\n%d check(s) passed\n"):format(checks))
