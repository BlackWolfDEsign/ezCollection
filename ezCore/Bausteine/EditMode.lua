local _, ns = ...
local Core = ezCore

--[[
    Blizzards Bearbeitungsmodus (Edit Mode, Esc → Bearbeitungsmodus): Die Module fragen nur, ob er offen
    ist, und hören auf Ein- und Austritt. An Blizzards Systemen (Aktionsleisten, Einheitenfenster, Chat,
    Minikarte, Schlag-Timer …) ändert ezCore nichts – keine Anker, keine Werte, keine Registrierung.

    ezCore.EditMode.IsActive()            true, solange der Bearbeitungsmodus offen ist
    ezCore.EditMode.OnChange(fn, owner)   fn(active) bei Ein- und Austritt (Fehler ins Protokoll von owner)
    ezCore.EditMode.LayoutKey()           Schlüssel des aktiven Layouts oder nil (P3-ezCore-58, nur gelesen):
                                          "0:<Nummer>" Vorlage (Modern/Klassisch – die Namen sind übersetzt),
                                          "1:<Name>" Konto-Layout, "2:<Charakterschlüssel>:<Name>" Charakter-Layout
    ezCore.EditMode.OnLayoutChange(fn, owner)   fn(neu, alt, änderungen) nach einem Wechsel des Layouts (Schlüssel
                                          oder false) oder der Liste: änderungen = nil, { renamed = { from, to } } oder
                                          { added = { { key, source } … }, removed = { … } } (neue und kopierte Layouts
                                          mit ihrer Kopiervorlage; EditMode.LayoutDiff)
    ezCore.EditMode.LayoutKeys()          alle Layouts der Liste ({ [Nummer] = Schlüssel, n = Anzahl }) oder nil
    ezCore.EditMode.CheckLayout()         prüft sofort auf einen Wechsel (sonst einen Frame nach Blizzards Ereignis
                                          oder nach Blizzards „EditMode.SavedLayouts“, etwa beim Umbenennen); das erste
                                          bekannte Layout nach dem Laden zählt als Wechsel
    ezCore.EditMode.OnSaved(fn, owner)    fn() gleich nach Blizzards Speichern („EditMode.SavedLayouts“), wenn gleich
                                          viele Layouts in der Liste stehen (Speichern, „Speichern und …“ in der
                                          Rückfrage, Umbenennen; nicht beim Anlegen oder Löschen)

    So zeigen Module ihre Teile, die an Blizzard-Fenstern hängen, während man diese verschiebt
    (ezCombat), oder bleiben sichtbar, damit nichts darunter geschoben wird (ezPanel).
]]

local EditMode = {}
Core.EditMode = EditMode

local listeners = {}

function EditMode.IsActive()
    local manager = rawget(_G, "EditModeManagerFrame")
    if type(manager) ~= "table" or type(manager.IsEditModeActive) ~= "function" then return false end
    local ok, active = pcall(manager.IsEditModeActive, manager)
    return ok and active == true
end

