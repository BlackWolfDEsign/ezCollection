local _, ns = ...
local L = ns.L

-- Schlag- und Autoschuss-Timer: WoW Forever bringt eigene Schlagtimer mit (Blizzard_SwingTimer: Haupthand,
-- Schildhand, Distanz; Option „showSwingTimer“, Lage im Bearbeitungsmodus). ezCombat baut keinen zweiten,
-- sondern ergänzt Blizzards Leisten:
--   • Autoschuss-Fenster (Jäger): Die letzten 0,5 s vor dem Schuss rot markiert – wer sich jetzt bewegt,
--     verzögert den Autoschuss.
--   • Vorgemerkter Schlag: Heldenhafter Stoß, Spalten, Zermalmen und Raptorstoß warten auf den nächsten
--     Schlag. Solange einer vorgemerkt ist, leuchtet die Haupthand-Leiste und zeigt sein Symbol.
--   • Zauberstab-Schuss (seit 05.12.2026): füllt Blizzards Distanzleiste, wenn Blizzard es nicht selbst tut (unten).
-- Ein Knopf in den Einstellungen schaltet Blizzards Timer selbst ein und aus; ab Werk schaltet ezCombat ihn einmal ein
-- (Abschnitt „Ab Werk an für Autoangriff“).
local Swing = {}
ns.Swing = Swing

local CVAR = "showSwingTimer"
local AUTO_SHOT_WINDOW = 0.5
local FILL_MAIN = "ui-swingtimerbar-filling-mainhand"
local PIP = "ui-swingtimerbar-pip"

local zone, queuedFrame
local rangedSpeed
local previewUntil = 0

local function SwingType(name, fallback)
    local enum = Enum and Enum.PlayerSwingType
    return enum and enum[name] or fallback
end

Swing.CVAR = CVAR

-- Vorschau der Extras: Knopf „Zeigen“ oder Blizzards Bearbeitungsmodus (dort ist der Schlag-Timer zu sehen).
local function Previewing()
    return GetTime() < previewUntil or ezCore.EditMode.IsActive()
end

function Swing.GameTimerOn()
    return ns.CVarOn(CVAR)
end

-- Schaltet Blizzards Schlagtimer. → true nur, wenn das Spiel die Einstellung angenommen hat; „an“/„aus“ meldet
-- ezCombat erst dann (V-108), sonst, dass es nicht geklappt hat. Im Kampf schaltet der Knopf nicht um; die
-- Prüfung macht Core.SwitchCVar (eine Stelle, Gegenprüfung P14 zum Gesamtreview 18.11.2026), den Satz sagt ezCore
-- (Core.CombatNotice mit L.SWING_WHAT, das den Schlagtimer beim Namen nennt; T18-1).
function Swing.SetGameTimer(on)
    local ok, why = ezCore.SwitchCVar(CVAR, on and "1" or "0")
    if not ok then
        if why == "combat" then ezCore.CombatNotice(ns, L.SWING_WHAT) else ns.Print(L.SWING_FAILED) end
        return false
    end
    ns.Print(on and L.SWING_ON or L.SWING_OFF)
    Swing.ForgetSwitched()      -- jetzt die Wahl des Spielers: nichts mehr von ezCombat zurückzuholen
    return true
end

---------------------------------------------------------------------------
-- Ab Werk an für Autoangriff (Entscheidungen des Nutzers vom 05.12.2026: „Ab Werk an für Autoangriff (Empfohlen)“ und
-- „Zauberstab dazu“; Wunsch: Timer, „wann nächster Schuss oder Schlag erfolgen (kann)“)
---------------------------------------------------------------------------
-- Blizzards Schlagtimer ist eine Einstellung des Spiels (CVar showSwingTimer, ab Werk aus). ezCombat schaltet ihn EINMAL
-- ein – über ezCores Einmal-Weg (Core.MigrateOnce, Merker swingTimer0512), nur außerhalb des Kampfes (sonst danach),
-- und sagt es einmal im Chat mit dem Weg zum Kästchen. Wer ihn danach ausschaltet (Kästchen „Schlagtimer des Spiels“
-- oder Blizzards Optionen), behält ihn aus. Der Merker gilt je Charakter, wenn das Spiel die Einstellung je Charakter
-- speichert (C_CVar.GetCVarInfo, isStoredServerCharacter), sonst für das Konto – sonst schaltete ein zweiter Charakter
-- einen ausgeschalteten Timer wieder ein. Steht der Timer schon, ändert sich nichts.
-- Für welche Klassen: Laut Client-Tabellen (Build 1.60.1.71309) greift jede Klasse von WoW Forever automatisch an –
-- Krieger, Paladin, Jäger, Schurke, Schamane und Druide im Nahkampf bzw. mit Automatischem Schuss
-- (ChrClasses.HasStrengthAttackBonus = 1), Priester, Magier und Hexenmeister mit dem Zauberstab (Fertigkeit
-- „Zauberstäbe“, SkillLine 228; SkillRaceClassInfo.ClassMask 400). Mit „Zauberstab dazu“ gilt es darum für jeden
-- Charakter; eine Klassenliste braucht es nicht.
Swing.DEFAULT_FLAG = "swingTimer0512"

-- Speichert das Spiel showSwingTimer je Charakter? Gesperrt oder unbekannt: nein (Merker für das Konto)
function Swing.PerCharacter()
    local api = rawget(_G, "C_CVar")
    local info = type(api) == "table" and api.GetCVarInfo
    if type(info) ~= "function" then return false end
    local ok, value, _, _, perChar = pcall(info, CVAR)
    if not ok or ezCore.IsSecret(value) or ezCore.IsSecret(perChar) or value == nil then return false end
    return perChar == true
end

