local _, ns = ...
local Core = ezCore

--[[
    NPC-Wissen aus der Server-Abfrage: Core.NpcInfo (22.12.2026; Lexikon der zähmbaren Tiere). Spieltest des Nutzers
    vom 22.12.2026 mit /ez debug pruefe npcabfrage (Werkzeuge/NpcAbfrage.lua): Eine Tooltip-Abfrage
    C_TooltipInfo.GetHyperlink("unit:Creature-0-0-0-0-<id>-0000000000") liefert zu fast jeder NPC-ID Name und Art
    („Wildtier“), auch zu nie gesehenen – meist erst beim zweiten Abruf (Cache des Servers), ohne Drosselung bei
    vier Abfragen je Sekunde (Serie 3000–3199: 18 sofort, 197 beim zweiten Mal). Nicht dabei: Stufe (nur mit echter
    GUID), Familie, Zähmbarkeit, Modell, Fundort. Wortlaut des Nutzers: „können wir bei bedarf nicht jede npc-uid
    abfragen und direkt alle infos davon absichern?“ (ROADMAP-Index).

    Gesichert werden die Wildtiere (Leitlinie 11, „Server-Abfrage bei dir“): der Name über DB.SetText("npc", id, name)
    und in der Tabelle npc das Feld bst = 1 (t und b schreibt die Datenbank selbst). Was kein Wildtier ist, merkt ein
    kleiner Bit-Speicher (ezCoreDB.npcScan.done, je 24 IDs eine Zahl – rund 1250 Zahlen für 30000 IDs): nicht noch
    einmal gefragt. Ohne Antwort nach zwei Abrufen: im Abgleich ezCoreDB.npcScan.retry (später noch einmal), bei
    Bedarf bis /reload. Reihenfolge (Spieltest des Lexikons vom 22.12.2026, Nutzer: „der sinn ist ja direkt zu wissen
    wo ich welches finde“): erst Abfragen bei Bedarf, dann die bevorzugten IDs (NpcInfo.Prefer – mit Questie die
    Gegner deines Gebiets und der Nachbargebiete, dann alle übrigen laut Questie, NpcInfo.PreferQuestie), ohne
    Questie die IDs der Bereiche NI.SCAN_RANGES der Reihe nach (Stand ezCoreDB.npcScan.pos). Wildtier heißt: die Zeile der
    Art gleicht dem Namen der Kreaturart, die der Client für Tiere mit Jäger-Familie meldet (UnitCreatureType beim
    Überfahren, gemerkt in ezCoreDB.npcScan.beast), sonst C_CreatureInfo.GetCreatureTypeInfo(NI.BEAST_TYPE).

      NpcInfo.Want(id)          Abfrage bei Bedarf, vor dem Abgleich (Lexikon, Tooltip)
      NpcInfo.Info(id)          → { name, beast = true | false | nil, family, lvls } aus dem Gespeicherten
      NpcInfo.Asked(id)         → true, wenn schon beantwortet oder ohne Antwort gemerkt
      NpcInfo.Unknown(id)       → true, wenn der Server die ID nicht kennt (nach allen Versuchen keine Zeile)
      NpcInfo.SetScanning(an)   langsamer Abgleich der Bereiche NI.SCAN_RANGES (Stand ezCoreDB.npcScan.pos), nur außerhalb
                                des Kampfes, je Abfrage NI.GAP Sekunden, zweiter Abruf nach NI.RETRY; ezMerchant schaltet
                                ihn für Jäger mit dem Lexikon ein (Schalter tameScan)
      NpcInfo.Prefer(ids, vorn)  IDs vor dem Abgleich der Reihe nach (vorn: vor die schon bevorzugten); → neu eingereiht
      NpcInfo.PreferQuestie(zone) → true | false, Grund   Gegner laut Questie: Gebiet zone samt Nachbargebieten (gleiche
                                übergeordnete Karte) zuerst, dann alle übrigen, danach der Abgleich der Bereiche
                                (Tiere aus Forever, die Questie nicht kennt; Progress zeigt dann mode = "ids")
      NpcInfo.Internal(name)    → true für interne Namen der Entwickler ([DNT], [UNUSED], [PH], Test …, … Credit)
      NpcInfo.ScanNext(pos), NpcInfo.ScanTotal(), NpcInfo.ScanDone(pos)   Bereiche des Abgleichs
      NpcInfo.Progress()        → { mode = "questie" | "ids", pos, max, answered, beasts, eta, questie } (pos/max: Stand des
                                Abgleichs bzw. erledigte und alle bevorzugten IDs, über dein Gebiet schon gefragte mitgezählt;
                                eta: Restzeit in Sekunden aus dem gemessenen Tempo oder nil, solange zu wenig gemessen)
      NpcInfo.Eta(offen)        → Sekunden für offen IDs im gemessenen Tempo | nil
      NpcInfo.Query(link), NpcInfo.Fields(zeilen), NpcInfo.Link(id), NpcInfo.Placeholder(text)   Leser der Zeilen
                                (auch für den Prüfschritt npcabfrage)
    Nachricht NPC_INFO_CHANGED(id) nach jedem neuen Eintrag (gebündelt); NPC_SCAN_DONE, wenn der Abgleich durch ist.

    Lokale Kopie (23.12.2026, Variante B; Nutzer: „addons sollen ja nicht ständig den server abfragen --> dann eher
    lokale kopie?!“ und „wenn questie es bereits anbietet brauchen wir keine doppelte arbeit“): ezCore liefert die
    Antworten der Server-Läufe mit (Wissen/ServerNpcs.lua, ns.ServerNpcs, erzeugt mit tools/server_kopie.lua).
      NpcInfo.Shipped(id)       → "beast", Name | "other" | nil   laut Server-Abgleich (Name nur in der Sprache des Laufs)
      NpcInfo.QuestieKnows(id)  → true, wenn Questie den NPC führt (bereit laut Q.Ready)
      NpcInfo.ShippedBeasts()   → { id … } Wildtiere der Kopie (das Lexikon nimmt sie in die Liste)
    Info nimmt die Kopie, wenn nichts Eigenes gespeichert ist; der Abgleich (Asked) und IsNotBeast zählen sie als
    beantwortet, eine Abfrage auf Wunsch (Want) nicht – sie holt Name in deiner Sprache und Modell. Der Abgleich der
    Bereiche fragt nur IDs, die weder die Kopie noch Questie kennt (bevorzugt vorher die Kandidaten des Lexikons, die
    noch keine Antwort haben), und meldet sich am Ende (NPC_SCAN_DONE(gefragt) – das Lexikon schaltet ihn aus).
    PreferQuestie bleibt, hat aber seit dem 23.12.2026 keinen Aufrufer im Lexikon mehr (Variante B).
]]

