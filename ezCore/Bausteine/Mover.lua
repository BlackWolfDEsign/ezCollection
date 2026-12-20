local _, ns = ...
local Core = ezCore

--[[
    Teile verschieben (ezCore.Mover): die eine Anbindung an Blizzards Bearbeitungsmodus für alle Module.
    Ein Modul meldet seine Teile nur an und baut selbst nichts für den Bearbeitungsmodus:

      local part = ezCore.Mover.Register(frame, {
          key = "ezCombat.center",               -- Speicherplatz in ezCoreDB.positions (eindeutig, Pflicht)
          label = L.CENTER,                       -- Name an der Auswahl (Standard: key)
          owner = "ezCombat",                     -- Modul: Knopf „Verschieben“, Zurücksetzen, Fehlerliste
          anchor = { "BOTTOM", "TargetFrame", "TOP", 0, 4 },   -- Standardplatz; an Blizzards Fenster wandert
                                                  -- das Teil mit, solange es nicht verschoben wurde
          onMove = function(frame, pos) end,      -- nach Verschieben und Zurücksetzen (pos nil = Standardplatz)
          protected = true,                       -- geschützter Rahmen: nur außerhalb des Kampfes
                                                  -- (sonst Core.FrameRestricted: IsProtected oder
                                                  -- IsAnchoringRestricted; false hebt das nicht auf)
          minWidth = 32, minHeight = 32,          -- Mindestgröße der Auswahl (kleine oder leere Teile)
          import = { point, relPoint, x, y },     -- alte Position aus dem Modul, einmal übernommen
      })
      part:Apply()  part:Reset()  part:Position()  part:SetEnabled(bool)  part:SetLabel(text)

    - Beim Öffnen von Blizzards Bearbeitungsmodus bekommt jedes Teil eine Auswahl wie Blizzards Systeme
      (Rahmen editmode-actionbar-highlight bzw. -selected, Name, Einrasten am Raster, wenn Blizzards
      „Einrasten“ und das Raster an sind). Auch versteckte Teile zeigen ihre Auswahl; sie folgt der Größe.
      Linksziehen verschiebt, Rechtsklick öffnet ein Menü mit „Position zurücksetzen“.
    - Wie Blizzards Systeme (P3-ezCore-54; Blizzard_EditMode/Shared/EditModeSystemTemplates.lua, ProcessMovementKey;
      EditModeUtil.lua, EditModeMagnetismManager): Pfeiltasten verschieben das angeklickte Teil um 1, mit Umschalt um 10
      (erst nach einem Klick darauf – die Vorwahl beim Öffnen der Leiste „Fertig“ lässt sie bei der Spielfigur; nur
      außerhalb des Kampfes; im Bearbeitungsmodus nicht, solange Blizzards Einstellungsfenster eines Systems offen
      ist – dann gehören die Tasten Blizzard). Alle anderen Tasten gehen weiter (SetPropagateKeyboardInput). Ist
      Blizzards „Einrasten“ an, rastet ein Teil beim Loslassen an Rand und Mitte des Bildschirms ein (8 Punkte wie
      Blizzard), bei sichtbarem Raster auch an den Rasterlinien – an anderen Teilen nicht. „Position zurücksetzen“ für
      das gewählte Teil steht als Knopf auf der Leiste „Fertig“ und am Hinweis im Bearbeitungsmodus (wie Blizzards
      HUD_EDIT_MODE_RESET_POSITION); der Rechtsklick bleibt zusätzlich.
    - Mover.Unlock(owner, page) zeigt dieselbe Auswahl ohne Blizzards Bearbeitungsmodus, mit einer Leiste
      „Fertig“ und „Zurücksetzen“ (Rückfall des Knopfs „Verschieben“ der Modulseiten, page:MoverButton()); Blizzards
      Einstellungen schließen dabei und öffnen mit „Fertig“ wieder. Die Leiste nennt den Weg „Esc » Bearbeitungsmodus“.
    - Ein Modus (EC-11, EC-12, Frage 32): „Verschieben“ öffnet immer den eigenen Modus wie oben (Mover.Open).
      Blizzards Bearbeitungsmodus öffnet nur Blizzards eigenes Menü (Esc » Bearbeitungsmodus), nie Addon-Code: aus
      Addon-Code geöffnet lief sein ganzer Ablauf verunreinigt (Spielbefund vom 22.11.2026: Gruppenrahmen mit
      Vorschauwert „IncomingSummonPending“ und gesperrtem outOfRange, „execution tainted by ezCore“). Den Testschalter
      „comfort.editModeOpen“ hat der Nutzer am 22.11.2026 gestrichen („ja entfernen aber noch verschieben danach möglich?“).
    - Im Bearbeitungsmodus (EC-10, Entscheidung „Sofort merken + Hinweis“): Unter Blizzards Fenster steht der Hinweis,
      dass ez-Teile sofort gemerkt werden, mit dem Knopf „ez-Teile verwerfen“. Beim Betreten sichert ezCore die Lage
      aller Teile (Mover.Snapshot); der eigene Knopf und Blizzards „Alle Änderungen verwerfen“ (HookScript am
      RevertAllChangesButton; Blizzard gibt ihn nur frei, wenn es selbst Änderungen hat) setzen sie auf diesen Stand
      zurück (Mover.Revert). Der Hinweis nennt darum den eigenen Knopf. In Blizzards Zustand wird nichts geschrieben.
      Ebenso der Knopf in Blizzards Rückfrage zu ungespeicherten Änderungen, der ohne Speichern weitergeht
      (EditModeUnsavedChangesDialog.ProceedButton, der mittlere Knopf: HUD_EDIT_MODE_EXIT „Exit“ bzw. beim Layout-Wechsel
      HUD_EDIT_MODE_SWITCH „Switch“ laut GlobalStrings 71427 – Blizzard verwirft dabei seine eigenen Änderungen;
      HookScript, 15.12.2026). „Speichern und …“ und „Abbrechen“ lassen die Teile.
    - Position relativ zu UIParent in ezCoreDB.positions[key] = { point, relPoint, x, y } (ersetzt
      SavePosition/ApplyPosition in den Modulen); ohne gespeicherte Position bleibt der Standardanker.
    - Je Layout des Bearbeitungsmodus (P3-ezCore-58, Entscheidung „Je Layout“): Verschieben und Zurücksetzen gelten
      für das aktive Layout (ezCoreDB.positionsByLayout, Core.StorePosition/StoredPosition in Widgets.lua; Schlüssel
      von ezCore.EditMode.LayoutKey: Vorlage, Konto- oder Charakter-Layout). Wechselt Blizzard das Layout (Layout-Menü,
      Spezialisierung), setzt Mover jedes Teil neu und meldet MOVER_MOVED, wo sich die Lage ändert. Die gemeinsame
      Lage ezCoreDB.positions gilt in jedem Layout ohne eigenen Eintrag (bisherige Lagen bleiben so erhalten). Ein
      neues oder kopiertes Layout übernimmt die Lagen seiner Kopiervorlage (auch beim Speichern in einer Vorlage, das
      Blizzard nur als neues Layout zulässt), ein umbenanntes behält seine. Ist die Kopiervorlage eine Vorlage, steht
      sie danach wie Blizzards Vorlage wieder wie beim Betreten des Bearbeitungsmodus.
    - Blizzards Systeme, ihre Liste und ihre Auswahl bleiben unberührt: kein SelectSystem, keine Anmeldung,
      kein Wert in EditModeManagerFrame. Gelesen werden nur IsSnapEnabled und der Rasterabstand.
    - Geschützte Teile: im Kampf weder ziehen noch setzen; Positionen werden nach dem Kampf nachgeholt.
      Beim Kampfbeginn schließt die eigene Auswahl (Unlock).

    Mover.Register(frame, opts) → part         Mover.Get(key) → part
    Mover.Parts(owner) → { part … }            Mover.Reset(key) → true | Mover.ResetAll(owner) → Anzahl
    Mover.Unlock(owner, page)  Mover.Lock([reopen])  Mover.IsUnlocked()  Mover.IsShowing()
    Mover.Select(key[, byClick])               (Auswahl hervorheben; byClick = true wie ein Klick: Pfeiltasten an)
    Mover.Open(owner, page) → "unlock"   (Knopf „Verschieben“: immer der eigene Modus)
    Mover.Snapshot() → Anzahl gesicherter Teile       Mover.Revert() → Anzahl zurückgesetzter Teile
    Mover.LayoutCount() → Teile mit eigener Lage im aktiven Layout
    Einstellungsseiten: page:MoverButton() unter „Allgemein“, page:MoverResetButton() unter „Erweitert“
    Nachrichten: MOVER_MOVED (key, pos | nil)
                 MOVER_SHOWING (active, owner | nil) – Auswahl erscheint oder verschwindet, im Bearbeitungsmodus
                 wie bei „Verschieben“ (owner = Modul von Mover.Unlock); z. B. für Beispiel-Symbole
]]

