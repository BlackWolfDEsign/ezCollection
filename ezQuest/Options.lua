local _, ns = ...
local L = ns.L

-- Einstellungen unter Esc → Optionen → AddOns → ezCollection → ezQuest (Seite von ezCore).
-- Hauptseite: „Allgemein“ → Themen mit den Alltags- und Opt-in-Schaltern; alles Übrige steht auf der Unterseite
-- „Feinheiten“ (page:Fine, ezCore), die mit „Erweitert“ endet (Antworten des Nutzers vom 19.12.2026: „Unterseite
-- „Feinheiten“ (Empfohlen)“, „Ja, so bauen (Empfohlen)“ und „Ans Ende von „Feinheiten“ (Empfohlen)“). Auf der
-- Hauptseite steht, was ohne Klick handelt oder Blizzards Zustände umstellt – samt seinen Unterschaltern –, und der
-- Hauptschalter der Leveling-Route; die Liste hält Tests/feinheiten1912_test.lua fest.
local page

-- Blizzards Questlog auf- oder zuklappen (ezCore.TogglePanel kennt den Weg je Client). Im Kampf bleibt es zu,
-- ezCore zeigt dann den Hinweis „Im Kampf lässt sich dieses Fenster nicht öffnen …“. Rückgabe: true oder
-- false und der Grund ("combat", "missing", "error").
function ns.OpenQuestLog()
    return ezCore.TogglePanel("questlog")
end

