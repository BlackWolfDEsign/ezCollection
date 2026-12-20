local _, ns = ...
local Core = ezCore

--[[
    Spielprüfungen statt langer /dump-Zeilen in docs/roadmap/ezTalent.md (Prüfung aller Module vom 05.12.2026,
    P3-uebergreifend-01; Entscheidung des Nutzers vom 03.12.2026: „/ez debug pruefe <name> (Empfohlen)“). Jede liest
    nur (auch im Kampf), Ausgabe deutsch wie alle Diagnosen.
      vermaechtnis   Punkt 9: freie Punkte des Vermächtnis-Baums „Abenteuer“ (quantity, maxQuantity, spent)
      talentfenster  Punkte 17 und 39: rechte Kante und Skala von Talentfenster und Bildschirm (Seitenteil außen?)
      talentknoten   Punkte 22 und 58: Gruppen und Bedingungen der Knoten, eine Bedingung im Einzelnen
      talentreset    Punkt 23: darf Blizzard Talente ändern, und lässt sich der Baum zurücksetzen?
      vorschaugruppe 15.12.2026: gemerkte Vorschau je Talentgruppe, Umstellung, Ziel für ezGear
      leistenvorlage 15.12.2026: Leisten-Layout aus der Rotation je eigener Vorlage
      wirkbeginn     19.12.2026: beginnt die Abklingzeit eines Zaubers mit Zauberzeit an seinem Beginn oder Ende?
                     (Rechenmodell, tools/talent_sim.lua: M.MECH.cdFromCastEnd) – schneidet 30 Sek. mit, nur außerhalb
                     des Kampfes
]]

local Call, Num = Core.Call, Core.Num
local function G(name) return rawget(_G, name) end

local function Open(value)
    if Core.IsSecret(value) then return "gesperrt" end
    return value
end

-- Konfiguration und Baum der aktiven Talentgruppe (ezCores Talents, sonst nil)
local function ConfigAndTree()
    local T = Core.Talents
    local config = T and Call(T.ConfigID)
    return config, config and T and Call(T.TreeID, config)
end

local Checks = {}
ns.Pruefschritte = Checks

function Checks.Legacy(out)
    local traits = G("C_Traits")
    local legacy = Constants and Constants.LegacyConsts
    local tree = legacy and Num(legacy.LEGACY_TREE_ADVENTURE_ID)
    if type(traits) ~= "table" or not tree then return out("Vermächtnis-Baum „Abenteuer“", "fehlt") end
    local config = Call(traits.GetConfigIDByTreeID, tree)
    out("Baum / Konfiguration", ("%s / %s"):format(tostring(tree), tostring(Open(config))))
    if config == nil or Core.IsSecret(config) then return end
    local list = Call(traits.GetTreeCurrencyInfo, config, tree, false)
    if type(list) ~= "table" or Core.IsSecret(list) then return out("GetTreeCurrencyInfo", Open(list)) end
    for i, c in ipairs(list) do
        out("Währung " .. i, ("quantity %s, maxQuantity %s, spent %s"):format(tostring(Open(c.quantity)),
            tostring(Open(c.maxQuantity)), tostring(Open(c.spent))))
    end
    if #list == 0 then out("GetTreeCurrencyInfo", "leer") end
end

function Checks.Window(out)
    local frame = G("PlayerSpellsFrame")
    local talents = frame and Core.Peek(frame, "TalentsFrame")
    if not (talents and talents.IsVisible and talents:IsVisible()) then return out("Talentfenster", "zu – erst öffnen") end
    local parent = G("UIParent")
    out("Talentfenster rechts", Call(talents.GetRight, talents))
    out("Talentfenster Skala", Call(talents.GetEffectiveScale, talents))
    out("Bildschirm rechts", Call(parent.GetRight, parent))
    out("Bildschirm Skala", Call(parent.GetEffectiveScale, parent))
end

