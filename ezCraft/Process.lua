local ADDON, ns = ...
local L = ns.L
local Core = ezCore
local Data = ns.Data

--[[
    Verarbeiten: Rohstoffe der Tasche im Reiter „Entzaubern“ zum ersten Produkt des offenen Berufs machen
    (Erz → Barren, Stoff → Ballen …). Entscheidung des Nutzers vom 05.12.2026: der Reiter „Entzaubern“ passt sich dem
    Beruf an – Verzauberkunst entzaubert, Bergbau verhüttet, Schneiderei macht Ballen und so weiter.

    Was der Reiter zeigt (Proc.Mode, Panel.lua Schlüssel "salvage"):
      "process"     offener eigener Beruf (nicht Verzauberkunst) mit mindestens einem Verarbeitungsrezept: Titel je
                    Beruf (Proc.Title: „Verhütten“, „Stoff verarbeiten“ …), Liste der Rohstoffe in der Tasche
      "disenchant"  sonst, wenn der Charakter entzaubern kann (Salvage.lua, wie bisher); kommt das von einem Beruf ohne
                    Verarbeitungsrezepte, sagt eine Zeile es (Proc.NoneFor)
      nil           kein Reiter
    Schalter processTab (Unterschalter von salvageTab): aus = immer „Entzaubern“ wie vor dem 05.12.2026.

    Welche Rezepte (Proc.IsProcess) – zur Laufzeit aus Blizzards Berufsdaten des offenen Berufs (C_TradeSkillUI über
    Data.LiveRecipe), keine Liste von Hand:
      1. Das Produkt ist eine Handwerksware (Gegenstandsklasse 7, Core.ItemClass).
      2. Eine Zutat ist Ware derselben Art (gleiche Unterklasse) – Erz und Barren „Metall und Stein“, Stoff und Ballen
         „Stoff“, Balg und gegerbter Balg „Leder“; die Art ist nicht „Sonstiges“ (ezCores Knowledge.TradeGoodsMaterial):
         Öle, Farben, Gegengifte und Umschläge (Fisch, Kraut oder Gift mit Phiole) sind keine Verarbeitung von Rohstoffen.
      3. Keine Zutat stellt ein Rezept her – laut Client-Tabellen (ezCore.ClientData.RecipesOf, alle Berufe) oder ein Rezept
         des offenen Berufs: das ERSTE Produkt aus dem Rohstoff, nicht Bronze aus Kupfer- und Zinnbarren, nicht mittleres
         Leder aus leichtem Leder.
    Nach dieser Regel (Client-Tabellen wowf 1.60.1.71309: SkillLineAbility, SpellReagents, SpellEffect, Item; gerechnet
    am 05.12.2026): Bergbau verhüttet alle Erze (Kupfer, Zinn, Silber, Eisen, Gold, Mithril, Echtsilber, Dunkeleisen,
    Thorium, schweres Thorium, Azerothium), Schneiderei macht Ballen (Leinen bis Runenstoff) und Mondstoff,
    Lederverarbeitung leichtes Leder aus Lederfetzen und gegerbte Bälge, Schmiedekunst Schleifsteine aus Steinen, Alchemie
    Elementarfeuer und verfeinerte Onyxiaschuppen. Ingenieurskunst, Kochkunst und Erste Hilfe haben keine: ihre Produkte
    sind keine Ware derselben Art (Sprengpulver aus Stein ist „Teile“) bzw. keine Handwerkswaren.
    Abschnitt „Weiterverarbeiten“ (Proc.IsChain, Schalter processChain unter processTab; Entscheidung des Nutzers vom
    05.12.2026 „Ja, Folgestufen dazu“) – dieselben Zeilen und Knöpfe unter den Rohstoffen, nach derselben Quelle:
      1. Das Produkt ist eine Handwerksware einer Art außer „Sonstiges“ (wie oben).
      2. Mindestens eine Zutat stellt ein Rezept her (Barren, Ballen, Leder – laut Client-Tabellen oder dem offenen Beruf).
      3. Jede hergestellte Zutat ist Ware derselben Art wie das Produkt: Barren → Legierung, leichteres → schwereres Leder.
         Zutaten, die kein Rezept herstellt (Kohle, Flussmittel, Kristalle), dürfen jeder Art sein. Eine hergestellte Zutat
         anderer Art (Barren → Rohr, Teile) ist eine Umwandlung in eine andere Warenart und gehört nicht dazu.
    Regel 2 schließt die erste Stufe aus: kein Rezept steht in beiden Abschnitten. Hauptzutat ist wie oben die erste Zutat
    derselben Art (Bronze: Kupferbarren; Elementium: Elementiumerz); die Zeile steht da, wenn sie in der Tasche liegt.
    Nach dieser Regel (Client-Tabellen wowf 1.60.1.71309 wie oben, gerechnet am 05.12.2026): Bergbau Bronze (Kupfer- und
    Zinnbarren), Stahl (Eisenbarren und Kohle), Elementium (Erz, Arcanitbarren, Flussmittel, Feuerkern) und 234003 (ohne
    Namen in ItemSparse; aus verzauberten Thoriumbarren); Lederverarbeitung mittleres, schweres, dickes und unverwüstliches
    Leder sowie 213369; Schneiderei 213379 (aus Magiestoffballen); Schmiedekunst 213376 (aus Echtsilberbarren); Alchemie
    die Umwandlungen derselben Art (Eisen → Gold, Mithril → Echtsilber, Thorium → Arcanit, schweres Thorium → Legionit,
    die acht Essenzen untereinander). Ingenieurskunst hat Folgestufen (Teile aus Teilen), aber keine erste Stufe.
    „Nächstes verarbeiten“ nimmt nur den ersten Abschnitt: Folgestufen verbrauchen Hergestelltes, das man vielleicht für
    andere Rezepte behalten will – das geschieht nur per Klick auf die Zeile.
    Umwandlungen im selben Abschnitt (Proc.IsConvert; Entscheidung des Nutzers vom 14.12.2026 „Umwandlungen aufnehmen“ auf
    die Frage nach dem Spieltest vom 05.12.2026) – Handwerksware wird zu Ware einer anderen Art, nach derselben Quelle:
      1. Weder erste Stufe noch Folgestufe (Proc.IsProcess, Proc.IsChain – kein Rezept steht doppelt).
      2. Das Produkt ist eine Handwerksware jeder Art, auch „Sonstiges“ (Öl, Farbe, Säure, Umschlag).
      3. Mindestens eine Zutat ist Handwerksware. Hauptzutat ist die erste Zutat, die Handwerksware einer Art außer
         „Sonstiges“ ist (Stein, Barren, Kraut, Stoff), sonst die erste Handwerksware (Fisch, Giftdrüse).
    Nach dieser Regel (Client-Tabellen wowf 1.60.1.71309: SkillLineAbility, SpellReagents, SpellEffect, Item; gerechnet am
    14.12.2026): Ingenieurskunst 40 (Sprengpulver aus Stein, Bolzen, Rohre und andere Teile aus Barren, Teile aus Teilen
    und Barren, Schleifpapier aus Bauxit), Schmiedekunst 8 (Ruten, Schnalle und Zylinder aus Barren, ein Schärfstein aus
    Schärfstein und Essenz), Alchemie 11 (Öle aus Fisch, Farben aus Kräutern, Raketentreibstoff, Säure aus Pyrit), Erste
    Hilfe 8 (Umschläge, Aderpressen, Gegengift), Verzauberkunst 1 (dort bleibt es beim Entzaubern).
    Reiter: Proc.Mode zeigt „Verarbeiten“, wenn der Beruf eine erste Stufe hat oder – mit eingeschaltetem Abschnitt
    „Weiterverarbeiten“ (Schalter processChain) – Folgestufen bzw. Umwandlungen (Proc.HasRecipes). Damit bekommen
    Ingenieurskunst und Erste Hilfe den Reiter; mit processChain aus wie vor dem 14.12.2026 nur die erste Stufe.

    Verhütten ist auf Forever kein eigener Beruf: die Rezepte gehören zur Fertigkeitslinie Bergbau (186); geöffnet wird
    ihr Fenster über den Zauber „Verhüttung“ (2656, Linie 186, Effekt 47 „Berufsfenster“), der Zauber „Bergbau“ selbst
    öffnet keins (Client-Tabellen wie oben). Der Reiter erkennt den Beruf an Blizzards professionID (Linie 186).

    Verarbeiten per Klick (Proc.Craft): das Symbol rechts in einer Zeile ruft C_TradeSkillUI.CraftRecipe(rezept, anzahl)
    – derselbe Aufruf wie Blizzards „Alle herstellen“ (Blizzard_ProfessionsCrafting.lua, CreateAll; Transaktion
    CraftRecipe). Laut Blizzards Doku (Blizzard_APIDocumentationGenerated/TradeSkillUIDocumentation.lua, Forever-Zweig,
    Build 1.60.1.71309) ist der Aufruf nicht eingeschränkt (kein HasRestrictions; SecretArguments „AllowedWhenUntainted“:
    nur keine gesperrten Werte übergeben). ezCraft schreibt nichts in Blizzards Tabellen und wählt kein Rezept in Blizzards
    Liste. Je Klick ein Auftrag: alles aus der Tasche in einem Stapel; der Knopf „1×“ daneben einmal (zusätzlich
    Umschalt-Klick auf das Symbol); nur außerhalb des Kampfes,
    nicht während ein Zauber läuft, nur mit gelerntem Rezept, erfüllten Voraussetzungen (Schmiede, Werkzeug, Gebiet: Blizzards
    GetRecipeRequirements) und ohne Abklingzeit – dieselben Prüfungen wie Blizzards Knopf (ValidateCraftRequirements).
]]

