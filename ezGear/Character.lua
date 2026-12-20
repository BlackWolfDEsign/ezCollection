local _, ns = ...
local L = ns.L

--[[
    Itemlevel je Platz am Charakterfenster und beim Betrachten, in der Farbe der
    Qualität, oben rechts am Platz – wie ezBags Itemlevel an den Taschenplätzen. Beim Betrachten dazu der Durchschnitt
    unter Blizzards Stufenzeile. Den eigenen Durchschnitt zeigt Blizzard schon in den Werten des Charakterfensters.
    Am eigenen Fenster außerdem die Haltbarkeit unten am Platz (ezCore.Durability; beim Betrachten gibt es keine)
    und oben links das Zeichen „Verzauberung fehlt“ an verzauberbaren Plätzen (W-38, Frage 24 – Empfehlung
    umgesetzt, Antwort offen; Regel unten: Client-Tabelle PermanentEnchants, die Liste ENCHANTABLE mit ihrer Quelle
    nur als Rückfall).

    Rücksicht (W-38, VP-47): Zeigt ein anderes Addon Itemlevel und Verzauberung an den Plätzen (ezCores Schlüssel
    slotLevels, heute Winter Essentials), hält sich ezGear am eigenen Fenster mit beidem zurück (ns.FOREIGN in
    Core.lua); zeigt eines Itemlevel beim Betrachten (Schlüssel inspectLevels, Simple Item Level), dort ebenso.
    /ezg status und der Tooltip der Schalter nennen das Addon.

    Hooks: PaperDollItemSlotButton_Update (Blizzard_UIPanels_Game, Forever-Fassung unter Camelot) und
    InspectPaperDollItemSlotButton_Update (Blizzard_InspectUI, lädt bei Bedarf). Itemlevel über ezCore.SlotText
    (EquippedLevel, Apply), Haltbarkeit und Verzauberungs-Zeichen als eigene Schrift bzw. Textur; Blizzards Felder
    bleiben unberührt.
]]

local Char = {}
ns.Character = Char

-- Plätze ohne Anzeige: Munition, Hemd, Wappenrock – aus ezCores Platzliste (Core.EquipSlots.BY_SLOT kennt die
-- Plätze des Charakterfensters, Hemd und Wappenrock sind dort „cosmetic“; die Munition steht nicht darin).
local function Skipped(slot)
    local slots = ezCore.EquipSlots
    local entry = slots and slots.BY_SLOT and slots.BY_SLOT[slot]
    return entry == nil or entry.cosmetic == true
end
Char.Skipped = Skipped

-- Schrift, Lage (oben rechts) und Qualitätsfarbe kommen aus ezCore.SlotText – dieselbe Fassung wie an ezBags und
-- ezLoots Plätzen (Core.QualityRGB).
function Char.SetLevel(button, level, quality)
    local slotText = ezCore.SlotText
    if not (slotText and slotText.Apply) then return end
    slotText.Apply(button, level and { ilvl = level, quality = quality } or nil)
end

function Char.LabelText(button)
    local slotText = ezCore.SlotText
    local overlay = slotText and slotText.Overlay and slotText.Overlay(button)
    return overlay and overlay.ilvl:GetText() or nil
end

-- Itemlevel und Qualität eines angelegten Platzes (unit = "player" oder der Betrachtete): ezCore.SlotText.EquippedLevel
-- (beim Spieler über ItemLocation, auch aufgewertete Gegenstände); Hemd, Wappenrock und Munition zeigen nichts.
function Char.SlotLevel(unit, slot)
    if Skipped(slot) then return nil end
    local slotText = ezCore.SlotText
    if not (slotText and slotText.EquippedLevel) then return nil end
    local level, quality, link = ns.Call(slotText.EquippedLevel, unit, slot)
    if not level or level <= 1 then return nil end
    return level, quality or ns.Stats.Quality(link), link
end

