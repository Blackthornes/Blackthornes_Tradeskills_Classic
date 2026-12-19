-- The craft pane with Profit: DE picked (from Forever, 2026-12-12): a craft
-- that can't be disenchanted is counted the best other way, not shown as
-- "cannot be disenchanted". The Profit tab still ranks by DE alone.

local ns = {}
ns.COLORS = setmetatable({}, {__index = function() return "ffffffff" end})
ns.Util = { Count = function(t) local n=0 for _ in pairs(t) do n=n+1 end return n end }
ns.NewModule = function(name) local m = {}; ns[name] = m; return m end
ns.RegisterCommand = function() end
ns.RegisterEvent = function() end
ns.Print, ns.PrintRaw, ns.Debug, ns.Warn = function() end, function() end, function() end, function() end
ns.Config = { Get = function() return nil end, GetPriceTable = function() return {} end }
time = time or os.time

assert(loadfile(lfs_cwd .. "/Logic/Profit.lua"))("Blackthornes_TS", ns)
local Profit = ns.Profit

local checks = 0
local function check(label, got, want)
    checks = checks + 1
    if got ~= want then error(("FAILED: %s (got %s, want %s)"):format(label, tostring(got), tostring(want)), 2) end
    print(("  ok  %s"):format(label))
end

local disenchantable = false
Profit.Analyse = function(_, recipeID, _, method)
    if method == "disenchant" then
        if disenchantable then return { priceable = true, via = "disenchant" } end
        return { priceable = false, reason = "cannot be disenchanted" }
    end
    return { priceable = true, via = "vendor" }
end

local counted = Profit:AnalyseCounted(1, nil, "disenchant")
check("DE picked, a craft DE can't price still has a profit", counted.priceable, true)
check("counted the best other way", counted.via, "vendor")
check("the Profit tab still ranks it by DE alone",
    Profit:Analyse(1, nil, "disenchant").reason, "cannot be disenchanted")
disenchantable = true
check("one that disenchants counts by DE", Profit:AnalyseCounted(1, nil, "disenchant").via, "disenchant")
check("other ways are left as they are", Profit:AnalyseCounted(1, nil, "vendor").via, "vendor")

local pane = io.open(lfs_cwd .. "/UI/CraftPanel.lua"):read("*a")
check("the craft pane counts it that way", pane:find("ns.Profit:AnalyseCounted(recipeID, nil, method)", 1, true) ~= nil, true)
print(("\n  %d checks passed\n"):format(checks))
