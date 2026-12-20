local ADDON, ns = ...
local L = ns.L
local Core = ezCore

--[[
    Jagdliste (15.12.2026, Teil der Ausrüstungsziele; Antwort des Spielers „Reiter „Jagd“ im Seitenteil“): Teile, die
    der Spieler sich in den Ausrüstungszielen merkt. Gespeichert wird nur seine Wahl – je Charakter in
    ezGearDB.chars[charKey].hunt = { [itemID] = { slot, added, done } }. Fundorte (Questie, Client) werden nie
    gespeichert, sondern beim Zeigen neu gefragt (Goals.Brief).

    Erledigt: Liegt ein gemerktes Teil in Tasche oder Bank oder ist es angelegt (BAG_UPDATE_DELAYED,
    PLAYER_EQUIPMENT_CHANGED), wandert es nach „erledigt“ – mit einer Chatzeile. Ein eigener Toast unter UIParent
    entfällt (Leitlinie 1).
    Kartenpunkte über ezCores Punkteschicht (Core.MapPins, Anbieter „ezGear.hunt“, Schalter huntPins), Wegpunkt über
    Core.Where (ezMap, sonst Blizzards Wegpunkt) – nur auf Klick.
    Meldung „Jagdziel in diesem Gebiet“ auf ezPanels Leiste (ezCore.API("ezPanel").AddWarning, Schlüssel ezGear.huntZone;
    ezPanel legt dafür selbst einen Haken unter seinen Meldungen an). Ist ein gemerktes Teil Belohnung einer Quest in
    deinem Log, nimmt der Knopf „Quest verfolgen“ der Zeile sie in Blizzards Questverfolgung auf
    (C_QuestLog.AddQuestWatch, nur auf Klick, im Kampf erst danach; Leitlinie 5).
]]

local Hunt = {}
ns.Hunt = Hunt