---------------------------------------------------------------------------
-- Haltbarkeit je Platz (nur das eigene Fenster): aus ezCores gemeinsamer Quelle (ezCore.Durability), unten am
-- Platz in Prozent, von Grün über Gelb nach Rot; erst, wenn der Gegenstand beschädigt ist.
---------------------------------------------------------------------------

local durabilityLabels = setmetatable({}, { __mode = "k" })

function Char.SetDurability(button, pct)
    local label = durabilityLabels[button]
    if not pct or pct >= 1 then
        if label then label:SetText("") end
        return
    end
    if not label then
        label = button:CreateFontString(nil, "OVERLAY", "NumberFontNormalSmall")
        label:SetDrawLayer("OVERLAY", 7)
        label:SetPoint("BOTTOM", 0, 3)
        durabilityLabels[button] = label
    end
    label:SetText(ezCore.Gradient(pct) .. L.DURABILITY:format(math.floor(pct * 100 + 0.5)) .. "|r")
end

function Char.DurabilityText(button)
    local label = durabilityLabels[button]
    return label and label:GetText() or nil
end

-- Anteil 0–1 eines Platzes oder nil (keine Haltbarkeit, ezCore ohne Haltbarkeits-Quelle)
function Char.SlotDurability(slot)
    local source = ezCore.Durability
    if not (source and source.Slot) or Skipped(slot) then return nil end
    local _, _, pct = ns.Call(source.Slot, slot)
    return type(pct) == "number" and pct or nil
end

---------------------------------------------------------------------------
-- Zeichen „Verzauberung fehlt“ (nur das eigene Fenster; Schalter charEnchant)
---------------------------------------------------------------------------

-- Verzauberbar ist ein Gegenstand, wenn ein Rezept der Verzauberkunst ihn annimmt – seit 15.12.2026 (Prüfung aller Module
-- vom 05.12.2026, P3-ezGear-05) erzeugt aus den Client-Tabellen: ezCore.ClientData.EnchantRecipesFor (Tabelle
-- PermanentEnchants: Rezepte der Linie 333 mit SpellEffect 53, Gegenstandsklasse, Unterklassen- und Platz-Maske laut
-- SpellEquippedItems) mit Art, Unterart und Platz (Enum.InventoryType, C_Item.GetItemInventoryTypeByID) des Gegenstands.
-- Die Liste ENCHANTABLE gilt nur noch als Rückfall, wenn die Tabelle fehlt oder der Client den Platz des Gegenstands nicht
-- nennt – eigene Liste (Leitlinie 10, nichts aus fremden Addons), laut Client-Tabellen 1.60.1.71309 (P3-ezGear-04): Rezepte
-- gibt es für Umhang, Brust (auch Robe), Armschiene, Handschuhe, Stiefel, Hals (1249019, 1249057–1249060: Klasse 4, Platz
-- INVTYPE_NECK), Schild, Gehaltenes in der Schildhand (1219577–1219579: Klasse 4, INVTYPE_HOLDABLE) und Nahkampfwaffen;
-- keine für Kopf, Beine, Schultern, Ringe, Schmuck und Bogen, Gewehr, Armbrust oder Zauberstab (Unterklassen 2, 3, 18, 19
-- in keiner Waffen-Maske). Eine Prüfung hält die Liste bei denselben Plätzen wie die erzeugte Tabelle.
-- Wert: "any" = jeder Gegenstand am Platz, "weapon" = nur Waffen (ohne Angelrute), "offhand" = Waffe (ohne Angelrute) oder
-- Rüstung – in der Schildhand passen nur Schild und Gehaltenes, beide verzauberbar.
local ENCHANTABLE = { BACK = "any", CHEST = "any", WRIST = "any", HANDS = "any", FEET = "any", NECK = "any",
    MAINHAND = "weapon", OFFHAND = "offhand" }
