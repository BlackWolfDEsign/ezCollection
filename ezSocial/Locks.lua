local _, ns = ...
local L = ns.L
local Core = ezCore

--[[
    Gesperrte Instanzen markieren (Vollprüfung V-081): in „Durchsuchen“ (GroupFinder.lua), im Auswahlmenü
    „Aktivität“ (GroupFinder.lua) und im Reiter „Aus dem Chat“ (ChatTab.lua). Immer an (bis 19.11.2026 Schalter finderLocked).

    Die Sperren führt ezCore (Core.Lockouts – dieselben Daten wie Blizzards Schlachtzugsinformationen, hier nur die
    des gespielten Charakters); welche Instanz zu einer Aktivität gehört, sagt die Dungeon-Tabelle von ezCore
    (Core.Dungeons, Schlüssel = Instanz-ID aus der Aktivität). ezSocial hat keine eigene Liste, fragt den Server
    nicht selbst und zeichnet neu, wenn ezCore LOCKOUTS_CHANGED meldet – auch, wenn eine Sperre abläuft: den Ablauf
    meldet ezCore selbst (LOCKOUTS_CHANGED mit Grund "expired", Wecker Lockouts.ArmExpiry, Fähigkeit lockoutExpiry;
    Welle 23). Bis dahin stellte ezSocial dafür einen eigenen Wecker (Locks.Arm), der damit entfallen ist.

    Blizzards Sperrliste nennt die Instanz nur beim Namen. Verglichen wird deshalb mit allen Namen, unter denen
    die Instanz bekannt ist: Blizzards Name der Instanz-Karte (GetRealZoneText(Instanz-ID) – derselbe Name wie in
    den Schlachtzugsinformationen), der Name aus der Dungeon-Tabelle und die Namen der Flügel. Passt keiner,
    bleibt die Markierung weg (wie bisher). Nennt die Aktivität eine Schwierigkeit, zählt nur eine Sperre
    derselben Schwierigkeit (oder eine ohne Angabe).
]]

local Locks = {}
ns.Locks = Locks

local MARK_RGB = { 1, 0.3, 0.3 }
Locks.RGB = MARK_RGB

local function Text(value)
    value = Core.Plain(value)
    if type(value) == "string" and value ~= "" then return value end
    return nil
end

local function Service()
    local service = Core.Lockouts
    if type(service) == "table" and type(service.IsLocked) == "function" and type(service.List) == "function" then
        return service
    end
    return nil
end

-- ezCore führt die Sperren (immer an seit der Prüfung der Einstellungen vom 19.11.2026, Nr. 26: „gesperrt“ schützt vor
-- vergeblichem Anschreiben; vorher Schalter finderLocked).
function Locks.Enabled()
    return Service() ~= nil
end

-- Hat der gespielte Charakter überhaupt eine laufende Sperre? (Meist nicht – dann ist jede Suche unnötig.)
function Locks.Any()
    return Locks.Enabled() and #Service().List() > 0
end

-- Eintrag der Dungeon-Tabelle zu einer Kennung (Instanz-ID), sonst nil.
local function DungeonEntry(key)
    if Core.IsSecret(key) then return nil end
    if type(key) == "table" then return key end
    if key == nil or key == false then return nil end
    local ok, entry = pcall(Core.Dungeons.Get, key)
    if ok and type(entry) == "table" then return entry end
    return nil
end

