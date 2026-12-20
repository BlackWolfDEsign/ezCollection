local _, ns = ...
local Core = ezCore
local Traits = ns.Traits
local Templates = ns.Templates
local Advice = ns.Advice

--[[
    Ausrüstung zur Spielweise (Paket ezgear/talent-empfehlung; Wunsch des Nutzers vom 20.11.2026, wörtlich: „ganz zum
    schluss, anhand eztalent dem ausgewählten talentbaum/spielstil ausrüstung und waffen empfehlung geben? genau wie
    hier, bzw genau da mit einfließen lassen“ – „hier“ ist ezGears Vergleich im Tooltip).

    Welche Verteilung gilt (eine Stelle, ezGear fragt nur ab):
      1. Die Zielverteilung (Plan.Target, Teil A1 des Plans „Eine Zielverteilung, jede Wirkungsart“ vom 02.12.2026):
         deine Vorschau ("preview"), die gemerkte Vorschau ("remembered"), die übernommene eigene Vorlage ("applied"),
         sonst die erste Empfehlung des Fragebogens ("advice"). Hat sie selbst keine Ausrüstungswerte (recherchiert,
         eigene Vorlage), gelten die der nächsten berechneten Verteilung (weightsFrom). Jede davon gilt nur für deinen
         jetzigen Hauptbaum (oder ohne Punkte; Entscheidung des Nutzers vom 02.12.2026: „OK zur Empfehlung“) – mit der
         Vorschau eines anderen Baums zählen darum die Talente. Seit 15.12.2026 gelten die Antworten (Advice.Store,
         advice.groups[n]) und die gemerkte Vorschau (Plan.Recall, Plan.Group) je Talentgruppe: Nach einem Wechsel der
         Talentgruppe gilt, was die neue Gruppe gemerkt hat; die Vorschau am Reiter der anderen Spezialisierung zählt
         nicht (Plan.Followed).
      2. Sonst die berechnete Verteilung, der deine übernommenen Talente am nächsten kommen – dieselbe Rechnung wie
         „Bewerten“ (Advice.Rate: gegen das Beste des Modells mit genau deinen Punkten, Hauptbaum, sonst alle) –
         reason "talents", pct = Übereinstimmung in Prozent.
    Zweck (content, Teil A3): die Antwort „Wofür?“, sonst der Zweck der Verteilung (Advice.PurposeContent) – ezGear
    nimmt daraus die Gegnerstufe und „Leveln“.
    Die Werte selbst schreibt tools/talent_sim.lua in jede berechnete Verteilung (computed.gear: Gewichte je
    ezGear-Wert, bevorzugte Waffe, Waffen der Spielweise; Rechenmodell 3, Annahmen und Quellen in Sim.GEAR). Im Spiel
    wird nichts gerechnet, nur ausgewählt.

    Schnittstelle: ezCore.API("ezTalent").GearAdvice() → { weights, weapon, weapons, source, name, key, reason, pct, role
    ("damage" | "tank" | "healer"), range ("melee" | "ranged" | "caster"), goals (Prioritäten für ezGears Bewertung aus
    der Wirkung auf dich, 29.11.2026: { health, taken, dealt = { melee, ranged, spell }, heal, mana, crit, stat, solo };
    Sim.GearGoals), styleKey (style.key: raid, dungeon, solo, pvp, survival …), form, pet,
    content (Zweck: leveling, solo, dungeon, raid, pvp oder nil), targetSource ("preview" | "remembered" | "applied" |
    "advice" | "talents"; = reason), targetKey (Schlüssel der Vorauswahl der Zielverteilung, nil bei einer eigenen
    Vorlage), weightsFrom (Name der berechneten Verteilung, deren Werte gelten, wenn es nicht die Zielverteilung selbst
    ist) }. name ist der Name der Zielverteilung, key der Schlüssel der Verteilung mit den Werten.
    false (sicher keine: keine Punkte und kein Fragebogen, keine Verteilung mit Werten, Fehler beim Wählen – bis zur
    nächsten Änderung) oder nil (noch nicht lesbar: Baum beim Einloggen noch nicht geliefert; nichts gemerkt, die
    nächste Frage versucht es wieder). Dieselbe Tabelle bis zur nächsten Änderung (ezGears Zwischenspeicher vergleicht
    die Gewichte über die Tabelle) – nicht verändern. Ändert sich die Wahl (Talente, Antworten, Spezialisierung),
    meldet ezTalent EZTALENT_GEAR_CHANGED über ezCore; ezGear rechnet dann neu.
]]

local Gear = {}
ns.Gear = Gear