-- Ablage des Merkers: ezCombatDB.swingDefault (Konto) bzw. ezCombatDB.swingDefault.chars[charKey]
function Swing.DefaultStore()
    local db = ns.db
    if type(db) ~= "table" then return nil end
    if type(db.swingDefault) ~= "table" then db.swingDefault = {} end
    local store = db.swingDefault
    if not Swing.PerCharacter() then return store end
    local key = ezCore.charKey
    if ezCore.IsSecret(key) or type(key) ~= "string" or key == "" then return nil end
    if type(store.chars) ~= "table" then store.chars = {} end
    if type(store.chars[key]) ~= "table" then store.chars[key] = {} end
    return store.chars[key]
end

-- Einmal einschalten → true, wenn umgestellt; sonst false und Grund: "missing" (kein Blizzard_SwingTimer), "unknown"
-- (kein Speicher), "done" (schon erledigt), "combat" (wartet aufs Kampfende), "on" (stand schon), "failed" (abgelehnt)
function Swing.DefaultOn()
    if not rawget(_G, "SwingTimerMainHandFrame") then return false, "missing" end
    local store = Swing.DefaultStore()
    if not store then return false, "unknown" end
    if store[Swing.DEFAULT_FLAG] then return false, "done" end
    if ns.InCombat() then
        ns.AfterCombat(function() ns.Try("Swing", Swing.DefaultOn) end, "swingDefault")
        return false, "combat"
    end
    local switched, why = false, "on"
    ezCore.MigrateOnce(store, Swing.DEFAULT_FLAG, function()
        if Swing.GameTimerOn() then return end
        if ezCore.SwitchCVar(CVAR, "1") then
            switched, why = true, nil
            store[Swing.SWITCHED_FLAG] = true      -- vorher aus: ezCombat hat ihn umgestellt (Core.GameOptions unten)
            ns.Print(L.SWING_DEFAULT_ON:format(ns.PathText("OPT_HEADER_SWING", "OPT_SWING_GAME")))
        else
            why = "failed"
            ns.Print(L.SWING_FAILED)
        end
    end)
    return switched, why
end

---------------------------------------------------------------------------
-- Sammelstelle der umgestellten Spiel-Optionen (Core.GameOptions, ezCore/Werkzeuge/GameOptions.lua; Wunsch aus der
-- Prüfung G.6 vom 19.12.2026, Antwort des Nutzers „Ja, alter Wert je Eintrag (Empfohlen)“): ezCombat meldet Abfrage und
-- Rückweg an. „Umgestellt“ heißt: ezCombat hat den Timer selbst eingeschaltet (er war vorher aus – Merker swingSwitched,
-- seit dem 19.12.2026; wer ihn vorher einschaltete, hat keinen Merker und nichts zurückzuholen) und er steht noch an.
-- Zurückholen schaltet ihn aus (der alte Wert) und löscht den Merker; der Einmal-Merker bleibt, er kommt nicht wieder.
---------------------------------------------------------------------------
Swing.SWITCHED_FLAG = "swingSwitched"

-- Merker löschen: der Spieler hat selbst geschaltet (Kästchen) oder der Timer steht aus (auch über Blizzards Optionen)
function Swing.ForgetSwitched()
    local store = Swing.DefaultStore()
    if type(store) == "table" then store[Swing.SWITCHED_FLAG] = nil end
end

function Swing.GameOptionChanged()
    local store = Swing.DefaultStore()
    if not (type(store) == "table" and store[Swing.SWITCHED_FLAG] == true) then return false end
    if Swing.GameTimerOn() == true then return true end
    store[Swing.SWITCHED_FLAG] = nil        -- ausgeschaltet: ein späteres Einschalten ist die Wahl des Spielers
    return false
end

function Swing.GameOptionRestore()
    if not ezCore.SwitchCVar(CVAR, "0") then return false end
    Swing.ForgetSwitched()
    return true
end

if type(ezCore.GameOptions) == "table" and type(ezCore.GameOptions.Add) == "function" then
    ezCore.GameOptions.Add("ezCombat.showSwingTimer", { owner = "ezCombat",
        changed = function() return Swing.GameOptionChanged() end,
        restore = function() return Swing.GameOptionRestore() end })
end

local function TimerFrame(name)
    local frame = rawget(_G, name)
    if type(frame) == "table" and type(frame.StatusBar) == "table" then return frame, frame.StatusBar end
    return nil
end

---------------------------------------------------------------------------
-- Autoschuss-Fenster
---------------------------------------------------------------------------

local function RangedSpeed()
    if rangedSpeed and rangedSpeed > 0 then return rangedSpeed end
    local _, _, speed = UnitAttackSpeed("player")
    speed = ns.Num(speed)
    if (not speed or speed <= 0) and UnitRangedDamage then speed = ns.Num((UnitRangedDamage("player"))) end
    return speed
end

function Swing.UpdateZone()
    local timer, statusBar = TimerFrame("SwingTimerRangedFrame")
    local wanted = (ns.Enabled("swingExtras") and ns.playerClass == "HUNTER") or Previewing()
    if not (timer and wanted) then
        if zone then zone:Hide() end
        return
    end
    if not zone then
        zone = CreateFrame("Frame", nil, statusBar)
        zone:SetPoint("TOPRIGHT", statusBar, "TOPRIGHT", 0, 0)
        zone:SetPoint("BOTTOMRIGHT", statusBar, "BOTTOMRIGHT", 0, 0)
        local fill = zone:CreateTexture(nil, "OVERLAY")
        fill:SetAllPoints()
        fill:SetColorTexture(1, 0.15, 0.1, 0.45)
        local edge = zone:CreateTexture(nil, "OVERLAY", nil, 2)
        if ns.AtlasExists(PIP) then
            edge:SetAtlas(PIP, true)
        else
            edge:SetColorTexture(1, 0.3, 0.2, 1)
            edge:SetSize(2, statusBar:GetHeight())
        end
        edge:SetPoint("CENTER", zone, "LEFT", 0, 0)
        statusBar:HookScript("OnSizeChanged", function() Swing.UpdateZone() end)
    end
    local speed = RangedSpeed()
    local width = statusBar:GetWidth()
    if not (speed and speed > 0 and width and width > 0) then
        zone:Hide()
        return
    end
    zone:SetWidth(math.max(2, width * math.min(1, AUTO_SHOT_WINDOW / speed)))
    zone:Show()
