-- Road to 300's Stop At buttons (UI/RoadView.lua), clicked outside WoW.
--
-- Tailoring, Alchemy and Leatherworking have one more stop, the skill a
-- craft with a cooldown needs (2026-12-26). What must hold:
--   1. Its button sits between 225 and 300 with a hover, only on those
--      three; every other road looks as before.
--   2. A click picks it for that profession alone, and the road ends there.
--   3. Past that skill it is grey and the road goes on to 300.
--   4. 150, 225 or 300 clicked on that profession takes the pick off.

-- The Era copy's runner has no shared suite file, so this suite keeps its
-- own: its checks, and the globals put back when it ends.
local failures, kept = 0, {}
Suite = {
    Check = function(label, ok, detail)
        if not ok then failures = failures + 1 end
        print(("  %s  %s%s"):format(ok and "ok  " or "FAIL", tostring(label),
            not ok and detail ~= nil and (": " .. tostring(detail)) or ""))
    end,
    Keep = function(names)
        for _, name in ipairs(names) do kept[#kept + 1] = { name, _G[name] } end
    end,
}
Suite.Same = function(label, got, want)
    Suite.Check(label, got == want, ("got %s, wanted %s"):format(tostring(got), tostring(want)))
end

local rig = dofile(lfs_cwd .. "/tools/rig_list_window.lua")
local NewFrame, Load = rig.NewFrame, rig.Load
local check = Suite.Same

print("\nRoad to 300's Stop At buttons")

local ns = rig.NewNamespace()
local settings = { roadStopAt = 300 }
ns.Config = {
    Get = function(_, key) return settings[key] end,
    Set = function(_, key, value) settings[key] = value end,
    GetCharacterKey = function() return "me" end,
}
ns.Util = { FormatMoney = function(copper) return copper .. "c" end }
ns.RecipeBook = {
    GetSkill = function(_, id) return ({ [18560] = 230, [17187] = 275 })[id] end,
}

-- The buttons the view makes, with what a click and a hover need.
local buttons = {}
ns.Widgets = setmetatable({
    CreateButton = function(_, text, onClick, opts)
        local button = NewFrame()
        button.text, button.primary, button.Click = text, opts.primary == true, onClick
        button.label = NewFrame()
        button.SetEnabledState = function(self, on) self.enabled = on end
        buttons[#buttons + 1] = button
        return button
    end,
    CreateScrollList = function()
        local list = NewFrame()
        list.SetData = function() end
        return list
    end,
}, { __index = function() return function() return NewFrame() end end })

Load(ns, "/Logic/RoadPlan.lua")
Load(ns, "/UI/RoadView.lua")

local TAILOR, ALCHEMY, LEATHER, SMITH, FISHING = 197, 171, 165, 164, 356
local skills = { [TAILOR] = 210, [ALCHEMY] = 210, [LEATHER] = 210, [SMITH] = 210, [FISHING] = 210 }
local Road, View = ns.RoadPlan, ns.RoadView
Road.Professions = function()
    local list = {}
    for _, line in ipairs({ TAILOR, ALCHEMY, LEATHER, SMITH, FISHING }) do
        list[#list + 1] = { line = line, name = "P" .. line, skill = skills[line], max = 300 }
    end
    return list
end
Road.Get = function() return nil end

View:Build(NewFrame())

local function Stops()
    local shown = {}
    for _, button in ipairs(buttons) do
        if button.shown and tonumber(button.text) then shown[tonumber(button.text)] = button end
    end
    return shown
end

--- The row from left to right: "150- 225 [230] 300", a passed stop with a
--- dash and the picked one in brackets.
local function Row()
    local stops, order = Stops(), {}
    for value in pairs(stops) do order[#order + 1] = value end
    table.sort(order)
    local words = {}
    for index, value in ipairs(order) do
        local button = stops[value]
        words[index] = button.primary and ("[%d]"):format(value)
            or value .. (button.enabled and "" or "-")
        -- Each sits against the next one's plain button.
        local after = order[index + 1]
        if after then
            local against = button.points[1][2]
            check(("%d sits left of %d"):format(value, after), against and against.text, tostring(after))
            check("placed once", #button.points, 1)
        end
    end
    return table.concat(words, " ")
end

View:Pick(SMITH)
check("Blacksmithing has the three stops", Row(), "150- 225 [300]")
View:Pick(TAILOR)
check("Tailoring has Mooncloth's", Row(), "150- 225 230 [300]")
check("its hover", Stops()[230].tooltipText, "Stop at the skill Mooncloth needs.")
View:Pick(ALCHEMY)
check("Alchemy has Arcanite's", Row(), "150- 225 275 [300]")
check("its hover", Stops()[275].tooltipText, "Stop at the skill Arcanite needs.")
View:Pick(LEATHER)
check("Leatherworking has the Salt Shaker's", Row(), "150- 225 250 [300]")
check("its hover", Stops()[250].tooltipText, "Stop at the skill the Salt Shaker needs.")
View:Pick(FISHING)
check("Fishing has none", Row(), "")

View:Pick(TAILOR)
Stops()[230].Click()
check("a click picks it", Row(), "150- 225 [230] 300")
check("saved for Tailoring", settings.roadStopTailoring, true)
View:Pick(ALCHEMY)
check("Alchemy still goes to 300", Row(), "150- 225 275 [300]")
View:Pick(SMITH)
check("Blacksmithing too", Row(), "150- 225 [300]")

View:Pick(TAILOR)
skills[TAILOR] = 230
View:Refresh()
check("at 230 it is grey and the road goes on", Row(), "150- 225- 230- [300]")
skills[TAILOR] = 210
Stops()[225].Click()
check("225 takes the pick off", Row(), "150- [225] 230 300")
check("and is kept for every road", settings.roadStopAt, 225)
check("Tailoring's own pick is off", settings.roadStopTailoring, false)

for index = #kept, 1, -1 do _G[kept[index][1]] = kept[index][2] end
Suite = nil
if failures > 0 then error(("%d road stop check(s) failed"):format(failures)) end
