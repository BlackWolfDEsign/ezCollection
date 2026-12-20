local ADDON, ns = ...
local Core = ezCore
local L = ns.L
local Traits = ns.Traits

--[[
    Auswirkungen der gewählten Talente bzw. Vermächtnis-Vorteile (Punkt 8, Wunsch des Nutzers).

    Alles kommt aus dem Client: Name und Text des aktuellen Rangs über Traits.Entry (C_Traits.GetTraitDescription bzw.
    die Beschreibung des Zaubers). ezTalent erfindet keine Texte; die Werte oben im Seitenteil (Krit., Ausdauer …)
    zählt es nur aus diesen Texten zusammen (Abschnitt „Werte“ unten, Wunsch des Nutzers vom 19.11.2026).

    Gliederung nach dem veränderten Zauber:
      1. Der Eintrag ersetzt einen Zauber (Definition overriddenSpellID) → dieser Zauber
      2. Der Text nennt einen Zauber aus dem eigenen Zauberbuch (längster Name zuerst, nie der eigene Name des Talents)
      3. sonst „Allgemein“
    In der Vorschau (gestaffelte Änderungen) bekommt jede Zeile ihren Zustand: neu, entfällt, Rang geändert
    („vorher → nachher“, beide Texte aus dem Client) – bestätigter Rang gegen den Rang der Vorschau.
    Schwellen und Stufe (TL-09): Nennt der Client Bedingungen eines Knotens (Traits.Needs), steht je Bedingung eine
    Zeile „Voraussetzung: … – erfüllt | fehlt noch“ darunter (z. B. die Schwellen der Vermächtnis-Vorteile).

    Zeile „verändert durch: …“ im Zauber-Tooltip: über ezCores Tooltip-Pipeline für Zauber (Core.Tooltip.AddSpellSection,
    seit ezCore 1.12, Welle 6; TL-21). Angemeldet wird einmal beim Laden unter dem Schlüssel „ezTalent.modifiers“ –
    ezCore ersetzt einen gleichnamigen Abschnitt, die Zeile steht also auch nach /reload nur einmal. Fehlt der Dienst
    (älteres ezCore), bleibt die Zeile aus und /ezt status sagt es.
]]

local Effects = {}
ns.Effects = Effects

---------------------------------------------------------------------------
-- Zaubernamen aus dem eigenen Zauberbuch (ezCore.Spells), längste zuerst
---------------------------------------------------------------------------

local knownNames

