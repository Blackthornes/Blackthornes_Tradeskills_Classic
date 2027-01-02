-- Blackthornes Tradeskills -- Logic/RoadPlan.lua
-- Road to 300 (the owner said build it, 2026-10-20, from a mockup): the
-- whole way up one profession, from the skill the character has to 300,
-- laid out as steps on the Level Up tab (UI/RoadView.lua).
--
-- Each stretch of skill takes the recipe that costs least for each point it
-- gives there: a recipe the character knows, or one a trainer or vendor of
-- their side teaches (Logic/LearnNext.lua), its price counted once. Below
-- yellow every craft gives a point; from yellow to grey the chance falls
-- to nothing, (grey - skill) / (grey - yellow), so a point takes
-- 1 / chance crafts. Green starts halfway from yellow to grey, and a green
-- craft is taken only when no orange or yellow one is there. A step is one
-- recipe in one colour; it ends where the
-- colour changes, a trainer is due or another recipe is clearly cheaper.
--
-- Trainer steps follow Classic's ranks: Journeyman at 50 (level 10) to 150,
-- Expert at 125 (level 20) to 225, Artisan at 200 (level 35) to 300.
--
-- What the character owns (bags, then bank) is taken off the materials
-- once, step by step in order. Steps below the skill the character has are
-- shown done. Nothing is saved: the plan is kept by a key (skill, cap,
-- level, recipes, bags, scans) and worked out again only when it moves,
-- the recipes priced a few a frame.
--
-- Pick By (the owner said build it, 2026-10-27, from a mockup): "lowest"
-- ranks recipes by what their materials cost, as before; "real" takes off
-- what one craft sells back for (LevelUp:GetReturns), so a craft that pays
-- some back can win. Kept account wide in `roadPickBy` (never rename it).
-- Since 2026-11-26 also "fewest" (fewest materials a point) and "noah" (no
-- auction house), and Stop At (`roadStopAt`): the road ends at 150, 225 or
-- 300, or at the skill a cooldown craft needs (COOLDOWN_STOPS, a pick of its
-- own for each profession). Skips are kept per character (`roadSkippedBy`).

local _, ns = ...
local L = ns.L or setmetatable({ Format = string.format }, { __index = function(_, key) return key end })

local RoadPlan = ns.NewModule("RoadPlan")

RoadPlan.TARGET = 300

-- Classic's ranks by Classic skill line: { learn at, level, price, cap }.
-- Cooking and First Aid have only Journeyman at a trainer: their Expert is
-- a book sold by a vendor and their Artisan comes from a quest chain (the
-- owner said build it, 2026-11-08). Such a rank carries `how`:
--   { kind = "book", item, sellers = { A = { name, zone, x, y }, H = ... } }
--   { kind = "quest", chain = { A = { { questID, title, giver, zone, x, y }, ... }, H = ... } }
-- The last quest's giver teaches the rank. Each book, quest and spot is in
-- the Forever client's game tables (build 70862); a spot the game saw
-- (VendorPins) wins. Artisan's price is not known, so it has none.
local function Ranks(journeyman, expert, artisan)
    local list = { { 50, 10, journeyman, 150 } }
    if expert then list[2] = { 125, 20, expert, 225 } end
    if artisan then list[3] = { 200, 35, artisan, 300 } end
    return list
end
RoadPlan.RANKS = {
    [171] = Ranks(450, 5000, 45000),     -- Alchemy
    [164] = Ranks(450, 4500, 50000),     -- Blacksmithing
    [333] = Ranks(500, 5000, 50000),     -- Enchanting
    [202] = Ranks(450, 4500, 45000),     -- Engineering
    [165] = Ranks(500, 5000, 50000),     -- Leatherworking
    [197] = Ranks(450, 4500, 50000),     -- Tailoring
    [185] = {                            -- Cooking
        { 50, 10, 500, 150 },
        { 125, 1, 10000, 225, how = { kind = "book", item = 16072, title = "Expert Cookbook", sellers = {
            A = { "Shandrina", "Ashenvale", 49.5, 67.1 },
            H = { "Wulan", "Desolace", 26.2, 69.6 },
        } } },
        { 225, 35, nil, 300, how = { kind = "quest", chain = {
            A = { { 6612, "I Know A Guy...", "Daryl Riknussun", "Ironforge", 60.1, 36.4 },
                  { 6610, "Clamlette Surprise", "Dirge Quikcleave", "Tanaris", 52.6, 28.1 } },
            H = { { 6611, "To Gadgetzan You Go!", "Zamja", "Orgrimmar", 57.4, 53.5 },
                  { 6610, "Clamlette Surprise", "Dirge Quikcleave", "Tanaris", 52.6, 28.1 } },
        } } },
    },
    [129] = {                            -- First Aid
        { 50, 10, 500, 150 },
        { 125, 1, 10000, 225, how = { kind = "book", item = 16084, title = "Expert First Aid - Under Wraps", sellers = {
            A = { "Deneb Walker", "Arathi Highlands", 27.0, 58.8 },
            H = { "Balai Lok'Wein", "Dustwallow Marsh", 36.5, 30.4 },
        } } },
        { 225, 40, nil, 300, how = { kind = "quest", chain = {
            A = { { 6625, "Alliance Trauma", "Nissa Firestone", "Ironforge", 55.1, 58.3 },
                  { 6624, "Triage", "Doctor Gustaf VanHowzen", "Dustwallow Marsh", 67.8, 49.0 } },
            H = { { 6623, "Horde Trauma", "Arnok", "Orgrimmar", 34.2, 84.6 },
                  { 6622, "Triage", "Doctor Gregory Victor", "Arathi Highlands", 73.4, 36.9 } },
        } } },
    },
    -- Fishing (the owner said build it, 2026-11-08): Apprentice and
    -- Journeyman at a trainer, Expert from a book sold in Booty Bay (the
    -- 5th field is the town the words name), Artisan from Nat Pagle's
    -- quest. A step between them is a zone to fish, not a craft
    -- (RoadPlan.FishPlan). Book 16083 and quest 6607 are in the Forever
    -- client's game tables (build 70862); the spots are Classic's until a
    -- spot the game saw (VendorPins) takes over.
    [356] = {
        { 1, 1, 10, 75 },
        { 50, 10, 500, 150 },
        { 125, 20, 10000, 225, how = { kind = "book", item = 16083, title = "Expert Fishing - The Bass and You", sellers = {
            A = { "Old Man Heming", "Stranglethorn Vale", 27.4, 77.2, "Booty Bay" },
            H = { "Old Man Heming", "Stranglethorn Vale", 27.4, 77.2, "Booty Bay" },
        } } },
        { 225, 35, nil, 300, how = { kind = "quest", chain = {
            A = { { 6607, "Nat Pagle, Angler Extreme", "Nat Pagle", "Dustwallow Marsh", 58.4, 60.2 } },
            H = { { 6607, "Nat Pagle, Angler Extreme", "Nat Pagle", "Dustwallow Marsh", 58.4, 60.2 } },
        } } },
    },
}

-- Recipes a quest teaches (the owner said build it, 2026-12-01): no trainer
-- or vendor has them, so the road offers them the way it offers the
-- Cooking and First Aid Artisan quests. [recipeID] = { level, quest =
-- { questID, title }, hand = { itemID, count } }. Derotain Mudsipper in
-- Gadgetzan gives the Imperial Plate plans for Thorium Bars once "A Blue
-- Light Bargain" is done; with them Blacksmithing goes past 260 without a
-- specialty. The quests are in the Forever client's game tables (build
-- 71139); the spot is Classic's until a spot the game saw (VendorPins)
-- takes over. The bars count as the plan's price.
local DEROTAIN = { "Derotain Mudsipper", "Tanaris", 51.6, 28.7 }
RoadPlan.QUEST_FIRST = { 7652, "A Blue Light Bargain" }
RoadPlan.QUEST_RECIPES = {
    [16647] = { level = 50, quest = { 7653, "Imperial Plate Belt" }, hand = { 12359, 20 } },
    [16649] = { level = 50, quest = { 7655, "Imperial Plate Bracer" }, hand = { 12359, 20 } },
    [16657] = { level = 50, quest = { 7654, "Imperial Plate Boots" }, hand = { 12359, 40 } },
    [16730] = { level = 50, quest = { 7658, "Imperial Plate Leggings" }, hand = { 12359, 60 } },
}

--- The quest chain that teaches a recipe, as a rank's `how`, or nil.
function RoadPlan.QuestHow(recipeID)
    local row = RoadPlan.QUEST_RECIPES[recipeID]
    if not row then return nil end
    local first, quest = RoadPlan.QUEST_FIRST, row.quest
    local chain = {
        { first[1], first[2], DEROTAIN[1], DEROTAIN[2], DEROTAIN[3], DEROTAIN[4] },
        { quest[1], quest[2], DEROTAIN[1], DEROTAIN[2], DEROTAIN[3], DEROTAIN[4] },
    }
    return { kind = "quest", chain = { A = chain, H = chain } }
end

-- Another recipe takes over a step only when it is this much cheaper a
-- point, so the road doesn't flip between two near the same.
RoadPlan.SWITCH = 0.85

-- By real cost a craft never counts for less than this share of what its
-- materials cost, however well it sells: the road can't bank on every one
-- selling, and a cost at or below 0 can't be ranked a point.
RoadPlan.REAL_FLOOR = 0.2
-- With Charge for Own Materials off, what the character owns is free when
-- the road picks its recipes. It still counts this share of its price, so
-- of two free crafts the one more likely to give a point wins.
RoadPlan.OWNED_SHARE = 0.01
-- Fewest Materials: the gold a craft costs only breaks a tie between two
-- recipes that take as many materials (a craft under 1000g never outweighs
-- one material).
RoadPlan.FEWEST_TIE = 1e-7

-- Recipes priced a frame while the plan is worked out.
RoadPlan.BUDGET = 12

local function Classic(skillLineID)
    local book = ns.RecipeBook
    return book and book.ClassicLine and book.ClassicLine(skillLineID) or skillLineID
end

--- Where a recipe turns green: halfway from yellow to grey, as the game
--- paints it (LearnNext.Tier gives the same).
function RoadPlan.GreenFrom(record)
    return math.floor((record.yellow + record.grey) / 2)
end

--- The colour a recipe is at a skill: "optimal" (orange), "medium"
--- (yellow), "easy" (green) or "trivial" (grey).
function RoadPlan.Tier(record, skill)
    if skill >= record.grey then return "trivial" end
    if skill < record.yellow then return "optimal" end
    if skill < RoadPlan.GreenFrom(record) then return "medium" end
    return "easy"
end

--- The chance a craft gives a point at a skill: 1 below yellow, falling to
--- 0 at grey; 0 below the skill the recipe needs.
function RoadPlan.Chance(record, skill)
    local yellow, grey = record.yellow, record.grey
    if not (yellow and grey) or skill < (record.skill or 0) or skill >= grey then return 0 end
    if skill < yellow then return 1 end
    return (grey - skill) / math.max(1, grey - yellow)
end

--- Where a recipe turns yellow, green and grey. Green starts halfway from
--- yellow to grey, as the game has it (LearnNext.Tier).
function RoadPlan.Edges(record)
    local yellow, grey = record.yellow, record.grey
    if not (yellow and grey) then return nil end
    return yellow, record.green or math.floor((yellow + grey) / 2), grey
end

