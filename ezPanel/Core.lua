local ADDON, ns = ...
local L = ns.L

--[[
    ezPanel – Info-Leiste im Originalstil von WoW Forever.

    Aufbau:
      Core.lua     Helfer, Ereignisse, Datenbank, Charakterdaten, Slash-Befehle
      Bar.lua      die Leiste (oben), Hintergrund, Ausblenden, Spielwelt-Platz
      TopSpace.lua Platz oben: Blizzards Fenster am oberen Rand rücken unter die Leiste
      Blocks.lua   Bausteine: Anzeige, Anordnung, Ziehen, Tooltip, Rechtsklick-Menü
      Blocks\*.lua die einzelnen Bausteine (Gold, XP, Uhr, …)
      Import.lua   einmalige Übernahme der Titan-Panel-Einstellungen
      Options.lua  Einstellungen unter Esc → Optionen → AddOns → ezPanel

    Keine geschützten Frames: ezPanel legt sich über den Bildschirm. Blizzards
    Fenster am oberen Rand rücken nur taint-sicher und abschaltbar unter die
    Leiste (TopSpace.lua); die Spielwelt verkleinert Bar.lua auf Wunsch.
]]

ns.DEFAULTS = {
    topBar = true,
    skin = "title",
    alpha = 1,
    fontSize = 10,
    scale = 1,
    spacing = 16,
    strata = "MEDIUM",
    autoHideTop = false,
    hideInCombat = false,
    -- Blizzards Fenster oben rücken unter die Leiste (TopSpace.lua). Ab Werk aus, „Allem zustimmen“ schaltet es ein
    -- (Intro.CONSENT; Entscheidung des Nutzers vom 21.11.2026, wörtlich „ja die 3 default aus: mit "allem einverstanden" an aus bleibt aber Zeichen am Leuchten“). Gespeicherte Werte
    -- bleiben: ezCores Gerüst schreibt den Standard beim Laden in ezPanelDB.settings (Core.FillDefaults) – wer ezPanel
    -- schon hatte, hat „an“ gespeichert und behält es; nur neue Installationen starten aus
    reserveTop = false,
    viewport = false,
    locked = false,
    tooltipsInCombat = true,
    -- Andere Charaktere im Tooltip der Bausteine Taschen, Währungen, Gegenstandsstufe, Berufe und Reparatur: ein
    -- gemeinsamer Schalter statt fünf (Entscheidung des Nutzers vom 21.11.2026: „Ein gemeinsamer Schalter (Empfohlen)“);
    -- gespeicherte Werte der Bausteine übernimmt ns.MigrateTipAlts
    tipAlts = true,
    moneyStyle = "coins",
}

-- „Allem zustimmen“ (ezCore, Werkzeuge/FirstStart.lua: Intro.Registered; Spieltest 20.11.2026): jeder Schalter oben,
-- der ab Werk aus ist und kein Ablauf ohne Klick (die stehen in Intro.CONSENT). "on": mit der Zustimmung gesetzt;
-- "risk": bleibt aus, riskiert Blizzards Regeln oder Schutz; "choice": Geschmack, Filter, Leitlinie 9 oder 11.
-- tools/Tests/agree_test.lua prüft, dass jeder neue Schalter mit false hier oder in Intro.CONSENT steht.
ns.AGREE = {
    viewport = "choice", autoHideTop = "choice", hideInCombat = "choice", locked = "choice",
}

-- Reihenfolge für Slash-Befehle (Schlüssel, deutscher Befehl).
-- en: englisches Wort (Gesamtreview T10-1; nie die Kennung eines Bausteins – Schalter gehen vor Bausteinen)
ns.TOGGLES = {
    { "topBar", "leiste", en = "bar" },
    { "autoHideTop", "auto", en = "autohide" },
    { "hideInCombat", "kampf", en = "hideincombat" },
    { "reserveTop", "oben", en = "top" },
    { "viewport", "platz", en = "viewport" },
    { "locked", "sperren", en = "lock" },
    { "tipAlts", "tooltiptwinks", en = "tooltipalts" },
}

---------------------------------------------------------------------------
-- Helfer: die allgemeinen kommen aus ezCore (eine Umsetzung für alle Module)
---------------------------------------------------------------------------

