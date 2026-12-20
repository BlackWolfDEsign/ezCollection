local _, ns = ...
local Core = ezCore
local Spells = Core.Spells

-- Zustand der Rotation je Sitzung: was der Motor nicht aus dem Spiel lesen kann und sich deshalb merkt.
--   Eröffnung       offen nach Zielwechsel, Kampfende, Wechsel oder Anpassung der Rotation; zu, sobald im Kampf
--                   kein Eröffnungsschritt mehr fällig oder unbekannt ist (Rotation.Evaluate schließt sie)
--   once            Schritte „einmal je Gegner / je Kampf“: abgehakt nach dem eigenen erfolgreichen Zauber
--   Zähler          Ladungen für Zyklen (rotation.counters): aus der Aura, sonst aus den eigenen Zaubern gezählt
--   Ersatzuhr       wann ein eigener Zauber zuletzt gewirkt wurde – für Restzeiten, die das Spiel sperrt
--   hold            läuft gerade der eigene Zauber oder Kanal eines Schritts?
--   autorepeat      läuft der automatische Schuss bzw. Zauberstab? (Ereignisse START/STOP_AUTOREPEAT_SPELL)
--   Abklingzeiten   eigene, die das Spiel im Kampf sperrt: zuletzt offen gelesen, sonst eigener Zauber plus Dauer
--                   (State.Cooldown, Welle 27, Paket modul/ezcombat-abklingzeit)
--   gesehen         Auren, die dieser Charakter schon einmal hatte (ezCombatDB.rotationSeen, Ersatz für Talente)
--
-- Eigener erfolgreicher Zauber (UNIT_SPELLCAST_SUCCEEDED, gerufen aus Auras.lua) – der Name in dieser Reihenfolge:
--   1. Zauber-ID lesbar → ihr Name
--   2. sonst der Schritt, dessen Zauber bei der letzten Bewertung (höchstens 0,5 s alt) „wird gerade gewirkt“ war
--      (C_Spell.IsCurrentSpell, nie gesperrt) – je Name nur für einen Erfolg (ConsumeCurrent). Ist nur Dauerfeuer
--      „aktuell“ (Stab, Automatischer Schuss) und wurde eben ein anderer Zauber gedrückt, der gelungen sein kann
--      (Decisive: seine Abklingzeit läuft nicht, der Druck lag nicht in der globalen Abklingzeit), gilt 3 statt 2
--   3. sonst – nur mit „Mitzählen“ (rotationEstimate) – der zuletzt gedrückte Aktionsknopf, wenn der Druck höchstens
--      Zauberzeit + 1 s zurückliegt (erschlossen, nicht gelesen) – je Druck nur für einen Erfolg, gleich woher dessen
--      Name kam (spent)
--   4. sonst nichts; für once-Schritte mit Abklingzeit gilt zusätzlich: Beginnt im Kampf ihre Abklingzeit, sind sie
--      gewirkt (State.WatchCooldowns). Ein solcher Zauber ohne Namen entwertet jedes zuletzt offen gelesene „bereit“
--      bzw. „fehlt“ (ForgetStaleReads) – er kann es überholt haben.
-- Nichts hier rechnet mit gesperrten Werten: IDs und GUIDs laufen über ns.Num/ns.Plain.
--
-- Blizzards Regeln (Prüfung 17.11.2026, V1 und Risiko 1; entschieden vom Nutzer am 17.11.2026): Alles, was ein im
-- Kampf gesperrtes Wissen aus den eigenen Zaubern nachbaut – Restzeiten aus Zauber plus Dauer, „nie gewirkt heißt
-- fehlt bzw. bereit“, „Dauer vergangen heißt bereit“, „keine eigene Abklingzeit laut Tabellen heißt bereit“,
-- gezählte Ladungen und der Zaubername aus dem gedrückten Knopf –, gilt nur mit „Mitzählen“ (State.Estimating,
-- ab Werk aus). Ohne bleibt ein gesperrter Wert unbekannt: Der Schritt wird übersprungen und in /ezk status genannt.
-- Offen gelesene Werte (auch die letzte offene Lesung, „bereit“ laut Spiel, „wird gerade gewirkt“) gelten immer.
local State = {}
ns.RotationState = State

-- „Mitzählen, wenn das Spiel Werte sperrt“ (rotationEstimate) an? Die eine Stelle, an der der Motor das fragt.
function State.Estimating()
    return ns.S ~= nil and ns.S.rotationEstimate == true
end
local Estimating = State.Estimating

-- „Eigene DoTs mitzählen“ (rotationCountDots, ab Werk an; Entscheidung vom 15.12.2026, Ausnahme zu V1 in
-- docs/blizzard-regeln.md): Ein eigener Zauber auf das Ziel, dessen Namen das Spiel offen nannte (Regeln 1 und 2 im
-- Dateikopf, nie der gedrückte Knopf), gilt mit der Dauer laut Client, bis das Spiel die Aura wieder herausgibt –
-- auch ohne „Mitzählen“. Nur eigene Debuffs auf dem Ziel, nie „nie gewirkt heißt fehlt“, keine Annahme ohne Dauer
-- laut Client; Buffs, Abklingzeiten und Ladungen bleiben bei „Mitzählen“ (State.OwnAura).
function State.CountingDots()
    return ns.S ~= nil and ns.S.rotationCountDots == true
end

-- „Eigene Buffs mitzählen“ (rotationCountBuffs, ab Werk an; Vorschlag V-3, Freigabe des Nutzers vom 20.12.2026): wie
-- „Eigene DoTs mitzählen“, aber für eigene Buffs, die laut Client-Tabellen nur auf den Wirkenden gehen
-- (ezCore.ClientData.SelfBuff – jede Wirkung nur auf dich, keine Aufladungen, kein Schild, keine Gestalt). Ein solcher
-- Zauber legt seine Aura immer auf dich; sie gilt ab dem eigenen Wurf mit der Dauer laut Client, bis das Spiel die
-- Auren wieder herausgibt. Nur der Spieler, nie „nie gewirkt heißt fehlt“, ohne Dauer laut Client unbekannt.
function State.CountingBuffs()
    return ns.S ~= nil and ns.S.rotationCountBuffs == true
end

-- Dauer eines eigenen Buffs nur auf dich laut Client (State.CountingBuffs) oder nil: id oder der höchste Rang des
-- Namens (ns.SpellIDOf); seconds: Dauer des Schritts (Rotation.AuraSeconds). 0 („bis zum Abbrechen“) → math.huge.
function State.SelfBuffSeconds(id, name, seconds)
    local CD = Core.ClientData
    if not (CD and CD.SelfBuff) then return nil end
    id = ns.Num(id)
    if not id and type(name) == "string" and ns.SpellIDOf then id = ns.Num(ns.SpellIDOf(name)) end
    if not id or CD.SelfBuff(id) ~= true then return nil end
    local total = ns.Num(seconds) or (CD.AuraDuration and CD.AuraDuration(id))
    if total == 0 then return math.huge end
    if total and total > 0 then return total end
    return Spells.AuraSeconds(id) or State.DescriptionSeconds(id)
end

local CURRENT_WINDOW = 0.5      -- Sekunden: so alt darf „wird gerade gewirkt“ sein
local BUTTON_EXTRA = 1          -- Sekunden über der Zauberzeit, die ein Knopfdruck zurückliegen darf
local QUEUE_WINDOW = 0.4        -- Sekunden vor dem Ende, in denen das Spiel einen Druck einreiht (SpellQueueWindow ab Werk)
local SAME_CAST = 0.2           -- Sekunden, in denen Kanalbeginn und Erfolg desselben Zaubers zusammen eintreffen
local CAST_MAX = 60             -- Sekunden: länger läuft kein eigener Zauber oder Kanal (Schutz vor verpasstem Ende)
-- Grenzen der Zähler (rotation.counters; Gesamtreview 18.11.2026, T7-NE1): max ist eine ganze Zahl von 1 bis
-- COUNTER_MAX, gain/spend ganze Zahlen von 0 bis max, fallback.seconds über 0 bis COUNTER_SECONDS_MAX. Die Prüfung
-- eigener und geteilter Rotationen (RotationOwn.lua, CounterOK) nimmt dieselben Werte; Count bleibt auch ohne sie
-- begrenzt (keine Endlosschleife bei max < 0, keine Riesenschleife bei gain = 1e8).
State.COUNTER_MAX = 20
State.COUNTER_SECONDS_MAX = 600

local opening = true
local done = {}                 -- [Schlüssel] = "target" | "combat"
local castAt = {}               -- [Zaubername] = { at = Zeit, epoch = Ziel-Zähler }
local lastCastAt                -- Zeit des letzten eigenen Zaubers (gleich welcher, nur kein Schuss; Vorlauf: gezählte
                                -- globale Abklingzeit)
local lastBeganAt               -- Beginn dieses Zaubers (Zauberzeit davor): ab da läuft die globale Abklingzeit
local counters = {}             -- [Name] = { value, at } oder { entries = { Zeit … } } (each)
local cooldownSeen = {}         -- [Schlüssel] = lief die Abklingzeit beim letzten Blick?
local casting                   -- { name, since, channel }
local autorepeat                -- nil (noch kein Ereignis), true, false
local current                   -- { names = { … }, at = Zeit }: bei der letzten Bewertung „wird gerade gewirkt“
local castSource = "none"
local targetEpoch, lastGUID = 0, nil
local active = {}               -- { rotation, steps }: zuletzt bewertete Rotation
-- Nachgeführte eigene Auren (State.OwnAura): [Name] = { at, id } (eigener Zauber) bzw. { expires, read = true }
-- (zuletzt vollständig offen gelesen) – für den Spieler und je Ziel (GUID, gesperrt: Ziel-Zähler). any: je Ziel die
-- zuletzt vollständig offen gelesenen Debuffs gleich welcher Quelle (für Schritte mit mine = false). read: je Ziel die
-- Zeit der letzten vollständig offenen Lesung der eigenen Debuffs (State.OwnAura: offen gelesen „fehlt“).
-- stray: [Name] = { at, plates } des jüngsten eigenen Wurfs, der an einen anderen ging oder gegangen sein kann
-- ("elsewhere", "unsure"; State.StrayCastAt) – plates: Nummern der Plaketten, die ihn bekommen haben können (nil: jeder
-- andere Gegner); evicted: [Schlüssel] = true, wenn sein Wissen herausfiel (State.KeyAura)
local function NewOwn() return { player = {}, targets = {}, order = {}, any = {}, read = {}, stray = {}, evicted = {} } end
local own = NewOwn()
local forever = {}              -- [Name] = true: offen ohne Ablauf gesehen (Gestalt, Aura) – ein eigener Zauber hält
local OWN_TARGETS = 10          -- so viele Gegner merkt sich die Nachführung (die ältesten fallen heraus)
State.GUESS_SECONDS = 12        -- Annahme: Dauer eines DoTs/Buffs, wenn weder eine offene Lesung noch die
                                -- Zauberbeschreibung des Clients sie nennt (kürzeste übliche DoT-Dauer – lieber
                                -- einmal zu früh erneuern als nie setzen)
local described = {}            -- [Zauber-ID] = Sekunden | false: Dauer aus der Zauberbeschreibung
-- Eigene Abklingzeiten (State.Cooldown): [Name] = { at, when, src = "cast" | "seen" } (Beginn gezählt),
-- { expires, when, src = "read" } (offen gelesen) oder { ready = true, when } (das Spiel sagte offen „bereit“)
local cdRun = {}
local cdLearned = {}            -- [Name] = Sekunden: volle Dauer, offen gelesen (Talente eingerechnet)

---------------------------------------------------------------------------
-- Eröffnung, once
---------------------------------------------------------------------------

function State.Opening() return opening end
function State.OpenOpening() opening = true end
function State.CloseOpening() opening = false end

function State.Done(key) return key ~= nil and done[key] ~= nil end

-- scope: "target" (Standard) oder "combat" – bestimmt, wann das Häkchen wieder fällt.
function State.MarkDone(key, scope)
    if key == nil then return end
    done[key] = scope == "combat" and "combat" or "target"
end

---------------------------------------------------------------------------
-- Zuletzt bewertete Rotation (Rotation.Evaluate und EvaluatePrep melden sie)
---------------------------------------------------------------------------

function State.Use(rotation, steps)
    active.rotation, active.steps = rotation, steps
end

local function ActiveSteps()
    if active.steps then return active.steps, active.rotation end
    local Rotation = ns.Rotation
    if not Rotation then return {}, nil end
    local rotation = Rotation.Selected()
    return Rotation.Steps(rotation), rotation
end

local function StepName(step)
    local _, name = ns.Rotation.StepSpell(step)
    return name
end

---------------------------------------------------------------------------
-- Nachgeführte eigene Auren (Spieltest 15.11.2026, Befund 1: „der überspringt iwie rotation“)
---------------------------------------------------------------------------
-- Im Kampf sperrt Forever die Auren (C_UnitAuras.GetUnitAuraInstanceIDs wirft, jede Aura ist ein gesperrter Wert;
-- docs/archiv/probe-ergebnis-2026-11-14.md, Abschnitte 4 und 7). Dann wüsste die Rotation nie, ob ein eigener DoT oder Buff
-- fehlt, und übersprang „Fehlt oder läuft aus“ – nach Feuerbrand kam sofort der Zauberstab. Deshalb führt sie selbst
-- nach, was sie weiß:
--   - zuletzt vollständig offen gelesen (Rotation.UnitAuras außerhalb der Sperre): Name und Ablaufzeit,
--   - eigener erfolgreicher Zauber (State.OnOwnCast, Name nach der Regel im Dateikopf) auf das jetzige Ziel bzw. auf
--     den Spieler, mit der Dauer aus dem Client: offen gelernt (ezCore.Spells.AuraSeconds), sonst aus der
--     Zauberbeschreibung (State.DescriptionSeconds – im Kampf lesbar; eine offene Lesung eines DoTs gelingt auf
--     Forever fast nie, denn DoTs liegen nur im Kampf), erst dann die Annahme State.GUESS_SECONDS.
-- „Nie gewirkt auf dieses Ziel (und nicht offen gesehen)“ heißt „fehlt“ (wie es gilt: State.OwnAura). Unter welchem
-- Schlüssel das Wissen über das Ziel liegt (TargetKey), in dieser Reihenfolge:
--   1. seine GUID, wenn sie lesbar ist (zurück zu einem Gegner: sein Wissen bleibt),
--   2. sonst der Schlüssel, der für diesen Ziel-Zähler schon galt (jeder Zielwechsel zählt weiter, PLAYER_TARGET_CHANGED):
--      Wird die GUID desselben Ziels erst im Kampf gesperrt (UnitGUID ist bei gesperrter Identität geheim – laut
--      Forever-Quelle SecretWhenUnitIdentityRestricted, in Instanzen zu erwarten), bleibt es die zuletzt offen gelesene
--      GUID – sonst lägen die Lesung vor dem Kampf und die eigenen Zauber unter der GUID, gefragt würde im Kampf unter
--      dem Zähler (Review vor dem Merge, 14.12.2026),
--   3. sonst die Namensplakette des Ziels (Spieltest vom 20.12.2026, Hexenmeister im Dungeon: „A gedottet, zu B, zurück
--      zu A – A hat alle DoTs, die Rotation verlangt alles neu“; im Dungeon sind UnitGUID, UnitName, UnitIsUnit und
--      GetRaidTargetIndex gesperrt, der Zähler machte A nach der Rückkehr zu einem neuen Ziel). Abschnitt „Plaketten“,
--   4. sonst der Ziel-Zähler: neues Ziel, nichts bekannt – lieber einmal zu viel „fehlt“ als ein falsches „läuft“.
-- Kampfende leert das Wissen über die Gegner (danach liest die Rotation wieder offen). Gesperrte Werte laufen über
-- ns.Plain/ns.Num.
local seenKey = { epoch = -1, key = nil }

---------------------------------------------------------------------------
-- Plaketten: das Ziel wiedererkennen, wenn seine GUID gesperrt ist
---------------------------------------------------------------------------
-- C_NamePlate.GetNamePlateForUnit("target") ist nicht gesperrt (NamePlateDocumentation.lua, Build 1.60.1.71427: keine
-- Sperre, nur SecretArguments = "AllowedWhenUntainted") und gibt den Rahmen der Plakette. Blizzard hängt einen Rahmen
-- bei NAME_PLATE_UNIT_ADDED an einen Gegner und löst ihn bei NAME_PLATE_UNIT_REMOVED wieder (Blizzard_NamePlates.lua,
-- OnNamePlateAdded/OnNamePlateRemoved); dazwischen gehört er genau diesem Gegner. Deshalb:
--   - Jedes ADDED gibt dem Rahmen eine neue Nummer, jedes REMOVED nimmt sie ihm. Ohne gesehenes ADDED (etwa nach /reload
--     schon da) gilt der Rahmen nicht – lieber der Zähler.
--   - Lässt sich der Rahmen zu einem Ereignis nicht bestimmen (Token gesperrt, Abfrage scheitert), verfallen alle
--     Nummern – kein Rahmen darf dann ein früheres Wissen tragen.
--   - Zur Nummer merkt sich die Rotation offene, je Gegner feste Werte (Stufe, Einstufung, Ressource: UnitLevel,
--     UnitClassification, UnitPowerType – laut Forever-Quelle nicht gesperrt). Weichen sie ab, ist es ein anderer
--     Gegner (neue Nummer); ist einer gesperrt, gilt die Plakette nicht. Gleiche Werte beweisen nichts, sie sind nur
--     eine Bremse, falls ein Ereignis ausbliebe.
--   - Der Schlüssel, der für den Gegner galt (GUID, Zähler oder „plate:<Nummer>“), hängt an der Nummer: Kommt das Ziel
--     mit derselben Plakette wieder, gilt sein Wissen weiter.
--   - Erscheint die Plakette des Ziels erst nach dem Zielwechsel (Dungeon-Bericht vom 20.12.2026: A angewählt, Plakette
--     danach; As DoTs lagen unter „epoch:11“, zurück bei A fragte die Rotation unter „plate:9“ – nichts), übernimmt sie
--     den Schlüssel, unter dem dieses Ziel schon geführt wird – aber erst ein Bild nach ADDED (BindLatePlate): Dann
--     sind alle Zuhörer von PLAYER_TARGET_CHANGED gelaufen, und nur wenn der Ziel-Zähler dabei gleich blieb, die
--     Plakette noch dieselbe Nummer trägt, GetNamePlateForUnit("target") genau diesen Rahmen gibt (nicht gesperrt) und
--     die Merkmale denen beim ersten Bestimmen unter dem Zähler gleichen. UnitIsUnit bremst nur mit offenem „nein“
--     (gesperrt in Instanzen möglich: UnitComparisonRestricted; im Dungeon-Bericht vom 20.12.2026 offen). Sonst bleibt
--     sie ohne Schlüssel.
-- Ohne Plakette (abgeschaltet, außer Sicht, verbotene Plakette) bleibt der Zähler wie zuvor.
local plates = setmetatable({}, { __mode = "k" })   -- [Rahmen] = { serial, print, key }
local plateSerial = 0
State.plateStats = { added = 0, removed = 0, lost = 0 }

