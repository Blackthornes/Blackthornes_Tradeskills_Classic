-- Bought and Broken: each buy to disenchant with its price, matched to
-- what it gave (Logic/DisenchantLedger.lua, the owner said build it from a
-- mockup, 2026-11-30).
--
-- What must hold:
--   1. A buy after a Snipe, Buy One or tab search is written down with its
--      price, where it came from and who bought it; one with no search is
--      not, and the old count mark still works as before.
--   2. The gold leaving after the buy sets the real price (AHBuys).
--   3. A disenchant goes to the oldest open buy of that item, with what it
--      gave and what that was worth that day; a Salvager one is counted.
--   4. A mark that shrinks without a disenchant (sold, posted, worn)
--      closes the oldest open buys as left, kept out of the totals.
--   5. The totals: spent on what was broken, got at today's prices, after
--      the 5% cut, profit; still to break is apart. Show: and Bought With:
--      pick the buys.
--   6. A mark by hand is written down only with a recent buy price.
--   7. At most 2000 buys a realm, finished ones dropped first.
--   8. Nothing else saved is renamed or touched.

local GLOBALS = { "time", "GetMoney", "C_Timer" }
local saved = {}
for _, key in ipairs(GLOBALS) do saved[key] = _G[key] end

local clock = 1000000
time = function() return clock end
local money = 100000
GetMoney = function() return money end
C_Timer = { After = function() end }

local WAND, AXE, CAPE = 11288, 15268, 7443
local DUST, ESSENCE = 10940, 10938
local SELF = "Player-1-0001"

local function noop() end

local ns = {}
ns.NewModule = function(name) local m = {}; ns[name] = m; return m end
ns.RegisterCommand, ns.RegisterEvent = noop, noop
ns.Debug, ns.Warn, ns.Print = noop, noop, noop
ns.Util = {
    GetItemLabel = function(id) return "[item " .. id .. "]" end,
    HasFunction = function(name) return type(_G[name]) == "function" end,
    UnitPriceFromStack = function(_, price, n) return price / n end,
}
local settings = { auctionCut = 0.05 }
local realm = "Realm-Horde"
ns.Config = {
    GetCharacterKey = function() return SELF end,
    GetRealmKey = function() return realm end,
    Get = function(_, key) return settings[key] end,
}

local bags, bank = {}, {}
ns.Inventory = {
    GetBagCount = function(_, id) return bags[id] or 0 end,
    GetBankCount = function(_, id) return bank[id] or 0 end,
}

local prices = { [DUST] = 100, [ESSENCE] = 400 }
ns.Disenchant = {
    GetMaterialPrice = function(_, id) return prices[id] end,
    MaterialName = function(_, id) return id == DUST and "Strange Dust" or "Lesser Magic Essence" end,
}

local record = {}
ns.Recipes = { GetCharacterRecord = function() return record end }

ns.db = { characters = { [SELF] = { mail = {}, ahBuys = {} } } }

local passed, failed = 0, 0
local function check(name, got, want)
    if got == want then
        passed = passed + 1
    else
        failed = failed + 1
        print(("  FAIL %s: got %s, want %s"):format(name, tostring(got), tostring(want)))
    end
end

local cwd = lfs_cwd or "."
assert(loadfile(cwd .. "/Logic/DisenchantBuys.lua"))("Blackthornes_TS", ns)
assert(loadfile(cwd .. "/Logic/DisenchantLedger.lua"))("Blackthornes_TS", ns)
assert(loadfile(cwd .. "/Logic/BuyLog.lua"))("Blackthornes_TS", ns)
assert(loadfile(cwd .. "/Logic/AHBuys.lua"))("Blackthornes_TS", ns)
local Buys, Ledger, AHBuys, BuyLog = ns.DisenchantBuys, ns.DisenchantLedger, ns.AHBuys, ns.BuyLog

local function Buys_()
    return ns.db.deLedger and ns.db.deLedger[realm] and ns.db.deLedger[realm].buys or {}
end