local Core = ezCore
-- Print, Error, On, OnReady, OnSettingChanged, SettingChanged, SetSetting, AfterCombat, AddStatusLine …
-- Dazu ezCores Gerüst (Framework.lua): Datenbank beim ADDON_LOADED (Standardwerte mit Typprüfung), die Befehle
-- /ezpanel und /ep mit „optionen“, „status“, „hilfe“ und den Schaltern aus ns.TOGGLES; die eigenen Wörter
-- (Bausteine, titan, chars …) laufen über ns.SlashExtra weiter unten. Fehlt dem installierten ezCore einer
-- der genannten Dienste, meldet ezCore das einmal im Chat und ezPanel bleibt still (statt nil-Fehlern).
-- core: die ezCore-Fassung, die beim Start der Welle 5 in main stand. Einzelne Helfer stehen zusätzlich in needs –
-- frühe Stände einer Fassung hatten sie noch nicht (UnitHealthText/UnitPowerText für „Regeneration“, W-03;
-- BagSpaceOf für die Taschenplätze der Twinks, PANEL-08; seit Welle 7 die Dienste aus Welle 6: Sitzung, Ruf,
-- Reparieren, Export-Filter und Profil-Abschnitt – PANEL-02/03/04/09).
Core.NewModule(ADDON, ns, {
    -- 1.15.0: Bausteine aus dem Gesamtreview vom 18.11.2026, u. a. Core.XPBlocked, Core.Durability.ReportText, Core.SwitchCVar, Core.ItemIconText
    -- (Liste je Modul in docs/roadmap/uebergreifend.md, P7)
    core = "1.15.0",
    needs = { "SettingsRows.Refresh", "TrainerSpots.PositionKnown", "AfterCombat", "OpenPanel", "OpenChatWith", "ItemCount", "ForEachBagItem", "Lockouts.List",
        -- „In einer Gruppe?“ für die Bedingung „group“ und den Baustein „Beute“ (16.12.2026, Folgepunkt von P4-uebergreifend-01)
        "InGroup",
        -- Werte des eigenen Charakters an einer Stelle (Blocks/Stats.lua, 29.11.2026; ohne neue Nummer)
        "PlayerStats.Value", "PlayerStats.AttackPower", "PlayerStats.BySchool", "PlayerStats.Defense",
        -- Gesamtreview 18.11.2026, P19c (ohne neue Versionsnummer): Reparatur-Meldung (T16-12), Ersatzsymbol (T16-NM6)
        "Durability.ReportText", "ICON_FALLBACK",
        -- Abfrage der Koordinaten mit Fehlerschutz (15.12.2026, P4-uebergreifend-02): Takt mit Griff
        "Ticker",
        "Currencies.Known", "ItemLevelOf", "LastFaction", "UnitHealthText", "UnitPowerText", "scaffoldHelpers",
        "InInstance", "BagList", "ItemClass", "PlayerClass", "PlayerLevel", "SkillLines", "BagSpaceOf",
        "DateText", "SetCVar", "Session.Data", "Session.Reset", "Factions.Info", "Factions.Watched",
        "Factions.Known", "Factions.Remember", "Durability.RepairAll", "ColorCode", "Style.Color", "Style.AllText",
        "Menu.AllToggle",
        -- Welle 15: Bausteine „Sammeln“ und „Auktionen“ (SAM-26, AH-34; nachgetragen in Welle 23)
        "Gathering.SessionStats", "History.AuctionMail",
        -- Welle 17: Helfer und Texte, die ezCore ohne neue Versionsnummer bekam (tools/texte.lua, Regel 4)
        "More",
        -- Durchsicht 24.11.2026 (ohne neue Versionsnummer): Spezialtaschen erkennt ezCore, Gold „jetzt“ verlässlich
        "IsSpecialBag", "Characters.MoneyBaseline", "Junk.Limits",
        -- Welle 26 (ezCore-Paket kern/ezcore-reste-24, ohne neue Nummer): Geld-Spalte „money“ (Core.GoldDecimal)
        "GoldDecimal",
        -- Gesamtreview 18.11.2026 (P14): Baustein „Kampf“ schaltet im Kampf nicht um (ohne neue Versionsnummer)
        "SwitchCVar",
        -- 23.11.2026: nur freier Platz im Taschen-Block, eine Fassung mit ezBag (ohne neue Versionsnummer)
        "FreeSpaceText", "L.SPACE_FREE",
        -- Gesamtreview 18.11.2026 (P13 Teil D2): Addon-Fach, Hilfe, Zurücksetzen, Klick-Hinweise, Kampfsperre, Menüeintrag
        "compartmentMain", "slashMain", "SlashCmd", "SlashReset", "ClickText", "CombatNotice", "Menu.Settings",
        -- Gesamtreview 18.11.2026 (T9-6): Tooltip-Zeilen in Rollen
        "TipLine", "TipDoubleLine",
    -- Gesamtreview 18.11.2026 (P19a, kern/ssot-helfer; ohne neue Nummer): gemeinsame Helfer statt Kopien
    "ICON_FALLBACK", "QualityText", "XPBlocked",
    -- Einstellungs-Prüfung 19.11.2026 (ezCore ohne neue Versionsnummer): gemeinsamer Schaltersatz „Automatisch reparieren“
    "SharedOn", "SetShared", "Junk.RepairSettings", "Junk.AdoptPanelRepair", "Junk.RepairMixedOff", "Junk.RepairPathText",
    -- 20.11.2026 (ohne neue Versionsnummer): „Im Auktionshaus Wertvolles behalten“ als eine Stelle in ezCore
    "Junk.MerchantKeeps", "Junk.ShowKept",
    -- 21.11.2026: einmalige Umstellung auf den gemeinsamen Schalter „Andere Charaktere im Tooltip“ (ns.MigrateTipAlts)
    "MigrateOnce",
    -- Prüfung aller Module vom 05.12.2026 (ohne neue Versionsnummer, alle älter als 1.15.0): Wurfwaffen nach der
    -- Stapelgröße des Clients (P3-ezPanel-02); Händler, Kosten und Plunderwert aus ezCore (P3-ezPanel-05)
    "MaxStack", "Durability.MerchantOpen", "Durability.RepairCost", "Junk.Value",
    -- 15.12.2026 (ohne neue Versionsnummer): Satz zur Kampfsperre im Tooltip des Taschen-Knopfs (Blocks/Bags.lua)
    "CombatText",
    -- 15.12.2026 (ohne neue Versionsnummer): Beuteregel der Gruppe aus ezCore (Blocks/Loot.lua)
    "LootMethod", "LOOT_METHODS",
    -- Prüfung vom 15.12.2026 (ohne neue Versionsnummer): Felder der LDB-Anzeigen (Blocks.lua), Chat-Sperre
    -- (Blocks/Loot.lua), Gildenliste (Blocks/Social.lua), Munitionsart und Wurfwaffe (Blocks/Ammo.lua)
    "Peek", "ChatBlocked", "RequestGuildRoster", "AmmoType", "ItemWeaponKind" },
    db = "ezPanelDB",
    tables = { "blocks", "tour" },   -- blocks: je Baustein an/aus, Bereich, Reihenfolge, Optionen; tour: gesehene Erklärblasen
    onLoad = function(db)
        -- Alte Werte: Goldrand (Classic) und „blizzard“ (Tooltip, früherer Standard) → Titelstreifen.
        if db.settings.skin == "gold" or db.settings.skin == "blizzard" then
            db.settings.skin, db.settings.alpha = "title", 1   -- der Titelstreifen ist im Original deckend
        end
        db.settings.bottomBar, db.settings.autoHideBottom = nil, nil   -- untere Leiste entfällt
        ns.MigrateTipAlts(db)
        ns.MigrateInstanceLimit(db)
        ns.DropWarnThrown(db)
        -- Charakterdaten liegen seit ezCore in ezCoreDB.chars; db.chars bleibt als Sicherung liegen.
    end,
    slash = {
        key = "EZPANEL", commands = { "/ezpanel" },
        alias = "/ep",   -- nur, wenn kein anderes Addon es schon belegt (Prüfung in ezCore)
        extra = function(cmd, rest, input) return ns.SlashExtra(cmd, rest, input) end,
    },
})

