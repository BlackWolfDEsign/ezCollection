local _, ns = ...
local Core = ezCore

--[[
    Spielprüfungen statt langer /run- und /dump-Zeilen in docs/roadmap/ezCombat.md (Prüfung aller Module vom
    05.12.2026, P3-uebergreifend-01; Entscheidung des Nutzers vom 03.12.2026: „/ez debug pruefe <name> (Empfohlen)“).
    Jede liest nur (auch im Kampf) und schreibt, was die Zeile vorher zeigte; geheime Werte heißen „gesperrt“ und
    werden nie verglichen (Leitlinie 6). Entwicklerwerkzeug, Ausgabe deutsch.
      schadensmesser  Stufe 3 (Punkt 37, „Zu Stufe 3“): Blizzards Schadensmesser, gesperrte GUIDs und Summen
      pandemie        Punkt 9: Blizzards „neu setzen“-Fenster der eigenen DoTs am Ziel (Übertrag, ab wann ezCombat
                      meldet; gesperrt: Dauer-Objekt „null“ – P4-ezCombat-09 und -21)
      warnzeit        Spieltest vom 15.12.2026 (Siegel des Furors): eigene Buffs auf dir – Dauer, Rest, Übertrag, ab
                      wann ezCombat „läuft aus“ meldet und nach welcher Regel; was „Eigene Buffs“ über sie weiß
      kontrolle       Spieltest vom 15.12.2026 (Bild 4, entwaffnet): Blizzards Anzeige des Kontrollverlusts, ob ezCombat
                      zurücktritt, und was die Anzeige über dem Charakter je Platz trägt
      brandmal        Punkt 29: Talent Dämonisches Brandmal (1293695) abfragbar?
      combopunkte     Punkt 75: Combo-Punkte und ihr Höchstwert gesperrt?
      assistent       Punkt 94: Blizzards Kampfempfehlung und das Leuchten am Aktionsknopf
      gestalt         Prüfung vom 19.12.2026 (Lücke d): Gibt das Spiel die Gestaltleiste im Kampf heraus? Je Platz
                      „aktiv“ und Zauber aus GetShapeshiftFormInfo, dazu GetShapeshiftFormID, was ezCore daraus
                      liest und welche Rotation „Nach Talentbaum“ nimmt (Druide: Katze im Kampf, auch nach /reload)
      volk            Prüfung vom 19.12.2026 (Himmelsgeborene): die drei Werte von UnitRace, die Volk-ID laut ezCore
                      und welche Volksfähigkeiten ezCombat für dieses Volk führt
      auraquelle      „verfehlt“ in der Gruppe (16.12.2026, RotationOrigin.lua): je Weg, ob das Spiel die Herkunft
                      einer neuen Aura am Ziel offen nennt – eigene Auren über den Filter HARMFUL|PLAYER, der Filter je
                      Instanz, die Nutzlast des letzten UNIT_AURA im Kampf, die DoTs der Rotation nach Namen
      zielkennung     Spieltest vom 20.12.2026 (Dungeon, A–B–A): was das Spiel über das Ziel offen nennt (GUID, Name,
                      Markierung, Plakette samt Token, UnitIsUnit, Einstufung, Stufe) und unter welchem Schlüssel die
                      Rotation ihr Wissen ablegt (RotationState, Abschnitt „Plaketten“); dazu Ressource, die Schalter
                      fürs Mitzählen, je DoT Zustand und Herkunft und die letzten eigenen Würfe (ID gesperrt?, Weg
                      zum Namen, Schlüssel) – Spielbefund nach der Plakette, ebenfalls 20.12.2026
      gegnerzahl      Mehrere Gegner (V-1, V-2; 20.12.2026): je Plakette Token, Schlüssel, ob das Spiel feindlich, tot,
                      im Kampf und Bedrohung offen nennt, ob sie für den Flächenmodus zählt und welche deiner DoTs
                      ezCombat dort laufen weiß; Schalter, Zahl, Schwelle; dazu die Zeile „DoT fehlt auf einem
                      anderen Gegner“ (Schalter und was sie gerade sagt) und je DoT Blizzards Merkmal an der Plakette
                      (zeigt ihn / zeigt ihn nicht / unbekannt, mit Quelle; PlateDots.Personal, 20.12.2026)
]]

local Call = Core.Call
local function G(name) return rawget(_G, name) end

local function Secret(value)
    if Core.IsSecret(value) then return "gesperrt" end
    return value
end

local Checks = {}
ns.Pruefschritte = Checks

function Checks.DamageMeter(out)
    local DM = G("C_DamageMeter")
    if type(DM) ~= "table" then return out("C_DamageMeter", "fehlt") end
    out("IsDamageMeterAvailable", Secret(Call(DM.IsDamageMeterAvailable)))
    out("im Kampf", Core.InCombat())
    local session = Enum and Enum.DamageMeterSessionType and Enum.DamageMeterSessionType.Current
    local kind = Enum and Enum.DamageMeterType and Enum.DamageMeterType.DamageDone
    for _, unit in ipairs({ "player", "party1" }) do
        -- zuerst IsSecret: eine gesperrte GUID wird weder mit nil verglichen noch weitergereicht (Leitlinie 6);
        -- Blizzard nimmt gesperrte Argumente hier nur von unverunreinigtem Code (GetCombatSessionSourceFromType:
        -- SecretArguments = "AllowedWhenUntainted", DamageMeterDocumentation.lua, Build 1.60.1.71427). Das Auslassen
        -- ist erwartet und heißt deshalb nicht „Fehler:“ – das bleibt einem echten Fehler der Abfrage vorbehalten.
        local guid = Call(G("UnitGUID"), unit)
        local locked = Core.IsSecret(guid)
        if not locked and guid == nil then
            out(unit, "nicht da")
        else
            out(unit .. ": GUID gesperrt", locked)
            if locked then
                out(unit .. ": Quelle im Messer",
                    "ausgelassen (GUID gesperrt; Blizzard nimmt gesperrte Argumente nur von unverunreinigtem Code)")
            else
                local ok, source = pcall(DM.GetCombatSessionSourceFromType, session, kind, guid)
                if not ok then
                    out(unit .. ": Quelle im Messer", "Fehler: " .. tostring(source))
                elseif Core.IsSecret(source) then
                    out(unit .. ": Quelle im Messer", "gesperrt")
                elseif type(source) ~= "table" then
                    out(unit .. ": Quelle im Messer", tostring(source))
                else
                    out(unit .. ": Summe gesperrt", Core.IsSecret(source.totalAmount))
                end
            end
        end
    end
    out("AbbreviateLargeNumbers da", type(G("AbbreviateLargeNumbers")) == "function")
end

-- Übertrag beim neu Setzen (P4-ezCombat-21): je eigenem DoT am Ziel, was GetRefreshCarryOverDuration meldet, ab wann
-- ezCombat „neu setzen“ meldet und nach welcher Regel (Auras.WarnRule; seit dem 15.12.2026 heißt ein gemeldetes 0
-- „nimmt nichts mit“: nur die feste Warnzeit plus Zauberzeit). Dazu die gesperrten eigenen Auren: Sagt Blizzards
-- Dauer-Objekt „null“ (dauerhaft, IsZero), und wie viele ließ das letzte Lesen im Kampf deshalb oder wegen über 60 s
-- Gesamtdauer aus (P4-ezCombat-09)?
Checks.PANDEMIC_MAX = 6      -- so viele eigene Auren am Ziel
-- Grund aus Auras.WarnRule in Worten (Tabelle „Warnzeiten“ in docs/roadmap/ezCombat.md)
Checks.RULES = {
    fixed = "feste Warnzeit plus Zauberzeit",
    short = "30 % der Dauer (kurze Wirkung)",
    nocarry = "feste Warnzeit – das Spiel meldet 0 Übertrag",
    carry = "Übertragsfenster des Spiels",
    assumed = "30 % der Dauer – Pandemie angenommen (kein Wert vom Spiel)",
}
function Checks.RuleText(rule) return Checks.RULES[rule] or tostring(rule) end
local function Seconds(value)
    if Core.IsSecret(value) then return "gesperrt" end
    local number = Core.Num(value)
    if not number then return tostring(value) end
    return Core.Seconds(number, 1)
