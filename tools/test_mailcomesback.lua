-- The mail list comes back while the mailbox stays open. It used to hear
-- bag changes only while it was showing, so once it had shut (nothing to
-- send when the mailbox opened, or every item already put in a mail) a
-- craft made at the mailbox, or items taken back out of the mail, never
-- brought it back until the mailbox was closed and opened again.

local ns = { L = setmetatable({ Format = string.format }, { __index = function(_, key) return key end }) }
local handlers = {}
ns.RegisterEvent = function(_, event, fn) handlers[event] = fn end
ns.Debug = function() end
ns.Theme, ns.Widgets, ns.Util = {}, {}, {}
ns.Config = { Get = function() return nil end }
ns.Mail = { isOpen = true }

local queued = {}
ns.QueueMail = {
  GetMailBatch = function() return nil end,
  GetDisenchantDelivery = function() return nil end,
  GetDeliveries = function() return queued end,
}

local oldMail, oldOpen, oldTimer = _G.MailFrame, _G.OpenMailFrame, _G.C_Timer
local mailShown = true
_G.MailFrame = { IsShown = function() return mailShown end }
_G.OpenMailFrame = { IsShown = function() return false end }
_G.C_Timer = nil

assert(loadfile(lfs_cwd .. "/UI/QueueMailPanel.lua"))("Blackthornes_TS", ns)
local Panel = ns.QueueMailPanel

-- A stand-in for the list's frame: shown or not, as Draw leaves it.
local frame = { shown = false, status = { SetText = function() end } }
function frame:IsShown() return self.shown end
function frame:Hide() self.shown = false end
local drawn = 0
Panel.frame = frame
Panel.Build = function() return frame end
Panel.StaysClosed = function() return false end
local realDraw = Panel.Draw
Panel.Draw = function(self)
  if self.dismissed or not self.MailboxOpen() then return realDraw(self) end
  local deliveries = self:GetDeliveries()
  if #deliveries == 0 then frame.shown = false return end
  drawn = drawn + 1
  frame.shown = true
end

-- The mailbox opens with nothing to send yet: the list stays shut.
handlers.MAIL_SHOW()
assert(not frame.shown, "nothing to send: the list stays shut")

-- A craft for an alt finishes at the mailbox: the bags change.
queued[1] = { to = "Player-2", name = "Mara Vell", crafts = true, items = { { itemID = 3, count = 1 } } }
handlers.BAG_UPDATE_DELAYED()
assert(frame.shown, "a craft made at the mailbox brings the list back")

-- Every item goes into a mail, then is taken back out of it.
queued[1] = nil
handlers.BAG_UPDATE_DELAYED()
assert(not frame.shown, "all in the mail: the list shuts")
queued[1] = { to = "Player-2", name = "Mara Vell", crafts = true, items = { { itemID = 3, count = 1 } } }
handlers.BAG_UPDATE_DELAYED()
assert(frame.shown, "items back in the bags bring the list back")

-- Still not while a mail is being filled, after the close gem, or once the
-- mailbox has shut.
frame.shown = false
ns.QueueMail.filling = true
handlers.BAG_UPDATE_DELAYED()
assert(not frame.shown, "not while a mail is being filled")
ns.QueueMail.filling = nil

Panel.dismissed = true
handlers.BAG_UPDATE_DELAYED()
assert(not frame.shown, "the close gem keeps it shut until the next visit")
Panel.dismissed = false

mailShown, ns.Mail.isOpen = false, false
local before = drawn
handlers.BAG_UPDATE_DELAYED()
assert(drawn == before and not frame.shown, "the mailbox shut: nothing is drawn")

_G.MailFrame, _G.OpenMailFrame, _G.C_Timer = oldMail, oldOpen, oldTimer
print("mail list comes back: ok")