-- ns.IsSecret, ns.Num, ns.Plain, ns.InCombat, ns.IsLoaded und ns.OtherFor(funktion) setzt das Gerüst (Core.NewModule,
-- scaffoldHelpers); die eigenen Verweise darauf sind in Welle 4 entfallen (UE-07).
ns.LoadAddOn = Core.LoadAddOn
ns.CVar = Core.CVar
ns.SetCVar = Core.SetCVar
ns.Round = Core.Round
ns.Number = Core.FormatNumber          -- 12345 → „12.345“
ns.Short = Core.ShortNumber            -- große Zahlen kurz: 1,2k / 3,4 Mio.
ns.Percent = Core.Percent
ns.Duration = Core.Duration
ns.Ago = Core.Ago
ns.ClassColor = Core.ClassColor
ns.ClassText = Core.ClassText
ns.Gradient = Core.Gradient

-- Kupfer als Text im gewählten Stil (Einstellung moneyStyle: coins, gold, text).
function ns.Money(copper, style, colorNegative)
    return Core.Money(copper, style or (ns.S and ns.S.moneyStyle) or "coins", colorNegative)
end

---------------------------------------------------------------------------
-- Optik: immer der eigene Stil von WoW Forever
---------------------------------------------------------------------------

--[[
    ezCore: WoW Forever hat die Retail-Oberfläche. ezPanel nutzt deshalb nur die
    Vorlagen und Atlanten des Clients selbst (NineSlice-Layouts, Atlanten,
    Blizzard-Templates) – nie ClassicUI-Optik oder alte Classic-Texturdateien.
    Fehlt etwas auf einem Client, gibt es einen schlichten Ersatz, keinen fremden Stil.
]]

ns.AtlasExists = Core.AtlasExists
ns.FirstAtlas = Core.FirstAtlas   -- erster vorhandener Atlas aus einer Liste

-- Hintergrund genau wie die Tooltips des Clients (NineSlice „TooltipDefaultLayout“).
function ns.CreateTooltipBackground(parent)
    local layout = NineSliceUtil and NineSliceUtil.GetLayout and NineSliceUtil.GetLayout("TooltipDefaultLayout")
    if layout then
        local ok, frame = pcall(CreateFrame, "Frame", nil, parent, "NineSlicePanelTemplate")
        if ok and frame then
            NineSliceUtil.ApplyLayout(frame, layout)
            frame.ezEdge = 6
            return frame
        end
    end
    local ok, frame = pcall(CreateFrame, "Frame", nil, parent, "TooltipBackdropTemplate")
    if ok and frame then
        frame.ezEdge = 5
        return frame
    end
    -- Letzter Ersatz: schlichte dunkle Fläche ohne Rand.
    frame = CreateFrame("Frame", nil, parent)
    frame.ezFill = frame:CreateTexture(nil, "BACKGROUND")
    frame.ezFill:SetAllPoints()
    frame.ezEdge = 0
    return frame
end

