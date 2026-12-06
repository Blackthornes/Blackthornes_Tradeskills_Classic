-- Shared prices that change nothing redo nothing (2026-12-01).
--
-- Guild, realm and second-account prices come in a message at a time, all
-- day. Each message counted as "prices changed" (Prices.changes), so at the
-- auction house the Sell list was built again, up to once a second, for
-- prices that moved nothing the player sees: your own fresh scan outranks
-- them. Reports of heavy CPU use led here.
--
-- What must hold:
--   1. A shared price for an item you scanned yourself, fresh, counts no
--      change.
--   2. A shared price that fills a gap counts one, and says which item
--      (Prices:TouchedSince), so a list can redo that row alone.
--   3. The same price heard again counts nothing.
--   4. The guild's prices follow the same rule. The other account's are
--      counted the same way (tools/test_linkprices.lua acts those out).
--   5. The price every list reads is the same as before the change.

local saved = {}
for _, name in ipairs({ "time", "GetTime", "UnitName", "C_ChatInfo", "C_Timer", "InCombatLockdown",
                        "IsInGuild", "SendAddonMessage", "ERR_CHAT_PLAYER_NOT_FOUND_S", "GetChannelName",
                        "JoinTemporaryChannel", "JoinChannelByName", "LeaveChannelByName",
                        "ChatFrame_AddMessageEventFilter", "UnitFactionGroup", "GetChannelList",
                        "EnumerateServerChannels", "IsInInstance" }) do
    saved[name] = _G[name]
end

local passed, failed = 0, 0
local function check(label, got, want)
    if got == want then
        passed = passed + 1
        print(("  ok    %-60s %s"):format(label, tostring(got)))
    else
        failed = failed + 1
        print(("  FAIL  %-60s got %s, want %s"):format(label, tostring(got), tostring(want)))
    end
end

local clock, uptime = 1790000000, 1000
time = function() return clock end
GetTime = function() return uptime end
C_Timer = {
    NewTicker = function() return { Cancel = function() end } end,
    After = function() end,
}
local fighting = false
InCombatLockdown = function() return fighting end
IsInGuild = function() return true end
ERR_CHAT_PLAYER_NOT_FOUND_S = "No player named '%s' is currently playing."
SendAddonMessage = nil
UnitFactionGroup = function() return "Alliance" end

--------------------------------------------------------------------------------
-- Clients and the channel
--------------------------------------------------------------------------------

local network = {}       -- messages on their way: { from, text, channel, target }
local current            -- the client whose code is running
local filters = 0

