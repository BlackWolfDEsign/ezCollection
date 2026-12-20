local ADDON, ns = ...
local L = ns.L
local Core = ezCore

--[[
    Vorrat auffüllen (W-39, MER-05, VP-48; Frage 25 – Empfehlung umgesetzt, Antwort offen):
      - Sollmengen je Charakter (ezMerchantDB.restock[Charakter][itemID] = { amount, name }): Rechtsklick auf das
        Plus an einer Ware oder Menü „Filter“ » „Sollmenge festlegen“ fragt nach der Menge (Core.AskText); 0 streicht.
        Gedacht für Reagenzien, Giftzutaten und Munition – die Liste pflegst du selbst, ezMerchant bringt keine
        fremde Tabelle mit (Leitlinie 10).
      - Knopf „Vorrat auffüllen (Kosten)“ unten im breiten Händlerfenster (neben den Häkchen der Reparatur, wenn Platz
        ist; Blizzards Knopf „Plunder verkaufen“ weicht er aus, Rs.Slot) und immer im Menü „Filter“. Ein Klick kauft
        nur, was dieser Händler führt, bis zur Sollmenge (Bestand in den Taschen über Core.ItemCount), in Teilen wie
        „Mehrere kaufen“ (Merchant.lua, M.StartBuying), auf
        Bezahlbares begrenzt; schließt der Händler, bricht der Kauf ab. Während des Kaufs heißt der Knopf „Anhalten“.
        Waren mit Sonderwährung kauft ezMerchant hier nicht (Blizzard fragt dort nach).
      - Automatik „beim Öffnen des Händlers auffüllen“ (restockAuto) ab Werk aus. Übernimmt schon ein anderes Addon
        das Auffüllen (ns.OtherFor("restock"), Liste in ezCore), füllt ezMerchant nicht von selbst auf und nennt es.
      - Vorschläge (P3-ezMerchant-07, Einstellung restockSuggest, ab Werk an): im Untermenü „Sollmenge festlegen“
        stehen vorn die Waren, die Reagenz eines gelernten Zaubers sind (ezCore: Core.Spells.Reagents, Client-Tabelle
        SpellReagents), und die Munition, die die angelegte Fernkampfwaffe verschießt (ezCore: Core.AmmoType). Ein Klick
        fragt nach der Menge, mit Grund und Quelle im Fragefenster – eingetragen wird nur, was der Spieler bestätigt.
        Der Tooltip von „Vorrat auffüllen“ warnt vor einer Sollmenge für Munition, die die Waffe nicht verschießt.
        Dazu seit der Prüfung vom 15.12.2026 (P4-ezMerchant-02; Entscheidung „Alle nach Empfehlung (Empfohlen)“: markieren
        und vorschlagen, gekauft wird nur nach Bestätigung): Waren, die eine Einkaufsliste braucht (ezCores Core.Lists,
        ezCraft und ezAuction; Vorschlag = Bedarf aller Listen), und Zutaten deiner gelernten Rezepte samt Gifte (ezCore
        Knowledge.RecipesUsing: gesehene Rezepte und die Client-Tabellen, die Berufs- und Giftzutaten führen – etwa Deadly
        Poison 2835 aus Deathweed und Leaded Vial; gelernt laut Knowledge.KnowsRecipe). Beide bekommen auch eine Marke an
        der Ware (Einkaufsliste wie in ezBag, Rezeptzutat eine Schriftrolle); die zeichnet Merchant.lua (Schalter markList).
      - Herkunft (16.12.2026; Entscheidung des Nutzers vom 15.12.2026 zu P4-ezMerchant-02: „Beim Löschen fragen
        (Empfohlen)“): Eine Sollmenge, die du aus dem Vorschlag der Einkaufslisten bestätigt hast, merkt sich die Namen
        aller Listen, deren Bedarf in der Menge steckt (restock[Charakter][itemID].lists). Eine Sollmenge von Hand bleibt
        dabei von Hand, auch wenn du sie über den Vorschlag bestätigst. Wird eine Liste gelöscht (ezCores Nachricht
        LISTS_CHANGED, auch aus ezCraft oder ezAuction), wird die Herkunft still kürzer, solange noch eine ihrer Listen
        besteht – die braucht die Ware weiter. Ist die letzte gelöscht, fragt ezMerchant, ob die Sollmengen mitgehen – bei
        allen Charakteren und in einer Frage für alle gelöschten Listen; „Nein“ behält sie und vergisst nur die Herkunft.
        Umbenennen zieht den Namen nach. Gestrichen wird nur nach „Ja“. Solange die Frage offen ist, kauft „Vorrat
        auffüllen“ diese Sollmengen nicht, auch die Automatik nicht; nach „Nein“ holt die Automatik sie beim offenen
        Händler nach. War ezMerchant beim Löschen nicht geladen, kommt die Frage beim nächsten Händler.
]]

local Rs = {}
ns.Restock = Rs

Rs.MAX_TARGET = 99999         -- mehr fragt der Dialog nicht ab (6 Zeichen)
Rs.MENU_LIMIT = 40            -- so viele Waren im Untermenü „Sollmenge festlegen“
Rs.AUTO_DELAY = 0.5           -- nach dem Öffnen (die Reparatur läuft nach 0,2 s)
Rs.AFTER_SALE = 0.3           -- nach einem automatischen Plunder-Verkauf: derselbe Abstand zur Reparatur
Rs.STOP_GUARD = 0.4           -- der zweite Klick eines Doppelklicks hält nicht an (wie „Alles lernen“)
-- Knopf unten rechts in der Verbreiterung; links davon die Häkchen der Reparatur (etwa 120 breit, Repair.lua)
Rs.BUTTON_W, Rs.CHECKS_W, Rs.MARGIN = 160, 120, 12

local function MerchantOpen() return MerchantFrame ~= nil and MerchantFrame:IsShown() == true end

-- Letzte Zeile von „Meine Sollmengen ändern“, wenn die Liste länger ist als Rs.MENU_LIMIT: „und 3 weitere (alle:
-- /ezh vorrat)“ – der Rest aus ezCore (Core.More, mit Einzahl „und noch 1“; Welle 23), dahinter der Verweis mit dem
-- geltenden Befehl (ns.SlashCmd: /ezh nur, wenn frei – T18-2).
function Rs.MoreText(rest)
    return Core.More(rest, true) .. " " .. L.MENU_RESTOCK_ALL:format(ns.SlashCmd())
end

-- Weg zur Einstellung „Knopf „Vorrat auffüllen““ in der einen Form (Core.SettingsPathText, T18-18)
function Rs.DisabledText()
    return L.RESTOCK_DISABLED:format(Core.SettingsPathText("ezMerchant", "OPT_HEADER_RESTOCK", "OPT_restock", L))
end

---------------------------------------------------------------------------
-- Sollmengen (je Charakter)
---------------------------------------------------------------------------

local function Store()
    local all = ns.db and ns.db.restock
    local key = ns.charKey or Core.charKey
    if type(all) ~= "table" or key == nil then return nil end
    if type(all[key]) ~= "table" then all[key] = {} end
    return all[key]
end

local function Amount(value)
    if type(value) == "table" then value = value.amount end
    value = ns.Num(value)
    return value and value > 0 and math.floor(value) or nil
end

-- Sollmenge eines Gegenstands (itemID) für diesen Charakter oder nil.
function Rs.Target(itemID)
    local store = Store()
    itemID = Core.ItemID(itemID)
    return store and itemID and Amount(store[itemID]) or nil
end

-- Für andere Module (ezCore.API("ezMerchant").RestockTarget, nur lesen): dieselbe Auskunft – ezBags „Platz schaffen“
-- und „Tasche voll“ schlagen nichts vor, was „Vorrat auffüllen“ wieder kauft (P4-ezBag-03, Prüfung vom 15.12.2026).
ns.API.RestockTarget = function(itemID) return Rs.Target(itemID) end