Char.ENCHANTABLE = ENCHANTABLE
-- Erst ab dieser Qualität (Selten/Uncommon = 2, grün; Gewöhnlich/Common = 1 ist weiß): weiße und graue Teile verzaubert niemand – sonst stünde das
-- Zeichen auf niedriger Stufe an fast jedem Platz.
Char.ENCHANT_MIN_QUALITY = 2
local ENCHANT_ICON = "Interface\\Icons\\Trade_Engraving"   -- Blizzards Symbol der Verzauberkunst
local ENCHANT_SIZE = 13

-- Regel des Platzes (ENCHANTABLE) oder nil – über ezCores Platznamen (Core.EquipSlots.SLOT), erst beim Aufruf gelesen
local function EnchantRule(slot)
    local slots = ezCore.EquipSlots
    if not (slots and slots.SLOT) or type(slot) ~= "number" then return nil end
    for name, rule in pairs(ENCHANTABLE) do
        if slots.SLOT[name] == slot then return rule end
    end
    return nil
end

-- Platz eines Gegenstands als Enum.InventoryType (C_Item.GetItemInventoryTypeByID, sofort aus den Daten des Clients) oder
-- nil (unbekannt, gesperrt)
function Char.InvType(link)
    local api = rawget(_G, "C_Item")
    local fn = type(api) == "table" and api.GetItemInventoryTypeByID or nil
    if type(link) ~= "string" or type(fn) ~= "function" then return nil end
    return ns.Num(ns.Plain(ns.Call(fn, link)))
end

-- Laut Client-Tabellen: Nimmt ein Rezept der Verzauberkunst diesen Gegenstand an? → true/false, Rezepte | nil (Tabelle
-- fehlt, Art oder Platz des Gegenstands unbekannt – dann gilt ENCHANTABLE)
function Char.EnchantableByClient(link)
    local CD = ezCore.ClientData
    if not (CD and CD.EnchantRecipesFor) or type(link) ~= "string" then return nil end
    local classID, subClassID = ezCore.ItemClass(link)
    local recipes = CD.EnchantRecipesFor(classID, subClassID, Char.InvType(link))
    if type(recipes) ~= "table" then return nil end
    return #recipes > 0, recipes
end