Gear.MESSAGE = "EZTALENT_GEAR_CHANGED"
Core.RegisterMessage(Gear.MESSAGE, "ezTalent",
    "Die Verteilung, deren Ausrüstungswerte für den Charakter gelten, kann sich geändert haben (Talente, Fragebogen, Spezialisierung, Vorschau geladen oder geschlossen, Vorlage übernommen; lesen über ezCore.API(\"ezTalent\").GearAdvice). Zuhörer: ezGear (Gewichtung „Automatisch“).")

local cache          -- Ergebnis (false = sicher nichts), gilt bis Gear.Changed
local cacheSet = false

-- Hat die Verteilung Ausrüstungswerte des Rechenmodells?
function Gear.Has(preset)
    local c = type(preset) == "table" and type(preset.computed) == "table" and preset.computed or nil
    local g = c and c.gear
    return type(g) == "table" and type(g.weights) == "table" and next(g.weights) ~= nil
end

-- Lage des eigenen Klassenbaums wie im Reiter (UI.Context ohne Fenster) → ctx oder nil
function Gear.Context()
    local configID = Traits.ClassConfigID and Traits.ClassConfigID()
    local treeID = configID and Traits.TreeOfConfig and Traits.TreeOfConfig(configID)
    if not (configID and treeID) then return nil end
    return { kind = "class", configID = configID, treeID = treeID, scope = Templates.ClassScope() }
end

-- Hauptbaum der übernommenen Talente → Nummer, Punkte gesamt (0: noch keine Punkte) | nil (nicht lesbar: der Client
-- hat den Baum noch nicht geliefert – Advice.Tree merkt sich nur Erfolge)
local function MainTree(ctx)
    if not Advice.Tree(ctx) then return nil end
    local snap = Traits.Snapshot(ctx.configID, ctx.treeID, true)
    if type(snap) ~= "table" then return nil end
    local _, split = ns.Plan.SpellRanks({ tpl = snap }, ctx)
    local main, most, points, tie = nil, 0, 0, false
    for i, n in ipairs(split or {}) do
        n = tonumber(n) or 0
        points = points + n
        if n > most then main, most, tie = i, n, false
        elseif n == most and n > 0 then tie = true end
    end
    -- Gleichstand zweier Bäume (1/1/0): kein Hauptbaum – die Zielverteilung wird dann nicht nach dem Baum gesperrt
    if tie then main = nil end
    return main, points, snap
end

-- Welche Verteilung gilt? → preset (mit computed.gear), reason ("preview" | "remembered" | "applied" | "advice" |
-- "talents"), pct (Übereinstimmung, wenn die Werte von der nächsten berechneten Verteilung kommen), target
-- (Plan.Target, nil bei "talents") | nil, "notready" | nil
function Gear.Build(class, ctx)
    class = class or Core.PlayerClass()
    ctx = ctx or Gear.Context()
    if not (class and ctx) then return nil, "notready" end
    local main, points, snap = MainTree(ctx)
    if not snap then return nil, "notready" end
    -- Zielverteilung für einen anderen Hauptbaum (Spezialisierung gewechselt, Vorschau eines anderen Baums): die
    -- Talente zählen (opts.tree, geprüft vor der Abbildung; Entscheidung des Nutzers vom 02.12.2026)
    local target, why = ns.Plan.Target(ctx, { ref = true, class = class, tree = points > 0 and main or nil })
    if why == "tree" then return nil, "notready" end
    if target and target.ref then return target.ref, target.source, target.pct, target end
    -- gefragt aus einem Zeichenlauf von ezTalent, eine Suche fehlt noch (Advice.Pass): noch nicht lesbar (Gear.Advice
    -- merkt das nicht); ist sie fertig, sagt Gear.Changed ezGear Bescheid (20.12.2026)
    if target and target.pending then
        Advice.WhenReady("gear", Gear.Changed)
        return nil, "notready"
    end
    if points == 0 then return nil end
    local rating, why = Advice.Rate(ctx, { tpl = snap }, nil, 0)
    if why == "tree" then return nil, "notready" end
    if why == "pending" then
        Advice.WhenReady("gear", Gear.Changed)
        return nil, "notready"
    end
    if type(rating) ~= "table" then return nil end
    local best = Gear.Has(rating.ref and rating.ref.preset) and rating.ref or nil
    if not best then
        for _, r in ipairs(rating.results or {}) do
            if Gear.Has(r.preset) and (not best or r.pct > best.pct) then best = r end
        end
    end
    if not best then return nil end
    return best.preset, "talents", best.pct
end

