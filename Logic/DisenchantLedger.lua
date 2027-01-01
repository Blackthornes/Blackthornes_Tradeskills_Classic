-- Blackthornes Tradeskills -- Logic/DisenchantLedger.lua
-- Bought and Broken: what you paid for each item bought to disenchant, and
-- what it gave when you broke it (the owner said build it from a mockup,
-- 2026-11-30).
--
-- DisenchantBuys keeps only a count of what is marked. This keeps each buy
-- with its price, beside it, from the update on:
--
--   deLedger[realm] = { buys = { {
--       id, n, paid, at, who,   -- item, how many, copper paid, when, GUID
--       from,                   -- "snipe", "quick" (Buy One), "search", "hand"
--       broke, left,            -- how many were disenchanted, how many left
--                               -- some other way (sold, posted, worn)
--       got = { [materialID] = count },
--       worth,                  -- what got was worth on the day, in copper
--       salvager,               -- how many of the breaks were at a Salvager
--       brokeAt,                -- when the last one was broken
--   }, ... } }
--
-- Never rename `deLedger`; nothing here touches another saved key.
--
-- Copies of an item look the same, so a disenchant is matched to the oldest
-- buy of that item still open. A mark that shrinks without a disenchant
-- (DisenchantBuys:Settle or Unmark) closes the oldest open ones as left.

local _, ns = ...

local DisenchantLedger = ns.NewModule("DisenchantLedger")

--- At most this many buys a realm; the oldest finished ones go first.
DisenchantLedger.MAX = 2000

--- How far back a hand mark looks for what the item cost.
DisenchantLedger.HAND_LOOKBACK = 30 * 24 * 3600

--- Moves on every change, so a view knows to read again.
DisenchantLedger.version = 0

local DAY = 86400

local function Now() return time() end

local function CharacterKey()
    local ok, key = pcall(function() return ns.Config:GetCharacterKey() end)
    if ok and type(key) == "string" and key ~= "" then return key end
    return nil
end

local function Changed()
    DisenchantLedger.version = DisenchantLedger.version + 1
end

--- This realm's ledger, or nil before the save is read. `create` makes it.
function DisenchantLedger:Get(create)
    if not ns.db then return nil end
    local all = ns.db.deLedger
    if type(all) ~= "table" then
        if not create then return nil end
        all = {}
        ns.db.deLedger = all
    end
    local okRealm, realm = pcall(function() return ns.Config:GetRealmKey() end)
    if not okRealm or type(realm) ~= "string" then return nil end
    local log = all[realm]
    if type(log) ~= "table" then
        if not create then return nil end
        log = {}
        all[realm] = log
    end
    if type(log.buys) ~= "table" then log.buys = {} end
    return log
end

--- Has anything been bought to disenchant on this realm?
function DisenchantLedger:Has()
    local log = self:Get(false)
    return log ~= nil and #log.buys > 0
end

local function Open(buy)
    return (tonumber(buy.n) or 0) - (tonumber(buy.broke) or 0) - (tonumber(buy.left) or 0)
end
DisenchantLedger.Open = Open

local function Trim(buys)
    while #buys > DisenchantLedger.MAX do
        local drop = 1
        for index, buy in ipairs(buys) do
            if Open(buy) <= 0 then drop = index; break end
        end
        table.remove(buys, drop)
    end
end

--------------------------------------------------------------------------------
-- Writing
--------------------------------------------------------------------------------

