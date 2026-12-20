local ADDON, ns = ...
local L = ns.L
local Core = ezCore
local Data = ns.Data

--[[
    Rezepte und ihre Fundorte (Welle 15b; Wunsch des Nutzers vom 15.11.2026 abends: „rezepte und deren fundorte mit
    ablegen und entsprechend anzeigen / bereitstellen“). Die Daten liegen in ezCore (Knowledge.RecipeWhere: besuchte
    Händler und Lehrer, eigene Beute, QuestieDB zur Laufzeit, Blizzards Quellentext – jede Angabe mit Quelle,
    Leitlinie 11); ezCraft zeigt sie nur:

      Berufefenster  Reiter „Rezept“: bei nicht gelernten Rezepten der Abschnitt „Woher“ mit den Fundorten und dem
                     Kartenknopf „Auf der Karte zeigen“ (Blizzards Weltkarte am Ort, auf Wunsch Blizzards Wegpunkt,
                     Schalter recipeWaypoint); Reiter „Was kommt wann“ und „Wo kommt was“ (Teach.lua, Panel.lua) mit
                     Fundort und Stufe der noch nicht gelernten Rezepte
      Tooltip        auf Rezept-Gegenständen (Pläne, Muster, Formeln …): „Erhältlich bei: Händler (Gebiet), laut eigenem
                     Besuch“ bzw. „laut Questie“; „Schon gelernt: du, Mira“ bzw. „lernbar ab Fertigkeit n“ mit dem Rang
                     deiner Charaktere in diesem Beruf (ezCore-Charakterdaten, Knowledge.CharProfs)

      Where.List(recipeID, itemID)  → Einträge von Knowledge.RecipeWhere (leer ohne ezCore-Teil)
      Where.Line(e)                 → „Händler: Name (Gebiet) – 1g, begrenzt (2) · bei dir“
      Where.Best(list)              → Eintrag mit Ort zum Zeigen (dein Gebiet zuerst) oder nil (über Core.Where.Best)
      Where.Show(e)                 → Weltkarte am Ort, Wegpunkt auf Wunsch → true | false, Grund (seit 15.12.2026 über
                                      ezCores einen Kartenknopf Core.Where.Show mit ezCrafts Wortlaut; Leitlinie 2)
      Where.ToLearn()               → nicht gelernte Rezepte des offenen Berufs mit where, skill, skillSource, reach, req
      Where.Requirement(id, where)  → Ruf- bzw. PvP-Rang-Bedingung, die das Lernen sperrt (ezCore Knowledge.Requirement)
      Where.RequirementText(req)    → „Benötigt Thoriumbruderschaft – Freundlich (du: Neutral), laut Client-Tabellen“
      Where.Skill(recipeID, list)   → nötige Fertigkeit, ungefähr?, Quelle (Lehrer, Lehrgegenstand laut Client-Tabellen …)
      Where.SkillLine(e, rank)      → „Lernbar ab 75 (noch 20) – laut Client-Tabellen“ (Tooltip einer Rezeptzeile)
      Where.TooltipLines(itemID)    → Zeilen { left, color } für den Tooltip eines Rezept-Gegenstands
      Where.TipLine(e)              → „Erhältlich bei: Name (Gebiet), laut eigenem Besuch“ bzw. „Lehrer: …, laut …“
    Entdecker-Wissen (seltene Beute) fragt ezCraft nicht eigens an: ezCore liefert es nur mit „Entdecker-Wissen“.
]]

local Where = {}
ns.Where = Where

Where.TIP_MAX = 3        -- so viele „Erhältlich bei“-Zeilen im Tooltip eines Rezept-Gegenstands

local Num, Plain, Call = Core.Num, Core.Plain, Core.Call

local function Knowledge(name)
    local K = Core.Knowledge
    local fn = K and K[name]
    return type(fn) == "function" and fn or nil
end

function Where.Available() return Knowledge("RecipeWhere") ~= nil end

function Where.List(recipeID, itemID)
    local fn = Knowledge("RecipeWhere")
    if not fn then return {} end
    local list = Call(fn, Num(recipeID), { item = Num(itemID) })
    return type(list) == "table" and list or {}