-- Zweck für ezGear (Teil A3): die Antwort „Wofür?“, sonst der Zweck der Zielverteilung, sonst der der Verteilung mit
-- den Werten (Advice.PurposeContent). → leveling | solo | dungeon | raid | pvp | nil, beantwortet? (true: aus „Wofür?“;
-- seit 16.12.2026 – ohne Antwort rechnet ezGear unter Stufe 60 mit „Leveln“, wie Advice.Suggest es vorschlägt; der
-- Schalter dafür steht in ezGear, Value.AssumesLeveling)
function Gear.Content(target, preset)
    local answer = Advice.Answers().content
    if type(answer) == "string" then return answer, true end
    return Advice.PurposeContent(target and target.preset) or Advice.PurposeContent(preset), false
end

-- → { weights, weapon, weapons, source, name, key, reason, pct, role, range, goals, styleKey, form, pet, content,
-- contentAnswered, targetSource, targetKey, weightsFrom } | false (sicher keine) | nil (noch nicht lesbar); zwischengespeichert bis
-- Gear.Changed. Alles als Kopie (goals über Core.CopyTable): die Daten von ns.COMPUTED gibt ezTalent nicht heraus.
function Gear.Advice()
    if cacheSet then return cache end
    -- ein Fehler landet in ezCores Fehlerliste unter ezTalent (Core.Try) und gilt bis zur nächsten Änderung als
    -- „keine“ – sonst rechnete jeder Tooltip neu und meldete den Fehler wieder (Review vor dem Merge)
    -- als Zeichenlauf (Advice.Pass, Review 20.12.2026): der Baum einmal gelesen, fehlende Suchen in Scheiben – bis dahin
    -- „noch nicht lesbar“ (nil, nicht gemerkt); danach meldet Gear.Changed die Wahl (Gear.Build, Advice.WhenReady)
    local ok, preset, reason, pct, target = Advice.Pass(Core.Try, "ezTalent", "GearAdvice", Gear.Build)
    if ok and reason == "notready" then return nil end
    local out = false
    if preset then
        local g = preset.computed.gear
        local weapons
        if type(g.weapons) == "table" then
            weapons = {}
            for i, w in ipairs(g.weapons) do weapons[i] = w end
        end
        local weights = {}
        for k, v in pairs(g.weights) do weights[k] = v end
        local style = type(preset.style) == "table" and preset.style or {}
        local own = Templates.PresetName(preset)
        local name = type(target) == "table" and type(target.name) == "string" and target.name ~= "" and target.name or own
        local targetPreset = type(target) == "table" and type(target.preset) == "table" and target.preset or nil
        -- Werte von einer anderen Verteilung als der Zielverteilung (eigene Vorlage, recherchiert): ihr Name
        local from = type(target) == "table" and targetPreset ~= preset and own or nil
        local content, answered = Gear.Content(target, preset)
        out = { weights = weights, role = style.role, range = style.range,
            weapon = type(g.weapon) == "string" and g.weapon or nil, weapons = weapons,
            source = g.source or preset.computed.model, name = name, key = preset.key,
            reason = reason, pct = pct, goals = type(g.goals) == "table" and Core.CopyTable(g.goals) or nil,
            styleKey = type(style.key) == "string" and style.key or nil, form = style.form, pet = style.pet,
            content = content, contentAnswered = answered, targetSource = reason,
            targetKey = targetPreset and targetPreset.key or nil, weightsFrom = from }
    end
    cache, cacheSet = out, true
    return out
end

-- Die Wahl kann sich geändert haben: vergessen und ezGear Bescheid geben
function Gear.Changed()
    cache, cacheSet = nil, false
    Core.Fire(Gear.MESSAGE)
end

-- Ereignisse wie im Reiter (UI.lua, Effects.lua); ein im Client unbekanntes Ereignis ist harmlos (Core.RegisterEvent).
-- ACTIVE_TALENT_GROUP_CHANGED seit 15.12.2026: Die gemerkte Vorschau gilt je Talentgruppe (Plan.Group) – nach dem
-- Wechsel gilt die der neuen Gruppe, ezGear rechnet neu (EZTALENT_GEAR_CHANGED).
for _, event in ipairs({ "PLAYER_ENTERING_WORLD", "TRAIT_CONFIG_UPDATED", "TRAIT_CONFIG_LIST_UPDATED",
    "TRAIT_TREE_CHANGED", "ACTIVE_COMBAT_CONFIG_CHANGED", "PLAYER_TALENT_UPDATE", "PLAYER_SPECIALIZATION_CHANGED",
    "ACTIVE_TALENT_GROUP_CHANGED", "CHARACTER_POINTS_CHANGED" }) do
    ns.On(event, Gear.Changed)
end

ns.API.GearAdvice = function() return Gear.Advice() end