local listeners = {}
function Hunt.OnChange(fn) listeners[#listeners + 1] = fn end
local function Notify()
    for _, fn in ipairs(listeners) do ns.Try("Hunt", fn) end
    local pins = Core.MapPins
    if pins and type(pins.Refresh) == "function" then ns.Try("HuntPins", pins.Refresh) end
end

local function Store()
    local c = ns.Char()
    if type(c.hunt) ~= "table" then c.hunt = {} end
    return c.hunt
end
Hunt.Store = Store

function Hunt.Has(id)
    id = ns.Num(id)
    return id ~= nil and Store()[id] ~= nil
end

-- Merken → true (neu gemerkt)
function Hunt.Add(id, slot)
    id = ns.Num(id)
    if not id or ns.IsSecret(id) then return false end
    local store = Store()
    if store[id] then return false end
    store[id] = { slot = ns.Num(slot), added = time() }
    Notify()
    return true
end

function Hunt.Remove(id)
    id = ns.Num(id)
    local store = Store()
    if not id or not store[id] then return false end
    store[id] = nil
    Notify()
    return true
end

function Hunt.Toggle(id, slot)
    if Hunt.Has(id) then return Hunt.Remove(id), "removed" end
    return Hunt.Add(id, slot), "added"
end

-- Erledigte streichen → Zahl
function Hunt.ClearDone()
    local store, n = Store(), 0
    for id, e in pairs(store) do
        if type(e) ~= "table" or e.done then store[id] = nil n = n + 1 end
    end
    if n > 0 then Notify() end
    return n
end

-- Liste zum Zeigen → { { id, slot, added, done, level, name, quality, icon } … }: offene zuerst, nach Stufe
function Hunt.List()
    local out = {}
    for id, e in pairs(Store()) do
        if type(e) == "table" then
            local info = ns.Goals.Info(id)
            local CD = Core.ClientData
            local entry = CD and CD.GearItem and CD.GearItem(id) or nil
            local level = info and info.reqLevel and info.reqLevel > 0 and info.reqLevel or (entry and entry.level) or nil
            out[#out + 1] = { id = id, slot = e.slot, added = e.added, done = e.done, level = level,
                name = info and info.name or nil, quality = info and info.quality or nil, icon = info and info.icon or nil }
        end
    end
    table.sort(out, function(a, b)
        if (a.done and 1 or 0) ~= (b.done and 1 or 0) then return not a.done end
        if (a.level or 0) ~= (b.level or 0) then return (a.level or 0) < (b.level or 0) end
        return a.id < b.id
    end)
    return out
end

function Hunt.Count()
    local open, done = 0, 0
    for _, e in pairs(Store()) do
        if type(e) == "table" then
            if e.done then done = done + 1 else open = open + 1 end
        end
    end
    return open, done
end

-- Gemerkte Teile in Tasche, Bank oder angelegt → erledigt (mit Chatzeile) → Zahl neu erledigter
function Hunt.CheckDone()
    if not ns.db then return 0 end
    local n = 0
    for id, e in pairs(Store()) do
        if type(e) == "table" and not e.done then
            local have = ns.Goals.Have(id)
            if have then
                e.done = time()
                n = n + 1
                local name = Core.ItemNameByID and Core.ItemNameByID(id) or ("#" .. id)
                ns.Print(L.HUNT_DONE_CHAT:format(name))
            end
        end
    end
    if n > 0 then Notify() end
    return n
end

-- Fundort zum Zeigen (Core.Where.Show; mit Wegpunkt)
function Hunt.ShowPlace(id)
    local brief = ns.Goals.Brief(id)
    local place = brief and brief.place
    local name = Core.ItemNameByID and Core.ItemNameByID(id) or nil
    if place and name and not place.name then
        place = Core.CopyTable(place)
        place.name = name
    end
    return Core.Where.Show(place, { mns = ns, waypoint = true, owner = ADDON, key = "ezGear.huntWhere" })
end

---------------------------------------------------------------------------
-- Kartenpunkte (Core.MapPins)
---------------------------------------------------------------------------

Hunt.PIN_ICON = "Interface\\Icons\\INV_Misc_Map_01"

function Hunt.Points(mapID)
    local out = {}
    if not ns.Enabled("huntPins") then return out end
    for id, e in pairs(Store()) do
        if type(e) == "table" and not e.done then
            local place = ns.Goals.Place(id)
            if place and ns.Num(place.map) then
                local icon = ns.Goals.Info(id) and ns.Goals.Info(id).icon or Hunt.PIN_ICON
                out[#out + 1] = { x = place.x, y = place.y, map = place.map, texture = icon, size = 14, item = id }
            end
        end
    end
    return out
end

function Hunt.PinTip(tooltip, point)
    if type(point) ~= "table" or not point.item then return end
    local name = Core.ItemNameByID and Core.ItemNameByID(point.item) or ("#" .. point.item)
    local function Add(text, role)
        local r, g, b = Core.Style.Color(role)
        tooltip:AddLine(text, r, g, b, true)
    end
    Add(L.HUNT_PIN_TITLE:format(name), "normal")
    local text = ns.Goals.SourceText(point.item, true)
    if text then Add(text, "highlight") end
    Add(L.HUNT_PIN_CLICK, "gray")
end

local function AddPins()
    local pins = Core.MapPins
    if not (pins and type(pins.AddProvider) == "function") then return false end
    return pins.AddProvider("ezGear.hunt", {
        points = function(mapID) return Hunt.Points(mapID) end,
        tooltip = function(tooltip, point) Hunt.PinTip(tooltip, point) end,
        click = function(point) if point and point.item and ns.GoalsPanel then ns.GoalsPanel.Open("hunt") end end,
        visible = function() return ns.Enabled("huntPins") end,
        owner = ADDON,
    })
end
Hunt.AddPins = AddPins

---------------------------------------------------------------------------
-- Meldung auf ezPanels Leiste: „Jagdziel in diesem Gebiet“
---------------------------------------------------------------------------

Hunt.WARNING_KEY = "ezGear.huntZone"
local panelApi           -- ezPanels Schnittstelle, sobald die Meldung dort angemeldet ist

-- Offene Jagdziele mit Fundort in deiner Zone (Core.Where.PlayerZone) → { ID … } aufsteigend
function Hunt.InZone(zone)
    zone = ns.Num(zone) or (Core.Where and Core.Where.PlayerZone and Core.Where.PlayerZone())
    local out = {}
    if not zone or not ns.db then return out end
    for id, e in pairs(Store()) do
        if type(e) == "table" and not e.done then
            local place = ns.Goals.Place(id)
            if place and ns.Num(place.map) == zone then out[#out + 1] = id end
        end
    end
    table.sort(out)
    return out
end

-- Text der Meldung | nil (nichts in dieser Zone, Ausrüstungsziele aus). ezPanel fragt alle paar Sekunden; die Fundorte
-- sind je Sitzung gemerkt (Goals.Brief), gezählt wird nur über die eigene, kurze Liste.
function Hunt.WarningText()
    if not (ns.db and ns.Enabled("goals")) then return nil end
    local ids = Hunt.InZone()
    if #ids == 0 then return nil end
    if #ids == 1 then return L.HUNT_PANEL_ONE:format(Core.ItemNameByID and Core.ItemNameByID(ids[1]) or ("#" .. ids[1])) end
    return L.HUNT_PANEL_MANY:format(#ids)
end

function Hunt.AttachPanel()
    if panelApi then return true end
    local api = Core.API("ezPanel")
    if not (api and type(api.AddWarning) == "function") then return false end
    local ok, added = pcall(api.AddWarning, Hunt.WARNING_KEY, L.HUNT_PANEL_SOURCE, function() return Hunt.WarningText() end,
        L.HUNT_PANEL_TIP)
    if not (ok and added) then return false end
    panelApi = api
    return true
end

local function RefreshPanel()
    if panelApi and type(panelApi.RefreshWarnings) == "function" then pcall(panelApi.RefreshWarnings) end
end
Hunt.RefreshPanel = RefreshPanel

---------------------------------------------------------------------------
-- Questbelohnung: Quest in Blizzards Verfolgung aufnehmen
---------------------------------------------------------------------------

-- Steht die Quest in Blizzards Questverfolgung? (geheime Rückgabe: nein)
local function Watched(log, quest)
    return ns.Plain(ns.Call(log.GetQuestWatchType, quest)) ~= nil
end

-- Blizzards Höchstzahl verfolgter Quests (Constants.QuestWatchConsts.MAX_QUEST_WATCHES, im Build 1.60.1.71427 laut
-- Blizzards Schnittstellen-Doku 25) | nil
function Hunt.WatchLimit()
    local C = rawget(_G, "Constants")
    local q = type(C) == "table" and C.QuestWatchConsts
    return type(q) == "table" and ns.Num(q.MAX_QUEST_WATCHES) or nil
end

-- Quest in deinem Log, die das Teil als Belohnung gibt (laut Core.Sources.WhereFrom) → questID, Name, verfolgt? | nil
function Hunt.QuestOf(id)
    id = ns.Num(id)
    local log = rawget(_G, "C_QuestLog")
    local S = Core.Sources
    if not (id and type(log) == "table" and S and type(S.WhereFrom) == "function") then return nil end
    local brief = ns.Goals.Brief(id)
    if not (brief and brief.count and (brief.count.quest or 0) > 0) then return nil end
    local ok, r = pcall(S.WhereFrom, id)
    for _, q in ipairs(ok and type(r) == "table" and type(r.quests) == "table" and r.quests or {}) do
        local quest = ns.Num(q.id)
        if quest and ns.Num(ns.Call(log.GetLogIndexForQuestID, quest)) then
            local name = ns.Plain(ns.Call(log.GetTitleForQuestID, quest))
            name = type(name) == "string" and name ~= "" and name or q.name or ("#" .. quest)
            return quest, name, Watched(log, quest)
        end
    end
    return nil
end

-- Klick auf „Quest verfolgen“ → true, "added" | "watched" | "later" | false, "noquest" | "full" | "failed".
-- Im Kampf wartet jede Quest unter eigenem Schlüssel (zwei Klicks bei verschiedenen Zielen werden beide nachgeholt).
-- Wie Blizzards Knopf im Questlog: bei voller Verfolgung (MAX_QUEST_WATCHES) gar nicht erst versuchen; lehnt Blizzard
-- ab (AddQuestWatch → wasWatched false), sagt die Zeile das statt „wird jetzt verfolgt“.
function Hunt.Track(id)
    local quest, name, watched = Hunt.QuestOf(id)
    if not quest then return false, "noquest" end
    if watched then return true, "watched" end
    if ns.InCombat() then
        ns.AfterCombat(function() ns.Try("HuntTrack", Hunt.Track, id) end, "huntTrack" .. quest)
        Core.CombatNotice(ns, L.HUNT_TRACK_LATER:format(name), "later")
        return true, "later"
    end
    local log = rawget(_G, "C_QuestLog")
    local limit = Hunt.WatchLimit()
    local count = ns.Num(ns.Call(log.GetNumQuestWatches))
    if limit and count and count >= limit then
        ns.Print(L.HUNT_TRACK_FULL:format(name, limit))
        return false, "full"
    end
    local added = ns.Plain(ns.Call(log.AddQuestWatch, quest))
    if added == false or (added ~= true and not Watched(log, quest)) then
        ns.Print(L.HUNT_TRACK_FAILED:format(name))
        return false, "failed"
    end
    ns.Print(L.HUNT_TRACK_DONE:format(name))
    Notify()
    return true, "added"
end

ns.OnReady(function()
    ns.Try("HuntPins", AddPins)
    ns.Try("HuntPanel", Hunt.AttachPanel)
    Hunt.OnChange(RefreshPanel)
    ns.On("ZONE_CHANGED_NEW_AREA", RefreshPanel)
    local check = ns.Throttle(function() Hunt.CheckDone() end, 1)
    ns.On("BAG_UPDATE_DELAYED", check)
    ns.On("PLAYER_EQUIPMENT_CHANGED", check)
    ns.OnSettingChanged(function(key)
        if key == "huntPins" then Notify() end
    end)
end)

ns.AddStatusLine(function()
    if not ns.db then return nil end
    local open, done = Hunt.Count()
    if open + done == 0 then return nil end
    return L.STATUS_HUNT:format(open, done)
end)