end

---------------------------------------------------------------------------
-- Zauberstab-Schuss auf Blizzards Distanzleiste (Entscheidung des Nutzers vom 05.12.2026: „Zauberstab dazu“)
---------------------------------------------------------------------------
-- Blizzards Distanzleiste (SwingTimerRangedFrame, Forever-Quelle Blizzard_SwingTimer, Build 1.60.1.71309) steht, sobald
-- UnitAttackSpeed eine Fernkampf-Geschwindigkeit nennt, und füllt sich nur mit PLAYER_SWING der Art „Ranged“, das der
-- Server schickt. Ob er das für den Zauberstab (Schießen) tut, sagt die Quelle nicht – Blizzards Code kennt weder
-- Zauberstab noch Schießen. Darum: Gelingt ein Zauberstab-Schuss (UNIT_SPELLCAST_SUCCEEDED, Schießen) und kommt kein
-- PLAYER_SWING „Ranged“ dazu (Swing.WAND_MATCH Sekunden davor oder danach), füllt ezCombat die Leiste für diesen Schuss
-- selbst: eigener Kind-Rahmen über Blizzards Balken mit Blizzards Füllung und Pip (Atlanten der Vorlage), Tempo aus
-- ezCores Core.SpellValue.Wand (UnitRangedDamage, jeder Wert zuerst auf geheim geprüft; gesperrt die letzte offene
-- Lesung, sonst nichts). Kommt PLAYER_SWING „Ranged“ dazu, füllt Blizzard selbst – ezCombat zeichnet in dieser Sitzung
-- nichts mehr. Ohne sichtbare Distanzleiste (Kästchen aus, kein Fernkampftempo laut Spiel, „Versteckt“ im
-- Bearbeitungsmodus) erscheint nichts; die Spielprüfung „schlagtimer“ sagt, woran es liegt. Teil von swingExtras.
Swing.WAND = 5019               -- Schießen (Zauberstab): SkillLineAbility 2935, SkillLine 228 „Wands“ (Build 1.60.1.71309)
Swing.WAND_MATCH = 0.3          -- Sekunden: so nah liegen Schuss und Blizzards PLAYER_SWING desselben Schusses
local FILL_RANGED = "ui-swingtimerbar-filling-ranged"

local function IsCurrent(name)
    local fn = (C_Spell and C_Spell.IsCurrentSpell) or IsCurrentSpell
    if not fn then return false end
    local ok, current = pcall(fn, name)
    return ok and ns.Bool(current, false)
end

local wand = { covered = false, shotAt = nil, rangedAt = nil, bar = nil, untilTime = 0, duration = 0, shots = 0 }
Swing.wandState = wand          -- für die Spielprüfung und die Prüfungen

-- Ist dieser eigene Erfolg ein Zauberstab-Schuss? Offene ID: Schießen. Gesperrte ID: nur, wenn das Dauerfeuer läuft
-- (START_AUTOREPEAT_SPELL, RotationState) und Schießen gerade „aktuell“ ist (C_Spell.IsCurrentSpell, offen gelesen).
function Swing.IsWandShot(spellID)
    local id = ns.Num(spellID)
    if id then return id == Swing.WAND end
    if not ns.IsSecret(spellID) then return false end
    local State = ns.RotationState
    if not (State and State.Autorepeat and State.Autorepeat() == true) then return false end
    return IsCurrent(Swing.WAND)
end

local function WandBar(timer, statusBar)
    if wand.bar then return wand.bar end
    local bar = CreateFrame("Frame", nil, timer)
    bar:SetAllPoints(statusBar)
    bar:SetFrameLevel(statusBar:GetFrameLevel() + 1)
    bar:EnableMouse(false)
    local fill = bar:CreateTexture(nil, "ARTWORK")
    if ns.AtlasExists(FILL_RANGED) then
        fill:SetAtlas(FILL_RANGED)
    else
        fill:SetColorTexture(0.45, 0.75, 1, 1)
    end
    fill:SetBlendMode("ADD")      -- Blizzards Beschriftung darunter bleibt lesbar
    fill:SetPoint("TOPLEFT", bar, "TOPLEFT", 0, 0)
    fill:SetPoint("BOTTOMLEFT", bar, "BOTTOMLEFT", 0, 0)
    fill:SetWidth(1)
    bar.fill = fill
    local pip = bar:CreateTexture(nil, "OVERLAY")
    if ns.AtlasExists(PIP) then
        pip:SetAtlas(PIP, true)
    else
        pip:SetColorTexture(1, 1, 1, 1)
        pip:SetSize(2, statusBar:GetHeight())
    end
    pip:SetPoint("CENTER", fill, "RIGHT", 0, 0)
    bar.pip = pip
    bar:SetScript("OnUpdate", function() Swing.DrawWand() end)
    bar:Hide()
    wand.bar = bar
    return bar
end