-- Titelstreifen der Client-Fenster (Optionen, Kombinierter Rucksack): oberer Rand
-- des NineSlice-Layouts „ButtonFrameTemplateNoPortrait“, Atlas „_UI-Frame-Metal-EdgeTop“.
-- Der Client wählt dafür je nach Spiel eine eigene Grafik. Wo darin der deckende
-- Streifen liegt, ist an den Texturen gemessen (Zeilen von oben, ohne Schatten):
--   WoW Forever, „c60“-Grafik (Datei 8069118, 190 Zeilen): 26–81, Goldkante oben und unten
--   Retail (Datei 2406987, 150 Zeilen): 36–76, Metallkante
-- Unbekannte Grafik: kein Titelstreifen, die Leiste nimmt dann die Tooltip-Optik.
local TITLE_ATLAS = "_UI-Frame-Metal-EdgeTop"
local TITLE_BANDS = {
    forever = { top = 26 / 190, bottom = 81 / 190, file = 8069118, height = 95 },
    retail = { top = 36 / 150, bottom = 76 / 150, file = 2406987, height = 75 },
}

local function TitleBand(info)
    if type(info) ~= "table" then return nil end
    for _, band in pairs(TITLE_BANDS) do
        if info.file == band.file then return band end
    end
    for _, band in pairs(TITLE_BANDS) do
        if info.height == band.height then return band end
    end
    return nil
end

function ns.CreateTitleBackground(parent)
    if not (C_Texture and C_Texture.GetAtlasInfo) then return nil end
    local ok, info = pcall(C_Texture.GetAtlasInfo, TITLE_ATLAS)
    local band = ok and TitleBand(info)
    if not band then return nil end
    local tex = parent:CreateTexture(nil, "BACKGROUND")
    tex:SetHorizTile(info.tilesHorizontally or false)   -- wie NineSliceUtil
    tex:SetAtlas(TITLE_ATLAS)
    tex.ezBand = band
    return tex
end

-- Legt den Titelstreifen so, dass sein deckender Teil genau „height“ hoch ist und
-- oben bündig mit dem Frame abschließt; der Schatten fällt darunter.
function ns.PlaceTitleBackground(tex, frame, height)
    local band = tex.ezBand
    local full = height / (band.bottom - band.top)
    local above = full * band.top
    tex:ClearAllPoints()
    tex:SetPoint("TOPLEFT", frame, "TOPLEFT", 0, above)
    tex:SetPoint("TOPRIGHT", frame, "TOPRIGHT", 0, above)
    tex:SetHeight(full)
end

-- Farben wie beim Tooltip des Clients, Deckkraft frei wählbar.
function ns.SetTooltipBackgroundAlpha(frame, alpha)
    local r, g, b = 0.09, 0.09, 0.19
    local c = TOOLTIP_DEFAULT_BACKGROUND_COLOR
    if c and c.GetRGB then r, g, b = c:GetRGB() end
    local br, bg, bb = 1, 1, 1
    local d = TOOLTIP_DEFAULT_COLOR
    if d and d.GetRGB then br, bg, bb = d:GetRGB() end
    local border = math.min(1, alpha + 0.3)
    if frame.ezFill then
        frame.ezFill:SetColorTexture(r, g, b, alpha)
    elseif frame.SetCenterColor then
        frame:SetCenterColor(r, g, b, alpha)
        if frame.SetBorderColor then frame:SetBorderColor(br, bg, bb, border) end
    elseif frame.SetBackdropColor then
        frame:SetBackdropColor(r, g, b, alpha)
        if frame.SetBackdropBorderColor then frame:SetBackdropBorderColor(br, bg, bb, border) end
    end
end

ns.GOLD, ns.WHITE, ns.GREY, ns.GREEN, ns.RED = Core.GOLD, Core.WHITE, Core.GREY, Core.GREEN, Core.RED
ns.YELLOW = Core.YELLOW

-- Blizzards Farbobjekt als Farbcode (Design-System 2.5, Welle 22): das erste vorhandene der genannten Objekte, sonst
-- fallback. Für Töne, die ezCore (noch) nicht als Kurzform führt – vorher standen sie als eigene Farbcodes in den
-- Bausteinen (ff8000/ff8040 bzw. 8080ff/4080ff).
local function BlizzardCode(fallback, ...)
    for i = 1, select("#", ...) do
        local obj = rawget(_G, (select(i, ...)))
        if type(obj) == "table" and type(obj.GetRGB) == "function" then
            local ok, r, g, b = pcall(obj.GetRGB, obj)
            if ok and type(r) == "number" and type(g) == "number" and type(b) == "number" then return Core.ColorCode(r, g, b) end
        end
    end
    return fallback
end
-- Orange (bald leer, zum Lehrer, Abklingzeit): Blizzards ORANGE_FONT_COLOR, sonst ezCores Gelb.
function ns.OrangeCode() return BlizzardCode(Core.YELLOW, "ORANGE_FONT_COLOR") end
-- Blau (Erholung, Mana): Blizzards LIGHTBLUE_FONT_COLOR bzw. BATTLENET_FONT_COLOR, sonst Weiß.
function ns.BlueCode() return BlizzardCode(Core.WHITE, "LIGHTBLUE_FONT_COLOR", "BATTLENET_FONT_COLOR") end
ns.Gold, ns.White, ns.Grey = Core.Gold, Core.White, Core.Grey
-- Tooltip-Zeilen in ezCores Rollen statt Farbzahlen (Gesamtreview 18.11.2026, T9-6; docs/design-system.md 2.5/2.7):
-- "normal" Gold (Überschrift, Bezeichnung), "highlight" Weiß (Wert), "hint" ezCores Grau (Quelle, Erklärung, Stand),
-- "good"/"bad" Grün/Rot (Gewinn/Verlust, alles gut, Fehler), "orange" (bald fällig, zum Lehrer).
ns.TipLine, ns.TipDoubleLine = Core.TipLine, Core.TipDoubleLine
ns.StripColors = Core.StripColors   -- Farbcodes entfernen (für „Werte nicht einfärben“)