local function Register()
    if page then return end
    page = ezCore.NewSettingsPage(ns)
    if not page then return end

    -- Allgemein: Blizzards Questlog (das Fenster, das ezQuest erweitert)
    page:Button(L.OPT_OPEN, L.OPT_OPEN_BUTTON, ns.OpenQuestLog, L.OPT_OPEN_TIP)
    -- Unterseite „Feinheiten“ mit dem Knopf „Feinheiten – Öffnen“ hier unter „Allgemein“; gefüllt wird sie nach der
    -- Hauptseite (ihre Unterschalter finden dann die Hauptschalter). Ohne Blizzards Unterseiten: alles auf diese Seite
    local fine = page:Fine() or page

    ---------------------------------------------------------------------------
    -- Hauptseite
    ---------------------------------------------------------------------------
    page:Header(L.OPT_HEADER_LEVEL)
    page:Checkbox("sortTracker")
    page:Checkbox("sortSuperTrack", nil, { parent = "sortTracker" })     -- Zielverfolgung nach dem Sortieren zurücksetzen (ab Werk aus, Welle 29)

    page:Header(L.OPT_HEADER_AUTO)
    page:Checkbox("autoQuest")
    -- Unterschalter grau, solange „Automatisch annehmen“ aus ist (Auto.On; Querschnitt „Unterschalter ausgrauen“)
    page:Checkbox("autoTrivial", nil, { parent = "autoQuest" })
    page:Checkbox("autoRepeatable", nil, { parent = "autoQuest" })
    page:Checkbox("autoReward", nil, { parent = "autoQuest" })

    -- Quests teilen (Share.lua): automatisch ab Werk aus (sendet ohne Klick); beide Haken stehen auch im Zahnrad-Menü
    -- am Questlog. Beim Beitritt (ShareJoin.lua, 24.11.2026): ohne Klick ab Werk aus. Der Knopf an der Questverfolgung,
    -- die Auswahl der Quests und „Jetzt teilen“ stehen auf „Feinheiten“. Beim Betreten einer Instanz (ShareDungeon.lua,
    -- 20.12.2026): ohne Klick ab Werk aus
    page:Header(L.OPT_HEADER_SHARE)
    page:Checkbox("autoShare")
    page:Checkbox("joinShare")
    page:Checkbox("dungeonShare")

    -- (Abschnitt „Quest-Gegenstände“ mit „Quest-Gegenstände erkennen“ entfiel mit Nr. 45 der Einstellungs-Prüfung vom
    -- 19.11.2026: die Erkennung läuft immer)

    -- Funkeln und Hervorheben: Symbole in der Welt (Blizzards CVars) – beide stellen Blizzards Einstellungen um und
    -- stehen deshalb hier; Funkeln in Tasche und Beutefenster, Fortschritt im Tooltip und die Wege zu Blizzards eigenen
    -- Einstellungen (Leitlinie 1) auf „Feinheiten“
    page:Header(L.OPT_HEADER_SHINE, L.OPT_HEADER_SHINE_TIP)
    -- Quest-Objekte funkeln (Blizzards Umriss-Modus und Funkeln, Sparkle.lua): grau, wenn der Client die Einstellungen
    -- nicht kennt, ein Addon sie nicht setzen darf oder Forever Loot Sparkles es übernimmt (Grund im Tooltip)
    local sparkleTip
    if ns.Sparkle and #ns.Sparkle.Hints() > 0 then
        sparkleTip = L.OPT_worldSparkle_TIP .. "\n\n" .. table.concat(ns.Sparkle.Hints(), " ")
    end
    local _, sparkleRow = page:Checkbox("worldSparkle", sparkleTip)
    if sparkleRow and sparkleRow.AddModifyPredicate and ns.Sparkle then
        sparkleRow:AddModifyPredicate(function() return ns.Sparkle.Supported() and not ns.Sparkle.Other() end)
    end
    local worldTip
    if ns.World and (not ns.World.Supported() or ns.World.Other()) then
        worldTip = L.OPT_worldIcons_TIP .. "\n\n" .. table.concat(ns.World.Hints(), " ")
    end
    local _, worldRow = page:Checkbox("worldIcons", worldTip)
    if worldRow and worldRow.AddModifyPredicate and ns.World then
        -- grau, wenn der Client keine der CVars kennt, ein Addon sie nicht setzen darf oder eine alte Fassung von
        -- Forever Loot Sparkles sie selbst setzt (Grund im Tooltip)
        worldRow:AddModifyPredicate(function() return ns.World.Supported() and not ns.World.Other() end)
    end

    -- Leveling-Route (LevelRoute.lua): hier der Haupt-Schalter und die Verfolgung (ab Werk aus: stellt Blizzards
    -- Verfolgung um); Knopf, Reihenfolge, Händler, Kräuter und Erze (nur mit Beruf), Abstecher, schwere Quests, Linie
    -- und Pfeil stehen auf „Feinheiten“ – dieselben Haken stehen im Zahnrad-Menü am Questlog. Den Pfeil beim
    -- Weiterrücken regelt seit Nr. 94 der Einstellungs-Prüfung vom 19.11.2026 allein ezMaps „Zielverfolgung einschalten“
    page:Header(L.OPT_HEADER_ROUTE, L.OPT_HEADER_ROUTE_TIP)
    page:Checkbox("levelRoute")
    -- alles darunter grau, solange „Leveling-Route“ aus ist (LR.Compute rechnet dann nicht; Querschnitt „Unterschalter
    -- ausgrauen“) – auch über die Seiten hinweg
    local function route() return { parent = "levelRoute" } end
    page:Checkbox("routeWatch", nil, route())

    ---------------------------------------------------------------------------
    -- Unterseite „Feinheiten“: Themen in derselben Reihenfolge, am Ende „Erweitert“
    ---------------------------------------------------------------------------
    fine:Header(L.OPT_HEADER_LEVEL)
    fine:Checkbox("levelInDialogs")
    -- ein Klick: sortiert auch, wenn die Zielverfolgung einer betroffenen Quest folgt, und setzt sie zurück
    -- (im Kampf: gemerkt, gleich danach sortiert; Tracker.SortNow)
    fine:Button(L.OPT_SORT_NOW, L.OPT_SORT_NOW_BUTTON, function() ns.Tracker.SortNow() end, L.OPT_SORT_NOW_TIP)

    -- Quests teilen: Knopf an der Questverfolgung (sendet erst auf Klick), Auswahl der Quests für Knopf und Automatik
    -- beim Beitritt, dazu das Teilen per Klick (der Knopf steht auch im Zahnrad-Menü am Questlog)
    fine:Header(L.OPT_HEADER_SHARE)
    fine:Checkbox("joinButton")
    local which = {}
    for _, value in ipairs(ns.CHOICES.joinShareWhich) do which[#which + 1] = { value, L["JOIN_WHICH_" .. value] } end
    fine:Dropdown("joinShareWhich", which)
    fine:Button(L.OPT_SHARE_NOW, L.OPT_SHARE_NOW_BUTTON, function() ns.Share.Now() end, L.SHARE_MENU_NOW_TIP)

    fine:Header(L.OPT_HEADER_TINT)
    fine:Checkbox("tintNew")

    fine:Header(L.OPT_HEADER_SHINE, L.OPT_HEADER_SHINE_TIP)
    fine:Button(L.OPT_WORLD_CONTROLS, L.OPT_OPEN_BUTTON, function() ns.World.OpenBlizzard("controls") end,
        L.OPT_WORLD_CONTROLS_TIP)
    fine:Button(L.OPT_WORLD_ICONS, L.OPT_OPEN_BUTTON, function() ns.World.OpenBlizzard("accessibility") end,
        L.OPT_WORLD_ICONS_TIP)
    -- Funkeln in Tasche und Beutefenster wirkt nur mit ezBag bzw. ezLoot: die Zeile steht nur, wenn das Modul läuft;
    -- ezLoot zeigt denselben Schalter als Spiegel unter „Plündern- und Würfelfenster“ (Einstellungs-Prüfung vom
    -- 19.11.2026, Abschnitt 3; Shine.SetEnabled)
    fine:Checkbox("bagShine", nil, { shown = function() return ezCore.IsLoaded("ezBag") end })
    fine:Checkbox("lootShine", nil, { shown = function() return ezCore.IsLoaded("ezLoot") end })
    fine:Checkbox("progressTip")

    fine:Header(L.OPT_HEADER_DUNGEON)
    fine:Checkbox("dungeonQuests")
    fine:Checkbox("entranceButton")

    -- Quest-ID: Zeile im Tooltip des Questlogs und die Abfrage „Quest mit ID erledigt?“ (auch im Zahnrad-Menü am
    -- Questlog, QuestId.lua)
    fine:Header(L.OPT_HEADER_ID)
    fine:Checkbox("questIdTip")
    fine:Button(L.OPT_ID_CHECK, L.OPT_ID_CHECK_BUTTON, function() ns.QuestId.Ask() end, L.OPT_ID_CHECK_TIP)

    -- Leveling-Route: die Unterschalter geschlossen (der Hauptschalter und „Nächste Quest in Blizzards Verfolgung“
    -- stehen auf der Hauptseite)
    fine:Header(L.OPT_HEADER_ROUTE, L.OPT_HEADER_ROUTE_TIP)
    fine:Checkbox("routeAuto", nil, route())          -- ohne Klick rechnen (Wunsch des Nutzers vom 18.11.2026, ab Werk an)
    fine:Button(L.OPT_ROUTE_NOW, L.OPT_ROUTE_NOW_BUTTON, function() ns.LevelRoute.Command("") end, L.OPT_ROUTE_NOW_TIP, route())
    -- Reihenfolge: Kürzester Rundweg (ab Werk seit dem 19.12.2026), Quests je Weg (Entscheidung des Nutzers vom
    -- 05.12.2026) oder Erfahrung je Zeit (RouteWay.lua)
    local order = {}
    for _, value in ipairs(ns.CHOICES.routeOrder) do order[#order + 1] = { value, L["ROUTE_ORDER_" .. value] } end
    fine:Dropdown("routeOrder", order, nil, route())
    fine:Checkbox("routeCollect", nil, route())      -- Abgaben je Ort sammeln (Spieltest vom 15.12.2026, ab Werk an)
    fine:Checkbox("routeVendor", nil, route())
    -- „Händler einplanen bei höchstens … freien Plätzen“ unter „Händler am Weg einplanen“ (Abschnitt 3): eingerückt und
    -- grau, solange der Händler-Halt aus ist
    fine:Slider("routeVendorFree", 0, 20, 1, nil, nil, { parent = "routeVendor" })
    fine:Checkbox("routeTrainer", nil, route())       -- Lehrer am Weg, sobald neue Ränge warten (P4-ezQuest-02, ab Werk an)
    fine:Checkbox("routeFlight", nil, route())        -- Flug vor einem Schritt in einer anderen Zone (24.12.2026, ab Werk an)
    fine:Checkbox("routeGather", nil, { parent = "levelRoute", shown = function() return ns.LevelRoute.HasGather() end })
    fine:Slider("routeDetour", 0, 200, 10, function(value) return L.GATHER_YARDS:format(value) end, nil, route())
    fine:Checkbox("routeHard", nil, route())
    -- Dungeon-Quests als Halt „Dungeon X“ am Eingang (P3-ezQuest-02, ab Werk aus)
    fine:Checkbox("routeDungeon", nil, route())
    fine:Checkbox("routeLine", nil, route())
    fine:Checkbox("routeArea", nil, route())      -- Nester und Rundgang des laufenden Schritts (RouteAreas.lua)
    fine:Checkbox("routeMiniArrow", nil, route())
    -- Größe des Pfeils (Spieltest 20.11.2026): eingerückt und grau, solange der Pfeil aus ist
    fine:Slider("routeMiniArrowSize", 12, 64, 2, ezCore.Pixels, nil, { parent = "routeMiniArrow",
        enabledWhen = function() return ns.Enabled("levelRoute") and ns.Enabled("routeMiniArrow") end })
    fine:Checkbox("routeArrowText", nil, { parent = "routeMiniArrow",
        enabledWhen = function() return ns.Enabled("levelRoute") and ns.Enabled("routeMiniArrow") end })

    -- Erfahrungsleiste (XPPreview.lua): Quest-Erfahrung als Vorschau auf Blizzards Leiste (Feature I1, 18.11.2026)
    fine:Header(L.OPT_HEADER_XP, L.OPT_HEADER_XP_TIP)
    fine:Checkbox("xpPreview")
    fine:Checkbox("xpTickFollow", nil, { parent = "xpPreview", enabledWhen = function() return ns.Enabled("xpPreview") end })

    fine:Advanced()
    fine:StatusButton(L.OPT_STATUS_TIP)   -- „Status – Im Chat zeigen“ (ezCore, T9-2)
    fine:TourButton(ns.Tour and ns.Tour.tour)   -- „Erklärung erneut zeigen“ (Erklärblasen, Tour.lua)
    fine:ResetButton()   -- „Einstellungen zurücksetzen“ mit Rückfrage (ezCore); setzt die Schalter beider Seiten zurück
    fine:Companions()    -- „Ergänzende Addons“ mit Link zum Kopieren (Core.AddCompanion in Core.lua)

    page:Register()
end

ns.OnReady(function() ns.Try("Settings", Register) end)

function ns.OpenSettings()
    return page ~= nil and page:Open()
end
