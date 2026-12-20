local _, ns = ...
local L = ns.L

--[[
    Taschen (Titan Bag): freie oder belegte Plätze der normalen Taschen.
    Spezialtaschen (Köcher, Kräuter-, Seelentaschen …) zählen getrennt, weil
    dort nicht jeder Gegenstand hineinpasst. Erkennung: ezCore.BagKind (die
    Familie am Platz, sonst der Taschengegenstand).
    Verbesserungen: richtige Farben auch im Modus „frei“, eine Prüfung pro
    Taschen-Update (BAG_UPDATE_DELAYED), Warnung bei vollen Taschen, Plätze der
    anderen Charaktere.
    ezBag: Klick öffnet die (von ezBag gruppierte) Originaltasche; ist ezBag
    da, gibt es seine Einstellungen im Menü und den letzten Bankbesuch im Tooltip.
    Linksklick (seit 15.12.2026): ein sicherer Klick auf Blizzards Rucksack-Knopf
    (Abschnitt „Sicherer Klick“ unten) – Blizzards eigener Klick öffnet und
    schließt, taint-sicher, auch mit ezCores Schutz „Taschen nur selbst öffnen“.
    Nur ohne ihn (im Kampf, ohne Blizzards Rucksack-Knopf) geht der Klick wie
    vorher an ezCore.TogglePanel: mit dem Schutz (ab Werk an, seit 14.12.2026)
    öffnet er nichts, ezCore nennt im Chat die Taste für „Alle Taschen öffnen“,
    der Tooltip ebenso (BAGS_HINT_SELF); im Kampf öffnet nichts (block.CombatHint, BAGS_HINT_KEY).
    Nur die freien (bzw. belegten) Plätze, kein „frei/gesamt“ mehr – Text über
    ezCore.FreeSpaceText wie in ezBag (Auftrag des Nutzers vom 23.11.2026, für
    ezPanel: „Ja, überall (Empfohlen)“).
    Gezählt wird wie in ezCore, ezBag und Blizzards Rucksack: „frei“ sind nur die Plätze der normalen Taschen 0 bis
    NumBagSlots, die Summen kommen aus ezCore.BagSpace() – Leiste, „Taschen voll!“, „nur noch n frei“ und die Zeile der
    Twinks (ezCore.BagSpaceOf) nennen dieselbe Zahl. Die Reagenzientasche nimmt nur Handwerksmaterial (Forever:
    GlobalStrings.csv 71309, ERR_REAGENTBAG_ITEM_TYPE) und hat im Tooltip eine eigene Zeile (ezCore.BagKind = "reagent");
    steckt im Reagenzien-Platz eine Berufstasche oder ein Köcher, zählt sie wie bisher als Spezialtasche
    (P3-ezPanel-01 und -03; Entscheidung „Nein, eigene Zeile“).
]]

local block = ns.RegisterBlock({
    id = "bags",
    command = "taschen",
    name = L.BAGS_NAME,
    label = L.BAGS_LABEL,
    icon = "Interface\\Icons\\INV_Misc_Bag_08",
    events = { "BAG_UPDATE_DELAYED", "BAG_CONTAINER_UPDATE", "PLAYER_ENTERING_WORLD" },
    colorable = true,
    defaults = {
        enabled = true, zone = "left", order = 40,
        mode = "free",         -- free | used
        special = false,       -- Spezialtaschen mitzählen
        alert = true,
    },
    -- Der Tooltip sagt, was der Linksklick gerade tut (Leitlinie 3): außerhalb des Kampfes Blizzards Rucksack-Knopf über
    -- den sicheren Klick (dazu Blizzards Umschalt-Klick für alle Taschen); im Kampf öffnet nichts; ohne den sicheren Klick
    -- und mit ezCores Schutz „Taschen nur selbst öffnen (taint-sicher)“ öffnet er nichts, ezCore nennt im Chat den Weg
    -- (Kern/PanelBags.lua) – der Tooltip ebenso, mit derselben Taste
    hints = function(def)
        local P = ezCore.Panels
        local way = type(P) == "table" and type(P.BagsWay) == "function" and P.BagsWay() or nil
        if ns.InCombat() and def and type(def.CombatHint) == "function" then
            return { def.CombatHint(), way and L.BAGS_HINT_KEY:format(way) or nil }
        end
        if def and type(def.SecureClickReady) == "function" and def.SecureClickReady() then
            local lines = { L.BAGS_HINT_SECURE }
            local mods = def.AllBagsModifier()
            if mods then lines[2] = ezCore.ClickText("left", mods, L.BAGS_HINT_ALL) end
            return lines
        end
        if type(P) == "table" and type(P.BagGuardActive) == "function" and P.BagGuardActive() and way then
            return { L.BAGS_HINT_SELF:format(way) }
        end
        return { L.BAGS_HINT_LEFT }
    end,
})

