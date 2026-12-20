local _, ns = ...

--[[
    Platz oben für die Leiste („Platz oben für die Leiste“, Entscheidung des Nutzers 13.11.2026, Leitlinie 4
    gestrichen): Blizzards Fenster am oberen Bildschirmrand – Minikarte, Buffs und Debuffs, Spieler- und
    Zielfenster in Blizzards klassischer Anordnung, Questverfolgung, Zonen-Anzeige oben in der Mitte … –
    rücken um die Höhe der Leiste (mal ihrer Skalierung) plus etwas Luft nach unten, nach Blizzards Forever-Quelle
    (Blizzard_EditMode/Shared):

      • Fenster des Bearbeitungsmodus verankert Blizzard in EditModeSystemMixin:ApplySystemAnchor nach
        systemInfo.anchorInfo (bzw. anchorInfo2). ezPanel hängt sich mit hooksecurefunc hinter
        ApplySystemAnchor und setzt danach nur den y-Versatz neu – mit frame:SetPointBase, Blizzards
        ursprünglichem SetPoint. Der überschriebene SetPoint des Bearbeitungsmodus (SetPointOverride)
        schreibt in Blizzards Tabellen (snappedToFrame, editModeSystemAnchorDirty) und bleibt unberührt.
      • Nur Fenster in Blizzards Standardlage (IsInDefaultPosition), oben an UIParent verankert (TOP,
        TOPLEFT, TOPRIGHT) und nicht in einem verwalteten Container (unten/rechts). Wer ein Fenster im
        Bearbeitungsmodus selbst verschoben hat, behält es dort. Steht ein Fenster nicht mehr dort, wo
        Blizzard (bzw. ezPanel) es hingestellt hat – etwa weil ein anderes Addon es bewegt –, bleibt es
        ebenfalls unberührt.
      • Fenster ohne Bearbeitungsmodus (EXTRA): ihr erster Anker wird beim ersten Mal gemerkt und um den
        Versatz (geteilt durch die eigene Skalierung des Fensters) verschoben; setzt Blizzard ihn neu
        (hooksecurefunc auf SetPoint), gilt der neue als Ausgang.
      • Das Setzen läuft über ns.Try: Wirft ein Aufruf (etwa weil ein anderes Addon die Methode ersetzt hat),
        steht der Fehler in ezPanels Fehlerliste, ezPanel merkt sich für das Fenster weiter den zuletzt
        gesetzten Versatz, die übrigen rücken trotzdem, und der SetPoint-Haken sieht danach wieder jeden neuen
        Anker von Blizzard (Fremdbefund #8a, 17.12.2026). Seine Anker kommen danach einzeln auf diesen Versatz
        zurück, damit keiner halb verschoben stehen bleibt (Review panel-R1-1, 17.12.2026).
      • Nie im Kampf: vorgemerkt über ns.AfterCombat (ezCores Reihe nach dem Kampf). Keine Werte in
        Blizzards Tabellen.
      • Aus (Schalter reserveTop), Leiste aus oder automatisch ausgeblendet: Blizzards Lage sofort zurück.
        Die Höhe folgt Schriftgröße und Skalierung der Leiste.
]]

local GAP = 2   -- Luft zwischen Leiste und Blizzards Fenstern
ns.TOP_GAP = GAP
-- Oben verankerte Fenster außerhalb des Bearbeitungsmodus (Forever: Blizzard_UIWidgetTopCenterFrame.xml, TOP 0/-15).
local EXTRA = { "UIWidgetTopCenterContainerFrame" }

local moved = setmetatable({}, { __mode = "k" })    -- Fenster → Versatz, den ezPanel gesetzt hat
local hooked = setmetatable({}, { __mode = "k" })
local plainBase = setmetatable({}, { __mode = "k" }) -- Fenster ohne Bearbeitungsmodus → { point, rel, relPoint, x, y }
local pending = false
local placing = false

-- Im Kampf nichts verschieben: nach dem Kampf nachholen (ezCores Reihe, ein Aufruf für viele Anlässe).
local function Later()
    pending = true
    ns.AfterCombat(function() ns.ApplyTopSpace() end, "topSpace")
end

local TOP = { TOP = true, TOPLEFT = true, TOPRIGHT = true }

local function IsUIParent(rel)
    return rel == nil or rel == UIParent or rel == "UIParent"
end

local function Resolve(rel)
    if type(rel) == "string" then return _G[rel] end
    return rel
end

-- Eigene Skalierung des Fensters; Anker rechnen in seinen Einheiten (wie Blizzards ApplySystemAnchor,
-- Blizzard_EditMode/Shared/EditModeSystemTemplates.lua). 0, nil oder gesperrt zählt wie 1.
local function OwnScale(frame)
    local scale = ezCore.Num(frame:GetScale())
    if not scale or scale <= 0 then return 1 end
    return scale
end

-- Anker setzen, ohne dass ein Fehler placing stehen lässt (Fremdbefund #8a, 17.12.2026): Bliebe es wahr, übersähe
-- der SetPoint-Haken jeden neuen Anker von Blizzard. Der Fehler steht mit Ort in ezPanels Fehlerliste. → ob es ging
local failures = 0   -- fehlgeschlagenes Setzen seit dem Laden (Prüfschritt „platzoben“)
local function Setting(where, fn, ...)
    placing = true
    local ok = ns.Try(where, fn, ...)
    placing = false
    if not ok then failures = failures + 1 end
    return ok
end

-- Versatz in Einheiten von UIParent (0 = kein Platz).
function ns.TopReserve()
    local S = ns.S
    if not (S and S.reserveTop) or not ns.bar or not ns.ReservedHeight then return 0 end
    local height = ns.ReservedHeight(UIParent)
    if height <= 0 then return 0 end
    return height + GAP
end

---------------------------------------------------------------------------
-- Fenster des Bearbeitungsmodus
---------------------------------------------------------------------------

-- Blizzards Anker eines Systems in Standardlage oben an UIParent, sonst nil (nur lesen).
local function DefaultTopAnchors(frame)
    local info = frame.systemInfo
    if type(info) ~= "table" or type(info.anchorInfo) ~= "table" then return nil end
    if type(frame.SetPointBase) ~= "function" or type(frame.IsInDefaultPosition) ~= "function" then return nil end
    local ok, default = pcall(frame.IsInDefaultPosition, frame)
    if not (ok and default) then return nil end
    if frame.isManagedFrame then return nil end   -- liegt in Blizzards Container (unten oder rechts)
    local list = {}
    for _, a in ipairs({ info.anchorInfo, info.anchorInfo2 }) do
        if type(a) == "table" then
            if not (IsUIParent(a.relativeTo) and TOP[a.relativePoint]) then return nil end
            list[#list + 1] = a
        end
    end
    return #list > 0 and list or nil
end

-- Leitlinie 6 (Gesamtreview 18.11.2026, T3-3): GetPoint-Rückgaben zuerst auf gesperrte Werte prüfen; ein gesperrter
-- Wert gilt als „nicht an Blizzards Platz“, das Fenster bleibt unangetastet. Near rechnet nur mit Core.Num.
local function Near(a, b)
    a, b = ezCore.Num(a), ezCore.Num(b)
    return a ~= nil and b ~= nil and math.abs(a - b) < 0.5
end
ns.TopSpaceNear = Near   -- für die Prüfungen

-- Steht das Fenster dort, wo Blizzard es (mit dem bisherigen Versatz von ezPanel) hingestellt hat?
local function InExpectedPlace(frame, anchors, scale, offset)
    for _, a in ipairs(anchors) do
        local found = false
        for i = 1, frame:GetNumPoints() do
            local point, rel, relPoint, x, y = frame:GetPoint(i)
            if not ezCore.Usable(point, rel, relPoint, x, y) then return false end
            if point == a.point then
                found = Resolve(rel) == Resolve(a.relativeTo or UIParent) and relPoint == a.relativePoint
                    and Near(x, a.offsetX / scale) and Near(y, (a.offsetY - offset) / scale)
                break
            end
        end
        if not found then return false end
    end
    return true
end

local function SetSystemAnchor(frame, a, scale, dy)
    frame:SetPointBase(a.point, a.relativeTo, a.relativePoint, a.offsetX / scale, (a.offsetY - dy) / scale)
end

local function SetSystemAnchors(frame, anchors, scale, dy)
    for _, a in ipairs(anchors) do SetSystemAnchor(frame, a, scale, dy) end
end

-- Nach einem Fehler beim Setzen (Review panel-R1-1, 17.12.2026): Ein Anker kann schon auf dem neuen Versatz stehen –
-- der erste von zweien, wenn der zweite wirft, oder einer, dessen ersetzte Methode erst Blizzards SetPoint ruft und
-- dann wirft. Jeder Anker kommt einzeln auf den alten Versatz zurück, jeder über Setting; so passt das Fenster wieder
-- zum gemerkten Versatz und rückt beim nächsten Mal. Scheitert auch das, bleibt es bis zu Blizzards nächstem
-- ApplySystemAnchor stehen (InExpectedPlace erkennt die Lage dann nicht mehr).
local function RestoreSystemAnchors(frame, anchors, scale, before)
    for _, a in ipairs(anchors) do
        Setting("TopSpace.PlaceSystem (zurück)", SetSystemAnchor, frame, a, scale, before)
    end
end

local function PlaceSystem(frame, dy)
    local anchors = DefaultTopAnchors(frame)
    if not anchors then
        moved[frame] = nil   -- vom Nutzer verschoben oder nicht oben: nicht anfassen
        return false
    end
    local before = moved[frame] or 0
    if dy == before then return false end
    local scale = OwnScale(frame)
    if not InExpectedPlace(frame, anchors, scale, before) then
        moved[frame] = nil   -- jemand anderes hat es bewegt
        return false
    end
    -- Fehler: der gemerkte Versatz bleibt der zuletzt gesetzte, die Anker kommen dorthin zurück
    if not Setting("TopSpace.PlaceSystem", SetSystemAnchors, frame, anchors, scale, dy) then
        RestoreSystemAnchors(frame, anchors, scale, before)
        return false
    end
    moved[frame] = dy > 0 and dy or nil
    return true
end

local function Systems()
    local manager = rawget(_G, "EditModeManagerFrame")
    local list = manager and manager.registeredSystemFrames
    return type(list) == "table" and list or {}
end

---------------------------------------------------------------------------
-- Fenster ohne Bearbeitungsmodus
---------------------------------------------------------------------------

local function SetPlainAnchor(frame, base, y)
    frame:SetPoint(base[1], base[2], base[3], base[4], y)
end

local function PlacePlain(frame, dy)
    local base = plainBase[frame]
    if not base then
        if dy <= 0 then return false end
        local point, rel, relPoint, x, y = frame:GetPoint(1)
        if not ezCore.Usable(point, rel, relPoint, x, y) then return false end   -- T3-3: gesperrt, nicht anfassen
        if not point or not IsUIParent(rel) or not TOP[relPoint or point] then return false end
        base = { point, rel, relPoint or point, x or 0, y or 0 }
        plainBase[frame] = base
    end
    local before = moved[frame] or 0
    if dy == before then return false end
    -- dy in Einheiten von UIParent, der Anker in denen des Fensters (Fremdbefund #8b, 17.12.2026)
    local scale = OwnScale(frame)
    if not Setting("TopSpace.PlacePlain", SetPlainAnchor, frame, base, base[5] - dy / scale) then
        -- Der gemerkte Versatz bleibt der zuletzt gesetzte; ruft eine ersetzte Methode erst Blizzards SetPoint und wirft
        -- dann, stünde der Anker schon neu (Review panel-R1-1): zurück auf den alten
        Setting("TopSpace.PlacePlain (zurück)", SetPlainAnchor, frame, base, base[5] - before / scale)
        return false
    end
    moved[frame] = dy > 0 and dy or nil
    return true
end

---------------------------------------------------------------------------
-- Haken und Auffrischen
---------------------------------------------------------------------------

local function HookAll()
    for _, frame in ipairs(Systems()) do
        if type(frame) == "table" and not hooked[frame] and type(frame.ApplySystemAnchor) == "function" then
            hooked[frame] = true
            -- Blizzard hat neu verankert (Login, Layout-Wechsel, „Standardlage“): wieder Blizzards Lage,
            -- ezPanels Versatz kommt danach dazu.
            hooksecurefunc(frame, "ApplySystemAnchor", function(self)
                moved[self] = nil
                if ns.InCombat() then return Later() end
                PlaceSystem(self, ns.TopReserve())
            end)
        end
    end
    for _, name in ipairs(EXTRA) do
        local frame = rawget(_G, name)
        if type(frame) == "table" and not hooked[frame] and type(frame.SetPoint) == "function" then
            hooked[frame] = true
            hooksecurefunc(frame, "SetPoint", function(self, point, rel, relPoint, x, y)
                if placing then return end
                if not ezCore.Usable(point, rel, relPoint, x, y) then   -- T3-3: gesperrter Anker, kein Ausgang
                    plainBase[self], moved[self] = nil, nil
                    return
                end
                -- Blizzard setzt einen neuen Anker: der gilt als Ausgang.
                if type(rel) == "number" then rel, relPoint, x, y = nil, point, rel, relPoint end
                plainBase[self] = IsUIParent(rel) and TOP[relPoint or point]
                    and { point, rel, relPoint or point, x or 0, y or 0 } or nil
                moved[self] = nil
                if plainBase[self] then
                    if ns.InCombat() then return Later() end
                    PlacePlain(self, ns.TopReserve())
                end
            end)
        end
    end
end

-- Platz oben neu berechnet (Schalter, Höhe, Skalierung, Leiste an, aus oder automatisch ausgeblendet): andere Module
-- hören zu (API.TOPSPACE, angemeldet in API.lua; ezMaps kompakte Minikarte rückt unter eine Leiste, die nichts reserviert)
local function Told()
    if ezCore.Fire and ns.API and ns.API.TOPSPACE then ezCore.Fire(ns.API.TOPSPACE) end
end

-- Alle Fenster an den aktuellen Versatz anpassen (oder zurückstellen). → Anzahl geänderter Fenster
local function Place()
    pending = false
    HookAll()
    local dy = ns.TopReserve()
    local count = 0
    for _, frame in ipairs(Systems()) do
        if type(frame) == "table" and PlaceSystem(frame, dy) then count = count + 1 end
    end
    for _, name in ipairs(EXTRA) do
        local frame = rawget(_G, name)
        if type(frame) == "table" and PlacePlain(frame, dy) then count = count + 1 end
    end
    return count
end

function ns.ApplyTopSpace()
    if ns.InCombat() then
        Later()
        return 0
    end
    local count = Place()
    Told()
    return count
end

-- Versatz, den ezPanel gerade an einem Fenster gesetzt hat (0 = keiner). Für die Tests.
function ns.TopSpaceOffset(frame)
    return moved[frame] or 0
end

-- Anzahl der Fenster, die ezPanel gerade nach unten gerückt hat, und ob noch ein Nachholen nach dem Kampf
-- aussteht. Für die Statuszeile (/ep status, Einstellungen → Erweitert → „Status“).
function ns.TopSpaceCount()
    local count = 0
    for _, frame in ipairs(Systems()) do
        if type(frame) == "table" and moved[frame] then count = count + 1 end
    end
    for _, name in ipairs(EXTRA) do
        local frame = rawget(_G, name)
        if type(frame) == "table" and moved[frame] then count = count + 1 end
    end
    return count, pending
end

-- Prüfschritt „platzoben“ (/ez debug pruefe platzoben, nur lesen, auch im Kampf): Versatz, gerückte Fenster und je
-- Fenster ohne Bearbeitungsmodus Skalierung, Blizzards Anker und die Lage jetzt – mit der erwarteten Lage (Blizzards
-- Anker minus Versatz geteilt durch die Skalierung, Fremdbefund #8b) und den Fehlschlägen beim Setzen (#8a).
local function Point(y) return ezCore.Num(y) and ("%.1f"):format(y) or y end
if ezCore.Debug and ezCore.Debug.AddCheck then
    ezCore.Debug.AddCheck("platzoben", {
        owner = "ezPanel", combat = true,
        title = "Platz oben für die Leiste: Versatz, gerückte Fenster, Fenster oben in der Mitte",
        run = function(out)
            out("Platz oben für die Leiste", ns.S and ns.S.reserveTop == true)
            out("Versatz (Punkte von UIParent)", Point(ns.TopReserve()))
            local count, waiting = ns.TopSpaceCount()
            out("Fenster gerückt", count)
            out("Wartet auf das Ende des Kampfes", waiting)
            for _, name in ipairs(EXTRA) do
                local frame = rawget(_G, name)
                if type(frame) ~= "table" then
                    out(name, "nicht geladen")
                else
                    local base, dy = plainBase[frame], moved[frame] or 0
                    local _, _, _, _, y = frame:GetPoint(1)
                    out(name .. " sichtbar", frame:IsShown())
                    out(name .. " Skalierung", frame:GetScale())
                    out(name .. " Blizzards Anker y", base and Point(base[5]) or "noch nicht gemerkt")
                    out(name .. " Versatz von ezPanel", Point(dy))
                    out(name .. " jetzt y", Point(y), base and Point(base[5] - dy / OwnScale(frame)) or nil)
                end
            end
            out("Setzen fehlgeschlagen seit dem Laden (Einträge in /ez fehler)", failures, 0)
        end,
    })
end

ns.OnReady(function() ns.ApplyTopSpace() end)
ns.On("PLAYER_ENTERING_WORLD", function() if ns.ready then ns.ApplyTopSpace() end end)
-- Nach dem Kampf: ns.AfterCombat (Later) statt eines eigenen Zuhörers auf PLAYER_REGEN_ENABLED.
-- Später geladene Blizzard-Teile melden weitere Systeme an.
ns.On("ADDON_LOADED", function() if ns.ready then HookAll() end end)
-- Nach dem Bearbeitungsmodus: neu verankerte Fenster wieder einrücken.
ezCore.EditMode.OnChange(function(active)
    if not active and ns.ready then ns.ApplyTopSpace() end
end, "ezPanel")
