local _, ns = ...

-- Anzeige-Reihenfolge der eingebauten Gruppen (Standard, per Ziehen änderbar).
ns.CATEGORY_ORDER = {
    "new", "books", "quest", "sets", "equipment", "consumable", "ammo", "tradegoods", "reagent",
    "recipe", "key", "container", "misc", "junk", "empty",
}

-- Gruppen, die man einem Gegenstand fest zuweisen kann.
ns.ASSIGNABLE = {
    "books", "quest", "sets", "equipment", "consumable", "ammo", "tradegoods", "reagent",
    "recipe", "key", "container", "misc", "junk",
}

local ASSIGNABLE_SET = {}
for _, key in ipairs(ns.ASSIGNABLE) do ASSIGNABLE_SET[key] = true end

-- Eingebaute Gruppe oder eigene Gruppe ("custom:<id>"), die es noch gibt.
function ns.IsAssignable(key)
    if ASSIGNABLE_SET[key] then return true end
    local id = type(key) == "string" and key:match("^custom:(.+)$")
    return id ~= nil and ns.db.custom[id] ~= nil
end

-- Enum.ItemClass: 0 Verbrauchbar, 1 Behälter, 2 Waffe, 4 Rüstung, 5 Reagenz, 6 Projektil,
-- 7 Handwerkswaren, 9 Rezept, 11 Köcher, 12 Quest, 13 Schlüssel (15 Verschiedenes: nur einzelne Unterarten, unten).
local CLASS_TO_CATEGORY = {
    [0] = "consumable",
    [1] = "container",
    [2] = "equipment",
    [4] = "equipment",
    [5] = "reagent",
    [6] = "ammo",
    [7] = "tradegoods",
    [9] = "recipe",
    [11] = "container",
    [12] = "quest",
    [13] = "key",
}

-- Art und Unterart ("Art:Unterart" wie die Schlüssel in ns.MatchRules) gelten vor der Art allein (P3-ezBag-01).
-- Die Klassen-Reagenzien von Forever sind Verschiedenes/Reagenz (15/1): Seelensplitter 6265, Arkanes Pulver 17020,
-- Rune der Teleportation 17031, Leichte Feder 17056, Symbol der Könige 21177 und weitere, zusammen 54 Gegenstände;
-- Art 5 hat dort nur das Ankh 17030 und Bibliotheksbücher (Item.csv, Build 1.60.1.71309). Unterart laut Blizzards
-- Enum.ItemMiscellaneousSubclass.Reagent, sonst 1 (ItemConstantsDocumentation.lua, Zweig forever). Die Reagenzien
-- der Klassenzauber (ezCore.ClientData, Wissen/Client/Reagents.lua) nicht dazunehmen: Darin stehen auch
-- Handwerkswaren der Art 7 (Phiolen 3371, 3372, 8925 für Gifte), die bei „Handwerkswaren“ bleiben.
local MISC_REAGENT = type(Enum) == "table" and type(Enum.ItemMiscellaneousSubclass) == "table"
    and type(Enum.ItemMiscellaneousSubclass.Reagent) == "number" and Enum.ItemMiscellaneousSubclass.Reagent or 1
local SUBCLASS_TO_CATEGORY = {
    [ezCore.ITEM_CLASS.Miscellaneous .. ":" .. MISC_REAGENT] = "reagent",
}

-- Klasse, Unterklasse und Platz zum Anlegen über ezCore.ItemClass (V-177: eine Stelle, gesperrte Werte → nil).
function ns.ItemClassInfo(itemID)
    return ezCore.ItemClass(itemID)
end

-- Sammlungen und Bibliotheksbücher aus dem Item-Wissen (ezCore/Wissen/Collections.lua):
-- collect = { kind, known, otherClass } oder nil, book = { quest, done, doneBy } oder nil.
function ns.CollectInfo(itemID, link)
    local K = ns.Knowledge
    if not (K and K.Get) or not ns.PlainID(itemID) then return nil, nil end
    local f = K.Get(link or itemID)
    if type(f) ~= "table" then return nil, nil end
    return f.collect, f.book
