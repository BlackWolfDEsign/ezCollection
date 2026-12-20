local _, ns = ...
local L = ns.L
local Core = ezCore

--[[
    Ring-Symbole an der Minikarte: Ziehen um den Ring für alle Symbole und Blizzards Auge der Warteschlange auf dem Ring
    (Wunsch G.21; Antwort des Nutzers vom 20.12.2026 auf die Frage A/B/C: „a+b aber ziehen am ring für alle“).

    Ziehen am Ring: Jedes Symbol, das ezMap auf den Ring der Minikarte setzt (Lupe und Kalender der kompakten Minikarte,
    das Auge), lässt sich mit der linken Maustaste um den runden bzw. eckigen Ring ziehen (Compact.RingOffset). Der
    Winkel wird gespeichert (minimapAngleTracking, minimapAngleCalendar, minimapAngleQueue) und steht auch als Schieber in
    „Feinheiten“, dazu ein Knopf „Zurücksetzen“ (Leitlinie 3). Gezogen wird nur außerhalb des Kampfes und nie im
    Bearbeitungsmodus; beginnt der Kampf beim Ziehen, bleibt der letzte Winkel. Blizzards Knöpfe melden Ziehen nur,
    solange ezMap sie auf den Ring gesetzt hat (RegisterForDrag, danach wieder ohne – Blizzard registriert für keinen
    der drei ein Ziehen: Camelot/MinimapTrackingButton.xml, GameTimeFrameTemplate.xml, QueueStatusFrame.xml). Ein
    gezogener Knopf löst danach keinen Klick aus (das Spiel schickt nach OnDragStart kein OnClick). Blizzards Menü
    „Aufspüren“ geht schon beim Drücken auf (DropdownButtonMixin:OnMouseDown_Intrinsic) und bleibt nach dem Ziehen der
    Lupe offen: Es aus Addon-Code zu schließen (CloseMenu) liefe durch Blizzards gemeinsamen Menü-Manager – das wäre eine
    Ausnahme von Leitlinie 5 (Review vom 20.12.2026); ein Klick daneben schließt es wie immer.

    Blizzards Auge der Warteschlange (QueueStatusButton, Blizzard_QueueStatusFrame/Mainline/QueueStatusFrame.xml: 45 × 45,
    ein System des Bearbeitungsmodus): Schalter „minimapQueueRing“ (ab Werk aus). Es bekommt Blizzards Rand des Rings
    (wie Lupe und Kalender, Compact.Ring ohne Maske – das Auge ist schon rund) und genau die Größe von Blizzards Lupe
    auf dem Bildschirm (Ring.QueueScale; Spieltest vom 20.12.2026 mit 32 Bildpunkten: „fast, etwas zu groß“ – Lupe und
    Kalender sind 23 groß, Camelot/MinimapTrackingButton.xml und GameTimeFrameTemplate.xml; nur, solange im Bearbeitungsmodus Blizzards Größe 100 % eingestellt ist – eine eigene Wahl dort
    gilt) und einen Platz auf dem Ring (ab Werk 225°, unten links: Blizzards eigener Platz, Camelot/
    EditModePresetLayoutConstants.lua GROUP_FINDER_OFFSET_X/Y = −68/−68 an der Minikarte). Nur solange Blizzard das Auge
    an seinen Platz stellt (EditModeSystemMixin:IsInDefaultPosition): Hat der Spieler es im Bearbeitungsmodus
    verschoben, lässt ezMap es in Ruhe. Beim Öffnen des Bearbeitungsmodus geht es an Blizzards Platz und in Blizzards
    Größe zurück, danach wieder auf den Ring. Setzt Blizzard Lage oder Größe selbst neu (UpdateDefaultAnchor,
    UpdateSystemSettingSize – hooksecurefunc), gilt das als Blizzards Lage, und ezMap setzt es danach (außerhalb des
    Kampfes) wieder auf den Ring.

    Taint (Leitlinie 5): Keiner dieser Knöpfe ist geschützt; ezMap ruft nur ihre Methoden (SetPoint bzw. beim Auge
    SetPointBase, SetScaleBase, SetFrameLevel, RegisterForDrag, HookScript), schreibt nichts in Blizzards Tabellen und baut nur außerhalb des Kampfes
    um (sonst nach dem Kampf, ns.AfterCombat). Gestaltet ein anderes Addon die Minikarte (SexyMap), hält sich ezMap heraus.
    Beim Auge nur Blizzards C-Methoden SetPointBase, ClearAllPointsBase und SetScaleBase (wie ezCombat und ezPanel): Der
    Bearbeitungsmodus legt über SetPoint, ClearAllPoints und SetScale seiner Systeme eigene Hüllen
    (Blizzard_EditMode/Shared/EditModeSystemTemplates.lua, OnSystemLoad). Aus Addon-Code gerufen, schrieben sie verunreinigt
    in Blizzards Tabellen – SetPointOverride setzt EditModeManagerFrame.editModeSystemAnchorDirty, das Blizzards OnUpdate im
    Bearbeitungsmodus liest und danach OnAnyEditModeSystemAnchorChanged an allen Systemen (auch den Aktionsleisten) ruft;
    ClearAllPointsOverride schreibt snappedToFrame. Prüfung vom 20.12.2026 auf einen fremden Hinweis (Gemini, vom Nutzer
    eingefügt). Blizzards eigene Punkte des Auges rechnet Blizzard mit der Skalierung des Knopfs (Camelot/
    QueueStatusFrameOverrides.lua UpdateDefaultAnchor, ApplySystemAnchor: Versatz / GetScale()); ezMap merkt sich darum die
    Skalierung zu den Punkten und rechnet sie beim Zurückstellen um.
]]

