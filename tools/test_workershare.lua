-- Jobs spread over frames share one frame's time (2026-12-01).
--
-- A worker spends up to its own limit of each frame (a scan 8 ms, a tab's
-- list 4, smaller jobs 2 to 4). Two running at once each spent their whole
-- limit in the same frame: 12 ms and more, on top of the game's own work,
-- which reports of heavy CPU use led to. Now the frame's limit is the
-- largest limit among the jobs running, shared between them.
--
-- What must hold:
--   1. One job alone spends its own limit, as before.
--   2. Two jobs together spend no more than the larger limit a frame.
--   3. Neither is starved: each moves on every frame, and has its whole
--      limit when its turn to go first comes.
--   4. Every item is still handled once, in order, and both finish.

local checks = 0
local function check(label, condition)
    checks = checks + 1
    if not condition then error(("FAILED: %s"):format(label), 2) end
    print(("  ok  %s"):format(label))
end

local onUpdate
local savedCreateFrame, savedProfile, savedGetTime, savedHandler =
    CreateFrame, debugprofilestop, GetTime, geterrorhandler
CreateFrame = function()
    return {
        SetScript = function(_, _, fn) onUpdate = fn end,
        Show = function() end,
        Hide = function() end,
    }
end
-- Each item takes one millisecond; reading the clock takes none.
local clock = 0
debugprofilestop = function() return clock end
GetTime = function() return 1 end
geterrorhandler = function() return function(err) error(err, 0) end end

local ns = {}
assert(loadfile(lfs_cwd .. "/Core/Util.lua"))("Blackthornes_TS", ns)
local Util = ns.Util

local function Items(count)
    local list = {}
    for i = 1, count do list[i] = i end
    return list
end

--- A job whose items take a millisecond each, with what it handled.
local function Job(budget)
    local job = { seen = {}, done = false, frame = 0 }
    job.worker = Util.NewWorker({
        budgetMs = budget,
        onItem = function(item)
            clock = clock + 1
            job.seen[#job.seen + 1] = item
            job.frame = job.frame + 1
        end,
        onDone = function() job.done = true end,
    })
    return job
end

--- One frame; how long it took.
local function Frame(...)
    for _, job in ipairs({ ... }) do job.frame = 0 end
    local before = clock
    onUpdate()
    return clock - before
end

print("\none job alone")

local alone = Job(8)
alone.worker:Start(Items(20))
check("spends its own 8 ms", Frame(alone) == 8)
check("and again", Frame(alone) == 8)
Frame(alone)
check("then finishes", alone.done and #alone.seen == 20)

print("\na scan and a list together")

local scan, list = Job(8), Job(4)
scan.worker:Start(Items(60))
list.worker:Start(Items(30))

local worst, starved, scanFirst, listFirst = 0, false, 0, 0
local frames = 0
while not (scan.done and list.done) and frames < 200 do
    frames = frames + 1
    local scanRunning, listRunning = not scan.done, not list.done
    local took = Frame(scan, list)
    if took > worst then worst = took end
    if scanRunning and listRunning then
        if scan.frame == 0 or list.frame == 0 then starved = true end
        -- Whoever goes first gets its whole limit.
        if scan.frame == 8 then scanFirst = scanFirst + 1 end
        if list.frame == 4 then listFirst = listFirst + 1 end
    end
end

-- The last item of a turn may run past the limit by its own length.
check(("no frame over 8 ms and one item (worst %d)"):format(worst), worst <= 9)
check("neither job sat a frame out", not starved)
check(("each had its whole limit in its turn (%d and %d frames)"):format(scanFirst, listFirst),
    scanFirst > 0 and listFirst > 0)
check("both finished", scan.done and list.done)

local inOrder = #scan.seen == 60 and #list.seen == 30
for i, item in ipairs(scan.seen) do if item ~= i then inOrder = false end end
for i, item in ipairs(list.seen) do if item ~= i then inOrder = false end end
check("every item handled once, in order", inOrder)

CreateFrame, debugprofilestop, GetTime, geterrorhandler =
    savedCreateFrame, savedProfile, savedGetTime, savedHandler

print(("\n%d checks passed"):format(checks))
