-- Learn Next's first show after a /reload stalled (a Discord report,
-- 2026-12-04, after the profession window fix). Picking the view valued
-- every recipe it lists (about 2,350 under All professions: cost, sell
-- price, disenchant, where to learn it) in one frame, through
-- RecipeBook:List. The timing rig with a real save put it at 130 to 200 ms.
--
-- What must hold:
--   1. Picking Learn Next values no recipe in that frame. It says it is
--      working it out, then values a few recipes a frame.
--   2. Once done, the list draws, in the order RecipeBook:List gives.
--   3. Showing it again soon after values nothing (the kept list).
--   4. Hidden before it is done (another view picked), it stops valuing.
--   5. Ticking a box or typing (not a pick) still draws at once.

local ns = {}
ns.COLORS = setmetatable({}, { __index = function() return "ffffffff" end })

local function Stub(fields)
  local frame = fields or {}
  return setmetatable(frame, { __index = function(self, key)
    local noop = function() end
    rawset(self, key, noop)
    return noop
  end })
end

local function Label()
  return Stub({ text = "", shown = true, SetText = function(self, v) self.text = tostring(v) end,
    SetShown = function(self, v) self.shown = v and true or false end,
    GetWidth = function() return 66 end })
end

local function Frame()
  local f = Stub({ shown = true })
  f.CreateFontString = function() return Label() end
  f.CreateTexture = function() return Stub() end
  f.Show = function(self) self.shown = true end
  f.Hide = function(self) self.shown = false end
  f.SetShown = function(self, v) self.shown = v and true or false end
  f.IsVisible = function(self) return self.shown end
  f.GetFrameLevel = function() return 1 end
  return f
end

CreateFrame = function() return Frame() end
GameTooltip = Stub()
C_Timer = { After = function() end }
C_Item = { GetItemInfo = function() return "item" end }
time = function() return 1000 end

ns.Theme = {
  SetRowName = function(label, text) label:SetText(text) end,
  SetItemNameColor = function() return false end,
  CreateLabel = function() return Label() end,
  CreateItemIcon = function() return Stub() end,
  SetItemIcon = function() end,
  CreatePanel = function() return Frame() end,
  AccentStripe = function() end,
  CreateHeading = function() return Label() end,
  CreateDivider = function() return Stub() end,
  SetMoneyText = function(label, copper) label:SetText(tostring(copper) .. "c") end,
  ProfitColor = function() return 1, 1, 1 end,
  Unpack = function() return 1, 1, 1, 1 end,
}