---------------------------------------------------------------------------
-- Datenbank
---------------------------------------------------------------------------

-- ezPanelDB legt ezCores Gerüst an (Core.NewModule oben: db, tables, onLoad); es setzt ns.db und ns.S.
local FillDefaults = Core.FillDefaults
ns.FillDefaults = FillDefaults

---------------------------------------------------------------------------
-- Charakter
---------------------------------------------------------------------------

--[[
    Die Charakterdaten kommen aus ezCore (ezCoreDB.chars, Schlüssel „Voller Name-Realm“).
    Alle Bausteine greifen weiter über ns.me (aktueller Charakter), ns.Characters, ns.CharName und
    die Helfer unten darauf zu. Felder, die ezPanel-Bausteine schreiben:
      playedLevelAt                                                    XP
    (die Sitzung lag bis Welle 6 als me.session hier; jetzt Core.Session, siehe unten)
    Alles andere hält ezCore für alle Module aktuell: Name, Realm, Klasse, Fraktion, Stufe, Erfahrung,
    Ruhe-XP, Gebiet, Ruhestein, Spielzeit, Geld, letzter Login, Taschenplätze, Briefkasten (mailbox) und
    seit Welle 2 auch Gegenstandsstufe (ilvl, gear), Währungen (currencies), zuletzt geänderte Fraktion
    (lastFaction) und Sperren (lockouts) – ezPanel schreibt diese Felder nicht mehr, es liest sie über
    ezCore.ItemLevelOf, ezCore.Currencies, ezCore.LastFaction und ezCore.Lockouts.
]]

--[[
    Sitzung: Gold-, XP- und Rufgewinne seit dem Einloggen. Anders als bei Titan übersteht die Sitzung ein /reload.
    Seit Welle 7 (PANEL-03, W-13) ist das ezCores Sitzung (Core.Session, die EINE der ezCollection): Beginn,
    Startgold, Einnahmen und Ausgaben zählt ezCore; ezPanel liest sie (ns.SessionStart, Core.Session.Earned …).
    ns.session ist ezPanels Tabelle darin (Core.Session.Data("ezPanel")) für die eigenen Zähler der Bausteine:
    xp, kills (XP), rep, repStart (Ruf), prof (Berufe), cur (Währungen). Sie leert sich mit der Sitzung.
    Die frühere eigene Sitzung lag in ezCores Charakter-Datensatz (me.session); sie wird beim ersten Anmelden einmal
    übernommen (nur die eigenen Zähler) und dann gelöscht – nur, wenn sie nach der Regel von ezCore (Session.GAP)
    weitergelaufen wäre UND ezCores Sitzung selbst weiterläuft und nicht später begann. Sonst hingen XP und Ruf einer
    langen Spielzeit an einer kurzen Sitzung („XP pro Stunde“ viel zu hoch).
]]
local START_SLACK = 5   -- Sekunden: beide Sitzungen begannen beim selben Anmelden, nur nicht im selben Augenblick
local CORE_SESSION_FIELDS = { start = true, money = true, earned = true, spent = true }

-- ezPanels Tabelle der laufenden Sitzung neu holen (nach dem Anmelden und nach „Sitzung zurücksetzen“).
local function UseSession()
    ns.session = Core.Session.Data(ADDON) or ns.session or {}
    return ns.session
end

-- Einmalige Übernahme der alten Sitzung aus me.session (PANEL-03). → true, wenn etwas übernommen wurde.
function ns.MigrateSession(me, last)
    local old = type(me) == "table" and me.session
    if old == nil then return false end
    me.session = nil   -- gehört nicht in ezCores Datensatz; ab jetzt Core.Session
    local gap = ns.Num(Core.Session.GAP) or 60
    if type(old) ~= "table" or not ns.Num(last) or time() - last > gap then return false end
    -- ezCores Sitzung muss dieselbe sein: weitergelaufen (/reload) und nicht nach der alten begonnen
    if not Core.Session.IsContinued() then return false end
    local start, oldStart = ns.Num(Core.Session.Start()), ns.Num(old.start)
    if not start or (oldStart and oldStart < start - START_SLACK) then return false end
    local data = Core.Session.Data(ADDON)
    if type(data) ~= "table" then return false end
    local moved = false
    for key, value in pairs(old) do
        if not CORE_SESSION_FIELDS[key] and data[key] == nil then   -- was die laufende Sitzung schon hat, bleibt
            data[key] = value
            moved = true
        end
    end
    return moved
end

-- „Sitzung zurücksetzen“ (Menü von Gold und XP): eine neue Sitzung in ezCore – für alle Module.
-- Weiterleitung der bisherigen Funktion (Leitlinie 8); die Nachricht SESSION_RESET zieht ns.session nach.
function ns.NewSession()
    Core.Session.Reset()
    return UseSession()
