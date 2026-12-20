local _, ns = ...
local Core = ezCore

--[[
    Spielprüfungen statt langer /run-Zeilen in docs/roadmap/ezPanel.md (Prüfung aller Module vom 05.12.2026,
    P3-uebergreifend-01; Entscheidung des Nutzers vom 03.12.2026: „/ez debug pruefe <name> (Empfohlen)“): die
    Schnittstelle für andere Module mit Probe-Einträgen wie vorher die Zeilen – bis /reload. Ausgabe deutsch.
      probemeldung    Punkt 18 (Welle 2): Meldung „Probe-Meldung“ der Quelle „Test“ (test.a); noch einmal: weg
      probebaustein   Punkt 19 (Welle 2): Baustein „Probe“, zählt Sekunden (test.block)
      kaputtbaustein  Punkt 1 (Nachbesserung): Baustein „Kaputt“, der bei jedem Lesen einen Fehler wirft (test.kaputt)
]]

local Checks = {}
ns.Pruefschritte = Checks

local function API() return Core.API and Core.API("ezPanel") or ns.API end

function Checks.Warning(out)
    local api = API()
    if not (api and api.AddWarning and api.RemoveWarning) then return out("Schnittstelle", "fehlt") end
    if Checks.warning then
        Checks.warning = nil
        return out("Probe-Meldung entfernt", api.RemoveWarning("test.a"), true)
    end
    local ok, why = api.AddWarning("test.a", "Test", function() return "Probe-Meldung" end)
    Checks.warning = ok == true
    out("Probe-Meldung angemeldet", ok, true)
    if why then out("Grund", why) end
    out("Weiter", "Baustein „Meldungen“ zählt eins mehr; dieselbe Prüfung noch einmal nimmt sie zurück")
end

local function Block(out, def)
    local api = API()
    if not (api and api.RegisterBlock) then return out("Schnittstelle", "fehlt") end
    local made, why = api.RegisterBlock(def)
    out("Baustein " .. def.id, made and "angemeldet" or ("nein: " .. tostring(why)))
    out("Weiter", "Einstellungen » Bausteine: „" .. def.name .. "“ einschalten; /reload nimmt ihn wieder weg")
end

function Checks.Block(out)
    Block(out, { id = "test.block", name = "Probe", interval = 1, GetText = function() return date("%S") end })
end

function Checks.Broken(out)
    Block(out, { id = "test.kaputt", name = "Kaputt", interval = 1, GetText = function() error("Probe") end })
end

if Core.Debug and Core.Debug.AddCheck then
    Core.Debug.AddCheck("probemeldung", {
        owner = "ezPanel",
        title = "Schnittstelle: Probe-Meldung der Quelle „Test“ anmelden bzw. beim zweiten Mal entfernen (bis /reload)",
        run = function(out) Checks.Warning(out) end,
    })
    Core.Debug.AddCheck("probebaustein", {
        owner = "ezPanel",
        title = "Schnittstelle: Baustein „Probe“ anmelden, der Sekunden zählt (bis /reload)",
        run = function(out) Checks.Block(out) end,
    })
    Core.Debug.AddCheck("kaputtbaustein", {
        owner = "ezPanel",
        title = "Schnittstelle: Baustein „Kaputt“ anmelden, der beim Lesen einen Fehler wirft (bis /reload)",
        run = function(out) Checks.Broken(out) end,
    })
end