local Proc = {}
ns.Process = Proc

local Plain, Num, Call = Core.Plain, Core.Num, Core.Call
local EMPTY = {}
local floor, huge = math.floor, math.huge

-- Titel des Reiters je Beruf (Textschlüssel); ohne Eintrag L.PROCESS_TAB („Verarbeiten“)
Proc.TITLES = { mining = "PROCESS_TAB_mining", tailoring = "PROCESS_TAB_tailoring",
    leatherworking = "PROCESS_TAB_leatherworking", blacksmithing = "PROCESS_TAB_blacksmithing" }
-- Symbol der Zeilen und des Reiters ohne Symbol des Berufs (Blizzards Pfeil „nächste Seite“)
Proc.ICON = "Interface\\Buttons\\UI-SpellbookIcon-NextPage-Up"
Proc.ICON_PUSHED = "Interface\\Buttons\\UI-SpellbookIcon-NextPage-Down"

local function Api() return rawget(_G, "C_TradeSkillUI") end

---------------------------------------------------------------------------
-- Offener Beruf
---------------------------------------------------------------------------

-- Eigener Beruf der offenen Rezeptseite (ns.Teach.Open: Blizzards GetBaseProfessionInfo) → { key, name, icon … } oder
-- nil (keine Rezeptseite, Seite „Berufe“, fremdes Fenster: Link, Gilde, NPC-Werkbank – dort stellt man nichts her).
function Proc.Open()
    local T = ns.Teach
    local prof = T and T.Open and T.Open() or nil
    if type(prof) ~= "table" or type(prof.key) ~= "string" or prof.foreign then return nil end
    return prof
