local _, ns = ...
local L = ns.L
local Core = ezCore

--[[
    Leveling-Route (Idee des Nutzers vom 16.11.2026, wörtlich „weitere idee, da es questie so nicht bietet: -->optimale
    route anhand von weg lvl und bester lvl/ep ratio --> hauptgedanke sollte immer ein roter faden sein, ein spielfluss,
    keine unnötigen wege und kein gefühl von zeitverust“, dazu „mit optionalen einplanen von verkaufsmöglichkeiten“ und
    „und ggf. kräutern und erzen“; Entwurf und Antworten des Nutzers vom 17.11.2026 in docs/roadmap/ezQuest.md,
    Abschnitt „Leveling-Route – Entwurf“). Aus den Quests im Log macht ezQuest eine Reihenfolge: Ziele bündeln,
    abgeben, ohne Doppelwege – bewertet nach Erfahrung je Zeit, nicht nach der kürzesten Strecke.

    Daten (Leitlinie 11, jede Angabe mit Quelle):
      Client      Quests im Log (C_QuestLog: GetInfo, GetQuestObjectives, IsComplete, GetQuestDifficultyLevel,
                  IsEliteQuest, IsQuestTrivial, GetTimeAllowed), EP je Quest (GetQuestLogRewardXP(questID) → totalXp,
                  baseXp; genommen wird totalXp – was du jetzt bekämst), Ort je Quest (C_QuestLog.GetQuestsOnMap der
                  eigenen Zone: bei fertigen Quests die Abgabe, sonst ein Punkt beim Gebiet der Ziele; fertige Quests
                  ohne Punkt dort auf der Karte der Quest laut GetQuestUiMapID – seit dem 15.12.2026), Blizzards blaue
                  Flächen der Ziele (eigener QuestPOIFrame, QuestBlobs.lua; seit dem 03.12.2026), Stufe und Erfahrung
                  (UnitLevel, UnitXP, UnitXPMax; EP jeder weiteren Stufe laut Spieltabelle xp der Client-Tabellen über
                  ezCore, Core.XPNeedFn – seit dem 15.12.2026), Farbgrenze „grau“ (UnitQuestTrivialLevelRange – Blizzards Forever-
                  Quelle, Blizzard_FrameXMLUtil/Mainline/DifficultyUtil.lua, GetRelativeDifficultyColor: grau, wenn
                  Spielerstufe − Queststufe größer ist als dieser Wert), Grundtempo zu Fuß (BASE_MOVEMENT_SPEED,
                  LR.BaseSpeed; Prüfung vom 05.12.2026, P3-ezQuest-10).
      Questie     nur zur Laufzeit über ezCore (Core.Sources.Questie.QuestPlaces, Leitlinie 10): Orte je Teilziel und
                  der Abgabe, Folgequest. Nichts davon wird gespeichert; die Route lebt nur im Arbeitsspeicher und ist
                  nach /reload weg (Entscheidung 12 des Nutzers: der Klick auf „Route berechnen“ ist der Wunsch nach den
                  Orten laut Questie – abgefragt wird nach diesem Klick, solange die Route besteht: beim Rechnen, beim
                  Einfügen einer neuen Quest und beim Neurechnen nach einem Abbruch oder einer geänderten Einstellung).
                  Seit dem Wunsch des Nutzers vom 18.11.2026 (wörtlich „sollte es nicht grundsätzlich erstmal nach dem
                  einschalten die route berechnen?“) gilt für das Rechnen auch der Schalter „Route automatisch
                  berechnen“ (routeAuto, ab Werk an) als dieser Wunsch – Nachschlage-Wissen (Leitlinie 11). Was
                  Blizzards Zustände umstellt, bleibt bei Klick bzw. Haken (unten „Ohne Klick an Blizzards Zuständen“).
                  Gespeichert wird nur, welche Quests die Route selbst in Blizzards Verfolgung aufgenommen hat
                  (ezQuestDB.routeWatched[charKey], nur IDs), damit sie nach /reload wieder herauskommen.
      bei dir     besuchte Händler (Core.Npcs), eigene Sammel-Stellen (Core.Gathering.Nodes, cnt ≥ 2).
    Rechnung: Stationen je offenem Teilziel und je Abgabe (erst nach allen Zielen der Quest – Vorrang). Seit der
    Entscheidung des Nutzers vom 22.11.2026 („Gebiet mit Rundgang (Empfohlen)“) ist ein Teilziel ein Gebiet aus den
    Nestern seiner Fundorte laut Questie mit einem Rundgang durch so viele Nester, wie die Restzahl braucht; Blizzards
    blaue Flächen bzw. sein Questpunkt wählen nur das Gebiet (RouteAreas.lua, dort Begriffe, Wahl und Navigation). Weg in Weltkoordinaten
    (Core.Route.WorldDistance, Yards) vom Ausgang des vorigen Schritts (LR.LegDist), Zeit = Weg / LR.SPEED + Rundgang
    + Arbeit am Ziel; Bewertung = Summe des Gewinns mal Ankunftszeit je Halt plus eine große Strafe je Quest, die bis zu
    ihrer Abgabe grau würde (Stufe entlang des Wegs hochgerechnet). Gewinn seit der Entscheidung des Nutzers vom
    05.12.2026 („Quests je Weg > kürzeste Strecke“; RouteWay.lua, dort Formel und Begründung): je abgegebene Quest 1, je
    offenes Teilziel LR.OBJ_GAIN; Anfang durch Einfügen (LR.Insertion), danach mitgenommen, was am Weg liegt (LR.Pickup).
    Wählbar bleibt die Bewertung davor (Einstellung routeOrder = "xp"): Summe der EP mal Ankunftszeit der Abgaben (viel EP
    früh), Anfang über den nächsten Nachbarn. Die EP bzw. der Gewinn jeder
    Abgabe zählen mit dem Stufenabstand gewichtet (Spieltest vom 20.11.2026; LR.Weight): orange und rot laut Client bei
    der Stufe an dieser Stelle drängen weniger nach vorn, ebenso jetzt schon graue und – ohne Gruppe – Elite-, Gruppen-
    und Dungeonquests. Reihenfolge über ezCores Rechner (Core.Route.Nearest, TwoOpt, Relocate mit Vorrang und Bewertung
    – Entscheidung 11); der Anfang nach dem kürzesten Weg ist nur der Ausgang. Danach „wird grau“ und – nur bei
    „Erfahrung je Zeit“ (P3-ezQuest-08, 14.12.2026) – „lohnt nicht“ mit
    Grund aus der Route, zurückgestellte Quests als Block nach hinten (LR.PushBack, bei Gleichstand später), eine
    schwere Quest allein nicht als ersten Schritt (LR.HoldBack), Händlerhalt und Sammel-
    Abstecher eingefügt. Der Tooltip jedes Schritts sagt, warum er dort steht (LR.WhyHere).
    Seit dem Spieltest vom 06.12.2026 (Nutzer, wörtlich „ezquest route ist total kaputt... sie geht über zonen hinweg,
    hin und her“, Händler „fest eingeplant … anstatt optional“, „erst abgeben und dann machen ist unsinnig“) gelten drei
    Regeln für jede Route, auch nach dem Einfügen und Weiterrücken: Zone zuerst (LR.ZoneLast, LR.ZoneOk: alle Schritte
    deiner Zone vor jedem anderswo, die Zonen danach nach Weg, keine Zone zweimal; Händler- und Sammel-Halte nur in der
    Zone ihrer Nachbarn, LR.ZoneFits), Abgabe nach den Zielen (Vorrang in der Rechnung, abgesichert durch
    LR.KeepPrecedence; wieder offene Ziele plant LR.Replan neu ein) und Händler nur optional (LR.AddVendor: nur bei
    Bedarf und fast am Weg; Markierung und Pfeil führen zum nächsten festen Schritt, LR.Next; vorbei heißt weg,
    LR.DropPassed). Der Prüfschritt „route“ nennt Zone und Vorrang je Halt (RouteWay.lua, LR.CheckRoute).
    Weiterrücken (Entscheidung 8): erfülltes Teilziel bzw. Abgabe nimmt den Schritt weg, ohne neu zu rechnen; eine neue
    Quest wird eingefügt (Core.Route.Insert); neu gerechnet wird auf Klick und nach dem Abbrechen einer Quest. Seit dem
    Wunsch des Nutzers vom 05.12.2026 (wörtlich „Quest annehmen / abgeben muss ezQuest Route (nach x Sekunden)
    aktualisieren“) rechnet die Route mit routeAuto danach auch neu: LR.REFRESH_DELAY Sekunden nach dem Annehmen, dem
    Abgeben, einem erfüllten Teilziel (QUEST_LOG_UPDATE, gedrosselt) und dem Abbruch einer Quest außerhalb der Route
    (LR.Refresh) – das Weiterrücken bzw. Einfügen gilt sofort, die Neurechnung danach von deinem Ort aus. Die Wartezeit,
    weil Blizzards Questpunkte und Flächen einer neuen Quest verzögert kommen.
    Automatisch (Wunsch des Nutzers vom 18.11.2026, Schalter routeAuto, ab Werk an; LR.AutoSchedule): ohne Route einmal
    kurz nach dem Einloggen (LR.AUTO_DELAY) und, solange keine Route besteht, wieder, sobald sich das Questlog ändert
    (angenommen; das Log stand beim Einloggen noch nicht bzw. dein Ort war unbekannt) – gebündelt (LR.AUTO_BUNDLE) und
    höchstens alle LR.AUTO_GAP Sekunden. Besteht eine Route, gilt weiter Antwort 8 (Weiterrücken und Einfügen ohne neu
    zu rechnen; Alternative c „bei jeder Änderung neu rechnen“ hatte der Nutzer nicht gewählt) – außer nach einem
    Zonenwechsel: dann rechnet auch eine bestehende Route neu (Entscheidung des Nutzers vom 18.11.2026, „ja“ auf „Soll
    eine schon berechnete Route beim Zonenwechsel neu rechnen?“; LR.OnNewPlace, nur mit routeAuto). Nie im Kampf (danach;
    eine Rechnung ohne Klick in Scheiben hält im Kampf an), ohne Chat-Ausgabe; im Menü steht dezent „Automatisch
    berechnet …“. Eine Route, die du verwirfst, kommt bis zum nächsten Klick auf „Route berechnen“ (bzw. /reload) nicht
    von selbst wieder. Markierung, Pfeil und Verfolgung setzt auch die automatische Rechnung nie von selbst.
    Anzeige (Entscheidung 3, Leitlinien 1 und 3): Blizzards Zahnrad-Menü am Questlog (QuestId.BuildMenu) und ezMaps
    Kartenknopf (Abschnitt „Reise“); Blizzards Kartenmarkierung über ezMap mit Besitzer (Arrive lässt sie stehen,
    nichts in „Zuletzt“), die Linie über ezMaps ShowPath. Kein eigenes Fenster. Questies Tracker hat keine
    dokumentierte Schnittstelle für fremde Einträge; darum kann die Route die Quest des nächsten Schritts in Blizzards
    Verfolgung aufnehmen (Entscheidung 3: „sonst in Blizzards Verfolgung“, Haken routeWatch) und nur ihre eigenen
    Aufnahmen wieder herausnehmen – über Blizzards API wie Tracker.lua, nur außerhalb des Kampfes.
    Ohne Klick an Blizzards Zuständen (Grundsatz des Nutzers vom 17.11.2026, wörtlich „user muss auf sowas hingewiesen
    werden, er kann es nutzen muss es aber einschalten“; Funde 1 und 2 des code-reviewers vor dem Merge): Der Klick auf
    „Nächstes Ziel markieren“ (bzw. einen Schritt, /ezq route weiter) setzt die Markierung, den Pfeil nur mit ezMaps
    Schalter „Zielverfolgung einschalten“ (wayTrack, ab Werk aus seit Welle 29; sonst sagt die Route einmal je Sitzung,
    wie er kommt); danach rückt die Markierung von selbst weiter (Antwort 8), der Pfeil folgt ihr nur mit wayTrack.
    Seit der Einstellungs-Prüfung vom 19.11.2026 (Nr. 94, Zustimmung des Nutzers „Ja, alle umsetzen“) gibt es dafür
    keinen eigenen Haken mehr („Pfeil beim Weiterrücken mitnehmen“, routeArrow – er wirkte allein nicht): ezMaps
    „Zielverfolgung einschalten“ gilt, ab Werk aus. Die Verfolgung (routeWatch) gibt es nur mit Haken, ab Werk aus und
    im Menü der Route sichtbar.
    Schätzwerte (Vermutungen, im Tooltip „geschätzt“): LR.WORK, LR.TURNIN, LR.VENDOR_TIME, LR.TRAINER_TIME, LR.GATHER_TIME,
    LR.WORTH, LR.DUNGEON_TIME und ohne Antwort des Clients die Grenze „grau“ (ezCores Core.QuestDifficulty mit seinem
    Rückfall Core.QUEST_TRIVIAL_FALLBACK). Die Laufzeit bleibt geschätzt, obwohl das Grundtempo LR.SPEED laut Client gilt:
    Luftlinie statt Weg, ohne Reittier und Tempo-Boni. Die Hochrechnung der Stufe ist seit der Prüfung vom 05.12.2026
    (P3-ezQuest-01, gebaut am 15.12.2026) keine Schätzung mehr: die jetzige Stufe mit UnitXPMax, jede weitere mit den EP
    laut Client-Tabellen (Spieltabelle xp, Core.XPAdvance), bis zur Stufengrenze (Core.XPLevelCap) – geschätzt nur noch,
    wo die Tabelle für eine Stufe keinen Wert hat oder für die jetzige Stufe von UnitXPMax abweicht. Vorher rechnete jede weitere Stufe mit den EP der jetzigen, ohne Grenze.
]]

local LR = {}
ns.LevelRoute = LR

LR.OWNER = "ezQuest.route"
LR.PATH_FAMILY = "gold"  -- Farbfamilie der Linie in ezMap (Gold bis Orange; die Sammel-Route ist blau, Spieltest 19.11.2026)
-- Grundtempo zu Fuß in Yards je Sekunde (100 % Bewegungstempo) laut Blizzards Forever-Quelle: Blizzard_UIPanels_Game/
-- Camelot/PaperDollFrame.lua (Build 1.60.1.71309, für Forever geladen laut Blizzard_UIPanels_Game.toc),
-- BASE_MOVEMENT_SPEED = 7 – damit rechnet Blizzards Charakterfenster GetUnitSpeed in Prozent um. Gelesen wird Blizzards
-- Wert (nur lesen, taint-sicher); fehlt er oder ist er gesperrt, dieselbe Zahl aus der Quelle (Prüfung vom 05.12.2026,
-- P3-ezQuest-10; vorher als Vermutung nach dem Classic-Wiki geführt). GetUnitSpeed selbst ist sperrbar und wird nicht
-- gelesen (Leitlinie 6); Reittier und Tempo-Boni bleiben unter „Offen“ (selbst gemessen).
LR.BASE_SPEED_SOURCE = 7
function LR.BaseSpeed()
    local value = rawget(_G, "BASE_MOVEMENT_SPEED")
    if Core.IsSecret(value) then return LR.BASE_SPEED_SOURCE end
    value = Core.Num(value)
    return value and value > 0 and value or LR.BASE_SPEED_SOURCE
end
LR.SPEED = LR.BaseSpeed()
LR.WORK = 20            -- Sekunden je Einheit eines Ziels (Gegner, Gegenstand, Objekt; Vermutung)
LR.PLACES = 120         -- Fundorte je Teilziel laut Questie (ezCores Vorgabe 60 schnitte bei Beute vieler Gegner Gebiete ab)
LR.WORK_MAX = 15        -- höchstens so viele Einheiten je Teilziel gezählt
LR.TURNIN = 10          -- Sekunden je Abgabe (Vermutung)
LR.VENDOR_TIME = 30     -- Sekunden je Händlerhalt (Vermutung)
LR.TRAINER_TIME = 30    -- Sekunden je Halt beim Klassenlehrer (Vermutung)
LR.GATHER_TIME = 5      -- Sekunden je Ernte (Vermutung)
-- Sekunden je Halt „Dungeon X“: ein Durchgang mit Gruppe, ohne Gruppensuche und Anreise (Vermutung, 45 Minuten; Prüfung
-- vom 05.12.2026, P3-ezQuest-02 – die Schätzdauer ist eine Frage an den Nutzer)
LR.DUNGEON_TIME = 2700
LR.MERGE = 60          -- Yards: Fundorte eines Teilziels, die so nah liegen, sind eine Gegend
LR.MAX_STATIONS = 80    -- höchstens so viele Stationen je Rechnung (der Rest steht mit Grund in der Liste)
LR.WORTH = 0.25         -- „lohnt nicht“ unter einem Viertel des mittleren EP-Ertrags je Zeit (Vermutung)
LR.HARD_LEVELS = 3      -- „schwer“: mehr als so viele Stufen über dir
LR.REPAIR_LOW = 0.25    -- Haltbarkeit am schlechtesten Platz, ab der ein Reparierer eingeplant wird (Antwort 4)
LR.SHOWN = 5            -- so viele Schritte stehen direkt im Menü
LR.GATHER_MIN_CNT = 2   -- Sammel-Stellen nur, wo du mindestens so oft geerntet hast
LR.GATHER_MAX = 10      -- höchstens so viele Sammel-Abstecher je Route
LR.REACH = 25           -- Yards: so nah an einer Sammel-Stelle gilt eine Ernte als dieser Schritt
LR.SAME_NPC = 15        -- Yards: Abgaben so nah beieinander beim selben Namen sind ein Schritt
LR.SAME_SPOT = 3        -- Yards: Abgaben ohne Namen (Ort laut Spiel) so nah beieinander sind ein Schritt
LR.SAME_PLACE = 0.0005  -- Kartenanteil: derselbe Ort eines Schritts in alter und neuer Route (wie ezMaps Way.lua)
LR.NAME_NEAR = 60       -- Yards: so nah an der Abgabe laut Spiel gilt die Abgabe laut Questie als derselbe NPC
LR.SYNC_MAX = 12        -- bis zu so vielen Stationen (höchstens: je Quest die Abgabe und jedes offene Teilziel) sofort
                        -- gerechnet, sonst in Scheiben – WoWs Lua 5.1 ohne JIT; Fund 4 des code-reviewers vor dem Merge
LR.SLICE = 20000        -- Rechenschritte je Bild beim Rechnen in Scheiben
LR.ROUNDS = 6           -- Durchgänge 2-opt bzw. Verschieben mit Bewertung
LR.AREA = 50            -- Yards: so nah beieinander gilt als dieselbe Gegend (kein Hin und Her, LR.Smooth)
LR.FLOW_GAIN = 5        -- Sekunden: so viel kürzer muss die Route ohne das Hin und Her mindestens werden (Vermutung)
LR.SMOOTH_ROUNDS = 20   -- höchstens so viele Verschiebungen gegen das Hin und Her je Rechnung
LR.NEXT_BONUS = 1.5     -- Gewicht der Abgabe einer Quest mit Folgequest (die Kette läuft dort gleich weiter)
LR.TIMED_BONUS = 3      -- Gewicht einer Quest mit Zeitlimit (kommt nach vorn)
LR.GREY_PENALTY = 1e12  -- Strafe je Quest, die bis zu ihrer Abgabe grau würde
-- Strafe je Quest mit Zeitlimit, deren Abgabe laut Schätzung erst nach Ablauf ankäme (P3-ezQuest-05): kleiner als „grau“,
-- größer als jede Bewertung aus Gewinn mal Ankunft – die Rechnung legt die Abgabe so vor den Ablauf, wenn es geht
LR.LATE_PENALTY = 1e11
-- Stufenabstand (Spieltest vom 20.11.2026, wörtlich „optimiert wäre es an lvl stufe bzw lvl differenz von questlevel zu
-- meinem lvl und zeit ersparnis“): Gewicht der Abgabe je Farbe der Quest laut Client (Core.QuestDifficulty) bei der
-- Stufe, die du an dieser Stelle der Route voraussichtlich hast. Kleiner heißt: drängt weniger nach vorn (Vermutungen).
LR.LEVEL_WEIGHT = { impossible = 0.1, verydifficult = 0.3, difficult = 1, standard = 1, trivial = 0.3 }
LR.ALONE_WEIGHT = 0.3   -- Elite-, Gruppen- und Dungeonquests ohne Gruppe (Vermutung)
LR.REMOVED_WAIT = 0.5   -- Sekunden: so lange wartet „Quest abgebrochen?“ auf ein QUEST_TURNED_IN derselben Quest
LR.AUTO_DELAY = 3       -- Sekunden nach dem Einloggen bis zur ersten Rechnung ohne Klick (Questlog und Ort stehen dann)
LR.AUTO_BUNDLE = 1      -- Sekunden: Änderungen im Questlog so lange sammeln, dann einmal rechnen
LR.AUTO_GAP = 2.5       -- Sekunden: höchstens eine Rechnung ohne Klick je so viel Zeit
LR.AUTO_EMPTY_RETRY = 30    -- Sekunden: eine leere Route ohne Klick einmal je Sitzung so viel später neu (Orte bereit)
-- Sekunden nach Annehmen, Abgeben bzw. einem erfüllten Teilziel bis zur Neurechnung (Wunsch vom 05.12.2026, „nach x
-- Sekunden“; Blizzards Questpunkte und Flächen einer neuen Quest kommen verzögert – Vermutung)
LR.REFRESH_DELAY = 3

LR.ICONS = {
    route = { file = "Interface\\Icons\\Ability_Tracking" },
    obj = { atlas = "Waypoint-MapPin-Untracked", file = "Interface\\Icons\\INV_Misc_Map_01" },
    turnin = { file = "Interface\\GossipFrame\\ActiveQuestIcon" },
    vendor = { file = { "Interface\\Minimap\\Tracking\\Repair", "Interface\\Icons\\INV_Misc_Coin_01" } },
    -- Lehrer am Weg (P4-ezQuest-02): Blizzards Symbol „Klassenlehrer“ der Minikarten-Verfolgung wie ezMaps Lehrer-Pfeile
    trainer = { file = { "Interface\\Minimap\\Tracking\\Class", "Interface\\Icons\\INV_Misc_Book_09" } },
    -- Flug-Halt (RouteFlight.lua): Blizzards Symbol „Flugmeister“ der Minikarten-Verfolgung
    flight = { file = { "Interface\\Minimap\\Tracking\\FlightMaster", "Interface\\Icons\\Ability_Mount_Gryphon_01" } },
    mark = { atlas = "Waypoint-MapPin-Tracked", file = "Interface\\Icons\\INV_Misc_Map_01" },
    skip = { file = "Interface\\Buttons\\UI-SpellbookIcon-NextPage-Up" },
    clear = { file = "Interface\\Buttons\\UI-GroupLoot-Pass-Up" },
    info = { file = "Interface\\Common\\help-i" },
}
-- Symbol eines Sammel-Abstechers auf der Weltkarte, wenn ezCore das Symbol des Berufs nicht nennt (Leitlinie 1:
-- Blizzards Symbole der Berufe)
LR.GATHER_FILE = { herb = "Interface\\Icons\\Trade_Herbalism", ore = "Interface\\Icons\\Trade_Mining" }

local Num, Plain, Bool, Call = Core.Num, Core.Plain, Core.Bool, Core.Call
local Menu = Core.Menu

local state        -- die berechnete Route (nur im Arbeitsspeicher)
local job          -- laufende Rechnung in Scheiben
local turnedIn = {}  -- [questID] = true nach QUEST_TURNED_IN (QUEST_REMOVED danach rechnet nicht neu)
local merchantOpen = false  -- Händlerfenster offen (MERCHANT_SHOW bis MERCHANT_CLOSED): kein neuer Händlerhalt
local watchedScratch = {}   -- Rückfall ohne ezQuestDB bzw. Charakter-Schlüssel (nur Arbeitsspeicher)
local autoPending = false   -- eine Rechnung ohne Klick ist vorgemerkt (C_Timer läuft)
local autoKind              -- ihre Art (replace bei LR.AutoSchedule); "quest" (LR.Refresh) geht vor
local autoDue               -- GetTime, vor der sie nicht läuft (ein späteres LR.Refresh schiebt sie hinaus; nil: sofort)
local autoLast              -- GetTime der letzten Rechnung ohne Klick (Abstand LR.AUTO_GAP)
local autoRetry = false     -- die letzte Rechnung ohne Klick ging nicht (Questlog leer bzw. nicht bereit, Ort unbekannt)
local emptyRetried = false  -- die leere Route ohne Klick wurde in dieser Sitzung schon einmal zeitversetzt neu versucht

