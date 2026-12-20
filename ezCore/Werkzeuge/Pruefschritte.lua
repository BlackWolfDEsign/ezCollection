local Core = ezCore

--[[
    Spielprüfungen statt langer /run- und /dump-Zeilen (Prüfung aller Module vom 05.12.2026, P3-uebergreifend-01;
    Spielbefund des Nutzers vom 03.12.2026, wörtlich „die run befehle sind zu lang“; Entscheidung des Nutzers vom
    03.12.2026: „/ez debug pruefe <name> (Empfohlen)“). Je offener Punkt unter „Im Spiel prüfen“ in
    docs/roadmap/ezCore.md und docs/roadmap/uebergreifend.md, der eine Zeile über 100 Bytes verlangte, ein angemeldeter
    Prüfschritt (Core.Debug.AddCheck, Diagnose.lua) – Werte und Proben wie vorher die Zeile, nur ohne Abtippen. Die
    Grenze prüft tools/Tests/pruefe_test.lua (keine Zeile über 255 Bytes, offen keine über 100).
    Entwicklerwerkzeug: nur mit dem Entwicklerschalter, Ausgabe nur deutsch (Leitlinie 7, Ausnahme für Diagnose).
    Proben, die etwas anlegen (Fenster, Reiter, Testpunkte, Probe-Reihe, Testbeute), tun das wie vorher die Zeile bis
    zum nächsten /reload; was Gespeichertes ändert (Klick-Belegung), fragt vorher (ask). Geheime Werte werden nie
    verglichen (out sagt „gesperrt“, Leitlinie 6).
]]

local Debug = Core.Debug
if not (Debug and Debug.AddCheck) then return end

local Call, Peek, Num = Core.Call, Core.Peek, Core.Num
local function G(name) return rawget(_G, name) end

-- Feld über mehrere Stufen (Blizzards Rahmen) ohne Fehler: Path(SettingsPanel, "Container", "SettingsList")
local function Path(t, ...)
    for i = 1, select("#", ...) do t = Peek(t, (select(i, ...))) end
    return t
end

local function Secret(value)
    if type(G("issecretvalue")) ~= "function" then return "unbekannt (kein issecretvalue)" end
    local ok, yes = pcall(G("issecretvalue"), value)
    return ok and tostring(yes) or "Fehler"
end

---------------------------------------------------------------------------
-- Bausteine (docs/roadmap/ezCore.md, Punkt 29 und 36 ff.)
---------------------------------------------------------------------------

Debug.AddCheck("textfenster", {
    title = "Textfenster im Blizzard-Stil (Core.TextDialog) mit Hinweis, zwei Zeilen und „Übernehmen“",
    run = function(out)
        if type(Core.TextDialog) ~= "function" then return out("Core.TextDialog", "fehlt") end
        Core.TextDialog({ title = "Test", hint = "Ein Hinweis über dem Feld", text = "Zeile 1\nZeile 2", accept = true,
            onAccept = function(text) Core.Print(Core.name, "Übernommen: " .. tostring(text)) end })
        out("Fenster", "offen – Übernehmen schreibt den Text in den Chat, Esc und Abbrechen schließen ohne Ausgabe")
    end,
})

Debug.AddCheck("seitenreiter", {
    title = "Seitenreiter-Stapel: drei Test-Reiter am Charakterfenster (Reihenfolge 10, 20, 30)",
    run = function(out)
        local frame = G("CharacterFrame")
        if not (frame and frame.IsShown and frame:IsShown()) then
            return out("Charakterfenster", "zu – erst öffnen (C), dann noch einmal")
        end
        for _, order in ipairs({ 30, 10, 20 }) do
            local tab = Call(Core.CreateSideTab, frame, { key = "test" .. order, order = order })
            if type(tab) == "table" then
                if type(tab.Icon) == "table" then tab.Icon:SetTexture(134400) end
                if type(tab.Count) == "table" then tab.Count:SetText(order) end
            end
            out("Reiter test" .. order, type(tab) == "table" and "angelegt" or "fehlt")
        end
        out("Weiter", "erwartet untereinander 10, 20, 30; danach Kampf und Zauber ohne „blockiert“; /reload räumt auf")
    end,
})

Debug.AddCheck("taschenzahl", {
    combat = true,
    title = "Belegte Taschenplätze: getragen (mit Reagenzientasche und Schlüsselbund) und nur die normalen Taschen",
    run = function(out)
        local function Noop() end
        out("getragen (carried)", Call(Core.ForEachBagItem, Noop, "carried"))
        out("normale Taschen", Call(Core.ForEachBagItem, Noop))
    end,
})