end

---------------------------------------------------------------------------
-- "Neu": bleibt stehen, bis die Tasche geschlossen wird, damit nichts unter
-- der Maus wegspringt, wenn Blizzard die Markierung früher entfernt.
---------------------------------------------------------------------------

local stickyNew = {}

local function IsNew(bag, slot, itemID)
    local key = bag * 1000 + slot
    if C_NewItems and C_NewItems.IsNewItem and C_NewItems.IsNewItem(bag, slot) then
        stickyNew[key] = itemID
        return true
    end
    return stickyNew[key] == itemID
end

function ns.ClearNewItems()
    wipe(stickyNew)
end

---------------------------------------------------------------------------
-- Plunder
---------------------------------------------------------------------------

--[[
    Zuweisung je Gegenstand, „als Plunder markieren“ je Abwandlung (Entscheidung vom 19.12.2026, „Ja, je Suffix“):
    ns.db.assign[itemID] = Gruppe gilt für alle Abwandlungen eines Teils (auch alte Plunder-Markierungen, die vor der
    Änderung gesetzt wurden). Ein Teil mit Zufallssuffix („des Wals“, auf Forever als Bonus-ID im Link) wird nur für
    genau dieses Suffix als Plunder markiert: ns.db.assign["<itemID>:<Abwandlung>"] = "junk", der Schlüssel der
    Abwandlung aus ezCore (Core.DB.Keys.Variant, derselbe wie im Preis-Wissen: "s<Suffix>" oder "x<Bonus-IDs>").
    Die Markierung je Abwandlung geht der Zuweisung je Gegenstand vor. Alte Fassungen von ezBag lesen nur Zahlen-
    Schlüssel und übergehen die neuen Einträge; Profile und Export nehmen sie mit (dieselbe Tabelle).
    Nicht jede Bonus-ID ist ein Suffix: Ein Teil ohne Zufallssuffix mit anderen Bonus-IDs (Stufe, Sockel) wird ebenso
    nur in dieser Fassung markiert – sicher, weil so weniger verkauft wird; die Chat-Texte sagen deshalb „Fassung“.
    Schreiben nur über ns.SetAssign oder durch Ersetzen der ganzen Tabelle (Profile, Import): AssignOf zerlegt den
    Link nur, wenn die Tabelle überhaupt Einträge je Abwandlung hat (HasVariantMarks, einmal je Tabelle gezählt).
]]

-- Schlüssel der Abwandlung eines Links (nil: ohne Abwandlung, kein Link oder gesperrter Wert).
function ns.VariantOf(link)
    if type(link) ~= "string" then return nil end
    local Keys = ezCore.DB and ezCore.DB.Keys
    if not (Keys and Keys.Variant) then return nil end
    local ok, key = pcall(Keys.Variant, link)
    return (ok and type(key) == "string") and key or nil
end

-- Schlüssel in ns.db.assign für die Plunder-Markierung einer Abwandlung (nil ohne Abwandlung).
function ns.VariantAssignKey(itemID, link)
    local variant = itemID and ns.VariantOf(link)
    return variant and (itemID .. ":" .. variant) or nil
end

-- Hat ns.db.assign Einträge je Abwandlung? Einmal je Tabelle gezählt (eine neue Tabelle aus Profil oder Import wird
-- neu gezählt), ns.SetAssign hält den Merker danach aktuell. Ohne solche Einträge zerlegt AssignOf keinen Link.
local variantFor, hasVariant
local function HasVariantMarks()
    local assign = ns.db.assign
    if assign ~= variantFor then
        variantFor, hasVariant = assign, false
        for key in pairs(assign) do
            if type(key) == "string" then hasVariant = true; break end
        end
    end
    return hasVariant
