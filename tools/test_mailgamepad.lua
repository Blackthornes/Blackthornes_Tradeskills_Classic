-- Mailing with a controller (a player's report, 2026-12-05): after the
-- mailbox sent greens to an alt, closing it left jump and interact dead until
-- a /reload, with "Blackthornes_TS tried to call the protected function
-- SetPreferredGamepadInteractTarget()".
--
-- The game's Send Mail tab handler, MailFrameTab_OnClick, hands the
-- controller's window focus to the mail when controller mode is on. Called
-- from our code, that focus carries our name, and the game's controller bar
-- is refused when the mailbox closes. The fake game below marks the focus as
-- ours whenever our code runs that handler in controller mode.
--
-- Drives the real QueueMail:Fill.

local saved = {}
local names = { "InputUtil", "MailFrameTab_OnClick", "MailFrameTab2", "SendMailFrame",
    "SendMailNameEditBox", "SendMailSubjectEditBox", "InCombatLockdown", "C_Container",
    "CursorHasItem", "ClearCursor", "ClickSendMailItemButton", "GetSendMailItem",
    "C_Timer", "ATTACHMENTS_MAX_SEND" }
for _, name in ipairs(names) do saved[name] = _G[name] end

local ns = {}
ns.NewModule = function(name) local m = {}; ns[name] = m; return m end
ns.RegisterCommand = function() end
ns.RegisterEvent = function() return true end
ns.Print, ns.PrintRaw, ns.Debug, ns.Warn = function() end, function() end, function() end, function() end
ns.Util = { IsBoundOnPickup = function() return false end }
ns.Inventory = { GetCarriedBags = function() return { 0 } end }
time = time or os.time

-- A client: an empty bag, a mailbox and controller mode.
local controller, sendShown, clicks, focusOurs = false, false, 0, false

InputUtil = { IsGamepadUIEnabled = function() return controller end }
MailFrameTab2 = {}
SendMailFrame = { IsShown = function() return sendShown end }
MailFrameTab_OnClick = function(_, tabID)
    clicks = clicks + 1
    sendShown = tabID == 2
    -- Our code ran the handler: in controller mode the focus it hands over
    -- is marked as ours, and the controller bar breaks on close.
    if controller then focusOurs = true end
end
SendMailNameEditBox = { SetText = function(self, text) self.text = text end }
SendMailSubjectEditBox = { SetText = function(self, text) self.text = text end }
InCombatLockdown = function() return false end
C_Container = {
    GetContainerNumSlots = function() return 4 end,
    GetContainerNumFreeSlots = function() return 4, 0 end,
    GetContainerItemInfo = function() return nil end,
    PickupContainerItem = function() end,
    SplitContainerItem = function() end,
}
CursorHasItem = function() return false end
ClearCursor = function() end
ClickSendMailItemButton = function() end
GetSendMailItem = function() return nil end
C_Timer = { After = function(_, fn) fn() end }
ATTACHMENTS_MAX_SEND = 12

assert(loadfile(lfs_cwd .. "/Core/Characters.lua"))("Blackthornes_TS", ns)
assert(loadfile(lfs_cwd .. "/Logic/QueueMail.lua"))("Blackthornes_TS", ns)
local QueueMail = ns.QueueMail

local checks = 0
local function check(label, condition)
    checks = checks + 1
    if not condition then error(("FAILED: %s"):format(label), 2) end
    print(("  ok  %s"):format(label))
end

local function Reset(isController, onSendTab)
    controller, sendShown, clicks, focusOurs = isController, onSendTab, 0, false
    QueueMail.filling, QueueMail.taking = nil, nil
end

local delivery = { recipient = "Bob Wither", items = {} }

-- The player's case: controller, Send Mail tab already open.
Reset(true, true)
local ok = QueueMail:Fill(delivery, function() end)
check("controller on the Send Mail tab: the mail fills", ok == true and SendMailNameEditBox.text == "Bob Wither")
check("controller on the Send Mail tab: the tab is never clicked for the player", clicks == 0)
check("controller on the Send Mail tab: the controller bar keeps working", focusOurs == false)

-- Controller, still on the Inbox: refuse and say why, never click.
Reset(true, false)
local why
ok, why = QueueMail:Fill(delivery, function() end)
check("controller on the Inbox: nothing is filled", ok == false and why == "open the Send Mail tab first")
check("controller on the Inbox: the controller bar keeps working", clicks == 0 and focusOurs == false)

-- Mouse, Send Mail tab open: no click needed.
Reset(false, true)
ok = QueueMail:Fill(delivery, function() end)
check("mouse on the Send Mail tab: fills with no click", ok == true and clicks == 0)

-- Mouse, still on the Inbox: the tab opens as before.
Reset(false, false)
ok = QueueMail:Fill(delivery, function() end)
check("mouse on the Inbox: the Send Mail tab opens and the mail fills", ok == true and clicks == 1 and sendShown)

-- No controller code in the client at all: as with the mouse.
InputUtil = nil
Reset(false, false)
ok = QueueMail:Fill(delivery, function() end)
check("no controller code: the Send Mail tab opens", ok == true and clicks == 1)

for _, name in ipairs(names) do _G[name] = saved[name] end

print(("\n%d passed, 0 failed"):format(checks))
