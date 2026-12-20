local _, ns = ...
local L = ns.L

--[[
    Gebrauchsgüter für das Leisten-Layout (19.12.2026; Antwort des Nutzers vom 19.12.2026 auf „Welche Gebrauchsgüter
    soll das Leisten-Layout als Ein-Klick-Makros von ezMacro ablegen?“, Mehrfachauswahl, alle vier: „Essen und Trinken,
    Heiltrank und Verband, Ruhestein und Reittier, Klassen-Güter“). ezBars legt sie auf Blizzards Aktionsleiste 5 und
    fragt dafür hier – über ezCore.API("ezMacro").BarMacros und EnsureBarMacro (API.lua); ezBars läuft auch ohne ezMacro
    und sagt dann, dass die Güter ezMacro brauchen.

    Welche Makros: die Ein-Klick-Vorlagen aus Data\OneClick.lua (eine Quelle, keine zweite Liste von Texten) –
      BASE          Essen, Trinken, Heiltrank, Verband, Ruhestein, Reittier, in der Reihenfolge der Antwort
      Klassen-Güter jede Ein-Klick-Vorlage mit dem Feld class der eigenen Klasse, in der Reihenfolge der Daten (Magier:
                    Wasser und Essen herbeizaubern; Hexenmeister: Gesundheits- und Seelenstein; Schurke: Gift je Hand;
                    Schamane: Waffenzauber je Hand)
    Zustand je Makro (nur gelesen, nichts wird angelegt):
      ready    das Makro gibt es: das von ezMacro angelegte, auch umbenannt (OneClick.Locate), sonst eines dieses
               Namens, das kein eigenes des Spielers ist, oder eines unter dem früheren Namen der Vorlage
               (Import.FindEntry, wie beim Übernehmen); name ist dann der Name, unter dem es heute liegt
      create   es fehlt und ließe sich anlegen (Text baubar, Makroplatz frei)
      taken    unter dem Namen liegt ein eigenes Makro des Spielers (OneClick.NameTaken) – ezMacro fasst es nicht an
      nothing  der Text lässt sich gerade nicht bauen (kein passender Gegenstand in den Taschen …; der Grund kommt aus
               Dynamic.Notes)
      full     die Makroplätze des Bereichs sind voll (jedes Makro davor in der Liste, das noch fehlt, zählt mit)
      api      der Client bietet die Makro-Funktionen nicht
    Angelegt wird nur über Goods.Ensure – ezBars ruft es erst beim Ablegen, nach seiner Rückfrage und nur außerhalb des
    Kampfes (CreateMacro ist im Kampf gesperrt; Leitlinie 5). Ein so angelegtes Makro gehört ezMacro wie eines, das der
    Spieler im Reiter „Ein-Klick“ übernommen hat (OneClick.Remember): ezMacro hält es mit dem besten Gegenstand aktuell –
    solange „Ein-Klick-Makros aktuell halten“ (oneClickUpdate) und der Schalter des Helfers (entry.setting, etwa
    oneKeyConjure) an sind. Ist einer aus, bleibt das Makro auf dem Text vom Anlegen (wie ein übernommenes); das Feld
    updates = false sagt es ezBars, und dessen Meldung nach dem Ablegen nennt es.
]]
local Goods = {}
ns.BarGoods = Goods

Goods.BASE = { "oneclick_food", "oneclick_drink", "oneclick_potion", "oneclick_bandage", "general_hearth", "oneclick_mount" }