end

-- Was gilt für diesen Gegenstand (mit Link: auch seine Abwandlung)? → Gruppenschlüssel oder nil („Automatisch“)
function ns.AssignOf(itemID, link)
    itemID = ns.PlainID(itemID)
    if not itemID or not (ns.db and ns.db.assign) then return nil end
    if link and HasVariantMarks() then
        local vkey = ns.VariantAssignKey(itemID, link)
        if vkey and ns.db.assign[vkey] == "junk" then return "junk" end
    end
    return ns.db.assign[itemID]
end

-- Zuweisen (value: Gruppe, "auto" oder nil). Plunder bei einem Teil mit Abwandlung: nur diese Abwandlung (eine alte
-- Markierung je Gegenstand bleibt, wie sie ist). Jede andere Wahl gilt je Gegenstand und hebt die Markierung dieser
-- Abwandlung auf („Automatisch“ hebt auch die alte Markierung je Gegenstand auf).
-- → "variant" (nur diese Abwandlung ist jetzt Plunder), "all" (eine alte Markierung gilt schon für alle) oder nil
function ns.SetAssign(itemID, value, link)
    itemID = ns.PlainID(itemID)
    if not itemID or not ns.db then return nil end
    if value == "auto" then value = nil end
    local vkey = ns.VariantAssignKey(itemID, link)
    if vkey and value == "junk" then
        if ns.db.assign[itemID] == "junk" then return "all" end
        HasVariantMarks()   -- den Merker an diese Tabelle binden, dann setzen
        ns.db.assign[vkey] = "junk"
        hasVariant = true
        return "variant"
    end
    if vkey then ns.db.assign[vkey] = nil end
    ns.db.assign[itemID] = value
end

-- Liefert: istPlunder, vomSpielerMarkiert
function ns.IsJunk(info)
    local itemID = ns.ItemIDOf(info)
    if not itemID then return false, false end
    local assigned = ns.AssignOf(itemID, info.hyperlink or info.link)
    if assigned == "junk" then return true, true end
    if assigned then return false, false end
    return info.quality == 0, false
end

---------------------------------------------------------------------------
-- Regeln eigener Gruppen
---------------------------------------------------------------------------

-- rules = { classes = { ["7"] = true, ["0:1"] = true }, boe = true, text = "...", minQuality = 3 }
-- Ein Gegenstand passt, wenn eine Art-, BoE- oder Textregel zutrifft UND die
-- Mindestqualität erfüllt ist. Nur eine Mindestqualität = alle ab dieser Qualität.
function ns.HasRules(rules)
    if type(rules) ~= "table" then return false end
    return (rules.classes and next(rules.classes) ~= nil) or rules.boe or (rules.text and rules.text ~= "")
        or (rules.tags and next(rules.tags) ~= nil) or rules.minQuality ~= nil
end

-- Schlüssel des Item-Wissens (z. B. "prof:leatherworking", "slot:hands", "bufffood", "for:MAGE").
function ns.ItemTags(item)
    local K = ns.Knowledge
    if not (K and K.Get and K.Tags and item.itemID) then return nil end
    local ok, facts = pcall(K.Get, item.link or item.itemID)
    if not ok or not facts then return nil end
    local ok2, list = pcall(K.Tags, facts)
    if not ok2 or type(list) ~= "table" then return nil end
    local set = {}
    for _, tag in ipairs(list) do
        if type(tag) == "table" and tag.key then set[tag.key] = true elseif type(tag) == "string" then set[tag] = true end
    end
    return set
end