function Effects.KnownNames()
    if knownNames then return knownNames end
    local names = {}
    local spells = Core.Spells
    if spells and spells.ForEachKnown then
        pcall(spells.ForEachKnown, function(entry)
            if type(entry) == "table" and type(entry.name) == "string" then names[#names + 1] = entry.name end
        end)
    end
    table.sort(names, function(a, b)
        if #a ~= #b then return #a > #b end
        return a < b
    end)
    knownNames = names
    return names
end

function Effects.ForgetNames() knownNames = nil end

-- Welchen Zauber verändert der Text? names: Liste, längste zuerst. → Name oder nil (liest ezCore, Core.EffectText)
function Effects.TargetOf(text, ownName, names) return Core.EffectText.TargetOf(text, ownName, names) end

-- → Name, true wenn der Eintrag den Zauber ersetzt (overriddenSpellID: alles im Text gilt diesem Zauber)
local function Target(entry, names)
    if entry.overridden then
        local name = Core.SpellName(entry.overridden)
        if name then return name, true end
    end
    return Effects.TargetOf(entry.text, entry.name, names), nil
end

---------------------------------------------------------------------------
-- Einträge sammeln
---------------------------------------------------------------------------

-- Gewählte Knoten einer Konfiguration: { { nodeID, name, icon, rank, before, max, text, textBefore, target, state,
--   needs = { { text, met } } (Schwellen und Stufe laut Client, sonst nil) } }
-- state: "same" | "new" (nur in der Vorschau) | "removed" (bestätigt, in der Vorschau weg) | "changed" (Rang anders)
function Effects.Collect(configID, treeID)
    local items, names = {}, Effects.KnownNames()
    for _, node in ipairs(Traits.Nodes(configID, treeID)) do
        local now, before = node.current or 0, node.active or 0
        if (now > 0 or before > 0) and node.entry then
            local entry = Traits.Entry(configID, node.entry, now > 0 and now or before)
            if entry then
                local item = { nodeID = node.id, name = entry.name or ("#" .. node.id), icon = entry.icon,
                    rank = now, before = before, max = node.max, text = entry.text, spellID = entry.spellID }
                if now == before then
                    item.state = "same"
                elseif before == 0 then
                    item.state = "new"
                elseif now == 0 then
                    item.state = "removed"
                else
                    item.state = "changed"
                    local old = Traits.Entry(configID, node.entry, before)
                    item.textBefore = old and old.text or nil
                end
                item.target, item.override = Target(entry, names)
                item.needs = Traits.Needs(configID, treeID, node)     -- Schwellen, Stufe (TL-09); leer ohne Angaben
                if #item.needs == 0 then item.needs = nil end
                items[#items + 1] = item
            end
        end
    end
    return items
end

-- Nach Ziel gegliedert: { { target = Name | nil (Allgemein), title, items } }, Zauber alphabetisch, „Allgemein“ zuletzt.
function Effects.Grouped(items)
    local byTarget, list, general = {}, {}, nil
    for _, item in ipairs(items or {}) do
        local key = item.target
        if key then
            if not byTarget[key] then
                byTarget[key] = { target = key, title = key, items = {} }
                list[#list + 1] = byTarget[key]
            end
            table.insert(byTarget[key].items, item)
        else
            general = general or { target = nil, title = L.EFFECTS_GENERAL, items = {} }
            table.insert(general.items, item)
        end
    end
    table.sort(list, function(a, b) return a.title:lower() < b.title:lower() end)
    if general then list[#list + 1] = general end
    for _, group in ipairs(list) do
        table.sort(group.items, function(a, b) return a.name:lower() < b.name:lower() end)
    end
    return list
end

-- Zahl der Änderungen in der Vorschau: neu, entfällt, geändert.
function Effects.Changes(items)
    local new, removed, changed = 0, 0, 0
    for _, item in ipairs(items or {}) do
        if item.state == "new" then new = new + 1
        elseif item.state == "removed" then removed = removed + 1
        elseif item.state == "changed" then changed = changed + 1 end
    end
    return new, removed, changed
end

-- Rang als Text: „2/3“, in der Vorschau „1 → 2/3“.
function Effects.RankText(item)
    if item.state == "changed" or item.state == "new" or item.state == "removed" then
        return L.EFFECTS_RANK_CHANGE:format(item.before or 0, item.rank or 0, item.max or 1)
    end
    return L.EFFECTS_RANK:format(item.rank or 0, item.max or 1)
end

---------------------------------------------------------------------------
-- „verändert durch“: Zauber → Talente (aus der Klassen-Konfiguration, bestätigt und Vorschau)
---------------------------------------------------------------------------

local index, dirty = {}, true
local learned, learnedLang   -- Zwischenspeicher von Effects.Learned (unten) und seine Sprache, vergessen wie der Index

function Effects.MarkDirty()
    dirty = true
    learned = nil
end

function Effects.BuildIndex()
    index = {}
    local configID = Traits.ClassConfigID()
    local treeID = Traits.TreeOfConfig(configID)
    if configID and treeID then
        for _, item in ipairs(Effects.Collect(configID, treeID)) do
            if item.target and item.rank > 0 then
                index[item.target] = index[item.target] or {}
                table.insert(index[item.target], item)
            end
        end
    end
    dirty = false
    return index
end

-- Talente, die einen Zauber verändern: Liste der Einträge (Name, Rang …), leer wenn keine.
function Effects.ModifiersOf(spell)
    local name = type(spell) == "number" and Core.SpellName(spell) or spell
    if type(name) ~= "string" then return {} end
    if dirty then Effects.BuildIndex() end
    return index[name] or {}
end

-- Text der Tooltip-Zeile oder nil.
function Effects.TooltipText(spell)
    local list = Effects.ModifiersOf(spell)
    if #list == 0 then return nil end
    local parts = {}
    for i, item in ipairs(list) do parts[i] = item.name .. " (" .. L.EFFECTS_RANK:format(item.rank, item.max) .. ")" end
    return L.EFFECTS_TOOLTIP:format(table.concat(parts, ", "))
end

local tooltipRegistered = false

function Effects.TooltipReady() return tooltipRegistered end

-- Anmeldung an ezCores Zauber-Tooltip (defensiv: fehlt der Dienst, bleibt die Zeile aus).
function Effects.RegisterTooltip()
    if tooltipRegistered then return true end
    local tooltip = Core.Tooltip
    if not (tooltip and type(tooltip.AddSpellSection) == "function") then return false end
    local ok = pcall(tooltip.AddSpellSection, "ezTalent.modifiers", 60, function(tip, spellID)
        -- fest an (Einstellungs-Prüfung 19.11.2026, Nr. 40): reine Hilfe, kein Schalter mehr
        if Core.IsSecret(spellID) then return end
        local text = Effects.TooltipText(spellID)
        if not (text and tip and tip.AddLine) then return end
        -- ezCores einer Trenner (S-1811-Tooltipabstand, Spielbefund 18.11.2026): Leerzeile vor der Zeile, nie zwei
        if type(tooltip.Gap) == "function" then tooltip.Gap(tip) end
        Core.TipLine(tip, text, "blue", true)   -- Rolle statt Farbzahlen (T9-6)
    end, ADDON)
    tooltipRegistered = ok
    return ok
end

ns.OnReady(function()
    Effects.RegisterTooltip()
    for _, event in ipairs({ "TRAIT_CONFIG_UPDATED", "TRAIT_NODE_CHANGED", "TRAIT_TREE_CHANGED",
        "ACTIVE_COMBAT_CONFIG_CHANGED", "PLAYER_TALENT_UPDATE" }) do
        ns.On(event, Effects.MarkDirty)
    end
    ns.On("SPELLS_CHANGED", function()
        Effects.ForgetNames()
        Effects.MarkDirty()
    end)
end)

---------------------------------------------------------------------------
-- Werte (Wunsch des Nutzers vom 19.11.2026: „bei talente auswirkungen, soll das die auswirkungen auf die stats zeigen
-- und am besten möglich sein vorlagen damit zu vergleichen“)
---------------------------------------------------------------------------

--[[
    Quelle (Leitlinie 11): der Text des aktuellen Rangs, den der Client liefert (Traits.Entry: C_Traits.GetTraitDescription
    bzw. die Beschreibung des Zaubers) – derselbe Text, den Blizzards Talent-Tooltip zeigt. Ein Addon kann die Wirkungen
    eines Talents nicht als Zahlen abfragen; ezTalent liest deshalb nur Sätze der Form „Erhöht … um 3 %“ bzw.
    „Increases … by 3%“ und ordnet das Stichwort einem Wert zu (Effects.STATS, je Sprache des Clients). Ausgelassen wird:
      * ein Talent, das einen bestimmten Zauber verändert (item.target – der gehört unter dessen Überschrift unten),
      * ein Satz mit Bedingung oder anderem Bezug (Kosten, Abklingzeit, Dauer, Bedrohung, „nachdem“, „wenn“ …),
      * ein Satz ohne Zahl hinter „um“ bzw. „by“.
    Gleiche Werte gleicher Einheit werden zusammengezählt (Ränge stecken schon im Text des Rangs). Erkannt heißt nicht
    geprüft: Die Anzeige sagt, wie viele Talente erkannt wurden, und alle Texte stehen weiter darunter.
]]

-- Werte und Umrechnungen aus Texten liest ezCore (Core.EffectText, Wissen/EffectText.lua; Gesamtplan „Wirkung auf dich
-- vollständig“ vom 30.11.2026, Paket 1). Die Namen hier bleiben (Leitlinie 8) und nennen dieselben Tabellen.
local Text = Core.EffectText
Effects.STATS = Text.STATS
Effects.STAT_VERB = Text.STAT_VERB
Effects.STAT_SKIP = Text.STAT_SKIP
Effects.STAT_ALONE = Text.STAT_ALONE
Effects.STAT_COVERED = Text.STAT_COVERED
Effects.STAT_NUMBER = Text.STAT_NUMBER
Effects.STAT_THOUSANDS = Text.STAT_THOUSANDS

local function Lang() return Text.Lang() end

function Effects.Normalize(text, lang) return Text.Normalize(text, lang) end
function Effects.StatsFromText(text, lang) return Text.StatsFromText(text, lang) end

-- Ist der Zauber eines Talents passiv? Aktive Fähigkeiten (C_Spell.IsSpellPassive = false) wirken nur zeitweise und zählen
-- nicht (Paket 6; die Gegenprüfung tools/effekt_pruefung.lua liest dasselbe aus SpellMisc). Unbekannt heißt passiv.
local function Passive(spellID)
    local api = rawget(_G, "C_Spell")
    local fn = type(api) == "table" and api.IsSpellPassive
    if not (Core.Num(spellID) and type(fn) == "function") then return true end
    local ok, passive = pcall(fn, spellID)
    if not ok or Core.IsSecret(passive) then return true end
    return passive ~= false
end

-- Gestalten der Gestaltleiste (ezCore Spells.FormNames) – je Aufruf neu gelesen, sie ändern sich mit dem Lernen
local function FormNames()
    local spells = Core.Spells
    if not (spells and spells.FormNames) then return {} end
    local ok, list = pcall(spells.FormNames)
    return ok and type(list) == "table" and list or {}
end

-- Angaben für Core.EffectText.TalentEffects zu einem Eintrag (Effects.Collect): Zauberbuch-Namen, eigener Name, ersetzter
-- Zauber, aktiv, Gestalten (Paket 6). forms (frei): schon gelesene Gestalten.
function Effects.TalentOpts(item, forms)
    return { names = Effects.KnownNames(), ownName = item.name, target = item.override and item.target or nil,
        active = not Passive(item.spellID), forms = forms or FormNames() }
end

-- Klasse und Unterklasse der Teile in Waffenhand, Schildhand und Fernkampf (ezCore HandItem, ItemClass) für
-- Core.EffectText.ConditionHolds → { mh, oh, ranged = { classID, subClassID } } (leere oder unbekannte Hand fehlt)
local HANDS = { mh = "main", oh = "off", ranged = "ranged" }
function Effects.HandFacts()
    local hands = {}
    if type(Core.HandItem) ~= "function" or type(Core.ItemClass) ~= "function" then return hands end
    for key, hand in pairs(HANDS) do
        local item = Core.HandItem(hand)
        local classID, subClassID
        if item then classID, subClassID = Core.ItemClass(item) end
        if classID then hands[key] = { classID = classID, subClassID = subClassID } end
    end
    return hands
end

-- Rückfall auf die Client-Tabelle (Paket 6 des Plans „Eine Zielverteilung, jede Wirkungsart“, 02.12.2026; Leitlinie 11):
-- die Wirkungen eines Talents laut Auren (ezCore ClientData.TalentAuras, erzeugt aus den Client-Tabellen des Builds),
-- deren Schlüssel der Text nicht nennt – ein Satz, den ezCore nicht erkennt, ein Client in einer anderen Sprache, ein
-- Text, der noch fehlt. Der Text geht vor (er trägt Hotfixes): Nennt er einen Wert allgemein, nur bedingt (Gestalt,
-- Waffenart; Waffenschaden grenzt Schaden und Schildhand ein) oder nur für einen Zauber, zählt die Tabelle für diesen
-- Schlüssel nicht. Das ist strenger als die Gegenprüfung tools/effekt_pruefung.lua (M.Compare): Dort ersetzt ein Wert
-- nur für einen Zauber keinen allgemeinen, und nur ein Wert mit Bedingung grenzt ein; hier verhindert beides, dass ein
-- Wert doppelt zählt. Werte mit Bedingung (Waffe, Gestalt, Begleiter, einzelne Zauber oder Schulen) liefert die Tabelle
-- nie als Wert, nur als Art „cond“ (tools/wago.lua M.TalentAuras, Review Paket 6); die Art entfällt, sobald der Text eine
-- Bedingung oder einen Zauber liest (dann rechnet ezGear mit dem Text). r: Ergebnis von Core.EffectText.TalentEffects
-- für den Text desselben Rangs (nil: kein Text). Aktive Fähigkeiten stehen nicht in der Tabelle (wirken nur zeitweise).
-- → { stats = { { key, percent, value } }, conv = { { from, to, pct } },
--     kinds = { "text" | "proc" | "unrated" | "cond" … } } | nil
function Effects.TableExtra(item, rank, r)
    local CD = Core.ClientData
    local spell = type(item) == "table" and Core.Num(item.spellID) or nil
    local aura = spell and CD and type(CD.TalentAuras) == "function" and CD.TalentAuras(spell, rank) or nil
    if type(aura) ~= "table" then return nil end
    local function Id(key, percent) return tostring(key) .. (percent and "%" or "") end
    local named, convNamed, readsCondition = {}, {}, false
    if type(r) == "table" then
        for _, list in ipairs({ r.conditional, r.targeted, r.critDamage }) do
            readsCondition = readsCondition or (type(list) == "table" and #list > 0)
        end
        for _, list in ipairs({ r.general, r.targeted, r.conditional }) do
            for _, s in ipairs(type(list) == "table" and list or {}) do
                named[Id(s.key, s.percent)] = true
                -- Waffenschaden deckt Schaden und Schildhand (Core.EffectText.COVERS, eine Stelle mit der Gegenprüfung)
                for _, key in ipairs(Text.COVERS and Text.COVERS[s.key] or {}) do named[Id(key, s.percent)] = true end
            end
        end
        for _, c in ipairs(type(r.conv) == "table" and r.conv or {}) do convNamed[tostring(c.from) .. ">" .. tostring(c.to)] = true end
    end
    local out = { stats = {}, conv = {}, kinds = {} }
    for _, kind in ipairs(aura.kinds or {}) do
        if not (kind == "cond" and readsCondition) then out.kinds[#out.kinds + 1] = kind end
    end
    for _, s in ipairs(aura.stats or {}) do
        if not named[Id(s.key, s.percent)] then out.stats[#out.stats + 1] = s end
    end
    for _, c in ipairs(aura.conv or {}) do
        if not convNamed[tostring(c.from) .. ">" .. tostring(c.to)] then out.conv[#out.conv + 1] = c end
    end
    return out
end

-- Werte einer Liste von Einträgen (Effects.Collect bzw. Effects.PlanItems) zusammengezählt – je Talent, was
-- Core.EffectText.TalentEffects allgemein liest, dazu die Teile für eine Gestalt oder Waffenart, solange ihre Bedingung
-- gilt (Core.EffectText.ConditionHolds: Gestalt aktiv, Waffe bzw. Schild angelegt; Nutzer am 30.11.2026: „Ja,
-- umsetzen“). Nicht: Teile für einen Zauber, eine Schule oder Gruppe, Schaden mit einer Waffenart (weaponDamage) und
-- aktive Fähigkeiten (Paket 6). Heilung „Eurer Heilzauber“ mit Bedingung zählt wie ohne Bedingung als Heilung allgemein.
-- opts (frei): conditions = false – Teile mit Bedingung nie (Advice.Facts: die Rangfolge der Vorlagen hängt nicht am
-- jetzigen Stand).
-- Seit Paket 6 (02.12.2026) zählen die Werte laut Client-Tabelle, die der Text nicht nennt (Effects.TableExtra), mit.
-- → { [key .. "%"/""] = { key, value, percent } }, Zahl der Talente mit gezähltem Wert (laut Text), Zahl der gewählten
--   Talente, { fromTable = { { name, key, percent, value } } (laut Client-Tabelle), unrated = { { name, kind } } (Talente
--   mit Wirkung ohne Wert: text, proc, unrated) }
function Effects.StatTotals(items, lang, opts)
    local withConditions = not (type(opts) == "table" and opts.conditions == false)
    local totals, recognised, general = {}, 0, 0
    local info = { fromTable = {}, unrated = {} }
    local forms, hands = FormNames(), nil
    local function Add(stat)
        local id = stat.key .. (stat.percent and "%" or "")
        local sum = totals[id] or { key = stat.key, value = 0, percent = stat.percent }
        sum.value = sum.value + stat.value
        totals[id] = sum
    end
    for _, item in ipairs(items or {}) do
        if (item.rank or 0) > 0 and item.state ~= "removed" then
            general = general + 1
            -- ohne Sätze mit Umrechnung („30% Eurer Intelligenz“ ist kein Prozent auf die Intelligenz; 30.11.2026)
            local r = Text.TalentEffects(item.text, lang, Effects.TalentOpts(item, forms))
            local counted = #r.general
            for _, stat in ipairs(r.general) do Add(stat) end
            local hasText = not Core.IsSecret(item.text) and type(item.text) == "string" and item.text ~= ""
            local extra = Effects.TableExtra(item, item.rank, hasText and r or nil)
            local name = not Core.IsSecret(item.name) and type(item.name) == "string" and item.name or nil
            for _, stat in ipairs(extra and extra.stats or {}) do
                Add(stat)
                if name then
                    info.fromTable[#info.fromTable + 1] = { name = name, key = stat.key, percent = stat.percent,
                        value = stat.value }
                end
            end
            for _, kind in ipairs(name and extra and extra.kinds or {}) do
                info.unrated[#info.unrated + 1] = { name = name, kind = kind }
            end
            for _, stat in ipairs(withConditions and r.conditional or {}) do
                local healing = stat.key == "healing" and stat.category == "healingSpells"
                if stat.key ~= "weaponDamage" and not (stat.target or stat.school or (stat.category and not healing)) then
                    hands = hands or Effects.HandFacts()
                    if Text.ConditionHolds(stat, hands) then
                        counted = counted + 1
                        Add(stat)
                    end
                end
            end
            if counted > 0 then recognised = recognised + 1 end
        end
    end
    return totals, recognised, general, info
end

---------------------------------------------------------------------------
-- Gelernte Talente für ezGears Bewertung (Nutzer am 30.11.2026: „jede klasse brauch andere attribute und attribute
-- können je klasse andere auswirkung haben“; auf die Frage nach den zwei Lücken: „Ja, beide schließen“)
---------------------------------------------------------------------------

--[[
    Quelle wie oben: die Texte der bestätigten Ränge aus dem Client (Effects.Collect). Zwei Arten zählen für ezGear:
      * Prozente auf Grundwerte („Erhöht Eure Stärke um 10%“, Effects.StatsFromText): Ein Punkt Stärke vom Gegenstand
        zählt dann 1,1-fach.
      * Umrechnungen („Erhöht Euren Zauberschaden um einen Betrag, der bis zu 60% Eurer Intelligenz entspricht“,
        Effects.ConversionsFromText): Ein Punkt Intelligenz bringt dann 0,6 Zauberschaden. Laut den Zauber-Effekten des
        Builds 1.60.1.71037 (wago.tools, Produkt wowf: Spell, SpellEffect mit den Auren 174, 175 und 268) gibt es fünf
        solche Talente: Paladin „Champion des Lichts“ (Zauberschaden aus Intelligenz), Priester „Geistige Führung“
        (Heilung und Zauberschaden aus Willenskraft), Schamane „Geistige Schnelligkeit“ (Zauberschaden und Heilung aus
        Intelligenz), Druide „Instinkt der Natur“ (Heilung aus Intelligenz), Magier „Arkane Widerstandsfähigkeit“
        (Rüstung aus Intelligenz).
    Ein Satz mit Umrechnung („Zahl % Eurer Intelligenz“) zählt nie als Prozent auf einen Wert, auch wenn sein Ziel
    unbekannt ist; andere Sätze desselben Talents zählen weiter (Review 30.11.2026). Ein Talent mit Zauberbezug zählt nur
    mit Umrechnungen, deren Satzstück den Zauber nicht nennt. Liefert der Client für ein gelerntes Talent keinen Text
    (Zauberdaten nach dem Einloggen oft noch nicht geladen), zählt es „unread“, und das Ergebnis wird nicht gemerkt –
    ezGear liest später noch einmal und nimmt bis dahin für die Werte, die sonst niemand nennt, die Verteilung.
]]
-- Umrechnungen liest ezCore (Core.EffectText, oben); die Namen bleiben als Weiterleitungen
Effects.CONV_FROM = Text.CONV_FROM
Effects.CONV_OF = Text.CONV_OF
Effects.CONV_TO = Text.CONV_TO
Effects.CONV_SKIP = Text.CONV_SKIP

function Effects.ConversionsFromText(text, lang, spell) return Text.ConversionsFromText(text, lang, spell) end
function Effects.WithoutConversions(text, lang) return Text.WithoutConversions(text, lang) end

-- Einträge (Effects.Collect) des Klassenbaums, dann der Vermächtnis-Bäume (im Build 1.60.1.71037 ohne Wert-Auren – laut
-- tools/effekt_pruefung.lua, „anderer-baum“ –, gelesen wird trotzdem, damit ein späterer Build nicht still fehlt) →
-- Liste, Zahl der gelesenen Vermächtnis-Bäume. Eine Stelle für Effects.Learned und die Spielprüfung „gelernt“.
function Effects.LearnedItems(configID, treeID)
    local items, legacy = {}, 0
    for _, item in ipairs(Effects.Collect(configID, treeID)) do items[#items + 1] = item end
    for _, tree in ipairs(Traits.LegacyTrees and Traits.LegacyTrees() or {}) do
        local legacyConfig = Traits.LegacyConfigID(tree.treeID)
        if legacyConfig then
            legacy = legacy + 1
            for _, item in ipairs(Effects.Collect(legacyConfig, tree.treeID)) do items[#items + 1] = item end
        end
    end
    return items, legacy
end

-- Gelernte (bestätigte) Talente des Klassenbaums und der Vermächtnis-Bäume (Traits.LegacyTrees) für ezGear, gelesen mit
-- Core.EffectText.TalentEffects (Paket 6; aktive Fähigkeiten zählen nicht) →
--   { stat = { str = 10, … } (Prozent auf die fünf Grundwerte),
--     conv = { { from, to, pct, name } } (Umrechnungen),
--     pct = { [key] = Summe } (allgemeine Prozent-Werte außer den Grundwerten: crit, spellCrit, hit, spellHit, dodge,
--       parry, block, health, mana, armor, speed …),
--     flat = { [key] = Summe } (allgemeine feste Werte: fireRes …, spellPen),
--     targeted = { { key, value, percent, target | school | category, name } } (nur für einen Zauber, eine Schule oder
--       eine Gruppe von Fähigkeiten),
--     conditional = { { key, value, percent, forms = { { name, spell } } | nil, weapons | nil, name } } (nur in einer
--       Gestalt bzw. Haltung oder mit einer Waffenart; key "weaponDamage" = Schaden mit dieser Waffenart),
--     critDamage = { { kind ("phys" | "spell" | "heal" | "any"), value, target, school, category, condition, forms,
--       weapons, name } },
--     names = { Talente, die etwas beitragen }, unread = Zahl gelernter Talente ohne Text,
--     from = { pct = { [key] = { Talentname … } }, flat = { [key] = { … } } } (wer zu pct bzw. flat beiträgt; ezGear
--       nennt Talente ohne Bewertung, Paket 5 des Plans „Eine Zielverteilung, jede Wirkungsart“, 02.12.2026),
--     fromTable = { { name, key, percent, value } } (Werte laut Client-Tabelle, die der Text nicht nennt – Paket 6,
--       Effects.TableExtra; sie stehen auch in stat, pct, flat bzw. conv), unrated = { { name, kind } } (Talente mit
--       Wirkung ohne Wert laut Client-Tabelle: kind "text", "proc" oder "unrated"),
--     legacy = Zahl der gelesenen Vermächtnis-Bäume }
-- | nil (der Client liefert den Klassenbaum noch nicht). Gemerkt in „learned“ (oben bei Effects.MarkDirty) je Sprache
-- bis zur nächsten Änderung, aber nur ohne ungelesenes Talent – dieselbe Tabelle, nicht verändern (nach außen gibt
-- ns.API.LearnedEffects eine Kopie).
function Effects.Learned(lang)
    lang = lang or Lang()
    if learned and learnedLang == lang then return learned end
    local stand = Core.Talents and Core.Talents.Current and Core.Talents.Current()
    if not stand then return nil end
    local configID = Traits.ClassConfigID()
    local treeID = configID and Traits.TreeOfConfig(configID)
    if not (configID and treeID) then return nil end
    -- Schlüssel der Werte (Effects.STATS) → Kurzname, aus Effects.CHARACTER für die fünf Werte von CONV_FROM
    local primary, short = {}, {}
    for _, f in ipairs(Effects.CONV_FROM.en) do primary[f[2]] = true end
    for _, c in ipairs(Effects.CHARACTER) do
        if primary[c.key] then short[c.talent] = c.key end
    end
    local out = { stat = {}, conv = {}, pct = {}, flat = {}, targeted = {}, conditional = {}, critDamage = {}, names = {},
        from = { pct = {}, flat = {} }, fromTable = {}, unrated = {}, unread = 0, legacy = 0 }
    local function From(kind, key, name)
        if Core.IsSecret(name) or type(name) ~= "string" then return end
        local list = out.from[kind][key] or {}
        out.from[kind][key] = list
        for _, n in ipairs(list) do
            if n == name then return end
        end
        list[#list + 1] = name
    end
    local items
    items, out.legacy = Effects.LearnedItems(configID, treeID)
    local forms = FormNames()
    local function Named(list, entry, name)
        entry.name = name
        list[#list + 1] = entry
    end
    -- ein allgemeiner Wert (aus dem Text oder laut Client-Tabelle) in stat, pct bzw. flat
    local function General(s, name)
        local key = s.percent and short[s.key]
        if key then
            out.stat[key] = (out.stat[key] or 0) + s.value
        elseif s.percent then
            out.pct[s.key] = (out.pct[s.key] or 0) + s.value
            From("pct", s.key, name)
        else
            out.flat[s.key] = (out.flat[s.key] or 0) + s.value
            From("flat", s.key, name)
        end
    end
    for _, item in ipairs(items) do
        local rank = item.before or 0
        local text
        if item.state == "changed" then text = item.textBefore else text = item.text end
        if rank > 0 then
            local r
            if Core.IsSecret(text) or type(text) ~= "string" or text == "" then
                out.unread = out.unread + 1
            else
                r = Text.TalentEffects(text, lang, Effects.TalentOpts(item, forms))
                for _, c in ipairs(r.conv) do Named(out.conv, c, item.name) end
                for _, s in ipairs(r.general) do General(s, item.name) end
                for _, s in ipairs(r.targeted) do Named(out.targeted, s, item.name) end
                for _, s in ipairs(r.conditional) do Named(out.conditional, s, item.name) end
                for _, s in ipairs(r.critDamage) do Named(out.critDamage, s, item.name) end
            end
            -- Paket 6: was die Client-Tabelle nennt und der Text nicht (auch ohne Text: er kommt oft erst später)
            local extra = Effects.TableExtra(item, rank, r)
            for _, s in ipairs(extra and extra.stats or {}) do
                General(s, item.name)
                out.fromTable[#out.fromTable + 1] = { name = item.name, key = s.key, percent = s.percent, value = s.value }
            end
            for _, c in ipairs(extra and extra.conv or {}) do
                Named(out.conv, { from = c.from, to = c.to, pct = c.pct }, item.name)
                out.fromTable[#out.fromTable + 1] = { name = item.name, key = c.to, conv = c.from, value = c.pct }
            end
            for _, kind in ipairs(extra and extra.kinds or {}) do
                out.unrated[#out.unrated + 1] = { name = item.name, kind = kind }
            end
            local any = r and (#r.conv + #r.general + #r.targeted + #r.conditional + #r.critDamage > 0)
            if any or (extra and #extra.stats + #extra.conv > 0) then out.names[#out.names + 1] = item.name end
        end
    end
    table.sort(out.names)
    if out.unread == 0 then learned, learnedLang = out, lang end
    return out
end

-- Einträge, wie sie ein Plan (Vorlage, Vorauswahl) setzen würde: Text des Rangs aus dem Client wie bei Collect.
function Effects.PlanItems(configID, treeID, plan)
    local items, names = {}, Effects.KnownNames()
    local nodes = type(plan) == "table" and type(plan.tpl) == "table" and plan.tpl.nodes
    if type(nodes) ~= "table" then return items end
    for _, node in ipairs(Traits.Nodes(configID, treeID)) do
        local rank = tonumber(nodes[node.id] or nodes[tostring(node.id)]) or 0
        local entryID = rank > 0 and ns.Plan and ns.Plan.EntryOf(plan, node) or nil
        local entry = entryID and Traits.Entry(configID, entryID, rank)
        if entry then
            local item = { nodeID = node.id, name = entry.name or ("#" .. node.id), rank = rank, max = node.max,
                text = entry.text, spellID = entry.spellID, state = "same" }
            item.target, item.override = Target(entry, names)
            items[#items + 1] = item
        end
    end
    return items
end

-- Werte in der Reihenfolge von Effects.STATS: { { key, percent, now, other, diff } } – other/diff nur mit Vergleich.
function Effects.CompareStats(now, other)
    local rows, seen = {}, {}
    local function Add(id, stat)
        if seen[id] then return end
        seen[id] = true
        local a = now and now[id] and now[id].value or 0
        local row = { key = stat.key, percent = stat.percent, now = a }
        if other then
            row.other = other[id] and other[id].value or 0
            -- auf 0,01 gerundet (code-reviewer 20.11.2026: 0,2 + 0,1 gegen 0,3 ergab sonst „+0,0 %“ statt „gleich“)
            local diff = row.other - a
            diff = math.floor(diff * 100 + 0.5) / 100
            if math.abs(diff) < 0.005 then diff = 0 end
            row.diff = diff
        end
        rows[#rows + 1] = row
    end
    for _, def in ipairs(Effects.STATS) do
        for _, suffix in ipairs({ "%", "" }) do
            local id = def.key .. suffix
            local stat = (now and now[id]) or (other and other[id])
            if stat then Add(id, stat) end
        end
    end
    -- Werte laut Client-Tabelle, die kein Talenttext nennt (Paket 6, Effects.TableExtra – etwa Wutregeneration): danach,
    -- sortiert, statt still zu fehlen
    local rest = {}
    for _, list in ipairs({ now or {}, other or {} }) do
        for id, stat in pairs(list) do
            if not seen[id] and type(stat) == "table" then rest[id] = stat end
        end
    end
    local ids = {}
    for id in pairs(rest) do ids[#ids + 1] = id end
    table.sort(ids)
    for _, id in ipairs(ids) do Add(id, rest[id]) end
    return rows
end

-- Zahl als „+3 %“ bzw. „+12“ (eine Nachkommastelle nur, wenn nötig; Komma im deutschen Client).
function Effects.StatValue(value, percent, signed)
    value = tonumber(value) or 0
    local text = (value % 1 == 0) and tostring(math.floor(value)) or string.format("%.1f", value)
    if Core.IsGerman() then text = text:gsub("%.", ",") end
    if signed ~= false and value > 0 then text = "+" .. text end
    if percent then text = text .. (Core.IsGerman() and " %" or "%") end
    return text
end

---------------------------------------------------------------------------
-- Charakterwerte: jetzt » mit Vorschau (Spieltest 20.11.2026, Nutzer wörtlich „bei auswirkungen fehlt irgendetwas,
-- character stats und co?“; Entwurf docs/talent-empfehlung.md, Abschnitt 4)
---------------------------------------------------------------------------

--[[
    „Jetzt“ sind die Werte des Charakters aus dem Client (Measure.Stats – wie Blizzards Charakterfenster, mit Ausrüstung
    und Stärkungszaubern; geheime Werte fehlen, Leitlinie 6). „Mit“ ist jetzt plus der Unterschied der Talentwirkungen
    laut Text zwischen dem anderen Baum und dem bestätigten (Effects.StatTotals). Art der Rechnung je Wert:
      chance – Krit., Treffer, Ausweichen …: Prozentpunkte zählen dazu (feste Zahlen gibt es dafür nicht)
      base   – Grundwerte, Leben, Mana, Rüstung, Angriffskraft: Prozent wirken als Faktor auf den Wert ohne den
               Prozent-Anteil der Talente, feste Zahlen zählen dazu
      flat   – Zaubermacht, Heilung: nur feste Zahlen (Prozent auf Zauberschaden ist kein Wert des Charakters)
    Nicht eingerechnet: Folgewerte (Leben aus Ausdauer, Krit. aus Beweglichkeit …).
]]
Effects.CHARACTER = {
    { key = "hp", talent = "health", kind = "base" },
    { key = "mana", talent = "mana", kind = "base" },
}
-- die fünf Grundwerte (Kurzname wie Measure.Stats, Schlüssel der Texte) aus ezCores Schlüsselverzeichnis (Core.EffectKeys;
-- Paket S1 der SSOT/DRY-Prüfung vom 02.12.2026, vorher hier von Hand)
for _, p in ipairs(Core.EffectKeys.PRIMARY) do
    Effects.CHARACTER[#Effects.CHARACTER + 1] = { key = p.short, talent = p.key, kind = "base" }
end
for _, row in ipairs({
    { key = "ap", talent = "attackPower", kind = "base" },
    { key = "rap", talent = "rangedAttackPower", kind = "base" },
    { key = "meleeCrit", talent = "crit", kind = "chance" },
    { key = "rangedCrit", talent = "crit", kind = "chance" },
    { key = "hit", talent = "hit", kind = "chance" },
    { key = "spellPower", talent = "spellDamage", kind = "flat" },
    { key = "healing", talent = "healing", kind = "flat" },
    { key = "spellCrit", talent = "spellCrit", kind = "chance" },
    { key = "spellHit", talent = "spellHit", kind = "chance" },
    { key = "dodge", talent = "dodge", kind = "chance" },
    { key = "parry", talent = "parry", kind = "chance" },
    { key = "block", talent = "block", kind = "chance" },
    { key = "armor", talent = "armor", kind = "base" },
}) do Effects.CHARACTER[#Effects.CHARACTER + 1] = row end

-- Werte der bestätigten Talente (ohne Vorschau): Rang und Text vor den vorgemerkten Punkten (Effects.Collect).
-- → Liste wie Effects.Collect, nur mit dem bestätigten Stand
function Effects.CommittedItems(items)
    local out = {}
    for _, item in ipairs(items or {}) do
        if item.state == "same" or item.state == "removed" then
            -- Name, Zauber und „ersetzt“ mitgeben: TalentOpts erkennt daran aktive Fähigkeiten und ersetzte Zauber wie bei
            -- Collect bzw. PlanItems (Review Paket 6)
            out[#out + 1] = { rank = item.before or item.rank, text = item.text, target = item.target, state = "same",
                name = item.name, spellID = item.spellID, override = item.override }
        elseif item.state == "changed" then
            out[#out + 1] = { rank = item.before, text = item.textBefore or "", target = item.target, state = "same",
                name = item.name, spellID = item.spellID, override = item.override }
        end
    end
    return out
end

-- Summe eines Talentwerts aus Effects.StatTotals (percent: der Prozent-Anteil). → Zahl (0 ohne Eintrag)
function Effects.TotalOf(totals, key, percent)
    local t = totals and totals[key .. (percent and "%" or "")]
    return t and t.value or 0
end

-- stats: Measure.Stats(); before: Effects.StatTotals des bestätigten Baums; after: des anderen Baums (nil = keiner).
-- → { { key, kind, now, with, diff } } in der Reihenfolge von Effects.CHARACTER – nur Werte, die der Client nennt und
-- die nicht 0 sind oder sich ändern
-- all = true: auch Werte, die 0 sind und sich nicht ändern (für den Vergleich zweier Bäume, UI.CharacterLines).
function Effects.CharacterRows(stats, before, after, all)
    local Total, rows = Effects.TotalOf, {}
    for _, def in ipairs(Effects.CHARACTER) do
        local now = type(stats) == "table" and tonumber(stats[def.key]) or nil
        if now then
            local with
            if after then
                if def.kind == "chance" then
                    with = now + Total(after, def.talent, true) - Total(before, def.talent, true)
                elseif def.kind == "flat" then
                    with = now + Total(after, def.talent, false) - Total(before, def.talent, false)
                else
                    local base = now / (1 + Total(before, def.talent, true) / 100) - Total(before, def.talent, false)
                    with = (base + Total(after, def.talent, false)) * (1 + Total(after, def.talent, true) / 100)
                end
            end
            local row = { key = def.key, kind = def.kind, now = now, with = with }
            if with then
                -- Unterschied der angezeigten (gerundeten) Zahlen, damit „jetzt“, „mit“ und „(±)“ zusammenpassen
                local diff
                if def.kind == "chance" then
                    diff = math.floor(with * 100 + 0.5) / 100 - math.floor(now * 100 + 0.5) / 100
                    diff = math.floor(diff * 100 + 0.5) / 100
                else
                    diff = math.floor(with + 0.5) - math.floor(now + 0.5)
                end
                if math.abs(diff) < 0.005 then diff = 0 end
                row.diff = diff
            end
            if all or now ~= 0 or (row.diff or 0) ~= 0 then rows[#rows + 1] = row end
        end
    end
    return rows
end

-- Zahl eines Charakterwerts: Chancen mit zwei Stellen und „%“, sonst ganz. signed: mit Vorzeichen (Unterschied).
function Effects.CharacterValue(value, kind, signed)
    value = tonumber(value) or 0
    local text
    if kind == "chance" then
        text = Core.Percent(value, (value % 1 == 0) and 0 or 2)
    else
        text = Core.Decimal(math.floor(value + 0.5), 0)
    end
    if signed and value > 0 then text = "+" .. text end
    return text
end

-- Schnittstelle für andere Module: Talente, die einen Zauber verändern ({ { name, rank, max, text } }).
function ns.API.ModifiersOf(spell)
    local out = {}
    for i, item in ipairs(Effects.ModifiersOf(spell)) do
        out[i] = { name = item.name, rank = item.rank, max = item.max, text = item.text }
    end
    return out
end

-- Schnittstelle für ezGear (30.11.2026): gelernte Talente als Prozente auf Werte und Umrechnungen (Effects.Learned) –
-- als Kopie | nil (noch nicht lesbar)
function ns.API.LearnedEffects()
    local l = Effects.Learned()
    return l and Core.CopyTable(l) or nil
end

-- Spielprüfungen „gelernt“ und „gestalten“ (03.12.2026, Spielbefund „die run befehle sind zu lang“; ersetzen die zwei
-- /dump-Zeilen in docs/roadmap/ezTalent.md, „Erledigt: Talenttexte vollständig“, Im Spiel prüfen 3 und 4): eine kurze
-- Zusammenfassung statt der langen Ausgabe. Rein lesend, nur außerhalb des Kampfes; gesperrte Namen zählen als „?“ bzw.
-- gar nicht (Leitlinie 6). Ausgabe deutsch (Leitlinie 7, Diagnose).
local CHECK_FIELDS = { "pct", "targeted", "conditional", "critDamage" }
local CHECK_LIST = 6   -- höchstens so viele Namen bzw. Schlüssel je Chatzeile, dann „…“

local function ShortList(list, max)
    local shown = {}
    for i, value in ipairs(list) do
        if i > (max or CHECK_LIST) then
            shown[#shown + 1] = "…"
            break
        end
        shown[#shown + 1] = Core.IsSecret(value) and "?" or tostring(value)
    end
    return table.concat(shown, ", ")
end

-- 0 bzw. „Anzahl (Name, Name …)“
local function Counted(list)
    if #list == 0 then return 0 end
    return #list .. " (" .. ShortList(list) .. ")"
end

function Effects.CheckLearned(out)
    local l = ns.API.LearnedEffects()
    if not l then return out("LearnedEffects", "nicht lesbar (der Client liefert den Talentbaum noch nicht)") end
    local missing = {}
    for _, field in ipairs(CHECK_FIELDS) do
        if type(l[field]) ~= "table" then missing[#missing + 1] = field end
    end
    out("Felder " .. table.concat(CHECK_FIELDS, ", "), #missing == 0 and "da" or ("fehlt: " .. table.concat(missing, ", ")),
        "da")
    local names = type(l.names) == "table" and l.names or {}
    out("Talente mit Wirkung", Counted(names))
    local keys = {}
    for key in pairs(type(l.pct) == "table" and l.pct or {}) do keys[#keys + 1] = tostring(key) end
    table.sort(keys)
    out("pct", Counted(keys))
    for _, field in ipairs({ "targeted", "conditional", "critDamage" }) do
        out(field, type(l[field]) == "table" and #l[field] or nil)
    end
    out("ohne Text (unread)", l.unread, 0)
    -- Aktive Fähigkeiten (C_Spell.IsSpellPassive = false, etwa „Verbrennung“) tragen nichts bei
    local named = {}
    for _, name in ipairs(names) do
        if not Core.IsSecret(name) then named[name] = true end
    end
    local configID = Traits.ClassConfigID()
    local treeID = configID and Traits.TreeOfConfig(configID)
    local active, counted = {}, {}
    if configID and treeID then
        for _, item in ipairs((Effects.LearnedItems(configID, treeID))) do
            local name = item.name
            if (Core.Num(item.before) or 0) > 0 and not Passive(item.spellID) and type(name) == "string"
                and not Core.IsSecret(name) then
                active[#active + 1] = name
                if named[name] then counted[#counted + 1] = name end
            end
        end
    end
    out("aktive Fähigkeiten gelernt", Counted(active))
    out("davon mit Wirkung gezählt", Counted(counted), 0)
end

function Effects.CheckForms(out)
    local list = FormNames()
    local names = {}
    for _, form in ipairs(list) do names[#names + 1] = form.name end
    -- eine gesperrte Zahl heißt „gesperrt“ (nicht nil) und wird nie verglichen (Leitlinie 6; Review vom 04.12.2026)
    local bar = Core.Call(rawget(_G, "GetNumShapeshiftForms"))
    local secret = Core.IsSecret(bar)
    if not secret then bar = Core.Num(bar) end
    out("Gestalten auf der Leiste (GetNumShapeshiftForms)", bar)
    out("Gestalten mit Namen (ezCore.Spells.FormNames)", #list, (not secret) and bar or nil)
    out("Namen", #names > 0 and ShortList(names, 10) or "keine")
end

if Core.Debug and Core.Debug.AddCheck then
    Core.Debug.AddCheck("gelernt", {
        owner = ADDON, title = "Gelernte Talente für ezGear (LearnedEffects): Felder, Anzahl, aktive Fähigkeiten",
        run = function(out) Effects.CheckLearned(out) end,
    })
    Core.Debug.AddCheck("gestalten", {
        owner = ADDON, title = "Gestalten der Leiste mit Namen (ezCore.Spells.FormNames)",
        run = function(out) Effects.CheckForms(out) end,
    })
end
