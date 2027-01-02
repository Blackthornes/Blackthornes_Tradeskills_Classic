-- The parts a list window is drawn with.

local rig = {}
Suite.Keep({ "CreateFrame", "UIParent", "GameTooltip", "C_Timer", "GetTime" })

local function noop() end

-- Frames whose methods do nothing unless named here; fields read as nil. Edit
-- boxes keep focus the game's way: only SetFocus, ClearFocus and hiding
-- change it, and losing it runs OnEditFocusLost.
local function NewFrame()
    local f = { scripts = {}, shown = true, text = "", height = 0, width = 0, points = {} }

    setmetatable(f, { __index = function(_, k)
        if type(k) == "string" and k:match("^%u") then return noop end
    end })

    f.SetScript = function(self, n, fn) self.scripts[n] = fn end
    f.GetScript = function(self, n) return self.scripts[n] end
    f.HookScript = function(self, n, fn)
        local old = self.scripts[n]
        self.scripts[n] = function(...) if old then old(...) end fn(...) end
    end
    f.Show = function(self) self.shown = true end
    f.Hide = function(self)
        self.shown = false
        if self.focus then self:ClearFocus() end
    end
    f.SetShown = function(self, v) if v then self:Show() else self:Hide() end end
    f.IsShown = function(self) return self.shown end
    f.IsVisible = function(self) return self.shown end
    f.SetText = function(self, t) self.text = t end
    f.GetText = function(self) return self.text end
    f.SetHeight = function(self, h) self.height = h end
    f.GetHeight = function(self) return self.height end
    f.SetWidth = function(self, w) self.width = w end
    f.GetWidth = function(self) return self.width end
    f.SetSize = function(self, w, h) self.width, self.height = w, h end
    f.GetStringWidth = function(self) return #tostring(self.text or "") * 6 end
    f.CreateTexture = function() return NewFrame() end
    f.CreateFontString = function() return NewFrame() end
    f.SetMinMaxValues = function(self, a, b) self.minv, self.maxv = a, b end
    f.GetMinMaxValues = function(self) return self.minv or 0, self.maxv or 0 end
    f.SetValue = function(self, v) self.value = v end
    f.GetValue = function(self) return self.value or 0 end
    f.IsMouseOver = function() return false end
    f.SetPoint = function(self, ...) self.points[#self.points + 1] = { ... } end
    f.ClearAllPoints = function(self) self.points = {} end
    f.GetNumPoints = function(self) return #self.points end
    f.SetFocus = function(self) self.focus = true end
    f.HasFocus = function(self) return self.focus == true end
    f.ClearFocus = function(self)
        if self.focus then
            self.focus = false
            if self.scripts.OnEditFocusLost then self.scripts.OnEditFocusLost(self) end
        end
    end

    return f
end

CreateFrame = function() return NewFrame() end
UIParent = NewFrame()
GameTooltip = NewFrame()
C_Timer = { After = noop, NewTicker = function() return { Cancel = noop } end }
GetTime = function() return 1000 end

local function Theme()
    return {
        FONT = "font",
        sizes = { tiny = 10, small = 11, normal = 12, large = 14, title = 16 },
        -- The dropdowns fit their words with these; the full wording here.
        FitText = function(label, texts) label:SetText(texts[1]); return texts[1] end,
        -- Measured as the real one measures: unbounded first.
        TextWidth = function(label)
            for _, method in ipairs({ "GetUnboundedStringWidth", "GetStringWidth" }) do
                local ok, width = pcall(label[method], label)
                if ok and type(width) == "number" and width > 0 then return width end
            end
        end,
        Fill = function() return NewFrame() end,
        Unpack = function() return 1, 1, 1, 1 end,
        Border = noop, SetBorderColor = noop, TopSheen = noop, AddGameOutline = noop,
        Halo = noop, SetHalo = noop, HeaderGlow = noop, SetGradientAlpha = noop,
        GlowBand = function() return NewFrame() end,
        AccentStripe = function() return NewFrame() end,
        CreatePanel = function() return NewFrame() end,
        CreateLabel = function() return NewFrame() end,
        CreateDivider = function() return NewFrame() end,
        CreateItemIcon = function() return NewFrame() end,
        SetItemIcon = noop,
        SetMoneyText = function(label, copper) label:SetText(tostring(copper)) end,
        SetRowName = function(label, text) label:SetText(text) end,
        CreateHeading = function() local h = NewFrame(); h.rule = NewFrame(); return h end,
        ProfitColor = function() return 1, 1, 1, 1 end,
    }
end

local function NewNamespace()
    local ns = {}
    ns.COLORS = setmetatable({}, { __index = function() return "ffffffff" end })
    ns.NewModule = function(name) local m = {}; ns[name] = m; return m end
    ns.RegisterCommand = noop
    ns.RegisterEvent = noop
    ns.Print, ns.PrintRaw, ns.Debug, ns.Warn = noop, noop, noop, noop

    ns.db = {}
    ns.Config = { Get = function(_, k) if k == "postDuration" then return 2 end end, Set = noop }
    ns.Scanner = { isAuctionHouseOpen = true, isScanning = false, IsCommodity = function() return true end }
    ns.Prices = { GetValue = function() return nil end }
    ns.Inventory = { GetCarriedBags = function() return {} end, GetBagCount = function() return 0 end }
    ns.Recipes = { GetAccountWide = function() return {} end }
    ns.Queue = { GetShoppingList = function() return {} end }
    ns.Cost = { FindRecipeForItem = function() return nil end }
    ns.Cost.FindAnyRecipeForItem = ns.Cost.FindRecipeForItem
    ns.Theme = Theme()
    return ns
end

local function Load(ns, path)
    assert(loadfile(lfs_cwd .. path))("Blackthornes_TS", ns)
end

rig.noop, rig.NewFrame, rig.NewNamespace = noop, NewFrame, NewNamespace
rig.Load = Load
return rig