local NI = {}
Core.NpcInfo = NI
NI.GAP = 0.25            -- Sekunden zwischen zwei Abfragen (Spieltest: vier je Sekunde ohne Drosselung)
NI.RETRY = 2             -- zweiter Abruf (Cache des Servers)
-- Bereiche des Abgleichs der Reihe nach: die Classic-Welt liegt unter 30000, Forevers eigene Kreaturen zwischen 200000
-- und 280000 (Server-Lauf 1797967401-3 vom 22./23.12.2026: 969 von 3365 beantworteten Tier-, Händler- und Boss-IDs dort,
-- etwa Füchse 249474, 252806, 277645 und Kernhunde 227746, 228442; zwischen 30000 und 200000 nur 9). Questies IDs kommen
-- vorher (NpcInfo.PreferQuestie), die Bereiche danach (Orchestrator am 23.12.2026: „nicht stur alle 280000 durchgehen“).
NI.SCAN_RANGES = { { 1, 30000 }, { 200000, 280000 } }
NI.SCAN_MAX = 280000     -- höchste ID des Abgleichs (Ende des letzten Bereichs)
NI.BEAST_TYPE = 1        -- Kreaturart „Wildtier“ (CreatureType 1), nur Rückfall, solange keine Einheit sie gemeldet hat
NI.QUEUE_MAX = 200

Core.OwnDefaults("npcScan", { pos = 1 })

local function G(name) return rawget(_G, name) end
local function Secret(v) return Core.IsSecret(v) end
local function Plain(v) if Secret(v) then return nil end return v end
local function Text(name) local t = G(name) return type(t) == "string" and t ~= "" and t or nil end
local function DB() return Core.DB end

---------------------------------------------------------------------------
-- Zeilen lesen
---------------------------------------------------------------------------

function NI.Link(npc) return ("unit:Creature-0-0-0-0-%d-0000000000"):format(npc) end

