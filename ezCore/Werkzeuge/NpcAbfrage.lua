local Core = ezCore

--[[
    Prüfschritt „npcabfrage“ (22.12.2026): Was liefert der Server zu einer NPC-ID, die der Spieler vielleicht nie
    gesehen hat? Vorarbeit für das Lexikon der zähmbaren Tiere; Antwort des Nutzers auf die Frage nach der Datenquelle,
    wörtlich: „Ja, Prüfschritt“ (ROADMAP-Index). Der Forever-Client führt nur 189 Kreaturen und bei keiner die Familie
    (wago.tools, Creature, wowf) – darum wird gemessen, was eine Abfrage zur Laufzeit hergibt, statt eine fremde Liste
    zu übernehmen (Leitlinien 10 bis 12).

      /ez debug pruefe npcabfrage <npcID>         Tooltip-Abfrage (sofort, nach 0,5 s und 2 s), Modell über
                                                  SetCreature, welche Felder kommen und welche nicht
      /ez debug pruefe npcabfrage ziel            dasselbe mit der echten GUID deines Ziels (mit Spawn-Teil) neben
                                                  der Form ohne Spawn-Teil; lernt Modelldatei und Familie des Ziels
                                                  (nur für diese Sitzung)
      /ez debug pruefe npcabfrage serie <start> [anzahl]   anzahl (Standard 50, höchstens 200) IDs ab start
                                                  nacheinander, Abstand NpcAbfrage.GAP; meldet, wie viele beantwortet,
                                                  die erste und letzte beantwortete ID und die Lücke am Ende

    Gemessen, nicht angenommen (Review vom 22.12.2026): Ob „Zähmbar“ (Blizzards TAMEABLE, TAMEABLE_EXOTIC,
    NOT_TAMEABLE) oder ein Familienname in den Zeilen steht, sucht der Prüfschritt und sagt, in welcher Zeile. Jede
    Messung hat ihren eigenen Modellrahmen (SetUnit und SetCreature stören sich nicht), ohne Eltern und ohne globalen
    Namen, nie gezeigt (kein eigener Rahmen unter UIParent, Leitlinie 1); OnModelLoaded sagt, ob und wann das Modell
    geladen hat. Nur lesen, nichts gespeichert außer der Zuordnung Modelldatei → Familie dieser Sitzung
    (NpcAbfrage.models). Ausgabe nur deutsch (Leitlinie 7, Ausnahme für Diagnose). Gesperrte Werte heißen „gesperrt“.
]]

local Debug = Core.Debug
if not (Debug and Debug.AddCheck) then return end

local NA = {}
Core.NpcAbfrage = NA
NA.GAP = 0.25            -- Sekunden zwischen zwei Abfragen der Serie
NA.WAITS = { 0, 0.5, 2 } -- wann die Tooltip-Abfrage wiederholt wird (Cache?)
NA.MODEL_WAITS = { 0.5, 2 }
NA.SERIES_MAX = 200
NA.models = {}           -- [Modelldatei] = { family, name, npc } aus echten Zielen dieser Sitzung

local function G(name) return rawget(_G, name) end
local function Secret(v) return Core.IsSecret(v) end
local function Plain(v) if Secret(v) then return nil end return v end
local function Show(v)
    if Secret(v) then return "gesperrt" end
    if v == nil then return "nichts" end
    return tostring(v)
end
local function Sec(s) return (tostring(s):gsub("%.", ",")) end      -- „0,5“ wie in den Spielschritten

-- Leser der Zeilen aus ezCore (Wissen/NpcInfo.lua, Core.NpcInfo) – eine Stelle für Prüfschritt und Lexikon
local NI = Core.NpcInfo or {}
NA.Link, NA.Query, NA.Fields = NI.Link, NI.Query, NI.Fields
local Placeholder = NI.Placeholder or function(text) return text == nil or text == "" end