Core.Mover = Core.Mover or {}
local Mover = Core.Mover
local L = Core.L

local parts, order = {}, {}
local unlocked, unlockOwner, unlockPage = false, nil, nil
local selected
local clicked               -- das Teil, das der Spieler angeklickt hat (nur dann hört es auf die Pfeiltasten)
local pending = {}          -- geschützte Teile, deren Position nach dem Kampf gesetzt wird
local bar
local UpdateKeyboard, UpdateResetButtons   -- unten (Pfeiltasten, Knopf „Position zurücksetzen“)
local inCombatKeys = false                 -- zwischen PLAYER_REGEN_DISABLED und _ENABLED: keine Tastatur

local SNAP = 8              -- Einrasten am Raster und am Bildschirm: Abstand in Bildpunkten (Blizzard: magnetismRange 8)
local MIN_SIZE = 32
local KIT_HIGHLIGHT, KIT_SELECTED = "editmode-actionbar-highlight", "editmode-actionbar-selected"

-- Blizzards Layout der Auswahl (Blizzard_EditMode/Shared/EditModeSystemTemplates.lua, dort lokal).
local SELECTION_LAYOUT = {
    ["TopRightCorner"] = { atlas = "%s-NineSlice-Corner", mirrorLayout = true, x = 8, y = 8 },
    ["TopLeftCorner"] = { atlas = "%s-NineSlice-Corner", mirrorLayout = true, x = -8, y = 8 },
    ["BottomLeftCorner"] = { atlas = "%s-NineSlice-Corner", mirrorLayout = true, x = -8, y = -8 },
    ["BottomRightCorner"] = { atlas = "%s-NineSlice-Corner", mirrorLayout = true, x = 8, y = -8 },
    ["TopEdge"] = { atlas = "_%s-NineSlice-EdgeTop" },
    ["BottomEdge"] = { atlas = "_%s-NineSlice-EdgeBottom" },
    ["LeftEdge"] = { atlas = "!%s-NineSlice-EdgeLeft" },
    ["RightEdge"] = { atlas = "!%s-NineSlice-EdgeRight" },
    ["Center"] = { atlas = "%s-NineSlice-Center", x = -8, y = 8, x1 = 8, y1 = -8 },
}

local Positions = Core.Positions   -- eine Stelle für ezCoreDB.positions (Widgets.lua)

local function Resolve(rel)
    if type(rel) == "string" then return rawget(_G, rel) end
    return rel
end

local function Owner(part) return part.owner or Core.name end

local function Try(part, where, fn, ...)
    local ok, err = Core.PCallStack(fn, ...)
    if not ok then Core.Error(Owner(part), err, "Mover " .. where, nil, Core.TakeErrorStack()) end
    return ok
end

-- protected = true sperrt im Kampf immer; sonst entscheidet Core.FrameRestricted (IsProtected oder
-- IsAnchoringRestricted). protected = false kann die Sperre nicht aufheben – der Client verweigert das Bewegen ohnehin.
local function IsProtectedPart(part)
    return part.protected == true or Core.FrameRestricted(part.frame)
end

local function Blocked(part)
    return Core.InCombat() and IsProtectedPart(part)
end

function Mover.IsUnlocked() return unlocked end

function Mover.IsShowing()
    return unlocked or Core.EditMode.IsActive()
end

---------------------------------------------------------------------------
-- Position
---------------------------------------------------------------------------

-- Standardlage setzen. Wirft der eigene Anker (etwa ein Rahmen, der selbst an diesem Teil hängt), geht der Fehler
-- an den Aufrufer – Mover.Register und Mover.Reset melden ihn so dem Modul (ezBars reagiert darauf mit freier Lage);
-- Mover.ResetAll schirmt jedes Teil ab (unten).
local function ApplyDefault(part)
    local a = part.anchor
    local frame = part.frame
    frame:ClearAllPoints()
    frame:SetPoint(a[1] or "CENTER", Resolve(a[2]) or UIParent, a[3] or a[1] or "CENTER", a[4] or 0, a[5] or 0)
end

local UpdateSelection

local function Apply(part)
    if Blocked(part) then
        -- nach dem Kampf nachholen: eine Warteschlange für alles (Core.AfterCombat), je Teil ein Auftrag
        pending[part.key] = true
        local key = part.key
        Core.AfterCombat(function()
            if pending[key] and parts[key] then Apply(parts[key]) end
        end, "ezCore.mover:" .. tostring(key), Core.name)
        return false
    end
    pending[part.key] = nil
    local pos = Core.StoredPosition(part.key)   -- die Lage im aktiven Layout, sonst die gemeinsame (P3-ezCore-58)
    if type(pos) == "table" and pos.point then
        Core.ApplyPosition(part.frame, pos)
    else
        ApplyDefault(part)
    end
    if part.selection and part.selection:IsShown() then UpdateSelection(part) end
    return true
end

local function Notify(part, pos)
    if part.onMove then Try(part, "onMove", part.onMove, part.frame, pos) end
    Core.Fire("MOVER_MOVED", part.key, pos)
end

local function Save(part, pos)
    Core.StorePosition(part.key, pos)   -- im aktiven Layout (P3-ezCore-58)
    Apply(part)
    Notify(part, pos)
end

function Mover.Reset(key)
    local part = parts[key]
    if not part then return false end
    Core.StorePosition(key, nil)   -- Standardplatz im aktiven Layout (P3-ezCore-58)
    Apply(part)
    Notify(part, nil)
    return true
end

function Mover.ResetAll(owner)
    local n = 0
    for _, key in ipairs(order) do
        local part = parts[key]
        if not owner or Owner(part) == owner then
            -- Abgeschirmt (Hinweis aus ezBars, Welle 3): Wirft ein Teil beim Zurücksetzen (sein eigener Anker), steht
            -- der Fehler in der Fehlerliste seines Besitzers, das Teil in der Bildschirmmitte, und „Position
            -- zurücksetzen“ läuft für die übrigen Teile weiter.
            local ok, done = Core.PCallStack(Mover.Reset, key)
            if not ok then
                Core.Error(Owner(part), done, "Mover.ResetAll " .. tostring(key), nil, Core.TakeErrorStack())
                local frame = part.frame
                if frame and not Blocked(part) then
                    pcall(frame.ClearAllPoints, frame)
                    pcall(frame.SetPoint, frame, "CENTER", UIParent, "CENTER", 0, 0)
                end
            elseif done then n = n + 1 end
        end
    end
    return n
