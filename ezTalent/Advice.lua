local _, ns = ...
local Core = ezCore
local L = ns.L
local Traits = ns.Traits
local Templates = ns.Templates
local Plan = ns.Plan
local Optimize = ns.Optimize

--[[
    Empfehlung (Entwurf docs/talent-empfehlung.md, Abschnitt 3) – Wunsch des Nutzers im Spieltest vom 20.11.2026
    (wörtlich): „Kann eztalent auch um eine Empfehlungs"engine" erweitert werden? Sowas wie: "wie willst du spielen?"
    Spilstil oder Auswahlfragen für die passende Talentbaum.“ Dazu „Bewerten“ statt „Prüfen“: der eigene Baum gegen das
    Beste des Modells mit genau denselben Punkten (ns.Optimize).

    Daten (Leitlinie 11): die Verteilungen der Klasse (Templates.Presets – recherchiert und berechnet) mit purpose,
    tree, style (geplant) und computed.weights; die Baumregeln und Talenttexte aus dem Client; aktive Fähigkeiten über
    C_Spell.IsSpellPassive. Nichts aus fremden Addons. Hier steht nur die Rechnung – die Oberfläche baut UI.lua
    (Reiter „Empfehlung“, UI.AdviceLines).

    Antworten je Charakter und Talentgruppe (seit 15.12.2026, Entscheidung des Nutzers „Je Talentgruppe (Empfohlen)“ –
    etwa Gruppe 1 Leveln, Gruppe 2 Dungeon): ezTalentDB.chars[<Charakter>].advice = { groups = { [Talentgruppe] =
    { content, role, tree, survival, buttons, ownPoints } }, groups1512 = true }. Die Antworten aus der Zeit davor
    (direkt in advice) wandern einmal in Gruppe 1 (Advice.MigrateGroups, Merker groups1512).
]]

local Advice = {}
ns.Advice = Advice

-- Fragen in der Reihenfolge der Anzeige; options = "roles" | "trees": hängt von der Klasse ab (Advice.Options).
-- „Wofür?“: die Zwecke aus ezCore (Core.Content, Paket S4 der SSOT/DRY-Prüfung, 03.12.2026; vorher hier von Hand) –
-- dieselben Schlüssel, gespeicherte Antworten bleiben gültig.
Advice.QUESTIONS = {
    { key = "content", options = Core.Content.Keys() },
    { key = "role", options = "roles" },
    { key = "tree", options = "trees" },
    { key = "survival", options = { "survival", "balanced", "damage" } },
    { key = "buttons", options = { "few", "any", "many" } },
}
Advice.ROLES = { "damage", "tank", "healer" }
-- verwandte Zwecke zählen halb (Leveln ≈ Solo, Dungeon ≈ Raid): der andere Zweck derselben Gruppe laut ezCore
-- (Core.Content.Related, Paket S4)
Advice.RELATED = {}
for _, key in ipairs(Core.Content.Keys()) do Advice.RELATED[key] = Core.Content.Related(key) end
-- Punkte je Frage (Entwurf 3.2)
Advice.SCORE = { content = 3, related = 1, role = 4, tree = 3, survival = 2, buttons = 2 }
-- Werte aus den Talenttexten (und laut Client-Tabelle, wo der Text nichts nennt; Effects.StatTotals), die als Überleben
-- zählen (Effects.STATS-Schlüssel; Prozent bzw. Prozentpunkte). Seit Paket 6 des Plans „Eine Zielverteilung, jede
-- Wirkungsart“ (02.12.2026) dazu Blockwert, weniger erlittener Schaden bzw. Zauberschaden und seltener von Distanzangriffen
-- bzw. Zaubern getroffen
Advice.SURVIVAL_STATS = { "stamina", "health", "armor", "dodge", "parry", "block", "blockValue", "damageReduction",
    "spellDamageReduction", "avoidRanged", "avoidSpell" }
-- feste Werte, die als Überleben zählen: Prozentpunkte je Punkt (Verteidigung: je Punkt 0,04 % auf Verfehlen, Ausweichen,
-- Parieren und Blocken – Blizzards Regel aus ezCore, Core.WeaponSkill.PER_POINT, wie ezGear Parts.Defense; Paket S3 vom
-- 03.12.2026, vorher hier 0,16 von Hand). Die 4 – alle vier Chancen zählen gleich – ist ezTalents Annahme.
Advice.SURVIVAL_CHANCES = 4
Advice.SURVIVAL_FLAT = { defense = Advice.SURVIVAL_CHANCES * Core.WeaponSkill.PER_POINT }
-- Werte, die als Schaden zählen (Paket 6): Begründung „Schaden: …“ bei der Antwort „mehr Schaden“
Advice.DAMAGE_STATS = { "damage", "attackPower", "rangedAttackPower", "crit", "hit", "spellDamage", "spellCrit",
    "spellHit", "expertise", "armorPen", "offhand", "attackSpeed" }
-- so viele Werte nennt die Begründung; alle stehen mit Umschalt im Tooltip der Empfehlung (UI.AdviceTip)
Advice.PARTS_SHOWN = 3

