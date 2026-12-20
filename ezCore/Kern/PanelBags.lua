local ADDON, ns = ...
local Core = ezCore

--[[
    Taschen nie aus Addon-Code öffnen oder schließen (Spielbefund vom 14.12.2026, Paket „Taschenklick“, nachgebessert
    nach dem Review vom selben Tag): Core.OpenPanel("bags") und Core.OpenPanel("reagentBag") rufen mit dem Schutz keine
    von Blizzards Taschen-Funktionen mehr. Öffnen, Umschalten und Schließen geben false, "taint" und – ohne quiet – den
    Hinweis, die Taschen selbst zu öffnen bzw. zu schließen (Taste für „Alle Taschen öffnen“, meist B). Ist schon alles so,
    wie gewünscht (offen bzw. zu), geben sie true, ohne etwas zu rufen. Schalter „Taschen nur selbst öffnen (schützt den Rechtsklick auf Gegenstände)“
    (ezCoreDB.comfort.bagGuard, ab Werk an) unter ezCollection » Erweitert; aus: ezCore ruft Blizzards Funktionen wie früher.

    Befund: „[ADDON_ACTION_FORBIDDEN] AddOn 'ezCore' hat versucht die geschützte Funktion 'UseContainerItem()'
    aufzurufen“ beim Rechtsklick auf ein Rezept in der Tasche (Stapel: ContainerFrame.lua:1611 ← 1696 ← OnClick 1683).
    Ursache laut Blizzards Forever-Quelle (Gethe/wow-ui-source, Zweig forever, Build 1.60.1.71309):
      - Blizzards Taschenplätze sind gepoolte Knöpfe: ContainerFrame_GenerateFrame (Mainline/ContainerFrame.lua:1295)
        → frame:UpdateItemSlots (1058) → AcquireNewItemButton (1046) → itemButtonPool:Acquire. Fehlt ein Knopf, legt
        der Vorrat ihn in der laufenden Ausführung an (Blizzard_SharedXMLBase/Pools.lua:41–69 Acquire → CallCreate,
        545–549 CreateFrame mit der Vorlage ContainerFrameItemButtonTemplate). Die Vorlage mischt ihre Methoden mit einem
        gewöhnlichen mixin ein (Mainline/ContainerFrame.xml:77), nicht mit secureMixin (Blizzard_SharedXML/UI.xsd:552–553;
        SecureMixin in Blizzard_SharedXMLBase/Mixin.lua:23–36 läuft gar nicht erst, wenn die Ausführung verunreinigt
        ist). Läuft das Anlegen verunreinigt, sind GetBagID, OnClick usw. am neuen Knopf verunreinigt – bis /reload,
        denn der Vorrat gibt Knöpfe nie wieder her.
      - Der Rechtsklick liest genau diese Felder: ContainerFrameItemButtonMixin:OnClick (1683, method="OnClick") →
        ContainerFrameItemButton_OnClick (1503) → self:GetBagID() in 1553, 1605 und 1611 → C_Container.UseContainerItem.
        Benutzt der Klick den Gegenstand (Rezept lernen, Trank, Ruhestein), sperrt Blizzard den Aufruf und nennt das
        Addon, das den gelesenen Wert geschrieben hat.
      - Auch ein Öffnen, das nur vorhandene Knöpfe wiederverwendet, ist nicht harmlos (Review vom 14.12.2026): Jeder
        Aufbau schreibt Blizzards Zustand, den der nächste sichere Aufbau als Erstes liest. ContainerFrame_GenerateFrame
        ruft ContainerFrameSettingsManager:CheckBagSetup() (1296), das bagSetupDirty liest (2568) und immer neu schreibt
        (2576). Aus Addon-Code geschrieben, liest Blizzards eigenes Öffnen (Taste B, Händler, Post, Bank) den Wert danach
        verunreinigt, und der ganze Rest läuft verunreinigt – samt UpdateItemSlots → Acquire → CreateFrame für die Knöpfe
        einer neuen, größeren Tasche. Sicher zurückgeschrieben wird das Feld nur beim Wechsel der Einstellung (2480) und
        bei BAG_CONTAINER_UPDATE mit zusammengefasster Tasche (2503–2504); mit einzelnen Taschen bleibt es bis /reload
        verunreinigt und schreibt sich bei jedem Aufbau verunreinigt neu.
      - Schließen schreibt ebenso: CloseAllBags setzt die dateilokale Variable FRAME_THAT_OPENED_BAGS (30, 2292), die
        OpenAllBags(frame) von Händler, Bank und Post vor dem Aufbau liest (2166); OpenAllBags(frame) schreibt sie selbst
        (2167). Jedes Hide läuft durch ContainerFrame_OnHide (785–811: CancelRefresh schreibt self.refresh, CloseTutorial
        self.helpTipSystem, dazu bagsShown), und self.refresh liest der nächste Aufbau in Update → AddItemsForRefresh
        (1162–1187). Blizzards IsBagOpen und CloseBag legen über ContainerFrameUtil_GetShownFrameForID (2416) die Liste der
        Taschenrahmen (2346–2373) im Code des Aufrufers an, wenn sie gerade ungültig ist (nach 2491, 2498, 3088); auf
        diese Liste stützt sich jedes Öffnen (ContainerFrame_GetOpenFrame, 436–450).
      - Aus Addon-Code öffnete und schloss nur ezCore (Kern/Panels.lua: bags → OpenAllBags/ToggleAllBags/CloseAllBags,
        reagentbag → OpenBag/CloseBag). Aufrufer: ezPanels Taschen-Baustein (Klick), ezBag beim Handeln, an der Gildenbank
        und für den Abschnitt Reagenzientasche.

    So bleibt es taint-sicher (Leitlinie 5): Mit dem Schutz ruft ezCore keine von Blizzards Taschen-Funktionen und kein
    Hide an Blizzards Taschenrahmen; ob eine Tasche offen ist, liest es selbst (BagOpen: IsShown und MatchesBagID der
    Rahmen in Blizzards Reihenfolge, ohne Blizzards Liste der Taschenrahmen). Blizzards Taschen öffnet und schließt der
    Spieler (sicherer Tastendruck oder Klick). Ein Hook (hooksecurefunc an ContainerFrame_GenerateFrame) zählt nur
    Blizzards Aufbauten und merkt, ob Blizzards Zustand dabei verunreinigt war – für den Prüfschritt „taschenklick“.

      Core.Panels.BagGuardActive()       → Schutz aktiv? (Schalter an und Blizzards Taschen geladen)
      Core.Panels.HookBagFrames()        → true, wenn der Hook steht (Merker; beim Laden und nach PLAYER_LOGIN)
      Core.Panels.ResetBagHook()         → nur für Tests: Merker zurück, der nächste HookBagFrames hängt neu ein
      Core.Panels.BagFrames()            → Blizzards Taschenrahmen (zusammengefasste Tasche, ContainerFrame1 … N)
      Core.Panels.BagButtons(frame)      → Kopie der Plätze, die Blizzard dem Rahmen zuletzt gegeben hat (frame.Items)
      Core.Panels.BagPoolButtons(frame)  → alle Plätze im Vorrat des Rahmens, belegte und freie (seine Kinder)
      Core.Panels.BagCapacity(frame)     → so viele Plätze hat der Vorrat (0, wenn nie geöffnet)
      Core.Panels.BagOpen(id)            → ist diese Tasche offen? (wie IsBagOpen, ohne Blizzards Liste)
      Core.Panels.AnyBagOpen()           → ist irgendeine Tasche offen?
      Core.Panels.BagsBlocked(name, mode, arg) → true, wenn der Schutz diesen Aufruf ablehnt (ohne Nebenwirkung)
      Core.Panels.BagGuard(name, mode, arg)    → nil (Schutz greift nicht) | true (nichts zu tun) | false, "taint"
      Core.Panels.BagState()             → { { key, secure, by } … }: issecurevariable an Blizzards Taschenzustand
      Core.Panels.BagsWay()              → der Weg „Taste N“ für „Alle Taschen öffnen“ (ohne Taste: Rucksack in der Leiste)
      Core.Panels.BagsHint()             → Text des Hinweises (mit Blizzards Taste für „Alle Taschen öffnen“)
      Core.Panels.BagStats()             → { hooked, generated, taintedBuilds, taintedBy, refused, last }
      Core.Panels.AddBagSettings(page)   → der Schalter (ezCollection » Erweitert)
    Den Weg „Taste N“ liefert Core.Panels.KeyWay (Kern/Panels.lua).
]]