end

-- Ein offen gelesener eigener DoT: Dauer, Rest, Übertrag und ab wann ezCombat „neu setzen“ meldet.
local function PandemicAura(out, A, index, aura)
    local id, instance = aura.spellId, aura.auraInstanceID
    local name = (not Core.IsSecret(aura.name) and aura.name) or "?"
    out("DoT " .. index, ("%s (%s)"):format(tostring(name), tostring(Secret(id))))
    local duration, expires = Core.Num(aura.duration), Core.Num(aura.expirationTime)
    out("  Dauer / Rest", Seconds(duration) .. " / " .. (expires and Seconds(expires - GetTime()) or "?"))
    if Core.IsSecret(instance) then return out("  auraInstanceID", "gesperrt") end
    local carry = Call(A.GetRefreshCarryOverDuration, "target", instance)
    local plain = Core.Num(carry)
    local kind
    if Core.IsSecret(carry) then
        kind = "gesperrt"
    elseif carry == nil then
        kind = "kein Wert"
    elseif plain == 0 then
        kind = "0 – nimmt nichts mit"
    else
        kind = "über 0 – Pandemie-Fenster"
    end
    out("  GetRefreshCarryOverDuration", Seconds(carry) .. " (" .. kind .. ")")
    local Auras = ns.Auras
    if not (Auras and Auras.WarnRule and duration) then return end
    local entry = { spellId = Core.Num(id), name = name ~= "?" and name or nil, duration = duration, instance = instance }
    local at, rule = Auras.WarnRule(entry, "target")
    out("  ezCombat meldet „neu setzen“ ab Rest", Seconds(at) .. " (" .. Checks.RuleText(rule) .. ")")
end

function Checks.Pandemic(out)
    local A = G("C_UnitAuras")
    if type(A) ~= "table" then return out("C_UnitAuras", "fehlt") end
    out("Warnzeit „DoT läuft aus“ (Einstellung)", Seconds(ns.S and ns.S.dotWarn))
    local any = false
    for index = 1, Checks.PANDEMIC_MAX do
        local aura = Call(A.GetAuraDataByIndex, "target", index, "HARMFUL|PLAYER")
        if Core.IsSecret(aura) then
            any = true
            out("DoT " .. index, "gesperrt")
        elseif type(aura) == "table" then
            any = true
            PandemicAura(out, A, index, aura)
        else
            break
        end
    end
    if not any then out("eigener DoT am Ziel", "keiner – erst einen DoT legen") end
    -- gesperrte eigene Auren: Dauer-Objekt „null“ (dauerhaft)?
    local scan = Core.Auras and Core.Auras.Scan
    if type(scan) == "function" then
        local ok, list = pcall(scan, "target", "HARMFUL|PLAYER",
            { keepSecret = true, durations = true, max = Checks.PANDEMIC_MAX })
        local zero, other, locked = 0, 0, 0
        for _, entry in ipairs(ok and type(list) == "table" and list or {}) do
            local object = entry.secret and entry.durationObject or nil
            if not Core.IsSecret(object) and object ~= nil and type(object.IsZero) == "function" then
                local okZero, isZero = pcall(object.IsZero, object)
                if not okZero or Core.IsSecret(isZero) then
                    locked = locked + 1
                elseif isZero == true then
                    zero = zero + 1
                else
                    other = other + 1
                end
            end
        end
        out("gesperrte eigene Auren: Dauer-Objekt null / nicht null / unbekannt", ("%d / %d / %d"):format(zero, other, locked))
    end
    local diag = ns.Auras and ns.Auras.Diag and ns.Auras.Diag()
    out("letztes Lesen im Kampf: übergangen (dauerhaft oder über 60 s)", diag and tostring(diag.lasting or 0) or "noch keins")
end

-- Eigene Buffs auf dir (Spieltest vom 15.12.2026: „"siegel des furors" als beispiel wird zu früh erneut angezeigt“):
-- je offen gelesenem Buff Dauer, Rest, Übertrag laut Spiel und ab wann ezCombat „läuft aus“ meldet (Buffs.WarnAt,
-- dieselbe Regel wie für DoTs), dazu was „Eigene Buffs“ (Buffs.lua) über ihn weiß: gelesen, gesperrt-unbekannt,
-- neu gewirkt, gezählt. Gesperrt (im Kampf) steht nur „gesperrt“ – nichts wird verglichen.
Checks.BUFFS_MAX = 12
function Checks.WarnTimes(out)
    local A = G("C_UnitAuras")
    if type(A) ~= "table" then return out("C_UnitAuras", "fehlt") end
    out("Warnzeit (Einstellung, eine für DoTs, HoTs und Buffs)", Seconds(ns.S and ns.S.dotWarn))
    out("im Kampf", Core.InCombat())
    local tracked = ns.Buffs and ns.Buffs.Tracked and ns.Buffs.Tracked() or {}
    local any = false
    for index = 1, Checks.BUFFS_MAX do
        local aura = Call(A.GetAuraDataByIndex, "player", index, "HELPFUL|PLAYER")
        if Core.IsSecret(aura) then
            any = true
            out("Buff " .. index, "gesperrt")
        elseif type(aura) == "table" then
            any = true
            local name = (not Core.IsSecret(aura.name) and aura.name) or "?"
            local duration, expires = Core.Num(aura.duration), Core.Num(aura.expirationTime)
            out("Buff " .. index, ("%s (%s)"):format(tostring(name), tostring(Secret(aura.spellId))))
            out("  Dauer / Rest", Seconds(duration) .. " / "
                .. ((expires and expires > 0) and Seconds(expires - GetTime()) or "dauerhaft"))
            local instance = aura.auraInstanceID
            if not Core.IsSecret(instance) and instance ~= nil then
                out("  GetRefreshCarryOverDuration", Seconds(Call(A.GetRefreshCarryOverDuration, "player", instance)))
            end
            if duration and duration > 0 and ns.Buffs and ns.Auras and ns.Auras.WarnRule then
                local at, rule = ns.Auras.WarnRule({ spellId = Core.Num(aura.spellId), name = name ~= "?" and name or nil,
                    duration = duration, instance = instance }, "player")
                out("  ezCombat meldet „läuft aus“ ab Rest", Seconds(at) .. " (" .. Checks.RuleText(rule) .. ")")
            end
            local known = name ~= "?" and tracked[name] or nil
            if known then
                local state = known.recast and "neu gewirkt, Ablauf erst nach dem nächsten offenen Lesen"
                    or (known.stale and "gesperrt, unbekannt – keine Warnung")
                    or (known.counted and "gezählt") or "gelesen"
                out("  „Eigene Buffs“ weiß", state)
            end
        else
            break
        end
    end
    if not any then out("eigener Buff auf dir", "keiner") end
end