--- Write down one buy. Returns its record, or nil.
function DisenchantLedger:Bought(itemID, quantity, paid, from, at)
    itemID, quantity, paid = tonumber(itemID), tonumber(quantity), tonumber(paid)
    if not itemID or not quantity or quantity <= 0 then return nil end
    if not paid or paid <= 0 then return nil end
    local log = self:Get(true)
    if not log then return nil end
    local buy = { id = itemID, n = quantity, paid = paid, at = at or Now(), who = CharacterKey(),
        from = from or "search", broke = 0, left = 0 }
    log.buys[#log.buys + 1] = buy
    Trim(log.buys)
    Changed()
    return buy
end

--- The newest auction house buy of an item in the last month, as copper
--- each, from the Sales tab's buy log. For a mark set by hand.
function DisenchantLedger:LastPaidEach(itemID, now)
    local buyLog = ns.BuyLog
    if not (buyLog and buyLog.Get) then return nil end
    local ok, log = pcall(buyLog.Get, buyLog)
    if not ok or type(log) ~= "table" or type(log.buys) ~= "table" then return nil end
    now = now or Now()
    for index = #log.buys, 1, -1 do
        local buy = log.buys[index]
        if type(buy) == "table" and buy.id == itemID and tonumber(buy.paid) and tonumber(buy.n)
            and buy.n > 0 and now - (tonumber(buy.at) or 0) <= self.HAND_LOOKBACK then
            return buy.paid / buy.n
        end
    end
    return nil
end

--- A mark set by hand: written down only when the buy log says what the
--- item cost lately.
function DisenchantLedger:MarkedByHand(itemID, quantity)
    itemID, quantity = tonumber(itemID), tonumber(quantity)
    if not itemID or not quantity or quantity <= 0 then return nil end
    local each = self:LastPaidEach(itemID)
    if not each then return nil end
    return self:Bought(itemID, quantity, math.floor(each * quantity + 0.5), "hand")
end

--- The gold that left told the real price after the buy was written down.
function DisenchantLedger:Repriced(buy, paid)
    paid = tonumber(paid)
    if type(buy) ~= "table" or not paid or paid <= 0 or buy.paid == paid then return end
    buy.paid = paid
    Changed()
end

--- What a disenchant's results are worth at today's prices, or nil.
function DisenchantLedger.Worth(results)
    if type(results) ~= "table" then return nil end
    local disenchant = ns.Disenchant
    local total, priced = 0, false
    for materialID, count in pairs(results) do
        local price = disenchant and disenchant.GetMaterialPrice and disenchant:GetMaterialPrice(materialID)
        if price and tonumber(count) then
            total = total + price * count
            priced = true
        end
    end
    return priced and math.floor(total + 0.5) or nil
end

--- One of an item was disenchanted: the oldest open buy of it takes the
--- results. Returns that buy, or nil when none was open.
function DisenchantLedger:Broke(itemID, results, atSalvager)
    itemID = tonumber(itemID)
    local log = itemID and self:Get(false)
    if not log then return nil end
    for _, buy in ipairs(log.buys) do
        if buy.id == itemID and Open(buy) > 0 then
            buy.broke = (tonumber(buy.broke) or 0) + 1
            buy.got = type(buy.got) == "table" and buy.got or {}
            for materialID, count in pairs(type(results) == "table" and results or {}) do
                if tonumber(count) then buy.got[materialID] = (buy.got[materialID] or 0) + count end
            end
            buy.worth = (tonumber(buy.worth) or 0) + (self.Worth(results) or 0)
            if atSalvager then buy.salvager = (tonumber(buy.salvager) or 0) + 1 end
            buy.brokeAt = Now()
            Changed()
            return buy
        end
    end
    return nil
end

--- The mark on an item came down to `keep` without a disenchant: close the
--- oldest open buys until no more than that are open.
function DisenchantLedger:Left(itemID, keep)
    itemID, keep = tonumber(itemID), math.max(0, tonumber(keep) or 0)
    local log = itemID and self:Get(false)
    if not log then return end
    local open = 0
    for _, buy in ipairs(log.buys) do
        if buy.id == itemID then open = open + math.max(0, Open(buy)) end
    end
    local extra = open - keep
    if extra <= 0 then return end
    for _, buy in ipairs(log.buys) do
        if extra <= 0 then break end
        if buy.id == itemID then
            local take = math.min(extra, math.max(0, Open(buy)))
            if take > 0 then
                buy.left = (tonumber(buy.left) or 0) + take
                extra = extra - take
            end
        end
    end
    Changed()
end

--------------------------------------------------------------------------------
-- Reading
--------------------------------------------------------------------------------

--- When a period starts: "today", "week", "month" or "all".
function DisenchantLedger.Since(period, now)
    now = now or Now()
    if period == "today" then
        local goldLog = ns.GoldLog
        if goldLog and goldLog.DayStart then return goldLog.DayStart(now) end
        return now - now % DAY
    elseif period == "week" then
        return now - 7 * DAY
    elseif period == "month" then
        return now - 30 * DAY
    end
    return 0
end

local function Cut()
    local cut = ns.Util and ns.Util.AuctionCut and ns.Util.AuctionCut()
    if type(cut) ~= "number" then cut = ns.Config and ns.Config.Get and ns.Config:Get("auctionCut") end
    return type(cut) == "number" and cut or 0.05
end
DisenchantLedger.Cut = Cut

--- What a buy's broken ones cost: its price shared over how many it was.
function DisenchantLedger.SpentOn(buy)
    local n = tonumber(buy.n) or 0
    if n <= 0 then return 0 end
    return math.floor((tonumber(buy.paid) or 0) * (tonumber(buy.broke) or 0) / n + 0.5)
end

--- What a buy's results are worth at today's prices.
function DisenchantLedger.GotNow(buy)
    return DisenchantLedger.Worth(buy.got) or 0
end

--- A buy's profit after the cut, at today's prices.
function DisenchantLedger.ProfitOf(buy)
    local got = DisenchantLedger.GotNow(buy)
    return math.floor(got * (1 - Cut()) + 0.5) - DisenchantLedger.SpentOn(buy)
end

--- Rows for the view, one an item, and the totals. `period` as for Since;
--- `from` is "all", "snipe" or "quick".
-- @return rows, totals
--   rows: { id, bought, broken, spent, got, profit, salvager, buys = {...} }
--   totals: { spent, got, afterCut, profit, stillCount, stillSpent }
function DisenchantLedger:Rows(period, from, now)
    local totals = { spent = 0, got = 0, afterCut = 0, profit = 0, stillCount = 0, stillSpent = 0 }
    local log = self:Get(false)
    if not log then return {}, totals end
    local since = self.Since(period, now)
    local cut = Cut()

    local byItem, rows = {}, {}
    for _, buy in ipairs(log.buys) do
        local fits = type(buy) == "table" and type(buy.id) == "number"
            and (tonumber(buy.at) or 0) >= since
            and (from == nil or from == "all" or buy.from == from)
        if fits then
            local row = byItem[buy.id]
            if not row then
                row = { id = buy.id, bought = 0, broken = 0, spent = 0, got = 0, salvager = false, buys = {} }
                byItem[buy.id] = row
                rows[#rows + 1] = row
            end
            local broke = tonumber(buy.broke) or 0
            row.bought = row.bought + (tonumber(buy.n) or 0)
            row.broken = row.broken + broke
            row.buys[#row.buys + 1] = buy
            if (tonumber(buy.salvager) or 0) > 0 then row.salvager = true end
            if broke > 0 then
                local spent, got = self.SpentOn(buy), self.GotNow(buy)
                row.spent = row.spent + spent
                row.got = row.got + got
            end
            local open = Open(buy)
            if open > 0 then
                local n = tonumber(buy.n) or 1
                totals.stillCount = totals.stillCount + open
                totals.stillSpent = totals.stillSpent + math.floor((tonumber(buy.paid) or 0) * open / n + 0.5)
            end
        end
    end

    for _, row in ipairs(rows) do
        row.afterCut = math.floor(row.got * (1 - cut) + 0.5)
        row.profit = row.afterCut - row.spent
        totals.spent = totals.spent + row.spent
        totals.got = totals.got + row.got
        totals.afterCut = totals.afterCut + row.afterCut
        -- Newest buy first in the side pane.
        table.sort(row.buys, function(a, b) return (a.at or 0) > (b.at or 0) end)
    end
    totals.profit = totals.afterCut - totals.spent
    return rows, totals
end