--- The colour a craft is at a skill: "optimal" (orange), "medium" (yellow),
--- "easy" (green) or "trivial" (grey); nil when the colours are not known.
function RoadPlan.Band(record, skill)
    local yellow, green, grey = RoadPlan.Edges(record)
    if not yellow then return nil end
    if skill >= grey then return "trivial" end
    if skill < yellow then return "optimal" end
    if skill < green then return "medium" end
    return "easy"
end

--- A recipe's colours moved to agree with what a profession window showed
--- (a player's report, 2026-11-18: the road called Rough Dynamite yellow
--- while the game showed it green). `seen` is { tier, skill }: the game's
--- colour for the recipe at that skill. When the book's colours disagree,
--- all three move together by as much as it takes, the way Forever moved
--- them (Data/LearnSpots.lua). Returns the record itself when they agree,
--- else a copy that reads through to it.
function RoadPlan.Agree(record, seen)
    local yellow, green, grey = RoadPlan.Edges(record)
    local tier, at = seen and seen.tier, seen and tonumber(seen.skill)
    if not (yellow and tier and at and at > 0) then return record end
    local shift = 0
    if tier == "optimal" then
        if at >= yellow then shift = at + 1 - yellow end
    elseif tier == "medium" then
        if at < yellow then shift = at - yellow
        elseif at >= green then shift = at + 1 - green end
    elseif tier == "easy" then
        if at < green then shift = at - green
        elseif at >= grey then shift = at + 1 - grey end
    elseif tier == "trivial" then
        if at < grey then shift = at - grey end
    end
    if shift == 0 then return record end
    return setmetatable({ yellow = yellow + shift, green = green + shift, grey = grey + shift },
        { __index = record })
end

--- What the game last showed for a recipe's colour, { tier, skill }, or nil.
function RoadPlan.Seen(recipeID)
    local skillUp = ns.SkillUp
    if not (skillUp and skillUp.GetForRecipe and recipeID) then return nil end
    local ok, seen = pcall(skillUp.GetForRecipe, skillUp, recipeID)
    if ok and type(seen) == "table" and seen.tier and type(seen.skill) == "number" then return seen end
    return nil
end

--- What a vendor pays for one of an item, or nil.
function RoadPlan.SellValue(itemID)
    local util = ns.Util
    if not (itemID and util and util.GetVendorSellPrice) then return nil end
    local ok, value = pcall(util.GetVendorSellPrice, itemID)
    if ok and type(value) == "number" and value > 0 then return value end
    return nil
end

