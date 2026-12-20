local _, ns = ...
local L = ns.L

--[[
    Munition (Titan Ammo): Pfeile und Kugeln, Warnung bei wenig Vorrat und bei
    falscher Munition für die Fernkampfwaffe.
    Verbesserungen: kein Fehler ohne angelegte Munition, nicht geladene
    Gegenstände werden nachgeladen, Warnung wenn der Vorrat zur Neige geht,
    Köcher/Munitionsbeutel im Tooltip. Ohne Fernkampfwaffe mit Munition blendet
    sich der Baustein aus (Zauberstäbe, Wurfwaffen, Klassen ohne Munition).
    Wurfwaffen sind in WoW Forever nicht stapelbar und verbrauchen sich nicht – Quelle: ItemSparse.csv, Build
    1.60.1.71309, Spalte Stackable: alle 34 Wurfwaffen mit Zeile dort (Item.csv ClassID 2, SubclassID 16,
    InventoryType 25) haben 1, Pfeile und Kugeln (InventoryType 24, etwa 2512 und 2516) 200. Ihre Haltbarkeit zeigt der
    Baustein „Reparatur“ (ezCore.Durability). Ob eine Wurfwaffe stapelt, fragt der Baustein trotzdem den Client
    (ezCore.MaxStack): nur ein Stapel über 1 zählt als Vorrat (P3-ezPanel-02) – mit der einen Grenze für Pfeile und
    Kugeln (warn). Die eigene „Grenze für Wurfwaffen“ (warnThrown) ist entfallen: In Forever stapelt keine, der Punkt
    stellte nichts ein (Entscheidung des Nutzers vom 14.12.2026, „Entfernen (Empfohlen)“); gespeicherte Werte räumt
    ns.DropWarnThrown (Core.lua) einmal weg.
]]

local block = ns.RegisterBlock({
    id = "ammo",
    command = "munition",
    name = L.AMMO_NAME,
    label = L.AMMO_LABEL,
    icon = "Interface\\Icons\\INV_Ammo_Arrow_02",
    events = { "UNIT_INVENTORY_CHANGED", "BAG_UPDATE_DELAYED", "PLAYER_EQUIPMENT_CHANGED", "GET_ITEM_INFO_RECEIVED" },
    colorable = true,
    defaults = {
        enabled = false, zone = "left", order = 45,
        showName = false,
        warn = 200,
        alert = true,
    },
})

local RANGED = INVSLOT_RANGED or 18

local function AmmoSlot()
    if INVSLOT_AMMO then return INVSLOT_AMMO end
    local ok, slot = pcall(GetInventorySlotInfo, "AMMOSLOT")
    return ok and slot or 0
end

-- Gegenstandsklassen aus ezCore (Core.ITEM_CLASS, aus Enum.ItemClass; P3-uebergreifend-04)
local WEAPON, PROJECTILE, QUIVER = ezCore.ITEM_CLASS.Weapon, ezCore.ITEM_CLASS.Projectile, ezCore.ITEM_CLASS.Quiver
-- Welche Munition eine Fernkampfwaffe verschießt und ob sie eine Wurfwaffe ist, sagt ezCore (P4-ezPanel-07; bis zum
-- 15.12.2026 führte der Baustein die Regel mit eigenen Zahlen neben Core.AmmoType): ezCore.AmmoType(waffe) → 2 Pfeile
-- (Bogen, Armbrust), 3 Kugeln (Schusswaffe), nil für alles andere (Zauberstab, Wurfwaffe; Quelle und Abweichungen im
-- Kopf von Core.AmmoType); ezCore.ItemWeaponKind(waffe) → "thrown" für Wurfwaffen. Die Geschosse selbst führt der
-- Client in Build 1.60.1.71427 nur mit den Unterarten 2 (Pfeil) und 3 (Kugel) (Client-Tabelle Item, ClassID 6: 20 bzw.
-- 26 Zeilen) – eine andere als die der Waffe ist „falsche Munition“.

-- Art und Unterart eines Gegenstands aus ezCore (Core.ItemClass, V-177; gesperrt oder unbekannt: nil).
local function ItemClass(id)
    if not id then return nil end
    local classID, subclassID = ezCore.ItemClass(id)
    return classID, subclassID
end

local function ItemName(id)
    if not id then return nil end
    return ezCore.ItemNameByID(id) or ("item:" .. id)   -- fehlende Daten fordert ezCore an
end

-- Stapelt diese Wurfwaffe laut Client (größter Stapel über 1)? Unbekannt (noch nicht geladen) gilt als nein – dann
-- gibt es keine Fehlwarnung; GET_ITEM_INFO_RECEIVED fragt neu. In Forever stapelt keine (Dateikopf, P3-ezPanel-02).
local function ThrownStacks(weapon)
    local size, known = ezCore.MaxStack(weapon)
    return known == true and size > 1
end

-- Liefert: Art ("ammo"|"thrown"), Anzahl, Munitions-ID, Waffen-ID, falsche Munition?
-- Eine nicht stapelbare Wurfwaffe ist kein Vorrat: nil wie beim Zauberstab (keine Zahl, keine Warnung).
local function Read()
    local weapon = GetInventoryItemID("player", RANGED)
    if not weapon then return nil end
    local class = ItemClass(weapon)
    if class ~= WEAPON then return nil end
    if ezCore.ItemWeaponKind(weapon) == "thrown" then
        if not ThrownStacks(weapon) then return nil end
        local count = GetInventoryItemCount("player", RANGED) or 0
        return "thrown", count, weapon, weapon, false
    end
    local need = ezCore.AmmoType(weapon)       -- nil: verschießt keine Munition (Zauberstab …)
    if not need then return nil end
    local slot = AmmoSlot()
    local ammo = GetInventoryItemID("player", slot)
    local count = ammo and (GetInventoryItemCount("player", slot) or 0) or 0
    local wrong = false
    if ammo then
        local aClass, aSub = ItemClass(ammo)
        if aClass == PROJECTILE and aSub then wrong = aSub ~= need end
    end
    return "ammo", count, ammo, weapon, wrong
