local ADDON, ns = ...
local Core = ezCore

--[[
    Prüfschritt „lexikon“ (22.12.2026): Gibt es die Tiere des Lexikons in Forever? Wunsch des Nutzers, wörtlich: „kannst
    du unsere daten nicht nochmals gegen eine oder mehrere sichere informationsquellen prüfen?“; der Bericht kommt über
    ein Kopierfeld (Nutzer: „Kopierfeld im Spiel (Empfohlen)“, ROADMAP-Index) – die Datei unter WTF wird nicht gelesen.
    Der Forever-Server ist die sicherste Quelle für „gibt es das hier“: je NPC-ID die Tooltip-Abfrage (Core.NpcInfo),
    bis zu dreimal (der Server antwortet meist erst beim zweiten Abruf); gelesen werden Name, Art, „Zähmbar“ bzw.
    „Nicht zähmbar“ und ein Familienname, wenn eine Zeile ihn nennt.

      /ez debug pruefe lexikon familie <ID>     alle Tiere einer Familie im Lexikon (auch ausgeblendete)
      /ez debug pruefe lexikon gebiet <Name>    alle Tiere eines Gebiets (Teil des Namens genügt)
      /ez debug pruefe lexikon ids <a,b,c …>    genau diese NPC-IDs (etwa Widersprüche aus tools/familien_abgleich.lua)
      /ez debug pruefe lexikon alle [von-bis]   alle Tiere des Lexikons, wahlweise nur der Teil von-bis (Bericht kürzer)
      /ez debug pruefe lexikon stopp            hält einen laufenden Lauf an (wie der Knopf „Stopp“)

      /ez debug pruefe lexikon alles            alles für ezCollection: der Server-Abgleich in ezCore (Core.ServerCheck,
                                                Teile „lexikon“ und „selten“ von hier, weitere aus anderen Modulen)
      /ez debug pruefe lexikon zeigen [n]       zeigt den Bericht (Teil n) wieder

    Jede Auswahl läuft über den Server-Abgleich in ezCore (ezCore/Werkzeuge/ServerAbgleich.lua): ein Lauf zur Zeit,
    Takt, Wiederholungen, Kampfpause, fortsetzbar nach /reload, Fenster mit Stand und Bericht in Teilen (Nutzer am
    22.12.2026: „Kann die Ausgabe statt im Chat direkt im Fenster zum kopieren landen/aufgehen?“ und „bevor ich das für
    alle befehle mache: kannst du mir nicht einen befehl erstellen womit ich ALLES interessante für ez von den servern
    abfragen kann?“).

    Quelle von P.CLASSIC_WIND (Teil „windnattern“): Windnattern, die beide Classic-Datenbanken als zähmbar führen
    (CMaNGOS classic-db, VMaNGOS db-89a0aef), das Lexikon aber nicht kennt – Abgleich mit tools/familien_abgleich.lua am
    22.12.2026; nur IDs, eigene Liste (Leitlinie 10). Ob es sie in Forever gibt, sagt erst der Server (Auftrag über den
    Orchestrator: „in den Lauf über alles mit auf“).

    Bericht (kompakt, zum Einfügen in den Chat; tools/familien_abgleich.lua --server=<Datei> liest ihn):
      EZLEX1;<Build>;<Sprache>;<Auswahl>;<Anzahl>
      <NPC-ID>;<Antwort>;<Art>;<Zähmbar>;<Familie laut Zeile>;<Vermutung>;<Familie im Lexikon>;<Name>
        Antwort: 1 = der Server nennt einen Namen, 0 = nach allen Abrufen keine Antwort (heißt nicht sicher „gibt es
        nicht“ – das Werkzeug wertet erst eine 0 in mehreren Berichten so); Zähmbar: Z zähmbar, N nicht zähmbar, - keine
        Zeile dazu; leere Felder „-“.
    Nur lesen; gespeichert wird nur der Stand des Laufs (ezCoreDB.serverCheck). Ausgabe nur deutsch (Leitlinie 7, Ausnahme für Diagnose).
]]

local Debug = Core.Debug
local P = {}
ns.Pruefung = P
P.MAX = 3000             -- höchstens so viele IDs je Lauf
P.TAG = "EZLEX1"

local function Plain(v) if Core.IsSecret(v) or v == nil then return nil end return v end
-- ein Feld ohne Trenner (; und Zeilenumbruch fallen weg)
local function Field(v)
    v = Plain(v)
    if v == nil or v == "" then return "-" end
    return (tostring(v):gsub("[;\r\n]", " "))