end

---------------------------------------------------------------------------
-- Regel
---------------------------------------------------------------------------

local function Material(subClassID)
    local K = Core.Knowledge
    local fn = K and K.TradeGoodsMaterial
    if type(fn) ~= "function" then return nil end
    return Plain(Call(fn, subClassID))
end

-- Stellt ein Rezept des Spiels den Gegenstand her? true | false laut Client-Tabellen, nil ohne Tabellen
function Proc.MadeByTables(itemID)
    local CD = Core.ClientData
    if not (CD and type(CD.Table) == "function" and type(CD.RecipesOf) == "function" and CD.Table("recipeItems")) then
        return nil
    end
    local list = CD.RecipesOf(itemID)
    return type(list) == "table" and #list > 0
end

--[[
    Proc.IsProcess(rezept, madeBy) → Hauptzutat (itemID), Art ("metal", "cloth" …) | nil
      rezept = { product, reagents = { { itemID, count } … } } (wie Data.LiveRecipe)
      madeBy(itemID) → true, wenn ein Rezept den Gegenstand herstellt (dann ist er kein Rohstoff)
    Hauptzutat ist die erste Zutat (Reihenfolge der Plätze) derselben Art wie das Produkt: Leichter Balg vor Salz.
]]
function Proc.IsProcess(rec, madeBy)
    local product = type(rec) == "table" and Num(rec.product) or nil
    if not product or type(rec.reagents) ~= "table" or #rec.reagents == 0 then return nil end
    local classID, subID = Core.ItemClass(product)
    if classID ~= Core.ITEM_CLASS.Tradegoods or not subID then return nil end
    local mat = Material(subID)
    if type(mat) ~= "string" or mat == "other" then return nil end
    local main
    for _, r in ipairs(rec.reagents) do
        local id = type(r) == "table" and Num(r.itemID) or nil
        if not id or (madeBy and madeBy(id)) then return nil end
        if not main then
            local c, s = Core.ItemClass(id)
            if c == classID and s == subID then main = id end
        end
    end
    if not main then return nil end
    return main, mat
end

--[[
    Proc.IsChain(rezept, madeBy) → Hauptzutat (itemID), Art | nil – Folgestufe für den Abschnitt „Weiterverarbeiten“:
    Produkt ist Handwerksware einer Art außer „Sonstiges“, mindestens eine Zutat stellt ein Rezept her, und jede
    hergestellte Zutat ist Ware derselben Art (Kohle, Flussmittel und andere nicht herstellbare Zutaten jeder Art).
    Hauptzutat ist wie bei Proc.IsProcess die erste Zutat derselben Art. Ohne madeBy nie (dann ist nichts „hergestellt“).
]]
function Proc.IsChain(rec, madeBy)
    local product = type(rec) == "table" and Num(rec.product) or nil
    if not product or type(madeBy) ~= "function" or type(rec.reagents) ~= "table" or #rec.reagents == 0 then return nil end
    local classID, subID = Core.ItemClass(product)
    if classID ~= Core.ITEM_CLASS.Tradegoods or not subID then return nil end
    local mat = Material(subID)
    if type(mat) ~= "string" or mat == "other" then return nil end
    local main, made
    for _, r in ipairs(rec.reagents) do
        local id = type(r) == "table" and Num(r.itemID) or nil
        if not id then return nil end
        local c, s = Core.ItemClass(id)
        local same = c == classID and s == subID
        if madeBy(id) then
            if not same then return nil end   -- Hergestelltes anderer Art: Umwandlung, keine Folgestufe
            made = true
        end
        if same and not main then main = id end
    end
    if not (main and made) then return nil end
    return main, mat
end

--[[
    Proc.IsConvert(rezept, madeBy) → Hauptzutat (itemID), Art des Produkts | nil – Umwandlung für den Abschnitt
    „Weiterverarbeiten“ (Kopf oben): weder erste Stufe noch Folgestufe, Produkt Handwerksware jeder Art, mindestens eine
    Zutat Handwerksware. Hauptzutat: erste Zutat einer Art außer „Sonstiges“, sonst die erste Handwerksware.
]]
function Proc.IsConvert(rec, madeBy)
    local product = type(rec) == "table" and Num(rec.product) or nil
    if not product or type(rec.reagents) ~= "table" or #rec.reagents == 0 then return nil end
    local classID, subID = Core.ItemClass(product)
    if classID ~= Core.ITEM_CLASS.Tradegoods or not subID then return nil end
    if Proc.IsProcess(rec, madeBy) or Proc.IsChain(rec, madeBy) then return nil end
    local main, first
    for _, r in ipairs(rec.reagents) do
        local id = type(r) == "table" and Num(r.itemID) or nil
        if not id then return nil end
        local c, s = Core.ItemClass(id)
        if c == classID and s then
            first = first or id
            local mat = not main and Material(s) or nil
            if type(mat) == "string" and mat ~= "other" then main = id end
        end
    end
    main = main or first
    if not main then return nil end
    local mat = Material(subID)
    return main, type(mat) == "string" and mat or "other"
end

---------------------------------------------------------------------------
-- Rezepte des offenen Berufs
---------------------------------------------------------------------------