local Compact = ns.MinimapCompact
local Ring = {}
ns.MinimapRing = Ring

Compact.QUEUE_ANGLE = 225       -- Blizzards Platz des Auges: −68, −68 von der Mitte der Minikarte (unten links)
-- Größe wie Lupe und Kalender (23, Camelot/MinimapTrackingButton.xml), falls die Lupe fehlt; vorher 32 wie
-- ExternalEventURLMinimapButton – im Spieltest vom 20.12.2026 „fast, etwas zu groß“ (Rand 42 statt 30 wie bei der Lupe)
Compact.QUEUE_SIZE = 23
Compact.QUEUE_BASE = 45         -- Blizzards Größe des Knopfs (QueueStatusFrame.xml), falls GetWidth nichts liefert
Ring.DEFAULTS = { tracking = Compact.TRACKING_ANGLE, calendar = Compact.CALENDAR_ANGLE, queue = Compact.QUEUE_ANGLE }
Ring.ORDER = { "tracking", "calendar", "queue" }

local function F(v) if type(v) == "table" then return v end return nil end

local function EditModeActive()
    local em = Core.EditMode
    return type(em) == "table" and type(em.IsActive) == "function" and em.IsActive() == true
end

local function QueueButton() return F(rawget(_G, "QueueStatusButton")) end
Ring.QueueButton = QueueButton

-- Wirksame Skalierung eines Rahmens (das Spiel rechnet sie selbst; ohne Antwort das Produkt bis nach oben)
local function Eff(frame)
    local v = frame and frame.GetEffectiveScale and Core.Num(frame:GetEffectiveScale())
    if v and v > 0 then return v end
    local s, f, n = 1, frame, 0
    while f and n < 20 do
        local own = f.GetScale and Core.Num(f:GetScale()) or 1
        s = s * ((own and own > 0) and own or 1)
        f = f.GetParent and f:GetParent() or nil
        n = n + 1
    end
    return s
end
Ring.Eff = Eff

---------------------------------------------------------------------------
-- Winkel: aus dem Mauszeiger, gerundet, gespeichert
---------------------------------------------------------------------------

