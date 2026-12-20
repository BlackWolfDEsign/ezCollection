local _, ns = ...
local Core = ezCore

--[[
    Gegenstandsdaten beim Server nachladen – EIN Lader für alle Module (15.12.2026, ezGear „Ausrüstungsziele“, Teil T2;
    Leitlinie 2: vorher lud ezAuction selbst, ezAuction/Upgrade.lua). Der Client kennt für jede Nummer sofort Platz und Art
    (C_Item.GetItemInfoInstant); Stufe, Qualität und Werte nennt erst der Server, nach C_Item.RequestLoadItemDataByID über
    das Ereignis ITEM_DATA_LOAD_RESULT (itemID, success). Blizzards Item:ContinueOnItemLoad nutzt der Lader nicht: Es legt
    Rückrufe in Blizzards Warteliste an (Fund des code-reviewers zu „Taint 4“, Knowledge.lua).

      Core.ItemLoad(ids, opts) → auftrag
          ids   { itemID … } (doppelte und ungültige werden übersprungen)
          opts  perFrame (neue Anfragen je Bild, Standard ItemLoad.PER_FRAME), open (höchstens so viele offen,
                Standard ItemLoad.OPEN_MAX), timeout (Sekunden ohne Antwort, dann „ohne Antwort“, Standard
                ItemLoad.TIMEOUT), onItem = fn(itemID, ok, grund) (grund "cached" | "loaded" | "failed" | "timeout"),
                onDone = fn(stand), owner (Modulname für Fehler)
      auftrag.Cancel(), auftrag.Done() → true, wenn fertig oder abgebrochen, auftrag.Stats() → stand
          stand = { total, done, cached, loaded, failed, timeouts, requested, open, elapsed (Sekunden), rate (Antworten je
                    Sekunde ohne die schon geladenen), firstRate, lastRate (Rate der ersten und der zweiten Hälfte der
                    Anfragen – sinkt sie deutlich, bremst vermutlich der Server), slowest (längste Wartezeit in Sekunden) }
      Core.ItemLoadPump(auftrag) → arbeitet ohne Zeitgeber bis zum Ende (Prüfungen; im Spiel nie nötig)
    Im Kampf pausiert der Lader (weiter über Core.AfterCombat) – kein Ruckeln im Kampf; geschützt ist dabei nichts.
]]

local IL = {}
Core.ItemLoadInfo = IL
IL.PER_FRAME = 10        -- wie die Probe vom 14.11.2026 (docs/archiv/probe-ergebnis-2026-11-14.md: 10 je Bild, 20 offen)
IL.OPEN_MAX = 20
IL.TIMEOUT = 5

local Num = Core.Num
local waiting = {}       -- [itemID] = { auftrag … }, die auf diese Antwort warten

local function Cached(id)
    local C = rawget(_G, "C_Item")
    local fn = type(C) == "table" and C.IsItemDataCachedByID or nil
    if type(fn) ~= "function" then return false end
    local ok, yes = pcall(fn, id)
    return ok and not Core.IsSecret(yes) and yes == true
end

local function Request(id)
    local C = rawget(_G, "C_Item")
    local fn = type(C) == "table" and C.RequestLoadItemDataByID or nil
    if type(fn) == "function" then pcall(fn, id) end
end

local function Rate(n, seconds)
    if not seconds or seconds <= 0 then return nil end
    return math.floor(n / seconds * 10 + 0.5) / 10
end

local function Finish(job, id, ok, reason)
    local t = job.open[id]
    if not t then return end
    job.open[id], job.nOpen = nil, job.nOpen - 1
    local wait = Core.Uptime() - t
    if wait > job.slowest then job.slowest = wait end
    job.done = job.done + 1
    if reason == "timeout" then job.timeouts = job.timeouts + 1
    elseif ok then job.loaded = job.loaded + 1
    else job.failed = job.failed + 1 end
    -- Hälften für die Drossel-Erkennung: Antworten der ersten bzw. zweiten Hälfte der Anfragen
    local half = job.half[id] or 1
    job.halfDone[half] = job.halfDone[half] + 1
    job.halfLast[half] = Core.Uptime()
    if type(job.opts.onItem) == "function" then Core.Try(job.opts.owner, "ItemLoad", job.opts.onItem, id, ok, reason) end
end