Debug.AddCheck("knopflang", {
    title = "Sicherer Knopf ezCoreProbe: langer Makrotext (über 800 Zeichen) setzen",
    run = function(out)
        local SB = Core.SecureButtons
        local button = SB and Call(SB.Get, "ezCoreProbe")
        if not button then return out("ezCoreProbe", "fehlt – erst Schritt a) (Knopf anlegen)") end
        local text = "/tanzen\n" .. string.rep("/stopmacro [combat]\n", 40)
        local ok, why = button:Set("macrotext", text)
        out("Set(macrotext, " .. #text .. " Zeichen)", ok, true)
        if why then out("Grund", why) end
        out("Weiter", "das Makro mit /click ezCoreProbe auslösen – tanzt der Charakter?")
    end,
})

Debug.AddCheck("rahmenteil", {
    combat = true,
    title = "Gruppenrahmen: grünes Probe-Quadrat am eigenen Rahmen (im Kampf ein zweites oben links, wartet)",
    run = function(out)
        local GF = Core.GroupFrames
        local frame = GF and Call(GF.Frame, "player")
        if not frame then return out("Rahmen des Spielers", "nicht gefunden") end
        local combat = Core.InCombat()
        local key, anchor = combat and "probe2" or "probe", combat and "TOPLEFT" or "TOPRIGHT"
        local part, why = GF.Attach(Core.name, frame, key, { size = { 12, 12 }, anchor = { anchor },
            onCreate = function(child)
                local tex = child:CreateTexture()
                tex:SetAllPoints()
                tex:SetColorTexture(0, 1, 0)
            end })
        out("Rahmen", tostring(Call(frame.GetName, frame)))
        out("Teil " .. key .. " (" .. anchor .. ")", part and "angelegt" or ("nein: " .. tostring(why)))
        if combat then out("Weiter", "nach dem Kampf erscheint das zweite Quadrat; /ez status nennt wartende Teile") end
    end,
})

Debug.AddCheck("klickprobe", {
    combat = true,
    ask = "Spielprüfung „klickprobe“: deinen Heilzauber auf Umschalt-Klick (im Kampf Umschalt- und Strg-Rechtsklick) "
        .. "in Blizzards Klick-Zauber legen? Zurück mit /run print(ezCore.ClickBindings.Restore())",
    title = "Klick-Zauber: Heilzauber belegen – außerhalb des Kampfes Umschalt+Links, im Kampf Umschalt+Rechts und "
        .. "Strg+Rechts (warten auf das Kampfende)",
    run = function(out)
        local CB, Spells = Core.ClickBindings, Core.Spells
        if not (CB and CB.Assign and CB.Spell and Spells and Spells.BestKnown) then return out("Klick-Zauber", "fehlt") end
        local spell
        for _, role in ipairs({ "fast", "big", "hot", "emergency" }) do
            spell = spell or Spells.BestKnown(Spells.HealSpells(nil, role))
        end
        if not spell then return out("Heilzauber", "keiner gelernt (nur Klassen mit Heilzaubern)") end
        out("Heilzauber", ("%s (%d)"):format(tostring(Call(C_Spell and C_Spell.GetSpellName, spell)), spell))
        if Core.InCombat() then
            local shift, why1 = CB.Assign(CB.Spell(spell, "right", "SHIFT"))
            local ctrl, why2 = CB.Assign(CB.Spell(spell, "right", "CTRL"))
            out("Umschalt+Rechts", ("%s %s"):format(tostring(shift), tostring(why1)), "false combat")
            out("Strg+Rechts", ("%s %s"):format(tostring(ctrl), tostring(why2)), "false combat")
            out("Weiter", "nach dem Kampf liegen beide (Ausgabe von /ez debug pruefe klickzauber)")
        else
            local ok, why = CB.Assign(CB.Spell(spell, "left", "SHIFT"))
            out("Umschalt+Links", ok, true)
            if why then out("Grund", why) end
        end
    end,
})

-- Probe-Reihe der Auren: als ezTestRow (global, nur für die kurzen Folgezeilen der Roadmap wie
-- „/run ezTestRow:Release()“) – derselbe Name wie vorher in den /run-Zeilen, bis /reload
local function TestRow(out, key, opts)
    local AR = Core.AuraRows
    if not (AR and Core.AuraRow) then return out("Core.AuraRow", "fehlt") end
    out("Vorlage CustomAuraContainerTemplate", Call(AR.Available), true)
    out("Pandemie-Leuchten (PandemicSupported)", Call(AR.PandemicSupported))
    local old = G("ezTestRow")
    if type(old) == "table" and old.Release then pcall(old.Release, old) end
    local row, why = Core.AuraRow("ezTest", key, opts)
    rawset(_G, "ezTestRow", row)
    out("Reihe ezTest/" .. key, row and "angelegt (ezTestRow)" or ("nein: " .. tostring(why)))
    return row
end

Debug.AddCheck("aurenprobe", {
    title = "Auren-Reihe: Probe unter dem Zielfenster mit Knopf-Vorlage und Pandemie-Leuchten (ezTestRow)",
    run = function(out)
        local target = G("TargetFrame")
        TestRow(out, "dots8", { parent = target, unit = "target", anchor = { "TOPLEFT", target, "BOTTOMLEFT", 0, -4 },
            groups = { { "dots", "HARMFUL|PLAYER", { maxFrameCount = 6, button = { pandemic = true } } } } })
        out("Weiter", "eigenen DoT auf ein Ziel legen; ausblenden mit /run ezTestRow:Release()")
    end,
})

Debug.AddCheck("aurenvorschau", {
    title = "Auren-Reihe: Probe mit Halter „Test-DoTs“ (Bearbeitungsmodus) und vier Beispiel-Symbolen (ezTestRow)",
    run = function(out)
        local row = TestRow(out, "dots9", { parent = G("TargetFrame"), unit = "target",
            mover = { key = "ezTest.dots", label = "Test-DoTs" },
            groups = { { "dots", "HARMFUL|PLAYER", { button = true } } } })
        if row and row.Preview then out("Vorschau (4, zweites leuchtet)", (row:Preview(4, { pandemic = 2 })), true) end
        out("Weiter", "Esc » Bearbeitungsmodus: Rahmen „Test-DoTs“ verschieben; /run ezTestRow:Preview(0) blendet aus")
    end,
})

Debug.AddCheck("lebenstext", {
    combat = true,
    title = "Leben des Ziels und Kraft des Spielers als Text im Tooltip (auch gesperrt), gesperrt außerhalb/im Kampf?",
    run = function(out)
        local okH, health = Call(Core.UnitHealthText, "target")
        local okP, power = Call(Core.UnitPowerText, "player")
        out("UnitHealthText(target)", okH)
        out("UnitPowerText(player)", okP)
        local tip = G("GameTooltip")
        if tip and tip.SetOwner then
            pcall(tip.SetOwner, tip, G("UIParent"), "ANCHOR_CURSOR")
            -- der Text ist gesperrt, wenn es die Werte sind (Core.FormatSecret): nur weiterreichen, nie prüfen – ob
            -- einer da ist, sagt das gewöhnliche „ok“ davor (Leitlinie 6)
            if okH then pcall(tip.AddLine, tip, health) end
            if okP then pcall(tip.AddLine, tip, power) end
            pcall(tip.Show, tip)
            out("Tooltip", "zeigt beide Zeilen am Mauszeiger")
        end
        out("UnitPower(player) gesperrt", Secret(Call(G("UnitPower"), "player")))
        out("UnitPowerMax(player) gesperrt", Secret(Call(G("UnitPowerMax"), "player")))
        out("im Kampf", Core.InCombat())
    end,
})

-- Einheiten der Gruppe aus der einen Schleife (Core.GroupUnits, P4-uebergreifend-01): was Blizzard zählt und welche
-- Einheiten ezBuff, ezHeal, ezQuest und ezChat damit bekommen (mit und ohne dich), je Einheit ihr Name. Liest nur; ein
-- gesperrter Wert heißt „gesperrt“ (out vergleicht nichts).
Debug.AddCheck("gruppe", {
    combat = true,
    title = "Einheiten der Gruppe (Core.GroupUnits): mit und ohne dich, je Einheit der Name",
    run = function(out)
        out("IsInRaid", Call(G("IsInRaid")))
        out("GetNumGroupMembers", Call(G("GetNumGroupMembers")))
        out("GetNumSubgroupMembers", Call(G("GetNumSubgroupMembers")))
        local all, others = Core.GroupUnits(), Core.GroupUnits({ self = false })
        out("mit dir (ezHeal „bannen“, ezChat)", #all .. ": " .. table.concat(all, ", "))
        out("ohne dich (ezBuff, ezQuest)", #others .. ": " .. table.concat(others, ", "))
        for _, unit in ipairs(all) do
            out(unit .. (Core.UnitIs(unit, "player") == true and " (du)" or ""), Core.UnitFullName(unit))
        end
    end,
})

local hintProbe
Debug.AddCheck("blasen", {
    title = "Erklärblasen: vier Blasen (oben, unten, rechts, links) um den Schließen-Knopf des Charakterfensters",
    run = function(out)
        local frame = G("CharacterFrame")
        if not (frame and frame.IsShown and frame:IsShown()) then
            return out("Charakterfenster", "zu – erst öffnen (C), dann noch einmal")
        end
        hintProbe = hintProbe or Core.NewHints(function() return {} end)
        local close = G("CharacterFrameCloseButton") or Peek(frame, "CloseButton")
        for _, side in ipairs({ "above", "below", "right", "left" }) do
            hintProbe.Show(side, frame, close or frame, "Blase " .. side, side)
        end
        out("Blasen", "vier – je Pfeil zum Knopf? Nacheinander mit „OK“ schließen")
    end,
})

Debug.AddCheck("dungeons", {
    combat = true,
    title = "Dungeon-Tabelle: Dungeons mit mehreren Flügeln, Kürzel der Flügel von Düsterbruch, Stufen der Zone",
    run = function(out)
        local D = Core.Dungeons
        if not (D and D.All) then return out("Core.Dungeons", "fehlt") end
        local n = 0
        for _, e in ipairs(D.All()) do
            if type(e.wings) == "table" and #e.wings > 1 then
                n = n + 1
                out(("%s (%s)"):format(tostring(e.name), tostring(e.mapID)), #e.wings .. " Flügel")
            end
        end
        out("mit mehreren Flügeln", n)
        local dm = D.Get(429)
        for i, wing in ipairs(dm and dm.wings or {}) do
            out("Düsterbruch Flügel " .. i, ("%s, Kürzel „%s“"):format(tostring(wing.name), tostring(wing.short)))
        end
        local map = Call(C_Map and C_Map.GetBestMapForUnit, "player")
        out("Karte des Spielers", map)
        if map then
            local lo, hi, source = D.ZoneLevels(map)
            out("Stufen der Zone", lo and ("%s–%s (%s)"):format(tostring(lo), tostring(hi), tostring(source)) or hi)
        end
        local info = Call(C_LFGList and C_LFGList.GetLfgCategoryInfo, 2)
        out("Gruppensuche Kategorie 2", type(info) == "table" and tostring(info.name) or info)
    end,
})

Debug.AddCheck("mehrzahl", {
    combat = true,
    title = "Einzahl und Mehrzahl (Core.Plural) mit ezCores Text „Gegenstand“",
    run = function(out)
        local L = Core.L
        out("Plural(1)", Call(Core.Plural, 1, L.COUNT_ITEM_ONE, L.COUNT_ITEM_MANY))
        out("Plural(3)", Call(Core.Plural, 3, L.COUNT_ITEM_ONE, L.COUNT_ITEM_MANY))
    end,
})

Debug.AddCheck("elixier", {
    combat = true,
    title = "Fläschchen und Elixiere in der Tasche: Aura laut Client (ItemAura) und ob sie gerade wirkt (FindAura)",
    run = function(out)
        local Spells, Auras = Core.Spells, Core.Auras
        if not (Spells and Spells.ElixirItems and Spells.ItemAura and Spells.FindAura and Auras and Auras.Scan) then
            return out("Wissen", "fehlt")
        end
        local known, seen, n = Spells.ElixirItems() or {}, {}, 0
        local list = Auras.Scan("player", "HELPFUL")
        Core.ForEachBagItem(function(_, _, info)
            local id = Num(info.itemID)
            if id and known[id] and not seen[id] then
                seen[id], n = true, n + 1
                local aura = Spells.ItemAura(id)
                local found = aura and Spells.FindAura(list, aura)
                out(("Gegenstand %d"):format(id), ("Aura %s, wirkt %s"):format(tostring(aura), tostring(found ~= nil)))
            end
        end, "carried")
        if n == 0 then out("Fläschchen/Elixiere", "keine in der Tasche") end
    end,
})

---------------------------------------------------------------------------
-- Datenquellen, Karte, Sammeln
---------------------------------------------------------------------------

Debug.AddCheck("questiedb", {
    title = "QuestieDB: Vertrag, ein Name, Dauer von 2000 Beute-Abfragen und der Gegner-Punkte einer Zone, Speicher",
    run = function(out)
        local Q = Path(Core, "Sources", "Questie")
        local lib = Q and Q.Lib and Q.Lib()
        if type(lib) ~= "table" then return out("LibQuestieDB", "nicht geladen (Questie bzw. QuestieDB an?)") end
        out("RequireContract(4)", Call(Peek(lib, "RequireContract"), 4), true)
        out("contractVersion", Peek(lib, "contractVersion"), 4)
        out("Item.name(2589)", Call(Path(lib, "Item", "name"), 2589))
        local clock = G("debugprofilestop")
        if type(clock) ~= "function" then return out("debugprofilestop", "fehlt") end
        out("Speicher davor (KB)", math.floor(collectgarbage("count")))
        local drops = Path(lib, "Item", "npcDrops")
        if type(drops) == "function" then
            local t = clock()
            for i = 1, 2000 do pcall(drops, i) end
            out("2000 × Item.npcDrops (ms)", math.floor(clock() - t))
        end
        if Q and Q.Spawns and Q.ForgetSpawns and Q.SpawnsFinish then
            local t = clock()
            pcall(Q.ForgetSpawns)
            pcall(Q.Spawns, 1429)
            pcall(Q.SpawnsFinish)
            out("Gegner-Punkte Wald von Elwynn, ganzer Durchlauf (ms)", math.floor(clock() - t))
        end
        out("Speicher danach (KB)", math.floor(collectgarbage("count")))
    end,
})

-- Blizzards Fehlermeldungen beim Sammeln, Schlossknacken und Kürschnern (GlobalStrings) – Wortlaut im deutschen
-- Client; laut GlobalStrings.csv (Build 1.60.1.71427) gibt es ERR_USE_LOCKED_WITH_SPELL_SI und
-- SPELL_FAILED_REQUIRES_SKILL_SI nicht
Debug.AddCheck("meldungen", {
    combat = true,
    title = "Meldungen des Clients zu nötiger Fertigkeit (Sammeln, Schlossknacken, Kürschnern) im Wortlaut",
    run = function(out)
        for _, name in ipairs({ "ERR_USE_LOCKED_WITH_SPELL_KNOWN_SI", "ERR_USE_LOCKED_WITH_SPELL_SI",
            "SPELL_FAILED_REQUIRES_SKILL_SI", "SPELL_FAILED_MIN_SKILL", "SPELL_FAILED_LOW_CASTLEVEL",
            "UNIT_SKINNABLE_LEATHER" }) do
            local text = G(name)
            out(name, type(text) == "string" and ("„" .. text .. "“") or "fehlt")
        end
    end,
})

local function Pins(out, provider)
    local MP = Core.MapPins
    if not (MP and MP.AddProvider) then return out("Core.MapPins", "fehlt") end
    out("Anbieter „Test“", MP.AddProvider("Test", provider) and "angemeldet" or "nicht angemeldet")
    out("Weiter", "/run ezCore.MapPins.RemoveProvider(\"Test\") nimmt die Punkte wieder weg")
end

Debug.AddCheck("kartenpunkte", {
    title = "Weltkarte: zwei Testpunkte in der Mitte (Schicht über Blizzards Kartenbild), mit Tooltip und Klick",
    run = function(out)
        Pins(out, { punkte = function() return { { x = 0.5, y = 0.5 }, { x = 0.52, y = 0.5 } } end,
            tooltip = function(t) t:AddLine("Testpunkt") end,
            klick = function() Core.Print(Core.name, "Klick") end })
    end,
})

Debug.AddCheck("kartenlast", {
    title = "Weltkarte: 1000 Testpunkte (Ruckeln beim Zoomen und beim Wechsel der Zone?)",
    run = function(out)
        local points = {}
        for i = 1, 1000 do points[i] = { x = (i % 40) / 40, y = math.floor(i / 40) / 25 } end
        Pins(out, { punkte = function() return points end })
    end,
})

Debug.AddCheck("minikartenpunkte", {
    title = "Minikarte: eigene Fundorte der Zone als Testpunkte (auch auf der Minikarte)",
    run = function(out)
        local Gathering = Core.Gathering
        if not (Gathering and Gathering.Nodes) then return out("Core.Gathering", "fehlt") end
        local map = Call(C_Map and C_Map.GetBestMapForUnit, "player")
        local nodes = map and Gathering.Nodes(map) or {}
        out("Fundorte dieser Zone", #nodes)
        Pins(out, { punkte = function(m) return Gathering.Nodes(m) end,
            tooltip = function(t, p) t:AddLine("Fundort " .. tostring(p.id)) end, minikarte = true })
    end,
})

Debug.AddCheck("sammelroute", {
    combat = true,
    title = "Routen-Rechner: Runde über die eigenen Fundorte der Zone – je Karte Stellen und Länge in Yards",
    run = function(out)
        local Route, Gathering = Core.Route, Core.Gathering
        if not (Route and Route.Build and Gathering and Gathering.Nodes) then return out("Route", "fehlt") end
        local map = Call(C_Map and C_Map.GetBestMapForUnit, "player")
        if not map then return out("Karte", "unbekannt") end
        local route = Route.Build(Gathering.Nodes(map), { sync = true })
        local n = 0
        for id, e in pairs(type(route) == "table" and route.maps or {}) do
            n = n + 1
            out("Karte " .. tostring(id), ("%d Stellen, %d Yards"):format(#(e.points or {}), math.floor(Num(e.length) or 0)))
        end
        if n == 0 then out("Runde", "keine (zu wenige Fundorte)") end
    end,
})

---------------------------------------------------------------------------
-- Blizzards Einstellungen, Beiträge, Schnittstellen
---------------------------------------------------------------------------

Debug.AddCheck("einstellungsliste", {
    combat = true,
    title = "Blizzards Einstellungen: ist die Liste der offenen Seite (dataProvider) unverunreinigt?",
    run = function(out)
        local box = Path(G("SettingsPanel"), "Container", "SettingsList", "ScrollBox")
        local view = box and Call(box.GetView, box)
        if not view then return out("Einstellungsliste", "nicht gefunden (Esc » Optionen öffnen)") end
        local secure, taint = Call(G("issecurevariable"), view, "dataProvider")
        out("dataProvider sicher", secure, true)
        if taint then out("verunreinigt von", taint) end
    end,
})

Debug.AddCheck("beuteprobe", {
    title = "Beute aus Beiträgen: Testbeute (Leinenstoff, 40 %, 2 Spieler, Build 71037) für das Ziel bis /reload",
    run = function(out)
        local DB = Core.DB
        local npc = Call(Core.NpcID, Call(G("UnitGUID"), "target"))
        if not npc then return out("Ziel", "erst einen Gegner anvisieren") end
        if not (DB and DB.Ship) then return out("Core.DB.Ship", "fehlt") end
        local ok = DB.Ship("drops", { fmt = 1, life = "seen", v = 2, builds = { hi = 71037 }, contributors = 2 },
            { loot = { [npc] = { orig = 2, diff = { [0] = { cnt = 10, items = { [2589] = { f = 4, s = 5 } } } } } } })
        out("Testbeute für Gegner " .. npc, ok and "geladen" or "nicht geladen")
        out("Weiter", "Maus über den Gegner (ezLoot: „Beute im Tooltip von Gegnern“); /reload entfernt sie")
    end,
})

-- Namen, die Blizzard weder beschreibt noch selbst benutzt (docs/roadmap/uebergreifend.md, API-Prüfung), und
-- abgelöste Namen – als Texte gelesen, damit die Prüfung der Schnittstellen sie nicht als Aufruf zählt
Debug.AddCheck("apinamen", {
    combat = true,
    title = "Schnittstellen: gibt es die unbeschriebenen und die abgelösten Namen auf diesem Client?",
    run = function(out)
        for _, name in ipairs({ "GetActiveLevel", "GetAvailableLevel", "GetBattlefieldPortExpiration",
            "GetGuildRosterLastOnline", "GetMacroIndexByName", "GetSavedInstanceEncounterInfo",
            "GetSendMailItemLink" }) do
            out(name, type(G(name)))
        end
        local trade = G("C_TradeSkillUI")
        for _, name in ipairs({ "GetRecipeItemLink", "GetTradeSkillLine" }) do
            out("C_TradeSkillUI." .. name, type(Peek(trade, name)))
        end
        out("CVar loadDeprecationFallbacks", Call(Path(G("C_CVar"), "GetCVar"), "loadDeprecationFallbacks"))
        for _, name in ipairs({ "IsPlayerSpell", "IsSpellKnown", "GetActionText", "GetWeaponEnchantInfo",
            "GetAutoCompleteRealms", "GetInspectSpecialization", "GetCameraZoom" }) do
            out(name .. " (abgelöst bzw. Auskunft)", type(G(name)))
        end
    end,
})

-- Klassen-Berufe Gifte und Comprehension (Prüfung vom 15.12.2026, P4-ezCore-07, -02, -05): Was liest ezCore aus der
-- Fertigkeitenliste, und was meldet Blizzards Berufefenster (GetBaseProfessionInfo, GetChildProfessionInfo)? Vorher
-- als Schurke „Gifte“ bzw. als Magier „Studieren“ wirken. Nur lesen, auch im Kampf.
Debug.AddCheck("nebenberufe", {
    combat = true,
    title = "Klassen-Berufe: Rang aus der Fertigkeitenliste, Blizzards Berufefenster, Name im Tooltip",
    run = function(out)
        local P, K = Core.Professions, Core.Knowledge
        if not (P and P.ReadClass and K and K.ClassProfessions) then return out("Core.Professions.ReadClass", "fehlt") end
        local class = Core.PlayerClass and Core.PlayerClass()
        out("Klasse", class)
        local defs = K.ClassProfessions(class)
        if #defs == 0 then out("Klassen-Beruf", "keiner für diese Klasse (Schurke: Gifte, Magier: Comprehension)") end
        local list, complete = P.ReadClass(class)
        for _, def in ipairs(defs) do
            local found
            for _, p in ipairs(list) do if p.key == def.key then found = p end end
            out(def.key .. " (Linie " .. def.skillLine .. ")", found and ("%s, Rang %s/%s"):format(tostring(found.name),
                tostring(found.rank), tostring(found.max)) or "nicht in der Fertigkeitenliste")
            out(def.key .. ": Name für Tooltips", K.ProfessionName(def.key))
            local ok, display = pcall(Path(G("C_TradeSkillUI"), "GetTradeSkillDisplayName"), def.skillLine)
            out(def.key .. ": GetTradeSkillDisplayName", ok and display or "fehlt")
        end
        out("Fertigkeitenliste vollständig", complete and "ja" or "nein (eingeklappte Überschrift?)")
        local trade = G("C_TradeSkillUI")
        local base = Call(Path(trade, "GetBaseProfessionInfo"))
        local child = Call(Path(trade, "GetChildProfessionInfo"))
        out("Berufefenster: professionID / parentProfessionID", type(base) == "table"
            and (tostring(Peek(base, "professionID")) .. " / " .. tostring(Peek(base, "parentProfessionID"))) or "kein Fenster offen")
        if type(child) == "table" then
            out("Unterlinie: professionID / parentProfessionID", tostring(Peek(child, "professionID")) .. " / "
                .. tostring(Peek(child, "parentProfessionID")))
        end
        local key, rank, own = K.CurrentProfession()
        out("ezCore erkennt im Fenster", key and ("%s, Rang %s, eigenes %s"):format(key, tostring(rank), tostring(own))
            or "keinen Beruf")
        out("Weiter", "als Schurke „Gifte“, als Magier „Studieren“ wirken und den Schritt wiederholen; dann Maus über eine "
            .. "Schriftrolle bzw. ein Gift: steht dort „Schriftrolle zum Entziffern“ bzw. der Rang?")
    end,
})

-- Ruhm-Fraktionen (Prüfung vom 15.12.2026, P4-ezCore-09): Stehen 2800 (PvP-Rang) und 2802 (Vermächtnis-Spur) in der
-- Ruf-Liste, und hält der Client sie für Ruhm-Fraktionen? Was merkt ezCore als „zuletzt geänderte Fraktion“? Nur lesen.
Debug.AddCheck("ruhm", {
    combat = true,
    title = "Ruhm-Fraktionen 2800 und 2802: in der Ruf-Liste, IsMajorFaction, Ruhm-Stufe, zuletzt geänderte Fraktion",
    run = function(out)
        local R, F = G("C_Reputation"), Core.Factions
        if type(R) ~= "table" then return out("C_Reputation", "fehlt") end
        local inList = {}
        local n = Num(Call(Path(R, "GetNumFactions"))) or 0
        for i = 1, n do
            local d = Call(Path(R, "GetFactionDataByIndex"), i)
            local id = type(d) == "table" and Num(Peek(d, "factionID"))
            if id then inList[id] = i end
        end
        for _, id in ipairs({ 2800, 2802 }) do
            out(id .. ": in der Ruf-Liste", inList[id] and ("Zeile " .. inList[id]) or "nein")
            out(id .. ": IsMajorFaction", Call(Path(R, "IsMajorFaction"), id))
            local d = Call(Path(R, "GetFactionDataByID"), id)
            out(id .. ": Name, Stand, Wert", type(d) == "table" and ("%s, %s, %s"):format(tostring(Peek(d, "name")),
                tostring(Peek(d, "reaction")), tostring(Peek(d, "currentStanding"))) or "keine Angabe")
            out(id .. ": Ruhm-Stufe (C_MajorFactions)", Call(Path(G("C_MajorFactions"), "GetCurrentRenownLevel"), id))
            local f = F and F.Info and F.Info(id)
            out(id .. ": ezCore major", f and tostring(f.major == true) or "keine Angabe")
        end
        out("Zuletzt geänderte Fraktion (Core.LastFaction)", Core.LastFaction and Core.LastFaction())
        out("Weiter", "einen Ehrenpunkt bzw. Vermächtnis-Fortschritt holen und den Schritt wiederholen: bleibt die "
            .. "zuletzt geänderte Fraktion eine gewöhnliche?")
    end,
})

-- Größe der Preise (Prüfung vom 15.12.2026, P4-ezMarket-01; ersetzt den alten Prüfpunkt mit /dump ezCore.Prices.Size()):
-- Schätzung und Warnschwelle, dazu einmal genau gemessen (Core.Serialize über alle Preise – deshalb nicht im Kampf).
-- Nur lesen.
Debug.AddCheck("preisgroesse", {
    title = "Preise: Ablage, Sätze, geschätzte und gemessene Größe, Warnschwelle",
    run = function(out)
        local M, P = Core.DB and Core.DB.Market, Core.Prices
        if not (M and P) then return out("Preis-Schicht", "fehlt") end
        local st = M.Stats()
        out("Ablage", st.where)
        out("Sätze, Bereiche", ("%d, %d"):format(st.items, st.areas))
        if M.LimitState then
            local bytes, limit, warned, file = M.LimitState()
            out("geschätzt (Byte)", bytes)
            out("Warnschwelle (Byte)", limit)
            out("Hinweis in dieser Sitzung gezeigt", warned)
            out("Datei", file or "keine (nur Arbeitsspeicher)")
        end
        local size = P.Size and P.Size()
        if type(size) == "table" then
            out("gemessen: Sätze, Tagespunkte, Erfassungen", ("%d, %d, %d"):format(size.items, size.points, size.captures))
            out("gemessen (Byte, Text von Core.Serialize)", size.bytes)
            if size.old then out("alter Speicher ezCoreDB.prices (Byte)", size.old.bytes) end
        end
        out("Weiter", "dazu die Größe der Datei ezMarket.lua unter SavedVariables melden (nur die Zahl, keine Datei)")
    end,
})

-- Händlerpreise mit dem eigenen Ruf-Rabatt (Prüfung vom 15.12.2026, P4-ezCore-06): am offenen Händlerfenster je Ware der
-- gesehene Preis, der Grundpreis laut Client (ItemSparse.BuyPrice) und das Verhältnis; dazu der gelernte Rabatt dieses
-- Charakters bei diesem Händler. Nur lesen (gelernt wird beim Öffnen des Fensters ohnehin).
Debug.AddCheck("haendlerpreis", {
    combat = true,
    title = "Händlerpreise: gesehen, Grundpreis laut Client, Verhältnis, eigener Rabatt bei diesem Händler",
    run = function(out)
        local P, CD = Core.Prices, Core.ClientData
        local Keys = Core.DB and Core.DB.Keys
        local npc = Keys and Keys.Npc and Keys.Npc("npc")
        out("Händler (NPC)", npc or "kein Händlerfenster offen")
        if not (P and P.VendorRebate) then return out("Prices.VendorRebate", "fehlt") end
        local f, t = P.VendorRebate(npc)
        out("gelernter Rabatt (Faktor, gelernt am)", f and ("%s, %s"):format(f, tostring(t)) or "keiner")
        local store = Core.me and Core.me.vendorRebate
        local n = 0
        for _ in pairs(type(store) == "table" and store or {}) do n = n + 1 end
        out("Händler mit gelerntem Rabatt (dieser Charakter)", n)
        local num = Num(Call(G("GetMerchantNumItems"))) or 0
        local MF = G("C_MerchantFrame")
        local shown = 0
        for i = 1, num do
            if shown >= 8 then break end
            local id = Num(Call(G("GetMerchantItemID"), i))
            local info = MF and Call(Path(MF, "GetItemInfo"), i)
            local price, per = type(info) == "table" and Num(Peek(info, "price")), type(info) == "table" and Num(Peek(info, "stackCount"))
            local buy, stack = nil, nil
            if id and CD and CD.VendorBase then buy, stack = CD.VendorBase(id) end
            if id and buy then
                shown = shown + 1
                out("Ware " .. id, ("gesehen %s für %s, Grundpreis %s für %s, Verhältnis %s"):format(tostring(price),
                    tostring(per), tostring(buy), tostring(stack), tostring(P.VendorRatio and P.VendorRatio(id, price, per))))
            end
        end
        if num > 0 and shown == 0 then out("Waren mit Grundpreis", "keine (nur Waffen, Rüstung oder Sonderwährung)") end
    end,
})