function EditMode.OnChange(fn, owner)
    listeners[#listeners + 1] = { fn = fn, owner = owner or Core.name }
end

-- Nur bei einem Wechsel melden: Blizzards Ereignis und der Rückweg über OnShow/OnHide (unten) melden denselben
-- Eintritt; Zuhörer hören ihn einmal.
local last = false

local function Notify(active)
    active = active and true or false
    if active == last then return end
    last = active
    for _, entry in ipairs(listeners) do
        local ok, err = Core.PCallStack(entry.fn, active)
        if not ok then Core.Error(entry.owner, err, "EditMode", nil, Core.TakeErrorStack()) end
    end
end
EditMode.Notify = Notify   -- für Tests

-- Blizzard meldet beides über EventRegistry (EditModeManager: EnterEditMode/ExitEditMode, Shared/
-- EditModeManager.lua im Zweig forever).
local registry = rawget(_G, "EventRegistry")
if type(registry) == "table" and type(registry.RegisterCallback) == "function" then
    registry:RegisterCallback("EditMode.Enter", function() Notify(true) end, EditMode)
    registry:RegisterCallback("EditMode.Exit", function() Notify(false) end, EditMode)
end

-- EC-11 (Spieltest 14.11.2026: ezBars-Teile ohne Rahmen im Bearbeitungsmodus): zweiter Weg über das Fenster selbst –
-- nur HookScript, nach Blizzards eigenem OnShow/OnHide (dort setzt EnterEditMode den Zustand). Fragt danach
-- IsActive, damit ein bloßes Ein- und Ausblenden im gesperrten Zustand nichts meldet.
local hookedManager
local function HookManager()
    local manager = rawget(_G, "EditModeManagerFrame")
    if hookedManager or type(manager) ~= "table" or type(manager.HookScript) ~= "function" then return end
    hookedManager = manager
    manager:HookScript("OnShow", function() Notify(EditMode.IsActive()) end)
    manager:HookScript("OnHide", function() Notify(EditMode.IsActive()) end)
end
EditMode.HookManager = HookManager
HookManager()
ns.On("PLAYER_LOGIN", HookManager)

---------------------------------------------------------------------------
-- Layout des Bearbeitungsmodus (Prüfung aller Module vom 05.12.2026, P3-ezCore-58; Entscheidung „Je Layout“): Ein
-- Layout gilt je Konto oder je Charakter, Blizzard wechselt es mit dem Layout-Menü und bei PLAYER_SPECIALIZATION_CHANGED
-- (Forever-Quelle, Blizzard_EditMode/Shared/EditModeManager.lua: OnEvent liest C_EditMode.GetLayouts() neu; Layouts
-- für Konto und Charakter, Enum.EditModeLayoutType Preset 0, Account 1, Character 2, Override 3). Gelesen wird nur
-- EditModeManagerFrame.layoutInfo (activeLayout, layouts[…].layoutType/layoutName), geschützt; geschrieben und
-- gehookt wird nichts (Leitlinie 5). Ein Override-Layout (vorübergehend, z. B. im Vehikel) zählt nicht – es gilt das
-- aktive gespeicherte Layout darunter.
---------------------------------------------------------------------------

local PRESET, ACCOUNT, CHARACTER = 0, 1, 2

-- Blizzards Liste (nur gelesen): aktive Nummer und layoutInfo.layouts, oder nil
local function ReadLayouts()
    local manager = rawget(_G, "EditModeManagerFrame")
    if type(manager) ~= "table" then return nil end
    local info = rawget(manager, "layoutInfo")
    if type(info) ~= "table" or Core.IsSecret(info) then return nil end
    local layouts = info.layouts
    if type(layouts) ~= "table" or Core.IsSecret(layouts) then return nil end
    return Core.Num(info.activeLayout), layouts
end

-- Schlüssel aus Art, Name und (für Vorlagen) Nummer; nil ohne Schlüssel (Override, fehlender Name oder Charakter)
local function KeyFor(kind, name, index)
    if kind == PRESET then return index and ("0:" .. tostring(index)) or nil end
    if type(name) ~= "string" or name == "" then return nil end
    if kind == ACCOUNT then return "1:" .. name end
    if kind == CHARACTER then
        local char = Core.charKey
        if type(char) ~= "string" or char == "" then return nil end
        return "2:" .. char .. ":" .. name
    end
    return nil
end

local function KeyOf(index, layout)
    if type(layout) ~= "table" then return nil end
    return KeyFor(Core.Num(layout.layoutType), Core.Plain(layout.layoutName), index)
end

function EditMode.LayoutKey()
    local ok, key = pcall(function()
        local index, layouts = ReadLayouts()
        if not index then return nil end
        return KeyOf(index, layouts[index])
    end)
    return ok and key or nil
end

-- Alle Layouts der Liste: { [Nummer] = Schlüssel, kind = { [Nummer] = Art }, name = { [Nummer] = Name }, n = Anzahl }
-- (Lücken für Layouts ohne Schlüssel, etwa Override) oder nil, solange Blizzards Liste fehlt oder ein Konto- bzw.
-- Charakter-Layout noch keinen Schlüssel hat (Charakterschlüssel noch unbekannt) – ein halber Stand zählt nicht.
function EditMode.LayoutKeys()
    local ok, keys = pcall(function()
        local _, layouts = ReadLayouts()
        if not layouts then return nil end
        local out = { kind = {}, name = {}, n = #layouts }
        for i = 1, out.n do
            local layout = layouts[i]
            local kind = type(layout) == "table" and Core.Num(layout.layoutType) or nil
            local key = KeyOf(i, layout)
            if key then
                out[i], out.kind[i], out.name[i] = key, kind, Core.Plain(layout.layoutName)
            elseif kind == ACCOUNT or kind == CHARACTER then
                return nil
            end
        end
        return out
    end)
    return ok and keys or nil
end

-- Neue, kopierte und umbenannte Layouts (Nachbesserung zu P3-ezCore-58): Blizzard legt jedes neue Layout als Kopie an
-- und schaltet meist sofort darauf um (EditModeManager.lua: CreateNewLayoutFromDialog → MakeNewLayout(CopyTable(
-- dialog:GetLayoutInfo()), …) → table.insert und C_EditMode.OnLayoutAdded(…, activateNewLayout, …)); wer in einer
-- Vorlage speichert, muss ein neues Layout anlegen (SaveLayoutChanges → ShowNewLayoutDialog). Umbenennen ändert nur
-- layoutName am selben Platz (RenameLayout). ezCore vergleicht darum die Liste mit dem letzten Stand.
--
-- Kopiervorlage eines neuen Layouts: Blizzards Dialog EditModeLayoutDialog (nur gelesen, rawget) – im Modus
-- „newLayout“ (dialogModeData == modes.newLayout), mit dem Namen des neuen Layouts im Eingabefeld; layoutInfo ist dann
-- die Vorlage (das aktive Layout bei „Neues Layout“ und Speichern in einer Vorlage, das gewählte bei „Layout
-- kopieren“). Passt etwas nicht (etwa beim Einfügen aus einem Text), gilt das bisher aktive Layout.
local function DialogSource(name, old)
    local dialog = rawget(_G, "EditModeLayoutDialog")
    if type(dialog) ~= "table" or Core.IsSecret(dialog) then return nil end
    local modes, data, info = rawget(dialog, "modes"), rawget(dialog, "dialogModeData"), rawget(dialog, "layoutInfo")
    if type(modes) ~= "table" or data == nil or rawget(modes, "newLayout") ~= data or type(info) ~= "table" then return nil end
    local box = rawget(dialog, "LayoutNameEditBox")
    local text = type(box) == "table" and type(box.GetText) == "function" and Core.PlainCall(box.GetText, box) or nil
    if type(name) ~= "string" or text ~= name then return nil end
    local kind, sourceName = Core.Num(info.layoutType), Core.Plain(info.layoutName)
    if kind == PRESET then
        -- Vorlagen zählen nach Nummer: die mit diesem Namen im letzten Stand
        for i = 1, old.n do
            if old.kind[i] == PRESET and old.name[i] == sourceName then return old[i] end
        end
        return nil
    end
    return KeyFor(kind, sourceName)
end

local function Index(keys)
    local set = {}
    for i = 1, keys.n do
        local key = keys[i]
        if key then set[key] = i end
    end
    return set
end

-- Was sich an der Liste seit dem letzten Stand geändert hat, oder nil (nichts, oder ein Stand fehlt):
-- { renamed = { from = alt, to = neu } } – gleich viele Layouts, genau eines fehlt und eines ist neu, am selben Platz;
-- sonst { added = { { key = neu, source = Vorlage | nil } … }, removed = { alt … } }. Vorlage nur, wenn es sie im
-- letzten Stand gab und sie nicht das neue Layout selbst ist.
function EditMode.LayoutDiff(old, new, before)
    if type(old) ~= "table" or type(new) ~= "table" then return nil end
    local oldSet, newSet = Index(old), Index(new)
    local added, addedName, removed = {}, {}, {}
    for i = 1, new.n do
        local key = new[i]
        if key and not oldSet[key] then
            local n = #added + 1
            added[n] = key
            addedName[n] = new.name[i]
        end
    end
    for i = 1, old.n do
        local key = old[i]
        if key and not newSet[key] then removed[#removed + 1] = key end
    end
    if #added == 0 and #removed == 0 then return nil end
    if #added == 1 and #removed == 1 and old.n == new.n and oldSet[removed[1]] == newSet[added[1]]
        and removed[1]:sub(1, 2) == added[1]:sub(1, 2) then
        return { renamed = { from = removed[1], to = added[1] } }
    end
    local changes = { added = {}, removed = removed }
    for i, key in ipairs(added) do
        local ok, source = pcall(DialogSource, addedName[i], old)
        if not ok or not (source and oldSet[source]) then source = nil end
        if not source and type(before) == "string" and oldSet[before] then source = before end
        if source == key then source = nil end
        changes.added[#changes.added + 1] = { key = key, source = source }
    end
    return changes
end

-- Ausgangsstand „kein Layout bekannt“: Beim Anmelden setzt Mover die Teile, bevor Blizzard die Layouts kennt
-- (EDIT_MODE_LAYOUTS_UPDATED kommt danach); das erste bekannte Layout zählt darum als Wechsel. lastKeys: die Liste
-- beim letzten Blick (nil = unbekannt; der erste Blick vergleicht nichts).
local layoutListeners, lastLayout, lastKeys = {}, false, nil

function EditMode.OnLayoutChange(fn, owner)
    layoutListeners[#layoutListeners + 1] = { fn = fn, owner = owner or Core.name }
end

-- → true, wenn sich das Layout oder die Liste seit dem letzten Blick geändert hat (die Zuhörer haben es dann gehört:
-- fn(neu, alt, änderungen); änderungen aus EditMode.LayoutDiff oder nil)
function EditMode.CheckLayout()
    local now = EditMode.LayoutKey() or false
    local keys = EditMode.LayoutKeys()
    local before = lastLayout
    local ok, changes = Core.PCallStack(EditMode.LayoutDiff, lastKeys, keys, before)
    if not ok then
        Core.Error(Core.name, changes, "EditMode.LayoutDiff", nil, Core.TakeErrorStack())
        changes = nil
    end
    if keys then lastKeys = keys end
    if now == before and not changes then return false end
    lastLayout = now
    for _, entry in ipairs(layoutListeners) do
        local okFn, err = Core.PCallStack(entry.fn, now, before, changes)
        if not okFn then Core.Error(entry.owner, err, "EditMode.OnLayoutChange", nil, Core.TakeErrorStack()) end
    end
    return true
end

-- Für Tests: Ausgangsstand setzen (Schlüssel oder false; die Liste gilt danach als unbekannt)
function EditMode.ResetLayout(key) lastLayout, lastKeys = key or false, nil end

-- Einen Frame nach Blizzards eigenem Zuhörer (der liest das Layout bei diesen Ereignissen neu)
local queued = false
local function CheckSoon()
    if queued then return end
    queued = true
    local after = C_Timer and C_Timer.After
    local function Run()
        queued = false
        local ok, err = Core.PCallStack(EditMode.CheckLayout)
        if not ok then Core.Error(Core.name, err, "EditMode.CheckLayout", nil, Core.TakeErrorStack()) end
    end
    if type(after) == "function" then after(0, Run) else Run() end
end
EditMode.CheckSoon = CheckSoon

for _, event in ipairs({ "EDIT_MODE_LAYOUTS_UPDATED", "PLAYER_SPECIALIZATION_CHANGED", "ACTIVE_TALENT_GROUP_CHANGED",
    "PLAYER_ENTERING_WORLD" }) do
    ns.On(event, CheckSoon)
end
EditMode.OnChange(function(active) if not active then CheckSoon() end end, Core.name)

-- Umbenennen (Nachbesserung zu P3-ezCore-58, Review der Runde 2): Blizzards RenameLayout ändert layoutName am selben
-- Platz und ruft nur SaveLayouts auf; das meldet „EditMode.SavedLayouts“ über EventRegistry (EditModeManager.lua:
-- SaveLayouts), ein EDIT_MODE_LAYOUTS_UPDATED ist dafür nicht belegt. Ohne diesen Zuhörer gälte im umbenannten Layout
-- bis zum Verlassen des Bearbeitungsmodus die gemeinsame Lage. Nur zugehört (wie EditMode.Enter/Exit oben).
-- SaveLayouts läuft auch in MakeNewLayout (nach table.insert) und DeleteLayout (nach table.remove): Dort ist die Liste
-- schon geändert, Blizzards aktive Nummer aber erst mit EDIT_MODE_LAYOUTS_UPDATED nach C_EditMode.OnLayoutAdded bzw.
-- OnLayoutDeleted – sie könnte kurz auf ein anderes Layout zeigen. Diese Meldung zählt darum nur, wenn gleich viele
-- Layouts wie beim letzten Blick in der Liste stehen (Umbenennen, Speichern); neue und gelöschte meldet das Ereignis.
local function SameCount()
    if not lastKeys then return true end
    local keys = EditMode.LayoutKeys()
    return keys ~= nil and keys.n == lastKeys.n
end

-- Zuhörer auf Blizzards Speichern (Review der Folgepunkte vom 15.12.2026: Mover nimmt danach den gespeicherten Stand als
-- Stand zum Verwerfen). Blizzards SaveLayouts sichert alle Layouts (C_EditMode.SaveLayouts(self.layoutInfo)) und meldet
-- erst danach; beim Anlegen setzt MakeNewLayout vorher die Änderungen zurück, statt sie zu speichern – darum nur bei
-- gleich vielen Layouts (SameCount).
local savedListeners = {}

function EditMode.OnSaved(fn, owner)
    savedListeners[#savedListeners + 1] = { fn = fn, owner = owner or Core.name }
end

-- Blizzards „EditMode.SavedLayouts“ (offen für Tests)
function EditMode.OnSavedLayouts()
    local ok, same = pcall(SameCount)
    if not (ok and same) then return end
    for _, entry in ipairs(savedListeners) do
        local okFn, err = Core.PCallStack(entry.fn)
        if not okFn then Core.Error(entry.owner, err, "EditMode.OnSaved", nil, Core.TakeErrorStack()) end
    end
    CheckSoon()
end

if type(registry) == "table" and type(registry.RegisterCallback) == "function" then
    registry:RegisterCallback("EditMode.SavedLayouts", function() EditMode.OnSavedLayouts() end, EditMode)
end

-- Spielprüfung „/ez debug pruefe layout“ (Entwicklerwerkzeug, Ausgabe deutsch): welches Layout gilt, ob Blizzards
-- eigene Zahl übereinstimmt, und wie viele ez-Teile hier eine eigene Lage haben. Nur lesen. Angemeldet beim Anmelden
-- (Werkzeuge/Diagnose.lua lädt nach dieser Datei).
ns.On("PLAYER_LOGIN", function()
    local debug = Core.Debug
    if not (debug and debug.AddCheck) then return end
    debug.AddCheck("layout", {
        owner = Core.name, combat = true,
        title = "Bearbeitungsmodus: aktives Layout und Lagen der ez-Teile je Layout",
        run = function(out)
            out("Schlüssel des Layouts", EditMode.LayoutKey() or "keiner (gemeinsame Lage)")
            local api = rawget(_G, "C_EditMode")
            local ok, layouts = pcall(function() return api and api.GetLayouts and api.GetLayouts() end)
            out("Blizzard: aktives Layout (C_EditMode.GetLayouts)", ok and type(layouts) == "table" and layouts.activeLayout or "nicht lesbar")
            local info = rawget(_G, "C_SpecializationInfo")
            local okSpec, spec = pcall(function() return info and info.GetSpecialization and info.GetSpecialization() end)
            out("Spezialisierung (C_SpecializationInfo.GetSpecialization)", okSpec and spec or "nicht lesbar")
            local okGroup, group = pcall(function() return info and info.GetActiveSpecGroup and info.GetActiveSpecGroup() end)
            out("Talentgruppe (C_SpecializationInfo.GetActiveSpecGroup)", okGroup and group or "nicht lesbar")
            local mover = Core.Mover
            if mover and mover.LayoutCount then out("ez-Teile mit eigener Lage in diesem Layout", mover.LayoutCount()) end
        end,
    })
end)