end

-- Eine Grenze für jeden Vorrat (Pfeile, Kugeln und – laut Client stapelbar – Wurfwaffen).
local function Limit()
    return block.cfg.warn
end

-- Einmal warnen, wenn der Vorrat unter die Grenze fällt.
local warned = false
local function CheckAlert(kind, count)
    if not block.cfg.alert then return end
    local limit = Limit()
    if count < limit and count > 0 then
        if not warned then
            warned = true
            local msg = L.AMMO_LOW:format(count)
            ezCore.ErrorMessage(msg, "warn")   -- Rolle statt Farbzahlen (T18-23)
            ns.Print(msg)
        end
    elseif count >= limit then
        warned = false
    end
end

-- Warnung „Munition knapp“ auch bei verborgener Leiste (ns.QueueUpdate ruft Alert statt GetText).
function block:Alert()
    local kind, count, ammo, _, wrong = Read()
    if not kind or wrong or (kind == "ammo" and not ammo) then return end
    CheckAlert(kind, count)
end

function block:GetText()
    local kind, count, ammo, _, wrong = Read()
    if not kind then return nil end
    if wrong then return ns.RED .. L.AMMO_WRONG .. "|r", self.icon end
    if kind == "ammo" and not ammo then return ns.RED .. L.AMMO_NONE .. "|r" end
    CheckAlert(kind, count)
    local limit = Limit()
    local color = count < limit and ns.RED or count < limit * 2 and ns.OrangeCode() or ns.WHITE
    local text = color .. ns.Number(count) .. "|r"
    if self.cfg.showName and ammo then text = text .. " " .. ItemName(ammo) end
    local icon = ammo and C_Item and C_Item.GetItemIconByID and C_Item.GetItemIconByID(ammo)
    return text, icon
end

-- Für den Baustein „Meldungen“.
function block:Warnings()
    local kind, count, ammo, _, wrong = Read()
    if not kind then return nil end
    if wrong then return { L.AMMO_WRONG } end
    if kind == "ammo" and not ammo then return { L.AMMO_NONE } end
    if count < Limit() then return { L.AMMO_LOW:format(count) } end
    return nil
end

-- Köcher und Munitionsbeutel: die normalen Taschenplätze aus ezCores Taschenliste (Core.BagList("bags") ohne den
-- Rucksack 0, der nie eine Taschenart hat; V-175, EC-50). Gesperrte Antworten gelten als „keine Spezialtasche“.
local function Pouches()
    local list = {}
    for _, bag in ipairs(ezCore.BagList("bags")) do
        local free = ns.Num((C_Container.GetContainerNumFreeSlots(bag)))
        local total = ns.Num(C_Container.GetContainerNumSlots(bag)) or 0
        if bag ~= 0 and total > 0 then       -- erkannt am Taschengegenstand (Klasse Köcher), nicht an der Familie am Platz
            local invID = C_Container.ContainerIDToInventoryID and C_Container.ContainerIDToInventoryID(bag)
            local id = invID and GetInventoryItemID("player", invID)
            local class = id and ItemClass(id)
            if class == QUIVER then
                list[#list + 1] = { name = ItemName(id), free = free or 0, total = total }
            end
        end
    end
    return list
end

function block:OnTooltip(tooltip)
    local kind, count, ammo, weapon, wrong = Read()
    if not kind then
        ns.TipLine(tooltip, L.AMMO_NO_WEAPON, "highlight", true)
        return
    end
    ns.TipDoubleLine(tooltip, L.AMMO_WEAPON, ItemName(weapon), "normal", "highlight")
    if kind == "ammo" then
        ns.TipDoubleLine(tooltip, L.AMMO_AMMO, ammo and ItemName(ammo) or (ns.RED .. L.AMMO_NONE .. "|r"), "normal", "highlight")
    end
    ns.TipDoubleLine(tooltip, L.AMMO_COUNT, ns.Number(count), "normal", "highlight")
    if wrong then ns.TipLine(tooltip, L.AMMO_WRONG_TIP, "bad", true) end
    local pouches = Pouches()
    if #pouches > 0 then
        tooltip:AddLine(" ")
        for _, p in ipairs(pouches) do
            -- Nur die freien Plätze wie im Taschen-Block (ezCore.FreeSpaceText; „Ja, überall (Empfohlen)“, 23.11.2026)
            ns.TipDoubleLine(tooltip, p.name, ezCore.FreeSpaceText(p.free), "normal", "highlight")
        end
    end
    tooltip:AddLine(" ")
    ns.TipDoubleLine(tooltip, L.AMMO_WARN_AT, ns.Number(Limit()), "hint", "hint")
end

function block:OnMenu(root)
    local cfg = self.cfg
    ns.MenuCheck(root, L.AMMO_SHOW_NAME, cfg, "showName", self)
    ns.MenuCheck(root, L.AMMO_ALERT, cfg, "alert", self)
    local warn = root:CreateButton(L.AMMO_WARN_AMMO)
    for _, n in ipairs({ 100, 200, 400, 600, 1000 }) do ns.MenuRadio(warn, ns.Number(n), cfg, "warn", n, self) end
end