end

---------------------------------------------------------------------------
-- Einrasten am Raster (nur lesen: Blizzards Schalter und Rasterabstand)
---------------------------------------------------------------------------

local function GridSpacing()
    if not Core.EditMode.IsActive() then return nil end
    local manager = rawget(_G, "EditModeManagerFrame")
    if type(manager) ~= "table" or type(manager.IsSnapEnabled) ~= "function" then return nil end
    local ok, snap = pcall(manager.IsSnapEnabled, manager)
    local grid = manager.Grid
    if not (ok and snap and type(grid) == "table" and grid.IsShown and grid:IsShown()) then return nil end
    local spacing = Core.Num(grid.gridSpacing)
    return spacing and spacing > 0 and spacing or nil
end

-- Blizzards Schalter „Einrasten“ (nur lesen; nur im Bearbeitungsmodus)
local function SnapEnabled()
    if not Core.EditMode.IsActive() then return false end
    local manager = rawget(_G, "EditModeManagerFrame")
    if type(manager) ~= "table" or type(manager.IsSnapEnabled) ~= "function" then return false end
    local ok, snap = pcall(manager.IsSnapEnabled, manager)
    return ok and snap == true
end

-- Verschiebung, die eine Kante an den gleichen Rand oder die Mitte an die Mitte des Bildschirms legt (0, wenn keine
-- nah genug ist; P3-ezCore-54, wie EditModeMagnetismManager ohne Raster). lo/hi: Kanten des Teils, min/max: des Schirms.
function Mover.EdgeOffset(lo, hi, min, max)
    local best
    for _, pair in ipairs({ { lo, min }, { hi, max }, { (lo + hi) / 2, (min + max) / 2 } }) do
        local d = pair[2] - pair[1]
        if math.abs(d) <= SNAP and (not best or math.abs(d) < math.abs(best)) then best = d end
    end
    return best or 0
end

-- die nähere von zwei Verschiebungen (0 = keine)
local function Nearer(a, b)
    if a == 0 then return b end
    if b == 0 then return a end
    return math.abs(a) <= math.abs(b) and a or b
end

-- Verschiebung, die die nächste Kante oder Mitte auf eine Rasterlinie legt (0, wenn keine nah genug ist).
function Mover.SnapOffset(lo, hi, center, spacing)
    local best
    for _, v in ipairs({ lo, (lo + hi) / 2, hi }) do
        local line = center + math.floor((v - center) / spacing + 0.5) * spacing
        local d = line - v
        if math.abs(d) <= SNAP and (not best or math.abs(d) < math.abs(best)) then best = d end
    end
    return best or 0
end

---------------------------------------------------------------------------
-- Auswahl
---------------------------------------------------------------------------

local function ApplyKit(frame, kit)
    if frame.ezKit == kit then return end
    frame.ezKit = kit
    local util = rawget(_G, "NineSliceUtil")
    if type(util) == "table" and type(util.ApplyLayout) == "function" and pcall(util.ApplyLayout, frame, SELECTION_LAYOUT, kit) then
        return
    end
    -- Ohne Blizzards NineSlice: schlichte Fläche in Blizzards Blau bzw. Gelb.
    frame.ezFill = frame.ezFill or frame:CreateTexture(nil, "BACKGROUND")
    frame.ezFill:SetAllPoints()
    if kit == KIT_SELECTED then frame.ezFill:SetColorTexture(1, 0.82, 0, 0.3) else frame.ezFill:SetColorTexture(0.25, 0.55, 1, 0.3) end
end

local function UpdateLabel(part)
    local sel = part.selection
    if not sel then return end
    local show = selected == part or sel.ezHover
    sel.label:SetText(part.label or part.key)
    sel.label:SetShown(show and true or false)
end

UpdateSelection = function(part)
    local sel, frame = part.selection, part.frame
    if not sel then return end
    local ratio = (frame:GetEffectiveScale() or 1) / (UIParent:GetEffectiveScale() or 1)
    local w, h = (frame:GetWidth() or 0) * ratio, (frame:GetHeight() or 0) * ratio
    sel:ClearAllPoints()
    if w >= part.minWidth and h >= part.minHeight then
        sel:SetAllPoints(frame)
    else
        sel:SetPoint("CENTER", frame, "CENTER", 0, 0)
        sel:SetSize(math.max(w, part.minWidth), math.max(h, part.minHeight))
    end
    ApplyKit(sel, selected == part and KIT_SELECTED or KIT_HIGHLIGHT)
    UpdateLabel(part)
end

-- byClick = true: ein echter Klick (oder Ziehen) auf das Teil – erst dann hören die Pfeiltasten darauf (wie bei
-- Blizzard: beim Betreten ist nichts gewählt, die Pfeile greifen erst nach einem Klick). Die Vorwahl in Mover.Unlock
-- hebt das Teil nur hervor; die Pfeiltasten bewegen bis zum Klick weiter die Spielfigur.
function Mover.Select(key, byClick)
    local part = key and parts[key]
    local old = selected
    selected = part
    if byClick and part then clicked = part elseif part ~= clicked then clicked = nil end
    if old and old ~= part then UpdateSelection(old) end
    if part then UpdateSelection(part) end
    if UpdateKeyboard then UpdateKeyboard() end
    if UpdateResetButtons then UpdateResetButtons() end
end

function Mover.Selected() return selected and selected.key or nil end

-- Ziehen: die Auswahl wandert (sie ist auch bei verstecktem Teil sichtbar), das Teil folgt ihr.
local function Follow(part)
    local d = part.drag
    if not d then return end
    local sel, frame = part.selection, part.frame
    local dx, dy = (sel:GetLeft() or d.sx) - d.sx, (sel:GetBottom() or d.sy) - d.sy
    frame:ClearAllPoints()
    frame:SetPoint("BOTTOMLEFT", UIParent, "BOTTOMLEFT", d.fx + dx * d.ratio, d.fy + dy * d.ratio)
end

local function StartDrag(part)
    if Blocked(part) then
        Core.CombatNotice(Core.name, L.MOVER_WHAT:format(part.label or part.key))
        return
    end
    local sel, frame = part.selection, part.frame
    local fx, fy, sx, sy = frame:GetLeft(), frame:GetBottom(), sel:GetLeft(), sel:GetBottom()
    if not (fx and fy and sx and sy) then return end
    Mover.Select(part.key, true)
    part.drag = { fx = fx, fy = fy, sx = sx, sy = sy,
        ratio = (UIParent:GetEffectiveScale() or 1) / (frame:GetEffectiveScale() or 1) }
    local w, h = sel:GetWidth(), sel:GetHeight()
    sel:ClearAllPoints()
    sel:SetPoint("BOTTOMLEFT", UIParent, "BOTTOMLEFT", sx, sy)
    sel:SetSize(w, h)
    sel:StartMoving()
    sel:SetScript("OnUpdate", function()
        if Blocked(part) then return end   -- Kampf hat begonnen: geschütztes Teil bleibt stehen
        Follow(part)
    end)
end