-- Feste Angaben eines Rezepts (Produkt, Menge, Zutaten) für die Sitzung: { recipeID, product, makes, makesMax (nur bei
-- schwankender Menge laut Schema, Data.LiveRecipe), reagents } oder
-- false (Rezept ohne Produkt oder Zutaten, z. B. Verzauberungen). Nicht gemerkt, solange Blizzard das Schema nicht nennt.
local facts = {}
Proc.facts = facts

local function Facts(id)
    local f = facts[id]
    if f ~= nil then return f or nil end
    local rec = Data.LiveRecipe(id)
    if not rec then return nil end
    local product, reagents, makes, makesMax = rec.product, rec.reagents or {}, rec.makes or 1, rec.makesMax
    local CD = Core.ClientData
    local fromTables = CD and type(CD.Recipe) == "function" and CD.Recipe(id) or nil
    if type(fromTables) == "table" then
        -- Forever nennt outputItemID nicht immer (Data.LiveRecipe); dann Produkt und Zutaten laut Client-Tabellen
        if not product then product, makes, makesMax = fromTables.product, fromTables.count or makes, nil end
        if #reagents == 0 then
            for _, e in ipairs(fromTables.reagents or EMPTY) do reagents[#reagents + 1] = { itemID = e.item, count = e.count } end
        end
    end
    if not product or #reagents == 0 then
        facts[id] = false
        return nil
    end
    if not Core.ItemClass(product) then return nil end   -- Art noch unbekannt: später noch einmal
    f = { recipeID = id, product = product, makes = Num(makes) or 1, makesMax = Num(makesMax), reagents = reagents }
    facts[id] = f
    return f
end

-- { key = Beruf, list = { … } (erste Stufe), chain = { … } (Folgestufen), convert = { … } (Umwandlungen), further = { … }
--   (Folgestufen und Umwandlungen: Abschnitt „Weiterverarbeiten“), retryAt = Laufzeit, ab der eine unvollständige Liste
--   neu gelesen wird, tries = wie oft der Zeitgeber seit dem Öffnen nachlesen ließ }
local cache = {}
Proc.RETRY = 2      -- Sekunden bis zum Nachlesen einer unvollständigen Liste
Proc.RETRIES = 5    -- so oft liest der Zeitgeber je Öffnen von selbst nach; danach nur noch bei Ereignissen
function Proc.Invalidate()
    cache.key, cache.list, cache.chain, cache.convert, cache.further, cache.retryAt, cache.tries = nil, nil, nil, nil, nil, nil, 0
end

-- Zeitgeber (ezCores Throttle: einmal vorgemerkt, solange er wartet): nach Proc.RETRY Sekunden die gemerkte unvollständige
-- Liste fällig machen und Bescheid geben (Nachricht PROCESS_CHANGED → Panel.lua frischt Reiter und Seitenteil auf, das
-- liest dabei neu). Inzwischen vollständig gelesen oder Fenster zu (Proc.Invalidate): nichts.
local function RetryDue()
    if not cache.retryAt then return end
    cache.retryAt = 0
    ns.Fire("PROCESS_CHANGED")
end
local RetryLater = ns.Throttle(RetryDue, Proc.RETRY)

--[[
    Lists() → erste Stufe, Folgestufen, Umwandlungen, Abschnitt „Weiterverarbeiten“ (Folgestufen und Umwandlungen) – je
    eine Liste der Rezepte des offenen Berufs:
      { recipeID, product, makes, reagents, main (Hauptzutat), material, chain (true bei Folgestufen und Umwandlungen),
        convert (true bei Umwandlungen) } – nach Rezept-ID
    Ein Rezept steht höchstens in einer der drei ersten Listen (erst Proc.IsProcess, dann Proc.IsChain, dann
    Proc.IsConvert).
    Gemerkt je Beruf bis zum nächsten Öffnen bzw. neuen Rezept (Proc.Invalidate); nennt Blizzard ein Rezept noch nicht
    vollständig, wird nach Proc.RETRY Sekunden nachgelesen – von selbst über einen Zeitgeber (höchstens Proc.RETRIES-mal
    je Öffnen), danach beim nächsten Ereignis. Ohne offenen eigenen Beruf leer.
]]
local function Lists()
    local prof = Proc.Open()
    if not prof then return EMPTY, EMPTY, EMPTY, EMPTY end
    if cache.list and cache.key == prof.key and not (cache.retryAt and Core.Uptime() >= cache.retryAt) then
        return cache.list, cache.chain or EMPTY, cache.convert or EMPTY, cache.further or EMPTY
    end
    local api = Api()
    local ids = api and Plain(Call(api.GetAllRecipeIDs))
    if type(ids) ~= "table" or #ids == 0 then return EMPTY, EMPTY, EMPTY, EMPTY end
    local recs, own, complete = {}, {}, true
    for _, id in ipairs(ids) do
        id = Num(Plain(id))
        local f = id and Facts(id)
        if f then
            recs[#recs + 1] = f
            own[f.product] = true
        elseif id and facts[id] == nil then
            complete = false   -- Schema oder Art noch nicht da: nach Proc.RETRY Sekunden nachlesen
        end
    end
    local function MadeBy(itemID)
        return own[itemID] == true or Proc.MadeByTables(itemID) == true
    end
    local list, chain, convert, further = {}, {}, {}, {}
    for _, f in ipairs(recs) do
        local into, main, mat = list, Proc.IsProcess(f, MadeBy)
        if not main then
            into = chain
            main, mat = Proc.IsChain(f, MadeBy)
        end
        if not main then
            into = convert
            main, mat = Proc.IsConvert(f, MadeBy)
        end
        if main then
            local r = { recipeID = f.recipeID, product = f.product, makes = f.makes, makesMax = f.makesMax, reagents = f.reagents,
                main = main, material = mat, chain = into ~= list or nil, convert = into == convert or nil }
            into[#into + 1] = r
            if into ~= list then further[#further + 1] = r end
        end
    end
    local function ById(a, b) return a.recipeID < b.recipeID end
    table.sort(list, ById)
    table.sort(chain, ById)
    table.sort(convert, ById)
    table.sort(further, ById)
    -- unvollständig gelesen: gemerkt, aber nach Proc.RETRY Sekunden noch einmal (nicht bei jedem Auffrischen alle Rezepte);
    -- der Zeitgeber stößt das an, auch wenn bis dahin kein Ereignis kommt
    cache.key, cache.list, cache.chain, cache.convert, cache.further = prof.key, list, chain, convert, further
    cache.retryAt = not complete and (Core.Uptime() + Proc.RETRY) or nil
    if not complete and (cache.tries or 0) < Proc.RETRIES then
        cache.tries = (cache.tries or 0) + 1
        RetryLater()
    end
    return list, chain, convert, further
end

-- Proc.Recipes() → Verarbeitungsrezepte des offenen Berufs (erste Stufe: aus einem Rohstoff), siehe Lists
function Proc.Recipes() return (Lists()) end

-- Proc.ChainRecipes() → Folgestufen des offenen Berufs (Abschnitt „Weiterverarbeiten“), siehe Lists – unabhängig vom
-- Schalter processChain (den fragen Proc.ChainEntries und Proc.EntryFor)
function Proc.ChainRecipes()
    local _, chain = Lists()
    return chain
end

-- Proc.ConvertRecipes() → Umwandlungen des offenen Berufs (Proc.IsConvert), siehe Lists – unabhängig vom Schalter
function Proc.ConvertRecipes()
    local _, _, convert = Lists()
    return convert
end

-- Proc.FurtherRecipes() → alles im Abschnitt „Weiterverarbeiten“: Folgestufen und Umwandlungen nach Rezept-ID –
-- unabhängig vom Schalter processChain
function Proc.FurtherRecipes()
    local _, _, _, further = Lists()
    return further
end

---------------------------------------------------------------------------
-- Zustand je Rezept: Bestand, Anzahl, was fehlt
---------------------------------------------------------------------------

local function Bool(v)
    if Core.IsSecret(v) then return nil end
    if v == true or v == false then return v end
    return nil
end

-- Abklingzeit wie Blizzards Professions.IsRecipeOnCooldown → Sekunden oder nil (bereit)
function Proc.Cooldown(recipeID)
    local api = Api()
    if not (api and api.GetRecipeCooldown) then return nil end
    local cd, _, charges = Call(api.GetRecipeCooldown, recipeID)
    cd, charges = Num(Plain(cd)), Num(Plain(charges)) or 0
    if not cd or cd <= 0 or charges > 0 then return nil end
    return cd
end

-- Nicht erfüllte Voraussetzungen (Schmiede, Werkzeug, Gebiet) laut Blizzards GetRecipeRequirements → { Name … }
function Proc.Missing(recipeID)
    local api = Api()
    local list = api and api.GetRecipeRequirements and Plain(Call(api.GetRecipeRequirements, recipeID)) or nil
    local out = {}
    for _, req in ipairs(type(list) == "table" and list or EMPTY) do
        req = Plain(req)
        if type(req) == "table" and Bool(Plain(req.met)) == false then
            local name = Plain(req.name)
            out[#out + 1] = type(name) == "string" and name ~= "" and name or "?"
        end
    end
    return out
end

--[[
    Proc.Entry(rezept) → Eintrag für die Liste:
      { recipeID, product, makes, makesMax, main, name (Produkt), mainName, icon, reagents = { { itemID, count, have } … },
        count (so oft herstellbar aus der Tasche), ready (true: der Klick verarbeitet jetzt), reason, reasonText }
    Gründe in Blizzards Reihenfolge (ValidateCraftRequirements): "learn" (nicht gelernt), "disabled", "cooldown",
    "requires" (Schmiede …), "few" (zu wenig in der Tasche). Der Kampf ist kein Grund der Zeile – das Symbol ist dann aus.
]]
function Proc.Entry(r)
    local e = { recipeID = r.recipeID, product = r.product, makes = r.makes or 1, makesMax = r.makesMax, main = r.main,
        material = r.material,
        name = Data.ItemName(r.product), mainName = Data.ItemName(r.main), icon = Data.ItemIcon(r.product), reagents = {},
        chain = r.chain, convert = r.convert }
    local count, short = huge, nil
    for _, g in ipairs(r.reagents) do
        local need = Num(g.count) or 1
        local have = Core.ItemCount(g.itemID)
        e.reagents[#e.reagents + 1] = { itemID = g.itemID, count = need, have = have }
        local n = need > 0 and floor(have / need) or huge
        if n < count then count, short = n, e.reagents[#e.reagents] end
    end
    e.count = count == huge and 0 or count
    local api = Api()
    local info = api and Plain(Call(api.GetRecipeInfo, r.recipeID)) or nil
    info = type(info) == "table" and info or EMPTY
    local missing = Proc.Missing(r.recipeID)
    local cd = Proc.Cooldown(r.recipeID)
    if Bool(Plain(info.learned)) == false then
        e.reason, e.reasonText = "learn", L.PROCESS_NOT_LEARNED
    elseif Bool(Plain(info.disabled)) == true or Bool(Plain(info.craftable)) == false then
        local why = Plain(info.disabledReason)
        e.reason, e.reasonText = "disabled", type(why) == "string" and why ~= "" and why or L.PROCESS_DISABLED
    elseif cd then
        e.reason, e.reasonText, e.cooldown = "cooldown", L.PROCESS_COOLDOWN:format(Core.Duration(cd, true)), cd
    elseif #missing > 0 then
        e.reason, e.reasonText, e.missing = "requires", L.PROCESS_REQUIRES:format(table.concat(missing, ", ")), missing
    elseif e.count < 1 then
        e.reason = "few"
        e.reasonText = short and L.PROCESS_TOO_FEW:format(Data.ItemName(short.itemID), short.have, short.count)
            or L.PROCESS_DISABLED
    end
    e.ready = e.reason == nil
    return e
end

-- Einträge der Rezepte, deren Hauptzutat in der Tasche liegt: bereite zuerst, dann nach Name
local function BagEntries(recipes)
    local out = {}
    for _, r in ipairs(recipes) do
        if Core.ItemCount(r.main) > 0 then out[#out + 1] = Proc.Entry(r) end
    end
    table.sort(out, function(a, b)
        if a.ready ~= b.ready then return a.ready end
        if a.name ~= b.name then return a.name < b.name end
        return a.recipeID < b.recipeID
    end)
    return out
end

--[[
    Proc.Entries() → Einträge, deren Hauptzutat in der Tasche liegt (bereite zuerst, dann nach Name), alle
    Verarbeitungsrezepte des Berufs (Proc.Recipes)
]]
function Proc.Entries()
    local recipes = Proc.Recipes()
    return BagEntries(recipes), recipes
end

-- Abschnitt „Weiterverarbeiten“ an? (Schalter processChain; den Reiter selbst schaltet processTab, Proc.Mode)
function Proc.ChainOn() return ns.Enabled("processChain") end

-- Proc.ChainEntries() → wie Proc.Entries für den Abschnitt „Weiterverarbeiten“ (Folgestufen und Umwandlungen,
-- Proc.FurtherRecipes); mit processChain aus beide leer
function Proc.ChainEntries()
    if not Proc.ChainOn() then return {}, {} end
    local recipes = Proc.FurtherRecipes()
    return BagEntries(recipes), recipes
end

-- Eintrag eines Rezepts neu gelesen (vor dem Klick) oder nil, wenn es kein Verarbeitungsrezept des offenen Berufs ist
-- (Folgestufen und Umwandlungen nur mit eingeschaltetem Abschnitt „Weiterverarbeiten“)
function Proc.EntryFor(recipeID)
    local first, _, _, further = Lists()
    for _, r in ipairs(first) do
        if r.recipeID == recipeID then return Proc.Entry(r) end
    end
    if Proc.ChainOn() then
        for _, r in ipairs(further) do
            if r.recipeID == recipeID then return Proc.Entry(r) end
        end
    end
    return nil
end

-- Erste bereite Zeile (Knopf „Nächstes verarbeiten“) oder nil
function Proc.Next()
    local list = Proc.Entries()
    local first = list[1]
    return first and first.ready and first or nil
end

---------------------------------------------------------------------------
-- Reiter: Modus, Titel, Symbol
---------------------------------------------------------------------------

-- Hat der offene Beruf etwas für den Reiter „Verarbeiten“? Erste Stufe, mit eingeschaltetem Abschnitt
-- „Weiterverarbeiten“ auch Folgestufen und Umwandlungen (Kopf oben)
function Proc.HasRecipes()
    return #Proc.Recipes() > 0 or (Proc.ChainOn() and #Proc.FurtherRecipes() > 0)
end

-- → "process" | "disenchant" | nil, offener Beruf
function Proc.Mode()
    local prof = Proc.Open()
    if prof and prof.key ~= "enchanting" and ns.Enabled("processTab") and Proc.HasRecipes() then
        return "process", prof
    end
    local Sal = ns.Salvage
    if Sal and Sal.CanDisenchant() then return "disenchant", prof end
    return nil, prof
end

-- Titel des Reiters im Modus "process": je Beruf, sonst „Verarbeiten“
function Proc.Title(prof)
    local key = type(prof) == "table" and Proc.TITLES[prof.key] or nil
    return key and L[key] or L.PROCESS_TAB
end

-- Name des Berufs für Texte („Bergbau“)
local function ProfName(prof)
    local name = type(prof) == "table" and prof.name or nil
    return type(name) == "string" and name ~= "" and name or L.PROCESS_TAB
end
Proc.ProfName = ProfName

-- Titel und Tooltip des Reiters "salvage" je Modus → titel, tooltip
function Proc.TabText()
    local mode, prof = Proc.Mode()
    if mode == "process" then
        -- ohne erste Stufe (Ingenieurskunst, Erste Hilfe) nur der Abschnitt „Weiterverarbeiten“
        if #Proc.Recipes() == 0 then return Proc.Title(prof), L.PROCESS_TAB_TIP_FURTHER:format(ProfName(prof)) end
        local tip = L.PROCESS_TAB_TIP:format(ProfName(prof))
        if Proc.ChainOn() and #Proc.FurtherRecipes() > 0 then tip = tip .. "\n\n" .. L.PROCESS_TAB_TIP_CHAIN end
        return Proc.Title(prof), tip
    end
    return L.TAB_salvage, L.TAB_salvage_TIP
end

-- Symbol des Reiters bzw. der Zeilen im Modus "process": das Symbol des Berufs (Blizzards GetProfessionInfo über
-- ezCores Knowledge.OwnProfessions), sonst Blizzards Pfeil
function Proc.Icon(prof)
    local icon = type(prof) == "table" and Plain(prof.icon) or nil
    if icon ~= nil and (type(icon) == "number" or (type(icon) == "string" and icon ~= "")) then return icon end
    return Proc.ICON
end

-- Zeile im Reiter „Entzaubern“, wenn er wegen eines Berufs ohne Verarbeitungsrezepte entzaubert → Text oder nil
-- (mit eingeschaltetem Abschnitt „Weiterverarbeiten“ zählen Folgestufen und Umwandlungen mit, Proc.HasRecipes)
function Proc.NoneFor()
    if not ns.Enabled("processTab") then return nil end
    local prof = Proc.Open()
    if not prof or prof.key == "enchanting" or Proc.HasRecipes() then return nil end
    return (Proc.ChainOn() and L.PROCESS_NONE_FOR_ANY or L.PROCESS_NONE_FOR):format(ProfName(prof))
end

---------------------------------------------------------------------------
-- Verarbeiten per Klick
---------------------------------------------------------------------------

-- Ein Auftrag: alles aus der Tasche (one = true: einmal – Knopf „1×“ bzw. Umschalt-Klick) über Blizzards
-- C_TradeSkillUI.CraftRecipe.
-- → true, Anzahl | false, Grund ("combat", "closed", Grund der Zeile, "casting", "missing", "error")
function Proc.Craft(recipeID, one)
    if Core.InCombat() then
        Core.CombatNotice(ns, L.PROCESS_WHAT)
        return false, "combat"
    end
    local e = Proc.Open() and Proc.EntryFor(Num(recipeID)) or nil
    if not e then
        ns.Print(L.PROCESS_CLOSED)
        return false, "closed"
    end
    if not e.ready then
        ns.Print(L.PROCESS_CANT:format(e.name, e.reasonText or L.PROCESS_DISABLED))
        return false, e.reason
    end
    local Sal = ns.Salvage
    if Sal and Sal.PlayerBusy() then
        ns.Print(L.PROCESS_BUSY)
        return false, "casting"
    end
    local api = Api()
    local fn = api and api.CraftRecipe
    if type(fn) ~= "function" then return false, "missing" end
    local n = one and 1 or e.count
    local ok, err = pcall(fn, e.recipeID, n)
    if not ok then
        ns.Error(err, "Verarbeiten")
        return false, "error"
    end
    return true, n
end

-- Knopf „Nächstes verarbeiten“: die oberste bereite Zeile ganz → wie Proc.Craft
function Proc.CraftNext()
    if Core.InCombat() then
        Core.CombatNotice(ns, L.PROCESS_WHAT)
        return false, "combat"
    end
    local e = Proc.Next()
    if not e then
        ns.Print(L.BTN_PROCESS_NEXT_NONE)
        return false, "none"
    end
    return Proc.Craft(e.recipeID)
end

-- Tooltip einer Zeile: Ergebnis, Zutaten mit Bestand, was fehlt, was der Klick tut, Quelle. one = true: Knopf „1×“
-- (Ergebnis und Klick für einmal)
function Proc.Tip(tooltip, e, one)
    tooltip:SetText(e.name)
    ns.TipDoubleLine(tooltip, L.PROCESS_TIP_RESULT, L.PROCESS_AMOUNT:format(Data.MakesText(e, one and 1 or e.count), e.name),
        "normal", "highlight")
    for _, g in ipairs(e.reagents) do
        ns.TipDoubleLine(tooltip, Core.ItemIconText(g.itemID, Data.ItemName(g.itemID)),
            L.PROCESS_TIP_REAGENT:format(g.count, g.have), "highlight", g.have >= g.count and "highlight" or "bad")
    end
    if e.reasonText then ns.TipLine(tooltip, e.reasonText, "bad", true) end
    if Core.InCombat() then ns.TipLine(tooltip, Core.CombatText(L.PROCESS_WHAT), "bad", true) end
    if e.ready then
        ns.TipLine(tooltip, one and L.PROCESS_TIP_ONE or L.PROCESS_TIP_CLICK:format(e.count), "hint", true)
    end
    ns.TipLine(tooltip, e.convert and Proc.ConvertSourceText() or e.chain and Proc.ChainSourceText() or Proc.SourceText(),
        "hint", true)
end

-- Build der Client-Tabellen mit den Rezepten (ezCores ClientData) oder nil
local function TablesBuild()
    local CD = Core.ClientData
    return CD and type(CD.Build) == "function" and CD.Build("recipeItems") or nil
end

-- Quelle der Auswahl (Leitlinie 11): Blizzards Berufsdaten, Rohstoff laut Client-Tabellen samt Build
function Proc.SourceText()
    local build = TablesBuild()
    if build then return L.PROCESS_SOURCE:format(build) end
    return L.PROCESS_SOURCE_LIVE
end

-- Quelle einer Folgestufe: Blizzards Berufsdaten, „hergestellt“ laut Client-Tabellen samt Build
function Proc.ChainSourceText()
    local build = TablesBuild()
    if build then return L.PROCESS_CHAIN_SOURCE:format(build) end
    return L.PROCESS_CHAIN_SOURCE_LIVE
end

-- Quelle einer Umwandlung: Blizzards Berufsdaten, die Warenart laut Client (Gegenstandsklasse und -unterklasse)
function Proc.ConvertSourceText()
    return L.PROCESS_CONVERT_SOURCE
end

---------------------------------------------------------------------------
-- Ereignisse
---------------------------------------------------------------------------

-- Neues Rezept, anderes Fenster, Beruf gelernt oder verlernt: die Liste neu bilden (Proc.Recipes)
for _, event in ipairs({ "TRADE_SKILL_SHOW", "TRADE_SKILL_CLOSE", "NEW_RECIPE_LEARNED", "TRADE_SKILL_DATA_SOURCE_CHANGED",
    "SKILL_LINES_CHANGED" }) do
    ns.On(event, Proc.Invalidate)
end

---------------------------------------------------------------------------
-- Spielprüfung „/ez debug pruefe verarbeiten“ (nur mit Entwicklerschalter; Ausgabe deutsch wie alle Diagnosen)
---------------------------------------------------------------------------

function Proc.CheckRun(out)
    local api = Api()
    local info = api and Plain(Call(api.GetBaseProfessionInfo)) or nil
    info = type(info) == "table" and info or EMPTY
    out("Offener Beruf (Blizzard)", tostring(Plain(info.professionName)) .. " / Linie " .. tostring(Plain(info.professionID)))
    local prof = Proc.Open()
    out("Eigener Beruf, Rezeptseite offen", prof ~= nil, true)
    if not prof then return out("Hinweis", "Berufefenster mit dem eigenen Beruf öffnen (Rezeptseite)") end
    out("Beruf (ezCore)", prof.key)
    local mode = Proc.Mode()
    out("Reiter", tostring(mode) .. (mode == "process" and (" – " .. Proc.Title(prof)) or ""))
    out("Client-Tabellen", Proc.SourceText())
    out("C_TradeSkillUI.CraftRecipe da", type(api and api.CraftRecipe) == "function", true)
    local ids = api and Plain(Call(api.GetAllRecipeIDs)) or nil
    out("Rezepte des Berufs", type(ids) == "table" and #ids or 0)
    local recipes = Proc.Recipes()
    out("Verarbeitungsrezepte", #recipes)
    local function Rows(list, suffix)
        for _, r in ipairs(list) do
            local e = Proc.Entry(r)
            out(("%d %s aus %s%s"):format(r.recipeID, e.name, e.mainName, suffix),
                ("Tasche %d, herstellbar %d, %s"):format(Core.ItemCount(r.main), e.count,
                    e.ready and "bereit" or tostring(e.reasonText)))
        end
    end
    Rows(recipes, "")
    -- Abschnitt „Weiterverarbeiten“: Folgestufen laut Regel (auch mit Schalter aus gezählt), je Rezept wie oben
    out("Weiterverarbeiten (Schalter processChain)", Proc.ChainOn(), true)
    local chain = Proc.ChainRecipes()
    out("Folgestufen", #chain)
    Rows(chain, " (Folgestufe)")
    -- Umwandlungen im selben Abschnitt (Proc.IsConvert, seit dem 14.12.2026)
    local convert = Proc.ConvertRecipes()
    out("Umwandlungen", #convert)
    Rows(convert, " (Umwandlung)")
    out("Reiter „Verarbeiten“ ohne erste Stufe (nur Weiterverarbeiten)", #recipes == 0 and Proc.HasRecipes())
    Proc.CheckAmounts(out, ids)
end

-- Stückzahl je Herstellung, alle Rezepte des offenen Berufs: was Blizzards Schema nennt (quantityMin–quantityMax) neben
-- der Anzahl laut Client-Tabellen. Genannt werden nur Rezepte mit schwankender Menge, ohne Menge im Schema oder mit
-- einer anderen Anzahl als in den Tabellen (höchstens Proc.CHECK_AMOUNTS Zeilen), dazu die Zählung.
Proc.CHECK_AMOUNTS = 20
function Proc.CheckAmounts(out, ids)
    local api = Api()
    local seen, varying, unnamed, differ, shown = 0, 0, 0, 0, 0
    for _, id in ipairs(type(ids) == "table" and ids or EMPTY) do
        local schem = api and Plain(Call(api.GetRecipeSchematic, id, false)) or nil
        if type(schem) == "table" then
            seen = seen + 1
            local low, high = Num(schem.quantityMin), Num(schem.quantityMax)
            local fromTables = Data.TableMakes(id)
            local isVarying = low ~= nil and high ~= nil and high > low
            local isUnnamed = not (low and low >= 1)
            local isDiffer = not isUnnamed and fromTables ~= nil and fromTables ~= low
            if isVarying then varying = varying + 1 end
            if isUnnamed then unnamed = unnamed + 1 end
            if isDiffer then differ = differ + 1 end
            if (isVarying or isUnnamed or isDiffer) and shown < Proc.CHECK_AMOUNTS then
                shown = shown + 1
                local rec = Data.LiveRecipe(id)
                out(("Menge %d %s"):format(id, tostring(rec and rec.name or "?")),
                    ("Schema %s–%s, Tabellen %s, gerechnet mit %s"):format(tostring(low), tostring(high),
                        tostring(fromTables), tostring(Data.MakesMean(Data.Recipe(id)))))
            end
        end
    end
    out("Stückzahl je Herstellung: Rezepte mit Schema", seen)
    out("… davon schwankende Menge (quantityMax über quantityMin)", varying)
    out("… davon ohne Menge im Schema", unnamed)
    out("… davon andere Anzahl als in den Client-Tabellen", differ)
end

if Core.Debug and Core.Debug.AddCheck then
    Core.Debug.AddCheck("verarbeiten", {
        owner = ADDON, combat = true,
        title = "ezCraft: Rohstoffe verarbeiten und weiterverarbeiten – offener Beruf, gefundene Rezepte, Folgestufen, Umwandlungen, Bestand in der Tasche; Stückzahl je Herstellung (Schema neben Client-Tabellen)",
        run = function(out) Proc.CheckRun(out) end,
    })
end