end

-- Quelle in ezCraft-Worten: „laut eigenem Besuch“ für selbst Gesehenes, sonst ezCores Wortlaut („laut Questie“)
function Where.SourceText(e)
    if type(e) ~= "table" then return nil end
    if e.sourceKey == "own" then return L.WHERE_OWN end
    return type(e.source) == "string" and e.source or nil
end

function Where.Line(e)
    local fn = Knowledge("WhereText")
    local text = fn and Plain(Call(fn, e)) or nil
    if not text then return nil end
    local extra = {}
    if Num(e.price) and e.price > 0 then extra[#extra + 1] = Core.Money(e.price) end
    if Num(e.limited) then extra[#extra + 1] = L.WHERE_LIMITED:format(e.limited) end
    if Num(e.skill) and e.skill > 0 then extra[#extra + 1] = L.WHERE_SKILL:format(e.skill) end
    if e.gone then extra[#extra + 1] = L.WHERE_GONE end
    if #extra > 0 then text = text .. " – " .. table.concat(extra, ", ") end
    local src = Where.SourceText(e)
    if src then text = text .. " · " .. src end
    return text
end

-- Ein Ort zum Zeigen: erst dein Gebiet, dann der erste Eintrag mit Karte und Lage. Seit 15.12.2026 ezCores eine Regel
-- (Core.Where.Best, gebaut nach dieser Funktion; Leitlinie 2) mit ezCrafts Zone (Data.PlayerZone), hier nur weitergeleitet.
function Where.Best(list)
    return Core.Where.Best(list, Data.PlayerZone())
end

-- Blizzards Wegpunkt: über ezMap (merkt Titel und Verlauf), sonst Blizzards C_Map direkt → true | false. Seit 15.12.2026
-- ezCores einer Weg (Core.Where.SetWaypoint, gebaut nach dieser Funktion; Leitlinie 2), hier nur weitergeleitet.
local function SetWaypoint(e)
    return Core.Where.SetWaypoint(e)
end
Where.SetWaypoint = SetWaypoint

-- Weltkarte am Ort, Wegpunkt mit dem Schalter recipeWaypoint: ezCores Kartenknopf (Core.Where.Show; im Kampf öffnet er die
-- Karte gleich danach) mit ezCrafts Sätzen. → true, { marked, later } | false, Grund ("noplace", "nomap" …)
function Where.Show(e)
    return Core.Where.Show(e, { mns = ns, waypoint = ns.Enabled("recipeWaypoint"), owner = ADDON, key = "ezCraft.WhereShow",
        texts = { none = L.WHERE_SHOW_NONE, ok = L.WHERE_SHOW_OK, map = L.WHERE_SHOW_MAP, marked = L.WHERE_SHOW_MARKED,
            fail = L.WHERE_SHOW_FAIL } })
end

---------------------------------------------------------------------------
-- Noch zu lernen: nicht gelernte Rezepte des offenen Berufs, sortiert nach Erreichbarkeit
---------------------------------------------------------------------------

-- Fertigkeit im offenen Beruf (Unterberuf zuerst, dann der Beruf; nil ohne Fenster)
function Where.Rank()
    local api = C_TradeSkillUI
    if not api then return nil end
    for _, fn in ipairs({ api.GetChildProfessionInfo, api.GetBaseProfessionInfo }) do
        local info = Plain(Call(fn))
        local rank = type(info) == "table" and Num(Plain(info.skillLevel)) or nil
        if rank and rank > 0 then return rank end
    end
    return nil
end

-- Benötigte Fertigkeit: Lehrer (Angebot), sonst der Rezept-Gegenstand laut Item-Wissen, sonst die beobachtete Grenze
-- „orange ab“ (Knowledge.SkillStages). Die ist immer ungefähr: Sie ist die niedrigste Fertigkeit, bei der ein Charakter,
-- der das Rezept schon kannte, es orange sah – also höchstens zu hoch. SkillStages nennt orange als „genau“, sobald es
-- einmal gesehen wurde (orange ist die erste Farbe); das gilt für die Farbgrenzen, nicht für die Lernstufe.
-- Welle 26 (F2): Nennen ezCores Client-Tabellen „lernbar ab“ (Knowledge.RecipeStages, Quelle "client" – nur bei einem
-- Wert über 1, 1 ist auf Forever ein Platzhalter), ist das die Lernstufe laut Client und genau; sie geht der
-- Beobachtung vor.
-- 15.12.2026 (Prüfung aller Module vom 05.12.2026, P3-ezCraft-04): Die Lernstufe des Lehrgegenstands laut Client-Tabellen
-- (ezCore.ClientData.RecipeSkill: ItemSparse.RequiredSkillRank des Gegenstands, den Knowledge.RecipeItem nennt, sonst die
-- kleinste) kommt gleich nach dem Lehrer – genau, auch für Pläne und Muster, die der Client noch nie geladen hat (vorher
-- standen sie unter „Fertigkeit unbekannt“). Der Tooltip des Gegenstands gilt nur noch ohne Tabellenwert.
-- → Zahl, ungefähr?, Quelle ("trainer" | "tables" | "item" | "client" | "seen")
-- Lehrer aus Beiträgen anderer Spieler (sourceKey "ship") zählen hier nicht: Fremde Zahlen gehen in keine Rechnung ein.
function Where.Skill(recipeID, list)
    for _, e in ipairs(list or {}) do
        if e.sourceKey ~= "ship" and Num(e.skill) and e.skill > 0 then return e.skill, false, "trainer" end
    end
    local item, way
    if Knowledge("RecipeItem") then item, way = Call(Knowledge("RecipeItem"), recipeID) end
    local CD = Core.ClientData
    local fromItem = CD and type(CD.RecipeSkill) == "function" and Num(Plain((Call(CD.RecipeSkill, recipeID, item)))) or nil
    if fromItem and fromItem > 0 then return fromItem, false, "tables" end
    local get = Knowledge("Get")
    -- Lehrgegenstand laut Client-Tabellen ohne Lernstufe: nur, wenn der Client ihn schon kennt (sonst forderte die Liste
    -- hunderte an)
    if way == "tables" and not Core.ItemNameByID(item, true) then get = nil end
    local f = item and get and Plain(Call(get, item))
    local r = type(f) == "table" and f.recipe
    if type(r) == "table" and Num(r.skill) then return r.skill, false, "item" end
    local client = Knowledge("RecipeStages") and Plain(Call(Knowledge("RecipeStages"), recipeID))
    if type(client) == "table" and Num(client.orange) and type(client.source) == "table"
        and client.source.orange == "client" then
        return client.orange, false, "client"
    end
    local stages = Knowledge("SkillStages") and Plain(Call(Knowledge("SkillStages"), recipeID))
    if type(stages) == "table" and Num(stages.orange) then return stages.orange, true, "seen" end
    return nil
end

-- reach: 1 jetzt lernbar, 2 Stufe unbekannt (auch: nur beobachtete Stufe über deiner Fertigkeit – vielleicht schon
-- lernbar), 3 Fertigkeit zu niedrig oder Ruf bzw. PvP-Rang fehlt (req, Where.Requirement); inZone: ein Fundort in deinem
-- Gebiet
-- Fundorte und Stufe je Rezept bleiben gemerkt, solange Data.MissingRecipes dieselbe Liste liefert (sie gilt bis zur
-- nächsten Meldung des Berufefensters bzw. „Neu lesen“) – sonst fragte jedes Auffrischen alle Händler neu.
local known = { list = nil, by = {} }
function Where.Forget() known = { list = nil, by = {} } end

function Where.ToLearn()
    local list, total = Data.MissingRecipes()
    if known.list ~= list then known = { list = list, by = {} } end
    local rank, zone = Where.Rank(), Data.PlayerZone()
    local out = {}
    for _, m in ipairs(list) do
        local hit = known.by[m.recipeID]
        if not hit then
            local w = Where.List(m.recipeID)
            hit = { where = w }
            hit.skill, hit.approx, hit.skillSource = Where.Skill(m.recipeID, w)
            local items = Knowledge("RecipeItems") and Plain(Call(Knowledge("RecipeItems"), m.recipeID))
            hit.items = type(items) == "table" and items or {}
            known.by[m.recipeID] = hit
        end
        local where, skill, approx = hit.where, hit.skill, hit.approx
        local reach = not skill and 2 or ((rank and skill <= rank) and 1 or (approx and 2 or 3))
        -- Ruf oder PvP-Rang der Lehrgegenstände (P3-ezCraft-05): jedes Mal neu – der Ruf ändert sich, die Gegenstände nicht
        local req = Where.Requirement(m.recipeID, where, hit.items)
        if req then reach = 3 end
        local inZone, located = false, false
        for _, e in ipairs(where) do
            if Num(e.map) then
                located = true
                if zone and e.map == zone then inZone = true end
            end
        end
        out[#out + 1] = { recipeID = m.recipeID, name = m.name, icon = m.icon, source = m.source, where = where,
            skill = skill, approx = approx, skillSource = hit.skillSource, reach = reach, req = req, inZone = inZone,
            located = located }
    end
    table.sort(out, function(a, b)
        if a.reach ~= b.reach then return a.reach < b.reach end
        if a.inZone ~= b.inZone then return a.inZone end
        if a.located ~= b.located then return a.located end
        if (a.skill or 0) ~= (b.skill or 0) then return (a.skill or 0) < (b.skill or 0) end
        return a.name < b.name
    end)
    return out, total, rank
end

-- Kurzform der Stufe für die Liste: „ab 75“, „ab ~75“ bzw. „ab 75 (noch 20)“
function Where.SkillText(entry, rank)
    if not entry.skill then return nil end
    local text = (entry.approx and L.WHERE_FROM_APPROX or L.WHERE_FROM):format(entry.skill)
    if rank and entry.skill > rank then text = text .. " " .. L.WHERE_MORE:format(entry.skill - rank) end
    return text
end

-- Hängt an eine Lernstufe aus den Client-Tabellen (Quelle „tables“, P3-ezCraft-04) ezCores Quelle „– laut
-- Client-Tabellen“ (Leitlinie 11); andere Quellen bleiben ohne Zusatz
local function WithTablesSource(text, source)
    local src = source == "tables" and Knowledge("SourceText") and Plain(Call(Knowledge("SourceText"), "tables"))
    if type(src) == "string" and src ~= "" then return text .. " – " .. src end
    return text
end

-- Zeile im Tooltip einer Rezeptzeile: „Lernbar ab 75 (noch 20)“; kommt die Stufe vom Lehrgegenstand laut Client-Tabellen
-- (P3-ezCraft-04), mit ezCores Quelle „– laut Client-Tabellen“ (Leitlinie 11)
function Where.SkillLine(entry, rank)
    local text = Where.SkillText(entry, rank)
    if not text then return nil end
    return WithTablesSource(L.WHERE_SKILL_LINE:format(text), entry.skillSource)
end

---------------------------------------------------------------------------
-- Ruf- und PvP-Rang-Bedingung der Lehrgegenstände (15.12.2026, Prüfung aller Module vom 05.12.2026, P3-ezCraft-05)
---------------------------------------------------------------------------

-- Lehrt ein Lehrer das Rezept (Fundort „trainer“, nicht aus Beiträgen anderer Spieler), gilt keine Bedingung eines
-- Gegenstands
local function AtTrainer(where)
    for _, e in ipairs(where or {}) do
        if e.kind == "trainer" and e.sourceKey ~= "ship" then return true end
    end
    return false
end

-- Bedingung, die das Lernen über die Lehrgegenstände sperrt (ezCore Knowledge.Requirement aus den Client-Tabellen, ohne
-- Tooltip – die Liste fragt viele auf einmal): nil, wenn ein Lehrer es lehrt, ein Lehrgegenstand keine Bedingung hat oder
-- seine erfüllt ist; sonst die des ersten Lehrgegenstands mit met false (fehlt sicher) oder nil (unbekannt, etwa eine
-- Fraktion, die der Charakter noch nicht kennt – zählt nie als erfüllt). items: Lehrgegenstände (sonst
-- Knowledge.RecipeItems). → Bedingung | nil
function Where.Requirement(recipeID, where, items)
    local reqFn = Knowledge("Requirement")
    if not reqFn or AtTrainer(where) then return nil end
    if type(items) ~= "table" then
        local fn = Knowledge("RecipeItems")
        items = fn and Plain(Call(fn, recipeID))
    end
    local first
    for _, item in ipairs(type(items) == "table" and items or {}) do
        local req = Plain(Call(reqFn, item, true))
        if type(req) ~= "table" or req.met == true then return nil end
        first = first or req
    end
    return first
end

-- Kurzform für die rechte Spalte: der verlangte Stand („Freundlich“) bzw. Rang
function Where.RequirementShort(req)
    if type(req) ~= "table" then return nil end
    if (req.faction or req.noFaction) and req.repMet ~= true then return req.standingName end
    if req.pvpRank and req.pvpMet ~= true then return req.pvpRankName or tostring(req.pvpRank) end
    return req.standingName or req.pvpRankName
end

-- „Benötigt Thoriumbruderschaft – Freundlich (du: Neutral), laut Client-Tabellen“: Fraktion und Stände mit Blizzards Namen
-- (ezCore), ohne lesbaren eigenen Stand „(dein Stand unbekannt)“; PvP-Rang mit Blizzards Rangtitel
function Where.RequirementText(req)
    if type(req) ~= "table" then return nil end
    local parts = {}
    if (req.faction or req.noFaction) and req.repMet ~= true then
        local text = L.WHERE_REQ_REP:format(req.factionName or L.WHERE_REQ_FACTION, req.standingName or "?")
        local you = req.reactionName and L.WHERE_REQ_YOU:format(req.reactionName) or L.WHERE_REQ_YOU_UNKNOWN
        parts[#parts + 1] = text .. " (" .. you .. ")"
    end
    if req.pvpRank and req.pvpMet ~= true then
        parts[#parts + 1] = L.WHERE_REQ_PVP:format(req.pvpRankName or tostring(req.pvpRank))
    end
    if #parts == 0 then return nil end
    local text = table.concat(parts, ", ")
    -- aus Blizzards Tooltip gelesen (source "tooltip") steht die Zeile schon dort; sonst laut Client-Tabellen
    local src = req.source ~= "tooltip" and Knowledge("SourceText") and Plain(Call(Knowledge("SourceText"), "tables"))
    if type(src) == "string" and src ~= "" then text = text .. ", " .. src end
    return text
end

---------------------------------------------------------------------------
-- Tooltip eines Rezept-Gegenstands
---------------------------------------------------------------------------

-- Farben der Zeilen sind Rollen (Core.Style.COLOR, dazu "hint" = Core.GREY), gezeichnet über ns.TipLines (Welle 23, A2)


local SHOWN = { vendor = true, trainer = true, quest = true, drop = true, object = true, container = true }

-- Eine Zeile „Erhältlich bei“: Händler ohne doppelte Art-Vorsilbe („Erhältlich bei: Name (Gebiet), laut eigenem
-- Besuch“), andere Arten mit ihrer eigenen („Lehrer: Name (Gebiet), laut …“, Blizzards Text „…, laut Client“)
function Where.TipLine(e)
    local src = Where.SourceText(e) or "?"
    if e.kind == "vendor" then
        local name = e.name or (e.id and ("#" .. tostring(e.id))) or "?"
        return L.TIP_WHERE:format(e.zone and (name .. " (" .. e.zone .. ")") or name, src)
    end
    local fn = Knowledge("WhereText")
    local text = fn and Plain(Call(fn, e))
    return text and L.TIP_FROM:format(text, src) or nil
end

-- Rang je Charakter im Beruf des Rezepts (ezCore: Knowledge.CharProfs) – nur Charaktere mit dem Beruf
local function Ranks(prof)
    local fn = Knowledge("CharProfs")
    local out = {}
    if not (fn and prof) then return out end
    for key in pairs(Core.Chars and Core.Chars() or {}) do
        local map = Plain(Call(fn, key))
        local rank = type(map) == "table" and Num(map[prof]) or nil
        if rank then out[#out + 1] = { key = key, rank = rank } end
    end
    table.sort(out, function(a, b)
        if (a.key == Core.charKey) ~= (b.key == Core.charKey) then return a.key == Core.charKey end
        return a.key < b.key
    end)
    return out
end

function Where.TooltipLines(itemID)
    local out = {}
    itemID = Num(itemID)
    local profFn = Knowledge("RecipeItemProfession")
    local prof = itemID and profFn and Plain(Call(profFn, itemID))
    if not prof then return out end
    local recipeID = Knowledge("RecipeOfItem") and Num(Plain((Call(Knowledge("RecipeOfItem"), itemID))))
    local n = 0
    local where = Where.List(recipeID, itemID)
    for _, e in ipairs(where) do
        if SHOWN[e.kind] and n < Where.TIP_MAX then
            local text = Where.TipLine(e)
            if text then
                n = n + 1
                out[#out + 1] = { left = text, color = "normal" }
            end
        end
    end
    -- ohne eigene oder fremde Fundorte: Blizzards Quellentext (Leitlinie 11: der Client zuerst)
    if n == 0 then
        for _, e in ipairs(where) do
            local text = e.kind == "text" and Where.TipLine(e)
            if text then
                n = n + 1
                out[#out + 1] = { left = text, color = "normal" }
                break
            end
        end
    end
    -- Gelernt bzw. lernbar ab – für dich und deine Twinks (nur, wer den Beruf hat)
    local crafters = recipeID and Knowledge("Crafters") and Plain(Call(Knowledge("Crafters"), recipeID)) or {}
    local known = {}
    for _, key in ipairs(type(crafters) == "table" and crafters or {}) do known[key] = true end
    local names = {}
    for _, key in ipairs(type(crafters) == "table" and crafters or {}) do names[#names + 1] = Data.CharLabel(key) end
    if #names > 0 then out[#out + 1] = { left = L.TIP_LEARNED:format(table.concat(names, ", ")), color = "good" } end
    -- Lernstufe: die dieses Gegenstands laut Client-Tabellen (lehren mehrere dasselbe Rezept, verlangt jeder seine eigene),
    -- sonst Where.Skill; stammt sie aus den Tabellen, nennt die Zeile die Quelle wie Where.SkillLine (Leitlinie 11)
    local skill, approx, skillSource
    local CD = Core.ClientData
    local own = recipeID and CD and type(CD.RecipeSkill) == "function" and Num(Plain((Call(CD.RecipeSkill, recipeID, itemID))))
    if own and own > 0 then
        skill, approx, skillSource = own, false, "tables"
    elseif recipeID then
        skill, approx, skillSource = Where.Skill(recipeID, {})
    end
    if not skill then
        local get = Knowledge("Get")
        local f = get and Plain(Call(get, itemID))
        local r = type(f) == "table" and f.recipe
        skill, approx = type(r) == "table" and Num(r.skill) or nil, false
    end
    local parts = {}
    for _, e in ipairs(Ranks(prof)) do
        if not known[e.key] then
            local label = Data.CharLabel(e.key)
            if skill and e.rank < skill then
                parts[#parts + 1] = L.TIP_RANK_MORE:format(label, e.rank, skill - e.rank)
            else
                parts[#parts + 1] = L.TIP_RANK:format(label, e.rank)
            end
        end
    end
    if skill then
        local text = WithTablesSource((approx and L.TIP_LEARN_FROM_APPROX or L.TIP_LEARN_FROM):format(skill), skillSource)
        if #parts > 0 then text = text .. ": " .. table.concat(parts, ", ") end
        out[#out + 1] = { left = text, color = "highlight" }
    elseif #parts > 0 then
        out[#out + 1] = { left = L.TIP_NOT_LEARNED:format(table.concat(parts, ", ")), color = "highlight" }
    end
    -- Ruf bzw. PvP-Rang dieses Gegenstands (P3-ezCraft-05): nur, wenn er dir sicher fehlt – Blizzards Tooltip nennt die
    -- Bedingung selbst, ezCraft ergänzt deinen Stand („du: Neutral“)
    local reqFn = Knowledge("Requirement")
    local req = reqFn and Plain(Call(reqFn, itemID, true))
    if type(req) == "table" and req.met == false then
        local text = Where.RequirementText(req)
        if text then out[#out + 1] = { left = text, color = "bad" } end
    end
    if n == 0 then table.insert(out, 1, { left = L.TIP_WHERE_NONE, color = "hint" }) end
    return out
end

Where.ORDER = 28     -- nach „Rezept und Zutaten“ (27), vor der Einkaufsliste (30)

function Where.Draw(tooltip, itemID)
    local lines = Where.TooltipLines(itemID)
    if #lines == 0 then return 0 end
    Core.Tooltip.Gap(tooltip)   -- ezCores einer Trenner (S-1811-Tooltipabstand): keine doppelte Leerzeile
    ns.TipLines(tooltip, lines)
    return #lines
end

-- Abschnitt im Tooltip (Schalter recipeWhere) → Zahl der Zeilen
function Where.Section(tooltip, itemID)
    if not ns.Enabled("recipeWhere") then return 0 end
    return Where.Draw(tooltip, itemID)
end
Core.Tooltip.AddItemSection("ezCraft.recipeWhere", Where.ORDER, function(tooltip, itemID)
    Where.Section(tooltip, itemID)
end, ADDON)

---------------------------------------------------------------------------
-- Prüfschritt „/ez debug pruefe lernstufe“ (15.12.2026, P3-ezCraft-04 und -05; Entwicklerwerkzeug, Ausgabe deutsch):
-- je nicht gelerntem Rezept des offenen Berufs mit Lernstufe laut Tabelle oder Bedingung die Stufe laut Tabelle neben
-- der aus Blizzards Tooltip des Lehrgegenstands (nur, wenn der Client ihn geladen hat), die Einordnung und die Bedingung
---------------------------------------------------------------------------

Where.CHECK_MAX = 40

function Where.CheckRun(out)
    local list, total, rank = Where.ToLearn()
    out("Fertigkeit im offenen Beruf", rank)
    out("Nicht gelernt (Blizzards Liste)", #list .. " von " .. tostring(total))
    local CD = Core.ClientData
    out("Lernstufe aus den Client-Tabellen (ClientData.RecipeSkill)", CD ~= nil and type(CD.RecipeSkill) == "function", true)
    out("Bedingungen aus ezCore (Knowledge.Requirement)", Knowledge("Requirement") ~= nil, true)
    local shown, blocked, differ = 0, 0, 0
    for _, e in ipairs(list) do
        local item = Knowledge("RecipeItem") and Plain((Call(Knowledge("RecipeItem"), e.recipeID))) or nil
        local fromTable = CD and type(CD.RecipeSkill) == "function" and Plain((Call(CD.RecipeSkill, e.recipeID, item))) or nil
        local tip
        if item and Core.ItemNameByID(item, true) and Knowledge("Get") then
            local f = Plain(Call(Knowledge("Get"), item))
            tip = type(f) == "table" and type(f.recipe) == "table" and Num(f.recipe.skill) or nil
        end
        if e.req then blocked = blocked + 1 end
        if tip and fromTable and tip ~= fromTable then differ = differ + 1 end
        if (fromTable or e.req) and shown < Where.CHECK_MAX then
            shown = shown + 1
            out(("%d %s"):format(e.recipeID, tostring(e.name)), ("Gegenstand %s: Tabelle %s, Tooltip %s, Quelle %s, Gruppe %d%s")
                :format(tostring(item), tostring(fromTable), tip and tostring(tip) or "nicht geladen", tostring(e.skillSource),
                    e.reach, e.req and (" – " .. tostring(Where.RequirementText(e.req))) or ""))
        end
    end
    out("Gezeigt (höchstens " .. Where.CHECK_MAX .. ")", shown)
    out("Mit fehlendem Ruf bzw. Rang", blocked)
    out("Tabelle und Tooltip verschieden", differ, 0)
end

if Core.Debug and Core.Debug.AddCheck then
    Core.Debug.AddCheck("lernstufe", {
        owner = ADDON, combat = true,
        title = "ezCraft: Lernstufe und Ruf der nicht gelernten Rezepte – Tabelle neben Blizzards Tooltip, Gruppe, Bedingung",
        run = function(out) Where.CheckRun(out) end,
    })
end
