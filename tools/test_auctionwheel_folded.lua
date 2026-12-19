-- The mouse wheel and a folded drawer (from Forever, 2026-12-14).

local GLOBALS = { "CreateFrame", "UIParent", "GetTime", "InCombatLockdown",
    "SetOverrideBindingClick", "ClearOverrideBindings" }
local saved = {}
for _, key in ipairs(GLOBALS) do saved[key] = _G[key] end

local function noop() end

local named = {}
local function Frame(name)
    local frame = { scripts = {}, hooks = {} }
    function frame:SetScript(which, fn) self.scripts[which] = fn end
    function frame:HookScript(which, fn) self.hooks[which] = fn end
    for _, method in ipairs({ "SetSize", "SetAlpha", "EnableMouse", "RegisterForClicks" }) do
        frame[method] = noop
    end
    if name then named[name] = frame end
    return frame
end
CreateFrame = function(_, name) return Frame(name) end
UIParent = {}

local clock = 100
GetTime = function() return clock end
InCombatLockdown = function() return false end

local bindings = {}
SetOverrideBindingClick = function(_, _, key, button) bindings[key] = button end
ClearOverrideBindings = function() bindings = {} end

local ns = {}
ns.NewModule = function(name) local m = {}; ns[name] = m; return m end
ns.RegisterEvent = function() return true end
local settings = {}
ns.Config = { Get = function(_, k) return settings[k] end, Set = function(_, k, v) settings[k] = v end }

local shown, folded = false, false
local listed = 0
ns.PostPanel = {
    view = "sell",
    IsShown = function() return shown end,
    IsCollapsed = function() return folded end,
    ListNext = function() listed = listed + 1 end,
}
ns.MyAuctions = { CancelNext = function() end }

assert(loadfile(lfs_cwd .. "/UI/AuctionWheel.lua"))("Blackthornes_TS", ns)
local Wheel = ns.AuctionWheel

local drawer = Frame()
Wheel:Watch(drawer)
local function Look() clock = clock + 1; Wheel:Update() end

settings.mouseWheelListing = true
shown = true; drawer.hooks.OnShow()
assert(bindings.MOUSEWHEELUP == Wheel.LIST_BUTTON, "open on Sell: the wheel lists")

folded = true
Look()
assert(next(bindings) == nil, "folded, the wheel is the player's again")
named[Wheel.LIST_BUTTON].scripts.OnClick(nil, "LeftButton", true)
assert(listed == 0, "folded, a turn lists nothing")

folded = false
Look()
assert(bindings.MOUSEWHEELUP == Wheel.LIST_BUTTON, "opened again, the wheel lists again")

-- The drawer's fold calls the wheel's Update.
local src = assert(io.open(lfs_cwd .. "/UI/PostPanel.lua")):read("*a")
assert(src:find("AuctionWheel:Update", 1, true), "folding the drawer tells the wheel")

for _, key in ipairs(GLOBALS) do _G[key] = saved[key] end
print("test_auctionwheel_folded: all passed")