-- Die Vorlagen der Leisten-Güter dieses Charakters, in der Reihenfolge auf der Leiste
function Goods.Entries()
    local list, seen = {}, {}
    for _, id in ipairs(Goods.BASE) do
        local entry = ns.MACRO_BY_ID[id]
        if entry and not seen[id] then
            seen[id] = true
            list[#list + 1] = entry
        end
    end
    for _, entry in ipairs(ns.MACROS) do
        if entry.category == "oneclick" and entry.class ~= nil and entry.class == ns.playerClass and not seen[entry.id] then
            seen[entry.id] = true
            list[#list + 1] = entry
        end
    end
    return list
end

-- Freie Makroplätze: [true] = Charakter-Makros, [false] = allgemeine
local function Room()
    local numAccount, maxAccount, numChar, maxChar = ns.Import.Counts()
    return { [true] = math.max(0, maxChar - numChar), [false] = math.max(0, maxAccount - numAccount) }
end

local function Name(entry) return ns.Import.CleanName(ns.EntryName(entry)) end

local function Body(entry) return ns.Import.CleanBody((ns.EntryBody(entry))) end

-- Hält ezMacro das Makro aktuell? Vorlagen ohne Platzhalter (keine Form, etwa der Ruhestein) brauchen das nicht.
local function Updates(entry)
    local shaped = entry.category == "oneclick" and entry.needs and ns.OneClick.SHAPES[entry.needs]
    if not shaped then return true end
    return ns.S.oneClickUpdate ~= false and ns.OneClick.SettingOn(entry)
end

-- Zustand einer Vorlage; room wird um jedes Makro kleiner, das noch anzulegen wäre.
local function Status(entry, room)
    local name = Name(entry)
    local status = { key = entry.id, name = name, class = entry.class ~= nil, updates = Updates(entry) }
    if not ns.Import.Available() then
        status.state, status.why = "api", L.ERR_NO_API
        return status
    end
    -- das von ezMacro angelegte Makro, auch wenn der Spieler es umbenannt hat
    local mine = ns.OneClick.Locate(entry)
    local mineName = mine and type(GetMacroInfo) == "function" and ns.Plain((GetMacroInfo(mine))) or nil
    if mine and type(mineName) == "string" and mineName ~= "" then
        status.state, status.index, status.name = "ready", mine, mineName
        return status
    end
    local index, _, found = nil, nil, nil
    if name ~= "" then index, _, found = ns.Import.FindEntry(entry, name) end
    if index then
        if found == name and ns.OneClick.NameTaken(entry) then
            status.state, status.why = "taken", L.BARGOODS_WHY_TAKEN:format(name)
        else
            status.state, status.index, status.name = "ready", index, found or name
        end
        return status
    end
    local body = Body(entry)
    if name == "" or body == "" or #body > ns.Import.MaxChars() then
        local notes = ns.Dynamic.Notes(ns.TemplateBody(entry))
        status.state, status.why = "nothing", notes[1] or L.BARGOODS_WHY_NOTHING
        return status
    end
    local perChar = ns.Import.DefaultPerChar(entry) and true or false
    if room[perChar] <= 0 then
        status.state, status.why = "full", L.BARGOODS_WHY_FULL:format(ns.Import.ScopeLabel(perChar))
        return status
    end
    room[perChar] = room[perChar] - 1
    status.state, status.perChar = "create", perChar
    return status
end

-- Die Leisten-Makros dieses Charakters mit ihrem Zustand (nur lesen). → { { key, name, state, why, exists, class,
-- updates (hält ezMacro es aktuell), index (nur ready) } … } in der Reihenfolge auf der Leiste; leer vor dem Einloggen
function Goods.List()
    local list = {}
    if not (ns.db and ns.playerClass) then return list end
    local room = Room()
    for _, entry in ipairs(Goods.Entries()) do
        local status = Status(entry, room)
        status.exists = status.state == "ready"
        status.perChar = nil
        list[#list + 1] = status
    end
    return list
end

-- Findet das Leisten-Makro key oder legt es an (nur außerhalb des Kampfes; ohne Rückfrage – der Aufrufer hat gefragt).
-- → Name, Index | nil, Grund ("unknown", "combat", "api", "taken", "nothing", "full", "failed"), Text zum Grund
function Goods.Ensure(key)
    if not (ns.db and ns.playerClass) then return nil, "unknown" end
    local entry
    for _, candidate in ipairs(Goods.Entries()) do
        if candidate.id == key then entry = candidate end
    end
    if not entry then return nil, "unknown" end
    if ns.InCombat() then return nil, "combat", ns.CombatText() end
    -- der Platz, der jetzt frei ist (die Liste zählt fehlende Makros davor mit; hier gilt der Stand dieses Augenblicks)
    local status = Status(entry, Room())
    if status.state == "ready" then return status.name, status.index end
    if status.state ~= "create" then return nil, status.state, status.why end
    local icon = entry.icon and ns.MacroIcon(entry) or nil
    local index = ns.Import.Write(nil, status.name, icon, Body(entry), status.perChar)
    if not index then return nil, "failed", L.ERR_FAILED end
    ns.OneClick.Remember(entry, index)
    ns.SettingChanged("macros")
    return status.name, index
end