-- Winkel (0 bis 359, Grad gegen den Uhrzeigersinn von Osten) des Punkts x, y (Bildschirm-Bildpunkte wie
-- GetCursorPosition) um die Mitte der Minikarte. → Zahl oder nil
function Ring.AngleAt(map, x, y)
    if not (map and map.GetCenter) then return nil end
    local mx, my = map:GetCenter()
    mx, my, x, y = Core.Num(mx), Core.Num(my), Core.Num(x), Core.Num(y)
    if not (mx and my and x and y) then return nil end
    local s = Eff(map)
    local dx, dy = x - mx * s, y - my * s
    if dx == 0 and dy == 0 then return nil end
    local deg = math.deg(math.atan2(dy, dx))
    return math.floor(deg + 0.5) % 360
end

function Ring.Angle(symbol) return Compact.Angle(symbol, Ring.DEFAULTS[symbol]) end

-- Alle Winkel auf den Platz ab Werk (Knopf „Zurücksetzen“ in „Feinheiten“)
function Ring.Reset()
    for _, symbol in ipairs(Ring.ORDER) do
        ns.SetSetting(Compact.ANGLE_KEYS[symbol], Ring.DEFAULTS[symbol])
    end
end

---------------------------------------------------------------------------
-- Blizzards Auge der Warteschlange
---------------------------------------------------------------------------

local queueOn = false
local queueSaved            -- { points, scale, level, scaled } – Blizzards Lage und Größe vor dem Umbau; scaled: ezMap
                            -- hat die Größe gesetzt (Blizzards Größe im Bearbeitungsmodus 100 % oder unbekannt)
local queueProblem          -- warum gerade nicht auf dem Ring (Statuszeile)

-- Steht das Auge auf Blizzards Platz? (im Bearbeitungsmodus nicht verschoben; ohne Abfrage: ja, Fehler: nein)
function Ring.QueueDefault(button)
    if type(button.IsInDefaultPosition) ~= "function" then return true end
    local ok, v = pcall(button.IsInDefaultPosition, button)
    return ok and Core.Flag(v, false) == true
end

-- Blizzards Größe des Auges im Bearbeitungsmodus in Prozent (nil: unbekannt)
function Ring.QueueSetting(button)
    local enum = rawget(_G, "Enum")
    local key = enum and enum.EditModeGroupFinderSetting and enum.EditModeGroupFinderSetting.Size
    if key == nil or type(button.GetSettingValue) ~= "function" then return nil end
    local ok, v = pcall(button.GetSettingValue, button, key)
    return ok and Core.Num(v) or nil
end

function Ring.QueueWanted()
    return ns.Enabled("minimapQueueRing") and not Compact.Elsewhere()
end

function Ring.QueueOn() return queueOn end
function Ring.QueueProblem() return queueProblem end

-- Blizzards C-Methode ohne die Hülle des Bearbeitungsmodus (siehe Dateikopf); ohne Hülle die Methode selbst
local function Base(button, name)
    local fn = button[name .. "Base"]
    if type(fn) == "function" then return fn end
    return button[name]
end
local function ClearPoints(button) Base(button, "ClearAllPoints")(button) end
local function SetPt(button, ...) Base(button, "SetPoint")(button, ...) end
local function SetSc(button, scale) Base(button, "SetScale")(button, scale) end

local function ScaleOf(button) return button.GetScale and Core.Num(button:GetScale()) or 1 end

local function Points(frame)
    local list = {}
    if type(frame.GetNumPoints) ~= "function" then return list end
    for i = 1, frame:GetNumPoints() do list[i] = { frame:GetPoint(i) } end
    return list
end

-- Punkte setzen, die bei Skalierung „from“ galten, jetzt bei Skalierung „to“: gleicher Platz auf dem Bildschirm
local function SetPoints(button, list, from, to)
    local f = (from and to and to > 0) and from / to or 1
    ClearPoints(button)
    for _, pt in ipairs(list) do
        local x, y = Core.Num(pt[4]), Core.Num(pt[5])
        SetPt(button, pt[1], pt[2], pt[3], x and x * f or pt[4], y and y * f or pt[5])
    end
end

local function RememberQueue(button)
    if queueSaved then return end
    local scale = ScaleOf(button)
    queueSaved = { points = Points(button), pointsScale = scale, scale = scale,
        level = button.GetFrameLevel and Core.Num(button:GetFrameLevel()) or nil }