C_ChatInfo = {
    RegisterAddonMessagePrefix = function() return true end,
    SendAddonMessage = function(prefix, text, channel, target)
        assert(#text <= 255, "a message over 255 bytes went out")
        network[#network + 1] = { from = current.name, text = text, channel = channel, target = target }
        return 0
    end,
}
UnitName = function() return current.name end
GetChannelName = function(name)
    local id = current.channels[tostring(name):lower()]
    if id then return id, name end
    return 0, nil
end
JoinTemporaryChannel = function(name) current.channels[name:lower()] = 4 end
JoinChannelByName = JoinTemporaryChannel
LeaveChannelByName = function(name) current.channels[name:lower()] = nil end
ChatFrame_AddMessageEventFilter = function() filters = filters + 1 end

local function NewClient(name, realmKey)
    local ns = {}
    ns.VERSION = "1.0"
    ns.COLORS = setmetatable({}, { __index = function() return "ffffffff" end })
    ns.Util = {
        Comma = function(n) return tostring(n) end,
        FormatAgeAgo = function() return "just now" end,
    }
    ns.NewModule = function(module) local m = {}; ns[module] = m; return m end
    ns.RegisterCommand = function() end
    ns.RegisterEvent = function() end
    ns.Print, ns.PrintRaw, ns.Debug, ns.Warn = function() end, function() end, function() end, function() end

    local settings = { linkNames = "", guildPrices = false, realmPrices = true }
    local priceTable = {}
    ns.db = { characters = {}, postedAuctions = {}, priceHistory = {} }
    ns.Config = {
        Get = function(_, key) return settings[key] end,
        Set = function(_, key, value) settings[key] = value end,
        GetRealmKey = function() return realmKey end,
        GetCharacterKey = function() return "Player-1-" .. name end,
        GetPriceTable = function() return priceTable end,
        ReadSurname = function() return nil end,
    }
    ns.Recipes = { ForgetCharacter = function() return true end }

    local client = { name = name, ns = ns, settings = settings, channels = {} }
    current = client
    for _, file in ipairs({ "Core/Serialize.lua", "Core/Comm.lua", "Data/Prices.lua",
                            "Data/PriceHistory.lua", "Logic/AccountLink.lua", "Logic/GuildPrices.lua",
                            "Logic/RealmPrices.lua" }) do
        assert(loadfile(lfs_cwd .. "/" .. file))("Blackthornes_TS", ns)
    end

    -- Classic still waits for three players; one is enough to test the change count.
    ns.RealmPrices.MIN_SENDERS = 1
    ns.Comm:OnEnable()
    ns.AccountLink:OnEnable()
    ns.GuildPrices:OnEnable()
    ns.RealmPrices:OnEnable()
    return client
end

local clients = {}
local sentToChannel = 0

--- Drip, send and deliver until everything has gone. A channel message
--- reaches everyone in the channel, the sender too, as the probe saw.
local function Run(rounds)
    for _ = 1, rounds or 600 do
        uptime = uptime + 3
        local busy = false
        for _, client in ipairs(clients) do
            current = client
            client.ns.RealmPrices:Drip()
            client.ns.Comm:Pump()
            if client.ns.Comm:Pending() > 0 or (client.ns.RealmPrices.outbox and #client.ns.RealmPrices.outbox > 0) then
                busy = true
            end
        end
        local batch = network
        network = {}
        for _, message in ipairs(batch) do
            if message.channel == "CHANNEL" then sentToChannel = sentToChannel + 1 end
            for _, client in ipairs(clients) do
                local shown
                for channelName, id in pairs(client.channels) do
                    if message.channel == "CHANNEL" and tostring(id) == message.target then shown = channelName end
                end
                if shown then
                    current = client
                    client.ns.Comm:CHAT_MSG_ADDON("CHAT_MSG_ADDON", "BTSshare", message.text, "CHANNEL",
                        message.from .. "-Realm", "4. " .. shown, 0, 4, shown)
                end
            end
        end
        if not busy and #batch == 0 then return end
    end
end

local function Scan(client, prices, at)
    current = client
    local table = client.ns.Prices:GetTable()
    for itemID, price in pairs(prices) do
        table[itemID] = { market = price, min = price - 10, rivalMin = price - 10, seen = at, scans = 1, history = {} }
    end
    client.ns.db.lastFullScanByRealm = { ["Forever-Alliance"] = at }
end

--------------------------------------------------------------------------------

local ana = NewClient("Ana", "Forever-Alliance")
local bob = NewClient("Bob", "Forever-Alliance")
clients = { ana, bob }
for _, client in ipairs(clients) do
    current = client
    client.ns.RealmPrices:Join()
end

local LINEN, SILK, WOOL = 2589, 4306, 2592

--------------------------------------------------------------------------------
print("\nthe realm's prices")
--------------------------------------------------------------------------------

-- Ana scanned a minute ago. Bob scanned Linen himself just now, and has
-- never seen Silk.
Scan(ana, { [LINEN] = 1200, [SILK] = 5000 }, clock - 60)
Scan(bob, { [LINEN] = 1000 }, clock - 30)

local function Changes() return bob.ns.Prices.changes or 0 end

current = bob
local before = Changes()
check("Bob's own Linen price", bob.ns.Prices:GetValue(LINEN), 1000)
check("Bob has no Silk price", bob.ns.Prices:GetValue(SILK), nil)

current = ana
check("Ana shares her scan", (ana.ns.RealmPrices:Share()), true)
Run()

current = bob
check("Bob took both prices", bob.ns.RealmPrices:Count(), 2)
check("Linen still reads Bob's own price", bob.ns.Prices:GetValue(LINEN), 1000)
check("Silk reads the realm's", bob.ns.Prices:GetValue(SILK), 5000)
check("one change counted, for Silk alone", Changes() - before, 1)
local touched = bob.ns.Prices:TouchedSince(before)
check("the change names Silk", touched and touched[SILK], true)
check("and not Linen", touched and touched[LINEN], nil)

-- The same prices again, from the same scan: nothing new to show.
before = Changes()
local head = "Z" .. bob.ns.Comm.ToBase36(clock - 60) .. ":"
local body = bob.ns.Comm.ToBase36(LINEN) .. "," .. bob.ns.Comm.ToBase36(1200) .. "," .. bob.ns.Comm.ToBase36(1190) .. ";"
    .. bob.ns.Comm.ToBase36(SILK) .. "," .. bob.ns.Comm.ToBase36(5000) .. "," .. bob.ns.Comm.ToBase36(4990) .. ";"
local channel = next(bob.channels)
for _ = 1, 5 do
    bob.ns.Comm:CHAT_MSG_ADDON("CHAT_MSG_ADDON", "BTSshare", head .. body, "CHANNEL", "Ana-Realm",
        "4. " .. channel, 0, 4, channel)
end
check("heard five more times: no change counted", Changes() - before, 0)

-- A stream of prices for items Bob scanned himself: none counts.
local own, text = {}, {}
for itemID = 30001, 30020 do
    own[itemID] = 700
    text[#text + 1] = bob.ns.Comm.ToBase36(itemID) .. "," .. bob.ns.Comm.ToBase36(900) .. ";"
end
Scan(bob, own, clock - 30)
before = Changes()
bob.ns.Comm:CHAT_MSG_ADDON("CHAT_MSG_ADDON", "BTSshare", head .. table.concat(text), "CHANNEL", "Ana-Realm",
    "4. " .. channel, 0, 4, channel)
check("the twenty prices were kept", bob.ns.RealmPrices:Count(), 22)
check("twenty prices for items scanned here: no change counted", Changes() - before, 0)
check("and Bob's own price stands", bob.ns.Prices:GetValue(30001), 700)

--------------------------------------------------------------------------------
print("\nthe guild's prices")
--------------------------------------------------------------------------------

bob.settings.guildPrices = true
before = Changes()
local guildHead = bob.ns.Comm.ToBase36(clock - 60) .. ":"
bob.ns.GuildPrices:OnPrices("Ana-Realm", guildHead
    .. bob.ns.Comm.ToBase36(LINEN) .. "," .. bob.ns.Comm.ToBase36(1100) .. ";", "GUILD")
check("a guild price older than Bob's own scan: no change counted", Changes() - before, 0)
check("Linen still reads Bob's own price", bob.ns.Prices:GetValue(LINEN), 1000)

bob.ns.GuildPrices:OnPrices("Ana-Realm", guildHead
    .. bob.ns.Comm.ToBase36(WOOL) .. "," .. bob.ns.Comm.ToBase36(3000) .. ";", "GUILD")
check("a guild price that fills a gap", bob.ns.Prices:GetValue(WOOL), 3000)
check("counts one change", Changes() - before, 1)
touched = bob.ns.Prices:TouchedSince(before)
check("which names Wool", touched and touched[WOOL], true)

for name, value in pairs(saved) do _G[name] = value end

print(("\n%d passed, %d failed"):format(passed, failed))
if failed > 0 then error(("%d shared price check(s) failed"):format(failed)) end