local function PlateFrame(unit)
    local api = rawget(_G, "C_NamePlate")
    local get = type(api) == "table" and api.GetNamePlateForUnit
    if type(get) ~= "function" or ns.IsSecret(unit) then return nil end
    local ok, frame = pcall(get, unit)
    if not ok or ns.IsSecret(frame) or type(frame) ~= "table" then return nil end
    return frame
end
State.PlateFrame = PlateFrame

-- Offene, je Gegner feste Werte als Text; nil, wenn einer gesperrt, unlesbar oder nicht genannt ist (auch die
-- Ressource: UnitPowerType ohne Kürzel gilt wie gesperrt).
local function PlatePrint(unit)
    local level = ns.Num((Core.PlainCall(rawget(_G, "UnitLevel"), unit)))
    local rank = Core.PlainCall(rawget(_G, "UnitClassification"), unit)
    local _, power = Core.PlainCall(rawget(_G, "UnitPowerType"), unit)
    if not level or type(rank) ~= "string" or type(power) ~= "string" then return nil end
    return ("%d|%s|%s"):format(level, rank, power)
end
State.PlatePrint = PlatePrint

-- Eintrag der Plakette des Ziels oder nil (keine, ohne gesehenes ADDED, Werte gesperrt).
local function TargetPlate()
    local frame = PlateFrame("target")
    local entry = frame and plates[frame]
    if not entry then return nil end
    local print = PlatePrint("target")
    if not print then return nil end
    if entry.print and entry.print ~= print then
        -- derselbe Rahmen, ein anderer Gegner: ein Ereignis fehlte – neue Nummer, kein früheres Wissen
        plateSerial = plateSerial + 1
        entry = { serial = plateSerial, token = entry.token }
        plates[frame] = entry
        State.plateStats.lost = State.plateStats.lost + 1
    end
    entry.print = print
    return entry
end

local function OnPlate(event, token)
    local frame = not ns.IsSecret(token) and type(token) == "string" and PlateFrame(token) or nil
    if not frame then
        for key in pairs(plates) do plates[key] = nil end
        State.plateStats.lost = State.plateStats.lost + 1
        if State.OnPlatesChanged then State.OnPlatesChanged(nil, "lost") end
        return
    end
    if event == "NAME_PLATE_UNIT_ADDED" then
        plateSerial = plateSerial + 1
        -- ein Token gehört genau einer Plakette: ein anderer Rahmen mit demselben Token verpasste sein REMOVED
        for other, entry in pairs(plates) do
            if other ~= frame and entry.token == token then plates[other] = nil end
        end
        plates[frame] = { serial = plateSerial, token = token }   -- token: Abschnitt „Mehrere Gegner“ (Gegnerzahl)
        State.plateStats.added = State.plateStats.added + 1
        State.BindLatePlate(frame, token, plateSerial, targetEpoch)
    else
        plates[frame] = nil
        State.plateStats.removed = State.plateStats.removed + 1
    end
    if State.OnPlatesChanged then State.OnPlatesChanged(frame, event) end   -- PlateDots.lua (V-1)
end
State.OnPlate = OnPlate

-- Spät erschienene Plakette des Ziels an den schon geltenden Schlüssel hängen (siehe oben). now: in Prüfungen sofort.
State.plateStats.bound = 0
function State.BindLatePlate(frame, token, serial, epoch, now)
    local function Bind()
        local entry = plates[frame]
        if not entry or entry.serial ~= serial or entry.key or epoch ~= targetEpoch then return end
        if seenKey.epoch ~= targetEpoch or seenKey.way ~= "epoch" or seenKey.serial ~= nil or not seenKey.key then return end
        local same = Core.PlainCall(rawget(_G, "UnitIsUnit"), "target", token)
        if same == false then return end
        if TargetPlate() ~= entry then return end
        if not seenKey.print or entry.print ~= seenKey.print then return end   -- Stufe, Einstufung, Ressource wie beim Anwählen
        entry.key, seenKey.serial = seenKey.key, serial
        State.plateStats.bound = State.plateStats.bound + 1
    end
    if now or not (C_Timer and C_Timer.After) then return Bind() end
    C_Timer.After(0, Bind)
end
ns.On("NAME_PLATE_UNIT_ADDED", OnPlate)
ns.On("NAME_PLATE_UNIT_REMOVED", OnPlate)

-- Welcher Schlüssel gilt und warum: Schlüssel, Weg ("guid" | "plate" | "epoch"; unter demselben Ziel-Zähler der Weg
-- des ersten Bestimmens), Eintrag der Plakette (oder nil). Für TargetKey und den Prüfschritt „zielkennung“.
-- Die Plakette übernimmt den Schlüssel nur, wenn sicher ist, dass sie zum jetzigen Ziel gehört: offene GUID, eben über
-- sie bestimmt, oder dieselbe Nummer wie beim ersten Bestimmen unter diesem Zähler. Sonst (unter dem Zähler zuerst ohne
-- Plakette bestimmt) nicht – fragte ein anderer Zuhörer von PLAYER_TARGET_CHANGED vor dem Weiterzählen, hinge sonst die
-- Plakette des neuen Ziels am Wissen des alten.
local function ResolveKey()
    local guid = ns.Plain(UnitGUID and UnitGUID("target"))
    local plate = TargetPlate()
    local serial = plate and plate.serial or nil
    local key, way, sure
    if type(guid) == "string" and guid ~= "" then
        key, way, sure = guid, "guid", true
    elseif seenKey.epoch == targetEpoch and seenKey.key then
        key, way = seenKey.key, seenKey.way
        sure = serial ~= nil and seenKey.serial == serial
        serial = seenKey.serial
    elseif plate and plate.key then
        key, way, sure = plate.key, "plate", true
    elseif plate then
        key, way, sure = "plate:" .. plate.serial, "plate", true
    else
        key, way = "epoch:" .. targetEpoch, "epoch"
        seenKey.print = PlatePrint("target")   -- Merkmale beim ersten Bestimmen (BindLatePlate vergleicht sie)
        -- GUID gesperrt und keine Plakette: für den Hinweis in /ezk status merken (vom Nutzer am 20.12.2026: „Ja, Hinweis“)
        if UnitGUID and Core.IsSecret(UnitGUID("target")) then
            State.unrecognizedAt = GetTime()
            if State.EnemyPlatesOn() == false then State.AnnounceUnrecognized() end
        end
    end
    seenKey.epoch, seenKey.key, seenKey.serial, seenKey.way = targetEpoch, key, serial, way
    if plate and sure then plate.key = key end
    return key, way, plate
end

local function TargetKey()
    return (ResolveKey())
end