--[[
    Bedingungen: gewählte Arten (eine davon), ungebunden, Text im Namen und
    jedes gewählte Merkmal aus dem Item-Wissen. rules.mode == "and": alle
    müssen passen, sonst reicht eine. Mindestqualität gilt immer zusätzlich.
]]
function ns.MatchRules(rules, item)
    local results = {}
    if rules.classes and next(rules.classes) ~= nil then
        results[#results + 1] = item.classID ~= nil and (rules.classes[tostring(item.classID)]
            or rules.classes[item.classID .. ":" .. (item.subClassID or 0)]) == true
    end
    if rules.boe then
        results[#results + 1] = (item.isEquip and not item.bound and (item.quality or 0) >= 2) == true
    end
    if rules.text and rules.text ~= "" then
        results[#results + 1] = item.name ~= nil and item.name:lower():find(rules.text:lower(), 1, true) ~= nil
    end
    if rules.tags and next(rules.tags) ~= nil then
        local tags = ns.ItemTags(item) or {}
        for tag in pairs(rules.tags) do results[#results + 1] = tags[tag] == true end
    end

    local hit
    if #results == 0 then
        hit = true
    elseif rules.mode == "and" then
        hit = true
        for _, r in ipairs(results) do if not r then hit = false break end end
    else
        hit = false
        for _, r in ipairs(results) do if r then hit = true break end end
    end
    if not hit then return false end
    if rules.minQuality and (item.quality or 0) < rules.minQuality then return false end
    return true
end

---------------------------------------------------------------------------
-- Einsortieren
---------------------------------------------------------------------------

--[[
    item = { itemID, quality, name, bound, isNew, isQuest, inSet }
    Reihenfolge: feste Zuweisung > grau = Plunder > Neu > Regeln eigener
    Gruppen > Ausrüstungsset > Quest > Gegenstandsart (erst Art und Unterart, dann die Art).
]]
function ns.ClassifyItem(item)
    local itemID = ns.PlainID(item.itemID)
    if not itemID then return "empty" end

    local assigned = ns.AssignOf(itemID, item.link)
    if assigned and ns.IsAssignable(assigned) then return assigned end

    if item.quality == 0 then return "junk" end
    if item.isNew then return "new" end

    local classID, subClassID, equipLoc = ns.ItemClassInfo(itemID)
    item.classID, item.subClassID = classID, subClassID
    -- Die eine Regel „ist Ausrüstung“ aus ezCore (Waffe oder Rüstung mit einem Platz zum Anlegen).
    item.isEquip = ezCore.EquipSlots.IsEquipment(classID, equipLoc) == true

    for _, group in ipairs(ns.Groups.RuleGroups()) do
        if ns.MatchRules(group.rules, item) then return group.key end
    end

    if item.inSet then return "sets" end
    if select(2, ns.CollectInfo(itemID, item.link)) then return "books" end
    if item.isQuest then return "quest" end

    local category = classID ~= nil and subClassID ~= nil and SUBCLASS_TO_CATEGORY[classID .. ":" .. subClassID] or nil
    category = category or CLASS_TO_CATEGORY[classID]
    if category == "equipment" and not item.isEquip then category = "misc" end
    return category or "misc"
end

-- Für einen Platz in Tasche oder Bank (mit Neu, Quest und Set).
function ns.Classify(bag, slot, info, allowNew)
    local itemID = ns.ItemIDOf(info)
    if not itemID then return "empty" end
    local item = {
        itemID = itemID,
        link = info.hyperlink,
        quality = info.quality,
        name = ns.ItemName(info.hyperlink),
        bound = info.isBound,
    }
    if allowNew ~= false and ns.S.newItems then item.isNew = IsNew(bag, slot, itemID) end
    -- Blizzards Angabe und was ezQuest erkennt – dieselbe Regel wie bei „Platz schaffen“ (Marks.lua).
    item.isQuest = ns.IsQuestSlot(bag, slot, itemID, info.hyperlink)
    if C_Container.GetContainerItemEquipmentSetInfo then
        local ok, inSet = pcall(C_Container.GetContainerItemEquipmentSetInfo, bag, slot)
        item.inSet = ok and inSet == true
    end
    return ns.ClassifyItem(item)
end