-- Wer kann einen Gegenstand verzaubern? (Prüfung vom 15.12.2026, P4-ezGear-02; Entscheidung des Nutzers „Alle nach
-- Empfehlung (Empfohlen)“: eine Zeile mit Quelle) Die passenden Rezepte der Verzauberkunst laut Client-Tabellen
-- (Char.EnchantableByClient, ClientData.EnchantRecipesFor) geschnitten mit ezCores Rezept-Wissen (Knowledge.Crafters:
-- welche deiner Charaktere ein Rezept kennen, gesehen in ihren Berufsfenstern). Die Rezept-IDs der Tabelle sind
-- Zauber-IDs (SkillLineAbility.Spell); unter derselben Nummer merkt ezCore gelernte Rezepte (Berufszauber = Rezept-ID,
-- Knowledge.RecipeForSpell) – im Spiel zu bestätigen mit dem Prüfschritt „verzauberer“.
-- → { recipes = Anzahl passender Rezepte, keys = { charKey … } (der gespielte Charakter zuerst, sonst nach Schlüssel),
--     known = { [charKey] = Anzahl seiner passenden Rezepte } } | nil (Tabelle fehlt, nicht verzauberbar)
function Char.Enchanters(link)
    local can, recipes = Char.EnchantableByClient(ns.Plain(link))
    if not can or type(recipes) ~= "table" then return nil end
    local K = ezCore.Knowledge
    local keys, known = {}, {}
    if K and type(K.Crafters) == "function" then
        for _, recipe in ipairs(recipes) do
            local ok, who = pcall(K.Crafters, recipe)
            for _, key in ipairs(ok and type(who) == "table" and who or {}) do
                if known[key] == nil then keys[#keys + 1] = key end
                known[key] = (known[key] or 0) + 1
            end
        end
    end
    local me = ezCore.charKey
    table.sort(keys, function(a, b)
        if a == me then return b ~= me end
        if b == me then return false end
        return a < b
    end)
    return { recipes = #recipes, keys = keys, known = known }
end

-- Lässt sich der Gegenstand an diesem Platz verzaubern? → true/false, Quelle ("client": Client-Tabellen | "list": Rückfall
-- ENCHANTABLE)
function Char.Enchantable(slot, link)
    if type(slot) ~= "number" or Skipped(slot) then return false, "list" end
    local byClient = Char.EnchantableByClient(ns.Plain(link))
    if byClient ~= nil then return byClient, "client" end
    local rule = EnchantRule(slot)
    if not rule then return false, "list" end
    if rule == "any" then return true, "list" end
    local classID, subClassID = ezCore.ItemClass(link)
    local classes = ezCore.ITEM_CLASS or {}
    local weaponSub = Enum and Enum.ItemWeaponSubclass
    local FISHING_POLE = weaponSub and weaponSub.Fishingpole or 20
    if classID == (classes.Weapon or 2) then return subClassID ~= FISHING_POLE, "list" end
    -- Schildhand: Schild (Unterklasse 6) und Gehaltenes (INVTYPE_HOLDABLE, Unterklasse 0) – laut Client beide verzauberbar
    return rule == "offhand" and classID == (classes.Armor or 4), "list"
end

-- Verzauberung aus dem Gegenstands-Link (Feld nach der Item-ID: „item:ID:Verzauberung:…“) → Zahl (0 = keine) oder
-- nil (kein lesbarer Gegenstands-Link; gesperrte Werte werden nicht gelesen)
function Char.EnchantID(link)
    link = ns.Plain(link)
    if type(link) ~= "string" then return nil end
    local field = link:match("item:%-?%d+:([^:|]*)")
    if field == nil then return nil end
    return tonumber(field) or 0
end

-- Fehlt an einem angelegten Platz einer Einheit eine Verzauberung? – die EINE Regel für das eigene Charakterfenster
-- und den Ausrüstungs-Check der Gruppe (GroupCheck.lua; Gesamtreview 18.11.2026, I3). link ist freiwillig (schon
-- gelesen). Die Qualität kommt aus dem Item-Wissen, ersatzweise vom Client (GetInventoryItemQuality – Teile anderer
-- Spieler sind oft noch nicht im Zwischenspeicher). → true/false (Platz leer oder nicht verzauberbar, Teil unter
-- ENCHANT_MIN_QUALITY, Link oder Qualität nicht lesbar → false)
function Char.EnchantMissingFor(unit, slot, link)
    if Skipped(slot) then return false end
    -- ohne Client-Tabelle nur die Plätze der Liste; mit ihr entscheidet der Gegenstand (Char.Enchantable)
    local CD = ezCore.ClientData
    local hasTable = CD and CD.Info and CD.Info("permanentEnchants") ~= nil
    if not hasTable and not EnchantRule(slot) then return false end
    link = ns.Plain(link or ns.Call(GetInventoryItemLink, unit, slot))
    if type(link) ~= "string" or link == "" or not Char.Enchantable(slot, link) then return false end
    local quality = ns.Stats.Quality(link) or ns.Num(ns.Call(rawget(_G, "GetInventoryItemQuality"), unit, slot))
    if not quality or quality < Char.ENCHANT_MIN_QUALITY then return false end
    return Char.EnchantID(link) == 0
end

-- Fehlt am eigenen Platz eine Verzauberung? → true/false (Schalter aus oder ein anderes Addon zeigt es → false,
-- sonst Char.EnchantMissingFor)
function Char.EnchantMissing(slot)
    if not ns.Active("charEnchant") then return false end
    return Char.EnchantMissingFor("player", slot)
end

local enchantMarks = setmetatable({}, { __mode = "k" })

function Char.SetEnchantMark(button, shown)
    local mark = enchantMarks[button]
    if not shown then
        if mark then mark:Hide() end
        return
    end
    if not mark then
        mark = button:CreateTexture(nil, "OVERLAY", nil, 6)
        mark:SetTexture(ENCHANT_ICON)
        mark:SetTexCoord(0.08, 0.92, 0.08, 0.92)
        mark:SetSize(ENCHANT_SIZE, ENCHANT_SIZE)
        mark:SetPoint("TOPLEFT", button, "TOPLEFT", 2, -2)
        enchantMarks[button] = mark
    end
    mark:Show()
end

-- Trägt der Knopf gerade das Zeichen? (Tooltip-Zeile in Tooltip.lua, Tests)
function Char.EnchantShown(button)
    local mark = type(button) == "table" and enchantMarks[button] or nil
    return mark ~= nil and mark:IsShown() == true
end

local function UpdatePlayerSlot(button)
    local slot = ns.Call(button.GetID, button)
    if type(slot) ~= "number" then return end
    if ns.Active("charLevels") then
        Char.SetLevel(button, Char.SlotLevel("player", slot))
    else
        Char.SetLevel(button, nil)
    end
    Char.SetDurability(button, Char.SlotDurability(slot))   -- fest (Nr. 43): erscheint nur bei Schaden
    Char.SetEnchantMark(button, Char.EnchantMissing(slot))
end

---------------------------------------------------------------------------
-- Betrachten
---------------------------------------------------------------------------

local avgLabel

-- Durchschnitt des Betrachteten: EINE Regel mit ezCores Spieler-Tooltip (GEAR-11, V-113) – Core.SlotText.AverageLevel
-- (zuerst Blizzards eigene Zahl, Entscheidung „Ø-Itemlevel wie Blizzard“; sonst das Mittel über EquipSlots.COUNTED,
-- ein Zweihänder zählt auch für die leere Schildhand). → Stufe oder nil.
function Char.Average(unit)
    local slotText = ezCore.SlotText
    if not (slotText and slotText.AverageLevel) then return nil end
    return (ns.Call(slotText.AverageLevel, unit))
end

local function UpdateAverage()
    local frame = InspectPaperDollFrame
    if not frame then return end
    if not avgLabel then
        avgLabel = frame:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
        local anchor = InspectLevelText or frame
        avgLabel:SetPoint("TOP", anchor, "BOTTOM", 0, -2)
    end
    local unit = InspectFrame and InspectFrame.unit
    local avg = ns.Active("inspectLevels") and unit and Char.Average(unit)   -- Rücksicht: ns.FOREIGN
    avgLabel:SetText(avg and L.INSPECT_AVG:format(avg) or "")
end
Char.UpdateAverage = UpdateAverage
local averageSoon

local function UpdateInspectSlot(button)
    local unit = InspectFrame and InspectFrame.unit
    local slot = ns.Call(button.GetID, button)
    if not (ns.Active("inspectLevels") and unit and type(slot) == "number") then
        Char.SetLevel(button, nil)
    else
        Char.SetLevel(button, Char.SlotLevel(unit, slot))
    end
    averageSoon = averageSoon or ns.Throttle(function() ns.Try("InspectAverage", UpdateAverage) end, 0.1)
    averageSoon()
end

local function InstallInspect()
    if type(InspectPaperDollItemSlotButton_Update) ~= "function" then return false end
    hooksecurefunc("InspectPaperDollItemSlotButton_Update", function(button) ns.Try("Inspect", UpdateInspectSlot, button) end)
    return true
end

---------------------------------------------------------------------------
-- Angelegte Ausrüstung als Links in den EIGENEN Chat (Knopf „Chat“ am Charakterfenster, Sets.lua; aus dem Abgleich
-- mit ezMacros Sammlung „Makros & Scripte“). Gesendet wird nichts: ns.Print schreibt nur ins eigene Chatfenster,
-- von dort lässt sich ein Link mit Umschalt-Klick weitergeben. Plätze und Reihenfolge aus ezCores Platzliste
-- (Core.EquipSlots.LIST – wie am Charakterfenster, mit Hemd und Wappenrock), Namen der Plätze von Blizzard
-- (EquipSlots.Label), Links vom Client (GetInventoryItemLink).
---------------------------------------------------------------------------

-- Char.EquippedLines() → { { slot, label, link, level }, … } der belegten Plätze (level fehlt bei Hemd und Wappenrock)
function Char.EquippedLines()
    local lines = {}
    local slots = ezCore.EquipSlots
    for _, entry in ipairs(slots and slots.LIST or {}) do
        local link = ns.Plain(ns.Call(GetInventoryItemLink, "player", entry.slot))
        if type(link) == "string" and link ~= "" then
            local level = Char.SlotLevel("player", entry.slot)
            lines[#lines + 1] = { slot = entry.slot, link = link, level = level,
                label = (slots.Label and slots.Label(entry.slot)) or entry.key }
        end
    end
    return lines
end

-- → Zahl der geschriebenen Plätze
function ns.PrintEquipped()
    local lines = Char.EquippedLines()
    if #lines == 0 then
        ns.Print(L.GEARCHAT_NONE)
        return 0
    end
    ns.Print(L.GEARCHAT_HEAD)
    for _, line in ipairs(lines) do
        if line.level then
            ns.Print(L.GEARCHAT_LINE_LEVEL:format(line.label, line.link, line.level))
        else
            ns.Print(L.GEARCHAT_LINE:format(line.label, line.link))
        end
    end
    return #lines
end

---------------------------------------------------------------------------

-- Blizzards Platz-Knöpfe („CharacterHeadSlot“, beim Betrachten „InspectHeadSlot“) aus ezCores Platzliste
-- (Core.EquipSlots.LIST, Feld frame; EquipSlots.ButtonName – GEAR-08, vorher eine eigene Namensliste hier).
-- Hemd und Wappenrock stehen in der Liste und werden geleert (Char.Skipped: ohne Itemlevel und Haltbarkeit).
-- Char.ForEachSlotButton(inspect, fn) → Zahl der gefundenen Knöpfe
function Char.ForEachSlotButton(inspect, fn)
    local slots = ezCore.EquipSlots
    if not (slots and slots.LIST and slots.ButtonName) then return 0 end
    local found = 0
    for _, entry in ipairs(slots.LIST) do
        local name = slots.ButtonName(entry.slot, inspect)
        local button = name and _G[name]
        if button then
            found = found + 1
            fn(button)
        end
    end
    return found
end

-- → Zahl der neu gezeichneten Plätze
function Char.RefreshPlayer()
    return Char.ForEachSlotButton(false, function(button) ns.Try("Character", UpdatePlayerSlot, button) end)
end

-- Betrachten: alle Plätze neu (Schalter „Itemlevel beim Betrachten“ wirkt sofort, nicht erst beim nächsten
-- Betrachten). → Zahl der Plätze (0, solange Blizzards Betrachten-Fenster nicht geladen oder kein Ziel offen ist)
function Char.RefreshInspect()
    if not (InspectFrame and InspectFrame.unit) then return 0 end
    return Char.ForEachSlotButton(true, function(button) ns.Try("Inspect", UpdateInspectSlot, button) end)
end

ns.OnReady(function()
    if type(PaperDollItemSlotButton_Update) == "function" then
        hooksecurefunc("PaperDollItemSlotButton_Update", function(button) ns.Try("Character", UpdatePlayerSlot, button) end)
    end
    if not InstallInspect() then ns.WhenAddOnLoaded("Blizzard_InspectUI", InstallInspect) end
    ns.On("INSPECT_READY", function()
        averageSoon = averageSoon or ns.Throttle(function() ns.Try("InspectAverage", UpdateAverage) end, 0.1)
        averageSoon()
    end)
    ezCore.Listen("DURABILITY_CHANGED", function() Char.RefreshPlayer() end, "ezGear")
    -- Ein fremdes Addon übernimmt bzw. gibt die Plätze frei (Forever++ antwortet erst nach seinem READY)
    ezCore.Listen("OTHER_ADDONS_CHANGED", function()
        Char.RefreshPlayer()
        Char.RefreshInspect()   -- inspectLevels (Simple Item Level, P3-ezCore-47)
        ns.Try("InspectAverage", UpdateAverage)
    end, "ezGear")
    ns.OnSettingChanged(function(key)
        if key == "charLevels" or key == "charEnchant" then Char.RefreshPlayer() end
        if key == "inspectLevels" then
            Char.RefreshInspect()
            ns.Try("InspectAverage", UpdateAverage)
        end
    end)
end)

---------------------------------------------------------------------------
-- Spielprüfung „verzauberung“ (15.12.2026, P3-ezGear-05; Diagnose, nur deutsch): je angelegtem Platz des Spielers und –
-- bei offenem Betrachten – des betrachteten Spielers Art, Unterart und Platz laut Client, wie viele Rezepte ihn laut
-- Client-Tabelle annehmen, die Regel der Rückfall-Liste, das Verzauberungsfeld des Links und ob das Zeichen stünde. Liest
-- nur, auch im Kampf. Seit 16.12.2026 je verzaubertem Teil des Spielers dazu die Werte der Verzauberung, die ezCore liest
-- (Knowledge.EnchantStats: GetItemStats mit minus ohne Verzauberung) – nur sie zählen beim Tausch („Verzauberung geht
-- verloren“; Spieltest: Treter mit +2 Ausdauer und +16 Rüstung, die Gesundheit stieg wie ohne sie).
---------------------------------------------------------------------------

local function Text(v)
    if v == nil then return "–" end
    if ezCore.IsSecret(v) then return "gesperrt" end
    return tostring(v)
end

-- Werte der Verzauberung eines Links als Text: „Ausdauer 2, Rüstung 16“, „leer – nicht als Wert lesbar“ oder nil
-- (keine Verzauberung bzw. noch nicht geladen)
function Char.EnchantValuesText(link, equipLoc)
    local K = ezCore.Knowledge
    if not (K and type(K.EnchantStats) == "function") then return nil end
    local stats, other = K.EnchantStats(link, equipLoc)
    if type(stats) ~= "table" then return nil end
    local keys, parts = {}, {}
    for key in pairs(stats) do keys[#keys + 1] = key end
    table.sort(keys)
    for _, key in ipairs(keys) do
        local name = type(K.StatName) == "function" and K.StatName(key) or key
        parts[#parts + 1] = ("%s %s"):format(tostring(name or key), Text(stats[key]))
    end
    for name, v in pairs(type(other) == "table" and other or {}) do parts[#parts + 1] = ("%s %s (unbekannt)"):format(Text(name), Text(v)) end
    if #parts == 0 then return "leer – nicht als Wert lesbar (GetItemStats mit und ohne Verzauberung gleich)" end
    return table.concat(parts, ", ")
end

function Char.CheckEnchants(out)
    local CD = ezCore.ClientData
    local hasTable = CD and CD.Info and CD.Info("permanentEnchants") ~= nil
    out("Client-Tabelle der dauerhaften Verzauberungen", hasTable and CD.SourceText("permanentEnchants")
        or "fehlt – es gilt die Liste ENCHANTABLE")
    local units = { "player" }
    local inspected = InspectFrame and InspectFrame.unit
    if type(inspected) == "string" and not ezCore.IsSecret(inspected) then units[#units + 1] = inspected end
    local slots = ezCore.EquipSlots
    for _, unit in ipairs(units) do
        for _, entry in ipairs(slots and slots.LIST or {}) do
            local slot = entry.slot
            local link = not Skipped(slot) and ns.Plain(ns.Call(GetInventoryItemLink, unit, slot)) or nil
            if type(link) == "string" and link ~= "" then
                local classID, subClassID, equipLoc = ezCore.ItemClass(link)
                local byClient, recipes = Char.EnchantableByClient(link)
                local rule = EnchantRule(slot)
                out(("%s, Platz %d: Art %s, Unterart %s, %s = Platz %s; Rezepte laut Client %s; Liste %s; Verzauberung im Link %s; "
                    .. "Zeichen"):format(unit, slot, Text(classID), Text(subClassID), Text(equipLoc), Text(Char.InvType(link)),
                    byClient == nil and "unbekannt" or tostring(#recipes), Text(rule or "kein Platz"), Text(Char.EnchantID(link))),
                    Char.EnchantMissingFor(unit, slot, link) and "ja" or "nein")
                local values = unit == "player" and Char.EnchantValuesText(link, equipLoc) or nil
                if values then out(("%s, Platz %d: Werte der Verzauberung laut Client"):format(unit, slot), values) end
            end
        end
    end
end

-- Spielprüfung „verzauberer“ (15.12.2026, P4-ezGear-02; Diagnose, nur deutsch): je verzauberbarem angelegten Platz des
-- Spielers die passenden Rezepte laut Client-Tabelle, wer sie laut Rezept-Wissen kennt (Knowledge.Crafters) und – als
-- Probe, dass die Nummern der Tabelle die Nummern des Rezept-Wissens sind – wie viele davon der gespielte Charakter laut
-- Knowledge.KnowsRecipe (Berufsfenster bzw. Zauberbuch) kennt. Stimmen beide Zahlen für dich, passt der Schnitt. Liest nur.
-- Je Platz zwei Zeilen: die Kenner (ohne Vergleich) und die Probe als Zahl gegen Zahl, damit out „ – passt“ bzw.
-- „ – erwartet: n“ anhängt (Review: vorher stand ein Satz als Wert, der Vergleich schlug immer fehl).
function Char.CheckEnchanters(out)
    local K = ezCore.Knowledge
    local me = ezCore.charKey
    local slots = ezCore.EquipSlots
    local n = 0
    for _, entry in ipairs(slots and slots.LIST or {}) do
        local slot = entry.slot
        local link = not Skipped(slot) and ns.Plain(ns.Call(GetInventoryItemLink, "player", slot)) or nil
        local can, recipes = false, nil
        if type(link) == "string" and link ~= "" then can, recipes = Char.EnchantableByClient(link) end
        if can and type(recipes) == "table" then
            n = n + 1
            local info = Char.Enchanters(link) or { keys = {}, known = {} }
            local names = {}
            for _, key in ipairs(info.keys) do
                names[#names + 1] = ("%s (%d)"):format(ezCore.CharName(ezCore.Char(key), key), info.known[key] or 0)
            end
            local probe = 0
            for _, recipe in ipairs(recipes) do
                if K and type(K.KnowsRecipe) == "function" and K.KnowsRecipe(recipe) then probe = probe + 1 end
            end
            out(("Platz %d: %d Rezepte laut Client; kennen laut Rezept-Wissen"):format(slot, #recipes),
                #names > 0 and table.concat(names, ", ") or "keiner")
            out(("Platz %d: davon kennst du laut Rezept-Wissen (Probe: laut Berufsfenster/Zauberbuch)"):format(slot),
                info.known[me] or 0, probe)
        end
    end
    out("verzauberbare Plätze mit Gegenstand", n)
end

if ezCore.Debug and ezCore.Debug.AddCheck then
    ezCore.Debug.AddCheck("verzauberer", {
        owner = "ezGear",
        title = "Wer kann verzaubern: Rezepte laut Client-Tabellen je Platz, ihre Kenner und deine Probe der Rezeptnummern",
        combat = true,
        run = function(out) Char.CheckEnchanters(out) end,
    })
    ezCore.Debug.AddCheck("verzauberung", {
        owner = "ezGear",
        title = "Verzauberung fehlt: verzauberbar laut Client-Tabellen je angelegtem Platz (auch beim Betrachten)",
        combat = true,
        run = function(out) Char.CheckEnchants(out) end,
    })
end