local function StopDrag(part)
    local d = part.drag
    if not d then return end
    local sel = part.selection
    sel:StopMovingOrSizing()
    sel:SetScript("OnUpdate", nil)
    if SnapEnabled() then
        -- P3-ezCore-54: an Rand und Mitte des Bildschirms, bei sichtbarem Raster auch an Rasterlinien (die nähere gilt)
        local spacing = GridSpacing()
        local cx, cy = UIParent:GetCenter()
        local w, h = UIParent:GetWidth(), UIParent:GetHeight()
        local left, right, bottom, top = sel:GetLeft(), sel:GetRight(), sel:GetBottom(), sel:GetTop()
        if left and right and bottom and top and w and h then
            local dx = Mover.EdgeOffset(left, right, 0, w)
            local dy = Mover.EdgeOffset(bottom, top, 0, h)
            if spacing and cx then
                dx = Nearer(dx, Mover.SnapOffset(left, right, cx, spacing))
                dy = Nearer(dy, Mover.SnapOffset(bottom, top, cy, spacing))
            end
            if dx ~= 0 or dy ~= 0 then
                sel:ClearAllPoints()
                sel:SetPoint("BOTTOMLEFT", UIParent, "BOTTOMLEFT", left + dx, bottom + dy)
            end
        end
    end
    if Blocked(part) then
        part.drag = nil
        UpdateSelection(part)
        Core.CombatNotice(Core.name, L.MOVER_WHAT:format(part.label or part.key))
        return
    end
    Follow(part)
    part.drag = nil
    local pos = Core.QuadrantPos(part.frame)
    if pos then Save(part, pos) else Apply(part) end
end

local function ShowMenu(part, sel)
    local menu = rawget(_G, "MenuUtil")
    if type(menu) == "table" and type(menu.CreateContextMenu) == "function" then
        local ok = pcall(menu.CreateContextMenu, sel, function(_, root)
            root:CreateTitle(part.label or part.key)
            root:CreateButton(L.MOVER_RESET_ONE, function() Mover.Reset(part.key) end)
        end)
        if ok then return end
    end
    Core.Confirm(L.MOVER_RESET_ONE_CONFIRM:format(part.label or part.key), function() Mover.Reset(part.key) end)
end

---------------------------------------------------------------------------
-- Pfeiltasten (P3-ezCore-54): nur das gewählte Teil hört auf die Tastatur, nur außerhalb des Kampfes. Jede Taste
-- außer den vier Pfeilen geht weiter an Blizzard (SetPropagateKeyboardInput(true) – im Kampf beschränkt: darum endet
-- die Tastatur beim Kampfbeginn, unten). Im Bearbeitungsmodus bleiben die Tasten Blizzards, solange dessen
-- Einstellungsfenster eines Systems offen ist (EditModeSystemSettingsDialog, nur gelesen).
---------------------------------------------------------------------------

local MOVE_KEYS = { UP = { 0, 1 }, DOWN = { 0, -1 }, LEFT = { -1, 0 }, RIGHT = { 1, 0 } }
Mover.MOVE_KEYS = MOVE_KEYS

local function BlizzardDialogOpen()
    local dialog = rawget(_G, "EditModeSystemSettingsDialog")
    if type(dialog) ~= "table" or type(dialog.IsShown) ~= "function" then return false end
    local ok, shown = pcall(dialog.IsShown, dialog)
    return ok and shown == true
end

-- Verschiebt ein Teil um einen Schritt und merkt die Lage sofort (wie Loslassen). → true, wenn verschoben
function Mover.Nudge(key, direction, big)
    local part = parts[key]
    local dir = MOVE_KEYS[direction]
    if not (part and dir) or part.drag then return false end
    if Core.InCombat() or Blocked(part) then
        Core.CombatNotice(Core.name, L.MOVER_WHAT:format(part.label or part.key))
        return false
    end
    local frame = part.frame
    local left, bottom = frame:GetLeft(), frame:GetBottom()
    if not (left and bottom) then return false end
    local step = big and 10 or 1
    local ratio = (UIParent:GetEffectiveScale() or 1) / (frame:GetEffectiveScale() or 1)
    frame:ClearAllPoints()
    frame:SetPoint("BOTTOMLEFT", UIParent, "BOTTOMLEFT", left + dir[1] * step * ratio, bottom + dir[2] * step * ratio)
    local pos = Core.QuadrantPos(frame)
    if pos then Save(part, pos) else Apply(part) end
    return true
end

local function OnKey(part, sel, key)
    local use = MOVE_KEYS[key] ~= nil and selected == part and clicked == part and not part.drag
        and not (Core.EditMode.IsActive() and BlizzardDialogOpen())
    if inCombatKeys or Core.InCombat() then return end   -- im Kampf nichts anfassen (die Tastatur ist dann schon aus)
    pcall(sel.SetPropagateKeyboardInput, sel, not use)
    if use then
        local shift = rawget(_G, "IsShiftKeyDown")
        Try(part, "key", Mover.Nudge, part.key, key, type(shift) == "function" and shift() and true or false)
    end
end

-- Tastatur nur für das gewählte und angeklickte, sichtbare Teil außerhalb des Kampfes; sonst aus und Tasten weiter.
UpdateKeyboard = function()
    local combat = inCombatKeys or Core.InCombat()
    for _, key in ipairs(order) do
        local part = parts[key]
        local sel = part.selection
        if sel then
            local want = not combat and selected == part and clicked == part and sel:IsShown() and true or false
            if sel.ezKeys ~= want then
                if not combat then pcall(sel.SetPropagateKeyboardInput, sel, true) end
                pcall(sel.EnableKeyboard, sel, want)
                sel.ezKeys = want
            end
        end
    end
end
Mover.UpdateKeyboard = UpdateKeyboard

-- Tooltip der Auswahl (P3-ezCore-24, Design-System 2.7): Titel weiß (Core.TipTitle), die Klick-Hinweise grün und je
-- eine Zeile (Core.TipClick) – „Rechtsklick: …“ über Core.ClickText; „Linksziehen“ ist kein Klick und hat einen
-- eigenen Text.
function Mover.ShowTip(owner, part)
    GameTooltip:SetOwner(owner, "ANCHOR_CURSOR")
    Core.TipTitle(GameTooltip, part.label or part.key)
    Core.TipClick(GameTooltip, L.MOVER_TIP_DRAG)
    Core.TipClick(GameTooltip, Core.ClickText("right", nil, L.MOVER_TIP_MENU))
    Core.TipClick(GameTooltip, L.MOVER_TIP_KEYS)   -- P3-ezCore-54
    GameTooltip:Show()
end

local function CreateSelection(part)
    local ok, sel = pcall(CreateFrame, "Frame", nil, UIParent, "NineSliceCodeTemplate")
    if not (ok and sel) then sel = CreateFrame("Frame", nil, UIParent) end
    sel:SetFrameStrata("HIGH")
    sel:SetToplevel(true)
    sel:EnableMouse(true)
    sel:SetMovable(true)
    sel:SetClampedToScreen(true)
    sel:RegisterForDrag("LeftButton")
    sel:Hide()
    sel.label = sel:CreateFontString(nil, "OVERLAY", "GameFontHighlightLarge")
    sel.label:SetAllPoints()
    sel.label:Hide()
    sel:SetScript("OnDragStart", function() Try(part, "drag", StartDrag, part) end)
    sel:SetScript("OnDragStop", function() Try(part, "drop", StopDrag, part) end)
    sel:SetScript("OnKeyDown", function(self, key) OnKey(part, self, key) end)
    sel:SetScript("OnMouseDown", function(self, button)
        Mover.Select(part.key, true)
        if button == "RightButton" then Try(part, "menu", ShowMenu, part, self) end
    end)
    sel:SetScript("OnEnter", function(self)
        self.ezHover = true
        UpdateLabel(part)
        Mover.ShowTip(self, part)
    end)
    sel:SetScript("OnLeave", function(self)
        self.ezHover = false
        UpdateLabel(part)
        GameTooltip:Hide()
    end)
    part.selection = sel
    return sel