-- Namen der Werte, die als Überleben zählen (Advice.SURVIVAL_STATS, dann die festen aus Advice.SURVIVAL_FLAT), aus
-- ezCore (Core.EffectKeys.Name, ohne „(%)“) – der Tooltip der Frage „Überleben oder Schaden“ folgt so der Liste (Prüfung
-- aller Module vom 05.12.2026, P3-ezTalent-08: er nannte sechs Werte, gezählt werden zwölf). → { Name … }
function Advice.SurvivalNames()
    local keys = {}
    for _, key in ipairs(Advice.SURVIVAL_STATS) do keys[#keys + 1] = key end
    local flat = {}
    for key in pairs(Advice.SURVIVAL_FLAT) do flat[#flat + 1] = key end
    table.sort(flat)
    for _, key in ipairs(flat) do keys[#keys + 1] = key end
    local names = {}
    for _, key in ipairs(keys) do
        local name = Core.EffectKeys and Core.EffectKeys.Name(key) or key
        names[#names + 1] = (tostring(name):gsub("%s*%(%%%)$", ""))
    end
    return names
end

-- Tooltip einer Frage des Fragebogens (ADVICE_Q_<key>_TIP); „survival“ setzt die gezählten Werte ein.
function Advice.QuestionTip(key)
    local tip = L["ADVICE_Q_" .. tostring(key) .. "_TIP"]
    if key == "survival" and type(tip) == "string" then return tip:format(table.concat(Advice.SurvivalNames(), ", ")) end
    return tip
end

local function Has(list, value)
    for _, v in ipairs(type(list) == "table" and list or {}) do if v == value then return true end end
    return false
end

---------------------------------------------------------------------------
-- Antworten
---------------------------------------------------------------------------

-- Gespeicherte Spielweise aus der Zeit vor Rechenmodell 3 (Review 20.11.2026): damals trennten Waffe, Gestalt oder
-- Begleiter auch die Grundverteilung ab („1|axe|battle||“). Passt eine solche Antwort zu keiner Verteilung der Klasse
-- mehr, gilt ihr Hauptbaum (die Zahl vorn) – sonst stünde die rohe Kennung im Fragebogen.
function Advice.FixStyleAnswer(store, class)
    local value = type(store) == "table" and store.tree
    if type(value) ~= "string" or not value:find("|", 1, true) then return end
    local base = tonumber(value:match("^(%d+)|" .. Advice.BASE .. "$") or "")
    for _, p in ipairs(Templates.Presets(class)) do
        if Advice.StyleId(p) == value then return end
        -- Antwort der Klassenfrage „Grundverteilung“ (Teil 2): gilt, solange der Hauptbaum Verteilungen hat
        if base and tonumber(p.tree) == base then return end
    end
    store.tree = value:match("^(%d+)|") or nil
end

local fixed = {}        -- je Talentgruppe einmal je Sitzung (Advice.FixStyleAnswer)

-- Felder einer Antwort-Gruppe: die Fragen und der Haken „Auf meine Punkte rechnen“ (Advice.MigrateGroups)
Advice.FIELDS = { "content", "role", "tree", "survival", "buttons", "ownPoints" }

-- Aktive Talentgruppe laut Client (ezCore, Core.Talents.SpecGroup; ohne Antwort 1).
function Advice.Group()
    local talents = Core.Talents
    local group = talents and talents.SpecGroup and tonumber(talents.SpecGroup()) or 1
    return (group and group >= 1) and math.floor(group) or 1
end

-- Einmal je Charakter (Merker groups1512 in advice, ezCores Core.MigrateOnce): Antworten aus der Zeit vor den Gruppen
-- (direkt in advice) wandern nach groups[1] – „alte Antworten einmal in Gruppe 1“ (Entscheidung vom 15.12.2026). Eine
-- schon belegte Gruppe 1 bleibt, wie sie ist. → true, wenn etwas gewandert ist
function Advice.MigrateGroups(root)
    if type(root) ~= "table" then return nil end
    return Core.MigrateOnce(root, "groups1512", function()
        local old, any = {}, false
        for _, key in ipairs(Advice.FIELDS) do
            if root[key] ~= nil then old[key], root[key], any = root[key], nil, true end
        end
        if not any then return false end
        if type(root.groups) ~= "table" then root.groups = {} end
        if type(root.groups[1]) ~= "table" then root.groups[1] = old end
        return true
    end)
end

-- Antworten der aktiven Talentgruppe: ezTalentDB.chars[<Charakter>].advice.groups[<Gruppe>]. create = true legt fehlende
-- Tabellen an. → Tabelle oder nil
function Advice.Store(create)
    local root = ns.CharData("advice", create)
    if not root then return nil end
    Advice.MigrateGroups(root)
    if type(root.groups) ~= "table" then
        if not create then return nil end
        root.groups = {}
    end
    local group = Advice.Group()
    if type(root.groups[group]) ~= "table" then
        if not create then return nil end
        root.groups[group] = {}
    end
    return root.groups[group]
end

function Advice.Answers()
    local store = Advice.Store(false)
    -- erst, wenn Klasse und Verteilungen bekannt sind (sonst würde eine gültige Variante zum Hauptbaum – Review)
    local group = Advice.Group()
    local class = not fixed[group] and store and Core.PlayerClass()
    if class and #Templates.Presets(class) > 0 then
        fixed[group] = true
        Advice.FixStyleAnswer(store, class)
    end
    return store or {}
end

local function Question(key)
    for _, q in ipairs(Advice.QUESTIONS) do if q.key == key then return q end end
    return nil
end

-- key: Frage oder "ownPoints"; value nil löscht die Antwort. Gilt für die aktive Talentgruppe. → true, wenn gemerkt
function Advice.Set(key, value)
    if key ~= "ownPoints" and not Question(key) then return false end
    local store = Advice.Store(value ~= nil)
    if not store then return value == nil end
    store[key] = value
    if ns.Gear then ns.Gear.Changed() end    -- die Empfehlung bestimmt ezGears Gewichtung mit (Gear.lua)
    return true
end

-- Alle Antworten der aktiven Talentgruppe weg (der Haken „Auf meine Punkte rechnen“ bleibt).
function Advice.Reset()
    local store = Advice.Store(false)
    if not store then return end
    for _, q in ipairs(Advice.QUESTIONS) do store[q.key] = nil end
    if ns.Gear then ns.Gear.Changed() end
end

-- Name der aktiven Talentgruppe für die Zeile über dem Fragebogen – nur, wenn der Charakter zwei hat (Blizzards Name
-- „Primär“/„Sekundär“, Roster.SpecName). → Text oder nil
function Advice.GroupLabel()
    local talents = Core.Talents
    local count = talents and talents.NumSpecGroups and tonumber(talents.NumSpecGroups()) or 1
    if not count or count < 2 then return nil end
    local group = Advice.Group()
    return ns.Roster and ns.Roster.SpecName and ns.Roster.SpecName(group) or tostring(group)
end

-- Ist mindestens eine Frage beantwortet?
function Advice.Answered(answers)
    for _, q in ipairs(Advice.QUESTIONS) do
        if (answers or {})[q.key] ~= nil then return true end
    end
    return false
end

---------------------------------------------------------------------------
-- Eigenschaften einer Verteilung
---------------------------------------------------------------------------

-- Ist value eine Antwort auf „Wofür?“ (leveling, solo, dungeon, raid, pvp)?
function Advice.IsContent(value)
    return value ~= nil and Has(Question("content").options, value)
end

-- Name eines Eintrags aus purpose (Advice.Purposes): ein Zweck heißt wie in ezCore (Core.Content.Name; Paket S4,
-- Entscheidung des Nutzers vom 02.12.2026 „Ja, ein Name“ – vorher „Raid“ hier, „Schlachtzug“ in ezGear), eine Rolle
-- (tank, healer, hybrid) wie in der Liste „Vorlagen“ (PRESET_PURPOSE_<Rolle>). Eine Stelle für Empfehlung, Liste
-- „Vorlagen“ und ns.API.Builds. → Text
function Advice.PurposeName(p)
    if p == nil then return "" end
    return Core.Content.Name(p) or L["PRESET_PURPOSE_" .. tostring(p)]
end

-- Zwecke einer Verteilung: purpose, dazu ihr Spielstil (style.key), wenn er ein Zweck ist – die eine Stelle für
-- Empfehlung, ezGear und die Liste „Vorlagen“ (UI.PresetCategory, UI.PresetWhy, UI.PresetTip, UI.PvPNote,
-- UI.PresetGaps, ns.API.Builds). Seit Paket 3 des Plans „Eine Zielverteilung, jede Wirkungsart“ (02.12.2026) leitet
-- tools/talent_sim.lua purpose aus Stil und Rolle ab (Sim.STYLE_PURPOSE, Sim.Purpose); bis dahin standen beide getrennt,
-- und „Schutz (berechnet)“ des Paladins hatte style.key "raid", aber purpose { "tank" } (Spieltest 02.12.2026). Der
-- Stil zählt weiter mit: für Vorauswahlen ohne purpose und ältere Daten. → { Zweck … }
function Advice.Purposes(preset)
    local out = {}
    if type(preset) ~= "table" then return out end
    for _, v in ipairs(type(preset.purpose) == "table" and preset.purpose or {}) do out[#out + 1] = v end
    local key = type(preset.style) == "table" and preset.style.key or nil
    if Advice.IsContent(key) and not Has(out, key) then out[#out + 1] = key end
    return out
end

-- Der eine Zweck einer Verteilung für ezGear (Gegnerstufe, Leveln): ihr Spielstil, wenn er ein Zweck ist (genauer als
-- die Liste – „Vergeltung (berechnet)“ ist für Dungeon und Raid gedacht und rechnet mit Raid), sonst der erste Zweck
-- aus purpose. → Zweck oder nil
function Advice.PurposeContent(preset)
    if type(preset) ~= "table" then return nil end
    local key = type(preset.style) == "table" and preset.style.key or nil
    if Advice.IsContent(key) then return key end
    for _, v in ipairs(type(preset.purpose) == "table" and preset.purpose or {}) do
        if Advice.IsContent(v) then return v end
    end
    return nil
end

-- Rolle: style.role (geplant, docs/talent-empfehlung.md Abschnitt 5), sonst aus purpose („tank“, „healer“, sonst Schaden).
function Advice.Role(preset)
    local style = type(preset) == "table" and type(preset.style) == "table" and preset.style
    if style and Has(Advice.ROLES, style.role) then return style.role end
    if Has(preset and preset.purpose, "tank") then return "tank" end
    if Has(preset and preset.purpose, "healer") then return "healer" end
    return "damage"
end

-- Name eines Talentbaums aus dem Client (Traits.Groups), sonst „Baum n“.
function Advice.TreeName(ctx, tree)
    local groups = type(ctx) == "table" and ctx.configID and Traits.Groups(ctx.configID, ctx.treeID) or {}
    local g = groups[tonumber(tree) or 0]
    if g and g.name and g.name ~= "" then return g.name end
    return L.ADVICE_TREE_N:format(tonumber(tree) or 0)
end

-- Spielweise einer Verteilung als Schlüssel der Antwort. Rechenmodell 3 (gemergt 20.11.2026) gibt jeder Verteilung
-- style = { key, role, range, weapon, form, pet, label }; auch die Grundverteilung trägt weapon/form/pet (etwa
-- pet = "any", form = "battle"). Eine eigene Spielweise ist nur eine Variante mit key "weapon", "pet" oder "ranged"
-- (Advice.STYLE_KEYS) – Zwecke (raid, dungeon, solo, pvp) und „survival“ (Frage „Überleben oder Schaden“) gehören zur
-- Spielweise ihres Hauptbaums. Schlüssel: „2“ bzw. für eine Variante „3|pet|||succubus“ (Hauptbaum|key|Waffe|Gestalt|
-- Begleiter). STYLE_KEYS: die Spielstile mit anderen Annahmen aus tools/talent_sim.lua (M.STYLES ohne die Zwecke).
Advice.STYLE_KEYS = { weapon = true, pet = true, ranged = true, melee = true, lonewolf = true }

-- Legt style eine eigene Spielweise fest?
local function OwnStyle(style)
    return type(style) == "table" and Advice.STYLE_KEYS[style.key or ""] == true
end

function Advice.StyleId(preset)
    local style = type(preset.style) == "table" and preset.style or nil
    local id = tostring(tonumber(preset.tree) or 0)
    if OwnStyle(style) then
        id = id .. "|" .. tostring(style.key) .. "|" .. tostring(style.weapon or "") .. "|" .. tostring(style.form or "")
            .. "|" .. tostring(style.pet or "")
    end
    return id
end

-- Text der Spielweise einer Verteilung: bei einer Variante ihr Name ohne „(berechnet)“ („Treffsicherheit – mit Tier“;
-- style.label beschreibt den Unterschied, Advice.StyleTip), sonst der Name ihres Hauptbaums aus dem Client.
-- Beschreibung der Spielweise (style.label in der Sprache des Clients) oder nil – im Menü der Frage „Spielweise“ als
-- Tooltip, damit z. B. „Treffsicherheit“ verrät, dass die Grundverteilung ohne Tier rechnet (Review 20.11.2026).
function Advice.StyleTip(preset)
    local style = type(preset) == "table" and type(preset.style) == "table" and preset.style or nil
    local label = style and style.label
    if type(label) == "table" then label = Core.IsGerman() and label.de or label.en or label.de end
    return type(label) == "string" and label ~= "" and label or nil
end

function Advice.StyleLabel(ctx, preset)
    if OwnStyle(preset.style) then
        local name = Templates.PresetName(preset):gsub("%s*%([^%)]*%)%s*$", "")
        if name ~= "" then return name end
    end
    return Advice.TreeName(ctx, preset.tree)
end

-- Antworten einer Frage für diese Klasse: { { value, text } }. Rollen und Spielweisen nur, was die Verteilungen hergeben
-- (Spielweise: die der gewählten Rolle).
function Advice.Options(key, ctx, class, answers)
    local q = Question(key)
    if not q then return {} end
    local out = {}
    if q.options == "roles" then
        local have = {}
        for _, p in ipairs(Templates.Presets(class)) do have[Advice.Role(p)] = true end
        for _, role in ipairs(Advice.ROLES) do
            if have[role] then out[#out + 1] = { value = role, text = L["ADVICE_role_" .. role] } end
        end
    elseif q.options == "trees" then
        -- nur die Hauptbäume; was die Verteilungen eines Baums trennt (Begleiter, Waffe, Fernkampf), fragt die
        -- Klassenfrage darunter (Advice.ClassQuestion, Teil 2 vom 15.12.2026; vorher stand es hier als eigene Antwort)
        local seen = {}
        local role = (answers or {}).role
        for i, p in ipairs(Templates.Presets(class)) do
            local id = tostring(tonumber(p.tree) or "")
            if tonumber(p.tree) and not seen[id] and (not role or Advice.Role(p) == role) then
                seen[id] = true
                out[#out + 1] = { value = id, text = Advice.TreeName(ctx, p.tree), tree = tonumber(p.tree), order = i }
            end
        end
        table.sort(out, function(a, b)
            if a.tree ~= b.tree then return a.tree < b.tree end
            return a.order < b.order
        end)
        out[#out + 1] = { value = "any", text = L.ADVICE_tree_any }
    else
        for _, value in ipairs(q.options) do
            -- „Wofür?“: der eine Name des Zwecks aus ezCore (Paket S4), sonst der Text der Frage
            local text = key == "content" and Core.Content.Name(value) or L["ADVICE_" .. key .. "_" .. value]
            out[#out + 1] = { value = value, text = text }
        end
    end
    return out
end

-- Text einer Antwort (nil: unbeantwortet).
function Advice.AnswerText(key, value, ctx, class)
    if value == nil then return nil end
    -- „Hauptbaum“ zeigt den Baum; die Antwort der Klassenfrage steht in ihrer eigenen Zeile (Advice.ClassAnswerText)
    if key == "tree" and Advice.TreeOf(value) then value = tostring(Advice.TreeOf(value)) end
    for _, o in ipairs(Advice.Options(key, ctx, class, Advice.Answers())) do
        if o.value == value then return o.text end
    end
    return tostring(value)
end

local facts = {}        -- [configID:treeID:Schlüssel] = Eigenschaften aus dem Client (Advice.Facts)

-- Was die Talente einer Verteilung im Client bedeuten: Überleben und Schaden laut Talenttext (bzw. Client-Tabelle) und
-- aktive Fähigkeiten.
-- → { survival (Summe der Prozent bzw. Prozentpunkte aus SURVIVAL_STATS und SURVIVAL_FLAT; mit computed.parts: Anteil der
--     Überlebens-Werte in %), survivalAll = { { key, value, percent, weight } } (alle, größte zuerst), survivalParts (die
--     PARTS_SHOWN größten, für die Begründung), damage, damageAll, damageParts (ebenso aus DAMAGE_STATS), buttons (Zahl
--     der aktiven Fähigkeiten oder nil, wenn der Client das nicht sagt), found, total }
function Advice.Facts(preset, ctx)
    if type(preset) ~= "table" or type(ctx) ~= "table" or not ctx.configID then return {} end
    local id = ctx.configID .. ":" .. tostring(ctx.treeID) .. ":" .. tostring(preset.key)
    if facts[id] then return facts[id] end
    local plan = Plan.FromPreset(preset, ctx) or { tpl = { nodes = {}, choices = {} } }
    local out = { survival = 0, survivalParts = {}, survivalAll = {}, damage = 0, damageParts = {}, damageAll = {},
        found = plan.found, total = plan.total }
    local Effects = ns.Effects
    -- ohne Teile mit Bedingung: die Rangfolge hängt nicht an Gestalt oder Schild in diesem Augenblick (der Wert bleibt
    -- in facts bis zum nächsten Laden; Review 30.11.2026)
    local totals = Effects.StatTotals(Effects.PlanItems(ctx.configID, ctx.treeID, plan), nil, { conditions = false })
    -- Prozent zählen wie sie sind, feste Werte mit ihren Prozentpunkten je Punkt (weight); größte zuerst
    local function Collect(keys, flat, all)
        local sum = 0
        for _, key in ipairs(keys) do
            local value = Effects.TotalOf(totals, key, true)
            if value > 0 then
                sum = sum + value
                all[#all + 1] = { key = key, value = value, percent = true, weight = value }
            end
        end
        for key, per in pairs(flat or {}) do
            local value = Effects.TotalOf(totals, key, false)
            if value > 0 then
                sum = sum + value * per
                all[#all + 1] = { key = key, value = value, weight = value * per }
            end
        end
        table.sort(all, function(a, b)
            if a.weight ~= b.weight then return a.weight > b.weight end
            return a.key < b.key
        end)
        return sum
    end
    out.survival = Collect(Advice.SURVIVAL_STATS, Advice.SURVIVAL_FLAT, out.survivalAll)
    out.damage = Collect(Advice.DAMAGE_STATS, nil, out.damageAll)
    for i = 1, math.min(Advice.PARTS_SHOWN, #out.survivalAll) do out.survivalParts[i] = out.survivalAll[i] end
    for i = 1, math.min(Advice.PARTS_SHOWN, #out.damageAll) do out.damageParts[i] = out.damageAll[i] end
    -- geplant: Werte getrennt nach Art (computed.parts) – dann zählt ihr Anteil an Überleben
    local parts = type(preset.computed) == "table" and type(preset.computed.parts) == "table" and preset.computed.parts
    if parts and type(parts.survival) == "table" and (preset.computed.value or 0) > 0 then
        local sum = 0
        for _, t in ipairs(preset.talents or {}) do sum = sum + Optimize.Worth(parts.survival, t.spell, t[2]) end
        out.survival, out.fromParts = sum / preset.computed.value * 100, true
    end
    -- aktive Fähigkeiten: Talente, deren Zauber der Client nicht als passiv kennt
    local spellAPI = rawget(_G, "C_Spell")
    local passive = spellAPI and spellAPI.IsSpellPassive
    if type(passive) == "function" then
        local n, answered = 0, false
        for _, node in ipairs(Traits.Nodes(ctx.configID, ctx.treeID)) do
            local rank = tonumber(plan.tpl.nodes[node.id] or plan.tpl.nodes[tostring(node.id)]) or 0
            local entry = rank > 0 and Plan.EntryOf(plan, node)
            local spell = entry and Traits.EntrySpell(ctx.configID, entry)
            if spell then
                local isPassive = Core.Call(passive, spell)
                if isPassive == false then n = n + 1 end
                if isPassive == true or isPassive == false then answered = true end
            end
        end
        if answered then out.buttons = n end     -- sagt der Client zu keinem Zauber etwas: unbekannt (nil), nicht 0
    end
    facts[id] = out
    return out
end

-- Werte einer Begründung als Text: „Blockwert +30 %, Verteidigung +10“ (Name aus ezCore, Core.EffectKeys.Name – ein Name
-- je Wert, Paket S5; Zahl wie Effects.StatValue)
function Advice.PartsText(parts)
    local out = {}
    for _, part in ipairs(type(parts) == "table" and parts or {}) do
        out[#out + 1] = (Core.EffectKeys.Name(part.key) or tostring(part.key)) .. " "
            .. ns.Effects.StatValue(part.value, part.percent)
    end
    return table.concat(out, ", ")
end

function Advice.Forget()
    facts = {}
    Advice.ForgetBest()
    if Advice.ForgetStats then Advice.ForgetStats() end
end

---------------------------------------------------------------------------
-- Empfehlung
---------------------------------------------------------------------------

-- Rang 0 … 1 eines Werts unter allen (kleinster 0, größter 1; alle gleich: 0,5).
local function Norm(value, low, high)
    if not value or not low or high - low < 1e-9 then return 0.5 end
    return (value - low) / (high - low)
end

-- Passt eine Verteilung zur gewählten Spielweise? Genau dieselbe Spielweise (Advice.StyleId), bei einer Antwort nur
-- mit dem Hauptbaum („2“) jede Verteilung dieses Baums. "any" bzw. keine Antwort: jede.
function Advice.StyleMatches(preset, answer)
    if answer == nil or answer == "any" then return true end
    answer = tostring(answer)
    -- „2|base“ (Klassenfrage, Teil 2): die Verteilungen des Hauptbaums ohne eigene Spielweise
    local base = tonumber(answer:match("^(%d+)|" .. Advice.BASE .. "$") or "")
    if base then return tonumber(preset.tree) == base and not OwnStyle(preset.style) end
    if Advice.StyleId(preset) == answer then return true end
    local n = tonumber(answer)
    return n ~= nil and not answer:find("|", 1, true) and tonumber(preset.tree) == n
end

-- Text einer Antwort zur Spielweise – aus der Antwort, nicht aus der empfohlenen Verteilung (Review 20.11.2026): die
-- Verteilung mit genau dieser Spielweise, bei einer Antwort nur mit dem Hauptbaum dessen Name.
function Advice.StyleAnswerLabel(ctx, class, answer)
    if answer == nil or answer == "any" then return nil end
    answer = tostring(answer)
    local base = tonumber(answer:match("^(%d+)|" .. Advice.BASE .. "$") or "")
    if base then
        local q = Advice.ClassQuestion(ctx, class, { tree = answer })
        local text = q and Advice.ClassAnswerText(q, answer)
        local tree = Advice.TreeName(ctx, base)
        return text and L.ADVICE_CLASS_WITH:format(tree, text) or tree
    end
    for _, p in ipairs(Templates.Presets(class)) do
        if Advice.StyleId(p) == answer then return Advice.StyleLabel(ctx, p) end
    end
    local n = not answer:find("|", 1, true) and tonumber(answer)
    if n then return Advice.TreeName(ctx, n) end
    return nil
end

---------------------------------------------------------------------------
-- Teil 2: Klassenfragen aus den Daten (15.12.2026; Entscheidung des Nutzers „Ja, wo sie den Baum ändern
-- (Empfohlen)“). Statt der einen Frage „Spielweise“ (Hauptbaum und Variante in einer Liste) fragt „Hauptbaum“ nur den
-- Baum und darunter eine Frage mit Klassenwort („Dämon“, „Tier oder Lone Wolf“, „Waffe“, „Nah- oder Fernkampf“) – nur
-- wo sich die berechneten Verteilungen dieses Baums darin unterscheiden (Spielstile mit eigenem style.key, Advice.
-- STYLE_KEYS). Antworten aus tools/talent_sim.lua: style.choice (Text der Antwort), style.same (Spielstile, die einer
-- Verteilung gleichen und entfallen – dann ein Satz statt einer Frage, Leitlinie 11). Gespeichert bleibt eine Antwort
-- unter „tree“: „2“ (offen), „2|base“ (Grundverteilung) oder die Kennung des Spielstils („2|pet|ranged||any“) – alte
-- Antworten gelten weiter.
---------------------------------------------------------------------------

Advice.BASE = "base"

-- Hauptbaum einer Antwort „2“, „2|base“ oder „2|pet|…“ → Zahl oder nil ("any", unbeantwortet)
function Advice.TreeOf(answer)
    if answer == nil or answer == "any" then return nil end
    return tonumber(tostring(answer):match("^(%d+)"))
end

local function Localized(label)
    if type(label) == "table" then label = Core.IsGerman() and label.de or label.en or label.de end
    return type(label) == "string" and label ~= "" and label or nil
end

-- Text der Antwort einer Verteilung in der Klassenfrage (style.choice) oder nil
function Advice.ChoiceText(preset)
    local style = type(preset) == "table" and type(preset.style) == "table" and preset.style or nil
    return style and Localized(style.choice) or nil
end

-- Klassenwort einer Klassenfrage: je Klasse („Dämon“), sonst je Art des Unterschieds („Begleiter“)
function Advice.ClassWord(word, class)
    -- ein fehlender Text gibt seinen Schlüssel zurück (Core.NewLocale)
    for _, key in ipairs({ "ADVICE_Q_CLASS_" .. tostring(word) .. "_" .. tostring(class), "ADVICE_Q_CLASS_" .. tostring(word) }) do
        if L[key] ~= key then return L[key] end
    end
    return L.ADVICE_Q_CLASS
end

-- Klassenfrage zum gewählten Hauptbaum (Rolle beachtet). → nil (kein Baum gewählt oder nichts zu fragen) oder
-- { tree, word, title, options = { { value, text, tip } } | nil, same = { Satz } }
function Advice.ClassQuestion(ctx, class, answers)
    answers = answers or {}
    local tree = Advice.TreeOf(answers.tree)
    if not tree then return nil end
    local role = answers.role
    local base, variants, seen, same, sameOf = nil, {}, {}, {}, {}
    for _, p in ipairs(Templates.Presets(class)) do
        if tonumber(p.tree) == tree and (not role or Advice.Role(p) == role) then
            local style = type(p.style) == "table" and p.style or {}
            if OwnStyle(style) then
                local id = Advice.StyleId(p)
                if not seen[id] then
                    seen[id] = true
                    variants[#variants + 1] = p
                end
            elseif not base and style.choice then
                base = p
            end
            local labels = {}
            for _, x in ipairs(type(style.same) == "table" and style.same or {}) do
                labels[#labels + 1] = Localized(x.label)
            end
            if #labels > 0 and not sameOf[p] then
                sameOf[p] = true
                local name = Templates.PresetName(p):gsub("%s*%([^%)]*%)%s*$", "")
                same[#same + 1] = L.ADVICE_CLASS_SAME:format(table.concat(labels, ", "), name)
            end
        end
    end
    if #variants == 0 then
        if #same == 0 then return nil end
        return { tree = tree, same = same }
    end
    local word = variants[1].style.key
    local options = { { value = tree .. "|" .. Advice.BASE, text = Advice.ChoiceText(base) or Advice.TreeName(ctx, tree),
        tip = base and Advice.StyleTip(base) or nil, preset = base } }
    for _, p in ipairs(variants) do
        options[#options + 1] = { value = Advice.StyleId(p), text = Advice.ChoiceText(p) or Advice.StyleLabel(ctx, p),
            tip = Advice.StyleTip(p), preset = p }
    end
    return { tree = tree, word = word, title = Advice.ClassWord(word, class), options = options, same = same }
end

-- Text der gewählten Antwort einer Klassenfrage oder nil (offen)
function Advice.ClassAnswerText(question, answer)
    for _, o in ipairs(type(question) == "table" and question.options or {}) do
        if o.value == answer then return o.text end
    end
    return nil
end

---------------------------------------------------------------------------
-- Teil 1: Vorschlag aus dem Charakter (15.12.2026; Entscheidung des Nutzers „Vorschlag + Rechnung“). Was der Client
-- über den Charakter sagt (Advice.CharacterFacts, nur über ezCores Leser), schlägt Antworten für die offenen Fragen
-- vor (Advice.Suggest, rein): Wofür? ← Stufe unter der Höchststufe: Leveln; Rolle ← ezCore Core.PlayerRole (Gruppe,
-- sonst Hauptbaum der Talente); Hauptbaum ← die meisten Punkte (Core.Talents.MainTree); Klassenfrage ← Begleiter
-- (Familie laut Client, style.families) oder Belegung der Hände (style.hands) – nur, was die Antworten der Frage
-- unterscheidet. Der Fragebogen zeigt den Vorschlag grau, „Aus deinem Charakter übernehmen“ setzt ihn für die offenen
-- Fragen; beantwortete bleiben. Abschaltbar mit dem Schalter „Empfehlung nach deinem Charakter“.
---------------------------------------------------------------------------

Advice.SUGGEST_KEYS = { "content", "role", "tree", "class" }
Advice.ROLE_OF = { TANK = "tank", HEALER = "healer", DAMAGER = "damage" }

-- Wahrheitswert aus einem Wert des Clients (geheim oder kein boolean: nil, Leitlinie 6)
local function Bool(v)
    if Core.IsSecret(v) or type(v) ~= "boolean" then return nil end
    return v
end

-- Fakten des Charakters aus ezCores Lesern. → { level, max, tree, role, roleFrom, hands, pet (true/false/nil), family }
function Advice.CharacterFacts()
    local f = { level = Core.PlayerLevel(), max = Core.MaxLevel and Core.MaxLevel() or nil }
    local talents = Core.Talents
    if talents and talents.MainTree then
        local tree, known = talents.MainTree()
        f.tree = known and tonumber(tree) or nil
    end
    if Core.PlayerRole then f.role, f.roleFrom = Core.PlayerRole() end
    if Core.WeaponKind then
        local main, mainWeapon = Core.WeaponKind("main")
        local off, offWeapon = Core.WeaponKind("off")
        local twoHand = false
        if mainWeapon and Core.HandItem and Core.ItemWeaponKind then
            local _, _, two = Core.ItemWeaponKind((Core.HandItem("main")))
            twoHand = two == true
        end
        if mainWeapon and offWeapon then f.hands = "dual"
        elseif twoHand then f.hands = "2h"
        elseif off == "shield" then f.hands = "shield"
        elseif mainWeapon and main then f.hands = "1h" end
    end
    f.pet = Bool(Core.Call(rawget(_G, "UnitExists"), "pet"))
    if f.pet and Core.PetSpells and Core.PetSpells.Family then f.family = Core.PetSpells.Family() end
    return f
end

local function HasOption(list, value)
    for _, o in ipairs(list) do if o.value == value then return o end end
    return nil
end

-- Passt ein Spielstil zum Charakter? Nur die Merkmale, in denen sich die Antworten der Frage unterscheiden (diff).
local function StyleFits(style, facts, diff)
    local any = false
    if diff.pet then
        if style.pet == "none" then
            if facts.pet ~= false then return false end
        elseif type(style.families) == "table" and #style.families > 0 then
            if not Has(style.families, facts.family) then return false end
        elseif style.pet ~= nil then
            if facts.pet ~= true then return false end
        end
        any = true
    end
    if diff.hands then
        if style.hands == nil or style.hands ~= facts.hands then return false end
        any = true
    end
    return any
end

-- Antwort der Klassenfrage aus den Fakten → Option oder nil (keine oder mehrere passen)
function Advice.SuggestClass(question, facts)
    if not (question and question.options and facts) then return nil end
    local diff, first = {}, {}
    for _, o in ipairs(question.options) do
        local style = type(o.preset) == "table" and type(o.preset.style) == "table" and o.preset.style or {}
        local pet = style.pet == nil and "" or (tostring(style.pet) .. ":" .. table.concat(style.families or {}, ","))
        for key, value in pairs({ pet = pet, hands = tostring(style.hands) }) do
            if first[key] == nil then first[key] = value elseif first[key] ~= value then diff[key] = true end
        end
    end
    local hit
    for _, o in ipairs(question.options) do
        local style = type(o.preset) == "table" and type(o.preset.style) == "table" and o.preset.style or {}
        if StyleFits(style, facts, diff) then
            if hit then return nil end
            hit = o
        end
    end
    return hit
end

-- Vorschläge für die offenen Fragen. → { [Schlüssel] = { value, text, why } } (Schlüssel aus Advice.SUGGEST_KEYS;
-- "class" setzt die Antwort unter „tree“)
function Advice.Suggest(facts, ctx, class, answers)
    answers = answers or {}
    local out = {}
    if type(facts) ~= "table" then return out end
    if answers.content == nil and tonumber(facts.level) and tonumber(facts.max) and facts.level < facts.max then
        out.content = { value = "leveling", text = Core.Content.Name("leveling"),
            why = L.ADVICE_SUGGEST_WHY_LEVEL:format(facts.level, facts.max) }
    end
    local role = Advice.ROLE_OF[facts.role or ""]
    if answers.role == nil and role and HasOption(Advice.Options("role", ctx, class, answers), role) then
        out.role = { value = role, text = L["ADVICE_role_" .. role],
            why = facts.roleFrom == "group" and L.ADVICE_SUGGEST_WHY_GROUP or L.ADVICE_SUGGEST_WHY_ROLE }
    end
    local useRole = answers.role or (out.role and out.role.value)
    if answers.tree == nil and facts.tree then
        local o = HasOption(Advice.Options("tree", ctx, class, { role = useRole }), tostring(facts.tree))
        if o then out.tree = { value = o.value, text = o.text, why = L.ADVICE_SUGGEST_WHY_TREE } end
    end
    local tree = answers.tree or (out.tree and out.tree.value)
    local question = Advice.ClassQuestion(ctx, class, { role = useRole, tree = tree })
    if question and question.options and not Advice.ClassAnswerText(question, tree) then
        local o = Advice.SuggestClass(question, facts)
        if o then
            local style = o.preset.style
            local why = (style.pet ~= nil and question.word == "pet") and L.ADVICE_SUGGEST_WHY_PET or L.ADVICE_SUGGEST_WHY_HANDS
            out.class = { value = o.value, text = o.text, title = question.title, why = why }
        end
    end
    return out
end

-- Vorschläge für die aktive Talentgruppe (mit Schalter, sonst leer)
function Advice.Suggestions(ctx, class, answers)
    if not Advice.CharacterOn() then return {} end
    return Advice.Suggest(Advice.CharacterFacts(), ctx, class, answers or Advice.Answers())
end

-- Vorschläge übernehmen: nur offene Fragen. → Zahl der gesetzten Antworten
function Advice.ApplySuggestions(suggest)
    local n = 0
    local answers = Advice.Answers()
    for _, key in ipairs({ "content", "role" }) do
        if suggest[key] and answers[key] == nil and Advice.Set(key, suggest[key].value) then n = n + 1 end
    end
    local tree = suggest.class or suggest.tree
    local current = Advice.Answers().tree
    if tree and (current == nil or (suggest.class and current == tostring(Advice.TreeOf(tree.value)))) then
        if Advice.Set("tree", tree.value) then n = n + 1 end
        if suggest.class and suggest.tree and current == nil then n = n + 1 end
    end
    return n
end

-- → Kandidaten { { preset, score, reasons = { Text }, facts } }, beste zuerst; leer ohne Antworten oder Verteilungen.
-- Rolle und Spielweise sind feste Bedingungen (Spielbefund vom 20.11.2026: „Kampf“ gewählt, „Meucheln – PvP“
-- empfohlen, weil es für Kampf keine PvP-Verteilung gibt – Nutzer: „macht das sinn?“): Die Liste enthält nur
-- Verteilungen der gewählten Rolle und Spielweise (solange es welche gibt). Zwecke: Advice.Purposes. Gibt es unter
-- ihnen keine für den gewählten Zweck, aber eine für den verwandten (Advice.RELATED, Dungeon ↔ Raid), zählt der
-- verwandte als Treffer (Plan Teil A6, 02.12.2026: Paladin „Wofür? Dungeon“ bekam „Schutz – Leveln“, weil keine
-- Schutz-Verteilung für Dungeon gedacht ist). Dazu
--   list.missing      = { content, style, role, styleNone, related } – keine davon ist für den gewählten Zweck gedacht
--                       (die erste ist die nächstbeste dieser Spielweise); related: der verwandte Zweck, der darum
--                       gilt; styleNone: zur gewählten Spielweise gibt es in der Rolle gar keine Verteilung, die Liste
--                       nimmt alle Spielweisen; role: Rolle beantwortet und vorhanden,
--   list.alternatives = { Kandidaten anderer Spielweisen derselben Rolle, die für den Zweck gedacht sind }.
function Advice.Recommend(ctx, class, answers)
    answers = answers or Advice.Answers()
    local list = {}
    if not Advice.Answered(answers) then return list end
    local presets = Templates.Presets(class)
    -- Rolle schließt aus, solange es eine passende gibt
    local anyRole = false
    for _, p in ipairs(presets) do if answers.role and Advice.Role(p) == answers.role then anyRole = true end end
    local pool = {}
    for i, p in ipairs(presets) do
        if not (anyRole and Advice.Role(p) ~= answers.role) then
            pool[#pool + 1] = { preset = p, score = 0, reasons = {}, order = i, purposes = Advice.Purposes(p) }
        end
    end
    -- Spielweise als feste Bedingung (unten): gibt es zur Antwort überhaupt eine Verteilung?
    local anyStyle = false
    for _, c in ipairs(pool) do if Advice.StyleMatches(c.preset, answers.tree) then anyStyle = true end end
    local function Listed(c) return not anyStyle or Advice.StyleMatches(c.preset, answers.tree) end
    -- Fehlt unter den gelisteten der Zweck, zählt der verwandte als Treffer (A6)
    local related = answers.content and Advice.RELATED[answers.content] or nil
    if related then
        local own, other = false, false
        for _, c in ipairs(pool) do
            if Listed(c) and Has(c.purposes, answers.content) then own = true end
            if Listed(c) and Has(c.purposes, related) then other = true end
        end
        if own or not other then related = nil end
    end
    local S = Advice.SCORE
    local lowS, highS, lowB, highB
    for _, c in ipairs(pool) do
        local p = c.preset
        if answers.content then
            if Has(c.purposes, answers.content) then
                c.score = c.score + S.content
                c.reasons[#c.reasons + 1] = L.ADVICE_WHY_CONTENT:format(Advice.PurposeName(answers.content))
            elseif related and Has(c.purposes, related) then
                c.score = c.score + S.content
                c.reasons[#c.reasons + 1] = L.ADVICE_WHY_RELATED_FOR:format(Advice.PurposeName(related),
                    Advice.PurposeName(answers.content))
            elseif Advice.RELATED[answers.content] and Has(c.purposes, Advice.RELATED[answers.content]) then
                c.score = c.score + S.related
                c.reasons[#c.reasons + 1] = L.ADVICE_WHY_RELATED:format(Advice.PurposeName(Advice.RELATED[answers.content]))
            end
        end
        if answers.role and Advice.Role(p) == answers.role then
            c.score = c.score + S.role
            c.reasons[#c.reasons + 1] = L.ADVICE_WHY_ROLE:format(L["ADVICE_role_" .. answers.role])
        end
        if answers.tree and answers.tree ~= "any" and Advice.StyleMatches(p, answers.tree) then
            c.score = c.score + S.tree
            c.reasons[#c.reasons + 1] = L.ADVICE_WHY_TREE:format(Advice.StyleLabel(ctx, p))
        end
        if (answers.survival and answers.survival ~= "balanced") or (answers.buttons and answers.buttons ~= "any") then
            c.facts = Advice.Facts(p, ctx)
            local s, b = c.facts.survival, c.facts.buttons
            if s then lowS, highS = math.min(lowS or s, s), math.max(highS or s, s) end
            if b then lowB, highB = math.min(lowB or b, b), math.max(highB or b, b) end
        end
    end
    for _, c in ipairs(pool) do
        local f = c.facts
        -- Variante „Überleben“ des Rechenmodells (style.key = "survival") gilt als die mit dem meisten Überleben –
        -- statt der Wertung aus dem Text, nicht zusätzlich (Review 20.11.2026: sonst mehr als der Zweck)
        local sk = type(c.preset.style) == "table" and c.preset.style.key
        if f and answers.survival and answers.survival ~= "balanced" then
            local n = sk == "survival" and 1 or Norm(f.survival, lowS, highS)
            c.score = c.score + S.survival * (answers.survival == "survival" and n or (1 - n))
            local damageParts = f.damageParts or {}
            if #f.survivalParts > 0 then
                c.reasons[#c.reasons + 1] = L.ADVICE_WHY_SURVIVAL:format(Advice.PartsText(f.survivalParts))
            elseif answers.survival == "damage" and #damageParts == 0 then
                -- keine Talente mit Ausdauer, Rüstung o. Ä.: für „mehr Schaden“ ein Grund, sonst keiner (Spielbefund
                -- 20.11.2026: „kein Überlebenswert im Talenttext“ verstand niemand)
                c.reasons[#c.reasons + 1] = L.ADVICE_WHY_DAMAGE_ONLY
            end
            -- Paket 6: für „mehr Schaden“ die Werte, die Schaden bringen
            if answers.survival == "damage" and #damageParts > 0 then
                c.reasons[#c.reasons + 1] = L.ADVICE_WHY_DAMAGE:format(Advice.PartsText(damageParts))
            end
        end
        if sk == "survival" and answers.survival == "survival" then
            c.reasons[#c.reasons + 1] = L.ADVICE_WHY_SURVIVAL_VARIANT
        end
        if f and answers.buttons and answers.buttons ~= "any" and f.buttons then
            local n = Norm(f.buttons, lowB, highB)
            c.score = c.score + S.buttons * (answers.buttons == "many" and n or (1 - n))
            c.reasons[#c.reasons + 1] = Core.Plural(f.buttons, L.ADVICE_WHY_BUTTONS_ONE, L.ADVICE_WHY_BUTTONS_MANY)
        end
    end
    table.sort(pool, function(a, b)
        if math.abs(a.score - b.score) > 1e-9 then return a.score > b.score end
        local ra, rb = Templates.IsComputed(a.preset) and 1 or 0, Templates.IsComputed(b.preset) and 1 or 0
        if ra ~= rb then return ra < rb end          -- recherchiert vor berechnet
        return a.order < b.order
    end)
    -- Spielweise als feste Bedingung: die anderen höchstens als Alternative (nur solche für den gewählten Zweck)
    list.alternatives = {}
    for _, c in ipairs(pool) do
        if Listed(c) then
            list[#list + 1] = c
        elseif answers.content and Has(c.purposes, answers.content) then
            list.alternatives[#list.alternatives + 1] = c
        end
    end
    -- Gibt es für den Zweck in dieser Spielweise nichts (oder die Spielweise gar nicht), sagt die Empfehlung es
    local style = Advice.StyleAnswerLabel(ctx, class, answers.tree)
    if #list > 0 and answers.tree ~= nil and answers.tree ~= "any" and not anyStyle then
        list.missing = { style = style or tostring(answers.tree), styleNone = true }
    elseif answers.content and #list > 0 then
        local found = false
        for _, c in ipairs(list) do if Has(c.purposes, answers.content) then found = true end end
        if not found then
            -- „es gilt die Raid-Verteilung: X“ nur, wenn X wirklich eine ist (Überleben und Tasten können eine andere
            -- nach vorn schieben; Review 02.12.2026) – sonst der Hinweis „nächstbeste“
            list.missing = { content = answers.content, style = style, role = (answers.role and anyRole) or nil,
                related = (related and Has(list[1].purposes, related)) and related or nil }
        end
    end
    return list
end

---------------------------------------------------------------------------
-- Bestes mit n Punkten (ns.Optimize) und Bewerten
---------------------------------------------------------------------------

local trees, bests, owns = {}, {}, {}     -- owns: [Schlüssel] = Ergebnis von Advice.OwnBuild (Teil 5)

---------------------------------------------------------------------------
-- Zeichenlauf ohne Zeitlimit (Spielbefund 20.12.2026: zweimal „script ran too long“ aus UI.Refresh – einmal über
-- Advice.ForMeStats, das je Verteilung den ganzen Baum las, einmal über die Suchen für alle Vorlagen):
--   Advice.Pass(fn, …) – fn ist ein Zeichenlauf (UI: Seitenteil zeichnen, UI.Refresh). Darin
--     1. merkt sich ezTalent, was es am Baum gelesen hat (Traits.Remember: Knoten; hier: Momentaufnahmen und daraus
--        die Ränge, die Gewichte je Verteilung) – bis zum Ende des Laufs; danach liest der nächste Lauf neu;
--     2. rechnet keine Suche sofort (Advice.Best, Advice.OwnBuild): Sie kommt in die Warteschlange, der Aufrufer
--        bekommt nil, "pending" („wird berechnet …“). Nach dem Lauf rechnet ein Auftrag (Core.Sliced, im Kampf
--        pausiert) die Schlange über mehrere Bilder ab und meldet sich bei Advice.whenDone (UI: neu zeichnen) und
--        einmal bei jedem Advice.WhenReady. Ein neuer Lauf hängt neue Suchen an den laufenden Auftrag an, nie zwei
--        parallel; Advice.ForgetBest (Punkte geändert) bricht ihn ab.
--   Advice.Now(fn, …) – fn rechnet sofort (Klick: „Bestes laden“, „Für dich gerechnet“ laden), auch in einem Lauf.
-- Außerhalb eines Laufs ist alles wie vorher: gerechnet wird sofort, gemerkt wird nur, was vorher schon gemerkt war.
---------------------------------------------------------------------------

local ADDON = "ezTalent"
local pass = { depth = 0, now = 0, memo = nil }
local queue, queued, job, ready = {}, {}, nil, {}
local generation = 0        -- je gestartetem oder abgebrochenem Auftrag eins weiter (Advice.StartSearch, ForgetBest)

local function Deferring() return pass.depth > 0 and pass.now == 0 end

-- Im Lauf gemerkt: make() einmal je Schlüssel (alle Rückgabewerte, auch nil dazwischen); außerhalb jedes Mal.
local function Pack(...) return { n = select("#", ...), ... } end
local function Memo(key, make)
    local memo = pass.memo
    if not memo then return make() end
    local hit = memo[key]
    if not hit then
        hit = Pack(make())
        memo[key] = hit
    end
    return unpack(hit, 1, hit.n)
end

local function CtxKey(ctx) return tostring(ctx.configID) .. ":" .. tostring(ctx.treeID) end

-- Suche in die Schlange (einmal je Schlüssel); run(tick) rechnet und merkt das Ergebnis selbst, fail() merkt sie als
-- gescheitert (Fehler in der Suche: „keine Bewertung“ statt ewig „wird berechnet …“, Review 20.12.2026).
local function Enqueue(id, run, fail)
    if queued[id] then return end
    queued[id] = true
    queue[#queue + 1] = { id = id, run = run, fail = fail }
end

function Advice.Pending() return #queue > 0 or (job ~= nil and not job.Done()) end

-- fn einmal aufrufen, sobald die Schlange abgearbeitet ist (sofort, wenn nichts wartet). key: je Schlüssel einmal.
function Advice.WhenReady(key, fn)
    if not Advice.Pending() then Core.Try(ADDON, "Advice.WhenReady", fn) return end
    ready[key] = fn
end

local function Finished()
    job, queued = nil, {}
    local list = ready
    ready = {}
    for _, fn in pairs(list) do Core.Try(ADDON, "Advice.WhenReady", fn) end
    if type(Advice.whenDone) == "function" then Core.Try(ADDON, "Advice.whenDone", Advice.whenDone) end
end

-- Den Auftrag starten, falls etwas wartet und keiner läuft (der laufende nimmt Neues aus der Schlange mit). Scheitert
-- eine Suche (Fehler in /ez fehler), gilt sie als gescheitert (fail), die übrigen laufen in einem neuen Auftrag weiter;
-- ist nichts mehr übrig, kommen whenDone und die WhenReady-Rückrufe wie nach einem Abschluss.
function Advice.StartSearch()
    if job and not job.Done() then return end
    if #queue == 0 then return end
    generation = generation + 1
    local mine, current = generation, nil
    local this = Core.Sliced(function(tick)
        while #queue > 0 do
            current = table.remove(queue, 1)
            current.run(tick)
            current = nil
            tick(true)      -- je Suche ein neues Bild: die nächste beginnt mit vollem Spielraum
        end
    end, { owner = ADDON, where = "Advice.Search", onDone = Finished,
        onError = function()
            local item = current
            current = nil
            if item and type(item.fail) == "function" then Core.Try(ADDON, "Advice.Search", item.fail) end
            if mine ~= generation then return end       -- inzwischen abgebrochen oder ersetzt (ForgetBest)
            job = nil
            if #queue > 0 then Advice.StartSearch() else Finished() end
        end })
    if mine == generation and not this.Done() then job = this end
end

-- Alle Rückgabewerte von pcall weitergeben (Zeichenlauf und Klick geben, was fn gibt)
local function Unwrap(depthField, ok, ...)
    pass[depthField] = pass[depthField] - 1
    return ok, Pack(...)
end

function Advice.Pass(fn, ...)
    pass.depth = pass.depth + 1
    if pass.depth == 1 then
        pass.memo = {}
        Traits.Remember(true)
    end
    local ok, out = Unwrap("depth", pcall(fn, ...))
    if pass.depth == 0 then
        pass.memo = nil
        Traits.Remember(false)
        Advice.StartSearch()
    end
    if not ok then error(out[1], 0) end
    return unpack(out, 1, out.n)
end

function Advice.Now(fn, ...)
    pass.now = pass.now + 1
    local ok, out = Unwrap("now", pcall(fn, ...))
    if not ok then error(out[1], 0) end
    return unpack(out, 1, out.n)
end

-- Ein Setzen am Baum (Traits: Done, Buy) macht auch Advices gemerkte Lesungen eines Laufs ungültig (Review 20.12.2026)
Traits.onWrite = function() if pass.memo then pass.memo = {} end end

function Advice.ForgetBest()
    trees, bests, owns = {}, {}, {}
    if job then job.Cancel() end
    generation = generation + 1
    job, queue, queued = nil, {}, {}
    if pass.memo then pass.memo = {} end
end

-- Baum aus dem Client, je Konfiguration und Baum gemerkt, bis sich Punkte ändern: Knoten und Pfeile ändern sich im
-- Spiel nicht, die festen Schwellen rechnet Traits.Thresholds aber aus dem Rest, den der Client zum jetzigen Stand nennt
-- (Spieltest 23.11.2026) – darum neu lesen nach TRAIT_NODE_CHANGED und TRAIT_CONFIG_UPDATED (unten).
function Advice.Tree(ctx)
    if type(ctx) ~= "table" or not ctx.configID then return nil end
    local id = ctx.configID .. ":" .. tostring(ctx.treeID)
    if trees[id] then return trees[id] end
    -- nur Erfolge merken: beim ersten Zeichnen kann der Client den Baum noch nicht liefern (Review 20.11.2026); ebenso
    -- nicht, solange ab Reihe 2 Schwellen fehlen (Optimize.FromClient: unsure) – sonst bliebe die Reihen-Sperre offen
    local tree = Optimize.FromClient(ctx)
    if tree and not tree.unsure then trees[id] = tree end
    return tree
end

-- Schon vergebene Punkte als Mindestränge für die Suche (Optimize.Best, opts.base): die gekauften Ränge samt
-- gestaffelten, wie Plan.Progress sie zählt (Traits.Snapshot). → { ranks, entries, points } oder nil (nichts vergeben)
function Advice.Base(ctx)
    if type(ctx) ~= "table" or not ctx.configID then return nil end
    return Memo("base:" .. CtxKey(ctx), function()
        local snap = Traits.Snapshot(ctx.configID, ctx.treeID, false)
        local points = Traits.Points(snap)
        if points <= 0 then return nil end
        return { ranks = snap.nodes, entries = snap.choices, points = points }
    end)
end

-- Vergebene Punkte für die Suche „auf denselben Punkten“ (Advice.BestPlan mit keep, Advice.Rate): base (Advice.Base) und
-- die Ränge an Knoten, die die Suche nicht kennt (unsichtbar, ohne Lage) – sie bleiben im Plan, zählen aber nicht für
-- die Suche. → base oder nil, outside = { [Knoten] = Rang }, outsidePoints
local function KeepBase(ctx, tree)
    local base = tree and Advice.Base(ctx) or nil
    local outside, outsidePoints = {}, 0
    if base then
        local known = {}
        for _, n in ipairs(tree.nodes) do known[n.id] = true end
        for id, rank in pairs(base.ranks) do
            if not known[id] then outside[id], outsidePoints = rank, outsidePoints + (tonumber(rank) or 0) end
        end
    end
    return base, outside, outsidePoints
end

-- Enthält der Plan alle vergebenen Ränge samt Wahl?
local function HasBase(plan, base)
    local nodes, choices = plan.tpl.nodes or {}, plan.tpl.choices or {}
    for id, rank in pairs(base.ranks) do
        if (tonumber(nodes[id] or nodes[tostring(id)]) or 0) < rank then return false end
        local entry = base.entries and base.entries[id]
        local chosen = tonumber(choices[id] or choices[tostring(id)])
        if entry and chosen and chosen ~= entry then return false end
    end
    return true
end

-- Schlüssel der Mindestränge fürs Merken der Suche ("" ohne).
local function BaseKey(base)
    if not base then return "" end
    local parts = {}
    for id, rank in pairs(base.ranks or {}) do
        parts[#parts + 1] = tostring(id) .. "=" .. tostring(rank) .. "/" .. tostring(base.entries and base.entries[id] or "")
    end
    table.sort(parts)
    return table.concat(parts, ",")
end

---------------------------------------------------------------------------
-- Für dich angepasst (Talentvorschläge je Charakter, Teile 3 und 4; Entscheidungen des Nutzers vom 15.12.2026
-- „Vorschlag + Rechnung (Empfohlen)“, „Erst ab Lernstufe (Empfohlen)“, „Mit deinen Werten rechnen (Empfohlen)“): die
-- Gewichte einer berechneten Verteilung, angepasst an den Charakter – für „Bestes mit n Punkten“ (auch „Auf meine Punkte
-- rechnen“), „Dein Baum bewertet“ und „Für dich gerechnet“. Abschaltbar (Einstellung adviceCharacter); jede Anpassung
-- steht als Zeile „Für dich angepasst“ mit Quelle da (Leitlinien 3 und 11).
--   Teil 3: Ein Talent, dessen Ziele (Zauber, Begleiter, Gestalt) der Charakter laut Client erst auf einer späteren
--     Stufe lernt (ns.COMPUTED_READY, tools/talent_sim.lua Sim.Ready), zählt 0, bis er die Stufe hat oder einen der
--     Zauber kennt (Core.KnowsSpell) – nur, wenn mit weniger als Plan.CLASS_POINTS gerechnet wird (die eigenen Punkte
--     beim Leveln, Advice.LevelCounts): Ein Baum mit allen 51 Punkten ist erst auf der Höchststufe erreichbar, dann
--     kennt der Charakter alle Ziele (Review 15.12.2026 – vorher fehlten dem Baum „Für dich gerechnet“ mit 51 Punkten
--     auf Stufe 25 etwa Decimation und Fire and Brimstone).
--   Teil 4: Trefferchance bis zur Obergrenze des Zwecks, Boni auf kritischen Schaden mit der eigenen Krit-Chance
--     (Advice.ForMeStats, unten).
---------------------------------------------------------------------------

function Advice.CharacterOn()
    return ns.Enabled("adviceCharacter") == true
end

-- Teil 3: Talente, die auf Stufe level noch nichts bewirken. knows(Zauber-ID) → true, wenn bekannt (im Spiel
-- Core.KnowsSpell). → { [Zauber-ID des Talents] = { level, spells } }
function Advice.NotYet(class, level, knows)
    local ready = type(ns.COMPUTED_READY) == "table" and ns.COMPUTED_READY[class or ""] or nil
    local out = {}
    level = tonumber(level)
    if type(ready) ~= "table" or not level then return out end
    for spell, r in pairs(ready) do
        if type(r) == "table" and (tonumber(r.level) or 0) > level then
            local known = false
            for _, id in ipairs(type(r.spells) == "table" and r.spells or {}) do
                if knows and knows(id) then known = true break end
            end
            if not known then out[spell] = r end
        end
    end
    return out
end

-- Name eines Zaubers bzw. Talents laut Client, sonst die Zahl.
local function SpellText(id)
    return Core.SpellName(id) or tostring(id)
end

-- Teil 3 gilt für eine Rechnung mit points Punkten (Summe des Baums): nur unter Plan.CLASS_POINTS (ohne Zahl nie).
function Advice.LevelCounts(points)
    points = tonumber(points)
    return points ~= nil and points < Plan.CLASS_POINTS
end

-- Die Gewichte für deinen Charakter, für einen Baum mit points Punkten (Summe; Teil 3 nur darunter, Advice.LevelCounts).
-- → weights (neue Tabelle, wenn etwas angepasst ist), notes = { { key, kind, text, spell, … } } (nach key sortiert), key
-- (Merkschlüssel: "" ohne Anpassung; die Zeilen der Lernstufe stehen darin, also trennt er beide Rechnungen)
function Advice.ForMe(ctx, preset, weights, answers, points)
    if not Advice.CharacterOn() or type(weights) ~= "table" then return weights, {}, "" end
    local class = Core.PlayerClass()
    local notes, changes = {}, {}
    -- Teil 3: erst ab Lernstufe
    local level = Advice.LevelCounts(points) and Core.PlayerLevel() or nil
    if level then
        local later = Advice.NotYet(class, level, function(id) return Core.KnowsSpell(id) == true end)
        for spell, r in pairs(later) do
            if weights[spell] then
                changes[spell] = false
                local needs = {}
                for _, id in ipairs(r.spells or {}) do needs[#needs + 1] = SpellText(id) end
                notes[#notes + 1] = { key = "level:" .. tostring(spell), kind = "level", spell = spell, level = r.level,
                    text = L.ADVICE_ADJ_LEVEL:format(SpellText(spell), r.level, table.concat(needs, ", ")) }
            end
        end
    end
    if Advice.ForMeStats then Advice.ForMeStats(ctx, preset, weights, answers, changes, notes) end
    table.sort(notes, function(a, b) return a.key < b.key end)
    if not next(changes) then return weights, notes, "" end
    local keys = {}
    for _, n in ipairs(notes) do keys[#keys + 1] = n.key .. "=" .. tostring(n.value or "") end
    return Optimize.Adjust(weights, changes), notes, table.concat(keys, ",")
end

---------------------------------------------------------------------------
-- Teil 4: Werte des Charakters (computed.cond aus tools/talent_sim.lua, Sim.CondAdd). Trefferchance zählt nur bis zur
-- Obergrenze des Zwecks (Gegnerstufe aus ezCore, Core.Content.EnemyLevel – dieselbe wie ezGear; Fehlchance laut
-- ezCore.WeaponSkill wie Blizzards Charakterfenster), Boni auf kritischen Schaden mit der eigenen Krit-Chance statt der
-- angenommenen. Werte aus ezCore.PlayerStats; gesperrt (Kampf, Instanz) gilt die letzte offene Lesung, ohne sie keine
-- Anpassung und ein Satz dazu (Leitlinie 6: jeder Wert zuerst auf geheim geprüft). Annahmen: Waffenfertigkeit geübt
-- (Nahkampf-Grenze ohne Zuschlag), mehrere Treffer-Talente derselben Art teilen sich den Platz nicht (jedes für sich).
-- Zwei Waffen wie ezGear (Review 15.12.2026): Rechnet die Verteilung mit zwei Waffen (Advice.DualWield), wirkt ein
-- allgemeines Nahkampf-Treffer-Talent auf weiße Schläge (Anteil ezCore WeaponSkill.WHITE_SHARE, Annahme 0,7) bis zur
-- Grenze + WeaponSkill.DUAL_MISS (19, Blizzards Text „24.00% Dual Wielding“) und auf gelbe (der Rest) bis zur Grenze;
-- vorher galt für beide die Grenze mit einer Waffe.
---------------------------------------------------------------------------

Advice.STATS_KEEP = 2       -- Sekunden, so lange gilt eine Lesung der Werte (eine Bewertung fragt je Verteilung)

local stats = nil           -- { at, snap, when }

-- Werte des Charakters: jetzt oder die letzte offene Lesung. → snap, "now" | "last" oder nil
function Advice.Stats()
    local PS = Core.PlayerStats
    if not PS then return nil end
    local clock = rawget(_G, "GetTime")
    local now = type(clock) == "function" and tonumber(clock()) or nil
    if stats and now and stats.at and now - stats.at < Advice.STATS_KEEP then return stats.snap, stats.when end
    local snap, when = PS.Read(), "now"
    if not snap then snap, when = PS.Last(), "last" end
    stats = snap and { at = now, snap = snap, when = when } or nil
    return snap, snap and when or nil
end

function Advice.ForgetStats() stats = nil end

-- Obergrenze der Trefferchance in Prozent: area "spell", "melee" (auch Fernkampf) oder "offhand" (zwei Waffen); content
-- ein Zweck aus ezCore (ohne: Gegner deiner Stufe).
function Advice.HitCap(area, content)
    local diff = (Core.Content and Core.Content.EnemyLevel(content)) or 0
    local WS = Core.WeaponSkill
    if area == "spell" then return WS.MissSpell(diff) end
    local melee = WS.MissMelee(WS.Gap(diff, 0))
    if area == "offhand" then return melee + WS.DUAL_MISS end
    return melee
end

-- Rechnet die Verteilung mit zwei Waffen? style.weapon bzw. style.hands, sonst die Waffen ihrer Ausrüstung
-- (computed.gear.weapons, Schurken: „dagger, dualwield, 1h“) – dieselbe Annahme wie ihr Wert.
function Advice.DualWield(preset)
    if type(preset) ~= "table" then return false end
    local style = type(preset.style) == "table" and preset.style or {}
    if style.weapon == "dualwield" or style.hands == "dual" then return true end
    local c = type(preset.computed) == "table" and preset.computed or {}
    local gear = type(c.gear) == "table" and c.gear or {}
    for _, w in ipairs(type(gear.weapons) == "table" and gear.weapons or {}) do
        if w == "dualwield" then return true end
    end
    return false
end

local function At(list, r)
    if type(list) ~= "table" or #list == 0 then return 0 end
    return tonumber(list[math.min(r, #list)]) or 0
end

-- Teil 4 in Advice.ForMe: ändert changes (neue Liste je Talent) und notes.
function Advice.ForMeStats(ctx, preset, weights, answers, changes, notes)
    local cond = type(preset) == "table" and type(preset.computed) == "table" and preset.computed.cond
    if type(cond) ~= "table" or not (cond.hit or cond.critdmg) then return end
    local any = false
    for spell in pairs(cond.hit or {}) do if weights[spell] and changes[spell] == nil then any = true end end
    for spell in pairs(cond.critdmg or {}) do if weights[spell] and changes[spell] == nil then any = true end end
    if not any then return end
    local snap, when = Advice.Stats()
    if not snap then
        notes[#notes + 1] = { key = "locked", kind = "locked", text = L.ADVICE_ADJ_LOCKED }
        return
    end
    local suffix = when == "last" and (" " .. L.ADVICE_ADJ_LAST) or ""
    local content = (answers or {}).content or Advice.PurposeContent(preset)
    local ranged = type(preset.style) == "table" and preset.style.range == "ranged"
    -- Treffer aus schon gelernten Talenten ohne Ziel steckt in Blizzards Zuschlag – abziehen, je Art
    local learned = {}
    if cond.hit and type(ctx) == "table" and ctx.configID then
        -- im Zeichenlauf einmal je Baum (Advice.Pass; vorher je Verteilung der ganze Baum)
        local ranks = Memo("learned:" .. CtxKey(ctx), function()
            return Plan.SpellRanks({ tpl = Traits.Snapshot(ctx.configID, ctx.treeID, true) }, ctx)
        end) or {}
        for spell, list in pairs(cond.hit) do
            local r = tonumber(ranks[spell]) or 0
            for _, item in ipairs(r > 0 and list or {}) do
                if item.general then learned[item.area] = (learned[item.area] or 0) + At(item.pct, r) end
            end
        end
    end
    local function Own(area)
        -- zuerst auf geheim (Core.Plain, Leitlinie 6), dann als Zahl
        local field = (area == "spell" and "spellHit") or (ranged and "rangedHit") or "hit"
        return tonumber(Core.Plain(snap[field]))
    end
    local where = content and Advice.PurposeName(content) or L.ADVICE_ADJ_SAME_LEVEL
    -- zwei Waffen (wie ezGear Parts.lua): ein allgemeiner Nahkampf-Treffer wirkt auf weiße Schläge (Anteil WHITE_SHARE,
    -- Grenze + DUAL_MISS) und gelbe (Rest, Grenze mit einer Waffe); Fernkampf und Ziel-Talente nur auf eine Grenze
    local WS = Core.WeaponSkill
    local dual = not ranged and Advice.DualWield(preset)
    for spell, list in pairs(cond.hit or {}) do
        local base = weights[spell]
        if base and changes[spell] == nil then
            local new, changed, last = {}, false, nil
            for r = 1, #base do new[r] = base[r] end
            for _, item in ipairs(list) do
                local area = item.area == "offhand" and "melee" or item.area
                local own = Own(area)
                if own then
                    local without = math.max(0, own - (learned[area] or 0))
                    local cap = Advice.HitCap(item.area, content)
                    local parts = { { cap = cap, share = 1 } }
                    if dual and item.general and item.area == "melee" then
                        parts = { { cap = cap + WS.DUAL_MISS, share = WS.WHITE_SHARE }, { cap = cap, share = 1 - WS.WHITE_SHARE } }
                    end
                    for _, part in ipairs(parts) do
                        local room = math.max(0, part.cap - without)
                        for r = 1, #base do
                            local pct, value = At(item.pct, r), At(item.value, r)
                            if pct > 0 and pct > room + 1e-9 then
                                new[r] = new[r] - value * part.share * (1 - room / pct)
                                changed = true
                            end
                        end
                    end
                    last = { cap = cap, without = without, room = math.max(0, cap - without),
                        white = #parts > 1 and parts[1].cap or nil }
                end
            end
            if changed then
                changes[spell] = new
                local text = L.ADVICE_ADJ_HIT:format(SpellText(spell), Core.Percent(last.cap, 1), where,
                    Core.Percent(last.without, 1), Core.Percent(last.room, 1))
                if last.white then
                    text = text .. " " .. L.ADVICE_ADJ_HIT_DUAL:format(Core.Percent(WS.WHITE_SHARE * 100, 0),
                        Core.Percent(last.white, 1))
                end
                notes[#notes + 1] = { key = "hit:" .. tostring(spell), kind = "hit", spell = spell,
                    value = string.format("%.1f", last.room), dual = last.white ~= nil or nil, text = text .. suffix }
            end
        end
    end
    for spell, list in pairs(cond.critdmg or {}) do
        local base = weights[spell]
        if base and changes[spell] == nil then
            local new, changed, own, assumed = {}, false, nil, nil
            for r = 1, #base do new[r] = base[r] end
            for _, item in ipairs(list) do
                local mine
                local field = (item.area ~= "phys" and "spellCrit") or (ranged and "rangedCrit") or "crit"
                mine = tonumber(Core.Plain(snap[field]))
                local crit = tonumber(item.crit)
                if mine and crit and crit > 0 and math.abs(mine - crit) > 0.05 then
                    for r = 1, #base do new[r] = new[r] + At(item.value, r) * (mine / crit - 1) end
                    changed, own, assumed = true, mine, crit
                end
            end
            if changed then
                changes[spell] = new
                notes[#notes + 1] = { key = "crit:" .. tostring(spell), kind = "crit", spell = spell,
                    value = string.format("%.1f", own),
                    text = L.ADVICE_ADJ_CRIT:format(SpellText(spell), Core.Percent(own, 1), Core.Percent(assumed, 0)) .. suffix }
            end
        end
    end
end

-- Gewichte einer berechneten Verteilung für deinen Charakter (Advice.ForMe mit den Antworten der aktiven Gruppe), für
-- einen Baum mit points Punkten (Summe). → weights, notes, key
function Advice.WeightsFor(ctx, preset, answers, points)
    local c = type(preset) == "table" and type(preset.computed) == "table" and preset.computed
    if not (c and type(c.weights) == "table") then return nil, {}, "" end
    -- im Zeichenlauf einmal je Verteilung und Art der Rechnung (Teil 3 gilt nur unter Plan.CLASS_POINTS; Advice.Pass)
    if answers == nil and type(ctx) == "table" and ctx.configID then
        return Memo("weights:" .. CtxKey(ctx) .. ":" .. tostring(preset.key) .. ":" .. tostring(Advice.LevelCounts(points)),
            function() return Advice.ForMe(ctx, preset, c.weights, Advice.Answers(), points) end)
    end
    return Advice.ForMe(ctx, preset, c.weights, answers or Advice.Answers(), points)
end

-- Kurzform der Anpassungen für eine Unterzeile: „2 Talente erst ab ihrer Lernstufe“ usw. → Text oder nil
function Advice.NotesShort(notes)
    local count = {}
    for _, n in ipairs(type(notes) == "table" and notes or {}) do count[n.kind] = (count[n.kind] or 0) + 1 end
    local out = {}
    if count.level then out[#out + 1] = Core.Plural(count.level, L.ADVICE_ADJ_LEVEL_ONE, L.ADVICE_ADJ_LEVEL_MANY) end
    if count.hit then out[#out + 1] = Core.Plural(count.hit, L.ADVICE_ADJ_HIT_ONE, L.ADVICE_ADJ_HIT_MANY) end
    if count.crit then out[#out + 1] = Core.Plural(count.crit, L.ADVICE_ADJ_CRIT_ONE, L.ADVICE_ADJ_CRIT_MANY) end
    if count.locked then out[#out + 1] = L.ADVICE_ADJ_LOCKED_SHORT end
    if #out == 0 then return nil end
    return L.ADVICE_ADJ_SHORT:format(table.concat(out, ", "))
end

-- Bestes des Modells einer berechneten Verteilung mit points Punkten (gemerkt). base (freiwillig, Advice.Base): die
-- vergebenen Punkte bleiben, gesucht wird nur der Rest (Optimize.BestOn). Gerechnet mit den Gewichten für deinen
-- Charakter (Advice.WeightsFor, Teile 3 und 4) für einen Baum mit total Punkten (Summe samt Punkten außerhalb des
-- Modells; ohne Angabe points). Im Zeichenlauf (Advice.Pass) wird eine neue Suche nur angemeldet: nil, "pending".
-- → Ergebnis von Optimize.Best oder nil (, "pending")
function Advice.Best(ctx, preset, points, base, total)
    local c = type(preset) == "table" and type(preset.computed) == "table" and preset.computed
    if not (c and type(c.weights) == "table") then return nil end
    local tree = Advice.Tree(ctx)
    if not tree then return nil end
    local weights, _, adjKey = Advice.WeightsFor(ctx, preset, nil, total or points)
    local id = ctx.configID .. ":" .. tostring(ctx.treeID) .. ":" .. tostring(preset.key) .. ":" .. tostring(points)
        .. ":" .. BaseKey(base) .. ":" .. tostring(adjKey)
    if bests[id] == nil then
        local store, main = bests, tonumber(preset.tree)
        if Deferring() then
            Enqueue("best:" .. id, function(tick)
                if store[id] == nil then store[id] = Optimize.BestOn(tree, weights, points, main, base, tick) or false end
            end, function() if store[id] == nil then store[id] = false end end)
            return nil, "pending"
        end
        store[id] = Optimize.BestOn(tree, weights, points, main, base) or false
    end
    return bests[id] or nil
end

-- Punkte, die der Charakter jetzt hat (frei + ausgegeben, Client).
function Advice.OwnPoints(ctx)
    local free, spent = Traits.Currency(ctx.configID, ctx.treeID)
    if not free then return nil end
    return free + (spent or 0)
end

-- Vorschau „Bestes mit n Punkten“ einer berechneten Verteilung: ein neuer Plan (kind "new", wie „Anpassen“ ohne Vorlage).
-- keep = true („Auf meine Punkte rechnen“, Spieltest 23.11.2026): baut auf den schon vergebenen Punkten auf
-- (Advice.Base) – „Übernehmen“ setzt dann nur die freien Punkte, keine Zahl im Baum wird rot; der Plan merkt das als
-- plan.keep (Advice.Rate bewertet ihn gegen das Beste auf denselben Punkten). Ohne vergebene Punkte das Beste von Grund
-- auf. Beides hält die Reihen-Sperre des Clients (Traits.Thresholds).
-- → Plan oder nil, Grund ("points": keine Punkte, "flat": mit so wenigen Punkten bringt nichts etwas – das Beste wäre
-- leer, "none": keine Werte oder keine Suche möglich)
function Advice.BestPlan(ctx, preset, points, keep)
    if not points or points <= 0 then return nil, "points" end
    local tree = Advice.Tree(ctx)
    local base, outside, outsidePoints = nil, {}, 0
    if keep then base, outside, outsidePoints = KeepBase(ctx, tree) end
    -- geladen wird per Klick: sofort rechnen, auch in einem Zeichenlauf (Advice.Now)
    local result = Advice.Now(Advice.Best, ctx, preset, points - outsidePoints, base, points)
    if not result then return nil, "none" end
    if result.points + outsidePoints == 0 then return nil, "flat" end
    local tpl = Optimize.Template(result, tree)
    for id, rank in pairs(outside) do
        tpl.nodes[id] = rank
        if base.entries[id] then tpl.choices[id] = base.entries[id] end
    end
    tpl.tree, tpl.primary = ctx.treeID, tonumber(preset.tree)
    -- from: Herkunft – die Zeile dieser Verteilung bleibt in „Vorlagen“ und „Empfehlung“ markiert (UI.PresetLoaded)
    return { kind = "new", scope = ctx.scope, tpl = tpl, from = preset.key, keep = base ~= nil or nil,
        name = L.ADVICE_BEST_NAME:format(points, Templates.PresetName(preset)) }
end

---------------------------------------------------------------------------
-- Eigener Baum aus den Antworten (Talentvorschläge je Charakter, Teil 5; Entscheidung des Nutzers vom 15.12.2026 „Ja,
-- als eigene Zeile (Empfohlen)“): Die Antwort „Überleben oder Schaden“ mischt die Teile der empfohlenen berechneten
-- Verteilung (Optimize.Mix), die Suche setzt daraus den Baum für 51 bzw. – mit dem Haken „Auf meine Punkte rechnen“ –
-- die eigenen Punkte, aufgebaut auf den vergebenen. Er steht als Zeile „Für dich gerechnet“ über den fertigen
-- Verteilungen; diese bleiben als Vergleich (Ampel: ihr Wert mit denselben Gewichten gegen den eigenen Baum).
---------------------------------------------------------------------------

-- Anteil a von Überleben je Antwort (Optimize.Mix): „ausgewogen“ (und keine Antwort) gibt die Gewichte der Verteilung
-- unverändert zurück; die beiden anderen verschieben je um ein Viertel.
Advice.MIX = { damage = 0.25, balanced = 0.5, survival = 0.75 }

function Advice.MixFactor(answers)
    return Advice.MIX[(answers or {}).survival or "balanced"] or 0.5
end

-- Hat die Verteilung Teile für die Mischung (computed.parts und weights)?
function Advice.HasParts(preset)
    local c = type(preset) == "table" and type(preset.computed) == "table" and preset.computed or nil
    return c ~= nil and type(c.parts) == "table" and type(c.weights) == "table"
end

-- Grundlage des eigenen Baums: die erste Empfehlung, wenn sie Teile hat, sonst die erste der Liste mit Teilen aus
-- demselben Baum und derselben Rolle (wie die Zielverteilung, Plan.Target). → Verteilung oder nil
function Advice.OwnBase(list)
    local first = type(list) == "table" and list[1]
    if not first then return nil end
    if Advice.HasParts(first.preset) then return first.preset end
    local tree, role = tonumber(first.preset.tree), Advice.Role(first.preset)
    for _, c in ipairs(list) do
        if Advice.HasParts(c.preset) and tonumber(c.preset.tree) == tree and Advice.Role(c.preset) == role then
            return c.preset
        end
    end
    return nil
end

-- Gewichte für den eigenen Baum: die Mischung (bei „ausgewogen“ genau computed.weights), danach die Anpassungen an den
-- Charakter (Advice.ForMe, Teile 3 und 4) für einen Baum mit points Punkten – mit 51 (ohne „Auf meine Punkte rechnen“)
-- ohne Teil 3. → weights, a, notes (Zeilen „Für dich angepasst“), key (Merkschlüssel der Anpassungen)
function Advice.OwnWeights(ctx, preset, answers, points)
    local c = preset.computed
    local a = Advice.MixFactor(answers)
    local weights = math.abs(a - 0.5) < 1e-9 and c.weights or Optimize.Mix(c.parts, a)
    local notes, key = {}, ""
    weights, notes, key = Advice.ForMe(ctx, preset, weights, answers, points)
    return weights, a, notes or {}, key or ""
end

-- Der eigene Baum. → { plan (kind "new", own = true, from = Grundlage), preset (Grundlage), value, points, split, a,
-- weights, notes } oder nil, Grund ("answers": nichts beantwortet, "none": keine berechnete Verteilung bzw. keine
-- Suche möglich, "tree": Baum noch nicht geliefert, "points": keine Punkte, "flat": noch bringt nichts etwas)
function Advice.OwnBuild(ctx, class, answers)
    answers = answers or Advice.Answers()
    if not Advice.Answered(answers) then return nil, "answers" end
    local preset = Advice.OwnBase(Advice.Recommend(ctx, class, answers))
    if not preset then return nil, "none" end
    local tree = Advice.Tree(ctx)
    if not tree then return nil, "tree" end
    local points, base, outside, outsidePoints = Plan.CLASS_POINTS, nil, {}, 0
    if answers.ownPoints then
        points = Advice.OwnPoints(ctx)
        if not points or points <= 0 then return nil, "points" end
        base, outside, outsidePoints = KeepBase(ctx, tree)
    end
    local weights, a, notes, adjKey = Advice.OwnWeights(ctx, preset, answers, points)
    local id = ctx.configID .. ":" .. tostring(ctx.treeID) .. ":" .. tostring(preset.key) .. ":" .. tostring(a) .. ":"
        .. tostring(points) .. ":" .. BaseKey(base) .. ":" .. adjKey
    if owns[id] ~= nil then return owns[id] or nil, owns[id] == false and "none" or nil end
    -- die Suche selbst unter "raw:" gemerkt (auch „nichts bringt etwas“), im Zeichenlauf nur angemeldet (Advice.Pass)
    local raw, store, main = "raw:" .. id, owns, tonumber(preset.tree)
    if store[raw] == nil then
        if Deferring() then
            Enqueue("own:" .. id, function(tick)
                if store[raw] == nil then
                    store[raw] = Optimize.BestOn(tree, weights, points - outsidePoints, main, base, tick) or false
                end
            end, function() if store[raw] == nil then store[raw] = false end end)
            return nil, "pending"
        end
        store[raw] = Optimize.BestOn(tree, weights, points - outsidePoints, main, base) or false
    end
    local result = store[raw]
    if not result then owns[id] = false return nil, "none" end
    if result.points + outsidePoints == 0 then return nil, "flat" end
    local tpl = Optimize.Template(result, tree)
    for nodeID, rank in pairs(outside) do
        tpl.nodes[nodeID] = rank
        if base.entries[nodeID] then tpl.choices[nodeID] = base.entries[nodeID] end
    end
    tpl.tree, tpl.primary = ctx.treeID, tonumber(preset.tree)
    local plan = { kind = "new", scope = ctx.scope, tpl = tpl, from = preset.key, keep = base ~= nil or nil, own = true,
        name = L.ADVICE_OWN_BUILD_NAME:format(Templates.PresetName(preset)) }
    owns[id] = { plan = plan, preset = preset, value = result.value, points = points, split = result.split, a = a,
        weights = weights, notes = notes, spells = result.spells }
    return owns[id]
end

-- Ampel einer fertigen Verteilung gegen den eigenen Baum: ihr Wert mit denselben Gewichten (Talente der Verteilung,
-- Zauber-IDs aus dem Client bzw. der Verteilung – Plan.SpellRanks) in Prozent des eigenen. Nur mit 51 Punkten (ohne
-- den Haken – sonst hätte die Verteilung mehr Punkte als der eigene Baum). → Prozent oder nil
function Advice.OwnShare(ctx, own, preset)
    if type(own) ~= "table" or own.points ~= Plan.CLASS_POINTS or (own.value or 0) <= 0 or type(preset) ~= "table" then
        return nil
    end
    local plan = Plan.FromPreset(preset, ctx)
    if not plan then return nil end
    local ranks = Plan.SpellRanks(plan, ctx)
    if type(ranks) ~= "table" then return nil end
    return Optimize.Value(own.weights, ranks) / own.value * 100
end

-- Bewerten: ein Plan (nil: der Baum, wie er steht – mit vorgemerkten Punkten) gegen das Beste des Modells mit genau
-- seinen Punkten. prefer: Schlüssel der Verteilung, die als Bezug gilt (die Empfehlung), sonst die deines Hauptbaums
-- mit dem besten Ergebnis. Bewertet werden die Verteilungen deines Hauptbaums und die gewünschte; all = true (die
-- Einzelheiten) alle der Klasse – jede Suche kostet im Spiel einige Millisekunden, darum nur auf Wunsch. Gibt es im
-- Hauptbaum keine berechnete Verteilung, zählen alle.
-- → { points, split, results (Templates.Rate), ref (eine davon), changes = { bis zu limit Zeilen, größter Wert zuerst } }
--   oder nil, Grund ("empty" | "none" | "tree" | "pending": im Zeichenlauf fehlt noch eine Suche, Advice.Pass)
function Advice.Rate(ctx, plan, prefer, limit, all)
    if not Advice.Tree(ctx) then return nil, "tree" end
    local ranks, split
    if plan then
        ranks, split = Plan.SpellRanks(plan, ctx)
    else
        -- der Baum, wie er steht: im Zeichenlauf einmal gelesen (Advice.Pass)
        ranks, split = Memo("now:" .. CtxKey(ctx), function()
            return Plan.SpellRanks({ tpl = Traits.Snapshot(ctx.configID, ctx.treeID, false) }, ctx)
        end)
    end
    -- ein Plan, der auf den vergebenen Punkten aufbaut (Advice.BestPlan mit keep), zählt gegen das Beste auf denselben
    -- Punkten – sonst hieße „Bestes mit n Punkten“ in der Bewertung weniger als 100 %; der Baum selbst und jeder andere
    -- Plan gegen das Beste von Grund auf (Spieltest 23.11.2026). Stehen inzwischen andere Punkte im Baum, als der Plan
    -- enthält, zählt auch er von Grund auf (sonst ginge die Bewertung über 100 %; code-reviewer 23.11.2026).
    local base, outsidePoints = nil, 0
    if type(plan) == "table" and plan.keep then
        local b, _, op = KeepBase(ctx, Advice.Tree(ctx))
        if b and HasBase(plan, b) then base, outsidePoints = b, op end
    end
    -- Gewichte für deinen Charakter (Teile 3 und 4) – dieselben wie für das Beste (für einen Baum mit den Punkten des
    -- Plans), sonst ginge die Bewertung über 100 %
    local total = 0
    for _, n in ipairs(type(split) == "table" and split or {}) do total = total + (tonumber(n) or 0) end
    local pending = false
    local opts = { all = all or nil, keep = function(preset) return prefer ~= nil and preset.key == prefer end,
        weights = function(preset) return (Advice.WeightsFor(ctx, preset, nil, total)) end,
        best = function(preset, points)
            local result, wait
            if base then
                result, wait = Advice.Best(ctx, preset, points - outsidePoints, base, points)
                if result or wait then pending = pending or wait == "pending" return result end
            end
            result, wait = Advice.Best(ctx, preset, points, nil, points)
            pending = pending or wait == "pending"
            return result
        end }
    local results, why = Templates.Rate(ranks, split, Core.PlayerClass(), 99, opts)
    if pending then return nil, "pending" end
    if not results and why == "none" and not all then
        opts.all = true
        results, why = Templates.Rate(ranks, split, Core.PlayerClass(), 99, opts)
        if pending then return nil, "pending" end
    end
    if not results then return nil, why end
    local points, main, most = 0, nil, -1
    for i, n in ipairs(split) do
        points = points + n
        if n > most then main, most = i, n end
    end
    local ref
    for _, r in ipairs(results) do if prefer and r.preset.key == prefer then ref = r end end
    if not ref then
        for _, r in ipairs(results) do
            if tonumber(r.preset.tree) == main and (not ref or r.pct > ref.pct) then ref = r end
        end
    end
    ref = ref or results[1]
    local changes = {}
    for _, row in ipairs(ref.more) do changes[#changes + 1] = row end
    for _, row in ipairs(ref.less) do changes[#changes + 1] = row end
    for _, row in ipairs(changes) do row.gain = row.theirs > row.mine end
    table.sort(changes, function(a, b)
        if math.abs(a.delta - b.delta) > 1e-9 then return a.delta > b.delta end
        return a.spell < b.spell
    end)
    for i = #changes, (limit or 3) + 1, -1 do changes[i] = nil end
    return { points = points, split = split, results = results, ref = ref, changes = changes }
end

-- Ampel einer Bewertung: "good" ab 95 %, "gold" ab 80 %, sonst "bad".
function Advice.Tone(pct)
    if (pct or 0) >= 95 then return "good" end
    if (pct or 0) >= 80 then return "gold" end
    return "bad"
end

-- Neue Welt bzw. andere Spezialisierung: Baum, Suchen und Eigenschaften neu lesen (Review 20.11.2026: sonst blieben
-- sie bis /reload). Knoten, Pfeile und die Werte je Talent ändern sich dazwischen nicht (die Schwellen: unten).
ns.On("PLAYER_ENTERING_WORLD", function() Advice.Forget() end)
ns.On("TRAIT_TREE_CHANGED", function() Advice.Forget() end)
-- Punkte geändert (gesetzt, vorgemerkt, übernommen, zurückgesetzt): die festen Schwellen hängen am Rest, den der Client
-- jetzt nennt, die Mindestränge an den vergebenen Punkten – Baum und Suchen neu (Advice.Tree; code-reviewer 23.11.2026)
ns.On("TRAIT_NODE_CHANGED", function() Advice.ForgetBest() end)
ns.On("TRAIT_CONFIG_UPDATED", function() Advice.ForgetBest() end)

-- Spielprüfung „talentcharakter“ (Talentvorschläge je Charakter, 15.12.2026; nur mit Entwicklerschalter, liest nur):
-- was ezTalent über den Charakter weiß (Teil 1), was es vorschlägt, welche Talente auf dieser Stufe noch nichts bewirken
-- (Teil 3) und mit welchen Werten und Treffergrenzen es rechnet (Teil 4). Ausgabe deutsch (Leitlinie 7, Diagnose).
function Advice.CheckCharacter(out)
    local facts = Advice.CharacterFacts()
    local class = Core.PlayerClass()
    out("Schalter „Empfehlung nach deinem Charakter“", Advice.CharacterOn() and "an" or "aus")
    out("Klasse, Stufe / Höchststufe", tostring(class) .. ", " .. tostring(facts.level) .. " / " .. tostring(facts.max))
    out("Hauptbaum (meiste Punkte)", facts.tree)
    out("Rolle laut ezCore (Quelle)", tostring(facts.role) .. " (" .. tostring(facts.roleFrom) .. ")")
    out("Hände (dual, 2h, shield, 1h)", facts.hands)
    out("Begleiter da / Familie laut Client", tostring(facts.pet) .. " / " .. tostring(facts.family))
    local talents = Core.Talents
    local configID = talents and talents.ConfigID and talents.ConfigID() or nil
    local ctx = configID and { configID = configID, treeID = talents.TreeID(configID) } or nil
    local answers = Advice.Answers()
    out("Talentgruppe / Antworten", tostring(Advice.Group()) .. " / Wofür " .. tostring(answers.content) .. ", Rolle "
        .. tostring(answers.role) .. ", Baum " .. tostring(answers.tree))
    local suggest = Advice.Suggest(facts, ctx, class, answers)
    for _, key in ipairs(Advice.SUGGEST_KEYS) do
        local x = suggest[key]
        out("Vorschlag " .. key, x and (tostring(x.value) .. " = " .. tostring(x.text) .. " (" .. tostring(x.why) .. ")")
            or "keiner (beantwortet oder nichts erkannt)")
    end
    local names = {}
    for spell, r in pairs(Advice.NotYet(class, facts.level, Core.KnowsSpell)) do
        names[#names + 1] = SpellText(spell) .. " ab " .. tostring(r.level)
    end
    table.sort(names)
    out("Talente, die auf dieser Stufe noch nichts bewirken", #names > 0 and table.concat(names, ", ") or "keine")
    local snap, when = Advice.Stats()
    if snap then
        out("Werte (" .. tostring(when) .. "): Treffer / Fernkampf / Zauber", tostring(snap.hit) .. " / "
            .. tostring(snap.rangedHit) .. " / " .. tostring(snap.spellHit))
        out("Werte: Krit / Fernkampf / Zauber", tostring(snap.crit) .. " / " .. tostring(snap.rangedCrit) .. " / "
            .. tostring(snap.spellCrit))
    else
        out("Werte", "gesperrt und noch nie offen gelesen")
    end
    for _, content in ipairs(Core.Content.Keys()) do
        out("Treffergrenze " .. content .. " (Gegner +" .. tostring(Core.Content.EnemyLevel(content)) .. ")",
            ("Nahkampf %.1f, zwei Waffen %.1f, Zauber %.1f"):format(Advice.HitCap("melee", content),
                Advice.HitCap("offhand", content), Advice.HitCap("spell", content)))
    end
end

if Core.Debug and Core.Debug.AddCheck then
    Core.Debug.AddCheck("talentcharakter", {
        owner = "ezTalent", title = "Talentvorschläge je Charakter: Fakten, Vorschläge, Lernstufe, Werte und Treffergrenzen",
        run = function(out) Advice.CheckCharacter(out) end,
    })
end