end

-- Skalierung, mit der das Auge auf dem Bildschirm genau so groß ist wie Blizzards Lupe (bzw. der Kalender) – mit
-- dem Rand des Rings, der an jedem Knopf dieselbe Verhältniszahl hat (Compact.RING_RATIO), sind dann auch die Ränder
-- gleich groß. Blizzards Leuchtring (Highlight, 96 groß) zeigt Blizzard nur bei einer neuen Bewerbung und wächst
-- mit der Skalierung des Knopfs mit.
function Ring.QueueScale(p, button)
    local base = button.GetWidth and Core.Num(button:GetWidth()) or nil
    if not base or base <= 0 then base = Compact.QUEUE_BASE end
    local target
    for _, ref in ipairs({ p and p.trackingButton or false, p and p.calendar or false }) do
        local w = ref and ref.GetWidth and Core.Num(ref:GetWidth()) or nil
        if w and w > 0 then
            target = w * Eff(ref)
            break
        end
    end
    target = target or Compact.QUEUE_SIZE * Eff(p and p.cluster)
    local parent = button.GetParent and button:GetParent() or nil
    local scale = target / (base * Eff(parent))
    if scale <= 0 then return 1 end
    return scale
end

-- Auf den Ring: Mitte des Knopfs im Abstand des Rings (Compact.RingOffset rechnet in den Maßen der Teile der Minikarte;
-- das Auge hängt an UIParent und hat eine eigene Skalierung)
local function PlaceQueue(p, button, angle)
    local x, y = Compact.RingOffset(p, angle, Compact.Square())
    if not x then return false end
    local f = Eff(p.cluster) / Eff(button)
    ClearPoints(button)
    SetPt(button, "CENTER", p.map, "CENTER", x * f, y * f)
    if button.SetFrameLevel and p.map.GetFrameLevel then button:SetFrameLevel(p.map:GetFrameLevel() + 10) end
    return true
end

-- Blizzards Lage und Größe zurück (Rand weg, Ziehen aus)
local function QueueBack(button)
    if not button then queueOn = false return end
    Compact.Unring(button)
    if queueSaved then
        if queueSaved.scale and button.SetScale then SetSc(button, queueSaved.scale) end
        if #queueSaved.points > 0 then
            SetPoints(button, queueSaved.points, queueSaved.pointsScale, ScaleOf(button))
        end
        if queueSaved.level and button.SetFrameLevel then button:SetFrameLevel(queueSaved.level) end
    end
    queueSaved = nil
    queueOn = false
    Ring.SetDrag("queue", false)
end
Ring.QueueBack = QueueBack

-- Umbau sofort (nur außerhalb des Kampfes; Ring.ApplyQueue sorgt dafür). → true, wenn das Auge auf dem Ring steht
function Ring.ApplyQueueNow()
    local button = QueueButton()
    if not button then
        queueProblem = ns.Enabled("minimapQueueRing") and L.STATUS_QUEUE_MISSING or nil
        return false
    end
    if not Ring.QueueWanted() or EditModeActive() then
        queueProblem = nil
        if queueOn then QueueBack(button) end
        return false
    end
    if not Ring.QueueDefault(button) then
        -- im Bearbeitungsmodus verschoben: die Lage gehört dem Spieler (Blizzard hat sie eben gesetzt, nicht ezMap)
        if queueOn then
            -- Größe und Ebene zurück, die Punkte nicht (die hat Blizzard eben gesetzt)
            Compact.Unring(button)
            if queueSaved and queueSaved.scaled and queueSaved.scale and button.SetScale then
                -- Blizzard hat die Punkte eben mit ezMaps Skalierung gerechnet: auf Blizzards Skalierung umrechnen
                local pts, old = Points(button), ScaleOf(button)
                SetSc(button, queueSaved.scale)
                if #pts > 0 then SetPoints(button, pts, old, ScaleOf(button)) end
            end
            if queueSaved and queueSaved.level and button.SetFrameLevel then button:SetFrameLevel(queueSaved.level) end
            queueSaved, queueOn = nil, false
            Ring.SetDrag("queue", false)
        end
        queueProblem = L.STATUS_QUEUE_MOVED
        return false
    end
    local p = Compact.Parts()
    if not (p and p.map and p.cluster) then
        queueProblem = L.STATUS_COMPACT_MISSING:format("MinimapCluster")
        return false
    end
    RememberQueue(button)
    local size = Ring.QueueSetting(button)
    if (size == nil or size == 100) and button.SetScale then
        SetSc(button, Ring.QueueScale(p, button))
        queueSaved.scaled = true
    elseif queueSaved.scaled then
        -- im Bearbeitungsmodus eine eigene Größe gewählt: Blizzard hat sie eben gesetzt, ezMap rührt sie nicht mehr an
        queueSaved.scaled = nil
    end
    if not PlaceQueue(p, button, Ring.Angle("queue")) then
        queueProblem = L.STATUS_COMPACT_MISSING:format("Minimap")
        return false
    end
    Compact.Ring(button, {}, nil, true)
    queueOn = true
    queueProblem = nil
    Ring.SetDrag("queue", true)
    return true
