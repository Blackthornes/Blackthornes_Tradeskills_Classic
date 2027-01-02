-- The Characters tab's Cooldowns page (UI/CooldownsView.lua), outside WoW:
-- it builds, lists every character's cooldowns ready first, and finds them
-- by search. Forever's own test walks the whole addon, which Era has no
-- rig for.

local GLOBALS = { "CreateFrame", "GameTooltip", "C_Item", "C_Timer", "time", "Enum" }
local saved = {}
for _, key in ipairs(GLOBALS) do saved[key] = _G[key] end

local function noop() end

--- Text as it shows on screen, without colour or link codes.
local function Plain(text)
    return (tostring(text or ""):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", ""):gsub("|H.-|h(.-)|h", "%1"))
end

local function Stub(fields)
    local frame = fields or {}
    frame.GetParent = frame.GetParent or function() return Stub() end
    return setmetatable(frame, { __index = function(self, key)
        if type(key) == "string" and key:match("^%u") then
            rawset(self, key, noop)
            return noop
        end
    end })
end

local SIZES = { tiny = 10, small = 11, normal = 12, large = 14 }

--- A label that measures its text: 0.6 of the font size a letter.
local function Label(size)
    return Stub({
        text = "", size = SIZES[size] or size or 12, wrap = false,
        SetText = function(self, value) self.text = tostring(value) end,
        GetText = function(self) return self.text end,
        SetFont = function(self, _, fontSize) self.size = fontSize end,
        SetWordWrap = function(self, on) self.wrap = on and true or false end,
        GetStringWidth = function(self) return #Plain(self.text) * self.size * 0.6 end,
    })
end

local frames = {}
local function Frame()
    local frame = Stub({
        shown = true, scripts = {},
        Show = function(self) self.shown = true end,
        Hide = function(self) self.shown = false end,
        SetShown = function(self, on) self.shown = on and true or false end,
        SetScript = function(self, name, fn) self.scripts[name] = fn end,
        CreateTexture = function() return Stub() end,
        CreateFontString = function() return Label() end,
    })
    frames[#frames + 1] = frame
    return frame
end

CreateFrame = function() return Frame() end
GameTooltip = Stub()
Enum = nil

local timers = {}
C_Timer = { After = function(_, fn) timers[#timers + 1] = fn end }

local now = 1790000000
time = function() return now end

-- Items: 1 Silk Cloth, 2 Wool Cloth, 3 a grey Broken Fang, 4 a recipe with a
-- long name, 5 a costly gem, 6 leather the client loads late. `loaded` is
-- what the client has cached.
local ITEMS = {
    [1] = { name = "Silk Cloth", quality = 1, sell = 38 },
    [2] = { name = "Wool Cloth", quality = 1, sell = 33 },
    [3] = { name = "Broken Fang", quality = 0, sell = 5 },
    [4] = { name = "Formula: Enchant Bracer - Superior Stamina", quality = 2, sell = 1000 },
    [5] = { name = "Star Ruby", quality = 2, sell = 10000 },
    [6] = { name = "Thick Leather", quality = 1, sell = 20 },
}
local loaded = { [1] = true, [2] = true, [4] = true, [5] = true }

C_Item = {
    GetItemInfo = function(itemID)
        local item = loaded[itemID] and ITEMS[itemID]
        if not item then return nil end
        local link = ("|cffffffff|Hitem:%d::::|h[%s]|h|r"):format(itemID, item.name)
        return item.name, link, item.quality, nil, nil, nil, nil, nil, nil, nil, item.sell
    end,
}

local ns = {}
ns.COLORS = setmetatable({}, { __index = function() return "ffffffff" end })
ns.NewModule = function(name) local m = {}; ns[name] = m; return m end
ns.RegisterCommand = noop
ns.Print, ns.PrintRaw, ns.Debug, ns.Warn = noop, noop, noop, noop

local handlers = {}
ns.RegisterEvent = function(_, event, fn) handlers[event] = fn; return true end

ns.Theme = {
    FitWhole = function(label, text) label:SetText(text); return 0, 13 end,
    SetRowLine = function(label, text) label:SetText(text) end,
    FONT = "font",
    sizes = SIZES,
    Unpack = function(key) return key end,
    CreateLabel = function(_, size) return Label(size) end,
    CreatePanel = function() return Frame() end,
    AccentStripe = noop,
    CreateItemIcon = function() return Stub() end,
    SetItemIcon = noop,
    CreateBar = function() return Stub({ Set = noop }) end,
    CreateHeading = function() return Label("tiny") end,
    SetRowName = function(label, text) label:SetText(text) end,
    SetItemNameColor = noop,
    SetSpellIcon = noop,
    TextWidth = function(_, text) return #tostring(text or "") * 6 end,
}

local list
ns.Widgets = {
    CreateSearchBox = function(_, _, onChange) return Stub({ onChange = onChange }) end,
    CreateDropdown = function(_, _, onSelect) return Stub({ onSelect = onSelect }) end,
    CreateCheckbox = function() return Stub() end,
    CreateScrollList = function(_, opts)
        list = Stub({ opts = opts, data = {}, visible = true })
        function list:SetData(data) self.data = data end
        function list:IsVisible() return self.visible end
        return list
    end,
    DressEmpty = noop,
    EmptyAction = function() return Stub() end,
    SortableHeadings = function() return { Sort = function(_, given) return given end, Sync = noop } end,
}


local READY, LATER = { ready = true, readyAt = now - 60 }, { ready = false, readyAt = now + 3600 }
ns.Cooldowns = {
    version = 1,
    LeftText = function(seconds) return tostring(math.floor(seconds / 60)) .. "m" end,
    All = function()
        return {
            { key = "Player-main", name = "Main One", isCurrent = true, groups = {
                { group = "Transmute", ids = { "spell:11479" }, recipeID = 11479, ready = false, readyAt = now + 3600 } } },
            { key = "Player-alt", name = "Alt Two", isCurrent = false, groups = {
                { group = "Mooncloth", ids = { "spell:18560" }, recipeID = 18560, ready = true, readyAt = now - 60 } } },
        }
    end,
}
ns.Util = { Titled = function(text) return text end }
ns.db = { characters = { ["Player-main"] = { classFile = "MAGE" }, ["Player-alt"] = { classFile = "WARRIOR" } } }
ns.CharactersTab = { ClassColor = function() return "ffffffff" end }
ns.L = setmetatable({ Format = string.format }, { __index = function(_, key) return key end })

assert(loadfile(lfs_cwd .. "/UI/CooldownsView.lua"))("Blackthornes_TS", ns)

local passed, failed = 0, 0
local function check(label, got, expected)
    local ok = got == expected
    if ok then passed = passed + 1 else failed = failed + 1 end
    print(("  %-56s %-14s %s"):format(label, tostring(got), ok and "ok" or
        ("FAILED, expected " .. tostring(expected))))
end

local view = Frame()
local built = pcall(ns.CooldownsView.Build, view)
check("the page builds", built, true)
local shown, why = pcall(ns.CooldownsView.Refresh)
if not shown then print(why) end
check("and draws", shown, true)
local rows = list and list.data or {}
check("both cooldowns are listed", #rows, 2)
check("the ready one comes first", rows[1] and rows[1].name, "Mooncloth")
check("then the one still waiting", rows[2] and rows[2].name, "Transmute")

for _, name in ipairs(GLOBALS) do _G[name] = saved[name] end
print(("\n%d passed, %d failed"):format(passed, failed))
if failed > 0 then error(("%d cooldowns page check(s) failed"):format(failed)) end