local function Report(out, label, q, why)
    if not q then return out(label, why or "keine Antwort") end
    out(label, ("%d Zeilen, Typ %s, %s ms"):format(#q.lines, Show(q.type), Show(q.ms)))
    for i, text in ipairs(q.lines) do
        if i > 6 then out("  …", ("%d weitere Zeilen"):format(#q.lines - 6)) break end
        out(("  Zeile %d"):format(i), text)
    end
end

local function FieldsReport(out, q)
    if not q or #q.lines == 0 then return out("Felder", "keine Zeilen – nichts zu sichern") end
    local f = NA.Fields(q.lines)
    out("Name", f.name or "keiner (leer oder Platzhalter)")
    out("Stufe", f.levelLine and (Show(f.level) .. (" (Zeile %d: „%s“)"):format(f.levelAt, f.levelLine)) or "nicht gefunden")
    out("Elite (in der Stufenzeile)", f.levelLine and tostring(f.elite) or "–")
    out("Titel", Show(f.title))
    out("Zähmbar (Blizzards Text)", f.tame and ("%s in Zeile %d"):format(f.tame, f.tameAt) or "nicht gefunden")
    out("Familienname", f.family and ("%s in Zeile %d"):format(f.family, f.familyAt) or "nicht gefunden")
    out("Fundort", "steht nie im Tooltip einer NPC-ID (kommt aus Questie bzw. eigenen Sichtungen)")
end

-- eigener unsichtbarer Modellrahmen je Messung (ohne Eltern, ohne Namen; je Schlüssel einmal je Sitzung)
local frames = {}
local function Model(key)
    if frames[key] == nil then
        local ok, frame = pcall(G("CreateFrame"), "PlayerModel")
        frames[key] = ok and type(frame) == "table" and frame or false
        local m = frames[key]
        if m then
            if m.SetSize then m:SetSize(64, 64) end
            if m.Hide then m:Hide() end
            if m.SetScript then
                pcall(m.SetScript, m, "OnModelLoaded", function(self)
                    local clock = G("debugprofilestop")
                    self.ezLoaded = type(clock) == "function" and clock() or true
                end)
            end
        end
    end
    return frames[key] or nil
end
NA.Model = Model

local function Ask(m, method)
    if type(m[method]) ~= "function" then return nil end
    local ok, value = pcall(m[method], m)
    return ok and Plain(value) or nil
end

local function ModelInfo(m) return Ask(m, "GetModelFileID"), Ask(m, "GetDisplayInfo") end

local function Loaded(m)
    if not m.ezLoaded then return "nicht gemeldet" end
    if m.ezLoaded == true or not m.ezStart then return "ja" end
    return ("ja, nach %d ms"):format(math.floor(m.ezLoaded - m.ezStart + 0.5))
end

local function Start(m)
    local clock = G("debugprofilestop")
    m.ezLoaded, m.ezStart = nil, type(clock) == "function" and clock() or nil
end

local function Later(seconds, fn)
    local timer = G("C_Timer")
    if seconds <= 0 or not (timer and timer.After) then return fn() end
    timer.After(seconds, function() Core.Try(Core.name, "npcabfrage", fn) end)
end

-- Tooltip zu drei Zeitpunkten
local function Tooltip(out, link, label)
    for _, wait in ipairs(NA.WAITS) do
        Later(wait, function()
            local q, why = NA.Query(link)
            Report(out, ("%s nach %s s"):format(label, Sec(wait)), q, why)
            if wait == NA.WAITS[#NA.WAITS] then FieldsReport(out, q) end
        end)
    end
end

-- Modell über SetCreature in seinem eigenen Rahmen
local function Creature(out, npc, label)
    if not npc then return out("Modell " .. label, "keine NPC-ID (Spieler oder gesperrt)") end
    local m = Model("creature:" .. label)
    if not (m and m.SetCreature) then return out("Modell " .. label, "PlayerModel bzw. SetCreature fehlt") end
    -- der Rahmen je Messung bleibt: ohne Leeren nannte er für 999999 noch die 785 des Winterwolfs davor (Spieltest 22.12.2026)
    if m.ClearModel then pcall(m.ClearModel, m) end
    Start(m)
    local ok, err = pcall(m.SetCreature, m, npc)
    out(("Modell %s: SetCreature(%d)"):format(label, npc), ok and "aufgerufen" or ("Fehler: " .. tostring(err)))
    for _, wait in ipairs(NA.MODEL_WAITS) do
        Later(wait, function()
            local file, display = ModelInfo(m)
            out(("Modell %s nach %s s"):format(label, Sec(wait)), ("Modelldatei %s, Anzeige %s, geladen %s"):format(Show(file),
                Show(display), Loaded(m)))
            if wait == NA.MODEL_WAITS[#NA.MODEL_WAITS] and file then
                local known = NA.models[file]
                out("Familie über das Modell", known and ("%s (gelernt an %s)"):format(tostring(known.family), tostring(known.name))
                    or "unbekannt – erst ein echtes Tier mit dieser Modelldatei ins Ziel nehmen (npcabfrage ziel)")
            end
        end)
    end
end

local function One(out, npc, link, label)
    Tooltip(out, link, label)
    Creature(out, npc, label)
end

local function Target(out)
    local guid = Core.Call(G("UnitGUID"), "target")
    if Core.IsSecret(guid) then return out("Ziel-GUID", "gesperrt") end
    if type(guid) ~= "string" then return out("Ziel", "keins") end
    local npc = Core.NpcID and Core.NpcID(guid)
    out("Ziel-GUID", guid)
    out("NPC-ID", Show(npc))
    -- Familie über das Modell lernen: Modelldatei des Ziels (eigener Rahmen, SetUnit) neben UnitCreatureFamily
    local fam = Core.Call(G("UnitCreatureFamily"), "target")
    local m = Model("unit")
    if m and m.SetUnit then
        Start(m)
        pcall(m.SetUnit, m, "target")
        Later(0.5, function()
            local file = ModelInfo(m)
            if file and not Secret(fam) and fam then
                NA.models[file] = { family = fam, name = Plain(Core.Call(G("UnitName"), "target")), npc = npc }
            end
            out("Modelldatei des Ziels (SetUnit) und Familie", ("%s: %s, geladen %s"):format(Show(file), Show(fam), Loaded(m)))
            local n = 0
            for _ in pairs(NA.models) do n = n + 1 end
            out("gelernte Zuordnungen dieser Sitzung", n)
        end)
    else
        out("Modell des Ziels", "PlayerModel bzw. SetUnit fehlt")
    end
    One(out, npc, "unit:" .. guid, "mit Spawn-Teil")
    if npc then One(out, npc, NA.Link(npc), "ohne Spawn-Teil") end
end

-- Auswertung einer Serie: { [i] = Zeilen beim ersten Mal }, { [i] = q beim zweiten Mal } → Zahlen und Grenzen
function NA.SeriesSummary(start, count, first, second)
    local s = { count = count, direct = 0, answered = 0, named = 0, tail = 0 }
    for i = 0, count - 1 do
        if (first[i] or 0) > 0 then s.direct = s.direct + 1 end
        local q = second[i]
        if q and #q.lines > 0 then
            s.answered = s.answered + 1
            s.firstId = s.firstId or (start + i)
            s.lastId = start + i
            if not Placeholder(q.lines[1]) then s.named = s.named + 1 end
        end
    end
    s.tail = s.lastId and (start + count - 1 - s.lastId) or count
    return s
end

local function Series(out, start, count)
    count = math.min(math.max(count or 50, 1), NA.SERIES_MAX)
    out("Serie", ("%d IDs ab %d, Abstand %s – dauert etwa %s"):format(count, start, Core.Seconds(NA.GAP, 2),
        Core.Seconds(math.ceil(count * NA.GAP + 2))))
    local first, second = {}, {}
    for i = 0, count - 1 do
        Later(i * NA.GAP, function()
            local q = NA.Query(NA.Link(start + i))
            first[i] = q and #q.lines or 0
        end)
    end
    -- zweiter Durchgang: was kam nach der ersten Anfrage aus dem Cache?
    Later(count * NA.GAP + 2, function()
        for i = 0, count - 1 do second[i] = NA.Query(NA.Link(start + i)) end
        local s = NA.SeriesSummary(start, count, first, second)
        out("beim ersten Mal mit Zeilen", ("%d von %d"):format(s.direct, count))
        out("beim zweiten Mal mit Zeilen", ("%d von %d (mit Namen %d)"):format(s.answered, count, s.named))
        out("erste und letzte beantwortete ID", s.firstId and ("%d bis %d"):format(s.firstId, s.lastId) or "keine")
        out("ohne Antwort am Ende der Serie (Drosselung oder Lücke)", ("%d IDs"):format(s.tail))
    end)
end

-- Zusatz lesen: "<npcID>", "ziel", "serie <start> [anzahl]", "creature-…" (eine GUID; der Befehl ist kleingeschrieben,
-- der Hex-Teil kommt klein an – ob der Client das annimmt, zeigt die Antwort)
function NA.Parse(args)
    args = Core.Trim(type(args) == "string" and args or "")
    if args == "ziel" or args == "target" then return "target" end
    local start, count = args:match("^serie%s+(%d+)%s*(%d*)$")
    if start then return "series", tonumber(start), tonumber(count) end
    if args:match("^creature%-") then return "guid", ("C" .. args:sub(2)) end
    local npc = tonumber(args:match("^(%d+)$") or "")
    if npc then return "npc", npc end
    return nil
end

Debug.AddCheck("npcabfrage", {
    title = "Server-Abfrage einer NPC-ID: Tooltip (Cache?), Modell, welche Felder kommen, Serie für die Grenze",
    combat = true,
    run = function(out, args)
        local kind, a, b = NA.Parse(args)
        if kind == "npc" then
            out("NPC-ID", a)
            One(out, a, NA.Link(a), "Tooltip")
        elseif kind == "target" then
            Target(out)
        elseif kind == "series" then
            Series(out, a, b)
        elseif kind == "guid" then
            out("GUID", a)
            One(out, Core.NpcID and Core.NpcID(a), "unit:" .. a, "GUID")
        else
            out("Aufruf", "/ez debug pruefe npcabfrage <npcID> | ziel | serie <start> [anzahl] | <Creature-GUID>")
        end
    end,
})