-- Kontrollverlust (Spieltest vom 15.12.2026, Bild 4: Krieger/Paladin entwaffnet, Blizzards „Entwaffnet 4,0 Sek.“ und
-- darüber ein Teil der ezCollection mit derselben Restzeit): Ist Blizzards Anzeige zu sehen (oder nur ihre Vorschau im
-- Bearbeitungsmodus), wie viele Effekte nennt das Spiel, treten gesperrte Plätze zurück (Symbol.YieldsToBlizzard) – und
-- was trägt die Anzeige über dem Charakter je Platz: Eintrag, Zauber, Zustand „noch nicht bereit“ (Tönung, Spirale), ob
-- Blizzard für diesen Zauber eine Sperre aus Kontrollverlust nennt (C_Spell.GetSpellLossOfControlCooldownInfo:
-- isActive) und ob der Platz deshalb zurücktritt (Symbol.Yielded). Gesperrtes heißt „gesperrt“.
function Checks.LossOfControl(out)
    local Symbol = ns.Symbol
    if not Symbol then return out("Anzeige über dem Charakter", "fehlt") end
    out("Blizzards Anzeige zu sehen (LossOfControlFrame)", Symbol.BlizzardLossOfControl())
    out("nur Blizzards Vorschau (Bearbeitungsmodus)", Symbol.BlizzardLossOfControlPreview())
    local LoC = G("C_LossOfControl")
    out("aktive Effekte (C_LossOfControl)",
        type(LoC) == "table" and Secret(Call(LoC.GetActiveLossOfControlDataCount)) or "fehlt")
    out("Schalter „Bei Kontrollverlust Blizzards Anzeige den Vortritt lassen“", ns.Enabled("symbolLossOfControl"))
    out("gesperrte Plätze treten zurück", Symbol.YieldsToBlizzard())
    -- Rotation: übersprungene Schritte (Rotation.LockedByControl, Entscheidung vom 15.12.2026 „Nächsten freien zeigen“)
    local Rotation = ns.Rotation
    local rotation = Rotation and Rotation.LockedByControl and Rotation.Selected()
    if rotation then
        local skipped = {}
        for _, step in ipairs(Rotation.Steps(rotation) or {}) do
            local spell, name = Rotation.StepSpell(step)
            if name and Rotation.LockedByControl(spell, name) then skipped[#skipped + 1] = name end
        end
        out("Rotation überspringt (gesperrt)", skipped[1] and table.concat(skipped, ", ") or "nichts")
        out("Rotation schlägt vor", tostring(Rotation.state and Rotation.state.name or "–"))
    end
    local frame = Symbol.Frame()
    out("Anzeige über dem Charakter: zu sehen / Deckkraft", tostring(frame:IsShown()) .. " / " .. tostring(Secret(frame:GetAlpha())))
    out("Ebenen bereit (Trank, Stein, Rettung) – treten nie zurück", Symbol.Held())
    local spellApi = G("C_Spell")
    for _, slot in ipairs(Symbol.SLOTS) do
        local key, entry = Symbol.Top(slot)
        if not key then
            out("Platz " .. slot, "leer")
        else
            local spell = entry.spell
            out("Platz " .. slot, ("%s – %s"):format(tostring(key), tostring(Secret(spell) or "ohne Zauber")))
            local wait = Symbol.Wait(slot)
            if wait then
                out("  noch nicht bereit", ("Tönung %s, Spirale %s, Abklingzeit %s"):format(tostring(wait.tint),
                    tostring(wait.spiral == true), tostring(wait.cooldown == true)))
            end
            if spell ~= nil and not Core.IsSecret(spell) and type(spellApi) == "table" then
                local info = Call(spellApi.GetSpellLossOfControlCooldownInfo, spell)
                local active = type(info) == "table" and Core.Peek(info, "isActive") or nil
                out("  Sperre aus Kontrollverlust (isActive)", Core.IsSecret(info) and "gesperrt" or Secret(active))
            end
            -- auch für einen Platz, der zurücktritt (dann ohne Tönung): was das Spiel zum Zauber sagt
            local state = ns.Readiness and ns.Readiness.State(spell) or nil
            if state then
                out("  laut Spiel: nutzbar / in Reichweite / Abklingzeit", ("%s / %s / %s"):format(tostring(state.usable),
                    tostring(state.inRange), tostring(state.cooldown and state.cooldown.kind)))
            end
            out("  tritt zurück", Symbol.Yielded(slot))
        end
    end
end

Checks.BRAND = 1293695       -- Dämonisches Brandmal (SpellName.csv, Build 1.60.1.71427)
function Checks.Brand(out)
    out("Dämonisches Brandmal gelernt (KnowsSpell)", Call(Core.KnowsSpell, Checks.BRAND))
    out("im Zauberbuch (SpellInBook)", Call(Core.SpellInBook, Checks.BRAND))
    out("Weiter", "/ez debug pruefe schritte zeigt, ob die Rotation Sengender Schmerz (5676) gerade zulässt")
end

function Checks.ComboPoints(out)
    local points = Call(G("GetComboPoints"), "player", "target")
    local kind = Enum and Enum.PowerType and Enum.PowerType.ComboPoints
    local most = kind and Call(G("UnitPowerMax"), "player", kind)
    out("im Kampf", Core.InCombat())
    out("GetComboPoints gesperrt", Core.IsSecret(points))
    out("Höchstwert (UnitPowerMax) gesperrt", Core.IsSecret(most))
    out("Combo-Punkte", Secret(points))
    out("Höchstwert", Secret(most))
end

function Checks.Assisted(out)
    local AC = G("C_AssistedCombat")
    if type(AC) ~= "table" then
        out("C_AssistedCombat", "fehlt")
    else
        out("IsAvailable", Secret(Call(AC.IsAvailable)))
        out("GetNextCastSpell(false)", Secret(Call(AC.GetNextCastSpell, false)))
        local list = Call(AC.GetRotationSpells)
        out("GetRotationSpells", Core.IsSecret(list) and "gesperrt" or (type(list) == "table" and #list or list))
    end
    local overlay = G("C_SpellActivationOverlay")
    out("IsSpellOverlayed(686)", type(overlay) == "table" and Secret(Call(overlay.IsSpellOverlayed, 686)) or "fehlt")
    out("im Kampf", Core.InCombat())
end

---------------------------------------------------------------------------
-- Herkunft einer neuen Aura am Ziel (16.12.2026, „verfehlt“ in der Gruppe; Wege in RotationOrigin.lua)
---------------------------------------------------------------------------
-- Im Kampf mit Ziel ausführen (außerhalb des Kampfes gibt das Spiel alles offen heraus – dann sagt die Zeile
-- „Ergebnis“ nichts über den Kampf). Jede Abfrage geschützt; gesperrte Werte heißen „gesperrt“ und werden nie
-- verglichen (Leitlinie 6). Zum Schluss eine Zeile: über welchen Weg ezCombat die Herkunft jetzt bestimmen kann.
Checks.SOURCE_MAX = 6        -- so viele Auren je Weg zeigt der Prüfschritt

local function ErrorText(problem)
    if Core.IsSecret(problem) then return "Fehler (gesperrt)" end
    local text = tostring(problem or "?"):gsub("^.-:%d+: ", "")
    return "Fehler: " .. text
end

-- 1. eigene schädliche Auren am Ziel über den Filter; → erste offene auraInstanceID (für Schritt 2)
local function SourceOwnAuras(out, Origin, A)
    local filter, first = Origin.FILTER, nil
    local ids = A.GetUnitAuraInstanceIDs
    if type(ids) ~= "function" then
        out("1a GetUnitAuraInstanceIDs", "fehlt")
    else
        local ok, list = pcall(ids, "target", filter, Origin.MAX)
        if not ok then
            out("1a GetUnitAuraInstanceIDs", ErrorText(list))
        elseif Core.IsSecret(list) or type(list) ~= "table" then
            out("1a GetUnitAuraInstanceIDs", "gesperrt")
        else
            local shown, locked = {}, 0
            for _, raw in ipairs(list) do
                local id = Core.Num(raw)
                if not id then
                    locked = locked + 1
                else
                    first = first or id
                    if #shown < Checks.SOURCE_MAX then shown[#shown + 1] = tostring(id) end
                end
            end
            out("1a GetUnitAuraInstanceIDs", ("%d eigene, %d gesperrt%s"):format(#list, locked,
                shown[1] and (" – IDs " .. table.concat(shown, ", ")) or ""))
        end
    end
    local slots = A.GetAuraSlots
    if type(slots) ~= "function" then
        out("1b GetAuraSlots", "fehlt")
    else
        local result = { pcall(slots, "target", filter) }
        if not result[1] then
            out("1b GetAuraSlots", ErrorText(result[2]))
        else
            local count, locked = 0, 0
            for index = 3, #result do                      -- result[2]: Fortsetzung, dann die Plätze
                count = count + 1
                if Core.IsSecret(result[index]) then locked = locked + 1 end
            end
            out("1b GetAuraSlots", ("%d Plätze, %d gesperrt"):format(count, locked))
        end
    end
    local byIndex = A.GetAuraDataByIndex
    if type(byIndex) ~= "function" then
        out("1c GetAuraDataByIndex", "fehlt")
        return first
    end
    local any = false
    for index = 1, Checks.SOURCE_MAX do
        local ok, aura = pcall(byIndex, "target", index, filter)
        local label = ("1c GetAuraDataByIndex %d"):format(index)
        if not ok then
            any = true
            out(label, ErrorText(aura))
            break
        elseif Core.IsSecret(aura) then
            any = true
            out(label, "gesperrt (ganze Aura)")
        elseif type(aura) ~= "table" then
            break
        else
            any = true
            local id = Core.Peek(aura, "auraInstanceID")
            if Core.IsSecret(id) then
                out(label, "offen, auraInstanceID gesperrt")
            else
                first = first or Core.Num(id)
                out(label, "offen, auraInstanceID " .. tostring(Core.Num(id)))
            end
        end
    end
    if not any then out("1c GetAuraDataByIndex", "keine eigene Aura am Ziel – erst einen DoT legen") end
    return first
end

-- 3. letztes UNIT_AURA am Ziel im Kampf (State.LastTargetEvent)
local function SourceEvent(out, event, now)
    if not event then return out("3 Letztes UNIT_AURA am Ziel im Kampf", "noch keins – im Kampf einen DoT legen") end
    out("3 Letztes UNIT_AURA am Ziel im Kampf", "vor " .. Core.Seconds(math.max(0, now - (event.at or now)), 1))
    out("3 Einheit gesperrt", event.unitSecret and "ja" or "nein")
    if event.secret then return out("3 updateInfo", "gesperrt") end
    if event.missing then return out("3 updateInfo", "fehlt (keine Nutzlast)") end
    out("3 updateInfo", "offen")
    out("3 isFullUpdate", event.full == "secret" and "gesperrt" or tostring(event.full))
    out("3 addedAuras", event.added == "secret" and "gesperrt" or tostring(event.added))
    local shown = 0
    for _, record in ipairs(event.auras or {}) do
        if record.added and shown < Checks.SOURCE_MAX then
            shown = shown + 1
            if record.unread then
                out(("3 addedAuras %d"):format(shown), "gesperrt (ganze Aura)")
            else
                out(("3 addedAuras %d"):format(shown), ("auraInstanceID %s, isFromPlayerOrPlayerPet %s, Name %s"):format(
                    record.idOpen and "offen" or "gesperrt",
                    record.fromOpen and ("offen (" .. tostring(record.own) .. ")") or "gesperrt",
                    record.nameOpen and "offen" or "gesperrt"))
            end
        end
    end
    out("3 removedAuraInstanceIDs", event.removed == "secret" and "gesperrt" or ("offen (" .. tostring(event.removed) .. ")"))
    out("3 updatedAuraInstanceIDs", event.updated == "secret" and "gesperrt" or ("offen (" .. tostring(event.updated) .. ")"))
end

-- Antwort einer C_Secrets-Abfrage als Text (fehlt, Fehler, gesperrt oder der offene Wert)
local function SecretsText(name, id)
    local secrets = G("C_Secrets")
    local fn = type(secrets) == "table" and secrets[name] or nil
    if type(fn) ~= "function" then return "fehlt" end
    local ok, value = pcall(fn, id)
    if not ok then return ErrorText(value) end
    return tostring(Secret(value))
end

-- Antwort von GetAuraDataBySpellName als Text (RotationOrigin.ByName)
local function ByNameText(found, problem)
    if found == "absent" then return "keine Antwort (liegt nicht oder ist gesperrt)" end
    if found == "error" then return ErrorText(problem) end
    if found == "missing" then return "fehlt" end
    if type(found) ~= "table" then return "gesperrt" end
    if found.locked then return "liegt (Zeiten gesperrt)" end
    return "liegt, offen (Rest " .. (found.expires and Core.Seconds(math.max(0, found.expires - GetTime()), 1) or "?") .. ")"
end

-- 4. DoTs der Rotation nach Namen → Liste der DoTs, deren Aura das Spiel jetzt offen herausgibt. „Liegt nicht“ zählt
-- erst mit Gegenprobe im Kampf (die Aura kam schon einmal offen nach Namen zurück; RotationOrigin.Probe) und offener
-- Sperre der Aura (RotationOrigin.NameOpen, an der Kennung der Aura aus der Gegenprobe). Wie RotationOrigin den Weg
-- nimmt: nur, wenn die Aura genau wie der Zauber heißt (Rotation.TrackNames mit genau diesem einen Namen; Versengen
-- legt etwa Feuerverwundbarkeit – Review Runde 2). Je Name einmal (ein DoT steht oft in zwei Schritten, Vorbereitung und
-- Erhalten – im Spieltest vom 16.12.2026 stand Feuerbrand zweimal).
local function SourceNames(out, Origin)
    local open, listed = {}, {}
    local Rotation = ns.Rotation
    local rotation = Rotation and Rotation.Selected and Rotation.Selected()
    local steps = rotation and Rotation.Steps and Rotation.Steps(rotation) or {}
    local shown = 0
    for _, step in ipairs(steps) do
        if step.when == "dot" and step.unit ~= "pettarget" and shown < Checks.SOURCE_MAX then
            local spell, name = Rotation.StepSpell(step)
            local id = Core.Num(spell)
            if type(name) == "string" and id and not listed[name] then
                listed[name] = true
                shown = shown + 1
                local names = Rotation.TrackNames and Rotation.TrackNames(step.aura or step.id, name) or { name }
                if #names ~= 1 or names[1] ~= name then
                    local other = {}
                    for _, one in ipairs(names) do if one ~= name then other[#other + 1] = one end end
                    out(("4 %s (%d)"):format(name, id), ("Weg „Name“ nicht nutzbar (Aura heißt anders: %s)"):format(
                        #other > 0 and table.concat(other, ", ") or "?"))
                else
                    local probe = Origin.Probe and Origin.Probe(name)
                    local auraID = Core.Num(probe) or id
                    local usable = Origin.NameOpen(auraID)
                    if usable then open[#open + 1] = name end
                    local probeText = probe and ("ja" .. (Core.Num(probe) and (", Kennung der Aura " .. Core.Num(probe)) or ""))
                        or "noch nicht (erst dann zählt „liegt nicht“)"
                    out(("4 %s (%d)"):format(name, id), ("GetSpellAuraSecrecy %s, ShouldSpellAuraBeSecret jetzt %s, "
                        .. "GetAuraDataBySpellName: %s, Gegenprobe im Kampf: %s – Weg „Name“ %s"):format(
                        SecretsText("GetSpellAuraSecrecy", auraID), SecretsText("ShouldSpellAuraBeSecret", auraID),
                        ByNameText(Origin.ByName("target", name)), probeText, usable and "nutzbar" or "nicht nutzbar"))
                end
            end
        end
    end
    if shown == 0 then out("4 DoTs der Rotation", "keine (Rotation ohne DoT gewählt)") end
    return open
end

-- 2. der Filter je Instanz → offen beantwortet?
local function SourceFilter(out, Origin, A, first)
    local filtered = A.IsAuraFilteredOutByInstanceID
    if type(filtered) ~= "function" then return out("2 IsAuraFilteredOutByInstanceID", "fehlt") and false end
    if not first then
        out("2 IsAuraFilteredOutByInstanceID", "keine offene auraInstanceID zum Fragen")
        return false
    end
    local ok, answer = pcall(filtered, "target", first, Origin.FILTER)
    if not ok then
        out("2 IsAuraFilteredOutByInstanceID", ErrorText(answer))
        return false
    end
    if Core.IsSecret(answer) then
        out("2 IsAuraFilteredOutByInstanceID", "gesperrt")
        return false
    end
    out("2 IsAuraFilteredOutByInstanceID", ("ID %d: offen (%s)"):format(first, tostring(answer)))
    return answer == true or answer == false
end

function Checks.AuraSource(out)
    local Origin, State = ns.RotationOrigin, ns.RotationState
    local A = G("C_UnitAuras")
    if type(Origin) ~= "table" or type(A) ~= "table" then return out("Herkunft der Aura", "C_UnitAuras fehlt") end
    local combat = Core.InCombat()
    out("im Kampf", combat and "ja" or "nein – bitte im Kampf mit Ziel ausführen", "ja")
    out("Ziel da", ns.UnitPresent("target") == true and "ja" or "nein", "ja")
    local locked = Core.AurasLocked and Core.AurasLocked()
    out("Auren gesperrt (C_Secrets.ShouldAurasBeSecret)", locked == nil and "unbekannt" or (locked and "ja" or "nein"))
    local first = SourceOwnAuras(out, Origin, A)
    -- Name einer deiner Auren je Instanz-ID: Ohne ihn zählt eine neue ID der Menge nicht als „deine kam“
    local named
    if first and Origin.ReadByID then
        local record = Origin.ReadByID("target", first)
        named = record.nameOpen == true
        out("2b GetAuraDataByAuraInstanceID", ("ID %d: Name bzw. Kennung %s"):format(first,
            named and ("offen (" .. tostring(record.name or record.spell) .. ")") or "gesperrt"))
    end
    local event = State and State.LastTargetEvent and State.LastTargetEvent(true) or nil
    if not first and event then
        for _, record in ipairs(event.auras or {}) do
            if record.id then
                first = record.id
                break
            end
        end
    end
    local filterOpen = SourceFilter(out, Origin, A, first)
    SourceEvent(out, event, GetTime())
    local names = SourceNames(out, Origin)
    -- Ergebnis: über welchen Weg ezCombat die Herkunft jetzt bestimmen kann (RotationOrigin.Verdict, dieselbe Reihenfolge)
    local ways = {}
    if names[1] then ways[#ways + 1] = Origin.WAYS.name .. " (" .. table.concat(names, ", ") .. ")" end
    if event and event.open then
        local from = filterOpen
        for _, record in ipairs(event.auras) do
            if record.fromOpen then from = true end
        end
        ways[#ways + 1] = Origin.WAYS.payload .. (from and "" or " (Herkunft einer neuen Aura dort noch nicht gesehen)")
    end
    local set, count = Origin.OwnSet("target")
    if set then
        ways[#ways + 1] = Origin.WAYS.set .. " (" .. tostring(count) .. " eigene)"
            .. (named == false and " – Namen gesperrt: sagt nur „deine kam nicht“" or "")
    end
    local result = ways[1] and table.concat(ways, "; ")
        or "keinen – ezCombat zählt jedes UNIT_AURA in der Frist (in der Gruppe gilt ein Beleg nur bis /reload)"
    if not combat then result = "außerhalb des Kampfes, sagt nichts über den Kampf – " .. result end
    out("Ergebnis: Herkunft einer neuen Aura im Kampf bestimmbar über", result)
end

-- Gestaltleiste im Kampf (Lücke d der Prüfung vom 19.12.2026): nur lesen, nichts wird verglichen, was gesperrt ist.
function Checks.Forms(out)
    out("im Kampf", Core.InCombat())
    local count = Call(G("GetNumShapeshiftForms"))
    out("GetNumShapeshiftForms", Secret(count))
    local info = G("GetShapeshiftFormInfo")
    local plain = not Core.IsSecret(count) and type(count) == "number" and count or 0
    if type(info) ~= "function" then out("GetShapeshiftFormInfo", "fehlt") end
    for index = 1, type(info) == "function" and plain or 0 do
        local ok, _, active, castable, spellID = pcall(info, index)
        if not ok then
            out("Platz " .. index, "Fehler: " .. tostring(active))
        else
            local name = not Core.IsSecret(spellID) and type(spellID) == "number" and Core.Spells.Name(spellID) or nil
            out("Platz " .. index, ("aktiv %s, wirkbar %s, Zauber %s%s"):format(tostring(Secret(active)),
                tostring(Secret(castable)), tostring(Secret(spellID)), name and (" (" .. tostring(name) .. ")") or ""))
        end
    end
    local formID = G("GetShapeshiftFormID")
    if type(formID) == "function" then
        local ok, current = pcall(formID)
        out("GetShapeshiftFormID", ok and tostring(Secret(current)) or ("Fehler: " .. tostring(current)))
    else
        out("GetShapeshiftFormID", "fehlt")
    end
    local active = Core.Spells.ActiveForm()
    out("ezCore: aktive Gestalt (Zauber; 0 = keine)", active == nil and "unbekannt (gesperrt)" or active)
    local Rotation = ns.Rotation
    if not Rotation then return end
    -- je Rotation mit Gestalt-Bedingung: was die Erkennung „Nach Talentbaum“ antwortet
    for _, rotation in ipairs(Rotation.ForClass() or {}) do
        local form = type(rotation.pick) == "table" and rotation.pick.form or nil
        if form then
            local match = Rotation.PickMatches(rotation)
            local formActive = Core.Spells.FormActive(form)
            out(("Rotation %s: Gestalt %s aktiv"):format(tostring(rotation.key), tostring(form)),
                formActive == nil and "unbekannt (gesperrt)" or formActive)
            out(("Rotation %s: passt zu „Nach Talentbaum“"):format(tostring(rotation.key)),
                match == nil and "unbekannt" or match)
        end
    end
    local default = Rotation.Default()
    out("„Nach Talentbaum“ nimmt", default and default.key or "nichts")
    local selected = Rotation.Selected and Rotation.Selected()
    out("gewählt ist", selected and selected.key or "nichts")
end

-- Volk des Charakters (Himmelsgeborene 95 und 96 teilen sich die Kennung „Skyborne“; Prüfung vom 19.12.2026)
function Checks.Race(out)
    local ok, name, file, id = pcall(G("UnitRace") or function() end, "player")
    if not ok then return out("UnitRace", "Fehler: " .. tostring(name)) end
    out("UnitRace: Name", Secret(name))
    out("UnitRace: Kennung", Secret(file))
    out("UnitRace: Volk-ID", Secret(id))
    local okFaction, faction = pcall(G("UnitFactionGroup") or function() end, "player")
    out("Fraktion", okFaction and Secret(faction) or "Fehler")
    local CD = Core.ClientData
    local race = CD and CD.PlayerRace and CD.PlayerRace() or nil
    out("ezCore: Volk-ID", race == nil and "unbekannt" or race)
    out("ezCore: Bit in den Volksmasken", race and CD.RaceBit and CD.RaceBit(race) or "unbekannt")
    local Rotation = ns.Rotation
    if not Rotation then return end
    out("ezCombat: Kennung / Volk-ID", tostring(Rotation.PlayerRace()) .. " / " .. tostring(Rotation.PlayerRaceID()))
    local listed = {}
    for _, step in ipairs(Rotation.Template(nil) or {}) do
        local spell, spellName, known = Rotation.StepSpell(step)
        listed[#listed + 1] = ("%s %s (%s%s)"):format(tostring(spell or step.id), tostring(spellName or "?"),
            tostring(step.kind), known and ", gelernt" or ", nicht gelernt")
    end
    out("Volksfähigkeiten für dich", listed[1] and table.concat(listed, "; ") or "keine")
end

-- Wiedererkennen des Ziels (Spieltest vom 20.12.2026, Dungeon: A gedottet, zu B, zurück zu A – alles „fehlt“): was das
-- Spiel über das jetzige Ziel offen nennt und unter welchem Schlüssel die Rotation ihr Wissen ablegt. Den Schlüssel
-- bestimmt er wie die Rotation (State.TargetKeyInfo über ResolveKey, wie TargetKey): Fragt er unter einem Zielwechsel
-- zuerst, legt er Schlüssel und Weg fest, vergibt bei abweichenden Merkmalen eine neue Plakettennummer und zählt sie
-- unter „verworfen“ – dasselbe, was der nächste Schritt der Rotation täte. Ein gesperrter Wert heißt „gesperrt“ und
-- wird nie verglichen.
local function Shown(ok, value)
    if not ok then return "Fehler: " .. tostring(value) end
    if Core.IsSecret(value) then return "gesperrt" end
    return value == nil and "nichts" or tostring(value)
end
local WAYS = {
    guid = "GUID (offen)",
    plate = "Namensplakette",
    epoch = "Ziel-Zähler (ohne GUID und Plakette; gilt bis zum nächsten Zielwechsel)",
}
function Checks.TargetId(out)
    out("im Kampf", Core.InCombat())
    local exists = Call(G("UnitExists"), "target")
    if not Core.IsSecret(exists) and not exists then return out("Ziel", "keins") end
    local function Ask(label, name, ...)
        local fn = G(name)
        if type(fn) ~= "function" then return out(label, "fehlt") end
        out(label, Shown(pcall(fn, ...)))
    end
    Ask("UnitGUID", "UnitGUID", "target")
    Ask("UnitName", "UnitName", "target")
    Ask("GetRaidTargetIndex", "GetRaidTargetIndex", "target")
    Ask("UnitClassification", "UnitClassification", "target")
    Ask("UnitLevel", "UnitLevel", "target")
    -- die Ressource gehört zu den Merkmalen der Plakette (RotationState.PlatePrint: Stufe, Einstufung, Kürzel der Ressource)
    local powerType = G("UnitPowerType")
    if type(powerType) == "function" then
        local ok, first, token = pcall(powerType, "target")
        out("UnitPowerType (Kürzel)", Shown(ok, ok and token or first))
    else
        out("UnitPowerType (Kürzel)", "fehlt")
    end
    local State = ns.RotationState
    local frame = State and State.PlateFrame and State.PlateFrame("target")
    out("GetNamePlateForUnit(\"target\")", frame and "Plakette da" or "keine")
    if frame then
        -- Blizzards Rahmen trägt den Token seiner Einheit (Blizzard_NamePlateBase.lua: self.unitToken)
        local token = frame.unitToken
        if Core.IsSecret(token) then
            out("Token der Plakette", "gesperrt")
        else
            out("Token der Plakette", token == nil and "nichts" or tostring(token))
            if type(token) == "string" then Ask("UnitIsUnit(\"target\", \"" .. token .. "\")", "UnitIsUnit", "target", token) end
        end
    end
    if not (State and State.TargetKeyInfo) then return end
    local info = State.TargetKeyInfo()
    -- der Weg, auf dem der Schlüssel unter diesem Zielwechsel zuerst bestimmt wurde (er gilt bis zum nächsten)
    out("Schlüssel der Rotation (Weg beim ersten Bestimmen nach dem Zielwechsel)", ("%s – über %s"):format(tostring(info.key), WAYS[info.way] or tostring(info.way)))
    out("Plakette: Nummer / Merkmale", info.serial and ("%d / %s"):format(info.serial, (tostring(info.print):gsub("|", " · ")))   -- „|“ verschluckt der Chat (|R…)
        or "keine (ohne gesehenes Erscheinen, Merkmale gesperrt oder keine Plakette)")
    out("gemerkt unter dem Schlüssel", info.known[1] and table.concat(info.known, ", ") or "nichts")
    out("offen gelesen „fehlt“ unter dem Schlüssel", info.read)
    local stats = State.plateStats or {}
    out("Plaketten seit /reload: erschienen / gelöst / verworfen / spät übernommen", ("%d / %d / %d / %d"):format(
        stats.added or 0, stats.removed or 0, stats.lost or 0, stats.bound or 0))
    Checks.TargetDots(out, State, info.key)
end

-- Was die Rotation zu deinen DoTs auf diesem Ziel weiß und woher (Spieltest vom 20.12.2026 nach der Plakette:
-- „ezcombo läuft immernoch ned korrekt im dungeon beim hexer“): die beiden Schalter, ob das Spiel die Auren sperrt,
-- je DoT der Rotation der Zustand samt Herkunft (State.OwnAura wie die Rotation, nur lesend) und die letzten eigenen
-- Würfe – ob ihre Zauber-ID gesperrt war, über welchen Weg der Name kam und unter welchem Schlüssel sie abgelegt sind.
-- Damit trennt der Bericht „Ziel nicht wiedererkannt“ (anderer Schlüssel) von „Wurf nicht erkannt“ (ohne Namen) und von
-- „Dauer unbekannt“ (Herkunft „uncounted“).
local CAST_WAYS = { id = "Zauber-ID", current = "„wird gerade gewirkt“", button = "gedrückter Knopf (Mitzählen)",
    none = "kein Name – nicht gezählt" }
-- Ziel des Wurfs aus UNIT_SPELLCAST_SENT (RotationState, Abschnitt „Ziel des Wurfs“)
local CAST_WHERE = { target = "das Ziel", elsewhere = "ein anderer (nicht unter dem Ziel abgelegt)",
    unsure = "unsicher (Mausziel/Fokus möglich – nicht an Plaketten)", none = "ohne Absenden gemeldet (wie das Ziel)" }
-- Bei „unsicher“: welche Plaketten den Wurf bekommen haben können (nur sie sperren die Zeile „DoT fehlt …“)
local function RecipientText(cast)
    if cast.where ~= "unsure" then return "" end
    if type(cast.plates) ~= "table" then return "; mögliche Empfänger: unbestimmt (sperrt alle anderen)" end
    local list = {}
    for serial in pairs(cast.plates) do list[#list + 1] = tostring(serial) end
    table.sort(list)
    return "; mögliche Empfänger: Plakette Nr. " .. table.concat(list, ", ")
end
local DOT_SOURCES = {
    never = "nie gewirkt (gezählt)", read = "offen gelesen", forever = "dauerhaft gesehen",
    cast = "eigener Wurf plus Dauer", missed = "kam nicht an", immune = "Ziel immun",
    uncounted = "unbekannt (nur mit Mitzählen bzw. ohne Dauer laut Client)",
}
local STATE_WORDS = { missing = "fehlt", running = "liegt" }
function Checks.TargetDots(out, State, key)
    State = State or ns.RotationState
    if type(State) ~= "table" then return end
    local S = ns.S or {}
    out("Schalter „Mitzählen“ / „Eigene DoTs mitzählen“", ("%s / %s"):format(S.rotationEstimate == true and "an" or "aus",
        S.rotationCountDots == true and "an" or "aus"))
    local locked = Core.AurasLocked and Core.AurasLocked()
    out("Auren gesperrt (C_Secrets.ShouldAurasBeSecret)", locked == nil and "unbekannt" or (locked and "ja" or "nein"))
    local Rotation = ns.Rotation
    local rotation = Rotation and Rotation.Selected and Rotation.Selected()
    local steps = rotation and Rotation.Steps and Rotation.Steps(rotation) or {}
    local listed, order, now = {}, {}, GetTime()
    for _, step in ipairs(steps) do
        if step.when == "dot" and step.unit ~= "pettarget" and State.OwnAura then
            local _, name = Rotation.StepSpell(step)
            if type(name) == "string" and not listed[name] then
                listed[name] = step.mine == false and "any" or "mine"
                order[#order + 1] = name
                local names = Rotation.TrackNames and Rotation.TrackNames(step.aura or step.id, name) or { name }
                local seconds = Rotation.AuraSeconds and Rotation.DurationID and Rotation.AuraSeconds(Rotation.DurationID(step))
                local state, left, _, _, source = State.OwnAura("target", names, seconds, now, step.mine == false)
                local rest = (type(left) == "number" and left > 0 and left ~= math.huge) and (", noch " .. Core.Seconds(left, 0)) or ""
                out("DoT " .. name, ("%s%s – %s"):format(STATE_WORDS[state] or "unbekannt", rest,
                    DOT_SOURCES[source] or tostring(source)))
            end
        end
    end
    if not next(listed) then out("DoTs der Rotation", "keine (gewählte Rotation ohne DoT-Schritt)") end
    -- je DoT: liest das Spiel deine Auren am Ziel jetzt offen? (Core.Auras.Scan nur lesend, Filter HARMFUL|PLAYER –
    -- dieselbe Quelle wie die offene Lesung der Rotation, ohne deren Lesung zu ersetzen; lernt wie jedes Lesen die Dauer
    -- offener Auren, Core.Spells.NoteAura). DoT-Schritte „egal von wem“ (mine = false) sieht dieser Filter nur von dir.
    local Scan = Core.Auras and Core.Auras.Scan
    if type(Scan) == "function" then
        local ok, list, secret, ids, unread = pcall(Scan, "target", "HARMFUL|PLAYER", { keepSecret = true })
        if not ok then
            out("deine Auren am Ziel (HARMFUL|PLAYER)", "Fehler: " .. tostring(list))
        else
            list = type(list) == "table" and list or {}
            out("deine Auren am Ziel: offen / gesperrt / unlesbar / Instanz-IDs", ("%d / %s / %s / %s"):format(#list
                - (Core.Num(secret) or 0), tostring(Core.Num(secret) or "?"), tostring(Core.Num(unread) or "?"),
                ids and tostring(#ids) or "keine"))
            for _, name in ipairs(order) do
                local seen
                for _, aura in ipairs(list) do
                    if not aura.secret and aura.name == name then seen = aura end
                end
                local expires = seen and Core.Num(seen.expires)
                out("offen am Ziel: " .. name, (seen and (expires and ("ja, noch " .. Core.Seconds(expires - now, 0)) or "ja")
                    or "nicht offen in der Liste") .. (listed[name] == "any" and " (nur deine; Schritt „egal von wem“)" or ""))
            end
        end
    end
    local stats = State.epochStats or {}
    out("Ziel-Zähler seit /reload: Zielwechsel / ganzer Zustand zurückgesetzt", ("%d / %d"):format(stats.target or 0,
        stats.all or 0))
    if stats.lastAll then
        out("zuletzt ganz zurückgesetzt", ("vor %s: %s"):format(Core.Seconds(now - (stats.lastAllAt or now), 0), stats.lastAll))
    end
    local plates = G("C_NamePlate")
    if type(plates) == "table" then
        local okAll, all = pcall(plates.GetNamePlates or error)
        out("Plaketten jetzt (GetNamePlates)", okAll and not Core.IsSecret(all) and type(all) == "table" and tostring(#all) or "nicht lesbar")
        local okF, forbidden = pcall(plates.GetNamePlateForUnit or error, "target", true)
        local plain = State.PlateFrame and State.PlateFrame("target")
        out("Plakette des Ziels mit includeForbidden", okF and (Core.IsSecret(forbidden) and "gesperrt"
            or (forbidden and (plain and "da" or "da, ohne includeForbidden aber keine (für Addons verboten)") or "keine"))
            or "nicht lesbar")
        -- Plakette von Mausziel und Fokus (Ziel des Wurfs: sperrt die Zeile „DoT fehlt …“ nur für sie, wenn bekannt)
        for _, unit in ipairs({ "mouseover", "focus" }) do
            local okU, frame = pcall(plates.GetNamePlateForUnit or error, unit)
            local serial
            for _, plate in ipairs(State.Plates and State.Plates() or {}) do
                if okU and frame ~= nil and not Core.IsSecret(frame) and plate.frame == frame then serial = plate.serial end
            end
            out(("Plakette von %s"):format(unit), not okU and "Abfrage scheitert" or Core.IsSecret(frame) and "gesperrt"
                or frame == nil and "keine" or serial and ("Nummer %d"):format(serial) or "da, ohne gesehenes ADDED")
        end
    end
    local cvar = G("C_CVar")
    if type(cvar) == "table" and type(cvar.GetCVar) == "function" then
        local okV, value = pcall(cvar.GetCVar, "nameplateShowEnemies")
        out("Namensplaketten der Gegner (nameplateShowEnemies)", Shown(okV, value))
    end
    local casts = State.RecentCasts and State.RecentCasts() or {}
    if not casts[1] then return out("letzte eigene Würfe", "keine seit /reload") end
    for i, cast in ipairs(casts) do
        out(("Wurf %d (vor %s)"):format(i, Core.Seconds(now - (cast.at or now), 0)), ("%s – ID %s, Name über %s, Schlüssel %s%s, Ziel des Wurfs %s"):format(
            tostring(cast.name or "?"), cast.locked and "gesperrt" or "offen", CAST_WAYS[cast.source] or tostring(cast.source),
            tostring(cast.key or "keiner"), (cast.key and key and cast.key == key) and " (jetziges Ziel)" or "",
            (CAST_WHERE[cast.where or "none"] or tostring(cast.where)) .. RecipientText(cast)))
    end
end

-- Mehrere Gegner (V-1, V-2; 20.12.2026): je bekannter Plakette Token, Schlüssel, was das Spiel offen nennt
-- (UnitCanAttack, UnitIsDead, UnitAffectingCombat, UnitThreatSituation – gesperrt heißt „gesperrt“, zählt nicht), ob
-- sie für die Gegnerzahl zählt und welche deiner DoTs ezCombat dort laufen weiß; dazu Schalter, Zahl und Schwelle.
local function Probed(value)
    if value == nil then return "nichts" end
    return tostring(value)
end
-- Blizzards Merkmal an der Plakette (PlateDots.Personal): zeigt Blizzards Debuff-Liste den DoT selbst?
local PLATE_VALUES = { [true] = "zeigt ihn", [false] = "zeigt ihn nicht", mixed = "widersprüchlich (zeichnet)" }
local PLATE_SOURCES = { read = "gelesen in dieser Sitzung", stored = "gespeichert für diesen Client-Stand" }
local function PlateMark(value, source)
    if value == nil then return "unbekannt (zeichnet)" end
    return ("%s, %s"):format(PLATE_VALUES[value] or tostring(value), PLATE_SOURCES[source] or tostring(source))
end
function Checks.EnemyCount(out)
    local State = ns.RotationState
    local S = ns.S or {}
    out("im Kampf", Core.InCombat())
    out("Schalter „Flächenmodus“ / „nach Gegnerzahl“ / Schwelle", ("%s / %s / %s"):format(
        S.rotationAoe == true and "an" or "aus", S.rotationAoeAuto == true and "an" or "aus", tostring(S.rotationAoeCount)))
    out("Schalter „DoTs an Plaketten“", S.rotationPlateDots == true and "an" or "aus")
    if not (State and State.EnemyCount) then return out("Gegnerzahl", "nicht verfügbar") end
    local count, list = State.EnemyCount(nil, true)
    out("Gegner, die zählen", count)
    local Rotation = ns.Rotation
    if Rotation and Rotation.AoeCounted then
        local auto = Rotation.AoeCounted()
        out("Flächenmodus jetzt", Rotation.Aoe() and (auto and "an (nach Gegnerzahl, gezählt)" or "an") or "aus")
    end
    -- Zeile „DoT fehlt auf einem anderen Gegner“ (rotationDotMissing): Schalter und was sie jetzt sagte
    if Rotation and Rotation.DotsElsewhere then
        local line = Rotation.DotsElsewhereText(Rotation.DotsElsewhere())
        out("Zeile „DoT fehlt auf einem anderen Gegner“", ("%s; jetzt: %s"):format(
            S.rotationDotMissing == true and "an" or "aus", line or "keine"))
    end
    -- Blizzards Merkmal je DoT (PlateDots.lua, „Einzelne DoTs weglassen“): was ezCombat gelernt hat und woher
    local PD = ns.PlateDots
    if PD and PD.LearnedList then
        local marks = {}
        for _, entry in ipairs(PD.LearnedList()) do
            marks[#marks + 1] = ("%s: %s"):format(entry.name, PlateMark(entry.value, entry.source))
        end
        out("Blizzards Plakette zeigt (Merkmal nameplateShowPersonal)", marks[1] and table.concat(marks, "; ")
            or "noch nichts gelernt – einen DoT außerhalb des Kampfes am Ziel offen lesen lassen")
    end
    if not list[1] then return out("Plaketten", "keine gesehen (Plaketten der Gegner an? in Sicht?)") end
    local now = GetTime()
    for i, row in ipairs(list) do
        local dots = {}
        for _, dot in ipairs(row.key and State.KeyDots(row.key, now) or {}) do
            local mark = PD and PD.Personal and PlateMark(PD.Personal(dot.names or { dot.name })) or "nicht verfügbar"
            dots[#dots + 1] = ("%s noch %s%s [Blizzards Plakette: %s]"):format(dot.name, Core.Seconds(dot.left, 0),
                dot.source == "read" and "" or " (gezählt)", mark)
        end
        out(("Plakette %d: %s"):format(i, tostring(row.token or "?")), ("Schlüssel %s; feindlich %s, tot %s, im Kampf %s, "
            .. "Bedrohung %s; zählt %s; deine DoTs: %s"):format(tostring(row.key or "keiner"), Probed(row.hostile),
            Probed(row.dead), Probed(row.combat), Probed(row.threat), row.counts and "ja" or "nein",
            dots[1] and table.concat(dots, ", ") or "keine"))
    end
end

if Core.Debug and Core.Debug.AddCheck then
    Core.Debug.AddCheck("gegnerzahl", {
        owner = "ezCombat", combat = true,
        title = "Mehrere Gegner: welche Plaketten zählen für den Flächenmodus, welche deiner DoTs liegen dort?",
        run = function(out) Checks.EnemyCount(out) end,
    })
    Core.Debug.AddCheck("zielkennung", {
        owner = "ezCombat", combat = true,
        title = "Ziel wiedererkennen: GUID, Name, Plakette, Markierung gesperrt? Unter welchem Schlüssel merkt die Rotation?",
        run = function(out) Checks.TargetId(out) end,
    })
    Core.Debug.AddCheck("gestalt", {
        owner = "ezCombat", combat = true,
        title = "Gestaltleiste im Kampf: aktiv und Zauber je Platz gesperrt? Welche Rotation nimmt „Nach Talentbaum“?",
        run = function(out) Checks.Forms(out) end,
    })
    Core.Debug.AddCheck("volk", {
        owner = "ezCombat", combat = true,
        title = "Volk: was UnitRace nennt, Volk-ID laut ezCore und die Volksfähigkeiten, die ezCombat für dich führt",
        run = function(out) Checks.Race(out) end,
    })
    Core.Debug.AddCheck("auraquelle", {
        owner = "ezCombat", combat = true,
        title = "Herkunft einer neuen Aura am Ziel: welche Wege das Spiel im Kampf offen beantwortet (verfehlt in der Gruppe)",
        run = function(out) Checks.AuraSource(out) end,
    })
    Core.Debug.AddCheck("schadensmesser", {
        owner = "ezCombat", combat = true,
        title = "Blizzards Schadensmesser: verfügbar, GUIDs und Summen von dir und party1 gesperrt?",
        run = function(out) Checks.DamageMeter(out) end,
    })
    Core.Debug.AddCheck("pandemie", {
        owner = "ezCombat", combat = true,
        title = "Eigene DoTs am Ziel: Übertrag beim neu Setzen (Pandemie), ab wann ezCombat meldet, gesperrt dauerhaft?",
        run = function(out) Checks.Pandemic(out) end,
    })
    Core.Debug.AddCheck("warnzeit", {
        owner = "ezCombat", combat = true,
        title = "Eigene Buffs auf dir: Dauer, Rest, ab wann ezCombat „läuft aus“ meldet und nach welcher Regel",
        run = function(out) Checks.WarnTimes(out) end,
    })
    Core.Debug.AddCheck("kontrolle", {
        owner = "ezCombat", combat = true,
        title = "Kontrollverlust: Blizzards Anzeige, tritt ezCombat zurück, was zeigt die Anzeige über dem Charakter?",
        run = function(out) Checks.LossOfControl(out) end,
    })
    Core.Debug.AddCheck("brandmal", {
        owner = "ezCombat", combat = true,
        title = "Hexenmeister: Talent Dämonisches Brandmal gelernt und abfragbar?",
        run = function(out) Checks.Brand(out) end,
    })
    Core.Debug.AddCheck("combopunkte", {
        owner = "ezCombat", combat = true,
        title = "Combo-Punkte und Höchstwert: gesperrt oder lesbar?",
        run = function(out) Checks.ComboPoints(out) end,
    })
    Core.Debug.AddCheck("assistent", {
        owner = "ezCombat", combat = true,
        title = "Blizzards Kampfempfehlung (C_AssistedCombat) und Leuchten am Aktionsknopf",
        run = function(out) Checks.Assisted(out) end,
    })
end
