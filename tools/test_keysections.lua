-- Key Bindings page sections (from Forever, 2026-12-16): on the game's
-- Key Bindings page every addon key sat in one AddOns list with no name
-- over it, so five rows all read "Open or close the window". The client's
-- page makes one titled section per binding category, titled with the
-- global the category names (or the raw word when none is set), and draws
-- a header="..." line as a blank spacer, never as words.
--
-- What must hold:
--   1. Every key in Bindings.xml sits in this addon's own section.
--   2. The section is titled with the addon's name, not a raw word.
--   3. No blank spacer row from a header line.
--   4. Every row has a name.

local GLOBALS = { "CreateFrame", "UIParent", "C_Timer", "Minimap", "GetTime", "time" }
local saved = {}
for _, key in ipairs(GLOBALS) do saved[key] = _G[key] end

local function noop() end
local function NewFrame()
    return setmetatable({}, { __index = function(_, k)
        if type(k) == "string" and k:match("^%u") then return noop end
    end })
end
CreateFrame = function() return NewFrame() end
UIParent = NewFrame()
Minimap = nil
GetTime = function() return 0 end
time = function() return 100000 end
C_Timer = { After = noop, NewTicker = function() return { Cancel = noop } end }

local ns = {}
ns.COLORS = setmetatable({}, { __index = function() return "ffffffff" end })
ns.NewModule = function(name) local m = {}; ns[name] = m; return m end
ns.RegisterCommand = noop
ns.Print, ns.PrintRaw, ns.Debug, ns.Warn = noop, noop, noop, noop
ns.RegisterEvent = function() return true end
ns.Config = { Get = noop, Set = noop }
ns.Scanner = { isAuctionHouseOpen = false }
ns.Theme, ns.Widgets, ns.Crafting = {}, {}, {}
assert(loadfile(lfs_cwd .. "/Core/Util.lua"))("Blackthornes_TS", ns)
assert(loadfile(lfs_cwd .. "/UI/Main.lua"))("Blackthornes_TS", ns)

local passed, failed = 0, 0
local suite = {}
function suite.check(label, ok, detail)
    if ok then
        passed = passed + 1
    else
        failed = failed + 1
        print("FAIL: " .. label .. " (" .. tostring(detail) .. ")")
    end
end

local ADDON_NAME = "Blackthornes Tradeskills"

local function ReadBindings(path)
    local handle = assert(io.open(path, "r"))
    local xml = handle:read("*a")
    handle:close()
    local list = {}
    for attrs in xml:gmatch("<Binding%s+([^>]-)/?>") do
        list[#list + 1] = {
            name = attrs:match('name="([^"]*)"'),
            category = attrs:match('category="([^"]*)"'),
            header = attrs:match('header="([^"]*)"'),
        }
    end
    return list
end

-- The page as the client builds it: a section per category, rows in order.
local function BuildPage(bindings)
    local sections, order = {}, {}
    local function Section(title)
        if not sections[title] then
            sections[title] = {}
            order[#order + 1] = title
        end
        return sections[title]
    end
    for _, b in ipairs(bindings) do
        local title = "Other"
        if b.category then
            local named = _G[b.category]
            title = type(named) == "string" and named or b.category
        end
        local rows = Section(title)
        if b.header then rows[#rows + 1] = { spacer = true } end
        rows[#rows + 1] = { action = b.name, text = _G["BINDING_NAME_" .. b.name] }
    end
    return sections, order
end

local bindings = ReadBindings(lfs_cwd .. "/Bindings.xml")
local sections, order = BuildPage(bindings)

suite.check("Bindings.xml has keys", #bindings > 0, #bindings)
suite.check("1. every key sits in one section", #order == 1, table.concat(order, ", "))
suite.check("2. the section is the addon's name", order[1] == ADDON_NAME, tostring(order[1]))
local spacers, unnamed = 0, {}
for _, row in ipairs(sections[order[1]] or {}) do
    if row.spacer then
        spacers = spacers + 1
    elseif type(row.text) ~= "string" or row.text == "" then
        unnamed[#unnamed + 1] = tostring(row.action)
    end
end
suite.check("3. no blank spacer row", spacers == 0, spacers)
suite.check("4. every row has a name", #unnamed == 0, table.concat(unnamed, ", "))

for _, key in ipairs(GLOBALS) do _G[key] = saved[key] end

print(string.format("test_keysections: %d passed, %d failed", passed, failed))
if failed > 0 then
    error(string.format("%d check(s) failed", failed))
end