-- Tooltip-Daten zu einem Link → { lines = { text … }, type, ms } | nil, Grund
function NI.Query(link)
    local api = G("C_TooltipInfo")
    if not (api and type(api.GetHyperlink) == "function") then return nil, "C_TooltipInfo.GetHyperlink fehlt" end
    local clock = G("debugprofilestop")
    local t0 = type(clock) == "function" and clock() or nil
    local ok, data = pcall(api.GetHyperlink, link)
    local ms = t0 and math.floor(clock() - t0 + 0.5) or nil
    if not ok then return nil, "Fehler: " .. tostring(data) end
    if type(data) ~= "table" then return { lines = {}, ms = ms } end
    local out = { lines = {}, type = Plain(data.type), ms = ms }
    for _, line in ipairs(type(data.lines) == "table" and data.lines or {}) do
        local left = type(line) == "table" and line.leftText or nil
        out.lines[#out.lines + 1] = Secret(left) and "gesperrt" or tostring(left or "")
    end
    return out
end

-- Muster aus einem Blizzard-Format („Stufe %s %s“ → "^Stufe .+ .+$"), nil ohne Text
local function Pattern(fmt)
    if type(fmt) ~= "string" or fmt == "" then return nil end
    local p = fmt:gsub("%%%d?%$?[sd]", "\001"):gsub("[%^%$%(%)%%%.%[%]%*%+%-%?]", "%%%0"):gsub("\001", ".+")
    return "^" .. p .. "$"
end

local LEVEL_FORMATS = { "TOOLTIP_UNIT_LEVEL", "TOOLTIP_UNIT_LEVEL_TYPE", "TOOLTIP_UNIT_LEVEL_RACE",
    "TOOLTIP_UNIT_LEVEL_RACE_TYPE", "UNIT_TYPE_LEVEL_TEMPLATE", "UNIT_TYPE_PLUS_LEVEL_TEMPLATE" }

function NI.IsLevelLine(text)
    if type(text) ~= "string" then return false end
    for _, name in ipairs(LEVEL_FORMATS) do
        local p = Pattern(G(name))
        if p and text:find(p) then return true end
    end
    local word = Text("LEVEL")                                    -- Rückfall: Blizzards Wort für „Stufe“
    return word ~= nil and text:find(word, 1, true) ~= nil
end

-- interner Name einer Kreatur der Entwickler („[DNT] Kill Credit …“, „[UNUSED] …“, „[PH] …“, „Test Squirrel“, „… Bunny“):
-- kein Tier für Spieler – Lexikon und Server-Abgleich nehmen sie nicht auf (Server-Lauf vom 22./23.12.2026: 52 solche
-- unter 2196 Lexikon-Zeilen). Nur offene Texte; ein gesperrter Name gilt nicht als intern.
-- Muster: eine Stelle für alle Module (Wissen/InternalNames.lua, seit 24.12.2026)
function NI.Internal(name) return Core.InternalName(name, "npc") end

-- kein Name, sondern ein Platzhalter des Clients („Daten werden abgerufen …“, „Unbekannt“)
function NI.Placeholder(text)
    return text == nil or text == "" or text == "gesperrt" or text == Text("RETRIEVING_DATA") or text == Text("UNKNOWN")
        or text == Text("UNKNOWNOBJECT")
end

-- Felder der Zeilen: Name (Zeile 1), Stufe (nach Blizzards Formaten), Titel (dazwischen), Art (Zeile nach der Stufe),
-- Elite (nur in der Stufenzeile), Zähmbar und Familienname (gesucht, mit Zeile)
function NI.Fields(lines)
    local f = { name = lines[1] and not NI.Placeholder(lines[1]) and lines[1] or nil }
    for i = 2, #lines do
        local text = lines[i]
        if not NI.Placeholder(text) then
            if not f.levelLine and NI.IsLevelLine(text) then
                f.levelLine, f.levelAt = text, i
                f.level = text:match("(%d+)") or (text:find("%?%?") and "??") or nil
                local elite = Text("ELITE")
                f.elite = elite ~= nil and text:find(elite, 1, true) ~= nil
            elseif f.levelLine and not f.kind and i == f.levelAt + 1 then
                f.kind = text             -- Zeile nach der Stufe: Art („Wildtier“), wie im Spieltest vom 22.12.2026
            elseif not f.levelLine and not f.title then
                f.title = text            -- Zeile zwischen Name und Stufe: Titel (<Gildenname> bzw. Beruf)
            end
            for _, key in ipairs({ "TAMEABLE_EXOTIC", "NOT_TAMEABLE", "TAMEABLE" }) do
                local t = Text(key)
                if t and not f.tame and text:find(t, 1, true) then f.tame, f.tameAt = key, i end
            end
        end
    end
    local T = Core.Tame
    for _, fam in ipairs(T and T.Families and T.Families() or {}) do
        local name = T.FamilyName and T.FamilyName(fam)
        if type(name) == "string" and name ~= "" then
            for i = 2, #lines do
                if not f.family and lines[i]:find(name, 1, true) then f.family, f.familyAt = name, i end
            end
        end
    end
    return f
end

---------------------------------------------------------------------------
-- Wildtier: Name der Kreaturart
---------------------------------------------------------------------------

local function State() return Core.OwnSettings and Core.OwnSettings("npcScan") or nil end
local function Locale() local f = G("GetLocale") return type(f) == "function" and f() or "enUS" end
local scanning = false
local missed = {}                -- bei Bedarf gefragt, ohne Antwort: bis /reload nicht noch einmal

-- gemeldet von einer echten Einheit mit Jäger-Familie (Tame.lua ruft das beim Überfahren)
function NI.NoteUnit(unit)
    local fam = Core.Call(G("UnitCreatureFamily"), unit)
    if Secret(fam) or not fam then return false end
    local name = Core.Call(G("UnitCreatureType"), unit)
    if Core.IsSecret(name) or type(name) ~= "string" or name == "" then return false end
    local st = State()
    if st then
        if type(st.beast) ~= "table" then st.beast = {} end          -- je Sprache des Clients (gilt für alle Charaktere)
        st.beast[Locale()] = name
    end
    if scanning then NI.Start() end                                  -- ein wartender Abgleich läuft jetzt weiter
    return true
end

function NI.BeastName()
    local st = State()
    local mine = st and type(st.beast) == "table" and st.beast[Locale()] or nil
    if type(mine) == "string" then return mine end
    local api = G("C_CreatureInfo")
    if api and type(api.GetCreatureTypeInfo) == "function" then
        local ok, info = pcall(api.GetCreatureTypeInfo, NI.BEAST_TYPE)
        local name = ok and type(info) == "table" and Plain(info.name) or nil
        if type(name) == "string" and name ~= "" then return name end
    end
    return nil
end

---------------------------------------------------------------------------
-- Speicher
---------------------------------------------------------------------------

function NI.Info(id)
    id = Core.Num(id)
    local D = DB()
    if not (id and D and D.Get) then return nil end
    local row = D.Get("npc", id)
    local name = D.Text and D.Text("npc", id) or nil
    local kind, shippedName = NI.Shipped(id)
    if not row and not name and not kind then return nil end
    row = row or {}
    local beast = row.bst == 1 and true or row.bst == 0 and false or nil
    local shipped
    if beast == nil and kind then beast, shipped = kind == "beast", true end
    return { id = id, name = name or shippedName, beast = beast, family = row.pf, lvls = row.lvls, shipped = shipped }
end

-- lokale Kopie der Server-Läufe (Wissen/ServerNpcs.lua) → "beast", Name (nur in der Sprache des Laufs) | "other" | nil
function NI.Shipped(id)
    local copy = ns.ServerNpcs
    id = Core.Num(id)
    if type(copy) ~= "table" or not id then return nil end
    local b = type(copy.beasts) == "table" and copy.beasts[id]
    if b then
        local name = type(b) == "string" and b or nil
        if name and copy.locale and copy.locale ~= Locale() then name = nil end
        return "beast", name
    end
    if type(copy.others) == "table" and copy.others[id] then return "other" end
    return nil
end

-- Questie führt den NPC (QuestieDB, nur wenn Q.Ready bestätigt) → true | false (Questie fehlt, ist nicht bereit oder
-- kennt ihn nicht – Q.Ready kennt keinen Zustand „lädt noch“, zweites Review vom 23.12.2026)
function NI.QuestieKnows(id)
    local Q = Core.Sources and Core.Sources.Questie
    if not (Q and Q.Exists) then return false end
    if Q.Ready then
        local okR, ready = pcall(Q.Ready)
        if not (okR and ready == true) then return false end
    end
    local ok, exists = pcall(Q.Exists, "Npc", id)
    return ok and exists == true or false
end

-- Wildtiere der lokalen Kopie → { id … } (aufsteigend)
function NI.ShippedBeasts()
    local copy = ns.ServerNpcs
    local out = {}
    for id in pairs(type(copy) == "table" and type(copy.beasts) == "table" and copy.beasts or {}) do out[#out + 1] = id end
    table.sort(out)
    return out
end

-- Bit-Speicher „kein Wildtier“: st.done[floor(id / 24)] = Summe von 2^(id % 24) (Lua 5.1 ohne Bit-Operatoren)
local BITS = 24
local function Whole(id) return type(id) == "number" and id >= 0 and id == math.floor(id) end
function NI.IsDone(st, id, field)
    field = field or "done"
    local set = type(st) == "table" and type(st[field]) == "table" and st[field] or nil
    local m = set and Whole(id) and set[math.floor(id / BITS)]
    return type(m) == "number" and math.floor(m / 2 ^ (id % BITS)) % 2 == 1
end
-- ein Bit setzen (nur ganze IDs ab 0; doppelt gesetzt bleibt es ein Bit) → true, wenn neu
function NI.MarkDone(st, id, field)
    field = field or "done"
    if type(st) ~= "table" or not Whole(id) or NI.IsDone(st, id, field) then return false end
    if type(st[field]) ~= "table" then st[field] = {} end
    local k = math.floor(id / BITS)
    st[field][k] = (st[field][k] or 0) + 2 ^ (id % BITS)
    return true
end
local MarkDone = NI.MarkDone

-- laut Server-Abfrage kein Wildtier (Bit-Speicher) → true | false (Lexikon: Kandidaten laut Name wieder ausblenden)
function NI.IsNotBeast(id)
    id = Core.Num(id)
    if id == nil then return false end
    if NI.IsDone(State(), id) then return true end
    -- Eigenes geht vor der Kopie: als Wildtier gesichert oder gesehen (Review vom 23.12.2026)
    local D = DB()
    local row = D and D.Get and D.Get("npc", id)
    if type(row) == "table" and (row.bst == 1 or row.pf) then return false end
    return NI.Shipped(id) == "other"
end

-- IDs ohne Antwort nach allen Versuchen (st.none, gleiche Form): gelten bis zum nächsten Build als gefragt
local function NoneCurrent(st)
    local info = G("GetBuildInfo")
    local build = type(info) == "function" and select(2, info()) or nil
    if build and st.noneBuild ~= build then st.none, st.noneBuild = nil, build end
end

-- Der Server kennt die ID nicht: nach allen Versuchen des Abgleichs keine Zeile (bis zum nächsten Build, st.none) – eine
-- einzelne Abfrage auf Wunsch ohne Antwort zählt nicht (der Server antwortet unter Last oft erst später; Review vom
-- 22.12.2026) (Spieltest vom 22.12.2026: „„kein Modell vom Server“ & „Fundort
-- unbekannt“ --> lässt darauf deuten das es das nicht gibt?“ – Questie kennt Tiere aus Classic, die Forever nicht hat)
function NI.Unknown(id)
    id = Core.Num(id)
    if not id then return false end
    local st = State()
    return st ~= nil and NI.IsDone(st, id, "none") or false
end

-- schon gefragt: als Wildtier gesichert, als „kein Wildtier“ gemerkt (Bit-Speicher, alte Merker st.skip) oder in
-- dieser Sitzung ohne Antwort
function NI.Asked(id, st, own)
    if missed[id] then return true end
    if not own and NI.Shipped(id) then return true end   -- laut Server-Abgleich (lokale Kopie): im Abgleich nicht noch einmal
    st = st or State()
    if st then
        if NI.IsDone(st, id) or NI.IsDone(st, id, "none") then return true end
        if type(st.skip) == "table" and st.skip[id] == true then return true end
    end
    local info = NI.Info(id)                       -- zuletzt: Datenbank (teurer)
    -- auf Wunsch (own) zählt die Zeile aus der Kopie nicht (zweites Review vom 23.12.2026)
    return info ~= nil and info.beast ~= nil and not (own and info.shipped)
end

local changed, fireAt = {}, nil
local function Changed(id)
    changed[id] = true
    local timer = G("C_Timer")
    if fireAt then return end
    fireAt = true
    local function Fire()
        fireAt = nil
        local list = changed
        changed = {}
        for cid in pairs(list) do Core.Fire("NPC_INFO_CHANGED", cid) end
    end
    if timer and timer.After then timer.After(1, function() Core.Try(Core.name, "NpcInfo", Fire) end) else Fire() end
end

local session = { answered = 0, beasts = 0 }

-- Zeilen einer Antwort sichern → "beast" | "other" | nil (nichts gekommen). Gesichert werden nur Wildtiere (Name und
-- bst = 1); ein Tier, das du schon gesehen hast (Tabelle npc mit Familie), wird nie überschrieben.
function NI.Save(id, q, onDemand)
    if not (q and #q.lines > 0) then return nil end
    local f = NI.Fields(q.lines)
    if not f.name then return nil end
    local D = DB()
    if not (D and D.Collecting and D.Collecting()) then return nil end
    local beastName = NI.BeastName()
    if not beastName then return nil end           -- ohne den Namen der Art lässt sich nichts werten
    session.answered = session.answered + 1
    if f.kind ~= beastName then return "other" end
    local row = D.Get("npc", id)
    if not (type(row) == "table" and row.bst == 1) then
        if not (D.Text and D.Text("npc", id)) and D.SetText then D.SetText("npc", id, f.name) end
        D.Observe("npc", id, { bst = 1 })
        session.beasts = session.beasts + 1
        Changed(id)
    end
    return "beast"
end

---------------------------------------------------------------------------
-- Abfragen: bei Bedarf zuerst, sonst langsamer Abgleich
---------------------------------------------------------------------------

local queue, queued, pending = {}, {}, {}
NI.RETRY_MAX = 500               -- IDs des Abgleichs ohne Antwort, gemerkt für einen späteren Versuch

-- Abgleich: IDs in Arbeit bzw. ohne Antwort stehen in st.retry (überlebt /reload) und kommen nach dem Ende der Reihe
-- noch einmal dran; jede höchstens einmal mehr
local function Count(t) local n = 0 for _ in pairs(t) do n = n + 1 end return n end
local function Retry(st, id, on)
    if type(st.retry) ~= "table" then st.retry = {} end
    if on then
        if not st.retry[id] and Count(st.retry) < NI.RETRY_MAX then st.retry[id] = 1 end
    else
        st.retry[id] = nil
    end
end

function NI.Want(id)
    id = Core.Num(id)
    -- auf Wunsch auch IDs der Kopie, solange nichts Eigenes gespeichert ist (Name in deiner Sprache, Modell)
    if not id or id <= 0 or queued[id] or NI.Asked(id, nil, true) then return false end
    if #queue >= NI.QUEUE_MAX then return false end
    queued[id] = true
    table.insert(queue, 1, id)
    NI.Start()
    return true
end



-- Bevorzugte IDs (Questie): eine große Liste (alle laut Questie, einmal je Sitzung) und eine kleine davor (dein Gebiet
-- und die Nachbargebiete, bei jedem Gebietswechsel neu) – je mit Lesekopf; die große bleibt unverändert, so zählt der
-- Fortschritt stetig (Fund des code-reviewers vom 22.12.2026)
local prefer, preferAt, preferSet, preferQuestie = {}, 1, {}, false
local front, frontAt = {}, 1
NI.SKIP_PER_TICK = 500         -- schon gefragte IDs, die ein Takt höchstens überspringt (nur Tabellenzugriffe)

function NI.Prefer(ids, isFront)
    if type(ids) ~= "table" then return 0 end
    local add, seen = {}, {}
    for _, id in ipairs(ids) do
        id = Core.Num(id)
        if id and id > 0 and not seen[id] and (isFront or not preferSet[id]) then
            seen[id] = true
            add[#add + 1] = id
        end
    end
    if isFront then
        front, frontAt = add, 1                     -- neues Gebiet: die kleine Liste ersetzt die alte
    else
        for _, id in ipairs(add) do prefer[#prefer + 1] = id preferSet[id] = #prefer end   -- Stelle in der großen Liste
    end
    if #add > 0 and scanning then NI.Start() end
    return #add
end

-- ahead: IDs der großen Liste, die schon über die kleine (dein Gebiet) gefragt wurden – sie zählen im Fortschritt sofort
-- (Spieltest vom 22.12.2026: „36 von 15564“, obwohl das Gebiet längst lief), und nicht noch einmal, wenn der Lesekopf der
-- großen Liste sie überspringt
local ahead, aheadN = {}, 0
local function FromList(list, at, isPrefer)
    local tries, st = 0, State()
    while at <= #list and tries < NI.SKIP_PER_TICK do
        local id = list[at]
        at, tries = at + 1, tries + 1
        if isPrefer and ahead[id] then ahead[id], aheadN = nil, aheadN - 1 end
        if not queued[id] and not NI.Asked(id, st) then return id, at end
    end
    return nil, at
end

-- Sperren des Abgleichs (Server-Abgleich in ezCore, 22.12.2026): solange eine gilt, fragt der Abgleich keine neuen IDs
-- (Abfragen auf Wunsch laufen weiter); die Einstellung (SetScanning) bleibt unberührt. Nur für die Sitzung.
local holds = {}
function NI.Hold(key, on)
    if key == nil then return false end
    holds[key] = on and true or nil
    if not on and scanning and next(holds) == nil then NI.Start() end
    return true
end
function NI.Held() return next(holds) ~= nil end
-- wartende Abfragen: bei Bedarf, zweite Abrufe → Zahl, Zahl (Prüfschritt „/ez debug pruefe server warum“)
function NI.Waiting() return #queue, #pending end
-- Abfragen auf Wunsch oder zweite Abrufe stehen an (der Server-Abgleich wartet solange)
-- (nur, wenn der Takt sie auch abarbeitet: ohne „Erlebtes sammeln“ bliebe die Schlange sonst für immer belegt – Review)
function NI.Busy()
    local D = DB()
    if not (D and D.Ready and D.Ready() and D.Collecting and D.Collecting()) then return false end
    return #queue > 0 or #pending > 0
end

-- nächste ID des Abgleichs → id, "retry" | nil (fertig oder warten)
local function NextScanId()
    local st = State()
    if not (scanning and st) or next(holds) ~= nil then return nil end
    if not NI.BeastName() then return nil end      -- erst, wenn der Name der Art „Wildtier“ bekannt ist (wartet)
    local id
    id, frontAt = FromList(front, frontAt)
    if id then
        if preferSet[id] and preferSet[id] >= preferAt and not ahead[id] then ahead[id], aheadN = true, aheadN + 1 end
        return id
    end
    if frontAt <= #front then return nil end       -- viele erledigte in Folge: im nächsten Takt weiter
    id, preferAt = FromList(prefer, preferAt, true)
    if id then return id end
    if preferAt <= #prefer then return nil end
    -- danach der Reihe nach 1 … SCAN_MAX, auch mit Questie (Spieltest vom 22.12.2026: „keine füchse registriert? im
    -- dämmerwald gibt es z.b. welche“ – Questie kennt nur die Gegner der Classic-Welt, Tiere aus Forever fehlen dort;
    -- schon gefragte IDs überspringt der Abgleich)
    local pos = NI.ScanNext(Core.Num(st.pos) or 1)
    local tries = 0
    while pos <= NI.SCAN_MAX and tries < 50 do
        -- nur, was weder die lokale Kopie noch Questie kennt (Asked zählt die Kopie; Entscheidung vom 23.12.2026)
        if not NI.Asked(pos) and not queued[pos] and not NI.QuestieKnows(pos) then
            st.pos = pos + 1
            return pos
        end
        pos, tries = NI.ScanNext(pos + 1), tries + 1
    end
    st.pos = pos
    if pos <= NI.SCAN_MAX then return nil end      -- 50 bekannte in Folge: im nächsten Takt weiter
    for id, n in pairs(type(st.retry) == "table" and st.retry or {}) do
        if not queued[id] then
            if n >= 2 or NI.Asked(id) then
                st.retry[id] = nil
                if n >= 2 then NoneCurrent(st) MarkDone(st, id, "none") end   -- nach allen Versuchen: bis zum nächsten Build
            else
                st.retry[id] = n + 1
                return id, "retry"
            end
        end
    end
    return nil
end

-- Abgleich in Bereichen (NI.SCAN_RANGES): erste ID ab pos in einem Bereich, sonst NI.SCAN_MAX + 1 (durch)
function NI.ScanNext(pos)
    pos = Core.Num(pos) or 1
    for _, r in ipairs(NI.SCAN_RANGES) do
        if pos < r[1] then return r[1] end
        if pos <= r[2] then return pos end
    end
    return NI.SCAN_MAX + 1
end
-- IDs aller Bereiche (für den Fortschritt) und wie viele davon vor pos liegen
function NI.ScanTotal()
    local n = 0
    for _, r in ipairs(NI.SCAN_RANGES) do n = n + r[2] - r[1] + 1 end
    return n
end
function NI.ScanDone(pos)
    pos = Core.Num(pos) or 1
    local n = 0
    for _, r in ipairs(NI.SCAN_RANGES) do
        if pos > r[2] then n = n + r[2] - r[1] + 1
        elseif pos > r[1] then n = n + pos - r[1] end
    end
    return n
end

local function Done(id, result, onDemand)
    local st = State()
    queued[id] = nil
    if result == "other" and st then
        MarkDone(st, id)                           -- nur „kein Wildtier“ dauerhaft (Bit-Speicher)
    elseif not result and onDemand then
        missed[id] = true                          -- ohne Antwort: bis /reload
    end
    if st and not onDemand then Retry(st, id, not result) end
end

-- Tempo für die Restzeit: Abfragen des Abgleichs (neue IDs) je Sekunde, in der er wirklich lief (nicht im Kampf, nicht
-- ohne Datenbank) – gemessen statt angenommen
local pace = { asked = 0, active = 0 }
local doneFired = false             -- NPC_SCAN_DONE in dieser Einschaltung schon gemeldet
local askedAtStart = 0              -- pace.asked beim Einschalten (hat dieser Lauf etwas gefragt?)
function NI.Tick()
    if Core.InCombat() then return end
    local D = DB()
    if not (D and D.Ready and D.Ready() and D.Collecting and D.Collecting()) then return end
    if scanning then pace.active = pace.active + NI.GAP end
    -- zweite Abrufe, die fällig sind
    local now = Core.Uptime()
    for i = #pending, 1, -1 do
        local p = pending[i]
        if p.at <= now then
            table.remove(pending, i)
            Done(p.id, NI.Save(p.id, NI.Query(NI.Link(p.id)), p.onDemand), p.onDemand)
            return                                      -- je Takt eine Abfrage
        end
    end
    local id = table.remove(queue, 1)
    local onDemand = id ~= nil
    if not id then id = NextScanId() end
    if not id then
        local st = State()
        local through
        through = st ~= nil and (Core.Num(st.pos) or 1) > NI.SCAN_MAX and preferAt > #prefer and frontAt > #front
        local finished = not scanning or (st and through and Count(st.retry or {}) == 0)
        if #pending == 0 and #queue == 0 and finished then
            NI.Stop()
            -- der Abgleich ist durch: einmal melden (das Lexikon schaltet ihn dann aus – einmaliger Lauf)
            if scanning and st and through and not doneFired then
                doneFired = true
                Core.Fire("NPC_SCAN_DONE", (pace.asked or 0) > askedAtStart)
            end
        end
        return
    end
    if not onDemand then pace.asked = pace.asked + 1 end
    local result = NI.Save(id, NI.Query(NI.Link(id)), onDemand)
    if result then
        Done(id, result, onDemand)
    else
        queued[id] = true
        local st = State()
        if st and not onDemand then Retry(st, id, true) end    -- überlebt /reload, bis die Antwort da ist
        pending[#pending + 1] = { id = id, at = now + NI.RETRY, onDemand = onDemand }
    end
end

local handle
function NI.Start()
    if not handle then
        handle = Core.Ticker(Core.name, NI.GAP, NI.Tick, nil, "NpcInfo.Tick")
    end
    handle:Start()
    return handle:Running()
end

function NI.Stop()
    if handle then handle:Stop() end
end

function NI.SetScanning(on)
    local st = State()
    if st then NoneCurrent(st) end                 -- „ohne Antwort“ gilt nur bis zum nächsten Build
    if on and not scanning then doneFired, askedAtStart = false, pace.asked or 0 end
    scanning = on and true or false
    if scanning then NI.Start() end
    return scanning
end

function NI.Scanning() return scanning end

-- Restzeit in Sekunden aus dem gemessenen Tempo → Zahl | nil (noch zu wenig gemessen)
NI.PACE_MIN = 20                 -- so viele Abfragen, bevor eine Restzeit genannt wird
function NI.Eta(open)
    open = Core.Num(open)
    if not open or open <= 0 then return 0 end
    if pace.asked < NI.PACE_MIN or pace.active <= 0 then return nil end
    return math.floor(open * pace.active / pace.asked + 0.5)
end

function NI.Progress()
    local st = State()
    local out
    if (preferQuestie or #prefer > 0) and preferAt <= #prefer then
        out = { mode = "questie", pos = math.max(0, math.min(preferAt - 1 + aheadN, #prefer)), max = #prefer }
    else
        out = { mode = "ids", pos = NI.ScanDone(Core.Num(st and st.pos) or 1), max = NI.ScanTotal() }
    end
    out.answered, out.beasts, out.questie = session.answered, session.beasts, preferQuestie
    out.eta = NI.Eta(out.max - out.pos)
    return out
end

-- Nachbargebiete: Zonen mit derselben übergeordneten Karte (Blizzards C_Map), die Zone selbst zuerst
function NI.Neighbors(zone)
    local list = { zone }
    local api = G("C_Map")
    if not (zone and api and type(api.GetMapInfo) == "function" and type(api.GetMapChildrenInfo) == "function") then
        return list
    end
    local ok, info = pcall(api.GetMapInfo, zone)
    local parent = ok and type(info) == "table" and Core.Num(Plain(info.parentMapID)) or nil
    if not parent or parent == 0 then return list end
    local okKids, kids = pcall(api.GetMapChildrenInfo, parent, 3)          -- Enum.UIMapType.Zone = 3
    for _, k in ipairs(okKids and type(kids) == "table" and kids or {}) do
        local id = type(k) == "table" and Core.Num(Plain(k.mapID)) or nil
        if id and id ~= zone then list[#list + 1] = id end
    end
    return list
end

-- Gegner laut Questie bevorzugen (Leitlinie 11: nur zur Laufzeit abgefragt, gespeichert werden nur die Antworten des
-- Servers): alle NPC-IDs laut Questie einmal je Sitzung (die große Liste), davor die Gegner der Karten aus
-- NI.Neighbors(zone) aus Questies fertigem Index (Sources.Questie.MapNpcIds – liest nur, startet keinen Kartenauftrag;
-- Fund des code-reviewers vom 22.12.2026). → true | false, Grund ("noquestie" | "building")
local allQueued = false
function NI.PreferQuestie(zone)
    local Q = Core.Sources and Core.Sources.Questie
    if not (Q and Q.NpcIds and Q.MapNpcIds) then return false, "noquestie" end
    if not allQueued then
        local all = Q.NpcIds()
        if not all then return false, "noquestie" end
        allQueued = true
        NI.Prefer(all, false)
    end
    preferQuestie = true
    local near, building = {}, false
    for _, map in ipairs(NI.Neighbors(Core.Num(zone))) do
        local ids, why = Q.MapNpcIds(map)
        if ids then for _, id in ipairs(ids) do near[#near + 1] = id end elseif why == "building" then building = true end
    end
    NI.Prefer(near, true)
    if building then return true, "building" end
    return true
end

-- für Tests: Zustand der Sitzung leeren
function NI.Reset()
    queue, queued, pending, missed, session = {}, {}, {}, {}, { answered = 0, beasts = 0 }
    prefer, preferAt, preferSet, preferQuestie, front, frontAt, allQueued = {}, 1, {}, false, {}, 1, false
    ahead, aheadN, pace = {}, 0, { asked = 0, active = 0 }
    NI.Stop()
    scanning = false
end