-- Namen, unter denen Blizzards Sperrliste die Instanz eines Eintrags führen kann (ohne Doppelte).
function Locks.Names(entry)
    local names, seen = {}, {}
    local function Add(name)
        name = Text(name)
        local low = name and name:lower()
        if low and not seen[low] then
            seen[low] = true
            names[#names + 1] = name
        end
    end
    if type(entry) ~= "table" then return names end
    local mapID = Core.Num(entry.mapID)
    if mapID and mapID > 0 then Add(Core.Call(rawget(_G, "GetRealZoneText"), mapID)) end
    Add(entry.name)
    for _, wing in ipairs(type(entry.wings) == "table" and entry.wings or {}) do
        if type(wing) == "table" then
            Add(wing.name)
            Add(wing.short)
        end
    end
    return names
end

-- Sperre für einen Namen; mit Schwierigkeit zählt nur dieselbe oder eine Sperre ohne Angabe.
local function Find(service, name, diff)
    if diff then
        local lock = service.IsLocked(name, nil, diff)
        if lock then return lock end
        lock = service.IsLocked(name)
        if lock and lock.diffId == nil then return lock end
        return nil
    end
    return service.IsLocked(name)
end

-- Sperre des gespielten Charakters für einen Dungeon (Eintrag der Dungeon-Tabelle oder dessen Kennung), sonst nil.
-- diff: Schwierigkeit der Aktivität (Blizzards Kennung), wenn sie eine nennt.
function Locks.OfDungeon(entry, diff)
    if not Locks.Any() then return nil end
    local service = Service()
    entry = DungeonEntry(entry)
    if not entry then return nil end
    for _, name in ipairs(Locks.Names(entry)) do
        local lock = Find(service, name, diff)
        if lock then return lock end
    end
    return nil
end

-- Sperre für eine Aktivität der Gruppensuche (Kennung oder Info-Tabelle von C_LFGList.GetActivityInfoTable).
-- Gesperrte Kennung, Tabelle oder Felder: keine Sperre (Leitlinie 6).
function Locks.OfActivity(activity)
    if Core.IsSecret(activity) or not Locks.Any() then return nil end
    local info = activity
    if type(info) ~= "table" then
        info = C_LFGList and Core.Call(C_LFGList.GetActivityInfoTable, activity) or nil
    end
    if Core.IsSecret(info) or type(info) ~= "table" then return nil end
    local mapID = Core.Num(Core.Peek(info, "mapID"))
    if not (mapID and mapID > 0) then return nil end
    local diff = Core.Num(Core.Peek(info, "difficultyID"))
    if diff and diff <= 0 then diff = nil end
    -- Instanz nicht in der Dungeon-Tabelle: mit den Namen der Aktivität selbst vergleichen
    local fullName = Text(Core.Peek(info, "fullName"))
    local entry = DungeonEntry(mapID)
        or { mapID = mapID, name = fullName, wings = { { name = fullName, short = Text(Core.Peek(info, "shortName")) } } }
    return Locks.OfDungeon(entry, diff)
end

-- Eine gesperrte Liste (Blizzard sperrt activityIDs der Suchergebnisse während einer Begegnung, in M+ und im PvP-Match)
-- und gesperrte Einträge zählen nicht; scheitert das Lesen der Liste, bleibt sie leer (Leitlinie 6, Spielfehler vom
-- 20.12.2026: „bad argument #1 to 'ipairs' (table expected, got secret)“).
local function Collect(list, lookup)
    local locks, seen = {}, {}
    if Core.IsSecret(list) or type(list) ~= "table" then return locks end
    local items = {}
    if not pcall(function() for _, item in ipairs(list) do items[#items + 1] = item end end) then return locks end
    for _, item in ipairs(items) do
        local lock = not Core.IsSecret(item) and lookup(item) or nil
        if lock and not seen[lock] then
            seen[lock] = true
            locks[#locks + 1] = lock
        end
    end
    return locks
end

-- Sperren zu mehreren Aktivitäten bzw. Dungeons (jede Sperre einmal); leere Liste ohne Sperre.
function Locks.OfActivities(activityIDs) return Collect(activityIDs, Locks.OfActivity) end
function Locks.OfDungeons(keys) return Collect(keys, Locks.OfDungeon) end

-- Der Zusatz hinter einem Namen: „(gesperrt)“ in Rot.
function Locks.Mark()
    return Core.ColorCode(MARK_RGB[1], MARK_RGB[2], MARK_RGB[3]) .. "(" .. L.LOCKED .. ")|r"
end

-- Steht der Zusatz schon im Text? (Ein Menüeintrag wird bei jedem Öffnen neu beschriftet.)
function Locks.HasMark(text)
    return type(text) == "string" and text:find("(" .. L.LOCKED .. ")", 1, true) ~= nil
end

-- Sekunden bis zum Zurücksetzen (0, wenn abgelaufen oder unbekannt).
function Locks.Left(lock, now)
    local resetAt = type(lock) == "table" and Core.Num(lock.resetAt) or nil
    if not resetAt then return 0 end
    return math.max(0, resetAt - (now or time()))
end

-- „Gesperrt: Der Geschmolzene Kern (40 Spieler) – noch 2 Tage 3 Std.“
function Locks.Line(lock, now)
    local name = tostring(lock.name)
    local diff = Text(lock.diff)
    if diff then name = L.LOCKED_NAME_DIFF:format(name, diff) end
    return L.LOCKED_LINE:format(name, Core.TimeLeft(Locks.Left(lock, now)))
end

-- Die Sperren aus einer Liste, die noch laufen.
local function Running(locks, now)
    local running = {}
    for _, lock in ipairs(type(locks) == "table" and locks or {}) do
        if type(lock) == "table" and Locks.Left(lock, now) > 0 then running[#running + 1] = lock end
    end
    return running
end

local function Lines(tooltip, running, now)
    for _, lock in ipairs(running) do
        tooltip:AddLine(Locks.Line(lock, now), MARK_RGB[1], MARK_RGB[2], MARK_RGB[3], true)
        local done, total = Core.Num(lock.done), Core.Num(lock.total)
        if done and total and total > 0 then
            Core.TipLine(tooltip, L.LOCKED_BOSSES:format(done, total), "highlight")
        end
    end
    Core.TipLine(tooltip, L.LOCKED_SOURCE, "hint", true)   -- Quelle grau (Rollen, Gesamtreview T9-6)
end

-- Zeilen in einen Tooltip, der schon einen Titel hat (Nachricht im Reiter „Aus dem Chat“): je Sperre Name und
-- Restzeit (dazu besiegte Bosse), am Ende einmal die Quelle. → false, wenn keine der Sperren mehr läuft
-- (dann kommt keine Zeile dazu).
function Locks.AddLines(tooltip, locks)
    local now = time()
    local running = Running(locks, now)
    if #running == 0 then return false end
    Lines(tooltip, running, now)
    return true
end

-- Ein ganzer Tooltip: Titel, dann die Zeilen wie Locks.AddLines.
-- → false, wenn keine der Sperren mehr läuft (dann bleibt der Tooltip leer).
function Locks.FillTooltip(tooltip, locks, title)
    local now = time()
    local running = Running(locks, now)
    if #running == 0 then return false end
    Core.TipLine(tooltip, Text(title) or L.LOCKED_TITLE, "highlight")
    Lines(tooltip, running, now)
    return true
end

-- Alles neu zeichnen, was Sperren zeigt: die Liste „Durchsuchen“ und der Reiter „Aus dem Chat“ (das Menü
-- „Aktivität“ baut Blizzard bei jedem Öffnen neu).
function Locks.Redraw()
    if ns.Finder then ns.Finder.Refresh() end
    if ns.ChatTab then ns.ChatTab.Refresh() end
end

---------------------------------------------------------------------------
-- Neu zeichnen, wenn ezCore eine Änderung meldet
---------------------------------------------------------------------------

-- LOCKOUTS_CHANGED (charKey, grund): neu gelesen (grund nil) oder eine Sperre abgelaufen (grund "expired", ezCore
-- meldet das selbst). Markiert wird nur, was den gespielten Charakter sperrt – läuft die Sperre eines Twinks ab,
-- bleibt alles, wie es ist. → true, wenn neu gezeichnet wurde.
function Locks.OnChanged(charKey, reason)
    if reason == "expired" and charKey ~= nil and charKey ~= Core.charKey then return false end
    ns.Try("Locks", Locks.Redraw)
    return true
end

Core.Listen("LOCKOUTS_CHANGED", function(charKey, reason) Locks.OnChanged(charKey, reason) end, "ezSocial")

-- Einen Schalter für die Sperren gibt es nicht mehr (Prüfung der Einstellungen vom 19.11.2026); neu gezeichnet wird
-- bei LOCKOUTS_CHANGED (oben).

---------------------------------------------------------------------------
-- Prüfschritt „sperren“ (/ez debug pruefe sperren; Prüfung vom 05.12.2026, P3-ezSocial-10): ersetzt die beiden /run-Zeilen
-- in Punkt 33 von „Im Spiel prüfen“ (Sperrliste und eine Aktivität, deren Nummer man selbst eintippen musste). Liest nur:
-- die Sperren des Charakters aus ezCores Dienst und zu jeder Aktivität der offenen Suche in „Durchsuchen“ genau die
-- Angaben, mit denen Locks.OfActivity zuordnet. Ausgabe deutsch (Diagnose).
---------------------------------------------------------------------------

Locks.REPORT_MAX = 12   -- höchstens so viele Aktivitäten (die Ausgabe geht in den Chat)

-- Aktivitäten der offenen Suche: die der Ergebnisse (C_LFGList.GetFilteredSearchResults, dieselbe Liste wie Blizzards
-- LFGBrowseMixin:UpdateResultList) und die im Menü „Aktivität“ gewählten (LFGBrowseFrame.ActivityDropdown.selectedValues,
-- nur gelesen) – so zählt eine Suche auch ohne Treffer. Jede einmal, in dieser Reihenfolge.
-- GetSearchResultInfo ist während einer Begegnung, in M+ und im PvP-Match gesperrt (SecretInChatMessagingLockdown,
-- LFGListInfoDocumentation.lua), der Prüfschritt läuft auch dann: gesperrte Ergebnisse werden übersprungen und gezählt
-- (Leitlinie 6: zuerst Core.IsSecret, Felder über Core.Peek), statt den ganzen Prüfschritt abzubrechen.
-- → Liste der Kennungen und die Zahl der übersprungenen gesperrten Ergebnisse; nil, wenn „Durchsuchen“ zu ist
function Locks.SearchActivities()
    local frame = rawget(_G, "LFGBrowseFrame")
    if type(frame) ~= "table" or type(frame.IsShown) ~= "function" or not Core.Flag(frame:IsShown(), false) then return nil end
    local ids, seen, locked = {}, {}, 0
    local function Add(id)
        id = Core.Num(id)
        if id and id > 0 and not seen[id] then
            seen[id] = true
            ids[#ids + 1] = id
        end
    end
    -- Jede Kennung einer Liste, die gesperrt sein kann. → false, wenn die Liste gesperrt ist oder das Lesen scheitert
    local function AddEach(list)
        if Core.IsSecret(list) then return false end
        if type(list) ~= "table" then return true end
        return (pcall(function() for _, id in ipairs(list) do Add(id) end end))
    end
    local api = rawget(_G, "C_LFGList")
    if type(api) == "table" then
        local _, results = Core.Call(api.GetFilteredSearchResults)
        if not Core.IsSecret(results) and type(results) == "table" then
            for _, resultID in ipairs(results) do
                local info = Core.Call(api.GetSearchResultInfo, resultID)
                if Core.IsSecret(info) then
                    locked = locked + 1
                elseif type(info) == "table" and not AddEach(Core.Peek(info, "activityIDs")) then
                    locked = locked + 1
                end
            end
        end
    end
    AddEach(Core.Peek(Core.Peek(frame, "ActivityDropdown"), "selectedValues"))
    return ids, locked
end

-- Ausgabe des Prüfschritts. → Zahl der gezeigten Aktivitäten (nil, wenn „Durchsuchen“ zu ist)
function Locks.Report(out)
    local service = Service()
    if not service then
        out("ezCores Sperren (Core.Lockouts)", "fehlen")
        return nil
    end
    local list = service.List()
    out("Sperren des Charakters (Core.Lockouts.List)", #list)
    for i, lock in ipairs(list) do
        out("  Sperre " .. i, tostring(lock.name) .. " – Schwierigkeit " .. tostring(lock.diff) .. " (" .. tostring(lock.diffId) .. ")")
    end
    if type(service.NextExpiry) == "function" then
        out("nächster Ablauf in Sekunden (Core.Lockouts.NextExpiry)", (service.NextExpiry()))
    end
    local ids, locked = Locks.SearchActivities()
    if not ids then
        out("Durchsuchen", "zu – erst „Gruppe suchen“ » „Durchsuchen“ öffnen und nach dem Dungeon suchen")
        return nil
    end
    out("Aktivitäten der Suche", #ids)
    if locked and locked > 0 then
        out("gesperrte Suchergebnisse (C_LFGList.GetSearchResultInfo, übersprungen)", locked)
    end
    local api = rawget(_G, "C_LFGList")
    local shown = math.min(#ids, Locks.REPORT_MAX)
    for i = 1, shown do
        local id = ids[i]
        local info = type(api) == "table" and Core.Call(api.GetActivityInfoTable, id) or nil
        if not Core.IsSecret(info) and type(info) == "table" then
            local mapID = Core.Num(info.mapID)
            out("Aktivität " .. id, info.fullName)
            out("  mapID", info.mapID)
            out("  difficultyID", info.difficultyID)
            out("  Name der Instanz (GetRealZoneText)", mapID and mapID > 0 and Core.Call(rawget(_G, "GetRealZoneText"), mapID) or nil)
            local lock = Locks.OfActivity(info)
            out("  Sperre laut ezSocial (Locks.OfActivity)", lock and Locks.Line(lock) or "keine")
        else
            out("Aktivität " .. id, "keine Angaben (C_LFGList.GetActivityInfoTable)")
        end
    end
    if #ids > shown then out("weitere Aktivitäten", #ids - shown) end
    return shown
end
if Core.Debug and Core.Debug.AddCheck then
    Core.Debug.AddCheck("sperren", {
        owner = "ezSocial", combat = true,
        title = "Gesperrte Instanzen: Sperren und die Aktivitäten der Suche in „Durchsuchen“",
        run = function(out) Locks.Report(out) end,
    })
end
