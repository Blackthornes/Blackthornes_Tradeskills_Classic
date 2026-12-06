-- Profit numbers in color: green when a craft pays, red when it loses.
-- The game showed "+77c" and "-4c" beside recipes, and "Profit: -5s 36c"
-- under the queue, with plain numbers (2026-12-05).
--
-- What must hold:
--   1. The recipe row's profit has its numbers green or red, not only the sign.
--   2. The queue's Profit: total has its numbers green or red.
--   3. Coin letters keep their own colors; zero and no price stay uncolored.

local GLOBALS = { "CreateFrame" }
local saved = {}
for _, key in ipairs(GLOBALS) do saved[key] = _G[key] end

local function noop() end
CreateFrame = function()
  return setmetatable({}, { __index = function(_, k)
    if type(k) == "string" and k:match("^%u") then return noop end
  end })
end

local ns = {}
ns.NewModule = function(name) local m = {}; ns[name] = m; return m end
ns.L = setmetatable({ Format = string.format }, { __index = function(_, key) return key end })
ns.COLORS = { profit = "ff4fd18b", loss = "ffe5604f", muted = "ff857c68" }

assert(loadfile(lfs_cwd .. "/Core/Util.lua"))("Blackthornes_TS", ns)
assert(loadfile(lfs_cwd .. "/Logic/CraftProfit.lua"))("Blackthornes_TS", ns)
for _, key in ipairs(GLOBALS) do _G[key] = saved[key] end

local Util, CP = ns.Util, ns.CraftProfit

local failures = 0
local function check(label, got, want)
  if got ~= want then
    failures = failures + 1
    print(("  FAIL %s\n    got:  %s\n    want: %s"):format(label, tostring(got), tostring(want)))
  end
end

local GREEN, RED = "|cff4fd18b", "|cffe5604f"
local C = "|cffeda55fc|r"
local S = "|cffc7c7cfs|r"

-- 1. The recipe row.
check("1. +77c: sign and number green", CP.RowText({ profit = 77 }),
  GREEN .. "+|r" .. GREEN .. "77|r" .. C)
check("1. -4c: sign and number red", CP.RowText({ profit = -4 }),
  RED .. "\226\136\146|r" .. RED .. "4|r" .. C)

-- 2. The queue's Profit: total.
check("2. -5s 36c red", Util.ProfitMoney(-536, { short = true }),
  RED .. "-|r" .. RED .. "5|r" .. S .. " " .. RED .. "36|r" .. C)
check("2. a gain green", Util.ProfitMoney(77, { short = true }), GREEN .. "77|r" .. C)

-- 3. Zero, no price and plain money are left alone.
check("3. zero uncolored", Util.ProfitMoney(0), "0" .. C)
check("3. no price stays a dash", Util.ProfitMoney(nil), "|cff857c68--|r")
check("3. plain money untouched", Util.FormatMoney(-536), "-5" .. S .. " 36" .. C)
check("3. noColor wins over tint", Util.FormatMoney(536, { noColor = true, tint = "ffffffff" }), "5s 36c")

if failures > 0 then error(("test_profitcolor: %d failure(s)"):format(failures)) end
print("test_profitcolor: ok")