end

-- Beginn der Sitzung (time()); ohne Sitzung jetzt.
function ns.SessionStart()
    return Core.Session.Start() or time()
end

ns.On("PLAYER_LOGIN", function()
    ns.charKey, ns.realm, ns.me = Core.charKey, Core.realm, Core.me
    local ok, err = pcall(ns.MigrateSession, ns.me, Core.previousLastSeen)   -- letzter Login vor diesem
    if not ok then ns.Error(err, "MigrateSession") end
    UseSession()
    ns.RunReady()
end)

-- Sitzung zurückgesetzt (auch aus einem anderen Modul): neue Tabelle, Bausteine neu zeichnen.
Core.Listen("SESSION_RESET", function()
    UseSession()
    if ns.ready and ns.UpdateAllBlocks then ns.UpdateAllBlocks() end
end, ADDON)

-- Charaktere sortiert: aktueller zuerst, dann nach Realm und Name.
function ns.Characters(filter)
    return Core.CharacterList(filter)
end

function ns.CharName(c, key)
    return Core.CharName(c, key)
end

-- Stand gemerkter Werte eines Twinks (Regel „Datenquellen“, PANEL-17): grauer Zusatz „ (Stand 12.11.)“ für die rechte
-- Seite einer Tooltip-Zeile. t = Zeit des Erfassens; ohne sie der letzte Login des Charakters (c.lastSeen, ezCore
-- setzt ihn auch beim Ausloggen). "" ohne brauchbare Zeit.
function ns.AltStand(c, t)
    t = ns.Num(t)
    if not t and type(c) == "table" then t = ns.Num(c.lastSeen) end
    if not t or t <= 0 then return "" end
    return " " .. ns.Grey(L.ALT_STAND:format(Core.DateText(t)))
end

-- Gegenstandsstufe des gespielten Charakters: angelegt (sonst gesamt), gesamt mit Taschen; nil, wenn unbekannt.
-- Eine Stelle für alle Module (ezCore.ItemLevel); die Stufe der Twinks über ezCore.ItemLevelOf(charKey).
ns.ItemLevel = Core.ItemLevel

-- Sekunden bis zum Tages- oder Wochenreset: fn = "GetSecondsUntilDailyReset" | "GetSecondsUntilWeeklyReset"
-- (C_DateAndTime); nil, wenn der Client die Funktion nicht hat oder der Wert gesperrt ist. Für Uhr und Werkzeuge.
function ns.ResetIn(fn)
    if not (C_DateAndTime and C_DateAndTime[fn]) then return nil end
    local ok, seconds = pcall(C_DateAndTime[fn])
    return ok and ns.Num(seconds) or nil
end

-- Höchststufe, gespielte Zeit jetzt, hochgerechnete Ruhe-XP: aus ezCore.
ns.MaxLevel = Core.MaxLevel
ns.PlayedNow = Core.PlayedNow
ns.EstimateRested = Core.EstimateRested

---------------------------------------------------------------------------
-- ezBag (optional)
---------------------------------------------------------------------------

--[[
    Was früher nur ezBag wusste (Bank zuletzt gesehen, Taschenplätze), steht jetzt für jeden
    Charakter in ezCore. ns.ezBag bleibt als Schnittstelle der Bausteine erhalten.
]]
ns.ezBag = {}

function ns.ezBag.Active()
    return Core.IsLoaded("ezBag")
end

-- Datensatz des aktuellen Charakters (oder eines Schlüssels) mit bankSeen, bagFree, bagTotal …
function ns.ezBag.Char(key)
    return Core.Char(key)
end

-- Freie/alle Taschenplätze eines Charakters und wann sie erfasst wurden: frei, gesamt, gesehen – nil, wenn unbekannt.
-- Eine Prüfung für alle Module (PANEL-08): ezCore.BagSpaceOf(charKey) behandelt „0 von 0“ und „mehr frei als
-- vorhanden“ selbst als unbekannt (auch alte Stände aus der Übernahme früherer ezPanel-Daten, Chars.Migrate).
-- key ist der Charakter-Schlüssel; c bleibt als erster Wert der früheren Form stehen und wird nicht mehr gelesen.
function ns.ezBag.Slots(c, key)
    if key == nil then return nil end
    local free, total, _, seen = Core.BagSpaceOf(key)
    if not free then return nil end
    return free, total, seen
end

function ns.ezBag.OpenSettings()
    return Core.OpenModuleSettings("ezBag")
end

---------------------------------------------------------------------------
-- Slash-Befehle
---------------------------------------------------------------------------

local function FindBlock(word)
    word = word:lower()
    for _, block in ipairs(ns.blockList or {}) do
        if block.id:lower() == word or (block.command and block.command == word) then return block end
    end
end

