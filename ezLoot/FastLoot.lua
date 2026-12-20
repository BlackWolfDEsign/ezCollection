local _, ns = ...
local Core = ezCore

--[[
    Schneller plündern.
    Plündert das Spiel automatisch (Einstellung „Automatisch plündern“, umgekehrt mit der Taste dafür), holt
    ezLoot alle Plätze sofort, statt Blizzards Pause zwischen den Gegenständen abzuwarten. Ohne automatisches
    Plündern tut ezLoot nichts – dann entscheidet der Spieler im Plündernfenster.
    Gesperrte Plätze (gerade ausgewürfelt oder von jemand anderem beansprucht) bleiben liegen; Gegenstände, die
    beim Aufheben binden, fragt das Spiel wie immer nach. Läuft „Faster auto loot“ von Leatrix Plus, hält sich
    ezLoot zurück (ns.FastLootActive).
    Plündermeister (Prüfung vom 05.12.2026, P3-ezLoot-01): Blizzards Verteil-Menü zu OPEN_MASTER_LOOT_LIST
    (GroupLootFrame.lua: DoMasterLootRoll und GetMasterLootCandidate mit LootFrame.selectedSlot, der Vergleich von
    LootFrame.selectedQuality mit der Schwelle, Name und Symbol im Zuteilungsfenster) liest Werte, die nur Blizzards
    eigener Klick auf einen Platz setzt, direkt vor LootSlot (LootFrame.lua, OnClick). Holte ezLoot einen solchen
    Platz selbst, ginge das Menü mit leeren Werten (Lua-Fehler in Blizzards Code) oder mit denen eines früheren
    Klicks auf (der falsche Gegenstand würde vergeben). Darum bleibt bei der Regel „Plündermeister“ jeder Gegenstand
    ab der Schwelle (GetLootThreshold) liegen – für alle außer dem Plündermeister ist er ohnehin gesperrt, ein Abgleich,
    wer Plündermeister ist, entfällt. Geld und Währung kommen sofort. Sind Regel, Schwelle oder Qualität gesperrt
    (Leitlinie 6) oder fehlt die Qualität, bleibt der Gegenstand liegen. ezLoot setzt nie Werte in Blizzards LootFrame
    (Leitlinie 5); den Platz holt Blizzards Klick.
]]

local FastLoot = {}
ns.FastLoot = FastLoot

-- Ein Plündern-Vorgang löst LOOT_READY mehrmals aus; innerhalb dieser Zeit nur einmal alles holen.
FastLoot.DELAY = 0.3
local lastRun = -math.huge

-- Will das Spiel jetzt automatisch plündern? autoLoot aus LOOT_READY, sonst wie im Spiel berechnet.
function FastLoot.Wanted(autoLoot)
    if type(autoLoot) == "boolean" and not ns.IsSecret(autoLoot) then return autoLoot end
    local toggled = IsModifiedClick and IsModifiedClick("AUTOLOOTTOGGLE") == true
    return ns.AutoLootOn() ~= toggled
end

-- Schwelle des Plündermeisters (siehe Kopf): Zahl bei der Regel „Plündermeister“; 0 (jeden Gegenstand liegen lassen),
-- wenn Regel oder Schwelle gesperrt oder nicht zu lesen sind; nil bei jeder anderen Regel und ohne Abfrage im Client.
-- Die Regel liest ezCore (Core.LootMethod, eine Stelle für ezLoot und ezPanel; Rest P3-ezCore-12 (1),
-- 15.12.2026; vorher fragte FastLoot C_PartyInfo.GetLootMethod selbst und verglich mit Enum.LootMethod bzw.
-- der eigenen Zahl FastLoot.MASTER_LOOT). Fehlt Blizzards Abfrage, gilt nil wie bisher; liefert ezCore nichts (gesperrt,
-- Fehler, unbekannte Zahl), bleibt im Zweifel jeder Gegenstand liegen (0) – vorher galt eine unbekannte Zahl als „keine
-- Plündermeister-Regel“.
function FastLoot.MasterThreshold()
    local P = rawget(_G, "C_PartyInfo")
    if not (type(P) == "table" and type(P.GetLootMethod) == "function") then return nil end
    local method = Core.LootMethod()
    if method == nil then return 0 end
    if method ~= "master" then return nil end
    local fn = rawget(_G, "GetLootThreshold")
    if type(fn) ~= "function" then return 0 end
    local okT, threshold = pcall(fn)
    if not okT or ns.IsSecret(threshold) then return 0 end
    return ns.Num(threshold) or 0
end

-- Bleibt dieser Platz für Blizzards Verteil-Menü liegen? kind = GetLootSlotType (nil im alten Client: nach Qualität),
-- quality = 5. Wert von GetLootSlotInfo.
function FastLoot.MasterHolds(kind, quality)
    local threshold = FastLoot.MasterThreshold()
    if threshold == nil then return false end
    local E = rawget(_G, "Enum")
    local T = type(E) == "table" and E.LootSlotType or nil
    if ns.IsSecret(kind) then return true end
    if T and kind ~= nil and kind ~= T.Item then return false end   -- Geld und Währung immer holen
    if ns.IsSecret(quality) then return true end
    quality = ns.Num(quality)
    return quality == nil or quality >= threshold
end

-- Darf dieser Platz sofort geholt werden? (Rückgaben von GetLootSlotInfo wie in Blizzards LootFrame.lua)
function FastLoot.Lootable(slot)
    local _, item, quantity, currencyID, quality, locked, _, _, _, isCoin = GetLootSlotInfo(slot)
    if ns.IsSecret(item) or ns.IsSecret(locked) or ns.IsSecret(quantity) then return false end
    if locked then return false end
    local kind
    if GetLootSlotType and Enum and Enum.LootSlotType then
        kind = GetLootSlotType(slot)
        if ns.IsSecret(kind) or kind == Enum.LootSlotType.None then return false end
    end
    -- Geld und Währung erkennt auch ein Client ohne GetLootSlotType (isCoin, currencyID)
    local coin = not ns.IsSecret(isCoin) and isCoin == true
    local currency = not ns.IsSecret(currencyID) and currencyID ~= nil
    if not (coin or currency) and FastLoot.MasterHolds(kind, quality) then return false end
    return item ~= nil or (ns.Num(quantity) or 0) > 0
end

-- Holt alle freien Plätze, von hinten nach vorn (wie Blizzard und Leatrix: Plätze rücken sonst nach).
-- Rückgabe: Anzahl der angestoßenen Plätze.
function FastLoot.Run(autoLoot)
    if not ns.FastLootActive() or not FastLoot.Wanted(autoLoot) then return 0 end
    local now = Core.Uptime()
    if now - lastRun < FastLoot.DELAY then return 0 end
    lastRun = now
    local count = ns.Num(GetNumLootItems()) or 0
    local looted = 0
    for slot = count, 1, -1 do
        if FastLoot.Lootable(slot) then
            LootSlot(slot)
            looted = looted + 1
        end
    end
    return looted
end

ns.On("LOOT_READY", function(_, autoLoot) FastLoot.Run(autoLoot) end)
-- Nach dem Schließen darf der nächste Vorgang sofort starten (z. B. mehrere Leichen hintereinander).
ns.On("LOOT_CLOSED", function() lastRun = -math.huge end)