-- Abgegeben bzw. abgebrochen, während in Scheiben gerechnet wird: nach der Rechnung heraus (Fund 7). War die Quest erst
-- während der Rechnung angenommen, wird sie danach auch nicht mehr eingefügt – sonst bliebe ein Abgabe-Schritt für eine
-- Quest stehen, die es nicht mehr gibt (Fund der Gegenprüfung vom 17.11.2026). Eine danach wieder angenommene
-- (wiederholbare) Quest kommt über QUEST_ACCEPTED erneut in job.add.
local function JobDrop(questID)
    if not job then return end
    job.drop[#job.drop + 1] = questID
    for i = #job.add, 1, -1 do
        if job.add[i] == questID then table.remove(job.add, i) end
    end
end

-- Von der Route in Blizzards Verfolgung aufgenommene Quests dieses Charakters: [questID] = true, gespeichert in
-- ezQuestDB.routeWatched[charKey] (nur IDs). Vorher nur im Arbeitsspeicher – nach /reload blieben die Aufnahmen für
-- immer in Blizzards Verfolgung (Fund 3 des code-reviewers vor dem Merge). create = false: nil, solange es keine gibt.
local function Watching(create)
    local db, key = ns.db, ns.charKey or Core.charKey
    if type(db) ~= "table" or not key then return watchedScratch end
    if type(db.routeWatched) ~= "table" then db.routeWatched = {} end
    local mine = db.routeWatched[key]
    if type(mine) ~= "table" then
        if not create then return nil end
        mine = {}
        db.routeWatched[key] = mine
    end
    return mine
end

-- leere Liste eines Charakters wieder entfernen (nichts Leeres in ezQuestDB)
local function WatchingTidy()
    local db, key = ns.db, ns.charKey or Core.charKey
    local all = type(db) == "table" and key and db.routeWatched
    if type(all) == "table" and type(all[key]) == "table" and next(all[key]) == nil then all[key] = nil end
end

function LR.State() return state end
function LR.Running() return job ~= nil end

local function R() return Core.Route end

---------------------------------------------------------------------------
-- Lesen: Questlog laut Client
---------------------------------------------------------------------------

local function Log() return type(C_QuestLog) == "table" and C_QuestLog or nil end

-- Teilziele einer Quest laut Client → { { index, text, type, done, have, need } … }
function LR.Objectives(questID)
    local log = Log()
    local list = log and Call(log.GetQuestObjectives, questID)
    local out = {}
    if Core.IsSecret(list) or type(list) ~= "table" then return out end
    for k, o in ipairs(list) do
        if type(o) == "table" and not Core.IsSecret(o) then
            out[#out + 1] = { index = k, text = Plain(o.text), type = Plain(o.type), done = Bool(o.finished, false) == true,
                have = Num(o.numFulfilled), need = Num(o.numRequired) }
        end
    end
    return out
end

--[[
    Zeitlimit einer Quest laut Client (Prüfung vom 05.12.2026, P3-ezQuest-05; vorher las die Route nur „hat ein
    Zeitlimit“): C_QuestLog.GetTimeAllowed(questID) → totalTime, elapsedTime (Blizzards Forever-Quelle,
    QuestLogDocumentation.lua; Blizzards Verfolgung zeigt damit die Zeitleiste, Blizzard_QuestObjectiveTracker.lua),
    C_QuestLog.IsFailed(questID) → gescheitert. → timed, Restzeit in Sekunden (nil: unbekannt – ein Wert gesperrt oder
    fehlt, Leitlinie 6), Ablauf als GetTime()-Zeitpunkt (die Restzeit wird erst beim Zeigen daraus gerechnet, wie bei
    Blizzard – die Route rechnet nicht im Takt der Uhr neu), gescheitert?
]]
function LR.QuestTimer(questID)
    local log = Log()
    local total, elapsed = Call(log and log.GetTimeAllowed, questID)
    total, elapsed = Num(total), Num(elapsed)
    local timed = (total or 0) > 0
    local left, deadline
    if timed and elapsed then
        left = total - elapsed
        local now = Num(Call(rawget(_G, "GetTime")))
        deadline = now and now + left or nil
    end
    local failed = Bool(Call(log and log.IsFailed, questID), false) == true
    return timed, left, deadline, failed
end

-- Abgelaufen oder gescheitert laut Client? (eine solche Quest plant die Route nicht ein: Grund „expired“)
function LR.Expired(q)
    if type(q) ~= "table" then return false end
    if q.failed then return true end
    if q.timeLeft and q.timeLeft <= 0 then return true end
    local now = q.deadline and Num(Call(rawget(_G, "GetTime")))
    return now ~= nil and now >= q.deadline
end

-- Eine Quest des Logs → { id, title, level, complete, elite, trivial, dungeon, dungeonEntry, timed, timeLeft, deadline, failed, xp,
-- xpSrc, objectives, order }
function LR.ReadQuest(questID, info, order)
    local log = Log()
    local q = { id = questID, order = order or 0 }
    q.title = Plain(type(info) == "table" and info.title) or Core.QuestTitle(questID) or ("#" .. questID)
    q.level = Num(Call(log.GetQuestDifficultyLevel, questID)) or Num(type(info) == "table" and info.difficultyLevel)
        or Num(type(info) == "table" and info.level)
    if q.level and q.level <= 0 then q.level = nil end
    q.elite = Bool(Call(log.IsEliteQuest, questID), false) == true
    -- Gruppenquest laut Client (C_QuestLog.GetSuggestedGroupSize, sonst suggestedGroup aus GetInfo; Spieltest 20.11.2026)
    q.groupSize = Num(Call(log.GetSuggestedGroupSize, questID)) or Num(type(info) == "table" and info.suggestedGroup)
    q.group = (q.groupSize or 0) > 1
    q.trivial = Bool(Call(log.IsQuestTrivial, questID), false) == true
    -- Dungeon laut ezCores Dungeon-Tabelle (DungeonQuests.For); der Eintrag selbst für den Halt „Dungeon X“ (P3-ezQuest-02)
    q.dungeonEntry = ns.DungeonQuests ~= nil and ns.DungeonQuests.For(questID) or nil
    q.dungeon = q.dungeonEntry ~= nil
    q.timed, q.timeLeft, q.deadline, q.failed = LR.QuestTimer(questID)
    q.objectives = LR.Objectives(questID)
    -- fertig und EP über ezCores gemeinsame Helfer (Feature I1 vom 18.11.2026: dieselbe Rechnung für die Vorschau auf
    -- der Erfahrungsleiste, XPPreview.lua; vorher stand beides nur hier)
    q.complete = Core.QuestReady(questID)
    q.xp, q.xpSrc = Core.QuestXP(questID)
    return q
end

-- Alle Quests des Logs (ohne Überschriften und verborgene) → Liste oder nil, "noQuestLog"
-- (derselbe Filter wie die Vorschau auf der Erfahrungsleiste: Core.QuestLogEntries, Gegenprüfung I1 vom 18.11.2026)
function LR.ReadLog()
    local entries = Core.QuestLogEntries()
    if not entries then return nil, "noQuestLog" end
    local quests = {}
    for _, entry in ipairs(entries) do quests[#quests + 1] = LR.ReadQuest(entry.id, entry.info, #quests + 1) end
    return quests
end

---------------------------------------------------------------------------
-- Orte: Client » Questie (eigene Daten für Quest-Orte: noch offen, docs/roadmap/ezQuest.md)
---------------------------------------------------------------------------

local function World(p)
    local Route = R()
    return Route and Route.World(p) or false
end

local function ZoneOf(map)
    local zone = Core.Map.Parent(map, "Zone")
    return zone or map
end

-- Zone eines Schritts bzw. einer Station: beim Anlegen gesetzt (s.zone), sonst aus seiner Karte → uiMapID oder nil
-- (Spieltest vom 06.12.2026, „Zone zuerst“: LR.ZoneOk, LR.ZoneLast, Händler- und Sammel-Halte)
function LR.StepZone(s)
    if type(s) ~= "table" then return nil end
    if s.zone then return s.zone end
    local map = Num(s.map)
    return map and ZoneOf(map) or nil
end

-- Orte der Log-Quests auf der Karte zone laut Client → { [questID] = { map, x, y } }
function LR.ClientPlaces(zone)
    local log = Log()
    local out = {}
    local list = zone and log and Call(log.GetQuestsOnMap, zone)
    if Core.IsSecret(list) or type(list) ~= "table" then return out end
    for _, e in ipairs(list) do
        if type(e) == "table" and not Core.IsSecret(e) then
            local id, x, y = Num(e.questID), Num(e.x), Num(e.y)
            if id and x and y and x > 0 and y > 0 and x < 1 and y < 1 then out[id] = { map = zone, x = x, y = y } end
        end
    end
    return out
end

--[[
    Abgabe einer fertigen Quest laut Spiel auch außerhalb der Karte deiner Zone (Prüfung vom 05.12.2026, P3-ezQuest-11;
    Entscheidung 10 „Eigene Zone + alle Abgaben“, Leitlinie 11: zuerst das Spiel). LR.ClientPlaces fragt nur die Karte
    deiner Zone; fehlt dort eine fertige Quest, nennt GetQuestUiMapID(questID, true) ihre Karte – true ignoriert Blizzards
    Zwischenpunkte wie Blizzards Zielknopf im Questlog und das Prey-Widget (Forever-Quelle: Blizzard_UIPanels_Game/
    Mainline/QuestMapFrame.lua, Blizzard_UIWidgets/Blizzard_UIWidgetTemplatePreyHuntProgress.lua); ohne true käme bei einem
    Portal oder Ausgang dessen Karte. Auf ihr fragt C_QuestLog.GetQuestsOnMap einmal je Karte und Rechnung (askedMaps,
    weich an client gehängt); in client kommt nur der Ort dieser fertigen Quest – ein Punkt einer offenen Quest auf einer
    anderen Karte würde sonst ein Ziel außerhalb deiner Zone einplanen (Entscheidung 10). Kontinent und Zone prüft
    LR.Stations wie bei jeder Abgabe (Grund „continent“). C_QuestLog.GetNextWaypoint ist Blizzards Zwischenpunkt (Portal,
    Ausgang), kein Abgabeort – darum nicht genutzt. Ein gemeinsamer Helfer für LR.Compute und LR.Insert (beide über
    LR.Stations). Vorher stand eine solche Quest ohne Questie unter „Abgabe ohne bekannten Ort“.
    → { map, x, y } oder nil
]]
local askedMaps = setmetatable({}, { __mode = "k" })     -- [client] = { [Karte] = true }
function LR.ClientTurnIn(questID, client)
    questID = Num(questID)
    if not questID or type(client) ~= "table" then return nil end
    if client[questID] then return client[questID] end
    local map = Num(Call(rawget(_G, "GetQuestUiMapID"), questID, true))
    if not map or map <= 0 then return nil end
    local asked = askedMaps[client]
    if not asked then
        asked = {}
        askedMaps[client] = asked
    end
    if not asked[map] then asked[map] = LR.ClientPlaces(map) end
    local p = asked[map][questID]
    if p then client[questID] = p end
    return p
end

local function Fold(text)
    if type(text) ~= "string" then return nil end
    local Q = Core.Sources and Core.Sources.Questie
    if Q and type(Q.Fold) == "function" then return Q.Fold(text) end
    return text:lower()
end

-- Teilziel des Clients ↔ Ziel laut Questie: zuerst über den Namen im Zieltext, sonst das k-te Ziel derselben Art
local KIND_OF_TYPE = { monster = "monster", killcredit = "monster", item = "item", object = "object" }
function LR.MatchObjective(o, qp, used)
    if type(qp) ~= "table" or type(qp.objectives) ~= "table" then return nil end
    local text = Fold(o.text)
    if text then
        for i, e in ipairs(qp.objectives) do
            local name = Fold(e.name)
            if not used[i] and name and #name >= 3 and text:find(name, 1, true) then
                used[i] = true
                return e
            end
        end
    end
    local want = KIND_OF_TYPE[o.type]
    if want then
        for i, e in ipairs(qp.objectives) do
            if not used[i] and KIND_OF_TYPE[e.type] == want then
                used[i] = true
                return e
            end
        end
    end
    return nil
end

-- Ort einer Station aus vielen Fundorten: die Gruppe mit den meisten Fundorten – in der eigenen Zone, wenn es dort eine
-- gibt, sonst auf dem eigenen Kontinent (Fund 11 des code-reviewers vor dem Merge: vorher gewann ohne Gruppe in der
-- eigenen Zone die größte Gruppe, auch auf einem anderen Kontinent) –, als Ort der Fundort nahe ihrer Mitte, nie die
-- Mitte aller. → ort, Zahl der Gruppen, in eigener Zone?
-- tick (freiwillig) zählt die Rechenschritte des Zusammenfassens (Rechnung in Scheiben)
function LR.BestPlace(places, ctx, tick)
    local Route = R()
    local pts = {}
    for _, p in ipairs(places or {}) do
        local w = { map = p.map, x = p.x, y = p.y, name = p.name }
        if w.map and World(w) then
            w.zone = ZoneOf(w.map)
            pts[#pts + 1] = { x = w.wx, y = w.wy, ref = w }
        end
    end
    if #pts == 0 then return nil, 0, false end
    -- Weltkoordinaten gelten je Kontinent (Route.WorldDistance: math.huge dazwischen): je Kontinent für sich
    -- zusammenfassen, sonst fielen zufällig gleich liegende Fundorte zweier Kontinente in eine Gruppe
    local byCont, conts = {}, {}
    for _, pt in ipairs(pts) do
        local c = pt.ref.continent or false
        if not byCont[c] then
            byCont[c] = {}
            conts[#conts + 1] = c
        end
        byCont[c][#byCont[c] + 1] = pt
    end
    local groups = {}
    for _, c in ipairs(conts) do
        for _, g in ipairs(Route.Merge(byCont[c], LR.MERGE, 1, 1, tick)) do groups[#groups + 1] = g end
    end
    local best, bestRank
    for _, g in ipairs(groups) do
        local rank = 0          -- 2: eigene Zone, 1: eigener Kontinent, 0: anderswo
        for _, m in ipairs(g.members) do
            if m.ref.continent == ctx.continent then
                rank = math.max(rank, m.ref.zone == ctx.zone and 2 or 1)
            end
        end
        if not best or rank > bestRank or (rank == bestRank and g.n > best.n) then best, bestRank = g, rank end
    end
    local bestHome = bestRank == 2
    local place, near
    for _, m in ipairs(best.members) do
        local d = (m.x - best.x) ^ 2 + (m.y - best.y) ^ 2
        if (not near or d < near) and (not bestHome or m.ref.zone == ctx.zone) then place, near = m.ref, d end
    end
    return place, #groups, bestHome
end

-- Orte einer Quest laut Questie (nil ohne QuestieDB); die Orte auf der Karte zone kommen zuerst, damit die Grenze je
-- Ziel (Questie.PLACES_PER_PART) deine Zone nicht abschneidet
local function QuestiePlaces(questID, zone)
    local Q = Core.Sources and Core.Sources.Questie
    if not (Q and type(Q.QuestPlaces) == "function") then return nil end
    local ok, places = pcall(Q.QuestPlaces, questID, { map = zone, places = LR.PLACES })
    return ok and type(places) == "table" and places or nil
end
LR.QuestiePlaces = QuestiePlaces    -- auch für Folgequests, die noch nicht im Log stehen (RouteWay.lua, Abgaben sammeln)

---------------------------------------------------------------------------
-- Stationen
---------------------------------------------------------------------------

-- Grenze „grau“ über ezCores Core.QuestDifficulty (ein Helfer, ein Rückfall; Leitlinie 2): so viele Stufen unter
-- level (Standard: deine Stufe) ist eine Quest noch nicht grau. Die erste Stufe, die ezCore „trivial“ nennt, setzt die
-- Grenze; die Quelle ist ezCores („client“ laut Blizzards DifficultyUtil, sonst „estimate“ nach denselben Grenzen mit
-- UnitQuestTrivialLevelRange bzw. Core.QUEST_TRIVIAL_FALLBACK). → Stufen, Quelle
function LR.TrivialRange(level)
    level = Num(level) or Core.PlayerLevel()
    if not level or level < 1 then return Core.QUEST_TRIVIAL_FALLBACK, "estimate" end
    level = math.floor(level)
    local src = "estimate"
    for d = 0, level - 1 do
        local key, s = Core.QuestDifficulty(level - d, level)
        src = s or src
        if key == "trivial" then return math.max(0, d - 1), src end
    end
    return level - 1, src   -- bis Stufe 1 nichts grau
end

-- Bewertung der Reihenfolge (Einstellung routeOrder): "way" = Kürzester Rundweg (ab Werk seit dem 19.12.2026, RouteWay.lua,
-- LR.Loop; auch für einen unbekannten Wert), "quests" = Quests je Weg (ab Werk vom 05.12. bis 19.12.2026), "xp" = Erfahrung
-- je Zeit (die Bewertung vor dem 05.12.2026)
function LR.Order()
    local value = ns.S and ns.S.routeOrder
    if value == "xp" or value == "quests" then return value end
    return "way"
end

-- Was ezQuest zum Rechnen braucht: Ort des Spielers, Zone, Stufe, Erfahrung, Einstellungen, Zeitpunkt (GetTime, für
-- den Ablauf von Zeitquests – auch eine spätere Einfügung oder Zusammenfassung rechnet so mit der Restzeit von jetzt),
-- Stufengrenze (cap: Core.XPLevelCap – Höchststufe bzw. Grenze eines Probe-Kontos; dort endet die Stufen-Rechnung in
-- Walk, P3-ezQuest-01) und xpNeed (Core.XPNeedFn: EP je weitere Stufe laut Spieltabelle; nennt das Spiel für die jetzige
-- Stufe andere EP als die Tabelle, gelten die weiteren Stufen im selben Verhältnis) → ctx oder nil, Grund
function LR.Context()
    local map, x, y = Core.PlayerPosition()
    if not map then return nil, "position" end
    local start = { kind = "start", map = map, x = x, y = y }
    if not World(start) then return nil, "position" end
    local level = Core.PlayerLevel() or 1
    local xp = Num(Call(rawget(_G, "UnitXP"), "player")) or 0
    local xpMax = Num(Call(rawget(_G, "UnitXPMax"), "player"))
    if not xpMax or xpMax <= 0 then xpMax = nil end
    local range, rangeSrc = LR.TrivialRange(level)
    local cap = Num((Core.XPLevelCap())) or Core.MaxLevel()
    return { start = start, zone = ZoneOf(map), continent = start.continent, level = level, xp = xp, xpMax = xpMax,
        cap = cap, xpNeed = xpMax and Core.XPNeedFn(level, xpMax) or false,
        range = range, rangeSrc = rangeSrc, hard = ns.Enabled("routeHard"), detour = Num(ns.S and ns.S.routeDetour) or 60,
        dungeon = ns.Enabled("routeDungeon"),
        alone = not LR.InGroup(), order = LR.Order(), now = Num(Call(rawget(_G, "GetTime"))) }
end

-- In einer Gruppe? (laut Client; gesperrt oder unbekannt heißt allein) Die eine Stelle dafür ist ezCores Core.InGroup
-- (Folgepunkt von P4-uebergreifend-01, 16.12.2026; vorher eine eigene Abfrage von IsInGroup); der Name bleibt (Leitlinie 8).
function LR.InGroup()
    return Core.InGroup() == true
end

-- Warum eine Quest gar nicht in die Route kommt (vor den Orten) → Grund oder nil. Dungeon-Quests regelt seit dem
-- 15.12.2026 „Dungeon-Quests einplanen“ je Teilziel in LR.Stations (P3-ezQuest-02), nicht mehr routeHard
function LR.Excluded(q, ctx)
    -- gescheitert bzw. Zeitlimit abgelaufen laut Client: nicht mehr abzugeben, auch mit „Schwere Quests einplanen“
    -- (vorher bekam eine solche Quest das Gewicht einer Zeitquest und rückte nach vorn; P3-ezQuest-05)
    if LR.Expired(q) then return "expired" end
    if ctx.hard then return nil end
    -- fertig (nur noch die Abgabe): auch mit dem Haken aus wie jede andere Abgabe – schwer ist nur ein offenes Ziel,
    -- wie bei Dungeon-Quests (LR.InDungeon) und „allein schwer“ (LR.HardAlone; Review zu P4-ezQuest-01)
    if q.complete == true then return nil end
    if q.elite then return "elite" end
    if q.level and q.level > ctx.level + LR.HARD_LEVELS then return "high" end
    return nil
end

--[[
    Dungeon-Quests (Prüfung vom 05.12.2026, P3-ezQuest-02; Entscheidung des Nutzers vom 14.12.2026 „eher optional
    einschaltbar“, Schalter routeDungeon, ab Werk aus). Ein offenes Teilziel einer Dungeon-Quest (DungeonQuests.For:
    Kopf im Questlog bzw. Typ „Dungeon“) ist ein Dungeon-Ziel, wenn Questie keinen Fundort auf einer Zonenkarte kennt –
    ezCore ordnet Questies Gebiete nur Zonenkarten zu (SourcesQuestie.lua, IsZoneMap; Gebiete in einer Instanz haben
    darum keine Karte) – oder das Ziel gar nicht kennt. Liegt ein Fundort draußen, bleibt es ein normales Ziel.
      an:  alle Dungeon-Ziele derselben Instanz, auch aus verschiedenen Quests, sind ein Halt „Dungeon X“ am Eingang
           (ns.Entrance.Target: laut dem Spiel, bei dir, laut Client-Tabellen; ohne Lage dort Blizzards Questpunkt der
           Quest) mit der Dauer LR.DUNGEON_TIME (geschätzt); allein nicht als erster Schritt (LR.Held, h.dungeon). Liegt
           der Eingang nicht in deiner Zone, gilt wie bei jedem Ziel „zone“ bzw. „continent“ (Entscheidung 10); ohne Lage
           und ohne Questpunkt der Grund „noentrance“.
      aus: die Quest steht mit Grund „dungeon“ unter „Nicht in der Route“.
    Eine fertige Dungeon-Quest (nur die Abgabe draußen) plant die Route in beiden Fällen wie jede andere – auch beim
    Gewicht und beim ersten Schritt: „allein schwer“ (LR.Held, LR.Weight) gilt nur, solange ein Ziel offen ist; für die
    Abgabe braucht es keine Gruppe (Prüfung vom 15.12.2026, P4-ezQuest-01, ebenso für Elite- und Gruppenquests). Vorher nahm
    „Schwere Quests einplanen“ Dungeon-Quests mit heraus; mit dem Haken an wurde ein Bossziel ein Schritt an Blizzards
    Questpunkt mit LR.WORK je Einheit, ohne Questpunkt fiel die Quest als „Ziel ohne bekannten Ort“ heraus.
      LR.InDungeon(questieZiel)       → true, wenn kein Fundort auf einer Zonenkarte liegt (auch ohne Angabe – dann
                                        nur angenommen: Teil mit guessed, Quest mit dungeonGuess; der Prüfschritt
                                        „route“ nennt sie. Bekannte Einschränkung, Befund P2-ezQuest-R1-4: ohne Questie
                                        fällt so auch eine Dungeon-Quest mit Zielen draußen heraus bzw. kommt in den Halt)
      LR.DungeonKey(eintrag)          → Schlüssel der Instanz (ein Halt je Dungeon)
      LR.DungeonPlace(eintrag, ctx, questpunkt) → Ort, Quelle ("client" | "own" | "tables"), am Questpunkt? | nil
]]
function LR.InDungeon(e)
    if type(e) ~= "table" or type(e.places) ~= "table" then return true end
    for _, p in ipairs(e.places) do
        if type(p) == "table" and Num(p.map) then return false end
    end
    return true
end

function LR.DungeonKey(entry)
    if type(entry) ~= "table" then return nil end
    return entry.key or entry.id or entry.mapID or entry.name
end

function LR.DungeonPlace(entry, ctx, cp)
    local cache = ctx.dungeonPlaces     -- [Eintrag] = Ort des Eingangs | false (je Rechnung)
    if not cache then cache = {} ctx.dungeonPlaces = cache end
    local hit = cache[entry]
    if hit == nil then
        hit = false
        local E = ns.Entrance
        local ok, t = false, nil
        if E and type(E.Target) == "function" then ok, t = pcall(E.Target, entry) end
        if ok and type(t) == "table" and Num(t.map) and Num(t.x) and Num(t.y) then
            local p = { map = Num(t.map), x = Num(t.x), y = Num(t.y), source = t.source }
            if World(p) then
                p.zone = ZoneOf(p.map)
                hit = p
            end
        end
        cache[entry] = hit
    end
    if hit then
        local src = (hit.source == "own" or hit.source == "tables") and hit.source or "client"
        return hit, src, false
    end
    if cp then return cp, "client", true end
    return nil
end

--[[
    Stufenabstand (Spieltest vom 20.11.2026: Stufe 22 bei Astranaar, die Route begann mit einer nahen Elite-Quest der
    Stufe 25, die nahen Quests der Stufen 18–21 standen dahinter). Bewertet wird die Farbe laut Client
    (Core.QuestDifficulty: rot, orange, gelb, grün, grau; ohne Antwort geschätzt nach Blizzards Grenzen):
      LR.Difficulty(stufe, spielerstufe, ctx) → Farbe, Quelle (je Rechnung zwischengespeichert in ctx.diff)
      LR.Weight(q, stufe, ctx)  → Gewicht der Abgabe in der Bewertung (LR.LEVEL_WEIGHT bei der Stufe an dieser Stelle der
                                  Route, mal LR.ALONE_WEIGHT für Elite, Gruppe, Dungeon ohne Gruppe). Grau zählt nur,
                                  wenn die Quest jetzt schon grau ist – was erst unterwegs grau würde, zieht LR.PullForward
                                  nach vorn.
      LR.Held(q, ctx)           → { key, src, high, grey, elite, group, dungeon, first, later } bei deiner Stufe jetzt:
                                  first = darf nicht der erste Schritt sein (orange, rot, Elite, Gruppe, Dungeon allein;
                                  eine fertige orange oder rote Quest nicht, LR.DoneHigh), later = dazu grau. LR.HoldBack, LR.Smooth und LR.Uncross halten das ein.
      LR.HardAlone(q, ctx)      → true, wenn eine Elite-, Gruppen- oder Dungeonquest ohne Gruppe noch ein offenes Ziel
                                  hat. Eine fertige (nur die Abgabe) zählt wie jede andere: für die Abgabe braucht es keine
                                  Gruppe (Prüfung vom 15.12.2026, P4-ezQuest-01; Entscheidung des Nutzers „nur offene Ziele
                                  gelten als ‚allein schwer‘“). Eine Stelle für LR.Held und LR.Weight.
]]
local function Cached(ctx, name)
    local t = ctx[name]
    if not t then t = {} ctx[name] = t end
    return t
end

function LR.Difficulty(qlevel, plevel, ctx)
    qlevel, plevel = Num(qlevel), Num(plevel)
    if not (qlevel and plevel) then return nil end
    local cache = ctx and Cached(ctx, "diff")
    local k = qlevel * 1000 + plevel
    local e = cache and cache[k]
    if not e then
        local key, src = Core.QuestDifficulty(qlevel, plevel)
        e = { key or false, src }
        if cache then cache[k] = e end
    end
    return e[1] or nil, e[2]
end

-- Fertige Quest (nur die Abgabe), deren Stufe weit über deiner liegt (key = Farbe laut LR.Difficulty: orange oder rot)?
-- Dann zählt ihre Abgabe wie jede andere: Gewicht wie eine passende Quest, nicht zurückgestellt (LR.Held, LR.Weight).
-- Schwer sind nur offene Ziele; für die Abgabe musst du nichts mehr besiegen (Entscheidung vom 15.12.2026, Sammelfrage
-- nach Runde 4, Punkt 7: „Alle nach Empfehlung (Empfohlen)“).
function LR.DoneHigh(q, key)
    return q.complete == true and (key == "impossible" or key == "verydifficult")
end

function LR.HardAlone(q, ctx)
    if not (ctx and ctx.alone) or q.complete == true then return false end
    return q.elite == true or q.group == true or q.dungeon == true
end

function LR.Held(q, ctx)
    local cache = Cached(ctx, "held")
    local h = cache[q]
    if h then return h end
    h = {}
    if q.trivial then
        h.key, h.src = "trivial", "client"
    elseif q.level then
        h.key, h.src = LR.Difficulty(q.level, ctx.level, ctx)
    end
    h.high = h.key == "impossible" or h.key == "verydifficult"
    h.grey = h.key == "trivial"
    -- eine Quest mit Zeitlimit kommt nach vorn (LR.TIMED_BONUS) und wird nie zurückgestellt (Fund 5 des code-reviewers
    -- vom 20.11.2026); Stufe und Farbe nennt der Tooltip trotzdem
    -- „allein schwer“ nur mit offenem Ziel (LR.HardAlone, P4-ezQuest-01)
    if LR.HardAlone(q, ctx) and not q.timed then h.elite, h.group, h.dungeon = q.elite == true, q.group == true, q.dungeon == true end
    -- fertig (nur die Abgabe) weit über deiner Stufe (orange, rot): zählt wie jede andere Abgabe, nur offene Ziele werden
    -- zurückgestellt (LR.DoneHigh; Rest von P4-ezQuest-01, Sammelfrage nach Runde 4, Punkt 7). Stufe und Farbe nennt der
    -- Tooltip trotzdem
    h.first = not q.timed and ((h.high and not LR.DoneHigh(q, h.key)) or h.elite or h.group or h.dungeon) or false
    h.later = h.first or (h.grey and not q.timed) or false
    cache[q] = h
    return h
end

function LR.Weight(q, level, ctx)
    local byQuest = Cached(ctx, "weight")
    local known = byQuest[q]
    if not known then known = {} byQuest[q] = known end
    local w = known[level]
    if w then return w end
    w = 1
    if q.trivial or (q.level and LR.Held(q, ctx).grey) then
        w = LR.LEVEL_WEIGHT.trivial
    elseif q.level then
        local key = LR.Difficulty(q.level, level, ctx)
        if key and key ~= "trivial" and not LR.DoneHigh(q, key) then w = LR.LEVEL_WEIGHT[key] or 1 end
    end
    if LR.HardAlone(q, ctx) then w = w * LR.ALONE_WEIGHT end
    known[level] = w
    return w
end

-- Offene Einheiten eines Teilziels laut Client (mindestens 1; ohne Angabe 1)
function LR.Units(o)
    local need, have = Num(o.need), Num(o.have) or 0
    return need and math.max(1, need - have) or 1
end

local function Work(o)
    return LR.WORK * math.min(LR.Units(o), LR.WORK_MAX)
end

local function Station(kind, q, place, src)
    return { kind = kind, quest = q, map = place.map, x = place.x, y = place.y, continent = place.continent,
        wx = place.wx, wy = place.wy, zone = place.zone, src = src, name = place.name }
end

-- Ziel-Station derselben Quest in derselben Gegend wie place (bis LR.MERGE Yards) → Station oder nil
function LR.SameArea(list, place)
    for _, s in ipairs(list) do
        if s.kind == "obj" and R().WorldDistance(s, place) <= LR.MERGE then return s end
    end
    return nil
end

-- Offene Teilziele eines Ziel-Schritts (mehrere, wenn Ziele derselben Quest in einer Gegend zusammengefasst sind)
function LR.ObjsOf(s)
    if s.objs then return s.objs end
    return s.obj and { s.obj } or {}
end

-- Mittel der EP laut Client über quests → Mittel oder nil (keine Quest mit EP laut Client)
function LR.MeanXP(quests)
    local known, sum = 0, 0
    for _, q in ipairs(quests) do
        if q.xp and q.xpSrc == "client" then known, sum = known + 1, sum + q.xp end
    end
    return known > 0 and sum / known or nil
end

--[[
    Stationen aller Quests → stationen (1 = Anfang), after (Vorrang), outside (nicht eingeplant, mit Grund).
    Eine Quest kommt in die Route, wenn der Ort ihrer Abgabe auf deinem Kontinent bekannt ist und jedes offene Teilziel
    einen Ort in deiner Zone hat (Entscheidung 10: eigene Zone und alle Abgaben). Gründe: "elite", "high" (nur mit
    „Schwere Quests einplanen“ aus und nur mit offenem Ziel), "dungeon" (Dungeon-Ziel, „Dungeon-Quests einplanen“ aus; seit dem 15.12.2026),
    "noentrance" (Dungeon-Ziel ohne bekannten Eingang), "zone" (Ziel in einer anderen Zone), "continent", "noplace" (Ziel
    ohne Ort), "noturnin" (Abgabe ohne Ort), "capped" (mehr als LR.MAX_STATIONS Stationen), "expired" (gescheitert bzw.
    Zeitlimit abgelaufen laut Client, seit dem 05.12.2026). tick (freiwillig) zählt Rechenschritte.
    Dungeon-Ziele (P3-ezQuest-02, oben bei LR.InDungeon): ein Halt „Dungeon X“ je Instanz am Eingang (s.dungeon = Eintrag,
    s.dungeonKey); die Ziele weiterer Quests desselben Dungeons kommen in denselben Halt, ihre Abgabe danach (after).
    Ein Ziel ist seit dem 22.11.2026 ein Gebiet mit Rundgang (RouteAreas.lua: LR.AreaPart, LR.BuildTour); der Ort der
    Station ist das erste Nest ihres Rundgangs, s.parts nennt die Teilziele (je { quest, obj, area … }). Blizzards blaue
    Flächen der Quest (laut Client, QuestBlobs.lua) bzw. ihr Punkt wählen das Gebiet (Reihenfolge bei LR.AreaPart); ohne
    Gebiet laut Questie ist der Ort die Mitte einer blauen Fläche (s.blue, s.region), sonst Blizzards Punkt allein.
]]
function LR.Stations(quests, ctx, client, tick)
    local stations, after, outside = { ctx.start }, {}, {}
    ctx.start.i = 1
    local sources = {}
    local mean = LR.MeanXP(quests)
    local dungeonAt = {}    -- [Schlüssel der Instanz] = Halt „Dungeon X“ (ein Halt je Dungeon, P3-ezQuest-02)
    for _, q in ipairs(quests) do
        -- ohne EP laut Client: das Mittel der bekannten (geschätzt). Nennt der Client für keine Quest EP, zählt 1 nur
        -- für die Reihenfolge (dann nach Weg und Zeit) und heißt überall „EP unbekannt“ – keine erfundene Zahl
        -- (Fund der Gegenprüfung vom 17.11.2026)
        if not q.xp then q.xp, q.xpSrc = mean or 1, mean and "mean" or "none" end
        local reason = LR.Excluded(q, ctx)
        local list = {}
        local joined        -- Dungeon-Ziele dieser Quest für einen schon bestehenden Halt desselben Dungeons
        local qp
        if not reason then
            -- Blizzards Punkt der Quest (offene Ziele: ihr Gebiet; fertige Quest: die Abgabe – seit dem 15.12.2026 auch auf
            -- der Karte der Quest außerhalb deiner Zone, LR.ClientTurnIn, P3-ezQuest-11)
            local cp
            local c = client[q.id] or (q.complete and LR.ClientTurnIn(q.id, client)) or nil
            if c then
                cp = { map = c.map, x = c.x, y = c.y }
                if World(cp) then cp.zone = ZoneOf(cp.map) else cp = nil end
            end
            qp = QuestiePlaces(q.id, ctx.zone) or false
            -- Abgabe zuerst (die Rundgänge der Ziele treten zu ihr hin aus); ihre Gründe zählen wie bisher erst nach
            -- denen der Ziele. Ort laut Spiel (fertige Quest), sonst laut Questie. Name des NPC und Folgequest kommen
            -- laut Questie auch zum Ort laut Spiel – sonst bündelte die Route zwei Abgaben beim selben NPC nie und nennte
            -- ihn nicht (Fund der Gegenprüfung vom 17.11.2026)
            local turn, turnSrc, nameSrc
            if q.complete and cp then
                turn, turnSrc = { map = cp.map, x = cp.x, y = cp.y, zone = cp.zone, continent = cp.continent, wx = cp.wx,
                    wy = cp.wy }, "client"
            end
            local finish = qp and type(qp.finish) == "table" and #qp.finish > 0 and LR.BestPlace(qp.finish, ctx, tick)
                or nil
            if not turn then
                turn, turnSrc = finish, finish and "questie" or nil
            elseif finish and finish.name and finish.continent == turn.continent
                and R().WorldDistance(turn, finish) <= LR.NAME_NEAR then
                turn.name, nameSrc = finish.name, "questie"
            end
            -- Ziele
            if not q.complete then
                local used = {}
                local to = turn and turn.continent == ctx.continent and turn or nil
                local dung          -- Dungeon-Ziele dieser Quest (P3-ezQuest-02)
                for _, o in ipairs(q.objectives) do
                    if not o.done and not reason then
                        o.qid = q.id
                        local e = qp and LR.MatchObjective(o, qp, used)
                        if q.dungeonEntry and LR.InDungeon(e) then
                            -- im Dungeon: ein Halt „Dungeon X“ am Eingang (nur mit „Dungeon-Quests einplanen“). Ohne
                            -- Angabe von Questie (kein Eintrag, Ziel nicht gefunden) nur angenommen – vermerkt für den
                            -- Prüfschritt „route“ (Befund P2-ezQuest-R1-4, Nachbesserung vom 15.12.2026; bekannte
                            -- Einschränkung, Frage an den Nutzer in docs/roadmap/ezQuest.md)
                            local guessed = type(e) ~= "table" or nil
                            if guessed then q.dungeonGuess = true end
                            if not ctx.dungeon then
                                reason = "dungeon"
                            else
                                local place, src, atPoint = LR.DungeonPlace(q.dungeonEntry, ctx, cp)
                                if not place then
                                    reason = "noentrance"
                                elseif place.continent ~= ctx.continent then
                                    reason = "continent"
                                elseif place.zone ~= ctx.zone then
                                    reason = "zone"
                                else
                                    dung = dung or { place = place, src = src, atPoint = atPoint, parts = {} }
                                    dung.parts[#dung.parts + 1] = { quest = q, obj = o, src = src, dungeon = true,
                                        guessed = guessed }
                                end
                            end
                        else
                            local part, why
                            if e then part, why = LR.AreaPart(q, o, e, ctx, to, cp, tick) end
                            local s
                            if part then
                                s = Station("obj", q, ctx.start, "questie")
                                s.parts, s.groups, s.name = { part }, part.groups, part.name
                                if not LR.BuildTour(s, part.anchor, to, tick) then s, why = nil, "noplace" end
                            end
                            if s then
                                -- Ziele derselben Quest, deren Nester sich überschneiden, sind ein Schritt mit gemeinsamem
                                -- Rundgang (vorher: bis LR.MERGE Yards um einen Punkt; Spielbefund vom 18.11.2026)
                                LR.SyncParts(s)
                                local into
                                for _, t in ipairs(list) do
                                    if t.kind == "obj" and t.tour and LR.Overlap(t, s) then into = t break end
                                end
                                if into then
                                    LR.AddParts(into, s)
                                    LR.BuildTour(into, into.parts[1].anchor or ctx.start, to, tick)
                                else
                                    list[#list + 1] = s
                                end
                            elseif cp then
                                -- Ort laut Spiel: die Mitte einer blauen Fläche der Quest, wenn der Client sie
                                -- beantwortet (RouteAreas.lua, LR.BlueSpot; Spielbefund vom 03.12.2026 – Blizzards Punkt liegt
                                -- nicht immer in einer Fläche), sonst Blizzards Punkt allein. Ziele derselben Quest am selben
                                -- Ort sind ein Schritt (Spielbefund vom 18.11.2026: „lvl route wirkt komisch“ – vorher je Ziel
                                -- ein Schritt am selben Ort, auf der Karte Knicke ohne eigenes Ziel). Welche Fläche: nach Umweg
                                -- zwischen dir und der Abgabe im Verhältnis zur Größe (RouteWay.lua, LR.PickRegion; seit dem
                                -- 05.12.2026, vorher die nächste); zwischen den Nachbarn der Route wählt LR.Tours neu
                                local spot, region, regions = LR.BlueSpot(q, cp.map, ctx.start, ctx, tick, to)
                                local place = spot or cp
                                local cpart = { quest = q, obj = o, src = "client", blue = spot and true or nil, region = region }
                                s = LR.SameArea(list, place)
                                if s then
                                    s.parts[#s.parts + 1] = cpart
                                    s.work = s.work + Work(o)
                                else
                                    s = Station("obj", q, place, "client")
                                    s.parts, s.work, s.groups = { cpart }, Work(o), 1
                                    list[#list + 1] = s
                                end
                                if spot and s.src == "client" then
                                    s.blue = true
                                    if not s.region then s.region, s.regions = region, regions end
                                end
                                LR.SyncParts(s)
                            else
                                reason = (why == "zone" or why == "continent") and why or "noplace"
                            end
                        end
                    end
                end
                -- Halt „Dungeon X“: gibt es für denselben Dungeon schon einen (eine frühere Quest), kommen die Ziele dorthin
                if dung and not reason then
                    local key = LR.DungeonKey(q.dungeonEntry)
                    local shared = key and dungeonAt[key]
                    if shared then
                        joined = { station = shared, parts = dung.parts }
                    else
                        local s = Station("obj", q, dung.place, dung.src)
                        s.dungeon, s.dungeonKey, s.atPoint = q.dungeonEntry, key, dung.atPoint or nil
                        s.name = Plain(q.dungeonEntry.name)
                        s.parts, s.work, s.groups = dung.parts, LR.DUNGEON_TIME, 1
                        LR.SyncParts(s)
                        list[#list + 1] = s
                    end
                end
            end
            -- Abgabe
            if not reason then
                if not turn then
                    reason = "noturnin"
                elseif turn.continent ~= ctx.continent then
                    reason = "continent"
                else
                    local s = Station("turnin", q, turn, turnSrc)
                    s.work, s.xp, s.nameSrc = LR.TURNIN, q.xp, nameSrc
                    s.next = qp and qp.next or nil
                    list[#list + 1] = s
                end
            end
        end
        if tick then tick(1 + #q.objectives) end
        if not reason and #stations - 1 + #list > LR.MAX_STATIONS then reason = "capped" end
        if reason then
            outside[#outside + 1] = { quest = q, reason = reason }
        else
            local objIdx = {}
            if joined then
                -- Ziele dieser Quest in den bestehenden Halt desselben Dungeons; ihre Abgabe danach
                local st = joined.station
                for _, part in ipairs(joined.parts) do st.parts[#st.parts + 1] = part end
                LR.SyncParts(st)
                objIdx[#objIdx + 1] = st.i
            end
            for _, s in ipairs(list) do
                stations[#stations + 1] = s
                s.i = #stations
                sources[s.src] = (sources[s.src] or 0) + 1
                if s.dungeonKey then dungeonAt[s.dungeonKey] = s end
                if s.kind == "obj" then objIdx[#objIdx + 1] = s.i else after[s.i] = objIdx end
            end
        end
    end
    return stations, after, outside, sources
end

--[[
    Abgaben in anderen Zonen: nur die nächste Zone (Spieltest vom 24.12.2026 im Dämmerwald – hinter der Route hingen
    sechs Abgaben in fünf Zonen bis Dun Morogh, 19274 Yards; Entscheidung des Nutzers „Nur die nächste Zone
    (Empfohlen)“). Von den Abgaben außerhalb deiner Zone bleibt nur die Zone, deren nächste Abgabe dir am nächsten liegt
    (Luftlinie von deinem Ort); davor plant der Flug-Halt, wenn er Zeit spart (RouteFlight.lua). Abgaben mit Zeitlimit
    bleiben immer. Die übrigen fallen mit Grund „elsewhere“ unter „Nicht in der Route“ – nur die Abgabe, die Ziele hier
    bleiben; kommst du in die Zone, rechnet die Route dort neu (Zonenwechsel, „Route automatisch berechnen“).
    Ändert stations und after an Ort und Stelle (Indizes neu). keep (freiwillig): { [Zone] = true } – diese Zonen statt
    der nächsten, für eine unterwegs eingefügte Quest die Zonen der Route (LR.Insert: Zone der Rechnung, ihre Schritte und
    die gewählte ctx.farZone; Gegenprüfung vom 24.12.2026 – vorher galt dort nur deine jetzige Zone).
    Bekannt (Review vom 24.12.2026): Ziele ohne Abgabe in der Route bewertet LR.Prune nicht („lohnt nicht“, „wird grau“
    nur an der Abgabe); die Grenze LR.MAX_STATIONS zählt vor dem Wegnehmen.
    → Zahl der weggenommenen Abgaben, gewählte Zone (nil: keine Abgabe anderswo)
]]
function LR.NearestZoneOnly(stations, after, outside, ctx, keep)
    local WD = R().WorldDistance
    local best, bestD
    local function Far(s)
        local z = s.kind == "turnin" and LR.StepZone(s)
        return z and z ~= ctx.zone and not (s.quest and s.quest.timed) and z or nil
    end
    if not keep then
        for i = 2, #stations do
            local z = Far(stations[i])
            if z then
                local d = WD(ctx.start, stations[i])
                if d < math.huge and (not bestD or d < bestD) then best, bestD = z, d end
            end
        end
        if not best then return 0 end
    end
    local kept, map, n = { stations[1] }, { [1] = 1 }, 0
    for i = 2, #stations do
        local s = stations[i]
        local z = Far(s)
        if z and (keep and not keep[z] or not keep and z ~= best) then
            n = n + 1
            outside[#outside + 1] = { quest = s.quest, reason = "elsewhere", zone = z }
        else
            kept[#kept + 1] = s
            map[i] = #kept
        end
    end
    if n == 0 then return 0, best end
    local newAfter = {}
    for i, list in pairs(after) do
        if map[i] then
            local mapped = {}
            for _, o in ipairs(list) do if map[o] then mapped[#mapped + 1] = map[o] end end
            newAfter[map[i]] = mapped
        end
    end
    for i = #stations, 1, -1 do stations[i] = nil end
    for i, s in ipairs(kept) do
        stations[i] = s
        s.i = i
    end
    for k in pairs(after) do after[k] = nil end
    for k, v in pairs(newAfter) do after[k] = v end
    return n, best
end

-- Eintrag unter „Nicht in der Route“: ersetzt einen Eintrag „elsewhere“ derselben Quest (deren Ziele blieben in der
-- Route; fallen sie jetzt mit anderem Grund heraus, stünde die Quest sonst zweimal da – Review vom 24.12.2026)
local function AddOutside(list, e)
    local id = e.quest and e.quest.id
    for k, old in ipairs(list) do
        if id and old.reason == "elsewhere" and old.quest and old.quest.id == id then
            list[k] = e
            return
        end
    end
    list[#list + 1] = e
end
LR.AddOutside = AddOutside

---------------------------------------------------------------------------
-- Bewertung: Zeit, EP-gewichtete Ankunft, Stufe entlang des Wegs
---------------------------------------------------------------------------

-- Abstandstabelle (Yards) einmal je Rechnung → dist(a, b) über die Indizes der Stationen (tick: je Zeile). Von einem
-- Ziel mit Rundgang geht der Weg an dessen letztem Nest weiter (LR.LegDist): dann ist die Tabelle nicht symmetrisch
-- und wird ganz gerechnet, sonst nur zur Hälfte wie vorher.
function LR.DistanceTable(stations, tick)
    local D, dist = {}, R().WorldDistance
    local tours = false
    for i = 1, #stations do
        D[i] = {}
        stations[i].i = i
        -- auch eine blaue Fläche ohne Fundorte laut Questie: der Weg hin zählt bis zu ihrem Rand (LR.LegDist)
        if stations[i].tour or stations[i].region then tours = true end
    end
    for i = 1, #stations do
        if tours then
            for j = 1, #stations do D[i][j] = i == j and 0 or LR.LegDist(stations[i], stations[j]) end
            if tick then tick(#stations) end
        else
            for j = i, #stations do
                local d = i == j and 0 or dist(stations[i], stations[j])
                D[i][j], D[j][i] = d, d
            end
            if tick then tick(#stations - i + 1) end
        end
    end
    return function(a, b) return D[a.i][b.i] end
end

-- Gewinn eines Halts in der Bewertung (Formel und Begründung: RouteWay.lua). Abgabe: je Quest 1 – mit routeOrder "xp"
-- ihre EP (die Summe einer gebündelten Abgabe) – mal Gewicht (LR.Weight bei der Stufe level, Folgequest, Zeitlimit);
-- Ziel: LR.OBJ_GAIN je offenem Teilziel mal Gewicht seiner Quest (mit "xp": 0) → Zahl
function LR.Gain(s, level, ctx)
    if s.kind == "turnin" then
        local q = s.quest
        local weight = (s.next and LR.NEXT_BONUS or 1) * (q.timed and LR.TIMED_BONUS or 1) * LR.Weight(q, level, ctx)
        if ctx.order == "xp" then return (s.xp or 0) * weight end
        return #LR.QuestsOf(s) * weight
    end
    if s.kind ~= "obj" or ctx.order == "xp" then return 0 end
    local gain = 0
    if s.parts then
        for _, part in ipairs(s.parts) do
            local q = part.quest
            if q and not part.obj.done then
                gain = gain + LR.OBJ_GAIN * (q.timed and LR.TIMED_BONUS or 1) * LR.Weight(q, level, ctx)
            end
        end
    elseif s.quest then
        local q = s.quest
        for _, o in ipairs(LR.ObjsOf(s)) do
            if not o.done then gain = gain + LR.OBJ_GAIN * (q.timed and LR.TIMED_BONUS or 1) * LR.Weight(q, level, ctx) end
        end
    end
    return gain
end

-- Gang der Route (full: mit Ankunftszeiten und grauen Quests; sonst nur Bewertung und Zeit, ohne neue Tabellen – die
-- Bewertung läuft beim Verschieben tausendfach je Rechnung; Fund 4 des code-reviewers vor dem Merge). Die Stufe entlang
-- des Wegs rechnet ezCores Core.XPAdvance (P3-ezQuest-01, 15.12.2026): die jetzige Stufe mit UnitXPMax, jede weitere mit
-- den EP laut Client-Tabellen, bis zur Stufengrenze ctx.cap – vorher je weitere Stufe so viele EP wie die jetzige, ohne
-- Grenze (eine zweite Rechnung neben Core.LevelAfterXP)
local function Walk(stations, order, dist, ctx, full)
    local t, cost, gained = 0, 0, 0
    local level, have, need = ctx.level, ctx.xp or 0, ctx.xpMax
    if not ctx.cap then ctx.cap = Num((Core.XPLevelCap())) or Core.MaxLevel() end
    if ctx.xpNeed == nil then ctx.xpNeed = ctx.xpMax and Core.XPNeedFn(ctx.level, ctx.xpMax) or false end
    local cap = ctx.cap
    local times, grey, late
    if full then times, grey, late = {}, {}, {} end
    local prev = stations[order[1]]
    for pos = 2, #order do
        local s = stations[order[pos]]
        local d = dist(prev, s)
        if d == math.huge then d = 0 end
        t = t + d / LR.SPEED + (s.work or 0)
        if full then times[pos] = t end
        prev = s
        if s.kind == "obj" then
            cost = cost + LR.Gain(s, level, ctx) * t      -- Quests je Weg: Teilziele zählen mit (bei "xp": 0)
        elseif s.kind == "turnin" then
            local q = s.quest
            if q.level and not q.trivial and level - q.level > ctx.range then
                if full then grey[q.id] = level end
                cost = cost + LR.GREY_PENALTY
            end
            -- Zeitlimit laut Client: käme die Abgabe laut Schätzung erst nach Ablauf an, gibt es eine Strafe – die
            -- Rechnung zieht sie so vor den Ablauf, wenn es geht (P3-ezQuest-05). Die Restzeit gilt ab ctx.now (Ablauf
            -- minus jetzt; ohne Zeitpunkt die beim Lesen). Gebündelte Abgaben (s.quests) erst nach der Rechnung (Totals);
            -- ohne Tabelle, die Bewertung läuft tausendfach
            if q.timed then
                local limit = q.deadline and ctx.now and (q.deadline - ctx.now) or q.timeLeft
                if limit and t > limit then
                    if full then late[q.id] = t end
                    cost = cost + LR.LATE_PENALTY
                end
            end
            if s.quests then
                for k = 2, #s.quests do
                    local b = s.quests[k]
                    local limit = b.timed and (b.deadline and ctx.now and (b.deadline - ctx.now) or b.timeLeft)
                    if limit and t > limit then
                        if full then late[b.id] = t end
                        cost = cost + LR.LATE_PENALTY
                    end
                end
            end
            cost = cost + LR.Gain(s, level, ctx) * t
            gained = gained + (s.xp or 0)
            -- Stufe danach (ezCores Rechnung, Client-Tabellen; an der Grenze bleibt sie stehen)
            if need and level < cap then
                level, have, need = Core.XPAdvance(level, have, need, s.xp or 0, cap, ctx.xpNeed or nil)
            end
        end
    end
    if not full then return cost, t end
    return { times = times, total = t, xp = gained, cost = cost, grey = grey, late = late, level = level }
end

-- Gang der Route: je Station Ankunftszeit, Stufe bei der Abgabe, grau? → { t = { [pos] = Sek. }, total, xp, cost,
-- late = { [questID] = Ankunft nach Ablauf des Zeitlimits (Sek., geschätzt) },
-- grey = { [questID] = Stufe } }
function LR.Walk(stations, order, dist, ctx) return Walk(stations, order, dist, ctx, true) end

-- Nur die Bewertung (und die Zeit) einer Reihenfolge → cost, Sekunden – dieselbe Rechnung wie LR.Walk ohne Tabellen
function LR.Cost(stations, order, dist, ctx) return Walk(stations, order, dist, ctx, false) end

-- Gehört ein Schritt zur Quest? Auch eine gebündelte Abgabe (s.quests; s.quest ist dort nur die erste Quest)
local function HasQuest(s, questID)
    for _, q in ipairs(LR.QuestsOf(s)) do
        if q.id == questID then return true end
    end
    return false
end

-- Alle Stationen einer Quest aus order nehmen (in ihrer Folge) → Block. Eine gebündelte Abgabe, an der die Quest
-- hängt, kommt mit: sie nach hinten zu legen bleibt gültig, die Ziele ihrer übrigen Quests stehen davor (Fund 1 des
-- code-reviewers vom 20.11.2026: vorher blieb sie stehen, und das Ziel landete hinter seiner eigenen Abgabe).
local function TakeBlock(stations, order, questID)
    local block = {}
    for pos = #order, 2, -1 do
        if HasQuest(stations[order[pos]], questID) then table.insert(block, 1, table.remove(order, pos)) end
    end
    return block
end

-- Vorrang einer Reihenfolge von Schritten bzw. Stationen: kein Ziel nach einer Abgabe derselben Quest → true | false
-- (für Reihenfolgen ohne Tabelle after, LR.Insert)
local function StepsValid(stations, order)
    local handed = {}
    for pos = 2, #order do
        local s = stations[order[pos]]
        if s.kind == "obj" then
            -- auch ein gemeinsamer Rundgang mehrerer Quests (LR.JoinAreas): keine ihrer Abgaben davor
            for _, q in ipairs(LR.QuestsOf(s)) do
                if handed[q.id] then return false end
            end
        end
        if s.kind == "turnin" then
            for _, q in ipairs(LR.QuestsOf(s)) do handed[q.id] = true end
        end
    end
    return true
end

-- Günstigste Stelle für einen Block (ab Stelle from) nach LR.Cost; late: bei Gleichstand die spätere → Stelle, Bewertung
-- (Gleichstand bei late relativ zur Bewertung; sonst wie vorher in LR.PullForward fest 1e-9 – Hinweis des code-reviewers)
local function BestSpot(stations, order, block, dist, ctx, from, late, tick)
    local bestAt, bestCost
    for at = from, #order + 1 do
        for k, idx in ipairs(block) do table.insert(order, at + k - 1, idx) end
        local cost = LR.Cost(stations, order, dist, ctx)
        local tol = late and 1e-9 * math.max(1, math.abs(bestCost or 0)) or 1e-9
        if not bestCost or cost < bestCost - tol or (late and cost <= bestCost + tol) then bestAt, bestCost = at, cost end
        if tick then tick(#order) end
        for _ = 1, #block do table.remove(order, at) end
    end
    return bestAt or from, bestCost
end

local function PutBlock(order, block, at)
    for k, idx in ipairs(block) do table.insert(order, at + k - 1, idx) end
end

-- Quests, die bis zu ihrer Abgabe grau würden, als Block nach vorn ziehen (Antwort 2: „eine grüne quest nicht während
-- des ablaufen … grau wird“): Ziele und Abgabe der Quest zusammen an die Stelle, an der die Bewertung am kleinsten ist.
-- Einzelne Züge (2-opt, Verschieben) schaffen das nicht – das Ziel allein nach vorn bringt nichts, solange die Abgabe
-- hinten steht, und die Abgabe darf nicht vor ihr Ziel. tick (freiwillig): je Bewertung. → Zahl der verschobenen Quests
-- Ebenso Quests mit Zeitlimit, deren Abgabe laut Schätzung erst nach Ablauf ankäme (walk.late, P3-ezQuest-05).
function LR.PullForward(stations, order, dist, ctx, tick)
    local moved = 0
    local walk = LR.Walk(stations, order, dist, ctx)
    local ids = {}
    for questID in pairs(walk.grey) do ids[#ids + 1] = questID end
    for questID in pairs(walk.late) do
        if not walk.grey[questID] then ids[#ids + 1] = questID end
    end
    table.sort(ids)     -- feste Reihenfolge (pairs ist es nicht)
    for _, questID in ipairs(ids) do
        local block = TakeBlock(stations, order, questID)
        local bestAt, bestCost = BestSpot(stations, order, block, dist, ctx, 2, false, tick)
        PutBlock(order, block, bestAt)
        if bestCost and bestCost < walk.cost - 1e-9 then moved = moved + 1 end
        walk = LR.Walk(stations, order, dist, ctx)
    end
    return moved
end

--[[
    Zurückgestellte Quests als Block nach hinten (Spieltest vom 20.11.2026): je Quest mit LR.Held(…).later (orange, rot,
    grau, Elite/Gruppe/Dungeon allein) Ziele und Abgabe zusammen an die Stelle mit der kleinsten Bewertung, bei
    Gleichstand an die spätere – genommen nur, wenn die Bewertung dadurch nicht steigt. Einzelne Züge (2-opt,
    Verschieben) holen eine Quest, die der kürzeste Weg an den Anfang gelegt hat, nicht als Ganzes nach hinten; und wo
    der Weg gleich lang ist (zwei Ziele, eine Abgabe-Stelle), entscheidet so die Stufe. tick (freiwillig): je Bewertung.
    → Zahl der verschobenen Quests
]]
function LR.PushBack(stations, order, dist, ctx, tick)
    local moved, ids, seen = 0, {}, {}
    for pos = 2, #order do
        local q = stations[order[pos]].quest
        if q and not seen[q.id] and LR.Held(q, ctx).later then seen[q.id], ids[#ids + 1] = true, q.id end
    end
    for _, questID in ipairs(ids) do
        local before = {}
        for k, v in ipairs(order) do before[k] = v end
        local current = LR.Cost(stations, order, dist, ctx)
        local block = TakeBlock(stations, order, questID)
        local bestAt, bestCost = BestSpot(stations, order, block, dist, ctx, 2, true, tick)
        if bestCost and bestCost <= current + 1e-9 * math.max(1, math.abs(current)) then
            PutBlock(order, block, bestAt)
            for k, v in ipairs(order) do
                if before[k] ~= v then moved = moved + 1 break end
            end
        else
            for k, v in ipairs(before) do order[k] = v end
        end
    end
    return moved
end

-- Vorrang erfüllt (jedes Ziel vor seiner Abgabe; after wie bei LR.Stations, herausgenommene Quests zählen nicht)?
local function Valid(order, after)
    local pos = {}
    for p, idx in ipairs(order) do pos[idx] = p end
    for idx, objs in pairs(after or {}) do
        local tp = pos[idx]
        if tp then
            for _, o in ipairs(objs) do
                if pos[o] and pos[o] > tp then return false end
            end
        end
    end
    return true
end

-- Kopie von order, in der das Element an Stelle from an Stelle to steht
local function Moved(order, from, to)
    local out = {}
    for k, v in ipairs(order) do out[k] = v end
    table.insert(out, to, table.remove(out, from))
    return out
end

local function Greys(walk)
    local n = 0
    for _ in pairs(walk.grey) do n = n + 1 end
    return n
end

--[[
    Kein Hin und Her (Spielbefund vom 18.11.2026, „lvl route wirkt komisch“; Grundsatz des Nutzers vom 16.11.2026:
    „roter faden … keine unnötigen wege“). Die Bewertung nach EP je Ankunftszeit zieht Abgaben so weit nach vorn, dass
    die Route zwischen einem Zielgebiet und anderen Orten pendeln kann. Verlässt sie eine Gegend (Station i, die nächste
    liegt weiter als LR.AREA Yards weg) und kommt später dorthin zurück (Station j), wird der spätere Besuch vorgezogen
    (j direkt nach i) oder der frühere nach hinten gelegt (i direkt vor j) – nur, wenn der Vorrang bleibt (Ziele vor ihrer
    Abgabe), die Route dadurch mindestens LR.FLOW_GAIN Sekunden kürzer wird und keine Quest zusätzlich grau würde. Ein
    nötiger Rückweg (etwas holen, dann dort abgeben) bleibt so stehen. Die Abgabe einer Quest mit Zeitlimit kommt dabei
    nie später an als vorher: die Bewertung zieht sie mit LR.TIMED_BONUS bewusst nach vorn, und eine kürzere Route
    rechtfertigt kein abgelaufenes Zeitlimit (Fund der Gegenprüfung vom 18.11.2026). Je Versuch zuerst nur die Zeit
    (LR.Cost, ohne neue Tabellen), der volle Gang erst für einen Versuch, der genug kürzer ist. tick (freiwillig): je
    Versuch, mit seinem Aufwand → Zahl der Verschiebungen
]]

-- Ankunft je Abgabe einer Quest mit Zeitlimit: [Station] = Sekunden (aus einem vollen Gang)
local function TimedArrivals(stations, order, walk)
    local out = {}
    for pos = 2, #order do
        local s = stations[order[pos]]
        if s.kind == "turnin" and s.quest and s.quest.timed then out[order[pos]] = walk.times[pos] end
    end
    return out
end

-- Kommt in der Reihenfolge cand (voller Gang w) eine Abgabe mit Zeitlimit später an als in before?
local function TimedLater(cand, w, before)
    for pos = 2, #cand do
        local t0 = before[cand[pos]]
        if t0 and (w.times[pos] or 0) > t0 + 1e-9 then return true end
    end
    return false
end
-- auch für das Sammeln der Abgaben je Ort (RouteWay.lua, LR.Collect; Review vom 15.12.2026)
LR.TimedArrivals, LR.TimedLater = TimedArrivals, TimedLater

--[[
    Zurückgestellte Quests beim Kürzen (LR.Smooth, LR.Uncross; Spieltest vom 20.11.2026, Funde 3 und 4 des
    code-reviewers): HeldState(order) → { counts = { [questID] = Stationen nicht zurückgestellter Quests vor ihrer ersten
    Station }, bad = der erste Quest-Schritt darf nicht zuerst kommen (LR.Held: first), obwohl eine andere Quest zuerst
    dürfte, cost = Bewertung }. HeldWorse(cand, w, before) sperrt einen kürzeren Weg, wenn er eine solche Quest an den
    Anfang bringt, oder wenn er eine zurückgestellte Quest vor passende holt und die Bewertung (die den Stufenabstand
    kennt, LR.Weight) dabei steigt. Ein Kürzen, das die Bewertung nicht verschlechtert, bleibt erlaubt – sonst blieben
    Kreuzungen und Hin und Her an jeder zurückgestellten Quest stehen.
]]
local function HeldState(stations, order, ctx, cost)
    local counts, easy, firstQ, anyMay = {}, 0, nil, false
    for pos = 2, #order do
        local q = stations[order[pos]].quest
        if q then
            local h = LR.Held(q, ctx)
            if firstQ == nil then firstQ = h end
            if not h.first then anyMay = true end
            if not h.later then
                easy = easy + 1
            elseif counts[q.id] == nil then
                counts[q.id] = easy
            end
        end
    end
    return { counts = counts, bad = firstQ ~= nil and firstQ.first and anyMay, cost = cost }
end

local function HeldWorse(stations, cand, ctx, before, candCost)
    local now = HeldState(stations, cand, ctx, candCost)
    if now.bad and not before.bad then return true end
    for id, n in pairs(now.counts) do
        if before.counts[id] and n < before.counts[id] then
            return candCost > before.cost + 1e-9 * math.max(1, math.abs(before.cost))
        end
    end
    return false
end

function LR.Smooth(stations, order, dist, ctx, after, tick)
    local moved, rounds = 0, 0
    local walk = LR.Walk(stations, order, dist, ctx)
    local grey = Greys(walk)
    local timed = TimedArrivals(stations, order, walk)
    local held = HeldState(stations, order, ctx, walk.cost)
    local changed = true
    while changed and rounds < LR.SMOOTH_ROUNDS do
        changed, rounds = false, rounds + 1
        for i = 2, #order - 2 do
            local si = stations[order[i]]
            if dist(si, stations[order[i + 1]]) > LR.AREA then
                for j = i + 2, #order do
                    if dist(si, stations[order[j]]) <= LR.AREA then
                        for which = 1, 2 do
                            local cand = which == 1 and Moved(order, j, i + 1) or Moved(order, i, j - 1)
                            if tick then tick(3 * #cand) end     -- Kopie, Vorrang, Zeit
                            if Valid(cand, after) then
                                local _, total = LR.Cost(stations, cand, dist, ctx)
                                if total <= walk.total - LR.FLOW_GAIN then
                                    local w = LR.Walk(stations, cand, dist, ctx)
                                    if Greys(w) <= grey and not TimedLater(cand, w, timed)
                                        and not HeldWorse(stations, cand, ctx, held, w.cost) then
                                        for k, v in ipairs(cand) do order[k] = v end
                                        walk, grey, moved, changed = w, Greys(w), moved + 1, true
                                        timed = TimedArrivals(stations, order, w)
                                        held = HeldState(stations, order, ctx, w.cost)
                                        break
                                    end
                                end
                            end
                        end
                    end
                    if changed then break end
                end
            end
            if changed then break end
        end
    end
    return moved
end

--[[
    Keine überkreuzten Strecken (Spielbefund vom 19.11.2026, Bilder 35–37: „ist die route wirklich optimiert?“). Die
    Bewertung nach EP je Ankunftszeit lässt Kreuzungen stehen, wenn das Umdrehen eines Stücks eine Abgabe mit viel EP
    etwas später brächte – auf der Karte sieht das wie ein Umweg aus. Kreuzen sich zwei Strecken (Lage in Weltkoordinaten,
    echter Schnitt, nicht nur Berührung), dreht LR.Uncross das Stück dazwischen um (2-opt); genommen wird es nur, wenn
    der Vorrang hält (jedes Ziel vor seiner Abgabe), keine Quest zusätzlich grau wird und keine Quest mit Zeitlimit
    später ankommt – dieselben Bedingungen wie LR.Smooth. Ohne Rundgänge kürzt ein Umdrehen den Weg immer; seit den
    Gebieten mit Rundgang (22.11.2026) beginnt eine Strecke am letzten Nest des vorigen Schritts (LR.Exit), und ein
    umgedrehtes Stück läuft seine Rundgänge von der anderen Seite – darum zählt die Kreuzung ab LR.Exit, und genommen wird
    ein Zug nur, wenn die Route dadurch kürzer wird (Review vom 22.11.2026). Höchstens LR.UNCROSS_ROUNDS Züge je
    Rechnung; tick (freiwillig) zählt den Aufwand. → Zahl der Züge
]]
LR.UNCROSS_ROUNDS = 30

local function Orient(ax, ay, bx, by, cx, cy)
    local v = (bx - ax) * (cy - ay) - (by - ay) * (cx - ax)
    if v > 1e-9 then return 1 elseif v < -1e-9 then return -1 end
    return 0
end

-- Schneiden sich die Strecken a–b und c–d echt (in Weltkoordinaten, gleicher Kontinent)? → true | false
function LR.Crosses(a, b, c, d)
    for _, p in ipairs({ a, b, c, d }) do
        if type(p) ~= "table" or type(p.wx) ~= "number" or type(p.wy) ~= "number" or p.continent == nil
            or p.continent ~= a.continent then return false end
    end
    local o1, o2 = Orient(a.wx, a.wy, b.wx, b.wy, c.wx, c.wy), Orient(a.wx, a.wy, b.wx, b.wy, d.wx, d.wy)
    local o3, o4 = Orient(c.wx, c.wy, d.wx, d.wy, a.wx, a.wy), Orient(c.wx, c.wy, d.wx, d.wy, b.wx, b.wy)
    return o1 ~= 0 and o2 ~= 0 and o3 ~= 0 and o4 ~= 0 and o1 ~= o2 and o3 ~= o4
end

-- Kreuzen sich die gelaufenen Strecken i → i+1 und j → j+1 einer Reihenfolge? Eine Strecke beginnt am letzten Nest
-- eines Rundgangs (LR.Exit) → true | false
local function LegsCross(stations, order, i, j)
    return LR.Crosses(LR.Exit(stations[order[i]]), stations[order[i + 1]], LR.Exit(stations[order[j]]),
        stations[order[j + 1]])
end

-- Zahl der Kreuzungen einer Reihenfolge (für die Prüfungen)
function LR.Crossings(stations, order)
    local n = 0
    for i = 1, #order - 1 do
        for j = i + 2, #order - 1 do
            if LegsCross(stations, order, i, j) then
                n = n + 1
            end
        end
    end
    return n
end

function LR.Uncross(stations, order, dist, ctx, after, tick)
    local moved = 0
    local walk = LR.Walk(stations, order, dist, ctx)
    local grey = Greys(walk)
    local timed = TimedArrivals(stations, order, walk)
    local held = HeldState(stations, order, ctx, walk.cost)
    local tried = {}            -- [Strecken-Paar] = true: ging nicht (Vorrang, grau, Zeitlimit); gilt bis zum nächsten Zug
    local changed = true
    while changed and moved < LR.UNCROSS_ROUNDS do
        changed = false
        for i = 1, #order - 3 do
            for j = i + 2, #order - 1 do
                if tick then tick(1) end
                local key = order[i] .. ":" .. order[i + 1] .. ":" .. order[j] .. ":" .. order[j + 1]
                if not tried[key] and LegsCross(stations, order, i, j) then
                    local cand = {}
                    for k, v in ipairs(order) do cand[k] = v end
                    local lo, hi = i + 1, j
                    while lo < hi do
                        cand[lo], cand[hi] = cand[hi], cand[lo]
                        lo, hi = lo + 1, hi - 1
                    end
                    if tick then tick(3 * #cand) end     -- Kopie, Vorrang, Zeit
                    local ok = Valid(cand, after)
                    local w = ok and LR.Walk(stations, cand, dist, ctx) or nil
                    -- nur kürzer (mit Rundgängen ist das nicht mehr selbstverständlich, Review vom 22.11.2026)
                    if w and w.total < walk.total - 1e-9 and Greys(w) <= grey and not TimedLater(cand, w, timed)
                        and not HeldWorse(stations, cand, ctx, held, w.cost) then
                        for k, v in ipairs(cand) do order[k] = v end
                        walk, grey, moved, changed = w, Greys(w), moved + 1, true
                        timed = TimedArrivals(stations, order, w)
                        held = HeldState(stations, order, ctx, w.cost)
                        tried = {}      -- die Reihenfolge rundherum ist neu: gescheiterte Paare dürfen wieder
                        break
                    end
                    tried[key] = true
                end
            end
            if changed then break end
        end
    end
    return moved
end

--[[
    Allein nicht zuerst (Spieltest vom 20.11.2026): steht am Anfang der Route eine Quest, die nicht zuerst kommen soll
    (LR.Held: first – orange, rot, Elite, Gruppe, Dungeon ohne Gruppe), und gibt es eine andere, die zuerst kommen darf,
    kommt die Quest mit allen Stationen als Block an die günstigste Stelle hinter der ersten Station einer solchen Quest
    (Bewertung LR.Cost; der Vorrang bleibt, weil der Block alle Stationen der Quest in ihrer Folge enthält). Gilt auch
    für Händler- und Sammel-Schritte dazwischen (LR.Insert). only (freiwillig): nur diese Quest – beim Einfügen einer neu
    angenommenen Quest bleibt eine schon geplante, zu der du vielleicht gerade läufst, wo sie ist (Fund 2 des
    code-reviewers vom 20.11.2026). tick (freiwillig): je Bewertung → Zahl der Verschiebungen
]]
function LR.HoldBack(stations, order, dist, ctx, tick, only)
    local moved = 0
    local function FirstQuest(pred)
        for pos = 2, #order do
            local q = stations[order[pos]].quest
            if q and pred(q) then return pos, q end
        end
        return nil
    end
    local function Any() return true end
    local function May(q) return not LR.Held(q, ctx).first end
    for _ = 1, #order do
        local _, q = FirstQuest(Any)
        if not q or May(q) or (only and q.id ~= only) or not FirstQuest(May) then break end
        local block = TakeBlock(stations, order, q.id)
        PutBlock(order, block, (BestSpot(stations, order, block, dist, ctx, FirstQuest(May) + 1, false, tick)))
        moved = moved + 1
    end
    return moved
end

-- Hat ein Halt mehrerer Quests (Dungeon-Halt, P3-ezQuest-02: Teile in s.parts, s.quests ab zwei Quests) außer questID
-- noch Teile einer anderen Quest? → true | false
local function SharedWith(s, questID)
    if not (s.kind == "obj" and s.quests and s.parts) then return false end
    for _, part in ipairs(s.parts) do
        if part.quest and part.quest.id ~= questID then return true end
    end
    return false
end

-- Alle Stationen einer Quest aus order nehmen. Ein Halt mehrerer Quests verliert nur ihre Teile (LR.SyncParts) und bleibt
-- für die übrigen stehen – wie LR.DropQuest auf Schritt-Ebene. Befund P2-ezQuest-R1-1 (Nachbesserung vom 15.12.2026):
-- vorher fiel der gemeinsame Dungeon-Halt (s.quest = die erste Quest) mit der ersten Quest ganz heraus, und die Abgabe
-- der zweiten blieb ohne ihre Ziele in der Route; fiel die zweite heraus, blieben ihre Teile im Halt stehen.
local function RemoveQuest(order, stations, questID)
    for pos = #order, 2, -1 do
        local s = stations[order[pos]]
        if SharedWith(s, questID) then
            for k = #s.parts, 1, -1 do
                if s.parts[k].quest.id == questID then table.remove(s.parts, k) end
            end
            LR.SyncParts(s)
        elseif s.quest and s.quest.id == questID then
            table.remove(order, pos)
        end
    end
end

-- Gehört Station o ganz zu den Quests in ids ([questID] = true)? Ein Halt mehrerer Quests nur, wenn alle seine Teile
-- dazugehören – sonst bleibt er für die übrigen stehen → true | false
local function AllOf(o, ids)
    if o.kind == "obj" and o.quests and o.parts then
        for _, part in ipairs(o.parts) do
            if not (part.quest and ids[part.quest.id]) then return false end
        end
        return true
    end
    return (o.quest and ids[o.quest.id]) and true or false
end

-- Reihenfolge ohne die Stationen der Quests ids (für die Mehrzeit bei „lohnt nicht“) → Liste der Indizes
local function OrderWithout(stations, order, ids)
    local without = {}
    for _, idx in ipairs(order) do
        if not AllOf(stations[idx], ids) then without[#without + 1] = idx end
    end
    return without
end

--[[
    „wird grau“ und „lohnt nicht“: Quests mit Grund aus der Reihenfolge nehmen (der Vorrang bleibt gültig); tick
    (freiwillig): je Bewertung. „Lohnt nicht“ (EP je Mehrzeit unter LR.WORTH des Mittels) gilt seit der Entscheidung des
    Nutzers vom 14.12.2026 (P3-ezQuest-08, „Nein, alle drin (Empfohlen)“) nur bei „Erfahrung je Zeit“ (routeOrder "xp"):
    bei „Quests je Weg“ zählt jede Quest, eine mit wenig EP steht nur hinten. Zwei Durchgänge:
      1. je Quest ihre Mehrzeit; ein Halt, den sie mit anderen Quests teilt (Dungeon-Halt), bleibt darin stehen – seine
         Dauer kostet sie allein nicht (Befund P2-ezQuest-R1-1: vorher rechnete die erste Quest die ganze Dauer zu);
      2. je Halt, der zu Beginn mehreren Quests gehörte, seine übrigen Quests zusammen: Summe ihrer EP gegen die Mehrzeit
         ohne alle ihre Stationen samt Halt. Liegt sie unter der Grenze, fallen alle mit „lohnt nicht“ heraus (e.xp: die
         Summe, e.dungeon: Name des Halts, ab zwei Quests). Ist nach dem ersten Durchgang nur eine übrig, zählt die ganze
         Dauer für sie. Befund P2-ezQuest-R2-1 (Nachbesserung vom 15.12.2026): vorher zählte die Dauer eines gemeinsamen
         Halts für keine Quest, und ein Dungeon mit lauter Quests mit wenig EP blieb immer in der Route.
    Die Grenze (rate) ist in beiden Durchgängen das Mittel der Route vor dem ersten.
]]
function LR.Prune(stations, order, dist, ctx, outside, tick)
    local walk = LR.Walk(stations, order, dist, ctx)
    for questID, level in pairs(walk.grey) do
        for _, s in ipairs(stations) do
            if s.quest and s.quest.id == questID and s.kind == "turnin" then
                outside[#outside + 1] = { quest = s.quest, reason = "grey", level = level, rangeSrc = ctx.rangeSrc }
                break
            end
        end
        RemoveQuest(order, stations, questID)
    end
    walk = LR.Walk(stations, order, dist, ctx)
    if ctx.order ~= "xp" then return walk end
    if walk.total <= 0 or walk.xp <= 0 then return walk end
    local rate = walk.xp / walk.total
    -- Halte mehrerer Quests vor dem ersten Durchgang (danach trägt einer womöglich nur noch eine Quest)
    local halts = {}
    for pos = 2, #order do
        local s = stations[order[pos]]
        if s.kind == "obj" and s.quests and s.parts then halts[#halts + 1] = s end
    end
    -- 1. je Quest (ein gemeinsamer Halt bleibt in der Reihenfolge ohne sie)
    local remove = {}
    for pos = 2, #order do
        local s = stations[order[pos]]
        if s.kind == "turnin" and s.quest.xpSrc ~= "none" then      -- ohne EP-Angabe kein Urteil „lohnt nicht“
            local without = OrderWithout(stations, order, { [s.quest.id] = true })
            local extra = walk.total - select(2, LR.Cost(stations, without, dist, ctx))
            if tick then tick(#without) end
            if extra > 0 and (s.xp or 0) / extra < LR.WORTH * rate then
                remove[#remove + 1] = { quest = s.quest, extra = extra }
            end
        end
    end
    for _, e in ipairs(remove) do
        outside[#outside + 1] = { quest = e.quest, reason = "worth", extra = e.extra }
        RemoveQuest(order, stations, e.quest.id)
    end
    -- 2. je gemeinsamer Halt: seine übrigen Quests zusammen, mit der ganzen Dauer des Halts
    for _, h in ipairs(halts) do
        local here = false
        for pos = 2, #order do if order[pos] == h.i then here = true break end end
        local ids, quests = {}, {}
        for _, part in ipairs(here and h.parts or {}) do
            if part.quest and not ids[part.quest.id] then
                ids[part.quest.id] = true
                quests[#quests + 1] = part.quest
            end
        end
        local xp, turnins, judge = 0, 0, #quests > 0
        for pos = 2, #order do
            local t = stations[order[pos]]
            if t.kind == "turnin" and t.quest and ids[t.quest.id] then
                if t.quest.xpSrc == "none" then judge = false end      -- ohne EP-Angabe kein Urteil
                xp, turnins = xp + (t.xp or 0), turnins + 1
            end
        end
        if judge and turnins == #quests then
            local total = select(2, LR.Cost(stations, order, dist, ctx))
            local without = OrderWithout(stations, order, ids)
            local extra = total - select(2, LR.Cost(stations, without, dist, ctx))
            if tick then tick(#order + #without) end
            if extra > 0 and xp / extra < LR.WORTH * rate then
                local group = #quests > 1
                for _, q in ipairs(quests) do
                    outside[#outside + 1] = { quest = q, reason = "worth", extra = extra, xp = group and xp or nil,
                        dungeon = group and (h.name or "?") or nil }
                end
                for _, q in ipairs(quests) do RemoveQuest(order, stations, q.id) end
            end
        end
    end
    return LR.Walk(stations, order, dist, ctx)
end

---------------------------------------------------------------------------
-- Händlerhalt und Sammel-Abstecher
---------------------------------------------------------------------------

-- Braucht es einen Halt? → "bags" | "repair" | nil, freie Plätze, schlechteste Haltbarkeit (0–1)
function LR.VendorNeed()
    if not ns.Enabled("routeVendor") then return nil end
    local free, total = Core.BagSpace()
    free, total = Num(free), Num(total)
    local D = Core.Durability
    local low = D and type(D.Summary) == "function" and Num(D.Summary().low) or nil
    if low and low < LR.REPAIR_LOW then return "repair", free, low end
    local limit = Num(ns.S and ns.S.routeVendorFree) or 4
    if free and total and total > 0 and free <= limit then return "bags", free, low end
    return nil, free, low
end

--[[
    Händler (bzw. Reparierer) mit Weltlage → Liste, wartet. Besuchte (Core.Npcs, „Ort bei dir gesehen“) und seit der
    Prüfung vom 05.12.2026 (P3-ezQuest-06) auf den Karten maps auch die laut Questie – über ezCores Npcs.List mit
    questie (Core.Sources.Questie.Townsfolk, nur zur Laufzeit gelesen, nichts gespeichert; ein besuchter NPC mit derselben
    ID geht vor). Reihenfolge der Quellen nach Leitlinie 11 (installiertes Addon vor selbst Gesammeltem) wie ezMaps
    Händler-Pfeile; der Stufenplan der Route sah Händler laut Questie für Stufe 3 vor. Die Quelle trägt jeder Halt in src,
    sein Tooltip nennt sie (LR.SourceText). wartet = true, solange Questie eine der Karten noch liest (QUESTIE_TOWNSFOLK
    meldet das Ende, dann prüft LR.CheckVendor neu). Ohne QuestieDB: nur die besuchten wie vorher.
]]
function LR.Vendors(repair, maps)
    local N = Core.Npcs
    if not (N and type(N.List) == "function") then return {}, false end
    local out = {}
    local questie = type(maps) == "table" and #maps > 0 and maps or nil
    local list, pending = N.List({ kind = "vendor", located = true, fits = true, repair = repair or nil, questie = questie })
    for _, e in ipairs(type(list) == "table" and list or {}) do
        local v = { kind = "vendor", map = e.map, x = e.x, y = e.y, name = e.name, repair = e.repair,
            src = e.source == "questie" and "questie" or "own", work = LR.VENDOR_TIME }
        if World(v) then out[#out + 1] = v end
    end
    return out, pending == true
end

-- Karten, deren Händler laut Questie gefragt werden: die Zone des Spielers und die Zonen der Schritte bis zum Halt-Ende
-- stop (die nächste Ziel-Station). Mehr braucht es nicht – ein Halt liegt höchstens „Grenze eines Abstechers“ (0–200
-- Yards) vom Weg, und jede weitere Karte stößt in Questie einen eigenen Lauf an (Gegenprüfung vom 05.12.2026). → Liste
function LR.VendorMaps(steps, from, stop)
    local maps, seen = {}, {}
    local function Add(map)
        map = Num(map)
        if not map then return end
        local zone = ZoneOf(map)
        if zone and not seen[zone] then
            seen[zone] = true
            maps[#maps + 1] = zone
        end
    end
    Add(from and from.map)
    for i = 1, math.min(Num(stop) or #(steps or {}), #(steps or {})) do Add(steps[i].map) end
    return maps
end

-- Passt ein Halt der Zone z zwischen prev und nxt, ohne Hin und Her über Zonengrenzen (Spieltest vom 06.12.2026)? Ja,
-- wenn der Schritt davor oder danach in derselben Zone liegt; unbekannte Zonen zählen nicht dagegen → true | false
function LR.ZoneFits(z, prev, nxt)
    if z == nil then return true end
    local zp, zn = LR.StepZone(prev), LR.StepZone(nxt)
    if zp == z or zn == z then return true end
    return zp == nil and zn == nil
end

-- Steht ein Halt an dieser Stelle unter dem Übersprungenen dieser Sitzung (LR.skippedHalts: per Klick übersprungen bzw.
-- ausgelassen, LR.Skip)? → true | false. Ein Halt, an dem du vorbei bist (LR.DropPassed), steht dort nicht: liegt er
-- später wieder am Weg, kommt er wieder (Fund P1-ezQuest-R1-1 der Gegenprüfung vom 14.12.2026).
function LR.HaltSkipped(h)
    for _, s in ipairs(LR.skippedHalts or {}) do
        if s.kind == h.kind and LR.SamePlace(s, h) then return true end
    end
    return false
end

-- Umweg eines Halts h zwischen prev und nxt (nxt fehlt: am Ende), vom Ausgang eines Rundgangs aus (RouteAreas.lua:
-- LR.LegDist) → Yards (math.huge bzw. NaN: nicht vergleichbar). Dieselbe Rechnung für das Einplanen (LR.AddVendor) und
-- das Vorbeigehen (LR.HaltPassed), damit ein Halt nicht wegfällt und gleich wieder kommt.
function LR.HaltDetour(prev, h, nxt)
    local d = LR.LegDist(prev, h)
    if nxt then d = d + R().WorldDistance(h, nxt) - LR.LegDist(prev, nxt) end
    return d
end

-- Größter Umweg eines optionalen Halts: „Grenze eines Abstechers“ (detourMax), höchstens LR.PICKUP Yards (die Schwelle
-- des Mitnehmens, RouteWay.lua) → Yards
function LR.HaltLimit(detourMax)
    return math.min(Num(detourMax) or 0, Num(LR.PICKUP) or math.huge)
end

--[[
    Halt vor der nächsten Ziel-Station einfügen (kleinster Umweg) → true, Händler, Umweg | false, nächster Händler oder
    nil (keiner auf diesem Kontinent bzw. keiner bekannt), Umweg, Bedarf ("bags" | "repair": dann gilt ein Hinweis,
    LR.VendorHint), Zahl der bekannten Händler überhaupt (auch auf anderen Kontinenten), wartet (Questie liest die Händler
    einer Karte noch), ausgelassen (true: der genannte Händler ist in dieser Sitzung per Klick ausgelassen – ihn nennt der
    Hinweis nur, wenn es keinen anderen gibt, und dann mit diesem Grund; Fund P1-ezQuest-R1-1 der Gegenprüfung vom
    14.12.2026). steps beginnt mit dem nächsten Schritt; from ist der Ort des Spielers.
    Seit dem Spieltest vom 06.12.2026 (Nutzer, wörtlich „scheint es mir so als ob die händler fest eingeplant werden
    anstatt optional WEIL SOGUT WIE auf dem weg liegt“) ist ein Händlerhalt nie ein fester Halt: nur bei Bedarf (volle
    Taschen, niedrige Haltbarkeit – Antwort 4), nur fast am Weg (Umweg höchstens „Grenze eines Abstechers“ und höchstens
    LR.PICKUP Yards, die Schwelle des Mitnehmens, RouteWay.lua; LR.HaltLimit), nur in der Zone des Schritts davor oder
    danach (LR.ZoneFits) und nie an einer Stelle, die in dieser Sitzung per Klick ausgelassen wurde. Er trägt
    optional = true: Markierung und Pfeil führen zum nächsten festen Schritt (LR.Next), liegt er nach deinem Fortschritt
    nicht mehr am Weg, fällt er weg (LR.DropPassed).
]]
-- Stelle vor der nächsten Ziel-Station: Index des ersten Ziels in steps, sonst hinter dem letzten Schritt
function LR.HaltStop(steps)
    for i, s in ipairs(steps) do
        if s.kind == "obj" then return i end
    end
    return #steps + 1
end

-- Bester Platz für einen optionalen Halt aus known (Händler bzw. Lehrer mit Weltlage) zwischen from und steps[stop] →
-- best, bestAt, bestD (kommt in Frage: Zone passt, nicht ausgelassen), any, anyD (der nächste nicht ausgelassene
-- überhaupt), gone, goneD (der nächste per Klick ausgelassene). Eine Rechnung für LR.AddVendor und LR.AddTrainer.
function LR.PlaceHalt(steps, from, known, stop)
    local best, bestAt, bestD, any, anyD, gone, goneD
    for _, v in ipairs(known) do
        v.zone = LR.StepZone(v)
        local skipped = LR.HaltSkipped(v)
        for at = 1, stop do
            local prev = at == 1 and from or steps[at - 1]
            local nxt = steps[at]
            local d = LR.HaltDetour(prev, v, nxt)
            if d < math.huge then
                if skipped then
                    if not goneD or d < goneD then gone, goneD = v, d end
                else
                    if not anyD or d < anyD then any, anyD = v, d end
                    if LR.ZoneFits(v.zone, prev, nxt) and (not bestD or d < bestD) then best, bestAt, bestD = v, at, d end
                end
            end
        end
    end
    return best, bestAt, bestD, any, anyD, gone, goneD
end

function LR.AddVendor(steps, from, detourMax)
    local need = LR.VendorNeed()
    if not need then return false end
    for _, s in ipairs(steps) do if s.kind == "vendor" then return false end end   -- schon ein Halt: kein Hinweis
    local stop = LR.HaltStop(steps)
    local limit = LR.HaltLimit(detourMax)
    local known, pending = LR.Vendors(need == "repair", LR.VendorMaps(steps, from, stop))
    local best, bestAt, bestD, any, anyD, gone, goneD = LR.PlaceHalt(steps, from, known, stop)
    if best and bestD <= limit then
        best.need, best.optional, best.detour = need, true, math.max(0, bestD)
        table.insert(steps, bestAt, best)
        return true, best, bestD
    end
    if best then return false, best, bestD, need, #known, pending end
    if any then return false, any, anyD, need, #known, pending end
    return false, gone, goneD, need, #known, pending, gone ~= nil
end

-- Hinweis statt eines Halts: der nächste Händler liegt zu weit weg, es ist noch keiner bekannt (Fund der Gegenprüfung
-- vom 17.11.2026: vorher blieb die Route dann stumm) oder nur auf anderen Kontinenten (known > 0; Fund 9 des
-- code-reviewers vor dem Merge: vorher hieß das fälschlich „noch kein Händler bekannt“) → Hinweis oder nil.
-- pending: Questie liest die Händler einer der Karten noch (der Tooltip sagt es; QUESTIE_TOWNSFOLK prüft dann neu).
-- skipped: der genannte Händler ist per Klick ausgelassen (LR.AddVendor) – Zeile und Tooltip sagen das statt „zu weit
-- vom Weg“ (Fund P1-ezQuest-R1-1 der Gegenprüfung vom 14.12.2026).
function LR.VendorHint(vendor, detour, need, known, pending, skipped)
    if not need then return nil end
    pending = pending == true or nil
    if not vendor and (Num(known) or 0) > 0 then return { need = need, elsewhere = true, pending = pending } end
    if not vendor then return { need = need, unknown = true, pending = pending } end
    return { name = vendor.name, yards = detour, need = need, pending = pending, skipped = skipped == true or nil }
end

--[[
    Lehrer am Weg (Prüfung vom 15.12.2026, P4-ezQuest-02; Entscheidung des Nutzers „Alle nach Empfehlung (Empfohlen)“:
    wie der Händlerhalt optional, nur fast am Weg, mit eigenem Schalter routeTrainer, ab Werk an). Warten beim
    Klassenlehrer neue Ränge (ezCores eine Rechnung Core.Spells.Waiting, dieselbe Zahl wie ezPanel und ezMerchant), plant
    die Route einen Klassenlehrer deiner Klasse ein – besucht oder laut Questie (Core.Npcs.List wie beim Händler) – nach
    denselben Regeln wie den Händler: optional, Umweg höchstens LR.HaltLimit, nur in der Zone der Nachbarn, nie ein per
    Klick ausgelassener (LR.PlaceHalt). Ohne bekannten Lehrer am Weg gibt es keinen Halt und keinen Hinweis (ezPanels
    Erfahrungs-Baustein nennt die Ränge und führt zum nächsten Lehrer).
    Weg fällt er, sobald nichts mehr wartet (SPELLS_KNOWN_CHANGED, SPELLS_TRAINER_CHANGED) oder du bei einem Klassenlehrer
    warst (NPCS_CHANGED mit Lehrer der Art „class“): bis zur nächsten Stufe plant die Route dann keinen mehr ein – auch
    wenn das Gold nicht für alles reichte (LR.trainerVisited, nur im Arbeitsspeicher). Mit der nächsten Stufe
    (PLAYER_LEVEL_UP) prüft sie neu.
      LR.TrainerNeed()   → Anzahl, Kosten (nil: vor dem ersten Lehrerbesuch unbekannt), Quelle ("trainer" | "book") | nil
      LR.Trainers(maps)  → Lehrer deiner Klasse mit Weltlage { kind = "trainer", map, x, y, name, src, work }, wartet
      LR.AddTrainer(steps, from, detourMax) → true, Lehrer, Umweg | false
      LR.CheckTrainer()  → unterwegs: Halt einfügen bzw. entfernen, ohne neu zu rechnen
]]
LR.trainerVisited = nil     -- Stufe, auf der du zuletzt bei einem Klassenlehrer warst (diese Sitzung)

function LR.TrainerNeed()
    if not ns.Enabled("routeTrainer") then return nil end
    local S = Core.Spells
    if not (S and type(S.Waiting) == "function") then return nil end
    local level = Num(Core.PlayerLevel and Core.PlayerLevel())
    if level and LR.trainerVisited == level then return nil end
    local ok, count, cost, source = pcall(S.Waiting, level)
    count = ok and Num(count) or nil
    if not count or count <= 0 then return nil end
    return count, Num(cost), source
end

function LR.Trainers(maps)
    local N = Core.Npcs
    if not (N and type(N.List) == "function") then return {}, false end
    local out = {}
    local questie = type(maps) == "table" and #maps > 0 and maps or nil
    local list, pending = N.List({ kind = "trainer", trainer = "class", located = true, fits = true, questie = questie })
    for _, e in ipairs(type(list) == "table" and list or {}) do
        local t = { kind = "trainer", map = e.map, x = e.x, y = e.y, name = e.name,
            src = e.source == "questie" and "questie" or "own", work = LR.TRAINER_TIME }
        if World(t) then out[#out + 1] = t end
    end
    return out, pending == true
end

function LR.AddTrainer(steps, from, detourMax)
    local count, cost, source = LR.TrainerNeed()
    if not count then return false end
    for _, s in ipairs(steps) do if s.kind == "trainer" then return false end end
    local stop = LR.HaltStop(steps)
    local known = LR.Trainers(LR.VendorMaps(steps, from, stop))
    local best, bestAt, bestD = LR.PlaceHalt(steps, from, known, stop)
    if best and bestD <= LR.HaltLimit(detourMax) then
        best.optional, best.detour = true, math.max(0, bestD)
        best.ranks, best.cost, best.ranksSrc = count, cost, source
        table.insert(steps, bestAt, best)
        return true, best, bestD
    end
    return false
end

-- Sammelberufe des Charakters mit Rang samt Bonus → { { kind = "herb" | "ore", rank, prof } … } (Antwort 5: Haken und
-- Abstecher nur mit Beruf)
function LR.GatherKinds()
    local G = Core.Gathering
    local out = {}
    if not (G and type(G.OwnRank) == "function") then return out end
    for _, kind in ipairs({ "herb", "ore" }) do
        local rank = Num(G.OwnRank(kind, true))
        if rank then out[#out + 1] = { kind = kind, rank = rank, prof = G.PROFESSION_KEYS and G.PROFESSION_KEYS[kind] } end
    end
    return out
end

function LR.HasGather() return #LR.GatherKinds() > 0 end

-- Sammel-Abstecher zwischen zwei Schritten (je Abschnitt höchstens einer, insgesamt LR.GATHER_MAX) → Zahl
function LR.AddGather(steps, from, zone, detourMax)
    if not ns.Enabled("routeGather") then return 0 end
    local G = Core.Gathering
    local kinds = LR.GatherKinds()
    if #kinds == 0 or not (G and type(G.Nodes) == "function") then return 0 end
    local nodes = {}
    for _, k in ipairs(kinds) do
        for _, node in ipairs(G.Nodes(zone, { kind = k.kind, skill = k.rank }) or {}) do
            if (Num(node.cnt) or 0) >= LR.GATHER_MIN_CNT then
                local n = { kind = "gather", gather = k.kind, prof = k.prof, map = zone, x = node.x, y = node.y,
                    id = node.id, cnt = node.cnt, src = "own", work = LR.GATHER_TIME, zone = zone }
                -- Name des Objekts, wie ezCore ihn bei dir gemerkt hat (Core.DB.Text wie ezMaps Sammel-Fundorte);
                -- vorher fragte ezQuest ein Core.Discovery.ObjectName, das es nicht gibt (Fund der Gegenprüfung)
                local DB = Core.DB
                n.name = DB and type(DB.Text) == "function" and Plain((DB.Text("obj", node.id))) or nil
                if World(n) then nodes[#nodes + 1] = n end
            end
        end
    end
    if #nodes == 0 then return 0 end
    local dist = R().WorldDistance
    local inserts, used = {}, {}
    for at = 1, #steps do
        local prev, nxt = at == 1 and from or steps[at - 1], steps[at]
        -- nur in der Zone des Schritts davor oder danach: kein Abstecher zurück in deine Zone zwischen Abgaben anderswo
        -- (Spieltest vom 06.12.2026, „Zone zuerst“)
        if nxt.kind ~= "gather" and prev.kind ~= "gather" and LR.ZoneFits(zone, prev, nxt) then
            local best, bestD
            for i, n in ipairs(nodes) do
                if not used[i] then
                    -- vom Ausgang eines Rundgangs aus (RouteAreas.lua: LR.LegDist)
                    local d = LR.LegDist(prev, n) + dist(n, nxt) - LR.LegDist(prev, nxt)
                    if d < math.huge and d <= detourMax and (not bestD or d < bestD) then best, bestD = i, d end
                end
            end
            if best then
                used[best] = true
                inserts[#inserts + 1] = { at = at, node = nodes[best], detour = bestD }
            end
        end
    end
    table.sort(inserts, function(a, b) return a.detour < b.detour end)
    local chosen = {}
    for i = 1, math.min(#inserts, LR.GATHER_MAX) do chosen[#chosen + 1] = inserts[i] end
    table.sort(chosen, function(a, b) return a.at > b.at end)
    for _, e in ipairs(chosen) do
        e.node.detour = e.detour
        table.insert(steps, e.at, e.node)
    end
    return #chosen
end

---------------------------------------------------------------------------
-- Rechnen
---------------------------------------------------------------------------

-- Dieselbe Abgabe-Stelle? Beim selben Namen bis LR.SAME_NPC Yards; ohne Namen (Ort laut Spiel ohne Questie) nur am
-- selben Punkt (LR.SAME_SPOT) – zwei Namen ohne Angabe könnten verschiedene NPCs nebeneinander sein
local function SameStop(a, b)
    if a.name or b.name then return a.name ~= nil and a.name == b.name and R().WorldDistance(a, b) <= LR.SAME_NPC end
    return R().WorldDistance(a, b) <= LR.SAME_SPOT
end

-- Abgaben direkt hintereinander beim selben NPC werden ein Schritt – auch schon gebündelte Schritte, die nach einer
-- Änderung der Route (Einfügen, Abgabe, Überspringen) nebeneinander stehen (Fund 6 des code-reviewers vor dem Merge)
local function Bundle(steps)
    local out = {}
    for _, s in ipairs(steps) do
        if s.kind == "turnin" and not s.quests then s.quests = { s.quest } end
        local last = out[#out]
        if s.kind == "turnin" and last and last.kind == "turnin" and SameStop(last, s) then
            for _, q in ipairs(s.quests) do last.quests[#last.quests + 1] = q end
            last.xp = (last.xp or 0) + (s.xp or 0)
        else
            out[#out + 1] = s
        end
    end
    return out
end

-- Quests eines Schritts: alle einer gebündelten Abgabe, sonst die eine (Händler und Sammel-Stelle: keine)
function LR.QuestsOf(s)
    if s.quests then return s.quests end
    return s.quest and { s.quest } or {}
end

-- Quests mit offenem Teilziel in einem Ziel-Schritt → { [questID] = true } (auch ein gemeinsamer Rundgang, LR.JoinAreas)
function LR.OpenQuestsOf(s)
    local out = {}
    if type(s) ~= "table" or s.kind ~= "obj" then return out end
    if s.parts then
        for _, part in ipairs(s.parts) do
            if part.quest and part.quest.id and not (part.obj and part.obj.done) then out[part.quest.id] = true end
        end
    else
        for _, so in ipairs(LR.ObjsOf(s)) do
            local id = so.qid or (s.quest and s.quest.id)
            if id and not so.done then out[id] = true end
        end
    end
    return out
end

--[[
    Abgabe nach den Zielen (Spieltest vom 06.12.2026, Nutzer, wörtlich „anzeige von quest machen und danach dort abgeben
    ist ok in der planung aber erst abgeben und dann machen ist unsinnig“): steht in steps eine Abgabe vor einem Ziel-
    Schritt mit offenem Teilziel derselben Quest, rückt sie direkt hinter dessen letzten – aus einer gebündelten Abgabe
    nur diese Quest (ein eigener Schritt am selben Ort; LR.Retotal bündelt wieder, was danach nebeneinander steht). Die
    Rechnung hält den Vorrang schon ein (Stationen, after, StepsValid); das hier ist die Absicherung nach allem, was die
    Schritte später ändert (Bündeln, Einfügen, gemeinsame Rundgänge). → Zahl der verschobenen Quests
]]
function LR.KeepPrecedence(steps)
    local fixed = 0
    for _ = 1, #steps + 1 do
        local last = {}     -- [questID] = Stelle des letzten Ziel-Schritts mit offenem Teilziel
        for i, s in ipairs(steps) do
            for id in pairs(LR.OpenQuestsOf(s)) do last[id] = i end
        end
        local moved = false
        for i, s in ipairs(steps) do
            if s.kind == "turnin" then
                local late, keep, to = {}, {}, 0
                for _, q in ipairs(LR.QuestsOf(s)) do
                    local at = q.id and last[q.id]
                    if at and at > i then
                        late[#late + 1] = q
                        to = math.max(to, at)
                    else
                        keep[#keep + 1] = q
                    end
                end
                if #late > 0 then
                    local t = s
                    if #keep > 0 then
                        -- gebündelt: nur die Quests mit offenem Ziel dahinter heraus, als eigener Schritt am selben Ort
                        t = {}
                        for k, v in pairs(s) do t[k] = v end
                        local xpKeep, xpLate = 0, 0
                        for _, q in ipairs(keep) do xpKeep = xpKeep + (q.xp or 0) end
                        for _, q in ipairs(late) do xpLate = xpLate + (q.xp or 0) end
                        s.quests, s.quest, s.xp = keep, keep[1], xpKeep
                        t.quests, t.quest, t.xp, t.eta = late, late[1], xpLate, nil
                        table.insert(steps, to + 1, t)
                    else
                        table.remove(steps, i)
                        table.insert(steps, to, t)
                    end
                    fixed, moved = fixed + #late, true
                    break
                end
            end
        end
        if not moved then break end
    end
    return fixed
end

-- Zusammenfassung über die Schritte ab ctx.start: EP, Sekunden, Stufe danach, EP bekannt? (Sammel-Abstecher zählen
-- mit ihrer Zeit; optionale Halte – Händler am Weg, seit dem Spieltest vom 06.12.2026 nie ein fester Halt – nicht)
local function Totals(steps, ctx)
    local stations, order, posOf = { ctx.start }, { 1 }, {}
    for _, s in ipairs(steps) do
        if not s.optional then
            stations[#stations + 1] = s
            order[#order + 1] = #stations
            posOf[s] = #stations
        end
    end
    -- vom Ausgang des vorigen Schritts zum laufenden Nest des nächsten (RouteAreas.lua: LR.Exit, LR.Spot)
    local walk = Walk(stations, order, function(a, b) return R().WorldDistance(LR.Exit(a), LR.Spot(b)) end, ctx, true)
    -- geschätzte Ankunft je Abgabe einer Quest mit Zeitlimit als GetTime()-Zeitpunkt (Tooltip: LR.TimedLines)
    local now = Num(Call(rawget(_G, "GetTime")))
    for _, s in ipairs(steps) do
        s.eta = nil
        if now and s.kind == "turnin" and posOf[s] then
            for _, q in ipairs(LR.QuestsOf(s)) do
                if q.deadline then s.eta = now + (walk.times[posOf[s]] or 0) end
            end
        end
    end
    local known = true
    for _, s in ipairs(steps) do
        for _, q in ipairs(LR.QuestsOf(s)) do
            if q.xpSrc == "none" then known = false end
        end
    end
    return walk.xp, walk.total, walk.level, known
end

--[[
    Zone zuerst (Spieltest vom 06.12.2026, Nutzer, wörtlich „sie geht über zonen hinweg, hin und her, zuerst die quests
    in der zone und nach der letzten gerne in die nächste zone“; vorher seit der Entscheidung des Nutzers vom 21.11.2026
    „Ans Ende, als Randpfeil (Empfohlen)“ nur „Abgaben anderswo ans Ende“). Regel: alle Schritte deiner Zone (ctx.zone)
    vor jedem Schritt einer anderen Zone; eine Zone, die die Route verlassen hat, kommt nicht wieder (LR.ZoneOk).
      LR.ZoneOk(stationen, reihenfolge, zone) → true | false, Stelle des ersten Verstoßes (reihenfolge nil: die Liste
                                    selbst ab Stelle 1, etwa state.steps). Schritte ohne bekannte Zone zählen nicht.
      LR.ZoneLast(stationen, reihenfolge, ctx, dist) → Zahl verschobener Schritte. Hält die Reihenfolge die Regel schon
                                    ein, bleibt sie, wie die Rechnung sie gelegt hat. Sonst: die Schritte deiner Zone in
                                    ihrer Folge von vorher, dann Zone für Zone – als nächste die mit dem nächsten Schritt
                                    vom Ausgang des letzten (Reihenfolge der Zonen nach Weg), in ihr nächster Nachbar, eine
                                    Abgabe erst nach den Zielen ihrer Quest. dist (freiwillig): Abstand wie die Rechnung,
                                    sonst LR.LegDist.
    Bleiben, wo sie sind: Schritte ohne bekannte Zone, und Schritte einer Quest mit Zeitlimit in einer anderen Zone, wenn
    ihre Restzeit unbekannt ist oder ihre Abgabe hinten laut Schätzung zu spät käme – das Zeitlimit geht vor (Review vom
    21.11.2026: eine kürzere Route rechtfertigt kein abgelaufenes Zeitlimit; P3-ezQuest-05). Bricht die neue Folge den
    Vorrang (StepsValid; etwa ein Ziel anderswo vor seiner Abgabe hier), bleibt die Reihenfolge davor. Ziele liegen nach
    Entscheidung 10 ohnehin in deiner Zone, Schritte anderswo sind Abgaben. Ein Schritt anderswo, den LR.ZoneLast neu
    einsortiert und der dabei einen anderen Nachbarn bekommt, verliert „mitgenommen“ (s.pickup aus LR.Pickup, RouteWay.lua):
    sonst nannten Tooltip und Prüfschritt einen Umweg an einer Stelle, an der er nicht mitgenommen wurde (Fund
    P1-ezQuest-R1-4 der Gegenprüfung vom 14.12.2026).
]]
function LR.ZoneOk(stations, order, zone)
    local left, current, other = {}, nil, false
    local first, last = order and 2 or 1, order and #order or #stations
    for pos = first, last do
        local s = order and stations[order[pos]] or stations[pos]
        local z = LR.StepZone(s)
        if z and z ~= current then
            if left[z] or (z == zone and other) then return false, pos end
            if current then left[current] = true end
            current = z
            if z ~= zone then other = true end
        end
    end
    return true
end

-- Neue Folge nach „Zone zuerst“ (LR.ZoneLast): pinned = [Station] = true bleibt bei deiner Zone an ihrer Stelle
local function ZoneBuild(stations, order, zone, pinned, D)
    local out, zones, byZone = { order[1] }, {}, {}
    for pos = 2, #order do
        local idx = order[pos]
        local z = LR.StepZone(stations[idx])
        if z == nil or z == zone or pinned[idx] then
            out[#out + 1] = idx
        else
            if not byZone[z] then
                byZone[z] = {}
                zones[#zones + 1] = z
            end
            local list = byZone[z]
            list[#list + 1] = idx
        end
    end
    -- offene Ziele je Quest unter den Schritten anderswo: ihre Abgabe erst danach
    local open = {}
    for _, z in ipairs(zones) do
        for _, idx in ipairs(byZone[z]) do
            local s = stations[idx]
            if s.kind == "obj" then
                for _, q in ipairs(LR.QuestsOf(s)) do open[q.id] = (open[q.id] or 0) + 1 end
            end
        end
    end
    local function Ready(s)
        if s.kind ~= "turnin" then return true end
        for _, q in ipairs(LR.QuestsOf(s)) do
            if (open[q.id] or 0) > 0 then return false end
        end
        return true
    end
    local function Far(a, b)
        local d = D(a, b)
        if d ~= d then return math.huge end
        return d
    end
    while #zones > 0 do
        -- die nächste Zone nach Weg; gleich weit (oder ohne Lage): die zuerst aufgetretene
        local last = stations[out[#out]]
        local bestK, bestD
        for k, z in ipairs(zones) do
            for _, idx in ipairs(byZone[z]) do
                local s = stations[idx]
                if Ready(s) then
                    local d = Far(last, s)
                    if not bestD or d < bestD then bestK, bestD = k, d end
                end
            end
        end
        local list = byZone[table.remove(zones, bestK or 1)]
        while #list > 0 do
            local cur = stations[out[#out]]
            local pick, pickD
            for k, idx in ipairs(list) do
                local s = stations[idx]
                if Ready(s) then
                    local d = Far(cur, s)
                    if not pickD or d < pickD then pick, pickD = k, d end
                end
            end
            local idx = table.remove(list, pick or 1)
            out[#out + 1] = idx
            local s = stations[idx]
            if s.kind == "obj" then
                for _, q in ipairs(LR.QuestsOf(s)) do open[q.id] = (open[q.id] or 1) - 1 end
            end
        end
    end
    return out
end

function LR.ZoneLast(stations, order, ctx, dist)
    if not (ctx and ctx.zone) or #order < 3 then return 0 end
    if LR.ZoneOk(stations, order, ctx.zone) then return 0 end
    local D = dist or LR.LegDist
    -- Zeitlimit einer Quest im Schritt: "unknown" (Restzeit unbekannt), "known" oder nil (keines)
    local function Timed(s)
        local out
        for _, q in ipairs(LR.QuestsOf(s)) do
            if q.timed then
                local limit = q.deadline and ctx.now and (q.deadline - ctx.now) or q.timeLeft
                if not limit then return "unknown" end
                out = "known"
            end
        end
        return out
    end
    local function Elsewhere(s)
        local z = LR.StepZone(s)
        return z ~= nil and z ~= ctx.zone
    end
    local pinned, known = {}, false
    for pos = 2, #order do
        local s = stations[order[pos]]
        if s and Elsewhere(s) then
            local t = Timed(s)
            if t == "unknown" then pinned[order[pos]] = true elseif t == "known" then known = true end
        end
    end
    local cand = ZoneBuild(stations, order, ctx.zone, pinned, D)
    if known then
        -- käme eine Abgabe mit Zeitlimit hinten zu spät, bleibt sie, wo die Rechnung sie gelegt hat
        local walk = LR.Walk(stations, cand, D, ctx)
        local again = false
        for pos = 2, #cand do
            local s = stations[cand[pos]]
            if Elsewhere(s) and not pinned[cand[pos]] then
                for _, q in ipairs(LR.QuestsOf(s)) do
                    if q.timed and walk.late[q.id] then pinned[cand[pos]], again = true, true end
                end
            end
        end
        if again then cand = ZoneBuild(stations, order, ctx.zone, pinned, D) end
    end
    if not StepsValid(stations, cand) then return 0 end
    -- Nachbarn vorher: wer anderswo neu einsortiert wird und dabei einen anderen Nachbarn bekommt, ist nicht mehr
    -- „mitgenommen“ (Kopf, Fund P1-ezQuest-R1-4)
    local prevOf, nextOf = {}, {}
    for k = 2, #order do prevOf[order[k]], nextOf[order[k]] = order[k - 1], order[k + 1] or false end
    local moved = 0
    for k = 1, #order do
        if order[k] ~= cand[k] then moved = moved + 1 end
        order[k] = cand[k]
    end
    for k = 2, #order do
        local idx = order[k]
        local s = stations[idx]
        if s.pickup and Elsewhere(s) and not pinned[idx]
            and (prevOf[idx] ~= order[k - 1] or nextOf[idx] ~= (order[k + 1] or false)) then
            s.pickup = nil
        end
    end
    return moved
end

-- Ergebnis aus Reihenfolge und Listen → state
local function Finish(stations, order, dist, ctx, outside, sources, tick, after)
    -- Kürzester Rundweg (routeOrder "way", RouteWay.lua): after ist dort der Vorrang des Rundwegs (LR.WayAfter – Ziele der
    -- ersten Runde, dann ihre Abgaben, dann die zweite Runde); schwere Quests stehen schon geschlossen hinten, LR.HoldBack
    -- (Bewertung nach Gewinn × Ankunft) entfällt
    local way = ctx.order == "way"
    LR.Prune(stations, order, dist, ctx, outside, tick)
    if not way then LR.HoldBack(stations, order, dist, ctx, tick) end
    LR.Smooth(stations, order, dist, ctx, after, tick)
    LR.Uncross(stations, order, dist, ctx, after, tick)
    -- Zone zuerst, Zonen danach nach Weg (Spieltest vom 06.12.2026)
    LR.ZoneLast(stations, order, ctx, dist)
    -- Abgaben je Ort sammeln statt zwischendurch zurückzulaufen (Spieltest vom 15.12.2026, RouteWay.lua): danach noch
    -- einmal entkreuzen (die Ziele stehen jetzt ohne die Abstecher nebeneinander) und „Zone zuerst“ absichern; mit dem
    -- Haken aus nur gerechnet, was es sparen würde (Prüfschritt „abgaben“)
    local on = ns.Enabled("routeCollect")
    if LR.Collect(stations, order, dist, ctx, after, tick, not on) > 0 and on then
        LR.Uncross(stations, order, dist, ctx, after, tick)
        LR.ZoneLast(stations, order, ctx, dist)
        local first = ctx.collect
        LR.Collect(stations, order, dist, ctx, after, tick)
        first.moved, first.after, first.afterT = first.moved + ctx.collect.moved, ctx.collect.after, ctx.collect.afterT
        ctx.collect = first
        -- Rundweg: nach dem zweiten Sammeln noch einmal entkreuzen (Prüfung vom 19.12.2026, E2-5)
        if way then LR.Uncross(stations, order, dist, ctx, after, tick) end
    end
    LR.CollectReasons(stations, order, dist, ctx, after, tick)
    -- Rundweg: Grund je Abgabe, die vor dem letzten Ziel der ersten Runde steht (Tooltip, Prüfschritte)
    if way then LR.EarlyReasons(stations, order, dist) end
    local steps = {}
    for pos = 2, #order do steps[#steps + 1] = stations[order[pos]] end
    -- Ziele mehrerer Quests mit sich überschneidenden Nestern: ein Schritt mit gemeinsamem Rundgang (vor dem Bündeln
    -- der Abgaben – dazwischen stehen danach womöglich Abgaben beim selben NPC direkt hintereinander)
    local joined = LR.JoinAreas(steps, ctx, tick)
    -- Rundweg: hat das Zusammenlegen Schritte herausgenommen, die Strecke danach noch einmal entkreuzen – sonst bliebe
    -- eine neue Kreuzung stehen (Prüfung vom 19.12.2026, E2-5 und E3-P4); der Vorrang des Rundwegs bleibt (LR.UncrossSteps)
    if way and joined > 0 then LR.UncrossSteps(steps, ctx, tick) end
    -- Absicherung: keine Abgabe vor einem offenen Ziel ihrer Quest (Spieltest vom 06.12.2026)
    LR.KeepPrecedence(steps)
    steps = Bundle(steps)
    -- orderZone: die Zone, nach der „Zone zuerst“ zuletzt geordnet hat (hier die der Rechnung, nach dem Einfügen einer
    -- Quest die, in der du dann stehst – LR.Insert; für den Prüfschritt „route“, Fund P1-ezQuest-R1-5)
    local result = { steps = steps, outside = outside, t = time(), sources = sources, ctx = ctx, following = false,
        orderZone = ctx.zone }
    local added, vendor, detour, need, known, pending, skipped = LR.AddVendor(steps, ctx.start, ctx.detour)
    if not added then result.vendorHint = LR.VendorHint(vendor, detour, need, known, pending, skipped) end
    LR.AddTrainer(steps, ctx.start, ctx.detour)       -- Lehrer am Weg (P4-ezQuest-02)
    result.gather = LR.AddGather(steps, ctx.start, ctx.zone, ctx.detour)
    -- Flug vor dem ersten Schritt in einer anderen Zone, wenn er Zeit spart (RouteFlight.lua, 24.12.2026)
    if LR.AddFlight then LR.AddFlight(steps, ctx.start, ctx) end
    -- Rundgänge mit den endgültigen Nachbarn: Eintritt von der Seite des vorigen, Austritt zum nächsten Schritt
    LR.Tours(steps, ctx.start, tick)
    result.xp, result.seconds, result.level, result.xpKnown = Totals(steps, ctx)
    table.sort(outside, function(a, b)
        local la, lb = a.quest.level or 0, b.quest.level or 0
        if la ~= lb then return la < lb end
        return a.quest.order < b.quest.order
    end)
    return result
end

-- Die Rechnung selbst (tick zählt Schritte; in Scheiben hält der Auftrag dort an). Kürzester Rundweg (ab Werk seit dem
-- 19.12.2026, routeOrder "way"): LR.Loop in RouteWay.lua – nur die Strecke zählt, Abgaben je Ort gesammelt danach. Quests
-- je Weg (routeOrder "quests"): Anfang durch Einfügen wie ein Navi, nach den Zügen mitnehmen, was am Weg liegt;
-- Erfahrung je Zeit (routeOrder "xp"): Anfang über den nächsten Nachbarn wie vor dem 05.12.2026
function LR.Plan(quests, ctx, client, tick)
    local Route = R()
    local stations, after, outside, sources = LR.Stations(quests, ctx, client, tick)
    -- Abgaben anderswo: nur die nächste Zone (24.12.2026); gemerkt für eine unterwegs eingefügte Quest (LR.Insert)
    local _, far = LR.NearestZoneOnly(stations, after, outside, ctx)
    ctx.farZone = far
    local dist = LR.DistanceTable(stations, tick)
    if ctx.order == "way" then
        local order, wayAfter = LR.Loop(stations, after, dist, ctx, tick)
        return Finish(stations, order, dist, ctx, outside, sources, tick, wayAfter)
    end
    local opts = { dist = dist, after = after, rounds = LR.ROUNDS }
    opts.cost = function(order) return (LR.Cost(stations, order, dist, ctx)) end
    local byQuests = ctx.order ~= "xp"
    local order
    if byQuests then
        order = LR.Insertion(stations, opts, tick)
    else
        order = Route.Nearest(stations, nil, nil, 1, tick, opts)
    end
    if #order > 2 then
        Route.TwoOpt(stations, order, nil, nil, false, tick, opts)
        Route.Relocate(stations, order, opts, tick)
        LR.PullForward(stations, order, dist, ctx, tick)
        LR.PushBack(stations, order, dist, ctx, tick)
        if byQuests then LR.Pickup(stations, order, dist, ctx, after, tick) end
    end
    return Finish(stations, order, dist, ctx, outside, sources, tick, after)
end

-- Übersprungenes dieser Sitzung (LR.Skip): Quest-IDs bzw. Halte (Händler, Sammel-Stelle) samt Ort. Eine Rechnung ohne
-- Klick (auto: Öffnen der Karte nach dem Laufen, Zonenwechsel, geänderte Einstellung) lässt sie draußen, die Quest
-- steht weiter mit Grund „übersprungen“ unter „Nicht in der Route“; „Route berechnen“ per Klick und LR.Clear leeren
-- die Liste. Nur im Arbeitsspeicher. Halte, an denen du vorbei bist (LR.DropPassed), stehen nicht darin.
LR.skipped, LR.skippedHalts = {}, {}

-- Halte ohne Quest: Händler, Lehrer, Sammel-Stelle (per Klick übersprungen, LR.Skip)
local HALT_KINDS = { vendor = true, trainer = true, gather = true, flight = true }

-- Übersprungene Halte aus den Schritten nehmen (nach der Rechnung; Händler, Lehrer und Sammel-Abstecher fügt sie neu
-- ein) → Zahl
function LR.DropSkippedHalts(steps)
    local n = 0
    for i = #steps, 1, -1 do
        local s = steps[i]
        if HALT_KINDS[s.kind] then
            for _, h in ipairs(LR.skippedHalts) do
                if h.kind == s.kind and LR.SamePlace(h, s) then
                    table.remove(steps, i)
                    n = n + 1
                    break
                end
            end
        end
    end
    return n
end

-- Route berechnen (verbose: Ergebnis im Chat; auto: ohne Klick – eine Rechnung in Scheiben hält dann im Kampf an) →
-- true | false, Grund ("off", "position", "noQuestLog", "nocore", "running"). Die Route merkt sich Zeitpunkt (at,
-- Core.Now), Art (auto) und Rechenzeit (ms, debugprofilestop; bei Scheiben die Summe der Scheiben) – nur im
-- Arbeitsspeicher, für die Zeile „… berechnet“ im Menü und /ezq status.
function LR.Compute(verbose, auto)
    if not ns.Enabled("levelRoute") then return false, "off" end
    if verbose then LR.autoHeld = false end     -- der Klick holt das automatische Rechnen nach „Route verwerfen“ zurück
    -- ohne Klick keine Arbeit im Kampf, auch nicht auf dem sofortigen Weg (Neurechnen nach einem Abbruch bzw. einer
    -- geänderten Einstellung; Fund der Gegenprüfung vom 18.11.2026): nach dem Kampf nachholen, nur der letzte Wunsch
    if auto and Core.InCombat() then
        ns.AfterCombat(function() ns.Try("LevelRouteRecalc", LR.AfterFight) end, "levelRouteRecalc")
        return false, "combat"
    end
    local Route = R()
    if not (Route and type(Route.Relocate) == "function" and type(Route.WorldDistance) == "function") then
        if verbose then ns.Print(L.ROUTE_NOCORE) end
        return false, "nocore"
    end
    local ctx, why = LR.Context()
    if not ctx then
        if verbose then ns.Print(L.ROUTE_NO_POSITION) end
        return false, why
    end
    local quests, err = LR.ReadLog()
    if not quests then return false, err end
    if verbose then LR.skipped, LR.skippedHalts = {}, {} end     -- per Klick: Übersprungenes wieder hinein
    local held = {}
    if auto and next(LR.skipped) then
        local kept = {}
        for _, q in ipairs(quests) do
            if LR.skipped[q.id] then held[#held + 1] = { quest = q, reason = "skipped" } else kept[#kept + 1] = q end
        end
        quests = kept
    end
    local clock = rawget(_G, "debugprofilestop")
    local spentMs = 0
    local function Measure(t0) if t0 then spentMs = spentMs + math.max(0, clock() - t0) end end
    local t0 = type(clock) == "function" and clock() or nil
    local client = LR.ClientPlaces(ctx.zone)
    LR.Cancel()
    LR.zoneDirty = false        -- diese Rechnung liest deine jetzige Zone (ctx); ein Wechsel danach merkt LR.OnNewPlace
    local function Done(result, pending)
        local following = state and state.following
        local marked, chosen = state and state.marked, state and state.chosen
        local markedNest = state and state.markedNest
        -- ein begonnener Rundgang geht weiter, statt an deinem Ort von vorn zu beginnen (RouteAreas.lua)
        ns.Try("LevelRouteKeep", LR.KeepWalks, state and state.steps, result.steps)
        state = result
        state.following = following or false
        state.at, state.auto, state.ms = Core.Now(), auto and true or false, t0 and spentMs or nil
        state.slices = pending and pending.steps or 0
        for _, e in ipairs(held) do state.outside[#state.outside + 1] = e end
        if auto and #LR.skippedHalts > 0 then LR.DropSkippedHalts(state.steps) end
        -- eine Rechnung, die vor dem Abheben begann und auf dem Flug endet: ihr Flug-Halt ist schon erledigt
        if LR.OnTaxi() then
            for i = #state.steps, 1, -1 do
                if state.steps[i].kind == "flight" then table.remove(state.steps, i) end
            end
        end
        -- Fund des 2. Reviews der Leveling-Route (17.11.2026): Markierung und ein per Klick gewählter Schritt gehören
        -- einem Schritt der alten Route – ein Schritt der neuen am selben Ort übernimmt beide (LR.SamePlace); sonst
        -- rückte LR.Follow die Markierung nach dem Neurechnen auf Schritt 1, und der gewählte Schritt ginge verloren
        if marked then
            for _, s in ipairs(state.steps) do
                if LR.SamePlace(s, marked) then
                    state.marked, state.chosen = s, chosen
                    -- die Markierung steht schon dort, wenn auch das laufende Nest dasselbe ist (RouteAreas.lua)
                    if LR.SamePlace(LR.Spot(s), markedNest) then state.markedNest = LR.Spot(s) end
                    break
                end
            end
        end
        -- Rechnung in Scheiben: was sich seit dem Lesen des Questlogs getan hat, nachholen – abgegebene bzw. abgebrochene
        -- Quests heraus, neu angenommene einfügen, erfüllte Teilziele weg (Fund 7 des code-reviewers vor dem Merge;
        -- vorher landete eine neue Quest in der alten Route, und das Ergebnis ersetzte sie). Eingefügt wird nur, was
        -- noch im Questlog steht: sonst entstünde aus den Orten laut Questie ein Schritt für eine Quest, die schon wieder
        -- weg ist, und nichts nähme ihn heraus (Fund der Gegenprüfung vom 17.11.2026). Ohne Auskunft des Clients
        -- entscheidet JobDrop; so fällt auch ein Abbruch heraus, dessen QUEST_REMOVED erst nach der Rechnung entschieden
        -- würde (LR.REMOVED_WAIT).
        if pending then
            for _, id in ipairs(pending.drop) do LR.DropQuest(id) end
            for _, id in ipairs(pending.add) do
                if not (ns.QuestId and ns.QuestId.InLog(id) == false) then LR.Insert(id, true) end
            end
            LR.OnLogUpdate(true)
        end
        LR.Changed()
        if verbose then ns.Print(LR.Summary()) end
        if auto and #state.steps == 0 then LR.EmptyRetry() end
        -- Zonenwechsel während der Rechnung in Scheiben (LR.OnNewPlace hat ihn nur gemerkt): die Route gilt für die Zone
        -- beim Start; bist du jetzt woanders, einmal neu (Fund der Gegenprüfung vom 18.11.2026)
        if LR.zoneDirty then
            LR.zoneDirty = false
            if LR.AutoWanted() and LR.ZoneMoved() then LR.AutoSchedule(nil, true) end
        end
        -- angenommen, abgegeben oder Teilziel erfüllt, während in Scheiben gerechnet wurde (LR.Refresh bzw. LR.AutoRun
        -- haben es nur gemerkt): das Nachholen oben rückt nur weiter und fügt ein – die Neurechnung von deinem Ort aus
        -- kommt jetzt, LR.REFRESH_DELAY Sekunden später (Review vom 05.12.2026; vorher ging sie still verloren)
        if LR.refreshDirty then
            LR.refreshDirty = false
            LR.Refresh()
        end
    end
    -- kleine Mengen sofort (das offene Menü zeigt das Ergebnis gleich), große in Scheiben; gezählt werden die Stationen
    -- höchstens (Abgabe und offene Teilziele je Quest), nicht die Quests samt erfüllter Ziele (Fund 4)
    local open = 0
    for _, q in ipairs(quests) do
        open = open + 1
        if not q.complete then
            for _, o in ipairs(q.objectives) do if not o.done then open = open + 1 end end
        end
    end
    if open <= LR.SYNC_MAX then
        local result = LR.Plan(quests, ctx, client)
        Measure(t0)
        Done(result)
        return true
    end
    Measure(t0)
    local current = { steps = 0, drop = {}, add = {}, auto = auto and true or false }
    job = current
    local spent = 0
    local co = coroutine.create(function()
        return LR.Plan(quests, ctx, client, function(n)
            spent = spent + (n or 1)
            if spent >= LR.SLICE then
                spent = 0
                current.steps = current.steps + 1
                coroutine.yield()
            end
        end)
    end)
    local function Step()
        if job ~= current then return end
        -- ohne Klick keine Arbeit im Kampf: die nächste Scheibe erst danach (ezCores Reihe, nur der letzte Wunsch)
        if current.auto and Core.InCombat() then
            ns.AfterCombat(function() C_Timer.After(0, Step) end, "levelRouteSlice")
            return
        end
        local s0 = t0 and clock() or nil
        local ok, result = coroutine.resume(co)
        Measure(s0)
        if not ok then
            job = nil
            Core.Error("ezQuest", result, "LevelRoute.Compute")
            return
        end
        if coroutine.status(co) == "dead" then
            job = nil
            Done(result, current)
            return
        end
        C_Timer.After(0, Step)
    end
    Step()
    -- „wird berechnet“ nur, wenn die erste Scheibe nicht schon gereicht hat (sonst stünde es direkt vor dem Ergebnis)
    if verbose and job == current then ns.Print(L.ROUTE_STARTED) end
    return true
end

-- Laufende Rechnung in Scheiben abbrechen; ein dabei gemerkter Wunsch nach Neurechnung (LR.refreshDirty) entfällt mit
-- ihr – eine neue Rechnung liest Questlog und Ort ohnehin frisch, „Abbrechen“ und „Route verwerfen“ wollen keine
function LR.Cancel()
    local had = job ~= nil
    job = nil
    LR.refreshDirty = false
    return had
end

-- Knopf „Abbrechen“ im Menü: eine Rechnung ohne Klick abbrechen hält das automatische Rechnen an wie „Route
-- verwerfen“ – sonst startete die nächste angenommene Quest sie gleich wieder (Fund der Gegenprüfung vom 18.11.2026)
function LR.CancelClick()
    if job and job.auto then LR.autoHeld = true end
    return LR.Cancel()
end

-- Nach dem Kampf: das im Kampf aufgeschobene Neurechnen ohne Klick (LR.Compute) – nur, wenn die Route noch steht;
-- ohne Route entscheidet LR.AutoSchedule (Schalter, „Route verwerfen“)
function LR.AfterFight()
    if state then return LR.Compute(false, true) end
    return LR.AutoSchedule()
end

---------------------------------------------------------------------------
-- Ohne Klick rechnen (Wunsch des Nutzers vom 18.11.2026, Schalter routeAuto)
---------------------------------------------------------------------------

-- Rechnet ezQuest die Route gerade von selbst? Aus mit dem Haupt-Schalter, mit dem Schalter routeAuto und nach
-- „Route verwerfen“ (LR.autoHeld, bis zum nächsten Klick auf „Route berechnen“ bzw. /reload)
function LR.AutoWanted()
    return ns.Enabled("levelRoute") and ns.Enabled("routeAuto") and not LR.autoHeld
end

-- Bekommt der Charakter keine Erfahrung (Höchststufe, beim Lehrer ausgeschaltet, Stufengrenze eines Probe-Kontos;
-- Core.XPBlocked)? Dann rechnet die Route nicht von selbst – sie ordnet nach Erfahrung je Weg (Fund der Gegenprüfung
-- vom 18.11.2026). „unknown“ (Werte gesperrt bzw. noch nicht da) sperrt nicht: lieber eine Route als keine.
function LR.NoXP()
    return LR.XPBlockReason() ~= nil
end

-- Warum der Charakter keine Erfahrung bekommt (Core.XPBlocked) → "max" | "capped" | "disabled" | nil („unknown“ zählt
-- nicht). Dafür zeigt die Route „keine EP (Höchststufe)“ statt „EP unbekannt“ (P3-ezQuest-01, 15.12.2026: Core.QuestXP
-- macht aus 0 EP „unbekannt“, weil 0 auch „noch nicht geladen“ heißen kann – auf der Höchststufe stand darum „EP
-- unbekannt“)
LR.XP_BLOCKED = { max = "ROUTE_XP_BLOCKED_MAX", capped = "ROUTE_XP_BLOCKED_CAPPED", disabled = "ROUTE_XP_BLOCKED_DISABLED" }
function LR.XPBlockReason()
    if type(Core.XPBlocked) ~= "function" then return nil end
    local blocked, why = Core.XPBlocked()
    if blocked == true and LR.XP_BLOCKED[why] then return why end
    return nil
end

-- „keine EP (Höchststufe)“ bzw. nil, wenn der Charakter Erfahrung bekommt
function LR.XPBlockedText()
    local why = LR.XPBlockReason()
    return why and L[LR.XP_BLOCKED[why]] or nil
end

-- Eine Route ohne Klick ohne einen einzigen Schritt (alle Quests anderswo bzw. ihre Orte noch nicht bereit) gilt für
-- das automatische Rechnen als „keine Route“: sonst bliebe „Leveling-Route (0 Schritte)“ stehen und nichts rechnete
-- neu (Fund der Gegenprüfung vom 18.11.2026). Neu gerechnet wird beim Zonenwechsel, nach einem Ladebildschirm und
-- einmal je Sitzung LR.AUTO_EMPTY_RETRY Sekunden später – nicht bei jedem QUEST_LOG_UPDATE (das wäre Dauerarbeit).
function LR.EmptyAuto()
    return state ~= nil and state.auto == true and #state.steps == 0 and not job
end

function LR.EmptyRetry()
    if emptyRetried or not LR.AutoWanted() then return false end
    emptyRetried = true
    C_Timer.After(LR.AUTO_EMPTY_RETRY, function()
        if LR.EmptyAuto() then LR.AutoSchedule(0) end
    end)
    return true
end

-- Steht die Route für eine andere Zone, als du jetzt bist? (Zone beim Rechnen: state.ctx.zone; dein Ort unbekannt –
-- Instanz, Ladebildschirm –: nein, dann bleibt die Route stehen)
function LR.ZoneMoved()
    if not (state and state.ctx and state.ctx.zone) then return false end
    local map = Core.PlayerPosition()
    if not map then return false end
    return ZoneOf(map) ~= state.ctx.zone
end

-- Zonenwechsel bzw. Ladebildschirm: eine leere Route ohne Klick neu, sonst der Versuch, der am Ort scheiterte. Seit der
-- Entscheidung des Nutzers vom 18.11.2026 („ja“ auf „Soll eine schon berechnete Route beim Zonenwechsel neu rechnen?“)
-- rechnet auch eine bestehende Route neu, wenn du jetzt in einer anderen Zone bist als beim Rechnen – mit dem Schalter
-- „Route automatisch berechnen“ (routeAuto), gedrosselt wie jede Rechnung ohne Klick (LR.AUTO_BUNDLE, LR.AUTO_GAP),
-- nie im Kampf (danach über ns.AfterCombat), ohne Chat. Die Route gilt nur für ihre Zone (Entscheidung 10).
-- Läuft gerade eine Rechnung in Scheiben, merkt sich ezQuest den Wechsel und holt ihn an ihrem Ende nach (Done in
-- LR.Compute); auf einem Flug wird nicht für jede überflogene Zone gerechnet, sondern nach der Landung einmal
-- (LR.AfterTaxi; beides Funde der Gegenprüfung vom 18.11.2026).
function LR.OnNewPlace()
    if LR.OnTaxi() then
        LR.taxiWait = true
        LR.DropFlights()
        return false
    end
    LR.taxiWait = false
    if job then LR.zoneDirty = true end
    if LR.EmptyAuto() then return LR.AutoSchedule() end
    if state and not job and LR.AutoWanted() and LR.ZoneMoved() then return LR.AutoSchedule(nil, true) end
    return LR.AutoNudge(true)
end

-- Sitzt du auf einem Flugtier (UnitOnTaxi)? Gesperrt oder unbekannt gilt als nein – lieber eine Route als keine
function LR.OnTaxi() return LR.PlayerFlag("UnitOnTaxi") end

-- Ja/Nein-Abfrage des Clients zu dir (geheim oder unbekannt: nein) → true | false
function LR.PlayerFlag(name)
    local fn = rawget(_G, name)
    if type(fn) ~= "function" then return false end
    local raw = fn("player")
    if Core.IsSecret(raw) then return false end
    return Core.Bool(raw, false) == true
end

LR.TAXI_RETRY = 1           -- Sekunden: nach PLAYER_CONTROL_GAINED so oft nachsehen, ob der Flug vorbei ist
LR.TAXI_TRIES = 5           -- höchstens so oft (UnitOnTaxi meldet kurz nach der Landung noch „wahr“, siehe ezMap/Flights.lua)

-- Nach der Landung (PLAYER_CONTROL_GAINED): den auf dem Flug aufgeschobenen Zonenwechsel bzw. die Rechnung einmal
-- nachholen (LR.OnNewPlace) → true, wenn jetzt nachgeholt
function LR.AfterTaxi(tries)
    if not LR.taxiWait then return false end
    tries = tries or 0
    if LR.OnTaxi() then
        if tries < LR.TAXI_TRIES then
            C_Timer.After(LR.TAXI_RETRY, function() ns.Try("LevelRouteAuto", LR.AfterTaxi, tries + 1) end)
        end
        return false
    end
    LR.DropFlights()
    -- auf dem Flug weggefallen: Rundgang und Markierung des nächsten Schritts ab dem Landeplatz (LR.Changed → LR.Retour
    -- ab deinem Ort; Gegenprüfung vom 24.12.2026 – sonst blieb er auf den Flugmeister am Start ausgerichtet)
    if LR.flightDropped then
        LR.flightDropped = nil
        LR.Changed()
    end
    LR.OnNewPlace()
    return true
end

-- Flug-Halt (RouteFlight.lua) erledigt: sobald du fliegst – beim Abheben (PLAYER_CONTROL_LOST auf dem Flugtier), bei
-- einem Ortswechsel auf dem Flug, spätestens nach der Landung –, fällt er aus der Route; Markierung, Pfeil und Linie
-- gehen zum nächsten Schritt (Review vom 24.12.2026: ohne „Route automatisch berechnen“ blieb er sonst stehen, und
-- nach dem Einfügen einer Quest reihte „Zone zuerst“ ihn hinter die Schritte am Ziel). → Zahl
function LR.DropFlights()
    if not state then return 0 end
    local n = 0
    for i = #state.steps, 1, -1 do
        if state.steps[i].kind == "flight" then
            table.remove(state.steps, i)
            n = n + 1
        end
    end
    if n > 0 then
        LR.flightDropped = true     -- nach der Landung einmal neu zeigen (LR.AfterTaxi): Rundgang ab dem Landeplatz
        LR.Changed()
    end
    return n
end

-- Rückruf des Zeitgebers einer vorgemerkten Rechnung: hat ein späterer Wunsch sie hinausgeschoben (autoDue), erst den
-- Rest abwarten
local function AutoFire()
    local now = Num(GetTime and GetTime())
    if autoDue and now and now < autoDue - 0.01 then
        C_Timer.After(autoDue - now, AutoFire)
        return
    end
    autoPending, autoDue = false, nil
    local kind = autoKind
    autoKind = nil
    ns.Try("LevelRouteAuto", LR.AutoRun, kind)
end

-- Eine Rechnung ohne Klick vormerken: nur ohne Route (sonst gilt Antwort 8: weiterrücken und einfügen; Ausnahme
-- replace: Zonenwechsel, LR.OnNewPlace; "map": Karte geöffnet; "quest": angenommen, abgegeben, Teilziel erfüllt,
-- LR.Refresh), gebündelt (delay, Standard LR.AUTO_BUNDLE) und frühestens LR.AUTO_GAP Sekunden nach der letzten → true,
-- wenn vorgemerkt. Ist schon eine vorgemerkt, gilt "quest" auch für sie (sie rechnet dann sicher neu) – und sie läuft
-- frühestens delay Sekunden nach diesem Wunsch (autoDue). Läuft gerade eine Rechnung in Scheiben, wird "quest" gemerkt
-- (LR.refreshDirty) und an ihrem Ende nachgeholt (Done in LR.Compute).
function LR.AutoSchedule(delay, replace)
    local now = Num(GetTime and GetTime())
    if autoPending then
        if replace == "quest" and LR.AutoWanted() then
            autoKind = "quest"
            -- nicht vor der eigenen Wartezeit: sonst rechnete eine schon vorgemerkte Rechnung (Karte geöffnet,
            -- Zonenwechsel, eine frühere Abgabe) womöglich Bruchteile einer Sekunde nach dem Annehmen, bevor Blizzards
            -- Orte der neuen Quest da sind, und keine zweite folgte (Review vom 05.12.2026)
            if delay and now then autoDue = math.max(autoDue or 0, now + delay) end
        end
        return false
    end
    if job then
        -- während einer Rechnung in Scheiben: die verlangte Neurechnung nur merken, an ihrem Ende nachgeholt (Review vom
        -- 05.12.2026 – vorher ging sie still verloren; das Nachholen in Done rückt nur weiter und fügt ein)
        if replace == "quest" and state and LR.AutoWanted() then LR.refreshDirty = true end
        return false
    end
    if (state and not LR.EmptyAuto() and not replace) or not LR.AutoWanted() then return false end
    local wait = delay or LR.AUTO_BUNDLE
    if autoLast and now then wait = math.max(wait, autoLast + LR.AUTO_GAP - now) end
    autoPending, autoKind, autoDue = true, replace, nil
    C_Timer.After(math.max(0, wait), AutoFire)
    return true
end

-- Nach dem Annehmen, dem Abgeben, einem erfüllten Teilziel bzw. dem Abbruch einer Quest außerhalb der Route (Wunsch des
-- Nutzers vom 05.12.2026, wörtlich „Quest annehmen / abgeben muss ezQuest Route (nach x Sekunden) aktualisieren“): mit
-- „Route automatisch berechnen“ LR.REFRESH_DELAY Sekunden später von deinem Ort aus neu → true, wenn vorgemerkt.
-- Gezählt ab dem letzten Wunsch, auch wenn schon eine Rechnung vorgemerkt ist; während einer Rechnung in Scheiben
-- erst nach ihrem Ende (LR.AutoSchedule). Ohne den Schalter gilt Antwort 8 (weiterrücken und einfügen ohne neu zu
-- rechnen).
function LR.Refresh()
    if not (state and LR.AutoWanted()) then return false end
    return LR.AutoSchedule(LR.REFRESH_DELAY, "quest")
end

-- Die vorgemerkte Rechnung: im Kampf erst danach, ohne Quest im Log keine (leere) Route, ohne Chat → true | false, Grund.
-- replace: eine bestehende Route ersetzen (Zonenwechsel) – nur, wenn du noch in einer anderen Zone bist als beim Rechnen;
-- "map" nur, wenn du dich bewegt hast; "quest" immer
function LR.AutoRun(replace)
    if replace == "map" then
        if not (state and LR.MovedFromStart()) then replace = false end
    elseif replace == "quest" then
        if not state then replace = false end
    elseif replace and not (state and LR.ZoneMoved()) then
        replace = false
    end
    -- der Zeitgeber einer Neurechnung läuft ab, während in Scheiben gerechnet wird: an ihrem Ende nachholen (Review vom
    -- 05.12.2026; die laufende Rechnung kann vor Blizzards Orten einer neuen Quest begonnen haben)
    if job and replace == "quest" and LR.AutoWanted() then LR.refreshDirty = true end
    if (state and not LR.EmptyAuto() and not replace) or job or not LR.AutoWanted() then return false, "skip" end
    if LR.NoXP() then return false, "noxp" end
    -- auf einem Flug nicht für eine Durchgangszone rechnen: nach der Landung (LR.AfterTaxi, autoRetry für AutoNudge)
    if LR.OnTaxi() then
        LR.taxiWait, autoRetry = true, true
        return false, "taxi"
    end
    if Core.InCombat() then
        ns.AfterCombat(function() LR.AutoSchedule(nil, replace) end, "levelRouteAuto")
        return false, "combat"
    end
    autoLast = Num(GetTime and GetTime())
    -- ohne eigenen Ort (Instanz, Ladebildschirm) gar nicht erst das Questlog lesen: später wieder (PLAYER_ENTERING_WORLD)
    if not Core.PlayerPosition() then
        autoRetry = true
        return false, "position"
    end
    local entries = Core.QuestLogEntries()
    if not entries or #entries == 0 then
        autoRetry = true    -- Questlog noch nicht bereit bzw. leer: beim nächsten QUEST_LOG_UPDATE wieder
        return false, entries and "empty" or "noQuestLog"
    end
    local ok, why = LR.Compute(false, true)
    autoRetry = not ok and (why == "position" or why == "noQuestLog") or false
    return ok, why
end

-- Ein Ereignis ohne Route (Questlog geändert, nach einem Ladebildschirm): rechnen, wenn die letzte Rechnung ohne Klick
-- nicht ging (retryOnly) bzw. immer (eine neue Quest)
function LR.AutoNudge(retryOnly)
    if retryOnly and not autoRetry then return false end
    return LR.AutoSchedule()
end

--[[
    Beim Öffnen der Weltkarte neu rechnen (Spielbefund vom 19.11.2026, Bilder 35–37 und 42, wörtlich „aktualisiert es
    die route nicht auf der karte, nach dem ich mich bewegt habe, die aktualisierung muss beim karten öffnen erfolgen“;
    Auftrag freigegeben am 20.11.2026). Die Linie begann zwar an deinem Ort, die Reihenfolge stammte aber vom Ort beim
    Rechnen – du liefst los, und die Route führte zurück. Jetzt: stehst du beim Öffnen der Karte mehr als LR.MAP_MOVED
    Yards vom Ort der letzten Rechnung entfernt, rechnet die Route von deinem jetzigen Ort neu (wie eine Rechnung ohne
    Klick: Schalter „Route automatisch berechnen“, nie im Kampf, ohne Chat, gedrosselt mit LR.AUTO_GAP). Ohne Route
    rechnet das Öffnen wie nach dem Einloggen. Markierung und gewählter Schritt gehen auf den Schritt am selben Ort über
    (Done in LR.Compute). Hook: nur HookScript an Blizzards WorldMapFrame (LR.HookMap).
]]
LR.MAP_MOVED = 30           -- Yards vom Ort der letzten Rechnung, ab denen das Öffnen der Karte neu rechnet

-- Stehst du merklich woanders als beim Rechnen? (anderer Kontinent: ja; Ort unbekannt: nein)
function LR.MovedFromStart()
    local start = state and state.ctx and state.ctx.start
    if type(start) ~= "table" or start.wx == nil then return false end
    local map, x, y = Core.PlayerPosition()
    if not map then return false end
    local here = { map = map, x = x, y = y }
    if not World(here) then return false end
    return R().WorldDistance(start, here) >= LR.MAP_MOVED
end

-- Blizzards Weltkarte geht auf → true, wenn eine Rechnung vorgemerkt wurde
function LR.OnMapShown()
    if job or not LR.AutoWanted() then return false end
    if not state or LR.EmptyAuto() then return LR.AutoSchedule(0) end
    if LR.MovedFromStart() then return LR.AutoSchedule(0, "map") end
    return false
end

local mapHooked = false
function LR.HookMap()
    local map = rawget(_G, "WorldMapFrame")
    if mapHooked or type(map) ~= "table" or type(map.HookScript) ~= "function" then return false end
    mapHooked = true
    map:HookScript("OnShow", function() ns.Try("LevelRouteMap", LR.OnMapShown) end)
    return true
end

-- Zeile „Automatisch berechnet vor 3 Min.“ bzw. „Berechnet …“ (Menü und /ezq status) → Text oder nil ohne Route
function LR.LastText()
    if not (state and state.at) then return nil end
    local text = (state.auto and L.ROUTE_LAST_AUTO or L.ROUTE_LAST_CLICK):format(Core.Ago(state.at))
    if state.ms then text = text .. L.ROUTE_LAST_MS:format(math.floor(state.ms + 0.5)) end
    return text
end

---------------------------------------------------------------------------
-- Texte der Schritte
---------------------------------------------------------------------------

-- tables: Eingang eines Dungeons laut Client-Tabellen (Halt „Dungeon X“, P3-ezQuest-02)
local SOURCE_TEXT = { client = "ROUTE_SRC_CLIENT", questie = "ROUTE_SRC_QUESTIE", own = "ROUTE_SRC_OWN",
    tables = "ROUTE_SRC_TABLES" }

function LR.SourceText(src)
    return L[SOURCE_TEXT[src] or "ROUTE_SRC_CLIENT"]
end

local function Quests(s)
    local names = {}
    for _, q in ipairs(LR.QuestsOf(s)) do names[#names + 1] = q.title end
    return table.concat(names, ", ")
end

-- EP einer Abgabe zum Anzeigen: Summe der Quests mit EP-Angabe (laut Client oder geschätzt) → Zahl oder nil (unbekannt)
function LR.ShownXP(s)
    local sum, known = 0, false
    for _, q in ipairs(LR.QuestsOf(s)) do
        if q.xpSrc ~= "none" then sum, known = sum + (q.xp or 0), true end
    end
    return known and sum or nil
end

-- Zeile eines Schritts („1. Abgeben: Die Gnolle – Späher Thomas, 450 EP“)
function LR.StepText(s, n)
    local head = n and (n .. ". ") or ""
    if s.kind == "obj" and s.dungeon then
        -- Halt „Dungeon X“ am Eingang (P3-ezQuest-02): Dungeon und Quests
        return head .. L.ROUTE_STEP_DUNGEON:format(s.name or "?", s.quests and Quests(s) or s.quest.title)
    elseif s.kind == "obj" then
        local texts = {}
        for _, o in ipairs(LR.ObjsOf(s)) do
            if not o.done and o.text then texts[#texts + 1] = o.text end
        end
        local what = #texts > 0 and table.concat(texts, ", ") or (s.obj and s.obj.text) or s.name or ""
        -- gemeinsamer Rundgang mehrerer Quests (LR.JoinAreas): alle Titel
        return head .. L.ROUTE_STEP_OBJ:format(s.quests and Quests(s) or s.quest.title, what)
    elseif s.kind == "turnin" then
        local who = s.name and (" – " .. s.name) or ""
        local xp = LR.ShownXP(s)
        if not xp then
            local blocked = LR.XPBlockedText()
            if blocked then return head .. L.ROUTE_STEP_TURNIN_BLOCKED:format(Quests(s), who, blocked) end
            return head .. L.ROUTE_STEP_TURNIN_NOXP:format(Quests(s), who)
        end
        return head .. L.ROUTE_STEP_TURNIN:format(Quests(s), who, Core.FormatNumber(xp))
    elseif s.kind == "vendor" then
        return head .. L.ROUTE_STEP_VENDOR:format(s.name or "?")
    elseif s.kind == "trainer" then
        return head .. L.ROUTE_STEP_TRAINER:format(s.name or "?")
    elseif s.kind == "flight" then
        return head .. L.ROUTE_STEP_FLIGHT:format(s.name or "?", s.to or "?")
    elseif s.kind == "gather" then
        local G = Core.Gathering
        local prof = G and type(G.SkillName) == "function" and G.SkillName(s.gather) or nil
        prof = type(prof) == "string" and prof or L["ROUTE_KIND_" .. (s.gather == "ore" and "ORE" or "HERB")]
        if s.name then return head .. L.ROUTE_STEP_GATHER:format(s.name, prof) end
        return head .. L.ROUTE_STEP_GATHER_PLACE:format(prof)
    end
    return head .. "?"
end

-- Warum ein Schritt an seiner Stelle steht (Auftrag aus dem Spieltest vom 20.11.2026: „Erklärbar“)
local COLOR_TEXT = { impossible = "ROUTE_COLOR_RED", verydifficult = "ROUTE_COLOR_ORANGE", difficult = "ROUTE_COLOR_YELLOW",
    standard = "ROUTE_COLOR_GREEN", trivial = "ROUTE_COLOR_GREY" }

-- „orange laut Spiel“ bzw. „orange, geschätzt nach Blizzards Farbgrenzen“
function LR.ColorText(key, src)
    local name = L[COLOR_TEXT[key] or "ROUTE_COLOR_YELLOW"]
    return name .. (src == "client" and L.ROUTE_COLOR_CLIENT or L.ROUTE_COLOR_GUESS)
end

-- Zeilen zu Stufe, Elite, Gruppe einer Quest bei deiner Stufe → Liste
function LR.LevelLines(q, ctx)
    local h, out = LR.Held(q, ctx), {}
    if h.high and (q.timed or LR.DoneHigh(q, h.key)) then
        out[#out + 1] = L.ROUTE_HERE_HIGH_NOTE:format(q.level, q.level - ctx.level, LR.ColorText(h.key, h.src))
    elseif h.high then
        out[#out + 1] = L.ROUTE_HERE_HIGH:format(q.level, q.level - ctx.level, LR.ColorText(h.key, h.src))
    elseif h.grey then
        out[#out + 1] = L.ROUTE_HERE_GREY:format(q.level or "?", LR.ColorText(h.key, h.src))
    elseif h.key then
        out[#out + 1] = L.ROUTE_HERE_FIT:format(q.level, LR.ColorText(h.key, h.src))
    end
    if h.elite then out[#out + 1] = L.ROUTE_HERE_ELITE end
    if h.group then out[#out + 1] = L.ROUTE_HERE_GROUP:format(q.groupSize or "?") end
    if h.dungeon then out[#out + 1] = L.ROUTE_HERE_DUNGEON end
    return out
end

-- Kurzer Grund, warum eine Quest später kommt („Stufe 25, orange laut Spiel“) oder nil
function LR.LaterText(q, ctx)
    local h = LR.Held(q, ctx)
    if not h.later then return nil end
    if h.high then return L.ROUTE_HERE_SHORT_HIGH:format(q.level, LR.ColorText(h.key, h.src)) end
    if h.elite then return L.ROUTE_HERE_SHORT_ELITE end
    if h.group then return L.ROUTE_HERE_SHORT_GROUP end
    if h.dungeon then return L.ROUTE_HERE_SHORT_DUNGEON end
    if h.grey then return L.ROUTE_HERE_SHORT_GREY end
    return nil
end

-- Ist Schritt k (die Route ab Schritt n) jetzt dran? Eine Abgabe erst, wenn kein Ziel ihrer Quest davor offen steht.
local function OpenAt(steps, n, k)
    local t = steps[k]
    if t.kind ~= "turnin" then return true end
    for j = n, k - 1 do
        local o = steps[j]
        if o.kind == "obj" then
            for _, q in ipairs(LR.QuestsOf(o)) do
                if HasQuest(t, q.id) then return false end
            end
        end
    end
    return true
end

local function Yards(d) return math.floor(d + 0.5) end

-- Zeilen „Warum an dieser Stelle“ für einen Quest-Schritt der aktuellen Route (leer für Händler, Sammel-Stellen und
-- Schritte außerhalb der Route): Abstand zum vorigen Punkt (beim ersten: zu dir), ob ein offener Punkt näher läge und
-- warum der später kommt, Stufe und Farbe laut Client, Elite/Gruppe allein, Zeitlimit. Stufe und „allein“ gelten wie
-- zur Zeit der Rechnung (state.ctx) – so erklärt der Tooltip, was die Route entschieden hat; nach einem Stufenaufstieg
-- oder Gruppenwechsel rechnet „Route berechnen“ neu (Hinweis des code-reviewers vom 20.11.2026)
function LR.WhyHere(s)
    local lines = {}
    local ctx = state and state.ctx
    if not (ctx and (s.kind == "obj" or s.kind == "turnin")) then return lines end
    local steps, n = state.steps, nil
    for i, t in ipairs(steps) do
        if t == s then n = i break end
    end
    if not n then return lines end
    local prev = steps[n - 1]
    if not prev then
        local map, x, y = Core.PlayerPosition()
        local here = map and { map = map, x = x, y = y } or nil
        prev = here and World(here) and here or ctx.start
    end
    local dist = R().WorldDistance
    lines[#lines + 1] = L.ROUTE_HERE_HEAD
    local d = dist(LR.Exit(prev), s)      -- vom Ausgang eines Rundgangs (wie die Route rechnet)
    local nearK, nearD
    for k = n, #steps do
        local t = steps[k]
        if (t.kind == "obj" or t.kind == "turnin") and OpenAt(steps, n, k) then
            local dk = dist(LR.Exit(prev), t)
            if dk < math.huge and (not nearD or dk < nearD - 1e-6) then nearK, nearD = k, dk end
        end
    end
    if d < math.huge then
        if not nearK or nearK == n or nearD >= d - 1e-6 then
            lines[#lines + 1] = L.ROUTE_HERE_NEAREST:format(Yards(d))
        else
            local later = LR.LaterText(steps[nearK].quest, ctx)
            local order = ctx.order == "xp" and L.ROUTE_HERE_ORDER or ctx.order == "way" and L.ROUTE_HERE_ORDER_WAY
                or L.ROUTE_HERE_ORDER_QUESTS
            local why = later and L.ROUTE_HERE_LATER:format(later) or order
            lines[#lines + 1] = L.ROUTE_HERE_NEARER:format(nearK, Yards(nearD), Yards(d), why)
        end
    end
    -- am Weg mitgenommen (RouteWay.lua, LR.Pickup)
    if s.pickup then lines[#lines + 1] = L.ROUTE_HERE_PICKUP:format(Yards(s.pickup)) end
    -- Abgaben je Ort gesammelt bzw. Grund eines Zwischenhalts (RouteWay.lua, LR.Collect und LR.CollectReasons;
    -- Spieltest vom 15.12.2026)
    for _, line in ipairs(LR.StopLines(s)) do lines[#lines + 1] = line end
    -- Kürzester Rundweg: gesammelte Abgabe nach den Zielen bzw. zweite Runde der schweren Quests (RouteWay.lua, LR.Loop)
    for _, line in ipairs(LR.LoopLines(s, ctx)) do lines[#lines + 1] = line end
    local qs = LR.QuestsOf(s)
    for _, q in ipairs(qs) do
        for _, line in ipairs(LR.LevelLines(q, ctx)) do
            lines[#lines + 1] = #qs > 1 and (q.title .. ": " .. line) or line
        end
        if q.timed then
            lines[#lines + 1] = L.ROUTE_HERE_TIMED
            for _, line in ipairs(LR.TimedLines(q)) do lines[#lines + 1] = #qs > 1 and (q.title .. ": " .. line) or line end
        end
    end
    return lines
end

-- Zeilen zum Zeitlimit einer Quest (P3-ezQuest-05): Restzeit laut Spiel, erst beim Zeigen aus dem Ablauf gerechnet (wie
-- Blizzards Zeitleiste), und ob ihre Abgabe laut Schätzung erst danach ankäme (s.eta aus der letzten Rechnung bzw.
-- LR.Retotal). Die Quest bleibt in der Route – ob du es schaffst, weiß nur das Spiel, die Zeiten sind geschätzt. → Liste
function LR.TimedLines(q)
    local out = {}
    local now = q and q.deadline and Num(Call(rawget(_G, "GetTime")))
    if not now then return out end
    local left = q.deadline - now
    if left <= 0 then
        out[1] = L.ROUTE_HERE_TIMED_OVER
        return out
    end
    out[1] = L.ROUTE_HERE_TIMED_LEFT:format(Core.Clock(left))
    for _, t in ipairs(state and state.steps or {}) do
        if t.kind == "turnin" and HasQuest(t, q.id) then
            if t.eta and t.eta > q.deadline then out[2] = L.ROUTE_HERE_TIMED_LATE end
            break
        end
    end
    return out
end

-- Tooltip eines Schritts: Zeilen
function LR.StepTip(s)
    local lines = {}
    if s.kind == "obj" or s.kind == "turnin" then
        local q = s.quest
        lines[#lines + 1] = L.ROUTE_TIP_QUEST:format(Quests(s), q.level or "?")
        if s.kind == "turnin" then
            local xp = LR.ShownXP(s)
            if xp then
                local src = q.xpSrc == "client" and L.ROUTE_XP_CLIENT or L.ROUTE_XP_MEAN
                lines[#lines + 1] = L.ROUTE_TIP_XP:format(Core.FormatNumber(xp), src)
            else
                local blocked = LR.XPBlockedText()
                lines[#lines + 1] = blocked and L.ROUTE_TIP_XP_BLOCKED:format(blocked) or L.ROUTE_TIP_XP_NONE
            end
            -- Ort laut Spiel, Name des NPC laut Questie: beide Quellen nennen (Leitlinie 11)
            if s.name and s.nameSrc == "questie" then lines[#lines + 1] = L.ROUTE_TIP_NAME_QUESTIE:format(s.name) end
            if s.next then lines[#lines + 1] = L.ROUTE_TIP_NEXT end
        else
            local parts = s.parts
            if not parts then
                parts = {}
                for _, o in ipairs(LR.ObjsOf(s)) do parts[#parts + 1] = { obj = o, quest = q } end
            end
            for _, part in ipairs(parts) do
                local o = part.obj
                if o.need and not o.done then
                    local line = L.ROUTE_TIP_PROGRESS:format(o.have or 0, o.need)
                    lines[#lines + 1] = s.quests and (part.quest.title .. ": " .. line) or line
                end
            end
            -- Halt „Dungeon X“ (P3-ezQuest-02): wo der Halt steht (Eingang mit Quelle bzw. Blizzards Questpunkt) und die
            -- geschätzte Dauer eines Durchgangs
            if s.dungeon then
                local minutes = Core.Minutes(math.max(1, math.floor(LR.DUNGEON_TIME / 60 + 0.5)))
                if s.atPoint then
                    lines[#lines + 1] = L.ROUTE_TIP_DUNGEON_POINT:format(s.name or "?", minutes)
                else
                    local zone = Core.MapName and Core.MapName(s.map) or tostring(s.map)
                    local E = ns.Entrance
                    local where = E and type(E.PlaceText) == "function" and E.PlaceText({ source = s.src }, zone) or zone
                    lines[#lines + 1] = L.ROUTE_TIP_DUNGEON:format(s.name or "?", where, minutes)
                end
            end
            -- Gebiet und Rundgang laut Questie, geschätzt (RouteAreas.lua), mit den Grenzen; Blizzards Punkt allein: wie
            -- vorher nur der Stand
            local area = LR.AreaLines(s)
            for _, line in ipairs(area) do lines[#lines + 1] = line end
            if #area == 0 and s.blue then
                lines[#lines + 1] = L.ROUTE_TIP_BLUE_SPOT
                -- mehrere Flächen: gewählt nach Umweg im Verhältnis zur Größe (RouteWay.lua, LR.PickRegion)
                if s.regions and #s.regions > 1 then lines[#lines + 1] = L.ROUTE_TIP_BLUE_PICK:format(#s.regions - 1) end
            end
            if #area == 0 and (s.groups or 1) > 1 then lines[#lines + 1] = L.ROUTE_TIP_GROUPS:format(s.groups - 1) end
        end
    elseif s.kind == "vendor" then
        if s.need == "repair" then
            lines[#lines + 1] = L.ROUTE_TIP_REPAIR:format(Core.Percent(LR.REPAIR_LOW * 100))
        else
            lines[#lines + 1] = L.ROUTE_TIP_BAGS:format(Num(ns.S and ns.S.routeVendorFree) or 4)
        end
        -- nie ein fester Halt (Spieltest vom 06.12.2026): wohin Markierung und Pfeil führen, wann er wegfällt
        if s.optional then lines[#lines + 1] = L.ROUTE_TIP_OPTIONAL:format(math.floor((Num(s.detour) or 0) + 0.5)) end
    elseif s.kind == "trainer" then
        -- Zahl und Kosten aus ezCores Spells.Waiting mit Quelle (Leitlinie 11): Lehrerfenster gesehen bzw. Zauberbuch
        if s.ranksSrc == "trainer" and s.cost then
            lines[#lines + 1] = L.ROUTE_TIP_TRAINER:format(Num(s.ranks) or 0, Core.Money(s.cost))
        else
            lines[#lines + 1] = L.ROUTE_TIP_TRAINER_BOOK:format(Num(s.ranks) or 0)
        end
        if s.optional then lines[#lines + 1] = L.ROUTE_TIP_OPTIONAL_TRAINER:format(math.floor((Num(s.detour) or 0) + 0.5)) end
    elseif s.kind == "gather" then
        lines[#lines + 1] = L.ROUTE_TIP_GATHER:format(Num(s.cnt) or 0, math.floor((s.detour or 0) + 0.5))
    end
    -- Flug-Halt und Hinweis „Flug wäre schneller“ (RouteFlight.lua)
    if LR.FlightLines then
        for _, line in ipairs(LR.FlightLines(s)) do lines[#lines + 1] = line end
    end
    for _, line in ipairs(LR.WhyHere(s)) do lines[#lines + 1] = line end
    local spot = LR.Spot(s)     -- Rundgang: das laufende Nest (RouteAreas.lua)
    lines[#lines + 1] = L.ROUTE_TIP_PLACE:format(Core.MapName and Core.MapName(spot.map) or tostring(spot.map),
        Core.Decimal((spot.x or 0) * 100, 1), Core.Decimal((spot.y or 0) * 100, 1))
    return table.concat(lines, "\n"), LR.SourceText(s.src)
end

local REASONS = { elite = "ROUTE_WHY_ELITE", dungeon = "ROUTE_WHY_DUNGEON", high = "ROUTE_WHY_HIGH",
    zone = "ROUTE_WHY_ZONE", continent = "ROUTE_WHY_CONTINENT", noplace = "ROUTE_WHY_NOPLACE",
    noturnin = "ROUTE_WHY_NOTURNIN", capped = "ROUTE_WHY_CAPPED", grey = "ROUTE_WHY_GREY", worth = "ROUTE_WHY_WORTH",
    skipped = "ROUTE_WHY_SKIPPED", expired = "ROUTE_WHY_EXPIRED", noentrance = "ROUTE_WHY_NOENTRANCE",
    elsewhere = "ROUTE_WHY_ELSEWHERE" }

-- „Die Gnolle [12]: andere Zone“
function LR.OutsideText(e)
    local why = L[REASONS[e.reason] or "ROUTE_WHY_NOPLACE"]
    if e.reason == "dungeon" or e.reason == "noentrance" then
        -- Dungeon-Ziel (P3-ezQuest-02): welcher Dungeon
        local entry = e.quest and e.quest.dungeonEntry
        why = why:format(type(entry) == "table" and Plain(entry.name) or "?")
    elseif e.reason == "grey" then
        why = why:format(e.level or "?")
        -- Leitlinie 11: ohne Antwort des Clients ist die Grenze „grau“ geschätzt (LR.TrivialRange, ezCores Rückfall)
        if e.rangeSrc == "estimate" then why = why .. L.ROUTE_GREY_GUESS end
    elseif e.reason == "worth" then
        local minutes = Core.Minutes(math.max(1, math.floor((e.extra or 0) / 60 + 0.5)))
        if e.dungeon then
            -- gemeinsamer Halt (LR.Prune, 2. Durchgang): Mehrzeit und EP aller seiner Quests zusammen
            why = L.ROUTE_WHY_WORTH_DUNGEON:format(minutes, Core.FormatNumber(e.xp or 0), e.dungeon)
        else
            why = why:format(minutes, Core.FormatNumber(e.quest.xp or 0))
        end
    end
    return ("%s [%s]: %s"):format(e.quest.title, e.quest.level or "?", why)
end

-- „Leveling-Route: 12 Schritte, ~25 Min., ~4.300 EP“
function LR.Summary()
    if not state then return L.ROUTE_NONE_YET end
    local minutes = math.max(1, math.floor((state.seconds or 0) / 60 + 0.5))
    local steps = Core.Plural(#state.steps, L.ROUTE_STEPS_ONE, L.ROUTE_STEPS_MANY)
    if state.xpKnown == false then
        local blocked = LR.XPBlockedText()
        if blocked then return L.ROUTE_SUMMARY_BLOCKED:format(steps, Core.Minutes(minutes), blocked) end
        return L.ROUTE_SUMMARY_NOXP:format(steps, Core.Minutes(minutes))
    end
    return L.ROUTE_SUMMARY:format(steps, Core.Minutes(minutes), Core.FormatNumber(state.xp or 0))
end

-- Erklärung der Zusammenfassung: Grundtempo laut Spiel (LR.SPEED aus LR.BaseSpeed) und Zeit je Ziel-Einheit (geschätzt)
function LR.SummaryTip()
    local speed = Num(LR.SPEED) or LR.BASE_SPEED_SOURCE
    return L.ROUTE_SUMMARY_TIP:format(Core.Decimal(speed, speed % 1 == 0 and 0 or 1), LR.WORK)
end

---------------------------------------------------------------------------
-- Markierung, Linie, Weiterrücken
---------------------------------------------------------------------------

local function Map() return Core.API("ezMap") end

-- Der nächste feste Schritt: der erste, der kein optionaler Halt ist (Händler am Weg; Spieltest vom 06.12.2026, „nie als
-- fester Halt“). Zu ihm führen Markierung beim Weiterrücken, „Nächstes Ziel markieren“, Pfeil und Zeile auf der
-- Minikarte, „Schritt überspringen“ (außer auf einem per Klick markierten optionalen Halt, LR.SkipAt) und /ezq route
-- weiter; ein optionaler Halt nur per Klick auf ihn im Menü, ausgelassen über „Händler am Weg auslassen“ (LR.SkipVendor).
-- Gibt es nur optionale Halte, der erste. → Schritt, Stelle (nil ohne Schritte)
function LR.Next(steps)
    steps = steps or (state and state.steps) or {}
    for i, s in ipairs(steps) do
        if not s.optional then return s, i end
    end
    if steps[1] then return steps[1], 1 end
    return nil
end

function LR.Title(s)
    local title = L.ROUTE_WAY_TITLE:format(LR.StepText(s))
    -- Rundgang: welches Nest (RouteAreas.lua)
    if s.tour and #s.tour > 1 then title = title .. L.ROUTE_NEST:format(s.at or 1, #s.tour) end
    return title
end

-- Derselbe Ort (Karte und Lage bis LR.SAME_PLACE)? Für Markierung und gewählten Schritt nach dem Neurechnen (Done).
function LR.SamePlace(a, b)
    if type(a) ~= "table" or type(b) ~= "table" or a.map == nil or a.map ~= b.map then return false end
    local ax, ay, bx, by = Num(a.x), Num(a.y), Num(b.x), Num(b.y)
    if not (ax and ay and bx and by) then return false end
    return math.abs(ax - bx) < LR.SAME_PLACE and math.abs(ay - by) < LR.SAME_PLACE
end

-- Schaltet ezMap beim Setzen Blizzards Zielverfolgung (Pfeil) ein? true | false – ezMaps Schalter „Zielverfolgung
-- einschalten“ (wayTrack, ab Werk aus seit Welle 29); nil ohne ezMap bzw. ohne die Abfrage (ältere Fassung).
function LR.ArrowOn(api)
    api = api or Map()
    if not (api and type(api.WaypointTracking) == "function") then return nil end
    local ok, on = pcall(api.WaypointTracking)
    if not ok then return nil end
    return on == true
end

-- Ohne ezMaps Schalter kommt auch nach einem Klick kein Pfeil (Fund der Gegenprüfung vom 17.11.2026): nach einem Klick
-- einmal je Sitzung sagen, wie er kommt (Klick auf die Markierung bzw. ezMaps Schalter). → true, wenn gemeldet
function LR.SayNoArrow(api)
    if LR.noArrowSaid or LR.ArrowOn(api) ~= false then return false end
    LR.noArrowSaid = true
    ns.Print(L.ROUTE_NO_ARROW .. " " .. LR.ArrowPathText(api))
    return true
end

-- Weg zu ezMaps Schalter „Zielverfolgung einschalten“ in ezCores Form (T18-18); ezMap kennt Abschnitt und Namen
-- (API.WaypointTrackingPath), ohne diese Abfrage nur die Seite von ezMap.
function LR.ArrowPathText(api)
    api = api or Map()
    local fn = type(api) == "table" and api.WaypointTrackingPath
    if type(fn) == "function" then
        local ok, text = pcall(fn)
        if ok and type(text) == "string" and text ~= "" then return text end
    end
    return Core.SettingsPathText("ezMap")
end

-- Blizzards Markierung auf den Schritt n (Standard: der nächste) → true | false, Grund ("none", "nomap", "failed").
-- Nach einem Klick (verbose) schaltet ezMap auch Blizzards Zielverfolgung ein (Pfeil) – nur mit ezMaps Schalter
-- „Zielverfolgung einschalten“ (wayTrack, ab Werk aus); ohne ihn sagt LR.SayNoArrow einmal je Sitzung, wie der Pfeil
-- kommt. auto = true: Weiterrücken ohne Klick (LR.Follow) – der Pfeil folgt nur mit ezMaps wayTrack (ab Werk aus; seit
-- Nr. 94 der Einstellungs-Prüfung vom 19.11.2026 ohne eigenen Haken routeArrow), dann ohne wiederholte Meldung einer
-- Ablehnung (ezMap, opts.track = "auto"; Fund 2 des code-reviewers vor dem Merge).
-- Blizzards Markierung über ezMap auf den laufenden Punkt des Schritts s (bei einem Rundgang das laufende Nest,
-- LR.Spot) → ok, Fehlertext von ezMap. auto wie bei LR.Mark. Merkt sich das markierte Nest (state.markedNest).
function LR.SetMark(s, auto)
    local api = Map()
    if not (api and type(api.SetWaypoint) == "function") then return false end
    local spot = LR.Spot(s)
    local opts = { owner = LR.OWNER, label = L.ROUTE_OWNER, quiet = true, noHistory = true }
    if auto and not LR.ArrowHeld() then opts.track = "auto" end   -- ezMap schaltet den Pfeil nur mit wayTrack ein
    local ok, err = api.SetWaypoint(spot.map, spot.x, spot.y, LR.Title(s), opts)
    if ok and state then state.markedNest = spot end
    return ok, err
end

function LR.Mark(n, verbose, auto)
    local s = state and state.steps[n or 1]
    if not s then return false, "none" end
    local api = Map()
    if not (api and type(api.SetWaypoint) == "function") then
        Core.OpenPanel("map", s.map)
        if verbose then ns.Print(L.ROUTE_NO_EZMAP) end
        return false, "nomap"
    end
    local ok, err = LR.SetMark(s, auto)
    if not ok then
        if verbose and err then ns.Print(err) end
        return false, "failed"
    end
    state.following = true
    state.marked = s        -- der Schritt, auf dem die Markierung steht
    -- per Klick einen anderen als den nächsten festen Schritt gewählt (weiter hinten, oder einen optionalen Halt davor):
    -- er bleibt markiert, solange er besteht (Fund 10). „Nächstes Ziel markieren“, ein Klick auf den nächsten Schritt und
    -- das Weiterrücken folgen dagegen dem nächsten festen Schritt – auch einem, der davor eingefügt wird (Fund der
    -- Gegenprüfung vom 17.11.2026); einem optionalen Halt davor (Händler am Weg) seit dem Spieltest vom 06.12.2026 nicht
    state.chosen = (verbose and not auto and s ~= LR.Next(state.steps)) and true or false
    if verbose and not auto then LR.SayNoArrow(api) end
    ns.Try("LevelRouteNest", LR.UpdateNestTicker)     -- Rundgang: von Nest zu Nest (RouteAreas.lua)
    return true
end

-- Nach jeder Änderung: Markierung nachziehen (nur, wenn sie noch der Route gehört), Linie neu. Steht die Markierung
-- schon auf dem nächsten festen Schritt (LR.Next) oder besteht ein per Klick gewählter Schritt noch, bleibt sie, wo sie
-- ist; sonst rückt sie auf den nächsten festen Schritt – ohne Klick, also ohne Pfeil (LR.Mark mit auto).
function LR.Follow()
    if not (state and state.following) then return end
    local api = Map()
    if not (api and type(api.WaypointOwner) == "function") then return end
    local owner = api.WaypointOwner()
    if owner == LR.OWNER then
        if #state.steps > 0 then
            -- derselbe Schritt, dasselbe Nest (ein noch nicht begonnener Rundgang plant nach Änderungen von deinem Ort
            -- aus neu, LR.Retour – dann zieht die Markierung zum neuen ersten Nest)
            local nxt, at = LR.Next(state.steps)
            if state.marked == nxt and state.markedNest == LR.Spot(nxt) then return end
            if state.chosen then
                for _, s in ipairs(state.steps) do
                    if s == state.marked then return end
                end
            end
            LR.Mark(at, nil, true)
        else
            api.ClearWaypoint()
            state.following = false
        end
    elseif owner ~= nil then
        return                   -- eine andere Route hält die Markierung: warten, nichts überschreiben (LR.Paused)
    else
        state.following = false  -- eigene Markierung des Spielers oder entfernt: nicht mehr folgen
    end
end

function LR.Paused()
    if not (state and state.following) then return nil end
    local api = Map()
    if not (api and type(api.WaypointOwner) == "function") then return nil end
    local owner, label = api.WaypointOwner()
    if owner ~= nil and owner ~= LR.OWNER then return label or tostring(owner) end
    return nil
end

-- Symbol eines Sammel-Abstechers: das Symbol des Berufs laut ezCore (wie im Menü), sonst LR.GATHER_FILE
function LR.GatherIcon(s)
    local spec = Menu.ProfessionIcon(s.prof or "")
    if type(spec) == "function" then spec = spec() end
    local file = type(spec) == "table" and spec.file or nil
    if type(file) == "table" then file = file[1] end
    if type(file) == "string" or type(file) == "number" then return file end
    return LR.GATHER_FILE[s.gather] or LR.GATHER_FILE.herb
end

-- Linie der Route auf der Weltkarte (ezMap), von deinem Ort über alle Schritte; Sammel-Abstecher stehen dort mit dem
-- Symbol ihres Berufs (Antwort 5 des Nutzers: „deutlich erkennbar“ in Liste und Karte), Tooltip wie die Zeile im Menü.
-- Seit dem Spielbefund vom 18.11.2026 („pfad muss sich mit meiner position aktualisieren "auflösen"“, „pfade evtl mit
-- pfeilrichtung“, „lvl route wirkt komisch“): den Anfang an deinem Ort setzt ezMap selbst und zieht ihn bei offener
-- Karte nach (opts.fromPlayer – vorher stand er still, wo du beim letzten Weiterrücken warst); jeder Schritt trägt dort
-- seine Nummer wie im Menü, der nächste ist hervorgehoben, der Tooltip ist die Zeile des Menüs; Pfeile zeigen die
-- Laufrichtung. Erreichte Schritte fallen wie bisher weg (erfülltes Ziel, Abgabe, Händler, Ernte).
-- Spieltest des Nutzers vom 19.11.2026 (beide Routen zugleich, wörtlich „ich erkenne nicht welche route was ist und was
-- bringen dem spieler die punkte mit den zahlen?“): die Leveling-Route nimmt ezMaps Farbfamilie Gold (die Sammel-Route
-- ist blau), heißt im Tooltip „Leveling-Route (ezQuest)“, und neben der Marke des nächsten Schritts steht sein Ziel
-- (target: die Zeile ohne Nummer); Nummern an den übrigen Schritten nur mit ezMaps Schalter „Nummern an allen
-- Schritten der Route“.
-- Pfeil auf der Minikarte zum nächsten Schritt (Spieltest des Nutzers vom 19.11.2026, wörtlich „einen kleinen pfeil für
-- die leveling route anzeigen, aber so dass es gut sichtbar ist aber nicht stört“): ezMap zeichnet ihn an Blizzards
-- Minimap (ShowMiniArrow), der Schalter routeMiniArrow (ab Werk an, eine reine Anzeige) steht hier. Unabhängig von der
-- Linie auf der Weltkarte. Springen im Questgebiet, Aufleuchten und Zeile: RouteAreas.lua („Pfeil auf der Minikarte“,
-- Wunsch vom 24.11.2026). Seit der Entscheidung des Nutzers vom 05.12.2026 („Nächster Rand, innen Mitte“): hat der
-- Schritt eine blaue Fläche, außerhalb zu ihrem nächsten Punkt, in ihr zu ihrer Mitte (RouteWay.lua, LR.ArrowSpot); er
-- leuchtet dann nur beim Wechsel von Rand zu Mitte auf, nicht beim Mitwandern. → true, wenn gezeigt
function LR.DrawArrow()
    local api = Map()
    if not (api and type(api.ShowMiniArrow) == "function" and type(api.ClearMiniArrow) == "function") then return false end
    if not LR.ArrowWanted() then
        api.ClearMiniArrow(LR.OWNER)
        LR.ForgetArrow()
        return false
    end
    -- der nächste feste Schritt (LR.Next: ein optionaler Halt davor nicht; Spieltest vom 06.12.2026)
    local s = LR.Next(state.steps)
    -- Rundgang: zum laufenden Nest (RouteAreas.lua); blaue Fläche: Rand bzw. Mitte (RouteWay.lua)
    local spot, mode, region = LR.ArrowSpot(s, LR.Here())
    local key = mode and { map = region.spot.map, x = region.spot.x, y = region.spot.y, mode = mode } or nil
    local pulse = LR.NoteJump(s, spot, key)
    LR.arrowTarget = { map = spot.map, x = spot.x, y = spot.y, mode = mode }
    LR.arrowText = LR.ArrowText()
    return api.ShowMiniArrow(LR.OWNER, { map = spot.map, x = spot.x, y = spot.y }, { family = LR.PATH_FAMILY,
        size = ns.S and ns.S.routeMiniArrowSize, near = "fade", text = LR.arrowText, pulse = pulse }) == true
end

function LR.DrawPath()
    local api = Map()
    ns.Try("LevelRouteArrow", LR.DrawArrow)
    ns.Try("LevelRouteArea", LR.DrawArea)      -- Nester und Rundgang des laufenden Schritts (RouteAreas.lua)
    if not (api and type(api.ShowPath) == "function") then return 0 end
    if not (state and ns.Enabled("routeLine") and #state.steps >= 1) then
        api.ClearPath(LR.OWNER)
        return 0
    end
    local pts = {}
    for n, s in ipairs(state.steps) do
        -- ein Schritt mit Rundgang steht mit seinem laufenden Nest in der Linie; die übrigen Nester zeigt LR.DrawArea
        local spot = LR.Spot(s)
        local p = { map = spot.map, x = spot.x, y = spot.y, label = LR.StepText(s, n), target = LR.StepText(s) }
        if s.kind == "gather" then p.icon = LR.GatherIcon(s) end
        pts[#pts + 1] = p
        -- Flug-Halt (RouteFlight.lua): der Landeplatz als Knick ohne Nummer – die Linie geht vom Flugmeister zum
        -- Landeplatz und von dort zum nächsten Schritt (vorher gerade vom Flugmeister zum Ziel; Offen vom 24.12.2026)
        local land = s.kind == "flight" and s.landing
        if land and land.map and land.x and land.y then
            pts[#pts + 1] = { map = land.map, x = land.x, y = land.y, via = true,
                label = L.ROUTE_LANDING:format(s.to or "?") }
        end
    end
    local _, nextAt = LR.Next(state.steps)
    return api.ShowPath(LR.OWNER, pts, { fromPlayer = true, next = nextAt or 1, family = LR.PATH_FAMILY, name = L.ROUTE_OWNER,
        addon = "ezQuest" })
end

-- Verfolgt Blizzard die Quest? (C_QuestLog.GetQuestWatchType: nil = nicht verfolgt) → true | false | nil (unklar)
local function Watched(log, questID)
    local kind = Call(log.GetQuestWatchType, questID)
    if Core.IsSecret(kind) then return nil end
    return kind ~= nil
end

--[[
    Blizzards Verfolgung (Entscheidung 3 des Nutzers, Fund der Gegenprüfung vom 17.11.2026): die Quest(s) des nächsten
    Quest-Schritts in die Verfolgung aufnehmen, wenn Blizzard sie noch nicht verfolgt, und frühere Aufnahmen der Route
    wieder herausnehmen, sobald die Route weiterrückt, verworfen wird oder der Haken routeWatch aus ist. Was du selbst
    verfolgst, bleibt unberührt (umkehrbar ohne Verlust). Im Kampf nach dem Kampf (ezCores Reihe, nur der letzte Wunsch).
    Die eigenen Aufnahmen stehen je Charakter in ezQuestDB.routeWatched (Watching): nach /reload bzw. dem nächsten
    Einloggen gibt es keine Route mehr, und LR.Restore nimmt sie beim ersten QUEST_LOG_UPDATE wieder heraus.
    → Zahl der Änderungen
]]
function LR.Watch()
    local log = Log()
    if not (log and type(log.GetQuestWatchType) == "function" and type(log.AddQuestWatch) == "function"
        and type(log.RemoveQuestWatch) == "function") then return 0 end
    if Core.InCombat() then
        ns.AfterCombat(function() ns.Try("LevelRouteWatch", LR.Watch) end, "levelRouteWatch")
        return 0
    end
    local want = {}
    if state and ns.Enabled("levelRoute") and ns.Enabled("routeWatch") then
        for _, s in ipairs(state.steps) do
            if s.kind == "obj" or s.kind == "turnin" then
                for _, q in ipairs(LR.QuestsOf(s)) do want[q.id] = true end
                break
            end
        end
    end
    local n = 0
    local mine = Watching(false)
    for questID in pairs(mine or {}) do
        local id = Num(questID)
        if not (id and want[id]) then
            -- gestrichen wird erst, wenn Blizzard die Quest sicher nicht mehr verfolgt (false) bzw. nach RemoveQuestWatch;
            -- ist die Antwort unklar (nil, etwa gesperrt), bleibt der Eintrag für den nächsten Lauf – sonst bliebe die
            -- Aufnahme der Route für immer in Blizzards Verfolgung (Fund des 2. Reviews der Leveling-Route, 17.11.2026)
            local watched = id and Watched(log, id)
            if watched == true then
                Call(log.RemoveQuestWatch, id)
                mine[questID] = nil
                n = n + 1
            elseif not id or watched == false then
                mine[questID] = nil
            end
        end
    end
    for questID in pairs(want) do
        mine = Watching(false)
        if not (mine and mine[questID]) and Watched(log, questID) == false then
            Call(log.AddQuestWatch, questID)
            Watching(true)[questID] = true
            n = n + 1
        end
    end
    WatchingTidy()
    return n
end

function LR.WatchedByRoute()
    local out = {}
    for questID in pairs(Watching(false) or {}) do out[#out + 1] = questID end
    table.sort(out)
    return out
end

-- Ohne Route (nach /reload bzw. dem Einloggen, auch wenn die Route verworfen wurde, als der Haken schon aus war):
-- gespeicherte Aufnahmen der Route aus Blizzards Verfolgung nehmen – beim ersten QUEST_LOG_UPDATE, wenn das Questlog
-- steht; im Kampf danach (LR.Watch) → Zahl der Änderungen
function LR.Restore()
    if state or job then return 0 end
    local mine = Watching(false)
    if not (mine and next(mine) ~= nil) then return 0 end
    return LR.Watch()
end

-- Nach jeder Änderung der Schritte (Fund 6 des code-reviewers vor dem Merge): Abgaben beim selben NPC, die jetzt
-- hintereinander stehen, werden ein Schritt, und Zeit, EP und Stufe der Zusammenfassung gelten ab deinem Ort für die
-- übrigen Schritte – vorher blieben sie nach Abgaben, Einfügen und Überspringen auf dem Stand der Rechnung
function LR.Retotal()
    if not state then return end
    LR.KeepPrecedence(state.steps)      -- keine Abgabe vor einem offenen Ziel ihrer Quest (Spieltest vom 06.12.2026)
    state.steps = Bundle(state.steps)
    local ctx = LR.Context() or state.ctx
    if not ctx then return end
    state.xp, state.seconds, state.level, state.xpKnown = Totals(state.steps, ctx)
end

function LR.Changed()
    ns.Try("LevelRouteAreas", LR.MarkAreas)     -- gewählte Gebiete merken (RouteAreas.lua)
    -- ein noch nicht begonnener Rundgang des ersten Schritts plant von deinem Ort aus neu (RouteAreas.lua)
    ns.Try("LevelRouteRetour", LR.Retour)
    ns.Try("LevelRouteTotals", LR.Retotal)
    ns.Try("LevelRouteFollow", LR.Follow)
    ns.Try("LevelRoutePath", LR.DrawPath)
    ns.Try("LevelRouteWatch", LR.Watch)
    ns.Try("LevelRouteNest", LR.UpdateNestTicker)
end

-- Schritt n entfernen (übersprungen: in die Liste „nicht in der Route“) → der Schritt oder nil
function LR.Skip(n)
    if not state then return nil end
    local s = table.remove(state.steps, n or 1)
    if not s then return nil end
    -- ohne diesen Schritt ist eine Quest nicht mehr ganz geplant: alle ihre Schritte heraus, bei einer gebündelten
    -- Abgabe jede Quest des Bündels, je mit Grund (Leitlinie 11; Fund der Gegenprüfung vom 17.11.2026)
    local quests = LR.QuestsOf(s)
    for _, q in ipairs(quests) do
        LR.DropQuest(q.id)
        AddOutside(state.outside, { quest = q, reason = "skipped" })
        if q.id then LR.skipped[q.id] = true end
    end
    -- Halt ohne Quest (Händler, Lehrer, Sammel-Stelle): Ort merken, damit eine Rechnung ohne Klick ihn nicht wieder einfügt
    if #quests == 0 and HALT_KINDS[s.kind] then
        LR.skippedHalts[#LR.skippedHalts + 1] = { kind = s.kind, map = s.map, x = s.x, y = s.y }
    end
    LR.Changed()
    return s
end

-- Stelle des ersten optionalen Halts (Händler am Weg) → Stelle oder nil
function LR.OptionalAt()
    for i, s in ipairs(state and state.steps or {}) do
        if s.optional then return i end
    end
    return nil
end

-- Welchen Schritt „Schritt überspringen“ nimmt → Stelle oder nil: einen per Klick markierten optionalen Halt (Pfeil und
-- Markierung führen dann zu ihm), sonst den nächsten festen Schritt (LR.Next). Vorher traf der Knopf auch dann die
-- nächste Quest (Fund P1-ezQuest-R1-3 der Gegenprüfung vom 14.12.2026).
function LR.SkipAt()
    if not state then return nil end
    local marked = state.chosen and state.marked
    if marked and marked.optional then
        for i, s in ipairs(state.steps) do
            if s == marked then return i end
        end
    end
    return select(2, LR.Next(state.steps))
end

-- „Händler am Weg auslassen“ bzw. „Lehrer am Weg auslassen“ (Knopf im Menü, sobald ein optionaler Halt in der Route
-- steht; Leitlinie 3, Fund P1-ezQuest-R1-3): den ersten optionalen Halt heraus, bis zum nächsten Klick auf „Route
-- berechnen“ gemerkt (LR.Skip); danach gleich ein anderer am Weg bzw. der Hinweis (LR.CheckVendor, LR.CheckTrainer)
-- → der Halt oder nil
function LR.SkipVendor()
    local at = LR.OptionalAt()
    if not at then return nil end
    local s = LR.Skip(at)
    ns.Try("LevelRouteVendor", LR.CheckVendor)
    ns.Try("LevelRouteTrainer", LR.CheckTrainer)
    return s
end

-- Art des ersten optionalen Halts ("vendor" | "trainer") für die Beschriftung des Knopfs oder nil
function LR.OptionalKind()
    local at = LR.OptionalAt()
    local s = at and state and state.steps[at]
    return s and s.kind or nil
end

function LR.Clear(verbose)
    LR.Cancel()
    local api = Map()
    if api and type(api.OwnsWaypoint) == "function" and api.OwnsWaypoint(LR.OWNER) then api.ClearWaypoint() end
    if api and type(api.ClearPath) == "function" then
        api.ClearPath(LR.OWNER)
        api.ClearPath(LR.OWNER_AREA)        -- Nester und Rundgang (RouteAreas.lua)
    end
    if api and type(api.ClearMiniArrow) == "function" then api.ClearMiniArrow(LR.OWNER) end
    LR.ForgetArrow()
    local had = state ~= nil
    state = nil
    ns.Try("LevelRouteNest", LR.UpdateNestTicker)     -- ohne Route kein Blick auf deinen Ort
    LR.skipped, LR.skippedHalts = {}, {}
    -- besuchte Nester und gewählte Gebiete gelten nur, solange eine Route besteht (RouteAreas.lua)
    LR.visited, LR.unlocked, LR.areaMark = {}, {}, {}
    -- verworfen per Klick bzw. /ezq route aus: nicht gleich wieder von selbst rechnen (bis zum nächsten „Route berechnen“)
    if verbose then LR.autoHeld = true end
    ns.Try("LevelRouteWatch", LR.Watch)     -- eigene Aufnahmen in Blizzards Verfolgung wieder heraus
    if verbose and had then ns.Print(L.ROUTE_CLEARED) end
    return had
end

-- Schritte einer Quest entfernen, für die f(schritt) wahr ist → Zahl
local function RemoveSteps(f)
    local n = 0
    for i = #state.steps, 1, -1 do
        if f(state.steps[i]) then
            table.remove(state.steps, i)
            n = n + 1
        end
    end
    return n
end

-- Questlog geändert: erfüllte Teilziele fallen weg (QUEST_LOG_UPDATE); quiet: ohne LR.Changed (Nachholen nach einer
-- Rechnung in Scheiben)
-- Fertig ist ein Schritt erst, wenn der Client seine Teilziele erfüllt meldet – nicht beim Ankommen am Nest
-- (Entscheidung des Nutzers vom 22.11.2026, RouteAreas.lua).
function LR.OnLogUpdate(quiet)
    if not state then return 0 end
    local expired = LR.DropExpired()
    if expired > 0 and not quiet then LR.Changed() end
    local cache = {}
    local partly = {}       -- Schritte mit Rundgang: ein Teilziel erfüllt, andere noch offen
    local done = false      -- irgendein Teilziel ist seit dem letzten Blick erfüllt
    local snapshot, progressed = {}, {}     -- für optionale Halte, an denen du vorbei bist (LR.DropPassed)
    for i, s in ipairs(state.steps) do snapshot[i] = s end
    local n = RemoveSteps(function(s)
        if s.kind ~= "obj" then return false end
        -- zusammengefasste Ziele (LR.ObjsOf), auch mehrerer Quests in einem gemeinsamen Rundgang (je Teilziel seine
        -- Quest, so.qid): der Schritt fällt erst weg, wenn alle erfüllt sind
        local first, finished = nil, false
        for _, so in ipairs(LR.ObjsOf(s)) do
            local qid = so.qid or s.quest.id
            local list = cache[qid]
            if not list then
                list = LR.Objectives(qid)
                cache[qid] = list
            end
            local o = list[so.index]
            local was, had = so.done, Num(so.have)
            if o then so.have, so.done = o.have, o.done end
            if so.done and not was then finished = true end
            -- weiter gekommen (Stand höher oder erfüllt): ein optionaler Halt davor ist vorbei
            if (so.done and not was) or (had and Num(so.have) and Num(so.have) > had) then progressed[s] = true end
            if not so.done then first = first or so end
        end
        if first then
            s.obj = first
            if finished and s.tour then partly[#partly + 1] = s end
        end
        if finished then
            done = true
            LR.ForgetRegions(s)     -- die blauen Flächen des Pfeils gelten nur für die offenen Teilziele (RouteWay.lua)
        end
        return first == nil
    end)
    -- wer ein Teilziel früher erfüllt, überspringt dessen übrige Nester: Rundgang ab deinem Ort neu
    for _, s in ipairs(partly) do ns.Try("LevelRouteRetour", LR.RetourStep, s) end
    -- optionale Halte (Händler am Weg), an denen du vorbei bist, und Quests, deren Ziele wieder offen sind (Spieltest vom
    -- 06.12.2026)
    local passed = LR.DropPassed(snapshot, progressed)
    local replanned = LR.Replan(cache)
    if (n > 0 or done or passed > 0 or replanned > 0) and not quiet then
        LR.Changed()
        -- Teilziel erfüllt bzw. Ziele wieder offen: mit routeAuto kurz danach neu rechnen (Wunsch vom 05.12.2026)
        if n > 0 or done or replanned > 0 then LR.Refresh() end
    end
    return n
end

--[[
    Optionale Halte, an denen du vorbei bist (Spieltest vom 06.12.2026, Händler „nie als fester Halt“): kommt ein Schritt
    dahinter voran (Teilziel weiter oder erfüllt, Abgabe), fällt ein optionaler Halt davor weg, sobald er von deinem Ort
    aus nicht mehr fast am Weg zum nächsten festen Schritt liegt (LR.HaltPassed). Nach der Gegenprüfung vom 14.12.2026:
    - Fund P1-ezQuest-R1-2: Fortschritt allein hieß „vorbei“ – auch bei einem Halt, der eingeplant wurde, während du am
      Ziel dahinter schon arbeitest (Taschen beim Farmen voll); er fiel mit dem nächsten Kill weg. Jetzt bleibt er, bis
      du weiterziehst.
    - Fund P1-ezQuest-R1-1: ein weggefallener Halt stand danach unter dem Übersprungenen (LR.skippedHalts) und blieb bis
      zum nächsten Klick auf „Route berechnen“ gesperrt, der Hinweis nannte ihn mit falschem Grund. Jetzt wird er nicht
      gemerkt: Einplanen (LR.AddVendor) und Wegfallen rechnen denselben Umweg (LR.HaltDetour, LR.HaltLimit), er kommt also
      erst wieder, wenn er von deinem Ort aus wieder am Weg liegt – etwa am Questgeber auf dem Rückweg zur Abgabe.
    snapshot: die Schritte vor der Änderung, progressed: [Schritt] = true → Zahl
]]
function LR.DropPassed(snapshot, progressed)
    if not state then return 0 end
    local cand, behind = {}, false
    for i = #(snapshot or {}), 1, -1 do
        local s = snapshot[i]
        if progressed[s] then
            behind = true
        elseif behind and s.optional then
            cand[s] = true
        end
    end
    if next(cand) == nil then return 0 end
    local ctx = LR.Context()
    local n = 0
    for i = #state.steps, 1, -1 do
        local s = state.steps[i]
        if cand[s] and LR.HaltPassed(state.steps, i, ctx) then
            table.remove(state.steps, i)
            n = n + 1
        end
    end
    return n
end

-- Ist der optionale Halt an Stelle i vorbei? Steht davor noch ein fester Schritt, nein (der Halt liegt zwischen ihm und
-- dem nächsten). Sonst ja, wenn sein Umweg von deinem Ort (ctx.start) zum nächsten festen Schritt dahinter über der
-- Grenze des Einplanens liegt (LR.HaltLimit); ohne deinen Ort (ctx nil) gilt der Fortschritt allein. → true | false
function LR.HaltPassed(steps, i, ctx)
    for k = 1, i - 1 do
        if not steps[k].optional then return false end
    end
    if not (ctx and ctx.start) then return true end
    local nxt
    for k = i + 1, #steps do
        if not steps[k].optional then
            nxt = steps[k]
            break
        end
    end
    local d = LR.HaltDetour(ctx.start, steps[i], nxt)
    return not (d <= LR.HaltLimit(ctx.detour))
end

--[[
    Ziele wieder offen (Spieltest vom 06.12.2026, wörtlich „verwirrend wenn dafür noch questgegenstände fehlen“): eine
    Quest der Route, die laut Client nicht fertig ist (Core.QuestReady) und ein offenes Teilziel hat, für das kein Ziel-
    Schritt in der Route steht – etwa ein Quest-Gegenstand verkauft, zerstört oder verbraucht, oder Blizzard nennt die
    Ziele einer neuen Quest erst nach dem Einfügen –, kommt neu in die Route: ihre Schritte heraus und eingefügt wie eine
    neu angenommene (LR.Insert; die Abgabe steht danach hinter ihren Zielen). Ohne Ort für ein Ziel steht sie danach mit
    Grund unter „Nicht in der Route“. cache: Teilziele je Quest aus dem Aufrufer (freiwillig) → Zahl der Quests
]]
function LR.Replan(cache)
    if not state then return 0 end
    cache = cache or {}
    local covered, quests, seen = {}, {}, {}
    for _, s in ipairs(state.steps) do
        if s.kind == "obj" then
            for _, so in ipairs(LR.ObjsOf(s)) do
                local id = so.qid or (s.quest and s.quest.id)
                if id and so.index then
                    covered[id] = covered[id] or {}
                    covered[id][so.index] = true
                end
                -- auch Quests, deren Abgabe in einer anderen Zone liegt und nicht in der Route steht
                -- (LR.NearestZoneOnly; Review vom 24.12.2026)
                if id and not seen[id] then
                    seen[id] = true
                    quests[#quests + 1] = id
                end
            end
        elseif s.kind == "turnin" then
            for _, q in ipairs(LR.QuestsOf(s)) do
                if q.id and not seen[q.id] then
                    seen[q.id] = true
                    quests[#quests + 1] = q.id
                end
            end
        end
    end
    local again = {}
    for _, id in ipairs(quests) do
        if not Core.QuestReady(id) then
            local list = cache[id]
            if not list then
                list = LR.Objectives(id)
                cache[id] = list
            end
            for _, o in ipairs(list) do
                if not o.done and not (covered[id] and covered[id][o.index]) then
                    again[#again + 1] = id
                    break
                end
            end
        end
    end
    -- ohne deinen Ort (Instanz, Ladebildschirm) könnte LR.Insert nicht einfügen: dann bleibt alles bis zum nächsten Blick
    if #again == 0 or not LR.Context() then return 0 end
    for _, id in ipairs(again) do
        LR.DropQuest(id)
        LR.Insert(id, true)
    end
    return #again
end

-- Gescheitert bzw. Zeitlimit abgelaufen, während die Route besteht (P3-ezQuest-05; Blizzard meldet das mit
-- QUEST_LOG_UPDATE): die Quest geht mit Grund „expired“ unter „Nicht in der Route“. Gefragt wird jede Quest der
-- Route einmal je Aufruf (C_QuestLog.IsFailed, bei Zeitquests dazu der Ablauf laut GetTimeAllowed) – wie beim Rechnen
-- (LR.Excluded), das eine gescheiterte Quest auch ohne Zeitlimit herausnimmt, etwa eine Begleitquest (vorher fragte
-- DropExpired nur Zeitquests; Review vom 05.12.2026). → Zahl der herausgenommenen Quests
function LR.DropExpired()
    if not state then return 0 end
    local seen, gone = {}, {}
    for _, s in ipairs(state.steps) do
        for _, q in ipairs(LR.QuestsOf(s)) do
            local key = q.id or q
            if not seen[key] then
                seen[key] = true
                if not q.failed then q.failed = select(4, LR.QuestTimer(q.id)) end
                if LR.Expired(q) then gone[#gone + 1] = q end
            end
        end
    end
    for _, q in ipairs(gone) do
        LR.DropQuest(q.id)
        state.outside = state.outside or {}
        AddOutside(state.outside, { quest = q, reason = "expired" })
    end
    return #gone
end

-- Alle Schritte einer Quest aus der Route; aus einer gebündelten Abgabe nur diese Quest – der Schritt bleibt, solange
-- dort eine andere abzugeben ist → Zahl der entfernten Einträge
function LR.DropQuest(questID)
    if not state then return 0 end
    local n = 0
    local shrunk = {}       -- gemeinsame Rundgänge, aus denen die Quest herausfiel
    for i = #state.steps, 1, -1 do
        local s = state.steps[i]
        if s.kind == "turnin" and s.quests then
            -- gebündelte Abgabe: nur diese Quest heraus; der Schritt bleibt, solange eine andere dort abzugeben ist
            local xp = 0
            for k = #s.quests, 1, -1 do
                if s.quests[k].id == questID then
                    table.remove(s.quests, k)
                    n = n + 1
                else
                    xp = xp + (s.quests[k].xp or 0)
                end
            end
            if #s.quests == 0 then
                table.remove(state.steps, i)
            else
                s.quest, s.xp = s.quests[1], xp
            end
        elseif s.kind == "obj" and s.quests and s.parts then
            -- gemeinsamer Rundgang mehrerer Quests (RouteAreas.lua): nur die Teilziele dieser Quest heraus
            for k = #s.parts, 1, -1 do
                if s.parts[k].quest.id == questID then
                    table.remove(s.parts, k)
                    n = n + 1
                end
            end
            if #s.parts == 0 then
                table.remove(state.steps, i)
            else
                LR.SyncParts(s)
                shrunk[#shrunk + 1] = s
            end
        elseif s.quest and s.quest.id == questID then
            table.remove(state.steps, i)
            n = n + 1
        end
    end
    -- ihre Nester fallen aus dem gemeinsamen Rundgang: neu ab deinem Ort (Review vom 22.11.2026)
    for _, s in ipairs(shrunk) do ns.Try("LevelRouteRetour", LR.RetourStep, s) end
    return n
end

-- Abgegeben: Schritte der Quest gleich weg (QUEST_TURNED_IN); mit routeAuto LR.REFRESH_DELAY Sekunden später neu
-- gerechnet (LR.Refresh, Wunsch vom 05.12.2026) – auch für eine Quest unter „Nicht in der Route“
function LR.OnTurnedIn(questID)
    questID = Num(questID)
    if not questID then return 0 end
    -- während einer Rechnung in Scheiben: die Rechnung kennt die Quest noch, danach heraus (Fund 7)
    JobDrop(questID)
    if not (state or job) then return 0 end
    -- nur mit Route bzw. Rechnung merken: QUEST_REMOVED räumt den Eintrag weg (auch, wenn die Route inzwischen
    -- verworfen ist); sonst würde eine wiederholbare Quest später beim Abbrechen fälschlich als abgegeben gelten
    turnedIn[questID] = true
    if not state then return 0 end
    -- optionale Halte vor dieser Abgabe: du bist vorbei (LR.DropPassed, Spieltest vom 06.12.2026)
    local snapshot, progressed = {}, {}
    for i, s in ipairs(state.steps) do
        snapshot[i] = s
        if s.kind == "turnin" and HasQuest(s, questID) then progressed[s] = true end
    end
    local n = LR.DropQuest(questID)
    local passed = LR.DropPassed(snapshot, progressed)
    if n > 0 or passed > 0 then LR.Changed() end
    LR.Refresh()
    return n
end

-- Quest weg ohne Abgabe (abgebrochen): neu rechnen (QUEST_REMOVED)
function LR.OnRemoved(questID)
    questID = Num(questID)
    if not questID then return false end
    local done = turnedIn[questID]
    turnedIn[questID] = nil         -- auch ohne Route weg (Fund 8 des code-reviewers vor dem Merge)
    if done then return false end
    if job then
        JobDrop(questID)    -- abgebrochen, während gerechnet wird: danach heraus (Fund 7)
        return false
    end
    local inRoute = false
    for _, s in ipairs(state and state.steps or {}) do
        if HasQuest(s, questID) then inRoute = true end     -- auch die zweite Quest einer gebündelten Abgabe
    end
    if not inRoute then
        LR.Refresh()        -- „Nicht in der Route“ stimmt sonst nicht mehr (mit routeAuto, Wunsch vom 05.12.2026)
        return false
    end
    LR.Compute(false, true)
    return true
end

-- Neue Quest: ihre Stationen an die günstigste Stelle, die übrige Reihenfolge bleibt (QUEST_ACCEPTED); eine Abgabe
-- beim selben NPC wie ein Schritt daneben wird mit ihm gebündelt (LR.Changed). quiet: ohne LR.Changed → Zahl der Stationen
function LR.Insert(questID, quiet)
    questID = Num(questID)
    if questID then LR.skipped[questID] = nil end   -- neu angenommen: nicht mehr übersprungen
    if not (state and questID) then return 0 end
    for _, s in ipairs(state.steps) do
        if HasQuest(s, questID) then return 0 end
    end
    local ctx = LR.Context()
    if not ctx then return 0 end
    local q = LR.ReadQuest(questID, nil, 0)
    if not q.xp then
        -- Mittel der Quests mit EP laut Client (Route und „Nicht in der Route“), wie beim Rechnen – nicht je Schritt
        -- (Ziel-, Händler- und Sammel-Schritte zählten sonst mit; Fund der Gegenprüfung vom 17.11.2026). Ohne eine
        -- solche Quest setzt LR.Stations „EP unbekannt“.
        local known = {}
        for _, s in ipairs(state.steps) do
            if s.kind == "turnin" then
                for _, o in ipairs(LR.QuestsOf(s)) do known[#known + 1] = o end
            end
        end
        for _, e in ipairs(state.outside) do known[#known + 1] = e.quest end
        local mean = LR.MeanXP(known)
        if mean then q.xp, q.xpSrc = mean, "mean" end
    end
    local stations, after, outside = LR.Stations({ q }, ctx, LR.ClientPlaces(ctx.zone))
    -- Abgabe anderswo: nur in der Zone, die die Route schon gewählt hat (LR.NearestZoneOnly; Review vom 24.12.2026);
    -- hat sie noch keine, wird es die Zone dieser Quest
    local sctx = state.ctx
    local allowed
    if sctx and sctx.farZone then
        allowed = { [sctx.farZone] = true }
        if sctx.zone then allowed[sctx.zone] = true end
        for _, s in ipairs(state.steps) do
            local z = LR.StepZone(s)
            if z then allowed[z] = true end
        end
    end
    local _, far = LR.NearestZoneOnly(stations, after, outside, ctx, allowed)
    if sctx and far and not sctx.farZone then sctx.farZone = far end
    local kept = {}
    for _, e in ipairs(outside) do
        if e.reason == "elsewhere" then
            AddOutside(state.outside, e)        -- die Ziele hier kommen trotzdem in die Route
        else
            kept[#kept + 1] = e
        end
    end
    outside = kept
    if #outside > 0 or #stations < 2 then
        for _, e in ipairs(outside) do AddOutside(state.outside, e) end
        return 0
    end
    -- kommt die Abgabe jetzt in die Route, gilt ein alter Eintrag „elsewhere“ derselben Quest nicht mehr
    for k = 2, #stations do
        if stations[k].kind == "turnin" then
            for i = #state.outside, 1, -1 do
                local e = state.outside[i]
                if e.reason == "elsewhere" and e.quest and e.quest.id == questID then table.remove(state.outside, i) end
            end
        end
    end
    -- Gruppen: 1 = Spieler, dann die vorhandenen Schritte, dann die neuen Stationen
    local groups, order = { ctx.start }, { 1 }
    for _, s in ipairs(state.steps) do
        groups[#groups + 1] = s
        order[#order + 1] = #groups
    end
    local new, map = {}, {}
    for k = 2, #stations do
        local st = stations[k]
        -- Halt „Dungeon X“ für einen Dungeon, der schon in der Route steht: die Ziele kommen dorthin, die Abgabe danach
        -- (ein Halt je Dungeon, P3-ezQuest-02)
        local into
        if st.dungeonKey then
            for g = 2, #groups do
                local s = groups[g]
                if s.kind == "obj" and s.dungeonKey == st.dungeonKey and s.parts then into = g break end
            end
        end
        if into then
            local s = groups[into]
            for _, part in ipairs(st.parts or {}) do s.parts[#s.parts + 1] = part end
            LR.SyncParts(s)
            map[k] = into
        else
            groups[#groups + 1] = st
            map[k] = #groups
            new[#new + 1] = #groups
        end
    end
    local deps = {}
    for b, list in pairs(after) do
        local l = {}
        for _, a in ipairs(list) do l[#l + 1] = map[a] end
        deps[map[b]] = l
    end
    -- Abstand vom Ausgang eines Rundgangs zum Ort des nächsten Schritts (RouteAreas.lua: LR.LegDist)
    R().Insert(groups, order, new, { dist = LR.LegDist, after = deps })
    -- eine schwere neue Quest kommt allein nicht zuerst; bräche das den Vorrang, bleibt die Reihenfolge davor
    local placed = {}
    for k, v in ipairs(order) do placed[k] = v end
    LR.HoldBack(groups, order, LR.LegDist, ctx, nil, questID)
    if not StepsValid(groups, order) then
        for k = #order, 1, -1 do order[k] = placed[k] end
    end
    -- auch eine neu aufgenommene Quest: Abgaben anderswo ans Ende (21.11.2026). „Eigene Zone“ ist bewusst die, in der
    -- du jetzt stehst (ctx aus LR.Context), nicht die, für die die Route gerechnet wurde: ohne „Route mitführen“ (routeAuto)
    -- kommt zuerst, was hier liegt; die Ziele der neuen Quest liegen ohnehin hier (LR.Stations, Grund „zone“). Bricht das
    -- den Vorrang, bleibt die Reihenfolge (StepsValid in LR.ZoneLast). Seit dem Spieltest vom 06.12.2026 „Zone zuerst“:
    -- auch kein Hin und Her zwischen den Zonen anderswo (LR.ZoneOk).
    LR.ZoneLast(groups, order, ctx, LR.LegDist)
    local steps = {}
    for pos = 2, #order do steps[#steps + 1] = groups[order[pos]] end
    -- überschneidet sich ein Ziel der neuen Quest mit einem Ziel-Schritt: ein Schritt mit gemeinsamem Rundgang; danach
    -- die Rundgänge mit den neuen Nachbarn (RouteAreas.lua)
    LR.JoinAreas(steps, ctx)
    LR.Tours(steps, ctx.start)
    state.steps = steps
    -- geordnet nach deiner jetzigen Zone: der Prüfschritt „route“ prüft „Zone zuerst“ gegen sie (Fund P1-ezQuest-R1-5)
    if ctx.zone then state.orderZone = ctx.zone end
    if quiet then
        LR.KeepPrecedence(state.steps)
        state.steps = Bundle(state.steps)
    else
        LR.Changed()
    end
    return #new
end

-- Taschen voll bzw. Haltbarkeit niedrig unterwegs: Halt einfügen, ohne neu zu rechnen (BAG_UPDATE_DELAYED,
-- UPDATE_INVENTORY_DURABILITY). Gilt kein Bedarf mehr (Taschen frei, repariert, Haken aus), fallen Halt und Hinweis
-- weg; solange ein Händlerfenster offen ist, kommt kein neuer Halt dazu – sonst setzte jedes verkaufte Stück den Halt
-- beim Händler wieder ein, an dem du gerade stehst (Fund der Gegenprüfung vom 17.11.2026)
function LR.CheckVendor()
    if not state then return false end
    if not LR.VendorNeed() then
        local n = RemoveSteps(function(s) return s.kind == "vendor" end)
        state.vendorHint = nil
        if n > 0 then LR.Changed() end
        return false
    end
    if merchantOpen then return false end
    local ctx = LR.Context()
    if not ctx then return false end
    local added, vendor, detour, need, known, pending, skipped = LR.AddVendor(state.steps, ctx.start, ctx.detour)
    if added then
        state.vendorHint = nil
        LR.Changed()
    elseif need then
        state.vendorHint = LR.VendorHint(vendor, detour, need, known, pending, skipped)
    end
    return added
end

-- Händlerfenster offen: jeder Händlerhalt und der Hinweis sind erledigt (gleich, bei welchem Händler du stehst;
-- sind die Taschen nach dem Schließen noch voll, fügt das nächste BAG_UPDATE_DELAYED wieder einen Halt ein)
function LR.OnMerchant()
    merchantOpen = true
    if not state then return false end
    state.vendorHint = nil
    local n = RemoveSteps(function(s) return s.kind == "vendor" end)
    if n > 0 then LR.Changed() end
    return n > 0
end

function LR.OnMerchantClosed() merchantOpen = false end

-- Neue Ränge beim Lehrer unterwegs (P4-ezQuest-02): ohne Bedarf (nichts wartet, Schalter aus, Lehrer auf dieser Stufe
-- schon besucht) fällt der Halt weg; sonst kommt einer dazu, wenn ein Lehrer fast am Weg liegt → true, wenn eingefügt
function LR.CheckTrainer()
    if not state then return false end
    if not LR.TrainerNeed() then
        local n = RemoveSteps(function(s) return s.kind == "trainer" end)
        if n > 0 then LR.Changed() end
        return false
    end
    local ctx = LR.Context()
    if not ctx then return false end
    local added = LR.AddTrainer(state.steps, ctx.start, ctx.detour)
    if added then LR.Changed() end
    return added
end

-- Bei einem Klassenlehrer gewesen (NPCS_CHANGED, Lehrer der Art „class“): bis zur nächsten Stufe kein Lehrer-Halt mehr
function LR.OnClassTrainer()
    LR.trainerVisited = Num(Core.PlayerLevel and Core.PlayerLevel())
    if not state then return false end
    local n = RemoveSteps(function(s) return s.kind == "trainer" end)
    if n > 0 then LR.Changed() end
    return n > 0
end

-- Zeile des Hinweises: nächster Händler zu weit bzw. noch keiner bekannt (Taschen bzw. Reparatur); ein per Klick
-- ausgelassener Händler trägt den Zusatz „(ausgelassen)“
function LR.VendorHintText(h)
    if h.unknown then return h.need == "repair" and L.ROUTE_VENDOR_NONE_REPAIR or L.ROUTE_VENDOR_NONE end
    if h.elsewhere then return h.need == "repair" and L.ROUTE_VENDOR_ELSEWHERE_REPAIR or L.ROUTE_VENDOR_ELSEWHERE end
    local text = h.need == "repair" and L.ROUTE_VENDOR_HINT_REPAIR or L.ROUTE_VENDOR_HINT
    text = text:format(h.name or "?", math.floor((h.yards or 0) + 0.5))
    if h.skipped then text = text .. L.ROUTE_VENDOR_SKIPPED end
    return text
end

-- Tooltip des Hinweises; liest Questie die Händler der Gegend noch, sagt er das dazu (P3-ezQuest-06). Ein ausgelassener
-- Händler nennt diesen Grund statt „zu weit vom Weg“ (Fund P1-ezQuest-R1-1 der Gegenprüfung vom 14.12.2026).
function LR.VendorHintTip(h)
    local tip = h.unknown and L.ROUTE_VENDOR_NONE_TIP or h.elsewhere and L.ROUTE_VENDOR_ELSEWHERE_TIP
        or h.skipped and L.ROUTE_VENDOR_SKIPPED_TIP or L.ROUTE_VENDOR_HINT_TIP
    if h.pending then tip = tip .. "\n\n" .. L.ROUTE_VENDOR_PENDING end
    return tip
end

-- Ernte in der Nähe des Sammel-Schritts: erledigt
function LR.OnHarvest()
    if not state then return false end
    local s, at = LR.Next(state.steps)
    if not (s and s.kind == "gather") then return false end
    local map, x, y = Core.PlayerPosition()
    if not map then return false end
    local here = { map = map, x = x, y = y }
    if not World(here) or R().WorldDistance(here, s) > LR.REACH then return false end
    table.remove(state.steps, at)
    LR.Changed()
    return true
end

---------------------------------------------------------------------------
-- Menü: Blizzards Zahnrad am Questlog und ezMaps Kartenknopf (Abschnitt „Reise“)
---------------------------------------------------------------------------

local function Tip(entry, title, text, source) return Menu.Tip(entry, title, text, source) end

local function StepIcon(s)
    if s.kind == "gather" then return Menu.ProfessionIcon(s.prof or "") or LR.ICONS.obj end
    return LR.ICONS[s.kind] or LR.ICONS.obj
end

local function AddStep(root, s, n)
    local text = LR.StepText(s, n)
    local tip, source = LR.StepTip(s)
    local entry = Menu.Button(root, text, function()
        LR.Mark(n, true)
        return Menu.Close()
    end)
    Tip(entry, text, tip .. "\n\n" .. L.ROUTE_STEP_CLICK, source)
    Menu.Icon(entry, StepIcon(s))
    return entry
end

-- Haken im Menü (Antwort 5: „Kräuter und Erze“ nur mit Beruf)
local function AddToggles(root)
    local function Toggle(key)
        Tip(Menu.Toggle(root, L["OPT_" .. key], function() return ns.Enabled(key) end, function(on)
            ns.SetSetting(key, on)
            return Menu.Refresh()
        end), L["OPT_" .. key], L["OPT_" .. key .. "_TIP"])
    end
    Toggle("routeAuto")
    -- Reihenfolge der Route (ab Werk seit dem 19.12.2026 „Kürzester Rundweg“; „Quests je Weg“ vom 05.12.2026 und die
    -- Bewertung davor bleiben wählbar)
    local options = {}
    for _, value in ipairs(ns.CHOICES.routeOrder) do options[#options + 1] = { value, L["ROUTE_ORDER_" .. value] } end
    Tip(Menu.Choice(root, L.OPT_routeOrder, options, LR.Order, function(value)
        ns.SetSetting("routeOrder", value)
        return Menu.Refresh()
    end), L.OPT_routeOrder, L.OPT_routeOrder_TIP)
    Toggle("routeCollect")      -- Abgaben je Ort sammeln (Spieltest vom 15.12.2026, RouteWay.lua; ab Werk an)
    Toggle("routeVendor")
    Toggle("routeTrainer")      -- Lehrer am Weg (P4-ezQuest-02, ab Werk an)
    Toggle("routeFlight")       -- Flug-Halt vor einem Schritt in einer anderen Zone (RouteFlight.lua, ab Werk an)
    if LR.HasGather() then Toggle("routeGather") end
    Toggle("routeHard")
    Toggle("routeDungeon")      -- Halt „Dungeon X“ am Eingang (P3-ezQuest-02, ab Werk aus)
    Toggle("routeLine")
    Toggle("routeArea")         -- Nester und Rundgang des laufenden Schritts (RouteAreas.lua)
    Toggle("routeMiniArrow")
    Toggle("routeArrowText")    -- Zeile in der Minikarte (RouteAreas.lua, 24.11.2026)
    -- ohne Klick an Blizzards Zuständen: ab Werk aus, hier sichtbar zum Einschalten (Grundsatz des Nutzers vom 17.11.2026);
    -- „Pfeil beim Weiterrücken mitnehmen“ entfiel mit Nr. 94 der Einstellungs-Prüfung (ezMaps wayTrack gilt)
    Toggle("routeWatch")
    LR.AddTrackToggle(root)     -- ezMaps „Zielverfolgung einschalten“ (Antwort des Nutzers vom 19.12.2026, Nr. 12)
end

-- Eintrag „Leveling-Route“ mit Untermenü → der Eintrag oder nil (Haupt-Schalter aus)
function LR.AddMenu(root)
    if not ns.Enabled("levelRoute") then return nil end
    local label = state and L.ROUTE_MENU_HAS:format(Core.Plural(#state.steps, L.ROUTE_STEPS_ONE, L.ROUTE_STEPS_MANY))
        or L.ROUTE_MENU
    local sub = Tip(Menu.Button(root, label), label, L.ROUTE_MENU_TIP)
    Menu.Icon(sub, LR.ICONS.route)
    local box = Menu.IconRoot(sub, LR.ICONS.route, { titleIcon = LR.ICONS.info })
    if job then
        local text = L.ROUTE_RUNNING:format(job.steps or 0)
        Tip(Menu.Title(box, text), text, L.ROUTE_RUNNING_TIP)
        -- Blizzards Standardwort (T18-22) über Core.Word – den Rückfall hält ezCore
        local cancel = Core.Word("CANCEL")
        Menu.Icon(Tip(Menu.Button(box, cancel, function()
            LR.CancelClick()
            return Menu.Refresh()
        end), cancel, L.ROUTE_CANCEL_TIP), LR.ICONS.clear)
    else
        local text = state and L.ROUTE_REBUILD or L.ROUTE_BUILD
        Tip(Menu.Button(box, text, function()
            LR.Compute(true)
            return Menu.Refresh()
        end), text, L.ROUTE_BUILD_TIP)
    end
    if state then
        local summary = LR.Summary()
        local srcLines = {}
        for src, n in pairs(state.sources or {}) do srcLines[#srcLines + 1] = L.ROUTE_SRC_COUNT:format(LR.SourceText(src), n) end
        table.sort(srcLines)
        Tip(Menu.Title(box, summary), summary, LR.SummaryTip() .. (#srcLines > 0 and ("\n\n" .. table.concat(srcLines, "\n")) or ""))
        -- dezent: wann und wie zuletzt gerechnet (Wunsch des Nutzers vom 18.11.2026: automatisch, ohne Chat-Ausgabe)
        local last = LR.LastText()
        if last then Tip(Menu.Title(box, Core.Grey(last)), last, L.ROUTE_LAST_TIP) end
        local paused = LR.Paused()
        if paused then
            local p = L.ROUTE_PAUSED:format(paused)
            Tip(Menu.Title(box, p), p, L.ROUTE_PAUSED_TIP)
        end
        if #state.steps == 0 then
            Tip(Menu.Title(box, L.ROUTE_EMPTY), L.ROUTE_EMPTY, L.ROUTE_EMPTY_TIP)
        end
        for i = 1, math.min(LR.SHOWN, #state.steps) do AddStep(box, state.steps[i], i) end
        if #state.steps > LR.SHOWN then
            local more = L.ROUTE_MORE:format(#state.steps - LR.SHOWN)
            local list = Tip(Menu.Button(box, more), more, L.ROUTE_MORE_TIP)
            for i = LR.SHOWN + 1, #state.steps do AddStep(list, state.steps[i], i) end
        end
        if #state.steps > 0 then
            Menu.Icon(Tip(Menu.Button(box, L.ROUTE_MARK, function()
                LR.Mark(select(2, LR.Next(state.steps)) or 1, true)
                return Menu.Close()
            end), L.ROUTE_MARK, L.ROUTE_MARK_TIP), LR.ICONS.mark)
            -- Rundgang im laufenden Schritt: das nächste Nest von Hand (Leitlinie 3; etwa wenn ein Nest leer ist)
            local cur = LR.Current()
            if cur and cur.tour and #cur.tour > 1 then
                Menu.Icon(Tip(Menu.Button(box, L.ROUTE_NEST_NEXT, function()
                    LR.NestClick()
                    return Menu.Close()
                end), L.ROUTE_NEST_NEXT, L.ROUTE_NEST_NEXT_TIP), LR.ICONS.mark)
            end
            Menu.Icon(Tip(Menu.Button(box, L.ROUTE_SKIP, function()
                LR.Skip(LR.SkipAt() or 1)
                return Menu.Refresh()
            end), L.ROUTE_SKIP, L.ROUTE_SKIP_TIP), LR.ICONS.skip)
            -- ein optionaler Halt (Händler am Weg) einzeln auslassen (Leitlinie 3; Fund P1-ezQuest-R1-3)
            if LR.OptionalAt() then
                local trainer = LR.OptionalKind() == "trainer"
                local label = trainer and L.ROUTE_SKIP_TRAINER or L.ROUTE_SKIP_VENDOR
                local labelTip = trainer and L.ROUTE_SKIP_TRAINER_TIP or L.ROUTE_SKIP_VENDOR_TIP
                Menu.Icon(Tip(Menu.Button(box, label, function()
                    LR.SkipVendor()
                    return Menu.Refresh()
                end), label, labelTip), LR.ICONS.skip)
            end
        end
        if state.vendorHint then
            local text = LR.VendorHintText(state.vendorHint)
            local h = state.vendorHint
            Tip(Menu.Title(box, text), text, LR.VendorHintTip(h))
        end
        if #state.outside > 0 then
            local text = L.ROUTE_OUTSIDE:format(#state.outside)
            local list = Tip(Menu.Button(box, text), text, L.ROUTE_OUTSIDE_TIP)
            for _, e in ipairs(state.outside) do
                local line = LR.OutsideText(e)
                Tip(Menu.Title(list, line), e.quest.title, line)
            end
        end
        Menu.Icon(Tip(Menu.Button(box, L.ROUTE_CLEAR, function()
            LR.Clear(true)
            return Menu.Refresh()
        end), L.ROUTE_CLEAR, L.ROUTE_CLEAR_TIP), LR.ICONS.clear)
    end
    if not state and not job and ns.Enabled("routeAuto") then
        -- ohne Route sagen, warum noch keine da ist: nach „Route verwerfen“ angehalten, keine Erfahrung bzw. wartet auf
        -- Quests und Ort
        local key = LR.autoHeld and "ROUTE_AUTO_HELD" or LR.NoXP() and "ROUTE_AUTO_NOXP" or "ROUTE_AUTO_WAIT"
        Tip(Menu.Title(box, Core.Grey(L[key])), L[key], L[key .. "_TIP"])
    elseif LR.EmptyAuto() and LR.AutoWanted() then
        Tip(Menu.Title(box, Core.Grey(L.ROUTE_AUTO_EMPTY)), L.ROUTE_AUTO_EMPTY, L.ROUTE_AUTO_EMPTY_TIP)
    end
    if not Map() then
        Tip(Menu.Title(box, L.ROUTE_NO_EZMAP), L.ROUTE_NO_EZMAP, L.ROUTE_NO_EZMAP_TIP)
    end
    Menu.Divider(sub)
    AddToggles(box)
    return sub
end

ns.API.AddLevelRouteMenu = function(root) return LR.AddMenu(root) end

---------------------------------------------------------------------------
-- Befehl, Status, Ereignisse
---------------------------------------------------------------------------

local WORDS_CLEAR = { aus = true, off = true, clear = true, verwerfen = true, discard = true }
local WORDS_NEXT = { weiter = true, next = true, markieren = true, mark = true }
local WORDS_NEST = { nest = true, camp = true }

-- /ezq route [weiter|nest|aus] → true
function LR.Command(rest)
    rest = Core.Trim(rest or ""):lower()
    if WORDS_CLEAR[rest] then
        if not LR.Clear(true) then ns.Print(L.ROUTE_NONE_YET) end
        return true
    end
    if WORDS_NEST[rest] then
        -- zusätzlich zum Knopf „Nächstes Nest markieren“ im Menü der Route (Leitlinie 3)
        if not LR.NestClick() then ns.Print(L.ROUTE_NEST_NONE) end
        return true
    end
    if WORDS_NEXT[rest] then
        if not LR.Mark(select(2, LR.Next(state and state.steps)) or 1, true) then ns.Print(L.ROUTE_NONE_YET) end
        return true
    end
    if not ns.Enabled("levelRoute") then
        ns.Print(L.ROUTE_OFF .. " " .. Core.SettingsPathText("ezQuest", "OPT_HEADER_ROUTE", "OPT_levelRoute", L))
        return true
    end
    LR.Compute(true)
    if state and not job then
        for i = 1, math.min(LR.SHOWN, #state.steps) do ns.Print("  " .. LR.StepText(state.steps[i], i)) end
    end
    return true
end

-- Zeile für /ezq status: Stand der Route, ohne Route der Weg dorthin (Leitlinie 3: Zahnrad am Questlog,
-- Einstellungsseite, Befehl) bzw. warum noch keine automatisch berechnet ist
function LR.StatusLine()
    if not ns.Enabled("levelRoute") then return nil end
    if job then return L.ROUTE_RUNNING:format(job.steps or 0) end
    if state then
        local last = LR.LastText()
        return last and (LR.Summary() .. " – " .. last) or LR.Summary()
    end
    if ns.Enabled("routeAuto") and not LR.autoHeld then
        return (LR.NoXP() and L.ROUTE_STATUS_NOXP or L.ROUTE_STATUS_WAIT):format(ns.SlashCmd("route"))
    end
    return L.ROUTE_STATUS_NONE:format(ns.SlashCmd("route"))
end

ns.OnReady(function()
    local throttled = ns.Throttle(function() ns.Try("LevelRouteLog", LR.OnLogUpdate) end, 0.5)
    -- ohne Route: gespeicherte Aufnahmen der Route aus Blizzards Verfolgung nehmen (nach /reload, Fund 3)
    ns.On("QUEST_LOG_UPDATE", function()
        if state then
            throttled()
        elseif not job then
            ns.Try("LevelRouteRestore", LR.Restore)
            LR.AutoNudge(true)      -- ohne Klick: das Questlog stand beim letzten Versuch noch nicht
        end
    end)
    -- nach einem Ladebildschirm kennt das Spiel deinen Ort wieder (ohne Klick: der letzte Versuch kannte ihn nicht)
    ns.On("PLAYER_ENTERING_WORLD", function() ns.Try("LevelRouteAuto", LR.OnNewPlace) end)
    -- Zonenwechsel: eine leere Route ohne Klick rechnet neu, mit routeAuto auch eine Route für die alte Zone
    -- (Entscheidung des Nutzers vom 18.11.2026; LR.OnNewPlace); sonst rückt eine bestehende weiter (Antwort 8)
    ns.On("ZONE_CHANGED_NEW_AREA", function() ns.Try("LevelRouteAuto", LR.OnNewPlace) end)
    -- auf einem Flug aufgeschoben (LR.OnNewPlace): nach der Landung einmal nachholen
    ns.On("PLAYER_CONTROL_GAINED", function() ns.Try("LevelRouteAuto", LR.AfterTaxi) end)
    -- Abheben: der Flug-Halt ist erledigt (UnitOnTaxi kann kurz danach erst wahr werden – dann beim Ortswechsel bzw.
    -- nach der Landung)
    ns.On("PLAYER_CONTROL_LOST", function()
        local function Look()
            if not LR.OnTaxi() then return false end
            LR.taxiWait = true      -- nach der Landung nachholen (LR.AfterTaxi), auch ohne Zonenwechsel in der Luft
            LR.DropFlights()
            return true
        end
        ns.Try("LevelRouteAuto", function()
            if not Look() then
                C_Timer.After(LR.TAXI_RETRY, function() ns.Try("LevelRouteAuto", Look) end)
            end
        end)
    end)
    ns.On("QUEST_TURNED_IN", function(_, questID) ns.Try("LevelRouteTurnIn", LR.OnTurnedIn, questID) end)
    -- QUEST_REMOVED kann vor QUEST_TURNED_IN kommen: erst kurz danach entscheiden, ob die Quest abgebrochen wurde
    ns.On("QUEST_REMOVED", function(_, questID)
        if not (state or job) then
            -- ohne Route nichts zu entscheiden; ein Merker aus QUEST_TURNED_IN darf aber nicht stehen bleiben (Fund 8)
            local id = Num(questID)
            if id then turnedIn[id] = nil end
            return
        end
        C_Timer.After(LR.REMOVED_WAIT, function() ns.Try("LevelRouteRemoved", LR.OnRemoved, questID) end)
    end)
    ns.On("QUEST_ACCEPTED", function(_, a, b)
        -- Forever/Retail: QUEST_ACCEPTED(questID); ältere Clients: (logIndex, questID)
        local questID = Num(b) or Num(a)
        if questID and job then job.add[#job.add + 1] = questID end     -- nach der Rechnung einfügen (Fund 7)
        if state then
            -- gleich eingefügt (Antwort 8), mit routeAuto kurz danach von deinem Ort neu gerechnet (Wunsch vom 05.12.2026)
            ns.Try("LevelRouteInsert", LR.Insert, questID)
            LR.Refresh()
        else
            LR.AutoNudge(false)
        end
    end)
    ns.On("MERCHANT_SHOW", function() ns.Try("LevelRouteMerchant", LR.OnMerchant) end)
    ns.On("MERCHANT_CLOSED", function() LR.OnMerchantClosed() end)
    -- Lehrer am Weg (P4-ezQuest-02): neue Stufe, gelernte Zauber, gelesener Lehrer
    local trainerCheck = ns.Throttle(function() ns.Try("LevelRouteTrainer", LR.CheckTrainer) end, 1)
    ns.On("PLAYER_LEVEL_UP", function() if state then trainerCheck() end end)
    local bags = ns.Throttle(function() ns.Try("LevelRouteVendor", LR.CheckVendor) end, 1)
    ns.On("BAG_UPDATE_DELAYED", function() if state then bags() end end)
    -- Haltbarkeit fällt auch ohne Änderung der Taschen (Kampf, Tod): Reparierer ebenso unterwegs einplanen
    ns.On("UPDATE_INVENTORY_DURABILITY", function() if state then bags() end end)
    if type(Core.Listen) == "function" then
        Core.Listen("GATHERING_HARVEST", function() ns.Try("LevelRouteHarvest", LR.OnHarvest) end, "ezQuest.LevelRoute")
        -- Questie hat die Händler einer Karte gelesen: mit Bedarf einen Halt einplanen (gedrosselt wie bei den Taschen;
        -- P3-ezQuest-06). Ohne Route oder Bedarf nichts – die Nachricht kommt auch für ezMaps Fragen.
        Core.Listen("QUESTIE_TOWNSFOLK", function()
            if state and not job and LR.VendorNeed() then bags() end
            if state and not job and LR.TrainerNeed() then trainerCheck() end
        end, "ezQuest.LevelRoute")
        Core.Listen("SPELLS_KNOWN_CHANGED", function() if state then trainerCheck() end end, "ezQuest.LevelRoute")
        Core.Listen("SPELLS_TRAINER_CHANGED", function() if state then trainerCheck() end end, "ezQuest.LevelRoute")
        Core.Listen("NPCS_CHANGED", function(id, kind)
            if kind ~= "trainer" or id == nil or not (Core.Npcs and Core.Npcs.Get) then return end
            local e = Core.Npcs.Get(id)
            if type(e) == "table" and e.trainer == "class" then ns.Try("LevelRouteTrainer", LR.OnClassTrainer) end
        end, "ezQuest.LevelRoute")
        -- ein vergessener Twink (Core.ForgetChar): seine gemerkten Aufnahmen streichen
        Core.Listen("CHAR_FORGOTTEN", function(key)
            if key ~= nil and type(ns.db) == "table" and type(ns.db.routeWatched) == "table" then ns.db.routeWatched[key] = nil end
        end, "ezQuest.LevelRoute")
    end
    -- Spielbefund vom 19.11.2026: beim Öffnen der Weltkarte von deinem jetzigen Ort neu (LR.OnMapShown)
    ns.WhenAddOnLoaded("Blizzard_WorldMap", function() ns.Try("LevelRouteMap", LR.HookMap) end)
    -- Wunsch des Nutzers vom 18.11.2026: nach dem Einloggen von selbst rechnen (kurz warten, bis Questlog und Ort stehen)
    LR.AutoSchedule(LR.AUTO_DELAY)
end)

ns.OnSettingChanged(function(key)
    if key == "levelRoute" and not ns.Enabled("levelRoute") then
        LR.Clear()
    elseif (key == "levelRoute" or key == "routeAuto") and ns.Enabled(key) then
        -- eingeschaltet: gleich rechnen, ohne Route (auch nach „Route verwerfen“ – das Einschalten ist der Wunsch)
        LR.autoHeld = false
        LR.AutoSchedule()
    elseif key == "routeLine" or key == "routeMiniArrow" or key == "routeArea" then
        ns.Try("LevelRoutePath", LR.DrawPath)
        ns.Try("LevelRouteNest", LR.UpdateNestTicker)   -- der Pfeil läuft die Nester mit ab (RouteAreas.lua)
    elseif key == "routeArrowText" then
        ns.Try("LevelRouteArrow", LR.DrawArrow)
        ns.Try("LevelRouteNest", LR.UpdateNestTicker)
    elseif key == "routeMiniArrowSize" then
        ns.Try("LevelRouteArrow", LR.DrawArrow)     -- nur der Pfeil, nicht die Linie auf der Weltkarte
    elseif key == "routeWatch" then
        ns.Try("LevelRouteWatch", LR.Watch)
    elseif state and (key == "routeVendor" or key == "routeTrainer" or key == "routeFlight" or key == "routeGather" or key == "routeHard"
        or key == "routeCollect"
        or key == "routeDungeon"
        or key == "routeDetour"
        or key == "routeVendorFree" or key == "routeOrder") then
        LR.Compute(false, true)     -- eine geänderte Einstellung gilt sofort für die gezeigte Route
    end
end)

-- Pfeil beim Weiterrücken für die beim Update Umgestellten (ns.MigrateSettings1911, Merker routeArrowOff1911Was):
-- angehalten, bis der Spieler am Hinweis der Weltkarte (ezCores Core.OptInHint) „Einschalten“ klickt.
function LR.ArrowHeld()
    return type(ns.db) == "table" and ns.db.routeArrowOff1911Was == true
end

function LR.RegisterArrowHint()
    local Hint = Core.OptInHint
    if not (Hint and Hint.Register) then return false end
    return Hint.Register("ezQuest.routeArrow", {
        owner = "ezQuest",
        window = "map",
        label = function() return L.OPTIN_LABEL_routeArrow end,
        what = function() return L.OPTIN_routeArrow end,
        isOn = function() return not LR.ArrowHeld() end,
        enable = function()
            if type(ns.db) == "table" then ns.db.routeArrowOff1911Was = nil end
            return not LR.ArrowHeld()
        end,
        applies = LR.ArrowHeld,
        switchedOff = LR.ArrowHeld,
    })
end
LR.RegisterArrowHint()