-- Die eigenen Befehlswörter von ezPanel. → true, wenn das Wort erledigt ist; sonst übernimmt ezCores Gerüst:
-- ohne Wort und „optionen“ die Einstellungen, „status“, „hilfe“, bei Unbekanntem die Hilfe.
function ns.SlashExtra(cmd, rest)
    if Core.StandardCommand(cmd) then return false end
    if Core.HandleToggle(ns, cmd) then return true end   -- Schalter vor Baustein-Namen, wie bisher

    if cmd == "zuruecksetzen" or cmd == "zurücksetzen" or cmd == "reset" then
        ns.ResetLayout()
        ns.Print(L.CMD_RESET)
    elseif cmd == "standard" or cmd == "defaults" then
        -- Einstellungen zurücksetzen: Rückfrage und Nachlauf wie der Knopf (Core.SlashReset über page:AskReset; vorher
        -- ohne Rückfrage). „zuruecksetzen“ bleibt die Anordnung der Leiste (oben), darum kein slash.reset (T18-20).
        Core.SlashReset(ns)
    elseif cmd == "titan" then
        ns.ImportTitan(true)
    elseif cmd == "bausteine" or cmd == "blocks" then
        ns.Print(L.CMD_BLOCKS)
        for _, block in ipairs(ns.blockList) do
            local state = ns.BlockEnabled(block.id) and L.ON or L.OFF
            -- deutsches Wort und Kennung (beide schalten; die Kennung ist das englische Wort, T10-1)
            local word = block.command and block.command ~= block.id and (block.command .. " | " .. block.id) or block.id
            ns.Print(("  %s – %s (%s)"):format(word, block.name, state))
        end
    elseif cmd == "chars" then
        Core.PrintChars(ns)
    elseif cmd == "vergessen" or cmd == "forget" then
        -- Die Charakterdaten liegen einmal in ezCore: vergessen gilt für alle Module.
        Core.ForgetCommand(ns, rest)
    else
        local block = FindBlock(cmd)
        if not block then return false end
        ns.SetBlockEnabled(block.id, not ns.BlockEnabled(block.id))
        ns.Print((ns.BlockEnabled(block.id) and L.CMD_ON or L.CMD_OFF):format(block.name))
    end
    return true
end

---------------------------------------------------------------------------
-- Status (/ep status und Einstellungen → Erweitert → „Status“)
---------------------------------------------------------------------------