end

function Ring.ApplyQueue()
    Ring.Hook()
    return ns.AfterCombat(Ring.ApplyQueueNow, "minimapQueueRing") == true
end

-- Blizzard hat Lage (UpdateDefaultAnchor, ApplySystemAnchor) bzw. Größe (UpdateSystemSettingSize) eben selbst gesetzt:
-- das ist ab jetzt Blizzards Lage bzw. Größe (nur das, was Blizzard gesetzt hat); danach wieder auf den Ring
local function OnBlizzardQueue(what)
    if not queueOn then return end
    local button = QueueButton()
    if button and queueSaved then
        if what == "anchor" then
            -- Blizzard rechnet den Versatz mit der Skalierung, die der Knopf gerade hat (auch ezMaps)
            queueSaved.points, queueSaved.pointsScale = Points(button), ScaleOf(button)
        end
        if what == "size" then
            queueSaved.scale = ScaleOf(button) or queueSaved.scale
            queueSaved.scaled = nil
        end
    end
    ns.AfterCombat(Ring.ApplyQueueNow, "minimapQueueRing")
end
Ring.OnBlizzardQueue = OnBlizzardQueue

---------------------------------------------------------------------------
-- Ziehen am Ring
---------------------------------------------------------------------------

-- Symbol → Knopf, der die Maus bekommt, und Rahmen, der auf dem Ring steht
local function Handles(symbol)
    if symbol == "queue" then
        local b = QueueButton()
        return b, b
    end
    local p = Compact.Parts()
    if not p then return nil end
    if symbol == "tracking" then return p.trackingButton, p.tracking end
    if symbol == "calendar" then return p.calendar, p.calendar end
    return nil
end
Ring.Handles = Handles

local function OnRingNow(symbol)
    if symbol == "queue" then return queueOn end
    return Compact.Active()
end

local dragOn = {}           -- [Symbol] = true: ezMap hat für diesen Knopf Ziehen angemeldet
local hookedDrag = {}       -- [Knopf] = true
local drag                  -- { symbol, angle } während des Ziehens
local driver

local function Follow()
    if not drag then return end
    if Core.InCombat() then return Ring.StopDrag() end
    -- Maustaste schon los, ohne dass OnDragStop kam (etwa: das Auge verschwand beim Ziehen): Ziehen beenden
    local down = rawget(_G, "IsMouseButtonDown")
    if type(down) == "function" then
        local ok, isDown = pcall(down, "LeftButton")
        if ok and Core.Flag(isDown, true) == false then return Ring.StopDrag() end
    end
    local p = Compact.Parts()
    local get = rawget(_G, "GetCursorPosition")
    if not (p and p.map and type(get) == "function") then return end
    local angle = Ring.AngleAt(p.map, get())
    if not angle then return end
    drag.angle = angle
    local _, frame = Handles(drag.symbol)
    if not frame then return end
    if drag.symbol == "queue" then PlaceQueue(p, frame, angle) else Compact.OnRing(p, frame, angle) end