--- What one craft of a recipe takes and what it makes back: { cost (one
--- craft, copper), reagents = { { itemID, quantity, unit } }, sells (one
--- item made, copper, or nil), back (one craft, copper, or nil) }, or nil
--- when a material has no price.
function RoadPlan.Price(record)
    if not (ns.Cost and record and record.reagents and #record.reagents > 0) then return nil end
    local ok, detail = pcall(ns.Cost.GetCraftCost, ns.Cost, record.recipeID, nil, nil,
        { valueOwned = true, recipe = record })
    if not ok or type(detail) ~= "table" or type(detail.reagents) ~= "table" then return nil end

    -- A material nobody lists or sells (raw meat, clams) is worth what a
    -- vendor pays for it: that is what using it costs you. Only a material
    -- with neither leaves the recipe unpriced.
    local reagents, cost = {}, 0
    for _, line in ipairs(detail.reagents) do
        local unit = line.unitCost
        if not unit then unit = RoadPlan.SellValue(line.itemID) end
        if not unit then return nil end
        reagents[#reagents + 1] = { itemID = line.itemID, quantity = line.quantity or 1, unit = unit }
        cost = cost + unit * (line.quantity or 1)
    end
    local materials = 0
    for _, reagent in ipairs(reagents) do materials = materials + reagent.quantity end

    local sells, back
    if ns.LevelUp and ns.LevelUp.GetReturns then
        local got, returns = pcall(ns.LevelUp.GetReturns, ns.LevelUp, record, detail)
        local yield = ((record.quantityMin or 1) + (record.quantityMax or record.quantityMin or 1)) / 2
        if got and type(returns) == "table" and (returns.best or 0) > 0 then
            sells = math.floor(returns.best / math.max(1, yield) + 0.5)
            back = returns.best
        end
    end
    return { cost = cost, reagents = reagents, sells = sells, back = back, materials = materials,
        offAuction = RoadPlan.OffAuction(reagents) }
end

--- No Auction House (the owner said build it, 2026-11-26, from a mockup):
--- a material comes without the auction house when a vendor sells it, the
--- character can make it, or a disenchant gives it.
function RoadPlan.WithoutAuction(itemID)
    if type(itemID) ~= "number" then return false end
    local vendor = ns.Vendor
    if vendor and vendor.GetUnitPrice then
        local ok, price = pcall(vendor.GetUnitPrice, vendor, itemID)
        if ok and price ~= nil then return true end
    end
    local cost = ns.Cost
    if cost and cost.FindRecipeForItem then
        local ok, recipeID = pcall(cost.FindRecipeForItem, cost, itemID)
        if ok and recipeID ~= nil then return true end
    end
    local disenchant = ns.Disenchant
    for _, material in ipairs(disenchant and disenchant.MATERIALS or {}) do
        if material.itemID == itemID then return true end
    end
    return false
end

--- True when every material of a recipe comes without the auction house.
function RoadPlan.OffAuction(reagents)
    for _, reagent in ipairs(reagents or {}) do
        if not RoadPlan.WithoutAuction(reagent.itemID) then return false end
    end
    return true
end

-- The classic skill line for a profession's English name, for a line the
-- client gives that ClassicLine does not know (Cooking and First Aid have a
-- second ID on Forever too, and only the classic one is in RANKS).
local function LineByName(profession)
    local recipes = ns.Recipes
    if not (recipes and recipes.EnglishProfessionName and recipes.SKILL_LINE_PROFESSIONS) then return nil end
    local ok, english = pcall(recipes.EnglishProfessionName, profession)
    if not ok or not english then return nil end
    for line, name in pairs(recipes.SKILL_LINE_PROFESSIONS) do
        if name == english and RoadPlan.RANKS[line] then return line end
    end
end

-- The Classic line a recipe belongs to. A recipe a profession window showed
-- carries the window's skill line, which for Cooking and First Aid is a
-- second ID ClassicLine does not know, so it goes by its profession's name.
local function LineOf(record, memo)
    local line = Classic(record.skillLineID)
    if RoadPlan.RANKS[line] then return line end
    local key = tostring(record.skillLineID) .. "|" .. tostring(record.profession)
    local found = memo[key]
    if found == nil then
        found = LineByName({ skillLineID = record.skillLineID, name = record.profession }) or false
        memo[key] = found
    end
    return found or line
end

--------------------------------------------------------------------------------
-- Recipes that need reputation (a player's report, the owner said so,
-- 2026-11-19): the road sent a player to a Redridge vendor for a pattern
-- they couldn't buy, their standing too low, after they had bought its
-- materials. A recipe only a vendor teaches is left off the road while it
-- needs a standing the character doesn't have. The need is read off the
-- recipe item's own tooltip ("Requires Faction - Friendly"), or off what a
-- vendor showed (VendorPins). The character's standing is read from the
-- game; when it can't be told, the line's red colour says it, and when
-- neither can, the recipe stays off. An item the client hasn't loaded is
-- left off until it arrives, then the road is worked out again. Nothing is
-- saved; `standingVersion` is in the plan's key.
--------------------------------------------------------------------------------

RoadPlan.standingVersion = 0
RoadPlan.specialtyOff = {}  -- [line] = recipes left off for a specialty, last worked out
RoadPlan.STANDINGS = { "Hated", "Hostile", "Unfriendly", "Neutral", "Friendly", "Honored", "Revered", "Exalted" }

local needsRead = {}  -- [itemID] = { faction, standing, red } or false, this session
local specRead = {}   -- [itemID] = the specialty its tooltip asks for, or false
local loading = {}    -- [itemID] = true while the client fetches it
local sawNeed = false -- a recipe on a road needed a standing this session

local function PlainText(value)
    local ok, copy = pcall(function()
        if type(value) == "string" and value ~= "" then return value .. "" end
    end)
    return ok and copy or nil
end

local function TipText(line)
    if type(line) ~= "table" then return nil end
    local text = line.leftText
    if text == nil and type(line.args) == "table" then
        for _, arg in ipairs(line.args) do
            if type(arg) == "table" and arg.field == "leftText" then text = arg.stringVal end
        end
    end
    text = PlainText(text)
    return text and (text:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", ""))
end

--- Is a tooltip line red, the game's colour for a need not met? nil when
--- the line carries no colour.
local function IsRed(line)
    local ok, red = pcall(function()
        local c = type(line) == "table" and line.leftColor
        if type(c) ~= "table" or type(c.r) ~= "number" then return nil end
        return c.r > 0.9 and (c.g or 0) < 0.3 and (c.b or 0) < 0.3
    end)
    if ok then return red end
    return nil
end

local function RequiresPattern()
    local vendor = ns.Vendor
    if vendor and type(vendor.RequiresPattern) == "function" then
        local ok, pattern, factionAt = pcall(vendor.RequiresPattern)
        if ok and pattern then return pattern, factionAt or 1 end
    end
    return "^Requires (.+) %- (.+)$", 1
end

--- What a recipe item's tooltip says it needs: { faction, standing, red },
--- false when it needs no standing, nil while the client fetches it.
function RoadPlan.ItemNeeds(itemID)
    if type(itemID) ~= "number" then return false end
    if needsRead[itemID] ~= nil then return needsRead[itemID] end
    local tips = rawget(_G, "C_TooltipInfo")
    if type(tips) ~= "table" or type(tips.GetItemByID) ~= "function" then return false end
    local items = rawget(_G, "C_Item")
    if type(items) == "table" and type(items.IsItemDataCachedByID) == "function" then
        local ok, cached = pcall(items.IsItemDataCachedByID, itemID)
        if ok and cached == false then
            if not loading[itemID] and type(items.RequestLoadItemDataByID) == "function" then
                loading[itemID] = true
                pcall(items.RequestLoadItemDataByID, itemID)
            end
            if loading[itemID] then return nil end
        end
    end
    local found, specialty = false, false
    local ok = pcall(function()
        local data = tips.GetItemByID(itemID)
        if type(data) ~= "table" or type(data.lines) ~= "table" then return end
        local pattern, factionAt = RequiresPattern()
        local learn = ns.LearnNext
        for _, line in ipairs(data.lines) do
            local text = TipText(line)
            if text and learn and learn.SpecialtyIn then
                specialty = learn.SpecialtyIn(text) or specialty
            end
            local a, b = nil, nil
            if text then a, b = text:match(pattern) end
            if a and b then
                if factionAt == 2 then a, b = b, a end
                found = { faction = a, standing = b, red = IsRed(line) }
            end
        end
    end)
    if not ok then found, specialty = false, false end
    needsRead[itemID] = found
    specRead[itemID] = specialty
    return found
end

--- The specialty a recipe item's tooltip asks for ("Requires
--- Armorsmith"), or nil; read with its standing, in the same pass.
function RoadPlan.ItemSpecialty(itemID)
    if type(itemID) ~= "number" then return nil end
    if specRead[itemID] == nil then RoadPlan.ItemNeeds(itemID) end
    return specRead[itemID] or nil
end

--- A standing's place, 1 (Hated) to 8 (Exalted), by the game's own words
--- for it in the client's language, or nil.
function RoadPlan.StandingRank(label)
    label = PlainText(label)
    if not label then return nil end
    for i = 1, 8 do
        if label == PlainText(rawget(_G, "FACTION_STANDING_LABEL" .. i))
            or label == PlainText(rawget(_G, "FACTION_STANDING_LABEL" .. i .. "_FEMALE")) then
            return i
        end
    end
    for i, english in ipairs(RoadPlan.STANDINGS) do
        if label == english then return i end
    end
    return nil
end

--- The character's standing with a faction, by its name, 1 to 8, or nil
--- when the game doesn't list it.
function RoadPlan.PlayerStanding(faction)
    faction = PlainText(faction)
    if not faction then return nil end
    local found
    pcall(function()
        local rep = rawget(_G, "C_Reputation")
        if type(rep) == "table" and type(rep.GetNumFactions) == "function"
            and type(rep.GetFactionDataByIndex) == "function" then
            for index = 1, tonumber(rep.GetNumFactions()) or 0 do
                local data = rep.GetFactionDataByIndex(index)
                if type(data) == "table" and data.name == faction and type(data.reaction) == "number" then
                    found = data.reaction + 0
                    return
                end
            end
        end
        local count, info = rawget(_G, "GetNumFactions"), rawget(_G, "GetFactionInfo")
        if type(count) == "function" and type(info) == "function" then
            for index = 1, tonumber(count()) or 0 do
                local name, _, standing = info(index)
                if name == faction and type(standing) == "number" then
                    found = standing + 0
                    return
                end
            end
        end
    end)
    return found
end

--- Does a recipe item need a standing the character doesn't have? true or
--- false, or nil while the client fetches the item.
function RoadPlan.NeedsStanding(itemID)
    local need = RoadPlan.ItemNeeds(itemID)
    if not need then
        local pins = ns.VendorPins
        local ok, sellers = false, nil
        if pins and pins.RecipeSellers then ok, sellers = pcall(pins.RecipeSellers, pins, itemID) end
        for _, seller in ipairs(ok and type(sellers) == "table" and sellers or {}) do
            if seller.faction and seller.standing then
                need = { faction = seller.faction, standing = seller.standing }
                break
            end
        end
    end
    if need == nil then return nil end
    if not need then return false end
    sawNeed = true
    local want, have = RoadPlan.StandingRank(need.standing), RoadPlan.PlayerStanding(need.faction)
    if want and have then return have < want end
    if need.red ~= nil then return need.red end
    return true
end

local refreshSoon = false
local function StandingsMoved()
    RoadPlan.standingVersion = RoadPlan.standingVersion + 1
    local after = rawget(_G, "C_Timer") and C_Timer.After
    if refreshSoon or type(after) ~= "function" then return end
    refreshSoon = true
    after(0.5, function()
        refreshSoon = false
        if ns.UI and ns.UI.RefreshActiveTab then pcall(ns.UI.RefreshActiveTab, ns.UI) end
    end)
end

--- An item the road was waiting on arrived (or the client has none).
function RoadPlan.OnItemInfo(itemID, success)
    if not (itemID and loading[itemID]) then return end
    loading[itemID] = nil
    needsRead[itemID] = nil
    specRead[itemID] = nil
    if success == false then needsRead[itemID] = false end
    StandingsMoved()
end

--- A standing changed: read every need again, the next time the road is
--- drawn. Every kill can raise one, so nothing is redrawn here, and only
--- when a recipe needing one was seen.
function RoadPlan.OnFaction()
    for key, need in pairs(needsRead) do
        if need then needsRead[key] = nil end
    end
    if sawNeed then RoadPlan.standingVersion = RoadPlan.standingVersion + 1 end
end

if ns.RegisterEvent then
    ns.RegisterEvent(RoadPlan, "GET_ITEM_INFO_RECEIVED", function(_, _, itemID, success)
        RoadPlan.OnItemInfo(itemID, success)
    end)
    ns.RegisterEvent(RoadPlan, "UPDATE_FACTION", function() RoadPlan.OnFaction() end)
end

--- A craft with a cooldown (Mooncloth, transmutes, any craft a character
--- was seen waiting on) never levels a profession: one every few days is
--- not a step (a player's report, the owner said leave them off, 2026-11-25).
--- The Profit and Queue tabs still show them.
--- The game's window can list a recipe under an ID of its own and in the
--- player's language, so the book's ID and English name are asked too
--- (a player's report, 2026-11-27: Iron to Gold 28 times). Every
--- transmute shares one cooldown, Forever's new ones too.
function RoadPlan.OnCooldown(recipeID, record)
    local name = record and record.bookName
    if type(name) == "string" and name:find("^Transmute") then return true end
    local cooldowns = ns.Cooldowns
    if not (cooldowns and cooldowns.HasCooldown) then return false end
    for _, id in ipairs({ recipeID, record and record.bookID }) do
        local ok, has = pcall(cooldowns.HasCooldown, cooldowns, id)
        if ok and has == true then return true end
    end
    return false
end

--- Where a quest-taught recipe is learned: the quest to do now, for the
--- character's side, as a learning place { kind = "quest", name, zone, x,
--- y, how, quest, title, last, level, hand, price }, or nil.
function RoadPlan.QuestPlace(record)
    local row = record and RoadPlan.QUEST_RECIPES[record.recipeID]
    local how = row and RoadPlan.QuestHow(record.recipeID)
    local now = how and RoadPlan.HowNow(how)
    if not now then return nil end
    local place = now.place
    place.how, place.quest, place.title, place.last = how, now.quest, now.title, now.last
    place.level, place.hand = row.level, row.hand
    local prices, price = ns.Prices, nil
    if prices and prices.GetValue then
        local ok, value = pcall(prices.GetValue, prices, row.hand[1])
        if ok and type(value) == "number" then price = value end
    end
    place.price = (price or RoadPlan.SellValue(row.hand[1]) or 0) * row.hand[2]
    place.ways = { quest = true }
    return place
end

--- The recipes that could level a profession: known, or taught by a trainer
--- or vendor of the player's side. Each { record, known, place }.
function RoadPlan:Candidates(line)
    local list = {}
    local book = ns.RecipeBook
    if not book then return list end
    local all = book:GetAll()
    -- A recipe Forever remade under the same name (Basic Campfire, grey at
    -- 5 on Forever) takes the place of the Classic one, whose colours are
    -- no longer the game's.
    local memo, remade = {}, {}
    for _, record in pairs(all) do
        if record.forever and record.name and LineOf(record, memo) == line then
            remade[record.name:lower()] = true
        end
    end
    local learn = ns.LearnNext
    local leftOff = 0
    for _, record in pairs(all) do
        if LineOf(record, memo) == line and record.yellow and record.grey
            and record.reagents and #record.reagents > 0
            and not RoadPlan:IsSkipped(record.recipeID)
            and not RoadPlan.OnCooldown(record.recipeID, record)
            and not (not record.forever and record.name and remade[record.name:lower()]) then
            local known = record.starter or book:KnowsIt(record)
            local place
            if not known and (record.trainerCost or record.recipeItems) and ns.LearnNext then
                local ok, where = pcall(ns.LearnNext.Place, ns.LearnNext, record)
                place = ok and where or nil
            end
            -- No trainer or vendor: a quest may teach it.
            if not known and not place then place = RoadPlan.QuestPlace(record) end
            -- Only a vendor teaches it, and it needs a standing the
            -- character doesn't have (or can't tell yet): off the road.
            if not known and place and place.kind == "vendor"
                and RoadPlan.NeedsStanding(place.itemID) ~= false then
                place = nil
            end
            -- It needs a specialty the character doesn't have: off the road.
            if not known and place and learn and learn.WrongSpecialty and learn.WrongSpecialty(record) then
                place = nil
                leftOff = leftOff + 1
            end
            if known or place then
                -- The game's own colour wins over the book's when a window
                -- showed it.
                local shown = known and RoadPlan.Agree(record, RoadPlan.Seen(record.recipeID)) or record
                list[#list + 1] = { record = shown, known = known, place = place }
            end
        end
    end
    table.sort(list, function(a, b) return a.record.recipeID < b.record.recipeID end)
    RoadPlan.specialtyOff[line] = leftOff
    return list
end

--- The Classic line of a saved profession entry ({ name, skillLineID }),
--- or nil when it has no road. For another character's saved professions
--- (Logic/AltLevelUp.lua).
function RoadPlan.LineFor(profession)
    if type(profession) ~= "table" then return nil end
    local line = Classic(profession.skillLineID)
    if RoadPlan.RANKS[line] then return line end
    return LineByName(profession)
end

--- The recipes another character could level `line` with: only the ones
--- it knows (`knows[recipeID]`) and the starters, each { record, known }.
--- No learning places, so nothing to buy (Logic/AltLevelUp.lua).
function RoadPlan:KnownCandidates(line, knows)
    local list = {}
    local book = ns.RecipeBook
    if not (book and type(knows) == "table") then return list end
    local all = book:GetAll()
    local memo, remade = {}, {}
    for _, record in pairs(all) do
        if record.forever and record.name and LineOf(record, memo) == line then
            remade[record.name:lower()] = true
        end
    end
    for _, record in pairs(all) do
        if LineOf(record, memo) == line and record.yellow and record.grey
            and record.reagents and #record.reagents > 0
            and (knows[record.recipeID] or record.starter)
            and not RoadPlan.OnCooldown(record.recipeID, record)
            and not (not record.forever and record.name and remade[record.name:lower()]) then
            list[#list + 1] = { record = record, known = true }
        end
    end
    table.sort(list, function(a, b) return a.record.recipeID < b.record.recipeID end)
    return list
end

--- What the road says when it stops short of its stop (the owner said
--- build it, 2026-12-01), naming the way past: a specialty when the road
--- left a specialty's recipes off and the character has none, else a
--- recipe from a drop or a quest. nil when the road goes all the way.
function RoadPlan.StuckText(plan)
    if not (plan and plan.stuck) or plan.fishing then return nil end
    if plan.stop and plan.stuck >= plan.stop then return nil end
    local learn, line = ns.LearnNext, plan.line
    if line and (RoadPlan.specialtyOff[line] or 0) > 0 and learn and learn.HasAnySpecialty
        and not learn.HasAnySpecialty(line) then
        return L.Format("The road stops at %d. Learn a specialty to get more recipes.", plan.stuck)
    end
    return L.Format("The road stops at %d. Past here, recipes drop from mobs or come from quests. Find one to go on.",
        plan.stuck)
end

--- The line under the road's header while the character has no specialty
--- yet and the road left a specialty's recipes off; nil otherwise.
function RoadPlan.SpecialtyNote(line)
    local learn = ns.LearnNext
    if not (learn and learn.HasAnySpecialty) or (RoadPlan.specialtyOff[line] or 0) == 0 then return nil end
    if learn.HasAnySpecialty(line) then return nil end
    return L["Recipes for a specialty stay off until you learn one."]
end

--------------------------------------------------------------------------------
-- Skipped recipes (a player asked, the owner said build it, 2026-11-12):
-- right-click a step and Skip This Recipe, and the road picks the next one.
-- Only the road reads them; the queue and the other tabs are untouched.
--
-- Per character since 2026-11-26 (the owner said build it, from a mockup:
-- a Skip button on each step, "Skipped: X. Bring Back" under the road):
-- kept in `roadSkippedBy[GUID][recipeID] = name` (never rename it). A GUID
-- the client won't read means nothing is written. Skips from before, kept
-- account wide in `roadSkipped` (recipeID -> name, never rename it), stay
-- readable and still count for every character until brought back.
--------------------------------------------------------------------------------

RoadPlan.skipVersion = 0

local function Me()
    local key = ns.Config and ns.Config.GetCharacterKey and ns.Config:GetCharacterKey()
    if type(key) == "string" and key:find("^Player%-") then return key end
    return nil
end

local function Mine(create)
    local me = ns.db and Me()
    if not me then return nil end
    local by = ns.db.roadSkippedBy
    if not by then
        if not create then return nil end
        by = {}
        ns.db.roadSkippedBy = by
    end
    local mine = by[me]
    if not mine and create then
        mine = {}
        by[me] = mine
    end
    return mine
end

local function Old()
    return ns.db and ns.db.roadSkipped
end

function RoadPlan:IsSkipped(recipeID)
    if recipeID == nil then return false end
    local mine, old = Mine(false), Old()
    return (mine and mine[recipeID] ~= nil) or (old and old[recipeID] ~= nil) or false
end

--- The name kept for a skipped recipe, or nil.
function RoadPlan:SkippedName(recipeID)
    local mine, old = Mine(false), Old()
    return (mine and mine[recipeID]) or (old and old[recipeID]) or nil
end

--- Leave a recipe off this character's road. The road is worked out again.
-- @return true when it was skipped
function RoadPlan:Skip(recipeID, name)
    if type(recipeID) ~= "number" then return false end
    local mine = Mine(true)
    if not mine then return false end
    local record = ns.RecipeBook and ns.RecipeBook.Get and ns.RecipeBook:Get(recipeID)
    mine[recipeID] = name or (record and record.name) or ("recipe " .. recipeID)
    RoadPlan.skipVersion = RoadPlan.skipVersion + 1
    return true
end

--- The recipes skipped on one profession, by its Classic line.
function RoadPlan:SkippedOn(line)
    local list, seen = {}, {}
    local book = ns.RecipeBook
    local memo = {}
    for _, skipped in ipairs({ Mine(false) or {}, Old() or {} }) do
        for recipeID in pairs(skipped) do
            local record = not seen[recipeID] and book and book.Get and book:Get(recipeID)
            if record and LineOf(record, memo) == line then
                list[#list + 1] = recipeID
                seen[recipeID] = true
            end
        end
    end
    table.sort(list)
    return list
end

--- Bring Back one recipe to this character's road.
-- @return true when it came back
function RoadPlan:BringBack(recipeID)
    local mine, old = Mine(false), Old()
    local back = false
    if mine and mine[recipeID] ~= nil then mine[recipeID], back = nil, true end
    if old and old[recipeID] ~= nil then old[recipeID], back = nil, true end
    if back then RoadPlan.skipVersion = RoadPlan.skipVersion + 1 end
    return back
end

--- Bring Back: every skipped recipe of one profession comes back.
-- @return how many came back
function RoadPlan:ShowAllOn(line)
    local count = 0
    for _, recipeID in ipairs(self:SkippedOn(line)) do
        if self:BringBack(recipeID) then count = count + 1 end
    end
    return count
end

--- How the road picks its recipes: "lowest" (what the materials cost),
--- "real" (less what one craft sells back for), "fewest" (the fewest
--- materials a point) or "noah" (materials that need no auction house).
RoadPlan.PICK_BY = { lowest = true, real = true, fewest = true, noah = true }
function RoadPlan.PickBy()
    local ok, value = pcall(function() return ns.Config and ns.Config:Get("roadPickBy") end)
    return (ok and RoadPlan.PICK_BY[value]) and value or "lowest"
end

--- Stop At (the owner said build it, 2026-11-26, from a mockup): where the
--- road ends, 150, 225 or 300. Kept account wide in `roadStopAt` (never
--- rename it); 300, the whole road, unless picked.
RoadPlan.STOPS = { 150, 225, 300 }

--- One more stop on three professions (2026-12-26): the skill a craft with
--- a cooldown needs, by Classic skill line. The skill is the recipe's own
--- (RecipeBook:GetSkill), or `skill` for the Salt Shaker, an item whose
--- tooltip asks for Leatherworking 250. `setting` is the profession's own
--- pick, account wide and off to start (never rename one).
RoadPlan.COOLDOWN_STOPS = {
    [197] = { recipeID = 18560, setting = "roadStopTailoring",
        tip = L["Stop at the skill Mooncloth needs."] },
    [171] = { recipeID = 17187, setting = "roadStopAlchemy",
        tip = L["Stop at the skill Arcanite needs."] },
    [165] = { skill = 250, setting = "roadStopLeatherworking",
        tip = L["Stop at the skill the Salt Shaker needs."] },
}

--- A profession's cooldown stop: its skill and its COOLDOWN_STOPS row, or
--- nil. Its button sits between 225 and 300, so any other skill gets none.
function RoadPlan.CooldownStop(line)
    local row = RoadPlan.COOLDOWN_STOPS[line]
    if not row then return nil end
    local skill = row.skill
    if not skill and ns.RecipeBook and ns.RecipeBook.GetSkill then
        local ok, value = pcall(ns.RecipeBook.GetSkill, ns.RecipeBook, row.recipeID)
        skill = ok and tonumber(value) or nil
    end
    if not (skill and skill > 225 and skill < RoadPlan.TARGET) then return nil end
    return skill, row
end

--- The stop picked for a profession: its cooldown stop while that is
--- picked, else the account's 150, 225 or 300.
-- @param line  the Classic skill line, or nil for the account's pick
function RoadPlan.StopAt(line)
    local skill, row = RoadPlan.CooldownStop(line)
    if skill then
        local read, picked = pcall(function() return ns.Config and ns.Config:Get(row.setting) end)
        if read and picked == true then return skill end
    end
    local ok, value = pcall(function() return ns.Config and ns.Config:Get("roadStopAt") end)
    value = ok and tonumber(value) or nil
    for _, stop in ipairs(RoadPlan.STOPS) do
        if value == stop then return stop end
    end
    return RoadPlan.TARGET
end

--- Save a stop picked on a profession's road. The cooldown stop is that
--- profession's alone; 150, 225 and 300 are for every road, and take the
--- profession's own pick off.
function RoadPlan.SetStop(line, value)
    if not ns.Config then return end
    local skill, row = RoadPlan.CooldownStop(line)
    local cooldown = skill ~= nil and value == skill
    if row then ns.Config:Set(row.setting, cooldown) end
    if not cooldown then ns.Config:Set("roadStopAt", value) end
end

--- The stop the road walks to from a skill: a stop at or below the skill
--- is passed, so the road goes on to the next one.
function RoadPlan.StopFor(skill, stop)
    stop = stop or RoadPlan.TARGET
    if (skill or 0) < stop then return stop end
    for _, next in ipairs(RoadPlan.STOPS) do
        if next > (skill or 0) then return next end
    end
    return RoadPlan.TARGET
end

-- What a point costs with a recipe at a skill, with its learning price
-- spread over the points it can still give.
-- spare: what the character still owns, read by Spare(itemID), when owned
-- materials are free; nil when they are charged.
-- pick: PickBy's choice. Fewest Materials ranks by the materials a point,
-- the gold only breaking a tie; No Auction House leaves out a recipe with
-- a material only the auction house has, then ranks by cost.
local function PointCost(candidate, skill, learned, pick, spare)
    local chance = RoadPlan.Chance(candidate.record, skill)
    if chance <= 0 or not candidate.price then return nil end
    if pick == "noah" and not candidate.price.offAuction then return nil end
    if pick == "fewest" then
        local materials = candidate.price.materials or 0
        return (materials + candidate.price.cost * RoadPlan.FEWEST_TIE) / chance
    end
    local real = pick == "real"
    local craft = candidate.price.cost
    if spare then
        craft = 0
        for _, reagent in ipairs(candidate.price.reagents or {}) do
            local quantity = reagent.quantity or 1
            local mine = math.min(quantity, math.max(0, spare(reagent.itemID)))
            craft = craft + reagent.unit * ((quantity - mine) + mine * RoadPlan.OWNED_SHARE)
        end
    end
    if real then
        -- Never below a share of the materials: a craft that sells for more
        -- than it costs would otherwise have a cost below 0, which looks
        -- cheaper a point the lower its chance falls, and the road stayed
        -- on it all the way to grey (144 yellow crafts for 20 points).
        craft = math.max(craft - (candidate.price.back or 0), craft * RoadPlan.REAL_FLOOR)
    end
    local cost = craft / chance
    if not candidate.known and not learned[candidate.record.recipeID] then
        local left = math.max(1, candidate.record.grey - skill)
        cost = cost + ((candidate.place and candidate.place.price) or 0) / left
    end
    return cost
end

-- A green craft wins over the cheapest orange or yellow one only when a
-- point costs at most this share as much with it, its chance counted, and
-- saves at least GREEN_SAVE copper a point: more crafts to save a few
-- silver isn't worth it (Cooking's road took twice the crafts for 2g).
-- Fewest Materials keeps green for last.
RoadPlan.GREEN_EDGE = 0.5
RoadPlan.GREEN_SAVE = 10000

-- The cheapest recipe a point at a skill. A green craft only now and then
-- gives a point, so one is taken only when no orange or yellow craft is
-- there (a player's report, 2026-11-18: they keep green for the last point
-- or two), or when a point costs far less with it, chance and all (the
-- owner said build it, 2026-12-01: Leatherworking at 295 took 8 Heavy
-- Scorpid Helms, about 228g, over about 13 Runic Leather Headbands, 45g).
local function Best(candidates, skill, learned, pick, spare)
    local best, bestCost, green, greenCost
    for _, candidate in ipairs(candidates) do
        local cost = PointCost(candidate, skill, learned, pick, spare)
        if cost then
            if RoadPlan.Band(candidate.record, skill) == "easy" then
                if not greenCost or cost < greenCost then green, greenCost = candidate, cost end
            elseif not bestCost or cost < bestCost then
                best, bestCost = candidate, cost
            end
        end
    end
    local greenWins = best and greenCost and pick ~= "fewest" and greenCost <= bestCost * RoadPlan.GREEN_EDGE
        and bestCost - greenCost >= RoadPlan.GREEN_SAVE
    if best and not greenWins then return best, bestCost end
    return green, greenCost
end

--- The road, worked out from priced candidates.
--
-- @param opts.line        the Classic skill line
-- @param opts.skill       the character's skill now
-- @param opts.max         the cap the character has trained to
-- @param opts.level       the character's level
-- @param opts.candidates  Candidates' list, each with `price` (Price's)
-- @param opts.owned       { [itemID] = { bags, bank, alts } }, or nil to read them
-- @param opts.pickBy      "lowest" (the default) or "real"
-- @param opts.valueOwned  false: what is owned is free when picking; nil reads
--                         Charge for Own Materials
-- @return { steps, current, total, saved, back, stuck, skill, max, pickBy }
function RoadPlan:Plan(opts)
    if opts.line == RoadPlan.FISHING then return RoadPlan.FishPlan(opts) end
    local line, now = opts.line, opts.skill or 0
    local ranks = RoadPlan.RANKS[line] or {}
    local candidates = opts.candidates or {}
    local pick = RoadPlan.PICK_BY[opts.pickBy] and opts.pickBy or "lowest"
    local real = pick == "real"
    -- Stop At: the road ends there (a stop already passed goes on to the next).
    local target = RoadPlan.StopFor(now, opts.stop)
    local learned = {}
    -- Recipes the road learns on one of its steps: each later step of one
    -- is still to learn too (`learnFirst`), so Queue Step buys its
    -- materials rather than asking the queue for a recipe not known yet.
    local toLearn = {}
    local steps = {}
    local stuck

    -- What the character owns: bags, bank, and what the other characters
    -- it can mail hold. Read once an item.
    local held = {}
    local function Held(itemID)
        local have = held[itemID]
        if have then return have end
        local given = opts.owned and opts.owned[itemID]
        if given then
            have = { given[1] or 0, given[2] or 0, given[3] or 0 }
        else
            local inv = ns.Inventory
            local okBags, bags = pcall(inv.GetBagCount, inv, itemID)
            local okBank, bank = pcall(inv.GetBankCount, inv, itemID)
            have = { okBags and tonumber(bags) or 0, okBank and tonumber(bank) or 0,
                RoadPlan.AltsHold(itemID) or 0 }
        end
        held[itemID] = have
        return have
    end

    -- Charge for Own Materials off (a player's report, 2026-11-19): what
    -- the character owns is free when picking, used up as the road goes,
    -- so it cures the hides in the bags before buying a belt's leather.
    local valueOwned = opts.valueOwned
    if valueOwned == nil then
        local ok, value = pcall(function() return ns.Config and ns.Config:Get("valueOwnedMaterials") end)
        valueOwned = not (ok and value == false)
    end
    local spareLeft = {}
    local function Spare(itemID)
        local left = spareLeft[itemID]
        if left == nil then
            local have = Held(itemID)
            left = have[1] + have[2] + have[3]
            spareLeft[itemID] = left
        end
        return left
    end
    local spare = not valueOwned and Spare or nil
    local function UseUp(candidate, crafts)
        if not spare then return end
        for _, reagent in ipairs(candidate.price and candidate.price.reagents or {}) do
            spareLeft[reagent.itemID] = Spare(reagent.itemID) - (reagent.quantity or 1) * crafts
        end
    end

    -- The cap a rank set raises it to, the first rank still to train.
    local function NextRank(cap)
        for _, rank in ipairs(ranks) do
            if rank[4] > cap then return rank end
        end
    end

    -- One stretch of the road: from skill `from` up to `to`, starting at
    -- cap `cap`. done: the stretch already walked.
    local function Walk(from, to, cap, done)
        local p = from
        while p < to do
            local rank = NextRank(cap)
            -- A rank the road to the stop doesn't need (Expert on the way
            -- to 150) is left for later.
            if rank and not done and cap >= to then rank = nil end
            if rank and p >= rank[1] and (not done or rank[4] <= (opts.max or 0)) then
                steps[#steps + 1] = {
                    kind = "trainer", rank = rank, at = rank[1], cap = rank[4],
                    level = rank[2], cost = rank[3], how = rank.how, from = p, to = p, done = done,
                    locked = not done and (opts.level or 0) < rank[2] or nil,
                }
                cap = rank[4]
            else
                local limit = math.min(to, cap)
                if rank and p < rank[1] then limit = math.min(limit, rank[1]) end
                if p >= limit then
                    if not done then stuck = p end
                    break
                end

                local sp = not done and spare or nil
                local candidate = Best(candidates, p, learned, pick, sp)
                if not candidate then
                    if not done then stuck = p end
                    break
                end
                local record = candidate.record
                local yellow, green, grey = RoadPlan.Edges(record)
                local tier = RoadPlan.Band(record, p)
                local orange = tier == "optimal"
                local bandEnd = orange and yellow or (tier == "medium" and green) or grey
                limit = math.min(limit, bandEnd)

                local q, crafts = p, 0
                repeat
                    local these = 1 / RoadPlan.Chance(record, q)
                    crafts = crafts + these
                    if sp then UseUp(candidate, these) end
                    q = q + 1
                    local other, otherCost = Best(candidates, q, learned, pick, sp)
                    local mine = PointCost(candidate, q, learned, pick, sp)
                    local switch = other and other ~= candidate and otherCost and mine
                        and otherCost < mine * RoadPlan.SWITCH
                until q >= limit or switch

                local step = {
                    kind = "craft", record = record, recipeID = record.recipeID, name = record.name,
                    outputItemID = record.outputItemID, from = p, to = q,
                    crafts = math.max(1, math.ceil(crafts - 1e-9)),
                    orange = orange, tier = tier, done = done, price = candidate.price,
                    sells = candidate.price and candidate.price.sells,
                }
                if toLearn[record.recipeID] then step.learnFirst = true end
                if not candidate.known and not learned[record.recipeID] then
                    step.learn = candidate.place
                    toLearn[record.recipeID] = true
                    -- A quest the character is too low to take yet.
                    local need = candidate.place and candidate.place.kind == "quest" and candidate.place.level
                    if need and not done and (opts.level or 0) < need then
                        step.locked, step.level = true, need
                    end
                end
                learned[record.recipeID] = true
                steps[#steps + 1] = step
                p = q
            end
        end
        return cap
    end

    -- The road already walked, from the first point and the first cap.
    local startCap = math.min(75, opts.max or 75)
    if now > 1 then Walk(1, now, startCap, true) end
    learned, toLearn = {}, {}
    for _, candidate in ipairs(candidates) do
        if candidate.known then learned[candidate.record.recipeID] = true end
    end
    Walk(now, target, math.max(opts.max or 75, startCap), false)

    -- What the character owns comes off once, step by step: bags, bank,
    -- then what the other characters it can mail hold.
    local pool = {}
    local function Owned(itemID)
        local have = pool[itemID]
        if have then return have end
        local read = Held(itemID)
        have = { bags = read[1], bank = read[2], alts = read[3] }
        pool[itemID] = have
        return have
    end

    local total, saved, back, current, crafts = 0, 0, 0, nil, 0
    for index, step in ipairs(steps) do
        if not step.done then
            current = current or index
            if step.kind == "craft" then
                crafts = crafts + step.crafts
                step.needs = {}
                local cost = (step.learn and step.learn.price) or 0
                for _, reagent in ipairs(step.price and step.price.reagents or {}) do
                    local need = reagent.quantity * step.crafts
                    local have = Owned(reagent.itemID)
                    local fromBags = math.min(need, have.bags)
                    have.bags = have.bags - fromBags
                    local fromBank = math.min(need - fromBags, have.bank)
                    have.bank = have.bank - fromBank
                    local fromAlts = math.min(need - fromBags - fromBank, have.alts or 0)
                    have.alts = (have.alts or 0) - fromAlts
                    local buy = need - fromBags - fromBank - fromAlts
                    step.needs[#step.needs + 1] = {
                        itemID = reagent.itemID, count = need, bags = fromBags, bank = fromBank,
                        alts = fromAlts, buy = buy, unit = reagent.unit,
                    }
                    cost = cost + buy * reagent.unit
                    saved = saved + (fromBags + fromBank + fromAlts) * reagent.unit
                end
                step.cost = cost
                back = back + ((step.price and step.price.back) or 0) * step.crafts
            end
            total = total + (step.cost or 0)
        end
    end

    -- One recipe can come back further up the road (craft 6, train, craft
    -- 7 more). Queueing a step asks for everything the road wants of that
    -- recipe up to it, so two steps add up to 13 rather than the second
    -- setting the queue to 7 (a player's report, 2026-11-14).
    local upTo, needsUpTo = {}, {}
    for _, step in ipairs(steps) do
        if not step.done and step.kind == "craft" and step.recipeID then
            local id = step.recipeID
            upTo[id] = (upTo[id] or 0) + step.crafts
            step.queueCrafts = upTo[id]
            local sums = needsUpTo[id] or {}
            needsUpTo[id] = sums
            step.queueNeeds = {}
            for _, need in ipairs(step.needs or {}) do
                sums[need.itemID] = (sums[need.itemID] or 0) + need.count
                step.queueNeeds[#step.queueNeeds + 1] = { itemID = need.itemID, count = sums[need.itemID] }
            end
        end
    end

    return {
        steps = steps, current = current, total = total, saved = saved, back = back, stuck = stuck,
        skill = now, max = opts.max, line = line, pickBy = pick, stop = target, crafts = crafts,
    }
end

--- How many of an item the character playing's other characters hold:
--- bags, bank and (unless turned off) mail, as last saved, only those it
--- can mail (same realm and side, not another account's), each character
--- once under all of its records. A viewer asked (2026-10-28): an alt
--- farms for the main, and the road counts what it gathered.
function RoadPlan.AltsHold(itemID)
    local records = ns.db and ns.db.characters
    local me = ns.Config and ns.Config:GetCharacterKey()
    if type(records) ~= "table" or not me then return 0 end
    local chars, queue = ns.Characters, ns.Queue
    local withMail = not (ns.Config.Get and ns.Config:Get("countMailAsStock") == false)
    local counted, total = {}, 0
    for key, record in pairs(records) do
        local ok, skip = pcall(function()
            if type(record) ~= "table" or record.linkedFrom ~= nil then return true end
            if key == me or (chars and chars.IsPlaying and chars:IsPlaying(key)) then return true end
            if queue and queue.CanMail and not queue:CanMail(me, key) then return true end
            for _, other in ipairs(counted) do
                if chars and chars.Same and chars:Same(key, other) then return true end
            end
            return false
        end)
        if ok and not skip then
            counted[#counted + 1] = key
            local held = ((type(record.inventory) == "table" and record.inventory[itemID]) or 0)
                + ((type(record.bank) == "table" and record.bank[itemID]) or 0)
            if withMail then held = held + ((type(record.mail) == "table" and record.mail[itemID]) or 0) end
            total = total + (tonumber(held) or 0)
        end
    end
    return total
end

--- The steps as the list shows them: the ones left first, in order, then
--- the ones done, in order (the owner asked 2026-10-20). The plan's own
--- order stays as it is, for "Step N of M", the meter and Queue All.
function RoadPlan.Shown(steps)
    local open, done = {}, {}
    for _, step in ipairs(steps or {}) do
        if step.done then done[#done + 1] = step else open[#open + 1] = step end
    end
    for _, step in ipairs(done) do open[#open + 1] = step end
    return open
end

--- The list's rows: Shown's. The whole road's shopping row went (the
--- owner, 2026-11-19): each step lists what it needs and has Queue Step.
function RoadPlan.Listed(plan)
    return RoadPlan.Shown(plan and plan.steps)
end

--------------------------------------------------------------------------------
-- The character's professions, and the plan kept by key
--------------------------------------------------------------------------------

--- The crafting professions the character playing has, each { name (the
--- client's), line (Classic), skill, max }, the ones picked on the Welcome
--- card first (Logic/Welcome.lua), then by name.
-- Cooking and First Aid from the Professions book, for a client whose
-- trade skill lines leave the secondary professions out.
local function FromBook()
    local found = {}
    local getAll, getInfo = rawget(_G, "GetProfessions"), rawget(_G, "GetProfessionInfo")
    if type(getAll) ~= "function" or type(getInfo) ~= "function" then return found end
    local ok, indexes = pcall(function() return { getAll() } end)
    if not ok then return found end
    for i = 1, 6 do
        local index = indexes[i]
        if type(index) == "number" then
            local read, entry = pcall(function()
                local name, _, rank, maxRank, _, _, skillLine = getInfo(index)
                if type(name) ~= "string" or name == "" then return nil end
                return {
                    name = name .. "",
                    skillLineID = type(skillLine) == "number" and skillLine + 0 or nil,
                    skillLevel = type(rank) == "number" and rank + 0 or 0,
                    maxSkillLevel = type(maxRank) == "number" and maxRank + 0 or 0,
                }
            end)
            if read and entry and entry.maxSkillLevel > 0 then found[#found + 1] = entry end
        end
    end
    return found
end

function RoadPlan:Professions()
    local list, seen = {}, {}
    local recipes = ns.Recipes
    local ok, learned = pcall(function() return recipes and recipes:GetLearnedProfessions() end)
    local all = {}
    for _, profession in ipairs(ok and type(learned) == "table" and learned or {}) do all[#all + 1] = profession end
    for _, profession in ipairs(FromBook()) do all[#all + 1] = profession end
    for _, profession in ipairs(all) do
        local line = Classic(profession.skillLineID)
        if not RoadPlan.RANKS[line] then line = LineByName(profession) end
        if not line and RoadPlan.IsFishingName(profession.name) then line = RoadPlan.FISHING end
        if line and RoadPlan.RANKS[line] and not seen[line] then
            seen[line] = true
            list[#list + 1] = {
                name = profession.name, line = line,
                skill = profession.skillLevel or 0, max = profession.maxSkillLevel or 0,
            }
        end
    end
    local order = {}
    for index, line in ipairs(ns.Welcome and ns.Welcome:Picks() or {}) do order[line] = index end
    table.sort(list, function(a, b)
        local x, y = order[a.line] or 99, order[b.line] or 99
        if x ~= y then return x < y end
        return a.name < b.name
    end)
    return list
end

function RoadPlan.Level()
    local fn = rawget(_G, "UnitLevel")
    if type(fn) ~= "function" then return 0 end
    local ok, level = pcall(function()
        local v = fn("player")
        if type(v) == "number" then return v + 0 end
    end)
    return ok and level or 0
end

local function Key(profession, level)
    local db = ns.db and ns.db.characters
    local me = ns.Config and ns.Config:GetCharacterKey()
    local record = db and me and db[me]
    return table.concat({
        profession.line, profession.skill, profession.max, level,
        tostring(record and record.recipesCachedAt or 0),
        tostring(ns.Inventory and ns.Inventory.changes or 0),
        tostring(ns.Prices and ns.Prices.scanCount or 0),
        tostring(ns.Queue and ns.Queue.version or 0),
        RoadPlan.PickBy(),
        tostring(RoadPlan.StopAt(profession.line)),
        tostring(Me and Me() or ""),
        tostring(RoadPlan.skipVersion),
        tostring(ns.TrainerRecipes and ns.TrainerRecipes.version or 0),
        tostring(RoadPlan.standingVersion),
        tostring(ns.Cooldowns and ns.Cooldowns.seenVersion or 0),
        tostring(ns.LearnNext and ns.LearnNext.specialtyVersion or 0),
        tostring(ns.Config and ns.Config:Get("valueOwnedMaterials") ~= false),
        -- Farmer's fishing pace moves with every cast it counts.
        profession.line == RoadPlan.FISHING and tostring(RoadPlan.FarmerPaceVersion()) or "",
    }, "|")
end

local kept = {}      -- [line] = { key, plan }
local job            -- the plan being worked out

--- The plan for a profession, kept until its key moves. Worked out a few
--- recipes a frame where the game runs timers; onReady is called when one
--- that was not ready is done.
-- @return the plan, or nil while it is being worked out
function RoadPlan:Get(profession, onReady)
    if not profession then return nil end
    local level = RoadPlan.Level()
    local key = Key(profession, level)
    local have = kept[profession.line]
    if have and have.key == key then return have.plan end
    if job and job.key == key then
        job.onReady = onReady or job.onReady
        return have and have.plan or nil
    end

    local candidates = self:Candidates(profession.line)
    local function Finish()
        local plan = self:Plan({
            line = profession.line, skill = profession.skill, max = profession.max,
            level = level, candidates = candidates, pickBy = RoadPlan.PickBy(),
            stop = RoadPlan.StopAt(profession.line),
        })
        plan.professionName = profession.name
        kept[profession.line] = { key = key, plan = plan }
        return plan
    end

    local after = rawget(_G, "C_Timer") and C_Timer.After
    if type(after) ~= "function" then
        for _, candidate in ipairs(candidates) do candidate.price = RoadPlan.Price(candidate.record) end
        return Finish()
    end

    local this = { key = key, onReady = onReady, index = 0 }
    job = this
    local function Slice()
        if job ~= this then return end
        for _ = 1, RoadPlan.BUDGET do
            this.index = this.index + 1
            local candidate = candidates[this.index]
            if not candidate then
                job = nil
                local plan = Finish()
                if this.onReady then pcall(this.onReady, plan) end
                return
            end
            candidate.price = RoadPlan.Price(candidate.record)
        end
        after(0, Slice)
    end
    after(0, Slice)
    return have and have.plan or nil
end

--- Forget every kept plan (a test, or a price the player changed).
function RoadPlan:Forget()
    for line in pairs(kept) do kept[line] = nil end
    job = nil
end

--------------------------------------------------------------------------------
-- What the buttons do
--------------------------------------------------------------------------------

--- A step whose recipe is still to learn: the step that learns it, or a
--- later step of the same recipe (a player's report, 2026-12-03).
function RoadPlan.StillToLearn(step)
    return type(step) == "table" and (step.learn ~= nil or step.learnFirst == true)
end

--- Queue Step: the step's crafts in the queue, or for a recipe still to
--- learn, its materials on the list to buy (as Learn next's Queue materials).
-- Only the step clicked (the owner, 2026-11-18): it once put the vendor
-- materials of every later step on the list too, which read as the whole
-- road queued. Queue All is the one button for the whole road.
-- With the plan, lines that older Queue Step left for this road
-- (`forRoad`) come off, so its list holds only what was asked for.
-- @return true when something went on
function RoadPlan:QueueStep(step, plan)
    local queue = ns.Queue
    if not (step and step.kind == "craft" and queue) then return false end
    if plan and queue.SetRoadBuys then
        pcall(queue.SetRoadBuys, queue, plan.line, {}, plan.professionName)
    end
    if not RoadPlan.StillToLearn(step) and queue.Ensure then
        local ok, done = pcall(queue.Ensure, queue, step.recipeID, step.queueCrafts or step.crafts)
        if ok and done and queue.MarkRoadStep then
            pcall(queue.MarkRoadStep, queue, step.recipeID, plan and plan.line)
        end
        return ok and done and true or false
    end
    if not queue.EnsureBuy then return false end
    local forRecipe = { recipeID = step.recipeID, name = step.name, crafts = step.queueCrafts or step.crafts }
    local any = false
    for _, need in ipairs(step.queueNeeds or step.needs or {}) do
        if need.count > 0 then
            local ok, done = pcall(queue.EnsureBuy, queue, need.itemID, need.count, nil, forRecipe)
            if ok and done then any = true end
        end
    end
    return any
end

--- Queue All: every step still to do.
-- @return how many steps went on
function RoadPlan:QueueAll(plan)
    local count = 0
    for _, step in ipairs(plan and plan.steps or {}) do
        if not step.done and step.kind == "craft" and self:QueueStep(step) then count = count + 1 end
    end
    -- Every step is queued now, so the queue counts all their vials, and
    -- no line for this road is left from before.
    local queue = ns.Queue
    if plan and queue and queue.SetRoadBuys then
        pcall(queue.SetRoadBuys, queue, plan.line, {}, plan.professionName)
    end
    return count
end

local function Side()
    local ok, faction = pcall(function()
        local fn = rawget(_G, "UnitFactionGroup")
        local value = fn and fn("player")
        if type(value) == "string" then return value .. "" end
    end)
    if not ok then return nil end
    if faction == "Alliance" then return "A" end
    if faction == "Horde" then return "H" end
    return nil
end

local function QuestDone(questID)
    local ok, done = pcall(function()
        local log = rawget(_G, "C_QuestLog")
        local fn = log and log.IsQuestFlaggedCompleted or rawget(_G, "IsQuestFlaggedCompleted")
        return fn and fn(questID) == true
    end)
    return ok and done or false
end

--- A quest's title as the game gives it, else the data's English one.
local function QuestTitle(questID, fallback)
    local ok, title = pcall(function()
        local log = rawget(_G, "C_QuestLog")
        local value = log and log.GetTitleForQuestID and log.GetTitleForQuestID(questID)
        if type(value) == "string" and value ~= "" then return value .. "" end
    end)
    return ok and title or fallback
end

local function Spot(kind, name, zone, x, y)
    local place = { kind = kind, name = name, zone = zone, x = x, y = y }
    local pins = ns.VendorPins
    if pins and pins.SeenAt then
        local ok, seen = pcall(pins.SeenAt, pins, name, zone)
        if ok and type(seen) == "table" and seen.x and seen.y then
            place.x, place.y, place.mapID = seen.x, seen.y, seen.mapID
        end
    end
    return place
end

--- For a rank learned from a book or quests: what to do now, for the
--- character's side. { kind = "book", place, item, title } or { kind =
--- "quest", place, quest, title, last (true on the chain's last quest),
--- teacher (the last quest's place) }, or nil.
function RoadPlan.HowNow(how)
    if not how then return nil end
    local side = Side()
    if not side then return nil end
    if how.kind == "book" then
        local seller = how.sellers and how.sellers[side]
        if not seller then return nil end
        return { kind = "book", item = how.item, title = how.title,
            place = Spot("vendor", seller[1], seller[2], seller[3], seller[4]) }
    end
    local chain = how.chain and how.chain[side]
    if not chain or #chain == 0 then return nil end
    local index = #chain
    for i, quest in ipairs(chain) do
        if not QuestDone(quest[1]) then index = i break end
    end
    local quest, final = chain[index], chain[#chain]
    return {
        kind = "quest", quest = quest[1], title = QuestTitle(quest[1], quest[2]), last = index == #chain,
        place = Spot("quest", quest[3], quest[4], quest[5], quest[6]),
        teacher = Spot("quest", final[3], final[4], final[5], final[6]),
    }
end

--- Where a step's Show the Way goes: the trainer for a trainer step, the
--- trainer or vendor that teaches a recipe still to learn.
function RoadPlan:PlaceFor(step, line)
    if not step then return nil end
    -- A zone to fish: only your own best spot there, never a made up one.
    if step.kind == "fish" then return step.best and step.best.place or nil end
    if step.kind == "trainer" and step.how then
        local now = RoadPlan.HowNow(step.how)
        return now and now.place
    end
    if step.kind == "trainer" then
        return ns.LearnNext and ns.LearnNext.TrainerFor and ns.LearnNext:TrainerFor(line, step.cap)
    end
    return step.learn
end

--- Show the Way: the map pin and a line in chat, as Learn Next does.
function RoadPlan:ShowTheWay(step, line, professionName)
    local place = self:PlaceFor(step, line)
    if not (place and ns.LearnNext) then return false end
    local name = step.kind == "trainer" and professionName or step.name
    if step.kind == "fish" then name = place.name end
    if step.how then name = place.name end
    return ns.LearnNext:ShowTheWay({ place = place, record = step.record, name = name or "" })
end

--------------------------------------------------------------------------------
-- Fishing (the owner said build it, 2026-11-08, from a mockup)
--
-- Nothing is crafted, so a step between the ranks is a zone to fish in,
-- "Fish in ZONE", from one skill to the next. A catch below 75 gives a
-- point; past it a point takes (skill - 50) / 25 catches, Classic's rule.
-- Where Farmer is loaded, its own count of your casts gives your pace and
-- the spot you fished most in that zone, read only and in a pcall;
-- without it a catch is FISH_SECONDS. Fish get away in a zone until your
-- skill (lure included) reaches its level, so a step whose zone is above
-- you names a lure: the smallest in your bags that covers the gap, else
-- the best one a vendor sells that your skill can use. A lure lasts
-- LURE_MINUTES. No Queue Step, Queue All or Pick By: nothing is made.
--------------------------------------------------------------------------------

RoadPlan.FISHING = 356
RoadPlan.FISH_SECONDS = 18
RoadPlan.LURE_MINUTES = 10
-- From a zone's level plus this, no fish gets away there without a lure.
RoadPlan.FISH_COVER = 95

-- The two zones near home to fish first, by race, else by side.
RoadPlan.FISH_HOMES = {
    Human = { "Elwynn Forest", "Westfall" },
    Dwarf = { "Dun Morogh", "Loch Modan" },
    Gnome = { "Dun Morogh", "Loch Modan" },
    NightElf = { "Teldrassil", "Darkshore" },
    Orc = { "Durotar", "The Barrens" },
    Troll = { "Durotar", "The Barrens" },
    Tauren = { "Mulgore", "The Barrens" },
    Scourge = { "Tirisfal Glades", "Silverpine Forest" },
    A = { "Elwynn Forest", "Westfall" },
    H = { "Durotar", "The Barrens" },
}
-- The far zones, in order: Stranglethorn Vale to 150, Dustwallow Marsh by
-- Nat Pagle to 225, then Tanaris (or Feralas, where you've fished it more)
-- to 300, where every guide fishes (the owner said build it, 2026-12-01).
RoadPlan.FISH_FAR = { "Stranglethorn Vale", "Dustwallow Marsh", "Tanaris" }
RoadPlan.FISH_LAST_OR = "Feralas"

-- The skill each zone's fish need before none get away (Classic's).
RoadPlan.FISH_LEVELS = {
    ["Elwynn Forest"] = -70, ["Dun Morogh"] = -70, ["Teldrassil"] = -70,
    ["Durotar"] = -70, ["Mulgore"] = -70, ["Tirisfal Glades"] = -70,
    ["Westfall"] = -20, ["Loch Modan"] = -20, ["Darkshore"] = -20,
    ["The Barrens"] = -20, ["Silverpine Forest"] = -20,
    ["Stranglethorn Vale"] = 130, ["Dustwallow Marsh"] = 130,
    ["Tanaris"] = 205, ["Feralas"] = 205,
}

-- Lures, best first: { item, bonus, skill to use it, vendor sells it }.
-- Each is in the Forever client's game tables; vendors of both sides sell
-- the three marked (ForeverVendorSpots).
RoadPlan.LURES = {
    { 6533, 100, 100 },
    { 6532, 75, 100, true },
    { 7307, 75, 100 },
    { 6530, 50, 50, true },
    { 6811, 50, 50 },
    { 6529, 25, 0, true },
}

--- Is this the client's name for Fishing? (A client that gives no skill
--- line for it in the Professions book.)
function RoadPlan.IsFishingName(name)
    if type(name) ~= "string" or name == "" then return false end
    if name == "Fishing" then return true end
    local ok, spell = pcall(function()
        local api = rawget(_G, "C_Spell")
        local value = api and api.GetSpellName and api.GetSpellName(7620)
        if not value then
            local fn = rawget(_G, "GetSpellInfo")
            value = fn and fn(7620)
        end
        if type(value) == "string" and value ~= "" then return value .. "" end
    end)
    return ok and spell == name or false
end

--- Catches from one skill to another.
function RoadPlan.FishCatches(from, to)
    local catches = 0
    for skill = from, to - 1 do
        catches = catches + (skill < 75 and 1 or (skill - 50) / 25)
    end
    return math.max(0, math.ceil(catches - 1e-9))
end

local function Farmer()
    local farmer = rawget(_G, "BlackthornesFarmer")
    local fishing = type(farmer) == "table" and rawget(farmer, "Fishing")
    if type(fishing) == "table" and type(fishing.Spots) == "function"
        and type(fishing.SecondsPerCast) == "function" then
        return fishing
    end
end

function RoadPlan.FarmerPaceVersion()
    local fishing = Farmer()
    return fishing and tonumber(rawget(fishing, "paceVersion")) or 0
end

--- Your pace and best spot from Farmer: { seconds (a cast, or nil), best =
--- { name, place } or nil }, or nil without Farmer. A zone's own spots give
--- its pace, else every spot you fished.
function RoadPlan.FarmerFishing(zone)
    local fishing = Farmer()
    if not fishing then return nil end
    local function Pace(spots)
        local seconds, casts = 0, 0
        for _, summary in ipairs(spots or {}) do
            local ok, each = pcall(fishing.SecondsPerCast, fishing, summary.key)
            local count = tonumber(summary.casts) or 0
            if ok and type(each) == "number" and each > 0 and count > 0 then
                seconds, casts = seconds + each * count, casts + count
            end
        end
        if casts > 0 then return seconds / casts end
    end
    local ok, here = pcall(fishing.Spots, fishing, zone)
    here = ok and type(here) == "table" and here or {}
    local seconds = Pace(here)
    if not seconds then
        local okAll, all = pcall(fishing.Spots, fishing, nil)
        seconds = okAll and type(all) == "table" and Pace(all) or nil
    end
    local best
    for _, summary in ipairs(here) do
        local spot = type(summary.spot) == "table" and summary.spot or {}
        local name = type(spot.location) == "string" and spot.location ~= "" and spot.location
            or type(spot.school) == "string" and spot.school ~= "" and spot.school or nil
        local coords = type(spot.coords) == "table" and spot.coords
        if name then
            best = { name = name }
            if coords and tonumber(coords[1]) and tonumber(coords[2]) then
                best.place = { kind = "spot", name = name, zone = zone,
                    x = tonumber(coords[1]), y = tonumber(coords[2]) }
            end
            break
        end
    end
    return { seconds = seconds, best = best }
end

local function Race()
    local ok, token = pcall(function()
        local fn = rawget(_G, "UnitRace")
        local _, value = fn and fn("player")
        if type(value) == "string" then return value .. "" end
    end)
    return ok and token or nil
end

local function LurePrice(item)
    local vendor = ns.Vendor
    if vendor and vendor.GetUnitPrice then
        local ok, price = pcall(vendor.GetUnitPrice, vendor, item)
        if ok and type(price) == "number" and price > 0 then return price end
    end
    local prices = ns.VENDOR_PRICES
    return prices and tonumber(prices[item]) or nil
end

local function BagCount(item, owned)
    if owned then
        local given = owned[item]
        return given and (given[1] or 0) or 0
    end
    local inv = ns.Inventory
    local ok, bags = pcall(function() return inv:GetBagCount(item) end)
    return ok and tonumber(bags) or 0
end

--- The lure for a gap at a skill: { item, bonus, have, price }.
function RoadPlan.PickLure(gap, skill, owned)
    local mine
    for i = #RoadPlan.LURES, 1, -1 do
        local lure = RoadPlan.LURES[i]
        if lure[2] >= gap and lure[3] <= skill then
            local have = BagCount(lure[1], owned)
            if have > 0 then mine = { item = lure[1], bonus = lure[2], have = have } break end
        end
    end
    if not mine then
        for _, lure in ipairs(RoadPlan.LURES) do
            if lure[4] and lure[3] <= skill then
                mine = { item = lure[1], bonus = lure[2], have = BagCount(lure[1], owned) }
                break
            end
        end
    end
    if not mine then return nil end
    for _, lure in ipairs(RoadPlan.LURES) do
        if lure[1] == mine.item and lure[4] then mine.price = LurePrice(lure[1]) end
    end
    return mine
end

--- The road for Fishing; the same shape as Plan's, with `fishing` and
--- `hours` added.
function RoadPlan.FishPlan(opts)
    local ranks = RoadPlan.RANKS[RoadPlan.FISHING]
    local now, max, level = opts.skill or 0, opts.max or 0, opts.level or 0
    local side = opts.side or Side()
    local homes = RoadPlan.FISH_HOMES[opts.race or Race() or ""] or RoadPlan.FISH_HOMES[side or "A"]
        or RoadPlan.FISH_HOMES.A
    local far = RoadPlan.FISH_FAR
    local farmer = opts.farmer
    local function Read(zone)
        local read = farmer
        if read == nil then read = RoadPlan.FarmerFishing(zone) or false end
        return read
    end
    -- The last stretch: Feralas instead of Tanaris when your own casts say
    -- you fish there and not in Tanaris.
    local last = far[3]
    if farmer == nil then
        local there, other = Read(far[3]), Read(RoadPlan.FISH_LAST_OR)
        if other and other.seconds and not (there and there.seconds) then last = RoadPlan.FISH_LAST_OR end
    end
    -- { zone, from, to, the rank it follows }
    local stretches = {
        { homes[1], 1, 75, 1 }, { homes[2], 75, 125, 2 }, { far[1], 125, 150, 3 },
        { far[2], 150, 225, 3 }, { last, 225, 300, 4 },
    }
    local steps = {}

    for index, rank in ipairs(ranks) do
        local done = max >= rank[4]
        steps[#steps + 1] = {
            kind = "trainer", rank = rank, at = rank[1], cap = rank[4], level = rank[2],
            cost = rank[3], how = rank.how, from = rank[1], to = rank[1], done = done or nil,
            locked = not done and level < rank[2] or nil,
        }
        for _, span in ipairs(stretches) do
            if span[4] == index then
                local zone = span[1]
                local fish = { kind = "fish", zone = zone, from = span[2], to = span[3], reach = RoadPlan.FISH_LEVELS[zone] }
                if now >= span[3] then
                    fish.done = true
                else
                    fish.from = math.max(span[2], now)
                    local read = Read(zone)
                    fish.catches = RoadPlan.FishCatches(fish.from, fish.to)
                    fish.paced = read and read.seconds and true or nil
                    fish.each = read and read.seconds or RoadPlan.FISH_SECONDS
                    fish.seconds = fish.catches * fish.each
                    fish.best = read and read.best or nil
                end
                steps[#steps + 1] = fish
            end
        end
    end

    local total, seconds, current = 0, 0, nil
    for index, step in ipairs(steps) do
        if not step.done then
            current = current or index
            if step.kind == "fish" then
                seconds = seconds + step.seconds
                local reach = step.reach
                if reach and step.from < reach + RoadPlan.FISH_COVER then
                    if step.from >= reach then
                        step.lure = { cover = true }
                    else
                        local lure = RoadPlan.PickLure(reach - step.from, step.from, opts.owned)
                        if lure then
                            local short = RoadPlan.FishCatches(step.from, math.min(reach, step.to)) * step.each
                            lure.need = math.max(1, math.ceil(short / 60 / RoadPlan.LURE_MINUTES - 1e-9))
                            lure.cost = lure.price and math.max(0, lure.need - lure.have) * lure.price or 0
                            total = total + lure.cost
                            step.lure = lure
                        end
                    end
                    if step.lure then step.lure.reach = reach end
                end
            else
                total = total + (step.cost or 0)
            end
        end
    end

    if current then steps[current].current = true end
    return {
        steps = steps, current = current, total = total, saved = 0, back = 0,
        skill = now, max = max, line = RoadPlan.FISHING, pickBy = "lowest",
        fishing = true, seconds = seconds,
    }
end

--- The footer's time: about N hours of fishing, at least 1.
function RoadPlan.FishHours(plan)
    return math.max(1, math.floor((plan and plan.seconds or 0) / 3600 + 0.5))
end

--- The words on a Fishing step: { title, chip, range, lines, tip }.
function RoadPlan.FishTexts(step, professionName, level, current)
    local texts = { lines = {} }
    if step.kind == "fish" then
        texts.title = L.Format("Fish in %s", ns.Spots and ns.Spots.Show and ns.Spots.Show(step.zone) or step.zone)
        texts.range = L.Format("%d to %d", step.from, step.to)
        if step.done then return texts end
        if current then texts.chip = L["Now"] end
        local count = current and L.Format("About %d more catches.", step.catches)
            or L.Format("About %d catches.", step.catches)
        if step.paced then
            count = count .. " " .. L.Format("At your pace, about %d minutes.",
                math.max(1, math.floor(step.seconds / 60 + 0.5)))
        end
        texts.lines[1] = count
        if step.best then texts.lines[2] = L.Format("Best spot you've fished here: %s.", step.best.name) end
        local lure = step.lure
        if lure then
            local tip = { L.Format("Fish get away here until you reach %d.", lure.reach) }
            if lure.cover then
                tip[2] = L["Your skill and lure cover it."]
            else
                tip[2] = L.Format("Put on a %s (+%d) first.", RoadPlan.ItemName(lure.item), lure.bonus)
                if lure.have > 0 then tip[3] = L.Format("You have %d.", lure.have) end
            end
            texts.tip = table.concat(tip, " ")
        end
        return texts
    end

    local index = 1
    for i, rank in ipairs(RoadPlan.RANKS[RoadPlan.FISHING]) do
        if rank == step.rank then index = i end
    end
    texts.range = tostring(step.at)
    if index == 1 then
        texts.title = L.Format("Train Apprentice %s", professionName)
    elseif index == 2 then
        texts.title = L.Format("Train Journeyman %s", professionName)
    elseif index == 3 then
        texts.title = L.Format("Buy %s", RoadPlan.ItemName(step.how.item, step.how.title))
    else
        local chain = step.how.chain[Side() or "A"] or step.how.chain.A
        texts.title = L.Format("Do the quest %s", QuestTitle(chain[1][1], chain[1][2]))
    end
    if index == 4 and not step.done then texts.chip = L.Format("Level %d", step.level)
    elseif step.locked then texts.chip = L.Format("Level %d", step.level) end
    if step.done then return texts end

    if index <= 2 then
        local place = not step.locked and RoadPlan:PlaceFor(step, RoadPlan.FISHING)
        if place and place.zone then
            texts.lines[1] = L.Format("%s trainer in %s", professionName, ns.LearnNext.ZoneName(place))
        end
    elseif index == 3 then
        local seller = step.how.sellers[Side() or "A"] or step.how.sellers.A
        texts.lines[1] = L.Format("%s sells it in %s. Read it to learn Expert %s.",
            seller[1], seller[5] or seller[2], professionName)
    else
        local now = RoadPlan.HowNow(step.how)
        local giver = now and now.place or {}
        local chain = step.how.chain[Side() or "A"] or step.how.chain.A
        texts.lines[1] = L.Format("Start with %s in %s. Catch the four rare fish he asks for. Then he teaches you Artisan %s.",
            giver.name or chain[1][3], giver.zone or chain[1][4], professionName)
    end
    if step.locked then texts.lines[#texts.lines + 1] = L.Format("You're level %d.", level or 0) end
    return texts
end

--------------------------------------------------------------------------------
-- The words on a step
--------------------------------------------------------------------------------

local function ItemName(itemID, fallback)
    local Util = ns.Util
    local label = Util and Util.GetItemLabel and itemID and Util.GetItemLabel(itemID)
    if type(label) == "string" and Util.Uncolored then label = Util.Uncolored(label) end
    -- "item 1234" is GetItemLabel's stand-in while the item has not loaded.
    if type(label) == "string" and label ~= "" and label ~= L.Format("item %d", itemID) then return label end
    return fallback or (itemID and L.Format("item %d", itemID)) or ""
end
RoadPlan.ItemName = ItemName

--- One material's line: "Needs 78 Copper Bar. You have 51, buy 27."
function RoadPlan.NeedText(need)
    local parts = { L.Format("Needs %d %s.", need.count, ItemName(need.itemID)) }
    if need.bags > 0 then
        if need.buy > 0 then
            parts[#parts + 1] = L.Format("You have %d, buy %d.", need.bags, need.buy)
        else
            parts[#parts + 1] = L.Format("You have %d.", need.bags)
        end
    end
    if need.bank > 0 then parts[#parts + 1] = L.Format("Your banker has %d.", need.bank) end
    if (need.alts or 0) > 0 then parts[#parts + 1] = L.Format("Your other characters have %d.", need.alts) end
    if need.bags == 0 and need.buy > 0 then parts[#parts + 1] = L.Format("Buy %d.", need.buy) end
    return table.concat(parts, " ")
end

local TRAIN = {
    function(profession) return L.Format("Train Journeyman %s", profession) end,
    function(profession) return L.Format("Train Expert %s", profession) end,
    function(profession) return L.Format("Train Artisan %s", profession) end,
}

-- A rank learned from a book or a quest, not at a trainer.
local LEARN = {
    function(profession) return L.Format("Train Journeyman %s", profession) end,
    function(profession) return L.Format("Learn Expert %s", profession) end,
    function(profession) return L.Format("Learn Artisan %s", profession) end,
}

--- Does what the character and its other characters hold cover every
--- material of a step still to make? Then the rest they gather can go
--- elsewhere.
function RoadPlan.Covered(step)
    if step.done or step.kind ~= "craft" or not step.needs or #step.needs == 0 then return false end
    for _, need in ipairs(step.needs) do
        if (need.buy or 0) > 0 then return false end
    end
    return true
end

--- What a step says: { title, chip, range, lines = { ... } }.
-- @param professionName  the profession's name as the client gives it
-- @param level           the character's level
function RoadPlan.Texts(step, professionName, level, line)
    if line == RoadPlan.FISHING then
        return RoadPlan.FishTexts(step, professionName, level, step.current)
    end
    local texts = { lines = {} }
    if step.kind == "trainer" then
        local index = 1
        for i, rank in ipairs(RoadPlan.RANKS[line] or {}) do
            if rank == step.rank then index = i end
        end
        texts.title = (TRAIN[index] or TRAIN[1])(professionName)
        if step.how then
            texts.title = (LEARN[index] or LEARN[1])(professionName)
        end
        if step.locked then
            texts.chip = L.Format("level %d", step.level)
            texts.range = L.Format("at %d", step.at)
            texts.lines[1] = L.Format("You're level %d.", level or 0)
        else
            texts.range = L.Format("at %d, raises your cap to %d", step.at, step.cap)
        end
        local now = step.how and not step.done and RoadPlan.HowNow(step.how)
        if now and now.kind == "book" then
            local place = now.place
            texts.lines = { L.Format("Buy %s from %s in %s.", ItemName(now.item, now.title), place.name, place.zone) }
        elseif now and now.last then
            local lines = { L.Format("Do the quest %s for %s in %s. Then they teach you.",
                now.title, now.place.name, now.place.zone) }
            if step.locked then lines[2] = L.Format("You're level %d.", level or 0) end
            texts.lines = lines
        elseif now then
            local lines = {
                L.Format("Start with the quest %s from %s in %s.", now.title, now.place.name, now.place.zone),
                L.Format("It leads to %s in %s, who teaches you.", now.teacher.name, now.teacher.zone),
            }
            if step.locked then lines[3] = L.Format("You're level %d.", level or 0) end
            texts.lines = lines
        elseif not step.locked and not step.how then
            local place = not step.done and RoadPlan:PlaceFor(step, line)
            if place and place.zone then
                -- A trainer inside a dungeon is named by the dungeon, though
                -- the pin goes on its door (LearnNext.INSIDE_TRAINERS).
                local where = ns.LearnNext.ZoneName and ns.LearnNext.ZoneName(place) or place.inside or place.zone
                texts.lines[1] = L.Format("%s trainer in %s", professionName, where)
            end
        end
        return texts
    end

    texts.title = L.Format("Make %d %s", step.crafts, ItemName(step.outputItemID, step.name))
    texts.range = L.Format("%d to %d", step.from, step.to)
    if step.done then return texts end
    texts.chip = (step.orange and L["every craft"]) or (step.tier == "easy" and L["some crafts"]) or L["most crafts"]
    for _, need in ipairs(step.needs or {}) do texts.lines[#texts.lines + 1] = RoadPlan.NeedText(need) end
    if RoadPlan.Covered(step) then texts.lines[#texts.lines + 1] = L["You have enough for this step."] end
    if step.learn then
        if step.learn.kind == "trainer" then
            -- Where the trainer stands, as the row's Show the Way aims (the
            -- owner, 2026-10-23: a lone "Trainer" said nothing).
            local zone = ns.LearnNext.ZoneName(step.learn)
            texts.lines[#texts.lines + 1] = zone
                and L.Format("Learn it from the %s trainer in %s.", professionName, zone)
                or L.Format("Learn it from the %s trainer.", professionName)
        elseif step.learn.kind == "quest" then
            -- A recipe a quest teaches: the quest to start with, the one
            -- that gives the recipe, and what its giver asks for.
            local learn = step.learn
            local how = learn.how
            local chain = how and (how.chain[Side() or "A"] or how.chain.A)
            local final = chain and chain[#chain]
            if not learn.last then
                texts.lines[#texts.lines + 1] = L.Format("Start with the quest %s from %s in %s.",
                    learn.title, learn.name, learn.zone)
            end
            if final then
                texts.lines[#texts.lines + 1] = L.Format("You don't know this recipe yet. Do the quest %s for %s in %s to get it.",
                    QuestTitle(final[1], final[2]), final[3], final[4])
            end
            if learn.hand then
                texts.lines[#texts.lines + 1] = L.Format("They ask for %d %s.",
                    learn.hand[2], ItemName(learn.hand[1]))
            end
            if step.locked then
                texts.chip = L.Format("level %d", step.level)
                texts.lines[#texts.lines + 1] = L.Format("You're level %d.", level or 0)
            end
        else
            local zone = step.learn.zone
            texts.lines[#texts.lines + 1] = zone
                and L.Format("You don't know this recipe yet. Buy it from a vendor in %s.", zone)
                or L["You don't know this recipe yet. Buy it from a vendor."]
        end
    end
    if step.sells and step.sells > 0 and ns.Util and ns.Util.FormatMoney then
        texts.lines[#texts.lines + 1] = L.Format("Sells for about %s each, so it pays some back.",
            ns.Util.FormatMoney(step.sells, { short = true }))
    end
    return texts
end