end

-- Auswahl lesen → art, wert[, von, bis]
function P.Parse(args)
    args = Core.Trim(type(args) == "string" and args or "")
    local fam = args:match("^familie%s+(%d+)$")
    if fam then return "familie", tonumber(fam) end
    local zone = args:match("^gebiet%s+(.+)$")
    if zone then return "gebiet", zone end
    local list = args:match("^ids%s+(.+)$")
    if list then
        local ids = {}
        for id in list:gmatch("%d+") do ids[#ids + 1] = tonumber(id) end
        if #ids > 0 then return "ids", ids end
    end
    if args == "alle" then return "alle" end
    local a, b = args:match("^alle%s+(%d+)%s*%-%s*(%d+)$")
    if a then return "alle", nil, tonumber(a), tonumber(b) end
    if args == "stopp" or args == "stop" then return "stopp" end
    local show = args:match("^zeigen%s*(%d*)$")
    if show then return "zeigen", tonumber(show) end
    if args == "alles" then return "alles" end
    return nil
end

-- Kleinschreibung auch für Umlaute: Questies Fold, sonst die von ezCore (TameWords, Leitlinie 2)
local function Fold(s)
    local Q = Core.Sources and Core.Sources.Questie
    if Q and Q.Fold then return Q.Fold(s) end
    local W = Core.TameWords
    if W and W.Fold then return W.Fold(s) end
    return tostring(s):lower()
end

-- NPC-IDs der Auswahl aus dem Lexikon (alle Einträge, auch die die Optionen ausblenden) → Liste, sortiert; families
-- [ID] = Familie laut Lexikon (für die Spalte „Familie im Lexikon“)
function P.Ids(kind, value, from, to)
    local X = ns.TameLexicon
    local ids, seen, families = {}, {}, {}
    local function Put(id, fam) if id and not seen[id] then seen[id] = true ids[#ids + 1] = id families[id] = fam end end
    local entries = X and X.Entries and X.Entries() or {}
    local famOf = {}
    for _, e in ipairs(entries) do if e.npc then famOf[e.npc] = e.family end end
    if kind == "ids" then
        for _, id in ipairs(value) do Put(id, famOf[id]) end
        return ids, families
    end
    local want = kind == "gebiet" and Fold(value) or nil
    for _, e in ipairs(entries) do
        local ok = kind == "alle"
        if kind == "familie" then ok = e.family == value end
        if want then for _, z in ipairs(e.zones or {}) do if Fold(z):find(want, 1, true) then ok = true end end end
        if ok then Put(e.npc, e.family) end
    end
    table.sort(ids)
    if from then
        local part = {}
        for i = math.max(1, from), math.min(#ids, to or #ids) do part[#part + 1] = ids[i] end
        ids = part
    end
    return ids, families
end

-- Antwort lesen → Felder mit Namen | nil (keine Zeilen oder nur Platzhalter wie „Daten werden abgerufen“)
local function Answer(q)
    local NI = Core.NpcInfo
    if not (q and #q.lines > 0 and NI and NI.Fields) then return nil end
    local f = NI.Fields(q.lines)
    if not (f and f.name) then return nil end
    return f
end

local TAME = { TAMEABLE = "Z", TAMEABLE_EXOTIC = "Z", NOT_TAMEABLE = "N" }
-- eine Zeile des Berichts; f = Answer(…) oder nil, fam = Familie im Lexikon
function P.Line(id, q, fam)
    local f = type(q) == "table" and q.lines == nil and q or Answer(q)
    if not f then return ("%d;0;-;-;-;-;%s;-"):format(id, Field(fam)) end
    local guess = Core.Tame and Core.Tame.GuessFamily and Core.Tame.GuessFamily(f.name) or nil
    return ("%d;1;%s;%s;%s;%s;%s;%s"):format(id, Field(f.kind), TAME[f.tame] or "-", Field(f.family), Field(guess),
        Field(fam), Field(f.name))
end

function P.Header(kind, value, n)
    local what = kind
    if kind == "familie" or kind == "gebiet" then what = kind .. " " .. tostring(value) end
    if kind == "ids" then what = "ids" end
    return Core.ServerCheck.Header(P.TAG, what, n)
end

-- Teile für den Server-Abgleich in ezCore (Core.ServerCheck, „/ez debug pruefe server alles“): die zähmbaren Tiere des
-- Lexikons und die seltenen Gegner laut Questie und eigener Sichtung (nur die IDs; Fundorte bleiben Entdecker-Wissen)
-- Die Ränge aller NPC-IDs laut Questie liest P.RareIds in Scheiben (Core.ServerCheck.Sliced, wie Rares.lua; Review vom
-- 22.12.2026) und merkt die Liste für die Sitzung; bis dahin → nil, "pending"
function P.RareIds()
    local Q = Core.Sources and Core.Sources.Questie
    local SC = Core.ServerCheck
    local found, why = SC.Sliced("selten", function()
        if not SC.FromQuestie then return Q and Q.NpcIds and Q.NpcIds() or {} end
        return SC.FromQuestie(function(q) return q.NpcIds and q.NpcIds() end)
    end, function(id)
        local rank = Q and Q.NpcRank and Q.NpcRank(id)
        return rank ~= nil and Q.RARE_RANKS ~= nil and Q.RARE_RANKS[rank] == true
    end)
    if not found then return nil, why end
    local ids, seen = {}, {}
    local function Put(id) id = Core.Num(id) if id and not seen[id] then seen[id] = true ids[#ids + 1] = id end end
    for _, id in ipairs(found) do Put(id) end
    local R = ns.Rares
    for _, m in ipairs(R and R.Mine and R.Mine() or {}) do Put(m.npc) end
    table.sort(ids)
    return ids
end

-- Windnattern (Familie 27) aus Classic, die das Lexikon nicht kennt – Quelle im Dateikopf.
P.CLASSIC_WIND = { 3472, 4346, 4347, 4348, 5349, 5708, 5834, 8336, 10581, 10882, 11357, 11359, 14234 }

local SC = Core.ServerCheck
if SC then
    SC.Register("lexikon", { owner = ADDON, order = 10, title = "Zähmbare Tiere des Lexikons", kind = "npc", tag = P.TAG,
        ids = function() return P.Ids("alle") end, line = function(id, answer, fam) return P.Line(id, answer, fam) end })
    SC.Register("windnattern", { owner = ADDON, order = 15, title = "Windnattern aus Classic, nicht im Lexikon",
        kind = "npc", tag = P.TAG, ids = function() return P.CLASSIC_WIND end,
        line = function(id, answer) return P.Line(id, answer, nil) end })
    SC.Register("selten", { owner = ADDON, order = 20, title = "Seltene Gegner (Questie, eigene Sichtung)", kind = "npc",
        tag = P.TAG, ids = P.RareIds, line = function(id, answer) return P.Line(id, answer, nil) end })
end

-- Befehl: Einzelauswahl als Lauf des Server-Abgleichs (ein Lauf zur Zeit, fortsetzbar, Bericht im Fenster)
function P.Run(out, args)
    local kind, value, from, to = P.Parse(args)
    if not SC then return out("Server-Abgleich", "fehlt (ezCore zu alt)") end
    if kind == "alles" then return SC.Command(out, "alles") end
    if kind == "stopp" then return SC.Command(out, "stopp") end
    if kind == "zeigen" then return SC.Command(out, "zeigen " .. tostring(value or "")) end
    if not kind then
        return out("Aufruf", "/ez debug pruefe lexikon familie <ID> | gebiet <Name> | ids <a,b,…> | alle [von-bis] | alles | stopp | zeigen [n]")
    end
    local ids, families = P.Ids(kind, value, from, to)
    local cut
    if #ids > P.MAX then
        cut = ("%d IDs, geprüft werden die ersten %d (Rest mit „alle %d-%d“)"):format(#ids, P.MAX, P.MAX + 1, #ids)
        for i = #ids, P.MAX + 1, -1 do ids[i] = nil end
    end
    if #ids == 0 then return out("Auswahl", "keine Tiere im Lexikon") end
    local what = kind
    if kind == "familie" or kind == "gebiet" then what = kind .. " " .. tostring(value) end
    local ok, why = SC.Start(out, { label = what, note = cut,
        parts = { { key = "lexikon", ids = ids, info = families, what = what } } })
    if not ok then out("Lauf", why) end
end

if Debug and Debug.AddCheck then
    Debug.AddCheck("lexikon", {
        owner = ADDON,
        title = "Tiere des Lexikons gegen den Server: gibt es sie in Forever? Bericht im Kopierfeld",
        run = function(out, args) P.Run(out, args) end,
    })
end