local lists = {}
ns.Widgets = {
  CreateSearchBox = function() return Stub() end,
  CreateCheckbox = function() return Stub() end,
  CreateDropdown = function()
    return Stub({ SetOptions = function(self, o) self.options = o end,
      SetValue = function(self, v) self.value = v end })
  end,
  CreateScrollList = function(_, opts)
    local list = Stub({ opts = opts, SetData = function(self, d) self.data = d end })
    lists[#lists + 1] = list
    return list
  end,
  CreateViewTabs = function() return Stub({ tabs = {} }) end,
  CreateTabStrip = function() return Stub({ tabs = {} }) end,
  ShowItemOnly = function() end,
}

-- A worker stepped by hand, a few recipes per "frame".
local workers = {}
ns.Util = {
  FormatMoney = function(c) return tostring(c) .. "c" end,
  GetItemLabel = function(id) return "item" .. id end,
  Uncolored = function(t) return t end,
  GetItemQualityColor = function() end,
  CostliestFirst = function(list) return list end,
  NewWorker = function(opts)
    local w = { opts = opts, index = 0, running = false }
    function w:Start(items) self.items, self.index, self.running = items, 0, true; workers[#workers + 1] = self end
    function w:Cancel() self.running = false end
    return w
  end,
}
ns.RegisterEvent = function() end

local function Frame1(per)
  for _, w in ipairs(workers) do
    local n = 0
    while w.running and n < per and w.index < #w.items do
      w.index = w.index + 1
      n = n + 1
      w.opts.onItem(w.items[w.index])
    end
    if w.running and w.index >= #w.items then
      w.running = false
      w.opts.onDone()
    end
  end
end
local function RunAll() for _ = 1, 1000 do Frame1(5) end end

-- The recipe book: 40 recipes, valued by ListOne (counted).
local valued, wholeLists = 0, 0
local records = {}
for i = 1, 40 do
  records[i] = { recipeID = i, name = ("Recipe %02d"):format(i), profession = "Tailoring", skill = 100 - i }
end
local function Row(r) return { recipeID = r.recipeID, record = r, name = r.name, skill = r.skill, learn = "Trainer" } end
ns.RecipeBook = {
  merged = {},
  GetProfessions = function() return { "Tailoring" } end,
  BeginList = function(_, opts)
    local job = { opts = opts, items = {}, rows = {} }
    for i = 1, #records do job.items[i] = i end
    return job
  end,
  ListOne = function(_, job, id) valued = valued + 1; job.rows[#job.rows + 1] = Row(records[id]) end,
  FinishList = function(_, job)
    table.sort(job.rows, function(a, b) return a.skill < b.skill end)
    return job.rows
  end,
  List = function(self, opts)
    wholeLists = wholeLists + 1
    local job = self:BeginList(opts)
    for _, id in ipairs(job.items) do self:ListOne(job, id) end
    return self:FinishList(job)
  end,
  LearnFrom = function() return "Trainer", {} end,
  KnownByText = function() return nil end,
  Value = function() return { returns = {}, costDetail = { reagents = {} } } end,
}
ns.Recipes = { GetLearnedProfessions = function() return { { name = "Tailoring", skillLevel = 150, maxSkillLevel = 225 } } end }

assert(loadfile(lfs_cwd .. "/UI/Columns.lua"))("Blackthornes_TS", ns)
assert(loadfile(lfs_cwd .. "/UI/HouseKit.lua"))("Blackthornes_TS", ns)
assert(loadfile(lfs_cwd .. "/UI/RecipeBookView.lua"))("Blackthornes_TS", ns)
local View = ns.RecipeBookView

local failures = 0
local function check(label, got, want)
  if got ~= want then
    failures = failures + 1
    print(string.format("  FAIL  %-58s got %s, wanted %s", label, tostring(got), tostring(want)))
  else
    print(string.format("  ok    %-58s %s", label, tostring(got)))
  end
end

local learn = View.New({ order = "skill", showSkill = true })
local mainDraws = 0
local switch = View.WithSwitch({
  mainKey = "recipes", mainText = "Next Point",
  buildMain = function() end, refreshMain = function() mainDraws = mainDraws + 1 end,
  learnText = "Learn Next", learn = learn,
})
local container = Frame()
switch.Build(container)
local list = lists[#lists]

-- The empty line is the label whose text is set while working.
local function EmptyText()
  for _, w in ipairs(workers) do if w.running then return true end end
  return false
end

print("\n1. picking Learn Next values nothing in that frame")
valued, wholeLists = 0, 0
switch.ShowView("learn")
check("no recipe valued in the pick's frame", valued, 0)
check("no whole list built in that frame", wholeLists, 0)
check("a worker carries on", EmptyText(), true)
check("the list waits empty", list.data and #list.data or 0, 0)
Frame1(5)
check("a few recipes a frame", valued, 5)

print("\n2. once done, the list draws in order")
RunAll()
check("every recipe valued once", valued, 40)
check("no whole list built", wholeLists, 0)
check("the list has every row", list.data and #list.data, 40)
check("lowest skill first", list.data and list.data[1].name, "Recipe 40")

print("\n3. showing it again soon values nothing")
switch.ShowView("recipes")
valued = 0
switch.ShowView("learn")
check("no recipe valued again", valued, 0)
check("the kept rows draw at once", list.data and #list.data, 40)

print("\n4. hidden before it is done, it stops")
time = function() return 5000 end -- the kept list has gone stale
valued = 0
switch.ShowView("learn")
Frame1(5)
check("started valuing", valued, 5)
switch.ShowView("recipes")
RunAll()
check("stopped once hidden", valued <= 6, true)
check("nothing still running", EmptyText(), false)

print("\n5. a box or typing draws at once")
switch.ShowView("learn")
RunAll()
time = function() return 9000 end
valued, wholeLists = 0, 0
learn.Refresh()
check("built in one go", wholeLists, 1)
check("and drawn", list.data and #list.data, 40)

if failures > 0 then error(("%d learn first show check(s) failed"):format(failures)) end
print("\n  learn first show: all checks passed")