-- 1. A buy with no search: nothing written down, nothing marked.
Buys:OnBought(WAND, 1, 500)
check("no search, no buy written", #Buys_(), 0)
check("and no view yet", Ledger:Has(), false)

-- A snipe for one wand at 4s 10c, through the auction house's own calls:
-- the buyout is placed, the client confirms before the gold leaves.
Buys:Intend(WAND, "snipe")
AHBuys:Await(WAND, 1, 77, 410)
AHBuys:Confirm(77)
check("a snipe is written down", #Buys_(), 1)
local first = Buys_()[1]
check("with the item", first and first.id, WAND)
check("the buyout as its price for now", first and first.paid, 410)
check("from Snipe", first and first.from, "snipe")
check("by the one playing", first and first.who, SELF)
check("the old mark still counts it", Buys:Count(WAND), 1)
check("the view shows", Ledger:Has(), true)

-- 2. The gold leaves: a bit more than the buyout said (it never does, but
-- the real figure wins).
money = money - 415
AHBuys:OnMoney()
check("the gold that left is the price", first.paid, 415)

-- Buy One for two more wands, then a tab search for a cape.
clock = clock + 60
Buys:Intend(WAND, "search")
Buys:Intend(WAND, "quick")
local second = Buys:OnBought(WAND, 2, 900)
check("Buy One is written down", second and second.from, "quick")
clock = clock + 60
Buys:Intend(CAPE)
Buys:OnBought(CAPE, 1, 300)
check("a tab search is written as a search", Buys_()[3].from, "search")
check("three buys", #Buys_(), 3)

-- 3. Disenchant a wand: the oldest buy takes it.
Buys:Used(WAND, 1, { [DUST] = 3, [ESSENCE] = 1 }, false)
check("the oldest buy is broken first", first.broke, 1)
check("the newer one waits", second.broke, 0)
check("what it gave", first.got[DUST], 3)
check("what that was worth that day", first.worth, 700)
check("the mark came down too", Buys:Count(WAND), 2)

-- The next one goes to Buy One's, at a Salvager.
Buys:Used(WAND, 1, { [DUST] = 4 }, true)
check("then the next buy", second.broke, 1)
check("a Salvager break is counted", second.salvager, 1)

-- 4. The last wand is sold: the mark settles to none held.
bags[WAND], bags[CAPE] = 0, 1
Buys:Settle()
check("the sold one is left", second.left, 1)
check("nothing is open", Ledger.Open(second), 0)

-- 5. Prices move: today's dust is worth more.
prices[DUST] = 200
local rows, totals = Ledger:Rows("all", "all")
check("two items", #rows, 2)
local wand
for _, row in ipairs(rows) do if row.id == WAND then wand = row end end
check("bought three wands", wand.bought, 3)
check("broke two", wand.broken, 2)
-- Spent: 415 for the first, half of 900 for the one broken of Buy One's.
check("spent counts only what was broken", wand.spent, 415 + 450)
-- Got at today's prices: 3 dust + 1 essence, then 4 dust.
check("got at today's prices", wand.got, 3 * 200 + 400 + 4 * 200)
check("after the cut", wand.afterCut, math.floor((3 * 200 + 400 + 4 * 200) * 0.95 + 0.5))
check("profit", wand.profit, wand.afterCut - wand.spent)
check("the Salvager dot", wand.salvager, true)
check("the cape is still to break", totals.stillCount, 1)
check("with what it cost", totals.stillSpent, 300)
check("and out of spent", totals.spent, 865)
check("total profit", totals.profit, totals.afterCut - totals.spent)

-- Bought With: Snipe shows only the snipe.
local snipeRows = Ledger:Rows("all", "snipe")
check("Snipe picks its own buy", #snipeRows, 1)
check("one wand", snipeRows[1].bought, 1)
-- Show: Today leaves out a buy from last week.
first.at = clock - 8 * 86400
local weekRows = Ledger:Rows("week", "snipe")
check("7 Days leaves out an older buy", #weekRows, 0)
local allRows = Ledger:Rows("all", "snipe")
check("All keeps it", #allRows, 1)

-- Unmarking by hand closes what is open.
Buys:Unmark(CAPE)
check("unmarked by hand, the cape is left", Buys_()[3].left, 1)

-- 6. Marked by hand: with a buy in the buy log, at its price each.
BuyLog:Note(AXE, 4, 2000, clock - 3600)
Buys:Mark(AXE, 2)
local hand = Buys_()[#Buys_()]
check("a hand mark with a recent buy is written", hand.id, AXE)
check("at that buy's price each", hand.paid, 1000)
check("from by hand", hand.from, "hand")
local count = #Buys_()
Buys:Mark(9999, 1)
check("a hand mark with no buy price is not", #Buys_(), count)

-- 7. The cap: finished buys go first.
local saveMax = Ledger.MAX
Ledger.MAX = 5
for _ = 1, 3 do Ledger:Bought(CAPE, 1, 100, "snipe") end
check("never more than the cap", #Buys_(), 5)
local open = 0
for _, buy in ipairs(Buys_()) do if Ledger.Open(buy) > 0 then open = open + 1 end end
check("the open ones are kept", open, 4)
Ledger.MAX = saveMax

-- 8. Nothing else saved was renamed or added beside it.
check("the old mark key is still there", type(ns.db.boughtToDisenchant), "table")
check("the buy log is its own", type(ns.db.buyLog), "table")
check("the ledger is per realm", type(ns.db.deLedger[realm]), "table")

-- Another realm sees none of it.
realm = "Other-Alliance"
check("another realm has no view", Ledger:Has(), false)
check("a disenchant there matches nothing", Ledger:Broke(WAND, { [DUST] = 1 }), nil)
realm = "Realm-Horde"

for _, key in ipairs(GLOBALS) do _G[key] = saved[key] end

print(("disenchantledger: %d passed, %d failed"):format(passed, failed))
if failed > 0 then error(("%d disenchant ledger checks failed"):format(failed)) end