-- Füllung nach der verstrichenen Zeit; am Ende aus
function Swing.DrawWand()
    local bar = wand.bar
    if not bar or not bar:IsShown() then return end
    local left = wand.untilTime - GetTime()
    if left <= 0 or wand.duration <= 0 then
        bar:Hide()
        return
    end
    local width = ns.Num(bar:GetWidth()) or 0
    bar.fill:SetWidth(math.max(1, width * (1 - left / wand.duration)))
end

-- Füllung für duration Sekunden starten → true, wenn sie steht
function Swing.StartWand(duration)
    duration = ns.Num(duration)
    local timer, statusBar = TimerFrame("SwingTimerRangedFrame")
    if not (timer and duration and duration > 0) then return false end
    local bar = WandBar(timer, statusBar)
    wand.untilTime, wand.duration = GetTime() + duration, duration
    bar:Show()
    Swing.DrawWand()
    return true
end

function Swing.StopWand()
    if wand.bar then wand.bar:Hide() end
end

-- Ein Zauberstab-Schuss ist gelungen. → true, wenn ezCombat die Leiste füllt
function Swing.OnWandShot()
    local now = GetTime()
    wand.shotAt, wand.shots = now, wand.shots + 1
    if wand.rangedAt and math.abs(now - wand.rangedAt) <= Swing.WAND_MATCH then wand.covered = true end
    if wand.covered or not ns.Enabled("swingExtras") then return false end
    local info = ezCore.SpellValue and ezCore.SpellValue.Wand and ezCore.SpellValue.Wand()
    return Swing.StartWand(type(info) == "table" and info.speed or nil)
end

-- PLAYER_SWING „Ranged“: Blizzard füllt die Leiste selbst. Kam der Schuss eben erst, deckt Blizzard den Zauberstab ab.
function Swing.OnRangedSwing()
    local now = GetTime()
    wand.rangedAt = now
    if wand.shotAt and math.abs(now - wand.shotAt) <= Swing.WAND_MATCH then
        wand.covered = true
        Swing.StopWand()
    end
end

---------------------------------------------------------------------------
-- Leisten nebeneinander (Spieltest vom 06.12.2026; Bildschirmfoto, Nutzer wörtlich: „die 3 balken sollten etwas schmaler
-- nebeneinander stehen“)
---------------------------------------------------------------------------
-- Blizzards Quelle (Forever-Zweig, Blizzard_SwingTimer, Build 1.60.1.71309):
--   • Drei Leisten SwingTimerMainHandFrame, -OffHandFrame, -RangedFrame (SwingTimerFrameTemplate: Systeme des
--     Bearbeitungsmodus und BottomManagedFrameTemplate, layoutIndex 9, 10, 11). In Blizzards Lage (IsInDefaultPosition)
--     stellt der Container unten (BottomManagedFrameContainer, Blizzard_ManagedFrameSystem) sie untereinander; Breite und
--     Höhe kommen aus dem Bearbeitungsmodus (EditModeSwingTimerSystemMixin:UpdateSystemSettingWidth/-Height).
--   • Leere Leisten blendet Blizzard selbst aus: SwingTimerMixin:ShouldBeShown verlangt HasAppropriateWeapon (Schildhand:
--     Nebenhand-Tempo aus UnitAttackSpeed > 0, Distanz: Fernkampf-Tempo > 0); nur im Bearbeitungsmodus stehen alle drei.
--     Im Ruhezustand zeigt eine sichtbare Leiste „0.0“ (ClearSwingTimer) – mit Blizzards Sichtbarkeit „Immer“ (ab Werk).
--     ezCombat blendet Blizzards Leisten nicht selbst aus: Hide/Show liefen über Blizzards OnShow/OnHide in den Container
--     (AddManagedFrame/RemoveManagedFrame schreiben seine Tabelle showingFrames und legen ihn neu an, samt des geschützten
--     ExtraAbilityContainer) – ein Schreiben in Blizzards Tabellen aus Addon-Code (Leitlinie 5). Ob eine Leiste ohne
--     Waffe stehen bleibt, zeigt die Spielprüfung „schlagtimer“ (Blizzards eigene Antwort HasAppropriateWeapon).
-- Was ezCombat tut (Schalter swingRow, ab Werk an): Stehen alle drei Leisten in Blizzards Lage (keine im
-- Bearbeitungsmodus verschoben) und mit gleichem Maßstab, stellt ezCombat die gerade sichtbaren nebeneinander in die
-- Zeile der untersten (nächst den Aktionsleisten; der Container stellt von oben nach unten: Zauberleiste 2, Schlagtimer
-- 9–11, Sonderknopf 15). Ausgang ist Blizzards Lage und Breite dieser Leiste: die Reihe mittig an ihrer Stelle, Abstand
-- Swing.ROW_GAP, je Leiste Blizzards Breite geteilt durch die Zahl der Leisten, aber mindestens Swing.ROW_MIN_WIDTH. Eine
-- Leiste allein bleibt, wie Blizzard sie stellt. Den Platz der übrigen Leisten hält Blizzards Container weiter frei (er
-- rechnet mit ihrer Höhe; das zu ändern hieße, in Blizzards Tabellen zu schreiben).
--   • Nur Blizzards gesicherte C-Methoden der Rahmen: SetPointBase/ClearAllPointsBase (ohne die Hülle des
--     Bearbeitungsmodus, die in Blizzards Tabellen schreibt; wie ezPanels Platz oben) und SetWidth. Nichts wird in
--     Blizzards Tabellen geschrieben, kein Blizzard-Code gerufen, der dort schreibt.
--   • Blizzard stellt die Leisten bei jedem Neuaufbau des Containers zurück (Zauberleiste, Sonderknopf …) – ezCombat ordnet
--     danach neu an (hooksecurefunc an BottomManagedFrameContainer.Layout). Im Kampf (Entscheidung vom 15.12.2026: „Ja,
--     auch im Kampf (Empfohlen)“, Ausnahme zu Leitlinie 5; bis dahin nur außerhalb des Kampfes) nur aus diesem Haken,
--     also gleich nach Blizzards eigenem Neuaufbau, und nur an Leisten, die das Spiel nicht sperrt (ezCore.FrameLocked:
--     weder geschützt noch mit Anker-Sperre) – mit denselben gesicherten Methoden; jeder andere Anlass (Schalter,
--     Ereignis) und jede gesperrte Leiste warten bis PLAYER_REGEN_ENABLED. So stehen die Leisten auch nach einem Zauber
--     mit Zauberzeit oder Blizzards Sichtbarkeit „Im Kampf“ sofort wieder nebeneinander. Aus (Schalter) heißt auch im
--     Kampf: beim nächsten Neuaufbau Blizzards Lage und Breite.
--   • Bearbeitungsmodus: Solange er offen ist, gilt Blizzards Lage und Breite (zurückgestellt) – dort verschiebt und
--     vergrößert der Spieler Blizzards Leisten selbst; danach wieder nebeneinander, solange alle in Blizzards Lage stehen.
--   • Aus (Schalter): Blizzards Lage und Breite zurück (gemerkt nach Blizzards letzter Anordnung).
Swing.ROW_GAP = 6               -- px zwischen den Leisten
-- px: so schmal mindestens. Blizzards Vorlage legt hinter die Beschriftung einen Schatten von 171 px Breite
-- (StatusBar.TypeLabelShadow), die Leiste ist innen 5 px je Seite eingerückt: 171 + 10 = 181. Schmaler ragte der Schatten
-- rechts aus der Leiste. Blizzards eigenes Mindestmaß ist 213 (Bearbeitungsmodus, Breite).
Swing.ROW_MIN_WIDTH = 181
Swing.FRAMES = { "SwingTimerMainHandFrame", "SwingTimerOffHandFrame", "SwingTimerRangedFrame" }