-- Getragene Taschen samt Reagenzientasche (ezCore.Inventory.CarriedBags); der Schlüsselbund zählt nicht als Platz.
local function BagRange()
    local keyring = Enum.BagIndex and Enum.BagIndex.Keyring
    local list = {}
    for _, bag in ipairs((ezCore.Inventory.CarriedBags())) do
        if bag ~= keyring then list[#list + 1] = bag end
    end
    return list
end

local function BagName(bag)
    if bag == 0 then return BACKPACK_TOOLTIP or L.BAGS_BACKPACK end
    local name = C_Container.GetBagName and C_Container.GetBagName(bag) or (GetBagName and GetBagName(bag))
    return name or ("#" .. bag)
end

-- Summen aus ezCore.BagSpace() (normale Taschen 0..NumBagSlots: frei/gesamt, Spezialtaschen getrennt); dazu je Tasche
-- eine Zeile für den Tooltip (V-083) und der Platz hinter NumBagSlots (Reagenzien-Platz), den BagSpace nicht kennt:
-- eine Reagenzientasche als reagentFree/reagentTotal, eine Berufstasche oder ein Köcher dort als Spezialtasche.
local function Read()
    local free, total, specialFree, specialTotal = ezCore.BagSpace()
    local data = { free = ns.Num(free) or 0, total = ns.Num(total) or 0, bags = {},
        specialFree = ns.Num(specialFree) or 0, specialTotal = ns.Num(specialTotal) or 0, reagentFree = 0, reagentTotal = 0 }
    local last = ezCore.NumBagSlots()
    for _, bag in ipairs(BagRange()) do
        local slots = ns.Num(C_Container.GetContainerNumSlots(bag)) or 0
        if slots > 0 then
            local bagFree = ns.Num((C_Container.GetContainerNumFreeSlots(bag))) or 0
            local kind = ezCore.BagKind(bag)
            local reagent = kind == "reagent" and bag > last
            local special = kind ~= nil and not reagent   -- wie ezCore.BagSpace: jede Art außer der normalen Tasche
            table.insert(data.bags, { bag = bag, name = BagName(bag), free = bagFree, total = slots, special = special,
                reagent = reagent })
            if bag > last then
                if reagent then
                    data.reagentFree, data.reagentTotal = data.reagentFree + bagFree, data.reagentTotal + slots
                elseif special then
                    data.specialFree, data.specialTotal = data.specialFree + bagFree, data.specialTotal + slots
                end
            end
        end
    end
    return data
end
block.Read = Read   -- für die Prüfungen (P3-ezPanel-01/-03)

local alerted = false

-- Freie/alle Plätze je Charakter (bagFree, bagTotal) schreibt ezCore beim Erfassen der Taschen.

local function Check(data)
    if not block.cfg.alert then return end
    if data.total > 0 and data.free == 0 then
        if not alerted then
            alerted = true
            ezCore.ErrorMessage(L.BAGS_FULL, "warn")   -- Rolle statt Farbzahlen (T18-23)
        end
    else
        alerted = false
    end
end

---------------------------------------------------------------------------
-- Sicherer Klick auf Blizzards Rucksack-Knopf (15.12.2026; Rest (4) des Pakets „Taschenklick“ vom 14.12.2026)
---------------------------------------------------------------------------

--[[
    Warum: Öffnet oder schließt Addon-Code Blizzards Taschen, laufen sie bis /reload verunreinigt (ezCore,
    Kern/PanelBags.lua; docs/blizzard-regeln.md, T25) – darum öffnet ezCore.TogglePanel("bags") mit dem Schutz nichts.
    Ein sicherer Knopf (Blizzards SecureActionButtonTemplate über ezCores Dienst Core.SecureButton) mit
    "*type1" = "click" und "*clickbutton1" = MainMenuBarBackpackButton drückt beim Linksklick Blizzards Rucksack-Knopf in
    Blizzards eigenem Code (SECURE_ACTIONS.click → delegate:Click, Blizzard_FrameXML/SecureTemplates.lua:557–564 im
    Forever-Stand b71427). Der Rucksack-Knopf tut dann genau, was er bei deinem Klick tut
    (BaseBagSlotButtonMixin:BagSlotOnClick, Blizzard_MainMenuBarBagButtons/Shared/MainMenuBarBagButtons.lua:69–81):
    hält der Mauszeiger etwas, kommt es in den Rucksack (PutItemInBackpack), sonst ToggleBag(0) – mit Blizzards
    kombinierter Tasche alle Taschen, mit einzelnen Taschen der Rucksack; mit Blizzards Zusatztaste für „Alle Taschen
    öffnen“ (IsModifiedClick("OPENALLBAGS"), ab Werk Umschalt: Bindings_Camelot.xml:1547) alle Taschen (ToggleAllBags).
    "*" heißt: mit jeder Zusatztaste, nur die linke Maustaste ("1").

    Leitlinie 5 – der Knopf ist geschützt, die Leiste darf es nicht werden: Er hängt an UIParent und liegt über
    knopf:Cover mit Bildschirmkoordinaten über dem Baustein, nicht mit einem Anker daran (ein geschützter Rahmen
    schützt seine Eltern und sperrt die Rahmen, an denen er hängt – dann ließe sich die Leiste im Kampf nicht mehr
    ausblenden). Außerhalb des Kampfes folgt er dem Baustein in jedem Bild; ist der Baustein unsichtbar (Leiste
    ausgeblendet), ist er aus. Beim Kampfbeginn blendet ezCore ihn aus, solange es noch erlaubt ist (er kann im Kampf
    nicht folgen); im Kampf wird er weder verschoben noch gezeigt. Dann bekommt der Baustein den Klick selbst
    (ezCore.TogglePanel – im Kampf öffnet nichts, ezCores Hinweis).
    Was der Knopf nicht selbst tut, gibt er an den Baustein weiter (dessen Skripte, mit dem Baustein als self):
    Maus darüber (Tooltip, Hervorhebung), Rechts- und Mittelklick (Menü), Ziehen (Anordnen). Ein Linksklick gleich
    nach dem Ziehen drückt nichts (wie OnClick in Blocks.lua): PreClick nimmt die Aktion für diesen Klick weg, PostClick
    setzt sie wieder.

      block.SecureClickReady() → true, wenn der Linksklick gerade über Blizzards Rucksack-Knopf geht
      block.SecureState()      → { armed, why, button } (Prüfschritt „taschenknopf“, Prüfungen)
      block.UpdateSecure()     → scharf machen bzw. lösen (Baustein an/aus, Rucksack-Knopf da?), nur außerhalb des Kampfes;
                                 im Kampf vorgemerkt bis gleich danach (ns.AfterCombat)
      block.Backpack()         → Blizzards Rucksack-Knopf oder nil
      block.AllBagsModifier()  → Blizzards Zusatztaste für „Alle Taschen öffnen“ („SHIFT“ …) oder nil
]]
block.SECURE_NAME = "ezPanelBagsClick"
block.DRAG_PAUSE = 0.3        -- wie OnClick in Blocks.lua: ein Klick so kurz nach dem Ziehen zählt nicht
-- Gründe, aus denen es nicht wieder versucht wird (ezCore kann den Knopf nicht anlegen oder belegen)
block.SECURE_FINAL = { taken = true, missing = true, error = true, invalid = true, secret = true }

local secure          -- Griff aus ezCore.SecureButton (der Rahmen bleibt, einmal angelegt)
local armed = false   -- der Linksklick liegt auf Blizzards Rucksack-Knopf, der Knopf folgt dem Baustein
local why = "off"     -- warum er nicht scharf ist
local paused = false  -- dieser eine Klick tut nichts (gleich nach dem Ziehen)

function block.Backpack()
    local button = _G.MainMenuBarBackpackButton
    if type(button) ~= "table" or ezCore.IsSecret(button) then return nil end
    return button
end

function block.AllBagsModifier()
    local get = _G.GetModifiedClick
    if type(get) ~= "function" then return nil end
    local ok, mods = pcall(get, "OPENALLBAGS")
    if not ok or ezCore.IsSecret(mods) or type(mods) ~= "string" then return nil end
    mods = mods:upper()
    if not (mods:find("SHIFT", 1, true) or mods:find("CTRL", 1, true) or mods:find("ALT", 1, true)) then return nil end
    return mods
end

-- Skript des Bausteins mit dem Baustein als self aufrufen
local function Forward(script, ...)
    local b = block.frame
    local fn = b and b:GetScript(script)
    if fn then fn(b, ...) end
end

local function PreClick(_, button)
    if button ~= "LeftButton" or not secure then return end
    local b = block.frame
    local dragged = b and b.dragged
    if ns.IsDragging() or (type(dragged) == "number" and GetTime() - dragged < block.DRAG_PAUSE) then
        paused = true
        secure:Set("*type1", nil)   -- nur außerhalb des Kampfes möglich – im Kampf liegt der Knopf nicht da
    end
end

local function PostClick(_, button)
    if paused then
        paused = false
        if secure then secure:Set("*type1", "click") end
    end
    local b = block.frame
    if not b then return end
    if button == "LeftButton" then
        b.dragged = nil
        ns.QueueUpdate(block)
        return
    end
    Forward("OnClick", button)   -- Rechtsklick: Menü des Bausteins, Mittelklick: wie bisher
end

-- Einmal nach dem Anlegen (außerhalb des Kampfes): nur Ungeschütztes – Skripte, Ziehen
local function OnCreate(frame)
    frame:RegisterForDrag("LeftButton")
    frame:SetScript("PreClick", PreClick)
    frame:SetScript("PostClick", PostClick)
    frame:SetScript("OnDragStart", function() Forward("OnDragStart") end)
    frame:SetScript("OnDragStop", function() Forward("OnDragStop") end)
    frame:HookScript("OnEnter", function()
        local b = block.frame
        if b then b:LockHighlight() end
        Forward("OnEnter")
    end)
    frame:HookScript("OnLeave", function()
        local b = block.frame
        if b then b:UnlockHighlight() end
        Forward("OnLeave")
    end)
end

-- → true | false, grund
local function Arm()
    local b = block.frame
    if not b then return false, "noframe" end
    local backpack = block.Backpack()
    if not backpack then return false, "nobackpack" end
    if type(ezCore.SecureButton) ~= "function" then return false, "missing" end
    if not secure then
        local handle, reason = ezCore.SecureButton(block.SECURE_NAME, { owner = "ezPanel", onCreate = OnCreate })
        if not handle then return false, reason or "error" end
        if type(handle.Cover) ~= "function" then return false, "missing" end   -- älteres ezCore ohne knopf:Cover
        secure = handle
    end
    local ok, reason = secure:Set({ ["*type1"] = "click", ["*clickbutton1"] = backpack })
    if ok then ok, reason = secure:Cover(b) end
    if ok then ok, reason = secure:Show() end
    return ok == true, reason
end

-- Lösen: folgt nicht mehr, ausgeblendet, ohne Aktion (der Rahmen bleibt; im Kampf erst danach, über ezCore)
local function Disarm()
    armed = false
    if not secure then return end
    secure:Release()
    secure:Set("*type1", nil)
    secure:Set("*clickbutton1", nil)
end

-- Im Kampf nicht scharf (nach /reload im Kampf, im Kampf eingeschaltet): gleich nach dem Kampf noch einmal über
-- ns.AfterCombat – sonst bliebe der erste Linksklick danach beim alten Weg, bis sich der Baustein neu zeichnet.
-- Ein scharfer Knopf braucht das nicht, ihn zeigt ezCore nach dem Kampf selbst wieder.
function block.UpdateSecure()
    if ns.InCombat() then
        if not armed then ns.AfterCombat(block.UpdateSecure, "bagsSecure") end
        return armed
    end
    if block.cfg and block.cfg.enabled and block.frame then
        local ok, reason = Arm()
        if ok then
            armed, why = true, nil
            return true
        end
        why = reason or "error"
    else
        why = "off"
    end
    Disarm()
    return false
end

-- Beim nächsten Zeichnen noch einmal versuchen (Blizzards Rucksack-Knopf erst später da), außer ezCore kann es nicht;
-- im Kampf merkt UpdateSecure den Versuch für gleich danach vor
local function EnsureSecure()
    if armed or block.SECURE_FINAL[why] then return end
    block.UpdateSecure()
end

function block.SecureClickReady()
    return armed and not ns.InCombat() and secure ~= nil and secure:Covering() == block.frame
end

-- Tooltip im Kampf: ezCores Satz zur Kampfsperre (T18-1) als Linksklick-Zeile – der Baustein öffnet dann nichts
function block.CombatHint()
    return ezCore.ClickText("left", nil, ezCore.CombatText(L.BAGS_WHAT))
end

function block.SecureState()
    return { armed = armed, why = why, button = secure }
end

function block:OnEnable() block.UpdateSecure() end
-- Aus: sofort lösen (im Kampf merkt ezCore es bis danach; ausgeblendet ist der Knopf dann ohnehin)
function block:OnDisable()
    why = "off"
    Disarm()
end

function block:GetText()
    EnsureSecure()
    local cfg = self.cfg
    local data = Read()
    Check(data)
    local free, total = data.free, data.total
    if cfg.special then
        free, total = free + data.specialFree, total + data.specialTotal
    end
    if total == 0 then return "?" end
    local fraction = free / total
    local color = ns.Gradient(math.min(1, fraction * 3))   -- ab einem Drittel frei grün
    local value = cfg.mode == "used" and tostring(total - free) or ezCore.FreeSpaceText(free, true)
    return color .. value .. "|r"
end

-- Warnung „Taschen voll“ auch bei verborgener Leiste (ns.QueueUpdate ruft Alert statt GetText).
function block:Alert()
    Check(Read())
end

-- Für den Baustein „Meldungen“.
function block:Warnings()
    local data = Read()
    if data.total == 0 then return nil end
    if data.free == 0 then return { L.BAGS_FULL } end
    if data.free <= 2 then return { L.ALERT_BAGS_LOW:format(data.free) } end
    return nil
end

-- Plätze anderer Charaktere: frei, gesamt, gesehen aus ezCore.BagSpaceOf (über ns.ezBag.Slots, PANEL-08).
-- nil, wenn ezCore für den Charakter keinen brauchbaren Stand hat (nie erfasst oder „0 von 0“).
local function AltSlots(c, key)
    return ns.ezBag.Slots(c, key)
end

function block:OnTooltip(tooltip)
    local cfg = self.cfg
    local data = Read()
    for _, b in ipairs(data.bags) do
        local name = b.name
        if b.special then name = name .. " " .. ns.Grey(L.BAGS_SPECIAL) end
        if b.reagent then name = name .. " " .. ns.Grey(L.BAGS_REAGENT) end
        ns.TipDoubleLine(tooltip, name, ezCore.FreeSpaceText(b.free), (b.special or b.reagent) and "hint" or "highlight",
            "highlight")
    end
    tooltip:AddLine(" ")
    ns.TipDoubleLine(tooltip, L.BAGS_FREE, ezCore.FreeSpaceText(data.free, true), "normal", "highlight")
    -- Mit „Belegte Plätze“ zeigt die Leiste die belegten: dann steht die Zahl auch hier (seit „frei/gesamt“ weg ist,
    -- ließe sie sich sonst nirgends ablesen; Auftrag des Nutzers vom 23.11.2026 „dann schließe fix die offnen punkte noch ab“)
    if cfg.mode == "used" then
        ns.TipDoubleLine(tooltip, L.BAGS_USED, tostring(math.max(0, data.total - data.free)), "normal", "highlight")
    end
    -- Reagenzientasche: eigene Zeile, nie in „Frei (normale Taschen)“ (wie ezBags Überschrift „Reagenzientasche · n frei“)
    if data.reagentTotal > 0 then
        ns.TipDoubleLine(tooltip, L.BAGS_REAGENT_FREE, ezCore.FreeSpaceText(data.reagentFree, true), "normal", "highlight")
    end
    if data.specialTotal > 0 then
        ns.TipDoubleLine(tooltip, L.BAGS_SPECIAL_FREE, ezCore.FreeSpaceText(data.specialFree, true), "normal", "highlight")
    end

    if ns.ezBag.Active() then
        local entry = ns.ezBag.Char()
        if entry and entry.bankSeen then
            ns.TipDoubleLine(tooltip, L.BAGS_BANK_SEEN, ns.Ago(entry.bankSeen), "normal", "highlight")
        end
    end

    if ns.TipAlts() then
        local first = true
        for _, e in ipairs(ns.Characters()) do
            -- Nie erfasste Charaktere (etwa aus dem Titan-Import, auch gelöschte) bleiben weg wie in den anderen
            -- Twink-Listen; „unbekannt“ steht nur, wo ezCore einen unbrauchbaren Stand gespeichert hat.
            local free, _, seen = AltSlots(e.c, e.key)
            if not e.isMe and (free or e.c.bagFree ~= nil or e.c.bagTotal ~= nil) then
                if first then
                    tooltip:AddLine(" ")
                    ns.TipLine(tooltip, L.OTHER_CHARS, "normal")
                    first = false
                end
                if free then
                    ns.TipDoubleLine(tooltip, ns.CharName(e.c, e.key), ezCore.FreeSpaceText(free) .. ns.AltStand(e.c, seen), "highlight", "highlight")
                else
                    -- Nie „0 frei“ ohne Stand: die Zeile sagt, wie er entsteht.
                    ns.TipDoubleLine(tooltip, ns.CharName(e.c, e.key), L.BAGS_ALT_UNKNOWN, "highlight", "hint")
                end
            end
        end
    end
end

-- Linksklick auf den Baustein selbst: nur, wenn der sichere Knopf nicht darüber liegt (im Kampf, ohne Blizzards
-- Rucksack-Knopf, älteres ezCore) – dann wie vorher über ezCore (mit dem Schutz nur der Hinweis, im Kampf nichts)
function block:OnClick(button)
    if button ~= "LeftButton" then return end
    ezCore.TogglePanel("bags")
end

function block:OnMenu(root)
    local cfg = self.cfg
    local bar = root:CreateButton(L.MENU_BAR_SHOWS)
    ns.MenuRadio(bar, L.BAGS_MODE_FREE, cfg, "mode", "free", self)
    ns.MenuRadio(bar, L.BAGS_MODE_USED, cfg, "mode", "used", self)
    bar:CreateDivider()
    ns.MenuCheck(bar, L.BAGS_COUNT_SPECIAL, cfg, "special", self)
    ns.MenuCheck(root, L.BAGS_ALERT, cfg, "alert", self)
    ns.MenuTipAlts(root, self)
    if ns.ezBag.Active() then
        root:CreateDivider()
        root:CreateButton(L.BAGS_EZBAG_SETTINGS, function() ns.ezBag.OpenSettings() end)
    end
end

---------------------------------------------------------------------------
-- Prüfschritt „taschenknopf“ (/ez debug pruefe taschenknopf; nur lesen, auch im Kampf; Ausgabe deutsch wie alle Diagnosen)
---------------------------------------------------------------------------

local function Call(obj, method, ...)
    local fn = type(obj) == "table" and obj[method]
    if type(fn) ~= "function" then return nil end
    local ok, value = pcall(fn, obj, ...)
    if not ok or ezCore.IsSecret(value) then return nil end
    return value
end

local function FrameName(frame)
    if type(frame) ~= "table" then return tostring(frame) end
    return tostring(Call(frame, "GetName") or "ohne Namen")
end

-- Liegt der Knopf deckungsgleich über dem Baustein? (Bildschirmpunkte, höchstens 1 daneben)
local function Covers(frame, target)
    local SB = ezCore.SecureButtons
    local rect = type(SB) == "table" and SB.ScreenRect
    if type(rect) ~= "function" or not (frame and target) then return nil end
    local a, b = { rect(frame) }, { rect(target) }
    if not (a[1] and b[1]) then return false end
    for i = 1, 4 do
        if math.abs(a[i] - b[i]) > 1 then return false end
    end
    return true
end

local function CombinedBags()
    local manager = _G.ContainerFrameSettingsManager
    if type(manager) ~= "table" then return nil end
    return Call(manager, "IsUsingCombinedBags")
end

if ezCore.Debug and ezCore.Debug.AddCheck then
    ezCore.Debug.AddCheck("taschenknopf", {
        owner = "ezPanel", combat = true,
        title = "Taschen-Knopf: sicherer Klick auf Blizzards Rucksack-Knopf",
        run = function(out)
            local state = block.SecureState()
            local inCombat = ns.InCombat()
            out("Im Kampf", inCombat)
            out("Baustein an", block.cfg ~= nil and block.cfg.enabled == true, true)
            out("Sicherer Klick scharf", state.armed, true)
            out("Grund, wenn nicht", state.why or "–")
            local backpack = block.Backpack()
            out("Blizzards Rucksack-Knopf", backpack and FrameName(backpack) or "fehlt", "MainMenuBarBackpackButton")
            if backpack then out("  sichtbar (ohne Belang für den Klick)", Call(backpack, "IsVisible") == true) end
            local frame = state.button and state.button:Frame()
            out("Eigener Knopf " .. block.SECURE_NAME, frame and "angelegt" or "nicht angelegt", "angelegt")
            if frame then
                -- außerhalb des Kampfes gezeigt, im Kampf aus (ezCore blendet ihn beim Kampfbeginn aus)
                out("  gezeigt", Call(frame, "IsShown") == true, not inCombat and block.frame ~= nil
                    and Call(block.frame, "IsVisible") == true)
                out("  geschützt (sichere Vorlage)", Call(frame, "IsProtected") == true, true)
                out("  Linksklick (*type1)", frame:GetAttribute("*type1"), "click")
                out("  Ziel (*clickbutton1)", FrameName(frame:GetAttribute("*clickbutton1")), "MainMenuBarBackpackButton")
                out("  Eltern", FrameName(Call(frame, "GetParent")), "UIParent")
                out("  folgt dem Baustein", state.button:Covering() == block.frame, true)
                if not inCombat and block.frame and Call(block.frame, "IsVisible") then
                    out("  deckungsgleich über dem Baustein", Covers(frame, block.frame), true)
                end
            end
            -- Die Leiste und der Baustein dürfen nicht mitgeschützt sein, sonst ließen sie sich im Kampf nicht ausblenden
            out("Leiste geschützt", Call(ns.bar, "IsProtected") == true, false)
            out("Baustein geschützt", block.frame ~= nil and Call(block.frame, "IsProtected") == true, false)
            local combined = CombinedBags()
            out("Kombinierte Tasche (Klick öffnet dann alle)", combined == nil and "unbekannt" or combined)
            out("Zusatztaste für alle Taschen", block.AllBagsModifier() or "keine")
            local P = ezCore.Panels
            out("Taschenschutz an", type(P) == "table" and type(P.BagGuardActive) == "function" and P.BagGuardActive())
        end,
    })
end