Checks.MAX_NODES = 6
function Checks.Nodes(out)
    local traits = G("C_Traits")
    local config, tree = ConfigAndTree()
    if type(traits) ~= "table" or not (config and tree) then return out("Talentbaum", "keine Konfiguration") end
    out("Konfiguration / Baum", ("%s / %s"):format(tostring(config), tostring(tree)))
    local nodes = Call(traits.GetTreeNodes, tree)
    if type(nodes) ~= "table" or Core.IsSecret(nodes) then return out("GetTreeNodes", Open(nodes)) end
    out("Knoten", #nodes)
    local shown, condition = 0, nil
    for _, nodeID in ipairs(nodes) do
        local info = Call(traits.GetNodeInfo, config, nodeID)
        if type(info) == "table" and not Core.IsSecret(info) then
            local groups = type(info.groupIDs) == "table" and table.concat(info.groupIDs, ", ") or "–"
            local conds = type(info.conditionIDs) == "table" and info.conditionIDs or {}
            if #conds > 0 or shown < 2 then
                shown = shown + 1
                out("Knoten " .. tostring(nodeID), ("Gruppen %s; Bedingungen %s"):format(groups,
                    #conds > 0 and table.concat(conds, ", ") or "–"))
                condition = condition or conds[1]
            end
        end
        if shown >= Checks.MAX_NODES then break end
    end
    if condition then
        local c = Call(traits.GetConditionInfo, config, condition)
        if type(c) == "table" and not Core.IsSecret(c) then
            out("Bedingung " .. tostring(condition), ("spentAmountRequired %s, isGate %s, tooltipText „%s“"):format(
                tostring(Open(c.spentAmountRequired)), tostring(Open(c.isGate)), tostring(Open(c.tooltipText))))
        else
            out("Bedingung " .. tostring(condition), Open(c))
        end
    else
        out("Bedingungen", "keine gefunden")
    end
end

function Checks.Reset(out)
    local talents, traits = G("C_ClassTalents"), G("C_Traits")
    out("CanEditTalents", Open(Call(talents and talents.CanEditTalents)))
    local config, tree = ConfigAndTree()
    local info = config and tree and traits and Call(traits.GetTreeInfo, config, tree)
    out("cannotRefund", type(info) == "table" and not Core.IsSecret(info) and Open(info.cannotRefund) or "unbekannt")
end

-- Gemerkte Vorschau je Talentgruppe (15.12.2026, Plan.Group): aktive Gruppe, Merker der einmaligen Umstellung, je
-- Gruppe die gemerkte Vorschau und das Ziel, das ezGear für die aktive Gruppe nimmt (Plan.Followed)
function Checks.PreviewGroups(out)
    local Plan, Traits, Templates = ns.Plan, ns.Traits, ns.Templates
    local active, count = Traits.ActiveSpecGroup(), Traits.NumSpecGroups()
    out("Talentgruppen", ("aktiv %s von %s"):format(tostring(Open(active)), tostring(Open(count))))
    local root = ns.CharData("plan", false)
    out("Umstellung (groups1512)", (type(root) == "table" and root.groups1512) and "erledigt" or "noch nicht gelaufen")
    local scope = Templates.ClassScope()
    local groups = type(root) == "table" and type(root.groups) == "table" and root.groups or {}
    for group = 1, math.max(Num(count) or 1, Traits.MIN_GROUPS or 2) do
        local rec = type(groups[group]) == "table" and groups[group][scope] or nil
        out("Gruppe " .. group, type(rec) == "table" and ("%s „%s“%s"):format(tostring(rec.kind), tostring(rec.name or rec.key),
            rec.edited and " (geändert)" or "") or "keine Vorschau")
    end
    local ctx = Plan.ClassContext()
    local plan, how
    if ctx then plan, how = Plan.Followed(ctx) end
    out("Ziel für ezGear (aktive Gruppe)", plan and ("%s: „%s“"):format(tostring(how), tostring(plan.name or plan.key))
        or "keine Vorschau – Empfehlung oder deine Talente")
end

-- Leisten-Layout aus der Rotation der Vorlage (15.12.2026): sind ezBars und ezCombat da, und welche Rotation und wie
-- viele Fähigkeiten nähme jede eigene Vorlage mit dieser Wahl (laut ezBars, nur gelesen)
function Checks.BarsLayout(out)
    local Templates = ns.Templates
    local can, why = Templates.CanLayout()
    out("ezBars und ezCombat", can and "da" or ("fehlt: " .. tostring(why)))
    local scope, ctx, any = Templates.ClassScope(), ns.Plan.ClassContext(), false
    for _, name in ipairs(Templates.Names(scope)) do
        local tpl = Templates.Get(scope, name)
        if type(tpl) == "table" and tpl.barsLayout then
            any = true
            local rotation, how = Templates.LayoutRotation(scope, name, ctx)
            if rotation then
                local plan, reason = Templates.LayoutPlan(rotation.key)
                local said = plan and ("%d Fähigkeiten auf %d Seiten%s"):format(tonumber(plan.count) or 0,
                    type(plan.pages) == "table" and #plan.pages or 0, plan.same and ", liegt schon so" or "")
                    or ("ezBars: " .. tostring(reason))
                out("„" .. name .. "“", ("Rotation „%s“ (%s, %s): %s"):format(tostring(rotation.name), tostring(rotation.key),
                    tostring(how), said))
            else
                out("„" .. name .. "“", "keine Rotation: " .. tostring(how))
            end
        end
    end
    if not any then out("Vorlagen", "keine mit „Leisten-Layout aus der Rotation“") end
end

-- Beginn der Abklingzeit (19.12.2026, Rechenmodell F2.6e): Das Rechenmodell startet die Abklingzeit eines Zaubers mit
-- Zauberzeit an dessen Beginn; ob der Server sie erst am Ende startet, steht in keiner lokalen Quelle. Der Prüfschritt
-- schneidet eigene Zauber mit: Zeitpunkt von UNIT_SPELLCAST_START und UNIT_SPELLCAST_SUCCEEDED gegen startTime der
-- Abklingzeit laut Client (C_Spell.GetSpellCooldown). Nur außerhalb des Kampfes (dort ist nichts gesperrt); geeignet ist
-- jeder Zauber mit Zauberzeit und eigener Abklingzeit, den der Charakter hat (Ruhestein, Druide: Wildwuchs).
Checks.CAST_SECONDS = 30        -- Dauer des Mitschnitts
Checks.CAST_DELAY = 0.3         -- so lange nach dem Erfolg, bis der Client die Abklingzeit führt
Checks.CAST_GCD = 1.5           -- bis zu dieser Dauer gilt eine Abklingzeit als globale (kein Urteil daraus)
local castRecord
local CAST_EVENTS = { "UNIT_SPELLCAST_START", "UNIT_SPELLCAST_SUCCEEDED", "UNIT_SPELLCAST_INTERRUPTED",
    "UNIT_SPELLCAST_FAILED" }

-- Urteil aus drei Zeitpunkten: wem liegt der Beginn der Abklingzeit näher? (eigene Funktion für die Prüfungen)
function Checks.CastVerdict(castStart, castEnd, cooldownStart)
    if not (castStart and castEnd and cooldownStart) or castEnd - castStart < 0.5 then return nil end
    local toStart, toEnd = math.abs(cooldownStart - castStart), math.abs(cooldownStart - castEnd)
    if toEnd < toStart then return "end", toStart, toEnd end
    return "start", toStart, toEnd
end

local function CastFinish(rec, why)
    if castRecord ~= rec or rec.done then return end
    rec.done = true
    castRecord = nil
    for _, event in ipairs(CAST_EVENTS) do Core.UnregisterEvent("ezTalent", event, Checks.CastEvent) end
    if why then rec.out("Ergebnis", why) end
end

-- shot: { spell, startAt, endAt } des beendeten Zaubers – eine eigene Tabelle, denn bis zum Auslesen (CAST_DELAY) kann
-- schon der nächste Zauber beginnen und die Felder des Mitschnitts neu setzen (Wildwuchs, gleich danach Nachwachsen)
local function CastRead(rec, shot)
    if castRecord ~= rec or rec.done then return end
    local out = rec.out
    local spellApi = G("C_Spell")
    local info = type(spellApi) == "table" and Call(spellApi.GetSpellCooldown, shot.spell) or nil
    local start, duration = Num(Core.Peek(info, "startTime")), Num(Core.Peek(info, "duration"))
    local name = Core.SpellName(shot.spell) or tostring(shot.spell)
    if info == nil or Core.IsSecret(info) or not (start and duration) then
        out("Zauber", ("%s (%s)"):format(name, tostring(shot.spell)))
        return CastFinish(rec, "Abklingzeit gesperrt oder nicht lesbar – außerhalb des Kampfes wiederholen")
    end
    if duration <= Checks.CAST_GCD then
        -- nur die globale Abklingzeit: kein Urteil, weiter mitschneiden
        out("Zauber ohne eigene Abklingzeit", ("%s – nimm einen mit Zauberzeit und Abklingzeit (etwa den Ruhestein)"):format(name))
        return
    end
    local verdict, toStart, toEnd = Checks.CastVerdict(shot.startAt, shot.endAt, start)
    out("Zauber", ("%s (%s)"):format(name, tostring(shot.spell)))
    out("Zauberzeit gemessen", Core.Seconds(shot.endAt - shot.startAt, 2))
    out("Abklingzeit laut Client", Core.Seconds(duration, 1))
    if not verdict then return CastFinish(rec, "Zauberzeit unter 0,5 Sek. – kein Urteil möglich") end
    out("Beginn der Abklingzeit", ("%s nach dem Beginn des Zaubers, %s neben seinem Ende"):format(Core.Seconds(toStart, 2),
        Core.Seconds(toEnd, 2)))
    CastFinish(rec, verdict == "end"
        and "Die Abklingzeit beginnt am ENDE des Zaubers (Rechenmodell: cdFromCastEnd = true wäre richtig)"
        or "Die Abklingzeit beginnt am BEGINN des Zaubers (Rechenmodell rechnet schon so)")
end

-- Ereignisse des Spielers während des Mitschnitts; die Zauber-ID kann gesperrt sein (Leitlinie 6: dann nur gezählt)
function Checks.CastEvent(event, _, _, spell)
    local rec = castRecord
    if not rec or rec.done then return end
    local id = Num(spell)
    if not id then rec.locked = rec.locked + 1 return end
    if event == "UNIT_SPELLCAST_START" then
        rec.spell, rec.startAt = id, GetTime()
    elseif event == "UNIT_SPELLCAST_SUCCEEDED" then
        -- ohne vorherigen Beginn: Sofortzauber (kein UNIT_SPELLCAST_START) – für die Frage ungeeignet
        if rec.spell ~= id or not rec.startAt then return end
        -- die drei Werte festhalten und den Mitschnitt für den nächsten Zauber freigeben
        local shot = { spell = id, startAt = rec.startAt, endAt = GetTime() }
        rec.spell, rec.startAt = nil, nil
        C_Timer.After(Checks.CAST_DELAY, function() Core.Try("ezTalent", "Pruefschritte", function() CastRead(rec, shot) end) end)
    elseif rec.spell == id then
        rec.spell, rec.startAt = nil, nil       -- abgebrochen oder fehlgeschlagen
    end
end

-- run der Spielprüfung (seconds: nur für die Prüfungen im Stub)
function Checks.CastStart(out, seconds)
    seconds = seconds or Checks.CAST_SECONDS
    if castRecord then CastFinish(castRecord) end
    local rec = { out = out, locked = 0 }
    castRecord = rec
    local heard = 0
    for _, event in ipairs(CAST_EVENTS) do
        if Core.RegisterEvent("ezTalent", event, Checks.CastEvent, "player") then heard = heard + 1 end
    end
    out("Ereignisse angemeldet", ("%d von %d"):format(heard, #CAST_EVENTS))
    out("Mitschnitt", ("%s – jetzt einen Zauber mit Zauberzeit UND eigener Abklingzeit zu Ende wirken (Ruhestein; "
        .. "Druide: Wildwuchs auf dich), nicht im Kampf; das Ergebnis folgt hier"):format(Core.Seconds(seconds)))
    C_Timer.After(seconds, function()
        Core.Try("ezTalent", "Pruefschritte", function()
            if rec.locked > 0 and not rec.done then out("gesperrte Zauber-IDs (Kampf begonnen?)", rec.locked) end
            CastFinish(rec, "kein Zauber mit Zauberzeit und eigener Abklingzeit zu Ende gewirkt – noch einmal starten")
        end)
    end)
    return true
end

if Core.Debug and Core.Debug.AddCheck then
    Core.Debug.AddCheck("wirkbeginn", {
        owner = "ezTalent",
        title = "Abklingzeit eines Zaubers mit Zauberzeit: beginnt sie am Beginn oder am Ende des Zaubers? (30 Sek. Mitschnitt)",
        run = function(out) Checks.CastStart(out) end,
    })
    Core.Debug.AddCheck("vorschaugruppe", {
        owner = "ezTalent", combat = true,
        title = "Gemerkte Vorschau je Talentgruppe: aktive Gruppe, Umstellung, Vorschau je Gruppe, Ziel für ezGear",
        run = function(out) Checks.PreviewGroups(out) end,
    })
    Core.Debug.AddCheck("leistenvorlage", {
        owner = "ezTalent", combat = true,
        title = "Leisten zur Vorlage: Leisten-Layout aus der Rotation je eigener Vorlage (laut ezBars und ezCombat)",
        run = function(out) Checks.BarsLayout(out) end,
    })
    Core.Debug.AddCheck("vermaechtnis", {
        owner = "ezTalent", combat = true,
        title = "Vermächtnis „Abenteuer“: freie, höchste und ausgegebene Punkte laut Client",
        run = function(out) Checks.Legacy(out) end,
    })
    Core.Debug.AddCheck("talentfenster", {
        owner = "ezTalent", combat = true,
        title = "Talentfenster: rechte Kante und Skala gegen den Bildschirm (Platz für das Seitenteil außen)",
        run = function(out) Checks.Window(out) end,
    })
    Core.Debug.AddCheck("talentknoten", {
        owner = "ezTalent", combat = true,
        title = "Talentbaum: Gruppen und Bedingungen der Knoten, eine Bedingung mit Schwelle und Text",
        run = function(out) Checks.Nodes(out) end,
    })
    Core.Debug.AddCheck("talentreset", {
        owner = "ezTalent", combat = true,
        title = "Talente ändern und zurücksetzen: CanEditTalents und cannotRefund des Baums",
        run = function(out) Checks.Reset(out) end,
    })
end