-- Herkunft (Einkaufslisten, aus deren Vorschlag die Menge stammt): nur Namen als Text, ohne doppelte (Groß- und
-- Kleinschreibung gleich, wie Core.Lists.Find). lists: ein Name oder eine Liste von Namen → { Name … } | nil
local function CleanLists(lists)
    if type(lists) == "string" then lists = { lists } end
    if type(lists) ~= "table" then return nil end
    local out, seen = {}, {}
    for _, name in ipairs(lists) do
        if not Core.IsSecret(name) and type(name) == "string" and name ~= "" and not seen[name:lower()] then
            seen[name:lower()] = true
            out[#out + 1] = name
        end
    end
    return #out > 0 and out or nil
end

-- Herkunft eines gespeicherten Eintrags → { Name … } (leer: Sollmenge von Hand)
local function Origins(value)
    return type(value) == "table" and CleanLists(value.lists) or {}
end

-- Herkunft der Sollmenge dieses Charakters für itemID → { Name … } (leer: von Hand oder keine Sollmenge)
function Rs.Origins(itemID)
    local store = Store()
    itemID = Core.ItemID(itemID)
    return Origins(store and itemID and store[itemID] or nil)
end

-- Sollmenge setzen; amount 0 oder nil streicht den Eintrag. lists (freiwillig): Name bzw. Namen der Einkaufslisten, aus
-- deren Vorschlag die Menge stammt (Herkunft); sie ersetzen die gemerkte, ohne lists bleibt die gemerkte.
-- → true, wenn gespeichert.
function Rs.SetTarget(itemID, amount, name, lists)
    local store = Store()
    itemID = Core.ItemID(itemID)
    if not (store and itemID) then return false end
    amount = ns.Num(amount)
    if not amount or amount <= 0 then
        store[itemID] = nil
    else
        local old = type(store[itemID]) == "table" and store[itemID] or {}
        store[itemID] = { amount = math.min(Rs.MAX_TARGET, math.floor(amount)), name = name or old.name,
            lists = CleanLists(lists) or CleanLists(old.lists) }
    end
    Rs.Update()
    return true
end

-- Alle Sollmengen: { { id, amount, name } … } nach Name.
function Rs.List()
    local list = {}
    for id, value in pairs(Store() or {}) do
        local amount = Amount(value)
        if amount then
            local name = Core.ItemNameByID(id, true) or (type(value) == "table" and value.name) or ("#" .. tostring(id))
            list[#list + 1] = { id = id, amount = amount, name = name }
        end
    end
    table.sort(list, function(a, b) return a.name < b.name end)
    return list
end

function Rs.Clear()
    local all = ns.db and ns.db.restock
    local key = ns.charKey or Core.charKey
    if type(all) == "table" and key ~= nil then all[key] = {} end
    Rs.Update()
end

-- Vergisst ezCore einen Charakter, vergisst ezMerchant seine Sollmengen mit.
Core.Listen("CHAR_FORGOTTEN", function(key)
    if ns.db and type(ns.db.restock) == "table" and key ~= nil then ns.db.restock[key] = nil end
end, ADDON)

---------------------------------------------------------------------------
-- Herkunft aus einer Einkaufsliste: beim Löschen der Liste fragen (16.12.2026)
---------------------------------------------------------------------------

local function SameList(a, b)
    return type(a) == "string" and type(b) == "string" and a:lower() == b:lower()
end

-- fn(char, store, id, value) für jede Sollmenge aller Charaktere (nur Einträge als Tabelle)
local function EachEntry(fn)
    local all = ns.db and ns.db.restock
    for char, store in pairs(type(all) == "table" and all or {}) do
        if type(store) == "table" then
            for id, value in pairs(store) do
                if type(value) == "table" then fn(char, store, id, value) end
            end
        end
    end
end

-- Umbenannt: den Namen in jeder Herkunft nachziehen (bei allen Charakteren) → Zahl der Einträge
local function RenameOrigin(oldName, newName)
    local count = 0
    EachEntry(function(_, _, _, value)
        local lists, hit = Origins(value), false
        for i, n in ipairs(lists) do
            if SameList(n, oldName) then lists[i], hit = newName, true end
        end
        if hit then
            value.lists = CleanLists(lists)
            count = count + 1
        end
    end)
    return count
end

-- Herkünfte, deren Einkaufsliste es nicht mehr gibt → { [Name klein] = Name } (nur mit geladenem ezCore-Speicher;
-- vorher kennt Core.Lists keine Liste und jede Herkunft sähe gelöscht aus)
local function GoneSet()
    local Lists, out = Core.Lists, {}
    if not (Lists and type(Lists.Find) == "function" and type(Core.db) == "table") then return out end
    EachEntry(function(_, _, _, value)
        for _, n in ipairs(Origins(value)) do
            if out[n:lower()] == nil and not Lists.Find(n) then out[n:lower()] = n end
        end
    end)
    return out
end

local function ByName(a, b) return a:lower() < b:lower() end

-- Namen der Herkünfte, deren Einkaufsliste es nicht mehr gibt → Liste, nach Name
function Rs.GoneLists()
    local out = {}
    for _, n in pairs(GoneSet()) do out[#out + 1] = n end
    table.sort(out, ByName)
    return out
end

-- Gelöschte Listen (gone: { [klein] = Name }) aus jeder Herkunft nehmen, bei allen Charakteren. Nennt die Herkunft noch
-- eine Liste, die es gibt, wird sie nur kürzer: Diese Liste braucht die Ware weiter. Sonst je mode: "remove" streicht
-- die Sollmenge, "keep" behält sie ohne Herkunft (wie von Hand), nil lässt sie für die Frage stehen.
-- → Zahl der gestrichenen bzw. behaltenen Sollmengen
local function Settle(gone, mode)
    local Lists, count = Core.Lists, 0
    EachEntry(function(_, store, id, value)
        local living, dead = {}, false
        for _, n in ipairs(Origins(value)) do
            if gone[n:lower()] and not (Lists and type(Lists.Find) == "function" and Lists.Find(n)) then
                dead = true
            else
                living[#living + 1] = n
            end
        end
        if not dead then return end
        if #living > 0 then
            value.lists = living
        elseif mode == "remove" then
            store[id] = nil
            count = count + 1
        elseif mode == "keep" then
            value.lists = nil
            count = count + 1
        end
    end)
    return count
end

-- Sollmengen aller Charaktere, deren Herkunft nur Listen aus gone nennt → { { char, id, amount, name, own } … } (deine
-- zuerst, dann nach Name – die Frage nennt so je Ware deine Menge) und die Namen dieser Listen, nach Name
local function Orphans(gone)
    local out, used = {}, {}
    local me = ns.charKey or Core.charKey
    EachEntry(function(char, _, id, value)
        local origins, amount = Origins(value), Amount(value)
        if #origins == 0 or not amount then return end
        for _, n in ipairs(origins) do
            if not gone[n:lower()] then return end
        end
        for _, n in ipairs(origins) do used[n:lower()] = n end
        out[#out + 1] = { char = char, id = id, amount = amount, own = char == me,
            name = Core.ItemNameByID(id, true) or value.name or ("#" .. tostring(id)) }
    end)
    table.sort(out, function(a, b)
        if a.own ~= b.own then return a.own end
        if a.name ~= b.name then return a.name < b.name end
        return tostring(a.char) < tostring(b.char)
    end)
    local names = {}
    for _, n in pairs(used) do names[#names + 1] = n end
    table.sort(names, ByName)
    return out, names
end

Rs.ASK_ITEMS = 5          -- so viele Waren nennt die Frage beim Namen, dann „und n weitere“
Rs.ASK_LISTS = 3          -- so viele Einkaufslisten nennen Frage und Menü beim Namen, dann „und n weitere“

-- Namen von Einkaufslisten für Menü und Frage: „A, B, C und 2 weitere“; quoted: jeder in Anführungszeichen
function Rs.ListNames(names, quoted)
    local parts = {}
    for i = 1, math.min(#names, Rs.ASK_LISTS) do
        parts[i] = quoted and L.RESTOCK_LIST_GONE_NAME:format(names[i]) or names[i]
    end
    local text = table.concat(parts, ", ")
    if #names > #parts then text = text .. " " .. Core.More(#names - #parts, true) end
    return text
end

-- „aus der Einkaufsliste „A““ bzw. „aus den Einkaufslisten „A“, „B““ – für die Meldung nach der Antwort
local function FromText(names)
    if #names == 1 then return L.RESTOCK_LIST_GONE_FROM:format(names[1]) end
    return L.RESTOCK_LIST_GONE_FROM_MANY:format(Rs.ListNames(names, true))
end

local open        -- offene Frage zu gelöschten Listen: { key, gone = { [Name klein] = Name } } | nil
local autoWaits   -- die Automatik beim Öffnen hat Sollmengen übersprungen, die auf die Antwort warten

-- Wartet die Sollmenge value auf die Antwort der offenen Frage? (ihre Herkunft nennt nur Listen dieser Frage)
local function Held(value)
    if not open then return false end
    local origins = Origins(value)
    if #origins == 0 then return false end
    for _, n in ipairs(origins) do
        if not open.gone[n:lower()] then return false end
    end
    return true
end

-- Dasselbe für die Sollmenge dieses Charakters an itemID (Plan, Tooltip, Prüfungen)
function Rs.Held(itemID)
    local store = Store()
    itemID = Core.ItemID(itemID)
    return store ~= nil and itemID ~= nil and Held(store[itemID])
end

-- Nach „Nein“: hat die Automatik beim offenen Händler Sollmengen übersprungen, holt sie sie jetzt nach (Rs.Run prüft
-- Kampf, Schalter und Händler noch einmal)
local function AutoAfterAnswer()
    if not autoWaits then return end
    autoWaits = nil
    if MerchantOpen() and ns.Enabled("restock") and ns.Enabled("restockAuto") and not Rs.Other() then
        ns.Try("RestockAuto", Rs.Run, true)
    end
end

-- Gelöschte Einkaufslisten mit Sollmengen: eine Frage für alle (Core.Confirm), ob die Sollmengen mitgehen. „Ja“ streicht
-- sie bei allen Charakteren, „Nein“ behält sie und vergisst die Herkunft (keine zweite Frage). Nennt eine Herkunft noch
-- eine Liste, die es gibt, wird sie vorher still kürzer (Settle). Bis zur Antwort kauft „Vorrat auffüllen“ diese
-- Sollmengen nicht (Held). force: auch fragen, wenn genau diese Frage schon offen ist – beim Händler stellt das eine
-- Frage wieder, die ohne Antwort verschwand. → true, wenn gefragt wurde
function Rs.AskGone(force)
    local gone = GoneSet()
    if not next(gone) then return false end
    Settle(gone)
    local entries, names = Orphans(gone)
    if #entries == 0 then return false end
    local key = table.concat(names, "\n"):lower()
    if open and open.key == key and not force then return false end
    local items, seen, distinct = {}, {}, 0
    for _, e in ipairs(entries) do
        if not seen[e.id] then
            seen[e.id] = true
            distinct = distinct + 1
            if #items < Rs.ASK_ITEMS then items[#items + 1] = L.RESTOCK_LIST_GONE_ITEM:format(e.name, e.amount) end
        end
    end
    local text = table.concat(items, ", ")
    if distinct > #items then text = text .. " " .. Core.More(distinct - #items, true) end
    local prompt
    if #names == 1 then
        prompt = L.RESTOCK_LIST_GONE:format(names[1], #entries, text)
    else
        prompt = L.RESTOCK_LIST_GONE_MANY:format(Rs.ListNames(names, true), #entries, text)
    end
    local set = {}
    for _, n in ipairs(names) do set[n:lower()] = n end
    local mine, from = { key = key, gone = set }, FromText(names)
    -- vor Core.Confirm: ersetzt diese Frage eine ältere, räumt deren onCancel („replaced“) diese nicht ab
    open = mine
    Core.Confirm(prompt, function()
        if open == mine then open = nil end
        autoWaits = nil
        local n = Settle(set, "remove")
        ns.Print(Core.Plural(n, L.RESTOCK_LIST_GONE_REMOVED_ONE, L.RESTOCK_LIST_GONE_REMOVED_MANY, from))
        Rs.Update()
    end, { owner = ADDON, accept = L.RESTOCK_LIST_GONE_ACCEPT, onCancel = function(reason)
        if open == mine then open = nil end
        if reason ~= "no" then return Rs.Update() end   -- ersetzt oder geschlossen: beim nächsten Anlass wieder fragen
        local n = Settle(set, "keep")
        ns.Print(Core.Plural(n, L.RESTOCK_LIST_GONE_KEPT_ONE, L.RESTOCK_LIST_GONE_KEPT_MANY, from, L.MENU_RESTOCK_MINE))
        Rs.Update()
        AutoAfterAnswer()
    end })
    Rs.Update()
    return true
end

-- Nach jeder Änderung der gemeinsamen Listen (ezCores LISTS_CHANGED: Liste | nil, bisheriger Name beim Umbenennen):
-- umbenannt → Herkunft nachziehen; gelöscht (nil) → fragen (Rs.AskGone; dieselbe offene Frage nicht noch einmal)
function Rs.ListsChanged(list, oldName)
    if type(list) == "table" and type(oldName) == "string" and type(list.name) == "string" then
        RenameOrigin(oldName, list.name)
        return
    end
    if list ~= nil then return end
    Rs.AskGone(false)
end
Core.Listen("LISTS_CHANGED", function(list, oldName) ns.Try("RestockLists", Rs.ListsChanged, list, oldName) end, ADDON)

-- Übernimmt schon ein anderes Addon das Auffüllen? Name oder nil (ezCore, OtherAddOns.lua; jeder Aufruf frisch).
function Rs.Other()
    return (ns.OtherFor("restock"))
end

---------------------------------------------------------------------------
-- Was würde gekauft?
---------------------------------------------------------------------------

local function ItemAt(index)
    local id = GetMerchantItemID and ns.Num(GetMerchantItemID(index))
    if not id then
        local link = GetMerchantItemLink(index)
        id = link and Core.ItemID(link)
    end
    return id
end
Rs.ItemAt = ItemAt

--[[
    Rs.Plan() → {
      entries = { { index, id, link, name, have, want, buy, cost, unit, chunk } … }   was gekauft wird, Reihenfolge der Waren
      total   = Kosten in Kupfer
      sold    = Zahl der Sollmengen, die dieser Händler führt (ohne die wartenden)
      full    = davon schon erreicht
      held    = Zahl der Sollmengen dieses Händlers, die auf die Frage zu einer gelöschten Einkaufsliste warten (Held)
      short   = { { name, want, can } … }   zu wenig Gold (gekauft wird so viel, wie reicht)
      special = { name … }                  Sonderwährung oder nicht kaufbar: nicht hier
      soldOut = { name … }                  begrenzter Vorrat des Händlers, gerade ausverkauft
    }
]]
function Rs.Plan()
    local plan = { entries = {}, total = 0, sold = 0, full = 0, held = 0, short = {}, special = {}, soldOut = {} }
    local store = Store()
    if not (store and next(store) and MerchantOpen() and GetMerchantNumItems and C_MerchantFrame) then return plan end
    local money = ns.Num(GetMoney()) or 0
    local seen = {}
    for index = 1, ns.Num(GetMerchantNumItems()) or 0 do
        local id = ItemAt(index)
        local want = id and not seen[id] and Amount(store[id])
        if want and Held(store[id]) then          -- wartet auf die Antwort: nicht kaufen, auch nicht von Hand
            seen[id] = true
            plan.held = plan.held + 1
            want = nil
        end
        if want then
            seen[id] = true
            plan.sold = plan.sold + 1
            local info = C_MerchantFrame.GetItemInfo(index)
            local have = Core.ItemCount(id)
            local need = want - have
            local name = info and Core.Plain(info.name) or Core.ItemNameByID(id, true) or ("#" .. id)
            if need <= 0 then
                plan.full = plan.full + 1
            elseif not info or info.hasExtendedCost or info.isPurchasable == false then
                plan.special[#plan.special + 1] = name
            elseif ns.Num(info.numAvailable) == 0 then          -- -1 heißt unbegrenzt, 0 ausverkauft
                plan.soldOut[#plan.soldOut + 1] = name
            else
                local unit = math.max(1, ns.Num(info.stackCount) or 1)
                local price = math.max(0, ns.Num(info.price) or 0)          -- Preis je Bündel (unit Stück)
                local bundles = math.ceil(need / unit)
                local stock = ns.Num(info.numAvailable)
                if stock and stock >= 0 then bundles = math.min(bundles, stock) end
                if price > 0 and bundles * price > money then
                    local can = ns.Merchant.Bundles(money, price)          -- ganze Bündel, wie M.Affordable
                    plan.short[#plan.short + 1] = { name = name, want = bundles * unit, can = can * unit }
                    bundles = can
                end
                if bundles > 0 then
                    local cost = bundles * price
                    plan.entries[#plan.entries + 1] = { index = index, id = id, link = GetMerchantItemLink(index), name = name,
                        have = have, want = want, buy = bundles * unit, cost = cost, unit = unit,
                        chunk = ns.Merchant.Chunk(index, unit) }
                    plan.total = plan.total + cost
                    money = money - cost
                end
            end
        end
    end
    return plan
end

---------------------------------------------------------------------------
-- Kaufen: eine Ware nach der anderen, jede in Teilen (M.StartBuying)
---------------------------------------------------------------------------

-- Warum nichts zu kaufen ist (Plan ohne Einträge): Text für Chat und Tooltip.
function Rs.EmptyReason(plan)
    if plan.sold == 0 then return (plan.held or 0) > 0 and L.RESTOCK_HELD or L.RESTOCK_NOT_SOLD end
    if #plan.short > 0 then return L.RESTOCK_NO_MONEY end
    local parts = Rs.Notes(plan)
    if plan.full == plan.sold then table.insert(parts, 1, L.RESTOCK_FULL) end
    if #parts == 0 then return L.RESTOCK_FULL end
    return table.concat(parts, " ")
end

-- Hinweise zu Waren, die hier nicht gekauft werden (ausverkauft, Sonderwährung, wartet auf die Frage zu einer
-- gelöschten Einkaufsliste). → { Text … }
function Rs.Notes(plan)
    local parts = {}
    if #plan.soldOut > 0 then parts[#parts + 1] = L.RESTOCK_SOLD_OUT:format(table.concat(plan.soldOut, ", ")) end
    if #plan.special > 0 then parts[#parts + 1] = L.RESTOCK_SPECIAL:format(table.concat(plan.special, ", ")) end
    if (plan.held or 0) > 0 then parts[#parts + 1] = L.RESTOCK_HELD end
    return parts
end

local run          -- { entries, pos, done = { { name, n } }, spent, short, notes, current, entry }

local function Summary(done)
    local parts = {}
    for _, d in ipairs(done) do
        if d.n > 0 then parts[#parts + 1] = L.RESTOCK_ITEM:format(d.n, d.name) end
    end
    return table.concat(parts, ", ")
end

local function Finish(stopped)
    local job = run
    run = nil
    if not job then return end
    local bought = Summary(job.done)
    if bought == "" then
        ns.Print(stopped and L.RESTOCK_STOPPED_NONE or L.RESTOCK_NOTHING_BOUGHT)
    elseif stopped then
        ns.Print(L.RESTOCK_STOPPED:format(bought, ns.Money(job.spent)))
    else
        ns.Print(L.RESTOCK_DONE:format(bought, ns.Money(job.spent)))
    end
    for _, s in ipairs(job.short or {}) do
        ns.Print(L.RESTOCK_SHORT:format(s.name, s.can, s.want))
    end
    for _, text in ipairs(job.notes or {}) do ns.Print(text) end
    Rs.Update()
end

local function Record(entry, n)
    n = math.max(0, ns.Num(n) or 0)
    run.done[#run.done + 1] = { name = entry.link or entry.name, n = n }
    if entry.buy > 0 then run.spent = run.spent + math.floor(entry.cost * n / entry.buy + 0.5) end
end

local Next
-- Nächste Ware nach dem Abstand zwischen zwei Käufen – nur, solange derselbe Lauf noch läuft (ein neuer Lauf nach
-- „Anhalten“ hat seine eigene Kette).
local function NextLater(job) C_Timer.After(ns.Merchant.STEP_DELAY, function() if run == job then Next() end end) end

Next = function()
    local job = run
    if not job then return end
    if not MerchantOpen() then return Finish(true) end
    -- Schickt gerade ein Kauf von Hand seine Teile ab (Alt+Klick, während der letzte Teil der vorigen Ware noch auf
    -- Antwort wartete), geht es danach weiter – vorher hielt das Auffüllen hier an (Gegenprüfung vom 17.12.2026)
    if ns.Merchant.Buying() then return NextLater(job) end
    job.pos = job.pos + 1
    local entry = job.entries[job.pos]
    if not entry then return Finish(false) end
    if GetMerchantItemLink(entry.index) ~= entry.link then return Next() end   -- Liste hat sich verschoben
    local current = { index = entry.index, link = entry.link, name = entry.name, left = entry.buy, total = entry.buy,
        bought = 0, chunk = entry.chunk }
    current.onDone = function(j)
        if run ~= job then return end
        Record(entry, j.bought)
        job.current = nil
        NextLater(job)
    end
    current.onStop = function(_, got)
        if run ~= job then return end
        Record(entry, got)
        job.current = nil
        Finish(true)
    end
    job.current, job.entry = current, entry
    if not ns.Merchant.StartBuying(current) then
        job.current = nil
        Finish(true)
    end
end

function Rs.Busy() return run ~= nil end

-- Auffüllen beginnen. auto = true: Automatik beim Öffnen (still, wenn nichts fehlt; fragt nie nach).
-- Die Automatik kauft nie im Kampf (Gesamtreview 18.11.2026, T1-6; docs/blizzard-regeln.md Tabelle 5): im Kampf
-- wartet sie bis danach (ns.AfterCombat) und läuft nur, wenn der Händler dann noch offen ist; beginnt ein Kampf
-- während des Auffüllens, hält sie an. Der Klick auf „Vorrat jetzt auffüllen“ bleibt auch im Kampf möglich
-- (BuyMerchantItem ist nicht geschützt; der Spieler hat geklickt).
-- → true, wenn ein Kauf beginnt (oder die Rückfrage bei hohen Kosten offen ist).
function Rs.Run(auto)
    if run then return false end
    if auto and ns.InCombat() then
        -- nach dem Kampf die Bedingungen von MERCHANT_SHOW erneut prüfen (Gegenprüfung P17: Schalter im Kampf
        -- ausgeschaltet oder ein anderes Addon füllt inzwischen auf – dann nichts kaufen)
        ns.AfterCombat(function()
            if MerchantOpen() and ns.Enabled("restockAuto") and not Rs.Other() then
                ns.Try("RestockAuto", Rs.Run, true)
            end
        end, "restockAuto")
        return false
    end
    if not ns.Enabled("restock") then          -- Einstellung aus: auch „Vorrat jetzt auffüllen“ ruht
        if not auto then ns.Print(Rs.DisabledText()) end
        return false
    end
    if not MerchantOpen() then
        if not auto then ns.Print(L.RESTOCK_NEED_MERCHANT) end
        return false
    end
    local M = ns.Merchant
    if not (M and M.StartBuying) or M.Buying() then return false end
    local plan = Rs.Plan()
    -- Sollmengen, die auf die Frage zu einer gelöschten Einkaufsliste warten: nach „Nein“ holt die Automatik sie nach
    if auto and plan.held > 0 then autoWaits = true end
    if #plan.entries == 0 then
        if not auto then ns.Print(Rs.EmptyReason(plan)) end
        return false
    end
    local function Go()
        if run or not MerchantOpen() or M.Buying() then return end
        run = { entries = plan.entries, pos = 0, done = {}, spent = 0, short = plan.short, notes = Rs.Notes(plan),
            started = GetTime(), auto = auto == true }
        Next()
        Rs.Update()
    end
    local high = _G.MERCHANT_HIGH_PRICE_COST or 1500000
    if plan.total >= high then
        if auto then
            ns.Print(L.RESTOCK_AUTO_HIGH:format(ns.Money(plan.total)))
            return false
        end
        Core.Confirm(L.RESTOCK_CONFIRM:format(ns.Money(plan.total)), Go)
        return true
    end
    Go()
    return true
end

-- Anhalten (der Knopf heißt während des Kaufs „Anhalten“). → true, wenn ein Lauf angehalten wurde.
function Rs.Stop()
    if not run then return false end
    if run.current and ns.Merchant.StopBuying() then return true end   -- onStop beendet den Lauf
    Finish(true)
    return true
end

function Rs.Click()
    if run then
        if GetTime() - (run.started or 0) < Rs.STOP_GUARD then return false end
        return Rs.Stop()
    end
    return Rs.Run(false)
end

-- Händler zu: Merchant.lua hält den laufenden Teil beim Schließen an (OnHide → M.StopBuying) und ruft dessen onStop
-- – das zählt, was gekauft war, und beendet den Lauf. Hier nur der Ersatzweg: kam MERCHANT_CLOSED vor dem OnHide,
-- hält es den Teil selbst an; lief gerade kein Teil (Abstand zwischen zwei Waren), beendet es den Lauf.
ns.On("MERCHANT_CLOSED", function()
    autoWaits = nil
    if not run then return end
    if run.current and ns.Merchant.StopBuying() then return end   -- Teil lief noch: onStop zählt und beendet
    if run.current and run.entry then
        Record(run.entry, run.current.bought)
        run.current = nil
    end
    Finish(true)
end)

-- Kampfbeginn während der Automatik: anhalten (T1-6); von Hand Begonnenes läuft weiter.
ns.On("PLAYER_REGEN_DISABLED", function()
    if run and run.auto then Rs.Stop() end
end)

-- Automatik beim Öffnen: steht ein automatischer Plunder-Verkauf an, erst nach dessen Ende und nach der Reparatur
-- (Rs.AFTER_SALE; P3-ezMerchant-05 – vorher plante sie mit dem Gold vor dem Verkauf und kaufte zu wenig), sonst nach
-- Rs.AUTO_DELAY. Schalter und fremdes Addon werden dann noch einmal gefragt; Händler offen und Kampf prüft Rs.Run.
ns.On("MERCHANT_SHOW", function()
    -- Liste gelöscht, während ezMerchant nicht geladen war: die Frage zu ihren Sollmengen jetzt (Rs.AskGone; auch wenn
    -- dieselbe Frage noch offen scheint). Bis zur Antwort überspringt die Automatik diese Sollmengen (Rs.Plan, held).
    Rs.AskGone(true)
    if not (ns.Enabled("restock") and ns.Enabled("restockAuto")) or Rs.Other() then return end
    local function Auto()
        if ns.Enabled("restockAuto") and not Rs.Other() then ns.Try("RestockAuto", Rs.Run, true) end
    end
    local J = ns.Junk
    if J and J.AfterAutoSale then J.AfterAutoSale(Rs.AUTO_DELAY, Rs.AFTER_SALE, Auto) else C_Timer.After(Rs.AUTO_DELAY, Auto) end
end)

-- Hinweis am Händler (ezCores Hinweis-Helfer, einmal je Account; Antwort des Nutzers vom 17.11.2026: was ohne Klick
-- Gold kostet, ist ab Werk aus und bekommt einen Hinweis mit Knopf „Einschalten“). restockAuto war schon aus. Nur mit
-- eingeschaltetem „Vorrat auffüllen“ und mindestens einer Sollmenge, und solange kein anderes Addon auffüllt.
function Rs.RegisterOptInHint()
    local Hint = Core.OptInHint
    if not (Hint and Hint.Register) then return false end
    return Hint.Register("ezMerchant.restockAuto", {
        owner = ADDON,
        window = "merchant",
        label = function() return L.OPT_restockAuto end,
        what = function() return L.OPTIN_restockAuto end,
        isOn = function() return ns.Enabled("restockAuto") == true end,
        enable = function()
            ns.SetSetting("restockAuto", true)
            return ns.Enabled("restockAuto") == true
        end,
        applies = function() return ns.Enabled("restock") == true and #Rs.List() > 0 and Rs.Other() == nil end,
    })
end
Rs.RegisterOptInHint()

---------------------------------------------------------------------------
-- Vorschläge für Sollmengen (P3-ezMerchant-07): aus den Client-Tabellen, der Spieler bestätigt oder ändert die Menge
-- (Entscheidung vom 14.12.2026). ezMerchant führt keine eigene Liste: Reagenzien über ezCore (Core.Spells.Reagents,
-- Client-Tabelle SpellReagents), Munitionsart über ezCore (Core.AmmoType: zur Laufzeit die Unterart der Waffe, die
-- Regel gegen die Client-Tabelle Item, Spalte AmmunitionType, geprüft – Abweichungen im Kopf von Core.AmmoType).
---------------------------------------------------------------------------

-- Reagenzien der gelernten Zauber laut Client-Tabellen: { [itemID] = Name des Zaubers } – je Zauber der höchste
-- gelernte Rang (sein Reagenz brauchst du; Core.Spells.ForEachKnown). Ohne Tabellen oder Zauberbuch leer.
function Rs.KnownReagents()
    local S, out = Core.Spells, {}
    if not (S and type(S.ForEachKnown) == "function" and type(S.Reagents) == "function") then return out end
    local ok, err = pcall(S.ForEachKnown, function(entry)
        local id = type(entry) == "table" and ns.Num(entry.maxID) or nil
        local list = id and S.Reagents(id) or nil
        for _, r in ipairs(type(list) == "table" and list or {}) do
            local item = type(r) == "table" and ns.Num(r.item) or nil
            if item and out[item] == nil and type(entry.name) == "string" then out[item] = entry.name end
        end
    end)
    if not ok then ns.Error(err, "Restock.KnownReagents") end
    return out
end

-- Munitionsart der angelegten Fernkampfwaffe (2 Pfeile, 3 Kugeln) oder nil – ezCores Regel (Core.WeaponAmmo), dieselbe
-- wie für ezBags „Platz schaffen“.
function Rs.WeaponAmmo()
    if type(Core.WeaponAmmo) ~= "function" then return nil end
    return Core.WeaponAmmo()
end

-- Munitionsart einer Ware (Art Projectile: Unterart 2 Pfeil, 3 Kugel) oder nil – ezCores Regel (Core.AmmoOf).
function Rs.AmmoOf(itemID)
    if type(Core.AmmoOf) ~= "function" then return nil end
    return Core.AmmoOf(itemID)
end

-- Bedarf der Einkaufslisten an einem Gegenstand (ezCore, Core.Lists.NeedFor: alle Listen zusammen), der Name der ersten
-- Liste, die ihn braucht, und die Namen aller Listen, deren Bedarf darin steckt (Reihenfolge von Core.Lists.All)
-- → Bedarf, Listenname, { Name … } | nil
function Rs.ListNeed(itemID)
    local Lists = Core.Lists
    itemID = Core.ItemID(itemID)
    if not (itemID and Lists and type(Lists.NeedFor) == "function") then return nil end
    local ok, need = pcall(Lists.NeedFor, itemID)
    need = ok and ns.Num(need) or nil
    if not need or need <= 0 then return nil end
    local names = {}
    if type(Lists.All) == "function" and type(Lists.Needs) == "function" then
        for _, list in ipairs(Lists.All()) do
            local okList, map = pcall(Lists.Needs, list)
            if okList and type(map) == "table" and (ns.Num(map[itemID]) or 0) > 0 and type(list.name) == "string" then
                names[#names + 1] = list.name
            end
        end
    end
    return need, names[1], names
end

-- Zutat eines gelernten Rezepts (auch Gifte)? ezCore: Knowledge.RecipesUsing (gesehene Rezepte vor denen der
-- Client-Tabellen), gelernt laut Knowledge.KnowsRecipe (Berufsfenster bzw. Zauberbuch) → { recipe = Name, recipeID,
-- source = "seen" | "tables" } | nil
function Rs.RecipeUse(itemID)
    local K = Core.Knowledge
    itemID = Core.ItemID(itemID)
    if not (itemID and K and type(K.RecipesUsing) == "function" and type(K.KnowsRecipe) == "function") then return nil end
    local ok, list = pcall(K.RecipesUsing, itemID)
    for _, e in ipairs(ok and type(list) == "table" and list or {}) do
        local id = type(e) == "table" and ns.Num(e.recipeID) or nil
        if id and K.KnowsRecipe(id) then
            local name = type(e.recipe) == "table" and Core.Plain(e.recipe.n) or nil
            return { recipe = name or ("#" .. id), recipeID = id, source = e.source }
        end
    end
    return nil
end

-- Vorschlag für eine Ware: { kind = "reagent", spell = Zauber } | { kind = "ammo", ammo = Art } |
-- { kind = "list", lists = { Name … }, list = Name (nur bei genau einer Liste), need = Bedarf aller Listen } |
-- { kind = "recipe", recipe = Name, recipeID, source } | nil.
-- reagents: Rs.KnownReagents(), ammo: Rs.WeaponAmmo() – einmal je Menü gerechnet.
function Rs.Suggestion(itemID, reagents, ammo)
    itemID = Core.ItemID(itemID)
    if not itemID then return nil end
    local spell = type(reagents) == "table" and reagents[itemID] or nil
    if spell then return { kind = "reagent", spell = spell } end
    if ammo and Rs.AmmoOf(itemID) == ammo then return { kind = "ammo", ammo = ammo } end
    local need, _, lists = Rs.ListNeed(itemID)
    if need then return { kind = "list", lists = lists, list = #lists == 1 and lists[1] or nil, need = need } end
    local use = Rs.RecipeUse(itemID)
    if use then return { kind = "recipe", recipe = use.recipe, recipeID = use.recipeID, source = use.source } end
    return nil
end

-- Grund im Menü („Reagenz für Teleportieren: Sturmwind“) bzw. Grund und Quelle im Fragefenster (Leitlinie 11).
function Rs.SuggestionWhy(s)
    if type(s) ~= "table" then return nil end
    if s.kind == "reagent" then return L.RESTOCK_WHY_REAGENT:format(s.spell) end
    if s.kind == "list" then
        -- die Menge ist der Bedarf aller Listen: bei mehreren alle beim Namen (Rs.ListNames), nicht nur die erste
        local lists = type(s.lists) == "table" and s.lists or (s.list and { s.list }) or {}
        if #lists == 1 then return L.RESTOCK_WHY_LIST:format(lists[1]) end
        if #lists > 1 then return L.RESTOCK_WHY_LIST_MANY:format(Rs.ListNames(lists)) end
        return L.RESTOCK_WHY_LISTS
    end
    if s.kind == "recipe" then return L.RESTOCK_WHY_RECIPE:format(s.recipe or "?") end
    return L.RESTOCK_WHY_AMMO
end

function Rs.SuggestionText(s, name)
    if type(s) ~= "table" then return nil end
    if s.kind == "reagent" then
        local CD = Core.ClientData
        local source = CD and type(CD.SourceText) == "function" and CD.SourceText("reagents") or "?"
        return L.RESTOCK_SUGGEST_SOURCE_REAGENT:format(s.spell, source)
    end
    if s.kind == "list" then
        -- „für Einkaufsliste <Name>“ bzw. „für deine Einkaufslisten“: derselbe Grund wie im Menü (Rs.SuggestionWhy)
        return L.RESTOCK_SUGGEST_SOURCE_LIST:format(Rs.SuggestionWhy(s), ns.Num(s.need) or 0)
    end
    if s.kind == "recipe" then
        local CD = Core.ClientData
        local source = s.source == "tables" and (CD and type(CD.SourceText) == "function" and CD.SourceText("recipes")
            or L.RESTOCK_RECIPE_TABLES) or L.RESTOCK_RECIPE_SEEN
        return L.RESTOCK_SUGGEST_SOURCE_RECIPE:format(s.recipe or "?", source)
    end
    return L.RESTOCK_SUGGEST_SOURCE_AMMO:format(name or "?", L.RESTOCK_AMMO_SOURCE)
end

-- Waren für das Untermenü „Sollmenge festlegen“: die stapelbaren dieses Händlers, mit eingeschalteten Vorschlägen
-- (restockSuggest) die vorgeschlagenen zuerst, höchstens Rs.MENU_LIMIT. → { { index, id, label, suggestion } … }
function Rs.SetList()
    local out, seen = {}, {}
    if not MerchantOpen() then return out end
    local suggest = ns.Enabled("restockSuggest")
    local reagents = suggest and Rs.KnownReagents() or nil
    local ammo = suggest and Rs.WeaponAmmo() or nil
    local first, rest = {}, {}
    for index = 1, ns.Num(GetMerchantNumItems()) or 0 do
        local id = ItemAt(index)
        if id and not seen[id] and ns.Merchant.StackSize(index) > 1 then
            seen[id] = true
            local info = C_MerchantFrame.GetItemInfo(index)
            local name = info and Core.Plain(info.name) or ("#" .. id)
            local target = Rs.Target(id)
            local s = suggest and Rs.Suggestion(id, reagents, ammo) or nil
            local label = (target and L.MENU_RESTOCK_ITEM:format(name, target))
                or (s and L.MENU_RESTOCK_SUGGEST:format(name, Rs.SuggestionWhy(s))) or name
            local w = { index = index, id = id, label = label, suggestion = s }
            if s then first[#first + 1] = w else rest[#rest + 1] = w end
        end
    end
    for _, w in ipairs(rest) do first[#first + 1] = w end
    for i = 1, math.min(#first, Rs.MENU_LIMIT) do out[i] = first[i] end
    return out
end

-- Warnungen für den Tooltip von „Vorrat auffüllen“: Sollmengen für Munition, die die angelegte Fernkampfwaffe nicht
-- verschießt (nur mit restockSuggest). → { Text … }
function Rs.AmmoWarnings()
    local out = {}
    if not ns.Enabled("restockSuggest") then return out end
    local ammo = Rs.WeaponAmmo()
    if not ammo then return out end
    local kind = Core.ItemClassName(Core.ITEM_CLASS.Projectile, ammo)     -- Blizzards Name der Art („Kugel“)
    for _, e in ipairs(Rs.List()) do
        local sub = Rs.AmmoOf(e.id)
        if sub and sub ~= ammo then
            out[#out + 1] = kind and L.RESTOCK_AMMO_MISMATCH:format(e.name, kind, L.RESTOCK_AMMO_SOURCE)
                or L.RESTOCK_AMMO_OTHER:format(e.name, L.RESTOCK_AMMO_SOURCE)
        end
    end
    return out
end

---------------------------------------------------------------------------
-- Sollmenge festlegen (Plus an der Ware, Menü „Filter“)
---------------------------------------------------------------------------

-- suggestion (freiwillig): Vorschlag aus Rs.Suggestion – Grund und Quelle stehen dann im Fragefenster.
function Rs.AskTarget(index, suggestion)
    local id = index and ItemAt(index)
    local info = id and C_MerchantFrame.GetItemInfo(index)
    if not id then return false end
    local name = info and Core.Plain(info.name) or Core.ItemNameByID(id, true) or ("#" .. id)
    -- Einkaufsliste: der Bedarf aller Listen als Sollmenge (aufgefüllt wird bis dahin, P4-ezMerchant-02)
    local listNeed = type(suggestion) == "table" and suggestion.kind == "list" and ns.Num(suggestion.need) or nil
    local suggest = Rs.Target(id) or listNeed or (ns.Merchant.StackSize and ns.Merchant.StackSize(index)) or 1
    -- Herkunft: alle Einkaufslisten, deren Bedarf im Vorschlag steckt
    local lists = listNeed and (suggestion.lists or suggestion.list) or nil
    return Rs.AskTargetID(id, name, suggest, Rs.SuggestionText(suggestion, name), lists)
end

-- Sollmenge eines Gegenstands abfragen – auch ohne Händler, der ihn führt (Untermenü „Meine Sollmengen“). note: eine
-- Zeile unter der Frage (Grund und Quelle eines Vorschlags); lists: Einkaufslisten des Vorschlags (Herkunft,
-- Rs.SetTarget). Eine Sollmenge von Hand bleibt von Hand, auch über den Vorschlag bestätigt: Die Herkunft gilt nur, wenn
-- es vorher keine Sollmenge gab oder sie schon aus Einkaufslisten kam (beim Löschen der Liste sonst eine irreführende
-- Frage).
function Rs.AskTargetID(id, name, suggest, note, lists)
    id = Core.ItemID(id)
    if not id then return false end
    name = name or Core.ItemNameByID(id, true) or ("#" .. id)
    local current = Rs.Target(id)
    suggest = suggest or current or 1
    local prompt = L.RESTOCK_ASK:format(name, Core.ItemCount(id), current or 0)
    if type(note) == "string" and note ~= "" then prompt = prompt .. "\n" .. note end
    Core.AskText(prompt, tostring(suggest), function(text)
        local n = tonumber(text)
        if not n or n < 0 then return ns.Print(L.RESTOCK_INVALID) end
        n = math.min(Rs.MAX_TARGET, math.floor(n))
        local origin = lists
        if origin ~= nil and Rs.Target(id) and #Rs.Origins(id) == 0 then origin = nil end
        Rs.SetTarget(id, n, name, origin)
        if n == 0 then
            ns.Print(L.RESTOCK_REMOVED:format(name))
        else
            ns.Print(L.RESTOCK_SET:format(name, n))
        end
    end, 6)
    return true
end

function Rs.PrintList()
    local list = Rs.List()
    if #list == 0 then return ns.Print(L.RESTOCK_LIST_EMPTY) end
    ns.Print(L.RESTOCK_LIST_HEAD:format(#list))
    for _, e in ipairs(list) do
        ns.Print(L.RESTOCK_LIST_LINE:format(e.name, e.amount, Core.ItemCount(e.id)))
    end
end

-- Einträge im Menü am Knopf „Filter“ (Merchant.lua ruft das).
function Rs.BuildMenu(root)
    local Menu = Core.Menu
    Menu.Title(root, L.MENU_RESTOCK)
    if ns.Enabled("restock") and MerchantOpen() then
        if run then
            Menu.Button(root, L.RESTOCK_STOP, function() ns.Try("Restock", Rs.Stop) end)
        else
            local plan = Rs.Plan()
            if #plan.entries > 0 then
                Menu.Button(root, L.RESTOCK_COST:format(Core.PlainMoney(plan.total)), function() ns.Try("Restock", Rs.Click) end)
            end
        end
    end
    local sub = Menu.Button(root, L.MENU_RESTOCK_SET)
    local wares = Rs.SetList()
    for _, w in ipairs(wares) do
        local index, suggestion = w.index, w.suggestion
        Menu.Button(sub, w.label, function() ns.Try("RestockAsk", Rs.AskTarget, index, suggestion) end)
    end
    if #wares == 0 then Menu.Button(sub, L.MENU_RESTOCK_NONE) end
    -- Alle Sollmengen dieses Charakters ändern oder streichen, auch wenn dieser Händler die Ware nicht führt
    local mine = Menu.Button(root, L.MENU_RESTOCK_MINE)
    local list = Rs.List()
    for i = 1, math.min(#list, Rs.MENU_LIMIT) do
        local e = list[i]
        Menu.Button(mine, L.MENU_RESTOCK_ITEM:format(e.name, e.amount), function()
            ns.Try("RestockAsk", Rs.AskTargetID, e.id, e.name)
        end)
    end
    -- Rest der Liste: „und 3 weitere“ aus ezCore (Core.More, mit Einzahl „und noch 1“), dahinter der Verweis
    if #list > Rs.MENU_LIMIT then Menu.Button(mine, Rs.MoreText(#list - Rs.MENU_LIMIT)) end
    if #list == 0 then Menu.Button(mine, L.MENU_RESTOCK_MINE_NONE) end
    if ns.Enabled("restock") then                   -- ohne den Knopf bewirkt die Automatik nichts (MERCHANT_SHOW)
        Menu.Toggle(root, L.OPT_restockAuto, function() return ns.Enabled("restockAuto") end,
            function(value) ns.SetSetting("restockAuto", value and true or false) end)
    end
    Menu.Button(root, L.MENU_RESTOCK_LIST, function() Rs.PrintList() end)
end

---------------------------------------------------------------------------
-- Knopf unten im breiten Händlerfenster
---------------------------------------------------------------------------

local button

-- Blizzards Knopf „Plunder verkaufen“ (MerchantSellAllJunkButton, 36 × 36, MerchantFrame.xml): bei einem Händler ohne
-- Reparatur setzt Blizzard ihn 148 vom rechten Rand des Händlerfensters, 33 über den unteren (Forever-Quelle,
-- Blizzard_UIPanels_Game/Mainline/MerchantFrame.lua, MerchantFrame_UpdateRepairButtons) – im breiten Fenster also in
-- die Verbreiterung, wo „Vorrat auffüllen“ steht (P3-ezMerchant-03). ezMerchant liest nur, ob er zu sehen ist, und
-- weicht aus; Blizzards Knopf bleibt, wo er ist (Leitlinie 5). Der Knopf „Vorrat auffüllen“ hängt dabei am
-- Händlerfenster mit Blizzards Abständen, nicht an Blizzards Knopf: nach einem Händler mit Reparatur behält der einen
-- zweiten Anker am Reparaturknopf (Blizzard löst ihn nicht), seine Lage ist dann nicht sicher.
Rs.JUNK_RIGHT, Rs.JUNK_W, Rs.GAP = 148, 36, 6
Rs.NARROW_MIN = 110           -- schmaler als das rechts neben Blizzards Knopf: kein Knopf, nur Menü und Einstellungsseite

-- Steht Blizzards Knopf „Plunder verkaufen“ unten rechts in der Verbreiterung? (zu sehen, Händler ohne Reparatur)
function Rs.JunkButtonInWay()
    local junk = rawget(_G, "MerchantSellAllJunkButton")
    if not (type(junk) == "table" and type(junk.IsShown) == "function" and junk:IsShown() == true) then return false end
    local can = rawget(_G, "CanMerchantRepair")
    local repairs = type(can) == "function" and Core.Call(can) or false
    if ns.IsSecret(repairs) then return true end          -- nicht lesbar: lieber ausweichen
    return repairs ~= true
end

-- Wo der Knopf unten in der Verbreiterung Platz hat. → Abstand seiner rechten Kante vom rechten Fensterrand, Breite;
-- nil, wenn nirgends (dann nur im Menü „Filter“ und auf der Einstellungsseite, wie bei 2 oder 3 Spalten). Links liegen
-- die Häkchen der Reparatur (Händler mit Reparatur). Steht Blizzards Knopf „Plunder verkaufen“ dort, kommt „Vorrat
-- auffüllen“ links neben ihn, wenn er dort ganz passt (ab 5 Spalten), sonst schmaler rechts daneben – nie darüber:
-- über der Bodenleiste liegen die Waren.
function Rs.Slot()
    local M = ns.Merchant
    if not (M and M.state and M.state.taken and MerchantFrame) then return nil end
    local width = ns.Num(MerchantFrame:GetWidth()) or 0
    local left = M.BaseWidth() + Rs.MARGIN
    if ns.Repair and ns.Repair.ChecksShown and ns.Repair.ChecksShown() then left = left + Rs.CHECKS_W end
    local function Fits(right, w) return width - right - w >= left end
    if not Fits(Rs.MARGIN, Rs.BUTTON_W) then return nil end          -- 2 oder 3 Spalten: wie bisher nur im Menü
    if not Rs.JunkButtonInWay() then return Rs.MARGIN, Rs.BUTTON_W end
    local beside = Rs.JUNK_RIGHT + Rs.JUNK_W + Rs.GAP      -- links neben Blizzards Knopf
    if Fits(beside, Rs.BUTTON_W) then return beside, Rs.BUTTON_W end
    local narrow = Rs.JUNK_RIGHT - Rs.GAP - Rs.MARGIN     -- rechts neben ihm, schmaler
    if narrow >= Rs.NARROW_MIN and Fits(Rs.MARGIN, narrow) then return Rs.MARGIN, narrow end
    return nil
end

-- Hat der Knopf in der Verbreiterung Platz? → true
function Rs.Fits()
    return Rs.Slot() ~= nil
end

local function ShowTooltip(self)
    GameTooltip:SetOwner(self, "ANCHOR_TOP")
    -- Rollen statt Farbzahlen (T9-6): Titel weiß, Text gold, Waren weiß, Fehlendes rot, Hinweise und Quelle grau
    Core.TipTitle(GameTooltip, run and L.RESTOCK_STOP or L.RESTOCK)
    if run then
        Core.TipText(GameTooltip, L.RESTOCK_STOP_TIP)
        GameTooltip:Show()
        return
    end
    local plan = Rs.Plan()
    if #plan.entries == 0 then
        Core.TipText(GameTooltip, Rs.EmptyReason(plan))
    else
        Core.TipText(GameTooltip, L.RESTOCK_TIP:format(ns.Money(plan.total)))
        for _, e in ipairs(plan.entries) do
            Core.TipDoubleLine(GameTooltip, L.RESTOCK_TIP_LINE:format(e.buy, e.name, e.have, e.want), ns.Money(e.cost),
                "highlight", "highlight")
        end
    end
    for _, s in ipairs(plan.short) do
        Core.TipLine(GameTooltip, L.RESTOCK_SHORT:format(s.name, s.can, s.want), "bad", true)
    end
    if #plan.entries > 0 or #plan.short > 0 then      -- sonst stehen die Hinweise schon oben (EmptyReason)
        for _, text in ipairs(Rs.Notes(plan)) do Core.TipLine(GameTooltip, text, "hint", true) end
    end
    for _, text in ipairs(Rs.AmmoWarnings()) do Core.TipLine(GameTooltip, text, "bad", true) end
    local other = Rs.Other()
    if other then Core.TipText(GameTooltip, L.RESTOCK_OTHER:format(other)) end
    Core.TipLine(GameTooltip, L.RESTOCK_SOURCE, "hint", true)
    GameTooltip:Show()
end

function Rs.Update()
    if not button then return end
    local right, width
    if ns.Enabled("restock") then right, width = Rs.Slot() end
    local plan = right and Rs.Plan()
    local shown = plan and (plan.sold > 0 or plan.held > 0 or run ~= nil) or false
    button:SetShown(shown)
    if not shown then return end
    button:ClearAllPoints()
    button:SetPoint("BOTTOMRIGHT", MerchantFrame, "BOTTOMRIGHT", -right, 44)
    button:SetWidth(width)
    if run then
        button:SetText(L.RESTOCK_STOP)
        button:SetEnabled(true)
        return
    end
    local text = plan.total > 0 and L.RESTOCK_COST:format(Core.PlainMoney(plan.total)) or L.RESTOCK
    button:SetText(text)
    local label = button.GetFontString and button:GetFontString()
    local function TooWide() return label and label.GetStringWidth and (ns.Num(label:GetStringWidth()) or 0) > width - 12 end
    if TooWide() then
        button:SetText(L.RESTOCK)
        -- schmal rechts neben Blizzards Knopf und selbst „Vorrat auffüllen“ zu breit: lieber nur im Menü als abgeschnitten
        if width < Rs.BUTTON_W and TooWide() then return button:Hide() end
    end
    button:SetEnabled(#plan.entries > 0)
end

local UpdateSoon = ns.Throttle(function() Rs.Update() end, 0.1)

local function CreateButton()
    if button or not MerchantFrame then return end
    local ok, b = pcall(CreateFrame, "Button", "ezMerchantRestockButton", MerchantFrame, "UIPanelButtonTemplate")
    if not ok or not b then return end
    button = b
    button:SetSize(Rs.BUTTON_W, 22)
    if button.SetMotionScriptsWhileDisabled then button:SetMotionScriptsWhileDisabled(true) end
    button:SetScript("OnClick", function() ns.Try("Restock", Rs.Click) end)
    button:SetScript("OnEnter", ShowTooltip)
    button:SetScript("OnLeave", function() GameTooltip:Hide() end)
    button:Hide()
    Rs.button = button
end

ns.OnReady(function()
    ns.Try("Restock", CreateButton)
    ns.Listen("MERCHANT_LAYOUT", function() Rs.Update() end)
    ns.On("MERCHANT_UPDATE", function() UpdateSoon() end)
    ns.On("BAG_UPDATE_DELAYED", function() if button and button:IsShown() then UpdateSoon() end end)
    ns.On("PLAYER_MONEY", function() if button and button:IsShown() then UpdateSoon() end end)
end)

local RESTOCK_KEYS = { restock = true, restockAuto = true, columns = true }
ns.OnSettingChanged(function(key) if RESTOCK_KEYS[key] then UpdateSoon() end end)

---------------------------------------------------------------------------
-- Spielprüfung „vorratknopf“ (P3-ezMerchant-03; nur mit „/ez debug entwickler an“, rein lesend): wo Blizzards Knopf
-- „Plunder verkaufen“ und „Vorrat auffüllen“ wirklich stehen und ob sie sich überdecken – auch nach einem Händler mit
-- Reparatur (Blizzards zweiter Anker).
---------------------------------------------------------------------------

local function Rect(frame)
    if not (type(frame) == "table" and frame.IsShown and frame:IsShown() == true and frame.GetLeft) then return nil end
    local ok, l, r, t, b = pcall(function() return frame:GetLeft(), frame:GetRight(), frame:GetTop(), frame:GetBottom() end)
    if not ok then return nil end
    l, r, t, b = ns.Num(l), ns.Num(r), ns.Num(t), ns.Num(b)
    if not (l and r and t and b) then return nil end
    return { l = l, r = r, t = t, b = b }
end

function Rs.CheckButton(out)
    if not MerchantOpen() then
        return out("Hinweis", "Händler mit einer Ware deiner Sollmengen öffnen (ohne Reparatur, 4 oder 5 Spalten), dann noch einmal")
    end
    local junk = rawget(_G, "MerchantSellAllJunkButton")
    local inWay = Rs.JunkButtonInWay()
    out("Blizzards Knopf „Plunder verkaufen“ zu sehen", type(junk) == "table" and junk:IsShown() == true)
    out("Händler repariert", (Core.Call(rawget(_G, "CanMerchantRepair"))))
    out("Blizzards Knopf: Zahl der Anker", type(junk) == "table" and junk.GetNumPoints and junk:GetNumPoints() or 0)
    out("Blizzards Knopf im Weg (laut ezMerchant)", inWay)
    local right, width = Rs.Slot()
    out("Platz für „Vorrat auffüllen“, Abstand rechts", right or "keiner")
    out("Platz für „Vorrat auffüllen“, Breite", width or "keine")
    out("„Vorrat auffüllen“ zu sehen", button ~= nil and button:IsShown() == true)
    local mine, theirs = Rect(button), Rect(junk)
    if not (mine and theirs) then return end
    local frameRight = ns.Num(MerchantFrame:GetRight())
    if frameRight then
        out("Blizzards Knopf: Abstand vom rechten Rand", math.floor(frameRight - theirs.r + 0.5), inWay and Rs.JUNK_RIGHT or nil)
    end
    out("überdecken sich", mine.l < theirs.r and theirs.l < mine.r and mine.b < theirs.t and theirs.b < mine.t, false)
end

if Core.Debug and Core.Debug.AddCheck then
    Core.Debug.AddCheck("vorratknopf", {
        owner = ADDON,
        title = "„Vorrat auffüllen“ neben Blizzards Knopf „Plunder verkaufen“: Lage und Überdeckung",
        run = function(out) Rs.CheckButton(out) end,
    })
end

---------------------------------------------------------------------------
-- Status
---------------------------------------------------------------------------

ns.AddStatusLine(function()
    if not ns.Enabled("restock") then return L.STATUS_RESTOCK_OFF end
    local other = Rs.Other()
    if other then return L.RESTOCK_OTHER:format(other) end
    return L.STATUS_RESTOCK:format(#Rs.List(), ns.Enabled("restockAuto") and L.STATUS_RESTOCK_AUTO or "")
end)