end
Ring.Follow = Follow

function Ring.StartDrag(symbol)
    if drag or Core.InCombat() or EditModeActive() or not OnRingNow(symbol) then return false end
    drag = { symbol = symbol }
    if not driver then
        driver = CreateFrame("Frame")
        driver:Hide()
        driver:SetScript("OnUpdate", function() ns.Try("MinimapRing", Follow) end)
    end
    driver:Show()
    return true
end

-- Ziehen zu Ende: Winkel speichern (auch, wenn der Kampf es beendet hat)
function Ring.StopDrag()
    if driver then driver:Hide() end
    local d = drag
    drag = nil
    if d and d.angle then ns.SetSetting(Compact.ANGLE_KEYS[d.symbol], d.angle) end
    return d ~= nil
end
function Ring.Dragging() return drag ~= nil end

-- Ziehen für ein Symbol an- bzw. abmelden (nur solange ezMap es auf den Ring gesetzt hat)
function Ring.SetDrag(symbol, on)
    local handle = Handles(symbol)
    if not (handle and type(handle.RegisterForDrag) == "function") then return false end
    if on then
        if not hookedDrag[handle] and handle.HookScript then
            handle:HookScript("OnDragStart", function() ns.Try("MinimapRing", Ring.StartDrag, symbol) end)
            handle:HookScript("OnDragStop", function() ns.Try("MinimapRing", Ring.StopDrag) end)
            -- verschwindet der Knopf beim Ziehen (Warteschlange zu Ende), endet das Ziehen
            handle:HookScript("OnHide", function()
                if drag and drag.symbol == symbol then ns.Try("MinimapRing", Ring.StopDrag) end
            end)
            hookedDrag[handle] = true
        end
        if not dragOn[symbol] then handle:RegisterForDrag("LeftButton") end
        dragOn[symbol] = true
    elseif dragOn[symbol] then
        if drag and drag.symbol == symbol then Ring.StopDrag() end
        handle:RegisterForDrag()
        dragOn[symbol] = nil
    end
    return true
end
function Ring.DragOn(symbol) return dragOn[symbol] == true end

-- Lupe und Kalender: Ziehen, solange die kompakte Minikarte gebaut ist (nur außerhalb des Kampfes – RegisterForDrag
-- an Blizzards Knöpfen wie der Umbau selbst)
local function SyncCompactDrag()
    local on = Compact.Active() and not EditModeActive()
    Ring.SetDrag("tracking", on)
    Ring.SetDrag("calendar", on)
end
Ring.SyncCompactDrag = SyncCompactDrag

---------------------------------------------------------------------------
-- Anmelden
---------------------------------------------------------------------------

local hookedFns = {}
function Ring.Hook()
    local button = QueueButton()
    if not button then return end
    -- ApplySystemAnchor nur ohne UpdateDefaultAnchor: Blizzards ApplySystemAnchor des Auges ruft am Ende selbst
    -- UpdateDefaultAnchor (EditModeSystemTemplates.lua, EditModeGroupFinderSystemMixin); dessen Haken setzt das Auge
    -- gleich wieder auf den Ring, und ein Haken auf ApplySystemAnchor merkte sich danach ezMaps Ringpunkte als Blizzards
    local skipApply = type(button.UpdateDefaultAnchor) == "function"
    for key, what in pairs({ UpdateDefaultAnchor = "anchor", ApplySystemAnchor = "anchor", UpdateSystemSettingSize = "size" }) do
        if type(button[key]) == "function" and button[key] ~= hookedFns[key]
            and not (key == "ApplySystemAnchor" and skipApply) then
            hooksecurefunc(button, key, function() OnBlizzardQueue(what) end)
            hookedFns[key] = button[key]
        end
    end
end

-- nach jedem Umbau der kompakten Minikarte (Compact.ApplyNow) das Ziehen für Lupe und Kalender nachziehen
hooksecurefunc(Compact, "ApplyNow", function() ns.Try("MinimapRing", SyncCompactDrag) end)