-- Für den Prüfschritt „zielkennung“: Schlüssel, Weg, Plakette (Nummer) und was unter dem Schlüssel gemerkt ist.
function State.TargetKeyInfo()
    local key, way, plate = ResolveKey()
    local names = {}
    for name in pairs(own.targets[key] or {}) do names[#names + 1] = name end
    table.sort(names)
    return { key = key, way = way, serial = plate and plate.serial or nil, print = plate and plate.print or nil,
        known = names, read = own.read[key] ~= nil, epoch = targetEpoch }
end

-- Dauer in Sekunden aus einem Beschreibungstext des Clients („im Verlauf von 24 Sek.“, „4 Sek. lang“, „over 18 sec“,
-- „30 Min.“, „1 hour“). Nennt der Text mehrere verschiedene Dauern, entscheidet die Wendung „im Verlauf von“, „über“
-- bzw. „over“ davor, sonst nil (lieber die Annahme als eine falsche Zahl).
local UNIT_SECONDS = { sek = 1, sec = 1, min = 60, std = 3600, hou = 3600 }
local function Distinct(values)
    local one
    for _, value in ipairs(values) do
        if one and one ~= value then return nil end
        one = value
    end
    return one
end

function State.ParseSeconds(text)
    if type(text) ~= "string" or text == "" then return nil end
    text = text:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", ""):lower()
    local all, over = {}, {}
    local start = 1
    while true do
        local first, last, number, unit = text:find("(%d+[%.,]?%d*)%s*(%a+)", start)
        if not first then break end
        local factor = UNIT_SECONDS[unit:sub(1, 3)]
        local value = factor and tonumber((number:gsub(",", ".")))
        if value and value > 0 then
            value = value * factor
            all[#all + 1] = value
            local before = text:sub(math.max(1, first - 16), first - 1)
            if before:find("verlauf von%s*$") or before:find("über%s*$") or before:find("over%s*$") then
                over[#over + 1] = value
            end
        end
        start = last + 1
    end
    return Distinct(all) or Distinct(over)
end

-- Dauer einer Aura aus der Beschreibung ihres Zaubers (C_Spell.GetSpellDescription; gesperrt oder noch nicht
-- geladen: nil, beim nächsten Mal neu gefragt). Gemerkt je Zauber-ID für die Sitzung.
function State.DescriptionSeconds(id)
    id = ns.Num(id)
    if not id then return nil end
    local cached = described[id]
    if cached ~= nil then return cached or nil end
    local api = rawget(_G, "C_Spell")
    local describe = type(api) == "table" and api.GetSpellDescription
    if type(describe) ~= "function" then return nil end
    local ok, text = pcall(describe, id)
    text = ok and ns.Plain(text) or nil
    if type(text) ~= "string" or text == "" then return nil end
    local seconds = State.ParseSeconds(text)
    described[id] = seconds or false
    return seconds
end

-- Schritte auf „pettarget“: Die Nachführung kennt nur das Ziel des Spielers. Sie gilt für das Ziel des Begleiters
-- nur, wenn beide dasselbe sind (beide GUIDs lesbar und gleich); sonst bleibt der Zustand unbekannt.
function State.PetOnTarget()
    if not UnitGUID then return false end
    local pet, target = ns.Plain(UnitGUID("pettarget")), ns.Plain(UnitGUID("target"))
    return type(pet) == "string" and pet ~= "" and pet == target
end

local function TargetMap(create)
    local key = TargetKey()
    local map = own.targets[key]
    if not map and create then
        map = {}
        own.targets[key] = map
        own.evicted[key] = nil
        own.order[#own.order + 1] = key
        while #own.order > OWN_TARGETS do
            local old = table.remove(own.order, 1)
            own.targets[old], own.any[old], own.read[old] = nil, nil, nil
            own.evicted[old] = true
        end
    end
    return map
end

-- Vollständig offen gelesene Auren (keine gesperrt, keine unlesbar): Sie ersetzen das Wissen über die Einheit.
-- unit: "player" (HELPFUL) oder "target" (eigene: HARMFUL|PLAYER); list: Einträge aus ezCore.Auras.Scan.
function State.NoteOwnRead(unit, list)
    local map, now = {}, GetTime()
    for _, aura in ipairs(type(list) == "table" and list or {}) do
        if not aura.secret and type(aura.name) == "string" then
            local expires = ns.Num(aura.expires)
            if expires == nil then forever[aura.name] = true end
            map[aura.name] = { expires = expires or math.huge, read = true, id = ns.Num(aura.spellId), when = now }
        end
    end
    if unit == "player" then
        own.player = map
    elseif unit == "target" then
        local old = TargetMap(true)
        for name in pairs(old) do old[name] = nil end
        for name, info in pairs(map) do old[name] = info end
        own.read[TargetKey()] = now     -- was hier fehlt, fehlte offen gelesen (State.OwnAura)
    end
end

-- Vollständig offen gelesene Debuffs des Ziels gleich welcher Quelle ("target"|"HARMFUL"): Wissen für Schritte mit
-- mine = false („egal von wem“) – setzt ein Mitspieler den Debuff vor dem Kampf, bleibt er im Kampf bekannt.
function State.NoteAnyRead(list)
    local map, now = {}, GetTime()
    for _, aura in ipairs(type(list) == "table" and list or {}) do
        if not aura.secret and type(aura.name) == "string" then
            map[aura.name] = { expires = ns.Num(aura.expires) or math.huge, read = true, when = now }
        end
    end
    TargetMap(true)
    own.any[TargetKey()] = map
end

-- Eigener Zauber: auf dem Spieler und dem jetzigen Ziel als „gerade gesetzt“ merken (welche Aura er legt, fragt
-- State.OwnAura über den Namen). where: Ziel des Wurfs (Abschnitt „Ziel des Wurfs“) – "elsewhere" legt ihn nicht unter
-- dem jetzigen Ziel ab, "unsure" merkt ihn dort als unsicher (zählt nicht an Plaketten und in der Gegnerzahl).
-- recipients: bei "unsure" die Nummern der Plaketten, die den Wurf statt des Ziels bekommen haben können (nil: unbestimmt).
function State.NoteOwnCast(name, id, now, where, recipients)
    if type(name) ~= "string" or name == "" then return end
    now = now or GetTime()
    local info = { at = now, id = ns.Num(id), when = now, unsure = where == "unsure" or nil }
    own.player[name] = info
    if where ~= "elsewhere" then TargetMap(true)[name] = info end
    if where == "elsewhere" or where == "unsure" then
        own.stray[name] = { at = now, plates = where == "unsure" and type(recipients) == "table" and recipients or nil }
    end
    return info
end

-- Zustand einer eigenen Aura, die das Spiel gerade nicht lesen lässt. unit: "player" oder "target"; names: Namen,
-- unter denen sie liegt (Zauber und Aura, alle Ränge heißen gleich); seconds: Dauer aus dem Client oder nil;
-- any: auch Debuffs anderer Quellen (Schritt mit mine = false, zuletzt offen gelesen, State.NoteAnyRead).
-- → "missing" | "running", Restzeit (nil = unbekannt, math.huge = dauerhaft), Gesamtdauer, geschätzt (Annahme
-- GUESS_SECONDS), Herkunft: "never" (nie gewirkt, nie gesehen – gezählt), "read" (Ablauf aus der letzten offenen
-- Lesung bzw. offen gelesen „fehlt“, seither nicht gewirkt), "forever" (offen ohne Ablauf gesehen), "cast" (eigener
-- Zauber plus Dauer – gezählt; ohne „Mitzählen“ nur für eigene Debuffs auf dem Ziel mit „Eigene DoTs mitzählen“ und
-- Dauer laut Client, State.CountingDots), "missed" (der eigene Zauber kam nicht an und davor lag nichts Bekanntes –
-- fehlt, gezählt; Abschnitt „verfehlt“), "immune" (das Ziel ist gegen den eigenen DoT immun – der Zustand ist nil, die
-- Rotation überspringt ihn auf diesem Ziel; Abschnitt „verfehlt“, Bremse) oder "uncounted" (Zustand nur durch
-- Mitzählen zu erfahren – nie gewirkt bzw. eigener Zauber mit unbekannter Restzeit – und „Mitzählen“
-- (rotationEstimate) ist aus; dann ist auch der Zustand nil).
--
-- Offen gelesen „fehlt“ (Spieltest vom 06.12.2026, Hexenmeister: „dots werden bei ezcombat nicht vorrangig vor anderen
-- fähigkeiten angezeigt wenn sie fehlen“): Ohne „Mitzählen“ galt ein DoT, den ezCombat auf diesem Ziel nie gewirkt sah,
-- im Kampf als unbekannt und wurde übersprungen – nach dem ersten DoT kam sofort der Füller. Zeigte aber die letzte
-- vollständig offene Lesung der eigenen Debuffs dieses Ziels (vor dem Kampf) die Aura nicht, und kam seither kein eigener
-- Zauber dieses Namens, fehlt sie: Ein eigener DoT (mine) kommt nur von dir, jeder eigene Zauber ist hier vermerkt
-- (State.NoteOwnCast), und ein eigener Zauber ohne bestimmbaren Namen verwirft die Lesung (ForgetStaleReads). Das ist
-- eine offene Lesung wie das offen gelesene „bereit“ einer Abklingzeit (State.Cooldown) und gilt darum auch ohne
-- „Mitzählen“ (Blizzards Regeln, Prüfung 17.11.2026: offen Gelesenes gilt immer). Nicht für den Spieler (Buffs legen
-- auch andere auf dich) und nicht für Debuffs anderer Quellen (any). Ein Fehlschlag am Ziel (Abschnitt „verfehlt“)
-- nimmt den eigenen Zauber zurück – danach fehlt die Aura wieder offen gelesen.
local OwnAuraAt
function State.OwnAura(unit, names, seconds, now, any)
    return OwnAuraAt(unit ~= "player" and TargetKey() or nil, unit, names, seconds, now, any)
end

-- Dasselbe für einen Gegner unter seinem Schlüssel (key; Plaketten anderer Gegner, State.PlateDots) – unit "target".
function OwnAuraAt(key, unit, names, seconds, now, any)
    now = now or GetTime()
    local map = (unit == "player" and own.player) or (key ~= nil and own.targets[key]) or {}
    local other = unit ~= "player" and any and key ~= nil and own.any[key] or nil
    local best, bestName
    for _, name in ipairs(type(names) == "table" and names or {}) do
        for _, info in ipairs({ map[name] or false, other and other[name] or false }) do
            -- die Merker „kam nicht an“ und „immun“ gelten nur für die eigene Wirkung (any: ein anderer kann sie gesetzt
            -- haben)
            if info and not ((info.missed or info.immune) and any) and (not best or info.when > best.when) then
                best, bestName = info, name
            end
        end
    end
    -- Ziel immun gegen den eigenen DoT (ApplyMiss, Bremse im Abschnitt „verfehlt“): unbekannt, bis das Ziel wechselt,
    -- der Kampf endet oder das Spiel die Auren wieder offen zeigt – sonst stünde er nach jedem Wurf wieder vorn
    if best and best.immune then return nil, nil, nil, nil, "immune" end
    if not best then
        if unit ~= "player" and not any and (key ~= nil and own.read[key]) then return "missing", nil, nil, nil, "read" end
        -- „nie gewirkt heißt fehlt“ ist ein Schluss aus den eigenen Zaubern, kein gelesener Wert (Blizzards Regeln, V1)
        if not Estimating() then return nil, nil, nil, nil, "uncounted" end
        return "missing", nil, nil, nil, "never"
    end
    -- Eigener Zauber kam nicht an (Abschnitt „verfehlt“, ApplyMiss ohne früheren Stand): wie nie gewirkt – offen gelesen
    -- „fehlt“ gilt weiter; sonst fehlt die Aura als Schluss aus dem eigenen Zauber wie „Zauber plus Dauer“, also nur mit
    -- „Mitzählen“ oder „Eigene DoTs mitzählen“. Ohne Zeitpunkt (sechster Wert nil): Ein Fehlschlag ersetzt keinen anderen
    -- DoT derselben Gruppe (GroupTracked).
    if best.missed then
        if unit ~= "player" and (key ~= nil and own.read[key]) then return "missing", nil, nil, nil, "read" end
        if Estimating() or (unit ~= "player" and State.CountingDots()) then
            return "missing", nil, nil, nil, "missed"
        end
        return nil, nil, nil, nil, "uncounted"
    end
    local left, total, guessed, source
    -- „Eigene DoTs mitzählen“ (State.CountingDots): eigener Zauber auf das Ziel, eigene Debuffs (nicht any), Dauer
    -- laut Client (offen gelernt bzw. Zauberbeschreibung) – ohne sie bleibt es unbekannt wie ohne den Schalter
    local dotSeconds = not best.read and not Estimating() and unit ~= "player" and not any and State.CountingDots()
        and (ns.Num(seconds) or Spells.AuraSeconds(best.id) or State.DescriptionSeconds(best.id)) or nil
    -- „Eigene Buffs mitzählen“ (State.CountingBuffs): eigener Zauber, dessen Aura laut Client nur auf dich geht
    local selfSeconds = not best.read and not best.missed and not Estimating() and unit == "player"
        and State.CountingBuffs() and State.SelfBuffSeconds(best.id, bestName, seconds) or nil
    if best.read then
        left, source = best.expires - now, best.expires == math.huge and "forever" or "read"
    elseif forever[bestName] then
        left, source = math.huge, "forever"     -- dauerhaft (so offen gesehen): gilt, bis offen gelesen „weg“
    elseif Estimating() then
        total = ns.Num(seconds) or Spells.AuraSeconds(best.id) or State.DescriptionSeconds(best.id)
        if not total then total, guessed = State.GUESS_SECONDS, true end
        left, source = total - (now - best.at), "cast"
    elseif dotSeconds then
        total = dotSeconds
        left, source = total - (now - best.at), "cast"
    elseif selfSeconds then
        total = selfSeconds
        left, source = selfSeconds == math.huge and math.huge or total - (now - best.at), "cast"
    else
        -- gewirkt, Restzeit nur durch Mitzählen zu erfahren: auch der Zustand ist unbekannt (Fund 3 des code-reviewers
        -- vor dem Merge – vorher "running" mit Herkunft "uncounted"; die Aufrufer werteten die Herkunft schon aus)
        return nil, nil, nil, nil, "uncounted", best.when
    end
    if left and left <= 0 then return "missing", left, total, guessed, source, best.when end
    return "running", left, total, guessed, source, best.when
end

---------------------------------------------------------------------------
-- Mehrere Gegner (Vorschläge V-1 und V-2, Freigabe des Nutzers vom 20.12.2026: „Alle fünf“)
---------------------------------------------------------------------------
-- Das Wissen je Gegner liegt unter seinem Schlüssel (GUID, „plate:<Nummer>“ oder ein gebundener Ziel-Zähler, Abschnitt
-- „Plaketten“). Eine Plakette trägt einen Schlüssel nur, wenn sie sicher zu dem Gegner gehörte, unter dem er galt
-- (ResolveKey, BindLatePlate) – nur dann zeigt ezCombat dort etwas. Grundsatz des Nutzers vom 20.12.2026: offen
-- zugelassene Werte, nie Ziel wählen oder zaubern, nie einen gesperrten Wert entschlüsseln; ohne Plakette nichts.
--   V-1 State.PlateDots(frame): deine DoTs der gewählten Rotation, die ezCombat auf dem Gegner dieser Plakette laufen
--       weiß – offen gelesen oder gezählt (State.OwnAura unter seinem Schlüssel, also nur mit „Eigene DoTs mitzählen“
--       bzw. „Mitzählen“). Angezeigt von PlateDots.lua.
--   V-2 State.EnemyCount(): Gegner mit Plakette, die mit dir kämpfen – UnitCanAttack, UnitAffectingCombat und
--       UnitThreatSituation je nameplateN offen (gesperrt zählt nicht) – oder auf denen ein eigener DoT gezählt läuft;
--       dazu das Ziel ohne Plakette, wenn es offen mit dir kämpft. Rotation.Aoe() nimmt die Zahl mit „Flächenmodus
--       automatisch“.

-- Schlüssel des Gegners an einer Plakette oder nil (keine gesehene Plakette, noch nie sicher zugeordnet)
function State.PlateKey(frame)
    local entry = frame and plates[frame]
    return entry and entry.key or nil
end

-- Bekannte Plaketten: { { frame, token, key, serial } … } (Reihenfolge nach Nummer)
function State.Plates()
    local list = {}
    for frame, entry in pairs(plates) do
        list[#list + 1] = { frame = frame, token = entry.token, key = entry.key, serial = entry.serial }
    end
    table.sort(list, function(a, b) return a.serial < b.serial end)
    return list
end

-- Ist der jüngste eigene Wurf unter diesen Namen unsicher zugeordnet (Abschnitt „Ziel des Wurfs“)?
local function UnsureCast(map, names)
    local best
    for _, name in ipairs(names or {}) do
        local info = map and map[name]
        if info and (not best or info.when > best.when) then best = info end
    end
    return best ~= nil and best.unsure == true
end

-- Laufende eigene DoTs der gewählten Rotation unter einem Schlüssel → { { name, id, left, total, source, names } … }
-- (zuerst auslaufend; source "cast" = gezählt, "read" = offen gelesen; names = Namen der Aura laut Rotation.TrackNames,
-- für Blizzards Merkmal an der Plakette, PlateDots.Personal); nur endliche Restzeiten, ohne Würfe, die auch
-- an ein Mausziel oder einen Fokus gegangen sein können (Abschnitt „Ziel des Wurfs“)
function State.KeyDots(key, now)
    local out = {}
    if key == nil or not own.targets[key] then return out end
    now = now or GetTime()
    local Rotation = ns.Rotation
    if not (Rotation and Rotation.TrackNames and Rotation.StepSpell) then return out end
    local seen = {}
    for _, step in ipairs((ActiveSteps())) do
        if step.when == "dot" and step.mine ~= false and step.unit ~= "pettarget" then
            local id, name = Rotation.StepSpell(step)
            if name and not seen[name] then
                seen[name] = true
                local durationId = Rotation.DurationID and Rotation.DurationID(step) or id
                local seconds = Rotation.AuraSeconds and Rotation.AuraSeconds(durationId) or nil
                local names = (Rotation.TrackNames(step.aura or step.id, name))
                local state, left, total, _, source = OwnAuraAt(key, "target", names, seconds, now)
                if state == "running" and ns.Num(left) and left > 0 and left ~= math.huge
                    and not (source == "cast" and UnsureCast(own.targets[key], names)) then
                    out[#out + 1] = { name = name, id = ns.Num(id), left = left, total = ns.Num(total), source = source,
                        names = names }
                end
            end
        end
    end
    table.sort(out, function(a, b) return a.left < b.left end)
    return out
end

-- V-1: DoTs am Gegner einer Plakette (siehe oben); ohne Schlüssel leer
function State.PlateDots(frame, now)
    return State.KeyDots(State.PlateKey(frame), now)
end

-- Zeile „DoT fehlt auf einem anderen Gegner“ (Rotation.DotsElsewhere): Zustand eines eigenen DoTs unter dem Schlüssel
-- eines anderen Gegners – dieselben Werte wie State.OwnAura, nur unter key. nil (unbekannt), wenn ezCombat über diesen
-- Gegner nichts weiß: kein Schlüssel, nie etwas unter ihm gemerkt (weder gelesen noch gewirkt) oder sein Wissen fiel
-- heraus (OWN_TARGETS) – sonst hieße „nie gesehen“ dort fälschlich „fehlt“.
function State.KeyAura(key, names, seconds, now)
    if key == nil or not own.targets[key] or own.evicted[key] then return nil end
    return OwnAuraAt(key, "target", names, seconds, now)
end

-- Ist der jüngste eigene Wurf unter diesen Namen auf diesem Gegner unsicher zugeordnet (Mausziel, Fokus)?
function State.KeyUnsure(key, names)
    return key ~= nil and UnsureCast(own.targets[key], names)
end

-- Jüngster eigener Wurf unter diesen Namen, der an einen anderen ging oder gegangen sein kann (Abschnitt „Ziel des
-- Wurfs“: "elsewhere", "unsure") → Zeitpunkt oder nil. serial: Nummer der Plakette des gefragten Gegners (State.Plates;
-- nil: gleich welcher). Ist bekannt, welche Plaketten ihn bekommen haben können (Mausziel bzw. Fokus mit Plakette),
-- zählt er nur für diese; sonst kann er auf jedem anderen Gegner liegen.
function State.StrayCastAt(names, serial)
    local best
    for _, name in ipairs(type(names) == "table" and names or {}) do
        local entry = own.stray[name]
        if entry and (entry.plates == nil or serial == nil or entry.plates[serial])
            and (not best or entry.at > best) then
            best = entry.at
        end
    end
    return best
end

-- Schlüssel des jetzigen Ziels (derselbe wie für State.OwnAura)
function State.CurrentKey() return TargetKey() end

-- V-2: Gegnerzahl. → Zahl, Liste je Plakette { token, key, hostile, combat, threat, counted, counts } für den
-- Prüfschritt „gegnerzahl“ (Werte: true/false, "gesperrt" oder nil); gemerkt für COUNT_CACHE Sekunden.
local COUNT_CACHE = 0.5
local countCache = { at = -math.huge }
local function Probe(fn, ...)
    if type(fn) ~= "function" then return nil end
    local ok, value = pcall(fn, ...)
    if not ok then return nil end
    if ns.IsSecret(value) then return "gesperrt" end
    return value
end
function State.EnemyCount(now, fresh)
    now = now or GetTime()
    if not fresh and countCache.at <= now and now - countCache.at < COUNT_CACHE then
        return countCache.count, countCache.list
    end
    local count, list, targetPlate = 0, {}, PlateFrame("target")
    local canAttack, inCombat = rawget(_G, "UnitCanAttack"), rawget(_G, "UnitAffectingCombat")
    local threatOf, isDead = rawget(_G, "UnitThreatSituation"), rawget(_G, "UnitIsDead")
    for _, plate in ipairs(State.Plates()) do
        local token = plate.token
        local row = { token = token, key = plate.key, frame = plate.frame, serial = plate.serial }
        if type(token) == "string" and not ns.IsSecret(token) then
            row.hostile = Probe(canAttack, "player", token)
            row.dead = Probe(isDead, token)
            row.combat = Probe(inCombat, token)
            row.threat = Probe(threatOf, "player", token)
            row.counted = #State.KeyDots(plate.key, now) > 0
            local fighting = row.combat == true and type(row.threat) == "number"
            row.counts = row.hostile == true and row.dead ~= true and (fighting or row.counted)
            if row.counts then count = count + 1 end
        end
        list[#list + 1] = row
    end
    -- das Ziel ohne bekannte Plakette (außer Sicht der Plaketten, abgeschaltet, oder ihr ADDED kam vor dem Laden – etwa
    -- nach /reload): zählt, wenn es offen mit dir kämpft
    if not (targetPlate and plates[targetPlate]) and Probe(rawget(_G, "UnitExists"), "target") == true then
        local row = { token = "target", hostile = Probe(canAttack, "player", "target"), dead = Probe(isDead, "target"),
            combat = Probe(inCombat, "target"), threat = Probe(threatOf, "player", "target") }
        row.counts = row.hostile == true and row.dead ~= true and row.combat == true and type(row.threat) == "number"
        if row.counts then count = count + 1 end
        list[#list + 1] = row
    end
    countCache.at, countCache.count, countCache.list = now, count, list
    return count, list
end

---------------------------------------------------------------------------
-- Eigene Zauber
---------------------------------------------------------------------------

function State.CastSource() return castSource end

-- Zeit des letzten eigenen Zaubers (gleich welcher) oder nil – nur ein Merker; als „globale Abklingzeit läuft“ gilt das
-- erst mit „Mitzählen“ (Rotation.RefreshLead, wie ns.SharedOnCooldown)
function State.LastCastAt() return lastCastAt end

-- Zeitpunkt des letzten eigenen Zaubers dieses Namens; unit = "target": nur, wenn er auf das jetzige Ziel ging.
function State.CastAt(name, unit)
    local entry = name and castAt[name]
    if not entry then return nil end
    if unit ~= nil and unit ~= "player" and entry.epoch ~= targetEpoch then return nil end
    return entry.at
end

-- Rotation.Evaluate meldet die Zauber, die gerade gewirkt werden bzw. eingereiht sind.
-- since: seit wann jeder Name ohne Unterbrechung „wird gerade gewirkt“ ist. Ein eingereihter Zauber kommt erst kurz vor
-- dem Ende des laufenden dazu – gelingt einer, ist es der älteste (Zweitmeinung zum Spieltest vom 23.11.2026: die Namen
-- stehen in der Reihenfolge der Liste, Verderbnis eingereiht während Feuerbrand gab Feuerbrand den Namen Verderbnis).
-- repeating: Namen von Dauerfeuer-Schritten (Stab, Automatischer Schuss) – sie sind fast immer „aktuell“ und zählen nur,
-- wenn sonst keiner dasteht (Review 23.11.2026: sonst hieß ein Zielschuss oder eine Verderbnis „Schießen“).
local currentSince = {}
function State.NoteCurrent(names, repeating)
    if type(names) ~= "table" or not names[1] then
        currentSince = {}
        return
    end
    local now, since = GetTime(), {}
    for _, name in ipairs(names) do since[name] = currentSince[name] or now end
    currentSince = since
    current = { names = names, at = now, since = since, repeating = type(repeating) == "table" and repeating or {} }
end

-- Dauerfeuer: Schießen (Zauberstab), Automatischer Schuss
State.AUTO_FIRE = { 5019, 75 }
local function IsAutoFire(name, id)
    if current and current.repeating and current.repeating[name] == true then return true end
    for _, spell in ipairs(State.AUTO_FIRE) do
        if id == spell or ns.SpellName(spell) == name then return true end
    end
    return false
end

-- Der Name aus „wird gerade gewirkt“, der am längsten dabei ist (gleich alt: der erste der Liste); Dauerfeuer zuletzt.
-- → Name, Dauerfeuer?
local function OldestCurrent()
    local best, bestAt, bestRepeat
    for _, name in ipairs(current and current.names or {}) do
        local at = current.since and current.since[name] or current.at
        local again = current.repeating and current.repeating[name] == true
        if not best or (bestRepeat and not again) or (again == bestRepeat and at < bestAt) then
            best, bestAt, bestRepeat = name, at, again
        end
    end
    return best, bestRepeat == true
end

local function Amount(map, name)
    for id, amount in pairs(type(map) == "table" and map or {}) do
        if ns.SpellName(id) == name then return ns.Num(amount) or 0 end
    end
    return 0
end

local function CounterSeconds(def)
    local seconds = def.aura and Spells.AuraSeconds(def.aura)
    if not seconds and type(def.fallback) == "table" then seconds = ns.Num(def.fallback.seconds) end
    return seconds
end

-- Lebende Einträge eines each-Zählers (die abgelaufenen fallen heraus).
local function LiveEntries(counter, def, now)
    local seconds = CounterSeconds(def)
    local live = {}
    for _, at in ipairs(counter.entries or {}) do
        if not seconds or now - at < seconds then live[#live + 1] = at end
    end
    counter.entries = live
    return live, seconds
end

local function CountedValue(name, def, now)
    local counter = counters[name]
    if not counter then return 0 end
    if def.each then return #LiveEntries(counter, def, now) end
    local seconds = CounterSeconds(def)
    if seconds and counter.at and now - counter.at >= seconds then counter.value = 0 end
    return counter.value or 0
end

local function Count(name, def, cast, now)
    local gain, spend = Amount(def.gain, cast), Amount(def.spend, cast)
    if gain == 0 and spend == 0 then return end
    local maximum = ns.Num(def.max)
    local counter = counters[name] or {}
    counters[name] = counter
    if def.each then
        -- Schleifen nie über die Grenze hinaus (auch für Daten, die an der Prüfung vorbei in den Speicher kamen)
        local cap = State.COUNTER_MAX
        if maximum then cap = math.max(0, math.min(maximum, cap)) end
        local live = LiveEntries(counter, def, now)
        for _ = 1, math.min(spend, #live) do table.remove(live, 1) end
        for _ = 1, math.min(gain, cap) do live[#live + 1] = now end
        while #live > 0 and #live > cap do table.remove(live, 1) end
        return
    end
    local value = CountedValue(name, def, now)
    if gain > 0 then
        value = value + gain
        counter.at = now
    end
    value = math.max(0, value - spend)
    if maximum and value > maximum then value = math.max(0, maximum) end
    counter.value = value
end

---------------------------------------------------------------------------
-- Verfehlt, widerstanden, immun (Auftrag vom 05.12.2026, Punkt 5; Nutzer: „ein verfehlter Dot/Fähigkeit wird nicht
-- wiederholt bei ezCombat angezeigt“)
---------------------------------------------------------------------------
-- Ursache: UNIT_SPELLCAST_SUCCEEDED meldet das Ende des Wirkens, nicht den Treffer – auch ein verfehlter, widerstandener
-- oder an Immunität gescheiterter Zauber kommt dort an. State.OnOwnCast hakte dann once-Schritte ab (State.MarkDone:
-- auf diesem Ziel nie wieder) und merkte den Zauber als frisch gesetzte eigene Aura (State.NoteOwnCast): Mit
-- „Mitzählen“ lief der DoT danach seine volle Dauer „weiter“, ohne war sein Zustand unbekannt (übersprungen) – in
-- beiden Fällen kam er nicht wieder.
-- Quelle auf Forever: Das Kampflog ist zu (Leitlinie 6), Auren am Ziel werfen im Kampf (Datenprobe vom 23.11.2026),
-- UI_ERROR_MESSAGE und UNIT_SPELLCAST_FAILED melden nur Zauber, die gar nicht erst losgehen. Offen kommt der Fehlschlag
-- über UNIT_COMBAT am Ziel: Nutzlast unitTarget, event, flagText, amount, schoolMask – nur amount gesperrt (Blizzards
-- Doku, UnitDocumentation.lua, UNIT_COMBAT); event MISS, RESIST, IMMUNE, DODGE, PARRY, EVADE, DEFLECT, REFLECT wie in
-- Blizzards Kampf-Rückmeldung (Mainline/CombatFeedback.lua); im Spiel kam UNIT_COMBAT für "target" mit offenem event
-- (Datenprobe, Station R4, 23.11.2026). Eine Quelle nennt das Ereignis nicht – deshalb gilt es nur als eigener
-- Fehlschlag, wenn
--   - es höchstens State.MISS_WINDOW Sekunden nach dem eigenen Zauber mit Wirkung am Ziel kommt (Flugzeit; bis
--     State.MISS_BEFORE davor, die Reihenfolge der Ereignisse steht nicht fest), auf demselben Ziel,
--   - seitdem kein anderer eigener Zauber oder Schuss kam (die Meldung könnte von ihm sein),
--   - es nicht körperlich ist, solange ein Begleiter da ist, du in einer Gruppe bist (weiße Schläge der Mitspieler)
--     oder ein eigener Schlag bzw. Schuss (PLAYER_SWING) in State.SWING_GAP davor oder danach fiel (körperliche
--     Meldungen warten so lange),
--   - seine Schule (schoolMask) die des eigenen Zaubers ist (State.SpellSchool, Client-Tabellen) – sonst stammt es von
--     einem anderen (Gegenprüfung vom 05.12.2026: der Feuerblitz des Wichtels, Schule 4, nahm Verderbnis, Schule 32,
--     zurück; ebenso der Zauber eines Mitspielers anderer Schule). Ist eine der beiden Schulen unbekannt und ein
--     Begleiter da, zählt die Meldung nicht (er könnte es gewesen sein).
-- Teilweise widerstanden (WOUND mit flagText RESIST) zählt nicht – der Betrag ist gesperrt, ein Teil kann gesessen haben.
-- Gilt die Meldung als eigener Fehlschlag, ist der Zauber nicht gewirkt: once-Häkchen zurück, nachgeführte Aura weg,
-- die Ersatzuhr gilt nicht mehr für das Ziel, und Rotation.Evaluate schlägt ihn sofort wieder vor (State.Missed,
-- Schalter rotationRetry; entschieden vom Nutzer: „Ja, sofort wieder vorn (Empfohlen)“) – bis er wieder gewirkt wird,
-- das Ziel wechselt, der Kampf endet oder State.RETRY_SECONDS vergehen. Die Abklingzeit läuft wie im Spiel weiter.
-- Der Schalter nimmt nur den Vorrang und den Hinweis weg: Auch aus gilt ein zugeordneter Fehlschlag als nicht gewirkt
-- (Häkchen zurück, Aura weg), der Zauber kommt dann in der gewohnten Reihenfolge wieder.
-- Grenze: Die Meldung kann vom Zauber derselben Schule eines Mitspielers, des eigenen Begleiters (Peitsche des Schmerzes
-- der Sukkubus und Schatten-DoTs, Feuerblitz des Wichtels und Feuerbrand) oder eines Totems sein, der im selben
-- Augenblick dasselbe Ziel verfehlt – dann kommt der eigene Zauber einmal zu viel (der Hinweis „verfehlt“ steht dabei).
-- Zauber ohne Schaden (Flüche, Male) haben ihre Schule seit dem 16.12.2026 aus der Tabelle der Aura-Dauern (State.SpellSchool);
-- vorher zählte für sie mit Begleiter keine Meldung.
--
-- Kommt die Aura an? (Spieltest vom 15.12.2026, zweite Liste; Nutzer: „dot verfehlt --> dot wird nicht erneut bei
-- ezcombo angezeigt“.) Ursache: Seit „Eigene DoTs mitzählen“ (rotationCountDots, ab Werk an, 15.12.2026) gilt ein
-- eigener DoT ab UNIT_SPELLCAST_SUCCEEDED mit seiner vollen Dauer als gesetzt; zurück nahm ihn nur eine Meldung am Ziel
-- (UNIT_COMBAT, oben) – und die zählt nach den Schutzregeln oft nicht: körperlich in der Gruppe, mit Begleiter oder nach
-- einem eigenen Schlag (Verwunden pariert im Dungeon), Zauber ohne Schule mit Begleiter (Flüche, Male), ein Schuss oder
-- Stab-Schuss zwischen Zauber und Meldung. Dann lief der verfehlte DoT 15 bis 24 Sekunden „weiter“.
-- Jetzt gilt für jeden eigenen Schritt der Art „dot“ (DoT, Debuff am Ziel; nicht am Ziel des Begleiters) dieselbe
-- Regel: Nach dem Erfolg wartet ezCombat höchstens State.LAND_WINDOW (Flugzeit des Geschosses; den Erfolg meldet das
-- Spiel selbst erst nach der Antwort des Servers), danach zählt nur, ob am Ziel eine Aura ankam. Im Kampf gibt Forever
-- die Auren des Ziels nicht heraus (C_UnitAuras wirft, RequiresUnitAuraAccess); offen kommt aber Blizzards Ereignis
-- UNIT_AURA für das Ziel – die Nutzlast ist gesperrt (SecretWhenAurasRestricted, UnitAuraDocumentation.lua), das
-- Ereignis selbst nicht, und ezCombat hört nur auf das Ziel (ns.OnUnit, Blizzard weckt den Zuhörer nur dafür). Jede
-- neue oder erneuerte Aura am Ziel löst es aus. Kommt nach dem eigenen Wurf keins, liegt die Aura nicht am Ziel: wie
-- ein Fehlschlag (ApplyMiss, Art "noaura", Hinweis „nicht am Ziel“) – sofort wieder vorn. Ein Ereignis gehört dem
-- jüngsten wartenden Wurf, der noch keins hat (verfehlt der ältere, zeigt der jüngere sein Ereignis). Vorsicht in die
-- sichere Richtung: Ein Ereignis aus anderem Grund (Debuff eines Mitspielers, Buff des Gegners) lässt den Wurf als
-- angekommen gelten wie bisher – in der Gruppe kommt so ein Ereignis oft in der Frist, dort greift die Regel nur zum
-- Teil. Seit dem 16.12.2026 (Wunsch des Nutzers: „… prüfen ob nach meinem wirken ein weiterer (meiner) dazu gekommen
-- ist und zudem drauf achten ob ein anderer ausgelaufen ist?“ und „und ja eine alternative lösung für das
-- gruppen-problem wäre wünschenswert“) fragt ezCombat zu jedem Ereignis die Herkunft (RotationOrigin.lua): Nennt das
-- Spiel sie offen – Name deiner Aura, Nutzlast von UNIT_AURA oder die Menge deiner Auren vor und nach dem Wurf –, zählt
-- nur deine Aura genau dieses Zaubers (eine andere eigene, etwa dein zweiter DoT in derselben Frist, nicht; Review
-- Runde 1), ein sicher fremdes Ereignis zählt für keinen Wurf (landStats.foreign), und ein so belegter Wurf gilt auch
-- in der Gruppe als dauerhafter Beleg (Landed, Weg in entry.way). Liegt die Aura deines Wurfs zum Schluss der Frist
-- offen am Ziel (Name der Aura, neu gesetzt), ohne dass ihm ein Ereignis zugeordnet war, gilt er ebenfalls als
-- angekommen (State.CheckLanding). Ist die Herkunft nicht bestimmbar (gesperrt, Abfrage fehlt oder wirft, deine Aura
-- ohne lesbaren Namen), gilt alles wie bisher. Außerhalb des Kampfes und bei offen lesbaren Auren entscheidet
-- die offene Lesung (Rotation.UnitAuras). Ein Fehlschlag stellt den Stand vor dem Wurf wieder her (ein erneuerter DoT
-- läuft weiter); lag vorher nichts Bekanntes, fehlt die Aura (Merker "missed", State.OwnAura) – mit „Eigene DoTs
-- mitzählen“ bzw. „Mitzählen“ auch nach dem Vorrang (State.RETRY_SECONDS).
-- Bremse (Review vom 15.12.2026: „nicht angekommen“ ohne Grenze wurde zur Schleife – ein immuner Gegner, dessen
-- Meldung am Ziel nicht zählt, bekam nach jedem Wurf wieder keine Aura, der DoT stand wieder vorn, und so fort):
--   - Beleg je Zauber: geschlossen wird erst, wenn für genau diesen Zaubernamen im Kampf schon einmal UNIT_AURA in
--     seiner Frist kam (landProven) – sonst hieße „Blizzard stellt es für diese Aura nicht zu“ bei jedem Wurf „nicht
--     angekommen“. Der Beleg hängt an Blizzards Ereignis, nicht an der Wahl der Rotation, die „Nach Talentbaum“ mit
--     Stufe und Gestalt wechselt (State.Reset("all") behält ihn, State.ForgetLandProof leert ihn). Seit dem 16.12.2026
--     (Entscheidung des Nutzers: „Ja, dauerhaft (Empfohlen)“) bleibt er je Charakter gespeichert (ezCombatDB.
--     rotationLanded[Charakter] = { stand = Client-Stand laut GetBuildInfo, spells = { [Zaubername] = true } }), damit
--     schon der erste verfehlte DoT nach dem Einloggen wieder vorn steht; ein anderer Client-Stand verwirft ihn (ob
--     Blizzard das Ereignis zustellt, kann sich mit einem Build ändern), ebenso das Vergessen eines Twinks. Ohne
--     lesbaren Client-Stand gilt er nur für die Sitzung, ebenso ein Beleg aus einer Gruppe (Core.InGroup; Review
--     Runde 5): Dort ist das Ereignis in der Frist oft die Aura eines Mitspielers – ein so falscher Beleg gälte sonst
--     bis zum nächsten Build und schlösse allein für einen Zauber, für den Blizzard nichts zustellt, je Ziel bis zu
--     State.LAND_STRIKES Mal „nicht angekommen“. Ausnahme seit dem 16.12.2026: Ist die Herkunft offen bestimmt (deine
--     eigene Aura, RotationOrigin.lua), gilt der Beleg auch aus der Gruppe dauerhaft – nur mit Ereignis (ein Fund
--     zum Schluss der Frist ohne Ereignis belegt nichts, Landed). Verfehlt der erste Wurf eines
--     DoTs, der noch nie ankam (oder seit dem letzten Build nicht), schließt ezCombat nichts.
--   - höchstens State.LAND_STRIKES Mal in Folge für denselben Zauber auf demselben Ziel (ein angekommener Wurf zählt
--     neu); danach gilt bis zum Zielwechsel oder Kampfende der Weg von vorher: der Wurf zählt als gesetzt (Ergebnis
--     "braked") – höchstens ein verpasster Neuwurf statt einer Schleife.
--   - „immun“ (Meldung am Ziel, gezählt) für einen DoT: kein Schluss „nicht angekommen“ mehr für ihn auf diesem Ziel,
--     und lag vorher nichts Bekanntes, ist sein Zustand unbekannt (Merker "immune", State.OwnAura) – die Rotation
--     überspringt ihn dort nach dem einen Vorrang; ein zweites „immun“ bringt keinen Vorrang mehr.
--   - dieselbe Bremse für Fähigkeiten „einmal je Gegner“ (once, kein DoT; Entscheidung des Nutzers vom 16.12.2026: „Ja,
--     auch dort (Empfohlen)“): Das erste „immun“ auf einem Ziel nimmt den Haken zurück und stellt sie einmal vor
--     (wie bisher); nach dem zweiten „immun“ für denselben Zauber auf demselben Ziel gilt sie dort als nutzlos – der
--     Haken bleibt bis zum Zielwechsel oder Kampfende, kein Vorrang, kein Hinweis. Vorher kam etwa eine Betäubung auf
--     einem immunen Gegner nach jedem „immun“ wieder. Der Prüfschritt nennt sie erst ab dem zweiten „immun“
--     „gebremst“, einen DoT ab dem ersten (landBraked).
-- Prüfschritt: /ez debug pruefe verfehlt.
State.MISS_WINDOW = 1.5
State.MISS_BEFORE = 0.3
State.RETRY_SECONDS = 8
State.SWING_GAP = 0.4
State.PHYSICAL = 1          -- schoolMask: körperlich
State.MISS_KINDS = { MISS = "miss", DODGE = "miss", PARRY = "miss", EVADE = "miss", DEFLECT = "miss", REFLECT = "miss",
    RESIST = "resist", IMMUNE = "immune" }
-- Arten, die nichts am Ziel setzen (Buffs, Begleiter, Totems …): ein once-Schritt dieser Art hat keine Wirkung am Ziel
local SELF_WHEN = { buff = true, pet = true, stealth = true, enchant = true, totem = true, totemslot = true,
    autorepeat = true, lowmana = true, aoe = true }
local targetCast            -- { name, id, school, at, epoch, key, info, done = { Schlüssel … } }: letzter eigener Zauber
                            -- mit Wirkung am Ziel, solange kein anderer eigener Zauber oder Schuss kam
local lastOwnAt             -- letzter eigener Zauber oder Schuss (gleich welcher)
local pendingMiss           -- { kind, at, epoch, school }: Meldung, die kurz vor dem Erfolg des eigenen Zaubers kam
local missed                -- { name, id, kind, at, epoch }: verfehlt – wieder vorschlagen
local lastSwingAt           -- letzter eigener Schlag oder Schuss (PLAYER_SWING)
local combatSeen = {}       -- die letzten Meldungen am Ziel (Prüfschritt): { at, event, school, result }
local COMBAT_SEEN = 6
-- Kommt die Aura an? (Kopf oben)
-- Sekunden nach dem Erfolg, in denen UNIT_AURA am Ziel kommen muss (Flugzeit). Laut Client (SpellMisc.Speed und
-- SpellRange, Build 1.60.1.71427) fliegt unter den Zaubern der „dot“-Schritte aller Rotationen nur Schlangenbiss als
-- Geschoss: 40 m/s bei 35 m Reichweite, also unter 0,9 s; die übrigen (Verderbnis, Feuerbrand, Schattenwort: Schmerz,
-- Mondfeuer, Verwunden …) haben Geschwindigkeit 0 und landen mit dem Erfolg.
State.LAND_WINDOW = 1.5
State.LAND_BEFORE = 0.3     -- so kurz vor dem Erfolg zählt UNIT_AURA mit (die Reihenfolge der Ereignisse steht nicht fest)
local LAND_PENDING = 4      -- so viele eigene Würfe warten höchstens zugleich (der älteste fällt heraus)
local landings = {}         -- { cast, seen, done, before, way }: eigene Würfe mit Aura am Ziel, die auf UNIT_AURA warten,
                            -- ältester zuerst; before: deine Auren beim Wurf (RotationOrigin.Before), way: Weg der Herkunft
local lastTargetAuraAt      -- letztes UNIT_AURA am Ziel
local lastTargetAuraUsed    -- hat ein Wurf es schon für sich?
local lastTargetEvent       -- dasselbe Ereignis mit Nutzlast (RotationOrigin.ReadEvent; Herkunft eines Ereignisses vor dem Erfolg)
local lastCombatEvent       -- letztes UNIT_AURA am Ziel im Kampf (Prüfschritt „auraquelle“)
local lastWay               -- zuletzt benutzter Weg der Herkunft (Prüfschritt „verfehlt“)
local landTaken = {}        -- Instanz-ID → Zeit: neue Aura, die ein Wurf als seine bekam (für keinen weiteren; RotationOrigin)
local landTakenEpoch        -- Ziel dazu (targetEpoch); ein anderes Ziel oder Kampfende leert die Liste
local Origin = ns.RotationOrigin
local landProof = false     -- kam in dieser Sitzung im Kampf schon UNIT_AURA am Ziel (Prüfschritt)?
State.LAND_STRIKES = 2      -- so oft in Folge schließt ezCombat für einen Zauber auf einem Ziel „nicht angekommen“ (Bremse)
local landProven = {}       -- Zaubername → true: im Kampf kam UNIT_AURA in der Frist eines eigenen Wurfs (Sitzung)
local landStrikes = {}      -- Zaubername → Zahl „nicht angekommen“ in Folge auf dem jetzigen Ziel (bis Zielwechsel/Kampfende)
local landImmune = {}       -- Zaubername → true: „immun“ gezählt auf dem jetzigen Ziel (bis Zielwechsel/Kampfende)
local landBraked = {}       -- Zaubername → true: „immun“ bremst ihn auf dem jetzigen Ziel – ein DoT ab dem ersten, „einmal
                            -- je Gegner“ ab dem zweiten (Prüfschritt; Review Runde 5: vorher hieß das erste schon „gebremst“)
-- Zählung seit dem letzten vollen Zurücksetzen; sure: angekommen mit offen bestimmter Herkunft (je Weg in ways),
-- foreign: UNIT_AURA in der Frist, das sicher keinem wartenden Wurf gehört
local function NewLandStats()
    return { landed = 0, missed = 0, unproven = 0, braked = 0, sure = 0, foreign = 0, ways = {} }
end
local landStats = NewLandStats()

-- Schritt mit Wirkung am Ziel des Spielers: DoT bzw. Debuff oder „einmal je Gegner“ (nicht nebenher)
function State.TargetEffect(step)
    if type(step) ~= "table" or step.side then return false end
    if step.when == "dot" then return step.unit ~= "pettarget" end
    return step.once ~= nil and step.once ~= false and step.once ~= "combat" and not SELF_WHEN[step.when or "ready"]
end

local function MissUpdate()
    if ns.Rotation and ns.Rotation.UpdateSoon then ns.Rotation.UpdateSoon() end
end

local function SchoolFrom(api, id)
    local info = type(api) == "table" and type(api.Info) == "function" and api.Info(id) or nil
    local mask = type(info) == "table" and ns.Num(info.school) or nil
    if mask and mask > 0 then return mask end
    return nil
end

-- Schule eines eigenen Zaubers laut Client-Tabellen (ezCore.Periodic, ezCore.SpellValue: Schulmaske aus SpellMisc; Rang
-- über die ID, sonst der höchste bekannte Rang des Namens, ns.SpellIDOf) → Maske oder nil (unbekannt). Die Tabellen der
-- Wirkungen führen nur Zauber mit Schaden oder Heilung; seit dem 16.12.2026 nennt die Tabelle der Aura-Dauern die
-- Schulmaske aller Klassenzauber (ezCore.ClientData.SpellSchool) – auch Flüche und Male, die vorher mit Begleiter nach
-- einem Fehlschlag nicht wieder kamen.
function State.SpellSchool(name, id)
    id = ns.Num(id)
    if not id and type(name) == "string" and ns.SpellIDOf then id = ns.Num(ns.SpellIDOf(name)) end
    if not id then return nil end
    local CD = Core.ClientData
    return SchoolFrom(Core.Periodic, id) or SchoolFrom(Core.SpellValue, id)
        or (CD and type(CD.SpellSchool) == "function" and CD.SpellSchool(id) or nil)
end

local function HasPet() return ns.UnitPresent("pet") == true end

-- Passt eine Meldung der Schule school zum eigenen Zauber cast? → nil, wenn ja; sonst das Ergebnis der Zuordnung:
-- "school" (andere Schule: der Zauber eines anderen) oder "pet" (eine Schule unbekannt, und ein Begleiter ist da)
local function Mismatch(cast, school)
    if cast.school and school then
        if school ~= cast.school then return "school" end
        return nil
    end
    if HasPet() then return "pet" end
    return nil
end

-- Der Zauber cast ging nicht durch: wie nie gewirkt (siehe oben). Ein zurückgenommener once-Schritt gilt für
-- State.WatchCooldowns als „Abklingzeit schon gesehen“ – sonst hakte die nächste Bewertung ihn über die laufende
-- Abklingzeit des fehlgeschlagenen Wurfs gleich wieder ab (Gegenprüfung vom 05.12.2026: Meldung vor der ersten
-- Bewertung nach dem Erfolg).
-- Nachgeführte Aura: der Stand vor dem Wurf (cast.prev – ein erneuerter DoT läuft weiter); lag vorher nichts Bekanntes,
-- der Merker „kam nicht an“ (State.OwnAura: fehlt; Spieltest vom 15.12.2026, zweite Liste – bis dahin galt der Zustand
-- danach ohne „Mitzählen“ als unbekannt, und nach State.RETRY_SECONDS fiel der DoT aus dem Vorschlag).
-- „immun“ bei einem DoT (cast.lands; Bremse im Kopf des Abschnitts): lag vorher nichts Bekanntes oder war das Ziel schon
-- immun, der Merker „immun“ (State.OwnAura: unbekannt) statt „kam nicht an“; ein zweites „immun“ setzt keinen Vorrang.
local function ApplyMiss(cast, kind, now)
    if targetCast == cast then targetCast = nil end
    local immuneHit = kind == "immune"
    local immune = cast.lands and immuneHit
    local again = immuneHit and landImmune[cast.name] == true
    local map = own.targets[cast.key]
    if map and map[cast.name] == cast.info then
        if immune and (again or not cast.prev) then
            map[cast.name] = { immune = true, at = now, when = now, id = cast.id }
        else
            map[cast.name] = cast.prev or { missed = true, at = now, when = now, id = cast.id }
        end
    end
    if own.player[cast.name] == cast.info then own.player[cast.name] = cast.prevPlayer end
    -- „einmal je Gegner“ ohne DoT nach dem zweiten „immun“ auf diesem Ziel (Bremse im Kopf des Abschnitts): der Haken
    -- bleibt – auf diesem Gegner nutzlos, bis zum Zielwechsel oder Kampfende
    local useless = again and not cast.lands
    for _, key in ipairs(useless and {} or cast.done) do
        done[key] = nil
        cooldownSeen[key] = true
    end
    local entry = castAt[cast.name]
    if entry and entry.at == cast.at then entry.epoch = false end      -- State.CastAt(name, "target"): nicht auf dieses Ziel
    if immuneHit then landImmune[cast.name] = true end
    if immune or useless then landBraked[cast.name] = true end
    if not again then missed = { name = cast.name, id = cast.id, kind = kind, at = now, epoch = cast.epoch } end
    MissUpdate()
end

---------------------------------------------------------------------------
-- Kommt die Aura an? (Kopf des Abschnitts „verfehlt“)
---------------------------------------------------------------------------

-- Beleg dauerhaft (Kopf des Abschnitts, „Beleg je Zauber“): Client-Stand laut GetBuildInfo („1.60.1.71427“) oder nil,
-- wenn das Spiel ihn nicht lesbar nennt
local function ClientStand()
    local version, build = Core.Call(rawget(_G, "GetBuildInfo"))
    version, build = Core.Plain(version), Core.Plain(build)
    if type(version) ~= "string" or version == "" or (type(build) ~= "string" and type(build) ~= "number") then
        return nil
    end
    return version .. "." .. tostring(build)
end
State.ClientStand = ClientStand

-- Gespeicherte Belege dieses Charakters für den jetzigen Client-Stand: { [Zaubername] = true } oder nil. Ein Eintrag
-- eines anderen Client-Stands wird verworfen; create legt ihn an. Ohne Datenbank, Charakter-Schlüssel oder Client-Stand
-- nil (dann gilt der Beleg nur für die Sitzung).
local function LandStore(create)
    local db, key, stand = ns.db, Core.charKey, ClientStand()
    if type(db) ~= "table" or type(key) ~= "string" or Core.IsSecret(key) or not stand then return nil end
    local all = db.rotationLanded
    if type(all) ~= "table" then
        if not create then return nil end
        all = {}
        db.rotationLanded = all
    end
    local entry = all[key]
    if type(entry) == "table" and (entry.stand ~= stand or type(entry.spells) ~= "table") then
        all[key] = nil          -- anderer Build: ob Blizzard das Ereignis zustellt, kann sich geändert haben
        entry = nil
    end
    if not entry then
        if not create then return nil end
        entry = { stand = stand, spells = {} }
        all[key] = entry
    end
    return entry.spells
end

-- Ist der Zauber belegt (in dieser Sitzung oder gespeichert für diesen Charakter und Client-Stand)?
local function Proven(name)
    if landProven[name] then return true end
    local stored = LandStore(false)
    if stored and stored[name] == true then
        landProven[name] = true
        return true
    end
    return false
end
State.LandProven = Proven

local function DropLanding(entry)
    for index = #landings, 1, -1 do
        if landings[index] == entry then table.remove(landings, index) end
    end
end

-- Neue Auren, die schon ein Wurf auf dieses Ziel als seine bekam (Instanz-ID → Zeit)
local function TakenIDs()
    if landTakenEpoch ~= targetEpoch then landTaken, landTakenEpoch = {}, targetEpoch end
    return landTaken
end

-- Herkunft eines Ereignisses für einen wartenden Wurf (RotationOrigin.Verdict): "own" | "foreign" | nil (nicht
-- bestimmbar – wie bisher), Weg, bei "own" die Instanz-ID der Aura. event nil: Schluss der Frist ohne Ereignis;
-- early: es kam vor dem Erfolg.
local function Judge(entry, event, early)
    if not (Origin and Origin.Verdict) then return nil end
    -- Core.Try gibt die Ergebnisse zurück (ns.Try nur ok); ein Fehler steht in der Fehlerliste von ezCombat
    local ok, verdict, way, id = Core.Try("ezCombat", "RotationOrigin", Origin.Verdict, "target", entry.cast,
        entry.before, event, early, TakenIDs())
    if not ok then return nil end
    return verdict, way, id
end

-- Ein Wurf bekommt sein UNIT_AURA; im Kampf belegt das, dass Blizzard das Ereignis für diesen Zauber zustellt – gemerkt
-- für die Sitzung und, ohne Gruppe, gespeichert je Charakter und Client-Stand (LandStore). In der Gruppe kann das
-- Ereignis die Aura eines Mitspielers sein (Kopf des Abschnitts): Ein so falscher Beleg gilt nur bis /reload – außer
-- die Herkunft ist offen bestimmt (way: Weg aus RotationOrigin – deine Aura genau dieses Zaubers), dann stammt er
-- sicher von dir und gilt dauerhaft. id: Instanz-ID dieser Aura – als neue Aura zählt sie danach für keinen anderen
-- Wurf. fromEvent = false: zum Schluss der Frist offen gelesen, kein Ereignis verbraucht – das belegt nicht, dass
-- Blizzard das Ereignis für diesen Zauber zustellt, also kein Beleg (Review Runde 2: sonst schlösse ein später
-- gesperrter Name aus „kein Ereignis“ fälschlich „nicht am Ziel“).
local function Landed(entry, way, fromEvent, id)
    entry.seen, entry.way = true, way
    if way and id then TakenIDs()[id] = entry.cast.at or true end
    if fromEvent ~= false then lastTargetAuraUsed = true end
    if way then
        landStats.sure = landStats.sure + 1
        landStats.ways[way] = (landStats.ways[way] or 0) + 1
        lastWay = way
    end
    if ns.InCombat() and fromEvent ~= false then
        local name = entry.cast.name
        landProven[name] = true
        local stored = (way or not Core.InGroup()) and LandStore(true) or nil
        if stored then stored[name] = true end
    end
end

-- Ende der Frist eines Wurfs: kam UNIT_AURA am Ziel (und war es nicht sicher fremd), ist er angekommen; ebenso, wenn
-- seine Aura jetzt offen bestimmbar neu am Ziel liegt (RotationOrigin, ohne Ereignis); sonst – im Kampf, auf demselben
-- Ziel, solange nichts Neueres über ihn bekannt ist (wieder gewirkt, offen gelesen, schon als Fehlschlag gemeldet), mit
-- Beleg für diesen Zauber und ohne Bremse (Kopf des Abschnitts) – kam er nicht an.
-- → "landed" | "missed" | "unproven" (kein Beleg für diesen Zauber) | "braked" (Bremse) | "skip" | nil (schon erledigt)
function State.CheckLanding(entry, now)
    if type(entry) ~= "table" or entry.done then return nil end
    entry.done = true
    DropLanding(entry)
    local cast = entry.cast
    if entry.seen then
        landStats.landed = landStats.landed + 1
        if cast.epoch == targetEpoch then landStrikes[cast.name] = nil end      -- „in Folge“ ist unterbrochen
        return "landed"
    end
    if cast.epoch ~= targetEpoch or not ns.InCombat() then return "skip" end
    local map = own.targets[cast.key]
    if not (map and map[cast.name] == cast.info) then return "skip" end
    local verdict, way, id = Judge(entry, nil, false)
    if verdict == "own" then
        Landed(entry, way, false, id)
        landStats.landed = landStats.landed + 1
        landStrikes[cast.name] = nil
        return "landed"
    end
    if not Proven(cast.name) then
        landStats.unproven = landStats.unproven + 1
        return "unproven"
    end
    if landImmune[cast.name] or (landStrikes[cast.name] or 0) >= State.LAND_STRIKES then
        landStats.braked = landStats.braked + 1
        return "braked"
    end
    landStrikes[cast.name] = (landStrikes[cast.name] or 0) + 1
    landStats.missed = landStats.missed + 1
    ApplyMiss(cast, "noaura", now or GetTime())
    return "missed"
end

local function WaitForLanding(cast, now)
    -- deine Auren am Ziel beim Wurf (RotationOrigin: Menge vorher, nur wenn offen lesbar)
    local entry = { cast = cast, seen = false, before = Origin and Origin.Before and Origin.Before("target") or nil }
    -- UNIT_AURA kam eben vor dem Erfolg und gehört noch keinem anderen Wurf – es sei denn, es ist sicher nicht deins
    if lastTargetAuraAt and not lastTargetAuraUsed and now - lastTargetAuraAt <= State.LAND_BEFORE then
        local verdict, way, id = Judge(entry, lastTargetEvent, true)
        if verdict ~= "foreign" then
            Landed(entry, verdict == "own" and way or nil, nil, verdict == "own" and id or nil)
        else
            landStats.foreign = landStats.foreign + 1
        end
    end
    landings[#landings + 1] = entry
    while #landings > LAND_PENDING do
        local old = table.remove(landings, 1)
        old.done = true
    end
    C_Timer.After(State.LAND_WINDOW, function() ns.Try("RotationState", State.CheckLanding, entry) end)
    return entry
end

-- UNIT_AURA am Ziel: gehört dem jüngsten wartenden Wurf auf dieses Ziel, der noch keins hat (Beleg für dessen Zauber,
-- Landed) – außer die Herkunft ist offen bestimmt und es ist sicher nicht seine Aura (RotationOrigin; dann der
-- nächstältere). Die Nutzlast (info) liest nur RotationOrigin, und nur wenn sie offen ist (zuerst Core.IsSecret); eine
-- gesperrte Einheit kommt als unitSecret. landProof sagt nur, ob es im Kampf überhaupt kam (Prüfschritt).
function State.OnTargetAura(now, info, unitSecret)
    now = now or GetTime()
    local event = Origin and Origin.ReadEvent and Origin.ReadEvent(info, now, unitSecret) or nil
    lastTargetAuraAt, lastTargetAuraUsed, lastTargetEvent = now, false, event
    if ns.InCombat() then
        landProof = true
        lastCombatEvent = event
    end
    local foreign = false
    for index = #landings, 1, -1 do
        local entry = landings[index]
        if not entry.seen and not entry.done and entry.cast.epoch == targetEpoch
            and now - entry.cast.at <= State.LAND_WINDOW then
            local verdict, way, id = Judge(entry, event, false)
            if verdict == "foreign" then
                foreign = true
            else
                Landed(entry, verdict == "own" and way or nil, nil, verdict == "own" and id or nil)
                return true
            end
        end
    end
    if foreign then landStats.foreign = landStats.foreign + 1 end
    return false
end

-- Für den Prüfschritt „auraquelle“: das letzte UNIT_AURA am Ziel im Kampf (combat) bzw. überhaupt, gelesen
-- (RotationOrigin.Parse) – oder nil
function State.LastTargetEvent(combat)
    local event = combat and lastCombatEvent or lastTargetEvent
    if not (event and Origin and Origin.Parse) then return nil end
    return Origin.Parse(event)
end

-- Beleg vergessen (Tests; im Spiel gilt er dauerhaft je Charakter und Client-Stand, Kopf des Abschnitts „verfehlt“).
-- keepStored: nur die Sitzung (wie nach /reload), der gespeicherte Beleg bleibt.
function State.ForgetLandProof(keepStored)
    landProof, landProven = false, {}
    local db, key = ns.db, Core.charKey
    if not keepStored and type(db) == "table" and type(db.rotationLanded) == "table" and type(key) == "string" then
        db.rotationLanded[key] = nil
    end
end

-- Für den Prüfschritt und die Tests: UNIT_AURA im Kampf gesehen? (Sitzung), belegte Zauber (Sitzung und gespeichert;
-- stored: die gespeicherten dieses Charakters, stand: der jetzige Client-Stand), Bremse auf
-- dem jetzigen Ziel ({ name, count, immune, braked }), wartende Würfe, Zählung (seit dem letzten vollen Zurücksetzen)
function State.LandInfo()
    local list, proven, strikes, seen = {}, {}, {}, {}
    for index, entry in ipairs(landings) do
        list[index] = { name = entry.cast.name, at = entry.cast.at, seen = entry.seen, way = entry.way,
            before = entry.before and entry.before.set and entry.before.count or nil }
    end
    local ways = {}
    for way, count in pairs(landStats.ways) do ways[way] = count end
    local stored, storedList = LandStore(false), {}
    for name in pairs(landProven) do proven[#proven + 1] = name end
    for name in pairs(stored or {}) do
        storedList[#storedList + 1] = name
        if not landProven[name] then proven[#proven + 1] = name end
    end
    table.sort(proven)
    table.sort(storedList)
    for _, source in ipairs({ landStrikes, landImmune }) do
        for name in pairs(source) do
            if not seen[name] then
                seen[name] = true
                strikes[#strikes + 1] = { name = name, count = landStrikes[name] or 0, immune = landImmune[name] == true,
                    braked = landBraked[name] == true or (landStrikes[name] or 0) >= State.LAND_STRIKES }
            end
        end
    end
    table.sort(strikes, function(a, b) return a.name < b.name end)
    return { proof = landProof, proven = proven, stored = storedList, stand = ClientStand(), strikes = strikes, pending = list,
        lastAuraAt = lastTargetAuraAt,
        landed = landStats.landed, missed = landStats.missed, unproven = landStats.unproven, braked = landStats.braked,
        sure = landStats.sure, foreign = landStats.foreign, ways = ways, lastWay = lastWay }
end

-- Eigener Zauber (State.OnOwnCast): effect = er hat eine Wirkung am Ziel; marked = die dabei abgehakten once-Schlüssel;
-- lands = er legt eine Aura auf das Ziel (Schritt der Art „dot“); prev, prevPlayer = der Stand davor (ApplyMiss);
-- names = Namen seiner Aura (Rotation.TrackNames; Herkunft der Aura, RotationOrigin); any = ein Schritt dieses Zaubers
-- zählt den Debuff von jedem (mine = false) – dann ist eine fremde Aura kein Zeichen für „nicht angekommen“
local function NoteTargetCast(name, id, now, effect, info, marked, lands, prev, prevPlayer, names, any)
    lastOwnAt = now
    if missed and missed.name == name then missed = nil end     -- wieder gewirkt: Der Vorschlag ist erledigt
    if not effect then
        targetCast = nil        -- eine spätere Meldung am Ziel könnte von diesem Zauber sein
        return
    end
    targetCast = { name = name, id = ns.Num(id), school = State.SpellSchool(name, id), at = now, epoch = targetEpoch,
        key = TargetKey(), info = info, done = marked, prev = prev, prevPlayer = prevPlayer, lands = lands, names = names,
        any = any }
    if lands then WaitForLanding(targetCast, now) end
    local early = pendingMiss
    pendingMiss = nil
    if early and early.epoch == targetEpoch and now - early.at <= State.MISS_BEFORE
        and not Mismatch(targetCast, early.school) then
        ApplyMiss(targetCast, early.kind, now)
    end
end

local function Seen(now, event, school, result)
    table.insert(combatSeen, 1, { at = now, event = event, school = school, result = result })
    while #combatSeen > COMBAT_SEEN do table.remove(combatSeen) end
end

-- Meldung am Ziel (UNIT_COMBAT "target"): event und schoolMask offen gelesen, amount nie. → Ergebnis: "own" (eigener
-- Fehlschlag), "wait" (körperlich: wartet auf einen eigenen Schlag), "swing", "pet", "group", "school" (andere Schule
-- als der eigene Zauber), "other-cast", "pending", "other" (kein Fehlschlag), "secret"
function State.OnTargetCombat(event, school, now)
    now = now or GetTime()
    local plain = ns.Plain(event)
    school = ns.Num(school)
    local result
    local kind = type(plain) == "string" and State.MISS_KINDS[plain] or nil
    if plain == nil then
        result = "secret"
    elseif not kind then
        result = "other"
    elseif school == State.PHYSICAL and HasPet() then
        result = "pet"
    elseif school == State.PHYSICAL and Core.InGroup() then
        result = "group"
    elseif school == State.PHYSICAL and lastSwingAt and now - lastSwingAt <= State.SWING_GAP then
        result = "swing"
    else
        local cast = targetCast
        if cast and (cast.epoch ~= targetEpoch or now - cast.at > State.MISS_WINDOW) then cast = nil end
        local mismatch = cast and Mismatch(cast, school)
        if mismatch then
            result = mismatch
        elseif cast then
            if school == State.PHYSICAL then
                -- ein eigener Schlag kann noch gemeldet werden: erst nach State.SWING_GAP entscheiden
                result = "wait"
                C_Timer.After(State.SWING_GAP, function()
                    if targetCast ~= cast or cast.epoch ~= targetEpoch then return end
                    if lastSwingAt and lastSwingAt >= now - State.SWING_GAP then return end
                    ApplyMiss(cast, kind, GetTime())
                end)
            else
                ApplyMiss(cast, kind, now)
                result = "own"
            end
        elseif lastOwnAt and now - lastOwnAt <= State.MISS_WINDOW then
            result = "other-cast"
        else
            pendingMiss = { kind = kind, at = now, epoch = targetEpoch, school = school }
            result = "pending"
        end
    end
    Seen(now, plain, school, result)
    return result
end

-- Eigener Schlag oder Schuss (PLAYER_SWING, gleich welcher Art)
function State.OnSwing(now) lastSwingAt = now or GetTime() end

-- Verfehlter eigener Zauber, der wieder vorn stehen soll → Name, Art ("miss" | "resist" | "immune"), Zeit; sonst nil
function State.Missed(now)
    if not missed then return nil end
    now = now or GetTime()
    if missed.epoch ~= targetEpoch or now - missed.at > State.RETRY_SECONDS then
        missed = nil
        return nil
    end
    return missed.name, missed.kind, missed.at
end

-- Für den Prüfschritt: letzter Zauber mit Wirkung am Ziel, die letzten Meldungen am Ziel, wartende Meldung
function State.MissInfo()
    local list = {}
    for index, entry in ipairs(combatSeen) do
        list[index] = { at = entry.at, event = entry.event, school = entry.school, result = entry.result }
    end
    return { cast = targetCast and { name = targetCast.name, at = targetCast.at, school = targetCast.school } or nil,
        seen = list,
        pending = pendingMiss and { kind = pendingMiss.kind, at = pendingMiss.at } or nil, swingAt = lastSwingAt }
end

local function ForgetMisses()
    targetCast, pendingMiss, missed = nil, nil, nil
    for _, entry in ipairs(landings) do entry.done = true end
    landings = {}
    landStrikes, landImmune, landBraked = {}, {}, {}        -- Bremse: bis Zielwechsel oder Kampfende
end

-- Ein eigener Zauber dieses Namens ist gelungen: once-Schritte gleichen Namens abhaken, Zähler fortschreiben,
-- Ersatzuhr stellen. (Der Name kommt aus State.OnSpellcast oder – in Tests – direkt.) Hat er eine Wirkung am Ziel,
-- merkt ihn der Abschnitt „verfehlt“ (oben) – eine Meldung am Ziel kann ihn gleich wieder zurücknehmen.
function State.OnOwnCast(name, id, where, recipients)
    if type(name) ~= "string" or name == "" then return false end
    local now = GetTime()
    castAt[name] = { at = now, epoch = targetEpoch, id = ns.Num(id) }
    if not IsAutoFire(name, ns.Num(id)) then        -- ein Schuss löst keine globale Abklingzeit aus
        lastCastAt = now
        lastBeganAt = now - ns.CastTime(name)
    end
    local prev, prevPlayer = (TargetMap(false) or {})[name], own.player[name]
    local info = State.NoteOwnCast(name, id, now, where, recipients)
    local steps, rotation = ActiveSteps()
    local marked, effect, lands, names, any = {}, false, false, nil, false
    for _, step in ipairs(steps) do
        if StepName(step) == name then
            if step.once then
                local key = ns.Rotation.StepKey(step)
                if key ~= nil and done[key] == nil then marked[#marked + 1] = key end
                State.MarkDone(key, step.once)
            end
            if State.TargetEffect(step) then
                effect = true
                if step.when == "dot" then          -- legt eine Aura auf das Ziel (Abschnitt „verfehlt“)
                    lands = true
                    if step.mine == false then any = true end
                    local Rotation = ns.Rotation
                    if not names and Rotation and Rotation.TrackNames then
                        names = Rotation.TrackNames(step.aura or step.id, name)
                    end
                end
            end
        end
    end
    -- an einen anderen Gegner gewirkt: keine Wirkung am Ziel (keine Meldung am Ziel kann von ihm sein)
    if where == "elsewhere" then effect, lands = false, false end
    NoteTargetCast(name, id, now, effect, info, marked, lands, prev, prevPlayer, names, any)
    for counterName, def in pairs(rotation and type(rotation.counters) == "table" and rotation.counters or {}) do
        if type(def) == "table" then Count(counterName, def, name, now) end
    end
    return true
end

-- Kürzlich gedrückter Knopf (used = { name, when } aus Auras.lua), der noch keinem Erfolg zugeordnet ist. began: Frage
-- beim Beginn eines Zaubers oder Kanals – dann zählt auch der Druck, dessen Erfolg eben erst kam (Kanäle: die
-- Reihenfolge von CHANNEL_START und SUCCEEDED steht nicht fest).
local spent                     -- { name, when, at }: zuletzt einem Erfolg zugeordneter Druck
local function Pressed(used, now, began)
    if type(used) ~= "table" or type(used.name) ~= "string" or not used.when then return nil end
    if spent and used.when == spent.when and used.name == spent.name then
        return began and now - spent.at <= SAME_CAST and used.name or nil
    end
    if now - used.when > ns.CastTime(used.name) + BUTTON_EXTRA then return nil end
    return used.name
end

-- Kann der gedrückte Zauber gelungen sein? Nein, wenn seine eigene Abklingzeit noch läuft (offen gelesen oder gelernt,
-- nichts Geratenes; ein späteres „bereit“ hebt sie auf) oder der Druck in der globalen Abklingzeit bzw. der Zauberzeit
-- des letzten eigenen Zaubers lag und das Spiel ihn noch nicht einreihte. Nur gegen Dauerfeuer gefragt.
local function Decisive(used, now)
    local run, cast = cdRun[used.name], castAt[used.name]
    if run and run.expires and run.expires - now > BUTTON_EXTRA then return false end
    local learned = cast and cdLearned[used.name]
    local ready = run and run.ready and cast and (run.when or 0) > cast.at
    -- eben erst gelungen (SAME_CAST): das ist derselbe Zauber, kein zweiter in seiner Abklingzeit
    local since = cast and now - cast.at
    if learned and not ready and since > SAME_CAST and learned - since > BUTTON_EXTRA then return false end
    if lastCastAt and used.when > lastBeganAt
        and used.when < math.max(lastCastAt, lastBeganAt + Spells.GCD_MAX) - QUEUE_WINDOW then return false end
    return true
end

-- Name des eigenen Zaubers (Reihenfolge im Dateikopf), ohne etwas zu merken → Name, Quelle
local function CastName(id, used, began)
    local now = GetTime()
    id = ns.Num(id)
    if id then
        local name = ns.SpellName(id)
        if name then return name, "id" end
    end
    local pressed = Pressed(used, now, began)
    if current and now - current.at <= CURRENT_WINDOW then
        local name, autoFire = OldestCurrent()
        -- Steht nur Dauerfeuer da (Stab, Automatischer Schuss) und wurde eben ein anderer Zauber gedrückt, geht der
        -- Knopfdruck vor: ein Sofortzauber ist nie „aktuell“ und hieße sonst „Schießen“ (Durchsicht 24.11.2026, C1).
        -- Ohne „Mitzählen“ bleibt der Name dann unbekannt statt falsch.
        if name and not (autoFire and pressed and pressed ~= name and Decisive(used, now)) then
            return name, "current"
        end
    end
    -- erschlossen statt gelesen: nur mit „Mitzählen“ (Blizzards Regeln, Risiko 1)
    if Estimating() and pressed then return pressed, "button" end
    return nil
end

-- Ein eigener Zauber, dessen Name sich nicht bestimmen lässt (Zauber-ID gesperrt, nichts „wird gerade gewirkt“, ohne
-- „Mitzählen“ kein Knopf): Er kann jede zuletzt offen gelesene Aussage „bereit“ bzw. „fehlt“ überholt haben – sie
-- gilt nicht mehr, der Zustand ist unbekannt, bis das Spiel wieder offen antwortet. Entwertet werden das gemerkte
-- „bereit“ der Abklingzeiten und offen gelesene Ablaufzeiten, die schon vorbei sind (Abklingzeiten und Auren des
-- Spielers und des jetzigen Ziels); offen „läuft noch“ bleibt. Fund der Gegenprüfung vor dem Merge (17.11.2026): sonst
-- schlug die Rotation ohne „Mitzählen“ einen eben gewirkten Zauber in der globalen Abklingzeit wieder vor – der Befund
-- aus dem Spieltest vom 16.11.2026 („fähigkeit a danach b und danach a obwohl die noch nicht bereit ist“).
-- Ebenso der Merker „kam nicht an“ (missed, Abschnitt „verfehlt“): Er sagt „fehlt“, und der Zauber ohne Namen kann den
-- DoT eben neu gesetzt haben (Review vom 15.12.2026 – sonst schlug ezCombat den liegenden DoT weiter vor). Der Merker
-- „immun“ bleibt: Er sagt nur „unbekannt“.
local function ForgetStaleReads(now)
    for name, entry in pairs(cdRun) do
        if entry.ready or (entry.src == "read" and entry.expires <= now) then cdRun[name] = nil end
    end
    local key = TargetKey()
    for _, map in ipairs({ own.player, own.targets[key] or false, own.any[key] or false }) do
        if map then
            for name, info in pairs(map) do
                if (info.read and info.expires <= now) or info.missed then map[name] = nil end
            end
        end
    end
    own.read[key] = nil         -- offen gelesen „fehlt“: Der Zauber kann eine dieser Auren gesetzt haben
end

-- „Wird gerade gewirkt“ gilt für genau einen Erfolg: Der benannte Zauber fällt aus der Liste. Sonst bekam ein
-- Sofortzauber, der bis 0,5 s nach einem Zauber mit Zauberzeit gelingt, dessen Namen (Zweitmeinung zum Spieltest vom
-- 23.11.2026: Verderbnis direkt nach Feuerbrand zählte als Feuerbrand – Verderbnis blieb ohne Restzeit, kein Vorlauf).
local function ConsumeCurrent(name)
    local names = current and current.names
    if type(names) ~= "table" then return end
    for i = #names, 1, -1 do
        if names[i] == name then table.remove(names, i) end
    end
    currentSince[name] = nil    -- ein neuer Zauber desselben Namens beginnt seine Zeit neu
end

---------------------------------------------------------------------------
-- Ziel des Wurfs: Mausziel und Fokus (Nachbesserung 20.12.2026)
---------------------------------------------------------------------------
-- UNIT_SPELLCAST_SUCCEEDED nennt kein Ziel; bis hier zählte jeder eigene Erfolg für das jetzige Ziel – ein DoT per
-- Mausziel auf B stand an As Plakette als „gezählt“. UNIT_SPELLCAST_SENT nennt den Namen dessen, auf den der Wurf geht
-- (Argument target; laut Forever-Quelle UnitDocumentation.lua, Build 1.60.1.71427: ConditionalSecret, das Ereignis
-- SecretWhenUnitSpellCastRestricted – jeder Wert kann gesperrt sein, Leitlinie 6). Daraus beim Absenden ein Urteil:
--   "elsewhere": Name offen und nicht leer, Name des jetzigen Ziels offen, beide verschieden → der Wurf ging an einen
--      anderen (Mausziel, Fokus, Makro): nicht unter dem jetzigen Ziel ablegen.
--   "unsure": ein Mausziel oder Fokus, das angreifbar (bzw. gesperrt) und nicht offen dasselbe wie das Ziel ist, kann den
--      Wurf bekommen haben – sein Name ist gleich (gleichnamige Gegner) oder einer der Namen gesperrt (im Dungeon die
--      Regel). Die Rotation zählt den Wurf wie bisher für das Ziel; an Plaketten und in der Gegnerzahl zählt er nicht
--      (State.KeyDots) – lieber ein Symbol zu wenig als ein falsches „läuft“. Haben Mausziel bzw. Fokus eine bekannte
--      Plakette, merkt sich das Urteil deren Nummern: Die Zeile „DoT fehlt auf einem anderen Gegner“ sperrt dann nur sie
--      (State.StrayCastAt), sonst jeden anderen Gegner. Dieselbe Plakette wie das Ziel heißt: das Ziel selbst.
--   "target": sonst (der Wurf ging an das Ziel, oder es gibt keinen anderen, an den er gehen konnte).
-- Zum Erfolg gehört das jüngste Urteil mit derselben offenen Zauber-ID (gesperrt: das jüngste) aus den letzten
-- SENT_WINDOW Sekunden; ohne SENT (vom Spiel ausgelöste Zauber) gilt der Wurf wie bisher für das Ziel.
local SENT_WINDOW = 10
local sentCasts = {}            -- { at, id, where }, jüngstes zuerst

local function NameOf(unit)
    local name, realm = Core.PlainCall(rawget(_G, "UnitName"), unit)
    if type(name) ~= "string" or name == "" then return nil end
    return name, type(realm) == "string" and realm ~= "" and (name .. "-" .. realm) or nil
end

-- Kann der Wurf an diese Einheit (Mausziel, Fokus) gegangen sein statt an das Ziel? sent: offener Name aus SENT oder nil;
-- targetPlate: Rahmen der Plakette des Ziels oder nil. → true/false, dazu die Nummer ihrer Plakette (nil: keine bekannte).
-- Ihre Plakette (C_NamePlate.GetNamePlateForUnit, nicht gesperrt; scheitert die Abfrage für diese Einheit, gibt es keine)
-- ist eine zweite Probe neben UnitIsUnit, das im Dungeon gesperrt ist: Derselbe Rahmen wie die Plakette des Ziels heißt
-- dieselbe Einheit (ein Rahmen gehört zwischen ADDED und REMOVED genau einem Gegner, Abschnitt „Plaketten“).
local function OtherCandidate(unit, sent, targetPlate)
    local exists = Core.PlainCall(rawget(_G, "UnitExists"), unit)
    if exists ~= true then return false end
    if Core.PlainCall(rawget(_G, "UnitIsUnit"), unit, "target") == true then return false end
    local frame = PlateFrame(unit)
    if frame ~= nil and frame == targetPlate then return false end
    local hostile = Core.PlainCall(rawget(_G, "UnitCanAttack"), "player", unit)
    if hostile == false then return false end
    local entry = frame and plates[frame]
    local serial = entry and entry.serial or nil
    local name, full = NameOf(unit)
    if sent == nil or name == nil or sent == name or sent == full then return true, serial end
    return false
end

-- → "elsewhere" | "unsure" | "target"; bei "unsure" dazu die Nummern der Plaketten, die den Wurf bekommen haben können
-- ({ [Nummer] = true }), oder nil, wenn einer der möglichen Empfänger keine bekannte Plakette hat (dann jeder andere)
function State.SentVerdict(target)
    local sent = not ns.IsSecret(target) and type(target) == "string" and target ~= "" and target or nil
    local name, full = NameOf("target")
    if sent and name and sent ~= name and sent ~= full then return "elsewhere" end
    local targetPlate = PlateFrame("target")
    local candidates, unknown = nil, false
    for _, unit in ipairs({ "mouseover", "focus" }) do
        local candidate, serial = OtherCandidate(unit, sent, targetPlate)
        if candidate then
            candidates = candidates or {}
            if serial then candidates[serial] = true else unknown = true end
        end
    end
    if candidates then return "unsure", not unknown and candidates or nil end
    return "target"
end

function State.OnSpellSent(target, id)
    local now = GetTime()
    local where, recipients = State.SentVerdict(target)
    table.insert(sentCasts, 1, { at = now, id = ns.Num(id), where = where, plates = recipients })
    for i = #sentCasts, 1, -1 do
        if i > 8 or now - sentCasts[i].at > SENT_WINDOW then table.remove(sentCasts, i) end
    end
end

-- Urteil zum Erfolg holen und verbrauchen (siehe oben) → "elsewhere" | "unsure" | "target" | nil (kein SENT)
local function TakeSent(id)
    local now, open = GetTime(), ns.Num(id)
    for i, entry in ipairs(sentCasts) do
        if now - entry.at <= SENT_WINDOW and (open == nil or entry.id == nil or entry.id == open) then
            table.remove(sentCasts, i)
            return entry.where, entry.plates
        end
    end
    return nil
end

ns.OnUnit("UNIT_SPELLCAST_SENT", "player", function(_, unit, target, _, spellID)
    if ns.IsSecret(unit) or unit ~= "player" then return end
    State.OnSpellSent(target, spellID)
end)

-- UNIT_SPELLCAST_SUCCEEDED des Spielers: id kann gesperrt sein, used = zuletzt gedrückter Aktionsknopf
-- ({ name, when } aus Auras.lua). Bestimmt den Namen (Reihenfolge im Dateikopf) und ruft State.OnOwnCast.
-- Die letzten eigenen Erfolge für den Prüfschritt „zielkennung“ (Spieltest vom 20.12.2026: „ezcombo läuft immernoch ned
-- korrekt im dungeon beim hexer“): Zeit, ob die Zauber-ID gesperrt war, Name und Weg zum Namen (CastName) und der
-- Schlüssel des Ziels, unter dem die Rotation den Wurf ablegte (nil: ohne Namen nicht abgelegt). Nur ein Merker, nichts
-- liest ihn außer dem Prüfschritt.
local RECENT_CASTS = 6
local recentCasts = {}
function State.RecentCasts() return recentCasts end

function State.OnSpellcast(id, used)
    local name, source = CastName(id, used)
    local entry = { at = GetTime(), locked = ns.IsSecret(id), name = name, source = name and source or "none" }
    entry.where, entry.plates = TakeSent(id)    -- auch ohne Namen verbrauchen: sonst bekäme der nächste Erfolg dieses Urteil
    table.insert(recentCasts, 1, entry)
    if #recentCasts > RECENT_CASTS then recentCasts[#recentCasts] = nil end
    -- Werte abwägen zählt die Kosten eigener Würfe; bei gesperrter ID mit dem Namen von hier (RotationValue.lua)
    local Value = ns.IsSecret(id) and ns.RotationValue or nil
    if not name then
        ForgetStaleReads(GetTime())
        if Value and Value.OnUnnamedCast then Value.OnUnnamedCast() end
        return false
    end
    ConsumeCurrent(name)
    -- der Druck ist verbraucht, gleich ob der Name von ihm, von „wird gerade gewirkt“ oder aus der ID kam – sonst hieße
    -- der nächste Schuss noch einmal so
    if type(used) == "table" and used.when and used.name == name then
        spent = { name = name, when = used.when, at = GetTime() }
    end
    if Value and Value.OnNamedCast then Value.OnNamedCast(name) end
    castSource = source
    if casting and not casting.channel then casting = nil end
    local ok = State.OnOwnCast(name, ns.Num(id), entry.where, entry.plates)
    entry.key = seenKey.epoch == targetEpoch and seenKey.key or nil   -- eben in OnOwnCast bestimmt (TargetMap)
    return ok
end

-- once-Schritte mit Abklingzeit: Beginnt im Kampf ihre Abklingzeit (Wechsel von „läuft nicht“ auf „läuft“), gelten
-- sie als gewirkt – der Rückfall, wenn weder Zauber-ID noch „wird gewirkt“ noch der Knopf den Zauber verraten.
function State.WatchCooldowns(steps, combat)
    for _, step in ipairs(steps or {}) do
        if step.once then
            local key = ns.Rotation.StepKey(step)
            local name = StepName(step)
            local running = name and ns.OnCooldown(name)
            if running ~= nil then
                if combat and cooldownSeen[key] == false and running == true and not done[key] then
                    State.MarkDone(key, step.once)
                    castSource = "cooldown"
                    if name then castAt[name] = { at = GetTime(), epoch = targetEpoch } end
                end
                cooldownSeen[key] = running
            end
        end
    end
end

---------------------------------------------------------------------------
-- Eigene Abklingzeiten, wenn das Spiel sie sperrt (Welle 27, Paket modul/ezcombat-abklingzeit)
---------------------------------------------------------------------------
-- Befund des Nutzers im Spiel am 16.11.2026 (Paladin, wörtlich): „es sagt fähigkeit a danach b und danach a obwohl die
-- noch nicht bereit ist, und obwohl b schon wieder bereit ist“ – A Richturteil, B Heiliger Stoß. Ursache: Im Kampf
-- sperrt Forever Start und Dauer der Abklingzeit; isActive bleibt offen, isOnGCD fehlt. Läuft dazu die globale
-- Abklingzeit, weiß niemand, ob nur sie oder die eigene läuft (ezCore.Spells.OnCooldown → nil), und der Motor wertete
-- den Schritt als bereit. Darum zählt ezCombat die eigene Abklingzeit selbst mit – für jeden Zauber, jede Art von
-- Schritt, jede Klasse und Rotation (Grundsatz des Nutzers vom 16.11.2026: „das muss ja für alle fälle gelten“):
--   1. Das Spiel antwortet offen (Start und Dauer lesbar): es gilt; die volle Dauer wird gemerkt (Talente
--      eingerechnet) und die Ablaufzeit für später (src "read", gelesen – nicht gezählt).
--   2. Das Spiel sagt nur ja oder nein (isActive, LockedKind): es gilt. „Nein“ beendet die gezählte Abklingzeit des
--      letzten Zaubers (verkürzt durch Talent, zurückgesetzt durch einen Proc); „ja“ ohne laufende Zählung beginnt
--      eine (src "seen": Zauber, deren Abklingzeit erst nach dem Ende einer Aura beginnt). Die Restzeit dazu ist dann
--      gezählt (Quelle "game+cast", Kennzeichnung „gezählt“) – ohne „Mitzählen“ bleibt sie unbekannt (keine
--      Vorwarnung, kein Vorrang); der Schritt läuft trotzdem, das sagt das Spiel.
--   3. Das Spiel schweigt (nil): letzte offene Lesung (offen „bereit“ bzw. offen gelesene Ablaufzeit), sonst eigener
--      Zauber plus Dauer – zuerst die offen gelesene, dann ezCore.Spells.BaseCooldown (Client, sonst Client-Tabellen),
--      zuletzt die Dauer laut Hotfix (ns.CooldownHotfix, State.CooldownSeconds); der Vorschlag trägt dann „gezählt“. Nie gewirkt (seit der letzten offenen Antwort) heißt bereit, ebenso „keine
--      eigene Abklingzeit laut Tabellen“ und „seit dem Zauber ist die volle Dauer vergangen“. All das (alles außer der
--      letzten offenen Lesung) gilt nur mit „Mitzählen“ (rotationEstimate, ab Werk aus – Blizzards Regeln, Prüfung
--      17.11.2026, Risiko 1: vorher liefen „never“, „none“ und „elapsed“ auch ohne); ohne bleibt es unbekannt
--      (Quelle "uncounted").
State.LEARN_TOLERANCE = 0.5   -- Sekunden: so nah muss der offen gelesene Beginn am eigenen Zauber liegen, damit die Dauer gelernt wird
State.COOLDOWN_SETTLE = 0.2     -- Sekunden: so jung darf ein Zauber sein, bevor ein offenes „bereit“ seine Zählung beendet
                                -- (das Spiel legt die Abklingzeit erst mit dem Zauber an)

-- Dauer der eigenen Abklingzeit in Sekunden: offen gelesen (mit Talenten), sonst ezCore.Spells.BaseCooldown (Client,
-- sonst Client-Tabelle); nennen beide keine eigene, die Dauer laut Hotfix (ns.CooldownHotfix, Spells.lua – etwa die
-- Salve seit dem 04.12.2026, bis die Tabelle sie führt; ohne sie käme der Zauber mit „Mitzählen“ in jeder globalen
-- Abklingzeit wieder); ebenso, wenn Client bzw. Tabelle noch die alte Dauer eines Eintrags mit was nennen (Spearing
-- Strike 15 statt 20 Sek., Riptide 8 statt 12 Sek. seit dem 15.12.2026).
-- → Sekunden (0 = keine eigene Abklingzeit), Quelle ("read" | "client" | "tables" | "hotfix")
-- oder nil (unbekannt)
function State.CooldownSeconds(name, id)
    local learned = name and cdLearned[name]
    if learned then return learned, "read" end
    local seconds, source
    if type(Spells.BaseCooldown) == "function" then
        seconds, source = Spells.BaseCooldown(id or name)
        if seconds == nil and id and name then seconds, source = Spells.BaseCooldown(name) end
    end
    if type(ns.CooldownHotfix) == "function" then
        local fixed, entry = ns.CooldownHotfix(id or name)
        if not fixed and id and name then fixed, entry = ns.CooldownHotfix(name) end
        -- ohne eigene Dauer aus Client und Tabelle – oder beide nennen noch die alte Dauer des Eintrags (was, seit dem
        -- 19.12.2026: Hotfix, der eine vorhandene Abklingzeit verkürzt; ns.CooldownHotfixApplies in Spells.lua)
        local applies = not (seconds and seconds > 0)
        if not applies and type(ns.CooldownHotfixApplies) == "function" then
            applies = ns.CooldownHotfixApplies(entry, seconds)
        end
        if fixed and applies then return fixed, "hotfix" end
    end
    return seconds, source
end

local function CountedLeft(entry, name, id, now)
    local seconds = entry.seconds or State.CooldownSeconds(name, id)
    if seconds == nil then return nil, nil end
    if seconds <= Spells.GCD_MAX then return 0, seconds end
    return seconds - (now - entry.at), seconds
end

-- Erklärt ein eigener Zauber derselben Kategorie (laut Client-Tabellen, ns.SharedCooldownSpells) ein offenes „läuft“?
-- → { at = sein Zeitpunkt, seconds = seine Dauer } des jüngsten, der noch läuft, sonst nil (Fund des code-reviewers vor
-- dem Merge, 16.11.2026: vorher begann die Zählung beim ersten „läuft“ mit der eigenen Dauer – eine globale
-- Abklingzeit zu spät bzw. bei verschiedenen Dauern einer Kategorie noch länger „noch nicht bereit“).
function State.SharedCast(id, now)
    if not id or type(ns.SharedCooldownSpells) ~= "function" then return nil end
    local ok, others = pcall(ns.SharedCooldownSpells, id)
    if not ok or type(others) ~= "table" then return nil end
    local best
    for _, other in ipairs(others) do
        local cast = castAt[other.name]
        if cast and now >= cast.at then
            local seconds = State.CooldownSeconds(other.name, other.id)
            if seconds and seconds > Spells.GCD_MAX and now - cast.at < seconds and (not best or cast.at > best.at) then
                best = { at = cast.at, seconds = seconds }
            end
        end
    end
    return best
end

-- Zustand der eigenen Abklingzeit eines Zaubers. running: Antwort des Spiels (ns.OnCooldown: true/false/nil);
-- start, duration: offen gelesene Werte oder nil. → "ready" | "running" | nil (unbekannt), Restzeit (nil = unbekannt),
-- Quelle: "game" (das Spiel hat eben geantwortet), "game+cast" (das Spiel sagt „läuft“, die Restzeit ist gezählt),
-- "read" (letzte offene Lesung), "cast" (eigener Zauber plus Dauer – gezählt), "never" (seit der letzten offenen
-- Antwort nicht gewirkt – gezählt), "none" (keine eigene Abklingzeit laut Client bzw. Tabellen), "uncounted" (das
-- Spiel schweigt, nur durch Mitzählen zu erfahren, „Mitzählen“ aus – Zustand nil) oder "unknown" (gewirkt, Dauer
-- unbekannt). "cast", "never" und "none" gibt es nur mit „Mitzählen“.
function State.Cooldown(name, id, running, start, duration, now)
    if type(name) ~= "string" or name == "" then return nil, nil, "unknown" end
    now = now or GetTime()
    local entry = cdRun[name]
    local cast = castAt[name]
    if cast and (not entry or (entry.when or -math.huge) <= cast.at) then
        entry = { at = cast.at, when = cast.at, src = "cast" }
        cdRun[name] = entry
    end
    start, duration = ns.Num(start), ns.Num(duration)
    if start and duration then
        if start > 0 and duration > Spells.GCD_MAX and start + duration > now then
            -- die Dauer nur lernen, wenn der Beginn zum eigenen Zauber passt – sonst stammt die Sperre von einem Zauber
            -- derselben Kategorie mit anderer Dauer (Fund des code-reviewers vor dem Merge); die Ablaufzeit gilt trotzdem
            if cast and math.abs(start - cast.at) <= State.LEARN_TOLERANCE then cdLearned[name] = duration end
            cdRun[name] = { expires = start + duration, when = now, src = "read" }
            return "running", start + duration - now, "game"
        end
        -- offen keine oder nur die globale Abklingzeit: Das Spiel nennt die längere, die eigene läuft also nicht
        if not entry or entry.ready or now - (entry.at or entry.when or now) >= State.COOLDOWN_SETTLE then
            cdRun[name] = { ready = true, when = now }
        end
        return "ready", 0, "game"
    elseif running == true then
        local left, counted
        if entry and entry.src == "read" then
            left = entry.expires - now
        elseif entry and not entry.ready then
            left, counted = CountedLeft(entry, name, id, now), true
        end
        if not entry or entry.ready or (left and left <= 0) then
            local shared = State.SharedCast(id, now)
            cdRun[name] = { at = shared and shared.at or now, when = now, src = "seen", seconds = shared and shared.seconds }
            left, counted = CountedLeft(cdRun[name], name, id, now), true
        end
        if left and left <= 0 then left = nil end
        -- „läuft“ sagt das Spiel, die Restzeit aber ist gezählt (eigener Zauber plus Dauer): nur mit „Mitzählen“ und
        -- dann gekennzeichnet; ohne bleibt sie unbekannt – keine Vorwarnung, kein Vorrang (Leitlinie 6: nie raten).
        if counted and left then
            if not Estimating() then return "running", nil, "game" end
            return "running", left, "game+cast"
        end
        return "running", left, "game"
    elseif running == false then
        -- offen „bereit“ merken – auch ohne eigenen Zauber (letzte offene Lesung, gilt ohne „Mitzählen“ weiter)
        if not entry or (not entry.ready and now - (entry.at or entry.when or now) >= State.COOLDOWN_SETTLE) then
            cdRun[name] = { ready = true, when = now }
        end
        return "ready", 0, "game"
    end
    -- letzte offene Lesung: „bereit“ bzw. eine offen gelesene Ablaufzeit – gilt auch ohne „Mitzählen“
    if entry and entry.ready then return "ready", 0, "read" end
    if entry and entry.src == "read" then
        local left = entry.expires - now
        if left <= 0 then return "ready", 0, "read" end
        return "running", left, "read"
    end
    -- alles Weitere ist aus den eigenen Zaubern geschlossen (nie gewirkt, keine eigene Abklingzeit laut Tabellen,
    -- Dauer vergangen, Restzeit gezählt): nur mit „Mitzählen“, sonst unbekannt (Blizzards Regeln, Risiko 1 – vorher
    -- liefen „never“, „none“ und „elapsed“ auch ohne)
    if not Estimating() then return nil, nil, "uncounted" end
    if not entry then
        local seconds = State.CooldownSeconds(name, id)
        if seconds and seconds <= Spells.GCD_MAX then return "ready", 0, "none" end
        return "ready", 0, "never"
    end
    local left, seconds = CountedLeft(entry, name, id, now)
    if seconds == nil then return nil, nil, "unknown" end
    if seconds <= Spells.GCD_MAX then return "ready", 0, "none" end
    if left <= 0 then return "ready", 0, "cast" end
    return "running", left, "cast"
end

-- Beruht diese Quelle auf den eigenen Zaubern (Kennzeichnung „gezählt“)?
function State.CooldownCounted(source)
    return source == "cast" or source == "game+cast" or source == "never"
end

---------------------------------------------------------------------------
-- Eigener Zauber oder Kanal läuft (hold)
---------------------------------------------------------------------------

-- Schlüssel des Schritts, dessen eigener Zauber oder Kanal gerade läuft, sonst nil. steps: Schritte, in denen
-- gesucht wird (Standard: die zuletzt bewertete Rotation). Zweiter Wert: der Schritt.
function State.Casting(steps)
    if not casting then return nil end
    if GetTime() - casting.since > CAST_MAX then
        casting = nil
        return nil
    end
    for _, step in ipairs(steps or ActiveSteps()) do
        if StepName(step) == casting.name then return ns.Rotation.StepKey(step), step end
    end
    return nil
end

local function IsPlayer(unit) return not ns.IsSecret(unit) and unit == "player" end

local function OnCastStart(channel)
    return function(_, unit, _, spellID)
        if not IsPlayer(unit) then return end
        local name = CastName(spellID, ns.Auras and ns.Auras.LastUsed and ns.Auras.LastUsed(), true)
        casting = name and { name = name, since = GetTime(), channel = channel } or nil
        if ns.Rotation and ns.Rotation.UpdateSoon then ns.Rotation.UpdateSoon() end
    end
end

local function OnCastEnd(channel)
    return function(_, unit)
        if not IsPlayer(unit) then return end
        if casting and (channel or not casting.channel) then casting = nil end
        if ns.Rotation and ns.Rotation.UpdateSoon then ns.Rotation.UpdateSoon() end
    end
end

-- nur für den Spieler (ns.OnUnit); die Prüfung im Zuhörer bleibt für gesperrte Einheiten
ns.OnUnit("UNIT_SPELLCAST_START", "player", OnCastStart(false))
ns.OnUnit("UNIT_SPELLCAST_CHANNEL_START", "player", OnCastStart(true))
for _, event in ipairs({ "UNIT_SPELLCAST_STOP", "UNIT_SPELLCAST_FAILED", "UNIT_SPELLCAST_INTERRUPTED" }) do
    ns.OnUnit(event, "player", OnCastEnd(false))
end
ns.OnUnit("UNIT_SPELLCAST_CHANNEL_STOP", "player", OnCastEnd(true))

---------------------------------------------------------------------------
-- Automatischer Schuss / Zauberstab
---------------------------------------------------------------------------

-- true/false nach dem letzten Ereignis; nil, solange noch keines kam.
function State.Autorepeat() return autorepeat end

ns.On("START_AUTOREPEAT_SPELL", function()
    autorepeat = true
    if ns.Rotation and ns.Rotation.UpdateSoon then ns.Rotation.UpdateSoon() end
end)
ns.On("STOP_AUTOREPEAT_SPELL", function()
    autorepeat = false
    if ns.Rotation and ns.Rotation.UpdateSoon then ns.Rotation.UpdateSoon() end
end)

---------------------------------------------------------------------------
-- Zähler (rotation.counters)
---------------------------------------------------------------------------

-- Wert und Quelle ("aura" = gelesen, "counted" = aus den eigenen Zaubern gezählt) oder nil (unbekannt).
-- ctx: Kontext einer Bewertung (liest die Auren des Spielers nur einmal), darf fehlen.
function State.Counter(name, ctx)
    local _, rotation = ActiveSteps()
    if ctx and ctx.rotation then rotation = ctx.rotation end
    local def = rotation and type(rotation.counters) == "table" and rotation.counters[name]
    if type(def) ~= "table" then return nil end
    -- known: eine ID oder eine Liste (alle gelernt) – dieselbe Prüfung wie need.known (Rotation.CHECKS.known), damit
    -- eine Liste nicht als „nie gelernt“ gilt (T7-NE6, Gesamtreview 18.11.2026)
    if def.known ~= nil then
        local checks = ns.Rotation and ns.Rotation.CHECKS
        local known
        if checks and checks.known then known = checks.known(def.known) else known = Spells.IsKnown(def.known) end
        if not known then return 0, "aura" end
    end
    if def.aura then
        local list, unknown = ns.Rotation.UnitAuras(ctx or { now = GetTime() }, "player", "HELPFUL", false)
        local aura = ns.Rotation.FindAura(list, def.aura)
        if aura and not aura.secret then return math.max(aura.count or 0, 1), "aura" end
        if not aura and unknown == 0 then return 0, "aura" end
    end
    if not Estimating() then return nil end
    return CountedValue(name, def, GetTime()), "counted"
end

-- Restzeit des ältesten Eintrags eines each-Zählers in Sekunden; nil ohne Eintrag oder ohne bekannte Dauer – und ohne
-- „Mitzählen“ (die Einträge sind die eigenen Zauber, gezählt; Blizzards Regeln, Risiko 1).
function State.Oldest(name, ctx)
    if not Estimating() then return nil end
    local _, rotation = ActiveSteps()
    if ctx and ctx.rotation then rotation = ctx.rotation end
    local def = rotation and type(rotation.counters) == "table" and rotation.counters[name]
    local counter = counters[name]
    if type(def) ~= "table" or not counter or not def.each then return nil end
    local now = GetTime()
    local live, seconds = LiveEntries(counter, def, now)
    if not live[1] or not seconds then return nil end
    return seconds - (now - live[1])
end

---------------------------------------------------------------------------
-- Gesehene Auren (je Charakter gemerkt)
---------------------------------------------------------------------------

local wanted = {}       -- [Aura-ID] = true: danach fragt eine Rotation (need.seen)

local function SeenStore(create)
    local db = ns.db
    if type(db) ~= "table" then return nil end
    if type(db.rotationSeen) ~= "table" then
        if not create then return nil end
        db.rotationSeen = {}
    end
    local key = Core.charKey or "?"
    if type(db.rotationSeen[key]) ~= "table" then
        if not create then return nil end
        db.rotationSeen[key] = {}
    end
    return db.rotationSeen[key]
end

-- Hat dieser Charakter die Aura schon einmal gehabt? Merkt zugleich, dass nach ihr gefragt wird.
function State.Seen(auraID)
    auraID = ns.Num(auraID)
    if not auraID then return false end
    wanted[auraID] = true
    local store = SeenStore(false)
    return store ~= nil and store[auraID] == true
end

-- Offen gelesene Auren des Spielers: die gefragten merken.
function State.NoteAuras(list)
    if not next(wanted) then return end
    for _, aura in ipairs(list or {}) do
        local id = not aura.secret and ns.Num(aura.spellId)
        if id and wanted[id] then
            local store = SeenStore(true)
            if store and not store[id] then store[id] = true end
        end
    end
end

---------------------------------------------------------------------------
-- Zurücksetzen
---------------------------------------------------------------------------

-- "target": Häkchen „je Gegner“ und die Uhren der Ziel-Auren; "combat": alle Häkchen; "all": alles.
function State.ForgetCooldowns() cdRun, cdLearned = {}, {} end

-- Warum der Ziel-Zähler weiterzählt, für den Prüfschritt „zielkennung“ (Spieltest vom 20.12.2026: zwischen zwei Berichten
-- von epoch:34 auf epoch:51): Zielwechsel-Ereignisse, Rücksetzen des ganzen Zustands samt letztem Anlass (why, frei; etwa
-- der Wechsel der gewählten Rotation in Rotation.lua). Nur Zähler, nichts liest sie außer dem Prüfschritt.
State.epochStats = { target = 0, all = 0, lastAll = nil, lastAllAt = nil }

function State.Reset(what, why)
    if what == "target" then
        State.epochStats.target = State.epochStats.target + 1
    elseif what ~= "combat" then
        local stats = State.epochStats
        stats.all, stats.lastAll, stats.lastAllAt = stats.all + 1, type(why) == "string" and why or "ohne Angabe", GetTime()
    end
    if what == "target" then
        for key, scope in pairs(done) do
            if scope == "target" then done[key] = nil end
        end
        cooldownSeen = {}
        targetEpoch = targetEpoch + 1
        ForgetMisses()
    elseif what == "combat" then
        done, cooldownSeen = {}, {}
        landTaken = {}          -- neue Auren gelten je Kampf (das Ziel leert die Liste über targetEpoch)
        ForgetMisses()
    else
        -- eigene Zauber als laufende Abklingzeit festhalten, bevor castAt geleert wird (wie State.Cooldown es täte)
        for name, cast in pairs(castAt) do
            local entry = cdRun[name]
            if not entry or (entry.when or -math.huge) <= cast.at then
                cdRun[name] = { at = cast.at, when = cast.at, src = "cast" }
            end
        end
        done, cooldownSeen, counters, castAt = {}, {}, {}, {}
        lastCastAt, lastBeganAt = nil, nil
        -- cdRun und cdLearned bleiben: laufende Abklingzeiten und gelernte Dauern gehören zum Charakter, nicht zur Wahl
        -- der Rotation (Wahl, Anpassung, „Nach Talentbaum“ riefen sonst den alten Fehler bis zum nächsten Zauber
        -- hervor; Fund des code-reviewers vor dem Merge); State.ForgetCooldowns() leert sie ausdrücklich
        own, forever, described = NewOwn(), {}, {}
        casting, current, currentSince = nil, nil, {}
        targetEpoch = targetEpoch + 1
        ForgetMisses()
        lastOwnAt, lastSwingAt, combatSeen = nil, nil, {}
        -- landProof und landProven bleiben (Beleg für die Sitzung, Abschnitt „verfehlt“; State.ForgetLandProof)
        lastTargetAuraAt, lastTargetAuraUsed = nil, nil
        landStats = NewLandStats()
        lastTargetEvent, lastWay = nil, nil
        opening = true
    end
end

ns.On("PLAYER_TARGET_CHANGED", function()
    local guid = ns.Plain(UnitGUID and UnitGUID("target"))
    if guid ~= nil and guid == lastGUID then return end
    lastGUID = guid
    State.Reset("target")
    ResolveKey()        -- Schlüssel des neuen Ziels gleich festhalten (GUID, Plakette oder Zähler; Abschnitt „Plaketten“)
    State.OpenOpening()
end)
-- Verfehlt, widerstanden, immun: Meldungen am Ziel (nur "target"; event offen, amount nie gelesen) und eigene Schläge
ns.OnUnit("UNIT_COMBAT", "target", function(_, unit, event, _, _, school)
    if ns.IsSecret(unit) or unit ~= "target" then return end
    State.OnTargetCombat(event, school)
end)
-- Kommt die Aura an? UNIT_AURA nur für das Ziel (ns.OnUnit: Blizzard weckt den Zuhörer nur dafür – eine gesperrte
-- Einheit ist also das Ziel); die Nutzlast liest RotationOrigin nur, wenn sie offen ist (Herkunft der Aura)
ns.OnUnit("UNIT_AURA", "target", function(_, unit, info)
    local locked = ns.IsSecret(unit)
    if locked or unit == "target" then State.OnTargetAura(nil, info, locked) end
end)
ns.On("PLAYER_SWING", function() State.OnSwing() end)
ns.On("PLAYER_REGEN_ENABLED", function()
    State.Reset("combat")
    own.targets, own.order, own.any, own.read = {}, {}, {}, {}   -- Wissen über die Gegner gilt je Kampf (danach liest sie offen)
    State.OpenOpening()
end)

-- Kopie für Tests und /ezk status.
function State.Snapshot()
    local snapshot = { opening = opening, done = {}, counters = {}, casting = casting and casting.name or nil,
        autorepeat = autorepeat, castSource = castSource }
    for key, scope in pairs(done) do snapshot.done[key] = scope end
    for name, counter in pairs(counters) do
        snapshot.counters[name] = counter.entries and #counter.entries or counter.value or 0
    end
    return snapshot
end

-- Hinweis in /ezk status (vom Nutzer am 20.12.2026: „Ja, Hinweis“): In dieser Sitzung war das Ziel ohne lesbare GUID
-- und ohne Namensplakette – dann erkennt die Rotation einen Gegner nach einem Zielwechsel nicht wieder.
-- Knopf im Hinweis (vom Nutzer am 20.12.2026: „Ja, Knopf im Hinweis“; Dungeon-Bericht: nameplateShowEnemies 0): Sind
-- Blizzards Namensplaketten der Gegner aus, trägt der Hinweis einen Link „[… einschalten]“ (Core.AddonLink), der
-- Blizzards eigene Einstellung einschaltet – nur nach dem Klick, im Kampf erst nach dem Kampf. Dasselbe Kästchen steht
-- auf ezCombats Seite unter „Rotation“ (ENEMY_PLATES). Einmal je Sitzung meldet ezCombat den Hinweis nach dem Kampf
-- auch selbst im Chat, damit er nicht nur unter /ezk status steht.
State.ENEMY_PLATES_CVAR = "nameplateShowEnemies"

-- Sind die Namensplaketten der Gegner an? → true | false | nil (unbekannt)
function State.EnemyPlatesOn()
    local value = Core.CVar and Core.CVar(State.ENEMY_PLATES_CVAR)
    if Core.IsSecret(value) or value == nil then return nil end
    return tostring(value) == "1"
end

function State.TurnOnEnemyPlates()
    local L = ns.L
    local function Apply()
        if Core.SetCVar(State.ENEMY_PLATES_CVAR, "1") then
            ns.Print(L.PLATES_ENEMY_ON)
        else
            ns.Print(L.PLATES_ENEMY_REJECTED)
        end
    end
    -- Klick außerhalb des Kampfes über ezCores Muster (Core.SwitchCVar); im Kampf wartet der Wunsch bis danach
    local ok, why = Core.SwitchCVar(State.ENEMY_PLATES_CVAR, "1")
    if ok then
        ns.Print(L.PLATES_ENEMY_ON)
    elseif why == "combat" then
        Core.CombatNotice(ns, L.PLATES_ENEMY_BUTTON, "later")
        Core.AfterCombat(Apply, "ezCombat.enemyPlates", "ezCombat")
    else
        ns.Print(L.PLATES_ENEMY_REJECTED)
    end
end

function State.UnrecognizedText()
    local at = State.unrecognizedAt
    if not at then return nil end
    local L = ns.L
    local text = L.STATUS_TARGET_UNRECOGNIZED:format(L.STATUS_AGO:format(Core.Duration(GetTime() - at, true)))
    -- Abhilfe nur, wenn sie hilft: Plaketten aus → Knopf; an → der Gegner hatte keine (Reichweite, außer Sicht) – dann
    -- nicht zu „Taste V“ raten, die sie umschaltet, also ausschaltete (Review vom 20.12.2026)
    local on = State.EnemyPlatesOn()
    if on == false then
        text = text .. " " .. L.STATUS_TARGET_PLATES_OFF
        if Core.AddonLink then
            text = text .. " " .. Core.AddonLink("ezCombat", "enemyPlates", L.PLATES_ENEMY_BUTTON, State.TurnOnEnemyPlates)
        end
    elseif on == true then
        text = text .. " " .. L.STATUS_TARGET_PLATES_ON
    end
    return text
end

-- Einmal je Sitzung, nur solange die Plaketten aus sind (auch nach dem Kampf noch einmal gefragt: dazwischen kann der
-- Spieler sie eingeschaltet haben); als gemeldet gilt es erst, wenn die Zeile wirklich im Chat stand.
local announced = false
function State.AnnounceUnrecognized()
    if announced then return end
    Core.AfterCombat(function()
        if announced or State.EnemyPlatesOn() ~= false then return end
        local text = State.UnrecognizedText()
        if text then
            announced = true
            ns.Print(text)
        end
    end, "ezCombat.unrecognized", "ezCombat")
end
function State.ResetAnnounce() announced = false end   -- nur für Prüfungen

if ns.AddStatusLine then
    ns.AddStatusLine(function() return State.UnrecognizedText() end)
end