local function Stats(job)
    local elapsed = (job.finished or Core.Uptime()) - job.start
    local asked = job.done - job.cached
    local firstSpan = job.halfLast[1] and (job.halfLast[1] - job.start) or nil
    local lastSpan = job.halfLast[2] and job.halfStart and (job.halfLast[2] - job.halfStart) or nil
    return { total = #job.ids, done = job.done, cached = job.cached, loaded = job.loaded, failed = job.failed,
        timeouts = job.timeouts, requested = job.requested, open = job.nOpen, elapsed = elapsed,
        rate = Rate(asked, elapsed), firstRate = Rate(job.halfDone[1], firstSpan), lastRate = Rate(job.halfDone[2], lastSpan),
        slowest = job.slowest }
end

local Step
local function Plan(job)
    local T = rawget(_G, "C_Timer")
    if job.planned or type(T) ~= "table" or type(T.After) ~= "function" then return end
    job.planned = true
    T.After(0, function()
        job.planned = false
        Step(job)
    end)
end

-- Eine Runde: Zeitüberschreitungen, neue Anfragen, Ende. → true, solange Arbeit bleibt
Step = function(job)
    if job.cancelled or job.finished then return false end
    if Core.InCombat() then
        Core.AfterCombat(function() Step(job) end, job, job.opts.owner)
        return true
    end
    local now = Core.Uptime()
    for id, t in pairs(job.open) do
        if now - t >= job.timeout then
            Finish(job, id, false, "timeout")
            local list = waiting[id]
            for i = #(list or {}), 1, -1 do if list[i] == job then table.remove(list, i) end end
        end
    end
    local n = 0
    while n < job.perFrame and job.nOpen < job.openMax and job.pos <= #job.ids do
        local id = job.ids[job.pos]
        job.pos = job.pos + 1
        if job.pos > math.floor(#job.ids / 2) + 1 and not job.halfStart then job.halfStart = Core.Uptime() end
        if Cached(id) then
            job.done, job.cached = job.done + 1, job.cached + 1
            if type(job.opts.onItem) == "function" then Core.Try(job.opts.owner, "ItemLoad", job.opts.onItem, id, true, "cached") end
        else
            job.open[id], job.nOpen, job.requested = Core.Uptime(), job.nOpen + 1, job.requested + 1
            job.half[id] = job.halfStart and 2 or 1
            waiting[id] = waiting[id] or {}
            table.insert(waiting[id], job)
            Request(id)
            n = n + 1
        end
    end
    if job.done >= #job.ids then
        job.finished = Core.Uptime()
        if type(job.opts.onDone) == "function" then Core.Try(job.opts.owner, "ItemLoad", job.opts.onDone, Stats(job)) end
        return false
    end
    Plan(job)
    return true
end

function Core.ItemLoad(ids, opts)
    opts = type(opts) == "table" and opts or {}
    local list, seen = {}, {}
    for _, id in ipairs(type(ids) == "table" and ids or {}) do
        id = not Core.IsSecret(id) and Num(id) or nil
        if id and id > 0 and id == math.floor(id) and not seen[id] then
            seen[id] = true
            list[#list + 1] = id
        end
    end
    local job = { ids = list, pos = 1, open = {}, nOpen = 0, done = 0, cached = 0, loaded = 0, failed = 0, timeouts = 0,
        requested = 0, slowest = 0, start = Core.Uptime(), half = {}, halfDone = { 0, 0 }, halfLast = {}, opts = opts,
        perFrame = Num(opts.perFrame) or IL.PER_FRAME, openMax = Num(opts.open) or IL.OPEN_MAX,
        timeout = Num(opts.timeout) or IL.TIMEOUT }
    local handle = {}
    function handle.Cancel()
        job.cancelled = true
        for id in pairs(job.open) do
            local w = waiting[id]
            for i = #(w or {}), 1, -1 do if w[i] == job then table.remove(w, i) end end
        end
    end
    function handle.Done() return job.cancelled == true or job.finished ~= nil end
    function handle.Stats() return Stats(job) end
    handle.job = job
    Step(job)
    return handle
end

function Core.ItemLoadPump(handle)
    local job = type(handle) == "table" and handle.job
    if not job then return end
    local guard = 0
    while not (job.cancelled or job.finished) and guard < 100000 do
        guard = guard + 1
        job.planned = false
        Step(job)
    end
end

ns.On("ITEM_DATA_LOAD_RESULT", function(_, itemID, success)
    if Core.IsSecret(itemID) then return end
    local list = itemID and waiting[itemID]
    if not list then return end
    waiting[itemID] = nil
    local ok = not Core.IsSecret(success) and success == true
    for _, job in ipairs(list) do
        Finish(job, itemID, ok, ok and "loaded" or "failed")
        if not job.cancelled and not job.finished and job.done >= #job.ids then Step(job) end
    end
end)