local function ApplyAll()
    ns.Try("MinimapRing", Ring.ApplyQueue)
    if not Core.InCombat() then ns.Try("MinimapRing", SyncCompactDrag) end
end
Ring.ApplyAll = ApplyAll

ns.OnReady(ApplyAll)
ns.On("PLAYER_ENTERING_WORLD", function()
    if C_Timer and C_Timer.After then C_Timer.After(0, ApplyAll) else ApplyAll() end
end)
ns.On("EDIT_MODE_LAYOUTS_UPDATED", function()
    if not ns.Enabled("minimapQueueRing") then return end
    if C_Timer and C_Timer.After then C_Timer.After(0, ApplyAll) else ApplyAll() end
end)
ns.On("PLAYER_REGEN_DISABLED", function() if drag then Ring.StopDrag() end end)
ns.WhenAddOnLoaded("Blizzard_QueueStatusFrame", ApplyAll)
if Core.EditMode and Core.EditMode.OnChange then
    -- Bearbeitungsmodus offen: Auge an Blizzards Platz und in Blizzards Größe, kein Ziehen; zu: wieder auf den Ring
    Core.EditMode.OnChange(function(active)
        if active then
            if drag then Ring.StopDrag() end
            if queueOn then QueueBack(QueueButton()) end
            Ring.SetDrag("tracking", false)
            Ring.SetDrag("calendar", false)
        else
            ApplyAll()
        end
    end, "ezMap.MinimapRing")
end
ns.OnSettingChanged(function(key)
    if key == "minimapQueueRing" or key == "minimapAngleQueue" or key == "minimapSquare" then
        if not drag then Ring.ApplyQueue() end
    end
end)
Core.Listen("OTHER_ADDONS_CHANGED", function() ns.Try("MinimapRing", Ring.ApplyQueue) end, "ezMap.MinimapRing")

ns.AddStatusLine(function()
    if not ns.Enabled("minimapQueueRing") then return nil end
    local other = Compact.Elsewhere()
    if other then return L.STATUS_QUEUE_OTHER:format(other) end
    if queueOn then return L.STATUS_QUEUE_ON end
    return queueProblem or L.STATUS_QUEUE_WAITING
end)

-- Prüfschritt „ringsymbole“ (/ez debug pruefe ringsymbole): Winkel, Ziehen und das Auge, so wie ezMap sie sieht.
-- Liest nur, auch im Kampf. Ausgabe deutsch (Diagnose).
if Core.Debug and Core.Debug.AddCheck then
    Core.Debug.AddCheck("ringsymbole", {
        owner = "ezMap", combat = true,
        title = "Minikarte: Ring-Symbole (Winkel, Ziehen) und Blizzards Auge der Warteschlange",
        run = function(out)
            out("kompakte Minikarte gebaut", Compact.Active())
            for _, symbol in ipairs(Ring.ORDER) do
                out("Winkel " .. symbol, Ring.Angle(symbol))
                out("  Ziehen angemeldet", Ring.DragOn(symbol))
            end
            local button = QueueButton()
            out("Auge (QueueStatusButton)", button and "vorhanden" or "fehlt")
            if button then
                out("  auf dem Ring", queueOn)
                out("  an Blizzards Platz (IsInDefaultPosition)", Ring.QueueDefault(button))
                out("  Größe im Bearbeitungsmodus (%)", Ring.QueueSetting(button))
                out("  Skalierung", button.GetScale and button:GetScale() or nil)
                out("  wirksame Größe (Bildpunkte)", button.GetWidth and (Core.Num(button:GetWidth()) or 0) * Eff(button) or nil)
                local p = Compact.Parts()
                local lupe = p and p.trackingButton
                out("  wirksame Größe der Lupe (soll gleich sein)",
                    lupe and lupe.GetWidth and (Core.Num(lupe:GetWidth()) or 0) * Eff(lupe) or nil)
                out("  sichtbar", button.IsShown and Core.Flag(button:IsShown(), false) or false)
            end
            out("Grund, falls nicht", queueProblem)
        end,
    })
end