local row = { orig = {}, applied = false, why = "off" }
Swing.row = row                 -- für die Spielprüfung und die Prüfungen

local function Num(value) return ezCore.Num(value) end

-- Blizzards Leisten als Liste { frame, name } (fehlende ausgelassen)
local function Bars()
    local list = {}
    for _, name in ipairs(Swing.FRAMES) do
        local frame = rawget(_G, name)
        if type(frame) == "table" then list[#list + 1] = { frame = frame, name = name } end
    end
    return list
end

-- Im Kampf fasst ezCombat Blizzards Leisten nur aus dem Haken an Blizzards Neuaufbau an (row.inLayout, Kopf dieses
-- Abschnitts) und nie eine gesperrte (geschützt bzw. Anker-Sperre, ezCore.FrameLocked).
local function CombatHold(frame)
    if ezCore.FrameLocked(frame) then return true end
    return ns.InCombat() and not row.inLayout
end

-- Darf ezCombat diese Leiste anfassen? Blizzards gesicherte Methoden da, in Blizzards Lage, nicht im Kampf.
-- → true | false, Grund
local function Movable(frame)
    if type(frame.SetPointBase) ~= "function" or type(frame.ClearAllPointsBase) ~= "function" then return false, "missing" end
    if type(frame.IsInDefaultPosition) ~= "function" then return false, "missing" end
    local ok, default = pcall(frame.IsInDefaultPosition, frame)
    if not ok or ezCore.IsSecret(default) or default ~= true then return false, "moved" end
    if CombatHold(frame) then return false, "combat" end
    return true
end

local function Shown(frame)
    local shown = ezCore.PlainCall(frame.IsShown, frame)
    return shown == true
end

-- Blizzards Lage und Breite einer Leiste merken: die Punkte, solange ezCombat sie seit Blizzards letzter Anordnung nicht
-- gesetzt hat (entry.moved), die Breite, solange sie nicht ezCombats ist (entry.narrow; stellt Blizzard eine andere ein,
-- etwa nach einem Wechsel des Layouts, gilt Blizzards). → true, wenn lesbar
local function Remember(frame)
    local entry = row.orig[frame] or {}
    row.orig[frame] = entry
    local width = Num(ezCore.PlainCall(frame.GetWidth, frame))
    if entry.narrow and not (width and math.abs(width - entry.narrow) < 0.5) then entry.narrow = nil end
    if not entry.narrow then entry.width = width end
    if entry.moved then return entry.width ~= nil and entry.points ~= nil end
    local points = {}
    for i = 1, (Num(frame:GetNumPoints()) or 0) do
        local point, rel, relPoint, x, y = frame:GetPoint(i)
        if not ezCore.Usable(point, rel, relPoint, x, y) then return false end
        points[#points + 1] = { point, rel, relPoint, Num(x) or 0, Num(y) or 0 }
    end
    entry.points = points
    return entry.width ~= nil and #points > 0
end

-- Blizzards Lage und Breite zurück (nur, was ezCombat verändert hat). Im Kampf: nach dem Kampf.
-- Wartet etwas (Kampf), bleibt row.applied gesetzt: Der nächste Neuaufbau durch Blizzard holt es nach (Swing.AfterLayout).
function Swing.RestoreRow()
    local any, pending = false, false
    for frame, entry in pairs(row.orig) do
        if entry.moved or entry.narrow then
            if CombatHold(frame) then
                pending = true
                ns.AfterCombat(function() ns.Try("Swing", Swing.ArrangeRow) end, "swingRow")
            else
                pcall(function()
                    if entry.moved then
                        frame:ClearAllPointsBase()
                        for _, p in ipairs(entry.points or {}) do frame:SetPointBase(p[1], p[2], p[3], p[4], p[5]) end
                    end
                    if entry.narrow and entry.width then frame:SetWidth(entry.width) end
                end)
                entry.moved, entry.narrow = nil, nil
                any = true
            end
        end
    end
    row.applied = pending
    return any
end

-- Waagrechter Anteil eines Ankerpunkts: -1 links, 0 Mitte, 1 rechts
local function Side(point)
    if type(point) ~= "string" then return nil end
    if point:find("LEFT") then return -1 end
    if point:find("RIGHT") then return 1 end
    return 0
end

-- Die sichtbaren Leisten nebeneinander stellen. → true, wenn angeordnet; sonst false und Grund ("off", "editmode",
-- "missing", "moved", "combat", "single", "scale", "points")
function Swing.ArrangeRow()
    if not ns.Enabled("swingRow") then
        Swing.RestoreRow()
        row.why = "off"
        return false, "off"
    end
    if ezCore.EditMode and ezCore.EditMode.IsActive and ezCore.EditMode.IsActive() then
        Swing.RestoreRow()
        row.why = "editmode"
        return false, "editmode"
    end
    local bars = Bars()
    for _, bar in ipairs(bars) do
        local ok, why = Movable(bar.frame)
        if not ok then
            if why == "combat" then
                ns.AfterCombat(function() ns.Try("Swing", Swing.ArrangeRow) end, "swingRow")
            else
                Swing.RestoreRow()
            end
            row.why = why
            return false, why
        end
    end
    local visible, scale = {}, nil
    for _, bar in ipairs(bars) do
        if Shown(bar.frame) then
            local frameScale = Num(bar.frame:GetScale()) or 1
            if scale and math.abs(scale - frameScale) > 0.001 then
                Swing.RestoreRow()
                row.why = "scale"
                return false, "scale"
            end
            scale = frameScale
            visible[#visible + 1] = bar.frame
        end
    end
    -- Blizzards Lage und Breite (nach Blizzards letzter Anordnung)
    for _, frame in ipairs(visible) do
        if not Remember(frame) then
            row.why = "points"
            return false, "points"
        end
    end
    if #visible < 2 then
        Swing.RestoreRow()
        row.why = "single"
        return false, "single"
    end
    -- Ausgang: die unterste Leiste in Blizzards Lage (gemerkte Punkte: je ein Punkt am selben Container, gleiche Art;
    -- y wächst nach oben, die kleinste ist die unterste – so springt die Reihe nicht, wenn ezCombat sie schon gestellt hat)
    local base, first
    for _, frame in ipairs(visible) do
        local origin = row.orig[frame]
        local p = origin and origin.points and #origin.points == 1 and origin.points[1]
        if not (p and origin.width and origin.width > 0) or (first and (p[1] ~= first[1] or p[2] ~= first[2])) then
            Swing.RestoreRow()
            row.why = "points"
            return false, "points"
        end
        first = first or p
        if not base or p[5] < row.orig[base].points[1][5] then base = frame end
    end
    local origin = row.orig[base]
    local p = origin.points[1]
    local side = Side(p[1])
    if side == nil then
        row.why = "points"
        return false, "points"
    end
    local gap, n = Swing.ROW_GAP, #visible
    local width = math.max(Swing.ROW_MIN_WIDTH, (origin.width - gap * (n - 1)) / n)
    local total = width * n + gap * (n - 1)
    -- Mitte der Reihe = Mitte von Blizzards unterster Leiste (bezogen auf ihren Ankerpunkt)
    local center = p[4] - side * origin.width / 2
    local okAll = pcall(function()
        for index, frame in ipairs(visible) do
            local mid = center - total / 2 + width / 2 + (index - 1) * (width + gap)
            local entry = row.orig[frame]
            entry.moved, entry.narrow = true, width
            frame:ClearAllPointsBase()
            frame:SetPointBase(p[1], p[2], p[3], mid + side * width / 2, p[5])
            frame:SetWidth(width)
        end
    end)
    row.applied = true
    row.why = okAll and "on" or "error"
    return okAll, row.why
end

-- Nach Blizzards Neuaufbau des Containers: Die Punkte der sichtbaren Leisten sind wieder Blizzards (die Breite nicht) –
-- merken, neu anordnen. Eine verborgene Leiste stellt Blizzard erst beim Zeigen neu (UpdateFrame).
-- Nur hier darf im Kampf angeordnet werden (row.inLayout, CombatHold).
function Swing.AfterLayout()
    for frame, entry in pairs(row.orig) do
        if Shown(frame) then entry.moved = nil end
    end
    if not (ns.Enabled("swingRow") or row.applied) then return end
    row.inLayout = true
    local ok, problem = pcall(Swing.ArrangeRow)
    row.inLayout = false
    if not ok then error(problem, 0) end
end

local rowHooked = false
function Swing.HookRow()
    if rowHooked then return true end
    local container = rawget(_G, "BottomManagedFrameContainer")
    if type(container) ~= "table" or type(container.Layout) ~= "function" then return false end
    hooksecurefunc(container, "Layout", function() ns.Try("Swing", Swing.AfterLayout) end)
    rowHooked = true
    return true
end

---------------------------------------------------------------------------
-- Vorgemerkter Schlag
---------------------------------------------------------------------------


function Swing.QueuedSpell()
    for name, id in pairs(ns.ClassSpellNames("nextSwing")) do
        if IsCurrent(name) then return name, id end
    end
    return nil
end

local function QueuedFrame(timer, statusBar)
    if queuedFrame then return queuedFrame end
    local frame = CreateFrame("Frame", nil, timer)
    frame:SetAllPoints(statusBar)
    frame:SetFrameLevel(statusBar:GetFrameLevel() + 2)
    local glow = frame:CreateTexture(nil, "OVERLAY")
    glow:SetAllPoints()
    if ns.AtlasExists(FILL_MAIN) then
        glow:SetAtlas(FILL_MAIN)
    else
        glow:SetColorTexture(1, 0.82, 0, 1)
    end
    glow:SetBlendMode("ADD")
    glow:SetAlpha(0.55)
    local icon = frame:CreateTexture(nil, "OVERLAY")
    local size = math.max(14, statusBar:GetHeight() + 6)
    icon:SetSize(size, size)
    icon:SetPoint("RIGHT", frame, "LEFT", -4, 0)
    icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
    frame.icon = icon
    frame:Hide()
    queuedFrame = frame
    return frame
end

function Swing.UpdateQueued()
    local timer, statusBar = TimerFrame("SwingTimerMainHandFrame")
    if not timer then return end
    local name, id = nil, nil
    if Previewing() then
        name, id = next(ns.ClassSpellNames("nextSwing"))
        if not name then name, id = ns.SpellName(78), 78 end
    elseif ns.Enabled("swingExtras") then
        name, id = Swing.QueuedSpell()
    end
    if not name then
        if queuedFrame then queuedFrame:Hide() end
        return
    end
    local frame = QueuedFrame(timer, statusBar)
    frame.icon:SetTexture(ezCore.Spells.Icon(id) or 132282)
    frame:Show()
end

---------------------------------------------------------------------------

local updateQueuedSoon = ns.Throttle(Swing.UpdateQueued, 0.02)

-- swingType kann gesperrt sein: erst offen lesen, dann vergleichen (T3-1, Leitlinie 6).
ns.On("PLAYER_SWING", function(_, duration, swingType)
    if ns.Plain(swingType) == SwingType("Ranged", 2) then
        rangedSpeed = ns.Num(duration)
        Swing.UpdateZone()
        Swing.OnRangedSwing()
    end
    updateQueuedSoon()
end)
-- Einheiten-Ereignisse nur für den Spieler (ns.OnUnit, T8-1): der Filter liegt bei ezCore, eine gesperrte Einheit
-- zählt dort als der Spieler und wird hier nie verglichen (T3-1).
for _, event in ipairs({ "UNIT_ATTACK_SPEED", "UNIT_RANGEDDAMAGE", "UNIT_INVENTORY_CHANGED" }) do
    ns.OnUnit(event, "player", function()
        rangedSpeed = nil
        Swing.UpdateZone()
    end)
end
for _, event in ipairs({ "UNIT_SPELLCAST_SUCCEEDED", "UNIT_SPELLCAST_FAILED", "UNIT_SPELLCAST_INTERRUPTED" }) do
    ns.OnUnit(event, "player", updateQueuedSoon)
end
-- Zauberstab-Schuss (eine gesperrte Einheit stellt ezCore als den Spieler zu)
ns.OnUnit("UNIT_SPELLCAST_SUCCEEDED", "player", function(_, _, _, spellID)
    if Swing.IsWandShot(spellID) then Swing.OnWandShot() end
end)
-- Ohne Einheit. CURRENT_SPELL_CAST_CHANGED nennt als ersten Wert einen Wahrheitswert (cancelledCast) – vorher
-- ließ der Vergleich „nil oder player“ das Ereignis darum nie durch.
for _, event in ipairs({ "CURRENT_SPELL_CAST_CHANGED", "ACTIONBAR_UPDATE_STATE", "PLAYER_REGEN_ENABLED" }) do
    ns.On(event, updateQueuedSoon)
end

ns.OnSettingChanged(function(key)
    if key == "swingExtras" then
        Swing.UpdateZone()
        Swing.UpdateQueued()
        if not ns.Enabled("swingExtras") then Swing.StopWand() end
    elseif key == "swingRow" then
        ns.Try("Swing", Swing.ArrangeRow)
    end
end)

ns.OnReady(function()
    ns.WhenAddOnLoaded("Blizzard_SwingTimer", function()
        Swing.UpdateZone()
        Swing.UpdateQueued()
        ns.Try("Swing", Swing.DefaultOn)     -- einmal ab Werk an (oben)
        ns.Try("Swing", Swing.HookRow)
        ns.Try("Swing", Swing.ArrangeRow)
    end)
end)
-- Waffenwechsel: Blizzard zeigt oder verbirgt eine Leiste und baut den Container neu auf (Swing.AfterLayout); im Kampf
-- Gesperrtes holt ns.AfterCombat nach (Schlüssel „swingRow“)

-- „Schlagtimer aus“ mit dem Weg zum Kästchen (Core.SettingsPathText, T18-18)
function Swing.OffText()
    return L.STATUS_SWING_OFF:format(ns.PathText("OPT_HEADER_SWING", "OPT_SWING_GAME"))
end

ns.AddStatusLine(function()
    if rawget(_G, "SwingTimerMainHandFrame") and not Swing.GameTimerOn() then return Swing.OffText() end
end)

-- Vorschau: Autoschuss-Fenster und vorgemerkter Schlag für 3 Sekunden (nur sichtbar, wenn Blizzards Timer an ist).
ns.AddPreview("swing", 50, function()
    if not rawget(_G, "SwingTimerMainHandFrame") then return false end
    if not Swing.GameTimerOn() then
        ns.Print(Swing.OffText())
        return false
    end
    previewUntil = GetTime() + 3
    Swing.UpdateZone()
    Swing.UpdateQueued()
    -- mit angelegtem Zauberstab: einmal die Füllung des Schusses (Tempo des Stabs, höchstens die Vorschau lang)
    local info = ns.Enabled("swingExtras") and ezCore.SpellValue and ezCore.SpellValue.Wand and ezCore.SpellValue.Wand()
    local speed = type(info) == "table" and ns.Num(info.speed) or nil
    if speed and speed > 0 then Swing.StartWand(math.min(speed, 3)) end
    C_Timer.After(3.1, function()
        Swing.UpdateZone()
        Swing.UpdateQueued()
    end)
    return true
end)

-- Bearbeitungsmodus: Autoschuss-Fenster und vorgemerkter Schlag am Schlag-Timer, solange er offen ist.
ns.Listen("EDIT_MODE", function()
    Swing.UpdateZone()
    Swing.UpdateQueued()
    ns.Try("Swing", Swing.ArrangeRow)       -- offen: Blizzards Lage; zu: wieder nebeneinander
end)

-- Spielprüfung „/ez debug pruefe schlagtimer“ (05.12.2026; nur mit dem Entwicklerschalter, Ausgabe deutsch – Leitlinie 7):
-- Einstellung des Spiels, Merker „ab Werk an“, Blizzards Leisten, Fernkampftempo laut Spiel, Zauberstab und ob Blizzard
-- dessen Schüsse selbst füllt. Gesperrte Werte heißen „gesperrt“ und werden nie verglichen. Läuft auch im Kampf.
function Swing.CheckState(out)
    out("Schlagtimer des Spiels (showSwingTimer)", Swing.GameTimerOn() and "an" or "aus")
    out("Einstellung je Charakter gespeichert", Swing.PerCharacter() and "ja" or "nein (Konto)")
    local store = Swing.DefaultStore()
    out("Einmal ab Werk eingeschaltet (Merker)", store and store[Swing.DEFAULT_FLAG] and "ja" or "nein")
    for _, name in ipairs(Swing.FRAMES) do
        local frame = rawget(_G, name)
        local shown = type(frame) == "table" and ezCore.PlainCall(frame.IsVisible, frame) or nil
        out(name .. " sichtbar", type(frame) ~= "table" and "fehlt" or (shown == nil and "unbekannt") or (shown and "ja" or "nein"))
        if type(frame) == "table" then
            -- Blizzards eigene Antwort, ob die Leiste eine Waffe hat (nur außerhalb des Kampfes gefragt: im Kampf sperrt das
            -- Spiel das Tempo, und Blizzards Vergleich liefe dann in ezCombats Ausführung)
            local weapon = "im Kampf nicht gefragt"
            if not ns.InCombat() and type(frame.HasAppropriateWeapon) == "function" then
                local okWeapon, has = pcall(frame.HasAppropriateWeapon, frame)
                weapon = okWeapon and (has and "ja" or "nein") or "Fehler"
            end
            local default = type(frame.IsInDefaultPosition) == "function" and ezCore.PlainCall(frame.IsInDefaultPosition, frame)
            local width = ezCore.Num(ezCore.PlainCall(frame.GetWidth, frame))
            out(name .. ": Waffe laut Blizzard / Blizzards Lage / Breite", weapon .. " / " .. tostring(default) .. " / "
                .. tostring(width and math.floor(width + 0.5) or "?"))
        end
    end
    out("Leisten nebeneinander (swingRow)", (ns.Enabled("swingRow") and "an" or "aus") .. ", Stand: " .. tostring(row.why))
    -- „Leere“ Leisten: Blizzard zeigt Schildhand und Distanz nur mit Tempo > 0 (HasAppropriateWeapon). Zum Vergleich, was in
    -- den Plätzen liegt (Klasse 2 = Waffe, 4 = Rüstung, etwa ein Schild)
    local function Tell(value)
        if ezCore.IsSecret(value) then return "gesperrt" end
        return tostring(value)
    end
    local ok, _, offhand, ranged = pcall(rawget(_G, "UnitAttackSpeed") or error, "player")
    out("Nebenhandtempo laut UnitAttackSpeed", ok and Tell(offhand) or "Fehler")
    out("Fernkampftempo laut UnitAttackSpeed", ok and Tell(ranged) or "Fehler")
    for _, slot in ipairs({ 17, 18 }) do
        local item = ezCore.PlainCall(rawget(_G, "GetInventoryItemID"), "player", slot)
        local classID, subclassID
        if item and C_Item and C_Item.GetItemInfoInstant then
            local okInfo, _, _, _, _, _, class, subclass = pcall(C_Item.GetItemInfoInstant, item)
            if okInfo then classID, subclassID = ezCore.Plain(class), ezCore.Plain(subclass) end
        end
        out("Platz " .. slot .. (slot == 17 and " (Schildhand)" or " (Distanz)"), item and ("Gegenstand " .. Tell(item)
            .. ", Klasse " .. tostring(classID) .. "/" .. tostring(subclassID)) or "leer")
    end
    local info, why = nil, nil
    if ezCore.SpellValue and ezCore.SpellValue.Wand then info, why = ezCore.SpellValue.Wand() end
    out("Zauberstab: Tempo", type(info) == "table" and info.speed or (why or "keiner"))
    out("Zauberstab-Schüsse in dieser Sitzung", wand.shots)
    out("Blizzard füllt den Zauberstab selbst", wand.covered and "ja (PLAYER_SWING „Ranged“ zum Schuss)"
        or (wand.shots > 0 and "nein – ezCombat füllt" or "noch kein Schuss"))
    out("Füllung von ezCombat gerade sichtbar", wand.bar and wand.bar:IsShown() and "ja" or "nein")
    out("Schalter swingExtras", ns.Enabled("swingExtras") and "an" or "aus", "an")
end

if ezCore.Debug and ezCore.Debug.AddCheck then
    ezCore.Debug.AddCheck("schlagtimer", {
        owner = "ezCombat", combat = true,
        title = "Schlagtimer: Einstellung, ab Werk an, Blizzards Leisten, Zauberstab-Schuss",
        run = function(out) Swing.CheckState(out) end,
    })
end