local Panels = Core.Panels
if type(Panels) ~= "table" then return end

Core.OwnDefaults("comfort", { bagGuard = true })

local stats = { generated = 0, taintedBuilds = 0, refused = 0 }
local hooked = false   -- hooksecurefunc an ContainerFrame_GenerateFrame ist gelungen (Merker, kein Vergleich der Funktion)

local function G(name) return rawget(_G, name) end

local function Shown(frame)
    return type(frame) == "table" and Core.Call(frame.IsShown, frame) == true
end

-- Plätze, die Blizzard dem Rahmen bei seinem letzten Aufbau gegeben hat (ClearItems legt frame.Items neu an,
-- AcquireNewItemButton hängt an). Nur gelesen. → Liste (Kopie)
function Panels.BagButtons(frame)
    local items = Core.Peek(frame, "Items")
    local out = {}
    if type(items) ~= "table" or Core.IsSecret(items) then return out end
    for i = 1, #items do
        local button = items[i]
        if type(button) == "table" then out[#out + 1] = button end
    end
    return out
end

local function Children(frame)
    local fn = Core.Peek(frame, "GetChildren")
    if type(fn) ~= "function" then return {} end
    local ok, list = pcall(function() return { fn(frame) } end)
    return ok and list or {}
end

-- Alle Plätze im Vorrat, auch die freien: Blizzards Vorrat legt sie mit dem Taschenrahmen als Eltern an und nennt nur
-- belegte (Pools.lua:546–550 CreateFrame(…, parent, …); Pool_HideAndClearAnchors 519–522 lässt den Eltern stehen).
-- Kinder mit GetSlotAndBagID (ContainerFrameItemButtonMixin, ContainerFrame.lua:1849). Nur gelesen. → Liste
function Panels.BagPoolButtons(frame)
    local out = {}
    for _, child in ipairs(Children(frame)) do
        if type(child) == "table" and not Core.IsSecret(child) and type(Core.Peek(child, "GetSlotAndBagID")) == "function" then
            out[#out + 1] = child
        end
    end
    return out
end

-- Blizzards Taschenrahmen in der Reihenfolge ihres Aufzählers: im zusammengefassten Modus zuerst die zusammengefasste
-- Tasche, dann ContainerFrameContainer.ContainerFrames[1 … NUM_CONTAINER_FRAMES] (ContainerFrame.lua:2335–2359).
local function Order(combined)
    local list = {}
    local combinedFrame = G("ContainerFrameCombinedBags")
    if combined and type(combinedFrame) == "table" then list[#list + 1] = combinedFrame end
    local frames = Core.Peek(G("ContainerFrameContainer"), "ContainerFrames")
    local count = Core.Num(G("NUM_CONTAINER_FRAMES")) or 0
    if type(frames) == "table" and not Core.IsSecret(frames) then
        for i = 1, count do
            local frame = Core.Peek(frames, i)
            if type(frame) == "table" then list[#list + 1] = frame end
        end
    end
    return list
end

-- Alle Taschenrahmen (für Prüfschritt und Taint-Suche): zusammengefasste Tasche und ContainerFrame1 … N.
function Panels.BagFrames()
    local list = Order(true)
    if #list == 0 then
        local combinedFrame = G("ContainerFrameCombinedBags")
        if type(combinedFrame) == "table" then list[#list + 1] = combinedFrame end
        for i = 1, (Core.Num(G("NUM_CONTAINER_FRAMES")) or 13) do
            local frame = G("ContainerFrame" .. i)
            if type(frame) == "table" then list[#list + 1] = frame end
        end
    end
    return list
end

function Panels.BagCapacity(frame)
    local pool = #Panels.BagPoolButtons(frame)
    local used = #Panels.BagButtons(frame)
    return pool > used and pool or used
end

local function Manager() return G("ContainerFrameSettingsManager") end

local function Secure(tbl, key)
    local check = G("issecurevariable")
    if type(check) ~= "function" or type(tbl) ~= "table" then return nil end
    local ok, secure, by = pcall(check, tbl, key)
    if not ok then return nil end
    return secure ~= false, by
end

-- Blizzards Taschenzustand, den jeder Aufbau liest (Kopf): ContainerFrameSettingsManager.bagSetupDirty (CheckBagSetup,
-- ContainerFrame.lua:2567–2577) und bagsShown (GetBagsShown, 2615–2633). → { { key, secure, by } … } (secure nil: nicht
-- lesbar). FRAME_THAT_OPENED_BAGS und die Liste der Taschenrahmen sind dateilokal – issecurevariable erreicht sie nicht.
Panels.BAG_STATE_KEYS = { "bagSetupDirty", "bagsShown" }
function Panels.BagState()
    local out, manager = {}, Manager()
    for _, key in ipairs(Panels.BAG_STATE_KEYS) do
        local secure, by = Secure(manager, key)
        out[#out + 1] = { key = key, secure = secure, by = by }
    end
    return out
end

-- Nach Blizzards Aufbau eines Taschenrahmens (Hook): zählen und merken, ob Blizzards Zustand dabei verunreinigt war.
-- Läuft in ezCores Ausführung hinter Blizzards Aufruf; liest nur.
local function OnGenerated(frame)
    if type(frame) ~= "table" then return end
    stats.generated = stats.generated + 1
    local secure, by = Secure(Manager(), "bagSetupDirty")
    if secure == false then
        stats.taintedBuilds = stats.taintedBuilds + 1
        stats.taintedBy = type(by) == "string" and by ~= "" and by or "?"
    end
end
Panels.OnBagGenerated = OnGenerated   -- für Tests

-- Hook an Blizzards ContainerFrame_GenerateFrame (hooksecurefunc: Blizzards Aufruf bleibt sicher), einmal. Hookt ein
-- anderes Addon danach dieselbe Funktion, hängt Blizzards Kette weiter an ezCores Haken; der Merker bleibt.
function Panels.HookBagFrames()
    if hooked then return true end
    if type(G("ContainerFrame_GenerateFrame")) ~= "function" or type(G("hooksecurefunc")) ~= "function" then return false end
    local ok = pcall(hooksecurefunc, "ContainerFrame_GenerateFrame", function(frame)
        Core.Try(ADDON, "PanelBags", OnGenerated, frame)
    end)
    hooked = ok and true or false
    return hooked
end

-- Nur für Tests: die Testumgebung ersetzt ContainerFrame_GenerateFrame; der nächste HookBagFrames hängt neu ein.
function Panels.ResetBagHook()
    hooked = false
end

-- Aktiv, solange der Schalter an ist und Blizzards Taschen geladen sind (sonst gibt es nichts zu schützen, etwa in
-- Testumgebungen ohne Blizzards Taschen). Hängt nicht am Hook: Der zählt nur.
function Panels.BagGuardActive()
    if type(G("ContainerFrame_GenerateFrame")) ~= "function" then return false end
    local own = Core.OwnSettings("comfort")
    return not (type(own) == "table" and own.bagGuard == false)
end

---------------------------------------------------------------------------
-- Ist eine Tasche offen? (nur lesen: IsShown und MatchesBagID der Rahmen, nie Blizzards Aufzähler)
---------------------------------------------------------------------------

local function UsingCombined(id)
    local manager = Manager()
    if type(manager) ~= "table" then return false end
    return Core.Call(manager.IsUsingCombinedBags, manager, id) == true
end

local function NumBagSlots() return Core.Num(G("NUM_BAG_FRAMES")) or Core.NumBagSlots() end
local function TotalBagFrames() return Core.Num(G("NUM_TOTAL_BAG_FRAMES")) or (NumBagSlots() + 1) end

local function Matches(frame, id)
    return Core.Call(frame.MatchesBagID, frame, id) == true
end

local function BagIndex(key)
    local enum = G("Enum")
    local index = type(enum) == "table" and enum.BagIndex or nil
    return type(index) == "table" and Core.Num(index[key]) or nil
end

-- Wie Blizzards IsBagOpen (ContainerFrame.lua:368–376 mit ContainerFrameCombinedBagsMixin:IsBagOpen 2908–2914 und
-- ContainerFrameUtil_GetShownFrameForID 2416–2422), aber ohne dessen Aufzähler.
function Panels.BagOpen(id)
    if Core.Num(id) == nil then return false end
    local combinedFrame = G("ContainerFrameCombinedBags")
    if Shown(combinedFrame) and id <= NumBagSlots() then return true end
    for _, frame in ipairs(Order(UsingCombined())) do
        if Shown(frame) and Matches(frame, id) then return true end
    end
    return false
end

-- Wie Blizzards IsAnyBagOpen (2235–2238 über CheckIsBagOpen_Internal 2219–2233): Rucksack bis NUM_TOTAL_BAG_FRAMES,
-- dazu der Schlüsselbund.
function Panels.AnyBagOpen()
    for id = 0, TotalBagFrames() do
        if Panels.BagOpen(id) then return true end
    end
    local keyring = BagIndex("Keyring")
    return keyring ~= nil and Panels.BagOpen(keyring)
end

-- Die Reagenzientasche, wenn eine angelegt ist (Enum.BagIndex.ReagentBag mit Plätzen), sonst nil.
local function ReagentBag()
    local id = BagIndex("ReagentBag")
    if not id or type(C_Container) ~= "table" then return nil end
    local n = Core.Num(Core.Call(C_Container.GetContainerNumSlots, id))
    if not n or n <= 0 then return nil end
    return id
end

---------------------------------------------------------------------------
-- Schutz: was ezCore mit einem Aufruf von Core.OpenPanel("bags" | "reagentBag") macht
---------------------------------------------------------------------------

-- → nil (Schutz greift nicht: ezCore ruft wie sonst) | "done" (schon so, wie gewünscht: nichts rufen) | "refuse"
local function Decide(name, mode, arg)
    if not Panels.BagGuardActive() then return nil end
    name = type(name) == "string" and name:lower() or ""
    local open
    if name == "bags" then
        open = Panels.AnyBagOpen()
        -- Mit Fenster schließt Blizzards CloseAllBags(frame) nur, was dieses Fenster geöffnet hat (2282–2289); mit dem
        -- Schutz öffnet ezCollection nie mit einem Fenster – also ist nichts zu schließen. Gilt nur ab /reload: Wird der
        -- Schalter erst während der Sitzung eingeschaltet, bleibt ein Fenster, mit dem ezCore vorher geöffnet hat (Handel,
        -- Gildenbank), als Öffner gemerkt (FRAME_THAT_OPENED_BAGS, bis zu Blizzards nächstem CloseAllBags ohne Fenster),
        -- und die Taschen bleiben danach offen – sie zu schließen hieße, sie aus Addon-Code zu schließen (Kopf). Der
        -- Tooltip des Schalters sagt: ganz wirksam erst nach /reload (Review vom 14.12.2026, P1-Taint-R2-3)
        if mode == "close" and arg ~= nil then return "done" end
    elseif name == "reagentbag" then
        local id = ReagentBag()
        if not id then return nil end   -- keine Reagenzientasche: Core.OpenPanel sagt "missing", ohne etwas zu rufen
        open = Panels.BagOpen(id)
    else
        return nil
    end
    if mode == "open" and open then return "done" end
    if mode == "close" and not open then return "done" end
    return "refuse"
end

function Panels.BagsBlocked(name, mode, arg)
    return Decide(name, mode or "open", arg) == "refuse"
end

-- Für Core.OpenPanel. → nil | true | false, "taint" (den Hinweis gibt Core.OpenPanel ohne quiet)
function Panels.BagGuard(name, mode, arg)
    mode = mode or "open"
    local what = Decide(name, mode, arg)
    if what == nil then return nil end
    if what == "done" then return true end
    stats.refused = stats.refused + 1
    stats.last = { name = type(name) == "string" and name:lower() or tostring(name), mode = mode,
        t = Core.Now and Core.Now() or nil }
    return false, "taint"
end

function Panels.BagStats()
    return { hooked = hooked, generated = stats.generated, taintedBuilds = stats.taintedBuilds,
        taintedBy = stats.taintedBy, refused = stats.refused, last = stats.last }
end

-- Wie der Spieler die Taschen selbst öffnet: „Taste N“ aus Blizzards Belegung „Alle Taschen öffnen“, ohne Taste der
-- Rucksack in der Taschenleiste. Für den Hinweis im Chat und ezPanels Tooltip am Taschen-Knopf. → Text
function Panels.BagsWay()
    return Panels.KeyWay("OPENALLBAGS") or Core.L.PANEL_BAGS_NOKEY
end

function Panels.BagsHint()
    return Core.L.PANEL_BAGS_SELF:format(Panels.BagsWay())
end

-- Schalter „Taschen nur selbst öffnen (schützt den Rechtsklick auf Gegenstände)“ (Leitlinie 3 und 7): ezCollection » Erweitert.
function Panels.AddBagSettings(page)
    if type(page) ~= "table" or type(page.OwnCheckbox) ~= "function" then return nil end
    return page:OwnCheckbox("comfort", "bagGuard")
end

Panels.HookBagFrames()
ns.On("PLAYER_LOGIN", function() Panels.HookBagFrames() end)