end

---------------------------------------------------------------------------
-- Leiste „Fertig“ (Unlock ohne Blizzards Bearbeitungsmodus)
---------------------------------------------------------------------------

-- Knopf „Position zurücksetzen“ für das gewählte Teil (P3-ezCore-54; Leiste und Hinweis): wie Blizzards
-- HUD_EDIT_MODE_RESET_POSITION im Fenster des gewählten Systems, ohne Rückfrage; grau, solange nichts gewählt ist.
local function ResetOneButton(parent, width)
    local b = CreateFrame("Button", nil, parent, "UIPanelButtonTemplate")
    b:SetSize(width, 22)
    b:SetText(L.MOVER_RESET_ONE)
    b:SetScript("OnClick", function()
        if selected then Mover.Reset(selected.key) end
    end)
    b:SetScript("OnEnter", function(self)
        local tip = selected and L.MOVER_RESET_ONE_TIP:format(selected.label or selected.key) or L.MOVER_RESET_ONE_NONE
        Core.ShowTip(self, L.MOVER_RESET_ONE, tip)
    end)
    b:SetScript("OnLeave", function() GameTooltip:Hide() end)
    if b.SetMotionScriptsWhileDisabled then b:SetMotionScriptsWhileDisabled(true) end
    return b
end

local function CreateBar()
    local ok, f = pcall(CreateFrame, "Frame", "ezCoreMoverBar", UIParent, "TooltipBackdropTemplate")
    if not (ok and f) then f = CreateFrame("Frame", "ezCoreMoverBar", UIParent) end
    f:SetFrameStrata("DIALOG")
    f:SetSize(420, 74)
    f:SetPoint("TOP", UIParent, "TOP", 0, -110)
    f:EnableMouse(true)
    f.text = f:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    f.text:SetPoint("TOPLEFT", 12, -12)
    f.text:SetPoint("TOPRIGHT", -12, -12)
    -- P3-ezCore-54: „Position zurücksetzen“ (gewähltes Teil) in der Mitte, „Zurücksetzen“ (alle) links, „Fertig“ rechts
    f.resetOne = ResetOneButton(f, 170)
    f.resetOne:SetPoint("BOTTOM", f, "BOTTOM", 0, 10)
    f.done = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
    f.done:SetSize(110, 22)
    f.done:SetPoint("BOTTOMLEFT", f.resetOne, "BOTTOMRIGHT", 8, 0)
    f.done:SetText(L.MOVER_DONE)
    f.done:SetScript("OnClick", function() Mover.Lock() end)
    f.done:SetScript("OnEnter", Core.TipScript(L.MOVER_DONE, L.MOVER_DONE_TIP))
    f.done:SetScript("OnLeave", function() GameTooltip:Hide() end)
    f.reset = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
    f.reset:SetSize(110, 22)
    f.reset:SetPoint("BOTTOMRIGHT", f.resetOne, "BOTTOMLEFT", -8, 0)
    f.reset:SetText(L.MOVER_RESET_BUTTON)
    f.reset:SetScript("OnClick", function()
        local owner = unlockOwner
        Core.Confirm(L.MOVER_RESET_CONFIRM:format(owner or Core.TITLE), function()
            Core.Print(Core.name, L.MOVER_RESET_DONE:format(Mover.ResetAll(owner)))
        end)
    end)
    f.reset:SetScript("OnEnter", function(self)
        Core.ShowTip(self, L.MOVER_RESET_BUTTON, L.MOVER_RESET_TIP:format(unlockOwner or Core.TITLE))
    end)
    f.reset:SetScript("OnLeave", function() GameTooltip:Hide() end)
    f:Hide()
    return f
end

local function UpdateBar()
    if not unlocked then
        if bar then bar:Hide() end
        return
    end
    bar = bar or CreateBar()
    -- EC-12: der Weg zu Blizzards Bearbeitungsmodus steht dabei (ein Modus für alles; dort erscheinen dieselben Rahmen)
    bar.text:SetText(L.MOVER_BAR:format(unlockOwner or Core.TITLE) .. "\n" .. L.MOVER_BAR_EDITMODE:format(Core.ARROW or "»"))
    bar:Show()
end

---------------------------------------------------------------------------
-- Bearbeitungsmodus: Hinweis „sofort gemerkt“, Stand beim Betreten, Verwerfen (EC-10)
---------------------------------------------------------------------------

-- Stand beim Betreten je Layout (P3-ezCore-58): { [Layout | COMMON] = { [key] = { raw = Eintrag } } }. Eintrag wie in
-- Core.LayoutPosition: nil (erbt die gemeinsame Lage), false (Standardplatz), Kopie der Lage; für COMMON (kein Layout
-- bekannt) die gemeinsame Lage. Wechselt das Layout im Bearbeitungsmodus, kommt der Stand des neuen dazu. Speichert
-- Blizzard, gilt ab da der gespeicherte Stand (Mover.OnSaved, unten) – Verwerfen heißt wie bei Blizzard „zurück auf den
-- letzten gespeicherten Stand“.
local COMMON = ""   -- Layout-Schlüssel beginnen mit 0:, 1: oder 2:
local snapshots
local hint, hookedRevert, hookedProceed

local function Copy(pos)
    if type(pos) ~= "table" then return false end
    local out = {}
    for k, v in pairs(pos) do out[k] = v end
    return out
end

local function Same(a, b)
    if a == false or b == false or a == nil or b == nil then return (a or false) == (b or false) end
    for k, v in pairs(a) do if b[k] ~= v then return false end end
    for k, v in pairs(b) do if a[k] ~= v then return false end end
    return true
end

local function Raw(layout, key)
    if layout == COMMON then
        local positions = Positions(false)
        local pos = positions and positions[key]
        return type(pos) == "table" and pos or nil
    end
    return Core.LayoutPosition(layout, key)
end

local function SetRaw(layout, key, value)
    if layout == COMMON then
        local positions = Positions(type(value) == "table")
        if positions then positions[key] = type(value) == "table" and value or nil end
    else
        Core.SetLayoutPosition(layout, key, value)
    end
end

local function CopyRaw(v)
    if type(v) == "table" then return Copy(v) end
    return v
end

-- nil (erbt) und false (Standardplatz) sind hier verschieden
local function SameRaw(a, b)
    if type(a) == "table" and type(b) == "table" then return Same(a, b) end
    return a == b
end

-- Jetziger Stand aller angemeldeten Teile in einem Layout → Stand, Anzahl
local function ReadLayout(layout)
    local snap, n = {}, 0
    for _, key in ipairs(order) do
        snap[key] = { raw = CopyRaw(Raw(layout, key)) }
        n = n + 1
    end
    return snap, n
end

local function SnapLayout(layout)
    snapshots = snapshots or {}
    layout = layout or COMMON
    if snapshots[layout] then return 0 end
    local snap, n = ReadLayout(layout)
    snapshots[layout] = snap
    return n