ns.AddStatusLine(function()
    if not (ns.S and ns.ready) then return nil end
    local S = ns.S
    local lines = {}
    local bar = S.topBar and L.ON or L.OFF
    if S.topBar and S.autoHideTop then bar = bar .. " (" .. L.OPT_autoHideTop .. ")" end
    lines[#lines + 1] = L.STATUS_BAR:format(bar)
    local on, total = 0, 0
    for _, def in ipairs(ns.blockList or {}) do
        total = total + 1
        if def.cfg and def.cfg.enabled then on = on + 1 end
    end
    lines[#lines + 1] = L.STATUS_BLOCKS:format(on, total)
    if ns.TopSpaceCount then
        local reserve = ns.TopReserve and ns.TopReserve() or 0
        lines[#lines + 1] = L.STATUS_TOPSPACE:format(S.reserveTop and L.ON or L.OFF, ns.TopSpaceCount(), Core.Pixels(reserve))
    end
    if ns.Profiles and ns.Profiles.P then lines[#lines + 1] = L.STATUS_PROFILE:format(ns.Profiles.P.Label()) end
    return lines
end)

-- Charakter vergessen (auch aus einem anderen Modul): seinen Schlüssel aus cfg.hidden der Bausteine streichen
-- (Profiles.ForgetChar, Gesamtreview 18.11.2026, Nachsuche zu T4-2), dann Bausteine neu zeichnen.
Core.Listen("CHAR_FORGOTTEN", function(key)
    if ns.Profiles and ns.Profiles.ForgetChar then ns.Profiles.ForgetChar(key) end
    if ns.ready and ns.UpdateAllBlocks then ns.UpdateAllBlocks() end
end, ADDON)

-- Addon-Fach an der Minikarte: ezPanel hat kein eigenes Fenster (die Leiste steht immer da) – jeder Klick öffnet die
-- Einstellungen (sonst die Hilfe); Zeilen und Befehl (mit /ep, wenn frei) baut ezCore (Entscheidung 5, T18-3; EC-87:
-- alle drei Compartment-Zeilen in der TOC).
ezPanel_OnAddonCompartmentClick, ezPanel_OnAddonCompartmentEnter, ezPanel_OnAddonCompartmentLeave =
    Core.CompartmentHandlers({ ns = ns, title = ADDON, owner = ADDON })

-- „Andere Charaktere im Tooltip“: ein gemeinsamer Schalter (tipAlts) für die Bausteine in ALT_TIP_BLOCKS (Entscheidung
-- des Nutzers vom 21.11.2026). Vorher hatte jeder dieser Bausteine einen eigenen Wert cfg.alts.
ns.ALT_TIP_BLOCKS = { "bags", "currencies", "ilvl", "professions", "repair" }

function ns.TipAlts()
    return ns.S ~= nil and ns.S.tipAlts ~= false
end

-- Alter Stand aus den Bausteinen: an, wenn bei einem „an“ gespeichert ist; aus nur, wenn alle gespeicherten Werte „aus“
-- sind; nil, wenn keiner etwas gespeichert hat (dann gilt die Vorgabe). drop: die alten Werte dabei entfernen.
function ns.TipAltsFrom(blocks, drop)
    if type(blocks) ~= "table" then return nil end
    local seen, on = false, false
    for _, id in ipairs(ns.ALT_TIP_BLOCKS) do
        local cfg = blocks[id]
        if type(cfg) == "table" and cfg.alts ~= nil then
            seen = true
            if cfg.alts then on = true end
            if drop then cfg.alts = nil end
        end
    end
    if seen then return on end
    return nil
end

-- Einmalige Umstellung (Core.MigrateOnce, Merker db.migrated.tipAlts2111) der Arbeitsdaten und jedes gespeicherten
-- Profils (code-reviewer 21.11.2026: sonst brächte ein Profilwechsel die alten Werte zurück und ein „aus“ ginge verloren).
-- → true, wenn die Umstellung lief (nil, wenn schon geschehen).
function ns.MigrateTipAlts(db)
    if type(db) ~= "table" or type(db.settings) ~= "table" then return nil end
    if type(db.migrated) ~= "table" then db.migrated = {} end
    return Core.MigrateOnce(db.migrated, "tipAlts2111", function()
        local value = ns.TipAltsFrom(db.blocks, true)
        if value ~= nil then db.settings.tipAlts = value end
        for _, profile in pairs(type(db.profiles) == "table" and db.profiles or {}) do
            if type(profile) == "table" then
                local was = ns.TipAltsFrom(profile.blocks, true)
                if was ~= nil then
                    if type(profile.settings) ~= "table" then profile.settings = {} end
                    if profile.settings.tipAlts == nil then profile.settings.tipAlts = was end
                end
            end
        end
        return true
    end)
end

-- Instanzgrenze von WoW Forever: höchstens 5 Instanzen je Stunde (Blizzards Hotfix-Liste im Forum, Eintrag vom
-- 20.11.2026, https://us.forums.blizzard.com/en/wow/t/2403040 – vorher 10; gelesen am 22.11.2026 im Paket „Daten auf
-- Build 71037“, Leitlinie 12). Vorgabe und einzige Zahl im Menü des Bausteins „Charaktere“ (Blocks/Alts.lua).
ns.INSTANCE_LIMIT = 5

-- Die frühere Auswahl 10 (bis zum Hotfix vom 20.11.2026 die Grenze von Forever) wird zur heutigen Grenze; jeder andere
-- Wert bleibt. Ein Ort für die Umstellung gespeicherter Daten (unten) und den Profil-Import (Profiles.lua, Clean).
-- cfg: Optionen des Bausteins „Charaktere“ → true, wenn umgestellt.
function ns.FixInstanceLimit(cfg)
    if type(cfg) == "table" and cfg.instanceLimit == 10 then
        cfg.instanceLimit = ns.INSTANCE_LIMIT
        return true
    end
end

-- „Grenze für Wurfwaffen“ entfällt (P3-ezPanel-02; Entscheidung des Nutzers vom 14.12.2026, „Entfernen (Empfohlen)“):
-- den gespeicherten Wert warnThrown des Munitions-Bausteins einmal aus den Arbeitsdaten und jedem Profil räumen. Ein
-- eingefügter Profil-Text bringt ihn nicht zurück (ns.CleanBlockConfig nimmt nur Schlüssel aus den defaults).
-- → true beim ersten Lauf, sonst nil
function ns.DropWarnThrown(db)
    if type(db) ~= "table" then return nil end
    if type(db.migrated) ~= "table" then db.migrated = {} end
    return Core.MigrateOnce(db.migrated, "warnThrown1412", function()
        local function Drop(blocks)
            local cfg = type(blocks) == "table" and blocks.ammo or nil
            if type(cfg) == "table" then cfg.warnThrown = nil end
        end
        Drop(db.blocks)
        for _, profile in pairs(type(db.profiles) == "table" and db.profiles or {}) do
            if type(profile) == "table" then Drop(profile.blocks) end
        end
        return true
    end)
end

-- Einmalige Umstellung (Core.MigrateOnce, Merker db.migrated.instanceLimit2211) in den Arbeitsdaten und jedem
-- gespeicherten Profil: ns.FixInstanceLimit (10 → 5), dazu „Keine Angabe“ (0) → 5. ezPanel hat die alte Vorgabe 0
-- beim Laden für jeden angemeldeten Baustein gespeichert (ns.InitBlock, FillDefaults), auch wenn er nie benutzt
-- wurde; eine gewählte 0 lässt sich davon nicht unterscheiden (Entscheidung des Nutzers vom 22.11.2026: „Ja, 0 auch
-- zu 5 (Empfohlen)“). Wer danach „Keine Angabe“ wählt, behält es – die Umstellung läuft nur einmal.
-- → true, wenn die Umstellung lief (nil, wenn schon geschehen).
function ns.MigrateInstanceLimit(db)
    if type(db) ~= "table" then return nil end
    if type(db.migrated) ~= "table" then db.migrated = {} end
    return Core.MigrateOnce(db.migrated, "instanceLimit2211", function()
        local function Fix(blocks)
            local cfg = type(blocks) == "table" and blocks.alts or nil
            if type(cfg) == "table" and cfg.instanceLimit == 0 then cfg.instanceLimit = ns.INSTANCE_LIMIT
            else ns.FixInstanceLimit(cfg) end
        end
        Fix(db.blocks)
        for _, profile in pairs(type(db.profiles) == "table" and db.profiles or {}) do
            if type(profile) == "table" then Fix(profile.blocks) end
        end
        return true
    end)
end