end

-- Lage aller angemeldeten Teile im aktiven Layout sichern (beim Betreten des Bearbeitungsmodus). → Anzahl
function Mover.Snapshot()
    snapshots = {}
    return SnapLayout(Core.EditMode.LayoutKey())
end

-- Ein Layout auf seinen gesicherten Stand (ohne Stand: nichts); changed[key] = true für jedes geänderte Teil. Setzt
-- keine Teile neu (das machen die Aufrufer). → Anzahl neu gezählter Teile
local function RevertLayout(layout, changed)
    local snap = snapshots and snapshots[layout]
    if type(snap) ~= "table" then return 0 end
    local n = 0
    for key, entry in pairs(snap) do
        if parts[key] and not SameRaw(Raw(layout, key), entry.raw) then
            SetRaw(layout, key, CopyRaw(entry.raw))
            if not changed[key] then changed[key], n = true, n + 1 end
        end
    end
    return n
end

-- Alle Teile auf den gesicherten Stand zurück – in jedem Layout, das seit dem Betreten aktiv war; nur, was sich
-- seitdem geändert hat. Geschützte Teile im Kampf holt Apply nach dem Kampf nach. → Anzahl zurückgesetzter Teile
function Mover.Revert()
    if not snapshots then return 0 end
    local changed, n = {}, 0
    for layout in pairs(snapshots) do n = n + RevertLayout(layout, changed) end
    for _, key in ipairs(order) do
        local part = parts[key]
        if changed[key] then
            local ok, err = Core.PCallStack(Apply, part)
            if not ok then Core.Error(Owner(part), err, "Mover.Revert " .. tostring(key), nil, Core.TakeErrorStack()) end
            Notify(part, Core.StoredPosition(key))
        end
    end
    return n
end

local function RevertAndTell()
    local n = Mover.Revert()
    if n > 0 then Core.Print(Core.name, L.MOVER_REVERTED:format(n)) end
    return n
end

-- Blizzards Knopf „Alle Änderungen verwerfen“: nur HookScript, Blizzards Ablauf bleibt unberührt. Er ist nur
-- anklickbar, wenn Blizzard selbst etwas zu verwerfen hat – darum gibt es den eigenen Knopf am Hinweis.
-- Dazu Blizzards Rückfrage zu ungespeicherten Änderungen (EditModeUnsavedChangesDialog, Forever-Quelle
-- Blizzard_EditMode/Shared/EditModeDialogs.lua: ProceedButton → OnProceed, HideUIPanel bzw. SelectLayout ohne Speichern;
-- beim Verlassen ruft ExitEditMode Blizzards RevertAllChanges): wer dort ohne Speichern weitergeht, verwirft auch die
-- ez-Teile (Entscheidung des Nutzers „Ja, mit zurück (Empfohlen)“). Der Rückruf läuft nach Blizzards Klick; zurück geht es
-- wie bei Blizzard auf den letzten gespeicherten Stand (beim Betreten bzw. nach Blizzards Speichern, Mover.OnSaved) – ein
-- mit „Speichern und …“ gesichertes Layout bleibt. „Speichern und …“ ruft Blizzards OnProceed über „EditMode.SavedLayouts“
-- auf, nicht über einen Klick auf den ProceedButton (EditModeDialogs.lua: OnShow, OnSaveAndProceed). Nur HookScript, jeder
-- Knopf einmal.
local function HookRevert()
    local manager = rawget(_G, "EditModeManagerFrame")
    local button = type(manager) == "table" and rawget(manager, "RevertAllChangesButton")
    if not hookedRevert and type(button) == "table" and type(button.HookScript) == "function" then
        hookedRevert = button
        button:HookScript("OnClick", function() Core.Try(Core.name, "Mover.Revert", RevertAndTell) end)
    end
    local dialog = rawget(_G, "EditModeUnsavedChangesDialog")
    local proceed = type(dialog) == "table" and rawget(dialog, "ProceedButton")
    if not hookedProceed and type(proceed) == "table" and type(proceed.HookScript) == "function" then
        hookedProceed = proceed
        proceed:HookScript("OnClick", function() Core.Try(Core.name, "Mover.Revert", RevertAndTell) end)
    end
end
Mover.HookRevert = HookRevert

local function CreateHint()
    local ok, f = pcall(CreateFrame, "Frame", "ezCoreEditModeHint", UIParent, "TooltipBackdropTemplate")
    if not (ok and f) then f = CreateFrame("Frame", "ezCoreEditModeHint", UIParent) end
    f:SetFrameStrata("DIALOG")
    f:SetSize(380, 92)   -- vier Zeilen Text (seit „bzw. beim letzten Speichern“, 15.12.2026) und zwei Knöpfe
    f:EnableMouse(true)
    f.text = f:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    f.text:SetPoint("TOPLEFT", 10, -9)
    f.text:SetPoint("TOPRIGHT", -10, -9)
    f.text:SetText(L.MOVER_EDITMODE_HINT)
    f.revert = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
    f.revert:SetSize(150, 20)
    f.revert:SetPoint("BOTTOMRIGHT", f, "BOTTOM", -4, 8)
    f.resetOne = ResetOneButton(f, 170)   -- P3-ezCore-54
    f.resetOne:SetHeight(20)
    f.resetOne:SetPoint("BOTTOMLEFT", f, "BOTTOM", 4, 8)
    f.revert:SetText(L.MOVER_REVERT_BUTTON)
    f.revert:SetScript("OnClick", function() if RevertAndTell() == 0 then Core.Print(Core.name, L.MOVER_REVERT_NONE) end end)
    f.revert:SetScript("OnEnter", Core.TipScript(L.MOVER_REVERT_BUTTON, L.MOVER_REVERT_TIP))
    f.revert:SetScript("OnLeave", function() GameTooltip:Hide() end)
    f:Hide()
    return f
end

-- Hinweis unter Blizzards Fenster (eigener Rahmen unter UIParent, nur angedockt: EditModeManagerFrame ist ein
-- ResizeLayoutFrame – ein Kind würde seine Größe ändern).
local function UpdateHint(active)
    if not active then
        if hint then hint:Hide() end
        return
    end
    local any = false
    for _, key in ipairs(order) do if parts[key].enabled then any = true break end end
    if not any then return end
    hint = hint or CreateHint()
    local manager = rawget(_G, "EditModeManagerFrame")
    hint:ClearAllPoints()
    if type(manager) == "table" and manager.IsShown and manager:IsShown() then
        hint:SetPoint("TOP", manager, "BOTTOM", 0, -4)
    else
        hint:SetPoint("TOP", UIParent, "TOP", 0, -110)
    end
    hint:Show()
end
Mover.HintFrame = function() return hint end   -- für Tests
Mover.BarFrame = function() return bar end     -- für Tests

UpdateResetButtons = function()
    local any = selected ~= nil
    if bar and bar.resetOne then bar.resetOne:SetEnabled(any) end
    if hint and hint.resetOne then hint.resetOne:SetEnabled(any) end
end

local function OnEditMode(active)
    if active then
        Mover.Snapshot()
        HookRevert()
        if unlocked then Mover.Lock(false) end   -- ein Modus: der eigene endet, Blizzards übernimmt
    end
    UpdateHint(active)
end

---------------------------------------------------------------------------
-- Zeigen und Verbergen
---------------------------------------------------------------------------

local lastShown = false

local function Refresh()
    local show = Mover.IsShowing() and true or false
    for _, key in ipairs(order) do
        local part = parts[key]
        if show and part.enabled then
            local sel = part.selection or CreateSelection(part)
            UpdateSelection(part)
            sel:Show()
        elseif part.selection then
            if part.drag then Try(part, "drop", StopDrag, part) end
            part.selection:Hide()
            part.selection.ezHover = false
        end
    end
    if not show then selected, clicked = nil, nil end
    UpdateBar()
    UpdateKeyboard()
    UpdateResetButtons()
    if show ~= lastShown then
        lastShown = show
        Core.Fire("MOVER_SHOWING", show, unlocked and unlockOwner or nil)
    end
end
Mover.Refresh = Refresh

local reopenSettings = false

-- → true (entsperrt) | false, "pending" (Blizzards Einstellungen haben offene Änderungen: nichts entsperrt, Hinweis)
function Mover.Unlock(owner, page)
    -- Blizzards Einstellungen verdecken die Teile: schließen, „Fertig“ öffnet die Seite wieder. EC-11 (Spieltest:
    -- „Einstellungen bleiben offen“): auch ohne Seite (ezMacro ruft Unlock("ezBars")) – dann öffnet „Fertig“ die
    -- Übersicht „ezCollection“.
    -- P3-ezCore-39: geschlossen wird über ezCores einen Weg (Core.ClosePanel("settings")). Stehen dort Änderungen an
    -- (Panels.SettingsPending), bleibt das Fenster offen – entscheiden muss der Spieler mit Blizzards eigenen Knöpfen
    -- (ein bloßes HideUIPanel verwürfe sie ohne Rückfrage, Blizzard_SettingsPanel.lua: OnHide → Flush) –, und der eigene
    -- Modus beginnt nicht.
    local panel = rawget(_G, "SettingsPanel")
    local open = type(panel) == "table" and panel.IsShown and panel:IsShown()
    -- im Kampf nicht anfassen (ST-04, EC-64): Blizzards Einstellungsfenster bleibt dann, wie es ist
    if open and not Core.InCombat() and Core.Panels and Core.Panels.SettingsPending and Core.Panels.SettingsPending() then
        Core.Print(Core.name, L.PANEL_SETTINGS_PENDING)
        return false, "pending"
    end
    unlocked, unlockOwner, unlockPage = true, owner, page
    reopenSettings = false
    if open and not Core.InCombat() then
        local ok = Core.ClosePanel("settings", nil, true)
        reopenSettings = ok == true and not page
    end
    Refresh()
    local first
    for _, key in ipairs(order) do
        local part = parts[key]
        if part.enabled and (not owner or Owner(part) == owner) then first = first or key end
    end
    if first then Mover.Select(first) elseif owner then Core.Print(Core.name, L.MOVER_NONE:format(owner)) end
    return true
end

-- reopen = false: die Einstellungsseite bleibt zu (Kampfbeginn – InCombatLockdown ist im Ereignis noch false).
function Mover.Lock(reopen)
    if not unlocked then return end
    local page, again = unlockPage, reopenSettings
    unlocked, unlockOwner, unlockPage, reopenSettings = false, nil, nil, false
    Refresh()
    if reopen == false or Core.InCombat() then return end
    if page and page.Open then
        Core.Try(nil, "Mover.Lock Open", page.Open, page)
    elseif again and Core.OpenSettings then
        Core.Try(nil, "Mover.Lock OpenSettings", Core.OpenSettings)
    end
end

-- Knopf „Verschieben“ (page:MoverButton, /ezbars verschieben): immer der eigene Modus mit Leiste „Fertig“. Der Weg zu
-- Blizzards Bearbeitungsmodus steht auf der Leiste (Esc » Bearbeitungsmodus); geöffnet wird er nur über Blizzards Menü.
-- Bis zum 22.11.2026 öffnete der Testschalter comfort.editModeOpen ihn hier mit ShowUIPanel – entfernt auf Wunsch des
-- Nutzers (ROADMAP-Index, 22.11.2026). → "unlock" (Rückgabe bleibt für Aufrufer wie ezBars' ns.OpenMover) bzw.
-- "pending", wenn Blizzards Einstellungen offene Änderungen haben (P3-ezCore-39; der Hinweis steht im Chat)
function Mover.Open(owner, page)
    local ok, why = Mover.Unlock(owner, page)
    if ok == false then return why or "pending" end
    return "unlock"
end

-- Gespeicherten Wert des gestrichenen Testschalters einmal entfernen (nur ezCores eigene Tabelle; nichts liest ihn mehr).
local function ForgetEditModeOpen()
    local c = Core.OwnSettings and Core.OwnSettings("comfort")
    if type(c) == "table" and c.editModeOpen ~= nil then c.editModeOpen = nil end
end
Mover.ForgetEditModeOpen = ForgetEditModeOpen   -- für Tests

---------------------------------------------------------------------------
-- Anmelden
---------------------------------------------------------------------------

local Part = {}
Part.__index = Part
function Part:Apply() return Apply(self) end
function Part:Reset() return Mover.Reset(self.key) end
function Part:Position()
    return Core.StoredPosition(self.key)   -- im aktiven Layout (P3-ezCore-58)
end
function Part:SetEnabled(enabled)
    self.enabled = enabled ~= false
    if Mover.IsShowing() then Refresh() end
end
function Part:SetLabel(text)
    self.label = text
    UpdateLabel(self)
end

function Mover.Register(frame, opts)
    opts = opts or {}
    local key = opts.key
    assert(type(frame) == "table" and type(key) == "string" and key ~= "", "Mover.Register(frame, { key = … })")
    local part = parts[key]
    if not part then
        part = setmetatable({ key = key }, Part)
        parts[key] = part
        order[#order + 1] = key
    end
    part.frame = frame
    part.label = opts.label or part.label or key
    part.owner = opts.owner or part.owner
    part.anchor = type(opts.anchor) == "table" and opts.anchor or { "CENTER", "UIParent", "CENTER", 0, 0 }
    part.onMove = opts.onMove
    part.protected = opts.protected
    part.minWidth = opts.minWidth or MIN_SIZE
    part.minHeight = opts.minHeight or MIN_SIZE
    part.enabled = opts.enabled ~= false
    -- alte Position aus dem Modul einmal übernehmen
    -- (V-021: eine Stelle – Core.ImportPosition prüft Typen und rechnet x/y in Zahlen um)
    if type(opts.import) == "table" then Core.ImportPosition(key, opts.import) end
    -- Größe ändert sich (ezBars: Spalten und Reihen): Auswahl nachziehen
    if not part.sizeHooked and frame.HookScript then
        part.sizeHooked = true
        frame:HookScript("OnSizeChanged", function() if part.selection and part.selection:IsShown() then UpdateSelection(part) end end)
    end
    Apply(part)
    if Mover.IsShowing() then Refresh() end
    return part
end

function Mover.Get(key) return parts[key] end

function Mover.Parts(owner)
    local list = {}
    for _, key in ipairs(order) do
        local part = parts[key]
        if not owner or Owner(part) == owner then list[#list + 1] = part end
    end
    return list
end

---------------------------------------------------------------------------
-- Ereignisse
---------------------------------------------------------------------------

Core.EditMode.OnChange(function(active)
    OnEditMode(active)
    Refresh()
    -- EC-11: Rahmen eines Teils, dessen Größe erst nach dem Betreten feststeht (Leiste baut sich auf), ein Bild später
    -- nachziehen
    if active and C_Timer and C_Timer.After then C_Timer.After(0, function() if Mover.IsShowing() then Refresh() end end) end
end, Core.name)

ns.On("PLAYER_LOGIN", function()
    for _, key in ipairs(order) do Apply(parts[key]) end   -- Anker an Blizzards Fenstern und ezCoreDB sind jetzt da
    HookRevert()
    ForgetEditModeOpen()
end)

ns.On("PLAYER_REGEN_DISABLED", function()
    if unlocked then Mover.Lock(false) end
    -- P3-ezCore-54: Tastatur aus, alle Tasten weiter (InCombatLockdown ist im Ereignis noch false); nach dem Kampf
    -- bekommt das gewählte Teil sie wieder (PLAYER_REGEN_ENABLED unten – Core.AfterCombat liefe hier sofort, weil
    -- InCombatLockdown noch false meldet)
    inCombatKeys = true
    for _, key in ipairs(order) do
        local sel = parts[key].selection
        if sel then
            pcall(sel.SetPropagateKeyboardInput, sel, true)
            pcall(sel.EnableKeyboard, sel, false)
            sel.ezKeys = false
        end
    end
end)

ns.On("PLAYER_REGEN_ENABLED", function()
    inCombatKeys = false
    UpdateKeyboard()
end)

-- Layout gewechselt (P3-ezCore-58): jedes Teil an seine Lage im neuen Layout; MOVER_MOVED, wo sie sich ändert (ezBars
-- hängt eine Leiste dann vom Chat ab oder wieder an). Im Bearbeitungsmodus kommt der Stand des neuen Layouts zum
-- Verwerfen dazu. Geschützte Teile im Kampf setzt Apply nach dem Kampf.
-- Neue, kopierte und umbenannte Layouts (Nachbesserung zu P3-ezCore-58; changes aus ezCore.EditMode.LayoutDiff): Ein
-- neues Layout übernimmt die Einträge seiner Kopiervorlage (Core.CopyLayoutPositions) – wie Blizzards eigene Fenster,
-- die in der Kopie stehen bleiben; ein umbenanntes nimmt seine Einträge mit (Core.MoveLayoutPositions), auch den Stand
-- zum Verwerfen (er ersetzt den eines früher gelöschten Layouts gleichen Namens). Gelöschte Layouts behalten ihre
-- Einträge (nichts wird ungefragt gelöscht).
-- Vorlage als Kopiervorlage (Review der Runde 2): Blizzards MakeNewLayout setzt vor dem Anlegen alle ungespeicherten
-- Änderungen zurück (self:RevertAllChanges(), EditModeManager.lua) – eine Vorlage lässt sich nie speichern, sie steht
-- danach wieder wie beim Betreten, nur das neue Layout trägt die Änderungen. Die ez-Teile folgen: erst kopieren, dann
-- die Vorlage auf den Stand vom Betreten des Bearbeitungsmodus (falls gesichert; Mover.Snapshot). Konto- und
-- Charakter-Layouts bleiben, wie sie sind – dort gilt jede Verschiebung als gemerkt.
local function IsPreset(layout)
    return type(layout) == "string" and layout:sub(1, 2) == "0:"
end

local function TakeOver(changes)
    if type(changes) ~= "table" then return end
    local renamed = changes.renamed
    if type(renamed) == "table" and renamed.from and renamed.to then
        Core.MoveLayoutPositions(renamed.from, renamed.to)
        if snapshots then snapshots[renamed.to], snapshots[renamed.from] = snapshots[renamed.from], nil end
    end
    for _, add in ipairs(type(changes.added) == "table" and changes.added or {}) do
        if type(add) == "table" and add.key and add.source then
            Core.CopyLayoutPositions(add.source, add.key)
            if IsPreset(add.source) then RevertLayout(add.source, {}) end
        end
    end
end
Mover.TakeOver = TakeOver   -- für Tests

-- Blizzards Speichern im Bearbeitungsmodus (Knopf „Speichern“, „Speichern und …“ in der Rückfrage, Umbenennen;
-- Core.EditMode.OnSaved, nur bei gleich vielen Layouts): Blizzards SaveLayouts sichert alle Layouts
-- (C_EditMode.SaveLayouts(self.layoutInfo), EditModeManager.lua), sein Verwerfen geht danach nur noch bis hierher zurück
-- (RevertAllChanges lädt C_EditMode.GetLayouts()). Die ez-Teile folgen: der jetzige Stand gilt in jedem gesicherten Layout
-- als Stand zum Verwerfen. Vorlagen nicht – Blizzard speichert sie nie (SaveLayoutChanges öffnet dort „Neues Layout“),
-- und TakeOver setzt eine Vorlage nach dem Kopieren auf den Stand beim Betreten. Außerhalb des Bearbeitungsmodus nichts
-- (beim Betreten gilt ohnehin ein neuer Stand). → Anzahl neu gesicherter Layouts
function Mover.OnSaved()
    if not (snapshots and Core.EditMode.IsActive()) then return 0 end
    local layouts = {}
    for layout in pairs(snapshots) do
        if not IsPreset(layout) then layouts[#layouts + 1] = layout end
    end
    for _, layout in ipairs(layouts) do snapshots[layout] = (ReadLayout(layout)) end
    return #layouts
end
Core.EditMode.OnSaved(function() Mover.OnSaved() end, Core.name)

local function OnLayout(now, before, changes)
    -- die Lage vor dem Wechsel zuerst (ein umbenanntes Layout zieht gleich um)
    local old = {}
    for _, key in ipairs(order) do old[key] = Copy(Core.StoredPosition(key, before or false)) end
    local okTake, errTake = Core.PCallStack(TakeOver, changes)
    if not okTake then Core.Error(Core.name, errTake, "Mover Layout übernehmen", nil, Core.TakeErrorStack()) end
    for _, key in ipairs(order) do
        local part = parts[key]
        local new = Core.StoredPosition(key, now or false)
        local ok, err = Core.PCallStack(Apply, part)
        if not ok then
            Core.Error(Owner(part), err, "Mover Layout " .. tostring(key), nil, Core.TakeErrorStack())
        elseif not Same(old[key], Copy(new)) then
            Notify(part, new)
        end
    end
    if snapshots and Core.EditMode.IsActive() then SnapLayout(now or nil) end
    if Mover.IsShowing() then Refresh() end
end
Mover.OnLayout = OnLayout   -- für Tests
Core.EditMode.OnLayoutChange(OnLayout, Core.name)

-- Teile mit eigenem Eintrag im aktiven Layout (für den Prüfschritt „/ez debug pruefe layout“)
function Mover.LayoutCount()
    local layout = Core.EditMode.LayoutKey()
    if not layout then return 0 end
    local n = 0
    for _, key in ipairs(order) do
        if Core.LayoutPosition(layout, key) ~= nil then n = n + 1 end
    end
    return n
end

-- Ein Twink wird vergessen: seine Charakter-Layouts gehen mit (Schlüssel „2:<Charakter>:…“)
Core.Listen("CHAR_FORGOTTEN", function(charKey)
    if type(charKey) ~= "string" or charKey == "" then return end
    local prefix = "2:" .. charKey .. ":"
    local all = Core.LayoutPositions(false)
    for layout in pairs(all or {}) do
        if type(layout) == "string" and layout:sub(1, #prefix) == prefix then all[layout] = nil end
    end
end, Core.name)

-- Wartende Lagen (pending) setzt Core.AfterCombat nach dem Kampf – kein eigener Zuhörer auf PLAYER_REGEN_ENABLED mehr.

